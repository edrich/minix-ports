# nghttp2: HTTP/2 framing library (libsoup 3).  Library only: no
# applications, examples, Python bindings or HPACK tools.
COMMENT="HTTP/2 protocol library"
HOMEPAGE=https://nghttp2.org/
LICENSE=mit
CATEGORIES="net www"
VERSION=1.62.1
URL=https://github.com/nghttp2/nghttp2/releases/download/v$VERSION/nghttp2-$VERSION.tar.xz

port_configure() {
	autotools_configure --enable-shared --disable-static --enable-lib-only \
		--disable-examples --disable-python-bindings --disable-hpack-tools
}
port_build() { autotools_build; }
port_install() { autotools_install; }
