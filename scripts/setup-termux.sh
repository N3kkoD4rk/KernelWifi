#!/data/data/com.termux/files/usr/bin/bash
# setup-termux.sh - One-shot Termux setup for the mt76-android project.
#
# What it does, in order:
#   1. Preflight checks (Termux environment, CPU architecture, root).
#   2. Installs the build dependencies of the aircrack-ng suite.
#   3. Compiles and installs aircrack-ng 1.7 from the official source
#      (Termux no longer ships it in any repository) - skipped if the
#      suite is already installed.
#   4. Fixes your shell rc file (~/.zshrc or ~/.bashrc, backed up first):
#      adds $PREFIX/sbin to PATH (the capture tools live there) and the
#      `scan` tools (v2): `scan` alone scans everything in a table;
#      `scan -d <BSSID>` runs a targeted capture saved as
#      <ESSID>-01.cap in the current directory, auto-detecting the
#      channel (and ESSID) when no channel is given; `deauth -d
#      <BSSID>` fires a 20-packet deauth burst that never kills a
#      running capture of the target. The script also stages the two
#      helpers the functions need: ~/scanview.py (the table UI) and
#      detect.sh (channel detection, staged into /data/local/tmp).
#   5. Verifies the result and prints the next steps.
#
# ============================================================================
# REVIEW BEFORE YOU RUN - compatibility checklist
# ============================================================================
# This script was written and tested on the project's reference device
# (Galaxy S25 Ultra, Android 17, Termux, KernelSU root). Check your own
# setup against this list first; adjust instead of forcing it through:
#
#   [ ] You are running it INSIDE Termux on the target phone. It refuses
#       to run anywhere else.
#   [ ] CPU is aarch64 (arm64). That is the only architecture the
#       project's drivers are built for; the script warns on anything
#       else and the aircrack build is then untested.
#   [ ] You have root (KernelSU or Magisk) with a working `sudo`/`su`.
#       The setup itself runs unprivileged, but scanning needs root -
#       the `scan` alias calls sudo.
#   [ ] ~1 GB free storage and a charger nearby: compiling aircrack-ng
#       takes several minutes and is CPU-heavy.
#   [ ] Your Termux is a maintained build (F-Droid / GitHub). Old Play
#       Store builds have outdated repositories and will fail the
#       dependency install.
#   [ ] You have read docs/04-termux.md once. This script automates
#       sections 1-2 and the `scan` alias from section 5 of that guide;
#       nothing here is magic, and the guide explains every step.
#
# Safety notes:
#   - The script never touches the phone's internal Wi-Fi and NEVER
#     runs airmon-ng (on Samsung's vendor stack that can panic the
#     kernel - see the warning in docs/04-termux.md).
#   - It edits only your shell rc file (with a backup) and installs
#     packages / a source build under $PREFIX and ~/build-aircrack.
#   - It asks for confirmation before changing anything. Re-running it
#     is safe: completed steps are detected and skipped.
# ============================================================================

set -eu

say()  { printf '%s\n' "$*"; }
ok()   { printf '  [ OK ] %s\n' "$*"; }
warn() { printf '  [WARN] %s\n' "$*"; }
die()  { printf '  [FAIL] %s\n' "$*" >&2; exit 1; }

say "== mt76-android: Termux setup =="
say ""

# ---------------------------------------------------------------- preflight
say "-- Preflight"

[ -n "${PREFIX:-}" ] && [ -d "$PREFIX/bin" ] \
  || die "Not running inside Termux (\$PREFIX is unset). Aborting."
ok "Termux environment detected ($PREFIX)"

ARCH="$(uname -m)"
if [ "$ARCH" = "aarch64" ]; then
  ok "Architecture: aarch64"
else
  warn "Architecture is '$ARCH', not aarch64 - drivers and this setup are only tested on aarch64."
fi

if command -v su >/dev/null 2>&1 || command -v sudo >/dev/null 2>&1; then
  ok "Root helper present (su/sudo) - scanning will be possible"
else
  warn "No su/sudo found. Setup can continue, but capturing needs root (KernelSU/Magisk)."
fi

# Pick the rc file the user's interactive shell actually reads.
if [ -n "${ZSH_VERSION:-}" ] || [ -f "$HOME/.zshrc" ]; then
  RC="$HOME/.zshrc"
else
  RC="$HOME/.bashrc"
fi
ok "Shell rc file: $RC"
say ""

# ------------------------------------------------------------- confirmation
printf 'This will install packages, compile aircrack-ng 1.7 from source and\n'
printf 'edit %s (backup first). Continue? [y/N] ' "$RC"
read -r ANSWER || ANSWER=""
case "$ANSWER" in
  y|Y|yes|YES) ;;
  *) say "Aborted - nothing was changed."; exit 0 ;;
esac
say ""

