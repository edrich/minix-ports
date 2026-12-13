#!/bin/sh
# test-go.sh - Go gate (GOOS=minix, amd64): tests/go/hello (goroutines,
# timers, files, exec, signals, preemption, TCP, HTTP, ...) cross-built
# with host/go prints GO-HELLO-OK in the guest; then the native toolchain
# (rootfs /usr/pkg/go, on the test disk as /mnt/go) builds, vets and tests
# it there (tests/go/native.sh: GO-NATIVE-OK).  Needs ./build-port.sh go.
# Runs on the host or in the container.  IMAGE=<path> overrides the image.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
REPO="$HERE/../minix"
WORK="$HERE/build/amd64/test-go"
LOG="$HERE/tests/last-go-gate-amd64.log"
GO="$HERE/host/go/bin/go"
GOROOT_MINIX="$HERE/rootfs-amd64/usr/pkg/go"
[ -x "$GO" ] && [ -x "$GOROOT_MINIX/bin/go" ] ||
	{ echo "test-go: run ./build-port.sh go first" >&2; exit 1; }
rm -rf "$WORK"
mkdir -p "$WORK/payload"
cp -r "$HERE/tests/go/hello" "$WORK/payload/hello"
cp "$HERE/tests/go/native.sh" "$WORK/payload/"
# A fresh GOCACHE: a rebuilt toolchain of the same version has the same
# tool ID, so cached objects would not be rebuilt.
(cd "$HERE/tests/go/hello" && env -u GOROOT GOOS=minix GOARCH=amd64 \
	CGO_ENABLED=0 GOTOOLCHAIN=local GOCACHE="$WORK/gocache" \
	"$GO" build -o "$WORK/payload/hello-cross" .)
cp -a "$GOROOT_MINIX" "$WORK/payload/go"
"$REPO/releasetools/x86_qemu.py" --arch amd64 ${IMAGE:+--image "$IMAGE"} \
	--payload "$WORK/payload" --timeout 2400 --mem 2048 --disk-free 1024 \
	--cmd '/mnt/hello-cross' \
	--cmd 'sh /mnt/native.sh' \
	--expect 'GO-HELLO-OK' \
	--expect 'GO-NATIVE-OK' \
	--expect 'HARNESS:DONE:0' \
	--log "$LOG"
