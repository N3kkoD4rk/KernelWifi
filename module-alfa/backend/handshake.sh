#!/system/bin/sh
. /data/adb/modules/alfa-mt76/backend/env.sh
BSSID=$(cat "$STATE/cap.bssid" 2>/dev/null)
BASE=$(cat "$STATE/cap.base" 2>/dev/null)
CAP="$SCANS/$BASE-01.cap"
if [ -z "$BSSID" ] || [ ! -f "$CAP" ]; then
  echo "hs=unknown"
  exit 0
fi
OUT=$("$BIN/hsdetect" "$CAP" "$BSSID" 2>/dev/null)
HS=$(echo "$OUT" | grep -o 'hs=[a-z]*' | cut -d= -f2)
[ -z "$HS" ] && HS=unknown
echo "$HS" > "$STATE/hs.txt"
log "handshake check $BSSID -> $HS ($OUT)"
echo "hs=$HS"
echo "$OUT"
