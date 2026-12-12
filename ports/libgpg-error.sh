# libgpg-error: error codes for libgcrypt.  Library only: no gpgrt tools,
# docs, tests or translations.
VERSION=1.50
URL=https://gnupg.org/ftp/gcrypt/libgpg-error/libgpg-error-$VERSION.tar.bz2

port_configure() {
	autotools_configure --enable-shared --disable-static --disable-doc \
		--disable-tests --disable-languages --disable-nls \
		--enable-install-gpg-error-config
}
port_build() { autotools_build; }
port_install() { autotools_install; }
