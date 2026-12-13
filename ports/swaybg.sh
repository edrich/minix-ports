# swaybg: layer-shell wallpaper client.  Cairo's PNG loader is sufficient;
# gdk-pixbuf (additional image formats) and man pages are not needed.
COMMENT="Wallpaper tool for Wayland compositors"
HOMEPAGE=https://github.com/swaywm/swaybg
LICENSE=mit
CATEGORIES=wayland
VERSION=1.2.0
URL=https://github.com/swaywm/swaybg/archive/refs/tags/v$VERSION.tar.gz
TARBALL=swaybg-$VERSION.tar.gz
MESON_OPTS="-Dgdk-pixbuf=disabled -Dman-pages=disabled"
