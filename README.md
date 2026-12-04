# mt76-android

**Linux mt76 USB Wi-Fi drivers for rooted Android phones, packaged as a
KernelSU module** — monitor mode, packet capture/injection and full
aircrack-ng support with USB adapters based on the MediaTek **MT7612U**
chipset (reference adapter: **Alfa AWUS036ACM**), running on the phone's
**stock kernel**.

No custom kernel, no ROM change: the drivers are compiled as external kernel
modules (`.ko`) matched exactly to the stock kernel of your firmware build,
and loaded at boot by a small KernelSU module that also stages the chip
firmware where Android's firmware loader can find it.

> The driver stack is the mainline Linux **mt76** driver (by Lorenzo
> Bianconi and contributors), compiled for Android kernels. This repo is the
> packaging, build tooling and documentation around it.

---

## How it works

Three pieces have to line up:

1. **The drivers (kernel-specific).** Six `.ko` files — `mt76`, `mt76-usb`,
   `mt76x02-lib`, `mt76x02-usb`, `mt76x2-common`, `mt76x2u` — compiled from
   the kernel source of *your exact firmware build*, using *your phone's own
   `.config`* and the same Clang version that built the stock kernel. Every
   `.ko` carries a **vermagic** string and, on kernels with
   `CONFIG_MODVERSIONS`, a CRC per kernel symbol it uses. If either does not
   match the running kernel, the kernel refuses the module. This is why
   drivers are per-build, and why this repo ships a build script instead of
   one universal binary.
2. **The firmware (chip-specific, kernel-independent).** The MT7612U needs
   `mt7662.bin` and `mt7662_rom_patch.bin` (from the `linux-firmware`
   project). Android's firmware loader only searches fixed paths, so at boot
   the module mounts a small tmpfs over `/vendor/firmware`, copies the two
   files in and labels them `firmware_file` for SELinux.
3. **The loader (KernelSU module).** `service.sh` runs at boot: stage
   firmware → `insmod` the six drivers **in dependency order** → done. The
   USB driver binds automatically whenever the adapter is plugged in, before
   or after boot.

Once loaded, the adapter appears as a normal wireless interface (usually
`wlan1`). A virtual monitor interface (`mon0`) is created on demand with
`iw` — the managed interface stays alive.

## Supported targets

| Device | Firmware build | Kernel | Status |
|---|---|---|---|
| Samsung Galaxy S25 Ultra (SM-S938B) | S938BXXUDDZJB (Android 17) | 6.6.127-android15-8 | ✅ Prebuilt drivers in `prebuilt/` |

Any other device/build works the same way **if** you can get its kernel
source and `.config` (Samsung publishes sources per build on the Samsung
Open Source Release Center; the phone itself exposes its config at
`/proc/config.gz`). Build your own drivers with `scripts/build-mt76.sh` —
see [docs/manual-build.md](docs/manual-build.md) for the full method.

## Requirements

- Root with **KernelSU** (Magisk may work; the module format is the same,
  but this repo is developed/tested on KernelSU).
- A USB Wi-Fi adapter with the **MT7612U** chipset (e.g. Alfa AWUS036ACM)
  and a USB-C OTG cable/adapter.
- For building: a Linux PC with ~50 GB free, the kernel source of your
  build, and the matching Clang toolchain.

## Quick start (prebuilt drivers available for your build)

```sh
# 1. Package the module (template + prebuilt .ko + firmware)
./scripts/package-module.sh \
    --ko prebuilt/SM-S938B_S938BXXUDDZJB/ko \
    --out mt76-android.zip

# 2. Flash mt76-android.zip in the KernelSU app and reboot.
# 3. Check the boot log:
cat /data/adb/mt76-android-boot.log     # expect: insmod ... OK (x6)

# 4. Plug the adapter in via OTG. It shows up as wlan1:
ls /sys/class/net/
```

## Quick start (build your own drivers)

