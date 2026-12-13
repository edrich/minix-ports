#!/bin/sh
# rust/regen-library-patch.sh: fold the edits in src/rust-library-<nightly>
# into patches/rust-library-<nightly>-minix.patch (the diff against
# rust-src + minixify.py).  In the container.
set -eu
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/rust/env.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cp -a /opt/rust/lib/rustlib/src/rust/library "$T/a"
python3 "$HERE/rust/minixify.py" "$T/a" >/dev/null
cp -a "$RUST_LIB" "$T/b"
(cd "$T" && diff -ruN a b) > "$HERE/patches/rust-library-$NIGHTLY-minix.patch" || true
echo "regen: $(grep -c '^diff' "$HERE/patches/rust-library-$NIGHTLY-minix.patch") files"
