# pango: text layout and rendering, using fontconfig, freetype, and cairo.
# Xft, libthai, introspection, documentation, and installed tests are omitted.
VERSION=1.52.2
URL=https://download.gnome.org/sources/pango/1.52/pango-$VERSION.tar.xz
EXTRA_CFLAGS="-D_NETBSD_SOURCE"
MESON_OPTS="-Dgtk_doc=false -Dintrospection=disabled -Dinstall-tests=false -Dfontconfig=enabled -Dfreetype=enabled -Dcairo=enabled -Dxft=disabled -Dlibthai=disabled -Dsysprof=disabled"
