# 05 · Troubleshooting

> **Guides:** [01 · Compatibility](01-compatibility.md) →
> [02 · Install](02-install.md) → [03 · Build your own drivers](03-build-drivers.md) →
> [04 · Termux](04-termux.md) → **05 · Troubleshooting**

Work from the symptom. Every entry here was reproduced on a real device.

## Module / drivers

| Symptom | Real cause | Fix |
|---|---|---|
| `invalid module format` on load | vermagic mismatch — drivers built for another kernel/build | Rebuild with the source + `.config` of *your* build ([guide 03](03-build-drivers.md)) |
| `disagrees about version of symbol …` | Symbol CRC mismatch — `Module.symvers`, config or compiler diverged from stock | Match source, `.config` and Clang version exactly |
| `unknown symbol in module` | Wrong load order or a missing stack member | Keep the `service.sh` order; keep all six `.ko` |
| Worked until a phone update, then stopped | The update changed the kernel | Expected — rebuild only the `.ko` set |
| Driver loads, no interface appears | Firmware not found | Check the `/vendor/firmware` staging in the boot log; `dmesg` prints the requested firmware name |

## Adapter / USB

| Symptom | Real cause | Fix |
|---|---|---|
| Nothing in `ls /sys/class/net`, `dumpsys usb` says `IsHostConnected: false` | The phone never entered USB host mode — the OTG link is not establishing (adapter, direction, or power) | Dongle OTG directly into the phone, adapter directly into the dongle; check the adapter's LED; try another OTG or a powered hub — the adapter is power-hungry |
| USB device visible (`lsusb` / `/sys/bus/usb/devices`) but no wireless interface | Driver not bound or firmware failed | `dmesg \| grep -i mt76`; check `/data/adb/mt76-android-boot.log` |
| Adapter's interface is `wlan0`, not `wlan1` | The internal Wi-Fi was off, so the adapter took the first free name | **Not a problem.** The module's helper finds the adapter by phy — just run it |
| An interface `wlan0mon` exists but captures nothing (RX 0 packets) | That is the *internal* radio in disguise — the vendor driver never delivers monitor frames | Capture on the USB adapter's `mon0` |

## Termux / tools

| Symptom | Real cause | Fix |
|---|---|---|
| `ifconfig` lists only 2–3 interfaces; `ip link` says Permission denied | Android hides network state from unprivileged processes | Run it with `sudo` ([guide 04, Trap #3](04-termux.md)) |
| `airodump-ng: inaccessible or not found` | The binary lives in `$PREFIX/sbin`, which is not on Termux's default PATH | [Guide 04, Trap #1](04-termux.md) |
| Tools work normally but not under `sudo` | The root shell does not inherit Termux's PATH | [Guide 04, Trap #2](04-termux.md) |
| airodump runs but lists nothing | Internal Wi-Fi (no monitor mode) or wrong interface | Use the adapter's `mon0` |
| `tmux` refuses to start **inside the Termux app**: `CANNOT LINK EXECUTABLE … library "libutf8proc.so.3" not found` — yet the file exists, and the same binary runs fine as root and from SSH shells | Seen on the reference device after a routine package upgrade; only the app's own interactive shell fails. **Status: under investigation** | Workaround: run/drive tmux from an SSH session into Termux (server + `capture-pane` work normally), or work without tmux — nothing in this project depends on it |

> [!CAUTION]
> **airmon-ng vs. the internal Wi-Fi:** `airmon-ng` cannot drive the
> vendor Wi-Fi stack (Samsung "wonder" / qca_cld3). When it warns about
> `rfkill` and asks `Found wonder with no interfaces assigned, would you
> like to assign one to it? [y/n]` — **always answer `n`**. Pushing on
> can **panic the kernel and reboot the phone**. Full explanation in
> [guide 04](04-termux.md).
