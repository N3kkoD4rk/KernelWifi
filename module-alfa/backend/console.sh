#!/system/bin/sh
. /data/adb/modules/alfa-mt76/backend/env.sh
echo "== registro del panel =="
tail -n 6 "$STATE/ui.log" 2>/dev/null
if alive "$STATE/scan.pid"; then
  F=$(ls -t "$SCANS"/scan-*.csv 2>/dev/null | head -1)
  echo "== escaneo en vivo =="
  if [ -n "$F" ]; then
    awk '/^Station MAC/{exit} {print}' "$F" | grep -E '^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2},' | awk -F', *' '{printf "%5d|%s  CH %-3s %s  %s\n", $9, $1, $4, $6, ($14==""?"(oculta)":$14)}' | sort -t'|' -k1 -nr | head -12 | cut -d'|' -f2
  fi
fi
if alive "$STATE/cap.pid"; then
  echo "== captura en vivo =="
  echo "objetivo: $(cat "$STATE/cap.bssid" 2>/dev/null)  handshake: $(cat "$STATE/hs.txt" 2>/dev/null)"
  ls -la "$SCANS"/cap-*.cap 2>/dev/null | tail -3
fi
