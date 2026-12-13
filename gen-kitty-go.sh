#!/bin/sh
# gen-kitty-go.sh - generate kitty's Go code (the kitten's) on MINIX.
#
# kitty's gen/go_code.py runs kitty itself, so a cross build cannot run it on
# the build host.  This boots the image with the built ports (kitty and
# python included: build-port.sh kitty first), runs ports/kitty-gen-go.py
# with the MINIX kitty in a copy of the built kitty tree, and packs the
# generated files it prints into $OUT (default
# patches/kitty-<version>-go-generated.tar.xz, tracked: they depend only on
# kitty's source); ports/kitty.sh builds the kitten from them.  Rerun it
# after a kitty update or a change to its Go-generating Python code.  The
# SIMD assembly that go_code.py also generates (pure Go) is made on the
# host, by kitty.sh.
# IMAGE=<path> overrides the image.  amd64 only.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
REPO="$HERE/../minix"
ARCH=amd64
BUILT="$HERE/build/$ARCH/kitty/src"
VERSION=$(. "$HERE/ports/kitty.sh"; echo "$VERSION")
OUT=${OUT:-$HERE/patches/kitty-$VERSION-go-generated.tar.xz}
WORK="$HERE/build/$ARCH/gen-kitty-go"
LOG="$WORK/gen.log"
MEM=${MEM:-1024}

[ -f "$BUILT/kitty/fast_data_types.so" ] ||
	{ echo "build kitty first (build-port.sh kitty)" >&2; exit 1; }
rm -rf "$WORK"
mkdir -p "$WORK/payload"
ARCH="$ARCH" "$HERE/stage-payload.sh" "$WORK/payload"
cp -a "$BUILT" "$WORK/payload/kittysrc"
rm -rf "$WORK/payload/kittysrc/build" "$WORK/payload/kittysrc/fonts"
cp "$HERE/ports/kitty-gen-go.py" "$WORK/payload/"
"$REPO/releasetools/x86_qemu.py" --arch "$ARCH" ${IMAGE:+--image "$IMAGE"} \
	--payload "$WORK/payload" --timeout 1500 --mem "$MEM" \
	--cmd 'cp -Rp /mnt/pkg/* /usr/pkg/ && echo installed' \
	--cmd 'cp -Rp /mnt/kittysrc /tmp/kittysrc && echo copied' \
	--cmd '/usr/pkg/bin/kitty +launch /mnt/kitty-gen-go.py /tmp/kittysrc' \
	--expect 'KITTY-GEN-GO-END' \
	--expect 'HARNESS:DONE:0' \
	--log "$LOG"
G="$WORK/generated"
mkdir -p "$G"
tr -d '\r' <"$LOG" |
	sed -n '/^KITTY-GEN-GO-BEGIN/,/^KITTY-GEN-GO-END/p' | sed '1d;$d' |
	base64 -d | tar -C "$G" -xzf -
# Reproducible: sorted, no owners or times.
tar -C "$G" --sort=name --owner=0 --group=0 --numeric-owner --mtime=@0 \
	-cf - . | xz -9 > "$OUT"
echo "generated: $(find "$G" -type f | wc -l) files in $OUT"
