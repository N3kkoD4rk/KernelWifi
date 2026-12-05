#!/system/bin/sh
# alfa-mt76: boot-time setup ONLY.
#
# v1.6: no driver loading and no firmware staging at boot. Doing either
# at boot killed Bluetooth on this device (the tmpfs overlay on
# /vendor/firmware shadowed the stock firmware files, and the mt76 stack
# was insmodded unconditionally). The stack now loads on demand via
# tools/alfa-driver.sh - called by alfa-mon.sh and by the panel backend
# when the adapter is used - and unloads again when the session ends.
# This script only stages the CLI helpers and fixes permissions.
MODDIR=${0%/*}
LOG=/data/adb/alfa-mt76-boot.log
exec >>"$LOG" 2>&1
echo "=== alfa-mt76 boot $(date) ==="

# Stage CLI helpers and the on-demand driver loader.
cp "$MODDIR/tools/alfa-iw" /data/local/tmp/alfa-iw
cp "$MODDIR/tools/alfa-mon.sh" /data/local/tmp/alfa-mon.sh
cp "$MODDIR/tools/alfa-driver.sh" /data/local/tmp/alfa-driver.sh
chmod 755 /data/local/tmp/alfa-iw /data/local/tmp/alfa-mon.sh /data/local/tmp/alfa-driver.sh

# Stage the aircrack-ng crypto library the bundled tools expect.
mkdir -p /data/aw
if [ -f "$MODDIR/alpine/usr/lib/libaircrack-ce-wpa.so" ]; then
  cp -f "$MODDIR/alpine/usr/lib/libaircrack-ce-wpa.so" /data/aw/libaircrack-ce-wpa.so
  cp -f "$MODDIR/alpine/usr/lib/libaircrack-ce-wpa.so" /data/aw/awaircrack-ce-wpa.so
  chmod 644 /data/aw/libaircrack-ce-wpa.so /data/aw/awaircrack-ce-wpa.so
fi

chmod 755 "$MODDIR/bin/"* "$MODDIR/backend/"*.sh "$MODDIR/tools/"*.sh "$MODDIR/alpine/lib/ld-musl-aarch64.so.1" 2>/dev/null
mkdir -p /data/local/tmp/alfa-ui
echo "=== alfa-mt76 done (drivers load on demand) ==="
exit 0
