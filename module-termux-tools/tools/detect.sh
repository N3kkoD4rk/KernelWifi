#!/bin/sh
# detect.sh <BSSID> - print "channel|essid" for a BSSID, band by band.
# Runs as root in ONE su session: launch, poll and kill stay together.
export PATH=/data/data/com.termux/files/usr/bin:/data/data/com.termux/files/usr/sbin:/system/bin:$PATH
B="$1"
for band in bg a; do
  rm -f /data/local/tmp/scan-detect-01.csv
  timeout -s KILL 12 airodump-ng --band $band -w /data/local/tmp/scan-detect --output-format csv mon0 </dev/null >/dev/null 2>&1 &
  n=0
  R=""
  while [ $n -lt 12 ]; do
    sleep 1
    n=$((n+1))
    if [ -f /data/local/tmp/scan-detect-01.csv ]; then
      R=$(awk -F, -v b="$B" 'toupper($1) == toupper(b) {c=$4; gsub(/ /,"",c); e=$14; gsub(/^ +| +$/,"",e); if (c != "" && c != "-1") {print c "|" e; exit}}' /data/local/tmp/scan-detect-01.csv)
      [ -n "$R" ] && break
    fi
  done
  pkill -9 -x airodump-ng 2>/dev/null
  rm -f /data/local/tmp/scan-detect-01.csv
  if [ -n "$R" ]; then
    echo "$R"
    exit 0
  fi
done
echo ""
