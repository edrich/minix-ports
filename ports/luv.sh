# luv 1.53.0-1: libuv bindings for Lua (neovim's vim.uv).  Static library
# against the system lua 5.1 and libuv ports; lua-compat-5.3 (headers
# only) is fetched next to it.  Unpatched.
COMMENT="libuv bindings for Lua"
HOMEPAGE=https://github.com/luvit/luv
LICENSE=apache-2.0
CATEGORIES="lang devel"
VERSION=1.53.0-1
URL=https://github.com/luvit/luv/archive/$VERSION.tar.gz
TARBALL=luv-$VERSION.tar.gz
COMPAT53=0.13
COMPAT53_URL=https://github.com/lunarmodules/lua-compat-5.3/archive/v$COMPAT53.tar.gz

port_configure() {
	_c="$HERE/src/lua-compat-5.3-$COMPAT53"
	if [ ! -d "$_c" ]; then
		_t="$HERE/src/lua-compat-5.3-$COMPAT53.tar.gz"
		[ -f "$_t" ] || curl -sSfL -o "$_t" "$COMPAT53_URL"
		tar -C "$HERE/src" -xzf "$_t"
	fi
	if [ ! -f "$BUILD/obj/build.ninja" ]; then
		cmake -G Ninja -S "$SRC" -B "$BUILD/obj" \
			-DCMAKE_TOOLCHAIN_FILE="$HERE/cross/cmake-minix.cmake" \
			-DCMAKE_INSTALL_PREFIX="$PREFIX" \
			-DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_BUILD_TYPE=Release \
			-DCMAKE_POSITION_INDEPENDENT_CODE=ON \
			-DLUA_BUILD_TYPE=System -DWITH_LUA_ENGINE=Lua \
			-DLUA_COMPAT53_DIR="$_c" -DWITH_SHARED_LIBUV=ON \
			-DBUILD_STATIC_LIBS=ON -DBUILD_MODULE=OFF \
			-DLUA_INCLUDE_DIR="$SYSROOT$PREFIX/include/lua5.1" \
			-DLUA_LIBRARY="$SYSROOT$PREFIX/lib/liblua5.1.a" \
			-DLIBUV_INCLUDE_DIR="$SYSROOT$PREFIX/include" \
			-DLIBUV_LIBRARIES="$SYSROOT$PREFIX/lib/libuv.a"
	fi
}
port_build() { ninja -C "$BUILD/obj"; }
port_install() { DESTDIR="$DESTDIR" ninja -C "$BUILD/obj" install; }
