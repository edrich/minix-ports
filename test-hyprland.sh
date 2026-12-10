#!/bin/sh
# test-hyprland.sh - Phase 8 gate: Hyprland v0.22.0beta (ports/hyprland.sh)
# on /dev/drm0 with weston-simple-egl tiled, hyprctl over IPC, screendump
# checked by tests/checkhyprland.py.  IMAGE=<path> overrides the image.
# amd64 (LP64) is the default; ARCH=i386 selects the 32-bit rootfs and guest.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
REPO="$HERE/../minix"
ARCH=${ARCH:-amd64}
case "$ARCH" in
	i386)
		WORK="$HERE/build/test-hyprland"
		SHOT="$HERE/tests/last-hyprland.ppm"
		LOG="$HERE/tests/last-hyprland-gate.log"
		MEM=${MEM:-256}
		;;
	amd64)
		WORK="$HERE/build/amd64/test-hyprland"
		SHOT="$HERE/tests/last-hyprland-amd64.ppm"
		LOG="$HERE/tests/last-hyprland-gate-amd64.log"
		# Hyprland plus a second softpipe client exceeds 256 MB on LP64.
		MEM=${MEM:-512}
		;;
	*) echo "test-hyprland: unsupported ARCH=$ARCH" >&2; exit 1 ;;
esac

rm -rf "$WORK"
mkdir -p "$WORK/payload/bin"
ARCH="$ARCH" "$HERE/stage-payload.sh" "$WORK/payload"
cp "$HERE/tests/hyprland/"*.sh "$WORK/payload/scripts/"
rm -f "$SHOT"

"$REPO/releasetools/x86_qemu.py" --arch "$ARCH" ${IMAGE:+--image "$IMAGE"} \
	--payload "$WORK/payload" --timeout 1200 --mem "$MEM" \
	--input "shot=screendump $SHOT" \
	--cmd 'cp -Rp /mnt/pkg/* /usr/pkg/ && echo installed' \
	--cmd 'sh /mnt/scripts/hyprland.sh' \
	--expect 'HYPRLAND-OK' \
	--expect 'HARNESS:DONE:0' \
	--log "$LOG"

python3 -I "$HERE/tests/checkhyprland.py" "$SHOT"
