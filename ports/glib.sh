# glib: core application utility library (pango).  Tests, documentation,
# translations, tracing, and platform-specific optional features are omitted.
COMMENT="Core application library for C (GLib, GObject, GIO)"
HOMEPAGE=https://gitlab.gnome.org/GNOME/glib
LICENSE=gnu-lgpl-v2.1
CATEGORIES=devel
VERSION=2.78.6
URL=https://download.gnome.org/sources/glib/2.78/glib-$VERSION.tar.xz
# MINIX's ucontext.h needs the BSD namespace for stack_t.
EXTRA_CFLAGS="-D_NETBSD_SOURCE"
# Fallback subprojects the host build downloads into the source tree.
REGEN_EXCLUDE="libffi pcre2-10.42 zlib-1.2.11 packagecache"
MESON_OPTS="-Dtests=false -Dinstalled_tests=false -Dgtk_doc=false -Dman=false -Dnls=disabled -Dselinux=disabled -Dlibmount=disabled -Dlibelf=disabled -Dxattr=false -Ddtrace=false -Dsystemtap=false -Dsysprof=disabled -Doss_fuzz=disabled -Dforce_posix_threads=true"

# Other GNOME cross builds need these as build-machine programs.  Static host
# libraries avoid depending on a host-side GLib installation or runtime path.
port_configure() {
	host_meson -Ddefault_library=static \
		--force-fallback-for=pcre2,libffi,zlib $MESON_OPTS
	if [ ! -f "$BUILD/obj/build.ninja" ]; then
		meson setup "$BUILD/obj" "$SRC" \
			--cross-file "$BUILD/meson-minix.txt" \
			--prefix="$PREFIX" --libdir=lib --buildtype=release \
			-Dbuild.pkg_config_path="$HOST/lib/pkgconfig" \
			-Ddefault_library=shared $MESON_OPTS
	fi
}
