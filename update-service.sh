#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.cargo/bin:$PATH"
cd "$(dirname "$0")"

exec 9>"/tmp/goguardian-docs-update-${UID}.lock"
flock -n 9 || exit 0

git fetch --quiet origin main

LOCAL="$(git rev-parse HEAD)"
REMOTE="$(git rev-parse origin/main)"

if [ "$LOCAL" = "$REMOTE" ] && [ -x bin/goguardian-docs ]; then
  exit 0
fi

CHANGED=""
if [ "$LOCAL" != "$REMOTE" ]; then
  CHANGED="$(git diff --name-only "$LOCAL" "$REMOTE" || true)"
fi

NEEDS_BUILD=0
if [ ! -x bin/goguardian-docs ] || printf '%s\n' "$CHANGED" | grep -Eq '^(src/|Cargo\.toml$|Cargo\.lock$)'; then
  NEEDS_BUILD=1
fi

UNIT_CHANGED=0
if printf '%s\n' "$CHANGED" | grep -Eq '^goguardian-docs(-update)?\.(service|timer)$'; then
  UNIT_CHANGED=1
fi

SERVER_UNIT_CHANGED=0
if printf '%s\n' "$CHANGED" | grep -Eq '^goguardian-docs\.service$'; then
  SERVER_UNIT_CHANGED=1
fi

if [ "$LOCAL" != "$REMOTE" ]; then
  git pull --ff-only origin main
fi

if [ "$NEEDS_BUILD" = "1" ]; then
  echo "Building updated Rust binary in background while server stays up..."
  cargo test --quiet
  cargo build --release
  mkdir -p bin
  cp target/release/goguardian-docs bin/goguardian-docs.new
  chmod 0755 bin/goguardian-docs.new
  mv -f bin/goguardian-docs.new bin/goguardian-docs
fi

if [ "$UNIT_CHANGED" = "1" ]; then
  mkdir -p "$HOME/.config/systemd/user"
  cp goguardian-docs.service goguardian-docs-update.service goguardian-docs-update.timer "$HOME/.config/systemd/user/"
  systemctl --user daemon-reload
  systemctl --user enable --now goguardian-docs-update.timer
fi

if [ "$NEEDS_BUILD" = "1" ] || [ "$SERVER_UNIT_CHANGED" = "1" ]; then
  systemctl --user restart goguardian-docs.service
  echo "Redeployed binary/service (${LOCAL:0:7} -> ${REMOTE:0:7})."
else
  echo "Updated static files (${LOCAL:0:7} -> ${REMOTE:0:7}); no server restart needed (0ms downtime)."
fi
