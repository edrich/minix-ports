#!/bin/sh
# test-lazygit.sh - lazygit gate (Go): lazygit from the ports
# (tests/lazygit/lazygit.sh) in foot under Hyprland, typed into through
# QEMU's keyboard: stage a file, commit it, quit.  Screendumps in
# tests/last-lazygit-amd64-{files,commit}.ppm; the files one must show
# lazygit's selection bar (its colour on at least 2000 pixels: a frame
# drawn only in part, as with foot's renderer racing its worker threads,
# lacks it).  IMAGE=<path> overrides the image.  amd64 only.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
REPO="$HERE/../minix"
WORK="$HERE/build/amd64/test-lazygit"
SHOT="$HERE/tests/last-lazygit-amd64"
LOG="$HERE/tests/last-lazygit-gate-amd64.log"
rm -rf "$WORK"
mkdir -p "$WORK/payload"
ARCH=amd64 "$HERE/stage-payload.sh" "$WORK/payload"
cp "$HERE/tests/lazygit/"*.sh "$WORK/payload/scripts/"
rm -f "$SHOT"-*.ppm
"$REPO/releasetools/x86_qemu.py" --arch amd64 ${IMAGE:+--image "$IMAGE"} \
	--payload "$WORK/payload" --timeout 1200 --mem ${MEM:-1024} \
	--input "openlg=sendkey meta_l-ret" \
	--input "stage=sendkey spc" \
	--input "commit=sendkey c; sleep 2; sendkey l; sendkey g; sleep 1; sendkey ret" \
	--input "quit=sendkey q" \
	--input "shotfiles=screendump $SHOT-files.ppm" \
	--input "shotcommit=screendump $SHOT-commit.ppm" \
	--cmd 'cp -Rp /mnt/pkg/* /usr/pkg/ && echo installed' \
	--cmd 'sh /mnt/scripts/lazygit.sh' \
	--expect 'LAZYGIT-OK' \
	--expect 'HARNESS:DONE:0' \
	--log "$LOG" > /dev/null || rc=$?
grep -a '^LAZYGIT' "$LOG" | tr -d '\r'
# Count the selection bar's colour (36,172,212) in the binary PPM.
bar=$(python3 - "$SHOT-files.ppm" <<'PY' 2>/dev/null || echo 0
import sys
d = open(sys.argv[1], 'rb').read()
f = d.split(b'\n', 3)    # P6, size, maxval, pixels
assert f[0] == b'P6' and f[2] == b'255'
px = f[3]
print(sum(1 for i in range(0, len(px) - 2, 3) if px[i:i + 3] == b'\x24\xac\xd4'))
PY
)
if [ "$bar" -ge 2000 ]; then
	echo "LAZYGIT: ok   selection bar drawn ($bar px)"
else
	echo "LAZYGIT: FAIL selection bar not drawn ($bar px): partial frames?"
	rc=${rc:-1}
fi
exit ${rc:-0}
