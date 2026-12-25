# 状态审计（2026-12-22）

> 状态：Approved · 2026-12-22 · 最近复核：2026-12-25

> 目的：对照代码实际行为核实文档里的"已完成"声明，把夸大或过期表述改正。
> 方法：逐项跑命令取证据，而不是读文档自证。

## 1. 能力清单与证据

| 能力 | 证据（可复现） | 结论 |
| --- | --- | --- |
| 判定链（parse → compare → judge → report） | `moon test` js 176 / native 177 | 完成 |
| 归一化 | 1 CRLF / 2 ANSI / 3 行尾空白 / 4 收尾换行 / 5 路径占位符 / 6 时间戳 / 8 HTTP 头 / 9 路径排序 / 10 浮点 | **部分**（仅缺 7 数字） |
| `record` | CI `record produces manifest + recording` | 完成 |
| `record --http-proxy`（IP-13） | `http_proxy_test.mbt` 7 则（URL `$PORT`、头归一、body 哈希/明文/b64、目标解析、闸门校验）；CLI 实测：两次代理捕获 → `diff` pass + `loosened=["http-headers"]`；无 `--save-cases` 时 body 为 `{"sha256","bytes"}`；`--save-cases` 单独 / `--synthetic` 单独 / `--target wasm-gc` → exit 2；js 后端 → exit 3；CONNECT → 501 + exit 3；CI `http-crud` 与 `record --http-proxy hashes bodies` 步骤 | 完成 |
| 组件拆包 C4/C1（IP-16） | `src/core/proc_capture`（纯函数 RF-14 b64 / RF-15 截断 / 多字节边界；native 超时、最小 env、临时 stdin；4 则测试）+ `src/core/harness`（回放共享层，复用 C4）；CLI 的 replay/gate/version/`record --http-proxy` 共用；二进制 stdout replay 实测输出 `{"b64":"/wD+"}`（不丢字节）；`moon test` js 275/275、native 277/277 | 完成 |
| fuzz 结果持久化（IP-18 部分） | `fuzz --original/--port`（CS-29）执行计划并写 `fuzz.json`（`moonbit-anything/fuzz@1`）；`coverage`/`confidence` 读取（缺失 → not run；非法 → InvalidFormat）；`confidence` 在 mismatches>0 时 `verdict=fail` 且 `not_proven` 写明；`contract` 签名 `fuzz.json` 并拒绝篡改；`fuzz_report_test.mbt` 4 则 | 完成 |
| 声明选项收口（CS-30） | `selftest --only <tactic>`（封闭集，未知 → Usage 2）；`bridge --lang js`（其它 → Usage 2）、`--target <js\|native>`（写入 `moon.mod` 的 `preferred_target`，wasm-gc/其它 → Usage 2）；`record --pin-clock <iso8601>`（校验 ISO-8601，写入 `pins.clock`，缺省 `2026-01-01T00:00:00Z`）；`selftest_test`/`bridge_test`/`record_test` 各 +1 则，`cli_args_test` 更新 | 完成 |
| info manifest/offline（CS-31） | `info --json` 未给 unit → manifest=null/offline=true；给 unit → 读 manifest 摘要 `{unit,targets}`（缺失 → Io 3；校验失败 → InvalidFormat 4）；`MBT_ANY_OFFLINE` 已读取（0/false/no/off → offline=false）；`info_test.mbt` 3 则 | 完成 |
| stateful 协议错位对齐（DR-22） | `harness/replay.mbt` 读完响应后非阻塞 `peek(0ms)` 探测已缓冲多余行 → 标记后续动作 `protocol-desync`（当前动作保留）；`harness/replay_test.mbt` 1 则（node 不可用则跳过）；`driver-contract` §5 与 ADR-0010 同步对齐；examples/stateful README 陈旧 RF-28 说明修正 | 完成 |
| 性能基线警报 + CLI 失败路径反例（IP-18） | `perf_test.mbt`（1000 条动作解析+比对+裁决 < 5s，`@async.now`）；CI `CLI failure paths` 步骤覆盖：CS-17 未实现选项 exit 2/stdout 空/stderr 含选项名、缺 unit exit 2、缺 manifest + `--json` exit 3 且 `error.code=io`/stderr 空、非法录制 exit 4 `invalid-format`、fuzz 单侧参数与非法 `--per-input` exit 2 且不写 plan 文件、selftest 未知 tactic exit 2、info 缺 manifest exit 3 `io` | 完成 |
| 文档状态/索引勾选脚本化（IP-15 剩余） | `trace` 新增 docs 清单自检（`missing_from_index`/`missing_status`/`index_dangling_links`）并纳入 `--check`；`status-audit.md`/`sources.md` 补状态行；`INDEX.md` 补 `contest-fit.md`/`interop-and-formats.md`；`trace --root . --check` docs total=53 全零；`trace_test.mbt` +1 则 | 完成 |
| `record --inputs`（CS-32） | `input_set_test.mbt` 2 则（重编号/字段透传 + 6 类非法 → 4）；CLI 实测：`record hello --inputs … --entry examples/hello/port.js --pin-clock 2026-01-01T00:00:00Z` → exit 0，observed `c0001 argv=[]`/`c0002 argv=["--help"]`，随后 `replay` exit 0；`--http-proxy`+`--inputs` → exit 2；unit 不一致 → exit 4；js 后端 → exit 3；CI `record --inputs drives entry from an input-set` 与 failure path（kind=http → 4） | 完成 |
| HTTP 录制回放（IP-20 / CS-33） | `http_replay_test.mbt` 3 则 + `harness/replay_test.mbt` 1 则（无 node 跳过）；CLI 实测 `diff http-crud --dir examples/http-crud --replay <port>` → verdict=pass cases=2 matched=2；`replay --entry examples/hello/port.js --timeout 1500` → `port-exited`；请求体哈希形态 → `unreplayable-body`；CI `HTTP port replay` | 完成 |
| 选项面清零（ADR-0014 / CS-34） | `record --from-tests` 撤回：不在任何白名单，传入按 CS-17 报 `Usage` 2 且 stderr 含选项名（既有 `cli_args_test` 与 CI `CLI failure paths` 断言不变）；输入集唯一入口 `input-set@1` + `record --inputs`（CS-32）；cli-surface 偏差段清零（无未接线选项） | 完成 |
| HTTP 输入变异与计划回放（IP-21 / CS-37） | `build_fuzz_plan` 支持 `t=http`（`kind=http` 计划项，RF-47 配方）；`plan_is_http`/`parse_http_plan_actions`；`harness` 抽 `replay_http_actions_native` 并让 `replay --plan` 自动分流（DR-31）；新增 `examples/http-crud/server-port.js`（原程序 PORT 契约包装）；`fuzz_test`/`http_replay_test` 各 +1 则 + harness 扩展；CLI 实测 `fuzz http-crud --original server-port.js --port <port> --per-input 2` → cases=4 mismatches=0 passed，坏端口 → mismatches=4；stateful fuzz → 4；reduce http → 4；CI `HTTP port replay` + failure path | 完成 |
| bridge 非 call 录制拒绝（BG-18 / CS-36） | `generate_port` 遇 `t=http`/`ctor`/`method` → `InvalidFormat` 4（不写骨架）；`bridge_test.mbt` +1 则；CI `CLI failure paths`（bridge http-crud → 4、stderr 含「bridge 录制模式仅支持 call 录制」且不写 src/port.mbt）；`gate --replay` HTTP 实测 verdict=pass（contract 校验通过 + not_proven 含构建缺口） | 完成 |
| `--pin-clock` 透传 observed（W17） | `proxy_observed_text(clock~)` 写入 observed header `pins.clock`；`record --http-proxy --pin-clock X` 的 observed 与 recording header 一致；`http_proxy_test` 既有用例扩展断言 | 完成 |
| `diff` / `gate` | `examples/hello`→0、`hello-fail`→1（native/js） | 完成 |
| gate 消费 fuzz.json + HTTP 样例全证据（W19 / CS-29） | `main` gate 加载 `load_fuzz_summary` 并传给三处 `run_unit`：mismatches>0 → `verdict=fail`（退出 1），passed → `not_proven` 第四维「已运行 N 条，无不一致」；`examples/http-crud` 改为 `--target native` + `manifest.port=examples/http-crud/port`，实测 `gate http-crud --replay <port>` → pass 且无「端口构建/测试：未执行」；CI HTTP 步骤断言 gate 构建证据 + fuzz passed/mismatches 对 gate 的影响 | 完成 |
| `selftest` | CLI 实测 7/7 `rejected`（含 `tamper-record`） | 完成 |
| `coverage` / `confidence` | 真实覆盖/证据（`coverage@1`）：`coverage hello --json` 与 `confidence hello --json` 实测；CI smoke | 完成（IP-14） |
| `bridge`（录制模式） | 生成 4 文件，`moon check` 通过 | 完成 |
| `bridge --ir` | `examples/text` 生成 `slugify(input : String)`、`add(a : Double, b : Double)`，编译通过 | 完成（文本级提取） |
| `fuzz`（计划 + 执行） | `examples/fuzz` → CI 断言退出码 1 | 完成 |
| 报告投影 | JUnit/TAP/SARIF/CTRF 四路文件非空（CI） | 完成 |
| `replay` 子命令（原 driver） | `replay <recording> --entry <port> --out <observed>`：one-shot / `--plan` / stateful 三条路径实测；`driver/driver.mjs` 已删 | 完成 |
| gate 构建/测试（IP-19） | `gate --port <dir>` / manifest.port：真实执行 `moon build --target T --release` + `moon test --target T`（native 与 js 后端均可）；失败 → `kind=build` + `$.build`；未声明端口包 → `not_proven` 缺口行 | 完成 |
| 录制完整性契约（IP-11） | `contract.json`（SHA-256，`gmlewis/sha256@0.18.4`）；`contract` 命令校验/`--write`；`record` 自动签名；`gate` 不匹配 → `Contract` 4（`contract-mismatch`），缺失 → `not_proven` 未签名行；示例 5 个单元已签名 | 完成 |
| 平台层 | native（libc）/ js（Node fs）/ 内存 三实现 | 完成 |

