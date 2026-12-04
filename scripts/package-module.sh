#!/usr/bin/env bash
# package-module.sh - Assemble the flashable KernelSU module zip.
#
# Usage:
#   ./scripts/package-module.sh --ko DIR_WITH_KO_FILES --out FILE.zip
# Options:
#   --ko DIR        Directory with the six mt76 .ko files (required)
#   --out FILE      Output zip (default: mt76-android.zip)
#   --firmware DIR  Directory with mt7662.bin + mt7662_rom_patch.bin
#                   (default: this repo's firmware/)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KO_DIR=""
OUT="mt76-android.zip"
FW_DIR="$REPO_ROOT/firmware"

while [ $# -gt 0 ]; do
  case "$1" in
    --ko) KO_DIR="$2"; shift 2 ;;
    --out) OUT="$2"; shift 2 ;;
    --firmware) FW_DIR="$2"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 1 ;;
  esac
done
[ -n "$KO_DIR" ] || { echo "error: --ko DIR is required" >&2; exit 1; }

for f in mt76.ko mt76-usb.ko mt76x02-lib.ko mt76x02-usb.ko mt76x2-common.ko mt76x2u.ko; do
  [ -f "$KO_DIR/$f" ] || { echo "error: missing $KO_DIR/$f" >&2; exit 1; }
done
for f in mt7662.bin mt7662_rom_patch.bin; do
  [ -f "$FW_DIR/$f" ] || { echo "error: missing firmware $FW_DIR/$f" >&2; exit 1; }
done

case "$OUT" in
  /*) OUT_ABS="$OUT" ;;
  *)  OUT_ABS="$PWD/$OUT" ;;
esac

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

cp -r "$REPO_ROOT/module/." "$STAGE/"
mkdir -p "$STAGE/ko" "$STAGE/firmware"
cp "$KO_DIR"/*.ko "$STAGE/ko/"
cp "$FW_DIR/mt7662.bin" "$FW_DIR/mt7662_rom_patch.bin" "$STAGE/firmware/"

rm -f "$OUT_ABS"
( cd "$STAGE" && zip -rq "$OUT_ABS" . )

echo "== module packaged: $OUT_ABS"
unzip -l "$OUT_ABS" | grep -E 'module.prop|ko/mt76x2u.ko|firmware/mt7662.bin' || true
echo "Flash it in the KernelSU app, reboot, then check /data/adb/mt76-android-boot.log"
