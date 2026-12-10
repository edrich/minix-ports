#!/bin/sh
# Wallpaper, Waybar text/clock updates, workspace indicator and session cleanup.
# Run after building the desktop ports. NOPREPARE=1 reuses the desktop image.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
ARCH=${ARCH:-amd64}
case "$ARCH" in
    i386) BUILD=$HERE/build; MEM=${MEM:-256} ;;
    amd64) BUILD=$HERE/build/amd64; MEM=${MEM:-512} ;;
    *) echo "unsupported ARCH=$ARCH" >&2; exit 1 ;;
esac
IMG=$BUILD/desktop/minix-desktop.img
WORK=$BUILD/test-desktop-shell
LOG=$HERE/tests/last-desktop-shell-$ARCH.log
SHOT1=$HERE/tests/last-desktop-shell-$ARCH-1.ppm
SHOT2=$HERE/tests/last-desktop-shell-$ARCH-2.ppm
[ -n "${NOPREPARE:-}" ] && [ -f "$IMG" ] || ARCH=$ARCH "$HERE/run-hyprland.sh" prepare
mkdir -p "$WORK/payload"
cp "$HERE/tests/desktop/shell.sh" "$WORK/payload/"
python3 - "$HERE/desktop/waybar.json" "$WORK/payload/waybar-test.json" <<'PY'
import json, sys
with open(sys.argv[1]) as f:
    config = json.load(f)
config['clock']['format'] = '{:%a %d %b  %H:%M:%S}'
config['clock']['interval'] = 1
with open(sys.argv[2], 'w') as f:
    json.dump(config, f)
PY
rm -f "$SHOT1" "$SHOT2"
"$HERE/../minix/releasetools/x86_qemu.py" --arch "$ARCH" --image "$IMG" \
    --payload "$WORK/payload" --mem "$MEM" --timeout 300 \
    --input "shell1=screendump $SHOT1" --input "shell2=screendump $SHOT2" \
    --cmd 'sh /mnt/shell.sh' --expect DESKTOP-SHELL-OK --expect HARNESS:DONE:0 \
    --log "$LOG" > "$WORK/run.log" 2>&1 || { cat "$WORK/run.log"; exit 1; }
python3 -I "$HERE/tests/checkdesktop-shell.py" "$SHOT1" "$SHOT2"
echo "DESKTOP-SHELL OK ($ARCH); $LOG"
