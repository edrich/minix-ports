# libgcrypt: hashes and ciphers (WebKit: digests, Web Crypto).  Library
# only; no docs or tests.  libgpg-error is found through its gpgrt-config
# in the sysroot.
COMMENT="General purpose cryptographic library"
HOMEPAGE=https://gnupg.org/software/libgcrypt/
LICENSE=gnu-lgpl-v2.1
CATEGORIES=security
VERSION=1.11.0
URL=https://gnupg.org/ftp/gcrypt/libgcrypt/libgcrypt-$VERSION.tar.bz2

port_configure() {
	SYSROOT="$SYSROOT" autotools_configure --enable-shared --disable-static \
		--disable-doc --with-libgpg-error-prefix="$SYSROOT$PREFIX" \
		GPGRT_CONFIG="$SYSROOT$PREFIX/bin/gpgrt-config"
}
port_build() { make -C "$BUILD/obj" -j"$(nproc)" SUBDIRS="compat mpi cipher random src"; }
port_install() {
	make -C "$BUILD/obj" install SUBDIRS="compat mpi cipher random src" DESTDIR="$DESTDIR"
	find "$DESTDIR$PREFIX/lib" -name '*.la' -delete
}
