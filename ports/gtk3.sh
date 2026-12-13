# GTK+ 3: Wayland-only toolkit, without X11 or optional desktop services.
COMMENT="GTK 3 multi-platform GUI toolkit (Wayland only)"
HOMEPAGE=https://www.gtk.org/
LICENSE=gnu-lgpl-v2.1
CATEGORIES="x11 wayland"
DEPENDS=shared-mime-info
VERSION=3.24.43
URL=https://download.gnome.org/sources/gtk+/3.24/gtk+-$VERSION.tar.xz
SRCNAME=gtk+-$VERSION
EXTRA_CFLAGS="-D_NETBSD_SOURCE"
MESON_OPTS="-Dx11_backend=false -Dwayland_backend=true -Dbroadway_backend=false -Dwin32_backend=false -Dquartz_backend=false -Dxinerama=no -Dcloudproviders=false -Dprofiler=false -Dtracker3=false -Dprint_backends=file -Dcolord=no -Dintrospection=false -Dgtk_doc=false -Dman=false -Ddemos=false -Dexamples=false -Dtests=false -Dinstalled_tests=false -Dbuiltin_immodules=backend"
