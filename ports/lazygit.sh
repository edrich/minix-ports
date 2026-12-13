# lazygit 0.68: terminal UI for git, in Go (go port: build-port.sh go
# first).  The release tarball vendors its modules; the patch gives them
# minix support: golang.org/x/sys/unix 0.50.0 (the minix files of
# patches/golang-x-sys-0.47.0-minix.patch: the same apply), build tags
# for the BSD code of go-isatty, x/term, tcell's tty, creack/pty (MINIX's
# pty driver has NetBSD's /dev/ptmx ioctls: pty_minix.go), logrus,
# clipboard, xdg, afero, jibber_jabber (go/addminix.py does the tags).
# Needs git (the git port) at run time.
COMMENT="Simple terminal UI for git commands"
HOMEPAGE=https://github.com/jesseduffield/lazygit
LICENSE=mit
CATEGORIES=devel
DEPENDS=git
VERSION=0.68.0
URL=https://github.com/jesseduffield/lazygit/archive/refs/tags/v$VERSION.tar.gz
TARBALL=lazygit-$VERSION.tar.gz

port_configure() { :; }
port_build() {
	_go="$HOST/go/bin/go"
	[ -x "$_go" ] || { echo "lazygit: build-port.sh go first" >&2; exit 1; }
	(cd "$SRC" && env -u GOROOT GOTOOLCHAIN=local GOFLAGS= \
		GOCACHE="$BUILD/gocache" GOOS=minix GOARCH=amd64 CGO_ENABLED=0 \
		"$_go" build -mod=vendor -trimpath \
		-ldflags "-s -w -X main.version=$VERSION -X main.buildSource=minix-ports" \
		-o "$BUILD/lazygit" .)
}
port_install() {
	install -d "$DESTDIR$PREFIX/bin"
	install -m 755 "$BUILD/lazygit" "$DESTDIR$PREFIX/bin/lazygit"
}
