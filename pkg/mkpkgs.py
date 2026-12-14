#!/usr/bin/env python3
"""mkpkgs.py - binary packages from the ports' stages (Phase 17).

    pkg/mkpkgs.py [--arch amd64] [--out DIR] [port ...]

build-port.sh installs every port into build/<arch>/<port>/stage; this
makes pkgsrc binary packages of those stages, the format MINIX's base
pkg_install (pkg_add, pkg_delete, pkg_info; version 20130131) reads:

    DIR/All/<name>-<version>[nb<rev>].tgz  (other than [A-Za-z0-9._-] -> _)
    DIR/pkg_summary.gz       the repository index (pkg_summary(5))

A package is a gzipped tar: +CONTENTS (the packing list), +COMMENT,
+DESC, +BUILD_INFO, +SIZE_PKG, +SIZE_ALL, then the files under /usr/pkg
in packing-list order.  ELF files are stripped (--strip-unneeded).

Metadata comes from the recipe (ports/<port>.sh, sourced in sh): VERSION,
and optionally PKGVERSION (when VERSION is not a pkgsrc version, e.g. a
commit), PKGREVISION, COMMENT, HOMEPAGE, LICENSE, CATEGORIES and DEPENDS
(runtime dependencies that ELF does not show: data, fonts, programs run;
port names, or name>=version patterns).  +DESC is pkg/descr/<port> (what
the software is, for users); without it, the recipe's leading comment.
Without COMMENT the first line of that comment is used.  A port that
lacks COMMENT, HOMEPAGE, LICENSE or pkg/descr/<port> is reported.

Library dependencies are found from the ELF files' DT_NEEDED entries: a
library that another package ships makes that package a dependency
(name>=version); one of the base system is fine; any other is reported.

Without port arguments every port that has a stage is packaged and the
index lists them all; with arguments only those are (re)made, and the
index is rebuilt from all packages present in DIR/All.
"""

import argparse
import fnmatch
import gzip
import hashlib
import io
import os
import re
import stat
import subprocess
import sys
import tarfile
import tempfile
import time

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PREFIX = "usr/pkg"
OPSYS = "Minix"
PKGTOOLS_VERSION = "20130131"

ARCHES = {
    # arch: (MACHINE_ARCH, target triple, toolchain bin, OS objdir)
    "amd64": ("x86_64", "x86_64-elf64-minix", "tc/amd64/bin",
              "../obj.docker.amd64/destdir.amd64"),
}

META_VARS = ("VERSION", "PKGVERSION", "PKGREVISION", "COMMENT", "HOMEPAGE",
             "LICENSE", "CATEGORIES", "DEPENDS", "URL", "PKG_OMIT")

# Install scripts: pkg/scripts/<port>.<phase> fragments, and triggers for
# files a package ships.  pkg_add runs "+INSTALL <pkg> PRE-INSTALL" before
# extracting and "... POST-INSTALL" after; pkg_delete runs "+DEINSTALL <pkg>
# DEINSTALL" before removing files and "... POST-DEINSTALL" after.
PHASES = {"+INSTALL": ("PRE-INSTALL", "POST-INSTALL"),
          "+DEINSTALL": ("DEINSTALL", "POST-DEINSTALL")}
FONT_CACHE = """\
# fonts changed: refresh fontconfig's cache (when fontconfig is installed)
[ -x "$PREFIX/bin/fc-cache" ] && "$PREFIX/bin/fc-cache" -s > /dev/null 2>&1
"""
MIME_DB = """\
# MIME definitions changed: rebuild the shared MIME database
[ -x "$PREFIX/bin/update-mime-database" ] &&
    "$PREFIX/bin/update-mime-database" "$PREFIX/share/mime" > /dev/null 2>&1
"""
TRIGGERS = [("share/fonts/", FONT_CACHE, ("POST-INSTALL", "POST-DEINSTALL")),
            ("share/mime/packages/", MIME_DB, ("POST-INSTALL", "POST-DEINSTALL"))]


