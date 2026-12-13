# tree-sitter 0.27.2: the parsing library neovim uses for syntax trees
# (the C library only; the CLI is Rust).  Static library.  Unpatched:
# MINIX has NetBSD's <sys/endian.h> (HAVE_SYS_ENDIAN_H), whose byte-order
# macros need _NETBSD_SOURCE.
COMMENT="Incremental parsing library"
HOMEPAGE=https://tree-sitter.github.io/
LICENSE=mit
CATEGORIES=devel
VERSION=0.27.2
URL=https://github.com/tree-sitter/tree-sitter/archive/v$VERSION.tar.gz
TARBALL=tree-sitter-$VERSION.tar.gz

port_configure() { mkdir -p "$BUILD/obj"; cp -au "$SRC/." "$BUILD/obj/"; }
port_build() {
	make -C "$BUILD/obj" libtree-sitter.a tree-sitter.pc \
		CC="$TARGET-gcc --sysroot=$SYSROOT" AR="$TARGET-ar" \
		PREFIX="$PREFIX" \
		CFLAGS="-O2 -DHAVE_SYS_ENDIAN_H -D_NETBSD_SOURCE"
}
port_install() {
	mkdir -p "$DESTDIR$PREFIX/lib/pkgconfig" "$DESTDIR$PREFIX/include/tree_sitter"
	cp "$BUILD/obj/libtree-sitter.a" "$DESTDIR$PREFIX/lib/"
	cp "$BUILD/obj/lib/include/tree_sitter/api.h" "$DESTDIR$PREFIX/include/tree_sitter/"
	cp "$BUILD/obj/tree-sitter.pc" "$DESTDIR$PREFIX/lib/pkgconfig/"
}
