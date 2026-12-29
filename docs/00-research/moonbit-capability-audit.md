# MoonBit 能力盘点（针对本项目所需能力）

> 状态：Approved（§4 部分条目为 **Review**，见 §4.1）· 快照：2026-12-22 · 最近复核：2026-12-25（工具链 `0.1.20261207`，[S-34]）
> 来源：官方文档仓库 [S-05]–[S-19] + 本机实测 [S-15][S-23][S-34] + 生态检索 [S-16]；逐条标注来源。
> 标注：**可用**（本机实测可 import/可运行）/ **文档可用**（官方文档写明，但本机版本未验证）/ **部分** / **缺**

## 1. 后端矩阵 [S-05]

| 后端 | 状态 | 可执行 | FFI | 备注 |
| --- | --- | --- | --- | --- |
| `wasm` | 稳定 | 是 | import/export | `println` 依赖宿主导入 `spectest.print_char` |
| `wasm-gc` | 稳定 | 是 | import/export | 默认不用线性内存；支持 JS string builtins |
| `js` | 稳定 | 是 | import/export | 可输出 cjs / esm / iife |
| `c`（native） | 稳定 | 是 | extern "C" | release 用 C 后端；官方文档记「v0.10.4 起 macOS arm64 debug 默认新 native 后端」——**文档版本口径，本机未验证** |
| `llvm` | 实验 | 是 | **不支持 FFI** | 不可用于本项目 |

> 本机实测（S-15）：`moon build --target` 的合法值为 `wasm / wasm-gc / js / native / llvm / all`，
> 其中 `all` 可用于"一次构建全部后端"，对 M4 的多后端对比有直接价值。
> 版本号口径：本机报日期式版本（初测 `0.1.20260703`；2026-12-25 复核为 `0.1.20261207`，`moonc v1.0.0-rc2`）[S-15][S-34]，与文档中的 `v0.10.4` 编号不同源，涉及"从某版本起"的断言须现场核对。

> 结论：**跨后端对比是本项目独有卖点**，但也意味着 diff 必须绑定到具体 target。

## 2. FFI 能力（决定 bridge 可行性）[S-05]

| 能力 | 状态 | 证据/限制 |
| --- | --- | --- |
| 导入外部函数（C / JS / wasm） | 可用 | `#external` + `fn ... = "name"` 形式 |
| 声明外部类型 | 可用 | `#external type T` |
| 回调 | 可用 | 文档有 callbacks 章节 |
| 导出函数给宿主 | **js 已验证（native 静态库仍文档口径）** | `#export_name("x")` 要求 `pkgtype(kind: "foreign_library")`；`0.1.20260703` 曾拒绝 `pkgtype`/`is_main` [S-30]；`0.1.20261207` 起 `pkgtype(kind: "executable")` 可用 [S-34]；**W235 复核（`0.1.20261218`）：`pkgtype(kind: "foreign_library")` + `#export_name` 实测通过，js 产出 ESM `src.js`（`export { … as add }`）与带签名 `src.d.ts` [S-62]；native 静态库与 `moonbit_init` 仍未实测** |
| 按后端定制导出 | 可用 | `link.options.<backend>.exports`，支持改名 |
| native 产物形态 | **部分** | **只出静态库 `.a` / `.lib`，"does not produce a shared library such as a `.dll` or `.so`"** |
| native 宿主初始化 | **部分** | 宿主必须先调 `moonbit_init()`；需 `MOON_HOME/include` + `-lm` |
| 泛型/可选参数/方法 导出 | 缺 | 上述形式不可用于 `#export_name` |
| ABI 稳定性 | **部分** | 原文："aims to preserve ABI compatibility but does not guarantee it" |
| Python / Node 官方绑定框架（PyO3 / napi 等价物） | 缺 | 未找到官方等价物 |

## 3. 工具链命令（决定能自动化的验证环节）[S-06]

