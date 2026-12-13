#!/usr/bin/env python3
"""Make target_os = "minix" follow NetBSD in a Rust source tree (std, the
libc crate, ...): every `target_os = "netbsd"` in a cfg becomes
`any(target_os = "netbsd", target_os = "minix")`.  With --crates (for
vendored crates, not std) a `<expr> == "netbsd"` test of the target OS in
a build script also becomes `(<expr> == "netbsd" || <expr> == "minix")`.  The MINIX differences
are then patched by hand (patches/rust-library-*-minix.patch).
Lines that mention MINIX are left alone: a deliberately NetBSD-only cfg
carries a "MINIX" comment on its line.  Run it on pristine sources
(build-rust.sh, regen-library-patch.sh do), not on the edited tree.
Usage: minixify.py [--crates] <dir>...  (idempotent)"""
import os, re, sys

PAT = re.compile(r'target_os\s*=\s*"netbsd"')
NEW = 'any(target_os = "netbsd", target_os = "minix")'
DONE = 'any(target_os = "netbsd", target_os = "minix")'
# build.rs: os == "netbsd", target_os.as_str() == "netbsd", ...
EQ = re.compile(r'(?<![\w.])([A-Za-z_][\w.]*(?:\(\))?)\s*==\s*"netbsd"(?!\s*\|\|\s*\1\s*==\s*"minix")')

def fix(path):
    s = open(path, encoding='utf-8').read()
    if '"netbsd"' not in s:
        return 0
    n0 = 0
    if CRATES and os.path.basename(path) == 'build.rs':
        def eq(m):
            ls = s.rfind('\n', 0, m.start()) + 1
            le = s.find('\n', m.end())
            if 'MINIX' in s[ls:le if le >= 0 else len(s)]:
                return m.group(0)
            return f'({m[1]} == "netbsd" || {m[1]} == "minix")'
        s, n0 = EQ.subn(eq, s)
    out, n, i = [], 0, 0
    for m in PAT.finditer(s):
        ls = s.rfind('\n', 0, m.start()) + 1
        le = s.find('\n', m.end())
        if 'MINIX' in s[ls:le if le >= 0 else len(s)]:
            continue
        # already converted
        if s[max(0, m.start() - 4):m.start()] == 'any(' and \
           s.startswith(DONE, m.start() - 4):
            continue
        out.append(s[i:m.start()]); out.append(NEW); i = m.end(); n += 1
    out.append(s[i:])
    if n or n0:
        open(path, 'w', encoding='utf-8').write(''.join(out))
    return n + n0

args = sys.argv[1:]
CRATES = bool(args) and args[0] == '--crates'
if CRATES:
    args = args[1:]
total = 0
for top in args:
    for d, _, files in os.walk(top):
        for f in files:
            if f.endswith('.rs'):
                total += fix(os.path.join(d, f))
print(f"minixify: {total} cfgs")
