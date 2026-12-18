# TOC Bridge — App 接入契约

## 1. 背景与约束

TOC Bridge 装在 OpenWrt/QWRT 路由器上，作用是把**阅读服务器地址、端口、访问令牌**下发给同局域网的阅读 App。

一个平台硬约束：**路由器不能主动向普通 App 推送消息**。Android/iOS 都不开放路由器主动推送，普通 App 也收不到路由器主动发出的报文。因此本桥采用 **App 主动拉取（bootstrap）** 模型：

1. 手机连上你的 WiFi；
2. App 首次启动（或没有已保存服务器地址）时，取默认网关地址；
3. 向网关的 TOC Bridge 服务 `GET /bootstrap`；
4. 拿到 `base`（服务器地址）与 `token`（访问令牌），写入既有配置并完成接入。

全程无需手输服务器地址和令牌；同一可信内网内，拿到 bootstrap 响应即视为已授权取到 Token。

## 2. 网络发现

- **网关地址**：App 读取当前活动网络的默认网关（Android 经 `ConnectivityManager` → `LinkProperties.getRoutes()` 取默认路由网关；iOS 读默认网关）。
- **服务端口**：默认 `8899`，可在 App 设置里提供覆盖项（路由器侧可在 LuCI「监听地址」修改）。
- **请求基址**：`http://<网关IP>:8899`。
- 不依赖 mDNS / 域名 / DHCP 自定义选项，跨平台、无需 root。

## 3. 接口

### 3.1 `GET /bootstrap`

下发阅读服务器配置。**无需携带 Token**（同局域网可信来源）。

成功 `200 OK`：

```json
{
  "ok": true,
  "service": "toc-bridge",
  "version": "1.0.0",
  "configured": true,
  "base": "http://192.168.5.110:1122",
  "scheme": "http",
  "server": "192.168.5.110",
  "port": 1122,
  "token": "api-token-xxxx"
}
```

字段说明：

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `ok` | bool | 是否成功 |
| `service` | string | 服务名，固定 `toc-bridge` |
| `version` | string | 插件版本 |
| `configured` | bool | 是否已配置服务器地址 |
| `base` | string | 完整接入地址，可直接作为服务端 base URL 使用 |
| `scheme` | string | `http` / `https` |
| `server` | string | 服务器 IP 或域名 |
| `port` | number | 服务端端口 |
| `token` | string | 访问令牌（apiToken）；路由器侧留空时为空串 |

错误响应：

| HTTP | code | 含义 | App 处理建议 |
| --- | --- | --- | --- |
| 403 | `ip_not_allowed` | 来源 IP 不在允许范围（公网来源或白名单外） | 提示不在可信网络，回退手动填写 |
| 503 | `not_configured` | 路由器侧尚未填阅读服务器地址 | 提示联系管理员在路由器 LuCI 配置 |
| 405 | `method_not_allowed` | 非 GET | — |
| 404 | `not_found` | 路径不存在（桥未装或版本不符） | 回退手动填写 |

### 3.2 `GET /health`

健康检查，**不回显 Token**：

```json
{
  "ok": true,
  "service": "toc-bridge",
  "version": "1.0.0",
  "configured": true,
  "token_configured": true,
  "listen": "0.0.0.0:8899"
}
```

### 3.3 `GET /devices`

已记录终端列表（最近活跃倒序），**必须携带 Token**：

- 请求头：`X-Api-Token: <token>` 或 `Authorization: Bearer <token>`。
- 响应：

```json
{
  "ok": true,
  "count": 2,
  "devices": [
    { "ip": "192.168.1.23", "mac": "aa:bb:cc:dd:ee:ff", "at": 1734567890, "hits": 3 }
  ]
}
```

未带/错带 Token 返回 `401 unauthorized`；未配置 Token 返回 `503 token_not_configured`。

## 4. App 接入流程（对接现有阅读客户端）

现有客户端已有保存入口（以 yuedu-pro 为例）：`saveConnect(base, apiToken)`，分别写入服务端地址与令牌，并刷新界面。接入步骤：

