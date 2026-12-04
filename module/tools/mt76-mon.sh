#!/system/bin/sh
# Create the monitor interface mon0 on the MT7612U adapter and bring it up.
# Run as root. The phy index is NOT stable across boots: it is resolved from
# the adapter's interface (wlan1) or by scanning phys for the mt76x2u driver.
IW=/data/local/tmp/mt76-iw
[ -x "$IW" ] || IW=/data/adb/modules/mt76-android/bin/iw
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
echo "mt76 phy: $PHY"
[ -n "$PHY" ] || { echo "adapter not found - is it plugged in and the module loaded?"; exit 1; }
[ -d /sys/class/net/mon0 ] || "$IW" phy "$PHY" interface add mon0 type monitor
ip link set mon0 up
ip link show mon0
echo "Capture with: airodump-ng mon0"
