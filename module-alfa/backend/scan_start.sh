#!/system/bin/sh
. /data/adb/modules/alfa-mt76/backend/env.sh
BAND=$1
case "$BAND" in bg|a|abg) ;; *) echo "result=fail"; echo "msg=Banda no valida"; exit 0 ;; esac
stop_pid "$STATE/scan.pid"
stop_pid "$STATE/cap.pid"
ensure_mon || { echo "result=fail"; echo "msg=Sin interfaz monitor (¿adaptador conectado?)"; exit 0; }
rm -f "$SCANS"/scan-*.csv "$SCANS"/scan-*.cap
rm -f "$STATE/scan.out" "$STATE/cap.out"
TERM=xterm nohup "$BIN/airodump-ng" --band "$BAND" -w "$SCANS/scan" --output-format pcap,csv --write-interval 5 mon0 >/dev/null 2>&1 </dev/null &
echo $! > "$STATE/scan.pid"
log "scan started band=$BAND pid=$(cat $STATE/scan.pid)"
echo "result=ok"
