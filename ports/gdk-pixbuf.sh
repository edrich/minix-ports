# gdk-pixbuf: image loading for GTK.  PNG, JPEG and GIF only, with all
# available loaders built into the library.
COMMENT="Image loading library for GTK"
HOMEPAGE=https://gitlab.gnome.org/GNOME/gdk-pixbuf
LICENSE=gnu-lgpl-v2.1
CATEGORIES=graphics
VERSION=2.42.12
URL=https://download.gnome.org/sources/gdk-pixbuf/2.42/gdk-pixbuf-$VERSION.tar.xz
REGEN_EXCLUDE="subprojects"
MESON_BASE="-Dpng=enabled -Dgif=enabled -Dtiff=disabled -Dothers=disabled -Dbuiltin_loaders=all -Dnative_windows_loaders=false -Dgio_sniffing=false -Dintrospection=disabled -Dgtk_doc=false -Ddocs=false -Dman=false -Dtests=false -Dinstalled_tests=false -Drelocatable=false"
MESON_OPTS="$MESON_BASE -Djpeg=enabled"

# GTK's resource compiler needs a native gdk-pixbuf-pixdata.  The existing
# host GLib and libpng are sufficient; JPEG is target-only.
port_configure() {
	PKG_CONFIG_PATH="$HOST/lib/pkgconfig" \
	PKG_CONFIG_LIBDIR="$HOST/lib/pkgconfig" \
		host_meson -Ddefault_library=static $MESON_BASE -Djpeg=disabled
	if [ ! -f "$BUILD/obj/build.ninja" ]; then
		meson setup "$BUILD/obj" "$SRC" \
			--cross-file "$BUILD/meson-minix.txt" \
			--prefix="$PREFIX" --libdir=lib --buildtype=release \
			-Dbuild.pkg_config_path="$HOST/lib/pkgconfig" \
			-Ddefault_library=shared $MESON_OPTS
	fi
}
