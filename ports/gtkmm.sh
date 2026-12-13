# gtkmm: C++ bindings for GTK+ 3 (Wayland API only, no atkmm or X11 API).
COMMENT="C++ bindings for GTK 3"
HOMEPAGE=https://www.gtkmm.org/
LICENSE=gnu-lgpl-v2.1
CATEGORIES="x11 wayland"
VERSION=3.24.9
URL=https://download.gnome.org/sources/gtkmm/3.24/gtkmm-$VERSION.tar.xz
MESON_OPTS="-Dmaintainer-mode=false -Dbuild-documentation=false -Dbuild-demos=false -Dbuild-tests=false -Dbuild-x11-api=false -Dbuild-atkmm-api=false"
