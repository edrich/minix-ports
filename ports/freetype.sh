# freetype: font rasterizer (fontconfig, cairo).
COMMENT="Font rendering engine"
HOMEPAGE=https://freetype.org/
LICENSE="freetype OR gnu-gpl-v2"
CATEGORIES="graphics fonts"
VERSION=2.13.3
URL=https://download.savannah.gnu.org/releases/freetype/freetype-$VERSION.tar.xz
MESON_OPTS="-Dzlib=system -Dpng=enabled -Dbzip2=disabled -Dbrotli=disabled -Dharfbuzz=disabled -Dtests=disabled"
