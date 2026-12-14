#!/bin/sh
# desktop.sh - Phase 9 gate, run as root in the booted desktop image
# (run-hyprland.sh prepare).  Modes:
#   session    Hyprland must already run after boot (rc.d/hyprland), as
#              desk (HARNESS:INPUT:shot2); rc.d stop ends it.  Then
#              start-hyprland (must run Hyprland as the user "desk"), the
#              harness presses SUPER+Return (HARNESS:INPUT:openterm) and
#              types "touch /tmp/deskok" into kitty (HARNESS:INPUT:typecmd),
#              SUPER+SHIFT+Return (openfoot) and "touch /tmp/footok" into
#              foot (typefoot); checks the files' owner, foot's UTF-8
#              locale, start-hyprland ctl/status/stop, and that a crashing
#              client of the session leaves no core file.  The bar's Power
#              button (HARNESS:INPUT:power: pointer to the top right corner,
#              onto the button, click) opens the floating power menu; a key
#              (cancel) closes it and nothing else happens.  SUPER+W (openweb) opens the web
#              browser (cog) on the start page; a path typed into its
#              address field (typeweb) opens, Ctrl+L (ctrll) brings the
#              start page back with that address, Ctrl+[ (back) returns,
#              Ctrl+W (closeweb) quits.  Prints DESKTOP-SESSION-OK.
#   disable    start-hyprland disable (the gate boots this image again)
#   disabled   after such a boot: Hyprland must not run.  Prints
#              DESKTOP-DISABLED-OK.
S=/usr/pkg/bin/start-hyprland
fails=0
ok() { echo "DESKTOP: ok   $1"; }
bad() { echo "DESKTOP: FAIL $1"; fails=$((fails+1)); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
owner() { ps -axo user,command | grep "$1" | grep -v grep | awk '{print $1}' | head -1; }
waitfor() {	# <seconds> <condition>
	i=0
	while ! eval "$2" && [ $i -lt $1 ]; do sleep 1; i=$((i+1)); done
	eval "$2"
}

case "$1" in
disable)
	$S disable && grep '^hyprland=NO' /etc/rc.conf && sync &&
	    echo DESKTOP-DISABLE-OK
	exit ;;
disabled)
	sleep 10	# rc is done before the login prompt; be sure anyway
	check "not started at boot" "! $S status > /dev/null"
	check "no Hyprland process" '[ -z "$(owner /usr/pkg/bin/Hyprland)" ]'
	check "enable again" "$S enable > /dev/null && grep -q '^hyprland=YES' /etc/rc.conf"
	echo "DESKTOP: fails=$fails"
	[ $fails = 0 ] && echo DESKTOP-DISABLED-OK
	exit ;;
session) ;;
*)	echo "usage: desktop.sh session|disable|disabled"; exit 1 ;;
esac

check "desktop user in group operator" 'id desk | grep -q "groups=.*0("'
check "desktop user can su to root" '[ "$(su -l desk -c "su root -c \"id -u\"" < /dev/null)" = 0 ]'
check "rc.d script installed, on by default" \
	'[ -x /etc/rc.d/hyprland ] && grep -q "^hyprland=YES" /etc/rc.conf'
check "Hyprland started at boot" "waitfor 60 '$S status > /dev/null'"
check "it runs as desk" '[ "$(owner /usr/pkg/bin/Hyprland)" = desk ]'
check "wayland socket" "waitfor 30 'ls /tmp/xdg-desk/wayland-1 > /dev/null 2>&1'"
sleep 5
check "monitor Virtual-1" "$S ctl monitors | grep -q Virtual-1"
echo; echo HARNESS:INPUT:shot2; sleep 4
check "rc.d stop" "/etc/rc.d/hyprland stop && ! $S status > /dev/null"
check "network up at boot (DHCP on em0)" \
	"waitfor 30 'ifconfig em0 2>/dev/null | grep -q \"inet 10\\.0\\.2\\.\"'"
check "git and curl for the desktop user" \
	'su -l desk -c "git --version && curl --version" > /dev/null'
$S; check "start-hyprland" "[ $? = 0 ]"
check "status" "$S status"
check "Hyprland runs as desk" '[ "$(owner /usr/pkg/bin/Hyprland)" = desk ]'
check "second start refused" "! $S > /dev/null"
sleep 5
check "ctl monitors" "$S ctl monitors | grep -q Virtual-1"
check "pointer acceleration off (1:1 with QEMU's pointer)" \
    "$S ctl getoption input:accel_profile | grep -q flat"
# The default config's effects (llvmpipe) are in force.
for o in decoration:rounding=8 decoration:drop_shadow=1 decoration:blur=1 \
    animations:enabled=1; do
	check "option ${o%=*} = ${o#*=}" \
	    "$S ctl getoption ${o%=*} | grep -q 'int: ${o#*=}\$'"
