# cairo: 2D drawing for Wayland/GTK clients.  Image surfaces +
# freetype/fontconfig/png and cairo-gobject (needed by GTK3); no X11 or GL.
VERSION=1.18.2
URL=https://cairographics.org/releases/cairo-$VERSION.tar.xz
MESON_OPTS="-Dxlib=disabled -Dxcb=disabled -Dxlib-xcb=disabled -Dquartz=disabled -Ddwrite=disabled -Dtests=disabled -Dgtk2-utils=disabled -Dglib=enabled -Dspectre=disabled -Dsymbol-lookup=disabled -Dgtk_doc=false -Dfreetype=enabled -Dfontconfig=enabled -Dpng=enabled -Dzlib=enabled"
