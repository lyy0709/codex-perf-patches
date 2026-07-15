#!/usr/bin/env bash
# Build a patched codex binary from the rust-v0.144.4 tag.
# Usage: scripts/build-patched-codex.sh [patch-file]
#   patch-file defaults to patches/codex-0.144.4-all.patch
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PATCH="${1:-$REPO_ROOT/patches/codex-0.144.4-all.patch}"
BUILD_DIR="${CODEX_BUILD_DIR:-$REPO_ROOT/build}"
SRC="$BUILD_DIR/codex"
TAG="rust-v0.144.4"

[[ -f "$PATCH" ]] || { echo "patch not found: $PATCH" >&2; exit 1; }
command -v git >/dev/null || { echo "git is required" >&2; exit 1; }

# Prefer the rustup-managed cargo so the repo's pinned toolchain (1.95.0) is
# honored even when another cargo/rustc (e.g. Homebrew) shadows it on PATH.
CARGO="${CARGO:-$HOME/.cargo/bin/cargo}"
[[ -x "$CARGO" ]] || CARGO=cargo

mkdir -p "$BUILD_DIR"
if [[ ! -d "$SRC/.git" ]]; then
  git clone --depth 1 --branch "$TAG" https://github.com/openai/codex "$SRC"
else
  git -C "$SRC" fetch --depth 1 origin tag "$TAG"
  git -C "$SRC" checkout -f "$TAG"
  git -C "$SRC" checkout -- . && git -C "$SRC" clean -fd codex-rs >/dev/null
fi

git -C "$SRC" apply --check "$PATCH"
git -C "$SRC" apply "$PATCH"
echo "patch applied: $(basename "$PATCH")"

cd "$SRC/codex-rs"
"$CARGO" build --release -p codex-cli --bin codex

BIN="$SRC/codex-rs/target/release/codex"
"$BIN" --version
echo
echo "Built: $BIN"
echo "Next:  scripts/install-npm.sh \"$BIN\""
