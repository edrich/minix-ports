# libxml2: XML parser.  No scripting, compression, charset-conversion,
# threading, network, or interactive-shell dependencies.
VERSION=2.12.9
URL=https://download.gnome.org/sources/libxml2/2.12/libxml2-$VERSION.tar.xz

port_configure() {
	autotools_configure --enable-shared --disable-static \
		--without-python --without-lzma --without-zlib --without-iconv \
		--without-threads --without-http --without-ftp \
		--without-history --without-readline
}
port_build() { autotools_build; }
port_install() { autotools_install; }
