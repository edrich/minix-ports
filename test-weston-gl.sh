#!/bin/sh
# test-weston-gl.sh - Phase 7 gate: Weston's GL renderer (Mesa softpipe)
# with the weston-simple-egl client (EGL wayland platform).
#  1. headless backend, gl-renderer on EGL surfaceless
#  2. DRM backend on /dev/drm0, gl-renderer on GBM/kms_swrast, desktop
#     shell; the screendump is checked by tests/checkweston-gl.py.
# Requires the Phase 4-7 ports with Weston built -Drenderer-gl=true
# (ports/weston.sh) and a current OS image (IMAGE=<path> overrides the
# harness's architecture-specific default image).
# amd64 (LP64) is the default; ARCH=i386 selects the 32-bit rootfs and guest.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
REPO="$HERE/../minix"
ARCH=${ARCH:-amd64}
case "$ARCH" in
	i386)
		WORK="$HERE/build/test-weston-gl"
		SHOT="$HERE/tests/last-weston-gl.ppm"
		LOG="$HERE/tests/last-weston-gl-gate.log"
		;;
	amd64)
		WORK="$HERE/build/amd64/test-weston-gl"
		SHOT="$HERE/tests/last-weston-gl-amd64.ppm"
		LOG="$HERE/tests/last-weston-gl-gate-amd64.log"
		;;
	*) echo "test-weston-gl: unsupported ARCH=$ARCH" >&2; exit 1 ;;
esac

rm -rf "$WORK"
mkdir -p "$WORK/payload"
ARCH="$ARCH" "$HERE/stage-payload.sh" "$WORK/payload"
rm -f "$SHOT"

"$REPO/releasetools/x86_qemu.py" --arch "$ARCH" ${IMAGE:+--image "$IMAGE"} \
	--payload "$WORK/payload" --timeout 900 \
	--input "shot=screendump $SHOT" \
	--cmd 'unset LD_LIBRARY_PATH; cp -Rp /mnt/pkg/* /usr/pkg/ && echo installed' \
	--cmd 'sh /mnt/scripts/gl.sh headless' \
	--cmd 'sh /mnt/scripts/gl.sh drm' \
	--expect 'WESTON-GL-HEADLESS-OK' \
	--expect 'WESTON-GL-DRM-OK' \
	--expect 'HARNESS:DONE:0' \
	--log "$LOG"

python3 -I "$HERE/tests/checkweston-gl.py" "$SHOT"
