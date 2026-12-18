#!/usr/bin/lua
-- toc-bridge: OpenWrt 路由器端阅读配置下发桥（纯 Lua，零二进制）。
--
-- 工作方式：手机 App 首次连上 WiFi 后，主动向默认网关的本服务拉取 bootstrap 配置，
-- 由本服务返回阅读服务器地址（base / server / port / scheme）与 apiToken。
-- 不做常驻采集、不做写操作，只读 UCI 配置并对外提供只读 HTTP 接口。
--
-- 接口：
--   GET /bootstrap   下发阅读服务器地址 + 端口 + Token（同局域网，lan_only 限制私网来源）
--   GET /health      健康检查（不回显 Token）
--   GET /devices     已记录终端列表（需携带 X-Api-Token / Bearer Token）

local VERSION = "1.0.0"
local SERVICE = "toc-bridge"
local CFG_PATH = "/etc/config/toc_bridge"
local STATE_DIR = "/tmp/toc-bridge"
local DEFAULT_PORT = 8899
local MAX_DEVICES = 256

local jsonc = require("luci.jsonc")
local nixio = require("nixio")

-- Per-request context（独立常驻服务与 CGI 回退共用）
local CTX = nil

-- ---------------------------------------------------------------------------
-- JSON 编解码（空对象 {} 与空数组 [] 区分）
-- ---------------------------------------------------------------------------
local ARRAY_MT = { __jsontype = "array" }

local function arr(t) return setmetatable(t or {}, ARRAY_MT) end

local function is_array(t)
    if getmetatable(t) == ARRAY_MT then return true end
    local n = 0
    for k in pairs(t) do
        if type(k) ~= "number" then return false end
        n = n + 1
    end
    if n == 0 then return false end
    for i = 1, #t do
        if t[i] == nil then return false end
    end
    return n == #t
end

local function json_escape(s)
    s = tostring(s):gsub("[%z\1-\31\\\"]", function(c)
        if c == '"' then return '\\"'
        elseif c == '\\' then return '\\\\'
        elseif c == '\n' then return '\\n'
        elseif c == '\r' then return '\\r'
        elseif c == '\t' then return '\\t'
        else return string.format("\\u%04x", string.byte(c)) end
    end)
    return '"' .. s .. '"'
end

