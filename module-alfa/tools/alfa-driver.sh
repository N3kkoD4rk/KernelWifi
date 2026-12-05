#!/system/bin/sh
# alfa-driver.sh - on-demand loader/unloader for the mt76x2u driver stack.
#
# Why on demand: loading this stack at boot killed Bluetooth on the
# SM-S938B (the BT radio HAL and the BT app died by SIGKILL every ~5 s
# whenever Bluetooth was turned on). Two boot-time actions were suspect:
# the unconditional insmod of the six .ko files, and the tmpfs overlay on
# /vendor/firmware, which shadowed every stock firmware file in that
# directory (the boot log showed only mt7662*.bin left in it). So now:
#   * nothing driver-related happens at boot;
#   * "load" runs only when the Alfa adapter is actually used (called by
#     alfa-mon.sh and by the panel backend via ensure_driver), and only
#     when the adapter is plugged in;
#   * the firmware overlay preserves the stock firmware (see
#     stage_firmware);
#   * "unload" (called when the session ends: alfa-mon.sh stop, panel
#     monitor off) removes mon0, unbinds the adapter and rmmods the whole
#     stack in reverse order, returning the phone to its clean state so
#     Bluetooth works again without a reboot.
#
# Usage: alfa-driver.sh load|load force|unload|status
#   "load" without an adapter plugged in is a no-op (exit 0) unless
#   "force" is given; "force" exists for diagnostics (exercise the
#   insmod/rmmod cycle and Bluetooth coexistence with no hardware).
MODDIR=/data/adb/modules/alfa-mt76
KODIR=$MODDIR/ko
STACK="mt76 mt76-usb mt76x02-lib mt76x02-usb mt76x2-common mt76x2u"
FWSTAGE=/data/local/tmp/.alfa-fw-stage.sh
STOCK=/data/local/tmp/.fwstock

log() { echo "alfa-driver: $*"; }
uname_of() { echo "$1" | tr '-' '_'; }
is_loaded() { grep -q "^$(uname_of "$1") " /proc/modules; }

any_loaded() {
  for m in $STACK; do
    is_loaded "$m" && return 0
  done
  return 1
}

