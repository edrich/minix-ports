#!/bin/sh
# signrepo.sh [DIR] - sign a repository's index for mpkg (Phase 17):
# DIR/pkg_summary.gz.sig = the ed25519 signature of DIR/pkg_summary.gz,
# in hex.  The index lists each package's SHA-256, so this vouches for
# every package.  DIR defaults to build/amd64/packages/All.
# The key: MPKG_SIGNING_KEY, default ~/.config/minix-ports/pkg-signing-key.pem
# (PEM, ed25519; never in the repository).  Its public half is
# local/mpkg/keys/minix-ports.pub, built into mpkg.
set -eu
HERE=$(cd "$(dirname "$0")/.." && pwd)
D=${1:-$HERE/build/amd64/packages/All}
KEY=${MPKG_SIGNING_KEY:-$HOME/.config/minix-ports/pkg-signing-key.pem}
[ -f "$D/pkg_summary.gz" ] || { echo "signrepo: no $D/pkg_summary.gz" >&2; exit 1; }
[ -r "$KEY" ] || { echo "signrepo: no signing key $KEY" >&2; exit 1; }
# The key must be the one mpkg trusts.
pub=$(openssl pkey -in "$KEY" -pubout -outform DER | tail -c 32 | xxd -p -c 64)
grep -qx "$pub" "$HERE/local/mpkg/keys/minix-ports.pub" || {
	echo "signrepo: $KEY is not the key in local/mpkg/keys/minix-ports.pub" >&2
	exit 1
}
tmp=$(mktemp)
openssl pkeyutl -sign -inkey "$KEY" -rawin -in "$D/pkg_summary.gz" -out "$tmp"
xxd -p -c 128 "$tmp" > "$D/pkg_summary.gz.sig"
rm -f "$tmp"
echo "signrepo: signed $D/pkg_summary.gz"
