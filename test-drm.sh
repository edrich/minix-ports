#!/bin/sh
# test-drm.sh - Phase 3 gate for the libdrm port: build tests/drm-demo.c
# against the cross-built libdrm (rootfs/usr/pkg), run it inside MINIX on
# the bochs DRM-lite device, and verify the test card via a screendump.
#
# Requires: build-port.sh libdrm, and an image with the bochs driver.
# amd64 (LP64) is the default; ARCH=i386 selects the 32-bit toolchain, rootfs and guest image.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
REPO="$HERE/../minix"
ARCH=${ARCH:-amd64}
case "$ARCH" in
	i386)
		TARGET=i586-elf32-minix
		TC="$HERE/tc/bin/$TARGET"
		SR="$HERE/sysroot"
		ROOTFS="$HERE/rootfs"
		WORK="$HERE/build/test-drm"
		LOG="$HERE/tests/last-drm-gate.log"
		;;
	amd64)
		TARGET=x86_64-elf64-minix
		TC="$HERE/tc/amd64/bin/$TARGET"
		SR="$HERE/sysroot-amd64"
		ROOTFS="$HERE/rootfs-amd64"
		WORK="$HERE/build/amd64/test-drm"
		LOG="$HERE/tests/last-drm-gate-amd64.log"
		;;
	*) echo "test-drm: unsupported ARCH=$ARCH" >&2; exit 1 ;;
esac

rm -rf "$WORK"
mkdir -p "$WORK/payload/bin" "$WORK/payload/lib"

"$TC-gcc" --sysroot="$SR" -std=gnu99 -O2 -Wall -Wl,-z,noexecstack \
	-I"$SR/usr/pkg/include" -I"$SR/usr/pkg/include/libdrm" \
	-o "$WORK/payload/bin/drm-demo" "$HERE/tests/drm-demo.c" \
	-L"$SR/usr/pkg/lib" -ldrm -Wl,-rpath,/usr/pkg/lib
cp -P "$ROOTFS"/usr/pkg/lib/libdrm.so* "$WORK/payload/lib/"
cp -P "$ROOTFS"/usr/pkg/lib/libgcc_s.so* "$WORK/payload/lib/"

"$REPO/releasetools/x86_qemu.py" --arch "$ARCH" ${IMAGE:+--image "$IMAGE"} \
	--payload "$WORK/payload" --timeout 400 \
	--cmd 'LD_LIBRARY_PATH=/mnt/lib /mnt/bin/drm-demo' \
	--cmd 'rm -rf /tmp/dd; mkdir /tmp/dd; cp -Rp /mnt/bin /mnt/lib /tmp/dd/; (LD_LIBRARY_PATH=/tmp/dd/lib /tmp/dd/bin/drm-demo 30 > /tmp/dd/log 2>&1 &); sleep 6; cat /tmp/dd/log' \
	--expect 'wlroots DRM prerequisites ok' \
	--expect 'DRMDEMO-OK' \
	--expect 'HARNESS:DONE:0' \
	--screendump "$WORK/card.ppm" \
	--log "$LOG"

python3 "$HERE/tests/checkcard.py" "$WORK/card.ppm"
