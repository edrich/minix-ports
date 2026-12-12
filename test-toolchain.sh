#!/bin/sh
# test-toolchain.sh - Phase 1 gate: cross-compile C and C++ probes with the
# minix-ports toolchain and run them inside MINIX via the QEMU harness.
#
# Covers: the target data model, dynamic linking (ld.elf_so), static linking,
# static constructors (.init_array), exceptions, iostream, STL, C++ threads
# (gthreads over libpthread), and shared-libgcc unwinding/emutls.
#
# Usage: test-toolchain.sh            # amd64 (default)
#        ARCH=i386 test-toolchain.sh
# Requires: build-toolchain.sh already run for the same ARCH.  The i386 test
# needs the HAVE_INITFINI_ARRAY csu/rtld changes; amd64 uses the native LP64
# image and harness support from the feature/x86_64 branch.

set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
REPO="$HERE/../minix"
ARCH=${ARCH:-amd64}
case "$ARCH" in
    i386)
        TARGET=i586-elf32-minix
        TC="$HERE/tc/bin/$TARGET"
        ROOTFS="$HERE/rootfs"
        LOG="$HERE/tests/last-gate.log"
        EXPECT_SIZES='TC-ILP32-OK 4 4 4'
        ;;
    amd64)
        TARGET=x86_64-elf64-minix
        TC="$HERE/tc/amd64/bin/$TARGET"
        ROOTFS="$HERE/rootfs-amd64"
        LOG="$HERE/tests/last-gate-amd64.log"
        EXPECT_SIZES='TC-LP64-OK 8 8 4'
        ;;
    *)  echo "test-toolchain: unsupported ARCH=$ARCH" >&2; exit 1 ;;
esac
WORK=$(mktemp -d /tmp/tc-gate-$ARCH-XXXXXX)
trap 'rm -rf "$WORK"' EXIT

CC="$TC-gcc"
CXX="$TC-g++"
CFLAGS="-O2 -Wl,-z,noexecstack"
# -z noexecstack: MINIX crt0.o lacks a .note.GNU-stack section (harmless
# warning otherwise).

mkdir -p "$WORK/payload/bin" "$WORK/payload/lib"
cp -P "$ROOTFS/usr/pkg/lib/libgcc_s.so.1" "$WORK/payload/lib/"

$CC $CFLAGS        -o "$WORK/payload/bin/hello-c"        "$HERE/tests/hello.c"
$CC $CFLAGS        -o "$WORK/payload/bin/sizes-c"        "$HERE/tests/sizes.c"
$CC $CFLAGS -static -o "$WORK/payload/bin/hello-c-static" "$HERE/tests/hello.c"
# libstdc++/libgcc are static on purpose: they are not installed in the
# guest image. libc stays dynamic so the ld.elf_so path is also exercised.
$CXX $CFLAGS -std=c++17 -o "$WORK/payload/bin/hello-cpp" "$HERE/tests/hello.cpp" \
    -static-libstdc++ -static-libgcc

# C++20 threads: -pthread links libpthread (NetBSD's, kernel threads).
$CXX $CFLAGS -std=c++20 -pthread -o "$WORK/payload/bin/threads-cpp" \
    "$HERE/tests/threads.cpp" -static-libstdc++ -static-libgcc
# Keep libstdc++ static, but exercise the shared libgcc used by ported DSOs
# (in particular its process-wide emutls state).
$CXX $CFLAGS -std=c++20 -pthread -o "$WORK/payload/bin/threads-cpp-shared-gcc" \
    "$HERE/tests/threads.cpp" -static-libstdc++ -shared-libgcc \
    -Wl,-rpath,/mnt/lib

"$REPO/releasetools/x86_qemu.py" --arch "$ARCH" ${IMAGE:+--image "$IMAGE"} \
    --payload "$WORK/payload" \
    --cmd '/mnt/bin/hello-c' \
    --cmd '/mnt/bin/sizes-c' \
    --cmd '/mnt/bin/hello-c-static' \
    --cmd '/mnt/bin/hello-cpp' \
    --cmd '/mnt/bin/threads-cpp' \
    --cmd '/mnt/bin/threads-cpp-shared-gcc' \
    --expect 'TC-C-OK 42' \
    --expect "$EXPECT_SIZES" \
    --expect 'TC-CPP-OK 12345 eh-works' \
    --expect 'TC-CPP17-OK' \
    --expect 'TC-THREADS-OK 200 55' \
    --expect 'HARNESS:DONE:0' \
    --log "$LOG"
