#!/usr/bin/env bash
# package-module.sh - Assemble the flashable KernelSU module zip.
#
# Usage:
#   ./scripts/package-module.sh [--ko DIR] [--out FILE.zip]
#
#   --ko DIR    Replace the drivers bundled in module/ko with the six .ko
#               files from DIR (drivers you built for another kernel).
#               Without --ko, the module is packaged exactly as committed
#               (drivers for the reference build in module/ko/BUILD-INFO.txt).
#   --out FILE  Output zip (default: mt76-android.zip)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KO_DIR=""
OUT="mt76-android.zip"

while [ $# -gt 0 ]; do
  case "$1" in
    --ko) KO_DIR="$2"; shift 2 ;;
    --out) OUT="$2"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 1 ;;
  esac
done

KOS="mt76.ko mt76-usb.ko mt76x02-lib.ko mt76x02-usb.ko mt76x2-common.ko mt76x2u.ko"
SRC_KO="$REPO_ROOT/module/ko"
if [ -n "$KO_DIR" ]; then SRC_KO="$KO_DIR"; fi
for f in $KOS; do
  [ -f "$SRC_KO/$f" ] || { echo "error: missing $SRC_KO/$f" >&2; exit 1; }
done

case "$OUT" in
  /*) OUT_ABS="$OUT" ;;
  *)  OUT_ABS="$PWD/$OUT" ;;
esac

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

cp -r "$REPO_ROOT/module/." "$STAGE/"
if [ -n "$KO_DIR" ]; then
  rm -f "$STAGE/ko/"*.ko
  for f in $KOS; do cp "$KO_DIR/$f" "$STAGE/ko/$f"; done
fi

rm -f "$OUT_ABS"
( cd "$STAGE" && zip -rq "$OUT_ABS" . )

echo "== module packaged: $OUT_ABS"
unzip -l "$OUT_ABS" | grep -E 'module.prop|ko/mt76x2u.ko|firmware/mt7662.bin|bin/airodump-ng' || true
echo "Flash it in the KernelSU app, reboot, then check /data/adb/mt76-android-boot.log"
