#!/bin/sh
# build-port.sh - cross-build one port into rootfs/usr/pkg (guest /usr/pkg).
#
# port_install installs into the port's stage, build/<arch>/<name>/stage
# (DESTDIR), which is then copied into the rootfs: the stage is the
# port's file list, the input of pkg/mkpkg.py (Phase 17).  Configure and
# build still see DESTDIR = the rootfs (netsurf installs its internal
# static libraries there while building); a recipe reads what earlier
# ports installed from $SYSROOT$PREFIX, never from $DESTDIR.
#
#   ./build-port.sh <name> [clean]              # amd64 (default)
#   ARCH=i386 ./build-port.sh <name> [clean]    # 32-bit
#
# Recipe: ports/<name>.sh sets
#   VERSION, URL (tarball), optional SRCNAME (dir inside the tarball,
#   default <name>-<VERSION>), TARBALL (local file name, default the URL's
#   basename), MESON_OPTS (meson -D... options), EXTRA_CFLAGS (extra
#   compiler flags, e.g. -march=pentium4 -mfpmath=sse), MESON_BINARIES
#   (extra [binaries] of the meson cross file, name=path words, e.g.
#   llvm-config=$HOST/bin/$TARGET-llvm-config),
#   and may override port_configure / port_build / port_install.
#   Rust crates (URL a crates.io .crate): CARGO_BINS (binaries to
#   install), CARGO_ARGS (cargo build options, e.g. features), and
#   port_configure/port_build/port_install = cargo_configure/cargo_build/
#   cargo_install (below).
#   A recipe with LOCAL=yes and no URL builds MINIX-specific code kept in
#   local/<name>/ (no download, no patch).
# Patch: patches/<name>-<VERSION>-minix.patch (patch -p1), applied once
# when the source is first extracted into src/.
#
# Run inside the minix-dev container (docker/dev.sh); requires the
# toolchain (build-toolchain.sh) and the sysroot (mksysroot.sh, done
# automatically when missing).

set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
NAME=${1:?usage: build-port.sh <name> [clean]}
# ports/<name>.sh, else an overlay's (pkg/overlays.sh: a distribution's
# own packages).  RECIPE_DIR is the recipe's directory, for its files.
RECIPE="$HERE/ports/$NAME.sh"
if [ ! -f "$RECIPE" ]; then
	for d in $("$HERE/pkg/overlays.sh"); do
		[ -f "$d/$NAME.sh" ] && { RECIPE="$d/$NAME.sh"; break; }
	done
fi
[ -f "$RECIPE" ] || { echo "no recipe for $NAME (ports/, overlays)" >&2; exit 1; }
RECIPE_DIR=$(cd "$(dirname "$RECIPE")" && pwd)

ARCH=${ARCH:-amd64}
case "$ARCH" in
	i386)
		TARGET=i586-elf32-minix
		TC="$HERE/tc/bin"
		SYSROOT="$HERE/sysroot"
		DESTDIR="$HERE/rootfs"
		BUILDROOT="$HERE/build"
		CPU_FAMILY=x86
		CPU=i586
		;;
	amd64)
		TARGET=x86_64-elf64-minix
		TC="$HERE/tc/amd64/bin"
		SYSROOT="$HERE/sysroot-amd64"
		DESTDIR="$HERE/rootfs-amd64"
		BUILDROOT="$HERE/build/amd64"
		CPU_FAMILY=x86_64
		CPU=x86_64
		;;
	*) echo "build-port: unsupported ARCH=$ARCH" >&2; exit 1 ;;
esac
HOST="$HERE/host"		# native build tools (e.g. wayland-scanner)
PREFIX=/usr/pkg
export ARCH
export PATH="$HOST/bin:$TC:$PATH"

[ -d "$SYSROOT/usr" ] || "$HERE/mksysroot.sh"

SRCNAME=
TARBALL=
LOCAL=
URL=
MESON_OPTS=
MESON_BINARIES=
EXTRA_CFLAGS=
CARGO_BINS=
CARGO_ARGS=
. "$RECIPE"
SRCNAME=${SRCNAME:-$NAME-$VERSION}
SRC="$HERE/src/$SRCNAME"
[ "$LOCAL" = yes ] && SRC=${LOCAL_SRC:-$HERE/local/$NAME}
BUILD="$BUILDROOT/$NAME"

if [ "${2:-}" = clean ]; then
	rm -rf "$BUILD"
fi