## 2. 本次审计发现并修正的偏差

| 偏差 | 修正 |
| --- | --- |
| M1 验收写"`diff` 必须 `<loc>` 定位准确"，但 CS-12 明确 M1 不产出 `loc` | 验收措辞改为"报出差异"，并注明 loc 的规格依据 |
| M1.5 三条验收实际早已达成却未勾选 | 按证据勾选（真实文件、退出码 3、release 产物） |
| M2 "6 类造假 100% 被拒"已达成却未勾选 | 勾选并附 CLI 实测证据 |
| M2 "豁免 >20% 告警"文档读起来像已完成 | 改为"核心已实现，CLI/报告未呈现"，保持未勾选 |
| `architecture.md` 说 `fuzz`"执行侧待 driver"，而 driver `--plan` 已实现 | 状态改为完成，并注明由 driver 承担 |
| `cli-surface.md` 仍把 `fuzz` 列在"保留（未实现）" | 移出保留项，并说明 `bench` 仍未包装 |
| `architecture.md` 说 bridge"只按 action id 生成桩" | 更正为"`--ir` 已按真实导出面造桩；录制模式仍按 id" |

## 3. 仍然为真的"未完成"

| 项 | 说明 |
| --- | --- |
| 归一化第 7 步 | 内存/耗时类数字（`<ms>`/`<mb>`）未实现 |
| 归一化第 5 步（跨机还原） | 已支持 CLI 注入 `PathRoots`（HOME/ROOT/TMP），但正确性取决于用户提供的根与实际路径一致 |
| `.mbti` 驱动签名 | 未实现（当前用源文件文本提取，ADR-0006 的宿主 IR 路径） |
| MoonBit 端口的 JS 包装入口 | 内建 `replay` 只能执行 Node 脚本或直接可执行入口；`bridge` 尚未生成包装入口，需手写（DR-25） |
| ~~bridge 非法类名~~ | **已修**（BG-16）：`3DThing` → `X3DThing`、`3d-render` → `x3d_render`、重名追加 `_2`；敌意输入生成物实测可编译 |
| agent 30 分钟试用 | 工具链部分已测 ≈0.6 s；**实现耗时仍未做真实 agent 计时** |
| skill 走查 | 3 个 skill 已写并过一轮评审，仍需真实使用者验证 |

> §1 的"已完成"项不再重复出现在本表；曾列出但已完成的（豁免告警、压测、RF-28、driver 有状态回放、http-crud、scan、skills、class→struct）已移入 §1 证据清单。

## 4. 纪律结论

- **勾选即证据**：里程碑的每个 `[x]` 都必须能指到一条可复现命令或 CI 步骤；当前共 21 个勾选项，均满足。
- **"部分完成"必须写明缺哪几步**（如归一化 10 步里只做了 3 步），禁止用"已完成"概括。
- 本文件应随每次里程碑验收更新；发现文档与代码不一致时，**先改文档再改代码**（DDR §4）。

## 5. 2026-12-25 复核与文档对齐

> 触发：工具链从 `0.1.20260703` 升到 `0.1.20261207`；且 README / milestones / contest-fit / traceability 的首屏仍是"M0 无代码"口径。
> 方法不变：逐项跑命令取证据。

