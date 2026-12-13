# ICU 74: Unicode and locale support (WebKit and HarfBuzz's ICU
# integration need it).  Cross build: ICU's build runs its own tools (data
# packaging, genrb, ...), so a native ICU of the same version is built
# first (build/<arch>/icu/host) and passed as --with-cross-build.  The
# full data library (libicudata, ~30 MB) is installed; tests, samples and
# the target tools are not.
# Patch: MINIX is a BSD for ICU's platform header (NetBSD's timezone
# variable) and uses the Linux makefile fragment (mh-linux).
# _NETBSD_SOURCE: ICU sets _XOPEN_SOURCE 600, which hides C99 functions
# (isblank, vfscanf, scalbn, ...) that libstdc++'s <cctype>/<cmath> need.
COMMENT="International Components for Unicode"
HOMEPAGE=https://icu.unicode.org/
LICENSE=unicode
CATEGORIES=textproc
VERSION=74.2
URL=https://github.com/unicode-org/icu/releases/download/release-74-2/icu4c-74_2-src.tgz
SRCNAME=icu
TARBALL=icu4c-74_2-src.tgz

icu_host() {
	_h="$BUILD/host"
	[ -f "$_h/bin/icupkg" ] && [ -f "$_h/lib/libicudata.so" ] && return 0
	mkdir -p "$_h"
	(cd "$_h" && env -u ARCH CC=cc CXX=c++ "$SRC/source/configure" \
		--disable-tests --disable-samples --disable-extras &&
	 make -j"$(nproc)")
}

port_configure() {
	icu_host
	if [ ! -f "$BUILD/obj/Makefile" ]; then
		mkdir -p "$BUILD/obj"
		(cd "$BUILD/obj" && "$SRC/source/configure" \
			--host="$TARGET" --build="$(cc -dumpmachine)" \
			--prefix="$PREFIX" --libdir="$PREFIX/lib" \
			--with-cross-build="$BUILD/host" \
			--enable-shared --disable-static \
			--disable-tests --disable-samples --disable-extras \
			--disable-tools \
			CC="$TARGET-gcc --sysroot=$SYSROOT" \
			CXX="$TARGET-g++ --sysroot=$SYSROOT" \
			CPPFLAGS="-D_NETBSD_SOURCE" \
			LDFLAGS="-Wl,-rpath,$PREFIX/lib -Wl,-z,noexecstack")
	fi
}
port_build() { make -C "$BUILD/obj" -j"$(nproc)"; }
port_install() { make -C "$BUILD/obj" install DESTDIR="$DESTDIR"; }
