#!/bin/sh
# start-hyprland - the HyprMinix Hyprland session (package minix-desktop:
# /usr/pkg/bin/start-hyprland).
#
#   start-hyprland            start Hyprland on /dev/drm0 in the background
#   start-hyprland stop       stop it
#   start-hyprland status     is it running?
#   start-hyprland ctl ARGS   hyprctl ARGS for the running instance
#   start-hyprland enable | disable    (root) start at boot: hyprland=YES/NO
#                             in /etc/rc.conf, see /etc/rc.d/hyprland
#
# Root hands over to the desktop user ($HYPRLAND_USER, default "desk", made
# by the minix-desktop package; member of group operator for /dev/drm0 and
# /dev/input/event*) when that user exists; HYPRLAND_USER=root keeps root.
# Logs: /tmp/hyprland-<user>.out, /tmp/swaybg.log and /tmp/waybar.log.
# Config: ~/.config/hypr/hyprland.conf, written on first start.  The default
# session includes swaybg (desktop/wallpaper-minix.png) and Waybar (desktop/
# waybar.json + waybar.css), installed under /usr/pkg/share/minix-desktop.
#
# Keys (MOD = SUPER or ALT; ALT for when the host eats SUPER):
#   MOD+Return  kitty terminal       MOD+Q        close window
#   MOD+SHIFT+Return  foot terminal (light, starts at once)
#   MOD+B       NetSurf browser      MOD+W        web (cog, WPE WebKit)
#   MOD+F       fullscreen           MOD+V        toggle floating
#   MOD+arrows  move focus           MOD+1..4     workspace 1..4
#   MOD+SHIFT+1..4  move window to workspace     MOD+SHIFT+E  exit
#   MOD+left/right mouse drag: move/resize window
SELF=/usr/pkg/bin/start-hyprland
DUSER=${HYPRLAND_USER:-desk}

case "${1:-start}" in
enable|disable)
	[ "$(id -u)" = 0 ] || { echo "start-hyprland $1: must be root"; exit 1; }
	v=NO; [ "$1" = enable ] && v=YES
	grep -v '^hyprland=' /etc/rc.conf > /etc/rc.conf.new
	echo "hyprland=$v" >> /etc/rc.conf.new
	mv /etc/rc.conf.new /etc/rc.conf
	echo "hyprland=$v in /etc/rc.conf"
	exit 0 ;;
start|stop|status|ctl) ;;
*)	sed -n '2,24p' $0; exit 1 ;;
esac

if [ "$(id -u)" = 0 ] && [ "$DUSER" != root ] && id "$DUSER" > /dev/null 2>&1
then
	cmd=$SELF
	for a in "$@"; do cmd="$cmd '$a'"; done
	exec su -l "$DUSER" -c "$cmd"
fi

unset LD_LIBRARY_PATH	# would beat the ports' RPATH (base libgcc_s stub)
ulimit -c 0		# no core files of a crashed compositor
ME=$(id -un)
export XDG_RUNTIME_DIR=/tmp/xdg-$ME HOME=${HOME:-/root}
export LANG=en_US.UTF-8	# foot and friends need a UTF-8 LC_CTYPE
export WLR_RENDERER_ALLOW_SOFTWARE=1 WLR_DRM_NO_ATOMIC=1 \
	WLR_DRM_NO_MODIFIERS=1 WLR_DRM_DEVICES=/dev/drm0
LOG=/tmp/hyprland-$ME.out
CONF=$HOME/.config/hypr/hyprland.conf

running() { ps ax | grep '[/]usr/pkg/bin/Hyprland' | awk '{print $1}'; }

case "${1:-start}" in
stop)
	for p in $(running); do kill $p 2>/dev/null; done
	n=0
	while [ -n "$(running)" ] && [ $n -lt 15 ]; do sleep 1; n=$((n+1)); done
	[ -z "$(running)" ] || { echo "Hyprland still running"; exit 1; }
	exit 0 ;;
status)
	p=$(running)
	[ -n "$p" ] && { echo "Hyprland running (pid $p)"; exit 0; }
	echo "Hyprland not running"; exit 1 ;;
ctl)
	shift
	sig=$(ls -t /tmp/hypr 2>/dev/null | head -1)
	[ -n "$sig" ] || { echo "no Hyprland instance"; exit 1; }
	HYPRLAND_INSTANCE_SIGNATURE=$sig exec /usr/pkg/bin/hyprctl "$@" ;;
esac

[ -n "$(running)" ] && { echo "Hyprland already running (pid $(running))"; exit 1; }
for d in /dev/drm0 /dev/input/event0 /dev/input/event1; do
	[ -r $d ] && [ -w $d ] ||
	    { echo "$ME cannot open $d (not in group operator?)"; exit 1; }
