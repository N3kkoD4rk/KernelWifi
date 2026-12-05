#!/system/bin/sh
. /data/adb/modules/alfa-mt76/backend/env.sh
grep -q '^mt76x2u ' /proc/modules && echo "driver=loaded" || echo "driver=missing"
[ -d /sys/class/net/wlan1 ] && echo "adapter=present" || echo "adapter=absent"
PHY=$(get_phy)
[ -n "$PHY" ] && echo "phy=$PHY" || echo "phy=none"
if [ -d /sys/class/net/mon0 ]; then
  ST=$(cat /sys/class/net/mon0/operstate 2>/dev/null)
  echo "mon0=present"
  CH=$("$BIN/iw" dev mon0 info 2>/dev/null | awk '/channel/{print $2; exit}')
  [ -n "$CH" ] && echo "channel=$CH" || echo "channel=none"
else
  echo "mon0=absent"
  echo "channel=none"
fi
alive "$STATE/scan.pid" && echo "scan=running" || echo "scan=stopped"
alive "$STATE/cap.pid" && echo "cap=running" || echo "cap=stopped"
[ -f "$STATE/cap.bssid" ] && echo "cap_bssid=$(cat $STATE/cap.bssid)"
[ -f "$STATE/cap.base" ] && echo "cap_base=$(basename $(cat $STATE/cap.base))"
[ -f "$STATE/hs.txt" ] && echo "hs=$(cat $STATE/hs.txt)" || echo "hs=unknown"
