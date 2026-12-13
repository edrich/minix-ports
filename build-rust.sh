#!/bin/sh
# build-rust.sh: the Rust toolchain for MINIX (PLAN.md Phase 14).  Run it in
# the container: ../minix/docker/dev.sh ./build-rust.sh [clean]
#  1. host/rust: a copy of the container's pinned nightly (/opt/rust) whose
#     library sources are the MINIX ones: src/rust-library-<nightly> =
#     rust-src + rust/minixify.py (target_os "minix" follows "netbsd") +
#     patches/rust-library-<nightly>-minix.patch;
#  2. std (with panic_unwind) for the target, built with -Z build-std and
#     installed in host/rust/lib/rustlib/<target>/lib, so that a plain
#     `cargo build --target <target>` works: see cargo-minix.sh.
# ARCH=amd64 (x86_64-unknown-minix, default) | i386 (i586-unknown-minix).
# "clean" re-extracts the library sources (edits there are lost: fold them
# into the patch first with rust/regen-library-patch.sh).
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/rust/env.sh"
[ -x /opt/rust/bin/rustc ] || { echo "build-rust: run in the container (docker/dev.sh)" >&2; exit 1; }

if [ ! -x "$RUST/bin/rustc" ] || [ "$(cat "$RUST/.nightly" 2>/dev/null)" != "$NIGHTLY" ]; then
	rm -rf "$RUST"; mkdir -p "$RUST"
	cp -a /opt/rust/. "$RUST/"
	echo "$NIGHTLY" > "$RUST/.nightly"
fi

[ "${1:-}" = clean ] && rm -rf "$RUST_LIB"
if [ ! -d "$RUST_LIB" ]; then
	cp -a /opt/rust/lib/rustlib/src/rust/library "$RUST_LIB"
	python3 "$HERE/rust/minixify.py" "$RUST_LIB"
	P="$HERE/patches/rust-library-$NIGHTLY-minix.patch"
	[ -f "$P" ] && (cd "$RUST_LIB" && patch -s -p1 < "$P")
fi
rsync -a --delete "$RUST_LIB/" "$RUST/lib/rustlib/src/rust/library/"

# std for the target, through a dummy crate.
B="$BUILDROOT/rust-std"
mkdir -p "$B/src"
cat > "$B/Cargo.toml" <<EOT
[package]
name = "minix-std"
version = "0.0.0"
edition = "2021"
[lib]
path = "src/lib.rs"
[profile.release]
debug = 1
EOT
: > "$B/src/lib.rs"
# Always from scratch: cargo does not see edits in the build-std sources.
rm -rf "$B/target"
# With bitcode, as rustup's std: crates with lto = true (fd, ...) need it.
# (cargo passes -C embed-bitcode=no for a crate without LTO; RUSTFLAGS
# come last, so this wins.)
_T=$(echo "$RUST_TARGET" | tr 'a-z-' 'A-Z_')
eval "export CARGO_TARGET_${_T}_RUSTFLAGS=\"\$CARGO_TARGET_${_T}_RUSTFLAGS -C embed-bitcode=yes\""
(cd "$B" && cargo build --release -Z build-std=std,panic_unwind \
	--config "patch.crates-io.libc.path=\"$RUST_LIB/vendor/libc-$LIBC_VER\"")
D="$RUST/lib/rustlib/$RUST_TARGET/lib"
rm -rf "$D"; mkdir -p "$D"
# (this cargo keeps each crate in its own build/<crate>/<hash>/out; the
# metadata is in .rmeta files next to the rlibs)
find "$B/target/$RUST_TARGET/release" \( -name "*.rlib" -o -name "*.rmeta" \) \
	-exec cp {} "$D/" \;
rm -f "$D"/libminix_std-*
echo "build-rust: std for $RUST_TARGET in $D"
