#!/system/bin/sh
. /data/adb/modules/alfa-mt76/backend/env.sh
NAME=$1
case "$NAME" in */*|*.pcapng|*.csv) echo "result=fail"; echo "msg=Archivo no valido"; exit 0 ;; esac
[ -f "$SCANS/$NAME" ] || { echo "result=fail"; echo "msg=No existe"; exit 0; }
OUT="${NAME%.cap}.pcapng"
RES=$("$BIN/pcapng-conv" "$SCANS/$NAME" "$SCANS/$OUT" 2>&1)
if [ $? -eq 0 ]; then
  log "converted $NAME -> $OUT ($RES)"
  echo "result=ok"
  echo "detail=$RES"
  echo "out=$OUT"
else
  echo "result=fail"
  echo "msg=$RES"
fi
