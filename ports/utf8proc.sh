# utf8proc 2.12.0: Unicode data for neovim.  Static library only (neovim
# links it with UTF8PROC_STATIC).  Unpatched.
COMMENT="Unicode processing library"
HOMEPAGE=https://juliastrings.github.io/utf8proc/
LICENSE=mit
CATEGORIES=textproc
VERSION=2.12.0
URL=https://github.com/juliastrings/utf8proc/archive/v$VERSION.tar.gz
TARBALL=utf8proc-$VERSION.tar.gz

port_configure() { mkdir -p "$BUILD/obj"; cp -au "$SRC/." "$BUILD/obj/"; }
port_build() {
	make -C "$BUILD/obj" libutf8proc.a CC="$TARGET-gcc --sysroot=$SYSROOT" \
		AR="$TARGET-ar" CFLAGS="-O2 -DUTF8PROC_STATIC"
}
port_install() {
	mkdir -p "$DESTDIR$PREFIX/lib" "$DESTDIR$PREFIX/include"
	cp "$BUILD/obj/libutf8proc.a" "$DESTDIR$PREFIX/lib/"
	cp "$BUILD/obj/utf8proc.h" "$DESTDIR$PREFIX/include/"
}
