<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Transitional//EN" "http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd">
<html xmlns="http://www.w3.org/1999/xhtml">
<head>
<meta http-equiv="X-UA-Compatible" content="IE=Edge"/>
<meta http-equiv="Content-Type" content="text/html; charset=utf-8" />
<meta HTTP-EQUIV="Pragma" CONTENT="no-cache"/>
<meta HTTP-EQUIV="Expires" CONTENT="-1"/>
<link rel="shortcut icon" href="images/favicon.png"/>
<link rel="icon" href="images/favicon.png"/>
<title>软件中心 - QWRT管理器</title>
<link rel="stylesheet" type="text/css" href="index_style.css"/>
<link rel="stylesheet" type="text/css" href="form_style.css"/>
<link rel="stylesheet" type="text/css" href="usp_style.css"/>
<link rel="stylesheet" type="text/css" href="ParentalControl.css"/>
<link rel="stylesheet" type="text/css" href="css/icon.css"/>
<link rel="stylesheet" type="text/css" href="css/element.css"/>
<script type="text/javascript" src="/state.js"></script>
<script type="text/javascript" src="/popup.js"></script>
<script type="text/javascript" src="/help.js"></script>
<script type="text/javascript" src="/validator.js"></script>
<script type="text/javascript" src="/js/jquery.js"></script>
<script type="text/javascript" src="/general.js"></script>
<script type="text/javascript" src="/switcherplugin/jquery.iphone-switch.js"></script>
<script type="text/javascript" src="/dbconf?p=opmanager_&v=<% uptime(); %>"></script>
<script type="text/javascript" src="/res/softcenter.js"></script>
<script type="text/javascript" src="/client_function.js"></script>
<style>
.opm-status-green { color:#5cd65c; }
.opm-status-amber { color:#ffb84d; }
.opm-btn-row { margin-top:12px; }
.opm-btn-row .button_gen { margin-right:8px; margin-bottom:8px; }
.opm-note { line-height:1.8; }
</style>
<script type="text/javascript">
function init() {
    try { show_menu(); } catch (e) {}
    updateView();
    setTimeout(refreshDb, 300);
    setInterval(refreshDb, 8000);
}
function dbVal(key, def) {
    try {
        if (typeof db_opmanager_ !== "undefined" && db_opmanager_ && typeof db_opmanager_[key] !== "undefined" && db_opmanager_[key] !== null && db_opmanager_[key] !== "") {
            return db_opmanager_[key];
        }
    } catch (e) {}
    return def;
}
function setText(id, text, color) {
    var el = document.getElementById(id);
    if (!el) return;
    el.innerHTML = text;
    if (color) el.style.color = color;
}
function updateView() {
    var run = dbVal("opmanager_run_status", "未知");
    var runOk = (String(run).indexOf("运行中") >= 0);
    setText("opm_run_status", run, runOk ? "#5cd65c" : "#ffb84d");
    setText("opm_run_detail", dbVal("opmanager_run_detail", "-"));
    setText("opm_health_state", dbVal("opmanager_health_state", "-"));
    setText("opm_agent_version", dbVal("opmanager_agent_version", "-"));
    setText("opm_listen", dbVal("opmanager_listen", "-"));
    setText("opm_token_state", dbVal("opmanager_token_state", "-"));
    setText("opm_firewall_state", dbVal("opmanager_firewall_state", "-"));
    setText("opm_whitelist", dbVal("opmanager_whitelist", "-"));
    setText("opm_checked_at", dbVal("opmanager_checked_at", "-"));
}
function refreshDb() {
    $j.ajax({
        type: "get",
        url: "dbconf?p=opmanager_",
        dataType: "script",
        cache: false,
        success: function() { updateView(); }
    });
}
function setMsg(t) {
    var el = document.getElementById("opm_msg");
    if (el) el.innerHTML = t;
}
function submitCmd(script, text) {
    if (!document.form) return;
    document.form.action_mode.value = " Refresh ";
    document.form.action_script.value = "";
    document.form.SystemCmd.value = script;
    setMsg(text || "正在执行...");
    document.form.submit();
    setTimeout(refreshDb, 2200);
    setTimeout(refreshDb, 4200);
}
function saveManagerUrl() {
    if (!document.form) return;
    document.form.action_mode.value = " Refresh ";
    document.form.SystemCmd.value = "opmanager_config.sh";
    setMsg("正在保存管理端地址...");
    document.form.submit();
    setTimeout(function() { refreshDb(); setMsg("已保存管理端地址"); }, 2000);
}
function openManager() {
    var el = document.getElementById("opmanager_manager_url");
    var url = el ? el.value.replace(/^\s+|\s+$/g, "") : "";
    if (!url) {
        setMsg("请先填写 NAS 管理端地址并点击“保存设置”");
        return;
    }
    if (!/^https?:\/\//i.test(url)) url = "http://" + url;
    window.open(url, "_blank");
}
function reload_Soft_Center() {
    location.href = "/Main_Soft_center.asp";
}
</script>
</head>
<body onload="init();">
<div id="TopBanner"></div>
<div id="Loading" class="popup_bg"></div>
<iframe name="hidden_frame" id="hidden_frame" src="" width="0" height="0" frameborder="0"></iframe>
<form method="POST" name="form" action="/applydb.cgi?p=opmanager_" target="hidden_frame">
<input type="hidden" name="current_page" value="Module_opmanager.asp"/>
<input type="hidden" name="next_page" value="Module_opmanager.asp"/>
<input type="hidden" name="group_id" value=""/>
<input type="hidden" name="modified" value="0"/>
<input type="hidden" name="action_mode" value=""/>
<input type="hidden" name="action_script" value=""/>
<input type="hidden" name="action_wait" value=""/>
<input type="hidden" name="first_time" value=""/>
<input type="hidden" name="preferred_lang" id="preferred_lang" value="<% nvram_get("preferred_lang"); %>"/>
<input type="hidden" name="SystemCmd" value="opmanager_status.sh"/>
<input type="hidden" name="firmver" value="<% nvram_get("firmver"); %>"/>
<table class="content" align="center" cellpadding="0" cellspacing="0">
<tr>
<td width="17">&nbsp;</td>
<td valign="top" width="202">
    <div id="mainMenu"></div>
    <div id="subMenu"></div>
</td>
<td valign="top">
    <div id="tabMenu" class="submenuBlock"></div>
    <table width="98%" border="0" align="left" cellpadding="0" cellspacing="0">
    <tr>
        <td align="left" valign="top">
            <table width="760px" border="0" cellpadding="5" cellspacing="0" bordercolor="#6b8fa3" class="FormTitle" id="FormTitle">
            <tr>
                <td bgcolor="#4D595D" colspan="3" valign="top">
                    <div>&nbsp;</div>
                    <div style="float:left;" class="formfonttitle">QWRT管理器</div>
                    <div style="float:right; width:15px; height:25px;margin-top:10px"><img id="return_btn" onclick="reload_Soft_Center();" align="right" style="cursor:pointer;position:absolute;margin-left:-30px;margin-top:-25px;" title="返回软件中心" src="/images/backprev.png" onMouseOver="this.src='/images/backprevclick.png'" onMouseOut="this.src='/images/backprev.png'" /></div>
                    <div style="margin-left:5px;margin-top:10px;margin-bottom:10px"><img src="/images/New_ui/export/line_export.png"></div>
                    <div class="formfontdesc" style="padding-top:5px;margin-top:0px;float:left;">路由器端插件前台：查看 Agent 状态、控制后台服务，并跳转到 NAS 管理端。</div>
                    <div id="opm_version_status" style="padding-top:5px;margin-left:30px;margin-right:0px;margin-top:0px;float:left;"><i>前台版本：<% dbus_get_def("opmanager_version", "1.3.8"); %></i></div>
                    <div style="clear:both;height:8px;"></div>

                    <table style="margin:10px 0px 0px 0px;" width="100%" border="1" align="center" cellpadding="4" cellspacing="0" bordercolor="#6b8fa3" class="FormTable">
                    <thead>
                    <tr><td colspan="2">后台 Agent 状态</td></tr>
                    </thead>
                    <tr>
                        <th width="35%">运行状态</th>
                        <td><span id="opm_run_status">读取中...</span> <span id="opm_run_detail" style="color:#8a9aa8;margin-left:10px;"></span></td>
                    </tr>
                    <tr>
                        <th>健康检查</th>
                        <td><span id="opm_health_state">-</span></td>
                    </tr>
                    <tr>
                        <th>Agent 版本</th>
                        <td><span id="opm_agent_version">-</span></td>
                    </tr>
                    <tr>
                        <th>监听地址</th>
                        <td><span id="opm_listen">-</span></td>
                    </tr>
                    <tr>
                        <th>连接密钥</th>
                        <td><span id="opm_token_state">-</span></td>
                    </tr>
                    <tr>
                        <th>防火墙自动放行</th>
                        <td><span id="opm_firewall_state">-</span></td>
                    </tr>
                    <tr>
                        <th>防火墙白名单</th>
                        <td><span id="opm_whitelist">-</span></td>
                    </tr>
                    <tr>
                        <th>最近检查</th>
                        <td><span id="opm_checked_at">-</span></td>
                    </tr>
                    </table>

                    <table style="margin:10px 0px 0px 0px;" width="100%" border="1" align="center" cellpadding="4" cellspacing="0" bordercolor="#6b8fa3" class="FormTable">
                    <thead>
                    <tr><td colspan="2">NAS 管理端入口</td></tr>
                    </thead>
                    <tr>
                        <th width="35%">管理端地址</th>
                        <td>
                            <input type="text" class="input_ss_table" style="width:360px;" id="opmanager_manager_url" name="opmanager_manager_url" maxlength="200" placeholder="例如 http://10.5.4.70:8891/" value='<% dbus_get_def("opmanager_manager_url", ""); %>' />
                            <button type="button" class="button_gen" onclick="saveManagerUrl()">保存设置</button>
                        </td>
                    </tr>
                    <tr>
                        <th>快捷入口</th>
                        <td>
                            <button type="button" class="button_gen" onclick="openManager()">打开 NAS 管理端</button>
                            <span class="formfontdesc" style="margin-left:8px;">填写 NAS 上 QWRT管理器 的访问地址，点击按钮在新窗口打开。</span>
                        </td>
                    </tr>
                    </table>

                    <div class="apply_gen opm-btn-row">
                        <button id="cmdRefresh" type="button" class="button_gen" onclick="submitCmd('opmanager_status.sh','正在刷新状态...')">刷新状态</button>
                        <button id="cmdStart" type="button" class="button_gen" onclick="submitCmd('opmanager_start.sh','正在启动后台 Agent...')">启动后台</button>
                        <button id="cmdRestart" type="button" class="button_gen" onclick="submitCmd('opmanager_restart.sh','正在重启后台 Agent...')">重启后台</button>
                        <button id="cmdStop" type="button" class="button_gen" onclick="submitCmd('opmanager_stop.sh','正在停止后台 Agent...')">停止后台</button>
                    </div>
                    <div id="opm_msg" class="formfontdesc" style="margin-top:8px;color:#ffcc00;min-height:18px;"></div>
                    <div class="formfontdesc opm-note" style="margin-top:12px;">
                        <li>本插件只负责梅林软件中心前台页面，不覆盖 /jffs/opmanager 下的 Agent 程序与配置。</li>
                        <li>后台 Agent 地址固定为路由器 IP:8898，由 NAS 端「QWRT管理器」通过 API 对接。</li>
                        <li>若显示“未安装后台 Agent”，请先在 NAS 管理端为该设备安装路由器插件。</li>
                    </div>
                    <div style="margin-left:5px;margin-top:10px;margin-bottom:10px"><img src="/images/New_ui/export/line_export.png"></div>
                    <div class="KoolshareBottom">
                        <br/>QWRT管理器 ｜ <a href="https://gitee.com/tzylxs/router-software-store" target="_blank"><i><u>Router软件商店</u></i></a>
                    </div>
                </td>
            </tr>
            </table>
        </td>
        <td width="10" align="center" valign="top"></td>
    </tr>
    </table>
</td>
</tr>
</table>
</form>
<div id="footer"></div>
</body>
</html>
