#!/bin/sh
# Runs inside the prepared desktop image. The host checks both screendumps.
set -eu
S=/usr/pkg/bin/start-hyprland
D=/usr/pkg/share/minix-desktop
owner() { ps -axo user,command | grep "$1" | grep -v grep | awk '{print $1}' | head -1; }
waitfor() {
    n=0
    while ! eval "$2" && [ "$n" -lt "$1" ]; do sleep 1; n=$((n+1)); done
    eval "$2"
}
# The session started at boot; restart it with a test bar configuration
# that exercises periodic updates without waiting a minute (this boot is a
# snapshot).
waitfor 60 '$S status > /dev/null'
$S stop
cp /mnt/waybar-test.json "$D/waybar.json"
$S
waitfor 30 '[ "$(owner /usr/pkg/bin/waybar)" = desk ]'
waitfor 30 '[ "$(owner /usr/pkg/bin/swaybg)" = desk ]'
waitfor 30 'grep -q "Bar configured" /tmp/waybar.log'
sleep 3
echo HARNESS:INPUT:shell1
sleep 2
$S ctl dispatch workspace 2
waitfor 10 '$S ctl monitors | grep -q "active workspace: 2 ("'
sleep 3
echo HARNESS:INPUT:shell2
sleep 2
$S status
cat /tmp/waybar.log
! grep -iE 'critical|error|segmentation' /tmp/waybar.log
$S stop
waitfor 15 '[ -z "$(owner /usr/pkg/bin/waybar)" ]'
waitfor 15 '[ -z "$(owner /usr/pkg/bin/swaybg)" ]'
echo DESKTOP-SHELL-OK
