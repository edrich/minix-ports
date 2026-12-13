#!/bin/sh
# lazygit.sh - lazygit gate, run in the guest by test-lazygit.sh: lazygit
# (Go) from the ports in foot under Hyprland, driven through QEMU's
# keyboard.  SUPER+Return opens "foot -D repo lazygit" on a repository
# with one modified file (shotfiles); space stages it (must show in git's
# index), c + "lg" + Return commits it (git log), q quits; lazygit and
# foot must be gone.  Prints LAZYGIT-OK.
unset LD_LIBRARY_PATH
ulimit -c 0
PATH=/usr/pkg/bin:$PATH; export PATH
fails=0
ok() { echo "LAZYGIT: ok   $1"; }
bad() { echo "LAZYGIT: FAIL $1"; fails=$((fails+1)); }
is() { if [ "$2" = "$3" ]; then ok "$1: $2"; else bad "$1: got '$2', want '$3'"; fi; }

lazygit --version > /tmp/lgver.txt 2>&1
is "lazygit --version" "$(tr ',' '\n' < /tmp/lgver.txt | grep '^ *version=' | tr -d ' ')" "version=0.68.0"

export HOME=/tmp/lghome
rm -rf $HOME; mkdir -p $HOME/.config/lazygit
cat > $HOME/.config/lazygit/config.yml <<CFG
disableStartupPopups: true
update:
  method: never
gui:
  showRandomTip: false
CFG
git config --global user.name "MINIX Tester"
git config --global user.email tester@minix.invalid
R=/tmp/lgrepo; rm -rf $R; mkdir -p $R; cd $R
git init -q
printf 'first\n' > f.txt; git add f.txt; git commit -q -m "first commit"
printf 'second\n' >> f.txt; git commit -q -am "second commit"
printf 'local change\n' >> f.txt
is "repository" "$(git log --format=%s | tr '\n' '|')" "second commit|first commit|"
cd /

export XDG_RUNTIME_DIR=/tmp/xdg
rm -rf $XDG_RUNTIME_DIR /tmp/hypr; mkdir -m 700 $XDG_RUNTIME_DIR
mkdir -p $HOME/.config/hypr
export LANG=en_US.UTF-8
export WLR_RENDERER_ALLOW_SOFTWARE=1 WLR_DRM_NO_ATOMIC=1 \
	WLR_DRM_NO_MODIFIERS=1 WLR_DRM_DEVICES=/dev/drm0
CONF=$HOME/.config/hypr/hyprland.conf
LOG=/tmp/hyprland.out
cat > $CONF <<CFG
monitor=,preferred,auto,1
general {
    gaps_in = 4
    gaps_out = 8
    border_size = 3
    col.active_border = rgba(ffcc00ff)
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
bind = SUPER, Return, exec, /usr/pkg/bin/foot -D $R /usr/pkg/bin/lazygit > /tmp/foot1.log 2>&1
CFG
stop() {
	kill -$2 $1 2>/dev/null
	n=0
	while kill -0 $1 2>/dev/null && [ $n -lt 10 ]; do sleep 1; n=$((n+1)); done
	kill -0 $1 2>/dev/null && { echo "LAZYGIT: pid $1 ignored SIG$2, killing"; kill -9 $1; }
}
/usr/pkg/bin/Hyprland --i-am-really-stupid -c $CONF > $LOG 2>&1 &
H=$!
sock() { ls $XDG_RUNTIME_DIR 2>/dev/null | grep '^wayland-[0-9]*$' | head -1; }
i=0
while [ -z "$(sock)" ] && [ $i -lt 90 ] && kill -0 $H 2>/dev/null; do
	sleep 1; i=$((i+1))
done
[ -n "$(sock)" ] || { echo "LAZYGIT: no Hyprland socket"; tail -40 $LOG; exit 1; }
sleep 5
SIG=$(ls /tmp/hypr | head -1)
hc() { HYPRLAND_INSTANCE_SIGNATURE=$SIG /usr/pkg/bin/hyprctl "$@"; }
lgpid() { ps -axo pid,command | grep '[/]usr/pkg/bin/lazygit' | grep -v foot | awk '{print $1}' | head -1; }
step() { echo; echo HARNESS:INPUT:$1; sleep ${2:-4}; }

step openlg 2
i=0
while { ! hc clients 2>/dev/null | grep -q 'class: foot' || [ -z "$(lgpid)" ]; } &&
    [ $i -lt 60 ]; do sleep 1; i=$((i+1)); done
[ -n "$(lgpid)" ] && ok "lazygit runs in foot" || bad "lazygit runs in foot"
sleep 10	# first frame: git status, log, branches
step shotfiles
step stage 5
is "space staged the file" "$(cd $R && git diff --cached --name-only)" "f.txt"
step commit 8
is "c committed it" "$(cd $R && git log -1 --format=%s)" "lg"
is "index clean" "$(cd $R && git status --porcelain | wc -l | tr -d ' ')" "0"
step shotcommit
[ -n "$(lgpid)" ] && ok "lazygit alive after the commit" || bad "lazygit died"
step quit 2
i=0
while [ -n "$(lgpid)" ] && [ $i -lt 30 ]; do sleep 1; i=$((i+1)); done
[ -z "$(lgpid)" ] && ok "q quits lazygit" || bad "q quits lazygit"
i=0
while hc clients | grep -q 'class: foot' && [ $i -lt 10 ]; do sleep 1; i=$((i+1)); done
hc clients | grep -q 'class: foot' && bad "foot closed with lazygit" ||
    ok "foot closed with lazygit"

P=$(lgpid); [ -n "$P" ] && stop $P TERM
stop $H TERM
grep -v '^$' /tmp/foot1.log | head -20
grep -aE 'ERR|CRIT' $LOG | head -10
if [ $fails = 0 ]; then echo LAZYGIT-OK; else echo "LAZYGIT: $fails failed"; fi