def die(msg):
    sys.exit("mkpkgs: " + msg)


def os_release():
    """OS_RELEASE of the MINIX tree next to minix-ports (uname -r)."""
    cfg = os.path.join(HERE, "../minix/minix/include/minix/config.h")
    with open(cfg) as f:
        m = re.search(r'#define OS_RELEASE "([^"]+)"', f.read())
    if not m:
        die("no OS_RELEASE in " + cfg)
    return m.group(1)


def overlays():
    """Overlay recipe directories (pkg/overlays.sh)."""
    out = subprocess.run([os.path.join(HERE, "pkg", "overlays.sh")],
                         check=True, capture_output=True, text=True).stdout
    return [d for d in out.split("\n") if d]


def recipe_dirs():
    """(recipe dir, descr dir, scripts dir, PKGPATH prefix): ports/ first,
    then the overlays (D/descr, D/scripts; PKGPATH from D's parent)."""
    dirs = [(os.path.join(HERE, "ports"), os.path.join(HERE, "pkg", "descr"),
             os.path.join(HERE, "pkg", "scripts"), "minix-ports")]
    for d in overlays():
        dirs.append((d, os.path.join(d, "descr"), os.path.join(d, "scripts"),
                     os.path.basename(os.path.dirname(d))))
    return dirs


def find_recipe(port):
    for rdir, ddir, sdir, prefix in recipe_dirs():
        if os.path.exists(os.path.join(rdir, port + ".sh")):
            return rdir, ddir, sdir, prefix
    return None


def recipe_meta(port, arch):
    """Source the recipe in sh (as build-port.sh does) and read its
    package variables; DESCR is its leading comment block."""
    rdir, ddir, _, _ = find_recipe(port)
    recipe = os.path.join(rdir, port + ".sh")
    script = 'set -e; . "$1"; ' + "; ".join(
        'printf "%%s\\037" "${%s:-}"' % v for v in META_VARS)
    env = dict(os.environ, HERE=HERE, RECIPE_DIR=rdir, ARCH=arch,
               PREFIX="/" + PREFIX,
               SYSROOT=os.path.join(HERE, "sysroot-" + arch),
               HOST=os.path.join(HERE, "host"), TARGET=ARCHES[arch][1],
               TC=os.path.join(HERE, ARCHES[arch][2]))
    out = subprocess.run(["sh", "-c", script, "sh", recipe], env=env,
                         check=True, capture_output=True, text=True).stdout
    meta = dict(zip(META_VARS, out.split("\037")))
    descr = []
    with open(recipe) as f:
        for line in f:
            if not line.startswith("#"):
                break
            descr.append(line[1:].strip())
    text = " ".join(descr)
    # "# name: what it is (Phase N).  More..." -> COMMENT "what it is"
    m = re.match(r"\s*[\w.+-]+:\s*(.*?)(\s*\(|\.\s|\.$|$)", text)
    missing = [v for v in ("COMMENT", "HOMEPAGE", "LICENSE") if not meta[v]]
    if not meta["COMMENT"]:
        meta["COMMENT"] = (m.group(1) if m else port).strip() or port
    meta["DESCR"] = reflow(text) or meta["COMMENT"]
    dfile = os.path.join(ddir, port)
    if os.path.exists(dfile):
        with open(dfile) as f:
            meta["DESCR"] = f.read().strip("\n")
    else:
        missing.append(os.path.relpath(dfile, HERE))
    if missing:
        print("mkpkgs: warning: %s: no %s" % (port, ", ".join(missing)),
              file=sys.stderr)
    return meta


def reflow(text, width=72):
    lines, cur = [], ""
    for w in text.split():
        if cur and len(cur) + 1 + len(w) > width:
            lines.append(cur)
            cur = w
        else:
            cur = (cur + " " + w) if cur else w
    if cur:
        lines.append(cur)
    return "\n".join(lines)


