# libuv 1.53.0: event loop library for neovim (and luv).  The patch adds a
# MINIX platform: src/unix/minix.c (procfs system information), the
# posix-poll backend like Haiku/QNX, and NetBSD's thread-name calls.  The
# threadpool runs on real worker threads since MINIX has kernel threads
# (Phase 13.5; before, work ran inline).  Static library.
COMMENT="Cross-platform asynchronous I/O library"
HOMEPAGE=https://libuv.org/
LICENSE=mit
CATEGORIES=devel
VERSION=1.53.0
URL=https://github.com/libuv/libuv/archive/v$VERSION.tar.gz
TARBALL=libuv-$VERSION.tar.gz

port_configure() {
	if [ ! -f "$BUILD/obj/build.ninja" ]; then
		cmake -G Ninja -S "$SRC" -B "$BUILD/obj" \
			-DCMAKE_TOOLCHAIN_FILE="$HERE/cross/cmake-minix.cmake" \
			-DCMAKE_INSTALL_PREFIX="$PREFIX" \
			-DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_BUILD_TYPE=Release \
			-DCMAKE_POSITION_INDEPENDENT_CODE=ON \
			-DLIBUV_BUILD_SHARED=OFF -DLIBUV_BUILD_TESTS=OFF \
			-DLIBUV_BUILD_BENCH=OFF
	fi
}
port_build() { ninja -C "$BUILD/obj"; }
port_install() { DESTDIR="$DESTDIR" ninja -C "$BUILD/obj" install; }
