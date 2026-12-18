# opmanager（QWRT管理器）

`Router软件商店` 仓库中的 opmanager 项目快照与发布包。

- 上游项目：https://github.com/TZYLXS/opmanager
- 本地源码快照：`source/`（对应提交 `345730c feat: 为梅林设备增加管理后台入口`）
- 发布包目录：`releases/v1.8.0/`
- 软件中心插件目录仍由 `softcenter/app.json.js` 管理，本目录不放 Koolshare 插件清单。

## v1.8.0 发布包

- `opmanager_1.8.0_x86_64.fpk`：x86_64 / 标准版，低权限 opmanager 用户运行，监听 8891，带管理员登录鉴权，24255471 字节
- `opmanager_1.8.0-root_x86_64.fpk`：x86_64 / root 版，root 运行，24255463 字节
- `opmanager-arm64_1.8.9_arm64.fpk`：arm64 / 标准版，低权限 opmanager 用户运行，监听 8891，带管理员登录鉴权，24255481 字节
- `opmanager-arm64_1.8.9-root_arm64.fpk`：arm64 / root 版，root 运行，24255451 字节

SHA256：

| 文件 | 大小（字节） | SHA256 |
| --- | ---: | --- |
| `opmanager_1.8.0_x86_64.fpk` | 24255471 | `fc708874f2f117a5276fe1f75b0b1a6c2cf940526829d544bc5d23abc01083cb` |
| `opmanager_1.8.0-root_x86_64.fpk` | 24255463 | `2c32ac2bf86477c1a7987e27dfb59e6f24e4fcfbb1e64e42edb338c126099f38` |
| `opmanager-arm64_1.8.9_arm64.fpk` | 24255481 | `aa661091dd6078ad0cf8c7389fa747c03e0ad758b8912762e22b391b4e0ee8cd` |
| `opmanager-arm64_1.8.9-root_arm64.fpk` | 24255451 | `137a677e23c5607a7fa9c25a110b665b073378964287192fb66d986de352c3f8` |

## 说明

- 标准版：使用应用专用低权限用户 `opmanager` 运行，带管理员登录鉴权、首次访问设置密码，适用于飞牛开发者平台审核要求。
- root 版：保持 root 运行；旧版升级说明见上游仓库 README。
- 安装到 fnOS 应用中心请使用对应的 `.fpk`；R7000 梅林插件与模拟器插件请使用 `source/` 中对应源码与上游发布说明。
- 校验下载文件：

```sh
sha256sum -c SHA256SUMS
```

## 梅林软件中心前台插件

- 商店安装包：`opmanager/opmanager.tar.gz`
- 插件名：`opmanager`；版本：`1.3.8`；入口：`Module_opmanager.asp`
- 前台文件：`opmanager/frontend/`（`install.sh`、`uninstall.sh`、`webs/Module_opmanager.asp`、`scripts/opmanager_*.sh`、`res/icon-opmanager.png`）
- 仅安装前台页面与控制脚本，不覆盖 `/jffs/opmanager/` 下的 Agent 程序与配置。
