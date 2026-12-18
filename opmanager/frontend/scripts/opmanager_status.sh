#!/bin/sh
export PATH=/koolshare/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
DIR=/jffs/opmanager
BIN="$DIR/openwrt-manager-agent"
CONF="$DIR/openwrt_manager.conf"
CTL="$DIR/opmanagerctl.sh"
OUT=/tmp/opmanager-plugin-status.txt
LOG=/tmp/opmanager-plugin-action.log

dbus set opmanager_checked_at="$(date '+%Y-%m-%d %H:%M:%S')"

if [ ! -x "$BIN" ] || [ ! -f "$CONF" ]; then
    dbus set opmanager_run_status="未安装后台 Agent"
    dbus set opmanager_run_detail="未找到 $BIN 或 $CONF"
    dbus set opmanager_health_state="-"
    dbus set opmanager_agent_version="-"
    dbus set opmanager_listen="-"
    dbus set opmanager_token_state="-"
    dbus set opmanager_firewall_state="-"
    dbus set opmanager_whitelist="-"
    exit 0
fi

if [ -x "$CTL" ]; then
    "$CTL" status > "$OUT" 2>&1
else
    PID=""
    [ -f /tmp/openwrt-manager-agent.pid ] && PID="$(cat /tmp/openwrt-manager-agent.pid 2>/dev/null)"
    if [ -n "$PID" ] && kill -0 "$PID" 2>/dev/null; then
        echo "running pid $PID" > "$OUT"
        echo '{"running": true}' >> "$OUT"
    else
        echo "not running" > "$OUT"
        echo '{"running": false}' >> "$OUT"
    fi
fi

RUNNING=0
if grep -q '"running"[[:space:]]*:[[:space:]]*true' "$OUT" 2>/dev/null; then
    RUNNING=1
elif pidof openwrt-manager-agent >/dev/null 2>&1; then
    RUNNING=1
fi
if [ "$RUNNING" = "1" ]; then
    RUN_STATUS="运行中"
else
    RUN_STATUS="已停止"
fi

AGENT_VERSION="$(sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$OUT" 2>/dev/null | head -n 1)"
[ -n "$AGENT_VERSION" ] || AGENT_VERSION="-"

LISTEN="$(sed -n 's/.*"listen"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$OUT" 2>/dev/null | head -n 1)"
if [ -z "$LISTEN" ]; then
    LISTEN="$(grep -E '^[[:space:]]*option[[:space:]]+listen[[:space:]]+' "$CONF" 2>/dev/null | head -n 1 | sed "s/.*'\\(.*\\)'.*/\\1/")"
fi
[ -n "$LISTEN" ] || LISTEN="0.0.0.0:8898"

if grep -q '"token_set"[[:space:]]*:[[:space:]]*true' "$OUT" 2>/dev/null; then
    TOKEN_STATE="已配置"
else
    TOKEN_VAL="$(grep -E '^[[:space:]]*option[[:space:]]+token[[:space:]]+' "$CONF" 2>/dev/null | head -n 1 | sed "s/.*'\\(.*\\)'.*/\\1/")"
    if [ -n "$TOKEN_VAL" ]; then TOKEN_STATE="已配置"; else TOKEN_STATE="未配置"; fi
fi

if grep -q '"firewall_auto"[[:space:]]*:[[:space:]]*true' "$OUT" 2>/dev/null; then
    FW_STATE="已开启"
elif grep -q '"firewall_auto"[[:space:]]*:[[:space:]]*false' "$OUT" 2>/dev/null; then
    FW_STATE="已关闭"
else
    FW_VAL="$(grep -E '^[[:space:]]*option[[:space:]]+firewall_auto[[:space:]]+' "$CONF" 2>/dev/null | head -n 1 | sed "s/.*'\\(.*\\)'.*/\\1/")"
    if [ "$FW_VAL" = "1" ]; then FW_STATE="已开启"; else FW_STATE="已关闭"; fi
fi

WL="$(grep -E '^[[:space:]]*option[[:space:]]+firewall_whitelist[[:space:]]+' "$CONF" 2>/dev/null | head -n 1 | sed "s/.*'\\(.*\\)'.*/\\1/")"
if [ -z "$WL" ]; then
    WL_TEXT="未设置（放行 0.0.0.0/0）"
else
    WL_TEXT="$WL"
fi

PORT="$(echo "$LISTEN" | sed 's/.*://')"
[ -n "$PORT" ] || PORT=8898
HEALTH_STATE="不可用"
if [ "$RUNNING" = "1" ] && [ -x /koolshare/bin/curl ]; then
    H="$(/koolshare/bin/curl -s --max-time 2 "http://127.0.0.1:$PORT/api/v1/health" 2>/dev/null)"
    if echo "$H" | grep -q '"ok"[[:space:]]*:[[:space:]]*true'; then
        HEALTH_STATE="正常"
    fi
fi

DETAIL="$(head -n 1 "$OUT" 2>/dev/null | tr -d '\r')"
[ -n "$DETAIL" ] || DETAIL="-"

dbus set opmanager_run_status="$RUN_STATUS"
dbus set opmanager_run_detail="$DETAIL"
dbus set opmanager_health_state="$HEALTH_STATE"
dbus set opmanager_agent_version="$AGENT_VERSION"
dbus set opmanager_listen="$LISTEN"
dbus set opmanager_token_state="$TOKEN_STATE"
dbus set opmanager_firewall_state="$FW_STATE"
dbus set opmanager_whitelist="$WL_TEXT"
exit 0
