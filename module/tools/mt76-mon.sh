#!/system/bin/sh
# Create the monitor interface mon0 on the MT7612U adapter and bring it up.
# Run as root. Usage: sh mt76-mon.sh [iw-binary]
#
# The phy index is NOT stable across boots, so it is resolved at runtime:
# first via the adapter's net interface (wlan1), then by scanning all phys
# for one driven by mt76x2u.
IW=${1:-iw}
command -v "$IW" >/dev/null 2>&1 || IW=/data/adb/modules/mt76-android/bin/iw

PHY=""
if [ -e /sys/class/net/wlan1/phy80211 ]; then
  PHY=$(basename "$(readlink /sys/class/net/wlan1/phy80211)")
fi
if [ -z "$PHY" ]; then
  for p in /sys/class/ieee80211/*; do
    drv=$(basename "$(readlink "$p/device/driver" 2>/dev/null)" 2>/dev/null)
    [ "$drv" = "mt76x2u" ] && PHY=$(basename "$p")
  done
fi
if [ -z "$PHY" ]; then
  echo "mt76 phy not found - is the adapter plugged in and the module loaded?"
  exit 1
fi
echo "mt76 phy: $PHY"
[ -d /sys/class/net/mon0 ] || "$IW" phy "$PHY" interface add mon0 type monitor
ip link set mon0 up
ip link show mon0
echo "Capture with: airodump-ng mon0   (or: tcpdump -i mon0 -w capture.pcap)"