def pkg_version(port, meta):
    v = meta["PKGVERSION"] or meta["VERSION"]
    if not v:
        die("%s: no VERSION" % port)
    v = v.replace("-", ".")
    if (not re.match(r"^[0-9][0-9A-Za-z._]*$", v)
            or re.search(r"[0-9a-f]{12,}", v)):
        die("%s: %r is not a package version: set PKGVERSION" % (port, v))
    if meta["PKGREVISION"]:
        v += "nb" + meta["PKGREVISION"]
    return v


def is_elf(path):
    try:
        with open(path, "rb") as f:
            return f.read(4) == b"\x7fELF"
    except OSError:
        return False


def elf_info(readelf, path):
    """(is shared object, [DT_NEEDED], soname)"""
    out = subprocess.run([readelf, "-h", "-d", path], capture_output=True,
                         text=True).stdout
    shared = "DYN (Shared object file)" in out
    needed = re.findall(r"\(NEEDED\)\s+Shared library: \[([^\]]+)\]", out)
    son = re.findall(r"\(SONAME\)\s+Library soname: \[([^\]]+)\]", out)
    return shared, needed, son[0] if son else None


class Port:
    def __init__(self, name, arch):
        self.name = name
        self.stage = os.path.join(HERE, "build", arch, name, "stage")
        self.meta = recipe_meta(name, arch)
        self.version = pkg_version(name, self.meta)
        self.pkgname = "%s-%s" % (name, self.version)
        # The file name: GitHub Releases renames other characters in asset
        # names (libsigc++); pkg_summary's FILE_NAME gives it to clients.
        self.fname = re.sub(r"[^A-Za-z0-9._-]", "_", self.pkgname) + ".tgz"
        self.files = []     # paths relative to the prefix, sorted
        self.dirs = []      # empty directories
        self.outside = []   # stage paths outside the prefix
        root = os.path.join(self.stage, PREFIX)
        for d, subdirs, files in os.walk(self.stage):
            rel = os.path.relpath(d, self.stage)
            for n in files + [s for s in subdirs
                              if os.path.islink(os.path.join(d, s))]:
                p = os.path.normpath(os.path.join(rel, n))
                if p.startswith(PREFIX + "/"):
                    self.files.append(p[len(PREFIX) + 1:])
                else:
                    self.outside.append("/" + p)
            if (d.startswith(root + "/") and not files and not subdirs):
                self.dirs.append(os.path.relpath(d, root))
        # PKG_OMIT: files made on the guest by +INSTALL (caches), not packaged
        omit = self.meta["PKG_OMIT"].split()
        if omit:
            keep = lambda p: not any(fnmatch.fnmatch(p, o) for o in omit)
            self.files = [p for p in self.files if keep(p)]
            self.dirs = [p for p in self.dirs if keep(p)]
        self.files.sort()
        self.dirs.sort()

    def path(self, rel):
        return os.path.join(self.stage, PREFIX, rel)


def base_libraries(osdest):
    libs = set()
    for d in ("lib", "usr/lib", "usr/X11R7/lib"):
        p = os.path.join(osdest, d)
        if os.path.isdir(p):
            libs.update(os.listdir(p))
    return libs


def build_index(ports, readelf):
    """library file name -> port, for the shared objects under lib/ (and
    the names of the symlinks to them).  lib/ itself first: a program's
    private libraries in subdirectories (lib/weston, found by its
    RUNPATH) only fill in names lib/ does not have."""
    index = {}
    for top in (True, False):
        for port in ports:
            index_port(index, port, top)
    return index


def index_port(index, port, top):
    for rel in port.files:
        if not rel.startswith("lib/") or ("/" in rel[4:]) == top:
            continue
        full = port.path(rel)
        name = os.path.basename(rel)
        if ".so" not in name:
            continue
        if not os.path.islink(full) and not is_elf(full):
            continue
        other = index.get(name)
        if other and other is not port:
            if top:
                print("mkpkgs: warning: %s is in %s and %s"
                      % (rel, other.name, port.name), file=sys.stderr)
            continue
        index[name] = port