```sh
# On the phone (root shell), collect what the build needs:
sh scripts/device-info.sh
#   -> prints kernel version + Clang version, saves /sdcard/Download/kernel.config

# On the PC, with the kernel source of your build extracted:
KERNEL_SRC=/path/to/kernel-source \
CONFIG_FILE=/path/to/kernel.config \
EXPECTED_VERMAGIC="6.6.127-android15-8-... (from device-info)" \
./scripts/build-mt76.sh
#   -> out/ko/*.ko, vermagic verified against EXPECTED_VERMAGIC

./scripts/package-module.sh --ko out/ko --out mt76-android.zip
```

Full step-by-step, including where to get sources and the compiler:
[docs/manual-build.md](docs/manual-build.md).

## Connecting the adapter & monitor mode

1. Plug the adapter into the phone with the OTG cable. `dmesg | grep mt76`
   should show the firmware loading and the interface registering.
2. Create the monitor interface (helper installed by the module):

   ```sh
   # root shell (Termux: sudo, see below)
   sh /data/local/tmp/mt76-mon.sh
   ip link show mon0
   ```
3. Capture:

   ```sh
   airodump-ng mon0
   ```

## Using it from Termux

Termux is the natural shell for this: the interfaces are system-wide, so
everything works from Termux with `sudo`. Termux no longer ships aircrack-ng,
so the suite is compiled once from source — full guide, including the two
PATH traps that make `airodump-ng` "disappear" after installing, in
[docs/termux.md](docs/termux.md).

```sh
sudo sh /data/adb/modules/mt76-android/tools/mt76-mon.sh   # create mon0
sudo airodump-ng mon0                                      # scan / capture
aircrack-ng -w wordlist.txt capture.cap                    # offline crack (no root needed)
```

## Repository layout

```
module/            Minimal KernelSU module template (loader only, no UI):
                   module.prop, service.sh, tools/mt76-mon.sh
firmware/          MT7612U firmware blobs (from linux-firmware)
prebuilt/          Ready-to-use .ko sets for specific builds, with BUILD-INFO
scripts/           build-mt76.sh · package-module.sh · device-info.sh
docs/              manual-build.md (full build method) · termux.md (Termux + aircrack-ng)
```

## Troubleshooting

| Symptom | Real cause | Fix |
|---|---|---|
| `invalid module format` on load | vermagic mismatch — drivers built for another kernel/build | Rebuild with the source + `.config` of *your* build |
| `disagrees about version of symbol …` | Symbol CRC mismatch — `Module.symvers`, config or compiler diverged from stock | Match source, `.config` and Clang version exactly |
| `unknown symbol in module` | Wrong load order or a missing stack member | Load in the order used by `service.sh`; keep all six `.ko` |
| Driver loads, no interface appears | Firmware not found | Check the `/vendor/firmware` tmpfs staging in the boot log; `dmesg` prints the requested firmware name |
| Worked until a phone update, then stopped | The update changed the kernel | Expected: rebuild the `.ko` for the new build (only the drivers change; everything else is reused) |
| `airodump-ng` sees no networks | Using the phone's internal Wi-Fi (no monitor mode on stock drivers) or the wrong interface | Capture on `mon0` of the USB adapter |

## Notes on porting to other chipsets

The method is not MT7612U-specific: any in-tree Linux wireless driver can be
packaged the same way (compile as `.ko` against the stock kernel, stage its
firmware, insmod in dependency order). Supporting another chipset mainly
means different kernel config options, a different `.ko` set and its
firmware files.

## License

- This repo's scripts, module template and documentation: **MIT** (see
  [LICENSE](LICENSE)).
- The mt76 drivers are part of the Linux kernel: **GPL-2.0**.
- The firmware blobs are redistributed under the `linux-firmware` license
  terms for MediaTek firmware.

## Disclaimer

For education and for security testing of networks you own or are
authorized to test. You are responsible for how you use this.
