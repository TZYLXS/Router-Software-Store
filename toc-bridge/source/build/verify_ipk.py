#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""校验生成的 ipk：control 字段、data 清单与权限。"""
import io
import tarfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PKG = ROOT / "dist" / "toc-bridge_1.0.0_all.ipk"


def members(t):
    return {m.name: m for m in t.getmembers()}


def main():
    blob = PKG.read_bytes()
    t = tarfile.open(fileobj=io.BytesIO(blob))
    top = members(t)
    assert "./debian-binary" in top, "缺 debian-binary"
    ctrl_blob = t.extractfile(top["./control.tar.gz"]).read()
    data_blob = t.extractfile(top["./data.tar.gz"]).read()

    ctrl = tarfile.open(fileobj=io.BytesIO(ctrl_blob))
    cm = members(ctrl)
    print("=== control 成员 ===")
    for name, m in cm.items():
        print(f"{oct(m.mode)}  {name}")
    control_text = ctrl.extractfile(cm["./control"]).read().decode()
    print("\n--- control ---\n" + control_text)

    data = tarfile.open(fileobj=io.BytesIO(data_blob))
    print("=== data 成员 ===")
    for name, m in members(data).items():
        print(f"{oct(m.mode)}  {m.size:6d}  {name}")

    # 断言关键文件与权限
    expected = {
        "./etc/config/toc_bridge": 0o600,
        "./etc/init.d/toc-bridge": 0o755,
        "./www/toc-bridge/bridge.lua": 0o755,
        "./usr/lib/lua/luci/controller/toc_bridge.lua": 0o644,
        "./usr/lib/lua/luci/model/cbi/toc_bridge.lua": 0o644,
        "./usr/lib/lua/luci/view/toc_bridge/status.htm": 0o644,
    }
    dm = members(data)
    ok = True
    for path, mode in expected.items():
        if path not in dm:
            print(f"[缺失] {path}")
            ok = False
        elif dm[path].mode != mode:
            print(f"[权限错] {path} = {oct(dm[path].mode)} 期望 {oct(mode)}")
            ok = False
    print("\n校验结果:", "通过" if ok else "失败")


if __name__ == "__main__":
    main()
