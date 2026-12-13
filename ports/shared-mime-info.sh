# shared-mime-info: the freedesktop.org MIME database.  GLib (GIO) guesses a
# local file's type from it; without it WebKit shows file:// pages as plain
# text.  Data only: the database is generated here with the build machine's
# update-mime-database (from the container image; its output does not depend
# on the architecture), and the tool itself is not installed in the guest.
COMMENT="freedesktop.org shared MIME database"
HOMEPAGE=https://gitlab.freedesktop.org/xdg/shared-mime-info
LICENSE=gnu-gpl-v2
CATEGORIES=databases
VERSION=2.4
URL=https://gitlab.freedesktop.org/xdg/shared-mime-info/-/archive/$VERSION/shared-mime-info-$VERSION.tar.bz2

port_configure() { :; }
port_build() { :; }
port_install() {
	_d="$DESTDIR$PREFIX/share/mime"
	rm -rf "$_d"
	mkdir -p "$_d/packages"
	# The .in file differs from the installed XML only by translations.
	cp "$SRC/data/freedesktop.org.xml.in" "$_d/packages/freedesktop.org.xml"
	update-mime-database "$_d"
}
