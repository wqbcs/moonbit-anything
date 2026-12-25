# 难题 → 可独立贡献的组件清单

> 状态：Approved · 2026-12-22 · 治理规则见 `contribution-charter.md`
> 原则：每个组件都能**脱离 `moonbit-anything` 独立存在**；每个组件对应一个真实难题（风险编号可追）。

## 总览

| ID | 组件 | 形态 | 对应难题 | 优先级 | 里程碑 |
| --- | --- | --- | --- | --- | --- |
| C1 | `mbt-anything-harness` | 社区包 | 进程级 record/replay（R-05 相邻） | P0 | M1 |
| C2 | `deterministic` | 社区包（薄层） | 非确定性钉住（R-06） | P0 | M1 |
| C3 | `mbti-bindgen` | 独立工具 + 库 | 绑定骨架生成（R-01） | P1 | M3 |
| C4 | `proc-capture` | 社区包 | stdio/退出码/副作用采集与归一化 | P0 | M1 |
| C5 | `verdict-report`（schema 包） | 规范 + 校验包 | 跨语言报告无统一 schema | P1 | M2 |
| C6 | `fixture-guard` | 社区包 | 夹具脱敏与最小化（RF-20…RF-23） | P2 | M3 |
| C7 | `moon-dist` | 独立工具 | MoonBit 二进制多平台发布（无 cargo-dist 等价物） | P2 | M2.5 |
| C8 | `native-shared-lib` | **上游 issue/RFC** | native 无 `.so`/`.dll`（R-01 根因） | P1 | M4 |
| C9 | `js-semantics` | 社区包（大） | JS 语义 oracle（对标 `crates/js-compat`） | P3 | M5+ |
| C10 | `mooncram` 行为回放扩展 | 上游 PR | CLI 快照测试缺"行为"维度 | P2 | M4 |
| C11 | `platform-io` | 社区包（virtual 实现） | 标准库无 fs/io，CLI 无法读文件（R-20） | P0 | M1.5 |

---

## C1 `mbt-anything-harness`

**难题**：MoonBit 生态里没有"驱动外部进程并记录其行为"的库。现有录制库（`mooncassette`、`chenqi-arch` 的 HTTP 录制）都在语言内 [S-16]。

**API 草案**

```moonbit
// 录制
let rec = @harness.recorder(unit="my-cli", target=Js)
rec.call(entry="dist/index.js", argv=["--help"], stdin="")
for action in rec.actions() { println(action.to_jsonl()) }
rec.save(".mbt-anything/units/my-cli/recording.jsonl")

// 回放
let rp = @harness.replayer(recording=".../recording.jsonl")
for d in rp.diff() { println(d.kind) }
```

**依赖**：异步 IO（`core/async` 或 `moonbitlang/async`，**本机均未验证可用**，见 R-17）、`core/json`（本机可用）。
**兜底**：若 IO 依赖不可得，C1 先只实现"录制文件的读/写/比对"，把驱动交给宿主脚本。
**实现状态（2026-12-25，IP-16）**：共享层已落地为模块内独立包 `src/core/harness`（`replay_to_observed_native` / `replay_plan_native` / `write_replay_output`，复用 C4 `proc_capture`）；CLI 的 `replay` / `diff --replay` / `reduce` 使用同一实现而非复制；js 后端报 `Toolchain`。独立发布为社区包（包边界/发布流程）仍是后续。
**验收**：
- 录制/回放同一 Node CLI，三次运行结果字节一致
- 支持 `$undefined` 等跨语言哨兵（RF-30）
- 1000 条动作回放 < 10s（仅 IO 部分）
**拆包价值**：任何 MoonBit 项目想"录制第三方 CLI 行为做回归"，都能直接用。

---

## C2 `deterministic`

**难题**：回放不可重放的根因是时间/随机/PID/TZ。core 与 `async` 没有统一入口；`moontest` 只在测试进程内提供 `FakeClock`。

**API 草案**

