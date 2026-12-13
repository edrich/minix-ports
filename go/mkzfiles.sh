#!/bin/sh
# go/mkzfiles.sh std|xsys - regenerate the minix/amd64 zerrors and ztypes
# files of
#   std:  Go's syscall package (src/go/src/syscall), or
#   xsys: golang.org/x/sys/unix (build/xsys/unix: x/sys v0.47.0 from the
#         module cache src/go-mod + patches/golang-x-sys-0.47.0-minix.patch,
#         set up here when missing).
# Their mkerrors.sh and cgo -godefs run in the container, against the
# sysroot with the cross gcc, as on a MINIX host (uname says "Minix":
# includes_Minix in mkerrors.sh).  mkerrors.sh builds a program that prints
# the error and signal tables (strerror, strsignal): cross-built, it runs in
# MINIX through the QEMU harness, its output completes zerrors.
# Run on the host, after ./build-port.sh go (host/go) and with the image
# built.  The zsyscall files come from mksyscall_minix.sh in the same
# directory (host/go/bin in PATH).  Then fold the result into the patches:
# std: ./regen-patch.sh go 1.27.5; xsys: patches/golang-x-sys-*.patch and,
# copied into kitty's vendor tree, patches/kitty-*-vendor-minix.patch.
set -eu
HERE=$(cd "$(dirname "$0")/.." && pwd)
REPO="$HERE/../minix"
WHAT=${1:?usage: mkzfiles.sh std|xsys}
W="$HERE/build/mkzfiles-$WHAT"
rm -rf "$W"
mkdir -p "$W/bin" "$W/payload"
printf '#!/bin/sh\necho Minix\n' > "$W/bin/uname"
# mkerrors.sh runs the table program with $GORUN: keep it instead
printf '#!/bin/sh\ncp "$1" "%s/payload/errors-table"\n' "$W" > "$W/bin/gorun-keep"
chmod +x "$W/bin/uname" "$W/bin/gorun-keep"
case "$WHAT" in
std)
	DIR="$HERE/src/go/src/syscall"
	# this mkerrors.sh wants a GOOS it knows (no "Docker build" check
	# for linux here): the bootstrap Go
	GOENV="GOROOT=$HERE/host/go-bootstrap PATH=$W/bin:$HERE/tc/amd64/bin:$HERE/host/go-bootstrap/bin:\$PATH GOOS=linux GOARCH=amd64"
	MKERRORS="./mkerrors.sh -m64"
	TYPES="go tool cgo -godefs types_minix.go | go run mkpost.go"
	;;
xsys)
	DIR="$HERE/build/xsys/unix"
	if [ ! -d "$DIR" ]; then
		cp -r "$HERE/src/go-mod/golang.org/x/sys@v0.47.0" "$HERE/build/xsys"
		chmod -R u+w "$HERE/build/xsys"
		(cd "$HERE/build/xsys" &&
		 patch -s -p1 < "$HERE/patches/golang-x-sys-0.47.0-minix.patch")
	fi
	# x/sys's mkerrors.sh refuses GOOS=linux outside its Docker build
	GOENV="GOROOT=$HERE/host/go PATH=$W/bin:$HERE/tc/amd64/bin:$HERE/host/go/bin:\$PATH GOOS=minix GOARCH=amd64"
	MKERRORS="bash mkerrors.sh -m64"
	TYPES="GOOS=linux go tool cgo -godefs types_minix.go | GOOS=linux GOOS_TARGET=minix GOARCH_TARGET=amd64 go run mkpost.go"
	;;
*) echo "mkzfiles: std or xsys" >&2; exit 1 ;;
esac
cat > "$W/gen.sh" <<EOF
#!/bin/sh
set -e
export $GOENV GOOS_TARGET=minix GORUN=gorun-keep GOTOOLCHAIN=local
export CC="x86_64-elf64-minix-gcc --sysroot=$HERE/sysroot-amd64"
cd "$DIR"
$MKERRORS > "$W/zerrors.go" 2> "$W/mkerrors.err" || { tail "$W/mkerrors.err"; exit 1; }
$TYPES > "$W/ztypes.go" 2> "$W/types.err" || { tail "$W/types.err"; exit 1; }
rm -rf _obj
EOF
chmod +x "$W/gen.sh"
"$REPO/docker/dev.sh" "$W/gen.sh"
[ -s "$W/payload/errors-table" ] || { echo "mkzfiles: no table program" >&2; exit 1; }
"$REPO/releasetools/x86_qemu.py" --arch amd64 ${IMAGE:+--image "$IMAGE"} \
	--payload "$W/payload" --timeout 600 \
	--cmd '/mnt/errors-table > /tmp/tables.go; echo ZTABLES-BEGIN; cat /tmp/tables.go; echo ZTABLES-END' \
	--expect 'ZTABLES-END' --expect 'HARNESS:DONE:0' --log "$W/tables.log"
{
	sed '1s|^// mkerrors.sh -m64$|// mkerrors.sh -m64 (MINIX: uname Minix, CC the cross compiler; the tables below from the program it builds, run on MINIX)|' "$W/zerrors.go"
	tr -d '\r' < "$W/tables.log" |
	    sed -n '/^ZTABLES-BEGIN/,/^ZTABLES-END/p' | sed '1d;$d'
} > "$DIR/zerrors_minix_amd64.go"
cp "$W/ztypes.go" "$DIR/ztypes_minix_amd64.go"
"$HERE/host/go/bin/gofmt" -w "$DIR/zerrors_minix_amd64.go" "$DIR/ztypes_minix_amd64.go"
echo "mkzfiles: $DIR/zerrors_minix_amd64.go, ztypes_minix_amd64.go"
