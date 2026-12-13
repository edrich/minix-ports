# LLVM 17.0.6 (Phase 12): static libraries for Mesa's llvmpipe, i.e. the
# gallivm JIT that compiles shaders to x86 code (softpipe interprets them).
# X86 target only; no tools, zlib/zstd, libxml2 or terminfo.
#
# Cross build: tablegen runs on the build machine, so a native LLVM of the
# same version and configuration is built first (build/llvm-host:
# llvm-tblgen, llvm-min-tblgen, llvm-config).  Its llvm-config, wrapped by
# llvm-config-minix (installed to host/bin/<target>-llvm-config), answers
# Mesa's meson for the target: same libraries and components, paths in
# the sysroot.  Try-compiles link executables (MINIX_TRY_COMPILE_EXE) so
# LLVM's function checks are right.  LLVM_ENABLE_THREADS=ON since MINIX
# has kernel threads (Phase 13.5): with it off LLVM's mutexes are no-ops,
# and two threads JIT-compiling shaders at once would corrupt its state.
# (The host build only runs tablegen and keeps threads off.)
COMMENT="LLVM compiler infrastructure libraries (for Mesa llvmpipe)"
HOMEPAGE=https://llvm.org/
LICENSE="apache-2.0 WITH llvm-exception"
CATEGORIES="lang devel"
VERSION=17.0.6
URL=https://github.com/llvm/llvm-project/releases/download/llvmorg-$VERSION/llvm-project-$VERSION.src.tar.xz
SRCNAME=llvm-project-$VERSION.src
TARBALL=llvm-project-$VERSION.src.tar.xz

LLVM_COMMON="-DCMAKE_BUILD_TYPE=Release -DLLVM_TARGETS_TO_BUILD=X86 \
	-DLLVM_ENABLE_PROJECTS= -DLLVM_ENABLE_RTTI=OFF \
	-DLLVM_ENABLE_ASSERTIONS=OFF -DLLVM_ENABLE_ZLIB=OFF \
	-DLLVM_ENABLE_ZSTD=OFF -DLLVM_ENABLE_LIBXML2=OFF \
	-DLLVM_ENABLE_TERMINFO=OFF -DLLVM_ENABLE_LIBEDIT=OFF \
	-DLLVM_ENABLE_LIBPFM=OFF -DLLVM_ENABLE_FFI=OFF \
	-DLLVM_ENABLE_BINDINGS=OFF -DLLVM_INCLUDE_TESTS=OFF \
	-DLLVM_INCLUDE_EXAMPLES=OFF -DLLVM_INCLUDE_BENCHMARKS=OFF \
	-DLLVM_INCLUDE_DOCS=OFF -DLLVM_BUILD_LLVM_DYLIB=OFF"

llvm_triple() {
	case "$ARCH" in
		i386) echo i686-unknown-minix ;;
		amd64) echo x86_64-unknown-minix ;;
	esac
}

llvm_host() {
	_h="$HERE/build/llvm-host"
	# No run path ($ORIGIN/../lib): the llvm-config copy in host/llvm-<arch>
	# has lib linked to the target's libraries.
	[ -x "$_h/bin/llvm-config" ] && [ -x "$_h/bin/llvm-min-tblgen" ] &&
	    grep -q 'CMAKE_SKIP_RPATH:BOOL=ON' "$_h/CMakeCache.txt" && return 0
	(unset ARCH
	 cmake -G Ninja -S "$SRC/llvm" -B "$_h" $LLVM_COMMON \
		-DLLVM_ENABLE_THREADS=OFF -DCMAKE_SKIP_RPATH=ON
	 ninja -C "$_h" llvm-tblgen llvm-min-tblgen llvm-config)
}

port_configure() {
	llvm_host
	_triple=$(llvm_triple)
	if [ ! -f "$BUILD/obj/build.ninja" ]; then
		MINIX_TRY_COMPILE_EXE=1 cmake -G Ninja -S "$SRC/llvm" \
			-B "$BUILD/obj" $LLVM_COMMON \
			-DCMAKE_TOOLCHAIN_FILE="$HERE/cross/cmake-minix.cmake" \
			-DCMAKE_INSTALL_PREFIX="$PREFIX" \
			-DUNIX=1 \
			-DLLVM_HOST_TRIPLE=$_triple \
			-DLLVM_NATIVE_TOOL_DIR="$HERE/build/llvm-host/bin" \
			-DLLVM_ENABLE_THREADS=ON -DLLVM_ENABLE_PIC=ON \
			-DLLVM_BUILD_TOOLS=OFF -DLLVM_BUILD_UTILS=OFF \
			-DLLVM_TOOL_LTO_BUILD=OFF -DLLVM_TOOL_REMARKS_SHLIB_BUILD=OFF
	fi
}
port_build() { ninja -C "$BUILD/obj" llvm-libraries; }
port_install() {
	DESTDIR="$DESTDIR" ninja -C "$BUILD/obj" install-llvm-libraries \
		install-llvm-headers install-cmake-exports
	_l="$HOST/llvm-$ARCH"
	mkdir -p "$HOST/bin" "$_l/bin"
	cp "$HERE/build/llvm-host/bin/llvm-config" "$_l/bin/"
	ln -sfn "$SYSROOT$PREFIX/lib" "$_l/lib"
	ln -sfn "$SYSROOT$PREFIX/include" "$_l/include"
	sed -e "s|@TARGET@|$TARGET|g" -e "s|@SYSROOT@|$SYSROOT|g" \
	    -e "s|@L@|$_l|g" -e "s|@TRIPLE@|$(llvm_triple)|g" \
	    "$HERE/cross/llvm-config-minix.in" > "$HOST/bin/$TARGET-llvm-config"
	chmod +x "$HOST/bin/$TARGET-llvm-config"
}
