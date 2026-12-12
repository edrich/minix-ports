# libsoup 3: HTTP client library (WebKit's network process).  HTTP/2
# through nghttp2, cookies/HSTS in sqlite3, public suffixes from libpsl.
# TLS comes from glib-networking (GIO module) at run time.  No GSSAPI,
# NTLM, Brotli, sysprof, introspection, Vala, docs or tests.
VERSION=3.4.4
URL=https://download.gnome.org/sources/libsoup/3.4/libsoup-$VERSION.tar.xz
SRCNAME=libsoup-$VERSION
EXTRA_CFLAGS="-D_NETBSD_SOURCE"
MESON_OPTS="-Dgssapi=disabled -Dntlm=disabled -Dbrotli=disabled -Dtls_check=false -Dintrospection=disabled -Dvapi=disabled -Ddocs=disabled -Dtests=false -Dautobahn=disabled -Dsysprof=disabled -Dpkcs11_tests=disabled"
