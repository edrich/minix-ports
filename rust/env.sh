# Sourced by build-rust.sh and cargo-minix.sh: the MINIX Rust toolchain
# (Phase 14).  Needs the minix-dev container (docker/dev.sh), which has the
# pinned nightly in /opt/rust.  ARCH=amd64 (default) | i386.
NIGHTLY=nightly-2026-12-13
LIBC_VER=0.2.191
ARCH=${ARCH:-amd64}
case "$ARCH" in
	amd64)
		RUST_TARGET=x86_64-unknown-minix
		TC="$HERE/tc/amd64/bin"
		MINIX_CC=x86_64-elf64-minix-gcc
		SYSROOT="$HERE/sysroot-amd64"
		BUILDROOT="$HERE/build/amd64"
		;;
	i386)
		RUST_TARGET=i586-unknown-minix
		TC="$HERE/tc/bin"
		MINIX_CC=i586-elf32-minix-gcc
		SYSROOT="$HERE/sysroot"
		BUILDROOT="$HERE/build"
		;;
	*) echo "rust: unsupported ARCH=$ARCH" >&2; exit 1 ;;
esac
RUST="$HERE/host/rust"				# toolchain with MINIX std
RUST_LIB="$HERE/src/rust-library-$NIGHTLY"	# MINIX library sources
_T=$(echo "$RUST_TARGET" | tr 'a-z-' 'A-Z_')
export ARCH
export RUST_TARGET_PATH="$HERE/rust/targets"
export CARGO_HOME="$HERE/host/cargo"
export PATH="$RUST/bin:$TC:$PATH"
export CARGO_BUILD_TARGET="$RUST_TARGET"
export "CARGO_TARGET_${_T}_LINKER=$MINIX_CC"
export "CARGO_TARGET_${_T}_RUSTFLAGS=-Z unstable-options -C link-arg=--sysroot=$SYSROOT"
# C code built by build scripts (cc crate)
export "CC_$(echo "$RUST_TARGET" | tr - _)=$MINIX_CC"
export "CFLAGS_$(echo "$RUST_TARGET" | tr - _)=--sysroot=$SYSROOT"
export "AR_$(echo "$RUST_TARGET" | tr - _)=${MINIX_CC%-gcc}-ar"
unset _T