| 需求 | 命令 | 状态 |
| --- | --- | --- |
| 多后端构建 | `moon build --target <t>` | 可用 |
| 类型检查（不产对象文件） | `moon check --target <t>` | 可用 |
| 测试（可指定后端、可并行/串行） | `moon test --target <t> [-j N / --no-parallelize]` | 可用 |
| 覆盖率 | `moon coverage {analyze,report,clean}` | 可用 |
| 基准 | `moon bench` | 可用 |
| 接口契约导出 | `moon info` → `pkg.generated.mbti` | 可用（比 Rust 侧更直接） |
| 形式化验证 | `moon prove`（Why3） | 部分/实验 |
| 全局二进制安装 | `moon install`（支持 `--bin/--path/--rev/--branch/--tag`） | 可用 |
| 发布 | `moon publish` / `moon package` | 可用（**本机无 `deprecate` 子命令**） |
| 注册表检索 | ~~`moon search` / `moon view`~~ | **本机不存在**；改用 https://mooncakes.io/api/v0/search?kw= |
| 诊断解释 | `moon explain` / `moon doc` | 可用 |
| CLI 快照测试 | ~~`moon testcli`~~ | **本机不存在**（`moon -h` 无该子命令）；mooncram 需作为独立工具另行验证 |
| 测试快照更新 | `moon test -u/--update`、`--test-failure-json` | 可用（本机实测） |
| 直接跑 wasm 包 | `moon runwasm <pkg>`（`--experimental-policy` 传 moonrun TOML 策略） | 可用（本机实测）；对 wasm 回放有直接价值 |

## 4. 系统能力（决定 record 能否原生实现）

> **状态：Review。** 本节此前把 GitHub 开发仓 `main` 分支当作"随编译器发布的 core"，导致系统性误判（见 §4.1）。
> 以下标的"文档可用"表示官方文档/开发仓存在，但**未在本机 stable 工具链验证**。

### 4.1 本机实测（决定性证据）[S-23]

本机 `moon 0.1.20260703 (6fbf8c3 2026-07-03)`，`moonc v0.10.3`。
（2026-12-25 复核：`moon 0.1.20261207` / `moonc v1.0.0-rc2+ca74ebe6d`。**有效工具链的核心库是 `<SeekMoon>/toolchains/moonbit/windows-x64/lib/core`（77 包），已含 `async` 与 `diff`**；下文"本机不可用"只描述 2026-12-22 时的 `~/.moon/lib/core`（70 包旧副本），已不再是判据。`core/async/fs`、`process` 由 `#cfg(any(target="native", target="wasm"))` 门控，js 目标无这些 API；native 目标实测可 spawn 并捕获输出 [S-34]。）

```text
$ ls ~/.moon/lib/core
abort argparse array bench bigint bool buffer builtin byte bytes char cmp coverage debug deque
double encoding env error float hashmap hashset immut int int16 int64 internal json lazy
lazy_list list math option prelude priority_queue queue quickcheck random range ref result set
sorted_map sorted_set strconv string test tuple uint uint16 uint64 unit v128

$ moon check --target native        # import "moonbitlang/core/async/process"
Error: Cannot find import 'moonbitlang/core/async/process'

$ moon check --target native        # import "moonbitlang/core/diff"
Error: Cannot find import 'moonbitlang/core/diff'

$ moon check --target native        # import "moonbitlang/core/quickcheck"
（import 解析成功；仅报 "Unexpected main function in the non-main package"）

$ moon search async
Error: no such subcommand: `search`

$ moon add moonbitlang/async
failed to update registry, re-cloning   → 超时（120s）
```

| 结论 | 影响 |
| --- | --- |
| 随附 core **有**：`quickcheck` `test` `coverage` `argparse` `json` `bench` `encoding` `env` `random` `strconv` | 可直接依赖 |
| 随附 core **没有**：`async` `diff` `net` `mime` `compress` `crypto` `lexbuf` | 这些只见于仓库主干；**架构不能假定可用**（R-17） |
| `quickcheck` 的实际接口只有 `trait Arbitrary`、`gen`、`samples`（见 `pkg.generated.mbti`） | **没有 `Shrink` / `filter` / `check`** → 属性测试要自己写驱动 |
| `moon search` / `moon view` / `moon testcli` / `moon deprecate` 均不在本机子命令表 | 文档 [S-06] 与安装版本存在落差；脚本必须降级 |
| `moon test` 支持 `-u/--update`、`--test-failure-json`、`-j`、`--no-parallelize` | 快照更新与 CI 解析可用 |
| `moon runwasm` 可跑本地包/预构建 wasm，`--experimental-policy` 传 moonrun TOML | wasm 回放可走官方入口，不必只依赖 Node |
| `moon add moonbitlang/async` 在受限网络下会超时 | 依赖获取需要缓存与离线方案 |

