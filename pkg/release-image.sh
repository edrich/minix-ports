#!/bin/sh
# release-image.sh [--publish] - the HyprMinix desktop image for download.
#
# Makes the desktop image afresh (run-hyprland.sh prepare: the OS image
# plus `mpkg install minix-desktop git curl vim`, nothing else booted on
# it), then writes to build/<arch>/release/:
#   hyprminix-<release>-<arch>.img.xz   (xz; raw disk image when unpacked)
#   hyprminix-<release>-<arch>.img.xz.sha256
# <release> is the OS release (OS_RELEASE in ../minix).
#
# --publish uploads both to the GitHub release hyprminix-<release> of
# edrich/minix (created when missing, tagged at the minix commit the image
# was built from).  It refuses when that commit, or the minix-ports commit,
# is not pushed: the tag must name code people can get.  Publishing is
# outward-facing: only when asked to.
#
# Env: ARCH (default amd64), REPO (default edrich/minix).
set -eu
HERE=$(cd "$(dirname "$0")/.." && pwd)
OS="$HERE/../minix"
ARCH=${ARCH:-amd64}
REPO=${REPO:-edrich/minix}
REL=$(sed -n 's/^#define OS_RELEASE "\([^"]*\)".*/\1/p' "$OS/minix/include/minix/config.h")
[ -n "$REL" ] || { echo "release-image: no OS_RELEASE" >&2; exit 1; }
NAME=hyprminix-$REL-$ARCH.img
OUT=$HERE/build/$ARCH/release
IMG=$HERE/build/$ARCH/desktop/minix-desktop.img

publish=
[ "${1:-}" = --publish ] && publish=1

pushed() {	# <git dir>: is HEAD on its origin?
	git -C "$1" fetch -q origin &&
	    [ -n "$(git -C "$1" branch -r --contains HEAD 2> /dev/null)" ]
}
if [ -n "$publish" ]; then
	for d in "$OS" "$HERE"; do
		pushed "$d" || { echo "release-image: push $d first ($(git -C "$d" log --oneline -1))" >&2; exit 1; }
		[ -z "$(git -C "$d" status --porcelain --untracked-files=no)" ] ||
		    { echo "release-image: $d has uncommitted changes" >&2; exit 1; }
	done
fi

echo "== $NAME: preparing the desktop image afresh"
rm -f "$IMG"
ARCH=$ARCH "$HERE/run-hyprland.sh" prepare
mkdir -p "$OUT"
echo "== compressing"
xz -T0 -6 -c "$IMG" > "$OUT/$NAME.xz.tmp"
mv "$OUT/$NAME.xz.tmp" "$OUT/$NAME.xz"
(cd "$OUT" && sha256sum "$NAME.xz" > "$NAME.xz.sha256")
ls -l "$OUT/$NAME.xz"
cat "$OUT/$NAME.xz.sha256"

[ -n "$publish" ] || exit 0
TAG=hyprminix-$REL
SHA=$(git -C "$OS" rev-parse HEAD)
PSHA=$(git -C "$HERE" rev-parse --short HEAD)
if ! gh release view "$TAG" -R "$REPO" > /dev/null 2>&1; then
	gh release create "$TAG" -R "$REPO" --target "$SHA" --title "HyprMinix $REL ($ARCH)" \
	    --notes "HyprMinix $REL: MINIX 3 with a Hyprland desktop, as a QEMU disk image ($ARCH).

Download \`$NAME.xz\`, unpack it with \`xz -d\` and boot it; see the Quick start in the README.

Built from minix $(git -C "$OS" rev-parse --short HEAD) and minix-ports $PSHA.  More software: \`mpkg install <name>\` (packages: https://github.com/edrich/minix-ports/releases/tag/packages-minix-$REL-$ARCH)."
fi
gh release upload "$TAG" -R "$REPO" --clobber "$OUT/$NAME.xz" "$OUT/$NAME.xz.sha256"
echo "== published: https://github.com/$REPO/releases/download/$TAG/$NAME.xz"
