#!/system/bin/sh
. /data/adb/modules/alfa-mt76/backend/env.sh
stop_pid "$STATE/cap.pid"
log "capture stopped"
echo "result=ok"
