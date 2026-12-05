#!/system/bin/sh
. /data/adb/modules/alfa-mt76/backend/env.sh
stop_pid "$STATE/scan.pid"
stop_pid "$STATE/cap.pid"
ip link set mon0 down 2>/dev/null
"$BIN/iw" dev mon0 del 2>/dev/null
# Session over: unload the driver stack so the phone returns to its
# clean state (Bluetooth coexistence) without needing a reboot.
"$MODDIR/tools/alfa-driver.sh" unload >> "$STATE/ui.log" 2>&1
log "monitor off"
echo "result=ok"