### 5.1 复核证据

| 项 | 命令 / 方法 | 结果 |
| --- | --- | --- |
| 工具链 | `moon version --all` | `moon 0.1.20261207 (454d7df 2026-12-07)`、`moonc v1.0.0-rc2+ca74ebe6d`、`moonrun 0.1.20261207`（[S-34]） |
| 随附 core | 查 `moon version --all` 指向的 SeekMoon 工具链 `lib/core` + scratch 工程实测 | **已含 `async` / `diff`**（77 包）；`~/.moon/lib/core`（70 包）是旧副本、不可作判据；native 可 import `core/async/process`+`fs` 并 `@process.run("moon", ["version"])` 成功，js 目标同 import 失败（`fs`/`process` 由 `#cfg(any(target="native", target="wasm"))` 门控）[S-34] |
| 单元测试 | `moon test --target js` / `--target native` | js 211/211、native 212/212，均 exit 0 |
| CLI 端到端 | `moon run --target native … -- diff hello --dir examples/hello` | exit 0，`verdict=pass cases=1 matched=1 diff=0`；首行 `未证明：…` |
| CLI 端到端（差异） | 同上 `--dir examples/hello-fail` | exit 1，`verdict=fail diff=1` |
| selftest | `… -- selftest` | 6/6 `rejected`，exit 0 |
| js 后端 CLI | `moon run --target js … -- diff hello` | exit 0 |
| `pkgtype` 能力 | 临时工程 `pkgtype(kind: "executable")` + `moon check --target native` | **已可用**（`0.1.20260703` 时被拒）；`is-main: true` 可用但报弃用警告 [0027] |
| 弃用 API | `moon test` / `moon run` 警告输出 | `StringBuilder::new()`、`.view()` 报弃用 [0020]；`core/double`、`core/encoding/utf8` 未使用告警 [0029]；部分测试未限定包名 [0025] |
| 本机前置 | `moon version --all`、`git --version`、Node `realpath`、`moon build --target native --release`、`moon fmt --check`、registry HTTP | moon 0.1.20261207 / moonc v1.0.0-rc2 / moonrun 0.1.20261207；Node 24.18.0（`C:\nvm4w\nodejs` → `D:\nvm\v24.18.0`，npm 11.16.0）；git 2.53.0.windows.2；release exe 已产出；`fmt --check` exit 0；mooncakes.io 可达（HTTP 200）；`~/.moon/bin` 另有一套旧工具链（PATH 中排在 SeekMoon 之后） |

### 5.2 本轮对齐的文档

| 文件 | 原偏差 | 已改 |
| --- | --- | --- |
| `README.md` | 首屏"Phase 0，只有文档没有代码"；第二个示例命令误用 `examples/hello` | 写当前阶段（M0–M2 完成 / M3 进行中）、实测命令与测试数；示例改为 `examples/hello-fail`；补上游参考范围与工具链复核日期 |
| `05-roadmap/milestones.md` | M0 标"当前阶段"；M1 仍写"进行中"；M2 未标状态；工具链版本过期 | 顶部加"当前状态（2026-12-25）"；M0/M2 标已完成、M3 标进行中；M1 段落改为落点；工具链写复核值 |
| `05-roadmap/contest-fit.md` | §1 现状表仍写"0 行代码 / 无 LICENSE / 无 CI / 无示例" | §1 逐行改成本机可核对现状；§2 冲突标已解决/未处置；§6 第 7 项更新 |
| `04-process/traceability.md` | 首屏"M0 阶段无代码" | 改现状；测试数补 2026-12-25 复核 |
| `INDEX.md` | 全部 `Approved` 且未说明为何没有 `Implemented` | 写 `Implemented` 的判定口径与当前结论（各前缀仍有 TODO） |
| `01-product/cli-surface.md` | 未记选项面与探测的实现偏差 | 补"已知实现偏差（2026-12-25）" |
| `02-architecture/build-and-run.md` | 环境前置写 `0.1.20260703` | 更新为复核版本并保留原验证版本 |
| `00-research/sources.md` | 工具链实测只有 2026-12-22 的 [S-15] | 新增 [S-34]（2026-12-25 复核 + `pkgtype` 探针） |
| `00-research/moonbit-capability-audit.md`、`06-ecosystem/toolchain-and-tools.md` | "本机不接受 `pkgtype`" 的结论已过时 | 加复核结论与修正记录行；历史实测保留 |
| `00-research/blockers-and-risks.md` | R-19 只写"0 行代码" | 补"现状（2026-12-25）" |
| `cmd/moonbit-anything/main.mbt` | `fuzz` 仍打印"执行侧待 driver 支持 `--plan`"，与 cli-surface / architecture 的"已端到端可用"矛盾 | 去掉过期括注（仅文案，无行为变化） |

### 5.3 复核后仍未对齐（不得勾选）

| 项 | 说明 |
| --- | --- |
| 工具链版本硬编码 | `main.mbt` 写死 `moon_version="0.1.20260703"`（`info` 输出与 `record`/`diff`/`confidence` 写入的 `toolchain.moon`）。**升级需与 `examples/*/manifest.json` 及规格示例联动**（`unit.mbt` 会比对 manifest 的 `toolchain.moon`），并应改为真实探测（CS-10 / BR-17 目前只部分满足） |
| 编译警告 | **已解决（见 §6）**；仍待做：CI 的 `moon check` 加 `--deny-warn`（IP-05） |
| 豁免 >20% 告警 | 核心、报告 `warnings[]` 与 CLI 人读首行都已呈现（`pipeline.mbt`、`report.mbt`、`print_human`），单测断言 `exemption-ratio`；**缺 CLI 级 >20% 样例的端到端覆盖**（§2 那条"CLI/报告未呈现"的修正已过时） |
| 仓库卫生 | 工作区仍无 `.git`；根目录遗留 `fs_probe_test.tmp` / `fs_probe_empty.tmp`；`.mbt-anything/` 本地证据目录 |
| ADR-0008 的前提 | "`core/async` 不可用"在 `0.1.20261207` 上只对 js 目标成立，native/wasm 已可用；已立 ADR-0010 决定迁移：**extract-ir 与 driver 均已迁入 MoonBit（IP-07 / IP-06，见 §6）**，仓库内 Node 脚本归零；`platform_*` FFI 用法迁移仍待后续 ADR |
| 覆盖统计 | `traceability.md` §3 仍是 2026-12-22 手工基线（无 `tools/` 脚本） |

## 6. 2026-12-25 改进计划 W1 落地

> 依据：`docs/05-roadmap/improvement-plan.md` W1（IP-01 / IP-02 / IP-03）+ ADR-0010/0011。
> 每项都跑命令取证据；提交哈希来自 `git log --oneline`。

