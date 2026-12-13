#!/usr/bin/env python3
"""publish.py [--dry-run] [DIR] - publish a signed package repository
(Phase 17) as a GitHub release of this repository, where mpkg looks:
tag packages-minix-<OS_VERSION>-<arch>, one asset per package plus
pkg_summary, pkg_summary.gz and pkg_summary.gz.sig.

Checks first: the index's signature against the key mpkg trusts
(local/mpkg/keys/minix-ports.pub), and every package listed against
its SHA-256.  Then uploads the packages that are new or changed (by
the asset's digest), the index last (so clients never see an index
naming files not there yet), and deletes assets the index no longer
names.  DIR defaults to build/amd64/packages/All.  Needs gh, logged in.
--dry-run: print what it would do, change nothing."""
import argparse
import gzip
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
INDEX = ["pkg_summary", "pkg_summary.gz", "pkg_summary.gz.sig"]


def die(msg):
    sys.exit("publish: " + msg)


def run(cmd, **kw):
    return subprocess.run(cmd, check=True, **kw)


def os_version():
    conf = os.path.join(HERE, "../minix/minix/include/minix/config.h")
    m = re.search(r'#define\s+OS_RELEASE\s+"([^"]+)"', open(conf).read())
    return m.group(1)


def github_repo():
    url = subprocess.run(["git", "-C", HERE, "remote", "get-url", "origin"],
                         check=True, capture_output=True, text=True).stdout.strip()
    m = re.search(r"github\.com[:/](.+?/.+?)(\.git)?$", url)
    if not m:
        die("origin is not a GitHub repository: " + url)
    return m.group(1)


def verify_signature(d):
    keys = [l.strip() for l in open(os.path.join(HERE, "local/mpkg/keys/minix-ports.pub"))
            if l.strip() and not l.startswith("#")]
    sig = bytes.fromhex(open(os.path.join(d, "pkg_summary.gz.sig")).read().strip())
    with tempfile.TemporaryDirectory() as t:
        open(os.path.join(t, "sig"), "wb").write(sig)
        for k in keys:
            der = bytes.fromhex("302a300506032b6570032100" + k)
            open(os.path.join(t, "pub.der"), "wb").write(der)
            r = subprocess.run(["openssl", "pkeyutl", "-verify", "-pubin", "-keyform", "DER",
                                "-inkey", os.path.join(t, "pub.der"), "-rawin",
                                "-in", os.path.join(d, "pkg_summary.gz"),
                                "-sigfile", os.path.join(t, "sig")],
                               capture_output=True)
            if r.returncode == 0:
                return k
    die("pkg_summary.gz.sig does not verify with mpkg's key (run pkg/signrepo.sh)")


def read_index(d):
    text = gzip.open(os.path.join(d, "pkg_summary.gz"), "rt").read()
    plain = open(os.path.join(d, "pkg_summary")).read()
    if plain != text:
        die("pkg_summary and pkg_summary.gz differ (run pkg/mkpkgs.py)")
    files = {}
    for block in text.split("\n\n"):
        f = dict(l.split("=", 1) for l in block.splitlines() if "=" in l and
                 l.split("=", 1)[0] in ("FILE_NAME", "FILE_CKSUM"))
        if f:
            files[f["FILE_NAME"]] = f["FILE_CKSUM"].split()[1]
    for name, want in files.items():
        p = os.path.join(d, name)
        if not os.path.exists(p):
            die("%s is in the index but not in %s" % (name, d))
        if hashlib.sha256(open(p, "rb").read()).hexdigest() != want:
            die("%s: checksum differs from the index (run pkg/mkpkgs.py)" % name)
        if not re.fullmatch(r"[A-Za-z0-9._-]+", name):
            die("%s: GitHub would rename this asset" % name)
    return files


def gh_json(args):
    r = subprocess.run(["gh", "api"] + args, capture_output=True, text=True)
    if r.returncode != 0:
        return None
    return json.loads(r.stdout)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("dir", nargs="?", default=os.path.join(HERE, "build/amd64/packages/All"))
    a = ap.parse_args()
    d = a.dir
    arch = "amd64"
    ver = os_version()
    tag = "packages-minix-%s-%s" % (ver, arch)
    repo = github_repo()
    url = "https://github.com/%s/releases/download/%s" % (repo, tag)
    main_rs = open(os.path.join(HERE, "local/mpkg/src/main.rs")).read()
    base = "https://github.com/%s/releases/download/packages-minix" % repo
    if '"%s"' % base not in main_rs:
        die("mpkg's DEFAULT_REPO_BASE is not %s" % base)

    key = verify_signature(d)
    files = read_index(d)
    print("publish: %d packages, index signed by %s..., -> %s" % (len(files), key[:16], url))

    rel = gh_json(["repos/%s/releases/tags/%s" % (repo, tag)])
    assets = {}
    if rel:
        page = 1
        while True:
            got = gh_json(["repos/%s/releases/%d/assets?per_page=100&page=%d"
                           % (repo, rel["id"], page)]) or []
            for x in got:
                assets[x["name"]] = (x.get("digest") or "", x["size"])
            if len(got) < 100:
                break
            page += 1
    upload = []
    for name, sha in sorted(files.items()):
        digest, size = assets.get(name, ("", -1))
        if digest:
            same = digest == "sha256:" + sha
        else:
            same = size == os.path.getsize(os.path.join(d, name))
        if not same:
            upload.append(name)
    stale = sorted(n for n in assets if n not in files and n not in INDEX)

    mpkg = [n for n in files if n.startswith("mpkg-")]
    notes = """Binary packages for MINIX %(ver)s (%(arch)s) from minix-ports, \
for the mpkg package manager.

Install mpkg once with the base system's pkg_add:

    pkg_add %(url)s/%(mpkg)s

then, for example:

    mpkg search editor
    mpkg install lazygit
    mpkg upgrade

pkg_summary.gz is the index; pkg_summary.gz.sig is its ed25519 signature \
(the key is built into mpkg), and the index holds every package's SHA-256.
""" % {"ver": ver, "arch": arch, "url": url, "mpkg": mpkg[0] if mpkg else "mpkg-<version>.tgz"}

    print("publish: release %s: %s" % (tag, "exists" if rel else "to be created"))
    print("publish: %d package(s) to upload%s" % (len(upload), ": " + " ".join(upload) if len(upload) <= 12 else ""))
    print("publish: index to upload: %s" % " ".join(INDEX))
    print("publish: %d stale asset(s) to delete%s" % (len(stale), ": " + " ".join(stale) if stale else ""))
    if a.dry_run:
        print("publish: dry run, nothing changed")
        return

    if not rel:
        run(["gh", "release", "create", tag, "-R", repo, "--title",
             "Packages for MINIX %s (%s)" % (ver, arch), "--notes", notes, "--latest=false"])
    else:
        run(["gh", "release", "edit", tag, "-R", repo, "--notes", notes])
    for i in range(0, len(upload), 20):
        run(["gh", "release", "upload", tag, "-R", repo, "--clobber"] +
            [os.path.join(d, n) for n in upload[i:i + 20]])
    # The index last: a client sees the old index (still verifying) or
    # the new one with every file it names already there.
    run(["gh", "release", "upload", tag, "-R", repo, "--clobber"] +
        [os.path.join(d, n) for n in ["pkg_summary", "pkg_summary.gz", "pkg_summary.gz.sig"]])
    for n in stale:
        run(["gh", "release", "delete-asset", tag, n, "-R", repo, "-y"])
    print("publish: done: %s" % url)


if __name__ == "__main__":
    main()