def make_scripts(port):
    """+INSTALL and +DEINSTALL texts (None when empty)."""
    parts = {ph: [] for phs in PHASES.values() for ph in phs}
    for ph in parts:
        frag = os.path.join(find_recipe(port.name)[2],
                            "%s.%s" % (port.name, ph.lower()))
        if os.path.exists(frag):
            with open(frag) as f:
                parts[ph].append(f.read().rstrip("\n") + "\n")
    for prefix, text, phases in TRIGGERS:
        if any(p.startswith(prefix) for p in port.files):
            for ph in phases:
                parts[ph].append(text)
    out = {}
    for script, phases in PHASES.items():
        if not any(parts[ph] for ph in phases):
            continue
        t = ["#!/bin/sh",
             "# %s of %s (minix-ports pkg/mkpkgs.py)" % (script, port.pkgname),
             'PREFIX=${PKG_PREFIX:-/%s}' % PREFIX,
             'case "$2" in']
        for ph in phases:
            if parts[ph]:
                t.append("%s)" % ph)
                t += ["\t" + l if l else l
                      for l in "".join(parts[ph]).rstrip("\n").split("\n")]
                t.append("\t;;")
        t += ["esac", "exit 0", ""]
        out[script] = "\n".join(t)
    return out


def make_package(port, index, baselibs, tools, out, osrel, machine_arch):
    readelf, strip = tools
    tmp = tempfile.mkdtemp(prefix="mkpkgs-")
    deps, unresolved, entries, size = {}, set(), [], 0
    inodes = {}
    for rel in port.files:
        full = port.path(rel)
        st = os.lstat(full)
        if stat.S_ISLNK(st.st_mode):
            entries.append((rel, "link", os.readlink(full), st))
            continue
        key = (st.st_dev, st.st_ino)
        if st.st_nlink > 1 and key in inodes:
            entries.append((rel, "hard", inodes[key], st))
            continue
        inodes[key] = rel
        src = full
        if is_elf(full) and "/testdata/" not in rel:
            shared, needed, _ = elf_info(readelf, full)
            for lib in needed:
                p = index.get(lib)
                if p is port:
                    continue
                if p is not None:
                    deps[p.name] = p
                elif lib not in baselibs:
                    unresolved.add(lib)
            src = os.path.join(tmp, "%d" % len(entries))
            r = subprocess.run([strip, "--strip-unneeded", "-o", src,
                                full], capture_output=True)
            if r.returncode != 0:
                src = full
        entries.append((rel, "file", src, st))
        size += os.path.getsize(src)

    for d in port.meta["DEPENDS"].split():
        name = re.split(r"[<>=]|-\[", d)[0]
        if name not in ALL_PORTS:
            die("%s: DEPENDS %s: no such port" % (port.name, d))
        deps[name] = d if re.search(r"[<>=\[]", d) else ALL_PORTS[name]

    pkgdeps = []
    for name in sorted(deps):
        d = deps[name]
        pkgdeps.append(d if isinstance(d, str)
                       else "%s>=%s" % (d.name, d.version))

    # +CONTENTS
    pl = ["@name " + port.pkgname]
    pl += ["@pkgdep " + d for d in pkgdeps]
    pl.append("@cwd /" + PREFIX)
    for rel, kind, data, st in entries:
        pl.append(rel)
        if kind == "link":
            pl.append("@comment Symlink:" + data)
        elif kind == "file":
            with open(data, "rb") as f:
                pl.append("@comment MD5:" + hashlib.md5(f.read()).hexdigest())
    pl += ["@pkgdir " + d for d in port.dirs]
    # Reproducible: the same stage and metadata give the same bytes (so
    # pkg/publish.py uploads only what changed).  The date is the stage's.
    mtime = max([int(st.st_mtime) for _, _, _, st in entries] or [0])
    build_date = time.strftime("%Y-%m-%d %H:%M:%S +0000", time.gmtime(mtime))
    build_info = [
        "BUILD_DATE=" + build_date,
        "CATEGORIES=" + (port.meta["CATEGORIES"] or "misc"),
        "HOMEPAGE=" + port.meta["HOMEPAGE"],
        "LICENSE=" + port.meta["LICENSE"],
        "MACHINE_ARCH=" + machine_arch,
        "OPSYS=" + OPSYS,
        "OS_VERSION=" + osrel,
        "PKGPATH=%s/%s" % (find_recipe(port.name)[3], port.name),
        "PKGTOOLS_VERSION=" + PKGTOOLS_VERSION,
    ]
    meta = [
        ("+CONTENTS", "\n".join(pl) + "\n"),
        ("+COMMENT", port.meta["COMMENT"] + "\n"),
        ("+DESC", port.meta["DESCR"] + "\n"),
    ]
    scripts = make_scripts(port)
    meta += [(n, scripts[n]) for n in ("+INSTALL", "+DEINSTALL") if n in scripts]
    meta += [
        ("+BUILD_INFO", "\n".join(build_info) + "\n"),
        ("+SIZE_PKG", "%d\n" % size),
        ("+SIZE_ALL", "%d\n" % size),
    ]

    os.makedirs(os.path.join(out, "All"), exist_ok=True)
    fname = port.fname
    # older versions of this package (not glib-networking for glib)
    old = re.compile(re.escape(fname.rsplit("-", 1)[0]) + r"-[0-9][^-]*\.tgz$")
    for f in os.listdir(os.path.join(out, "All")):
        if old.match(f) and f != fname:
            os.unlink(os.path.join(out, "All", f))
    dest = os.path.join(out, "All", fname)
    with open(dest + ".tmp", "wb") as raw:
        with gzip.GzipFile(fileobj=raw, mode="wb", mtime=0,
                           filename="") as gz:
            with tarfile.open(fileobj=gz, mode="w",
                              format=tarfile.USTAR_FORMAT) as tar:
                for name, text in meta:
                    data = text.encode()
                    ti = tarfile.TarInfo(name)
                    ti.size, ti.mtime = len(data), mtime
                    ti.mode = 0o755 if name in PHASES else 0o644
                    ti.uname, ti.gname = "root", "wheel"
                    tar.addfile(ti, io.BytesIO(data))
                for rel, kind, data, st in entries:
                    ti = tarfile.TarInfo(rel)
                    ti.mtime = int(st.st_mtime)
                    ti.uname, ti.gname = "root", "wheel"
                    ti.mode = stat.S_IMODE(st.st_mode)
                    if kind == "link":
                        ti.type, ti.linkname = tarfile.SYMTYPE, data
                        tar.addfile(ti)
                    elif kind == "hard":
                        ti.type, ti.linkname = tarfile.LNKTYPE, data
                        tar.addfile(ti)
                    else:
                        ti.size = os.path.getsize(data)
                        with open(data, "rb") as f:
                            tar.addfile(ti, f)
    os.replace(dest + ".tmp", dest)
    for n in os.listdir(tmp):
        os.unlink(os.path.join(tmp, n))
    os.rmdir(tmp)
    if unresolved:
        print("mkpkgs: warning: %s: libraries not in any package or the "
              "base system: %s" % (port.name, " ".join(sorted(unresolved))),
              file=sys.stderr)
    return {"meta": meta, "pkgdeps": pkgdeps, "file": fname}


