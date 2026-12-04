#!/system/bin/sh
# mt76-termux-tools: deploy the Termux scan tools (repo docs/04) at
# boot. Idempotent: runs on every boot, refreshes the helper files,
# and appends the rc functions only when they are absent - user edits
# to an existing block are never overwritten.
MODDIR=${0%/*}
LOG=/data/adb/mt76-termux-tools.log
exec >>"$LOG" 2>&1
echo "=== mt76-termux-tools $(date) ==="

# Wait for boot to finish and for the Termux home to exist.
n=0
while [ "$(getprop sys.boot_completed)" != "1" ] && [ $n -lt 30 ]; do
  sleep 2
  n=$((n + 1))
done
HOME_DIR=/data/data/com.termux/files/home
n=0
while [ ! -d "$HOME_DIR" ] && [ $n -lt 15 ]; do
  sleep 2
  n=$((n + 1))
done
if [ ! -d "$HOME_DIR" ]; then
  echo "Termux home not found - nothing to deploy"
  exit 0
fi
OWNER=$(stat -c %u "$HOME_DIR")
REF="$HOME_DIR/.zshrc"
[ -f "$REF" ] || REF="$HOME_DIR"
CTX=$(stat -c %C "$REF" 2>/dev/null)
if [ -z "$CTX" ]; then
  CTX=$(ls -Zd "$REF" 2>/dev/null | awk '{print $1}')
fi

# 1) detect.sh -> /data/local/tmp (the functions call it by that path)
cp "$MODDIR/tools/detect.sh" /data/local/tmp/detect.sh
chmod 755 /data/local/tmp/detect.sh
echo "detect.sh staged"

# 2) scanview.py -> Termux home, owned by the app user
cp "$MODDIR/tools/scanview.py" "$HOME_DIR/scanview.py"
chown "$OWNER:$OWNER" "$HOME_DIR/scanview.py"
chmod 644 "$HOME_DIR/scanview.py"
[ -n "$CTX" ] && chcon "$CTX" "$HOME_DIR/scanview.py"
echo "scanview.py deployed"

# 3) scan/deauth functions -> rc file, only if not already there
touch "$HOME_DIR/.zshrc"
if grep -q 'mt76-android scan tools v2' "$HOME_DIR/.zshrc"; then
  echo "rc functions already present - skipped"
else
  cat "$MODDIR/tools/rc-functions.zsh" >> "$HOME_DIR/.zshrc"
  chown "$OWNER:$OWNER" "$HOME_DIR/.zshrc"
  [ -n "$CTX" ] && chcon "$CTX" "$HOME_DIR/.zshrc"
  echo "rc functions appended"
fi
echo "done"
