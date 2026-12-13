#!/bin/sh
# pkg.sh - in-guest part of test-pkg.sh (Phase 17): a clean /usr/pkg; the
# base system's pkg_add installs lazygit from the repository on the
# payload disk (/mnt/repo/All), fetching its dependencies (git, openssl,
# zlib, gcc-runtime, ca-certificates) by itself; the programs run; pkg_info and pkg_admin
# check agree; pkg_delete removes every file it installed.
R=/mnt/repo/All
PKGS="lazygit git openssl zlib gcc-runtime ca-certificates"
# as root's login profile (etc/root/dot.profile); the harness shell has none
PATH=/sbin:/usr/sbin:/bin:/usr/bin:/usr/pkg/sbin:/usr/pkg/bin; export PATH
fails=0
ok() { echo "PKG: ok   $*"; }
bad() { echo "PKG: FAIL $*"; fails=$((fails + 1)); }

# The image comes with mpkg only (releasetools PREINSTALL_PACKAGES).
base=$(pkg_info 2>/dev/null | awk '{print $1}' | sed 's/-[0-9][^-]*$//' | tr '\n' ' ')
[ "$base" = "mpkg " ] && ok "only mpkg installed at first" || bad "installed at first: $base"
[ -e /usr/pkg/bin/lazygit ] && bad "/usr/pkg/bin/lazygit before pkg_add"

PKG_PATH=$R; export PKG_PATH
if pkg_add lazygit > /tmp/pkg_add.log 2>&1; then
	ok "pkg_add lazygit"
else
	bad "pkg_add lazygit:"; cat /tmp/pkg_add.log
fi
grep -i "warning" /tmp/pkg_add.log | head -5
for p in $PKGS; do
	i=$(pkg_info -e "$p") && ok "installed: $i" || bad "$p not installed"
done
v=$(/usr/pkg/bin/lazygit --version 2>&1 | tr ',' '\n' | grep '^ *version=')
[ "$v" = " version=0.68.0" ] && ok "lazygit runs:$v" || bad "lazygit --version: $v"
rm -rf /tmp/pr; mkdir /tmp/pr; cd /tmp/pr
if { git init -q && echo hi > f && git add f &&
    git -c user.name=t -c user.email=t@t commit -qm one; } > /tmp/git.log 2>&1 &&
    [ "$(git log --format=%s)" = one ]; then
	ok "git from the package commits"
else
	bad "git does not work:"; cat /tmp/git.log
fi
cd /
r=$(pkg_info -qR git | tr '\n' ' ')
case "$r" in *lazygit*) ok "git is required by: $r" ;; *) bad "pkg_info -R git: $r" ;; esac
if pkg_admin check $PKGS > /tmp/check.log 2>&1; then
	ok "pkg_admin check: files and checksums match"
else
	bad "pkg_admin check:"; head -20 /tmp/check.log
fi
nf=0; : > /tmp/pkgfiles
for p in $PKGS; do pkg_info -qL "$p" >> /tmp/pkgfiles; done
nf=$(wc -l < /tmp/pkgfiles | tr -d ' ')
[ "$nf" -gt 100 ] && ok "$nf files listed" || bad "only $nf files listed"

if pkg_delete $PKGS > /tmp/pkg_delete.log 2>&1; then
	ok "pkg_delete"
else
	bad "pkg_delete:"; cat /tmp/pkg_delete.log
fi
left=0
while read -r f; do [ -e "$f" ] || [ -h "$f" ] && left=$((left + 1)) && echo "left: $f"; done < /tmp/pkgfiles
[ $left = 0 ] && ok "no file left behind" || bad "$left files left behind"
left=$(pkg_info 2>/dev/null | awk '{print $1}' | sed 's/-[0-9][^-]*$//' | tr '\n' ' ')
[ "$left" = "$base" ] && ok "only mpkg installed at the end" || bad "left: $left"
[ ! -e /usr/pkg/bin/git ] && ok "git gone" || bad "git still there"

if [ $fails = 0 ]; then echo PKG-OK; else echo "PKG: $fails failed"; fi
