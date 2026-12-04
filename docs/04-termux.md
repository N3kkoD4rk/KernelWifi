# 04 · Termux: aircrack-ng and day-to-day use

> **Guides:** [01 · Compatibility](01-compatibility.md) →
> [02 · Install](02-install.md) → [03 · Build your own drivers](03-build-drivers.md) →
> **04 · Termux** → [05 · Troubleshooting](05-troubleshooting.md)

Once the mt76-android module is installed, everything is usable from
**Termux**: the wireless interfaces are system-wide, and Termux just needs
the aircrack-ng suite and root access (`sudo`/`su` via KernelSU or Magisk).

- Installing the suite works on any Termux.
- **Capturing** needs the USB adapter in monitor mode — a phone's *internal*
  Wi-Fi does not support monitor mode with stock drivers. Offline cracking
  of an existing capture needs no adapter at all.

> **In a hurry?** [`scripts/setup-termux.sh`](../scripts/setup-termux.sh)
> automates sections 1–2 below plus the `scan` function from section 5:
> preflight checks, dependencies, the source build, and the PATH fix.
> **Review it before running** — its header carries a compatibility
> checklist (architecture, root, Termux build, storage). It asks for
> confirmation before changing anything and is safe to re-run.

## 1. Install aircrack-ng (compiled from source)

Termux no longer ships aircrack-ng in any repository, so it is built from
the official source (1.7):

```sh
export TMPDIR="$PREFIX/tmp"        # autotools/m4 need a writable TMPDIR
mkdir -p "$TMPDIR"
apt-get update
apt-get install -y clang make autoconf automake libtool pkg-config perl m4 \
  libpcap openssl libnl sqlite pcre2 zlib libbsd </dev/null

mkdir -p ~/build-aircrack && cd ~/build-aircrack
curl -sL -o aircrack-ng-1.7.tar.gz https://download.aircrack-ng.org/aircrack-ng-1.7.tar.gz
# If that download is corrupt (tar tzf fails), use the identical GitHub release:
# curl -sL -o aircrack-ng-1.7.tar.gz https://github.com/aircrack-ng/aircrack-ng/releases/download/1.7/aircrack-ng-1.7.tar.gz
tar xzf aircrack-ng-1.7.tar.gz && cd aircrack-ng-1.7
[ -x ./configure ] || ./autogen.sh
./configure --prefix="$PREFIX"     # required: /usr/local is not writable in Termux
make -j"$(nproc)"
make install
aircrack-ng                        # should print the "Aircrack-ng 1.7" banner
```

## 2. Trap #1: `airodump-ng` "not found" after installing

The suite splits its binaries:

| Directory | Tools |
|---|---|
| `$PREFIX/bin` | aircrack-ng, airdecap-ng, airdecloak-ng, airolib-ng |
| `$PREFIX/sbin` | **airodump-ng, aireplay-ng, airmon-ng**, airbase-ng, … |

`$PREFIX/sbin` is **not** on Termux's default PATH, so the capture tools
look missing. Fix it in `~/.zshrc` (or `~/.bashrc`):

```sh
export PATH="$PREFIX/bin:$PREFIX/sbin:$PATH"
```

Restart the session and check: `command -v airodump-ng` must resolve.

## 3. Trap #2: it works, but not under `sudo`

The root shell is Android's `/system/bin/sh`, which knows nothing about
Termux paths. Your sudo launcher must export the full Termux PATH into the
root shell, e.g.:

```sh
export PATH="$PREFIX/bin:$PREFIX/sbin:/system/bin:/system/xbin"
```

or pass it explicitly:

```sh
su -c 'export PATH=/data/data/com.termux/files/usr/bin:/data/data/com.termux/files/usr/sbin:$PATH; airodump-ng mon0'
```

## 4. Trap #3: `ifconfig` looks incomplete without root

Android hides most network state from unprivileged app processes. In
Termux, a plain `ifconfig` prints `Warning: cannot open /proc/net/dev
(Permission denied). Limited output.` and lists only a couple of
interfaces, and `ip link` fails outright with `Cannot bind netlink
socket: Permission denied`. That is a permission limit, **not** a missing
adapter.

Run the same command as root (`sudo ifconfig`) and the full list
appears — every interface the system has:

![`sudo ifconfig` in Termux showing the full interface list](images/termux-ifconfig.jpg)

