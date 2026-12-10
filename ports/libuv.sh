# libuv 1.53.0: event loop library for neovim (and luv).  The patch adds a
# MINIX platform: src/unix/minix.c (procfs system information), the
# posix-poll backend like Haiku/QNX, and a synchronous threadpool - MINIX
# threads are cooperative, so a worker could never run while the loop
# blocks in poll(); work runs inline and its completion still goes
# through the loop.  Static library.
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
