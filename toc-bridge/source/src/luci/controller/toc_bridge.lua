-- TOC Bridge（toc-bridge）LuCI 控制器
module("luci.controller.toc_bridge", package.seeall)

local sys = require "luci.sys"
local fs = require "nixio.fs"

local SERVICE_PATTERN = "[b]ridge.lua serve"

local function service_pids()
	local out = sys.exec("pgrep -f '" .. SERVICE_PATTERN .. "' 2>/dev/null") or ""
	local pids = {}
	for line in out:gmatch("[^\r\n]+") do
		local pid = line:match("^%s*(%d+)%s*$")
		if pid then
			pids[#pids + 1] = pid
		end
	end
	return pids
end

local function config_bool(value, default)
	if value == nil then
		return default
	end
	return not (value == "0" or value == "false" or value == "off" or value == "no")
end

local function tail_logs(n)
	local raw = fs.readfile("/tmp/toc-bridge/bridge.log") or ""
	local lines = {}
	for line in raw:gmatch("[^\r\n]+") do
		lines[#lines + 1] = line
	end
	local tail = {}
	for i = math.max(1, #lines - (n or 30) + 1), #lines do
		tail[#tail + 1] = lines[i]
	end
	return tail
end

function index()
	if not nixio.fs.access("/etc/config/toc_bridge") then
		return
	end
	entry({"admin", "services", "toc_bridge"}, cbi("toc_bridge"), _("TOC Bridge"), 62).dependent = true
	entry({"admin", "services", "toc_bridge", "status"}, call("act_status")).leaf = true
	entry({"admin", "services", "toc_bridge", "restart"}, call("act_restart")).leaf = true
end

function act_status()
	local uci = require("luci.model.uci").cursor()
	local enabled = config_bool(uci:get("toc_bridge", "main", "enabled"), true)
	local listen = uci:get("toc_bridge", "main", "listen") or "0.0.0.0:8899"
	local scheme = uci:get("toc_bridge", "main", "scheme") or "http"
	local server = uci:get("toc_bridge", "main", "server") or ""
	local port = uci:get("toc_bridge", "main", "port") or "1122"
	local token = uci:get("toc_bridge", "main", "token") or ""
	local lan_only = config_bool(uci:get("toc_bridge", "main", "lan_only"), true)
	local firewall_auto = config_bool(uci:get("toc_bridge", "main", "firewall_auto"), true)
	local firewall_whitelist = uci:get("toc_bridge", "main", "firewall_whitelist") or ""

	local bridge_raw = fs.readfile("/www/toc-bridge/bridge.lua") or ""
	local version = bridge_raw:match('VERSION%s*=%s*"([^"]+)"') or "-"
	local pids = service_pids()

	luci.http.prepare_content("application/json")
	luci.http.write_json({
		ok = true,
		enabled = enabled,
		running = #pids > 0,
		pid = pids[1] or "",
		version = version,
		listen = listen,
		scheme = scheme,
		server = server,
		port = port,
		configured = server ~= "",
		token_set = token ~= "",
		lan_only = lan_only,
		firewall_auto = firewall_auto,
		firewall_whitelist = firewall_whitelist,
		logs = tail_logs(40)
	})
end

function act_restart()
	sys.call("/etc/init.d/toc-bridge restart >/dev/null 2>&1")
	local pids = service_pids()
	luci.http.prepare_content("application/json")
	luci.http.write_json({
		ok = true,
		running = #pids > 0,
		pid = pids[1] or ""
	})
end
