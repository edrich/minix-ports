# kitty 0.48: the GPU terminal emulator (OpenGL 3.1 core through EGL on
# Wayland; llvmpipe here).  kitty is a C core (glfw, fast_data_types) that
# embeds Python (the python port) for most of its logic.  0.48 is the last
# release with plain GLSL shaders: from 0.49 on, the build runs the freshly
# built kitty to generate them with the Slang compiler, which a cross build
# cannot do.
# Cross build: kitty's setup.py runs under the host python of the python
# port (same version) and builds the extension modules with the cross gcc;
# KITTY_CROSS_PLATFORM=minix tells it the target (patch): the Wayland
# backend only (no X11), no libGL (Mesa without GLX: GL comes through
# eglGetProcAddress), no -lrt/-ldl.  The Go "kitten" helper is not built
# (Go has no MINIX port): minix/kitten.py (patch) stands in for the
# internal commands kitty runs (__atexit__, __watch_conf__,
# __hold_till_enter__, __show_error__); the ssh, icat, themes, ...
# kittens are missing.  kitty bundles the Symbols Nerd Font (fetched here).
# Compiler warnings are not errors (--ignore-compiler-warnings: GCC 13's
# false positives); checked by hand: no -Wchar-subscripts or implicit
# declarations left.
VERSION=0.48.2
URL=https://github.com/kovidgoyal/kitty/releases/download/v$VERSION/kitty-$VERSION.tar.xz
NF_VERSION=3.5.1
PYV=3.14

port_configure() {
	_t="$HERE/src/NerdFontsSymbolsOnly-$NF_VERSION.tar.xz"
	[ -f "$_t" ] || curl -sSfL -o "$_t" \
	    https://github.com/ryanoasis/nerd-fonts/releases/download/v$NF_VERSION/NerdFontsSymbolsOnly.tar.xz
}
port_build() {
	# setup.py builds in its source tree: build in a copy (src/ stays
	# pristine + patch, for regen-patch.sh).
	rm -rf "$BUILD/src" "$BUILD/pkg"
	mkdir -p "$BUILD"
	cp -a "$SRC" "$BUILD/src"
	mkdir -p "$BUILD/src/fonts"
	tar -C "$BUILD/src/fonts" -xf "$HERE/src/NerdFontsSymbolsOnly-$NF_VERSION.tar.xz" \
		SymbolsNerdFontMono-Regular.ttf
	(cd "$BUILD/src" && env KITTY_CROSS_PLATFORM=minix \
		WAYLAND_SCANNER="$HOST/bin/wayland-scanner" \
		CC="$TARGET-gcc --sysroot=$SYSROOT" \
		PKGCONFIG_EXE="$TARGET-pkg-config" \
		LDFLAGS="-L$SYSROOT$PREFIX/lib -Wl,-rpath,$PREFIX/lib -Wl,-z,noexecstack" \
		"$HOST/python/bin/python$PYV" setup.py linux-package \
		--prefix="$BUILD/pkg" --skip-building-kitten \
		--python-compiler-flags="-I$SYSROOT$PREFIX/include/python$PYV" \
		--python-linker-flags="-L$SYSROOT$PREFIX/lib -lpython$PYV" \
		--disable-link-time-optimization --update-check-interval=0 \
		--ignore-compiler-warnings \
		--verbose)
}
port_install() {
	cp -a "$BUILD/pkg/." "$DESTDIR$PREFIX/"
	install -m 755 "$SRC/minix/kitten.py" "$DESTDIR$PREFIX/bin/kitten"
	# kitty sets TERMINFO to lib/kitty/terminfo (ncurses format); NetBSD's
	# libterminfo reads TERMINFO=<path> as the database <path>.cdb: compile
	# it with the OS tooldir's tic (-x: kitty's extended capabilities).
	for _tic in "$HERE"/../obj.docker.$ARCH/tooldir.*/bin/nbtic; do :; done
	"$_tic" -x -o "$DESTDIR$PREFIX/lib/kitty/terminfo.cdb" \
		"$SRC/terminfo/kitty.terminfo"
	chmod 644 "$DESTDIR$PREFIX/lib/kitty/terminfo.cdb"
}
