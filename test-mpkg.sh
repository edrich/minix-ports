#!/bin/sh
# test-mpkg.sh - mpkg gate (Phase 17): the mpkg client in a clean MINIX
# against test repositories served over HTTP from the host
# (tests/mpkg/mkrepos.py, tests/mpkg/server.py, one of them redirecting
# like GitHub Releases), with QEMU user networking (host = 10.0.2.2).
# Needs the packages (pkg/mkpkgs.py, with mpkg) and the signing key
# (pkg/signrepo.sh).  IMAGE=<path> overrides the image.  amd64 only.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
REPO="$HERE/../minix"
PKGS="$HERE/build/amd64/packages/All"
WORK="$HERE/build/amd64/test-mpkg"
LOG="$HERE/tests/last-mpkg-amd64.log"
rm -rf "$WORK"
mkdir -p "$WORK/payload/scripts"
python3 "$HERE/tests/mpkg/mkrepos.py" "$PKGS" "$WORK/repos"
cp "$HERE/tests/mpkg/mpkg.sh" "$WORK/payload/scripts/"
python3 "$HERE/tests/mpkg/server.py" "$WORK/repos" "$WORK/port" 2> "$WORK/server.log" &
SERVER=$!
trap 'kill $SERVER 2>/dev/null' EXIT
i=0; while [ ! -f "$WORK/port" ] && [ $i -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
PORT=$(cat "$WORK/port")
OSREL=$(sh "$REPO/sys/conf/osrelease.sh")
MPKGV=$(sed -n 's/^VERSION=//p' "$HERE/ports/mpkg.sh")
"$REPO/releasetools/x86_qemu.py" --arch amd64 ${IMAGE:+--image "$IMAGE"} --net \
	--payload "$WORK/payload" --timeout 900 --mem ${MEM:-1024} \
	--cmd "sh /mnt/scripts/mpkg.sh http://10.0.2.2:$PORT $OSREL $MPKGV" \
	--expect 'MPKG-OK' \
	--log "$LOG" > /dev/null || rc=$?
grep -a '^MPKG\|^  \|packages* (' "$LOG" | tr -d '\r'
exit ${rc:-0}
