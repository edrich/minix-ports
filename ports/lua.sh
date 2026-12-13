# lua 5.1.5 (PUC Lua): the Lua neovim embeds on MINIX (neovim's
# PREFER_LUA build; LuaJIT is not ported).  Static liblua5.1.a + headers in
# include/lua5.1 (CMake's FindLua and pkg-config "lua5.1" find them) and
# the lua5.1 interpreter for the guest.  Unpatched.
COMMENT="Lua 5.1 scripting language (as embedded by Neovim)"
HOMEPAGE=https://www.lua.org/
LICENSE=mit
CATEGORIES=lang
VERSION=5.1.5
URL=https://www.lua.org/ftp/lua-$VERSION.tar.gz

LUA_CORE="lapi lcode ldebug ldo ldump lfunc lgc llex lmem lobject lopcodes
	lparser lstate lstring ltable ltm lundump lvm lzio lauxlib lbaselib
	ldblib liolib lmathlib loslib ltablib lstrlib loadlib linit"

lua_objs() {	# <cc> <objdir> <cflags...>
	_cc=$1; _o=$2; shift 2
	mkdir -p "$_o"
	for _f in $LUA_CORE; do
		$_cc "$@" -c "$SRC/src/$_f.c" -o "$_o/$_f.o"
	done
}

port_configure() { :; }
port_build() {
	# MINIX: POSIX + dlopen (in libc), modules under /usr/pkg
	_cf="-O2 -fPIC -DLUA_USE_POSIX -DLUA_USE_DLOPEN -DLUA_ROOT=\"$PREFIX/\""
	lua_objs "$TARGET-gcc --sysroot=$SYSROOT" "$BUILD/obj" $_cf
	rm -f "$BUILD/obj/liblua5.1.a"
	$TARGET-ar rcs "$BUILD/obj/liblua5.1.a" "$BUILD"/obj/l*.o
	$TARGET-gcc --sysroot="$SYSROOT" $_cf -o "$BUILD/obj/lua5.1" \
		"$SRC/src/lua.c" "$BUILD/obj/liblua5.1.a" -lm -Wl,-E
}
port_install() {
	_p="$DESTDIR$PREFIX"
	mkdir -p "$_p/bin" "$_p/lib/pkgconfig" "$_p/include/lua5.1"
	cp "$BUILD/obj/lua5.1" "$_p/bin/"
	cp "$BUILD/obj/liblua5.1.a" "$_p/lib/"
	for _h in lua.h luaconf.h lualib.h lauxlib.h; do
		cp "$SRC/src/$_h" "$_p/include/lua5.1/"
	done
	cp "$SRC/etc/lua.hpp" "$_p/include/lua5.1/"
	cat > "$_p/lib/pkgconfig/lua5.1.pc" <<EOF
prefix=$PREFIX
libdir=\${prefix}/lib
includedir=\${prefix}/include/lua5.1

Name: Lua
Description: Lua 5.1 (static)
Version: $VERSION
Libs: -L\${libdir} -llua5.1 -lm
Cflags: -I\${includedir}
EOF
}