done

rm -rf $XDG_RUNTIME_DIR; mkdir -m 700 $XDG_RUNTIME_DIR || exit 1
if [ ! -f $CONF ]; then
	mkdir -p $(dirname $CONF)
	{
	cat <<'CFG'
# Rendering is software (Mesa llvmpipe).  Rounding, shadows and animations
# keep 60 fps; blur only costs anything behind translucent windows.
monitor=,preferred,auto,1
# The mouse is PS/2 (relative); QEMU turns the host pointer's position
# into movements.  Without acceleration they map 1:1, and the pointer
# stays where the host's is (after one trip to a corner).  Comments only
# at the start of a line: Hyprland 0.22 fails on indented ones.
input {
    kb_layout = us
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
    rounding = 8
    blur = true
    blur_size = 6
    blur_passes = 1
    drop_shadow = true
    shadow_range = 12
    shadow_render_power = 3
    col.shadow = rgba(00000088)
}
animations {
    enabled = true
    animation = windows, 1, 4, default, popin 80%
    animation = fade, 1, 4, default
    animation = workspaces, 1, 4, default, slide
}
misc {
    disable_hyprland_logo = true
    disable_splash_rendering = true
}
exec-once = /usr/pkg/bin/swaybg -i /usr/pkg/share/minix-desktop/wallpaper-minix.png -m fill > /tmp/swaybg.log 2>&1
exec-once = /usr/pkg/bin/waybar -c /usr/pkg/share/minix-desktop/waybar.json -s /usr/pkg/share/minix-desktop/waybar.css > /tmp/waybar.log 2>&1
# The bar's Power button opens this small window (power-menu).
windowrule = float,^(power-menu)$
windowrule = center,^(power-menu)$
CFG
	for m in SUPER ALT; do
		cat <<CFG
bind = $m, Return, exec, /usr/pkg/bin/kitty > /tmp/kitty-$ME.log 2>&1
bind = $m SHIFT, Return, exec, /usr/pkg/bin/foot > /tmp/foot-$ME.log 2>&1
bind = $m, B, exec, /usr/pkg/bin/netsurf-fb -f wl > /tmp/netsurf-$ME.log 2>&1
bind = $m, W, exec, /usr/pkg/bin/web
bind = $m, Q, killactive,
bind = $m SHIFT, E, exit,
bind = $m, F, fullscreen, 0
bind = $m, V, togglefloating,
bind = $m, left, movefocus, l
bind = $m, right, movefocus, r
bind = $m, up, movefocus, u
bind = $m, down, movefocus, d
bindm = $m, mouse:272, movewindow
bindm = $m, mouse:273, resizewindow
CFG
		for n in 1 2 3 4; do
			echo "bind = $m, $n, workspace, $n"
			echo "bind = $m SHIFT, $n, movetoworkspace, $n"
		done
	done
	} > $CONF
	echo "wrote default config $CONF"
