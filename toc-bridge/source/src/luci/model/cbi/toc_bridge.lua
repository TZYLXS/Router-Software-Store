-- TOC Bridge（toc-bridge）LuCI CBI 配置模型
local sys = require "luci.sys"

m = Map("toc_bridge", translate("TOC Bridge"),
	translate("路由器端阅读配置下发桥（纯 Lua）：手机 App 首次连上 WiFi 后向本服务拉取阅读服务器地址、端口与 Token，自动完成接入。"))

m:section(SimpleSection).template = "toc_bridge/status"

s = m:section(NamedSection, "main", "toc_bridge", translate("下发配置"))
s.addremove = false
s.anonymous = true

o = s:option(Flag, "enabled", translate("启用插件服务"))
o.default = "1"
o.rmempty = false
o.description = translate("关闭后开机不启动 bridge.lua 服务，手机 App 将无法从路由器获取阅读服务器配置。")

o = s:option(Value, "listen", translate("监听地址"))
o.default = "0.0.0.0:8899"
o.placeholder = "0.0.0.0:8899"
o.rmempty = false
o.description = translate("默认 0.0.0.0:8899。手机 App 通过默认网关访问该端口；修改后保存并应用会自动重启插件服务。")
o.validate = function(self, value)
	value = (value or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if not value:match("^[%w%._%-]*:%d+$") then
		return nil, translate("格式示例：0.0.0.0:8899")
	end
	return value
end

o = s:option(ListValue, "scheme", translate("服务器协议"))
o.default = "http"
o.rmempty = false
o:value("http", "http")
o:value("https", "https")
o.description = translate("阅读服务端使用的协议；server 已带 http:// 或 https:// 时以此处拼接为准会被忽略。")

o = s:option(Value, "server", translate("阅读服务器地址"))
o.default = ""
o.placeholder = translate("例如 192.168.5.110 或 reader.example.com")
o.rmempty = false
o.description = translate("阅读服务端的 IP 或域名；也可直接填 http://host:port 完整地址。留空时 /bootstrap 返回 not_configured。")

o = s:option(Value, "port", translate("服务器端口"))
o.default = "1122"
o.rmempty = false
o.description = translate("阅读服务端端口，FnReader 默认 1122。")
o.validate = function(self, value)
	value = (value or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local n = tonumber(value)
	if not n or n < 1 or n > 65535 then
		return nil, translate("端口需为 1-65535 的整数")
	end
	return value
end

o = s:option(Value, "token", translate("阅读服务端访问令牌"))
o.password = true
o.rmempty = false
o.placeholder = translate("留空则不下发 Token")
o.description = translate("随 /bootstrap 一并下发给同局域网 App 的 apiToken。留空时 App 仅拿到服务器地址；请确保该令牌仅在可信内网下发。")

o = s:option(Flag, "lan_only", translate("仅允许局域网来源"))
o.default = "1"
o.rmempty = false
o.description = translate("开启后只响应私网/回环地址（10/8、172.16/12、192.168/16、127/8 等），拒绝公网来源访问 /bootstrap。")

o = s:option(Flag, "firewall_auto", translate("启动时自动放行防火墙"))
o.default = "1"
o.rmempty = false
o.description = translate("开启后插件启动时自动在 OpenWrt 防火墙创建本服务 TCP 端口放行规则，并随配置更新。")

o = s:option(Value, "firewall_whitelist", translate("防火墙来源白名单"))
o.default = ""
o.placeholder = translate("留空表示放行 0.0.0.0/0")
o.rmempty = false
o.description = translate("可选，填 IP 或 CIDR，多个用逗号分隔（如 192.168.1.0/24,192.168.1.10）。填写后只放行白名单来源；留空则配合 lan_only 限制私网。")
o.validate = function(self, value)
	value = (value or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if value == "" then
		return ""
	end
	for item in value:gmatch("[^,%s]+") do
		if item == "*" or item == "0.0.0.0/0" then
			return value
		end
		local ip, prefix = item:match("^(%d+%.%d+%.%d+%.%d+)/(%d+)$")
		if ip then
			if tonumber(prefix) > 32 then
				return nil, translate("白名单 CIDR 掩码无效：") .. item
			end
			for oct in ip:gmatch("%d+") do
				if tonumber(oct) > 255 then
					return nil, translate("白名单 IP 无效：") .. item
				end
			end
		elseif not item:match("^%d+%.%d+%.%d+%.%d+$") then
			return nil, translate("白名单格式示例：192.168.1.0/24,192.168.1.10")
		else
			for oct in item:gmatch("%d+") do
				if tonumber(oct) > 255 then
					return nil, translate("白名单 IP 无效：") .. item
				end
			end
		end
	end
	return value
end

function m.on_after_commit(self)
	sys.call("chmod 600 /etc/config/toc_bridge >/dev/null 2>&1; /etc/init.d/toc-bridge restart >/dev/null 2>&1")
end

return m
