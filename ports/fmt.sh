# fmt: C++ formatting library, shared for use by spdlog.
COMMENT="Modern C++ formatting library"
HOMEPAGE=https://fmt.dev/
LICENSE=mit
CATEGORIES=devel
VERSION=10.2.1
URL=https://github.com/fmtlib/fmt/archive/refs/tags/$VERSION.tar.gz
TARBALL=fmt-$VERSION.tar.gz

port_configure() {
	if [ ! -f "$BUILD/obj/build.ninja" ]; then
		cmake -G Ninja -S "$SRC" -B "$BUILD/obj" \
			-DCMAKE_TOOLCHAIN_FILE="$HERE/cross/cmake-minix.cmake" \
			-DCMAKE_INSTALL_PREFIX="$PREFIX" \
			-DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_BUILD_TYPE=Release \
			-DBUILD_SHARED_LIBS=ON -DFMT_INSTALL=ON \
			-DFMT_DOC=OFF -DFMT_TEST=OFF -DFMT_FUZZ=OFF \
			-DFMT_CUDA_TEST=OFF -DFMT_MODULE=OFF
	fi
}
port_build() { ninja -C "$BUILD/obj"; }
port_install() {
	DESTDIR="$DESTDIR" ninja -C "$BUILD/obj" install
}