def summary_entry(path):
    """pkg_summary(5) entry of a package file."""
    with tarfile.open(path, "r:gz") as tar:
        meta = {}
        for ti in tar:
            if not ti.name.startswith("+"):
                break
            meta[ti.name] = tar.extractfile(ti).read().decode()
    contents = meta["+CONTENTS"].splitlines()
    name = next(l[6:] for l in contents if l.startswith("@name "))
    deps = [l[8:] for l in contents if l.startswith("@pkgdep ")]
    info = dict(l.split("=", 1) for l in meta.get("+BUILD_INFO",
                                                  "").splitlines() if "=" in l)
    with open(path, "rb") as f:
        sha = hashlib.sha256(f.read()).hexdigest()
    e = ["PKGNAME=" + name]
    e += ["DEPENDS=" + d for d in deps]
    e += ["COMMENT=" + meta["+COMMENT"].strip(),
          "SIZE_PKG=" + meta.get("+SIZE_PKG", "0").strip()]
    for k in ("BUILD_DATE", "CATEGORIES", "HOMEPAGE", "LICENSE",
              "MACHINE_ARCH", "OPSYS", "OS_VERSION", "PKGPATH",
              "PKGTOOLS_VERSION"):
        if info.get(k):
            e.append("%s=%s" % (k, info[k]))
    e += ["FILE_NAME=" + os.path.basename(path),
          "FILE_SIZE=%d" % os.path.getsize(path),
          "FILE_CKSUM=sha256 " + sha]
    e += ["DESCRIPTION=" + l for l in meta["+DESC"].rstrip("\n").split("\n")]
    return "\n".join(e) + "\n"


