#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.cargo/bin:$PATH"
cd "$(dirname "$0")"

echo "[1/5] Running tests and building release binary..."
cargo test --quiet
cargo build --release

echo "[2/5] Staging atomic runtime binary in bin/goguardian-docs..."
mkdir -p bin
cp target/release/goguardian-docs bin/goguardian-docs.new
chmod 0755 bin/goguardian-docs.new
mv -f bin/goguardian-docs.new bin/goguardian-docs

echo "[3/5] Installing systemd user units (server + Git auto-updater)..."
mkdir -p "$HOME/.config/systemd/user"
cp goguardian-docs.service goguardian-docs-update.service goguardian-docs-update.timer "$HOME/.config/systemd/user/"

echo "[4/5] Reloading and enabling goguardian-docs.service and goguardian-docs-update.timer..."
systemctl --user daemon-reload
systemctl --user enable --now goguardian-docs.service
systemctl --user enable --now goguardian-docs-update.timer

echo "[5/5] Checking systemd-logind linger for $USER (survives logout)..."
LINGER_STATE="$(loginctl show-user "$USER" -p Linger --value 2>/dev/null || true)"
if [ "$LINGER_STATE" = "yes" ] || [ -f "/var/lib/systemd/linger/$USER" ]; then
  echo "Lingering is already enabled for $USER."
elif loginctl --no-ask-password enable-linger "$USER" 2>/dev/null; then
  echo "Enabled lingering for $USER."
elif command -v sudo >/dev/null 2>&1; then
  echo "Unprivileged loginctl failed; trying with sudo..."
  sudo loginctl enable-linger "$USER"
else
  echo "Warning: could not enable linger without sudo/polkit. Run as root: loginctl enable-linger $USER"
fi

loginctl show-user "$USER" -p Linger
systemctl --user status goguardian-docs.service --no-pager
systemctl --user list-timers goguardian-docs-update.timer --no-pager
