# SIMDe: portable SIMD intrinsics, headers only (kitty includes
# <simde/x86/avx2.h>).  Installed as include/simde plus a simde.pc.
COMMENT="Portable SIMD intrinsics (headers)"
HOMEPAGE=https://github.com/simd-everywhere/simde
LICENSE=mit
CATEGORIES=devel
VERSION=0.8.2
URL=https://github.com/simd-everywhere/simde/archive/refs/tags/v$VERSION.tar.gz
TARBALL=simde-$VERSION.tar.gz
port_configure() { :; }
port_build() { :; }
port_install() {
	_p="$DESTDIR$PREFIX"
	rm -rf "$_p/include/simde"
	mkdir -p "$_p/include" "$_p/lib/pkgconfig"
	cp -r "$SRC/simde" "$_p/include/simde"
	cat > "$_p/lib/pkgconfig/simde.pc" <<PC
prefix=$PREFIX
includedir=\${prefix}/include

Name: SIMDe
Description: SIMD Everywhere (headers)
Version: $VERSION
Cflags: -I\${includedir}
PC
}
