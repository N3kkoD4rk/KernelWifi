# 01 · Compatibility — will the ready-made drivers load on your phone?

> **Guides:** **01 · Compatibility** → [02 · Install](02-install.md) →
> [03 · Build your own drivers](03-build-drivers.md) →
> [04 · Termux](04-termux.md) → [05 · Troubleshooting](05-troubleshooting.md)

External kernel modules are **build-locked**. A `.ko` loads only on the
exact kernel it was compiled for — this is a kernel rule, not a limitation
of this project. Three things must match the running kernel *exactly*:

| Must match | Why |
|---|---|
| **vermagic** string | The kernel refuses any module whose vermagic differs (`invalid module format`) |
| **Symbol CRCs** (`CONFIG_MODVERSIONS`) | Each kernel function the driver uses carries a CRC; a mismatch aborts the load (`disagrees about version of symbol …`) |
| **Kernel `.config` + Clang version** | They decide the vermagic and the CRCs — source, config and compiler must all be the stock ones |

## Check your phone (2 minutes)

On the phone, in a root shell (Termux + `sudo`, or `adb shell su`):

```sh
sh scripts/device-info.sh
```

It prints your kernel release, the full vermagic of a stock module, the
Clang version that built the kernel, and saves your `.config`.

Compare the vermagic with the reference build shipped in this repo
(`module/ko/BUILD-INFO.txt`):

```
6.6.127-android15-8-… SMP preempt mod_unload modversions aarch64
```

## Decide your path

- **Identical vermagic** → the ready-made drivers will load. Go to
  [02 · Install](02-install.md).
- **Anything differs** (different device, different firmware build, or a
  system update changed your kernel) → the shipped `.ko` set will *not*
  load, and no setting can change that. Build the same drivers against
  *your* kernel instead: [03 · Build your own drivers](03-build-drivers.md).
  Everything else in the module — packaging, firmware staging, tools —
  is reused unchanged.

> A system update that changes the kernel breaks a previously working
> install for the same reason. The fix is always the same: rebuild only
> the `.ko` set.

---
Next: [02 · Install](02-install.md)
