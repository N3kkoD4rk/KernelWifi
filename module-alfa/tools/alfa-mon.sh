#!/system/bin/sh
# Create the monitor interface mon0 on the Alfa and bring it up.
# The phy index is NOT stable across boots: resolve it from wlan1.
#
# The driver stack loads on demand first (see alfa-driver.sh): loading
# it at boot kills Bluetooth on this device. With no adapter plugged in
# the loader is a no-op and this script reports the adapter as missing.
# "alfa-mon.sh stop" removes mon0 and unloads the driver stack again.
IW=/data/local/tmp/alfa-iw
DRIVER=/data/local/tmp/alfa-driver.sh
[ -x "$DRIVER" ] || DRIVER=/data/adb/modules/alfa-mt76/tools/alfa-driver.sh

if [ "$1" = "stop" ]; then
  ip link set mon0 down 2>/dev/null
  "$IW" dev mon0 del 2>/dev/null
  "$DRIVER" unload
  exit 0
fi

"$DRIVER" load

PHY=""
if [ -e /sys/class/net/wlan1/phy80211 ]; then
  PHY=$(basename "$(readlink /sys/class/net/wlan1/phy80211)")
fi
if [ -z "$PHY" ]; then
  for p in /sys/class/ieee80211/*; do
    [ "$(cat $p/macaddress 2>/dev/null)" = "00:c0:ca:b8:79:49" ] && PHY=$(basename $p)
  done
fi
if [ -z "$PHY" ]; then
  echo "Alfa adapter not found (plugged in?) - nothing to do"
  exit 1
fi
echo "Alfa phy: $PHY"
[ -d /sys/class/net/mon0 ] || $IW phy "$PHY" interface add mon0 type monitor
ip link set mon0 up
ip link show mon0
echo "Capture with: tcpdump -i mon0 -w /sdcard/Download/cap.pcap"
