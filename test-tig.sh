#!/bin/sh
# test-tig.sh - Phase 11 gate: tig from the ports (tests/tig/tig.sh) in
# foot under Hyprland, typed into through QEMU's keyboard: main view, a
# commit's diff, staging in the status view.  Screendumps in
# tests/last-tig-{main,diff,status}.ppm.  IMAGE=<path> overrides the image.
# amd64 (LP64) is the default; ARCH=i386 selects the 32-bit rootfs and guest.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
REPO="$HERE/../minix"
ARCH=${ARCH:-amd64}
case "$ARCH" in
	i386)
		WORK="$HERE/build/test-tig"
		SHOT="$HERE/tests/last-tig"
		LOG="$HERE/tests/last-tig-gate.log"
		MEM=${MEM:-256}
		;;
	amd64)
		WORK="$HERE/build/amd64/test-tig"
		SHOT="$HERE/tests/last-tig-amd64"
		LOG="$HERE/tests/last-tig-gate-amd64.log"
		MEM=${MEM:-512}
		;;
	*) echo "test-tig: unsupported ARCH=$ARCH" >&2; exit 1 ;;
esac
rm -rf "$WORK"
mkdir -p "$WORK/payload"
ARCH="$ARCH" "$HERE/stage-payload.sh" "$WORK/payload"
cp "$HERE/tests/tig/"*.sh "$WORK/payload/scripts/"
rm -f "$SHOT"-*.ppm
"$REPO/releasetools/x86_qemu.py" --arch "$ARCH" ${IMAGE:+--image "$IMAGE"} \
	--payload "$WORK/payload" --timeout 1200 --mem "$MEM" \
	--input "openmain=sendkey meta_l-ret" \
	--input "todiff=sendkey j; sendkey ret" \
	--input "quit2=sendkey q; sleep 1; sendkey q" \
	--input "openstatus=sendkey meta_l-t" \
	--input "stage=sendkey slash; sendkey f; sendkey dot; sendkey t; sendkey x; sendkey t; sendkey ret; sleep 1; sendkey u" \
	--input "quit1=sendkey q" \
	--input "shotmain=screendump $SHOT-main.ppm" \
	--input "shotdiff=screendump $SHOT-diff.ppm" \
	--input "shotstatus=screendump $SHOT-status.ppm" \
	--cmd 'cp -Rp /mnt/pkg/* /usr/pkg/ && echo installed' \
	--cmd 'sh /mnt/scripts/tig.sh' \
	--expect 'TIG-OK' \
	--expect 'HARNESS:DONE:0' \
	--log "$LOG" > /dev/null || rc=$?
grep -a '^TIG' "$LOG" | tr -d '\r'
exit ${rc:-0}
