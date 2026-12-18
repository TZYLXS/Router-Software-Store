# TOC Bridge（openwrt-toc-bridge）

OpenWrt/QWRT 路由器端阅读配置下发桥。纯 Lua、零二进制、`Architecture: all` 单包通吃 arm64 / armv7 / mips。

手机 App 首次连上 WiFi 后，主动向网关的本服务拉取阅读服务器地址、端口与 Token，自动完成接入，无需手输。

> 接入契约（App 侧怎么对接）见 [`docs/APP-BOOTSTRAP-CONTRACT.md`](docs/APP-BOOTSTRAP-CONTRACT.md)。

## 工作模型

路由器不能主动向普通 App 推送消息，因此采用 **App 拉取 bootstrap**：

1. App 取默认网关；
2. `GET http://<网关>:8899/bootstrap`；
3. 拿到 `base` + `token`，写入既有阅读客户端配置。

## 接口

| 路径 | 鉴权 | 说明 |
| --- | --- | --- |
| `GET /bootstrap` | 无（限局域网来源） | 下发服务器地址/端口/Token |
| `GET /health` | 无 | 健康检查，不回显 Token |
| `GET /devices` | Token（`X-Api-Token` / `Bearer`） | 已记录终端列表 |

## 工程结构

```
src/
  bridge.lua                         纯 Lua HTTP 服务主程序（nixio + poll）
  etc/config/toc_bridge              UCI 默认配置
  etc/init.d/toc-bridge              procd 开机自启
  luci/controller/toc_bridge.lua     LuCI 控制器（状态/重启）
  luci/model/cbi/toc_bridge.lua      CBI 配置模型
  luci/view/toc_bridge/status.htm     状态页（运行状态 + 日志 + 重启）
docs/
  APP-BOOTSTRAP-CONTRACT.md          App 接入契约
build/
  build_ipk.py                       打 all 架构 ipk
  verify_ipk.py                      校验 ipk 结构与权限
dist/
  toc-bridge_<ver>_all.ipk           构建产物
```

## 构建

```bash
python build/build_ipk.py
# 产物：dist/toc-bridge_1.0.0_all.ipk
```

校验：

```bash
python build/verify_ipk.py
```

## 安装

```sh
opkg install --force-architecture /tmp/toc-bridge_1.0.0_all.ipk
```

LuCI：`服务 → TOC Bridge`，填阅读服务器地址、端口、Token 后保存应用。

## 配置项（UCI `/etc/config/toc_bridge`）

| 项 | 含义 | 默认 |
| --- | --- | --- |
| `enabled` | 启用服务 | `1` |
| `listen` | 监听地址端口 | `0.0.0.0:8899` |
| `scheme` | 服务器协议 | `http` |
| `server` | 阅读服务器 IP/域名 | 空 |
| `port` | 服务端端口 | `1122` |
| `token` | 下发令牌 | 空 |
| `lan_only` | 仅局域网来源 | `1` |
| `firewall_auto` | 自动放行防火墙 | `1` |
| `firewall_whitelist` | 来源白名单 | 空 |

## 设计要点

- **零二进制**：不做 Go 交叉编译，一套 `.ipk` 适配多架构；能力边界收敛在配置下发与只读查询。
- **保守来源限制**：`lan_only` 默认开启，仅私网/回环可访问；白名单可进一步收窄。
- **防火墙自愈**：启动时按 `listen` 端口创建/更新本插件管理的 ACCEPT 规则，规则带 `toc-bridge-` 前缀，卸载时清理。
- **终端记录**：bootstrap 命中后记录 IP/MAC/时间到 `/tmp/toc-bridge/devices.json`，上限 256 条，重启清空。
- **不覆盖已有配置**：App 侧已有服务器地址时不发起 bootstrap（见契约第 4 节）。

## 依赖

`lua`、`luci-base`、`luci-lib-nixio`、`luci-lib-jsonc`、`libuci-lua`。不依赖 `ubus` / `iwinfo`。

## 已知限制

- 不做设备绑定与 Pair 配对；配对仍走阅读服务端既有流程。
- 仅产出 opkg `.ipk`；apk（25.12+）可按 `build_ipk.py` 同构扩展。
- 跨网段不可达时 bootstrap 失败，App 回退手动填写。
