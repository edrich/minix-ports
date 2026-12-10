#!/bin/sh
# tig.sh - Phase 11 gate, run in the guest by test-tig.sh: tig (text-mode
# git interface) from the ports, in foot under Hyprland, driven through
# QEMU's keyboard.
#   main view   SUPER+Return opens "foot -D repo tig": commit list
#               (shotmain); j Return opens the diff of the commit on the
#               second line (shotdiff); q q quits; tig and foot must be
#               gone.
#   status view SUPER+T opens "foot -D repo tig status" with one modified
#               file; /f.txt Return selects it (the cursor starts on the
#               "On branch" line), u stages it (must show in git's index);
#               q quits.
# Prints TIG-OK.
unset LD_LIBRARY_PATH
ulimit -c 0
PATH=/usr/pkg/bin:$PATH; export PATH
fails=0
ok() { echo "TIG: ok   $1"; }
bad() { echo "TIG: FAIL $1"; fails=$((fails+1)); }
is() { if [ "$2" = "$3" ]; then ok "$1: $2"; else bad "$1: got '$2', want '$3'"; fi; }

tig --version > /tmp/tigver.txt 2>&1
is "tig --version" "$(head -1 /tmp/tigver.txt)" "tig version 2.6.1"

export HOME=/tmp/tighome
rm -rf $HOME; mkdir -p $HOME
git config --global user.name "MINIX Tester"
git config --global user.email tester@minix.invalid
R=/tmp/tigrepo; rm -rf $R; mkdir -p $R; cd $R
git init -q
printf 'first\n' > f.txt; git add f.txt; git commit -q -m "first commit"
printf 'second\n' >> f.txt; git commit -q -am "second commit"
printf 'grüße\n' > u.txt; git add u.txt; git commit -q -m "third commit: UTF-8"
printf 'local change\n' >> f.txt
is "repository" "$(git log --format=%s | tr '\n' '|')" "third commit: UTF-8|second commit|first commit|"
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
bind = SUPER, Return, exec, /usr/pkg/bin/foot -D $R /usr/pkg/bin/tig > /tmp/foot1.log 2>&1
bind = SUPER, T, exec, /usr/pkg/bin/foot -D $R /usr/pkg/bin/tig status > /tmp/foot2.log 2>&1
CFG
stop() {
	kill -$2 $1 2>/dev/null
	n=0
	while kill -0 $1 2>/dev/null && [ $n -lt 10 ]; do sleep 1; n=$((n+1)); done
	kill -0 $1 2>/dev/null && { echo "TIG: pid $1 ignored SIG$2, killing"; kill -9 $1; }
}
/usr/pkg/bin/Hyprland --i-am-really-stupid -c $CONF > $LOG 2>&1 &
H=$!
sock() { ls $XDG_RUNTIME_DIR 2>/dev/null | grep '^wayland-[0-9]*$' | head -1; }
i=0
while [ -z "$(sock)" ] && [ $i -lt 90 ] && kill -0 $H 2>/dev/null; do
	sleep 1; i=$((i+1))
done
[ -n "$(sock)" ] || { echo "TIG: no Hyprland socket"; tail -40 $LOG; exit 1; }
sleep 5
SIG=$(ls /tmp/hypr | head -1)
hc() { HYPRLAND_INSTANCE_SIGNATURE=$SIG /usr/pkg/bin/hyprctl "$@"; }
tigpid() { ps -axo pid,command | grep '[/]usr/pkg/bin/tig' | grep -v foot | awk '{print $1}' | head -1; }
step() { echo; echo HARNESS:INPUT:$1; sleep ${2:-4}; }
waittig() {	# <what>
	i=0
	while { ! hc clients 2>/dev/null | grep -q 'class: foot' || [ -z "$(tigpid)" ]; } &&
	    [ $i -lt 60 ]; do sleep 1; i=$((i+1)); done
	[ -n "$(tigpid)" ] && ok "tig runs in foot ($1)" || bad "tig runs in foot ($1)"
	sleep 6
}
waitgone() {	# <what>
	i=0
	while [ -n "$(tigpid)" ] && [ $i -lt 30 ]; do sleep 1; i=$((i+1)); done
	[ -z "$(tigpid)" ] && ok "q quits tig ($1)" || bad "q quits tig ($1)"
	i=0
	while hc clients | grep -q 'class: foot' && [ $i -lt 10 ]; do sleep 1; i=$((i+1)); done
	hc clients | grep -q 'class: foot' && bad "foot closed with tig ($1)" ||
	    ok "foot closed with tig ($1)"
}

step openmain 2
waittig "main view"
step shotmain
step todiff 6
step shotdiff
[ -n "$(tigpid)" ] && ok "tig alive after opening a diff" || bad "tig died opening a diff"
step quit2
waitgone "main view"

step openstatus 2
waittig "status view"
step stage 6
step shotstatus
is "u staged the file" "$(cd $R && git diff --cached --name-only)" "f.txt"
step quit1
waitgone "status view"

alive=0; kill -0 $H 2>/dev/null && alive=1
is "Hyprland alive" $alive 1
T=$(tigpid); [ -n "$T" ] && stop $T TERM
F=$(ps ax | grep '[/]usr/pkg/bin/foot' | awk '{print $1}' | head -1)
[ -n "$F" ] && stop $F TERM
stop $H TERM
echo "== foot logs"; cat /tmp/foot1.log /tmp/foot2.log 2>/dev/null | grep -v '^$' | head -20
echo "TIG: fails=$fails"
[ $fails = 0 ] && echo TIG-OK
