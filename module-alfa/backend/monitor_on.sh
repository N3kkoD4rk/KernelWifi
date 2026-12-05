#!/system/bin/sh
. /data/adb/modules/alfa-mt76/backend/env.sh
if ensure_mon; then
  log "monitor on (phy $(get_phy))"
  echo "result=ok"
else
  log "monitor on FAILED"
  echo "result=fail"
  echo "msg=No se pudo crear mon0 (¿adaptador conectado?)"
fi
