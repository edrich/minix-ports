# Go 1.27: GOOS=minix (amd64 only).  The runtime and syscall packages
# follow OpenBSD's libc-based design: Go programs are dynamically linked
# against libc.so.12 and libpthread.so.1 (MINIX's system calls are
# messages to its servers, which libc sends), threads are pthreads, g is
# in ELF TLS (FS), the M semaphores are lwp_park/lwp_unpark, the netpoller
# is poll(2) (AIX-style, with a wakeup pipe), no cgo.  The linker puts
# read-only data in the text segment (ld.elf_so maps exactly two PT_LOADs).
# Needs the OS with amd64 ELF TLS, SA_SIGINFO and _lwp_park (2026-12-13).
#
# port_build: make.bash in host/go (a copy of src/go: make.bash builds in
# GOROOT), bootstrapped with the official linux-amd64 Go of the same
# version (host/go-bootstrap), with GOOS=minix: host/go/bin/go is the cross
# toolchain (GOOS=minix GOARCH=amd64 go build), host/go/bin/minix_amd64 and
# pkg/tool/minix_amd64 the native one, installed as the GOROOT /usr/pkg/go
# (PATH=/usr/pkg/go/bin:$PATH; stage-payload.sh leaves it out).
# Generated files (syscall z-files, x/sys/unix): go/mkzfiles.sh.
# The tool ID of a release toolchain is its version: after a compiler or
# linker change, delete the outputs (and GOCACHE) built with the old one.
COMMENT="The Go programming language"
HOMEPAGE=https://go.dev/
LICENSE=modified-bsd
CATEGORIES=lang
VERSION=1.27.5
URL=https://go.dev/dl/go$VERSION.src.tar.gz
SRCNAME=go
TARBALL=go$VERSION.src.tar.gz

port_configure() {
	[ "$ARCH" = amd64 ] || { echo "go: amd64 only" >&2; exit 1; }
	_bt="$HERE/src/go$VERSION.linux-amd64.tar.gz"
	[ -f "$_bt" ] || curl -sSfL -o "$_bt" \
	    https://go.dev/dl/go$VERSION.linux-amd64.tar.gz
	if [ "$(head -1 "$HOST/go-bootstrap/VERSION" 2>/dev/null)" != "go$VERSION" ]; then
		rm -rf "$HOST/go-bootstrap"
		mkdir -p "$HOST/go-bootstrap"
		tar -C "$HOST/go-bootstrap" --strip-components=1 -xzf "$_bt"
	fi
}
port_build() {
	mkdir -p "$HOST/go"
	rsync -a --delete "$SRC/" "$HOST/go/"
	(cd "$HOST/go/src" && env -u GOROOT -u GOPATH -u GOFLAGS \
		GOROOT_BOOTSTRAP="$HOST/go-bootstrap" GOCACHE="$BUILD/gocache" \
		GOOS=minix GOARCH=amd64 CGO_ENABLED=0 ./make.bash)
}
port_install() {
	_g="$DESTDIR$PREFIX/go"
	rm -rf "$_g"
	mkdir -p "$_g/bin" "$_g/pkg/tool"
	for _f in src lib VERSION go.env LICENSE PATENTS README.md; do
		cp -a "$HOST/go/$_f" "$_g/"
	done
	cp -a "$HOST/go/pkg/include" "$_g/pkg/"
	cp -a "$HOST/go/pkg/tool/minix_amd64" "$_g/pkg/tool/"
	cp -a "$HOST/go/bin/minix_amd64/." "$_g/bin/"
}