adapter_present() {
  # Alfa AWUS036ACM (MT7612U): USB 0e8d:7612.
  for d in /sys/bus/usb/devices/*; do
    [ -f "$d/idVendor" ] || continue
    if [ "$(cat "$d/idVendor" 2>/dev/null)" = "0e8d" ] &&
       [ "$(cat "$d/idProduct" 2>/dev/null)" = "7612" ]; then
      return 0
    fi
  done
  # Fallback: wlan1 can only be the Alfa on this phone (internal Wi-Fi
  # is wlan0), so its presence also means the adapter is here.
  [ -d /sys/class/net/wlan1 ]
}

stage_firmware() {
  # The kernel firmware loader resolves /vendor/firmware in init's mount
  # namespace, not in the caller's, so the staging script must run there
  # (nsenter). The overlay must NOT shadow the stock firmware.
  #
  # Why plain copies instead of a bind mount: an earlier version bound
  # /vendor/firmware aside to $STOCK and copied back from the bind after
  # mounting the tmpfs. That does not work on this phone — /vendor is a
  # shared mount, so the tmpfs mounted over /vendor/firmware propagates
  # onto the bind as well, and the "stock" source shows the same empty
  # overlay (the staged directory ended up holding only the two MT7612U
  # files while every stock file was hidden). So: copy the stock files
  # to a plain directory on /data first, mount the overlay, copy them
  # back from there, add the MT7612U firmware, and restore the original
  # SELinux label (vendor_firmware_file) on everything. Any failure
  # rolls the overlay back so the stock firmware is never left hidden.
  cat > "$FWSTAGE" <<'EOF'
#!/system/bin/sh
FW=/vendor/firmware
MODDIR=/data/adb/modules/alfa-mt76
STOCK=/data/local/tmp/.fwstock
[ -f "$FW/mt7662.bin" ] && exit 0
# Clear any mount a previous interrupted staging stacked on $STOCK,
# then use it as a plain directory of real file copies.
i=0
while mountpoint -q "$STOCK" && [ $i -lt 4 ]; do
  umount "$STOCK" || break
  i=$((i+1))
done
rm -rf "$STOCK"
mkdir -p "$STOCK" || exit 1
nstock=0
for f in "$FW"/*; do
  # -L as well as -e: wlanmdsp.otaupdate is a symlink whose target may
  # not exist yet; the link itself must be copied faithfully.
  [ -e "$f" ] || [ -L "$f" ] || continue
  cp -a "$f" "$STOCK/" || { rm -rf "$STOCK"; exit 1; }
  nstock=$((nstock+1))
done
# Refuse to overlay on an empty or partial copy of the stock firmware.
[ "$nstock" -gt 10 ] || { rm -rf "$STOCK"; exit 1; }
mount -t tmpfs -o size=48M tmpfs "$FW" || { rm -rf "$STOCK"; exit 1; }
fail() { umount "$FW"; rm -rf "$STOCK"; exit 1; }
for f in "$STOCK"/*; do [ -e "$f" ] || [ -L "$f" ] || continue; cp -a "$f" "$FW/" || fail; done
cp "$MODDIR/firmware/mt7662.bin" "$FW/mt7662.bin" || fail
cp "$MODDIR/firmware/mt7662_rom_patch.bin" "$FW/mt7662_rom_patch.bin" || fail
# Verify the staged view: every stock entry plus the two MT7612U files.
nstaged=$(ls "$FW" | wc -l)
[ "$nstaged" -eq $((nstock+2)) ] || fail
chcon -R u:object_r:vendor_firmware_file:s0 "$FW" 2>/dev/null
chmod 644 "$FW/mt7662.bin" "$FW/mt7662_rom_patch.bin"
rm -rf "$STOCK"
exit 0
EOF
  chmod 755 "$FWSTAGE"
  if [ "$(readlink /proc/self/ns/mnt)" = "$(readlink /proc/1/ns/mnt)" ]; then
    sh "$FWSTAGE"
  else
    nsenter -t 1 -m -- sh "$FWSTAGE"
  fi
}

do_load() {
  if [ "$1" != "force" ] && ! adapter_present; then
    log "adapter not plugged in; nothing loaded"
    return 0
  fi
  stage_firmware || { log "firmware staging FAILED"; return 1; }
  for m in $STACK; do
    if is_loaded "$m"; then
      log "$m already loaded"
    else
      insmod "$KODIR/$m.ko" && log "insmod $m OK" || { log "insmod $m FAILED"; return 1; }
    fi
  done
  for i in 1 2 3 4 5 6 7 8 9 10; do
    [ -d /sys/class/net/wlan1 ] && break
    sleep 1
  done
  if [ -d /sys/class/net/wlan1 ]; then
    log "adapter present: $(cat /sys/class/net/wlan1/address 2>/dev/null)"
  else
    log "stack loaded (adapter binds when plugged in)"
  fi
  return 0
}

do_unload() {
  # Remove the monitor interface first so nothing holds the phy.
  if [ -d /sys/class/net/mon0 ]; then
    ip link set mon0 down 2>/dev/null
    "$MODDIR/bin/iw" dev mon0 del 2>/dev/null
  fi
  ip link set wlan1 down 2>/dev/null
  # Unbind the USB device from mt76x2u, otherwise rmmod reports it busy.
  for d in /sys/bus/usb/drivers/mt76x2u/*; do
    [ -L "$d" ] || continue
    dev=$(basename "$d")
    case "$dev" in
      *:*.*) echo "$dev" > /sys/bus/usb/drivers/mt76x2u/unbind 2>/dev/null ;;
    esac
  done
  # rmmod in reverse load order; skip whatever is not loaded. Use the
  # underscore form: /proc/modules lists mt76x2_common etc. and toybox
  # rmmod does not translate '-' to '_' for delete_module, so the
  # hyphenated names fail with "No such file or directory".
  for m in mt76x2u mt76x2-common mt76x02-usb mt76x02-lib mt76-usb mt76; do
    if is_loaded "$m"; then
      rmmod "$(uname_of "$m")" && log "rmmod $m OK" || log "rmmod $m FAILED (busy?)"
    fi
  done
  if any_loaded; then
    log "unload incomplete"
    return 1
  fi
  log "driver stack unloaded"
  return 0
}

do_status() {
  is_loaded mt76x2u && echo "driver=loaded" || echo "driver=unloaded"
  if [ "$(readlink /proc/self/ns/mnt)" = "$(readlink /proc/1/ns/mnt)" ]; then
    [ -f /vendor/firmware/mt7662.bin ] && echo "firmware=staged" || echo "firmware=unstaged"
  else
    nsenter -t 1 -m -- test -f /vendor/firmware/mt7662.bin &&
      echo "firmware=staged" || echo "firmware=unstaged"
  fi
  adapter_present && echo "adapter=present" || echo "adapter=absent"
}

case "$1" in
  load)   do_load "$2" ;;
  unload) do_unload ;;
  status) do_status ;;
  *) echo "usage: $0 load|load force|unload|status" >&2; exit 2 ;;
esac
