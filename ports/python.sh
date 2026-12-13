# CPython 3.14: the Python kitty embeds (and runs most of itself in).
# Cross build: CPython's build runs Python (code generators, compileall of
# the standard library) and needs one of the same version, so a native
# build is made first into host/python (not on PATH: the container's own
# python3 stays the one meson and the scripts use).
# Patch: configure knows the minix host (system "Minix", treated like
# NetBSD for shared libraries).  config.site: the answers configure cannot
# test when cross compiling, no minix/config.h (autoconf would define
# _POSIX_SOURCE for MINIX, which hides most of libc) and no <libutil.h>
# (MINIX's lacks forkpty; <util.h> has it) and no kqueue (<sys/event.h>
# is there, the call is not).  pymalloc instead of mimalloc
# (it wants a thread pointer; MINIX TLS is emulated).  The NetBSD code
# paths serve MINIX for thread names and ids (_lwp_self), the CPU count
# (sysctl hw.ncpu) and link() following symbolic links.
# Shared libpython; the test suite, tkinter and idle are not installed.
COMMENT="Python 3 programming language"
HOMEPAGE=https://www.python.org/
LICENSE=python-software-foundation
CATEGORIES=lang
VERSION=3.14.11
URL=https://www.python.org/ftp/python/$VERSION/Python-$VERSION.tar.xz
SRCNAME=Python-$VERSION
TARBALL=Python-$VERSION.tar.xz
PYV=3.14

python_host() {
	_h="$BUILD/host"
	[ -x "$HOST/python/bin/python$PYV" ] && return 0
	mkdir -p "$_h"
	(cd "$_h" && env -u ARCH CC=cc "$SRC/configure" \
		--prefix="$HOST/python" --without-ensurepip \
		--disable-test-modules &&
	 make -j"$(nproc)" && make altinstall)
}

port_configure() {
	python_host
	if [ ! -f "$BUILD/obj/Makefile" ]; then
		mkdir -p "$BUILD/obj"
		cat > "$BUILD/config.site" <<'EOF'
ac_cv_header_minix_config_h=no
ac_cv_header_libutil_h=no
ac_cv_func_kqueue=no
ac_cv_file__dev_ptmx=no
ac_cv_file__dev_ptc=no
ac_cv_buggy_getaddrinfo=no
EOF
		(cd "$BUILD/obj" && CONFIG_SITE="$BUILD/config.site" \
		 "$SRC/configure" \
			--host="$TARGET" --build="$(cc -dumpmachine)" \
			--prefix="$PREFIX" --libdir="$PREFIX/lib" \
			--with-build-python="$HOST/python/bin/python$PYV" \
			--enable-shared --without-ensurepip \
			--disable-test-modules --with-pkg-config=yes \
			--without-mimalloc \
			CC="$TARGET-gcc --sysroot=$SYSROOT" \
			CXX="$TARGET-g++ --sysroot=$SYSROOT" \
			CPPFLAGS="-I$SYSROOT$PREFIX/include" \
			LDFLAGS="-L$SYSROOT$PREFIX/lib -Wl,-rpath,$PREFIX/lib -Wl,-z,noexecstack" \
			PKG_CONFIG="$TARGET-pkg-config")
	fi
}
port_build() { make -C "$BUILD/obj" -j"$(nproc)"; }
port_install() {
	make -C "$BUILD/obj" install DESTDIR="$DESTDIR"
	_l="$DESTDIR$PREFIX/lib/python$PYV"
	rm -rf "$_l/test" "$_l/idlelib" "$_l/tkinter" "$_l/turtledemo"
}
