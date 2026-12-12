#!/bin/sh
# wpewebkit.sh - Phase 13.6 gate, run in the guest by test-wpewebkit.sh.
#   jsc        the JavaScriptCore shell (C_LOOP) runs jsc-gate.js; its
#              output must match jsc-gate.expected
#   page       wk-probe (headless WebKit, WPEBackend-fdo in SHM mode, Mesa
#              software EGL in the web process) loads a local page: its
#              scripts run (DOM, a Web Worker thread), the evaluated result
#              matches, the frame it draws is mostly the page's green, and
#              GLib logs no warnings
#   https      (unless NONET=1) wk-probe loads $NETURL through the network
#              process (libsoup, glib-networking/OpenSSL) and reads the title
# Prints WPEWEBKIT-OK.
unset LD_LIBRARY_PATH
ulimit -c 0
PATH=/usr/pkg/bin:$PATH; export PATH
NETURL=${NETURL:-https://example.com/}
NETTITLE=${NETTITLE:-Example Domain}
JSC=/usr/pkg/libexec/wpe-webkit-2.0/jsc
rm -rf /tmp/wk; cp -R /mnt/wk /tmp/wk
export XDG_RUNTIME_DIR=/tmp/xdg HOME=/tmp/wkhome
rm -rf $XDG_RUNTIME_DIR $HOME; mkdir -m 700 $XDG_RUNTIME_DIR; mkdir -p $HOME
# The web process draws with Mesa's software rasterizer into wl_shm buffers.
export LIBGL_ALWAYS_SOFTWARE=1
fails=0
ok() { echo "WPEWEBKIT: ok   $1"; }
bad() { echo "WPEWEBKIT: FAIL $1"; fails=$((fails+1)); }

# jsc
if $JSC /tmp/wk/jsc-gate.js > /tmp/wk/jsc.out 2>&1 &&
    cmp -s /tmp/wk/jsc.out /tmp/wk/jsc-gate.expected; then
	ok "jsc: jsc-gate.js output matches"
else
	bad "jsc: jsc-gate.js"
	diff /tmp/wk/jsc-gate.expected /tmp/wk/jsc.out | head -20
fi

# page
/mnt/bin/wk-probe -t 300 -c 00c000 -s /tmp/wk/a.ppm file:///tmp/wk/a.html \
    "document.title + '|' + document.getElementById('r').textContent" \
    > /tmp/wk/probe-a.out 2>&1
rc=$?
cat /tmp/wk/probe-a.out | sed 's/^/  /'
if [ $rc -eq 0 ]; then ok "page: probe exit 0"; else bad "page: probe exit $rc"; fi
if grep -q '^PROBE: js=WK-A|sum=500500 worker=5050$' /tmp/wk/probe-a.out; then
	ok "page: scripts and worker ran"
else
	bad "page: script result"
fi
# GLib reports failing system calls (poll() EFAULT once) as warnings.
if grep -q 'GLib[-A-Za-z]*-\(WARNING\|CRITICAL\)' /tmp/wk/probe-a.out; then
	bad "page: GLib warnings"
else
	ok "page: no GLib warnings"
fi
share=$(sed -n 's/^PROBE: colour 00c000 \([0-9]*\)%$/\1/p' /tmp/wk/probe-a.out)
if [ -n "$share" ] && [ "$share" -ge 60 ]; then
	ok "page: frame is the page's green ($share%)"
else
	bad "page: frame colour (${share:-none}%)"
fi

# https
if [ "${NONET:-0}" != 1 ]; then
	if dhcpcd -qM -4 -w em0; then
		/mnt/bin/wk-probe -t 300 "$NETURL" "document.title" \
		    > /tmp/wk/probe-n.out 2>&1
		rc=$?
		cat /tmp/wk/probe-n.out | sed 's/^/  /'
		if [ $rc -eq 0 ] &&
		    grep -q "^PROBE: js=$NETTITLE\$" /tmp/wk/probe-n.out; then
			ok "https: $NETURL title \"$NETTITLE\""
		else
			bad "https: $NETURL"
		fi
	else
		bad "dhcp"
	fi
fi

if [ $fails -eq 0 ]; then echo "WPEWEBKIT-OK"; else echo "WPEWEBKIT: $fails failures"; fi
