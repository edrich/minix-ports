# libepoxy: EGL dispatch for GTK's Wayland backend (no X11 or GLX).
VERSION=1.5.10
URL=https://download.gnome.org/sources/libepoxy/1.5/libepoxy-$VERSION.tar.xz
MESON_OPTS="-Dx11=false -Dglx=no -Degl=yes -Ddocs=false -Dtests=false"