### 4.2 `core/async`（开发仓形态，本机不可用）

GitHub `moonbitlang/core` 主干有 `async/`（475 文件），子包 `process / stdio / pipe / fs / socket / tls / http / websocket / signal / shell / tty / raw_fd / aqueue / semaphore` [S-18]。
第三方 `moonbitlang/async` README 声明："full support on **Wasm1/native** on Linux/MacOS/Windows, and **limited, browser-compatible** support on JavaScript backend" [S-07]。

| 判定 | 说明 |
| --- | --- |
| 能力存在性 | 文档可用（开发仓 + 第三方包） |
| 本机可用性 | **不可用**（import 失败、`moon add` 超时） |
| 方案处置 | 依赖锁版本 + 缓存；`platform` 虚拟包隔离；M1 首个 PR 必须在**干净环境**验证安装（R-17） |
| 2026-12-25 复核 | **有效工具链已随附 `core/async`**（`0.1.20261207`，native/wasm 可用；js 目标缺 `fs`/`process`）；M1 时的"不可用"只对旧副本 `~/.moon/lib/core` 成立 [S-34] |

### 4.3 其它标准库包（本机实测）

| 包 | 本机状态 | 能力 |
| --- | --- | --- |
| `core/quickcheck` | 可用（接口有限） | 仅 `Arbitrary` / `gen` / `samples`；**无 Shrink/filter** |
| `core/test` | 可用 | `inspect(x, content=...)` 快照 + `__snapshot__/` |
| `core/coverage` | 可用 | `CoverageCounter` |
| `core/argparse` | 可用 | CLI 解析与帮助渲染 |
| `core/json` | 可用 | JSON 解析/序列化 |
| `core/bench` | 可用 | 基准框架 |
| `core/diff` | **可用**（2026-12-25 复核：有效 core 77 包已含；2026-12-22 的旧副本无） | Myers/patience + hunk + 渲染 |
| `core/net/url` | **不可用** | URL 解析；需自建或用生态包 |
| `core/mime` `core/compress` `core/crypto` | **不可用** | 需自建或用生态包 |

**降级方案（M1 生效）**：
1. 文本差异：优先生态 `moonbit-community/piediff` / `bobzhang/difflib`；都不可得则实现"逐行比对 + 首个差异行列"最小版。
2. URL/HTTP 归一化：先用字符串处理 + 自建最小解析（仅覆盖 scheme/host/path/query）。
3. 哈希：用 `core/encoding` + 自建 sha256，或生态 `crypto` 包（待验证）。

### 4.4 凭据与网络

| 结论 | 依据 |
| --- | --- |
| 标准库不含 `net`/`http`/`tls` | 本机 core 清单 [S-23] |
| `core/async` 与 `moonbitlang/async` 提供完整网络栈（含 CONNECT 代理） | 开发仓与第三方 README [S-07][S-18] |
| 工具链版本必须记录进报告与 IR | R-02 / R-12 |

`moonbitlang/x` 提供 `fs` / `sys` / `path`(posix/win32) / `time` / `encoding` / `json5` / `uuid` 等基础件 [S-12]。
**未发现** `process` / `net` 相关包 → 进程与网络走 `core/async`。

## 5. 仍缺的能力（需自建，进入风险登记册）

