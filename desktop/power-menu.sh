#!/bin/sh
# power-menu - the Power button of the bar (package minix-desktop:
# /usr/pkg/bin/power-menu).  Opens a small floating terminal (foot,
# app-id power-menu; the session's window rules float and center it) that
# asks what to do: power off, restart, end the session, or cancel.  The
# question doubles as a confirmation, so a stray click does nothing.
#
# Power off and restart run as root through su: no password while root
# has none (the image's default), else su asks for it in the window.
# Ending the session leaves Hyprland (the text console comes back).
if [ "${1:-}" != --in-window ]; then
	unset LD_LIBRARY_PATH	# would beat the ports' RPATH
	exec /usr/pkg/bin/foot --app-id=power-menu --window-size-chars=46x10 \
	    /usr/pkg/bin/power-menu --in-window > /dev/null 2>&1
fi

key() {	# one key press, no Return needed
	old=$(stty -g)
	stty -icanon -echo min 1 time 0
	k=$(dd bs=1 count=1 2> /dev/null)
	stty "$old"
	printf '%s' "$k"
}
as_root() {	# <command>: run it as root, or tell why not
	printf '\033[?25h'	# cursor back, for su's password prompt
	[ "$(id -u)" = 0 ] && exec "$1"
	su root -c "$1" && exit 0
	echo
	echo "  Not allowed (root's password, or not in group wheel)."
	sleep 4
	exit 1
}

clear
printf '\033[?25l'	# no cursor: nothing is typed here
cat <<'EOF'

   HyprMinix

     p   Power off
     r   Restart
     e   End the session (text console)

     any other key   Cancel
EOF
case "$(key)" in
p|P)	echo; echo "   Powering off ..."; as_root /sbin/poweroff ;;
r|R)	echo; echo "   Restarting ..."; as_root /sbin/reboot ;;
e|E)	exec /usr/pkg/bin/hyprctl dispatch exit > /dev/null ;;
esac
exit 0