local function json_encode(v)
    local tv = type(v)
    if tv == "nil" then return "null"
    elseif tv == "boolean" then return v and "true" or "false"
    elseif tv == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return "null" end
        if math.floor(v) == v then return string.format("%.0f", v) end
        return tostring(v)
    elseif tv == "string" then return json_escape(v)
    elseif tv == "table" then
        if is_array(v) then
            local out = {}
            for i = 1, #v do out[i] = json_encode(v[i]) end
            return "[" .. table.concat(out, ",") .. "]"
        else
            local keys = {}
            for k in pairs(v) do keys[#keys + 1] = tostring(k) end
            table.sort(keys)
            local out = {}
            for _, k in ipairs(keys) do
                local val = v[k]
                if val ~= nil then
                    out[#out + 1] = json_escape(k) .. ":" .. json_encode(val)
                end
            end
            return "{" .. table.concat(out, ",") .. "}"
        end
    end
    return "null"
end

-- ---------------------------------------------------------------------------
-- 基础工具
-- ---------------------------------------------------------------------------
local function trim(s)
    if s == nil then return "" end
    return (tostring(s):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%z", ""))
end

local function read_file(path)
    local f = io.open(path, "r")
    if not f then return "" end
    local d = f:read("*a") or ""
    f:close()
    return d
end

local function write_file(path, data)
    local f = io.open(path, "w")
    if not f then return false end
    f:write(data)
    f:close()
    return true
end

local function file_exists(path)
    local f = io.open(path, "r")
    if f then f:close(); return true end
    return false
end

local function sh_quote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function sh(cmd)
    local p = io.popen(cmd .. " 2>/dev/null")
    if not p then return "" end
    local out = p:read("*a") or ""
    p:close()
    return out
end

local function run_cmd(cmd)
    local rc = os.execute(cmd)
    return rc == 0 or rc == true
end

local function bool_from(v)
    if type(v) == "boolean" then return v end
    if type(v) == "number" then return v ~= 0 end
    local s = tostring(v or ""):lower()
    return s == "1" or s == "true" or s == "on" or s == "yes" or s == "enabled"
end

local function log_line(msg)
    os.execute("mkdir -p " .. STATE_DIR)
    local f = io.open(STATE_DIR .. "/bridge.log", "a")
    if f then
        f:write(os.date("%Y-%m-%dT%H:%M:%S ") .. msg .. "\n")
        f:close()
    end
end

-- ---------------------------------------------------------------------------
-- UCI 配置解析
-- ---------------------------------------------------------------------------
local function parse_uci_file(path)
    local order, secs = {}, {}
    local cur = nil
    local anon_counts = {}
    local data = read_file(path)
    for line in (data .. "\n"):gmatch("([^\n]*)\n") do
        line = line:gsub("\r$", "")
        local t = trim(line)
        if t ~= "" and t:sub(1, 1) ~= "#" then
            local ctype, rest = t:match("^config%s+(%S+)%s*(.*)$")
            if ctype then
                local name = rest:match("^'([^']*)'") or rest:match('^"([^"]*)"') or rest:match("^(%S+)")
                if not name or name == "" then
                    local c = anon_counts[ctype] or 0
                    name = "@" .. ctype .. "[" .. c .. "]"
                    anon_counts[ctype] = c + 1
                end
                cur = { name = name, type = ctype, opts = {}, lists = {} }
                secs[name] = cur
                order[#order + 1] = cur
            else
                local k, v = t:match("^option%s+(%S+)%s+(.+)$")
                if k and cur then
                    v = v:gsub("^'(.*)'$", "%1"):gsub('^"(.*)"$', "%1")
                    cur.opts[k] = v
                else
                    local lk, lv = t:match("^list%s+(%S+)%s+(.+)$")
                    if lk and cur then
                        lv = lv:gsub("^'(.*)'$", "%1"):gsub('^"(.*)"$', "%1")
                        cur.lists[lk] = cur.lists[lk] or {}
                        table.insert(cur.lists[lk], lv)
                    end
                end
            end
        end
    end
    return order, secs
end

local function valid_ipv4(s)
    local a, b, c, d = tostring(s or ""):match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
    if not a then return false end
    for _, v in ipairs({ a, b, c, d }) do
        local n = tonumber(v)
        if not n or n < 0 or n > 255 then return false end
    end
    return true
end

local function parse_firewall_whitelist(raw)
    local out = arr({})
    local seen = {}
    for token in tostring(raw or ""):gsub(";", ","):gmatch("[^,%s]+") do
        if token == "*" or token == "0.0.0.0/0" then return arr({}) end
        local norm = nil
        local ip, prefix = token:match("^(%d+%.%d+%.%d+%.%d+)/(%d+)$")
        if ip then
            local p = tonumber(prefix)
            if p and p >= 0 and p <= 32 then
                if p == 0 then return arr({}) end
                norm = ip .. "/" .. tostring(p)
            end
        elseif valid_ipv4(token) then
            norm = token .. "/32"
        end
        if norm and not seen[norm] then
            seen[norm] = true
            out[#out + 1] = norm
        end
    end
    return out
end

local function load_cfg()
    local order, secs = parse_uci_file(CFG_PATH)
    local main = secs["main"]
    if not main then
        for _, s in ipairs(order) do main = s; break end
    end
    local cfg = {
        enabled = true,
        listen = "0.0.0.0:" .. tostring(DEFAULT_PORT),
        scheme = "http",
        server = "",
        port = 1122,
        token = "",
        lan_only = true,
        firewall_auto = true,
        firewall_whitelist = "",
    }
    if main then
        local o = main.opts
        if o.enabled ~= nil then cfg.enabled = bool_from(o.enabled) end
        if o.listen and trim(o.listen) ~= "" then cfg.listen = trim(o.listen) end
        cfg.scheme = trim(o.scheme or "http"):lower()
        if cfg.scheme ~= "https" then cfg.scheme = "http" end
        cfg.server = trim(o.server or "")
        local p = tonumber(trim(o.port or ""))
        if p and p > 0 and p <= 65535 then cfg.port = p end
        cfg.token = trim(o.token or "")
        if o.lan_only ~= nil then cfg.lan_only = bool_from(o.lan_only) end
        if o.firewall_auto ~= nil then cfg.firewall_auto = bool_from(o.firewall_auto) end
        cfg.firewall_whitelist = trim(o.firewall_whitelist or "")
    end
    cfg.whitelist = parse_firewall_whitelist(cfg.firewall_whitelist)
    return cfg
end

-- ---------------------------------------------------------------------------
-- 来源判定：私网 / 回环 / 链路本地
-- ---------------------------------------------------------------------------
local function normalize_remote(ip)
    ip = trim(ip or "")
    if ip:sub(1, 7) == "::ffff:" then ip = ip:sub(8) end
    return ip
end

local function is_private_ip(ip)
    ip = normalize_remote(ip)
    if ip == "127.0.0.1" or ip == "::1" then return true end
    local a, b, c, d = ip:match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
    if not a then return false end
    a, b, c, d = tonumber(a), tonumber(b), tonumber(c), tonumber(d)
    if a == 10 then return true end
    if a == 172 and b >= 16 and b <= 31 then return true end
    if a == 192 and b == 168 then return true end
    if a == 169 and b == 254 then return true end
    if a == 100 and b >= 64 and b <= 127 then return true end -- CGNAT
    return false
end

local function ipv4_to_num(ip)
    local a, b, c, d = ip:match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
    if not a then return nil end
    local nums = { tonumber(a), tonumber(b), tonumber(c), tonumber(d) }
    for _, n in ipairs(nums) do if not n or n < 0 or n > 255 then return nil end end
    return ((nums[1] * 256 + nums[2]) * 256 + nums[3]) * 256 + nums[4]
end

local function ip_in_cidr(ip, cidr)
    local base, prefix = tostring(cidr or ""):match("^(.-)/(%d+)$")
    if not base then return tostring(ip) == tostring(cidr) end
    local ipn, basen = ipv4_to_num(ip), ipv4_to_num(base)
    if not ipn or not basen then return false end
    local p = tonumber(prefix)
    if not p or p < 0 or p > 32 then return false end
    local factor = 2 ^ (32 - p)
    return math.floor(ipn / factor) == math.floor(basen / factor)
end

local function source_allowed(cfg, remote)
    remote = normalize_remote(remote)
    if remote == "127.0.0.1" or remote == "::1" then return true end
    if cfg.whitelist and #cfg.whitelist > 0 then
        for _, cidr in ipairs(cfg.whitelist) do
            if ip_in_cidr(remote, cidr) then return true end
        end
        return false
    end
    if cfg.lan_only and not is_private_ip(remote) then return false end
    return true
end

-- ---------------------------------------------------------------------------
-- 阅读服务器 base 拼装
-- ---------------------------------------------------------------------------
local function build_base(cfg)
    local s = cfg.server
    if s == "" then return "", "" end
    -- 已带协议或已是 host:port 形式，直接规范化
    if s:match("^https?://") then
        local u = s:gsub("/+$", "")
        return u, u
    end
    local base = cfg.scheme .. "://" .. s .. ":" .. tostring(cfg.port)
    return base, base
end

-- ---------------------------------------------------------------------------
-- 防火墙：自动放行本服务 TCP 端口
-- ---------------------------------------------------------------------------
local FW_PREFIX = "toc-bridge-"
local FW_SEC_PREFIX = "toc_bridge_rule_"

local function parse_fw_uci_show(data)
    local secs = {}
    for line in tostring(data or ""):gmatch("[^\n]+") do
        local lhs, rhs = line:match("^([^=]+)=(.*)$")
        if lhs then
            local rest = lhs:match("^firewall%.(.+)$")
            if rest then
                local dot = rest:find(".", 1, true)
                local sec, opt
                if dot then
                    sec = rest:sub(1, dot - 1)
                    opt = rest:sub(dot + 1)
                else
                    sec = rest
                    opt = "__type"
                end
                if sec ~= "" then
                    secs[sec] = secs[sec] or {}
                    local v = trim(rhs)
                    v = v:gsub("^'(.*)'$", "%1"):gsub('^"(.*)"$', "%1")
                    secs[sec][opt] = v
                end
            end
        end
    end
    return secs
end

local function is_managed_fw_section(sec, opts)
    if sec:match("^" .. FW_SEC_PREFIX .. "%d+$") then return true end
    local name = trim((opts and opts.name) or "")
    return name:sub(1, #FW_PREFIX) == FW_PREFIX
end

local function desired_fw_rules(cfg)
    local port = tonumber((cfg.listen or ""):match(":(%d+)$")) or DEFAULT_PORT
    local rules = {}
    if not cfg.firewall_auto then return rules, tostring(port) end
    local base = FW_PREFIX .. tostring(port)
    if #cfg.whitelist == 0 then
        rules[1] = { name = base, src_ip = "" }
        return rules, tostring(port)
    end
    for idx, cidr in ipairs(cfg.whitelist) do
        local name = base
        if idx > 1 then name = base .. "-" .. tostring(idx) end
        rules[#rules + 1] = { name = name, src_ip = cidr }
    end
    return rules, tostring(port)
end

local function fw_rules_match(secs, desired, port)
    local managed = 0
    local by_name = {}
    for sec, opts in pairs(secs) do
        if is_managed_fw_section(sec, opts) then
            managed = managed + 1
            by_name[trim(opts.name or "")] = opts
        end
    end
    if managed ~= #desired then return false end
    for _, spec in ipairs(desired) do
        local o = by_name[spec.name]
        if not o then return false end
        if trim(o.src or "") ~= "wan" or trim(o.proto or "") ~= "tcp"
            or trim(o.dest_port or "") ~= tostring(port) or trim(o.target or "") ~= "ACCEPT"
            or trim(o.family or "") ~= "ipv4" then
            return false
        end
        if trim(o.src_ip or "") ~= spec.src_ip then return false end
    end
    return true
end

local function ensure_firewall(cfg)
    if not file_exists("/etc/config/firewall") then return false end
    local out = sh("uci -q show firewall")
    if trim(out) == "" then return false end
    local secs = parse_fw_uci_show(out)
    local desired, port = desired_fw_rules(cfg)
    if fw_rules_match(secs, desired, port) then return true end

    local anon_idx, named = {}, {}
    for sec, opts in pairs(secs) do
        if is_managed_fw_section(sec, opts) then
            local idx = sec:match("^@rule%[(%d+)%]$")
            if idx then anon_idx[#anon_idx + 1] = tonumber(idx) else named[#named + 1] = sec end
        end
    end
    table.sort(anon_idx, function(a, b) return a > b end)
    for _, idx in ipairs(anon_idx) do
        run_cmd("uci -q delete " .. sh_quote("firewall.@rule[" .. tostring(idx) .. "]"))
    end
    for _, sec in ipairs(named) do
        run_cmd("uci -q delete " .. sh_quote("firewall." .. sec))
    end
    for i = 0, 7 do
        run_cmd("uci -q delete " .. sh_quote("firewall." .. FW_SEC_PREFIX .. tostring(i)))
    end

    for idx, spec in ipairs(desired) do
        local sec = FW_SEC_PREFIX .. tostring(idx - 1)
        local function setopt(k, v)
            run_cmd("uci -q set " .. sh_quote("firewall." .. sec .. "." .. k .. "=" .. tostring(v)))
        end
        run_cmd("uci -q set " .. sh_quote("firewall." .. sec .. "=rule"))
        setopt("name", spec.name)
        setopt("family", "ipv4")
        setopt("src", "wan")
        setopt("proto", "tcp")
        setopt("dest_port", port)
        setopt("target", "ACCEPT")
        if spec.src_ip ~= "" then setopt("src_ip", spec.src_ip) end
    end
    run_cmd("uci -q commit firewall")
    if file_exists("/etc/init.d/firewall") then
        os.execute("/etc/init.d/firewall reload >/dev/null 2>&1")
    end
    log_line("INFO firewall allow tcp " .. port .. " whitelist=" .. table.concat(cfg.whitelist, ","))
    return true
end

-- ---------------------------------------------------------------------------
-- 终端记录（尽力而为解析 MAC，仅用于 /devices 展示）
-- ---------------------------------------------------------------------------
local function resolve_mac(ip)
    local neigh = sh("ip neigh show " .. sh_quote(ip))
    local mac = neigh:match("(%x%x:%x%x:%x%x:%x%x:%x%x:%x%x)")
    if mac then return mac:lower() end
    local arp = sh("arp -a " .. sh_quote(ip))
    mac = arp:match("(%x%x:%x%x:%x%x:%x%x:%x%x:%x%x)")
    return mac and mac:lower() or ""
end

local function load_devices()
    local data = read_file(STATE_DIR .. "/devices.json")
    if data == "" then return {} end
    local ok, parsed = pcall(jsonc.parse, data)
    if not ok or type(parsed) ~= "table" then return {} end
    return parsed
end

local function record_device(ip)
    ip = normalize_remote(ip)
    if ip == "" then return end
    local devices = load_devices()
    local by_ip = {}
    for _, d in ipairs(devices) do by_ip[d.ip] = d end
    local now = os.time()
    if by_ip[ip] then
        by_ip[ip].at = now
        if by_ip[ip].mac == "" then by_ip[ip].mac = resolve_mac(ip) end
    else
        devices[#devices + 1] = { ip = ip, mac = resolve_mac(ip), at = now, hits = 1 }
    end
    -- 超出上限时淘汰最旧的
    while #devices > MAX_DEVICES do
        local oldest, oldest_i = nil, 1
        for i, d in ipairs(devices) do
            if not oldest or d.at < oldest then oldest = d.at; oldest_i = i end
        end
        table.remove(devices, oldest_i)
    end
    os.execute("mkdir -p " .. STATE_DIR)
    write_file(STATE_DIR .. "/devices.json", json_encode(devices))
end

-- ---------------------------------------------------------------------------
-- HTTP 层
-- ---------------------------------------------------------------------------
local function get_method()
    if CTX then return trim(CTX.method or "GET"):upper() end
    return trim(os.getenv("REQUEST_METHOD") or "GET"):upper()
end

local function get_path()
    if CTX then return CTX.path or "/" end
    local uri = os.getenv("REQUEST_URI") or os.getenv("SCRIPT_NAME") or "/"
    return (uri:match("^[^?]+") or uri)
end

local function get_remote()
    if CTX then return trim(CTX.remote or "") end
    return trim(os.getenv("REMOTE_ADDR") or "")
end

local function get_header(name)
    if CTX then return trim((CTX.headers or {})[name:lower()] or "") end
    local v = os.getenv("HTTP_" .. name:upper():gsub("-", "_"))
    return trim(v or "")
end

local function request_token()
    local tok = get_header("X-Api-Token")
    if tok == "" then
        local auth = get_header("Authorization")
        local low = auth:lower()
        if low:sub(1, 7) == "bearer " then tok = trim(auth:sub(8)) end
    end
    return tok
end

local function token_equal(a, b)
    if #a ~= #b then return false end
    local diff = 0
    for i = 1, #a do
        if a:byte(i) ~= b:byte(i) then diff = diff + 1 end
    end
    return diff == 0
end

local responded = false

local function respond(code, reason, obj)
    if responded then return end
    responded = true
    local body = json_encode(obj) .. "\n"
    if CTX then
        CTX.response = "HTTP/1.1 " .. tostring(code) .. " " .. tostring(reason) ..
            "\r\nContent-Type: application/json; charset=utf-8" ..
            "\r\nCache-Control: no-store" ..
            "\r\nContent-Length: " .. tostring(#body) ..
            "\r\nConnection: close\r\n\r\n" .. body
        return
    end
    io.write("Status: " .. tostring(code) .. " " .. tostring(reason) .. "\r\n")
    io.write("Content-Type: application/json; charset=utf-8\r\n")
    io.write("Cache-Control: no-store\r\n")
    io.write("Connection: close\r\n\r\n")
    io.write(body)
end

local function handle_bootstrap(cfg, method)
    if method ~= "GET" then
        respond(405, "Method Not Allowed", { ok = false, code = "method_not_allowed", error = "只支持 GET" })
        return
    end
    local base, _ = build_base(cfg)
    if base == "" then
        respond(503, "Service Unavailable", { ok = false, code = "not_configured", error = "Bridge 尚未配置阅读服务器地址" })
        return
    end
    record_device(get_remote())
    respond(200, "OK", {
        ok = true,
        service = SERVICE,
        version = VERSION,
        configured = true,
        base = base,
        scheme = cfg.scheme,
        server = cfg.server,
        port = cfg.port,
        token = cfg.token,
    })
end

local function handle_health(cfg, method)
    if method ~= "GET" then
        respond(405, "Method Not Allowed", { ok = false, code = "method_not_allowed", error = "只支持 GET" })
        return
    end
    local base, _ = build_base(cfg)
    respond(200, "OK", {
        ok = true,
        service = SERVICE,
        version = VERSION,
        configured = base ~= "",
        token_configured = cfg.token ~= "",
        listen = cfg.listen,
    })
end

local function handle_devices(cfg, method)
    if method ~= "GET" then
        respond(405, "Method Not Allowed", { ok = false, code = "method_not_allowed", error = "只支持 GET" })
        return
    end
    if cfg.token == "" then
        respond(503, "Service Unavailable", { ok = false, code = "token_not_configured", error = "尚未配置 Token" })
        return
    end
    if not token_equal(request_token(), cfg.token) then
        respond(401, "Unauthorized", { ok = false, code = "unauthorized", error = "invalid token" })
        return
    end
    local devices = load_devices()
    -- 按最近活跃倒序
    table.sort(devices, function(a, b) return (a.at or 0) > (b.at or 0) end)
    respond(200, "OK", { ok = true, count = #devices, devices = devices })
end

local function dispatch()
    local method = get_method()
    local path = get_path()
    local cfg = load_cfg()

    if not source_allowed(cfg, get_remote()) then
        log_line("WARN blocked " .. method .. " " .. path .. " from " .. get_remote())
        respond(403, "Forbidden", { ok = false, code = "ip_not_allowed", error = "来源 IP 不在允许范围" })
        return
    end

    if path == "/bootstrap" then
        handle_bootstrap(cfg, method)
    elseif path == "/health" then
        handle_health(cfg, method)
    elseif path == "/devices" then
        handle_devices(cfg, method)
    else
        respond(404, "Not Found", { ok = false, code = "not_found", error = "not found" })
    end
end

-- ---------------------------------------------------------------------------
-- 常驻 HTTP 服务（nixio + poll，非阻塞多连接）
-- ---------------------------------------------------------------------------
local function http_response_text(code, reason, obj)
    local body = json_encode(obj) .. "\n"
    return "HTTP/1.1 " .. tostring(code) .. " " .. tostring(reason) ..
        "\r\nContent-Type: application/json; charset=utf-8" ..
        "\r\nCache-Control: no-store" ..
        "\r\nContent-Length: " .. tostring(#body) ..
        "\r\nConnection: close\r\n\r\n" .. body
end

local function serve()
    pcall(nixio.signal, 13, "ign") -- SIGPIPE
    os.execute("mkdir -p " .. STATE_DIR)
    local cfg = load_cfg()
    if not cfg.enabled then
        log_line("INFO toc-bridge disabled by config")
        return
    end
    ensure_firewall(cfg)
    local port = tonumber((cfg.listen or ""):match(":(%d+)$")) or DEFAULT_PORT
    local srv = nixio.socket("inet", "stream")
    if not srv then log_line("ERROR create socket failed"); return end
    pcall(function() srv:setopt("socket", "reuseaddr", 1) end)
    local okb, errb = srv:bind("0.0.0.0", port)
    if not okb then
        log_line("ERROR bind 0.0.0.0:" .. port .. " failed: " .. tostring(errb))
        return
    end
    srv:listen(64)
    srv:setblocking(false)
    log_line("INFO toc-bridge " .. VERSION .. " listening 0.0.0.0:" .. port)

    local pf = nixio.poll_flags
    local fin, fout, ferr, fhup = pf("in"), pf("out"), pf("err"), pf("hup")
    local clients = {}
    local function close_client(sock)
        pcall(function() sock:close() end)
        clients[sock] = nil
    end

    while true do
        local pfds = { { fd = srv, events = fin } }
        local now = os.time()
        for sock, cl in pairs(clients) do
            if cl.state == "read" then
                pfds[#pfds + 1] = { fd = sock, events = fin }
            elseif cl.state == "write" then
                pfds[#pfds + 1] = { fd = sock, events = fout }
            end
        end
        local okp, nready, evs = pcall(nixio.poll, pfds, 1000)
        for sock, cl in pairs(clients) do
            if now - cl.started > 75 then close_client(sock) end
        end
        if okp and nready and nready > 0 and type(evs) == "table" then
            for _, ev in ipairs(evs) do
                local sock = ev.fd
                if sock == srv then
                    while true do
                        local cs, ip = srv:accept()
                        if not cs then break end
                        cs:setblocking(false)
                        local count = 0
                        for _ in pairs(clients) do count = count + 1 end
                        if count >= 48 then
                            pcall(function() cs:close() end)
                        else
                            clients[cs] = { buf = "", out = "", pos = 1, state = "read", started = os.time(), remote = tostring(ip or "") }
                        end
                    end
                else
                    local cl = clients[sock]
                    if cl then
                        if cl.state == "read" then
                            local chunk, rerr = sock:recv(8192)
                            if chunk and #chunk > 0 then
                                cl.buf = cl.buf .. chunk
                                if #cl.buf > 131072 then
                                    close_client(sock)
                                else
                                    local hdr_end = cl.buf:find("\r\n\r\n", 1, true)
                                    if hdr_end then
                                        local head = cl.buf:sub(1, hdr_end - 1)
                                        local le = head:find("\r\n", 1, true)
                                        local reqline = le and head:sub(1, le - 1) or head
                                        local rest = le and head:sub(le + 2) or ""
                                        local method, rawpath = reqline:match("^(%u+)%s+(%S+)")
                                        if not method or not rawpath then
                                            cl.out = http_response_text(400, "Bad Request", { ok = false, code = "bad_request", error = "invalid HTTP request" })
                                            cl.pos = 1
                                            cl.state = "write"
                                        else
                                            local path = rawpath:match("^[^?]+") or rawpath
                                            local headers = {}
                                            for line in (rest .. "\n"):gmatch("([^\n]*)\n") do
                                                line = line:gsub("\r$", "")
                                                local k, v = line:match("^([^:]+):%s*(.*)$")
                                                if k then headers[trim(k):lower()] = trim(v) end
                                            end
                                            local clen = tonumber(headers["content-length"] or "0") or 0
                                            local total = hdr_end + 3 + clen
                                            if #cl.buf >= total then
                                                local body = cl.buf:sub(hdr_end + 4, hdr_end + 4 + clen - 1)
                                                if clen > 65536 then
                                                    cl.out = http_response_text(413, "Payload Too Large", { ok = false, code = "payload_too_large", error = "请求体过大" })
                                                    cl.pos = 1
                                                    cl.state = "write"
                                                else
                                                    cl.state = "busy"
                                                    CTX = {
                                                        method = method, path = path, headers = headers,
                                                        remote = cl.remote, raw_body = body, response = nil,
                                                    }
                                                    responded = false
                                                    local okd, er = xpcall(dispatch, function(e)
                                                        return tostring(e) .. "\n" .. debug.traceback()
                                                    end)
                                                    if not okd then log_line("ERROR " .. tostring(er)) end
                                                    if not CTX or not CTX.response then
                                                        respond(500, "Internal Server Error", { ok = false, code = "internal_error", error = tostring(er or "no response") })
                                                    end
                                                    local resp = (CTX and CTX.response) or http_response_text(500, "Internal Server Error", { ok = false, code = "internal_error", error = "no response" })
                                                    CTX = nil
                                                    responded = false
                                                    cl.out = resp
                                                    cl.pos = 1
                                                    cl.state = "write"
                                                end
                                            end
                                        end
                                    end
                                end
                            elseif not chunk then
                                if rerr and rerr ~= "EAGAIN" and rerr ~= "EWOULDBLOCK" then close_client(sock) end
                            else
                                close_client(sock)
                            end
                        elseif cl.state == "write" then
                            local chunk = cl.out:sub(cl.pos, cl.pos + 16383)
                            if #chunk == 0 then
                                close_client(sock)
                            else
                                local okw, n, serr = pcall(function() return sock:send(chunk) end)
                                if okw and n and n > 0 then
                                    cl.pos = cl.pos + n
                                    if cl.pos > #cl.out then close_client(sock) end
                                elseif serr and (serr == "EAGAIN" or serr == "EWOULDBLOCK") then
                                    -- 等下一轮 poll
                                else
                                    close_client(sock)
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- 入口：procd 以 `serve` 启动；无参数时走 CGI 回退单次处理
-- ---------------------------------------------------------------------------
if type(arg) == "table" and arg[1] == "serve" then
    serve()
else
    local ok, err = xpcall(dispatch, function(e)
        return tostring(e) .. "\n" .. debug.traceback()
    end)
    if not ok then
        log_line("ERROR " .. tostring(err))
        if not responded then
            respond(500, "Internal Server Error", { ok = false, code = "internal_error", error = tostring(err) })
        end
    end
end
