#!/bin/sh
# install.sh PKG... - run in the guest by run-hyprland.sh prepare (payload
# on /mnt): install the desktop's packages (minix-desktop, ...) with mpkg
# from the payload disk (/mnt/repo: them and what they need, with the
# signed index), then configure the network.  Safe to run again.
set -e
PATH=$PATH:/usr/pkg/bin:/usr/pkg/sbin
MPKG_REPO=/mnt/repo mpkg -y -q install "$@"
mpkg clean > /dev/null
rm -f /usr/pkg/var/db/mpkg/pkg_summary.gz* /usr/pkg/var/db/mpkg/repo
# What the packages' install scripts did.
pkg_info -e minix-desktop
id desk
[ -x /etc/rc.d/hyprland ] && grep '^hyprland=' /etc/rc.conf
[ -f /usr/pkg/share/mime/mime.cache ] && echo "MIME database built"
fc-list : family | grep -i '^dejavu sans$'
# Network: DHCP on the first e1000 interface at boot (what netconf(8)
# writes; QEMU's default NIC model).  Harmless without a NIC.
[ -f /etc/ifconfig.em0 ] || printf 'up\n!dhcpcd -qM -4 $int\n' > /etc/ifconfig.em0
sync
echo DESKTOP-INSTALLED
