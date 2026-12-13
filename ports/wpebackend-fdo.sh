# WPEBackend-fdo: libwpe backend on freedesktop.org technologies (Wayland
# EGL / shm exportable views); cog's Wayland platform uses it.
COMMENT="WPE WebKit backend using freedesktop.org technologies"
HOMEPAGE=https://wpewebkit.org/
LICENSE=2-clause-bsd
CATEGORIES=www
VERSION=1.14.3
URL=https://wpewebkit.org/releases/wpebackend-fdo-$VERSION.tar.xz
MESON_OPTS="-Dbuild_docs=false"
