#!/bin/sh
export PATH=/koolshare/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
URL="$(dbus get opmanager_manager_url 2>/dev/null | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
if [ -n "$URL" ]; then
    case "$URL" in
        http://*|https://*) ;;
        *) URL="http://$URL" ;;
    esac
fi
dbus set opmanager_manager_url="$URL"
/koolshare/scripts/opmanager_status.sh
exit 0
