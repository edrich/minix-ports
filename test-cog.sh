#!/bin/sh
# test-cog.sh - Phase 13.6 gate: the cog browser (WPE WebKit) under
# Hyprland (tests/cog/cog.sh): a local page, navigation by a mouse click on
# a link, text typed into a page's input field (its script then opens page C), a
# compositor-driven resize, close.  The guest checks cog's load log and
# hyprctl; this script checks the screendumps
# (tests/last-cog-{a,b,c,r}.ppm) for the pages' background colours.
# IMAGE=<path> overrides the image.
# amd64 (LP64) is the default; ARCH=i386 selects the 32-bit rootfs and guest.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
REPO="$HERE/../minix"
ARCH=${ARCH:-amd64}
case "$ARCH" in
	i386)
		WORK="$HERE/build/test-cog"
		SHOT="$HERE/tests/last-cog"
		LOG="$HERE/tests/last-cog-gate.log"
		MEM=${MEM:-1024}
		;;
	amd64)
		WORK="$HERE/build/amd64/test-cog"
		SHOT="$HERE/tests/last-cog-amd64"
		LOG="$HERE/tests/last-cog-gate-amd64.log"
		MEM=${MEM:-2048}
		;;
	*) echo "test-cog: unsupported ARCH=$ARCH" >&2; exit 1 ;;
esac
rm -rf "$WORK"
mkdir -p "$WORK/payload/cw"
ARCH="$ARCH" "$HERE/stage-payload.sh" "$WORK/payload"
cp "$HERE/tests/cog/cog.sh" "$WORK/payload/scripts/"
rm -f "$SHOT"-*.ppm

C="$WORK/payload/cw"
cat > "$C/a.html" <<'HTML'
<!DOCTYPE html>
<html><head><title>Cog A</title>
<style>
html, body { margin: 0; height: 100%; }
a { display: block; height: 100%; background: #00c000; color: #ffffff;
    font: 28px sans-serif; text-decoration: none; padding: 24px; box-sizing: border-box; }
</style></head>
<body><a href="b.html">WPE WebKit (cog) on MINIX: click anywhere</a></body></html>
HTML
cat > "$C/b.html" <<'HTML'
<!DOCTYPE html>
<html><head><title>Cog B</title>
<style>
html, body { margin: 0; height: 100%; background: #0000c0; color: #ffffff;
    font: 28px sans-serif; }
div { padding: 24px; }
input { font: 28px monospace; }
</style>
<script>
window.addEventListener('load', () => {
	const i = document.getElementById('i');
	i.focus();
	i.addEventListener('input', () => {
		if (i.value === 'minix')
			location.href = 'c.html';
	});
});
</script></head>
<body><div>Type here: <input id="i" size="12"></div></body></html>
HTML
cat > "$C/c.html" <<'HTML'
<!DOCTYPE html>
<html><head><title>Cog C</title>
<style>
html, body { margin: 0; height: 100%; background: #e0e000; color: #000000;
    font: 28px sans-serif; }
div { padding: 24px; }
</style></head>
<body><div>Reached by typing "minix" on page B.</div></body></html>
HTML

# monitor commands: pointer moves in steps of at most 50 counts
move() {
	awk -v dx="$1" -v dy="$2" 'BEGIN {
		ax = dx < 0 ? -dx : dx; ay = dy < 0 ? -dy : dy
		n = int(((ax > ay ? ax : ay) + 49) / 50); if (n < 1) n = 1
		px = 0; py = 0
		for (i = 1; i <= n; i++) {
			x = int(dx * i / n); y = int(dy * i / n)
			printf "mouse_move %d %d; sleep 0.05; ", x - px, y - py
			px = x; py = y
		}
	}'
}
rc=0
"$REPO/releasetools/x86_qemu.py" --arch "$ARCH" ${IMAGE:+--image "$IMAGE"} \
	--payload "$WORK/payload" --timeout 2400 --mem "$MEM" \
	--input "home=$(move -1400 -1400)" \
	--input "tolink=$(move 400 300)" \
	--input "click=mouse_button 1; sleep 0.2; mouse_button 0" \
	--input "typed=sendkey m; sendkey i; sendkey n; sendkey i; sendkey x" \
	--input "shota=screendump $SHOT-a.ppm" \
	--input "shotb=screendump $SHOT-b.ppm" \
	--input "shotc=screendump $SHOT-c.ppm" \
	--input "shotr=screendump $SHOT-r.ppm" \
	--cmd '(cd /mnt/pkg && tar cf - .) | (cd /usr/pkg && tar xpf -) && echo installed' \
	--cmd 'sh /mnt/scripts/cog.sh' \
	--expect 'COG-OK' \
	--expect 'HARNESS:DONE:0' \
	--log "$LOG" > /dev/null || rc=$?
grep -a '^COG' "$LOG" | tr -d '\r'

# Screendumps: share of pixels close to a colour (PPM P6, 8 bit).
share() {	# <file> <r> <g> <b>
	python3 - "$@" <<'PY'
import sys
f, r, g, b = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
d = open(f, 'rb').read()
p = d.split(None, 4)            # P6 w h max data
w, h, px = int(p[1]), int(p[2]), p[4]
n = sum(1 for i in range(0, w * h * 3, 3 * 7)   # every 7th pixel
        if abs(px[i] - r) < 24 and abs(px[i+1] - g) < 24 and abs(px[i+2] - b) < 24)
print(int(100 * n * 7 / (w * h)))
PY
}
pix() {		# <name> <file> <r> <g> <b> <min %> [<max %>]
	if [ ! -f "$2" ]; then echo "COG: FAIL $1: no screendump"; rc=1; return; fi
	s=$(share "$2" "$3" "$4" "$5")
	if [ "$s" -ge "$6" ] && [ "$s" -le "${7:-100}" ]; then
		echo "COG: ok   $1: $s%"
	else
		echo "COG: FAIL $1: $s% (want $6..${7:-100}%)"; rc=1
	fi
}
pix "page A is green" "$SHOT-a.ppm" 0 192 0 70
pix "page B is blue" "$SHOT-b.ppm" 0 0 192 70
pix "typed: page C is yellow" "$SHOT-c.ppm" 224 224 0 70
pix "resized: page in half the screen" "$SHOT-r.ppm" 224 224 0 25 55
exit $rc
