#!/bin/sh
# stage-payload.sh <dir> - copy the runtime part of the ports tree (no
# headers, pkg-config files or static libraries; ELF files stripped) into
# <dir>/pkg, plus tests/weston/*.sh into <dir>/scripts, for the QEMU
# harness payload disk.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
D=$1
ARCH=${ARCH:-amd64}
case "$ARCH" in
	i386)
		ROOTFS="$HERE/rootfs"
		STRIP="$HERE/tc/bin/i586-elf32-minix-strip"
		;;
	amd64)
		ROOTFS="$HERE/rootfs-amd64"
		STRIP="$HERE/tc/amd64/bin/x86_64-elf64-minix-strip"
		;;
	*) echo "stage-payload: unsupported ARCH=$ARCH" >&2; exit 1 ;;
esac
rm -rf "$D/pkg" "$D/scripts"
mkdir -p "$D/pkg" "$D/scripts"
for sub in bin libexec lib share etc; do
	# -a keeps hard links (Mesa's DRI drivers are one file, several names)
	[ -d "$ROOTFS/usr/pkg/$sub" ] && cp -a "$ROOTFS/usr/pkg/$sub" "$D/pkg/"
done
rm -rf "$D/pkg/lib/pkgconfig" "$D/pkg/share/pkgconfig" "$D/pkg/share/doc" \
	"$D/pkg/share/man" "$D/pkg/share/aclocal" "$D/pkg/share/gettext"
find "$D/pkg/lib" -name '*.a' -delete
# Strip the copies (rootfs keeps the symbols for addr2line).
find "$D/pkg" -type f \( -perm -u+x -o -name '*.so*' \) | while read -r f; do
	head -c 4 "$f" | grep -q 'ELF' && \
	    "$STRIP" --strip-unneeded "$f" 2>/dev/null || true
done
cp "$HERE"/tests/weston/*.sh "$D/scripts/"
