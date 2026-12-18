# toc-bridge（TOC Bridge）

OpenWrt / QWRT 路由器端阅读配置下发桥。纯 Lua、零二进制、`Architecture: all` 单包通吃 arm64 / armv7 / mips。

手机 App 首次连上 WiFi 后，主动向网关的本服务拉取阅读服务器地址、端口与 Token，自动完成接入，无需手输。

- App 接入契约（接口 / 流程 / 字段 / 错误码 / 安全说明）：[`source/docs/APP-BOOTSTRAP-CONTRACT.md`](source/docs/APP-BOOTSTRAP-CONTRACT.md)
- 源码快照：[`source/`](source/)
- 发布包：[`releases/v1.0.0/`](releases/v1.0.0/)

## 工作模型

路由器不能主动向普通 App 推送消息，因此采用 **App 拉取 bootstrap**：

1. App 取默认网关；
2. `GET http://<网关>:8899/bootstrap`；
3. 拿到 `base` + `token`，写入既有阅读客户端配置。

## 接口

| 路径 | 鉴权 | 说明 |
| --- | --- | --- |
| `GET /bootstrap` | 无（限局域网来源） | 下发服务器地址 / 端口 / Token |
| `GET /health` | 无 | 健康检查，不回显 Token |
| `GET /devices` | Token（`X-Api-Token` / `Bearer`） | 已记录终端列表 |

## 目录布局

```text
toc-bridge/
  README.md                        本文件
  source/
    README.md                      工程说明
    src/
      bridge.lua                   纯 Lua HTTP 服务主程序（nixio + poll）
      etc/config/toc_bridge        UCI 默认配置
      etc/init.d/toc-bridge        procd 开机自启
      luci/controller/toc_bridge.lua   LuCI 控制器（状态 / 重启）
      luci/model/cbi/toc_bridge.lua   CBI 配置模型
      luci/view/toc_bridge/status.htm 状态页（运行状态 + 日志 + 重启）
    build/
      build_ipk.py                  打 all 架构 ipk
      verify_ipk.py                校验 ipk 结构与权限
    docs/
      APP-BOOTSTRAP-CONTRACT.md     App 接入契约
  releases/v1.0.0/
    toc-bridge_1.0.0_all.ipk        发布安装包
    SHA256SUMS                      校验和
```

## v1.0.0 发布包

| 文件 | 大小（字节） | SHA256 |
| --- | ---: | --- |
| `toc-bridge_1.0.0_all.ipk` | 14334 | `acce8d4fd0f828b31e2bbd569434278dcf8bcf636b78613253a70ecd2474f01f` |

校验下载文件：

```sh
sha256sum -c SHA256SUMS
```

## 安装（opkg，OpenWrt 23.05 / 24.10 / LEDE / QWRT）

```sh
opkg install --force-architecture /tmp/toc-bridge_1.0.0_all.ipk
```

安装后插件自启；LuCI 路径：`服务 → TOC Bridge`（旧版 Lua LuCI：`/cgi-bin/luci/admin/services/toc_bridge`）。在页面填阅读服务器地址、端口、Token 后保存应用。

## 从源码构建

```sh
python source/build/build_ipk.py
# 产物：dist/toc-bridge_1.0.0_all.ipk

python source/build/verify_ipk.py
```

## 配置项（UCI `/etc/config/toc_bridge`）

| 项 | 含义 | 默认 |
| --- | --- | --- |
| `enabled` | 启用服务 | `1` |
| `listen` | 监听地址端口 | `0.0.0.0:8899` |
| `scheme` | 服务器协议 | `http` |
| `server` | 阅读服务器 IP/域名（或完整 `http://host:port`） | 空 |
| `port` | 服务端端口 | `1122` |
| `token` | 随 bootstrap 下发的令牌 | 空 |
| `lan_only` | 仅局域网来源 | `1` |
| `firewall_auto` | 自动放行防火墙端口 | `1` |
| `firewall_whitelist` | 来源白名单 IP/CIDR | 空 |

## 依赖

`lua`、`luci-base`、`luci-lib-nixio`、`luci-lib-jsonc`、`libuci-lua`。不依赖 `ubus` / `iwinfo`。

## 设计要点

- **零二进制**：不做 Go 交叉编译，一套 `.ipk` 适配多架构；能力边界收敛在配置下发与只读查询。
- **保守来源限制**：`lan_only` 默认开启，仅私网 / 回环可访问；白名单可进一步收窄。
- **防火墙自愈**：启动时按监听端口创建 / 更新本插件管理的 ACCEPT 规则，规则带 `toc-bridge-` 前缀，卸载时清理。
- **终端记录**：bootstrap 命中后记录 IP/MAC/时间到 `/tmp/toc-bridge/devices.json`，上限 256 条，重启清空。
- **不覆盖已有配置**：App 侧已有服务器地址时不发起 bootstrap（见契约第 4 节）。

## 已知限制

- 只做配置下发，不做设备绑定与 Pair 配对；配对仍走阅读服务端既有流程。
- 跨网段不可达时 bootstrap 失败，App 回退手动填写。
- 仅产出 opkg `.ipk`；apk（25.12+）可按 `build_ipk.py` 同构扩展。
- 终端 MAC 解析尽力而为（`ip neigh` / `arp`），拿不到时 `mac` 为空。