```moonbit
let scope = @deterministic.scope(clock="2026-01-01T00:00:00Z", tz="UTC", seed=42)
scope.now()            // 固定时间
scope.random_int(1, 6) // 由 seed 决定
scope.pid()            // 固定假 PID
scope.env()            // 注入 TZ/LANG 等白名单
```

**依赖**：`core/random`（本机可用）+ 时间源（`core/time` 或 `async`，未验证）。
**验收**：同一 seed 下 100 次调用序列完全一致；不改变未注入时的默认行为。
**上游路径**：先以独立包发布；若 `async` 提供注入点，再提 PR 合并（章程 §4 上游优先）。

---

## C3 `mbti-bindgen`

**难题**：`.mbti` 是 MoonBit 的天然接口契约（`moon info` 产出 [S-06]），但没有工具把它变成"宿主可调的骨架"。

**能力**：
1. 读 `pkg.generated.mbti` → 生成 `foreign_library` 包的 `#export_name` 包装（拭平泛型/可选参数，见 S-05 的限制）
2. 生成 Node(ESM) 与 C 宿主两侧的调用样板
3. 生成 `.d.ts`（js 后端）与 `moonbit_anything.h`（native 静态库）

**验收**：对一个含 5 个导出函数的包，生成代码可直接 `moon build --target js` 并被 Node 调用成功。
**风险**：ABI 不保证 → 生成物必须带"工具链版本"指纹并对不匹配告警。

---

## C4 `proc-capture`

**难题**：采集 stdout/stderr/exit/信号/声明文件，且要处理二进制、超大输出、编码、ANSI、截断。

**要点**：`>1 MiB` 截断 + 位置信息（RF-15）；二进制走 base64（RF-14）；ANSI 剥离可配置（VR 归一化第 2 步）。
**验收**：10 MB 输出不 OOM；含 `\0` 的输出可逐字节还原。
**实现状态（2026-12-25，IP-16）**：已落地为模块内独立包 `src/core/proc_capture`：`CapturedStream` / `CapturedStreamInfo` / `CapturedProcess` / `CaptureOutcome`；纯函数 `captured_stream_info` 负责 RF-14（合法 UTF-8 → 文本，非法 UTF-8 → `{"b64"}`，含 NUL 文本可还原）与 RF-15（超限截断 + 原始字节数，截断落在多字节码点中间时回退 3 字节）；native `run` 负责超时、最小必要环境（DR-12）、临时 stdin 文件与清理、启动失败；js 报 spawn-failed。CLI 的 replay / gate / version 探测 / `record --http-proxy` 共用该实现。

---

## C5 `verdict-report`（schema 包）

**难题**：差异报告是人机双读的，各工具各写一套。生态里 `moontest` 已支持 TAP 14 / JUnit / CTRF / SARIF 输出 [S-16]，说明"报告格式"是被认可的生态需求。

**产出**：
- `moonbit-anything/report@1` 的 JSON Schema（发布为独立文件 + 校验包）
- 转换器：我们的报告 → JUnit / TAP / SARIF（复用生态习惯，避免自成一套）

**验收**：schema 通过 `Omochice/schema` 校验；转换后的 JUnit 能被 GitHub Actions 直接展示。

---

## C6 `fixture-guard`

**难题**：录制文件天然带敏感信息；`--save-cases` 的安全闸（RF-20）需要真实的扫描能力。

**能力**：路径占位符化（RF-21）、env 白名单（RF-22）、密钥模式扫描（RF-23）、录制最小化（删掉不影响判定的动作）。
**验收**：对含 20 类常见密钥样例的录制，扫描零漏报（用合成数据构造，不引入真实密钥）。

---

## C7 `moon-dist`

**难题**：Rust 有 `cargo-dist`，MoonBit 没有等价物；而 ADR-0004 要求我们出四个平台的二进制。

