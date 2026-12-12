#!/bin/sh
# test-wpewebkit.sh - Phase 13.6 gate: WPE WebKit without a compositor
# (tests/wpewebkit/wpewebkit.sh): the jsc shell, a local page through the
# headless probe tests/wpewebkit/wk-probe.c (scripts, a Web Worker, the
# drawn frame), and an https page (QEMU user-mode networking; NONET=1
# skips it).  IMAGE=<path> overrides the image.
# amd64 (LP64) is the default; ARCH=i386 selects the 32-bit rootfs and guest.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
REPO="$HERE/../minix"
ARCH=${ARCH:-amd64}
case "$ARCH" in
	i386)
		TARGET=i586-elf32-minix
		TC="$HERE/tc/bin/$TARGET"
		PC="$HERE/tc/bin/$TARGET-pkg-config"
		SR="$HERE/sysroot"
		WORK="$HERE/build/test-wpewebkit"
		LOG="$HERE/tests/last-wpewebkit-gate.log"
		MEM=${MEM:-1024}
		;;
	amd64)
		TARGET=x86_64-elf64-minix
		TC="$HERE/tc/amd64/bin/$TARGET"
		PC="$HERE/tc/amd64/bin/$TARGET-pkg-config"
		SR="$HERE/sysroot-amd64"
		WORK="$HERE/build/amd64/test-wpewebkit"
		LOG="$HERE/tests/last-wpewebkit-gate-amd64.log"
		MEM=${MEM:-2048}
		;;
	*) echo "test-wpewebkit: unsupported ARCH=$ARCH" >&2; exit 1 ;;
esac
NETURL=${NETURL:-https://example.com/}
rm -rf "$WORK"
mkdir -p "$WORK/payload/bin" "$WORK/payload/wk"
ARCH="$ARCH" "$HERE/stage-payload.sh" "$WORK/payload"
cp "$HERE/tests/wpewebkit/wpewebkit.sh" "$WORK/payload/scripts/"

"$TC-gcc" --sysroot="$SR" -std=gnu99 -O2 -Wall -Wl,-z,noexecstack \
	$("$PC" --cflags wpe-webkit-2.0 wpebackend-fdo-1.0 wayland-server) \
	-o "$WORK/payload/bin/wk-probe" "$HERE/tests/wpewebkit/wk-probe.c" \
	$("$PC" --libs wpe-webkit-2.0 wpebackend-fdo-1.0 wayland-server) \
	-Wl,-rpath,/usr/pkg/lib -Wl,-rpath-link,"$SR/usr/pkg/lib"

W="$WORK/payload/wk"
cp "$HERE/tests/wpewebkit/jsc-gate.js" "$W/"
cat > "$W/jsc-gate.expected" <<'OUT'
fib=17711
json={"a":[1,2,{"b":"c"}],"n":null}
regex=MINIX 4.3 kernel
sort=1,3,5,7,9
bigint=18446744073709551616
intl=1.234.567,891
collator=abC
upper=STRASSE
date=2026-12-12T13:14:15.000Z
typed=7
class=7
gc=200,s199000
promise=42
async=ok
OUT
# a.html: green page; its scripts fill #r, and a Web Worker (a second
# thread in the web process) sums 1..100; the probe re-evaluates until the
# title is set.
cat > "$W/a.html" <<'HTML'
<!DOCTYPE html>
<html><head><title>pending</title>
<style>
body { background: #00c000; color: #ffffff; margin: 0; font: 20px sans-serif; }
#r { padding: 16px; }
</style>
<script>
document.addEventListener('DOMContentLoaded', () => {
	let s = 0;
	for (let i = 1; i <= 1000; i++) s += i;
	const src = 'onmessage = e => { let t = 0; for (let i = 1; i <= e.data; i++) t += i; postMessage(t); };';
	const w = new Worker(URL.createObjectURL(new Blob([src], { type: 'text/javascript' })));
	w.onmessage = e => {
		document.getElementById('r').textContent = 'sum=' + s + ' worker=' + e.data;
		document.title = 'WK-A';
	};
	w.postMessage(100);
});
</script></head>
<body><div id="r">running</div><p>WPE WebKit on MINIX</p></body></html>
HTML

net=--net; [ "${NONET:-0}" = 1 ] && net=
rc=0
# Installed with tar, which keeps the hard links (git's tools) that cp -R
# would turn into copies: the whole ports tree no longer fits otherwise.
"$REPO/releasetools/x86_qemu.py" --arch "$ARCH" ${IMAGE:+--image "$IMAGE"} $net \
	--payload "$WORK/payload" --timeout 2400 --mem "$MEM" \
	--cmd '(cd /mnt/pkg && tar cf - .) | (cd /usr/pkg && tar xpf -) && df -k /usr' \
	--cmd "NONET=${NONET:-0} NETURL=$NETURL sh /mnt/scripts/wpewebkit.sh" \
	--expect 'WPEWEBKIT-OK' \
	--expect 'HARNESS:DONE:0' \
	--log "$LOG" > /dev/null || rc=$?
grep -a '^WPEWEBKIT\|^  PROBE' "$LOG" | tr -d '\r'
exit $rc
