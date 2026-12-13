#!/bin/sh
# Guest side of test-rust.sh: ripgrep and fd (ports/ripgrep.sh, fd.sh)
# against grep and find.  Prints CRATES-OK or CRATES-FAIL.
B=${1:-/mnt}
fail=0
ck() {	# ck <what> <got> <want>
	if [ "$2" = "$3" ]; then echo "ok   $1"; else
		echo "FAIL $1: got '$2' want '$3'"; fail=1; fi
}
ck "rg count" "$($B/rg -c '^#define' /usr/include/stdio.h)" \
	"$(grep -c '^#define' /usr/include/stdio.h)"
ck "rg files" "$($B/rg -l pthread_create /usr/include | sort | tr '\n' ' ')" \
	"$(grep -rl pthread_create /usr/include 2>/dev/null | sort | tr '\n' ' ')"
ck "rg -w -i" "$($B/rg -wic 'EOF' /usr/include/stdio.h)" \
	"$(grep -wic 'EOF' /usr/include/stdio.h)"
ck "rg --files" "$($B/rg --files /usr/include | wc -l | tr -d ' ')" \
	"$(find /usr/include -type f | wc -l | tr -d ' ')"
ck "fd files" "$($B/fd --color never -t f . /usr/include | wc -l | tr -d ' ')" \
	"$(find /usr/include -type f | wc -l | tr -d ' ')"
ck "fd -e" "$($B/fd --color never -e h '^stdio' /usr/include | sort | tr '\n' ' ')" \
	"$(find /usr/include -name 'stdio*.h' | sort | tr '\n' ' ')"
ck "fd dirs" "$($B/fd --color never -t d . /usr/include | wc -l | tr -d ' ')" \
	"$(find /usr/include -mindepth 1 -type d | wc -l | tr -d ' ')"
[ $fail = 0 ] && echo CRATES-OK || echo CRATES-FAIL
