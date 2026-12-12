# libtasn1: ASN.1 parser (WebKit's Web Crypto key import/export).  Library
# only; no tools, docs or fuzzers.
VERSION=4.19.0
URL=https://ftp.gnu.org/gnu/libtasn1/libtasn1-$VERSION.tar.gz

port_configure() {
	autotools_configure --enable-shared --disable-static --disable-doc \
		--disable-valgrind-tests
}
port_build() { make -C "$BUILD/obj/lib" -j"$(nproc)"; }
port_install() {
	make -C "$BUILD/obj/lib" install DESTDIR="$DESTDIR"
	find "$DESTDIR$PREFIX/lib" -name '*.la' -delete
}
