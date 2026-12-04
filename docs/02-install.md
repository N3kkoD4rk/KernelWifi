# 02 · Install — flash the module and capture

> **Guides:** [01 · Compatibility](01-compatibility.md) → **02 · Install** →
> [03 · Build your own drivers](03-build-drivers.md) →
> [04 · Termux](04-termux.md) → [05 · Troubleshooting](05-troubleshooting.md)

**Requirements:** a rooted phone with **KernelSU** (a temporary,
per-boot root is fine — the reference device uses exactly that), an
MT7612U USB adapter, and a USB-C OTG adapter/cable. Your kernel must
match the drivers you are about to flash — check
[01 · Compatibility](01-compatibility.md) first.

## 1. Get the module zip

Either download the ready-made zip from the
[Releases](https://github.com/N3kkoD4rk/android-usb-wifi-monitor/releases)
page, or package it yourself from this repo:

```sh
./scripts/package-module.sh --out mt76-android.zip
# With your own drivers (guide 03): ./scripts/package-module.sh --ko out/ko --out mt76-android.zip
```

## 2. Flash and reboot

Flash the zip in the **KernelSU** app (Modules → install from storage),
then **reboot**. At boot the module stages the firmware and loads the six
drivers in dependency order.

Verify in a root shell:

```sh
cat /data/adb/mt76-android-boot.log    # expect six "insmod … OK" lines
lsmod | grep mt76                      # mt76, mt76_usb, mt76x02_lib, …
```

## 3. Plug the adapter in

Use the OTG adapter — the phone must enter USB **host mode**. The driver
binds automatically whenever the adapter is plugged in, before or after
boot; the firmware loads from the staged copy. Check:

```sh
dmesg | grep -i mt76        # firmware load + "phy" registering
ls /sys/class/net/          # the adapter's interface appears
```

**About the interface name:** the adapter takes the first free wireless
name — usually `wlan1`, but if the phone's internal Wi-Fi is off it may
take **`wlan0`** instead. That is normal and harmless; what identifies
your adapter is its *phy* (and its MAC), not the name. The module's
helper resolves the phy for you, so you do not need to care.

No interface at all? The phone has not seen the adapter — that is an
OTG/power problem, not a driver problem. See
[05 · Troubleshooting](05-troubleshooting.md).

## 4. Create the monitor interface and capture

```sh
# The module's helper finds the adapter's phy and creates mon0:
sh /data/local/tmp/mt76-mon.sh
# (from Termux: sudo sh /data/adb/modules/mt76-android/tools/mt76-mon.sh)

iw dev                  # mon0, type monitor
airodump-ng mon0        # scan — the list fills with the networks around you
```

The managed interface stays alive next to `mon0`. For targeted captures,
handshake workflows and Termux usage, continue with
[04 · Termux](04-termux.md).

---
Next: [04 · Termux](04-termux.md) — or [03 · Build your own drivers](03-build-drivers.md) if your kernel did not match.
