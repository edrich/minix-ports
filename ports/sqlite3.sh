# SQLite 3: libsoup's cookie and HSTS databases, WebKit's storage.  The
# amalgamation tarball with its autoconf build; library only, no shell
# readline, no TCL.
COMMENT="SQL database engine in a C library"
HOMEPAGE=https://www.sqlite.org/
LICENSE=public-domain
CATEGORIES=databases
VERSION=3.46.1
URL=https://www.sqlite.org/2024/sqlite-autoconf-3460100.tar.gz
SRCNAME=sqlite-autoconf-3460100
TARBALL=sqlite-autoconf-3460100.tar.gz

port_configure() {
	autotools_configure --enable-shared --disable-static \
		--disable-readline --disable-editline --enable-threadsafe \
		--disable-static-shell
}
port_build() { autotools_build; }
port_install() { autotools_install; }
