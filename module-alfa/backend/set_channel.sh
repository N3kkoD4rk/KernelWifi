#!/system/bin/sh
. /data/adb/modules/alfa-mt76/backend/env.sh
CH=$1
valid_channel "$CH" || { echo "result=fail"; echo "msg=Canal no valido"; exit 0; }
ensure_mon || { echo "result=fail"; echo "msg=Sin interfaz monitor"; exit 0; }
if "$BIN/iw" dev mon0 set channel "$CH" 2>/dev/null; then
  log "channel set to $CH"
  echo "result=ok"
else
  echo "result=fail"
  echo "msg=El driver no acepto el canal $CH"
fi
