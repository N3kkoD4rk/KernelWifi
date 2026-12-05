#!/system/bin/sh
for f in /sdcard/Download/alfa-scans/*.cap /sdcard/Download/alfa-scans/*.pcapng /sdcard/Download/alfa-scans/*.csv; do
  [ -f "$f" ] && echo "$(basename "$f")|$(wc -c < "$f")"
done
