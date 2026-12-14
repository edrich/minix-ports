#!/bin/sh
# run-hyprland.sh - boot MINIX with the ports tree installed, for trying
# Hyprland by hand.
#
#  1. Prepare (automatic when stale): copy ../minix/minix_amd64.img (it has
#     mpkg) to build/amd64/desktop/minix-desktop.img and install the
#     desktop there from packages: `mpkg install $DESKTOP_PKGS` (default
#     minix-desktop git curl vim) from a repository on the payload disk
#     (their closure out of
#     build/amd64/packages/All, with the signed index), then DHCP on em0
#     (desktop/install.sh), using the headless harness with --persist.
#     The minix-desktop package (desktop/ files; ports/minix-desktop.sh)
#     is remade first when desktop/ is newer.  Redone whenever the base
#     image or the package index is newer than the desktop image.
#     ARCH=i386: minix_x86.img and build/desktop (no packages are made
#     for i386 any more).
#  2. Boot it: serial console (root login, no password) in this terminal,
#     screen on VNC 127.0.0.1:5901 (a viewer is started if one is found).
#     Hyprland starts at boot (rc.d/hyprland, as "desk"); SUPER+Return
#     (or ALT+Return) in the VNC window opens foot.  In the guest:
#     `start-hyprland stop` / `start-hyprland` (again);
#     `start-hyprland disable` (with PERSIST=1) keeps it off at boot.
#     Leave with `poweroff`, or Ctrl-A x.
#
# Env: ARCH=i386|amd64  IMAGE=<base image>  VNC=<display, default 1>
#      DESKTOP_PKGS=<packages of the desktop image, see 1.>
#      MEM=<MB, default 768 on i386, 1024 on amd64: the web browser>
#      PERSIST=1 (keep guest changes; default snapshot - crashed
#      compositors' core dumps otherwise fill the root fs)
#      NOVIEWER=1 (do not start a VNC viewer)
#      NONET=1 (no NIC; default: e1000 on QEMU user-mode networking, the
#      guest configures it by DHCP at boot - curl and git https work)
# Args: prepare (only step 1, forced).  Gate: test-desktop.sh.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../minix" && pwd)
ARCH=${ARCH:-amd64}
case "$ARCH" in
	i386)
		BASE=${IMAGE:-$REPO/minix_x86.img}
		WORK=$HERE/build/desktop
		BOOTDIR=$HERE/../obj.docker.i386/destdir.i386/boot/minix/.temp
		[ -d "$BOOTDIR" ] || BOOTDIR=$HERE/../obj.i386/destdir.i386/boot/minix/.temp
		MEM=${MEM:-768}
		QEMU=qemu-system-i386
		;;
	amd64)
		BASE=${IMAGE:-$REPO/minix_amd64.img}
		WORK=$HERE/build/amd64/desktop
		BOOTDIR=$HERE/../obj.docker.amd64/destdir.amd64/boot/minix/.temp
		[ -d "$BOOTDIR" ] || BOOTDIR=$HERE/../obj.amd64/destdir.amd64/boot/minix/.temp
		MEM=${MEM:-1024}
		QEMU=qemu-system-x86_64
		;;
	*) echo "run-hyprland: unsupported ARCH=$ARCH" >&2; exit 1 ;;
esac
IMG=$WORK/minix-desktop.img
VNC=${VNC:-1}

PKGS=$HERE/build/$ARCH/packages/All
# What the desktop image comes with (more: mpkg install, in the guest).
DESKTOP_PKGS=${DESKTOP_PKGS:-minix-desktop git curl vim}

