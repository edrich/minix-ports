# xxHash: fast non-cryptographic hashes (kitty's caches).  Its plain
# Makefile builds libxxhash.so and xxhsum; unpatched.  The rpath matters:
# libxxhash needs libgcc_s, and loaded first (kitty) without one it would
# bind the base system's older /usr/lib/libgcc_s for every later library.
COMMENT="Extremely fast non-cryptographic hash algorithm"
HOMEPAGE=https://xxhash.com/
LICENSE="2-clause-bsd AND gnu-gpl-v2"
CATEGORIES=devel
VERSION=0.8.4
URL=https://github.com/Cyan4973/xxHash/archive/refs/tags/v$VERSION.tar.gz
TARBALL=xxHash-$VERSION.tar.gz
SRCNAME=xxHash-$VERSION
port_configure() { :; }
xx_make() {
	make -C "$SRC" CC="$TARGET-gcc --sysroot=$SYSROOT" AR="$TARGET-ar" \
		UNAME=NetBSD PREFIX="$PREFIX" \
		PKGCONFIGDIR="$PREFIX/lib/pkgconfig" \
		LDFLAGS="-Wl,-rpath,$PREFIX/lib -Wl,-z,noexecstack" "$@"
}
port_build() {
	make -C "$SRC" clean >/dev/null
	xx_make -j"$(nproc)" libxxhash.so libxxhash.pc
}
port_install() {
	# The same flags: the object cache is keyed by them (else a relink).
	xx_make DESTDIR="$DESTDIR" install_libxxhash \
		install_libxxhash.includes install_libxxhash.pc
}
