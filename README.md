# Router软件商店

自建 Koolshare 梅林软件中心插件仓库，供 Netgear R7000（Koolshare 改版梅林 380.70）使用；同时提供 OpenWRT / QWRT 版 LuCI 商店（`luci-app-router-store`）。

- Gitee 仓库：https://gitee.com/tzylxs/router-software-store
- GitHub 仓库：https://github.com/TZYLXS/Router-Software-Store
- Gitee raw 源：https://gitee.com/tzylxs/router-software-store/raw/main
- GitHub raw 源：https://raw.githubusercontent.com/TZYLXS/Router-Software-Store/main
- 软件中心插件清单：`softcenter/app.json.js`
- 推送公告：`softcenter/push_message.json.js`

> Gitee 仓库显示名为“Router软件商店”，仓库路径为 `router-software-store`；GitHub 同名仓库为 `Router-Software-Store`。R7000 软件中心会同时探测 Gitee 与 GitHub raw 的延时，自动选择更快且可用的源同步目录、图标与安装包。

## 目录规范

```text
softcenter/
  app.json.js             # 插件目录（软件中心读取）
  push_message.json.js    # 软件中心顶部公告
  res/icon-<name>.png     # 未安装插件的图标
<name>/
  <name>.tar.gz           # 插件安装包，顶层目录必须为 <name>/install.sh
```

`app.json.js` 格式：

```json
{
  "version": "0.0",
  "home_url": "https://gitee.com/tzylxs/router-software-store/raw/main",
  "apps": [
    {
      "name": "swap",
      "title": "虚拟内存",
      "description": "老板，来一斤虚拟内存~",
      "version": "2.2",
      "home_url": "Module_swap.asp",
      "tar_url": "swap/swap.tar.gz",
      "md5": "<tar.gz 的 MD5>",
      "build_date": "2017-09-11_00:04:49"
    }
  ]
}
```

`version` 设为 `0.0` 避免旧版软件中心误触发自身更新。插件包路径相对仓库根目录，安装时由软件中心拼接 `softcenter_home_url` 后下载并校验 MD5。

## 项目目录

- `opmanager/`：QWRT管理器（opmanager）源码快照与 v1.8.0 FPK 发布包，详见 `opmanager/README.md`
- `openwrt/`：OpenWRT / QWRT 版 LuCI 商店 `luci-app-router-store` 源码、构建脚本与 ipk/apk 安装包，详见 `openwrt/README.md`
- `toc-bridge/`：TOC Bridge 阅读配置下发桥（纯 Lua，all 架构 ipk）源码快照与 v1.0.0 发布包，详见 `toc-bridge/README.md`

## 当前插件

初始列表迁移自 Koolshare 历史仓库 `koolshare/koolshare.github.io`（`acelan_softcenter_ui` 分支）的 380 系兼容插件，并校验了 MD5。

## QWRT管理器前台插件

- 商店包：`opmanager/opmanager.tar.gz`（Koolshare 梅林软件中心前台，版本 `1.3.8`）
- 安装后入口：软件中心 → QWRT管理器（`Module_opmanager.asp`）
- 源码目录：`opmanager/frontend/`
