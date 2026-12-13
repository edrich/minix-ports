# neovim 0.13.0: PUC Lua 5.1 build (PREFER_LUA; LuaJIT is not ported) over
# the libuv, luv, lua, utf8proc and tree-sitter ports.  No unibilium
# (neovim's built-in terminfo entries; MINIX's terminfo is a NetBSD .cdb
# database unibilium cannot read), no gettext, no wasmtime.  iconv is in
# libc (CMake has no Minix platform file: /usr/include is given by hand).
# FindLibuv's check_library_exists() cannot link under the ports' CMake
# toolchain (static try-compiles) and "finds" every library: preset them.
# CMake does not set UNIX for the unknown Minix system: neovim's config.h
# and its if(UNIX) link of libm and libutil (forkpty) need it.  Threads:
# -lpthread (NetBSD libpthread, kernel threads) by hand.  No execinfo
# backtraces.
#
# Cross-building: neovim runs generators at build time.  A native neovim
# (its own bundled dependencies, LuaJIT) is built once into host/nvim and
# provides LUA_GEN_PRG (luajit), NLUA0_HOST_PRG (nlua0 for that luajit) and
# NVIM_HOST_PRG (help tags).  COMPILE_LUA=OFF: PUC Lua bytecode depends on
# the word size, so the host could not precompile it for i386.
# Tree-sitter parsers (the ones neovim bundles, versions and SHA-256 from
# its cmake.deps/deps.txt) are built as shared objects into
# lib/nvim/parser.
COMMENT="Vim-fork focused on extensibility and usability"
HOMEPAGE=https://neovim.io/
LICENSE="apache-2.0 AND vim-license"
CATEGORIES=editors
VERSION=0.13.0
URL=https://github.com/neovim/neovim/archive/v$VERSION.tar.gz
TARBALL=neovim-$VERSION.tar.gz

NV_PARSERS="
c https://github.com/tree-sitter-grammars/tree-sitter-c/archive/v0.24.3.tar.gz 5dfc26299754bfec28fc91db880a16b32c67be28eef728222978b5ae923a00f7
diff https://github.com/tree-sitter-grammars/tree-sitter-diff/archive/v0.2.0.tar.gz 6092f7fd11e186d96d3c130fdbe8d03cfc426ee9cc62cf4a2112571b1b0372e6
lua https://github.com/tree-sitter-grammars/tree-sitter-lua/archive/v0.5.0.tar.gz cf01b93f4b61b96a6d27942cf28eeda4cbce7d503c3bef773a8930b3d778a2d9
vim https://github.com/tree-sitter-grammars/tree-sitter-vim/archive/v0.8.1.tar.gz 93cafb9a0269420362454ace725a118ff1c3e08dcdfdc228aa86334b54d53c2a
vimdoc https://github.com/neovim/tree-sitter-vimdoc/archive/v4.3.0.tar.gz 4c46119abf86fcb29bc66878eb9a37666a936589769bea2b76308cd2119dfaf5
query https://github.com/tree-sitter-grammars/tree-sitter-query/archive/v0.8.0.tar.gz c2b23b9a54cffcc999ded4a5d3949daf338bebb7945dece229f832332e6e6a7d
markdown https://github.com/tree-sitter-grammars/tree-sitter-markdown/archive/v0.5.4.tar.gz 481ce2c1cce7b1130bc8455c186052bd0fa461f1ff488666994c6a3da7fca2ac
"

nv_host() {	# native neovim for the generators (once, shared by both ARCHes)
	_h="$HERE/build/neovim-host"
	[ -x "$_h/build/bin/nvim" ] && return 0
	(
		unset ARCH
		cmake -G Ninja -S "$SRC/cmake.deps" -B "$_h/.deps" \
			-DCMAKE_BUILD_TYPE=Release -DUSE_BUNDLED_TS_PARSERS=OFF \
			-DUSE_BUNDLED_GETTEXT=OFF -DUSE_BUNDLED_LIBICONV=OFF
		cmake --build "$_h/.deps"
		cmake -G Ninja -S "$SRC" -B "$_h/build" \
			-DCMAKE_BUILD_TYPE=Release -DDEPS_PREFIX="$_h/.deps/usr" \
			-DENABLE_LIBINTL=OFF -DENABLE_TRANSLATIONS=OFF
		ninja -C "$_h/build" nvim_bin nlua0
	)
}

