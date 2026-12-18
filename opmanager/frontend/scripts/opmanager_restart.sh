#!/bin/sh
export PATH=/koolshare/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
CTL=/jffs/opmanager/opmanagerctl.sh
LOG=/tmp/opmanager-plugin-action.log
if [ -x "$CTL" ]; then
    "$CTL" restart > "$LOG" 2>&1
    sleep 1
else
    echo "未找到 $CTL" > "$LOG"
fi
/koolshare/scripts/opmanager_status.sh
exit 0
