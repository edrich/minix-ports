# wayland-protocols: protocol XML files only (+ pkg-config file).
COMMENT="Wayland protocol extensions (XML)"
HOMEPAGE=https://gitlab.freedesktop.org/wayland/wayland-protocols
LICENSE=mit
CATEGORIES=wayland
VERSION=1.47
URL=https://gitlab.freedesktop.org/wayland/wayland-protocols/-/releases/$VERSION/downloads/wayland-protocols-$VERSION.tar.xz
MESON_OPTS="-Dtests=false"