def write_summary(out):
    alldir = os.path.join(out, "All")
    names = sorted(n for n in os.listdir(alldir) if n.endswith(".tgz"))
    text = "\n".join(summary_entry(os.path.join(alldir, n)) for n in names)
    for ext, opener in ((".gz", lambda p: gzip.GzipFile(p, "wb", mtime=0)),
                        ("", lambda p: open(p, "wb"))):
        with opener(os.path.join(alldir, "pkg_summary" + ext)) as f:
            f.write(text.encode())
    return len(names)


ALL_PORTS = {}


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--arch", default="amd64", choices=sorted(ARCHES))
    ap.add_argument("--out", help="repository directory "
                    "(default build/<arch>/packages)")
    ap.add_argument("ports", nargs="*")
    a = ap.parse_args()
    machine_arch, target, tcbin, osdest = ARCHES[a.arch]
    out = a.out or os.path.join(HERE, "build", a.arch, "packages")
    tools = (os.path.join(HERE, tcbin, target + "-readelf"),
             os.path.join(HERE, tcbin, target + "-strip"))
    osrel = os_release()
    baselibs = base_libraries(os.path.join(HERE, osdest))
    if not baselibs:
        die("no base system libraries under " + osdest)

    names = sorted({n[:-3] for rdir, _, _, _ in recipe_dirs()
                    for n in os.listdir(rdir) if n.endswith(".sh")})
    staged = [n for n in names if os.path.isdir(
        os.path.join(HERE, "build", a.arch, n, "stage"))]
    for n in staged:
        ALL_PORTS[n] = Port(n, a.arch)
    want = a.ports or staged
    for n in want:
        if n not in ALL_PORTS:
            die("%s: no recipe or no stage (run build-port.sh %s)" % (n, n))
    index = build_index([ALL_PORTS[n] for n in staged], tools[0])

    if not a.ports:
        # a full run: drop packages of ports or versions that are gone
        alldir = os.path.join(out, "All")
        keep = {ALL_PORTS[n].fname for n in want}
        if os.path.isdir(alldir):
            for f in os.listdir(alldir):
                if f.endswith(".tgz") and f not in keep:
                    os.unlink(os.path.join(alldir, f))
    bad = 0
    for n in want:
        port = ALL_PORTS[n]
        if port.outside:
            print("mkpkgs: %s installs outside /%s: %s" % (
                n, PREFIX, " ".join(port.outside[:5])), file=sys.stderr)
            bad += 1
            continue
        if not port.files:
            print("mkpkgs: %s: empty stage" % n, file=sys.stderr)
            bad += 1
            continue
        r = make_package(port, index, baselibs, tools, out, osrel,
                         machine_arch)
        print("%-40s %s" % (port.pkgname, " ".join(r["pkgdeps"])))
    count = write_summary(out)
    print("mkpkgs: %d packages in %s/All%s" % (
        count, out, ", %d ports failed" % bad if bad else ""))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
