#!/system/bin/sh
. /data/adb/modules/alfa-mt76/backend/env.sh
BSSID=$1
CH=$2
valid_bssid "$BSSID" || { echo "result=fail"; echo "msg=BSSID no valido"; exit 0; }
valid_channel "$CH" || { echo "result=fail"; echo "msg=Canal no valido"; exit 0; }
stop_pid "$STATE/scan.pid"
stop_pid "$STATE/cap.pid"
ensure_mon || { echo "result=fail"; echo "msg=Sin interfaz monitor (¿adaptador conectado?)"; exit 0; }
"$BIN/iw" dev mon0 set channel "$CH" 2>/dev/null
TS=$(date +%Y%m%d-%H%M%S)
BASE="$SCANS/cap-$TS"
echo "$BSSID" > "$STATE/cap.bssid"
basename "$BASE" > "$STATE/cap.base"
echo "unknown" > "$STATE/hs.txt"
TERM=xterm nohup "$BIN/airodump-ng" -c "$CH" --bssid "$BSSID" -w "$BASE" --output-format pcap,csv mon0 >/dev/null 2>&1 </dev/null &
echo $! > "$STATE/cap.pid"
log "capture started bssid=$BSSID ch=$CH base=$BASE"
echo "result=ok"
echo "base=$(basename $BASE)"
