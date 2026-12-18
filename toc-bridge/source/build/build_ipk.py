#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Build the pure-Lua toc-bridge .ipk (architecture: all).

用法：
    python build/build_ipk.py

产物：
    dist/toc-bridge_<version>_all.ipk
"""
import io
import tarfile
import time
from pathlib import Path

BASE = Path(__file__).resolve().parent
ROOT = BASE.parent
SRC = ROOT / "src"
DIST = ROOT / "dist"

PKG_NAME = "toc-bridge"
PKG_VERSION = "1.0.0"
MAINTAINER = "FnReader <fnreader@local>"
DESCRIPTION = (
    "TOC Bridge 路由器端阅读配置下发桥（纯 Lua，零二进制）：手机 App 首次连上 WiFi 后，"
    "通过 HTTP 向本服务 /bootstrap 拉取阅读服务器地址、端口与 Token 并自动接入；"
    "提供 LuCI 配置页、健康检查与已接入终端列表，启动自动放行防火墙端口。"
)

DEFAULT_CONFIG = """config toc_bridge 'main'
\toption enabled '1'
\toption listen '0.0.0.0:8899'
\toption scheme 'http'
\toption server ''
\toption port '1122'
\toption token ''
\toption lan_only '1'
\toption firewall_auto '1'
\toption firewall_whitelist ''
"""

POSTINST = """#!/bin/sh
[ -n "$IPKG_INSTROOT" ] && exit 0
chmod 600 /etc/config/toc_bridge 2>/dev/null
chmod 644 /usr/lib/lua/luci/controller/toc_bridge.lua /usr/lib/lua/luci/model/cbi/toc_bridge.lua /usr/lib/lua/luci/view/toc_bridge/status.htm 2>/dev/null
rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache/* 2>/dev/null
/etc/init.d/toc-bridge enable >/dev/null 2>&1
/etc/init.d/toc-bridge restart >/dev/null 2>&1
exit 0
"""

PRERM = """#!/bin/sh
[ -n "$IPKG_INSTROOT" ] && exit 0
[ -x /etc/init.d/toc-bridge ] && /etc/init.d/toc-bridge stop >/dev/null 2>&1
exit 0
"""

POSTRM = """#!/bin/sh
[ -n "$IPKG_INSTROOT" ] && exit 0
[ -x /etc/init.d/toc-bridge ] && /etc/init.d/toc-bridge disable >/dev/null 2>&1
rm -rf /tmp/toc-bridge 2>/dev/null
rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache/* 2>/dev/null
exit 0
"""


def tar_bytes(entries):
    buf = io.BytesIO()
    now = int(time.time())
    with tarfile.open(fileobj=buf, mode="w:gz", format=tarfile.GNU_FORMAT) as tf:
        for arc, data, mode in entries:
            info = tarfile.TarInfo(arc)
            info.mode = mode
            info.uid = 0
            info.gid = 0
            info.uname = "root"
            info.gname = "root"
            info.mtime = now
            if data is None:
                info.type = tarfile.DIRTYPE
                info.size = 0
                tf.addfile(info)
            else:
                info.type = tarfile.REGTYPE
                info.size = len(data)
                tf.addfile(info, io.BytesIO(data))
    return buf.getvalue()


def build():
    bridge = (SRC / "bridge.lua").read_bytes()
    init = (SRC / "etc" / "init.d" / "toc-bridge").read_bytes()
    ctrl = (SRC / "luci" / "controller" / "toc_bridge.lua").read_bytes()
    model = (SRC / "luci" / "model" / "cbi" / "toc_bridge.lua").read_bytes()
    view = (SRC / "luci" / "view" / "toc_bridge" / "status.htm").read_bytes()
    cfg = DEFAULT_CONFIG.encode()
    size_kb = max(1, (len(bridge) + len(init) + len(cfg) + len(ctrl) + len(model) + len(view)) // 1024)

    data_entries = [
        (".", None, 0o755),
        ("./etc", None, 0o755),
        ("./etc/config", None, 0o755),
        ("./etc/config/toc_bridge", cfg, 0o600),
        ("./etc/init.d", None, 0o755),
        ("./etc/init.d/toc-bridge", init, 0o755),
        ("./www", None, 0o755),
        ("./www/toc-bridge", None, 0o755),
        ("./www/toc-bridge/bridge.lua", bridge, 0o755),
        ("./usr", None, 0o755),
        ("./usr/lib", None, 0o755),
        ("./usr/lib/lua", None, 0o755),
        ("./usr/lib/lua/luci", None, 0o755),
        ("./usr/lib/lua/luci/controller", None, 0o755),
        ("./usr/lib/lua/luci/controller/toc_bridge.lua", ctrl, 0o644),
        ("./usr/lib/lua/luci/model", None, 0o755),
        ("./usr/lib/lua/luci/model/cbi", None, 0o755),
        ("./usr/lib/lua/luci/model/cbi/toc_bridge.lua", model, 0o644),
        ("./usr/lib/lua/luci/view", None, 0o755),
        ("./usr/lib/lua/luci/view/toc_bridge", None, 0o755),
        ("./usr/lib/lua/luci/view/toc_bridge/status.htm", view, 0o644),
    ]
    control = tar_bytes([
        ("./control", f"""Package: {PKG_NAME}
Version: {PKG_VERSION}
Depends: lua, luci-base, luci-lib-nixio, luci-lib-jsonc, libuci-lua
Section: utils
Priority: optional
Architecture: all
Installed-Size: {size_kb}
Maintainer: {MAINTAINER}
Description: {DESCRIPTION}
""".encode(), 0o644),
        ("./postinst", POSTINST.encode(), 0o755),
        ("./prerm", PRERM.encode(), 0o755),
        ("./postrm", POSTRM.encode(), 0o755),
        ("./conffiles", b"/etc/config/toc_bridge\n", 0o644),
    ])
    data = tar_bytes(data_entries)
    pkg = tar_bytes([
        ("./debian-binary", b"2.0\n", 0o644),
        ("./control.tar.gz", control, 0o644),
        ("./data.tar.gz", data, 0o644),
    ])
    DIST.mkdir(parents=True, exist_ok=True)
    out = DIST / f"{PKG_NAME}_{PKG_VERSION}_all.ipk"
    out.write_bytes(pkg)
    print(f"生成 {out}（{out.stat().st_size} 字节，bridge.lua {len(bridge)} 字节）")


if __name__ == "__main__":
    build()
