#!/bin/sh
# test-perf.sh - Phase 8 performance probes (no pass/fail): Mesa's cost of
# compositor operations (tests/glbench.c; llvmpipe, the default, and softpipe
# at 1024x768 for comparison) and weston-simple-egl's fps in
# Hyprland, tiled (full-screen client) and as a 250x250 floating window.
# Prints the PERF/GLBENCH lines; log in tests/last-perf.log.
# amd64 (LP64) is the default; ARCH=i386 selects the 32-bit rootfs and guest.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
REPO="$HERE/../minix"
ARCH=${ARCH:-amd64}
case "$ARCH" in
	i386)
		SR="$HERE/sysroot"
		TC="$HERE/tc/bin/i586-elf32-minix"
		WORK="$HERE/build/test-perf"
		LOG="$HERE/tests/last-perf.log"
		REPORT="$HERE/tests/last-sprof.txt"
		MEM=${MEM:-256}
		;;
	amd64)
		SR="$HERE/sysroot-amd64"
		TC="$HERE/tc/amd64/bin/x86_64-elf64-minix"
		WORK="$HERE/build/amd64/test-perf"
		LOG="$HERE/tests/last-perf-amd64.log"
		REPORT="$HERE/tests/last-sprof-amd64.txt"
		MEM=${MEM:-512}
		;;
	*) echo "test-perf: unsupported ARCH=$ARCH" >&2; exit 1 ;;
esac
rm -rf "$WORK"; mkdir -p "$WORK/payload/bin"
ARCH="$ARCH" "$HERE/stage-payload.sh" "$WORK/payload"
cp "$HERE"/tests/perf/*.sh "$WORK/payload/scripts/"
"$TC-gcc" --sysroot="$SR" -std=gnu99 -O2 -Wall -Wl,-z,noexecstack \
	${GLBENCH_CFLAGS:-} -I"$SR/usr/pkg/include" \
	-o "$WORK/payload/bin/glbench" "$HERE/tests/glbench.c" \
	-L"$SR/usr/pkg/lib" -lEGL -lGLESv2 -Wl,-rpath,/usr/pkg/lib
# SPROF=1: profile Hyprland and its clients (tests/sprof.c), results
# resolved by tests/sprof-report.py into tests/last-sprof.txt (with an
# -amd64 suffix for ARCH=amd64).
"$TC-gcc" --sysroot="$SR" -shared -fPIC -O1 -static-libgcc \
	-o "$WORK/payload/bin/sprof.so" "$HERE/tests/sprof.c"
# EFFECTS=1: instead, Hyprland's decorations one at a time and together
# (rounding, drop shadow, blur behind the translucent full-screen client),
# to choose the desktop defaults.
if [ -n "${EFFECTS:-}" ]; then
	R='decoration:rounding = 8'
	S='decoration:drop_shadow = true'
	B='decoration:blur = true'
	set -- \
	--cmd 'sh /mnt/scripts/hypr-fps.sh plain' \
	--cmd "sh /mnt/scripts/hypr-fps.sh round '$R'" \
	--cmd "sh /mnt/scripts/hypr-fps.sh shadow '$S'" \
	--cmd "sh /mnt/scripts/hypr-fps.sh blur '$B'" \
	--cmd "sh /mnt/scripts/hypr-fps.sh all '$R' '$S' '$B' 'animations:enabled = true'" \
	--cmd "SEGL_ARGS=-o sh /mnt/scripts/hypr-fps.sh all_opaque '$R' '$S' '$B' 'animations:enabled = true'"
else
	set -- \
	--cmd 'unset LD_LIBRARY_PATH; /mnt/bin/glbench 1024 768 20' \
	--cmd 'unset LD_LIBRARY_PATH; /mnt/bin/glbench 250 250 100' \
	--cmd 'unset LD_LIBRARY_PATH; GALLIUM_DRIVER=softpipe /mnt/bin/glbench 1024 768 20' \
	--cmd "${SPROF:+SPROF=1 }sh /mnt/scripts/hypr-fps.sh tiled" \
	--cmd 'sh /mnt/scripts/hypr-fps.sh float250 "windowrule = float,title:^(simple-egl)$" "windowrule = size 250 250,title:^(simple-egl)$"'
fi
"$REPO/releasetools/x86_qemu.py" --arch "$ARCH" ${IMAGE:+--image "$IMAGE"} \
	--payload "$WORK/payload" --timeout 1500 --mem "$MEM" \
	--cmd 'cp -Rp /mnt/pkg/* /usr/pkg/ && echo installed' \
	"$@" --log "$LOG" > /dev/null || true
grep -aE '^(GLBENCH|PERF)' "$LOG" | grep -v 'cmd\|HARNESS'
if [ -n "${SPROF:-}" ]; then
	rm -rf "$WORK/sprof"; mkdir -p "$WORK/sprof"
	awk -v d="$WORK/sprof" '{sub(/\r$/, "")} /^SPROFFILE /{f=d "/" substr($2, 6); next}
	    /^SPROFEND/{f=""; next} f && /^SPROF /{print > f}' \
	    "$LOG"
	ARCH="$ARCH" python3 -I "$HERE/tests/sprof-report.py" --top=25 "$WORK"/sprof/sprof.* \
	    > "$REPORT"
	echo "profile: $REPORT"
fi
