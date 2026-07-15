# codex-perf-patches

**English** | [简体中文](./README.zh-CN.md)

Unofficial performance patches for [OpenAI Codex CLI](https://github.com/openai/codex) **0.144.4** (`rust-v0.144.4`), fixing two independent stalls:

| # | Fix | Symptom | Platforms | Upstream status |
|---|-----|---------|-----------|-----------------|
| 1 | **Startup: remove blocking MCP OAuth discovery** | Session startup hangs for seconds (worst case 30s+) whenever a `streamable_http` MCP server is configured — codex probes 7 OAuth well-known endpoints serially, on every launch, with a proxy-bypassing HTTP client | all | Fixed on upstream `main` after 0.144.4; this is a backport, no released version has it yet |
| 2 | **Windows: apply_patch stalls 40–60s per edit** | With the experimental Windows sandbox, a stale inheritable `CodexSandboxUsers` ACE (mask `0x1301FF`, containing `FILE_DELETE_CHILD`) left by an older Codex on an ancestor directory makes every command rewrite the whole workspace DACL — and it never converges, because the rewrite cannot remove inherited ACEs | Windows | Open — [openai/codex#32477](https://github.com/openai/codex/issues/32477); analysis + fix offered [here](https://github.com/openai/codex/issues/32477#issuecomment-4973149728), main-based branch: [`lyy0709/codex@fix-windows-sandbox-inherited-stale-acl`](https://github.com/lyy0709/codex/tree/fix-windows-sandbox-inherited-stale-acl) |

Measured on a real setup (macOS, 4 MCP servers, custom provider behind a proxy), fix 1 took **launch → first model request from 9.7s down to 0.94s**, and OAuth probes from 7 per launch to 0.

## Patch files

| File | Contents |
|------|----------|
| `patches/codex-0.144.4-all.patch` | Both fixes (14 files) — what you usually want |
| `patches/codex-0.144.4-startup-mcp-oauth.patch` | Fix 1 only (11 files) |
| `patches/codex-0.144.4-windows-apply-patch-stall.patch` | Fix 2 only (3 files) |

All patches apply cleanly **only to the `rust-v0.144.4` tag**. Tests included; `cargo check --all-targets` passes for the host target and for `x86_64-pc-windows-gnu`.

## Prebuilt binaries (no Rust required)

Grab a binary from [**Releases**](https://github.com/lyy0709/codex-perf-patches/releases) — no toolchain needed:

| Platform | Asset |
|----------|-------|
| macOS Apple Silicon | `codex-aarch64-apple-darwin.tar.gz` |
| macOS Intel | `codex-x86_64-apple-darwin.tar.gz` |
| Linux x86_64 (static musl) | `codex-x86_64-unknown-linux-musl.tar.gz` |
| Linux arm64 (static musl) | `codex-aarch64-unknown-linux-musl.tar.gz` |
| Windows x64 | `codex-x86_64-pc-windows-msvc.zip` |

**Provenance:** every asset is built by this repo's public [GitHub Actions workflow](./.github/workflows/release.yml) on GitHub-hosted runners — upstream `rust-v0.144.4` + `patches/codex-0.144.4-all.patch`, nothing else. The full build log is linked from each release. Verify downloads against `SHA256SUMS.txt`:

```bash
shasum -a 256 -c SHA256SUMS.txt --ignore-missing
```

Install over an npm-installed codex:

```bash
tar xzf codex-<target>.tar.gz
./scripts/install-npm.sh ./codex        # macOS / Linux; backs up the original
```

On Windows, back up and replace
`<npm root -g>\@openai\codex\node_modules\@openai\codex-win32-x64\vendor\x86_64-pc-windows-msvc\bin\codex.exe`
with the extracted `codex.exe`.

Don't want to trust prebuilt binaries? Build from source below — it's one script.

## Usage

### 1. Build a patched binary

Requirements: `git`, [rustup](https://rustup.rs) (the repo pins Rust 1.95.0 and rustup fetches it automatically).

```bash
git clone https://github.com/lyy0709/codex-perf-patches
cd codex-perf-patches
./scripts/build-patched-codex.sh                # uses patches/codex-0.144.4-all.patch
# or: ./scripts/build-patched-codex.sh patches/codex-0.144.4-startup-mcp-oauth.patch
```

The script clones `openai/codex` at `rust-v0.144.4`, applies the patch, and runs `cargo build --release -p codex-cli --bin codex`. The result lands in `build/codex/codex-rs/target/release/codex`.

Manual equivalent:

```bash
git clone --depth 1 --branch rust-v0.144.4 https://github.com/openai/codex
cd codex
git apply /path/to/codex-0.144.4-all.patch
cd codex-rs && cargo build --release -p codex-cli --bin codex
```

> If a non-rustup Rust (e.g. Homebrew's) shadows rustup on your `PATH`, cargo may pick the wrong `rustc` and fail dependency resolution. Use `~/.cargo/bin/cargo` explicitly or set `RUSTC="$HOME/.rustup/toolchains/1.95.0-<host>/bin/rustc"`.

### 2. Install over an npm-installed codex (macOS / Linux)

The npm package `@openai/codex` is a JS launcher plus a native binary under
`node_modules/@openai/codex-<platform>/vendor/<triple>/bin/codex`. The script locates it, backs it up, and swaps in your build:

```bash
./scripts/install-npm.sh build/codex/codex-rs/target/release/codex
```

Roll back any time:

```bash
./scripts/rollback-npm.sh
```

### 3. Windows

Fix 2 is the one that matters on Windows. Build on a Windows machine (Visual Studio Build Tools + rustup):

```powershell
git clone --depth 1 --branch rust-v0.144.4 https://github.com/openai/codex
cd codex
git apply path\to\codex-0.144.4-windows-apply-patch-stall.patch
cd codex-rs; cargo build --release -p codex-cli --bin codex
```

Then replace the npm vendor binary (back it up first):
`<npm root -g>\@openai\codex\node_modules\@openai\codex-win32-x64\vendor\x86_64-pc-windows-msvc\bin\codex.exe`

**Workaround without rebuilding:** the stall loop only triggers in the *elevated* sandbox path; switching Codex's Windows sandbox to unelevated mode reduces it substantially. Removing the stale inherited ACE from the ancestor directory (e.g. `icacls <ancestor> /remove <cap-SID>` for the legacy Codex sandbox entry) stops the loop entirely.

## Caveats

- **Version-pinned**: for `codex-cli 0.144.4` only. Newer releases will likely include fix 1 (already on upstream main); check before applying.
- **Updates overwrite**: `npm update -g @openai/codex` (or any reinstall) replaces the patched binary. Re-run the install script afterwards if still needed.
- Unofficial, use at your own risk. No warranty.

## Provenance & license

The patches are derived from [openai/codex](https://github.com/openai/codex) (Apache-2.0) and are distributed under the same [Apache-2.0 license](./LICENSE). Root-cause analyses were shared upstream in [#32477 (Windows ACL stall)](https://github.com/openai/codex/issues/32477#issuecomment-4973149728) and [#20864 (session-scan/backfill startup stall)](https://github.com/openai/codex/issues/20864#issuecomment-4973299597).
