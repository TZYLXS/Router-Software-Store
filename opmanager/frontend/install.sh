#!/bin/sh
export PATH=/koolshare/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cp -f /tmp/opmanager/webs/Module_opmanager.asp /koolshare/webs/Module_opmanager.asp
cp -f /tmp/opmanager/res/icon-opmanager.png /koolshare/res/icon-opmanager.png
cp -f /tmp/opmanager/scripts/opmanager_*.sh /koolshare/scripts/
chmod 755 /koolshare/scripts/opmanager_*.sh 2>/dev/null
if [ -x /jffs/opmanager/opmanagerctl.sh ]; then
    mkdir -p /jffs/scripts
    touch /jffs/scripts/services-start /jffs/scripts/firewall-start
    grep -q 'opmanagerctl.sh start' /jffs/scripts/services-start 2>/dev/null || echo '[ -x /jffs/opmanager/opmanagerctl.sh ] && /jffs/opmanager/opmanagerctl.sh start >/tmp/opmanager-boot.log 2>&1' >> /jffs/scripts/services-start
    grep -q 'opmanagerctl.sh firewall' /jffs/scripts/firewall-start 2>/dev/null || echo '[ -x /jffs/opmanager/opmanagerctl.sh ] && /jffs/opmanager/opmanagerctl.sh firewall >/tmp/opmanager-fw.log 2>&1' >> /jffs/scripts/firewall-start
    chmod 755 /jffs/scripts/services-start /jffs/scripts/firewall-start
fi
dbus set opmanager_title="QWRT管理器"
[ -n "$(dbus get opmanager_manager_url 2>/dev/null)" ] || dbus set opmanager_manager_url=""
/koolshare/scripts/opmanager_status.sh
rm -rf /tmp/opmanager* >/dev/null 2>&1
exit 0
