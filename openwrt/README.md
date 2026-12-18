# luci-app-router-store（OpenWRT / QWRT 版 Router软件商店）

与梅林软件中心共用同一套仓库资产（`softcenter/app.json.js`、`softcenter/push_message.json.js`、`softcenter/res/icon-*.png` 与各插件包），提供 OpenWRT / QWRT LuCI 商店入口。

- 菜单入口：服务 → Router软件商店（QWRT / Lua LuCI 路径 `/cgi-bin/luci/admin/services/router_store`，现代 LuCI 视图路由 `admin/services/router-store`）
- 默认仓库：`https://raw.githubusercontent.com/TZYLXS/Router-Software-Store/main`
- 可切换仓库：`https://gitee.com/tzylxs/router-software-store/raw/main` 或任意自建静态仓库 raw 基址
- 后端：rpcd 对象 `router_store`，方法 `catalog`，读取 UCI `/etc/config/router_store` 的 `main.repo_url`，缓存到 `/tmp/router_store/catalog.json`（15 秒 TTL，按仓库地址区分）
- 自定义仓库：在 LuCI「仓库设置」中填写仓库 raw 基址并保存应用即可；要求该地址下存在 `softcenter/app.json.js`（或根目录 `app.json.js`）

## 安装包

- `packages/luci-app-router-store_1.0.0_all.ipk`：opkg 安装（QWRT / OpenWRT 24.10 实测）
- `packages/luci-app-router-store_1.0.0_all.apk`：apk 安装
- `packages/SHA256SUMS`：安装包校验和

```sh
opkg install /tmp/luci-app-router-store_1.0.0_all.ipk
# 或
apk add --allow-untrusted /tmp/luci-app-router-store_1.0.0_all.apk
```

安装后清理 LuCI 缓存并重启 rpcd：

```sh
rm -rf /tmp/luci-modulecache/* /tmp/luci-indexcache
/etc/init.d/rpcd restart
```

## 构建

```sh
python openwrt/build_store_pkg.py
```

脚本会重新生成 `openwrt/packages/` 下的 ipk、apk 与 `SHA256SUMS`（`openwrt/packages/stage/` 为构建临时目录，不纳入版本库）。