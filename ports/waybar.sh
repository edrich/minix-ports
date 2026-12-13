# Waybar 0.9.17: GTK3 layer-shell bar for the wlroots-era Hyprland.
# Keep only generic modules plus wlr/Hyprland support; no sound, tray,
# network, hardware backend, systemd, man pages or tests.
COMMENT="Customizable status bar for Wayland compositors"
HOMEPAGE=https://github.com/Alexays/Waybar
LICENSE=mit
CATEGORIES=wayland
VERSION=0.9.17
URL=https://github.com/Alexays/Waybar/archive/refs/tags/$VERSION.tar.gz
TARBALL=Waybar-$VERSION.tar.gz
SRCNAME=Waybar-$VERSION
REGEN_EXCLUDE="subprojects"
EXTRA_CFLAGS="-D_NETBSD_SOURCE"
MESON_OPTS="-Dlibcxx=false -Dlibinput=disabled -Dlibnl=disabled
 -Dlibudev=disabled -Dlibevdev=disabled -Dpulseaudio=disabled
 -Dupower_glib=disabled -Dmpris=disabled -Dsystemd=disabled
 -Ddbusmenu-gtk=disabled -Dman-pages=disabled -Dmpd=disabled
 -Dgtk-layer-shell=enabled -Drfkill=disabled -Dsndio=disabled
 -Dlogind=disabled -Dtests=disabled -Djack=disabled
 -Dwireplumber=disabled -Dexperimental=true"

port_configure() {
	if [ ! -f "$BUILD/obj/build.ninja" ]; then
		meson setup "$BUILD/obj" "$SRC" \
			--cross-file "$BUILD/meson-minix.txt" \
			--prefix="$PREFIX" --libdir=lib --buildtype=release \
			-Dbuild.pkg_config_path="$HOST/lib/pkgconfig" \
			-Ddefault_library=shared --wrap-mode=nofallback $MESON_OPTS
	fi
}