**能力**：矩阵构建（Linux x64 / macOS arm64+x64 / Windows x64）→ 产物归档 → 校验和 → Homebrew formula / Scoop manifest / deb 包骨架 → GitHub Release 资产。
**依赖**：`hustcer/setup-moonbit@v1`（Actions 环境）[S-22]。
**验收**：一次 tag 推送产出 4 平台产物 + 三个包管理清单，且安装后 `--version` 一致。

---

## C8 `native-shared-lib`（上游 issue/RFC）

**难题**：native `foreign_library` 只出静态库，官方明确不产 `.so`/`.dll` [S-05]。这直接卡住 Python/Go 等语言的嵌入路径。

**提案内容**：
- 场景：嵌入式宿主（Python ctypes / Go cgo / JVM JNI）需要动态库
- 最小请求：`pkgtype(kind: "foreign_library")` + `link.native.shared = true` 产出 `.so`/`.dylib`/`.dll`，并导出 `moonbit_init`
- 附带说明：ABI 免责声明可保留，但需给出"符号命名稳定规则"

**交付**：issue（含最小复现仓库）+ 若上游接受则配套 PR。
**验收**：issue 有上游维护者回应（接受/拒绝/需 RFC 都算完成本轮）。

---

## C9 `js-semantics`

**难题**：TS/JS → MoonBit 的语义鸿沟集中在 number（IEEE754 + 大整数边界）、string（UTF-16 vs UTF-8 码点）、regexp、Date/时区。

对标项目为此单独做了 `crates/js-compat` 并有 `node_oracle` 测试 [S-20]。
**建议**：不追求一次做完；先做 `number` 与 `string`，用 Node 作为 oracle 生成对照表（与我们的方法论同源）。
**风险**：体量大，容易变成"再造一个 JS 引擎"（`dowdiness/js_engine` 已存在 [S-16]）→ 应先评估能否复用其实现。

---

## C10 `mooncram` 行为回放扩展（上游 PR）

**难题**：`moon testcli`（mooncram）擅长"命令 + 输入 + 输出"的快照，但不表达"外部进程行为"与"副作用"。

**提案**：给 mooncram 增加 `--record-from <cmd>` 与 `--replay <recording>` 两个模式（或提供插件钩子），使 CLI 快照能覆盖退出码/文件副作用。
**验收**：在 mooncram 仓库提 PR 或 issue；若被拒，C1 独立承担该能力。

---

## 依赖顺序

```
C2 ─┐
C4 ─┼─> C1 ─> moonbit-anything(M1)
    │        └─> C5 ─> moonbit-anything(M2)
C7 ─┘
C3 ─────────────> moonbit-anything(M3)
C6 ─────────────> moonbit-anything(M3)
C8 ─────────────> (解锁 Python/Go，M4+)
C10 ────────────> (与 C1 二选一，视上游态度)
C9 ─────────────> (M5+，需先评估复用)
```

---

## C11 `platform-io`

**难题**：随附 core 无 `fs`/`io`（[S-23]），任何 MoonBit CLI 都要自己解决"读一个文件"。

**API 草案**（与 ADR-0009 冻结的接口一致）

```moonbit
pub fn read_text_file(path : String) -> String raise EngineError
pub fn write_text_file(path : String, content : String) -> Unit raise EngineError
pub fn argv() -> Array[String]
```

**实现矩阵**

| 后端 | 实现 |
| --- | --- |
| `native` | C FFI：`fopen/fread/fclose`（需 `#borrow` + NUL 结尾字符串，S-33） |
| `js` | `@js` 导入 Node `fs.readFileSync` |
| `test` | 内存实现（`virtual` + `overrides`），CI 无文件系统也能跑 |

**验收**：
- 读 1 MiB 文件不 OOM，内容逐字节一致（含 UTF-8 与 ` `）
- 路径不存在时返回 `Io`（退出码 3），不 panic
- `moon test --target native` 与 `--target js` 双绿

**未验证**：NUL 结尾与 `fread` 的完整链路（`puts` 探针已暴露问题，S-33）
