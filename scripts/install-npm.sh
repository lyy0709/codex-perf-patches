#!/usr/bin/env bash
# Replace the native binary inside a globally npm-installed @openai/codex
# with a locally built patched binary (macOS / Linux).
# Usage: scripts/install-npm.sh <path-to-built-codex>
set -euo pipefail

BIN_SRC="${1:?usage: install-npm.sh <path-to-built-codex>}"
[[ -x "$BIN_SRC" ]] || { echo "not executable: $BIN_SRC" >&2; exit 1; }
"$BIN_SRC" --version >/dev/null || { echo "built binary does not run" >&2; exit 1; }

PKG_ROOT="$(npm root -g)/@openai/codex"
[[ -d "$PKG_ROOT" ]] || { echo "@openai/codex not found in npm global root ($PKG_ROOT)" >&2; exit 1; }

VENDOR_BIN="$(find "$PKG_ROOT/node_modules/@openai" -type f -path '*/vendor/*/bin/codex' 2>/dev/null | head -1)"
[[ -n "$VENDOR_BIN" ]] || { echo "vendor binary not found under $PKG_ROOT" >&2; exit 1; }

BACKUP="${VENDOR_BIN}.orig"
if [[ ! -f "$BACKUP" ]]; then
  cp -p "$VENDOR_BIN" "$BACKUP"
  echo "backed up original -> $BACKUP"
else
  echo "backup already exists: $BACKUP"
fi

cp -f "$BIN_SRC" "$VENDOR_BIN"
chmod +x "$VENDOR_BIN"
echo "installed -> $VENDOR_BIN"
printf 'verify: '
codex --version
echo "note: updating @openai/codex via npm will overwrite this patch."
