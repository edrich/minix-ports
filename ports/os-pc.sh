# os-pc: pkg-config files for the OS's own expat and zlib (local/os-pc).
COMMENT="pkg-config files for the base system's zlib and expat"
HOMEPAGE=https://github.com/hyprminix/minix-ports
LICENSE=2-clause-bsd
CATEGORIES=devel
LOCAL=yes
VERSION=1

port_configure() { :; }
port_build() { :; }
port_install() {
	_pc="$DESTDIR$PREFIX/lib/pkgconfig"
	mkdir -p "$_pc"
	cat > "$_pc/expat.pc" <<'PC'
prefix=/usr
libdir=${prefix}/lib
includedir=${prefix}/include

Name: expat
Description: expat XML parser (MINIX base system)
Version: 2.1.0
Libs: -L${libdir} -lexpat
Cflags: -I${includedir}
PC
	# The zlib port (1.3.1, /usr/pkg) installs its own zlib.pc: do not
	# replace it with the base one, whichever of the two is built first.
	[ -e "$SYSROOT$PREFIX/lib/libz.so.1" ] && return 0
	cat > "$_pc/zlib.pc" <<'PC'
prefix=/usr
libdir=${prefix}/lib
includedir=${prefix}/include

Name: zlib
Description: zlib compression library (MINIX base system)
Version: 1.2.3
Libs: -L${libdir} -lz
Cflags: -I${includedir}
PC
}
