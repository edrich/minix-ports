#!/bin/sh
# test-rust.sh - Phase 14 gate: Rust programs built with the minix std
# (build-rust.sh) run in the guest.  tests/rust/hello (args, env consts,
# HashMap, a thread) and tests/rust/stdcheck (files, processes, sockets,
# time, sync, unwinding, backtraces; prints STDCHECK-OK).  Needs cargo, so
# run it in the container: ../minix/docker/dev.sh ./test-rust.sh
# IMAGE=<path> overrides the image.  amd64 is the default; ARCH=i386
# selects the i586 target and guest.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
REPO="$HERE/../minix"
ARCH=${ARCH:-amd64}
. "$HERE/rust/env.sh"
case "$ARCH" in
	i386)  LOG="$HERE/tests/last-rust-gate.log" ;;
	amd64) LOG="$HERE/tests/last-rust-gate-amd64.log" ;;
esac
WORK="$BUILDROOT/test-rust"
ls "$RUST/lib/rustlib/$RUST_TARGET/lib/"libstd-*.rlib > /dev/null 2>&1 || {
	echo "test-rust: no std for $RUST_TARGET: run ./build-rust.sh first" >&2
	exit 1
}
# A fresh target dir: cargo does not notice a rebuilt std.
rm -rf "$WORK"
mkdir -p "$WORK/payload"
for t in hello stdcheck; do
	(cd "$HERE/tests/rust/$t" &&
	 "$HERE/cargo-minix.sh" build --release --target-dir "$WORK/target")
	cp "$WORK/target/$RUST_TARGET/release/$t" "$WORK/payload/"
done
rc=0
"$REPO/releasetools/x86_qemu.py" --arch "$ARCH" ${IMAGE:+--image "$IMAGE"} \
	--payload "$WORK/payload" --timeout 900 --mem 1024 \
	--cmd '/mnt/hello one two' \
	--cmd '/mnt/stdcheck' \
	--expect 'hello from Rust on minix' \
	--expect 'thread: 42' \
	--expect 'STDCHECK-OK' \
	--expect 'HARNESS:DONE:0' \
	--log "$LOG" > /dev/null || rc=$?
grep -a -E '^(hello|the:|thread:|ok |FAIL|STDCHECK)' "$LOG" | tr -d '\r'
exit $rc
