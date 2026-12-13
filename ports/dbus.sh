# libdbus: the D-Bus client library only (kitty's GLFW asks the session bus
# for notifications, the input method and desktop settings; without a bus
# those just fail).  No message bus daemon, no tools.
COMMENT="D-Bus message bus client library"
HOMEPAGE=https://www.freedesktop.org/wiki/Software/dbus/
LICENSE="afl-2.1 OR gnu-gpl-v2"
CATEGORIES=sysutils
VERSION=1.16.6
URL=https://dbus.freedesktop.org/releases/dbus/dbus-$VERSION.tar.xz
MESON_OPTS="-Dmessage_bus=false -Dtools=false -Dmodular_tests=disabled
 -Dsystemd=disabled -Dx11_autolaunch=disabled -Dselinux=disabled
 -Dapparmor=disabled -Dlibaudit=disabled -Dlaunchd=disabled
 -Dkqueue=disabled -Dinotify=disabled -Depoll=disabled
 -Ddoxygen_docs=disabled -Dxml_docs=disabled -Dducktype_docs=disabled
 -Dqt_help=disabled -Dasserts=false -Dchecks=false -Dstats=false
 -Duser_session=false"
