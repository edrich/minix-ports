# spdlog: C++ logging library using the external fmt port.  No TLS or
# per-call thread-id lookup (MINIX's toolchain uses emulated TLS).
COMMENT="Fast C++ logging library"
HOMEPAGE=https://github.com/gabime/spdlog
LICENSE=mit
CATEGORIES=devel
VERSION=1.14.1
URL=https://github.com/gabime/spdlog/archive/refs/tags/v$VERSION.tar.gz
TARBALL=spdlog-$VERSION.tar.gz

port_configure() {
	if [ ! -f "$BUILD/obj/build.ninja" ]; then
		cmake -G Ninja -S "$SRC" -B "$BUILD/obj" \
			-DCMAKE_TOOLCHAIN_FILE="$HERE/cross/cmake-minix.cmake" \
			-DCMAKE_INSTALL_PREFIX="$PREFIX" \
			-DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_BUILD_TYPE=Release \
			-DCMAKE_PREFIX_PATH="$SYSROOT$PREFIX" \
			-Dfmt_DIR="$SYSROOT$PREFIX/lib/cmake/fmt" \
			-DTHREADS_PREFER_PTHREAD_FLAG=ON -DCMAKE_THREAD_LIBS_INIT=-lpthread \
			-DCMAKE_SHARED_LINKER_FLAGS="-Wl,-rpath,$PREFIX/lib -Wl,-z,noexecstack" \
			-DSPDLOG_BUILD_SHARED=ON -DSPDLOG_INSTALL=ON \
			-DSPDLOG_FMT_EXTERNAL=ON -DSPDLOG_BUILD_ALL=OFF \
			-DSPDLOG_BUILD_EXAMPLE=OFF -DSPDLOG_BUILD_EXAMPLE_HO=OFF \
			-DSPDLOG_BUILD_TESTS=OFF -DSPDLOG_BUILD_TESTS_HO=OFF \
			-DSPDLOG_BUILD_BENCH=OFF -DSPDLOG_NO_TLS=ON \
			-DSPDLOG_NO_THREAD_ID=ON
	fi
}
port_build() { ninja -C "$BUILD/obj"; }
port_install() {
	DESTDIR="$DESTDIR" ninja -C "$BUILD/obj" install
}
