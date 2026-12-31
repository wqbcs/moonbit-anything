![moonbit-anything：把程序逐块移植到 MoonBit，每一步都拿原程序的真实行为做对照](docs/assets/hero.svg)

[![ci](https://github.com/wqbcs/moonbit-anything/actions/workflows/ci.yml/badge.svg)](https://github.com/wqbcs/moonbit-anything/actions/workflows/ci.yml)
[![license](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)
[![moon](https://img.shields.io/badge/moon-0.1.20261218-6c5ce7.svg)](https://www.moonbitlang.com/)
[![docs](https://img.shields.io/badge/docs-spec--first-2f9e6f.svg)](docs/INDEX.md)

把程序逐块移植到 MoonBit，并在每一步拿原程序做对比验证。

跨语言重写最大的风险不是"写不出来"，而是"写出来了但悄悄变了行为"。
所以这里每一步移植都要拿原程序当 oracle 跑一遍，diff 不过 gate 就不算移植完。

方法论参考 [`erkamyaman/rust-anything`](https://github.com/erkamyaman/rust-anything)（record → port → replay → diff → gate，MIT），
代码为本仓库独立实现、未复制其代码；参考范围见 [`NOTICE`](NOTICE)。目标语言为 MoonBit。

## 现在能跑到什么程度

**当前阶段：纯函数判定核心 + CLI 已可端到端运行（25 个子命令）。**

- `moon test --target js` 509/509、`--target native` 529/529（2026-12-31 实测）。
- 状态与证据见 [`docs/04-process/status-audit.md`](docs/04-process/status-audit.md)，里程碑见 [`docs/05-roadmap/milestones.md`](docs/05-roadmap/milestones.md)。

## 30 秒跑一次

```bash
moon run --target native cmd/moonbit-anything -- diff hello --dir examples/hello
# 没有 C 工具链也可以：moon run --target js cmd/moonbit-anything -- diff hello --dir examples/hello
# 未证明：…（首行恒为"没证明什么"）
# unit=hello verdict=pass cases=1 matched=1 diff=0 skipped=0   → exit 0

moon run --target native cmd/moonbit-anything -- diff hello --dir examples/hello-fail
# 没有 C 工具链也可以：moon run --target js cmd/moonbit-anything -- diff hello --dir examples/hello-fail
# unit=hello verdict=fail cases=1 matched=0 diff=1 skipped=0   → exit 1

moon run --target native cmd/moonbit-anything -- contract hello --dir examples/hello
# contract: ok (2 file(s))   → exit 0；改一行录制后 gate 拒绝（contract-mismatch → exit 4）
```

`examples/hello/` 里的 `manifest.json` / `recording.jsonl` / `observed.jsonl` 都是合成数据。

## 闭环：record → port → replay → diff → gate

```mermaid
flowchart LR
  A["record<br/>录原程序行为"] --> B["port<br/>写 MoonBit 端口"]
  B --> C["replay<br/>内建回放器"]
  C --> D["diff<br/>逐点比对"]
  D --> E{"gate"}
  E -->|"pass"| F["exit 0"]
  E -->|"diff / 契约 / 构建失败"| G["exit 4"]
```

| 阶段 | 做什么 | 产出 |
| --- | --- | --- |
| `record` | 把原程序的行为录下来（输出、错误、退出码、副作用、HTTP 往返） | `recording.jsonl` |
| `port` | 用 MoonBit 重写同一块逻辑（`bridge` 可先出端口骨架） | `port/` |
| `replay` | 内建回放器把录制打到端口上，不依赖 Node 驱动脚本 | `observed.jsonl` |
| `diff` | 逐点比对录制与观测，第一行先说清"没证明什么" | verdict |
| `gate` | 把录制回放、构建质量、测试、人工豁免合成一个 CI 可用裁决 | exit 0 / 4 |

差异化：MoonBit 有 wasm / wasm-gc / js / native 四个可执行后端（另有实验 LLVM 后端，不支持 FFI）[S-05][S-15]，同一份原程序可以对着多个 target 各跑一遍对比。注意 wasm 的 `println` 依赖宿主导入，实用上受限 [S-05]。

## 完整能力清单（W / CS 编号）

写给追踪进度的读者：每个 W / CS 编号都对应 `docs/` 里的一条规格与一组测试。

<details>
<summary>展开：25 个子命令与全部能力项</summary>

现有：`record` / `diff` / `gate` / `selftest` / `contract` / `info` / `coverage` / `obligations` / `prove` / `setup` / `confidence` / `next` / `drift` / `mutate` / `inputs` / `bench` / `doctor` / `bridge` / `fuzz` / `reduce` / `scan` / `replay` / `app record` / `app replay` / `go` / `trace`；内建回放器（无 Node 驱动脚本，ADR-0010）；`gate` 可真实执行 `moon build/test`（`--port` 或 `manifest.port`；构建 target 可用 `manifest.port_target` 声明，缺省沿用评估 target，CS-49）与契约校验（`contract.json`）；`reduce` 把 fuzz 分歧输入归约到最小（ddmin + 独立确认）；`trace` 做仓库文档/测试自检；`record --http-proxy` 以本机显式 HTTP 代理捕获往返（仅 native，样例 `examples/http-crud`）；`record --inputs` 以输入集（`input-set@1`：`argv`、`stateful`（W37）或 `http`（W117），经内建回放器 / HTTP 计划回放产出观测并生成录制，仅 native）驱动；`inputs` 把外部测试/语料产出的输入种子（seed JSONL，四形状含 HTTP，W118）转成 `input-set@1`（样例 `examples/from-tests/`，`node:test` 外部测试 → seed → `inputs` → `record --inputs`；规格 `docs/03-spec/input-interop.md`）；`replay --plan` 直接接受 `input-set@1`（自动重编号 `c0001…`，W119）；`t=http` 录制可在 MoonBit HTTP 端口上回放（`replay` / `diff --replay` / `gate --replay`，仅 native；样例端口 `examples/http-crud/port/`）；HTTP 端口与 stateful 录制都可用变异计划做双侧 fuzz（`fuzz --original <entry> --port <entry>`，写 `fuzz.json` 与目标级 `fuzz.<target>.json`，读取按评估 target 隔离；stateful 用 `kind=stateful` 计划项与单端口 JSON 行协议回放；MoonBit native 状态端口样例 `examples/stateful/port-moonbit/`，原生可执行文件直接作 `--entry`，DR-25）；`reduce` 支持 call/http/stateful 三类计划（stateful 输出 `kind:"stateful"` 的 `reduction@1`）；JS 语义陷阱套件（`examples/js-semantics/`：Node 原程序 oracle ↔ MoonBit native 端口，10 个陷阱用例 + 反例 `port-wrong.js`，规格 `docs/03-spec/js-semantics.md`）；录制/比较路径占位符闭环（`$ROOT`/`$HOME`/`$TMP`，归一化第 5 步，CS-50）；归一化第 7 步耗时/内存数字（`<ms>`/`<mb>`，header `nondeterministic` 声明 `elapsed`/`memory`，CS-51）；`record --nondeterministic <csv>` 声明非确定维度并同步 manifest（MF-13 不一致警告，CS-52）；W42 反假绿加固：`selftest` fail-closed、`--accept-known-diffs` 严格十进制、`--allow-fallback` 未接线 fail-fast、空契约/未签名文件命中、strict 不登记未放行 `loosened`、confidence 构建未执行披露（CS-53/CS-54）；9 个样例 + CI（含 W59 跨 OS `platform-matrix` job）；根目录提供 GitHub Action（`action.yml`，composite：构建 CLI 后以 `inputs.args` 调用；远端已验证——`action-smoke` job 在真实 runner 上用 `uses: ./` 跑通）；内建回放按 `watch_files` 采集 observed `expect.files`（`replay` 未传 `--watch-files` 时自动读录制同目录 manifest，其余 `diff`/`gate --replay`/`drift`/`fuzz`/`reduce`/`bench` 读 manifest、`record --inputs` 透传；W61/W62/W64/W76/W77 / CS-66/CS-67/CS-69/CS-81/CS-82；call/HTTP/stateful 回放均已采集（HTTP/stateful 基目录 CLI cwd））。

实现形态（[ADR-0008](docs/adr/0008-m1-file-io-first.md) → [ADR-0010](docs/adr/0010-driver-in-moonbit.md)）：纯函数判定链无 IO 依赖；回放驱动已迁入 MoonBit（`replay` 子命令，旧 `driver/driver.mjs`/`bridge/extract-ir.mjs` 已删）；共享组件已拆为独立包 `src/core/proc_capture`（C4，进程捕获）与 `src/core/harness`（C1，回放共享层），CLI 只做接线；`core/async` 只在 native/wasm 目标提供（[S-34]），js 后端回放/构建阶段经 Node 调用。
首次引入 registry 依赖 `gmlewis/sha256@0.18.4`（契约指纹，[ADR-0013](docs/adr/0013-recording-integrity-contract.md)）。
任何代码必须先在 `docs/` 里有对应规格，否则不写。

</details>

## 从零创建最小端口（约 2 分钟）

以下示例在临时目录 `m3-trial/` 中完成（不要从 `examples/` 复制代码；完整步骤见 `skills/record-fixture` 与 `skills/port-unit`）：

1. 写原程序 `m3-trial/original.mjs`（`hello <name>`、`add <a> <b>`、未知命令写 stderr 并 exit 2）和输入集 `m3-trial/input-set.json`（3 条 `kind=argv` 项）。
2. 录原程序为 unit：
   ```bash
   moon run --target native cmd/moonbit-anything -- record m3-trial \
     --dir m3-trial/unit --inputs m3-trial/input-set.json \
     --entry m3-trial/original.mjs --observed m3-trial/original-observed.jsonl \
     --target native --pin-clock 2026-01-01T00:00:00Z
   ```
3. （可选）生成端口骨架：`mkdir -p m3-trial/skeleton` 后
   `moon run --target native cmd/moonbit-anything -- bridge m3-trial --dir m3-trial/unit --out m3-trial/skeleton --force`
   （`<out>/src` 由 bridge 自己建）；
   `call`/argv 录制也可直接写可执行端口。
4. 写 MoonBit 端口 `m3-trial/port/`：`moon.pkg` 用 `pkgtype(kind: "executable")` 与 `supported_targets = "+native"`，`main.mbt` 读 `@env.args()` 实现三个分支，并加一个白盒测试 `main_wbtest.mbt`（gate 会跑 `moon test`，无用例视为失败）：
   ```bash
   (cd m3-trial/port && moon build --target native --release)
   # 可执行路径见 moon build 的 Artifacts 行（如 _build/native/release/build/m3_trial_port.exe）
   ```
5. 用内建回放器产出端口观测并比对：
   ```bash
   moon run --target native cmd/moonbit-anything -- replay m3-trial/unit/recording.jsonl \
     --entry m3-trial/port/_build/native/release/build/m3_trial_port.exe \
     --out m3-trial/unit/observed.jsonl
   moon run --target native cmd/moonbit-anything -- diff m3-trial --dir m3-trial/unit
   # 期望：verdict=pass cases=3 matched=3 diff=0
   ```
6. 用 gate 把构建/测试证据一起裁决：
   ```bash
   moon run --target native cmd/moonbit-anything -- gate m3-trial --dir m3-trial/unit \
     --port m3-trial/port
   # 期望：verdict=pass，not_proven 不含“端口构建/测试：未执行”，退出码 0
   ```

实测记录（2026-12-25，Windows x64，moon 0.1.20261218）：从写原程序到 gate exit 0 共用时约 1.7 分钟（工具链构建约 0.5 s），diff 3/3 pass。

## 与既有项目的关系

- **语言内**的验证（单元测试、属性测试、覆盖率、语言内差分仲裁、报告格式）：交给 `moon test` / `core/quickcheck` / `moontest` [S-46]；本项目不重复实现语言内测试。
- **同语言跨后端**（native/js/wasm/wasm-gc）录制比较：交给 `casekit` [S-42]；本项目做的是**跨语言**（JS/TS 原程序 vs MoonBit 端口），两者分层互补。
- **差分归约**：`moonsmith` [S-43] 提供 MoonBit 差分执行框架与首次分歧归约；本项目借鉴其"候选 → 独立确认 → 存证"流程，`reduce` 面向录制回放的 argv/stdin 最小化，不引入其引擎。
- **变异测试**：`turtles` [S-44] 用源码变异找语言内测试盲点；本项目的 `selftest` 是植假端口/篡改录制验证工具自身反造假（互补，不重复造 `mutate` 子命令）。
- **跨语言**的端口验证（拿另一个语言的原程序当 oracle）与裁决 gate：由本项目提供；报告投影沿用 JUnit/TAP/SARIF/CTRF 习惯。
- 本项目的中间件（C4 `proc-capture`、C1 `harness`、录制、非确定性钉住、绑定生成、发布自动化）会作为**独立组件**回馈生态，规则见
  [`docs/06-ecosystem/contribution-charter.md`](docs/06-ecosystem/contribution-charter.md)。来源编号见 [`docs/00-research/sources.md`](docs/00-research/sources.md)。

## 文档地图

| 入口 | 内容 |
| --- | --- |
| [`docs/INDEX.md`](docs/INDEX.md) | 全量文档索引与状态 |
| [`docs/00-research/`](docs/00-research/) | 前置调研：对标分析、MoonBit 能力盘点、风险、来源台账 |
| [`docs/01-product/`](docs/01-product/) | PRD、CLI 对外契约 |
| [`docs/02-architecture/`](docs/02-architecture/) | 架构、绑定策略 |
| [`docs/03-spec/`](docs/03-spec/) | 录制格式、判定规则（可执行规格） |
| [`docs/04-process/`](docs/04-process/) | 文档驱动开发流程 |
| [`docs/06-ecosystem/`](docs/06-ecosystem/) | 生态贡献章程、组件清单、工具链用法 |
| [`skills/`](skills/) | 面向 agent 的三个流程：port-unit / review-diff / record-fixture |
| [`docs/adr/`](docs/adr/) | 架构决策记录 |
| [`docs/05-roadmap/`](docs/05-roadmap/) | 里程碑与验收门槛 |

## 事实基线

本仓库所有技术断言都必须在 `docs/00-research/sources.md` 找到来源。
调研快照时间：**2026-12-22**。工具链复核：`moon 0.1.20261218` / `moonc v1.0.0-rc3`（2026-12-25 本机 `moon version --all`，[S-62]）。超过 60 天的能力断言在使用前需复核。

## 非目标（首版明确不做）

- 不做 Rust / Python / Go 作为**目标语言**（只做 MoonBit）
- 不做 SaaS、账号体系、遥测、云端报表

## 许可

Apache-2.0，见 [`LICENSE`](LICENSE) 与 [`NOTICE`](NOTICE)（方法论参考范围）。不使用 `rust-anything` 的代码，只借它的流程骨架。
