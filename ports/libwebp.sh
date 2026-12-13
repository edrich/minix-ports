# libwebp: WebP image decoder/encoder (WebKit needs libwebp + libwebpdemux).
# Libraries only; no tools (cwebp, dwebp, ...) and no SDL/GL/GIF/TIFF
# helpers.
COMMENT="WebP image format library"
HOMEPAGE=https://developers.google.com/speed/webp
LICENSE=modified-bsd
CATEGORIES=graphics
VERSION=1.4.0
URL=https://storage.googleapis.com/downloads.webmproject.org/releases/webp/libwebp-$VERSION.tar.gz

port_configure() {
	autotools_configure --enable-shared --disable-static \
		--enable-libwebpdemux --enable-libwebpmux --disable-libwebpdecoder \
		--disable-libwebpextras --disable-sdl --disable-gl --disable-png \
		--disable-jpeg --disable-tiff --disable-gif --disable-wic
}
port_build() { autotools_build; }
port_install() { autotools_install; }