The USB adapter joins that list as **`wlan1`** as soon as the system
enumerates it on the OTG port (`wlan0` is the phone's internal Wi-Fi).
If `wlan1` is missing even as root, the phone has not seen the adapter
at all: check the OTG cable/adapter first, then the module's boot log.

![Warning: never run airmon-ng on the internal Wi-Fi — always answer n](images/warning-airmon-ng.png)

> [!CAUTION]
> **Never run `airmon-ng` against the phone's internal Wi-Fi.** On
> Samsung devices the internal radio runs on the vendor "wonder" /
> qca_cld3 stack, which `airmon-ng` cannot drive. It will warn
> `Your kernel supports rfkill but you don't have rfkill installed` and
> then ask:
>
> `Found wonder with no interfaces assigned, would you like to assign one to it? [y/n]`
>
> **Always answer `n`.** Installing `rfkill` does not fix anything, and
> letting airmon-ng push on the vendor driver can **panic the kernel and
> reboot the phone** (reproduced on the reference device). Monitor mode
> is only for the USB adapter, through the module's helper below.

## 5. Daily use

```sh
# Plug the adapter in via OTG, then create the monitor interface
# (the module's helper resolves the phy automatically):
sudo sh /data/adb/modules/mt76-android/tools/mt76-mon.sh

# Scan everything:
sudo airodump-ng mon0

# Targeted capture (handshake). --ignore-negative-one is needed on
# this driver - its channel readback is broken (guide 05):
sudo airodump-ng --ignore-negative-one -c <channel> --bssid <AP-MAC> -w capture mon0

# Deauth (your own network / authorized tests only). Same flag, or
# aireplay refuses with a "channel -1" error (same root cause):
sudo aireplay-ng --ignore-negative-one --deauth 10 -a <AP-MAC> -c <client-MAC> mon0

# Crack a captured handshake, no root or adapter needed:
aircrack-ng -w wordlist.txt capture-01.cap
```

**Shortcut:** tired of typing the long lines? The setup script
([`scripts/setup-termux.sh`](../scripts/setup-termux.sh)) installs the
`scan` and `deauth` shell functions (scan tools v2) into your
`~/.zshrc` (or `~/.bashrc`), plus the two helpers they use
(`~/scanview.py`, and `detect.sh` staged into `/data/local/tmp`) — or
copy them from there by hand. The identical toolset also ships as a
flashable KernelSU module ([`module-termux-tools/`](../module-termux-tools/))
that deploys the same files at boot. From then on:

```sh
scan                        # create mon0 if needed, table scan of
                            # everything (raw airodump UI: `scan -r`)
scan -d <BSSID>             # targeted capture: silently auto-detects
                            # the channel and the ESSID, locks onto
                            # the channel, saves <ESSID>-01.cap in the
                            # current directory (pcap only)
scan -d <BSSID> <channel>   # same, with the channel given (skips the
                            # detection; file is capture-01.cap)
deauth -d <BSSID>           # 20-packet deauth burst against all
                            # clients of the AP. If a `scan -d` capture
                            # of the same BSSID is already running, the
                            # burst fires ALONGSIDE it - the capture
                            # is never killed (guide 05 explains why)
deauth -d <BSSID> -c <MAC>  # same, against a single client
```

Captures written by the helper scripts land wherever you point `-w`;
keep them on shared storage (`/sdcard/Download/…`) if you want to pull them
off the phone easily.

## 6. What working output looks like

Real terminal output from the reference device (MACs and network names
partially blurred for privacy). The adapter shows two interfaces on the
same phy — `wlan1` (managed) and `mon0` (monitor) — and `ifconfig mon0`
proves the monitor interface is live: driver `mt76x2u`, `UP … PROMISC`,
thousands of RX packets already received:

![iw dev and ifconfig mon0 on the reference device](images/proof-adapter-monitor.png)

And `airodump-ng mon0` hearing the neighbourhood — 15 networks,
WPA2/WPA3/OPN, with associated clients in the lower half:

![airodump-ng scanning on mon0](images/proof-scan.png)

And a targeted capture (`scan -d`) locked onto channel 6, with the
`WPA handshake:` notice in the header and both clients showing
`EAPOL`. On this driver that notice used to be overwritten within a
second by a `fixed channel mon0: -1` message; the scan tools pass
`--ignore-negative-one`, which is what makes it stay — the full story
is in [guide 05](05-troubleshooting.md):

![Targeted capture with a captured WPA handshake](images/proof-handshake.jpg)

The same scan running on the phone itself, seen in Android's Recents
view — a real screenshot from the reference device (the other apps in
Recents are blurred out):

![The scan running on the phone, Android Recents view](images/proof-phone-recents.jpg)

And the physical setup — the reference phone with the Alfa
AWUS036ACM plugged in over OTG, mid-scan:

![The reference setup: phone + Alfa adapter, scanning](images/proof-setup.jpg)

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `airodump-ng: inaccessible or not found` | Binary lives in `$PREFIX/sbin`, off PATH | Trap #1 above |
| Works normally, missing under `sudo` | Root shell lacks Termux PATH | Trap #2 above |
| Build dies silently in autogen/configure | `TMPDIR` points somewhere unwritable | `TMPDIR="$PREFIX/tmp"` (step 1) |
| airodump runs but lists nothing | Internal Wi-Fi (no monitor mode) or wrong interface | Use the adapter's `mon0` |
| airmon-ng asks about rfkill / assigning "wonder", phone reboots | airmon-ng fighting the vendor Wi-Fi driver | Answer `n` — continuing can kernel-panic the phone (see the caution above) |
| `ifconfig` lists only 2–3 interfaces, `ip link` says Permission denied | Android hides network state from unprivileged processes | Run it with `sudo` (Trap #3) |
| No `wlan1` after plugging the adapter | Module not loaded / firmware failed | Check `/data/adb/mt76-android-boot.log` and `dmesg | grep mt76` |

---
Something not working? [05 · Troubleshooting](05-troubleshooting.md) collects every symptom by cause.
