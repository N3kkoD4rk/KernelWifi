#!/system/bin/sh
. /data/adb/modules/alfa-mt76/backend/env.sh
stop_pid "$STATE/scan.pid"
log "scan stopped"
echo "result=ok"
