-- Router软件商店 OpenWRT LuCI 控制器（Lua 兼容入口）
module("luci.controller.router_store", package.seeall)

function index()
	if not nixio.fs.access("/etc/config/router_store") then
		return
	end
	entry({"admin", "services", "router_store"}, cbi("router_store"), _("Router软件商店"), 62).dependent = true
end