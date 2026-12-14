# mpkg: package manager for MINIX (Phase 17, Rust; local/mpkg).  Installs
# binary packages from the signed minix-ports repository (GitHub
# Releases), resolving dependencies and checking signatures and
# checksums, through the base system's pkg_add and pkg_delete.
COMMENT="Package manager: install software from the minix-ports repository"
HOMEPAGE=https://github.com/hyprminix/minix-ports
LICENSE=2-clause-bsd
CATEGORIES=pkgtools
LOCAL=yes
VERSION=0.2.2
CARGO_BINS=mpkg
port_configure() { cargo_configure; }
port_build() { cargo_build; }
port_install() {
	cargo_install
	mkdir -p "$DESTDIR$PREFIX/etc/mpkg/keys" "$DESTDIR$PREFIX/share/examples/mpkg"
	cat > "$DESTDIR$PREFIX/share/examples/mpkg/mpkg.conf" <<'CONF'
# mpkg configuration: copy to /usr/pkg/etc/mpkg.conf to use another
# repository (an https URL, a file:// URL or a directory).  Extra trusted
# signing keys (hex ed25519 public keys) go in /usr/pkg/etc/mpkg/keys/*.pub.
# The default: the minix-ports release for the running system,
#repo = https://github.com/hyprminix/minix-ports/releases/download/packages-minix-<uname -r>-amd64
CONF
}