# ------------------------------------------------------------------- deps
say "-- Dependencies"
export TMPDIR="$PREFIX/tmp"   # autotools/m4 need a writable TMPDIR
mkdir -p "$TMPDIR"
apt-get update
apt-get install -y clang make autoconf automake libtool pkg-config perl m4 \
  libpcap openssl libnl sqlite pcre2 zlib libbsd </dev/null
ok "Build dependencies installed"
say ""

# -------------------------------------------------------------- aircrack-ng
say "-- aircrack-ng 1.7"
if command -v aircrack-ng >/dev/null 2>&1; then
  ok "aircrack-ng already installed - skipping the build"
else
  mkdir -p "$HOME/build-aircrack" && cd "$HOME/build-aircrack"
  if [ ! -f aircrack-ng-1.7.tar.gz ] || ! tar tzf aircrack-ng-1.7.tar.gz >/dev/null 2>&1; then
    curl -sL -o aircrack-ng-1.7.tar.gz https://download.aircrack-ng.org/aircrack-ng-1.7.tar.gz
    tar tzf aircrack-ng-1.7.tar.gz >/dev/null 2>&1 \
      || curl -sL -o aircrack-ng-1.7.tar.gz https://github.com/aircrack-ng/aircrack-ng/releases/download/1.7/aircrack-ng-1.7.tar.gz
  fi
  tar xzf aircrack-ng-1.7.tar.gz
  cd aircrack-ng-1.7
  [ -x ./configure ] || ./autogen.sh
  ./configure --prefix="$PREFIX"   # required: /usr/local is not writable in Termux
  make -j"$(nproc)"
  make install
  ok "aircrack-ng built and installed"
fi
say ""

# ----------------------------------------------------------------- rc fixes
say "-- Shell setup ($RC)"
touch "$RC"
cp "$RC" "$RC.bak-mt76-setup"
ok "Backup written to $RC.bak-mt76-setup"

if ! grep -q 'PREFIX/sbin' "$RC"; then
  printf '\n# mt76-android: capture tools live in $PREFIX/sbin (docs/04, Trap #1)\nexport PATH="$PREFIX/bin:$PREFIX/sbin:$PATH"\n' >> "$RC"
  ok 'Added $PREFIX/sbin to PATH'
else
  ok '$PREFIX/sbin already on PATH - skipped'
fi

# ------------------------------------------------------- scan tools v2
# Two helper files first:
#  - ~/scanview.py: the table UI plain `scan` draws (networks sorted
#    by real power, ghost APs sunk to the bottom, clients in green).
#    It runs airodump itself and renders the CSV written next to the
#    capture.
#  - detect.sh: channel/ESSID detection for `scan -d` and `deauth`.
#    It runs as ONE root session that launches, polls and kills its
#    own airodump internally - driving detection from the shell, one
#    sudo per poll, proved unreliable in practice. Its closing pkill
#    is also why the functions never call it while a capture is
#    running (docs/05). It is staged into /data/local/tmp - the
#    root-writable scratch dir that always exists - because the
#    functions call it by that absolute path.
cat > "$HOME/scanview.py" <<'PYEOF'
#!/usr/bin/env python3
"""scanview: live airodump-ng table that paints APs with clients green."""
import csv, os, shutil, signal, subprocess, sys, time

PREFIX = "/data/local/tmp/scanview"
CSVF = PREFIX + "-01.csv"
GREEN = "\033[1;32m"
RESET = "\033[0m"
SUDO = [] if os.geteuid() == 0 else ["sudo"]
AIRODUMP = shutil.which("airodump-ng") or "/data/data/com.termux/files/usr/sbin/airodump-ng"

def _term(sig, frm):
    raise KeyboardInterrupt
signal.signal(signal.SIGTERM, _term)

def read_state():
    aps, clients = {}, {}
    try:
        with open(CSVF, newline="", errors="replace") as f:
            rows = list(csv.reader(f, skipinitialspace=True))
    except OSError:
        return aps, clients
    section = "ap"
    for r in rows:
        if not r:
            continue
        head = r[0].strip()
        if head == "Station MAC":
            section = "st"
            continue
        if head == "BSSID":
            section = "ap"
            continue
        if section == "ap" and len(r) >= 14 and ":" in head:
            try:
                pwr = int(r[8].strip())
            except ValueError:
                pwr = -999
            aps[head.upper()] = {"pwr": pwr, "ch": r[3].strip(),
                                 "enc": r[5].strip(), "auth": r[7].strip(),
                                 "essid": r[13].strip() or "<hidden>"}
        elif section == "st" and len(r) >= 6:
            b = r[5].strip().upper()
            if b and b != "(NOT ASSOCIATED)":
                clients[b] = clients.get(b, 0) + 1
    return aps, clients

