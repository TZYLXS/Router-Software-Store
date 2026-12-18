-- Router软件商店 OpenWRT LuCI CBI 配置模型（Lua 兼容入口）
local cbi = require "luci.cbi"
local sys = require "luci.sys"
local Map, NamedSection, Value, SimpleSection = cbi.Map, cbi.NamedSection, cbi.Value, cbi.SimpleSection

m = Map("router_store", translate("Router软件商店"),
	translate("OpenWRT / QWRT 版 Router软件商店：读取与梅林软件中心相同的目录与图标资产（softcenter/app.json.js、softcenter/res/icon-*.png），支持指向 Gitee、GitHub raw 或自建静态仓库。"))

m:section(SimpleSection).template = "router_store/status"

s = m:section(NamedSection, "main", "store", translate("仓库设置"))
s.addremove = false
s.anonymous = true

o = s:option(Value, "repo_url", translate("自定义仓库地址"))
o.default = "https://raw.githubusercontent.com/TZYLXS/Router-Software-Store/main"
o.placeholder = "https://raw.githubusercontent.com/TZYLXS/Router-Software-Store/main"
o.rmempty = false
o.description = translate("仓库 raw 基址，例如 https://raw.githubusercontent.com/TZYLXS/Router-Software-Store/main 或 https://gitee.com/tzylxs/router-software-store/raw/main；也可填自建静态仓库地址。")
o.validate = function(self, value)
	value = (value or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if not value:match("^https?://[^%s'\"]+$") then
		return nil, translate("请输入以 http:// 或 https:// 开头、不含空格的仓库地址")
	end
	return value
end

return m