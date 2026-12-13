#!/usr/bin/env python3
"""closure.py SUMMARY PKG... - print the package files that PKG... and
everything they depend on need, from a pkg_summary(5) file (plain or .gz).
Dependencies are DEPENDS patterns; their name part picks the package."""
import gzip
import re
import sys


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    path = sys.argv[1]
    data = (gzip.open if path.endswith(".gz") else open)(path, "rb").read()
    ents = {}
    for e in data.decode().strip().split("\n\n"):
        d, deps = {}, []
        for line in e.splitlines():
            k, v = line.split("=", 1)
            if k == "DEPENDS":
                deps.append(re.split(r"[<>=]|-\[", v)[0])
            else:
                d.setdefault(k, v)
        ents[d["PKGNAME"].rsplit("-", 1)[0]] = (d["FILE_NAME"], deps)
    seen, todo = [], list(sys.argv[2:])
    while todo:
        n = todo.pop()
        if n in seen:
            continue
        if n not in ents:
            sys.exit("closure: no package %s" % n)
        seen.append(n)
        todo += ents[n][1]
    for n in sorted(seen):
        print(ents[n][0])


if __name__ == "__main__":
    main()