def ensure_mon0():
    if not os.path.exists("/sys/class/net/mon0"):
        subprocess.run(SUDO + ["sh", "/data/local/tmp/alfa-mon.sh"])

def main():
    ensure_mon0()
    subprocess.run(SUDO + ["rm", "-f", CSVF])
    proc = subprocess.Popen(SUDO + [AIRODUMP, "-w", PREFIX,
                                    "--output-format", "csv", "mon0"],
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    start = time.time()
    try:
        while True:
            if proc.poll() is not None:
                break
            aps, clients = read_state()
            el = int(time.time() - start)
            withc = sum(1 for b in aps if clients.get(b))
            out = ["\033[H\033[J",
                   "scanview  elapsed %ds  %d networks  %d with clients (green)\n\n"
                   % (el, len(aps), withc),
                   "%-17s  %4s  %3s  %-5s %-4s %3s  ESSID\n"
                   % ("BSSID", "PWR", "CH", "ENC", "AUTH", "CLI")]
            def skey(kv):
                pw = kv[1]["pwr"]
                return 9999 if pw == -1 or pw <= -999 else -pw
            for bssid, a in sorted(aps.items(), key=skey):
                n = clients.get(bssid, 0)
                line = "%-17s  %4d  %3s  %-5s %-4s %3d  %s" % (
                    bssid, a["pwr"], a["ch"], a["enc"], a["auth"], n, a["essid"])
                ghost = a["ch"] == "-1" and a["essid"] == "<hidden>" and n == 0
                if n:
                    out.append(GREEN + line + RESET + "\n")
                elif ghost:
                    out.append("\033[2m" + line + RESET + "\n")
                else:
                    out.append(line + "\n")
            out.append("\nCtrl+C to stop\n")
            sys.stdout.write("".join(out))
            sys.stdout.flush()
            time.sleep(1)
    except KeyboardInterrupt:
        pass
    finally:
        proc.kill()
        try:
            proc.wait(timeout=3)
        except subprocess.TimeoutExpired:
            proc.kill()
        subprocess.run(SUDO + ["rm", "-f", CSVF])
        print("\nstopped")

if __name__ == "__main__":
    main()
PYEOF
ok 'Wrote ~/scanview.py (table UI for `scan`)'

cat > "$HOME/detect.sh" <<'SHEOF'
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
SHEOF
if command -v su >/dev/null 2>&1; then
  if su -c "cp '$HOME/detect.sh' /data/local/tmp/detect.sh && chmod 755 /data/local/tmp/detect.sh"; then
    ok 'Staged detect.sh into /data/local/tmp'
  else
    warn 'Could not stage detect.sh into /data/local/tmp - `scan -d` auto-detection needs it there; copy it once with su.'
  fi
else
  warn 'No su found - stage detect.sh into /data/local/tmp by hand before using `scan -d`.'
fi

if grep -q 'mt76-android scan tools v2' "$RC"; then
  ok 'scan tools v2 already in the rc file - skipped'
else
  if grep -q 'mt76-android scan function' "$RC"; then
    # Drop the v1 block first: from its marker comment through the
    # closing brace of the old scan function.
    awk 'BEGIN { skip = 0 }
         /^# mt76-android scan function/ { skip = 1 }
         skip == 1 && /^\}$/ { skip = 2; next }
         skip == 1 { next }
         { print }' "$RC" > "$RC.tmp" && mv "$RC.tmp" "$RC"
    ok 'Removed the v1 scan function from the rc file'
  fi
  cat >> "$RC" <<'EOF'

# mt76-android scan tools v2: `scan` = table scan; `scan -r` = raw
# airodump; `scan -d <BSSID> [channel]` = targeted capture saved as
# <ESSID>-01.cap in the current directory (channel and ESSID are
# auto-detected when no channel is given); `deauth -d <BSSID>
# [-c <CLIENT>]` = 20-packet deauth burst that never kills a running
# capture of the same target. The whys are in docs/05 (the shared
# header message slot, SIGKILL discipline, alongside semantics).
scan() {
  # A new scan always wins: stop any scan/capture still running in
  # the background first, so two airodumps never fight over mon0.
  sudo pkill -9 -x airodump-ng
  sleep 1
  if [[ "$1" == "-d" ]]; then
    if [[ -z "$2" ]]; then
      echo "usage: scan -d <BSSID> [channel]"
      return 1
    fi
    sudo sh /data/adb/modules/mt76-android/tools/mt76-mon.sh
    local ch="$3"
    local name="capture"
    if [[ -z "$ch" ]]; then
      echo "Detecting channel and ESSID for $2 ..."
      local det=$(sudo sh /data/local/tmp/detect.sh "$2")
      [[ -z "$det" ]] && det=$(sudo sh /data/local/tmp/detect.sh "$2")
      ch="${det%%|*}"
      local essid="${det#*|}"
      if [[ "$det" == *"|"* && -n "$essid" ]]; then
        name="${essid//[^A-Za-z0-9._-]/_}"
        name="${name##.}"
        [[ -z "$name" ]] && name="capture"
      fi
      if [[ -n "$ch" ]]; then
        echo "Channel detected: $ch - locking onto it"
      else
        echo "BSSID not heard - capturing with channel hopping"
      fi
    fi
    echo "Saving capture to: $PWD/$name-01.cap"
    if [[ -n "$ch" ]]; then
      sudo airodump-ng --ignore-negative-one -c "$ch" --bssid "$2" -w "$PWD/$name" --output-format pcap mon0
    else
      sudo airodump-ng --ignore-negative-one --bssid "$2" -w "$PWD/$name" --output-format pcap mon0
    fi
  elif [[ "$1" == "-r" ]]; then
    sudo sh /data/adb/modules/mt76-android/tools/mt76-mon.sh
    sudo airodump-ng mon0
  else
    sudo sh /data/adb/modules/mt76-android/tools/mt76-mon.sh
    sudo "$PREFIX/bin/python3" ~/scanview.py
  fi
}

