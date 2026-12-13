#!/bin/sh
# web [address] - the cog browser (WPE WebKit) for the Hyprland session;
# MOD+W runs it.  Without an address it opens the desktop's start page
# (/usr/pkg/share/minix-desktop/start.html; Ctrl+L brings it back with the
# current address).  Log: /tmp/web-<user>.log.
unset LD_LIBRARY_PATH	# would beat the ports' RPATH
# Mesa's software rasterizer: /dev/drm0 has no GL of its own.
LIBGL_ALWAYS_SOFTWARE=1; export LIBGL_ALWAYS_SOFTWARE
COG_START_PAGE=${COG_START_PAGE:-file:///usr/pkg/share/minix-desktop/start.html}
export COG_START_PAGE
exec /usr/pkg/bin/cog -P wl "${1:-$COG_START_PAGE}" >> /tmp/web-$(id -un).log 2>&1
