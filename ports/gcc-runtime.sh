# gcc-runtime: libgcc_s.so.1 of the cross toolchain (GCC 13.3.0), which
# C++ ports and libraries that unwind need at run time.  build-toolchain.sh
# also copies it into the rootfs; this port makes it a package.
COMMENT="GCC shared runtime library (libgcc_s)"
HOMEPAGE=https://gcc.gnu.org/
LICENSE="gnu-gpl-v3 WITH gcc-exception-3.1"
CATEGORIES=lang
LOCAL=yes
VERSION=13.3.0

port_configure() { :; }
port_build() { :; }
port_install() {
	mkdir -p "$DESTDIR$PREFIX/lib"
	cp "$TC/../$TARGET/lib/libgcc_s.so.1" "$DESTDIR$PREFIX/lib/"
}
