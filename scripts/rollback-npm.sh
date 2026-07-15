#!/usr/bin/env bash
# Restore the original codex binary saved by install-npm.sh.
set -euo pipefail

PKG_ROOT="$(npm root -g)/@openai/codex"
VENDOR_BIN="$(find "$PKG_ROOT/node_modules/@openai" -type f -path '*/vendor/*/bin/codex' 2>/dev/null | head -1)"
[[ -n "$VENDOR_BIN" ]] || { echo "vendor binary not found under $PKG_ROOT" >&2; exit 1; }

BACKUP="${VENDOR_BIN}.orig"
[[ -f "$BACKUP" ]] || { echo "no backup found at $BACKUP" >&2; exit 1; }

cp -f "$BACKUP" "$VENDOR_BIN"
chmod +x "$VENDOR_BIN"
echo "restored original binary"
printf 'verify: '
codex --version
