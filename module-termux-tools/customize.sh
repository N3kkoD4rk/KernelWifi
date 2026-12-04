#!/system/bin/sh
# mt76-termux-tools - flash-time notes.
if ! command -v ui_print >/dev/null 2>&1; then
  ui_print() { echo "$1"; }
fi
ui_print "- MT76 Termux Tools"
ui_print "  Deploys the Termux scan tools at boot:"
ui_print "   * detect.sh   -> /data/local/tmp/detect.sh"
ui_print "   * scanview.py -> Termux home"
ui_print "   * scan/deauth functions -> Termux rc file (only if absent)"
ui_print "  Requires Termux and the mt76-android module (monitor helper)."
ui_print "  Docs: docs/04-termux.md and docs/05-troubleshooting.md."
