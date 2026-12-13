#!/bin/sh
# test-pkg.sh - package gate (Phase 17): the packages of pkg/mkpkgs.py
# (build/amd64/packages) installed by the base system's pkg_add on a clean
# MINIX (tests/pkg/pkg.sh): lazygit with its dependencies from a repository
# on the payload disk, then removed.  Only lazygit's dependency closure is
# put on the disk.  IMAGE=<path> overrides the image.  amd64 only.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
REPO="$HERE/../minix"
PKGS="$HERE/build/amd64/packages/All"
WORK="$HERE/build/amd64/test-pkg"
LOG="$HERE/tests/last-pkg-amd64.log"
[ -f "$PKGS/pkg_summary.gz" ] || { echo "no packages: run pkg/mkpkgs.py" >&2; exit 1; }
rm -rf "$WORK"
mkdir -p "$WORK/payload/repo/All" "$WORK/payload/scripts"
for f in $(python3 "$HERE/pkg/closure.py" "$PKGS/pkg_summary.gz" lazygit); do
	cp "$PKGS/$f" "$WORK/payload/repo/All/"
done
cp "$HERE/tests/pkg/"*.sh "$WORK/payload/scripts/"
"$REPO/releasetools/x86_qemu.py" --arch amd64 ${IMAGE:+--image "$IMAGE"} \
	--payload "$WORK/payload" --timeout 900 --mem ${MEM:-1024} \
	--cmd 'sh /mnt/scripts/pkg.sh' \
	--expect 'PKG-OK' \
	--log "$LOG" > /dev/null || rc=$?
grep -a '^PKG\|^left:\|pkg_add:\|pkg_delete:\|arning' "$LOG" | tr -d '\r'
exit ${rc:-0}
