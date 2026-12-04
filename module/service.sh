#!/system/bin/sh
# mt76-android: stage MT7612U firmware and load the mt76 driver stack at boot.
MODDIR=${0%/*}
LOG=/data/adb/mt76-android-boot.log
exec >>"$LOG" 2>&1
echo "=== mt76-android boot $(date) ==="

# 1) Firmware: the kernel firmware loader only searches fixed paths.
#    /vendor/firmware works via a small tmpfs overlay.
FWDIR=/vendor/firmware
if [ ! -f "$FWDIR/mt7662.bin" ]; then
  mountpoint -q "$FWDIR" || mount -t tmpfs -o size=8M tmpfs "$FWDIR"
  cp "$MODDIR/firmware/mt7662.bin" "$FWDIR/mt7662.bin"
  cp "$MODDIR/firmware/mt7662_rom_patch.bin" "$FWDIR/mt7662_rom_patch.bin"
  chcon u:object_r:firmware_file:s0 "$FWDIR/mt7662.bin" "$FWDIR/mt7662_rom_patch.bin"
  chmod 644 "$FWDIR/mt7662.bin" "$FWDIR/mt7662_rom_patch.bin"
fi
ls -la "$FWDIR"

# 2) Driver stack, in dependency order. Do not reorder: loading a module
#    before its dependencies fails with "unknown symbol".
for m in mt76 mt76-usb mt76x02-lib mt76x02-usb mt76x2-common mt76x2u; do
  mu=$(echo "$m" | tr '-' '_')
  if grep -q "^$mu " /proc/modules; then
    echo "$m already loaded"
  else
    insmod "$MODDIR/ko/$m.ko" && echo "insmod $m OK" || echo "insmod $m FAILED rc=$?"
  fi
done

# 3) The adapter may be plugged in later; the USB driver binds when it appears.
for i in $(seq 1 30); do
  [ -d /sys/class/net/wlan1 ] && break
  sleep 1
done
if [ -d /sys/class/net/wlan1 ]; then
  echo "wlan1 present: $(cat /sys/class/net/wlan1/address)"
else
  echo "wlan1 not present (adapter unplugged?) - driver stays armed"
fi

# 4) Stage CLI helpers and the aircrack-ng crypto library, and make sure the
#    bundled tools are executable.
cp "$MODDIR/tools/mt76-iw" /data/local/tmp/mt76-iw
cp "$MODDIR/tools/mt76-mon.sh" /data/local/tmp/mt76-mon.sh
chmod 755 /data/local/tmp/mt76-iw /data/local/tmp/mt76-mon.sh
mkdir -p /data/aw
if [ -f "$MODDIR/alpine/usr/lib/libaircrack-ce-wpa.so" ]; then
  cp -f "$MODDIR/alpine/usr/lib/libaircrack-ce-wpa.so" /data/aw/libaircrack-ce-wpa.so
  cp -f "$MODDIR/alpine/usr/lib/libaircrack-ce-wpa.so" /data/aw/awaircrack-ce-wpa.so
  chmod 644 /data/aw/libaircrack-ce-wpa.so /data/aw/awaircrack-ce-wpa.so
fi
chmod 755 "$MODDIR/bin/"* "$MODDIR/tools/"*.sh "$MODDIR/alpine/lib/ld-musl-aarch64.so.1" 2>/dev/null
echo "=== mt76-android done ==="
exit 0
