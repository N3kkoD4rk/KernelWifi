# 03 · Build your own drivers — the full manual method

> **Guides:** [01 · Compatibility](01-compatibility.md) →
> [02 · Install](02-install.md) → **03 · Build your own drivers** →
> [04 · Termux](04-termux.md) → [05 · Troubleshooting](05-troubleshooting.md)

`scripts/build-mt76.sh` automates exactly these steps. Doing it by hand once
is the best way to understand what can go wrong; both routes are equivalent.

**The one rule:** a `.ko` loads only on the kernel it was built for. Three
things must match the phone's stock kernel *exactly*:

1. The kernel **source** of that firmware build.
2. The phone's own **`.config`**.
3. The **Clang version** that built the stock kernel.

If any of the three is off, you get a vermagic mismatch (module refused
outright) or symbol CRC mismatches (`disagrees about version of symbol`).

---

## Step 0 — Identify the target kernel (on the phone)

Run `scripts/device-info.sh` in a root shell, or by hand:

```sh
uname -a
cat /proc/version        # note the Clang version string
zcat /proc/config.gz > /sdcard/Download/kernel.config
```

Also get a reference **vermagic** from any stock module (on a PC:
`modinfo some-stock.ko | grep vermagic`). Example from the reference build:

```
6.6.127-android15-8-p87b1ce1-abogkiS938BXXUDDZJB-4k SMP preempt mod_unload modversions aarch64
```

## Step 1 — Get the exact kernel source

- **Samsung:** the [Samsung Open Source Release Center](https://opensource.samsung.com)
  publishes a source package per model + build. Step by step:
  1. Note your exact model and build (Settings → About phone → Software
     information), e.g. `SM-S938B` / `S938BXXUDDZJB`.
  2. On opensource.samsung.com, search the model number and open its page.
  3. In the firmware list, find the row whose version matches your build
     string and download the source package (it can take a while to appear
     after a firmware release; if your build is not listed yet, the drivers
     cannot be built for it yet — there is no workaround, the source must
     match).
  4. Extract it. It contains the kernel tree (or the vendor part of it) plus
     a README with the vendor's own build instructions — read that README,
     it states the expected base kernel and compiler.
- Recent Galaxy kernels are **GKI** (Generic Kernel Image): a Google common
  kernel base (here the `android15-6.6` branch of
  `android.googlesource.com/kernel/common`) plus the vendor's configuration
  and modules. The Samsung package tells you which base it expects.
- A "similar" kernel is not enough: different source ⇒ different symbol CRCs.

## Step 2 — Use the phone's own `.config`

Copy the `kernel.config` from step 0 as `.config` in the kernel tree. It
carries `CONFIG_MODVERSIONS`, the `CONFIG_LOCALVERSION` that produces the
build suffix in the vermagic, and which parts are built-in (`=y`) vs modules
(`=m`). Don't hand-edit it beyond step 4 — changing options that affect
exported symbols changes their CRCs.

## Step 3 — The right compiler

Android kernels are built with **Clang/LLVM**, never GCC, and the major
version must match `/proc/version` from step 0.

- Get the matching AOSP prebuilt from
  `android.googlesource.com/platform/prebuilts/clang/host/linux-x86`
  (each `clang-rXXXXXX` folder states its version).
- GKI trees may use their own build system (Kleaf/Bazel); the Samsung package
  documents its flow. The classic `make ARCH=arm64 LLVM=1` flow below works
  for the module build.
- Sanity check: `clang --version` should print the same version as the
  phone's `/proc/version`.

## Step 4 — Enable mt76 as modules, generate `Module.symvers`

```sh
cd /path/to/kernel-source
cp /path/to/kernel.config .config

./scripts/config --module MT76_CORE --module MT76_USB \
  --module MT76x02_LIB --module MT76x02_USB \
  --module MT76x2_COMMON --module MT76x2U
make ARCH=arm64 LLVM=1 olddefconfig
```

Notes:

- Dependencies (`CFG80211`, `MAC80211`, USB) are built into stock Samsung
  kernels (`=y`). That's fine — the `.ko` link against their exported
  symbols. Don't switch them to `=m`.
- If `olddefconfig` drops an mt76 option, a dependency is missing:
  check `grep -E 'CONFIG_(CFG80211|MAC80211|USB)=' .config`.
- Enabling only these options does not change the base kernel's symbol CRCs.

Then build the base kernel once, which generates `Module.symvers` (the CRC
table every module links against). This is the slow step:

```sh
make ARCH=arm64 LLVM=1 -j"$(nproc)"
```

## Step 5 — Compile just the mt76 subtree

```sh
make ARCH=arm64 LLVM=1 -j"$(nproc)" M=drivers/net/wireless/mediatek/mt76 modules
```

Produces:

```
drivers/net/wireless/mediatek/mt76/mt76.ko
drivers/net/wireless/mediatek/mt76/mt76-usb.ko
drivers/net/wireless/mediatek/mt76/mt76x02-lib.ko
drivers/net/wireless/mediatek/mt76/mt76x02-usb.ko
drivers/net/wireless/mediatek/mt76/mt76x2-common.ko
drivers/net/wireless/mediatek/mt76/mt76x2u.ko
```

## Step 6 — The acid test: vermagic

```sh
modinfo drivers/net/wireless/mediatek/mt76/mt76x2u.ko | grep vermagic
```

The output must be **identical, character for character**, to the reference
from step 0. If it differs, do not package anything — the phone will refuse
the modules. Usual causes: wrong `.config` (`CONFIG_LOCALVERSION`), wrong
source drop, wrong Clang.

## Step 7 — Firmware

The firmware is **not** compiled. From the `linux-firmware` project take:

```
mediatek/mt7662.bin
mediatek/mt7662_rom_patch.bin
```

They live in this repo under `firmware/` with the exact names the driver
requests. Same files for every kernel — the chip doesn't change.

## Step 8 — Package and test

```sh
./scripts/package-module.sh --ko /path/to/ko-dir --out mt76-android.zip
```

Flash the zip in KernelSU, reboot, and verify:

```sh
cat /data/adb/mt76-android-boot.log     # six "insmod ... OK"
lsmod | grep mt76
# plug the adapter in:
dmesg | grep -i mt76                    # firmware load + interface up
sh /data/local/tmp/mt76-mon.sh          # create mon0
airodump-ng mon0                        # live networks = success
```

## What carries over between kernels

Only the `.ko` set is rebuilt per kernel. The module template, the firmware,
the packaging script and all tooling in this repo are kernel-independent —
when a phone update changes the kernel, redo steps 0–6 and repackage.

---
Built your drivers? Package and flash them with [02 · Install](02-install.md).
