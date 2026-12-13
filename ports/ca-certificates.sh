# ca-certificates: Mozilla's CA root certificates (the curl project's
# extract, dated), as /usr/pkg/etc/ssl/cert.pem: OpenSSL's default CA
# file and libcurl's bundle.  Its own port so that openssl, and through
# it git, curl, links, glib-networking (libsoup, WebKit), can verify
# servers without curl installed.  New bundle: change VERSION (the date).
COMMENT="Mozilla's root certificates for verifying TLS servers"
HOMEPAGE=https://curl.se/docs/caextract.html
LICENSE=mpl-2.0
CATEGORIES=security
LOCAL=yes
VERSION=2026.11.05
CA_FILE=cacert-$(echo $VERSION | tr . -).pem
CA_URL=https://curl.se/ca/$CA_FILE
port_configure() { :; }
port_build() {
	[ -f "$HERE/src/$CA_FILE" ] || curl -sSfL -o "$HERE/src/$CA_FILE" "$CA_URL"
	grep -q "as of: .* $(echo $VERSION | cut -d. -f1)" "$HERE/src/$CA_FILE"
}
port_install() {
	mkdir -p "$DESTDIR$PREFIX/etc/ssl"
	cp "$HERE/src/$CA_FILE" "$DESTDIR$PREFIX/etc/ssl/cert.pem"
}
