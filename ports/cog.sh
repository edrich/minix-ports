# cog 0.18: a small single-window WPE WebKit browser (Phase 13.6).  The
# Wayland platform plug-in (cog on Hyprland/weston) and the headless one
# (gates); no DRM/KMS, GTK4 or X11 platforms, docs or man pages.
COMMENT="Small single-window web browser based on WPE WebKit"
HOMEPAGE=https://github.com/Igalia/cog
LICENSE=mit
CATEGORIES=www
DEPENDS="glib-networking shared-mime-info"
VERSION=0.18.4
URL=https://wpewebkit.org/releases/cog-$VERSION.tar.xz
EXTRA_CFLAGS="-D_NETBSD_SOURCE"
MESON_OPTS="-Dplatforms=headless,wayland -Dprograms=true -Dwpe_api=2.0 -Dmanpages=false -Ddocumentation=false -Dplugin_path=/usr/pkg/lib/cog/modules"
