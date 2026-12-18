#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""构建 Router软件商店 OpenWRT / QWRT LuCI 插件包（ipk + apk，架构 all）。"""

import hashlib
import io
import os
import tarfile
import time
from pathlib import Path

BASE = Path(__file__).resolve().parent
SRC = BASE / "luci-app-router-store"
OUT = BASE / "packages"
PKG_NAME = "luci-app-router-store"
PKG_VERSION = "1.0.0"
PKG_RELEASE = "1"
MAINTAINER = "Router Software Store <router-store@local>"
DESCRIPTION = ("Router软件商店 OpenWRT/QWRT 版：读取与梅林软件中心相同的商店资产"
               "（softcenter/app.json.js 与 softcenter/res/icon-*.png），支持指向自定义仓库；"
               "LuCI 服务 → Router软件商店。")


def log(msg):
    print("[build-store] " + msg, flush=True)


def sha256_file(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def copytree(src, dst):
    for base, dirs, files in os.walk(src):
        rel = os.path.relpath(base, src)
        target = dst if rel == "." else dst / rel
        target.mkdir(parents=True, exist_ok=True)
        for f in files:
            s = Path(base) / f
            t = target / f
            t.write_bytes(s.read_bytes())


def stage_tree():
    stage = OUT / "stage"
    if stage.exists():
        import shutil
        shutil.rmtree(stage)
    stage.mkdir(parents=True)
    copytree(SRC / "root", stage)
    static_src = SRC / "htdocs" / "luci-static"
    if static_src.exists():
        copytree(static_src, stage / "www" / "luci-static")
    for p in [
        stage / "usr" / "libexec" / "rpcd" / "router_store",
        stage / "etc" / "uci-defaults" / "95-luci-app-router-store",
    ]:
        if p.exists():
            p.chmod(0o755)
    return stage


def all_paths(stage):
    out = []
    for base, dirs, files in os.walk(stage):
        dirs.sort()
        relbase = Path(os.path.relpath(base, stage))
        if str(relbase) != ".":
            out.append((relbase, Path(base), True))
        for f in sorted(files):
            out.append((relbase / f, Path(base) / f, False))
    return out


def file_mode(rel):
    s = str(rel).replace("\\", "/")
    if s.startswith("usr/libexec/rpcd/") or s.startswith("etc/uci-defaults/"):
        return 0o755
    return 0o644


def tar_bytes(entries, gz=True, mtime=None):
    buf = io.BytesIO()
    mode = "w:gz" if gz else "w"
    with tarfile.open(fileobj=buf, mode=mode, format=tarfile.GNU_FORMAT) as tf:
        for entry in entries:
            if len(entry) == 4:
                arc, src, fmode, isdir = entry
            else:
                arc, src, fmode = entry
                isdir = False
            info = tarfile.TarInfo(arc)
            info.mode = fmode
            info.uid = 0
            info.gid = 0
            info.uname = "root"
            info.gname = "root"
            info.mtime = int(mtime or time.time())
            info.type = tarfile.DIRTYPE if isdir else tarfile.REGTYPE
            if isdir:
                info.size = 0
                tf.addfile(info)
                continue
            data = src if isinstance(src, bytes) else Path(src).read_bytes()
            info.size = len(data)
            tf.addfile(info, io.BytesIO(data))
    return buf.getvalue()


def data_tar(stage):
    entries = [(".", b"", 0o755, True)]
    total = 0
    for rel, p, isdir in all_paths(stage):
        arc = "./" + str(rel).replace("\\", "/")
        if isdir:
            entries.append((arc, b"", 0o755, True))
        else:
            total += p.stat().st_size
            entries.append((arc, p, file_mode(rel), False))
    return tar_bytes(entries, gz=True), total


def control_text(size_kb):
    return """Package: {pkg}
Version: {ver}-{rel}
Depends: luci-base
Section: luci
Priority: optional
Architecture: all
Installed-Size: {size}
Maintainer: {maint}
Description: {desc}
""".format(pkg=PKG_NAME, ver=PKG_VERSION, rel=PKG_RELEASE, size=max(1, size_kb),
           maint=MAINTAINER, desc=DESCRIPTION)


POSTINST = """#!/bin/sh
[ -n "$IPKG_INSTROOT" ] && exit 0
chmod 755 /usr/libexec/rpcd/router_store 2>/dev/null
chmod 644 /etc/config/router_store 2>/dev/null
rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache/* /tmp/router_store 2>/dev/null
[ -x /etc/init.d/rpcd ] && /etc/init.d/rpcd restart >/dev/null 2>&1
exit 0
"""

PRERM = """#!/bin/sh
[ -n "$IPKG_INSTROOT" ] && exit 0
rm -rf /tmp/router_store 2>/dev/null
exit 0
"""


def dir_size(stage):
    return sum(p.stat().st_size for rel, p, isdir in all_paths(stage) if not isdir)


def write_ar_ipk(stage, data, out):
    size_kb = max(1, dir_size(stage) // 1024)
    ctrl = tar_bytes([
        ("./control", control_text(size_kb).encode(), 0o644),
        ("./postinst", POSTINST.encode(), 0o755),
        ("./prerm", PRERM.encode(), 0o755),
        ("./conffiles", b"/etc/config/router_store\n", 0o644),
    ], gz=True)
    pkg = tar_bytes([
        ("./debian-binary", b"2.0\n", 0o644),
        ("./control.tar.gz", ctrl, 0o644),
        ("./data.tar.gz", data, 0o644),
    ], gz=True)
    out.write_bytes(pkg)
    log("生成 %s（%d bytes）" % (out.name, out.stat().st_size))


def build_apk(stage, data, out):
    datahash = hashlib.sha256(data).hexdigest()
    pkginfo = """# Generated by Router-Software-Store openwrt/build_store_pkg.py
pkgname = {pkg}
pkgver = {ver}-r{rel}
pkgdesc = {desc}
url = https://github.com/TZYLXS/Router-Software-Store
arch = noarch
license = MIT
origin = {pkg}
maintainer = {maint}
builddate = {ts}
size = {size}
datahash = {hash}
depend = luci-base
""".format(pkg=PKG_NAME, ver=PKG_VERSION, rel=PKG_RELEASE, desc=DESCRIPTION,
           maint=MAINTAINER, ts=int(time.time()), size=dir_size(stage), hash=datahash)
    ctrl = tar_bytes([
        (".PKGINFO", pkginfo.encode(), 0o644),
        (".post-install", POSTINST.encode(), 0o755),
        (".pre-deinstall", PRERM.encode(), 0o755),
    ], gz=True)
    out.write_bytes(ctrl + data)
    log("生成 %s（%d bytes）" % (out.name, out.stat().st_size))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    stage = stage_tree()
    data, _ = data_tar(stage)
    ipk = OUT / ("%s_%s_all.ipk" % (PKG_NAME, PKG_VERSION))
    apk = OUT / ("%s_%s_all.apk" % (PKG_NAME, PKG_VERSION))
    write_ar_ipk(stage, data, ipk)
    build_apk(stage, data, apk)
    sums = OUT / "SHA256SUMS"
    lines = ["%s  %s" % (sha256_file(p), p.name) for p in (ipk, apk)]
    sums.write_text("\n".join(lines) + "\n", encoding="utf-8")
    log("校验和写入 %s" % sums.name)
    for line in lines:
        print("  " + line)


if __name__ == "__main__":
    main()