# Fetch + extract + patch.
if [ "$LOCAL" != yes ]; then
TARBALL="$HERE/src/${TARBALL:-$(basename "$URL")}"
[ -f "$TARBALL" ] || curl -sSfL -o "$TARBALL" "$URL"
fi
if [ ! -d "$SRC" ]; then
	tar -C "$HERE/src" -xf "$TARBALL"
	P="$HERE/patches/$NAME-$VERSION-minix.patch"
	if [ -f "$P" ]; then
		(cd "$SRC" && patch -p1 < "$P")
	fi
fi

mkdir -p "$BUILD"
sed -e "s|@SYSROOT@|$SYSROOT|g" -e "s|@TC@|$TC|g" \
	-e "s|@TARGET@|$TARGET|g" -e "s|@CPU_FAMILY@|$CPU_FAMILY|g" \
	-e "s|@CPU@|$CPU|g" \
	"$HERE/cross/meson-minix.txt.in" > "$BUILD/meson-minix.txt"
for _b in $MESON_BINARIES; do
	sed -i "/^\[binaries\]/a ${_b%%=*} = '${_b#*=}'" "$BUILD/meson-minix.txt"
done
# EXTRA_CFLAGS (recipe): extra C/C++ compiler flags, e.g. code generation
# options, appended to c_args/cpp_args of the cross file.  Changing them
# needs "build-port.sh <name> clean" (meson keeps the configured values).
if [ -n "${EXTRA_CFLAGS:-}" ]; then
	_x=
	for _f in $EXTRA_CFLAGS; do _x="$_x, '$_f'"; done
	sed -i -e "s|^c_args = \['--sysroot=$SYSROOT'|c_args = ['--sysroot=$SYSROOT'$_x|" \
	    -e "s|^cpp_args = \['--sysroot=$SYSROOT'|cpp_args = ['--sysroot=$SYSROOT'$_x|" \
	    "$BUILD/meson-minix.txt"
fi

# Native (build machine) meson build+install into $HOST, for tools that
# cross builds need to run, e.g. host_meson <dir> [-Doption...].
host_meson() {
	_b="$BUILD/native"
	if [ ! -f "$_b/build.ninja" ]; then
		meson setup "$_b" "$SRC" --prefix="$HOST" --libdir=lib \
			--buildtype=release "$@"
	fi
	ninja -C "$_b" install
}

# GNU autotools (configure script in the tarball).
autotools_configure() {
	if [ ! -f "$BUILD/obj/Makefile" ]; then
		mkdir -p "$BUILD/obj"
		(cd "$BUILD/obj" && "$SRC/configure" \
			--host="$TARGET" --build="$(cc -dumpmachine)" \
			--prefix="$PREFIX" --libdir="$PREFIX/lib" \
			CC="$TARGET-gcc --sysroot=$SYSROOT" \
			CXX="$TARGET-g++ --sysroot=$SYSROOT" \
			CPPFLAGS="-I$SYSROOT$PREFIX/include" \
			LDFLAGS="-L$SYSROOT$PREFIX/lib -Wl,-rpath,$PREFIX/lib -Wl,-z,noexecstack" \
			PKG_CONFIG="$TARGET-pkg-config" \
			"$@")
		fix_libtool "$BUILD/obj/libtool"
	fi
}

# libtool does not know that MINIX has ELF shared libraries (host_os
# "minix" -> build_libtool_libs=no, i.e. static only).  Its link commands
# are already the GNU ld ones; fill in the platform section of the
# generated script with the usual ELF values (as for Linux/NetBSD).
fix_libtool() {
	[ -f "$1" ] || return 0
	sed -i \
		-e 's/^build_libtool_libs=no$/build_libtool_libs=yes/' \
		-e 's/^deplibs_check_method=.*/deplibs_check_method="pass_all"/' \
		-e 's/^version_type=.*/version_type=linux/' \
		-e 's/^need_lib_prefix=.*/need_lib_prefix=no/' \
		-e 's/^need_version=.*/need_version=no/' \
		-e 's/^library_names_spec=.*/library_names_spec="\\$libname\\$release\\$shared_ext\\$versuffix \\$libname\\$release\\$shared_ext\\$major \\$libname\\$shared_ext"/' \
		-e 's/^soname_spec=.*/soname_spec="\\$libname\\$release\\$shared_ext\\$major"/' \
		-e 's/^shlibpath_var=.*/shlibpath_var=LD_LIBRARY_PATH/' \
		-e 's/^dynamic_linker=.*/dynamic_linker="MINIX ld.elf_so"/' \
		-e 's/^link_all_deplibs=unknown$/link_all_deplibs=no/' \
		"$1"
}
autotools_build() {
	make -C "$BUILD/obj" -j"$(nproc)"
}
autotools_install() {
	make -C "$BUILD/obj" install DESTDIR="$DESTDIR"
	# libtool archives carry absolute paths into the guest prefix; they
	# only confuse later cross links.
	if [ -d "$DESTDIR$PREFIX/lib" ]; then
		find "$DESTDIR$PREFIX/lib" -name '*.la' -delete
	fi
}

