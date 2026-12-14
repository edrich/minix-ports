#!/bin/sh
# overlays.sh - print the recipe overlay directories, one per line.
#
# An overlay is a distribution's own packages, kept in its repository: a
# directory D with D/<name>.sh (recipes, as ports/), D/descr/<name> and
# D/scripts/<name>.<phase> (as pkg/descr and pkg/scripts).  build-port.sh
# and pkg/mkpkgs.py look there after ports/.  $MINIX_PORTS_OVERLAYS
# (':'-separated) names them; by default ../packages (minix-ports as a
# submodule of a distribution, e.g. hyprminix) and ../hyprminix/packages
# (checked out side by side), those that exist.  The default matters: a
# full mkpkgs run drops the packages of recipes it cannot find.
HERE=$(cd "$(dirname "$0")/.." && pwd)
if [ -n "${MINIX_PORTS_OVERLAYS+set}" ]; then
	list=$MINIX_PORTS_OVERLAYS
else
	list=$HERE/../packages:$HERE/../hyprminix/packages
fi
IFS=:
for d in $list; do
	[ -n "$d" ] && [ -d "$d" ] && (cd "$d" && pwd)
done
