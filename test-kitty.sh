#!/bin/sh
# test-kitty.sh - kitty gate: kitty (with the python port) under Hyprland,
# opened with the SUPER+Return keybind and typed into through QEMU's
# keyboard (tests/kitty/kitty.sh); screendump in tests/last-kitty-amd64.ppm.
# IMAGE=<path> overrides the image.  Needs aligned_alloc() in the image's
# libc (python's BLAKE2).  amd64 only.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
REPO="$HERE/../minix"
ARCH=amd64
WORK="$HERE/build/amd64/test-kitty"
SHOT="$HERE/tests/last-kitty-amd64.ppm"
LOG="$HERE/tests/last-kitty-gate-amd64.log"
MEM=${MEM:-1024}
rm -rf "$WORK"
mkdir -p "$WORK/payload/bin"
ARCH="$ARCH" "$HERE/stage-payload.sh" "$WORK/payload"
cp "$HERE/tests/kitty/"*.sh "$WORK/payload/scripts/"
rm -f "$SHOT"
TYPE="sendkey t; sendkey o; sendkey u; sendkey c; sendkey h; sendkey spc"
TYPE="$TYPE; sendkey slash; sendkey t; sendkey m; sendkey p; sendkey slash"
TYPE="$TYPE; sendkey k; sendkey i; sendkey t; sendkey t; sendkey y"
TYPE="$TYPE; sendkey o; sendkey k; sendkey ret"
"$REPO/releasetools/x86_qemu.py" --arch "$ARCH" ${IMAGE:+--image "$IMAGE"} \
	--payload "$WORK/payload" --timeout 1500 --mem "$MEM" \
	--input "openterm=sendkey meta_l-ret" \
	--input "typecmd=$TYPE" \
	--input "shot=screendump $SHOT" \
	--cmd 'cp -Rp /mnt/pkg/* /usr/pkg/ && echo installed' \
	--cmd 'sh /mnt/scripts/kitty.sh' \
	--expect 'KITTY-OK' \
	--expect 'HARNESS:DONE:0' \
	--log "$LOG"
