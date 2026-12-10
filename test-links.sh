#!/bin/sh
# test-links.sh - Phase 10 gate: the links text browser (tests/links/
# links.sh): -dump of a local page and of http/https pages through QEMU
# user-mode networking, then links in foot under Hyprland showing an https
# page (screendump tests/last-links.ppm) and quit from the keyboard.
# URL=<https url> WANT=<text on that page> choose the page (default
# example.com).  IMAGE=<path> overrides the image.  Needs network access.
# amd64 (LP64) is the default; ARCH=i386 selects the 32-bit rootfs and guest.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
REPO="$HERE/../minix"
ARCH=${ARCH:-amd64}
case "$ARCH" in
	i386)
		WORK="$HERE/build/test-links"
		SHOT="$HERE/tests/last-links.ppm"
		LOG="$HERE/tests/last-links-gate.log"
		MEM=${MEM:-256}
		;;
	amd64)
		WORK="$HERE/build/amd64/test-links"
		SHOT="$HERE/tests/last-links-amd64.ppm"
		LOG="$HERE/tests/last-links-gate-amd64.log"
		MEM=${MEM:-512}
		;;
	*) echo "test-links: unsupported ARCH=$ARCH" >&2; exit 1 ;;
esac
rm -rf "$WORK"
mkdir -p "$WORK/payload"
ARCH="$ARCH" "$HERE/stage-payload.sh" "$WORK/payload"
cp "$HERE/tests/links/"*.sh "$WORK/payload/scripts/"
rm -f "$SHOT"
"$REPO/releasetools/x86_qemu.py" --arch "$ARCH" ${IMAGE:+--image "$IMAGE"} --net \
	--payload "$WORK/payload" --timeout 1200 --mem "$MEM" \
	--input "openterm=sendkey meta_l-ret" \
	--input "welcome=sendkey ret" \
	--input "shot=screendump $SHOT" \
	--input "typequit=sendkey q; sendkey ret" \
	--cmd 'cp -Rp /mnt/pkg/* /usr/pkg/ && echo installed' \
	--cmd "${URL:+URL='$URL' }${WANT:+WANT='$WANT' }sh /mnt/scripts/links.sh" \
	--expect 'LINKS-OK' \
	--expect 'HARNESS:DONE:0' \
	--log "$LOG" > /dev/null || rc=$?
grep -a '^LINKS' "$LOG" | tr -d '\r'
exit ${rc:-0}
