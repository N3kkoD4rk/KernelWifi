MODDIR=/data/adb/modules/alfa-mt76
BIN=$MODDIR/bin
STATE=/data/local/tmp/alfa-ui
SCANS=/sdcard/Download/alfa-scans
mkdir -p "$STATE" "$SCANS" 2>/dev/null
log() { echo "$(date +%H:%M:%S) $*" >> "$STATE/ui.log"; }
get_phy() {
  if [ -e /sys/class/net/wlan1/phy80211 ]; then
    basename "$(readlink /sys/class/net/wlan1/phy80211)"
    return
  fi
  for p in /sys/class/ieee80211/*; do
    if [ "$(cat $p/macaddress 2>/dev/null)" = "00:c0:ca:b8:79:49" ]; then
      basename "$p"
      return
    fi
  done
  echo ""
}
# The mt76 driver stack loads on demand (tools/alfa-driver.sh): loading
# it at boot killed Bluetooth on this device. Every path that needs the
# adapter reaches it through ensure_mon, which loads the stack first;
# monitor_off.sh unloads it again when the session ends.
ensure_driver() {
  grep -q '^mt76x2u ' /proc/modules && return 0
  "$MODDIR/tools/alfa-driver.sh" load >> "$STATE/ui.log" 2>&1
  grep -q '^mt76x2u ' /proc/modules
}
ensure_mon() {
  [ -d /sys/class/net/mon0 ] && { ip link set mon0 up 2>/dev/null; return 0; }
  ensure_driver || return 1
  PHY=$(get_phy)
  [ -n "$PHY" ] || return 1
  "$BIN/iw" phy "$PHY" interface add mon0 type monitor || return 1
  ip link set mon0 up
}
alive() { [ -f "$1" ] && kill -0 "$(cat "$1")" 2>/dev/null; }
stop_pid() {
  if [ -f "$1" ]; then
    P=$(cat "$1")
    kill "$P" 2>/dev/null
    sleep 2
    kill -9 "$P" 2>/dev/null
    rm -f "$1"
  fi
}
valid_bssid() { echo "$1" | grep -qE '^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$'; }
valid_channel() {
  case "$1" in
    1|2|3|4|5|6|7|8|9|10|11|36|40|44|48|52|56|60|64|100|104|108|112|116|120|124|128|132|136|140|144|149|153|157|161|165) return 0 ;;
    *) return 1 ;;
  esac
}