# The minix-desktop package is made from desktop/: remake it when older.
desktop_package() {
	p=$(ls "$PKGS"/minix-desktop-[0-9]*.tgz 2> /dev/null | tail -1)
	[ -n "$p" ] && [ -z "$(find "$HERE/desktop" "$HERE/ports/minix-desktop.sh" \
	    "$HERE/pkg/scripts" "$HERE/pkg/descr/minix-desktop" -newer "$p" \
	    ! -name install.sh | head -1)" ] &&
	    return 0
	echo "== making the minix-desktop package"
	ARCH="$ARCH" "$HERE/build-port.sh" minix-desktop > "$WORK/minix-desktop.log" 2>&1 &&
	    "$HERE/pkg/mkpkgs.py" minix-desktop > /dev/null &&
	    "$HERE/pkg/signrepo.sh" "$PKGS" > /dev/null ||
	    { echo "making minix-desktop failed, see $WORK/minix-desktop.log"; exit 1; }
}

stale() {
	[ ! -f "$IMG" ] && return 0
	[ "$BASE" -nt "$IMG" ] && return 0
	[ "$PKGS/pkg_summary.gz" -nt "$IMG" ]
}

prepare() {
	echo "== preparing $IMG"
	mkdir -p "$WORK"
	rm -rf "$WORK/payload" "$IMG.tmp"
	mkdir -p "$WORK/payload/repo" "$WORK/payload/scripts"
	# The desktop's packages (pkg/mkpkgs.py), installed with mpkg.
	for f in $(python3 "$HERE/pkg/closure.py" "$PKGS/pkg_summary.gz" $DESKTOP_PKGS); do
		cp "$PKGS/$f" "$WORK/payload/repo/"
	done
	cp "$PKGS/pkg_summary.gz" "$PKGS/pkg_summary.gz.sig" "$WORK/payload/repo/"
	cp "$HERE/desktop/install.sh" "$WORK/payload/scripts/"
	cp --sparse=always "$BASE" "$IMG.tmp"
	"$REPO/releasetools/x86_qemu.py" --arch "$ARCH" --image "$IMG.tmp" --bootdir "$BOOTDIR" \
		--persist --payload "$WORK/payload" --timeout 900 --mem "$MEM" \
		--cmd "sh /mnt/scripts/install.sh $DESKTOP_PKGS" \
		--cmd 'df' \
		--expect 'HARNESS:DONE:0' \
		--log "$WORK/prepare.log" > /dev/null ||
		{ echo "prepare failed, see $WORK/prepare.log"; exit 1; }
	mv "$IMG.tmp" "$IMG"
	rm -rf "$WORK/payload"
	echo "== prepared"
}

mkdir -p "$WORK"
desktop_package
if [ "${1:-}" = prepare ]; then prepare; exit 0; fi
stale && prepare

if [ -z "${NOVIEWER:-}" ]; then
	for v in gvncviewer vncviewer remmina; do
		command -v $v > /dev/null || continue
		case $v in
		remmina) arg=vnc://127.0.0.1:$((5900 + VNC)) ;;
		*) arg=127.0.0.1:$VNC ;;
		esac
		(sleep 2; exec $v $arg > /dev/null 2>&1) &
		break
	done
fi

cat <<EOF
== MINIX on VNC 127.0.0.1:$((5900 + VNC)) (display :$VNC); console below.
   Hyprland starts at boot.  Serial console: root, no password.
   Quit: poweroff, or Ctrl-A x
EOF
snap=,snapshot=on; [ -n "${PERSIST:-}" ] && snap=
mods=$(cd "$BOOTDIR" && ls mod* | sort | tr '\n' ',' | sed 's/,$//')
cd "$BOOTDIR"
net="-netdev user,id=net0 -device e1000,netdev=net0"
[ -n "${NONET:-}" ] && net=
accel=tcg; [ -r /dev/kvm ] && [ -w /dev/kvm ] && accel=kvm
exec "$QEMU" -machine pc -accel $accel -m "$MEM" -vga std \
	-display none -vnc 127.0.0.1:$VNC -no-reboot \
	-serial mon:stdio \
	-kernel kernel -initrd "$mods" \
	-append "rootdevname=c0d0p0 console=tty00" \
	$net \
	-drive "file=$IMG,format=raw,if=ide,index=0,media=disk$snap"
