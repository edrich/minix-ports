#!/usr/bin/env python3
"""addminix.py FILE... - widen a Go file's build constraint to minix
wherever it names netbsd: "netbsd" -> "minix || netbsd" in //go:build,
"!netbsd" -> "!minix && !netbsd", and "minix" added next to netbsd in
// +build lines.  Files already naming minix are left alone."""
import re, sys
for f in sys.argv[1:]:
    s = open(f).read()
    lines = s.split('\n')
    done = False
    for i, l in enumerate(lines):
        if l.startswith('package '):
            break
        if 'minix' in l:
            done = True
            break
        if l.startswith('//go:build '):
            n = re.sub(r'!netbsd\b', '!minix && !netbsd', l)
            n = re.sub(r'(?<![!\w])netbsd\b', 'minix || netbsd', n)
            if n != l:
                lines[i] = n; done = True
        elif l.startswith('// +build '):
            n = re.sub(r'(?<![!\w])netbsd\b', 'minix netbsd', l)
            n = re.sub(r'!netbsd\b', '!minix,!netbsd', n)
            if n != l:
                lines[i] = n; done = True
    if not done:
        sys.exit('addminix: no netbsd constraint in ' + f)
    open(f, 'w').write('\n'.join(lines))