else
	# Upgrade the previous bundled wallpaper without changing custom paths.
	if grep -q '^exec-once = /usr/pkg/bin/swaybg -i /usr/pkg/share/minix-desktop/wallpaper[.]png -m fill' "$CONF"; then
		sed 's@^exec-once = /usr/pkg/bin/swaybg -i /usr/pkg/share/minix-desktop/wallpaper[.]png -m fill@exec-once = /usr/pkg/bin/swaybg -i /usr/pkg/share/minix-desktop/wallpaper-minix.png -m fill@' "$CONF" > "$CONF.new" &&
		    mv "$CONF.new" "$CONF"
	fi
	# Upgrade configurations written for softpipe (effects all off) to the
	# llvmpipe defaults above; edited decoration/animations blocks stay.
	if grep -q '^# Software rendering (Mesa softpipe): keep animations' "$CONF"; then
		awk '
		/^# Software rendering \(Mesa softpipe\)/ {
			print "# Rendering is software (Mesa llvmpipe).  Rounding, shadows and animations"
			print "# keep 60 fps; blur only costs anything behind translucent windows."
			getline; next
		}
		/^decoration \{$/ { blk = "d"; buf = $0 "\n"; next }
		/^animations \{$/ { blk = "a"; buf = $0 "\n"; next }
		blk != "" {
			buf = buf $0 "\n"
			if ($0 != "}") next
			if (blk == "d" && buf == "decoration {\n    rounding = 0\n    blur = false\n    drop_shadow = false\n}\n")
				printf "decoration {\n    rounding = 8\n    blur = true\n    blur_size = 6\n    blur_passes = 1\n    drop_shadow = true\n    shadow_range = 12\n    shadow_render_power = 3\n    col.shadow = rgba(00000088)\n}\n"
			else if (blk == "a" && buf == "animations {\n    enabled = false\n}\n")
				printf "animations {\n    enabled = true\n    animation = windows, 1, 4, default, popin 80%%\n    animation = fade, 1, 4, default\n    animation = workspaces, 1, 4, default, slide\n}\n"
			else
				printf "%s", buf
			blk = ""; next
		}
		{ print }' "$CONF" > "$CONF.new" && mv "$CONF.new" "$CONF"
	fi
	# Upgrade the bundled input block (pointer acceleration on, so the
	# pointer drifted from the host's under QEMU) to the one above; an
	# edited block stays.
	if grep -q '^input {$' "$CONF" && ! grep -q 'accel_profile' "$CONF"; then
		awk '
		/^input \{$/ { blk = 1; buf = $0 "\n"; next }
		blk {
			buf = buf $0 "\n"
			if ($0 != "}") next
			if (buf == "input {\n    kb_layout = us\n    follow_mouse = 1\n}\n")
				printf "# The mouse is PS/2 (relative): no acceleration, so it maps 1:1\n# to the host pointer under QEMU.\ninput {\n    kb_layout = us\n    follow_mouse = 1\n    accel_profile = flat\n    sensitivity = 0\n}\n"
			else
				printf "%s", buf
			blk = 0; next
		}
		{ print }' "$CONF" > "$CONF.new" && mv "$CONF.new" "$CONF"
	fi
	# Upgrade configurations created before the desktop shell was added.
	grep -q '^exec-once = /usr/pkg/bin/swaybg ' $CONF ||
	    echo 'exec-once = /usr/pkg/bin/swaybg -i /usr/pkg/share/minix-desktop/wallpaper-minix.png -m fill > /tmp/swaybg.log 2>&1' >> $CONF
	grep -q '^exec-once = /usr/pkg/bin/waybar ' $CONF ||
	    echo 'exec-once = /usr/pkg/bin/waybar -c /usr/pkg/share/minix-desktop/waybar.json -s /usr/pkg/share/minix-desktop/waybar.css > /tmp/waybar.log 2>&1' >> $CONF
	# ... and before the web browser: MOD+W, where MOD+B is still the
	# bundled NetSurf binding and W is free.
	for m in SUPER ALT; do
		grep -q "^bind = $m, B, exec, /usr/pkg/bin/netsurf-fb " $CONF &&
		    ! grep -q "^bind = $m, W," $CONF &&
		    echo "bind = $m, W, exec, /usr/pkg/bin/web" >> $CONF
	done
	# ... and before kitty was the terminal: the bundled foot binding of
	# MOD+Return becomes kitty, foot moves to MOD+SHIFT+Return (when free).
	for m in SUPER ALT; do
		if grep -q "^bind = $m, Return, exec, /usr/pkg/bin/foot > /tmp/foot-\$ME.log 2>&1\$" $CONF ||
		    grep -q "^bind = $m, Return, exec, /usr/pkg/bin/foot > /tmp/foot-$ME.log 2>&1\$" $CONF; then
			sed "s@^bind = $m, Return, exec, /usr/pkg/bin/foot > /tmp/foot-.*\$@bind = $m, Return, exec, /usr/pkg/bin/kitty > /tmp/kitty-$ME.log 2>\&1@" $CONF > $CONF.new &&
			    mv $CONF.new $CONF
			grep -q "^bind = $m SHIFT, Return," $CONF ||
			    echo "bind = $m SHIFT, Return, exec, /usr/pkg/bin/foot > /tmp/foot-$ME.log 2>&1" >> $CONF
		fi
	done
	# ... and before the bar's Power button: float its window.
	grep -q '^windowrule = float,^(power-menu)\$' $CONF || {
		echo 'windowrule = float,^(power-menu)$'
		echo 'windowrule = center,^(power-menu)$'
	} >> $CONF
fi

flags=; [ "$(id -u)" = 0 ] && flags=--i-am-really-stupid
cd $HOME
/usr/pkg/bin/Hyprland $flags -c $CONF > $LOG 2>&1 < /dev/null &
H=$!
i=0
while ! ls $XDG_RUNTIME_DIR 2>/dev/null | grep -q '^wayland-[0-9]*$' &&
    [ $i -lt 60 ] && kill -0 $H 2>/dev/null; do
	sleep 1; i=$((i+1))
done
if kill -0 $H 2>/dev/null; then
	echo "Hyprland running as $ME (pid $H, log $LOG). SUPER/ALT+Return opens foot."
	echo "hyprctl: start-hyprland ctl clients"
else
	echo "Hyprland exited; last log lines:"; tail -30 $LOG; exit 1
fi