| 项 | 完成内容 | 证据（可复现） |
| --- | --- | --- |
| IP-01 git 基线 | `git init`；`.gitignore` 加 `.openseek/`、`.homegraph/`、`*.tmp`；删除根目录 `fs_probe_*.tmp`；基线提交 `5833470` | `git log --oneline` → 基线 + 后续提交；`git status` 干净 |
| IP-02 警告清零 | `StringBuilder::new()`→`StringBuilder()`、`.view()`→`.clamped_view()`、删未用导入（`double` 改为 `for "test"`，`utf8` 改为 `#cfg(target="native")`）、测试补 `@model.` 限定；`moon fmt` 已跑 | `moon check --target js` / `--target native` 均 **0 warning**；`moon test` js **213/213**、native **214/214** |
| IP-03 选项 fail-fast | 新增 `allowed_flag_names` / `ParsedArgs::flag_names` / `validate_flags`（纯函数层）；`main.mbt` 在解析后调用；新增 CS-17 / ER-14 规则与 ADR-0011；`cli_args_test.mbt` 新增 2 则测试 | 单测通过；CLI 实测 `diff hello --dir examples/hello --strict` → `moonbit-anything: 未实现的选项: --strict（子命令: diff；见 docs/01-product/cli-surface.md CS-17）`，exit 2；`--dir examples/hello` 仍 exit 0、`hello-fail` 仍 exit 1、`selftest` 6/6 rejected exit 0 |
| 计划与调研 | 新增 `05-roadmap/improvement-plan.md`（IP-01…IP-18 + 定位自审 + 外部调研复用表）；新增 [S-35]–[S-47] 来源；新增 ADR-0010/0011 | 提交 `0bdf16b`（docs）、`85a7b4b`（chore：警告清零） |
| IP-05 CI 加固 | 三处 setup-moonbit 钉 `version: 0.1.20261207`；`moon check --deny-warn`；`moon fmt --check` | 本地 `moon check --deny-warn --target js/native` 通过；`moon fmt --check` exit 0；CI 远端未触发（无远端仓库） |
| IP-04 版本真实探测（ADR-0012） | 新增 `version.mbt`（`parse_moon_version`/`parse_node_version`/`resolve_moon_version`）与 `version_probe.mbt`（native `core/async/process`、js Node `child_process`、`MBT_ANY_MOON_VERSION` 覆盖）；`main` 改 async；`info --json` 输出 CS-10/BR-17 字段；`diff --strict` 已接（IP-09 部分） | `moon check --deny-warn --target js/native` 0 warning；`moon test` js 217/217、native 218/218；`info --json`（native 与 js）→ `"moon": "0.1.20261207"`、`"node": "24.18.0"`；`diff hello --json` 的 `toolchain.moon` 同名；5 个 examples manifest 已同步 |
| IP-09 续（`--root`/`--report`） | 新增 `paths.mbt`（`default_unit_dir`；`--dir` > `--root`/`MBT_ANY_ROOT` > 默认）；gate 支持 `--report <path>` 写 report@1；白名单同步 | `paths_test.mbt` 1 则；`moon test` js 218/218、native 219/219；CLI 实测 `diff --root .ci-root` → exit 3 且消息含 `.ci-root/.mbt-anything/units/hello/manifest.json`；`gate --report` 写出 461B report@1；`diff --dir --root` exit 0 |
| IP-10 部分（ER-09 + CS-18） | `die` 改 stderr（native fd 2 按 `#cfg(platform=...)` 分流 `_write`/`write`；js `process.stderr`）；`--help`/`-h`/`help` 打印用法到 stdout 并 exit 0（`help_text` 纯函数 + 1 则测试）；`moon check --deny-warn --target js/native` 0 warning | `moon test` js 219/219、native 220/220；CLI 实测错误路径：exit 3、stdout 为空、stderr `moonbit-anything: 文件不存在: …`；`--help`/`diff --help`/`help` 均 exit 0 且 stdout 含用法；`diff hello` 仍 exit 0 |
| IP-09 `--max-report`（CS-19） | 新增 `resolve_max_report`（默认 50 / 正整数校验）与 `limit_report_diffs`（截断 diffs + `truncated{shown,total}`，counts 不变）；白名单仅 diff 放开 | `max_report_test.mbt` 2 则；CLI 实测 `diff --json --max-report 1` exit 0、`--max-report 0` exit 2（stderr 提示）、`gate --max-report` exit 2；`moon test` js 221/221、native 222/222 |
| IP-10 人读差异明细 | 新增 `report.human_diff_lines`（case_id/kind/path/expected/actual + CS-19 上限/省略提示）并接入 diff/gate 人读模式（not_proven 仍为首行） | `human_diff_test.mbt` 2 则；CLI 实测 `diff hello-fail`：exit 1，stdout 含 `diff case=c0001 kind=exit` 与 `path=$ expected=0 actual=1`；`diff hello` 仍 exit 0；`moon test` js 223/223、native 224/224；0 warning |
| IP-08 部分（CS-12 loc） | 新增 `first_diff_location` / `field_diff_loc`：report@1 的 `$.stdout`/`$.stderr` 差异带 `loc{line,column}`；人读明细追加 `loc=行:列`；exit 差异不产出 loc | `loc_test.mbt` 2 则；`moon test` js 225/225、native 226/226；`moon check --deny-warn` 0 warning |
| IP-07 IR 提取器 MoonBit 化 | 新增 `ir_extract.mbt`（export function / `export const` 箭头 / `export class` 的 constructor 与方法、untyped 登记、真实 toolchain.moon）；`bridge --entry <ts/js>` 接线；CI 步骤改用 `--entry`；删除 `bridge/extract-ir.mjs` | `ir_extract_test.mbt` 2 则；CLI 实测 `bridge text --entry examples/text/text.ts` → 4 文件且骨架含 `slugify(input : String)`；`untyped.ts` → `UNTYPED.md` 含 `arrow-params-untyped`；`moon test` js 227/227、native 228/228；0 warning |
| IP-06 第一阶段（内建回放器：one-shot + stateful） | 新增 `replay.mbt`（one-shot 解析/observed 行/DR-07 截断 + stateful 解析/请求行/expect 助手）+ `replay_runner.mbt`（native `core/async/process`+`fs` 逐条 spawn、超时、启动失败、`--timeout`、1 MiB 截断；stateful 单端口 JSON 行协议：超时/not-executed、bad-response、port-exited、spawn-failed）+ `FileSystem::with_override`；`diff/gate --replay <entry>` 接线；CS-20 写入规格；CI 加两条 `--replay` 步骤 | `replay_test.mbt` 5 则；CLI 实测 `diff hello --replay port.js` exit 0（matched=1）、`diff stateful --replay port.js` exit 0（cases=3 matched=3）、`gate … --replay` exit 0、`--timeout 0` exit 2；`moon test` js 232/232、native 233/233；0 warning |
| IP-06 完成（`replay` 子命令 + `--plan`，删 `driver.mjs`） | `replay.mbt` 新增 `PlanItem`/`parse_plan_items`（DR-16/DR-18，非法 id → `InvalidFormat` 4）/`observed_plan_line`；`replay_runner.mbt` 抽出 `run_capture` 供 one-shot/plan 共用，新增 `replay_plan_native` 与 `write_replay_output`（DR-13 `.tmp`+rename）；`cli_args` 新增 `Replay` 子命令（白名单 entry/plan/out/timeout）与帮助；`main.mbt` 接线；`driver/driver.mjs` 删除；CI 全部改走 `replay` | `replay_test.mbt` 6 则；CLI 实测 `replay examples/hello/recording.jsonl --entry port.js --out …` → exit 0（`wrote 1 action(s)`）、stateful → exit 0（3 actions，与 `observed.jsonl` 逐字相同）、`replay --plan` 双跑 fuzz → `diff` exit 1（`kind=stdout … loc=1:1`）；`diff hello/stateful --replay` exit 0；`moon test` js 233/233、native 234/234；0 warning |
| IP-09/IP-10/IP-19 登记（`gate --target`、`--json` 错误对象、`--no-color`） | `run_unit(target?)` 按 manifest 选录制与 `observed.<T>.jsonl`；`report.error_report_json`/`group_target_reports`；`main` 的 `ErrorMode`/`die_with` 实现 ER-15；`gate --target <js\|native\|all>`（分组报告、最差 verdict、互斥校验）；gate `not_proven` 固定追加 IP-19 缺口行；`--no-color` 全局保留选项；`fuzz` 提示改为 `replay --plan` | `error_report_test` 2 则 + `run_test` 2 则；CLI 实测：`gate hello --json` verdict=pass 且 not_proven 含缺口行；`gate hello --target all --json` 分组；multi 双 target `--target all --json` exit 1（js pass/native fail）；`gate … --target native --json` exit 4 且 stdout 为 `invalid-format` 错误对象、stderr 空；`diff --json --max-report 0` exit 2 `usage`；`coverage --json` 缺失 exit 3 `io`；`--target wasm-gc`/`all --replay`/`all --report-junit` exit 2；`diff --no-color` exit 0；`moon test` js 237/237、native 238/238；0 warning |
| IP-19 gate 真实构建/测试 | `manifest.mbt` 新增可选 `port`（MF-16）；`paths.resolve_port_dir`（`--port` > manifest.port）；`pipeline/unit/run` 透传 `build_detail`（`kind=build` 带 `$.build` 首条错误/摘要）；`cmd/.../gate_runner.mbt`（native `core/async/process` + `with_timeout_opt` 300s；js Node `spawnSync`）；`main.gate_build_test` 与单/多 target 接线；`die_with(context=…)` 给 `error.context.command`；`cli_args` gate 白名单加 `port` 与帮助；未声明端口包时 `not_proven` 改文案为「未声明端口包」 | `manifest_test` 1 则、`paths_test` 1 则、`run_test` 1 则；CLI 实测（临时端口包）：good → exit 0 且无缺口行；broken（类型错）→ exit 1 + `kind=build` + `path=$.build`；testfail → exit 1 + `moon test: total=1 passed=0 failed=1`；notests → exit 1（未跑用例不算通过）；manifest.port 路径 → exit 0；无 `--port` → 缺口行；`diff --port` → exit 2；js 后端 CLI `gate --port` → exit 0；缺失端口目录 + `--json` → exit 3 `Toolchain` 且 `error.context.command` 为 `moon build --target js --release`；`moon test` js 240/240、native 241/241；0 warning |
| IP-11 录制完整性契约（ADR-0013） | `moon.mod` 加 `gmlewis/sha256@0.18.4`；`contract.mbt`（`sha256_hex`/`contract_text`/`verify_contract`）；`error.mbt` 加 `Contract(String)`（exit 4，`contract-mismatch`）；`selftest` 第 7 类 `tamper-record`；`cli_args` 加 `Contract` 子命令（dir/root/write）与帮助；`main.mbt` 加 `contract` 命令、`record` 写 `contract.json`、`gate_verify_contract` 与未签名 `not_proven` 行；5 个样例补 `contract.json`；CI 加篡改断言与 record 断言；文档 `contract.md`/ADR-0013/多份同步 | `contract_test` 3 则 + selftest/error/cli_args 更新；CLI 实测：5 个示例 `contract --write`；`contract hello` → `contract: ok (1 file(s))`；`gate hello` 无未签名行且 pass；篡改录制 → `contract`/`gate` 均 exit 4（`--json` `contract-mismatch` 错误对象）；删录制 → 「缺失文件」；未签名单元 → gate pass + 未签名行；缺 contract.json → exit 2；`record` 自动写 contract.json；known-diffs 篡改命中；重签后行为不一致 → gate exit 1（正常 diff fail）；`selftest` 7 类全 rejected；`moon test` js 244/244、native 245/245；0 warning |
| IP-08 完成（CS-12 扩展 + CS-25 上下文） | `report.mbt`：`field_diff_loc` 泛化为可解码字符串值对（含 body-field/http-header）；`context_lines_for_field` 用 `core/diff` Myers 生成 unified 上下文（context=2、≤ 3 块、截断 120 字）；`expected=`/`actual=` 人读截断；`model/moon.pkg` 引入 `core/diff`；不改 report@1 schema（不加 context） | `context_test.mbt` 5 则；CLI 实测：多行 stdout diff → `loc=3:1` + `@@ -1,4 +1,4 @@` + `-gamma`/`+GAMMA`；http-crud body 差异 → `kind=body-field` + `loc=1:18` + body 上下文；`--json` 不含 `@@`；`diff hello-fail` 仍 exit 1；`moon test` js 249/249、native 250/250；0 warning |
| IP-12 fuzz 归约（RD-01…RD-07） | `reduction.mbt`（`ReduceInput` 助手、`reduce_plan_text` 单-item c9999、`expect_of_observed_line`、`expects_differ`、`reduction_json`）；`cmd/.../reduce_runner.mbt`（单候选两侧评估、码点 ddmin、argv-drop→argv-shrink→stdin-shrink→独立确认、预算耗尽/未确认语义）；`cli_args` 新增 `Reduce` 子命令与帮助；`reduce` 接线（缺参/`--budget` 校验、`.tmp`+rename 写盘）；测试 `reduction_test.mbt` 3 则 | CLI 实测 examples/fuzz：`reduce … --per-input 1 --budget 40` → exit 0，`source argv=["ax"] stdin="xx"` → `reduced argv=[] stdin="x"`，`confirmed=true`，4/40 评估，steps 含 `argv-drop+ stdin-shrink+ stdin-shrink- confirm-reduced+`；`--port original.js` → `diverges=false confirmed=false evaluations=0`；`--budget 1` → `diverges=true confirmed=false budget_exhausted=true evaluations=1`；缺 `--original`/`--budget 0`/`--json`/无 unit 均 exit 2；js 后端 → exit 3 Toolchain「仅支持 native」；`moon test` js 252/252、native 253/253；0 warning |
| IP-14 真实覆盖/置信度 + VR-37 error 归类 | `analysis.mbt` 重构（真实 dimensions/surfaces、`analyze_coverage(observed~)`、`valid_evidence`、`error_diff_case_ids`、`coverage_json` coverage@1）；`not_proven_from` 输出真实未覆盖维度/观测面；`compare_expect` 新增 `expect.error` 优先归类（error/error-missing 单条 + `$.error`）；`main` coverage/confidence 接线（confidence 合入 verdict/not_proven） | `analysis_test` +5、`compare_test` +2；CLI 实测：`coverage hello --json` → schema/observed true/error_branches 0/0/dims argv,stdin,env 0/1/surfaces exit+stdout checked/evidence 2（surface:exit、surface:stdout）/fuzz status not run；`confidence hello --json` → +verdict pass+not_proven 4；临时单元 error 分支 → 1/2 + 证据仅 c0001:error-branch:TypeError；无 observed → covered 0 且无 error-branch 证据；confidence not_proven 含「错误分支未覆盖 (1/2)」；`moon test` js 259/259、native 260/260；0 warning |
| IP-15 trace 仓库自检 | 新增 `trace.mbt`（规则 ID/测试数/traceability 引用解析与报告）与 `cmd/.../trace_runner.mbt`（native 遍历）；`cli_args` 新增 `Trace` 子命令（root/json/check）与帮助；`main` 接线 | `trace_test` 4 则 + `cli_args_test` 1 则；CLI 实测 `trace --root .` → `tests=266 files=48`、`rules=333`、`mentioned=107 untraced=226 dangling_rules=0 dangling_test_files=0`；`trace --check` exit 0；`moon test` js 264/264、native 265/265；0 warning |
| IP-13 `record --http-proxy`（显式代理捕获取证） | `http_proxy.mbt`（`ProxyCapture`、`proxy_rewrite_url_port`（RF-41）、`proxy_target_url`（RF-40）、请求/响应头归一（RF-42，hop-by-hop 丢弃、易变头保留）、`proxy_body_json`（RF-18：`sha256`+`bytes` / 明文 / `b64`）、`proxy_capture_actions`/`proxy_observed_text`、`validate_save_cases`/`resolve_proxy_target`（RF-20/RF-44））；`cmd/.../http_proxy_runner.mbt`（native：`@http.Server` 监听 127.0.0.1:0、`HTTP_PROXY` 环境变量运行 `--entry`、缓冲转发上游、响应 `connection: close`、CONNECT → 501 + 失败、30s 超时、哑连接唤醒 accept 收敛；js 报 Toolchain）；`cli_args` record 白名单加 `http-proxy/save-cases/synthetic/target`；`main` 代理模式接线；`examples/http-crud/client.mjs` 取代 `capture.mjs`（已删），样例录制重生成（`$PORT` + 请求头） | `http_proxy_test.mbt` 7 则 + `cli_args_test` 白名单更新；CLI 实测：两次捕获（不同端口/date/etag）→ `diff http-crud` exit 0 且 `loosened=["http-headers"]`；无 `--save-cases` → body `{"sha256","bytes"}`；`--save-cases`/`--synthetic` 单独 → exit 2；`--target wasm-gc` → exit 2；js 后端 → exit 3；CONNECT → 501 + exit 3；`moon test` js 271/271、native 272/272；0 warning |
| IP-16 组件拆包（C4 `proc-capture` + C1 `harness`） | `src/core/proc_capture/`（C4：`CapturedStream`/`CapturedStreamInfo`/`CapturedProcess`/`CaptureOutcome`、`captured_stream_info`（RF-14 b64 + RF-15 截断 + 多字节边界）、`minimal_env`（DR-12）、native `run`（超时/临时 stdin/启动失败）、js 报 spawn-failed，独立包不依赖 CLI/model）；`src/core/harness/`（C1：`replay_to_observed_native`/`replay_plan_native`/`write_replay_output`，复用 proc_capture；js 报 Toolchain）；`model/replay.mbt` 新增 `observed_call_line_json`/`observed_plan_line_json`（RF-14 流可为 `{"b64"}`）；cmd 删除 `replay_runner*.mbt`，gate/version/http-proxy 改走 `@proc_capture` | `proc_capture_test.mbt` 3 则 + native 1 则；`replay_test` +1 则；CLI 实测：`gate hello`、`diff --replay hello/stateful`、`replay --plan`、`replay`、`info --json`、`record --http-proxy` 均 exit 0；二进制 stdout（ff 00 fe）经 replay 输出 `{"b64":"/wD+"}`；`moon test` js 275/275、native 277/277；0 warning |
| IP-17 文档互指与定位说明 | README「与既有项目的关系」与 PRD §2.6 表：明确与 `moontest`（语言内测试）、`casekit`（同语言跨后端）、`moonsmith`（差分归约流程）、`turtles`（源码变异测试）的边界与来源编号 [S-46][S-42][S-43][S-44]；一句话边界同期更新 | 文档审阅：四项目逐条边界 + 来源编号可查（`sources.md` 存在 S-42…S-46） |
| IP-18（部分）fuzz 结果持久化 | `model/fuzz_report.mbt`（`fuzz_file`/`fuzz_status`/`fuzz_report_json`/`parse_fuzz_report`/`load_fuzz_summary`；status↔mismatches 一致性校验）；`evaluate_unit`/`run_unit` 透传 `fuzz?`；`main`：`fuzz --original/--port` 执行（`@harness.replay_plan_native` 两遍 + `diff_recordings`）写 `fuzz.json`、`coverage`/`confidence` 读取并传入（mismatches>0 → fail）、`contract`/`record`/`gate` 把存在的 `fuzz.json` 纳入契约；`cli_args` fuzz 白名单加 `original/port` + 帮助；CI 两步骤（mismatches 断言 + hello fuzz passed / confidence ran / contract 含 fuzz.json） | `fuzz_report_test.mbt` 4 则；CLI 实测：hello fuzz → cases=1 mismatches=0 status=passed；coverage/confidence `fuzz.ran=true` 与真实 `not_proven` 行；`confidence` exit 0；examples/fuzz → status=mismatches、confidence verdict=fail exit 1；单侧 flag → exit 2；js → exit 3；`contract --write` 含 fuzz.json（2 files）、篡改 → exit 4 |
| W6 声明选项收口（CS-30） | `selftest.run_only`（未知 tactic → Usage 2）；`bridge.resolve_bridge_lang/resolve_bridge_target` + `generate_port`/`generate_port_from_ir` 的 `target~`（写入 moon.mod preferred_target）；`record.validate_pin_clock` + `record_from_observed(clock~)`（写入 pins.clock）；`cli_args` 白名单（record pin-clock / selftest only / bridge lang,target）+ 帮助更新；文档 cli-surface（CS-30 + record/selftest/bridge 节 + 偏差段）、bridge-output（BG-17） | `selftest_test`/`bridge_test`/`record_test` 各 +1 则 + `cli_args_test` 更新；CLI 实测：`selftest --only tamper-record` → `tamper-record: rejected` exit 0，未知 tactic exit 2，全量 7/7 rejected；`bridge --lang js --target native` → moon.mod `preferred_target = "native"`，`--lang ts`/`--target wasm-gc` exit 2；`record --pin-clock 2026-02-03T04:05:06Z` → header clock 同名，非法时间 exit 2 |
| W7 info manifest/offline（CS-31） | `model/info.mbt`（`offline_from_env`、`manifest_summary_json`、`info_json`）；`main` info 支持 `[<unit>] [--dir|--root] [--json]`（读 manifest 摘要，人读追加 `manifest: <json>`、`offline=`）；`cli_args` info 白名单加 `dir`/`root`、帮助更新；文档 cli-surface（CS-10 加 offline、CS-31、§1 网络行、§4 env、info 节、偏差③） | `info_test.mbt` 3 则；CLI 实测：`info --json` manifest=null/offline=true；`info hello --dir examples/hello --json` → manifest={unit:hello,targets:[js]}，人读含 manifest；`MBT_ANY_OFFLINE=0` → offline=false；`info nope --dir examples/hello` → exit 4 InvalidFormat；默认根缺文件 → exit 3 Io |
| W8 stateful protocol-desync 对齐 | `harness/replay.mbt` 新增 `stateful_has_pending`（`peek` + 0ms 超时）并在状态机中处理 `protocol-desync`（后续动作不发送请求、直接记错）；`driver-contract` §5 改写、ADR-0010 注记对齐、`examples/stateful/README` 陈旧说明修正 | `harness/replay_test.mbt` 1 则：构造多写一行的端口，observed 为 c0001 ok、c0002/c0003 `{"error":"protocol-desync"}`；正常 stateful 示例回放仍 exit 0 |
| W9 IP-18 剩余（性能基线 + CLI 失败路径） | `model/perf_test.mbt`（1000 条动作 < 5s，`@async.now`）；`main.fuzz_per_input` 非法 → Usage 2；fuzz `--original/--port` 校验前置（不写 plan 文件）；CI `CLI failure paths` 步骤覆盖七类错误路径（退出码 / stdout 空 / stderr 或 --json error.code） | `perf_test.mbt` 1 则（js/native 均通过）；本地实跑 7 条错误路径与 CI 断言一致；`moon test` js 286/286、native 289/289；0 warning |
| W10 IP-15 剩余（文档状态/索引勾选脚本化） | `trace.mbt` 新增 `trace_docs_inventory`（INDEX 覆盖/状态行/INDEX 相对链接悬空）并加入 `trace@1` 的 `docs` 段与摘要行；`main` trace `--check` 将文档问题计入 exit 1；修复 `status-audit.md`/`sources.md` 缺状态行与 `INDEX.md` 缺 `contest-fit.md`/`interop-and-formats.md` 条目；文档 cli-surface（trace 节 + CS-27） | `trace_test.mbt` +1 则；CLI 实测 `trace --root . --check`：docs total=53 missing_from_index=0 missing_status=0 index_dangling_links=0；`moon test` js 287/287、native 290/290；0 warning |
| W11 CS-32 `record --inputs`（输入集驱动录制） | 新增 `model/input_set.mbt`（`input_set_to_plan_text`：`input-set@1` 校验 schema/unit/items/id 形态/仅 `kind=argv`/argv 字符串数组/cwd/env 类型；按 items 顺序重编号为 `c0001…`，输出回放器 plan 文本）；`cli_args` record 白名单加 `inputs` + 帮助；`main` record 新增 inputs 分支（与 `--http-proxy` 互斥 → 2；`--observed` 为输出路径；`--target` 经 `resolve_proxy_target` 缺省 js；`--save-cases/--synthetic` 拒绝 → 2；合成 header 调 `@harness.replay_plan_native` 产出 observed 后走 `record_from_observed`；无观测 → 4）；文档 cli-surface（CS-32 + record 节 + 偏差段收敛为 `--from-tests`）、recording-format（RF-32 改写 + RF-T17）、traceability、status-audit；CI 新增 `record --inputs drives entry from an input-set` 与 failure path（kind=http → 4） | `input_set_test.mbt` 2 则 + `cli_args_test` 更新；CLI 实测：`record hello --inputs … --entry examples/hello/port.js --observed … --pin-clock 2026-01-01T00:00:00Z` → exit 0，observed c0001 `argv=[]`/c0002 `argv=["--help"]`，随后 `replay` exit 0；`--http-proxy`+`--inputs` → exit 2；unit 不一致 → exit 4 `input-set: unit 不一致: other != hello`；js 后端 → exit 3；`moon test` js 289/289、native 292/292；0 warning |
| W12 HTTP 录制回放（IP-20 / CS-33） | `http_replay.mbt` + `http_replay_test.mbt` 3 则（录制识别/动作解析与混合动作拒绝、`$PORT` 重写仅 loopback、observed body 形态镜像与响应头归一）；`harness/replay.mbt` 新增 `replay_http_native`（`PORT` 注入、就绪探测、逐条重放、日志排空）；`harness/replay_test.mbt` +1 则（native；无 node 跳过）；新增样例端口 `examples/http-crud/port/`（MoonBit HTTP 服务）；CLI 实测：`diff http-crud --dir examples/http-crud --replay <port.exe>` → verdict=pass cases=2 matched=2（`loosened=["http-headers"]`），不监听端口入口 `replay --timeout 1500` → observed `{"error":"port-exited"}` 且 `diff` exit 1；CI `HTTP port replay` 步骤 | 完成 |
| W13 ADR-0014 撤回 `record --from-tests`（CS-34，选项面清零） | 新增 `docs/adr/0014-retire-record-from-tests.md`；`cli-surface` 移除 `--from-tests` 选项行、偏差段改为“无未接线选项”、新增 CS-34；`recording-format` RF-32/§3.5 改写；`INDEX` 登记 ADR-0014；`improvement-plan` IP-09 状态清零；无行为变化（该选项从未进白名单，仍按 CS-17 exit 2 且 stderr 含选项名，`cli_args_test`/CI 断言不变） | 文档与 `trace --check` 实测：docs total 54 全零、dangling_rules=0；`moon test` js 292/292、native 296/296；0 warning |
| W14 fuzz 拒绝非 call 录制（CS-35 / RF-45） | `model/fuzz.mbt` 的 `build_fuzz_plan` 校验动作 `t`：仅允许 `call`，遇 `http`/`ctor`/`method` 报 `InvalidFormat`（`fuzz`/`reduce` 均经 `die_engine` → 4，不写 plan/reduction）；文档 cli-surface（fuzz 节 + CS-35）、recording-format（RF-45 + RF-T19）、traceability、status-audit | `fuzz_test.mbt` +1 则（http → 4、ctor → 4）；CI failure path 新增 fuzz http-crud → 4 且不写 plan；`moon test` js 293/293、native 297/297；0 warning |
| W15 HTTP 回放请求体哈希显式拒绝（DR-28 细化） | `harness/replay.mbt`：`request_body_bytes` 失败（哈希形态 `input.body`）改记 `{"error":"unreplayable-body"}`（原笼统 `request-failed`）；文档 driver-contract DR-28、cli-surface CS-33、recording-format RF-T18 补该语义 | 实测：未开 `--save-cases` 的 http-crud 录制 `diff --replay <port>` 报 `unreplayable-body`（exit 1，不静默通过）；harness 测试扩展（同 1 则）断言该码；CI `HTTP port replay` 增加 hashed 录制断言；`moon test` js 293/293、native 297/297；0 warning |
| W16 bridge 拒绝非 call 录制（BG-18 / CS-36）+ gate --replay HTTP CI | `model/bridge.mbt` 的 `generate_port` 校验动作 `kind`：仅允许 `call`，遇 `http`/`ctor`/`method` 抛 `InvalidFormat`（在写文件前失败，CLI → 4）；`bridge_test.mbt` +1 则；CI `HTTP port replay` 增 `gate http-crud --replay <port> --json` 断言（verdict=pass + 构建缺口 not_proven），`CLI failure paths` 增 bridge http-crud → 4 且不写骨架；文档 bridge-output（BG-18 + BG-T05）、cli-surface（bridge 状态 + CS-36）、traceability、status-audit | `bridge_test.mbt` +1 则（http → 4、ctor → 4）；本地实测：`gate http-crud --dir examples/http-crud --replay <port> --json` → exit 0、verdict=pass、not_proven 含「端口构建/测试：未执行」；bridge http-crud → exit 4、stderr 含约定文案、未写 src/port.mbt；`moon test` js 294/294、native 298/298；0 warning |
| W18 HTTP 输入变异与计划回放（IP-21 / CS-37 / DR-31） | `model/fuzz.mbt`：`build_fuzz_plan` 支持 `http` 录制（`http_plan_item` 配方：体加 x / 删末字符 / URL +`/__fuzz__` / `OPTIONS` 空体；deterministic）；stateful 或 call+http 混合 → 4；`model/http_replay.mbt`：`plan_is_http` + `parse_http_plan_actions`；`harness/replay.mbt`：抽 `replay_http_actions_native`，`replay_plan_native` 遇 http 计划分流；`main` reduce 对 HTTP 计划 → 4；新增 `examples/http-crud/server-port.js`（`server.js` 支持 `startServer(port)`）；文档 recording-format（RF-45 改写 + RF-46/RF-47 + RF-T19/T20）、driver-contract（DR-31 + DR-T06）、cli-surface（CS-35 改写 + CS-37 + fuzz/reduce/replay 节）、examples/http-crud/README；CI `HTTP port replay` 增 HTTP fuzz passed + 坏端口 mismatches，failure path 改 stateful fuzz → 4 | `fuzz_test.mbt` +1 则（共 5）+ `http_replay_test.mbt` +1 则（共 4）+ harness 测试扩展；CLI 实测：`fuzz http-crud --original examples/http-crud/server-port.js --port <port> --per-input 2` → `cases=4 mismatches=0 status=passed`，换坏端口 → `mismatches=4 status=mismatches`；`fuzz stateful` → exit 4；`moon test` js 296/296、native 300/300；0 warning |
| W19 gate 消费 fuzz.json + http-crud 样例全证据 | `cmd/moonbit-anything/main.mbt`：gate 分支加载 `load_fuzz_summary(fs, dir, unit)`（仅 gate；非 gate 用 `FuzzSummary::none()`），三处 `run_unit` 透传 `fuzz=fuzz_summary`（兑现 VR-26 ④ / CS-29）；`examples/http-crud` 重新录制为 `--target native`（recording/observed/manifest/contract 重生成）并声明 `manifest.port = examples/http-crud/port`；文档 cli-surface（gate 流程 + fuzz 节 + CS-29）、examples/http-crud/README；CI HTTP 步骤：gate 断言无构建缺口行、fuzz passed 后 gate pass 且 `not_proven` 反映实况、坏端口 fuzz mismatches 后 gate exit 1 | CLI 实测：临时 native unit + fuzz.json passed → gate exit 0 `新输入探测：已运行 4 条，无不一致`；改为 mismatches → gate exit 1 `verdict=fail`；`gate http-crud --dir examples/http-crud --replay <port>` → exit 0 verdict=pass 且 not_proven 无构建缺口（真实 build/test 已跑）；`moon test` js 296/296、native 300/300；0 warning |
| W17 `--pin-clock` 透传 `--http-proxy` observed header | `model/http_proxy.mbt` 的 `proxy_observed_text` 新增 `clock~`（缺省 `2026-01-01T00:00:00Z`），`main` record 代理分支传入已校验的 `clock`；文档 cli-surface `--pin-clock` 行、recording-format RF-36；`http_proxy_test` 既有用例新增断言 | 实测：`record http-crud --http-proxy --pin-clock 2026-02-03T04:05:06Z` 的 observed header `pins.clock` 与 recording header 一致；`moon test` js 294/294、native 298/298；0 warning |


说明：W10 文档清单自检已落地（`trace --check` 覆盖 `missing_from_index`/`missing_status`/`index_dangling_links`）。

> 未完成（后续波次）：无未接线选项（`--from-tests` 已按 ADR-0014 撤回）；后续演进。
