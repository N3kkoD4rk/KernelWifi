# Firmware

MT7612U firmware blobs, taken from the **linux-firmware** project
(`mediatek/` directory):

- `mt7662.bin`
- `mt7662_rom_patch.bin`

These are the exact filenames the mt76x2u driver requests at probe time.
They are chipset firmware — identical for every kernel and device — and are
redistributed under the linux-firmware license terms for MediaTek firmware.

At boot, the module copies them onto a tmpfs mounted at `/vendor/firmware`
(see `module/service.sh`), because Android's firmware loader only searches
fixed paths and the stock `/vendor` partition is read-only.
