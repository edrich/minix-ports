# glib-networking: GIO's TLS backend (OpenSSL), used by libsoup for https.
# Installed as a GIO module (lib/gio/modules); no libproxy or GNOME proxy
# settings, no GnuTLS.
VERSION=2.78.1
URL=https://download.gnome.org/sources/glib-networking/2.78/glib-networking-$VERSION.tar.xz
EXTRA_CFLAGS="-D_NETBSD_SOURCE"
MESON_OPTS="-Dgnutls=disabled -Dopenssl=enabled -Dlibproxy=disabled -Dgnome_proxy=disabled -Dinstalled_tests=false -Denvironment_proxy=enabled"
