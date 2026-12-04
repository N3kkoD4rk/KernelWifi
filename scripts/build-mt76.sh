#!/usr/bin/env bash
# build-mt76.sh - Compile the mt76 driver stack (.ko) for a stock Android kernel.
#
# Required environment:
#   KERNEL_SRC        Path to the extracted kernel source of YOUR firmware build
#   CONFIG_FILE       The .config extracted from the target phone (/proc/config.gz)
# Optional:
#   CLANG_BIN         Directory with the Clang toolchain that built the stock
#                     kernel (its clang version must match /proc/version)
#   EXPECTED_VERMAGIC Full vermagic string of the target kernel; if set, the
#                     built mt76x2u.ko is checked against it and the script
#                     fails on mismatch
#   OUT_DIR           Where the .ko files are collected (default: ./out)
#   JOBS              Parallel jobs (default: nproc)
#
# The full method is documented in docs/03-build-drivers.md. Read it once before
# running this: a vermagic/CRC mismatch means source, config or compiler do
# not match the phone, and no script flag can fix that.
set -euo pipefail

: "${KERNEL_SRC:?set KERNEL_SRC to the kernel source tree of your build}"
: "${CONFIG_FILE:?set CONFIG_FILE to the .config from the target phone}"
OUT_DIR="${OUT_DIR:-./out}"
JOBS="${JOBS:-$(nproc)}"
[ -n "${CLANG_BIN:-}" ] && export PATH="$CLANG_BIN:$PATH"

export ARCH=arm64
MAKE="make -C $KERNEL_SRC LLVM=1"

echo "== kernel source : $KERNEL_SRC"
echo "== config        : $CONFIG_FILE"
echo "== compiler      : $(clang --version | head -1)"

cp "$CONFIG_FILE" "$KERNEL_SRC/.config"

echo "== enabling mt76 as modules =="
"$KERNEL_SRC/scripts/config" --file "$KERNEL_SRC/.config" \
  --module MT76_CORE --module MT76_USB \
  --module MT76x02_LIB --module MT76x02_USB \
  --module MT76x2_COMMON --module MT76x2U
$MAKE olddefconfig

# The base kernel must be built once so Module.symvers (the symbol CRC table)
# exists; modules link against it. This is the slow step, first time only.
if [ ! -f "$KERNEL_SRC/Module.symvers" ]; then
  echo "== building base kernel (generates Module.symvers; this takes a while) =="
  $MAKE -j"$JOBS"
fi

echo "== building the mt76 subtree =="
$MAKE -j"$JOBS" M=drivers/net/wireless/mediatek/mt76 modules

MT76_DIR="$KERNEL_SRC/drivers/net/wireless/mediatek/mt76"
mkdir -p "$OUT_DIR/ko"
for f in mt76.ko mt76-usb.ko mt76x02-lib.ko mt76x02-usb.ko mt76x2-common.ko mt76x2u.ko; do
  cp "$MT76_DIR/$f" "$OUT_DIR/ko/$f"
  echo "built: $f"
done

VM=$(modinfo "$OUT_DIR/ko/mt76x2u.ko" 2>/dev/null | awk '/^vermagic:/{sub(/^vermagic:[[:space:]]*/,""); print}' || true)
if [ -z "$VM" ]; then
  VM=$(strings "$OUT_DIR/ko/mt76x2u.ko" | grep '^vermagic=' | head -1 | cut -d= -f2-)
fi
echo "== vermagic of the built drivers: $VM"

if [ -n "${EXPECTED_VERMAGIC:-}" ]; then
  if [ "$VM" = "$EXPECTED_VERMAGIC" ]; then
    echo "== vermagic MATCHES the target kernel =="
  else
    echo "ERROR: vermagic mismatch." >&2
    echo "  built   : $VM" >&2
    echo "  expected: $EXPECTED_VERMAGIC" >&2
    echo "The .ko will NOT load on the target phone. Check source, .config and Clang version." >&2
    exit 1
  fi
fi

echo "== done. Drivers in $OUT_DIR/ko =="
echo "Package them with: ./scripts/package-module.sh --ko $OUT_DIR/ko --out mt76-android.zip"
