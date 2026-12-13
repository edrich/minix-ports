# pcre2: Perl-compatible regular expressions for glib.  Only the 8-bit
# library, with Unicode support; no JIT or readline dependency.
COMMENT="Perl compatible regular expressions library"
HOMEPAGE=https://www.pcre.org/
LICENSE=modified-bsd
CATEGORIES=textproc
VERSION=10.44
URL=https://github.com/PCRE2Project/pcre2/releases/download/pcre2-$VERSION/pcre2-$VERSION.tar.bz2

port_configure() {
	autotools_configure --enable-shared --disable-static \
		--enable-pcre2-8 --enable-unicode \
		--disable-pcre2-16 --disable-pcre2-32 --disable-jit \
		--disable-pcre2test-libreadline
}
port_build() { autotools_build; }
port_install() { autotools_install; }
