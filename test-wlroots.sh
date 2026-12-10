#!/bin/sh
# test-wlroots.sh - Phase 8 gate: wlroots (ports/wlroots.sh) - tinywl on
# /dev/drm0 with the GLES2 renderer (Mesa softpipe, GBM allocator, PRIME)
# and weston-simple-egl as client; the screendump is checked by
# tests/checkwlroots.py.  IMAGE=<path> overrides the harness default image.
# amd64 (LP64) is the default; ARCH=i386 selects the 32-bit build and guest.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
REPO="$HERE/../minix"
ARCH=${ARCH:-amd64}
case "$ARCH" in
	i386)
		WORK="$HERE/build/test-wlroots"
		TINYWL="$HERE/build/wlroots/obj/tinywl/tinywl"
		STRIP="$HERE/tc/bin/i586-elf32-minix-strip"
		SHOT="$HERE/tests/last-wlroots.ppm"
		LOG="$HERE/tests/last-wlroots-gate.log"
		;;
	amd64)
		WORK="$HERE/build/amd64/test-wlroots"
		TINYWL="$HERE/build/amd64/wlroots/obj/tinywl/tinywl"
		STRIP="$HERE/tc/amd64/bin/x86_64-elf64-minix-strip"
		SHOT="$HERE/tests/last-wlroots-amd64.ppm"
		LOG="$HERE/tests/last-wlroots-gate-amd64.log"
		;;
	*) echo "test-wlroots: unsupported ARCH=$ARCH" >&2; exit 1 ;;
esac

rm -rf "$WORK"
mkdir -p "$WORK/payload/bin"
ARCH="$ARCH" "$HERE/stage-payload.sh" "$WORK/payload"
cp "$HERE/tests/wlroots/"*.sh "$WORK/payload/scripts/"
cp "$TINYWL" "$WORK/payload/bin/"
"$STRIP" "$WORK/payload/bin/tinywl"
rm -f "$SHOT"

"$REPO/releasetools/x86_qemu.py" --arch "$ARCH" ${IMAGE:+--image "$IMAGE"} \
	--payload "$WORK/payload" --timeout 900 \
	--input "shot=screendump $SHOT" \
	--cmd 'unset LD_LIBRARY_PATH; cp -Rp /mnt/pkg/* /usr/pkg/ && echo installed' \
	--cmd 'sh /mnt/scripts/tinywl.sh' \
	--expect 'WLROOTS-TINYWL-OK' \
	--expect 'HARNESS:DONE:0' \
	--log "$LOG"

python3 -I "$HERE/tests/checkwlroots.py" "$SHOT"