| 缺口 | 影响 | 自建难度 |
| --- | --- | --- |
| MITM 证书生成 + TLS 中间人 + HTTP/2 | 无法做透明抓包，只能靠代理 + 显式配置 | 高 |
| 时钟/随机数/PID 等不确定性注入（faketime 级） | 回放不可重放 | 中（需 FFI 或参数注入）→ 组件 C2 |
| 文件副作用快照与 diff | 无法比对写文件行为 | 中 → 组件 C4 |
| 录制用例的自动最小化 | 录制体积大 | 中 → 组件 C6 |
| 属性测试 / fuzz 引擎 | ~~无底座~~ → **已有 `core/quickcheck`**；仍缺"跨进程变异输入生成" | 低（复用 quickcheck） |
| Python 侧可加载的 `.so` | 只能自写 C shim 包静态库 | 高（见 binding-strategy）→ 上游 issue C8 |

## 5.1 修正记录（自我纠错，保留以便追溯）

| 日期 | 原结论 | 修正后 | 依据 |
| --- | --- | --- | --- |
| 2026-12-22 | "fuzz / 属性测试底座缺失（社区仅 `quickcheck_statemachine`）" | **`core/quickcheck` 已提供 Arbitrary/Shrink/filter**；缺的只是"跨进程变异" | [S-17] |
| 2026-12-22 | "无 diff 库，需自建" | `core/diff` 已有 Myers/patience + hunk + 渲染；另有 `moondiff`/`piediff`/`difflib` 可选 | [S-17] [S-16] |
| 2026-12-22 | "async 是第三方库 `moonbitlang/async`" | **已在标准库 `core/async`**，第三方库仅作迁移兼容 | [S-18] |
| 2026-12-22 | "JS 解析必须走 Node 子进程" | 生态已有 `tree-sitter-javascript`（MoonBit 侧），但 TS 类型信息仍建议宿主侧（ADR-0006） | [S-16] |
| 2026-12-22 | "标准库已有 `core/async` / `core/diff`，可直接依赖" | **随附 core 不含二者**（本机实测 import 失败）；它们只存在于仓库主干。依赖需锁定版本或改用生态包 | [S-23] |
| 2026-12-22 | "用 `moon search` 检索注册表" | 本机无该子命令；检索改走 mooncakes.io 网站/API | [S-23] |
| 2026-12-22 | "`moon.pkg` 里写 `pkgtype(kind: \"foreign_library\")` 即可导出" | 本机工具链拒绝该键；且普通库包只产出 `.core`/`.mi`，不产 `.js`/`.exe` | [S-30] |
| 2026-12-25 | "本机 `moon.pkg` 不接受 `pkgtype` / `is_main` 键" | 升至 `0.1.20261207` 后 `pkgtype(kind: "executable")` 可编译、`is-main: true` 报弃用警告；`foreign_library` 导出仍未验证 | [S-34] |
| 2026-12-25 | "随附 core 无 `async` / `diff`（`~/.moon/lib/core` 实测）" | 有效工具链 `0.1.20261207` 的 `lib/core`（SeekMoon 目录，77 包）**已含 `async` 与 `diff`**；`~/.moon/lib/core` 是旧副本。`core/async/fs`、`process` 仅 native/wasm 可用，js 目标无 | [S-34] |

## 6. 生态体量（决定天花板）[S-08] [S-09] [S-10]

| 指标 | 数值 |
| --- | --- |
| GitHub `topic:moonbit` 仓库数 | 755 |
| 非官方最高星项目 | `moonbit-community/rabbita` 137★ |
| 官方核心库 | `moonbitlang/core` 1,290★ |
| 官方 agent 集成先例 | `moonbitlang/moonbit-agent-guide` 76★（SKILLs） |
| `moon` 构建工具自身语言构成 | Rust 8.59 MB / MoonBit 0.41 MB |

> 含义：用 MoonBit 写工程化 CLI 仍是少数派路径（连官方工具都是 Rust 写的），参考实现少、踩坑多；
> 同时用户基数限制商业化空间。

## 7. 语言语义相关（影响移植语义）

- 有 `try ... catch` + `suberror` + `raise`，但**错误类型必须写进签名**；跨语言"抛异常"需要映射规则 [S-11]。
- 无 class 继承体系（struct + trait + 方法），TS/Java 结构无法 1:1 对应 [S-11 相邻章节]。
- `moon info` 生成的 `.mbti` 是天然接口契约，可用于 `contract` 命令。
