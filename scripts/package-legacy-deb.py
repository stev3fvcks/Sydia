#!/usr/bin/env python3
"""Package a built SydiaLegacy.app into a reproducible .deb for host installers.

The fvcki0S host jailbreak (checkm8 -> PongoOS -> ramdisk -> bootstrap) installs
SydiaLegacy on iOS 12 iPhone 5s-class devices from the host side, like
checkra1n installs Cydia. This script builds the payload the host installs.

Usage:
    scripts/package-legacy-deb.py [--rootful|--rootless] <SydiaLegacy.app> <out.deb> [version]

Layouts:
    --rootful  (default, iOS 12 rootful bootstrap, e.g. iPhone 5s):
        /Applications/SydiaLegacy.app      Architecture: iphoneos-arm
        postinst: /usr/bin/uicache -a
    --rootless (Procursus /var/jb, iOS 15+):
        /var/jb/Applications/SydiaLegacy.app  Architecture: iphoneos-arm64
        postinst: /var/jb/usr/bin/uicache -a

Reproducible: fixed mtime and uid/gid 0. Control fields are read from the
bundle Info.plist (bundle id, display name, MinimumOSVersion, version).
"""
import io
import lzma
import os
import plistlib
import sys
import tarfile

FIXED_MTIME = 1735500000


def info(name, mode, size=0, type_=tarfile.REGTYPE, linkname=""):
    ti = tarfile.TarInfo(name)
    ti.mode = mode
    ti.uid = 0
    ti.gid = 0
    ti.uname = "root"
    ti.gname = "wheel"
    ti.mtime = FIXED_MTIME
    ti.size = size
    ti.type = type_
    ti.linkname = linkname
    return ti


def add_dir(tf, name):
    tf.addfile(info(name, 0o755, type_=tarfile.DIRTYPE))


def add_file(tf, name, data, mode):
    tf.addfile(info(name, mode, size=len(data)), io.BytesIO(data))


def add_tree(tf, src, arc):
    for root, dirs, files in os.walk(src):
        dirs.sort()
        files.sort()
        rel = os.path.relpath(root, src)
        sub = arc if rel == "." else arc + "/" + rel.replace(os.sep, "/")
        add_dir(tf, sub)
        for fname in files:
            full = os.path.join(root, fname)
            if os.path.islink(full):
                tf.addfile(info(sub + "/" + fname, 0o777, type_=tarfile.SYMTYPE,
                                linkname=os.readlink(full)))
                continue
            st = os.stat(full)
            with open(full, "rb") as fh:
                data = fh.read()
            add_file(tf, sub + "/" + fname, data, 0o755 if (st.st_mode & 0o111) else 0o644)


def tar_xz(entries):
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w") as tf:
        for name, mode, data in entries:
            add_file(tf, name, data, mode)
    return lzma.compress(buf.getvalue(), format=lzma.FORMAT_XZ)


def ar_archive(members):
    out = bytearray(b"!<arch>\n")
    for name, data in members:
        hdr = (
            name.ljust(16)[:16]
            + str(FIXED_MTIME).ljust(12)[:12]
            + "0".ljust(6)
            + "0".ljust(6)
            + "100644".ljust(8)[:8]
            + str(len(data)).ljust(10)[:10]
            + "`\n"
        )
        assert len(hdr) == 60, len(hdr)
        out += hdr.encode("ascii")
        out += data
        if len(data) & 1:
            out += b"\n"
    return bytes(out)


def main():
    args = sys.argv[1:]
    rootless = False
    if args and args[0] in ("--rootful", "--rootless"):
        rootless = args.pop(0) == "--rootless"
    if len(args) not in (2, 3):
        sys.exit(__doc__)
    app, out = args[0], args[1]
    if not os.path.isdir(app):
        sys.exit("not a .app dir: %s" % app)

    with open(os.path.join(app, "Info.plist"), "rb") as fh:
        plist = plistlib.load(fh)
    bundle_id = plist.get("CFBundleIdentifier", "dev.sydia.app.legacy")
    display_name = plist.get("CFBundleDisplayName", "Sydia Legacy")
    min_os = plist.get("MinimumOSVersion", "12.0")
    version = args[2] if len(args) == 3 else plist.get("CFBundleShortVersionString", "0.1.0")
    app_name = os.path.basename(app.rstrip("/"))
    if not app_name.endswith(".app"):
        sys.exit("expected a .app bundle: %s" % app)

    if rootless:
        arch = "iphoneos-arm64"
        app_dir = "./var/jb/Applications"
        uicache = "/var/jb/usr/bin/uicache"
        layout = "rootless /var/jb build"
    else:
        arch = "iphoneos-arm"
        app_dir = "./Applications"
        uicache = "/usr/bin/uicache"
        layout = "rootful build for iOS 12+ (e.g. iPhone 5s checkm8 bootstrap)"

    control = (
        "Package: %s\n"
        "Name: %s\n"
        "Version: %s\n"
        "Architecture: %s\n"
        "Author: stev3fvcks\n"
        "Maintainer: stev3fvcks\n"
        "Section: System\n"
        "Depends: firmware (>= %s)\n"
        "Description: Sydia Legacy - UIKit package manager and store for iOS 12+\n"
        " (%s)\n"
    ) % (bundle_id, display_name, version, arch, min_os, layout)
    postinst = (
        "#!/bin/sh\n"
        "if [ \"$1\" = \"configure\" ]; then\n"
        "  if [ -x %s ]; then %s -a >/dev/null 2>&1 || true; fi\n"
        "fi\n"
        "exit 0\n"
    ) % (uicache, uicache)
    control_tar = tar_xz([
        ("./control", 0o644, control.encode()),
        ("./postinst", 0o755, postinst.encode()),
    ])

    dbuf = io.BytesIO()
    with tarfile.open(fileobj=dbuf, mode="w") as tf:
        add_dir(tf, "./")
        if rootless:
            for d in ("./var", "./var/jb", "./var/jb/Applications"):
                add_dir(tf, d)
        else:
            add_dir(tf, "./Applications")
        add_tree(tf, app, app_dir + "/" + app_name)
    data_tar = lzma.compress(dbuf.getvalue(), format=lzma.FORMAT_XZ)

    deb = ar_archive([
        ("debian-binary", b"2.0\n"),
        ("control.tar.xz", control_tar),
        ("data.tar.xz", data_tar),
    ])
    with open(out, "wb") as fh:
        fh.write(deb)
    print("wrote", out, len(deb), "bytes", "(%s)" % layout)
    print(control)


if __name__ == "__main__":
    main()