done

echo; echo HARNESS:INPUT:openterm
check "SUPER+Return opens kitty" "waitfor 90 '$S ctl clients | grep -q \"class: kitty\"'"
check "kitty runs as desk" '[ "$(owner /usr/pkg/bin/kitty)" = desk ]'
sleep 10	# kitty's first frame and shell prompt
echo; echo HARNESS:INPUT:typecmd
check "typed command ran in kitty" "waitfor 30 '[ -f /tmp/deskok ]'"
check "as desk" '[ "$(ls -l /tmp/deskok | awk "{print \$3}")" = desk ]'
echo; echo HARNESS:INPUT:openfoot
check "SUPER+SHIFT+Return opens foot" "waitfor 60 '$S ctl clients | grep -q \"class: foot\"'"
check "foot runs as desk" '[ "$(owner /usr/pkg/bin/foot)" = desk ]'
sleep 5	# shell prompt
echo; echo HARNESS:INPUT:typefoot
check "typed command ran in foot" "waitfor 30 '[ -f /tmp/footok ]'"
check "foot found a UTF-8 locale" '! grep -q "not a UTF-8 locale" /tmp/foot-desk.log'
sleep 2
echo; echo HARNESS:INPUT:shot; sleep 4

# The bar's Power button: a menu window, floating; another key cancels.
menu() { $S ctl clients | awk 'BEGIN { RS = "" } /class: power-menu/'; }
echo; echo HARNESS:INPUT:power
check "Power button opens the power menu" "waitfor 30 '[ -n \"\$(menu)\" ]'"
check "the menu floats" 'menu | grep -q "floating: 1"'
sleep 3
echo; echo HARNESS:INPUT:shotpower; sleep 4
echo; echo HARNESS:INPUT:cancel
check "a key cancels it" "waitfor 15 '[ -z \"\$(menu)\" ]'"
check "the session goes on" "$S status > /dev/null"

# The web browser (cog): its log tells which pages loaded.
W=/tmp/web-desk.log
loads() { grep -c "<$1> Loaded successfully" $W 2>/dev/null; }
START=file:///usr/pkg/share/minix-desktop/start.html
echo; echo HARNESS:INPUT:openweb
check "SUPER+W opens the web browser" "waitfor 90 '$S ctl clients | grep -q \"class: .*[Cc]og\"'"
check "cog runs as desk" '[ "$(owner /usr/pkg/bin/cog)" = desk ]'
check "start page loaded" "waitfor 90 '[ \"\$(loads $START)\" -ge 1 ]'"
sleep 5
echo; echo HARNESS:INPUT:typeweb
check "typed path opened (file:///etc/motd)" "waitfor 60 '[ \"\$(loads file:///etc/motd)\" -ge 1 ]'"
sleep 3
echo; echo HARNESS:INPUT:ctrll
check "Ctrl+L: start page with the address" \
    "waitfor 60 '[ \"\$(loads $START?u=file%3A%2F%2F%2Fetc%2Fmotd)\" -ge 1 ]'"
sleep 3
echo; echo HARNESS:INPUT:shotweb; sleep 4
echo; echo HARNESS:INPUT:back
check "Ctrl+[: back to file:///etc/motd" "waitfor 60 '[ \"\$(loads file:///etc/motd)\" -ge 2 ]'"
sleep 2
echo; echo HARNESS:INPUT:closeweb
check "Ctrl+W closes it" "waitfor 30 '[ -z \"\$(owner /usr/pkg/bin/cog)\" ]'"

# A client that dies of SIGSEGV inside the session (ulimit -c 0 is
# inherited from start-hyprland): no core file anywhere it could land.
F=$(ps ax | grep '[/]usr/pkg/bin/foot' | awk '{print $1}' | head -1)
[ -n "$F" ] && kill -SEGV $F
sleep 3
check "crashed client left no core file" \
	'[ -z "$(ls /home/desk/core.* /tmp/core.* /core.* 2>/dev/null)" ]'
check "Hyprland survived it" "$S status > /dev/null"
check "stop" "$S stop && ! $S status > /dev/null"
check "no core files after stop" '[ -z "$(ls /home/desk/core.* 2>/dev/null)" ]'
echo "== kitty log"; grep -v '^$' /tmp/kitty-desk.log | head -20
echo "== foot log"; grep -v '^$' /tmp/foot-desk.log | head -20
echo "== web log"; grep -v '^$' $W | cut -c1-160 | head -20
echo "== Hyprland log (errors)"; grep -aE 'ERR|CRIT' /tmp/hyprland-desk.out | head -20
echo "DESKTOP: fails=$fails"
[ $fails = 0 ] && echo DESKTOP-SESSION-OK
