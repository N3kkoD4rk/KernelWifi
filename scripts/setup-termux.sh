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
#      adds $PREFIX/sbin to PATH (the capture tools live there) and a
#      one-word `scan` alias that creates mon0 and starts airodump-ng.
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

if ! grep -q 'alias scan=' "$RC"; then
  printf "alias scan='sudo sh /data/adb/modules/mt76-android/tools/mt76-mon.sh; sudo airodump-ng mon0'\n" >> "$RC"
  ok 'Added the `scan` alias'
else
  ok '`scan` alias already present - skipped'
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
