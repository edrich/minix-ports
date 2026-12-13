# libxml2: XML parser.  No scripting, compression, charset-conversion,
# network, or interactive-shell dependencies; thread-safe (kernel threads
# since MINIX Phase 13.5).
COMMENT="XML parser and toolkit"
HOMEPAGE=https://gitlab.gnome.org/GNOME/libxml2
LICENSE=mit
CATEGORIES=textproc
VERSION=2.12.9
URL=https://download.gnome.org/sources/libxml2/2.12/libxml2-$VERSION.tar.xz

port_configure() {
	autotools_configure --enable-shared --disable-static \
		--without-python --without-lzma --without-zlib --without-iconv \
		--with-threads --without-http --without-ftp \
		--without-history --without-readline
}
port_build() { autotools_build; }
port_install() { autotools_install; }
