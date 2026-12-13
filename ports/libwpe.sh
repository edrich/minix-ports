# libwpe: WPE WebKit's platform-neutral backend interface (loads a backend
# such as WPEBackend-fdo at run time).  EGL headers from Mesa.
COMMENT="General-purpose library for WPE WebKit"
HOMEPAGE=https://wpewebkit.org/
LICENSE=2-clause-bsd
CATEGORIES=www
VERSION=1.16.0
URL=https://wpewebkit.org/releases/libwpe-$VERSION.tar.xz
MESON_OPTS="-Dbuild-docs=false"
