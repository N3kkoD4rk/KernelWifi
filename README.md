<div align="center">

# KernelWifi

**USB Wi-Fi monitor mode for rooted Android — sniffing, packet capture and
injection, plus aircrack-ng, on the stock kernel.**

![License](https://img.shields.io/badge/license-MIT-blue.svg)
![Platform](https://img.shields.io/badge/platform-Android%20%7C%20KernelSU-green)
![Builds](https://img.shields.io/badge/compiled%20builds-2%20devices-lightgrey)

</div>

Turn a USB Wi-Fi adapter into a full monitor-mode capture device on a
rooted Android phone — **no custom kernel, no ROM change**. Two devices
are supported today: the **Samsung Galaxy S25 Ultra** with MediaTek
**MT7612U** adapters (reference adapter: **Alfa AWUS036ACM**), and the
**TECNO Spark 20 Pro (KJ6)** with Atheros **AR9271** adapters. The exact
firmware builds are in the table below — a driver set loads only
on its own row's kernel. The packaging method is chipset-agnostic, so more
ports are possible.

## 🛠 Kernels compiled by me

Every driver set below was compiled by me against that phone's own stock
kernel — a set loads only on its exact build:

| # | Device | Firmware build | Kernel | Driver stack | Status | Releases |
|---|---|---|---|---|---|---|
| 1 | Samsung Galaxy S25 Ultra (SM-S938B) | S938BXXUDDZJB (Android 17) | 6.6.127-android15-8 | mt76 — MT7612U (Alfa AWUS036ACM) | ✅ Working — verified with the real adapter, monitor mode + capture | [Alfa MT76 1.6](https://github.com/N3kkoD4rk/KernelWifi/releases/tag/termux-tools-v1.1) · [Termux Tools 1.0](https://github.com/N3kkoD4rk/KernelWifi/releases/tag/termux-tools-v1.0) · [MT76 Android 1.5](https://github.com/N3kkoD4rk/KernelWifi/releases/tag/v1.5) |
| 2 | TECNO Spark 20 Pro (KJ6) | KJ6-H897IL-U-OPPJ-PJ-250915V264 (Android 13) | 5.10.226-android12-9-00047-g4968e29b7f92-ab12786767 | ath9k_htc — AR9271 (TP-Link TL-WN422G / TL-WN722N) | ⚠️ Modules load — real-antenna test still pending | [ath9k_htc 1.3](https://github.com/N3kkoD4rk/KernelWifi/releases/tag/tecno-kj6-v1.3) |

The drivers are the mainline Linux **mt76** stack, compiled as external
kernel modules (`.ko`) matched exactly to the phone's stock kernel, and
loaded at boot by a KernelSU module that also stages the chip firmware and
bundles `iw` + the **aircrack-ng** suite.

![Warning: never run airmon-ng on the internal Wi-Fi — rfkill / "assign wonder?" prompt: always answer n, otherwise kernel panic](docs/images/warning-airmon-ng.png)

> [!CAUTION]
> **Never run `airmon-ng` against the phone's internal Wi-Fi.** It cannot
> drive the vendor Wi-Fi stack (Samsung "wonder" / qca_cld3). It will
> warn `Your kernel supports rfkill but you don't have rfkill installed`
> and ask `Found wonder with no interfaces assigned, would you like to
> assign one to it? [y/n]` — **always answer `n`**. Installing `rfkill`
> does not help; pushing on can **panic the kernel and reboot the
> phone**. Monitor mode is for the USB adapter only, via the module's
> helper. Full explanation: [guide 04 · Termux](docs/04-termux.md).

---

## 📑 Contents

- [Kernels compiled by me](#-kernels-compiled-by-me)
- [Guides — the guided path](#-guides--the-guided-path)
- [How it works](#-how-it-works)
- [Path A — your kernel matches: just install](#-path-a--your-kernel-matches-just-install)
- [Path B — any other kernel: build your drivers](#-path-b--any-other-kernel-build-your-drivers)
- [Tecno KJ6 (Spark 20 Pro) — ath9k_htc port](#-tecno-kj6-spark-20-pro--ath9k_htc-port)
- [Proof it works](#-proof-it-works)
- [Connecting the adapter & capturing](#-connecting-the-adapter--capturing)
- [Termux](#-termux)
- [Troubleshooting](#-troubleshooting)
- [Repository layout](#-repository-layout)
- [Porting to other chipsets](#-porting-to-other-chipsets)
- [License](#-license)

---

## 📚 Guides — the guided path

New here? Follow the guides **in order**; each one ends where the next
begins.

1. **[Compatibility](docs/01-compatibility.md)** — check in 2 minutes
   whether the ready-made drivers can load on your phone at all, and
   which path is yours.
2. **[Install](docs/02-install.md)** — flash the module, reboot, plug
   the adapter in, create `mon0`, first capture.
3. **[Build your own drivers](docs/03-build-drivers.md)** — your kernel
   does not match? Compile the same drivers against it, step by step.
4. **[Termux](docs/04-termux.md)** — aircrack-ng in Termux, the PATH
   traps, and day-to-day capturing.
5. **[Troubleshooting](docs/05-troubleshooting.md)** — every symptom we
   have reproduced, by real cause: OTG that never enumerates, the
   `wlan0`-instead-of-`wlan1` case, the airmon-ng kernel-panic trap…

---

## ⚙️ How it works

Three pieces have to line up:

1. **The drivers (kernel-specific).** Six `.ko` files — `mt76`, `mt76-usb`,
   `mt76x02-lib`, `mt76x02-usb`, `mt76x2-common`, `mt76x2u` — compiled from
   the kernel source of *your exact firmware build*, with *your phone's own
   `.config`* and the same Clang version that built the stock kernel. Every
   `.ko` carries a **vermagic** string and, on kernels with
   `CONFIG_MODVERSIONS`, a CRC per kernel symbol it uses. If either does not
   match the running kernel, the kernel refuses the module. That is why the
   drivers are per-build — and why this repo ships both a ready set for one
   build and a build script for all the others.
2. **The firmware (chip-specific, kernel-independent).** The MT7612U needs
   `mt7662.bin` + `mt7662_rom_patch.bin` (from `linux-firmware`). Android's
   firmware loader only searches fixed paths, so at boot the module mounts
   a small tmpfs over `/vendor/firmware`, copies the files in and labels
   them `firmware_file` for SELinux.
3. **The loader (KernelSU module).** `service.sh` at boot: stage firmware →
   `insmod` the six drivers **in dependency order** → stage the CLI tools.
   The USB driver binds automatically whenever the adapter is plugged in,
   before or after boot.

Once loaded, the adapter appears as a normal wireless interface — usually
`wlan1`, or `wlan0` if the internal Wi-Fi is off and the name is free;
the module's helper finds it by phy either way. A virtual monitor
interface (`mon0`) is created on demand — the managed interface stays
alive.

**Requirements:** root with **KernelSU** — a **temporary, per-boot root
is enough**: the reference device (Galaxy S25 Ultra) runs exactly that,
and the module, the drivers and monitor mode all work the same. Plus an
MT7612U USB adapter and a USB-C OTG cable.

---

## 📦 Path A — your kernel matches: just install

Ready-made drivers exist for exactly the two devices in the **Kernels
compiled by me** table at the top — and only for those exact builds. The
Samsung set ships as the module in this repo; the Tecno set ships as the
Magisk module on its own release.

> Root: the Samsung runs a **temporary KernelSU root** (started per boot)
> and the Tecno runs **Magisk** — nothing in this project requires a
> permanent root install.

**Check yours first** — the drivers load only if your phone matches a row
exactly, build and kernel (for the Samsung, see `module/ko/BUILD-INFO.txt`).
On the phone, in a root shell:

```sh
sh scripts/device-info.sh        # prints kernel, compiler and vermagic
```

If yours is the Samsung, either grab the ready-made zip from the
[**Releases**](https://github.com/N3kkoD4rk/KernelWifi/releases) page, or
package it yourself. If yours is the Tecno, grab the Magisk module from the
[**tecno-kj6-v1.3 release**](https://github.com/N3kkoD4rk/KernelWifi/releases/tag/tecno-kj6-v1.3)
instead and follow the Tecno section below:

```sh
./scripts/package-module.sh --out mt76-android.zip
```

Flash the zip in the **KernelSU** app → reboot → verify:

```sh
cat /data/adb/mt76-android-boot.log     # expect six "insmod ... OK"
lsmod | grep mt76
```

---

## 🔨 Path B — any other kernel: build your drivers

Same module, your own `.ko` set. You need your build's kernel source and
your phone's `.config`:

```sh
# 1. On the phone (root): collect kernel version, Clang version, .config
sh scripts/device-info.sh

# 2. On a Linux PC, with the kernel source of YOUR build extracted:
KERNEL_SRC=/path/to/kernel-source \
CONFIG_FILE=/path/to/kernel.config \
EXPECTED_VERMAGIC="<vermagic printed by device-info>" \
./scripts/build-mt76.sh
#    -> out/ko/*.ko, vermagic verified

# 3. Package the module with your drivers and flash it:
./scripts/package-module.sh --ko out/ko --out mt76-android.zip
```

📖 **Full step-by-step** — where to download the kernel source for your
build, picking the right compiler, generating `Module.symvers`, the
vermagic acid test: **[docs/03-build-drivers.md](docs/03-build-drivers.md)**.

---

## 📱 Tecno KJ6 (Spark 20 Pro) — ath9k_htc port

Second device ported: the **TECNO Spark 20 Pro (KJ6)**, MediaTek MT6789,
stock Android 13 — build `KJ6-H897IL-U-OPPJ-PJ-250915V264`, kernel
`5.10.226-android12-9-00047-g4968e29b7f92-ab12786767`.

For the USB **Atheros AR9271** (`0cf3:1006` — e.g. TP-Link TL-WN422G /
TL-WN722N) I built the mainline **ath9k_htc** stack as modules (`ath`,
`ath9k_hw`, `ath9k_common`, `ath9k_htc`). This phone loads its own
Transsion-built cfg80211/mac80211 from the vendor_boot ramdisk at boot, with
different symbol CRCs than a Google-tree build — so the ath chain is
compiled against the phone's own stack, and all four modules load cleanly
on the stock kernel:

![ath9k_htc modules loaded on the Tecno KJ6](docs/images/kj6-ath9k-loaded.jpg)

**Download:** the ready-made Magisk module is on the [**tecno-kj6-v1.3 release**](https://github.com/N3kkoD4rk/KernelWifi/releases/tag/tecno-kj6-v1.3).

> [!WARNING]
> **Not yet tested with a real antenna.** The drivers load (photo above),
> but the tester did not have a direct OTG adapter — connected through a
> USB hub the phone never enumerated the adapter, so monitor mode and
> capture are still **unverified** on this device. The release asset is a
> Magisk module: install, reboot, then run `kwifi.sh start`. Full porting story — every problem and its fix: [guide 06](docs/06-tecno-kj6-port.md).

## ✅ Proof it works

The reference setup in the flesh — Galaxy S25 Ultra, the Alfa
AWUS036ACM on a USB-C OTG adapter, mid-scan:

![The reference setup: phone + Alfa adapter, scanning](docs/images/proof-setup.jpg)

Real `airodump-ng` output on `mon0`, captured on the reference device
(Galaxy S25 Ultra, temporary KernelSU root, Alfa AWUS036ACM). BSSIDs and
network names are partially blurred for privacy — everything else is
exactly what the terminal showed: 15 networks heard, WPA2/WPA3/OPN,
clients associated.

![airodump-ng scanning on mon0](docs/images/proof-scan.png)

A targeted capture locked onto channel 6, `WPA handshake:` notice in
the header — on this driver that notice only stays put thanks to
`--ignore-negative-one` ([guide 05](docs/05-troubleshooting.md)
tells the whole story):

![Targeted capture with a captured WPA handshake](docs/images/proof-handshake.jpg)

More captures — the adapter's interfaces and the monitor interface
already receiving packets — are in
[guide 04](docs/04-termux.md#6-what-working-output-looks-like).

## 📡 Connecting the adapter & capturing

```sh
# Plug the adapter in via OTG (before or after boot — both work).
dmesg | grep -i mt76                 # firmware load + interface registering
ls /sys/class/net/                   # adapter shows up (wlan1 — or wlan0
                                     # if the internal Wi-Fi is off)

# Create the monitor interface (helper installed by the module —
# it resolves the adapter's phy for you):
sh /data/local/tmp/mt76-mon.sh

# Capture:
airodump-ng mon0
```

**One-word shortcut:** [`scripts/setup-termux.sh`](scripts/setup-termux.sh)
installs `scan` and `deauth` shell functions into your Termux rc file. From then on:

```sh
scan                 # create mon0 if needed, scan everything
scan -d <BSSID>      # targeted capture: auto-detects channel + ESSID,
                     # saves <ESSID>-01.cap in the current directory
deauth -d <BSSID>              # 20-packet deauth burst against the whole AP
deauth -d <BSSID> -c <CLIENT>  # 20-packet deauth burst against one client
```

`deauth` is built to run alongside a capture: open a second session in the
same Termux (swipe in from the left edge → NEW SESSION) and fire it there —
it reuses the running capture's channel and never kills a capture of the
same target.

---

## 📱 Termux

Everything works from **Termux** with `sudo` — the interfaces are
system-wide. Termux no longer ships aircrack-ng, so the suite is compiled
once from source; the module also bundles a ready copy (`bin/`).

📖 **[docs/04-termux.md](docs/04-termux.md)** — installing aircrack-ng in Termux,
the PATH traps that make `airodump-ng` "disappear", and day-to-day
usage:

```sh
sudo sh /data/adb/modules/mt76-android/tools/mt76-mon.sh   # create mon0
sudo airodump-ng mon0                                      # scan / capture
aircrack-ng -w wordlist.txt capture.cap                    # offline crack
```

---

## 🩺 Troubleshooting

| Symptom | Real cause | Fix |
|---|---|---|
| `invalid module format` on load | vermagic mismatch — drivers built for another kernel/build | Rebuild with the source + `.config` of *your* build |
| `disagrees about version of symbol …` | Symbol CRC mismatch — `Module.symvers`, config or compiler diverged from stock | Match source, `.config` and Clang version exactly |
| `unknown symbol in module` | Wrong load order or a missing stack member | Keep the `service.sh` order; keep all six `.ko` |
| Driver loads, no interface appears | Firmware not found | Check the `/vendor/firmware` staging in the boot log; `dmesg` prints the requested firmware name |
| Worked until a phone update, then stopped | The update changed the kernel | Expected: rebuild only the `.ko` set (Path B) — everything else is reused |
| `airodump-ng` sees no networks | Phone's internal Wi-Fi (no monitor mode on stock drivers) or wrong interface | Capture on the adapter's `mon0` |

📖 The full symptom-by-symptom list — OTG enumeration, the
`wlan0`-instead-of-`wlan1` case, the airmon-ng trap — lives in
[docs/05-troubleshooting.md](docs/05-troubleshooting.md).

---

## 🗂 Repository layout

```
module/            The complete KernelSU module (no web UI — terminal-first):
                   module.prop · service.sh · ko/ (drivers, reference build)
                   firmware/ · bin/ (iw + aircrack-ng) · alpine/ (musl userland
                   the bundled tools run on) · tools/ (mt76-iw, mt76-mon.sh)
scripts/           build-mt76.sh · package-module.sh · device-info.sh · setup-termux.sh
docs/              The guided path: 01-compatibility · 02-install ·
                   03-build-drivers · 04-termux · 05-troubleshooting
```

## 🔌 Porting to other chipsets

The method is not MT7612U-specific: any in-tree Linux wireless driver can
be packaged the same way — compile as `.ko` against the stock kernel, stage
its firmware, insmod in dependency order. Another chipset mainly means
different kernel config options, a different `.ko` set and its firmware.

## 📜 License

- Scripts, module packaging and documentation in this repo: **MIT**
  (see [LICENSE](LICENSE)).
- The mt76 drivers are part of the Linux kernel: **GPL-2.0**.
- The firmware blobs are redistributed under the `linux-firmware` license
  terms for MediaTek firmware.

> For education and security testing of networks you own or are authorized
> to test. You are responsible for how you use this.
