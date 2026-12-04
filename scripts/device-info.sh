#!/system/bin/sh
# device-info.sh - Run on the TARGET PHONE (root shell) before building.
# Prints everything a driver build must match, and saves the phone's own
# kernel .config to /sdcard/Download/kernel.config for use as CONFIG_FILE.
echo "=== device ==="
getprop ro.product.model; getprop ro.build.display.id 2>/dev/null
echo "=== kernel release ==="
uname -a
echo "=== compiler that built this kernel (match this Clang version) ==="
cat /proc/version
echo "=== reference vermagic (from a stock module, if present) ==="
KO=$(find /vendor/lib/modules /vendor_dlkm/lib/modules /system/lib/modules \
        -name '*.ko' 2>/dev/null | head -1)
if [ -n "$KO" ]; then
  echo "stock module: $KO"
  strings "$KO" | grep '^vermagic=' | head -1
else
  echo "(no stock .ko found; the vermagic can also be read on a PC with"
  echo " modinfo on any module extracted from the firmware images)"
fi
echo "=== saving kernel config ==="
if zcat /proc/config.gz > /sdcard/Download/kernel.config 2>/dev/null; then
  echo "saved: /sdcard/Download/kernel.config"
  grep -E '^CONFIG_LOCALVERSION=' /sdcard/Download/kernel.config
else
  echo "FAILED: /proc/config.gz not available on this device."
fi
echo "=== loaded mt76 modules (after installing the module) ==="
grep '^mt76' /proc/modules || echo "(none loaded)"
