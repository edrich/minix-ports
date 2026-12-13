# libpsl: Public Suffix List lookups (libsoup, cookies).  The list is built
# into the library (no runtime IDN library, no data file at run time).
COMMENT="Public Suffix List library"
HOMEPAGE=https://rockdaboot.github.io/libpsl/
LICENSE=mit
CATEGORIES=net
VERSION=0.21.5
URL=https://github.com/rockdaboot/libpsl/releases/download/$VERSION/libpsl-$VERSION.tar.gz
MESON_OPTS="-Druntime=no -Dbuiltin=true -Dtests=false -Ddocs=false"
