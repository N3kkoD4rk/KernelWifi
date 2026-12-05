# alfa-mt76 — MT7612U driver + WebUI panel (SM-S938B build)

KernelSU module for the Alfa AWUS036ACM (MT7612U) on the Samsung Galaxy
S25 Ultra stock kernel, with a WebUI panel (monitor mode, airodump-ng
scanning with target/client lists, targeted capture, handshake check,
deauth, pcapng conversion). The `.ko` files are vermagic-locked to the
kernel they were built for (see `ko/BUILD-INFO.txt` in the generic
module). This is the panel variant of the generic `module/` build, with
device-specific helpers (fixed adapter MAC `00:c0:ca:b8:79:49`).

## v1.6 — lazy driver loading (Bluetooth fix)

Up to v1.5 the module staged its firmware and insmodded the six-driver
mt76 stack at every boot. On the SM-S938B that killed Bluetooth: the BT
radio HAL (`vendor.bluetooth-aidl-qti`) and the Bluetooth app died by
SIGKILL every ~5 s whenever Bluetooth was turned on (no audio in
Android Auto). A module bisect isolated `alfa-mt76` as the cause, and
the boot log showed the mechanism for at least one half of it: the
tmpfs overlay mounted on `/vendor/firmware` shadowed all 131 stock
firmware files — only `mt7662.bin` and `mt7662_rom_patch.bin` remained
visible in that directory.

v1.6 therefore loads nothing at boot:

- `service.sh` only stages helpers and fixes permissions.
- `tools/alfa-driver.sh` is the single load/unload entry point:
  - `load` — no-op unless the adapter (USB `0e8d:7612`) is plugged in
    (`load force` skips the check, for diagnostics). It stages the
    firmware inside init's mount namespace (`nsenter`), binding the
    original `/vendor/firmware` aside and copying the stock files back
    into the overlay so nothing is shadowed, then insmods the stack in
    dependency order (idempotent).
  - `unload` — deletes `mon0`, unbinds the adapter from `mt76x2u` and
    rmmods the stack in reverse order (idempotent), returning the phone
    to its clean state so Bluetooth works again without a reboot.
  - `status` — driver / firmware / adapter state.
- Load is triggered from `tools/alfa-mon.sh` and from the panel backend
  (`backend/env.sh: ensure_driver`, reached via `ensure_mon`).
- Unload is triggered from `alfa-mon.sh stop` and from the panel's
  monitor-off action (`backend/monitor_off.sh`).
