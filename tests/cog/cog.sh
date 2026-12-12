#!/bin/sh
# cog.sh - Phase 13.6 gate, run in the guest by test-cog.sh: the cog
# browser (WPE WebKit, Wayland platform) under Hyprland.  Pages a/b.html
# come from the payload (/mnt/cw); each state has its own background
# colour, which the host checks in the screendumps.  Steps
# (HARNESS:INPUT:<name>):
#   shota              a.html: green, the whole page is a link
#   home tolink click  pointer into the page, left click -> b.html (blue)
#   typed              type "minix" into b.html's focused text field: its
#                      script opens c.html (yellow)
#   (second client)    the tile shrinks: cog follows the new size
#   (close)            hyprctl dispatch closewindow: cog exits
# Prints COG-OK.
unset LD_LIBRARY_PATH
ulimit -c 0
PATH=/usr/pkg/bin:$PATH; export PATH
rm -rf /tmp/cw; cp -R /mnt/cw /tmp/cw
export XDG_RUNTIME_DIR=/tmp/xdg HOME=/tmp/coghome
rm -rf $XDG_RUNTIME_DIR $HOME /tmp/hypr; mkdir -m 700 $XDG_RUNTIME_DIR
mkdir -p $HOME/.config/hypr
export LANG=en_US.UTF-8
export WLR_RENDERER_ALLOW_SOFTWARE=1 WLR_DRM_NO_ATOMIC=1 \
	WLR_DRM_NO_MODIFIERS=1 WLR_DRM_DEVICES=/dev/drm0
CONF=$HOME/.config/hypr/hyprland.conf
LOG=/tmp/hyprland.out
CLOG=/tmp/cog.log
fails=0
ok() { echo "COG: ok   $1"; }
bad() { echo "COG: FAIL $1"; fails=$((fails+1)); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
waitfor() {	# <seconds> <condition>
	i=0
	while ! eval "$2" && [ $i -lt $1 ]; do sleep 1; i=$((i+1)); done
	eval "$2"
}
cat > $CONF <<CFG
monitor=,preferred,auto,1
input {
    follow_mouse = 1
    accel_profile = flat
    sensitivity = 0
}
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
exec-once = env LIBGL_ALWAYS_SOFTWARE=1 /usr/pkg/bin/cog -P wl file:///tmp/cw/a.html > $CLOG 2>&1
CFG
stop() {
	kill -$2 $1 2>/dev/null
	n=0
	while kill -0 $1 2>/dev/null && [ $n -lt 10 ]; do sleep 1; n=$((n+1)); done
	kill -0 $1 2>/dev/null && { echo "COG: pid $1 ignored SIG$2, killing"; kill -9 $1; }
}
/usr/pkg/bin/Hyprland --i-am-really-stupid -c $CONF > $LOG 2>&1 &
H=$!
sock() { ls $XDG_RUNTIME_DIR 2>/dev/null | grep '^wayland-[0-9]*$' | head -1; }
i=0
while [ -z "$(sock)" ] && [ $i -lt 90 ] && kill -0 $H 2>/dev/null; do
	sleep 1; i=$((i+1))
done
[ -n "$(sock)" ] || { echo "COG: no Hyprland socket"; tail -40 $LOG; exit 1; }
SIG=$(ls /tmp/hypr | head -1)
hc() { HYPRLAND_INSTANCE_SIGNATURE=$SIG /usr/pkg/bin/hyprctl "$@"; }
cogpid() { ps ax | grep '[/]usr/pkg/bin/cog ' | grep -v 'sh -c' | awk '{print $1}' | head -1; }
# the cog window's block in "hyprctl clients"
cogwin() { hc clients | awk '/^Window /{b=""} {b=b $0 "\n"} /class: .*[Cc]og/{c=1} /^$/{if(c)printf "%s",b; c=0; b=""} END{if(c)printf "%s",b}'; }
cogsize() { cogwin | awk '/size: /{print $2; exit}'; }
# cog's window title is always "Cog": follow the pages in its log
loaded() { grep -q "<file:///tmp/cw/$1> Loaded successfully" $CLOG; }
step() { echo; echo HARNESS:INPUT:$1; sleep ${2:-3}; }

check "window (class cog)" "waitfor 120 '[ -n \"\$(cogwin)\" ]'"
check "a.html loaded" "waitfor 120 'loaded a.html'"
S0=$(cogsize); echo "COG: window size $S0"; cogwin | grep 'class:'
check "window is tiled (not the default size)" '[ -n "$S0" ] && [ "$S0" != 1024,768 ]'
sleep 5
step shota 4

step home 8
step tolink 4
step click 2
check "click on the link opened b.html" "waitfor 60 'loaded b.html'"
sleep 5
step shotb 4

step typed 6
check "typed text reached the page (c.html)" "waitfor 60 'loaded c.html'"
sleep 5
step shotc 4

# a second client: the tile shrinks, cog has to follow
WAYLAND_DISPLAY=$(sock) /usr/pkg/bin/weston-simple-shm > /tmp/simple-shm.log 2>&1 &
check "window resized by the compositor" "waitfor 30 '[ \"\$(cogsize)\" != \"$S0\" ]'"
S1=$(cogsize); echo "COG: window size now $S1"
sleep 8
check "cog alive after the resize" '[ -n "$(cogpid)" ]'
step shotr 4
for p in $(ps ax | grep '[w]eston-simple-shm' | awk '{print $1}'); do kill $p; done
check "window back to the full tile" "waitfor 30 '[ \"\$(cogsize)\" = \"$S0\" ]'"
sleep 4

check "Hyprland alive" 'kill -0 $H 2>/dev/null'
hc dispatch closewindow Cog	# regex on the class
check "close request ends cog" "waitfor 30 '[ -z \"\$(cogpid)\" ]'"
p=$(cogpid); [ -n "$p" ] && stop $p TERM
check "no GLib warnings from cog" '! grep -q "GLib[-A-Za-z]*-\(WARNING\|CRITICAL\)" $CLOG'
stop $H TERM
echo "== cog log"; cut -c1-200 $CLOG | head -30
echo "COG: fails=$fails"
[ $fails = 0 ] && echo COG-OK