# Rust crates (Phase 14), with the MINIX std of build-rust.sh.
# cargo_configure: the crate's locked dependencies vendored into
# $BUILD/vendor, every crate that knows NetBSD made to treat MINIX the same
# (rust/minixify.py --crates; their checksums dropped).  The libc crate
# comes from build-rust.sh's patched copy instead ([patch] in
# cargo-minix.sh), so the lock file must ask for that version.
cargo_configure() {
	. "$HERE/rust/env.sh"
	[ -f "$BUILD/vendor/.minixified" ] && return
	rm -rf "$BUILD/vendor"
	(cd "$SRC" && cargo vendor --locked --versioned-dirs "$BUILD/vendor" \
		> /dev/null)
	for _c in "$BUILD/vendor"/libc-*; do
		[ -d "$_c" ] || continue
		[ "$(basename "$_c")" = "libc-$LIBC_VER" ] || {
			echo "build-port: $NAME locks $(basename "$_c"), the MINIX" \
			    "libc crate is $LIBC_VER" >&2
			exit 1
		}
	done
	for _c in "$BUILD/vendor"/*/; do
		_n=$(python3 "$HERE/rust/minixify.py" --crates "$_c" |
		    awk '{print $2}')
		[ "$_n" = 0 ] && continue
		python3 - "$_c.cargo-checksum.json" <<'EOT'
import json, sys
j = json.load(open(sys.argv[1])); j["files"] = {}
json.dump(j, open(sys.argv[1], "w"))
EOT
	done
	touch "$BUILD/vendor/.minixified"
}
# cargo_build: release build of the crate (CARGO_ARGS) from the vendored
# sources.  Cargo does not notice a rebuilt std: the target directory goes
# when std changes.  No git for build scripts (ripgrep's would report the
# revision of minix-ports).
cargo_build() {
	. "$HERE/rust/env.sh"
	_std=$(ls -l --time-style=+%s "$RUST/lib/rustlib/$RUST_TARGET/lib/"libstd-*.rlib)
	[ "$(cat "$BUILD/.std" 2>/dev/null)" = "$_std" ] || rm -rf "$BUILD/target"
	# In a copy of the source: the libc [patch] changes the lock file, and
	# cargo vendor --locked needs the crate's own.
	rsync -a --delete "$SRC/" "$BUILD/src/"
	(cd "$BUILD/src" && GIT_DIR=/nonexistent "$HERE/cargo-minix.sh" build \
		--release --offline \
		--config 'source.crates-io.replace-with="minix-vendor"' \
		--config "source.minix-vendor.directory=\"$BUILD/vendor\"" \
		--target-dir "$BUILD/target" $CARGO_ARGS)
	echo "$_std" > "$BUILD/.std"
}
cargo_install() {
	. "$HERE/rust/env.sh"
	mkdir -p "$DESTDIR$PREFIX/bin"
	for _b in $CARGO_BINS; do
		install -m 755 "$BUILD/target/$RUST_TARGET/release/$_b" \
		    "$DESTDIR$PREFIX/bin/$_b"
	done
}

port_configure() {
	if [ ! -f "$BUILD/obj/build.ninja" ]; then
		meson setup "$BUILD/obj" "$SRC" \
			--cross-file "$BUILD/meson-minix.txt" \
			--prefix="$PREFIX" --libdir=lib --buildtype=release \
			-Dbuild.pkg_config_path="$HOST/lib/pkgconfig" \
			-Ddefault_library=shared $MESON_OPTS
	fi
}
port_build() {
	ninja -C "$BUILD/obj"
}
port_install() {
	DESTDIR="$DESTDIR" ninja -C "$BUILD/obj" install
}

# Recipes may redefine the functions above; re-source to apply overrides.
. "$RECIPE"

port_configure
port_build
ROOTFS=$DESTDIR
STAGE="$BUILD/stage"
rm -rf "$STAGE"
mkdir -p "$STAGE$PREFIX"
DESTDIR=$STAGE
port_install
DESTDIR=$ROOTFS
# -a keeps hard links (Mesa's DRI drivers are one file, several names)
cp -a --remove-destination "$STAGE/." "$ROOTFS/"
echo "build-port: $NAME $VERSION installed into $ROOTFS$PREFIX (stage $STAGE)"
