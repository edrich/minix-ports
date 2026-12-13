# lcms2 (Little CMS): colour management; kitty converts image colour
# profiles with it.  Unpatched.
COMMENT="Little CMS color management engine"
HOMEPAGE=https://www.littlecms.com/
LICENSE=mit
CATEGORIES=graphics
VERSION=2.20
URL=https://github.com/mm2/Little-CMS/releases/download/lcms$VERSION/lcms2-$VERSION.tar.gz
port_configure() {
	autotools_configure --enable-shared --disable-static --without-jpeg \
		--without-tiff
}
port_build() { autotools_build; }
port_install() { autotools_install; }
