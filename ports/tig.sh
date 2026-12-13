# tig 2.6.1: text-mode interface for git (Phase 11; stands in for lazygit,
# which needs Go).  Over the base system's NetBSD curses (wide-character)
# + terminfo; no PCRE (libc regex), no readline.  tig's Makefile builds in
# the source tree: in-tree build on a copy.
COMMENT="Text-mode interface for git"
HOMEPAGE=https://jonas.github.io/tig/
LICENSE=gnu-gpl-v2
CATEGORIES=devel
DEPENDS=git
VERSION=2.6.1
URL=https://github.com/jonas/tig/releases/download/tig-$VERSION/tig-$VERSION.tar.gz

port_configure() {
	mkdir -p "$BUILD/obj"
	cp -au "$SRC/." "$BUILD/obj/"
	if [ ! -f "$BUILD/obj/config.make" ]; then
		(cd "$BUILD/obj" && ./configure \
			--host="$TARGET" --build="$(cc -dumpmachine)" \
			--prefix="$PREFIX" --sysconfdir="$PREFIX/etc" \
			--without-pcre --without-readline \
			CC="$TARGET-gcc --sysroot=$SYSROOT" \
			CURSES_LIBS="-lcurses -lterminfo" CURSES_CFLAGS= \
			LDFLAGS="-Wl,-z,noexecstack")
	fi
}
port_build() { make -C "$BUILD/obj" -j"$(nproc)" V=1; }
port_install() { make -C "$BUILD/obj" install DESTDIR="$DESTDIR"; }
