# gtk-layer-shell: Wayland layer-shell surfaces for GTK+ 3.
COMMENT="Library to create Wayland layer-shell surfaces with GTK"
HOMEPAGE=https://github.com/wmww/gtk-layer-shell
LICENSE="gnu-lgpl-v3 AND mit"
CATEGORIES=wayland
VERSION=0.8.2
URL=https://github.com/wmww/gtk-layer-shell/archive/refs/tags/v$VERSION.tar.gz
TARBALL=gtk-layer-shell-$VERSION.tar.gz
MESON_OPTS="-Dexamples=false -Ddocs=false -Dtests=false -Dintrospection=false -Dvapi=false"
