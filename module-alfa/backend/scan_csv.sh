#!/system/bin/sh
F=$(ls -t /sdcard/Download/alfa-scans/scan-*.csv 2>/dev/null | head -1)
[ -n "$F" ] && cat "$F"