deauth() {
  if [[ "$1" != "-d" || -z "$2" ]]; then
    echo "usage: deauth -d <BSSID> [-c <CLIENT>] [-n <COUNT>]"
    return 1
  fi
  local bssid="$2"
  local client=""
  local count=20
  shift 2
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -c) client="$2"; shift 2 ;;
      -n) count="$2"; shift 2 ;;
      *) shift ;;
    esac
  done
  if ! [[ "$count" =~ ^[0-9]+$ ]] || [[ "$count" -lt 1 ]]; then
    echo "Invalid -n count: $count"
    return 1
  fi
  # If a capture is already locked on this same target, deauth
  # alongside it instead of knocking it down.
  local lockline=$(sudo pgrep -a airodump-ng 2>/dev/null | grep -i -- "--bssid $bssid" | head -1)
  local det=""
  if [[ -n "$lockline" ]]; then
    # A capture of this same target is running: NEVER kill it.
    # Locked capture: reuse its channel. Hopping capture: fire
    # alongside as-is - detect.sh must NOT run here, it ends with
    # a global pkill that would kill the capture.
    det=$(echo "$lockline" | grep -oE -- '-c [0-9]+' | head -1 | cut -d' ' -f2)
    if [[ -n "$det" ]]; then
      echo "Capture already locked on channel $det - deauthing alongside it"
    else
      echo "Capture running (channel hopping) - deauthing alongside it"
    fi
  else
    sudo pkill -9 -x airodump-ng
    sudo pkill -9 -x aireplay-ng
    sleep 1
    sudo sh /data/adb/modules/mt76-android/tools/mt76-mon.sh
    echo "Detecting channel for $bssid ..."
    det=$(sudo sh /data/local/tmp/detect.sh "$bssid" | cut -d'|' -f1)
    if [[ -n "$det" ]]; then
      echo "Channel: $det - tuning mon0"
      sudo iw dev mon0 set channel "$det" 2>/dev/null || {
        sudo timeout -s KILL 3 airodump-ng -c "$det" --bssid "$bssid" mon0 </dev/null >/dev/null 2>&1
        sudo pkill -9 -x airodump-ng
      }
    else
      echo "BSSID not heard - deauth may miss if mon0 is on another channel"
    fi
  fi
  if [[ -n "$client" ]]; then
    echo "Deauth: $client from $bssid ($count packets)"
    sudo aireplay-ng --ignore-negative-one --deauth "$count" -a "$bssid" -c "$client" mon0
  else
    echo "Deauth: all clients of $bssid ($count packets)"
    sudo aireplay-ng --ignore-negative-one --deauth "$count" -a "$bssid" mon0
  fi
}
EOF
  ok 'Added the scan tools v2 (scan / scan -d / deauth)'
fi
export PATH="$PREFIX/bin:$PREFIX/sbin:$PATH"
say ""

# ------------------------------------------------------------------ verify
say "-- Verification"
command -v aircrack-ng >/dev/null 2>&1 && ok "aircrack-ng: $(command -v aircrack-ng)" \
  || die "aircrack-ng not on PATH after setup - see docs/05-troubleshooting.md"
command -v airodump-ng >/dev/null 2>&1 && ok "airodump-ng: $(command -v airodump-ng)" \
  || die "airodump-ng not on PATH after setup - see docs/04-termux.md, Trap #1"
aircrack-ng 2>/dev/null | head -n 1 | sed 's/^/  /'
say ""
say "Done. Next steps:"
say "  1. Open a NEW Termux session (so the rc changes load)."
say "  2. If you have not yet: install the module (docs/02-install.md)."
say "  3. Plug the adapter in via OTG and type:  scan"
