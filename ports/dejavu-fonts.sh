# DejaVu fonts (TrueType): the default sans, serif and monospace faces for
# fontconfig/cairo (weston-terminal uses "monospace") and NetSurf.  The
# regular, bold, italic and bold italic Sans, Serif and Sans Mono faces;
# not the Condensed, ExtraLight and Math ones, to keep the payload small.
COMMENT="DejaVu TrueType fonts: sans, serif and monospace"
HOMEPAGE=https://dejavu-fonts.github.io/
LICENSE="bitstream-vera AND public-domain"
CATEGORIES=fonts
VERSION=2.37
URL=https://github.com/dejavu-fonts/dejavu-fonts/releases/download/version_2_37/dejavu-fonts-ttf-$VERSION.tar.bz2
SRCNAME=dejavu-fonts-ttf-$VERSION

port_configure() { :; }
port_build() { :; }
port_install() {
	_d="$DESTDIR$PREFIX/share/fonts/dejavu"
	mkdir -p "$_d"
	for _f in DejaVuSans DejaVuSans-Bold DejaVuSans-Oblique \
	    DejaVuSans-BoldOblique DejaVuSerif DejaVuSerif-Bold DejaVuSerif-Italic \
	    DejaVuSerif-BoldItalic DejaVuSansMono DejaVuSansMono-Bold \
	    DejaVuSansMono-Oblique DejaVuSansMono-BoldOblique; do
		cp "$SRC/ttf/$_f.ttf" "$_d/"
	done
	cp "$SRC/LICENSE" "$_d/LICENSE"
}
