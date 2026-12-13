# libgpg-error: error codes for libgcrypt.  Library only: no gpgrt tools,
# docs, tests or translations.
COMMENT="Common error values for GnuPG components"
HOMEPAGE=https://gnupg.org/software/libgpg-error/
LICENSE=gnu-lgpl-v2.1
CATEGORIES=security
VERSION=1.50
URL=https://gnupg.org/ftp/gcrypt/libgpg-error/libgpg-error-$VERSION.tar.bz2

port_configure() {
	autotools_configure --enable-shared --disable-static --disable-doc \
		--disable-tests --disable-languages --disable-nls \
		--enable-install-gpg-error-config
}
port_build() { autotools_build; }
port_install() { autotools_install; }
