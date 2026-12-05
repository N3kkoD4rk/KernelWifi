# 06 · Porting to the TECNO Spark 20 Pro (KJ6) — problems I hit and how I solved them

This is the full story of the ath9k_htc port to the Tecno KJ6: every problem
that blocked it, what actually caused it, and the fix. It is written for
anyone porting external Wi-Fi drivers to a Transsion phone (Tecno / Infinix /
itel) — the traps are the vendor's, not the chipset's.

**Target device**

| | |
|---|---|
| Device | TECNO Spark 20 Pro (**KJ6**), MediaTek MT6789 |
| Firmware build | `KJ6-H897IL-U-OPPJ-PJ-250915V264` (Android 13) |
| Kernel | `5.10.226-android12-9-00047-g4968e29b7f92-ab12786767` (Google GKI, Clang 12.0.5 r416183b) |
| Goal | Mainline **ath9k_htc** for USB Atheros AR9271 (`0cf3:1006`, TP-Link TL-WN422G) as loadable modules |

---

## Problem 1 — The kernel config says there is no Wi-Fi stack. There is.

The phone's own kernel `.config` states:

```
# CONFIG_CFG80211 is not set
```

So I built the whole stack myself — cfg80211, mac80211 and the ath chain —
matched to the kernel. Every build loaded its own cfg80211/mac80211 and then
died on the first real driver:

```
insmod ath.ko → Invalid argument
ath: disagrees about version of symbol ieee80211_get_channel_khz
ath: Unknown symbol ieee80211_get_channel_khz (err -22)
ath: disagrees about version of symbol freq_reg_info
ath: Unknown symbol wiphy_apply_custom_regulatory (err -22)
```

Three full builds (v1.0, v1.1, v1.2) failed with the *same* signature. Each
build was internally consistent — its modules agreed with each other — and
each was rejected anyway. That repetition was the clue: **the kernel was not
comparing my modules against my stack. It was comparing them against a stack
that was already loaded.**

Reality, confirmed on the device: at ~85 s of uptime, before anything of mine
runs, `cfg80211` and `mac80211` are **already in `/proc/modules`**, in use by
`wlan_drv_gen4m_6789` — MediaTek's Wi-Fi driver. Transsion builds its own
wireless stack as modules and loads it at boot, whatever the `.config` says.

**Fix:** don't trust the `.config` for the wireless stack. Check
`/proc/modules` on the real device first.

## Problem 2 — The provider modules are nowhere on the filesystem

`find` across `/vendor`, `/vendor_dlkm`, `/system` and `/system_dlkm` found
~200 `.ko` files per partition — and no `cfg80211.ko`, no `mac80211.ko`,
anywhere. Yet they are loaded every boot.

They live in the **vendor_boot ramdisk** (header v4, LZ4-framed cpio):
`lib/modules/cfg80211.ko` and `lib/modules/mac80211.ko`, loaded by first-stage
init before any partition is mounted — which is why no mounted filesystem
shows them.

**Fix:** pull `vendor_boot.img` from the device, unpack the ramdisk
(`lz4 -d` → `cpio -idm`), and take the stack from `lib/modules/`.

## Problem 3 — vermagic is not the gate on this kernel. Symbol CRCs are.

The phone's own `wlan_drv_gen4m_6789.ko` carries vermagic
`5.10.226-android12-9-g2b5a90e42aaf-dirty` — a *different* release string from
the running kernel — and it loads and runs fine. This kernel does **not**
enforce vermagic. What it enforces (`CONFIG_MODVERSIONS=y`) is the CRC of
every imported symbol, checked against the module that provides it.

Transsion compiled its stack from a different tree state than Google's, so
its CRCs differ from a clean GKI build. Two examples that killed my builds:

| Symbol | Google-tree build (mine) | Phone's own stack (real) |
|---|---|---|
| `ieee80211_get_channel_khz` | `0x3291fad0` | **`0x02016da9`** |
| `wiphy_apply_custom_regulatory` | *(not exported)* | **`0xcfb717d6`** |
| `freq_reg_info` | — | **`0xfe9f85c7`** |

(The kernel core itself is genuine Google GKI: the gen4m driver's 255
versioned vmlinux symbols match Google's `vmlinux.symvers` 255/255. Only the
wireless stack is Transsion's build.)

**Fix:** harvest the real CRCs from the phone's own modules — read the
`__versions` section of its `cfg80211.ko` / `mac80211.ko` (129 + 119 exports),
and cross-check against any consumer module (gen4m agreed on every shared
symbol). Then build **only the driver chain** against those CRCs:

```sh
# vendor-stack.symvers must be in exact modpost format:
# CRC <tab> symbol <tab> module/path <tab> EXPORT_SYMBOL <tab>
make M=drivers/net/wireless/ath \
     KBUILD_EXTRA_SYMBOLS=$PWD/vendor-stack.symvers modules
```

Build gotchas that each cost a cycle:

- An `M=` build does **not** automatically read `net/wireless/Module.symvers`
  — pass the harvested file explicitly via `KBUILD_EXTRA_SYMBOLS`.
- Delete every stale `*.ko`, `*.mod` and `*.mod.c` under the driver tree
  before rebuilding, or modpost reuses the old CRCs from the stale `.mod.c`.
- A `.symvers` file without the trailing tab / exact 5-field format dies
  with `parse error in symbol dump file`.

Result: 31 cfg80211/mac80211 symbol references across the ath chain,
**0 mismatches, 0 undefined** — and all four modules load:

```
firmware staged (stock firmware preserved)
ath loaded
ath9k_hw loaded
ath9k_common loaded
ath9k_htc loaded
```

## Problem 4 — Dead ends I tried first (don't)

- **Patching the regulatory code / dropping regdb certificates** in my own
  cfg80211: pointless — the phone never used my cfg80211. The vendor one
  exports `wiphy_apply_custom_regulatory` normally.
- **Shipping my own cfg80211/mac80211 in the module:** the resident stack is
  loaded first and wins; a second one can't register. The final module ships
  **only** the four ath modules and uses the phone's stack.
- **Rebuilding "more consistently":** internal consistency was never the
  problem. Consistency with the *resident* stack is the only thing the
  kernel checks.

## Problem 5 — Staging firmware without breaking the phone's own

The AR9271 needs `htc_9271.fw` in `/vendor/firmware`. Mounting a tmpfs over
that directory with only the new file inside would shadow all 131 stock
firmware files — on another phone that exact mistake killed Bluetooth
(firmware gone → HAL crash loop). The loader here copies **all** of
`/vendor/firmware` aside, mounts the tmpfs, copies everything back, *then*
adds `htc_9271.fw` and restores the SELinux context
(`u:object_r:vendor_firmware_file:s0`).

Loading is lazy — nothing loads at boot. `kwifi.sh start` stages the
firmware and insmods the chain; `kwifi.sh stop` removes it all.

## Open problem — the antenna test (not solved yet)

The drivers load, but as of this writing the adapter has **not** been tested
for real: the tester connected his TL-WN422G through a laptop USB hub, and
the phone's `dmesg` shows **zero USB enumeration** — the port never saw the
device at all, so the driver never got a chance to bind. Next step is a
direct OTG adapter with nothing in between. Monitor mode and capture on this
device stay **unverified** until that test is done.

Small tester gotcha, for free: in a root shell, Termux's tools are not on
`PATH` — run `iw dev` as the normal user, and use full paths
(`/data/data/com.termux/files/usr/bin/iw`) for privileged commands.