nv_parsers() {	# fetch, check and build the tree-sitter parsers
	_pd="$HERE/src/neovim-parsers"
	mkdir -p "$_pd" "$BUILD/parser"
	echo "$NV_PARSERS" | while read -r _n _u _s; do
		[ -n "$_n" ] || continue
		_t="$_pd/tree-sitter-$_n.tar.gz"
		[ -f "$_t" ] || curl -sSfL -o "$_t" "$_u"
		echo "$_s  $_t" | sha256sum -c --quiet - ||
			{ echo "neovim: bad checksum $_t" >&2; exit 1; }
		[ -d "$_pd/$_n" ] || { mkdir -p "$_pd/$_n" &&
			tar -C "$_pd/$_n" --strip-components=1 -xzf "$_t"; }
		if [ "$_n" = markdown ]; then
			nv_parser markdown "$_pd/$_n/tree-sitter-markdown/src"
			nv_parser markdown_inline \
				"$_pd/$_n/tree-sitter-markdown-inline/src"
		else
			nv_parser "$_n" "$_pd/$_n/src"
		fi
	done
}
nv_parser() {	# <lang> <src dir>
	_o="$BUILD/parser/$1.so"
	[ -f "$_o" ] && return 0
	_f="$2/parser.c"
	[ -f "$2/scanner.c" ] && _f="$_f $2/scanner.c"
	$TARGET-gcc --sysroot="$SYSROOT" -O2 -fPIC -shared -std=c11 \
		-I"$2" -o "$_o" $_f
}

port_configure() {
	nv_host
	_h="$HERE/build/neovim-host"
	_nlua0=$(ls "$_h"/build/lib/libnlua0.so "$_h"/build/lib/nlua0.so \
		2>/dev/null | head -1)
	if [ ! -f "$BUILD/obj/build.ninja" ]; then
		cmake -G Ninja -S "$SRC" -B "$BUILD/obj" \
			-DCMAKE_TOOLCHAIN_FILE="$HERE/cross/cmake-minix.cmake" \
			-DCMAKE_INSTALL_PREFIX="$PREFIX" \
			-DCMAKE_PREFIX_PATH="$PREFIX" \
			-DCMAKE_BUILD_TYPE=Release \
			-DPREFER_LUA=ON -DCOMPILE_LUA=OFF \
			-DENABLE_LIBINTL=OFF -DENABLE_TRANSLATIONS=OFF \
			-DENABLE_UNIBILIUM=OFF -DENABLE_WASMTIME=OFF \
			-DICONV_INCLUDE_DIR="$SYSROOT/usr/include" \
			-DHAVE_LIBDL=OFF -DHAVE_LIBKSTAT=OFF -DHAVE_LIBKVM=OFF \
			-DHAVE_LIBNSL=OFF -DHAVE_LIBPERFSTAT=OFF -DHAVE_LIBRT=OFF \
			-DHAVE_LIBSENDFILE=OFF \
			-DUNIX=1 -DHAVE_EXECINFO_BACKTRACE=OFF -DLUA_MATH_LIBRARY="$SYSROOT/usr/lib/libm.so" \
			-DCMAKE_C_STANDARD_LIBRARIES="-lpthread" \
			-DLUA_PRG="$_h/.deps/usr/bin/luajit" \
			-DLUA_GEN_PRG="$_h/.deps/usr/bin/luajit" \
			-DNLUA0_HOST_PRG="$_nlua0" \
			-DNVIM_HOST_PRG="$_h/build/bin/nvim"
	fi
}
port_build() {
	ninja -C "$BUILD/obj"
	nv_parsers
}
port_install() {
	DESTDIR="$DESTDIR" ninja -C "$BUILD/obj" install
	mkdir -p "$DESTDIR$PREFIX/lib/nvim/parser"
	cp "$BUILD"/parser/*.so "$DESTDIR$PREFIX/lib/nvim/parser/"
}
