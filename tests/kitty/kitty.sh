#!/bin/sh
# kitty.sh - kitty gate: first the python port (stdlib extension modules,
# threads, hashes), kitty's embedded Python and its terminfo entry without
# a display, then
# kitty under Hyprland, driven by the keyboard: Hyprland binds SUPER+Return
# to kitty; the harness presses it (HARNESS:INPUT:openterm), then types
# "touch /tmp/kittyok" + Return into the terminal (HARNESS:INPUT:typecmd):
# keyboard -> libinput -> Hyprland keybind -> kitty (OpenGL on llvmpipe)
# -> pty -> shell.  Screendump: HARNESS:INPUT:shot.  Prints KITTY-OK.
unset LD_LIBRARY_PATH
ulimit -c 0
export XDG_RUNTIME_DIR=/tmp/xdg HOME=/tmp/hyprhome
rm -rf $XDG_RUNTIME_DIR $HOME /tmp/hypr /tmp/kittyok; mkdir -m 700 $XDG_RUNTIME_DIR
mkdir -p $HOME/.config/hypr $HOME/.config/kitty
P=/usr/pkg/bin/python3.14
py=0
$P - <<'PY' && py=1
import hashlib, os, sys, threading, ctypes, select
import ssl, sqlite3, zlib, bz2, lzma, json, decimal, socket, termios, fcntl, mmap
assert sys.platform == 'minix', sys.platform
assert hashlib.blake2b(b'abc').hexdigest().startswith('ba80a53f981c4d0d')
assert hashlib.sha3_256(b'abc').hexdigest().startswith('3a985da74fe225b2')
ids = []
t = threading.Thread(target=lambda: ids.append(threading.get_native_id()))
t.start(); t.join()
assert ids and ids[0] != threading.get_native_id(), ids
assert ctypes.CDLL(None).getpid() == os.getpid()
r, w = os.pipe(); os.write(w, b'x')
assert select.select([r], [], [], 1)[0] == [r]
print('KITTY: python', sys.version.split()[0], 'ok')
PY
/usr/pkg/bin/kitty --version
# kitty's shells get TERM=xterm-kitty, TERMINFO=<its terminfo>(.cdb)
ti=$(TERM=xterm-kitty TERMINFO=/usr/pkg/lib/kitty/terminfo tput colors 2>&1)
echo "KITTY: xterm-kitty colors=$ti"
/usr/pkg/bin/kitty +runpy 'from kitty.fast_data_types import wcswidth; print("KITTY: runpy wcswidth", wcswidth("a一"))'
export WLR_RENDERER_ALLOW_SOFTWARE=1 WLR_DRM_NO_ATOMIC=1 \
	WLR_DRM_NO_MODIFIERS=1 WLR_DRM_DEVICES=/dev/drm0
CONF=$HOME/.config/hypr/hyprland.conf
LOG=/tmp/hyprland.out
KLOG=/tmp/kitty.log
cat > $HOME/.config/kitty/kitty.conf <<CFG
font_size 13
cursor_blink_interval 0
update_check_interval 0
CFG
cat > $CONF <<CFG
monitor=,preferred,auto,1
general {
    gaps_in = 4
    gaps_out = 8
    border_size = 3
    col.active_border = rgba(ffcc00ff)
    col.inactive_border = rgba(404040ff)
}
decoration {
    rounding = 0
    blur = false
    drop_shadow = false
}
animations {
    enabled = false
}
misc {
    disable_hyprland_logo = true
    disable_splash_rendering = true
}
bind = SUPER, Return, exec, /usr/pkg/bin/kitty > $KLOG 2>&1
CFG
stop() {
	kill -$2 $1 2>/dev/null
	n=0
	while kill -0 $1 2>/dev/null && [ $n -lt 10 ]; do sleep 1; n=$((n+1)); done
	kill -0 $1 2>/dev/null && { echo "KITTY: pid $1 ignored SIG$2, killing"; kill -9 $1; }
}
/usr/pkg/bin/Hyprland --i-am-really-stupid -c $CONF > $LOG 2>&1 &
H=$!
sock() { ls $XDG_RUNTIME_DIR 2>/dev/null | grep '^wayland-[0-9]*$' | head -1; }
i=0
while [ -z "$(sock)" ] && [ $i -lt 90 ] && kill -0 $H 2>/dev/null; do
	sleep 1; i=$((i+1))
done
[ -n "$(sock)" ] || { echo "KITTY: no Hyprland socket"; tail -40 $LOG; exit 1; }
echo "KITTY: Hyprland up after ${i}s"
sleep 5
SIG=$(ls /tmp/hypr | head -1)
hc() { HYPRLAND_INSTANCE_SIGNATURE=$SIG /usr/pkg/bin/hyprctl "$@"; }
echo; echo HARNESS:INPUT:openterm
i=0
while ! hc clients 2>/dev/null | grep -q 'class: kitty' && [ $i -lt 120 ]; do
	sleep 1; i=$((i+1))
done
term=0; hc clients | grep -q 'class: kitty' && term=1
echo "KITTY: terminal window=$term after ${i}s"
sleep 10	# first frame, shell prompt
echo; echo HARNESS:INPUT:typecmd
i=0
while [ ! -f /tmp/kittyok ] && [ $i -lt 40 ]; do sleep 1; i=$((i+1)); done
typed=0; [ -f /tmp/kittyok ] && typed=1
echo "KITTY: typed command ran=$typed after ${i}s"
sleep 2
echo; echo HARNESS:INPUT:shot
sleep 3
echo "== hyprctl clients"; hc clients | grep -E 'Window|class|title|at:|size:'
K=$(ps ax | grep '[/]usr/pkg/bin/kitty' | awk '{print $1}' | head -1)
[ -n "$K" ] && stop $K TERM
stop $H TERM
echo "== kitty log"; grep -v '^$' $KLOG | head -40
echo "== Hyprland log (errors)"; grep -aE 'ERR|CRIT' $LOG | head -20
echo "KITTY: python=$py terminfo=$ti window=$term typed=$typed"
[ $py = 1 ] && [ "$ti" = 256 ] && [ $term = 1 ] && [ $typed = 1 ] && echo KITTY-OK
