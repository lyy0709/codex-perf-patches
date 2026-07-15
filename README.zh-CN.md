# codex-perf-patches

[English](./README.md) | **简体中文**

针对 [OpenAI Codex CLI](https://github.com/openai/codex) **0.144.4**(`rust-v0.144.4`)的非官方性能补丁,修复两个互相独立的卡顿:

| # | 修复 | 症状 | 平台 | 上游状态 |
|---|------|------|------|----------|
| 1 | **启动:移除阻塞式 MCP OAuth 发现** | 只要配置了 `streamable_http` 类型的 MCP 服务器,每次启动都会串行探测 7 个 OAuth well-known 端点(且用的是绕过代理的 HTTP client),session 初始化被阻塞数秒,最坏 30 秒以上 | 全平台 | 上游 `main` 在 0.144.4 之后已修复;本补丁为回移(backport),尚无已发布版本包含 |
| 2 | **Windows:apply_patch 每次编辑卡 40–60 秒** | 开启实验性 Windows 沙箱时,旧版 Codex 在某个祖先目录留下的可继承 `CodexSandboxUsers` ACE(掩码 `0x1301FF`,含 `FILE_DELETE_CHILD`)会让每条命令都全量重写工作区 DACL——而重写永远删不掉继承来的 ACE,循环永不收敛 | Windows | 未修复 — [openai/codex#32477](https://github.com/openai/codex/issues/32477);根因分析与修复见[此评论](https://github.com/openai/codex/issues/32477#issuecomment-4973149728),基于 main 的分支:[`lyy0709/codex@fix-windows-sandbox-inherited-stale-acl`](https://github.com/lyy0709/codex/tree/fix-windows-sandbox-inherited-stale-acl) |

真实环境实测(macOS,4 个 MCP 服务器,自定义 provider 走代理):修复 1 让**启动到发出首个模型请求从 9.7 秒降到 0.94 秒**,启动期 OAuth 探测从 7 次降为 0 次。

## 补丁文件

| 文件 | 内容 |
|------|------|
| `patches/codex-0.144.4-all.patch` | 两个修复全量(14 个文件)——一般用这个 |
| `patches/codex-0.144.4-startup-mcp-oauth.patch` | 仅修复 1(11 个文件) |
| `patches/codex-0.144.4-windows-apply-patch-stall.patch` | 仅修复 2(3 个文件) |

所有补丁**只保证在 `rust-v0.144.4` 标签上干净应用**。附带测试;`cargo check --all-targets` 在宿主平台与 `x86_64-pc-windows-gnu` 目标均通过。

## 预编译二进制(无需 Rust 环境)

直接从 [**Releases**](https://github.com/lyy0709/codex-perf-patches/releases) 下载,无需任何工具链:

| 平台 | 文件 |
|------|------|
| macOS Apple Silicon | `codex-aarch64-apple-darwin.tar.gz` |
| macOS Intel | `codex-x86_64-apple-darwin.tar.gz` |
| Linux x86_64(musl 静态链接) | `codex-x86_64-unknown-linux-musl.tar.gz` |
| Linux arm64(musl 静态链接) | `codex-aarch64-unknown-linux-musl.tar.gz` |
| Windows x64 | `codex-x86_64-pc-windows-msvc.zip` |

**来源可验证:**所有产物均由本仓库公开的 [GitHub Actions workflow](./.github/workflows/release.yml) 在 GitHub 官方 runner 上构建——输入只有上游 `rust-v0.144.4` 标签 + `patches/codex-0.144.4-all.patch`,每个 Release 都能点进对应的完整构建日志。下载后用 `SHA256SUMS.txt` 校验:

```bash
shasum -a 256 -c SHA256SUMS.txt --ignore-missing
```

覆盖 npm 安装的 codex:

```bash
tar xzf codex-<target>.tar.gz
./scripts/install-npm.sh ./codex        # macOS / Linux;自动备份原文件
```

Windows 用户:备份并替换
`<npm root -g>\@openai\codex\node_modules\@openai\codex-win32-x64\vendor\x86_64-pc-windows-msvc\bin\codex.exe`
为解压出的 `codex.exe` 即可。

不想信任预编译产物?往下看,从源码构建只需一条脚本。

## 使用方法

### 1. 编译打过补丁的二进制

依赖:`git`、[rustup](https://rustup.rs)(仓库锁定 Rust 1.95.0,rustup 会自动下载)。

```bash
git clone https://github.com/lyy0709/codex-perf-patches
cd codex-perf-patches
./scripts/build-patched-codex.sh                # 默认使用 patches/codex-0.144.4-all.patch
# 或:./scripts/build-patched-codex.sh patches/codex-0.144.4-startup-mcp-oauth.patch
```

脚本会克隆 `openai/codex` 的 `rust-v0.144.4` 标签、应用补丁、执行 `cargo build --release -p codex-cli --bin codex`,产物在 `build/codex/codex-rs/target/release/codex`。

手动等价操作:

```bash
git clone --depth 1 --branch rust-v0.144.4 https://github.com/openai/codex
cd codex
git apply /path/to/codex-0.144.4-all.patch
cd codex-rs && cargo build --release -p codex-cli --bin codex
```

> 如果 PATH 里有非 rustup 的 Rust(例如 Homebrew 装的)遮蔽了 rustup,cargo 可能调到错误的 `rustc` 导致依赖解析失败。请显式使用 `~/.cargo/bin/cargo`,或设置 `RUSTC="$HOME/.rustup/toolchains/1.95.0-<host>/bin/rustc"`。

### 2. 覆盖 npm 全局安装的 codex(macOS / Linux)

npm 包 `@openai/codex` 是一个 JS 启动器 + 原生二进制,后者位于
`node_modules/@openai/codex-<平台>/vendor/<triple>/bin/codex`。脚本会自动定位、备份原文件并替换:

```bash
./scripts/install-npm.sh build/codex/codex-rs/target/release/codex
```

随时回滚:

```bash
./scripts/rollback-npm.sh
```

### 3. Windows

Windows 用户主要需要修复 2。在 Windows 机器上编译(需 Visual Studio Build Tools + rustup):

```powershell
git clone --depth 1 --branch rust-v0.144.4 https://github.com/openai/codex
cd codex
git apply path\to\codex-0.144.4-windows-apply-patch-stall.patch
cd codex-rs; cargo build --release -p codex-cli --bin codex
```

然后替换 npm 的 vendor 二进制(先备份):
`<npm root -g>\@openai\codex\node_modules\@openai\codex-win32-x64\vendor\x86_64-pc-windows-msvc\bin\codex.exe`

**不重新编译的临时缓解**:该死循环只在 *elevated* 沙箱路径触发,把 Codex 的 Windows 沙箱切到 unelevated 模式可显著缓解;从祖先目录上删掉那条遗留的可继承 ACE(例如用 `icacls <祖先目录> /remove <cap-SID>` 移除旧版 Codex 沙箱条目)可彻底停止循环。

## 注意事项

- **版本绑定**:仅适用于 `codex-cli 0.144.4`。更新的版本大概率已包含修复 1(上游 main 已有),应用前请先确认。
- **更新会覆盖**:`npm update -g @openai/codex`(或任何重装)都会覆盖补丁二进制,需要时重跑安装脚本。
- 非官方补丁,风险自负,不提供任何担保。

## 来源与许可

补丁内容衍生自 [openai/codex](https://github.com/openai/codex)(Apache-2.0),以相同的 [Apache-2.0 协议](./LICENSE)分发。根因分析已按上游贡献规范分享至 [#32477(Windows ACL 卡顿)](https://github.com/openai/codex/issues/32477#issuecomment-4973149728)与 [#20864(sessions 扫描/回填启动卡顿)](https://github.com/openai/codex/issues/20864#issuecomment-4973299597)。
