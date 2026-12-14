#!/bin/sh
# test-desktop.sh - Phase 9 gate: the desktop image (run-hyprland.sh
# prepare: base image + /usr/pkg + desktop/ session files) boots and
#  1. Hyprland is up after boot (rc.d/hyprland, hyprland=YES from the
#     minix-desktop package) as "desk", rc.d stop ends it; then
#     `start-hyprland` runs Hyprland as the unprivileged user "desk",
#     SUPER+Return opens foot (UTF-8 locale), typed text runs in its shell,
#     a crashing client leaves no core file (needs RLIMIT_CORE in PM, OS
#     change 44), SUPER+W opens the web browser (cog): typed address,
#     Ctrl+L, back, close; status/ctl/stop work (tests/desktop/desktop.sh
#     session);
#  2. after `start-hyprland disable` the next boot comes up without it,
#     checked on a scratch copy of the image.
# Screendumps: tests/last-desktop.ppm, tests/last-desktop-boot.ppm,
# tests/last-desktop-web.ppm (with -amd64 on amd64).
# IMAGE=<path> overrides the BASE image.  NOPREPARE=1 reuses
# build/desktop/minix-desktop.img (under build/amd64/ with ARCH=amd64).
# amd64 (LP64) is the default; ARCH=i386 selects the 32-bit rootfs and guest.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
REPO="$HERE/../minix"
ARCH=${ARCH:-amd64}
case "$ARCH" in
	i386)
		WORK="$HERE/build/test-desktop"
		IMG="$HERE/build/desktop/minix-desktop.img"
		BOOTDIR=$HERE/../obj.docker.i386/destdir.i386/boot/minix/.temp
		LOG="$HERE/tests/last-desktop-gate.log"
		SHOT="$HERE/tests/last-desktop.ppm"
		SHOT2="$HERE/tests/last-desktop-boot.ppm"
		SHOTW="$HERE/tests/last-desktop-web.ppm"
		SHOTP="$HERE/tests/last-desktop-power.ppm"
		MEM=${MEM:-768}
		;;
	amd64)
		WORK="$HERE/build/amd64/test-desktop"
		IMG="$HERE/build/amd64/desktop/minix-desktop.img"
		BOOTDIR=$HERE/../obj.docker.amd64/destdir.amd64/boot/minix/.temp
		LOG="$HERE/tests/last-desktop-gate-amd64.log"
		SHOT="$HERE/tests/last-desktop-amd64.ppm"
		SHOT2="$HERE/tests/last-desktop-boot-amd64.ppm"
		SHOTW="$HERE/tests/last-desktop-web-amd64.ppm"
		SHOTP="$HERE/tests/last-desktop-power-amd64.ppm"
		MEM=${MEM:-1024}
		;;
	*) echo "test-desktop: unsupported ARCH=$ARCH" >&2; exit 1 ;;
esac

[ -n "${NOPREPARE:-}" ] && [ -f "$IMG" ] || ARCH="$ARCH" "$HERE/run-hyprland.sh" prepare
rm -rf "$WORK"; mkdir -p "$WORK/payload/scripts"
cp "$HERE/tests/desktop/"*.sh "$WORK/payload/scripts/"
rm -f "$SHOT" "$SHOT2" "$SHOTW" "$SHOTP" "$LOG"
TYPE="sendkey t; sendkey o; sendkey u; sendkey c; sendkey h; sendkey spc"
TYPE="$TYPE; sendkey slash; sendkey t; sendkey m; sendkey p; sendkey slash"
TYPE="$TYPE; sendkey d; sendkey e; sendkey s; sendkey k; sendkey o; sendkey k"
TYPE="$TYPE; sendkey ret"
TYPEF=$(echo "$TYPE" | sed 's/sendkey d; sendkey e; sendkey s; sendkey k/sendkey f; sendkey o; sendkey o; sendkey t/')
# The bar's Power button: pointer into the top right corner (flat
# acceleration: QEMU's movements map 1:1, the corner clamps), then 30
# pixels left and 16 down onto the button; click.
POWER="mouse_move 800 -800; mouse_move 800 -800; mouse_move -30 16"
POWER="$POWER; mouse_button 1; mouse_button 0"
WEB="sendkey slash; sendkey e; sendkey t; sendkey c; sendkey slash"
WEB="$WEB; sendkey m; sendkey o; sendkey t; sendkey d; sendkey ret"
rc=0
boot() {	# <log suffix> <image> <harness args...>
	l=$1 i=$2; shift 2
	"$REPO/releasetools/x86_qemu.py" --arch "$ARCH" --image "$i" --bootdir "$BOOTDIR" \
		--payload "$WORK/payload" --net --timeout 900 --mem "$MEM" "$@" \
		--expect 'HARNESS:DONE:0' --log "$WORK/$l.log" > /dev/null || rc=1
	cat "$WORK/$l.log" >> "$LOG"
}
boot session "$IMG" \
	--input "openterm=sendkey meta_l-ret" --input "typecmd=$TYPE" \
	--input "shot=screendump $SHOT" --input "shot2=screendump $SHOT2" \
	--input "openfoot=sendkey meta_l-shift-ret" --input "typefoot=$TYPEF" \
	--input "power=$POWER" --input "shotpower=screendump $SHOTP" \
	--input "cancel=sendkey c" \
	--input "openweb=sendkey meta_l-w" --input "typeweb=$WEB" \
	--input "ctrll=sendkey ctrl-l" --input "back=sendkey ctrl-bracket_left" \
	--input "closeweb=sendkey ctrl-w" --input "shotweb=screendump $SHOTW" \
	--cmd 'sh /mnt/scripts/desktop.sh session' --expect DESKTOP-SESSION-OK

cp --sparse=always "$IMG" "$WORK/disabled.img"
boot disable "$WORK/disabled.img" --persist \
	--cmd 'sh /mnt/scripts/desktop.sh disable' --expect DESKTOP-DISABLE-OK
boot disabled "$WORK/disabled.img" \
	--cmd 'sh /mnt/scripts/desktop.sh disabled' --expect DESKTOP-DISABLED-OK
rm -f "$WORK/disabled.img"
grep -a '^DESKTOP' "$LOG" | tr -d '\r'
# The web screendump (after Ctrl+L): the start page's background fills
# the browser's tile, a quarter of the screen (beside kitty and foot).
# A view that stopped drawing is white.
if [ -f "$SHOTW" ]; then
	s=$(python3 - "$SHOTW" <<'PY'
import sys
d = open(sys.argv[1], 'rb').read()
p = d.split(None, 4)            # P6 w h max data
w, h, px = int(p[1]), int(p[2]), p[4]
n = sum(1 for i in range(0, w * h * 3, 3 * 7)
        if abs(px[i] - 0x1d) < 5 and abs(px[i+1] - 0x23) < 5 and abs(px[i+2] - 0x30) < 5)
print(int(100 * n * 7 / (w * h)))
PY
)
	if [ "$s" -ge 12 ] && [ "$s" -le 60 ]; then echo "DESKTOP: ok   web start page drawn: $s%"
	else echo "DESKTOP: FAIL web start page drawn: $s% (want 12..60%)"; rc=1; fi
else
	echo "DESKTOP: FAIL web: no screendump"; rc=1
fi
exit $rc