1. **判断是否需要 bootstrap**：仅当本地没有已保存的服务器地址（`KEY_SERVER` 为空）时发起；已有配置不覆盖，避免漫游到别的 WiFi 被改写。
2. **取网关**：读当前活动网络默认网关；取不到则跳过 bootstrap，走手动填写。
3. **拉取**：`GET http://<网关>:8899/bootstrap`，超时建议 3 秒，最多重试 1 次。
4. **落盘**：成功且 `ok=true`、`base` 非空时，调既有 `saveConnect(base, token)`；`token` 为空串也允许只保存地址。
5. **失败回退**：任何一步失败（超时、非 200、`not_configured`、解析失败）都静默回退到原有手动配置流程，不弹窗打断。

伪代码（Kotlin 风格）：

```kotlin
suspend fun tryBootstrapFromGateway() {
    if (hasSavedServer()) return                 // 已有配置不覆盖
    val gateway = defaultGateway() ?: return
    val base = runCatching {
        val resp = httpGet("http://$gateway:8899/bootstrap", timeoutMs = 3000)
        val json = JSONObject(resp.body)
        if (json.optBoolean("ok") && json.optString("base").isNotEmpty()) {
            json.optString("base") to json.optString("token")
        } else null
    }.getOrNull() ?: return
    saveConnect(base.first, base.second)         // 复用既有保存入口
}
```

## 5. 安全说明

- `lan_only=1`（默认）时，桥只响应私网/回环来源：`10/8`、`172.16/12`、`192.168/16`、`127/8`、`169.254/16`、CGNAT `100.64/10`；公网来源被拒。
- 可在 LuCI 填 `firewall_whitelist`（IP/CIDR，逗号分隔）进一步收窄来源。
- **同 WiFi 即可取到 Token**：这是本桥的设计目标（免手动配网）。请勿在不可信公共网络开启；需要更强控制时，可在路由器侧按 MAC 绑定或 VLAN 隔离。
- `/devices` 受 Token 保护；`/bootstrap` 与 `/health` 不校验身份。

## 6. 部署与运维

### 安装（opkg，OpenWrt 23.05 / 24.10 / LEDE）

```sh
opkg install --force-architecture /tmp/toc-bridge_1.0.0_all.ipk
```

安装后插件自启；如 LuCI 菜单未刷新：

```sh
rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache/*
/etc/init.d/rpcd restart
```

### LuCI 配置路径

`服务 → TOC Bridge`（旧版 Lua LuCI：`/cgi-bin/luci/admin/services/toc_bridge`）。

可配置项：

| UCI 项 | 含义 | 默认 |
| --- | --- | --- |
| `enabled` | 启用服务 | `1` |
| `listen` | 监听地址端口 | `0.0.0.0:8899` |
| `scheme` | 服务器协议 | `http` |
| `server` | 阅读服务器 IP/域名（或完整 `http://host:port`） | 空 |
| `port` | 服务端端口 | `1122` |
| `token` | 随 bootstrap 下发的令牌 | 空 |
| `lan_only` | 仅允许局域网来源 | `1` |
| `firewall_auto` | 启动自动放行防火墙端口 | `1` |
| `firewall_whitelist` | 来源白名单 IP/CIDR | 空 |

### 文件落点

```
/etc/config/toc_bridge                  UCI 配置（0600）
/etc/init.d/toc-bridge                  procd 开机自启脚本
/www/toc-bridge/bridge.lua              纯 Lua 主程序
/usr/lib/lua/luci/controller/toc_bridge.lua
/usr/lib/lua/luci/model/cbi/toc_bridge.lua
/usr/lib/lua/luci/view/toc_bridge/status.htm
/tmp/toc-bridge/bridge.log             运行日志（tmpfs，重启清空）
/tmp/toc-bridge/devices.json            已记录终端（tmpfs）
```

### 卸载

```sh
opkg remove toc-bridge
```

## 7. 已知限制

- 只做配置下发，不做设备绑定、不做 Pair 配对（配对仍走阅读服务端既有 `/api/connect/pair`）。
- 跨网段（App 与路由器桥不在同一二层/三层可达网段）时，App 需能路由到网关地址；否则 bootstrap 不可达。
- 不支持 DHCP 自定义 option / mDNS 发现；固定走网关 IP + 端口。
- 终端 MAC 解析尽力而为（`ip neigh` / `arp`），拿不到时 `mac` 为空。
- 仅产出 opkg `.ipk`（Architecture: all）；OpenWrt 25.12+ 的 apk 包格式可按 `build_ipk.py` 同构扩展。
