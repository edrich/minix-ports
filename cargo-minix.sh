#!/bin/sh
# cargo-minix.sh <cargo arguments>: cargo for MINIX (PLAN.md Phase 14), in
# the container: ../minix/docker/dev.sh ../minix-ports/cargo-minix.sh build
# Builds for ARCH (amd64 default: x86_64-unknown-minix; i386:
# i586-unknown-minix) with the std from build-rust.sh, links with the
# cross gcc against the ports sysroot, and uses the MINIX libc crate.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/rust/env.sh"
[ -x "$RUST/lib/rustlib/$RUST_TARGET/lib" ] || [ -d "$RUST/lib/rustlib/$RUST_TARGET/lib" ] ||
	{ echo "cargo-minix: run build-rust.sh first (ARCH=$ARCH)" >&2; exit 1; }
cmd=${1:?usage: cargo-minix.sh <cargo command> [args]}; shift
exec cargo "$cmd" --config "patch.crates-io.libc.path=\"$RUST_LIB/vendor/libc-$LIBC_VER\"" "$@"
