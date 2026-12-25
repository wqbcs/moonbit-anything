# 改进方案（2026-12 周期）

> 状态：Approved · 2026-12-25
> 方法：先定位、再做对抗性自审，然后看外部同类项目找需求/找可复用件，最后按"价值 / 成本 / 演进性"排序。
> 每条 `IP-xx` 的完成必须以可复现证据为准（命令或测试），不得只改文档勾选。
> 外部调研来源见 `docs/00-research/sources.md` 的 [S-35]–[S-47]。

## 1. 定位与核心价值（先回答"为什么"）

**一句话定位**：把现有程序逐块移植到 MoonBit，并用"原程序录制的可观测行为"作为 oracle 给出可信裁决。
**只做一件事**：跨语言端口验证（语言内测试交给 `moon test` / `moontest`）。

核心价值按优先级只有三条：

1. **可信的"通过"**：`gate` 通过 = 每个录制用例都匹配 + 反造假检查过了 + 明确写出"没证明什么"。
   （不是"能跑"、不是"测试绿"，更不是"看起来一样"。）
2. **真的跨语言**：源程序（首版 JS/TS）的行为是唯一事实来源；目标语言是 MoonBit，并充分利用 MoonBit 多后端（js / wasm-gc / native）。
3. **语言原生 + 本地优先**：工具本体是 MoonBit 二进制，无账号、无遥测、不偷偷引入 Node/Python 作为工具运行时；可离线复核。

### 1.1 方向自查（对抗性审查，每轮必问）

| 问题 | 诚实回答 | 结论/调整 |
| --- | --- | --- |
| 当前推进方向有没有偏？ | 偏了两处：① 命令面铺了 10 个子命令，但多个已声明的选项/命令是半成品或静默忽略（用户以为生效实际没生效）；② 工具本体仍带 `driver.mjs` / `extract-ir.mjs` 两个 Node 脚本，**直接违反价值 #3**。（2026-12-25：② 已清零——两个脚本均已删除，`replay` 子命令取代 driver） | 暂停加新命令面；先把“说过的话兑现”（警告清零、选项 fail-fast、版本探测、驱动收进 MoonBit）。 |
| 有没有滑向低价值打磨陷阱？ | 有风险：纠结文案/颜色/图标很舒服但不改变"可信"这条护城河；追 rust-anything 的整应用/shadow/bench 也属于为别人的市场买单。 | 设"不做清单"（§1.2）；任何打磨必须能回答"它让哪条核心价值更可信/更可验证？"。 |
| 有没有重复造轮子？ | 有：标准库已有 `core/async`（process/fs/http）、`core/diff`（Myers+patience）、`core/json`、`core/argparse`、`core/quickcheck`；生态已有 `moontest`、`casekit`、`moonsmith`、`turtles`。 | 能用 core 的先用 core（如 `core/diff` 做差异定位/上下文）；不复制 `moontest` 的语言内能力；借鉴而不重写 `casekit`（跨后端行为对比）、`moonsmith`（差分归约）、`turtles`（变异测试）。 |
| 架构能不能活 5 年？ | 目前三处硬伤：硬编码工具链版本（`0.1.20260703`）；CLI 选项无契约校验（静默忽略）；驱动逻辑寄生在 Node 脚本里（宿主依赖即架构债）。 | 版本改为运行时探测（ADR-0011 之后补的选项，见 IP-04）；选项白名单化（ADR-0011）；驱动迁入 MoonBit（ADR-0010）。业务内核（纯函数判定链）已分离，继续保持。 |
| 用户会不会被"虚假安全感"骗？ | 会：未实现选项被静默接受；`info` 报的版本不是真实探测；文档曾宣称能力而实现没跟上；`gate` 曾不执行 `moon build`/`moon test`——**IP-19 已接入**（声明端口包后真构建/真测试；未声明时 `not_proven` 明示）。 | 本轮立即修：选项 fail-fast（CS-17/ER-14）；IP-19 真实构建/测试（已完成）；其余按 IP-04/IP-15 机制化防漂移。 |

### 1.2 明确不做（防低价值打磨/跟风）

- 不做整应用 `app`/`shadow`/`front-door`（与 MoonBit 端口验证的主线价值无关，市场也不是我们）。
- 不做"一键全自动改写"（原 PRD 已排除；代理的核心资产是证据，不是生成量）。
- 不在此时做终端美化/主题/动画；不做 SaaS、账号、云端报表。
- 不追 rust-anything 的命令数量；只保留"闭环 + 反造假 + 多后端"这一组。
- 不为了凑测试数量而写没有断言语义的测试（覆盖率服务于可信，不服务于数字）。

## 2. 外部调研摘要（找方法、找需求、找可复用）

> 详见 `docs/00-research/sources.md` [S-35]–[S-47]；只记录可核验的公开页面抓取结果。

| 来源 | 它已经做到的事（值得学的） | 对我们的用法 |
| --- | --- | --- |
| `rust-anything` v5.x–v6.x [S-35][S-36][S-37] | ① 每条 mismatch 指出首差异位置（行/列、JSON path、状态码变化）[S-35]；② held-out 检查（新鲜/扰动输入）、录制契约 SHA-256（`contract`）、`coverage`/`confidence`/`mutate`/`next`；③ 录制被削弱要显式接受；④ selftest 植错端口 + 被篡改录制；⑤ side-effect 记录（按语言支持面）。 | 直接对应的点：IP-08 差异定位、IP-11 录制完整性、IP-14 覆盖/置信度、IP-12 变异最小化。不抄它的多语言军团和整应用。 |
| `port-diff` [S-38] / `pgchangeling` [S-39] | CLI 黑盒差分：归一化噪音（时间/临时路径/指针/JSON 键序）后逐条评级；库级录制按 JSONL 一行一次调用回放（端口可用任意语言）。 | 印证本项目录制格式与归一化设计（RF/VR 已有）；借鉴"归一化项清单"和"匹配率"的人读呈现（IP-10）。 |
| `behave` [S-40] | 读 `--help` 自动生成数百条 CLI 用例（每个 flag、flag 对、边界 stdin、坏值、缺文件），录 stdout/stderr/exit 后回放。 | 我们 `fuzz` 的输入生成可借鉴（从常量表/README 生成 argv/stdin 边界用例），但保持"录制驱动"为主。列入 IP-12 之后的可选扩展。 |
| `socialgouv/iterion` golden-master 技能 [S-41] / `golden-parity` 技能 [S-47] | "golden master 必须证明自己不是瞎的"；确定性工程（capture 时钉变量）；divergence fencing；golden ratchet。 | 对应"反造假"价值观；selftest/held-out 的证据面可再加强（IP-11）。 |
| `kaigeliang/casekit` [S-42] | **MoonBit** 侧跨后端（native/js/wasm/wasm-gc）录制并比较行为，报告 case ID/路径/期望/实际；纯 MoonBit 库 + Python 脚本编排。 | 相邻但不同层（它是同语言跨后端，我们是跨语言原程序 vs 端口）。可复用其报告字段约定；不重复实现；多后端对比场景下可互相指向（IP-17 文档说明）。 |
| `zrr1999/moonsmith` [S-43] | MoonBit 差分执行框架：模板生成、多配置执行、**首次分歧自动归约**（结构缩减/常量归零）、存证。 | IP-12（fuzz 最小化）直接借鉴其"提交候选 → 独立确认 → 保留证据"的流程；不需要引入其整套引擎。 |
| `f4ah6o/turtles` [S-44] | MoonBit 变异测试（cargo-mutants 思路）：改源码找测试没钉住的行为。 | 我们自己的 `selftest` 是"植假端口"而不是"变异测试"；两者可互补，`mutate` 类子命令不重复造（IP-18 说明边界）。 |
| `moonbitlang/awesome-moonbit` [S-45] / `moontest` [S-46] | 官方生态索引；`moontest` 覆盖语言内测试/属性/FakeClock/四维差分/报告格式。 | 契约边界重申：语言内归 `moontest`/`moon test`；我们只做跨语言端口验证。报告投影格式沿用既有约定（IO-02..05）。 |

**复用决定**：

- `core/async/{process,fs,http,shell?}`：驱动/文件/代理的首选（见 [S-34]；注意 `shell.Cmd` 已标记 deprecated，直接用 `process`）。
- `core/diff`：差异首行/上下文定位（IP-08）直接用它，不自写 Myers。
- `core/quickcheck`：变异生成已有基础，`mutation.mbt` 已用确定性变异，不再引入第三方 fuzz 引擎。
- `moonbitlang/core/argparse`：IP-10 的 help 渲染可评估替换手写解析（需先做选项白名单，避免行为回退）。
- 不引入：`turtles`（我们的场景是外部程序而非语言内单测）、`moonsmith` 引擎（只借流程）、`casekit` 库（不同层；文档互指即可）。

## 3. 改进清单（按价值/依赖排序）

> 状态：`待办` / `进行中` / `完成`。完成后附证据（命令或测试名）；里程碑验收前 `docs/04-process/traceability.md` 必须同步。

### A. 地基与信任（P0，先做）

| ID | 改进 | 为什么（价值） | 验收 | 状态 |
| --- | --- | --- | --- | --- |
| IP-01 | git 基线：初始化仓库、`.gitignore` 收口（`.openseek/`、临时物）、清理根目录 `fs_probe_*.tmp`、基线提交 | 没有版本控制就无法回滚/审计；后续每步都需 diff 可查 | `git log` 有基线提交（`5833470`）；`git status` 干净；临时物不再出现 | 完成 |
| IP-02 | 编译警告清零：`StringBuilder::new()`→`StringBuilder()`、`.view()`→`clamped_view()`、删未用导入、测试补 `@model.` 限定；CI 加 `moon check --deny-warn`（deny-warn 部分归 IP-05） | "顶配"从零警告开始；门禁不严会导致弃用 API 继续扩散 | `moon check --target js/native` 0 warning；`moon test` js 213/213、native 214/214 仍绿 | 完成（警告清零；CI 门禁待 IP-05） |
| IP-03 | 选项面 fail-fast（ADR-0011）：未实现/未知选项、保留命令一律 Usage（exit 2）并报出选项名 | 静默忽略选项 = 对用户撒谎；失败要早、要清楚 | 各子命令白名单测试通过（`cli_args_test.mbt` 2 则）；手工 `diff x --strict` exit 2 | 完成 |
| IP-04 | 工具链版本真实探测：`info`/`record`/`diff`/`confidence` 的 `toolchain.moon` 改为真实读取（`MBT_ANY_MOON_VERSION` 可覆盖，供测试/CI）；`info --json` 补齐 CS-10/BR-17 字段 | 硬编码 0.1.20260703 与实机不符，会让报告/录制失真 | 报告 `toolchain.moon` 等于 `moon version` 首行版本；examples manifest 同步；测试覆盖 env 覆盖与格式解析 | 完成 |
| IP-05 | CI 加固：在 workflow 钉 `moonbit` 版本 `0.1.20261207`；增加 `moon fmt --check`；`--deny-warn`；保留 cli-e2e | CI 与本地漂移会重演"pkgtype 不可用"的假事实 | workflow 有版本钉住且 CI 文件改动可审；本地按同样命令可复现 | 完成（本地复现：fmt --check / check --deny-warn 过；远端 CI 未运行） |

### B. 契约一致性与体验（P1）

| ID | 改进 | 为什么 | 验收 | 状态 |
| --- | --- | --- | --- | --- |
| IP-06 | **回放驱动收进 MoonBit native**（ADR-0010）：用 `core/async/process`+`fs` 实现 record/replay/plan/stateful 执行，`driver.mjs` 降级为兼容层（保留 DR-01..DR-25 语义） | 消除"工具运行时依赖 Node"的架构债，兑现价值 #3 | 新 `replay` 或用 `diff --run` 路径在 native 下跑通 `examples/hello`/`stateful`/`fuzz`；无 Node 环境（PATH 去掉 node）能跑 native 端口 | 进行中→**完成**（`replay` 子命令：one-shot + `--plan` + stateful，`driver/driver.mjs` 已删，仓库内 Node 脚本归零；`examples/hello`/`stateful`/`fuzz` 实测通过） |
| IP-07 | **IR 提取器 MoonBit 化**：删除 `bridge/extract-ir.mjs`，用纯 MoonBit 文本级提取器 | 同上；`BI-06` 本来就只做文本级 | `bridge --ir examples/text` 产出与现有一致；`bridge_test` 绿；Node 依赖归零 | 完成（`bridge --entry` + `ir_extract.mbt`；旧 `bridge/extract-ir.mjs` 与 `driver/driver.mjs` 均已删，Node 脚本归零） |
| IP-08 | 差异定位（解禁 CS-12）：文本首差异行列 + 上下文、JSON path 已有基础上补字节/行列；报告 `diffs[].loc` 新增可选字段（向后兼容）；使用 `core/diff` | "每条 mismatch 说清在哪、是什么"是判定的可解释性与人读体验核心 [S-35] | `hello-fail` 输出能指出差异位置与上下文；单测覆盖文本/JSON 两种 | 完成（CS-12 扩展：凡可解码为字符串的字段差异均产出 `loc`（含 `body-field` / `http-header` 字符串值），非字符串值不伪造；CS-25：人读 `$.stdout`/`$.stderr`/`$.body` 追加 unified 上下文（`core/diff` Myers，context=2、最多 3 块、行与 expected/actual 截断 120 字）；报告 JSON 保持紧凑不加 context；`context_test.mbt` 5 则 + `human_diff_test`/`loc_test` 更新） |
| IP-09 | 规格已声明选项接线：`--strict`、`--max-report`、`--root`、`--target all`、`--report`、`--only` 等逐项接；不允许留下"文档有、实现无" | 契约一致；也是 IP-03 白名单扩容的前置 | 每个选项有单测或 CLI E2E；cli-surface 偏差段清零 | 完成（`--strict`/`--root`/`--report`/`--max-report`/`gate --target <js|native|all>`/`--http-proxy`/`--save-cases`/`--synthetic`/`--pin-clock`（CS-28/CS-30）/`record --inputs`（CS-32）已接；偏差段清零：`--from-tests` 按 ADR-0014 / CS-34 撤回（不在白名单，传入按 CS-17 报 Usage 2） |
| IP-10 | 报告与错误 UX：`--max-report` 生效、缺口提示可操作（下一步命令）、`--no-color`/`NO_COLOR`、统一 `--help` 输出（评估 `core/argparse`）；**修 ER-09：人读错误当前经 `die` 用 `println` 打到 stdout，应改 stderr**（2026-12-25 复核发现） | 用户感知的"专业"来自错误是否可行动；ER-09 是已声明契约 | 手工 + 快照测试；`--help` 覆盖所有子命令；error exit 时 stdout 为空 | 完成（ER-09 stderr、--help、人读差异明细、ER-07/08/15 `--json` 错误对象、`--no-color` 保留开关已落地；缺口提示的下一步命令仍可改进；`core/argparse` 评估仍待做） |

### C. 核心能力深化（P1–P2，差异化）

| ID | 改进 | 为什么 | 验收 | 状态 |
| --- | --- | --- | --- | --- |
| IP-11 | 录制完整性（contract）：录制/known-diffs 的 SHA-256 指纹进 manifest 或独立 `contract` 命令；录制被篡改/被削减时 gate 显式失败（可 `--accept-*`）；selftest 增"tamper-record"类 | 防"改录制让它变绿"是反造假的最后一块 | 完成（ADR-0013 + `docs/03-spec/contract.md` CT-01…CT-07：`contract.json` 指纹、`contract` 子命令、`record` 自动签名、gate 强制校验不匹配 → `Contract` 4（`contract-mismatch`）；未签名只 `not_proven` 明示；selftest 第 7 类 `tamper-record`；SHA-256 用生态包 `gmlewis/sha256@0.18.4`；样例 5 个单元已签名；CI 增篡改断言） |
| IP-12 | fuzz 归约：对 diverging 输入做 delta-debugging（借鉴 moonsmith 流程 [S-43]）；输出 `reduction.json`（候选、确认、预算） | 大 recording 下人工定位输入成本高；归约让报告可读 | 完成（`docs/03-spec/reduction.md` RD-01…RD-07 + `reduction.mbt`（`ReduceInput`/`reduce_plan_text`/`expect_of_observed_line`/`expects_differ`/`reduction_json`）+ `cmd/.../reduce_runner.mbt`（ddmin + 独立确认 + 预算）+ `reduce` 子命令；`examples/fuzz` 实测：argv `["ax"]`/stdin `"xx"` → `argv=[]`、`stdin="x"`、`confirmed=true`、4/40 次评估；无分歧/预算耗尽的语义均已覆盖；`reduction_test` 3 则） |
| IP-13 | `record --http-proxy`：用 `core/async/http` 的 server/proxy 能力实现显式代理抓包（替代 `examples/http-crud/capture.mjs`） | HTTP 是 Node 服务迁移的高频场景；当前样例需手写 capture 脚本 | 完成（`http_proxy.mbt`：URL `$PORT`、目标解析、头归一、body 哈希/明文/b64、http 动作渲染、`validate_save_cases`/`resolve_proxy_target`；`cmd/.../http_proxy_runner.mbt`：native 显式代理监听 127.0.0.1:0、`HTTP_PROXY` 运行 `--entry`、缓冲转发、`connection: close`、CONNECT 501 失败、30s 超时；`cli_args` record 白名单 + CS-28；`examples/http-crud/client.mjs` 取代已删的 `capture.mjs`；MITM 仍按 R-05 不做） |
| IP-14 | 覆盖与置信度补齐：真实 `error_branches`/`dimensions`/`surfaces`/`evidence`（CS-07..09），与 fuzz/held-out 结果联动 | `not_proven` 四维度的证据来源，必须可计算而不是写死 | 完成（`analysis.mbt` 重构：真实 `dimensions`/`surfaces`/`analyze_coverage(observed~)`/`valid_evidence`/`error_diff_case_ids`/`coverage_json`（`coverage@1`）；`coverage` 读录制+可选 observed、`confidence` 合入 `verdict`/`not_proven`；同时修复 `compare_expect` 把 `expect.error` 误归为 body-field 的缺陷（VR-37：`error`/`error-missing` 单条归类）；`analysis_test` +5 则、`compare_test` +2 则） |
| IP-15 | 机制化防漂移：traceability 自动统计（`tools/` 或 CLI `trace` 子命令生成覆盖表）、文档状态与证据勾选规则脚本化 | 手工表格已经过期过一次（本轮发现多处） | 完成（`trace` 子命令：`trace.mbt` 纯函数（`trace_scan_ids`/`trace_defined_ids`/`trace_mbt_refs`/`trace_count_tests`/`trace_report_json`/`trace_summary_lines`）+ `cmd/.../trace_runner.mbt`（native 遍历；js 报 Toolchain）+ `--json`/`--check`；实测 `trace --root .` → tests=266、rules=333、dangling_rules=0、dangling_test_files=0；文档状态/索引勾选已脚本化（`trace_docs_inventory`：INDEX 覆盖、状态行、INDEX 链接悬空；`--check` 阻断）） |
| IP-20 | **HTTP 录制回放**（兑现 RF-31 / IP-13 的验证闭环）：`replay` / `diff --replay` / `gate --replay` 遇 `t=http` 录制时以 `PORT` 启动 `--entry` 端口服务并重放录制请求，输出 observed `expect{status,headers,body}` | HTTP 是 Node→MoonBit 端口的最常见场景；此前只能重采集两边观察，无法真正用录制验证 MoonBit HTTP 端口 → 是"真跨语言"的剩余大缺口 | 完成（DR-26…DR-30 / CS-33：`model/http_replay.mbt` 纯函数（录制识别、动作解析、`$PORT` 重写、body 形态镜像、observed 行）+ `harness/replay_http_native`（空闲端口、`PORT` 注入、TCP 就绪探测、逐条重放；`port-exited`/`ready-timeout`/`unreplayable-url`/`timeout`/`request-failed` 显式错误）+ 样例 MoonBit 服务端口 `examples/http-crud/port/`；`diff http-crud --replay <port>` 实测 pass（cases=2 matched=2）；`http_replay_test.mbt` 3 则 + `harness/replay_test.mbt` 1 则 + CI `HTTP port replay`） |

### D. 生态与组件（P2，长期）

| ID | 改进 | 为什么 | 验收 | 状态 |
| --- | --- | --- | --- | --- |
| IP-19 | **gate 真实构建/测试**（兑现 VR-13/VR-30）：定义端口包声明（`--port <dir>` 或 manifest `port`），在端口包目录执行 `moon build --target T --release` 与 `moon test --target T`，用 `mooniface` 解析成败（失败 → `kind=build`）；未声明端口包时不给 `pass`（或保持显式偏差）；移除 `not_proven` 里的临时缺口行 | `gate` 的 `pass` 必须包含构建/测试证据（VR-13）；当前只靠 `not_proven` 诚实披露 → 是价值 #1“可信的通过”的最大剩余缺口 | 故意写错语法的端口包 → `gate` 返回 exit 1 且 `kind=build`；`examples/hello` 在新的端口包声明下仍 exit 0 | 完成（`--port <dir>` / manifest.port；`gate_runner.mbt` native+js 执行 `moon build --target T --release` + `moon test --target T`（各 300s）；失败 → `kind=build` + `$.build`；`moon` 不可启动/超时 → `Toolchain` 3 + `context.command`；未声明端口包保留 `not_proven` 缺口行；实测见 status-audit §6） |
| IP-16 | 组件拆包（按 `06-ecosystem/component-extraction.md`）：先做 C1 harness / C4 proc-capture 的共享层，使其可脱离 CLI 使用（复用 `core/async`） | 项目差异化的一部分是回馈生态；拆包也强迫解耦 | 完成（`src/core/proc_capture`（C4：`captured_stream_info` 实现 RF-14 b64 + RF-15 截断 + 多字节边界、`minimal_env`、native `run`）+ `src/core/harness`（C1：回放共享层，复用 C4）；`model.normalize` 外新增 `observed_call_line_json`/`observed_plan_line_json`；cmd 删除 `replay_runner*.mbt`；gate/version/http-proxy 改走共享包；独立包 `moon test` 绿：js 3 / native 4；独立发布为社区包仍待后续） |
| IP-17 | 文档互指与定位说明：在 README/PRD 明确与 `casekit`（同语言跨后端）、`moonsmith`（差分归约）、`turtles`（变异测试）、`moontest` 的边界 | 避免被误认为重复建设；给用户正确的选型路径 [S-42][S-43][S-44][S-46] | 完成（README「与既有项目的关系」+ PRD §2.6 表：casekit/moonsmith/turtles/moontest 逐条边界与来源编号；一句话边界更新） |
| IP-18 | 测试体系升级：Gherkin 式场景表？不——用现有层级补齐反例；端到端覆盖 record/replay/gate/fuzz/projections；性能基线回归警报 | "可信"需要测试覆盖"失败路径"而非只测成功路径 | 完成（fuzz 结果持久化 `fuzz.json`（CS-29）：执行/读取/契约/CI；性能基线回归警报：`perf_test.mbt` 1000 条动作 < 5s；CLI 失败路径反例：CI `CLI failure paths` 覆盖 CS-17 选项/缺 unit/缺 manifest io/非法录制 invalid-format/fuzz 单侧与非法 per-input/selftest 未知 tactic/info 缺 manifest；fuzz 参数校验前置不写 plan 文件） |

## 4. 执行波次（每波结束更新本表 + traceability + status-audit）

| 波次 | 内容 | 退出条件 |
| --- | --- | --- |
| W1（本轮） | IP-01、IP-02、IP-03 + ADR-0010/0011 + 规划文档 | 基线提交完成；警告 0；fail-fast 测试绿；文档与代码同提交 |
| W2 | IP-04、IP-05、IP-09（先 `--strict`/`--max-report`/`--root`） | 版本探测真实；CI 钉版本；选项白名单扩容测试绿 |
| W3 | IP-06、IP-07（去 Node 依赖）+ IP-08 | 无 Node 环境 native 全链路可跑；差异可定位 |
| W4+ | IP-10..IP-18 按价值/证据依次推进 | 每项有验收证据；不允许"文档先行、代码悬空"跨波次 |

## 5. 每轮自检（写进 review 清单）

1. 这次改动让"可信裁决 / 跨语言 / 语言原生 / 本地优先"中的哪条更成立？答不上来就不做。
2. 是否在重复造轮子？先查 `core` 与 `awesome-moonbit` 现有组件 [S-45]。
3. 有没有把"未验证"写成事实？是否更新了 `sources.md` 与 `status-audit.md`？
4. 有没有留下静默失败/静默忽略（选项、解析、编码）？有则改为 fail-fast。
5. 文档状态与证据是否同步（`INDEX.md`、`traceability.md`、里程碑勾选）？
6. 架构是否更解耦？新增的依赖/硬编码是否可用配置或探测替代？

## 6. 风险与回滚

- 驱动迁入 MoonBit（IP-06/07）：**2026-12-25 已完成**，`driver.mjs`/`extract-ir.mjs` 已删；若 `core/async` 在某平台出问题，可从 git 历史恢复旧脚本（单次 revert）。
- 选项 fail-fast（IP-03）：任何脚本若依赖被忽略的选项会立刻失败；错误消息给出选项名与 `cli-surface.md` 指引，无已知用户依赖。
- CI 钉版本（IP-05）：升级工具链需在一个 PR 里同时更新钉版本、`sources.md` 与受影响的规格/测试。


## 7. 落地记录

| 日期 | 波次/项 | 提交 | 证据与备注 |
| --- | --- | --- | --- |
| 2026-12-25 | 规划与调研（IP-01 准备） | `0bdf16b` | `improvement-plan.md` + ADR-0010/0011 + 来源 [S-35]–[S-47]；`docs/INDEX.md` 同步 |
| 2026-12-25 | W1 / IP-02 | `85a7b4b` | `moon check --target js/native` 0 warning；`moon test` js 213/213、native 214/214；`moon fmt` 通过；基线 `5833470` 含 `.gitignore` 收口与临时物清理（IP-01） |
| 2026-12-25 | W1 / IP-03 | `d154a67` | CS-17/ER-14 规则 + `validate_flags` 白名单 + `cli_args_test` 2 则；`diff --strict` exit 2 实测；`examples/hello` 0 / `hello-fail` 1 / `selftest` 6/6 rejected 仍通过 |
| 2026-12-25 | W2 / IP-05 | `af644ab` | `.github/workflows/ci.yml`：三处 `hustcer/setup-moonbit@v1` 加 `with.version: 0.1.20261207`（输入名见 [S-48]）；check 加 `--deny-warn`；fmt 改为 `moon fmt --check`。本地复现：`moon check --deny-warn --target js/native` 通过、`moon fmt --check` 通过 |
| 2026-12-25 | W2 / IP-09（部分） | `ccc998a` | `diff --strict` 接线：白名单只对 diff 放开 strict，透传 `run_unit(strict=...)`；`gate --strict` 仍按 CS-17 报错。CLI 实测：hello --strict → 0、hello-fail --strict → 1、gate --strict → 2；测试 js 213/213、native 214/214 |
| 2026-12-25 | W2 / IP-04 | `39dd6fa` | ADR-0012 + `version.mbt`/`version_probe.mbt`（native 用 `core/async/process`，js 用 Node `child_process`；`MBT_ANY_MOON_VERSION` 覆盖）；`info --json` 按 CS-10/BR-17；`main` 改 async；4 则新测试；实测：native/js `info --json` moon=0.1.20261207 / node=24.18.0，`diff hello --json` 的 toolchain.moon 同名；examples 5 个 manifest 同步 0.1.20261207；测试 js 217/217、native 218/218 |
| 2026-12-25 | W2 / IP-09（续） | `0ff2cb7` | `--root`/`MBT_ANY_ROOT`（`paths.mbt` 的 `default_unit_dir`，`--dir` 优先级最高）与 `gate --report <path>`（写 report@1）接线；白名单同步；`paths_test` 1 则。实测：`diff --root .ci-root` → exit 3 且消息含 `.ci-root/.mbt-anything/units/hello/manifest.json`；`gate --report` 写出 461B `report@1`；测试 js 218/218、native 219/219 |
| 2026-12-25 | W2 / IP-10（部分） | `4c6cb3c` | ER-09 修复：`die` 写 stderr（native fd 2：`_write`/`write` 按 `#cfg(platform=...)` 分流，js `process.stderr`）；CS-18 帮助：`--help`/`-h`/`help` 打印用法到 stdout、exit 0（不受 CS-17 限制），`help_text` 放纯函数层并加 1 则测试。实测：错误用例 exit 3 且 stdout 为空、stderr 含 `moonbit-anything: ……`；三种 help 调用均 exit 0；`diff hello` 仍 exit 0；测试 js 219/219、native 220/220 |
| 2026-12-25 | W2 / IP-09（`--max-report`） | `7fc2dac` | 新增 `resolve_max_report`（默认 50、正整数校验）与 `limit_report_diffs`（只截断 `diffs[]`，新增 `truncated{shown,total}`，counts 不变）；CS-19 写入规格；白名单仅 diff 放开；2 则新测试。实测：`diff --json --max-report 1` exit 0；`--max-report 0` exit 2 且 stderr 提示；`gate --max-report` exit 2；测试 js 221/221、native 222/222 |
| 2026-12-25 | W2 / IP-10（人读差异明细） | `59ae036` | 新增 `report.human_diff_lines`：人读模式按 §2 输出每条差异（case_id/kind/path/expected/actual），受 `--max-report` 限制并提示省略条数；`diff hello-fail` 实测输出 `diff case=c0001 kind=exit` + `path=$ expected=0 actual=1`（exit 1）；首行 not_proven 不变；测试 js 223/223、native 224/224 |
| 2026-12-25 | W2 / IP-08（部分） | `67bdfbd` | CS-12：新增 `first_diff_location`，`$.stdout`/`$.stderr` 文本差异写入 report@1 的 `loc{line,column}`（UTF-16 column），人读明细追加 `loc=行:列`；2 则新测试；测试 js 225/225、native 226/226 |
| 2026-12-25 | W3 / IP-07 | `2a727cc` | `ir_extract.mbt`（MoonBit 文本级提取器：export function/箭头函数/class、untyped 登记、`parser=moonbit-text-extractor`、toolchain.moon 真实版本）+ `bridge --entry <ts/js>`；CI 该步骤改用 `--entry`；删除 `bridge/extract-ir.mjs`；`ir_extract_test` 2 则；实测 text.ts→含 `slugify(input : String)` 骨架、untyped.ts→`UNTYPED.md`；测试 js 227/227、native 228/228 |
| 2026-12-25 | W3 / IP-06（第一阶段） | `cef31be` | 新增 `replay.mbt`（`parse_replay_calls` / `replay_header_line` / `observed_call_line`）与 `cmd/.../replay_runner.mbt`（native `core/async/process`+`fs`；Windows 最小必要 env `SystemRoot`）；`FileSystem::with_override`（不写盘注入 observed）；`diff/gate --replay <entry> [--timeout ms]`；CS-20 与 driver-contract 进展注记；CI 加 `--replay` 步骤；测试 js 230/230、native 231/231 |
| 2026-12-25 | W3 / IP-06（DR-07） | `db99201` | 新增 `replay.truncate_capture`（UTF-8 字节 > 1 MiB 截断 + 原始字节数，`decode_lossy` 对齐旧 driver 的 Buffer.subarray 行为）；`observed_call_line` 支持 `truncated{stream,bytes}`；runner 对上/下游输出统一截断（stderr 优先与旧 driver 覆盖顺序一致）；新增 1 则测试；测试 js 231/231、native 232/232 |
| 2026-12-25 | W3 / IP-06（stateful） | `63386ed` | 新增 `StatefulAction`（`recording_is_stateful` / `parse_stateful_actions` / `stateful_request_line` / `observed_stateful_line` / `stateful_error_expect` / `stateful_err_expect` / `parse_response_json`）与 `replay_stateful_native`（spawn 单端口 + shared stdin/stdout 管道逐行读写、`with_timeout_opt` 超时→`timeout` + 后续 `not-executed`、非法响应→`bad-response` 并继续、早退→`{err:"port-exited"}`、spawn 失败→全部 `spawn-failed`）；`diff/gate --replay` 自动识别 stateful；CI 加 stateful 回放步骤；实测 `diff/gate stateful --replay port.js` exit 0（cases=3 matched=3）；测试 js 232/232、native 233/233 |
| 2026-12-25 | W3 / IP-06（完成：`replay` 子命令 + `--plan`，删 `driver.mjs`） | `2ea328a` | `replay.mbt` 新增 `capture_expect` / `PlanItem` / `parse_plan_items`（DR-16/DR-18，非法 id → `InvalidFormat` 4）/ `observed_plan_line`；`replay_runner.mbt` 抽出 `run_capture` 并新增 `replay_plan_native`、`write_replay_output`（DR-13 `.tmp`+rename）；`cli_args` 新增 `Replay` 命令与帮助；`main.mbt` 接线（`replay <recording> --entry --out [--plan] [--timeout]`）；**删除 `driver/driver.mjs`**，CI 全部改走内建 `replay`；文档同步 cli-surface（`replay` 节 + CS-21）、driver-contract（实现状态全部迁入）、architecture / traceability / status-audit / ADR-0010 / INDEX；实测 `replay` hello 1 action、stateful 3 actions（与 `observed.jsonl` 逐字相同）、`replay --plan` 双跑 fuzz 后 `diff` exit 1（`kind=stdout … loc=1:1`）、`diff hello/stateful --replay` exit 0；`moon test` js 233/233、native 234/234；`fmt --check` 与 `check --deny-warn` 双后端 0 warning |
| 2026-12-25 | W4 / IP-09（`gate --target`）+ IP-10（`--json` 错误形态、`--no-color`）+ IP-19 偏差登记 | `8cfa92b` | `run_unit` 新增 `target?`（MF-15/CS-22：读 `manifest.recordings[T]`、`observed.<T>.jsonl` 优先、header target 校验）；`report.mbt` 新增 `toolchain_json`/`verdict_of_report`/`group_target_reports`（VR-29）/`error_report_json`（ER-07/08）；`cli_args` gate 白名单加 `target`、`global_flag_names`（`no-color`）、帮助更新；`main.mbt`：`ErrorMode` + `die_with`（ER-15：`--json` 错误只写 stdout 对象）、`gate --target <js|native|all>` 分组报告/最差 verdict/互斥校验、gate `not_proven` 追加 IP-19 缺口行、`fuzz` 过期提示改为 `replay --plan`；新测试 `error_report_test` 2 则、`run_test` 2 则；文档同步 cli-surface（CS-22/偏差段）、errors（ER-15）、manifest-format（MF-15）、architecture、traceability、status-audit；实测见 status-audit §6；`moon test` js 237/237、native 238/238 |
| 2026-12-25 | W4 / IP-19（gate 真实构建/测试） | `9dfd34d` | `manifest.mbt` 新增可选 `port`（MF-16）与 `Manifest::port`；`paths.resolve_port_dir`（CS-23：`--port` > manifest.port）；`pipeline/unit/run` 透传 `build_detail?`（VR-35：`kind=build` 带 `$.build` 首条错误/摘要）；`cmd/.../gate_runner.mbt`（native `core/async/process`+`with_timeout_opt`；js Node `spawnSync`；`MoonRun` 结果枚举）；`main.mbt` 新增 `gate_build_test` 并在单/多 target 接线、`die_with(context=…)`、`append_gate_build_gap` 仅在未声明端口包时调用；`cli_args` gate 白名单加 `port` 与帮助；测试 `manifest_test`/`paths_test`/`run_test` 各 +1；文档同步 cli-surface（CS-23/偏差④）、manifest-format（MF-16）、verdict-rules（VR-35）、architecture、traceability、status-audit；CLI 实测 10 个场景全部通过（含 js 后端、缺失端口目录 → Toolchain + context.command）；`moon test` js 240/240、native 241/241；0 warning |
| 2026-12-25 | W4 / IP-11（录制完整性契约） | `0e34825` | 新增 `moon.mod` 依赖 `gmlewis/sha256@0.18.4`（ADR-0013，S-49）；`contract.mbt`：`sha256_hex` / `contract_text` / `verify_contract`；`error.mbt` 新增 `Contract(String)`（退出码 4，`contract-mismatch`）；`selftest` 第 7 类 `tamper-record`（run_all 7 类）；`cli_args` 新增 `Contract` 子命令（白名单 dir/root/write）与帮助；`main.mbt`：`contract` 命令（校验/--write）、`record` 自动写 `contract.json`、`gate_verify_contract`（CT-03，不匹配 → 退出 4）与未签名 `not_proven` 行、`append_evaluation_note` 去重；5 个示例单元补 `contract.json`；CI 加篡改断言与 record 断言；测试 `contract_test` 3 则 + selftest/error/cli_args 更新；文档：`contract.md`、ADR-0013、cli-surface（contract 节/CS-24/selftest 7 类/§3）、errors（ER-01/表）、manifest（MF-17）、verdict（VR-21/VR-36）、architecture、traceability、sources（S-49）、NOTICE、INDEX、`moon test` js 244/244、native 245/245 |
| 2026-12-25 | W4 / IP-08（差异上下文 + JSON 路径 loc） | `95be107` | `report.mbt`：`field_diff_loc` 改为对任意「expected/actual 均可解码为 JSON 字符串」的字段计算首个差异行列（涵盖 `body-field`/`http-header` 字符串值；数字/对象/哨兵不产出 loc）；新增 `context_lines_for_field`（`$.stdout`/`$.stderr`/`$.body` 解码后按行跑 `core/diff` Myers，`context=2`、最多 3 hunk、超出省略提示、整行文本退化为转义单行）+ `truncate_context_line`（120 字截断，同时用于人读 `expected=`/`actual=`）；`model/moon.pkg` 引入 `moonbitlang/core/diff`（js/native 双后端均可用）；测试 `context_test.mbt` 5 则 + `human_diff_test`/`loc_test` 更新；文档同步 cli-surface（CS-12 改写 + CS-25）、architecture、traceability、status-audit；CLI 实测：多行 stdout 差异人读输出 `loc=3:1` + `@@ -1,4 +1,4 @@` + `-gamma`/`+GAMMA`；http-crud body 篡改 → `kind=body-field` + `loc=1:18` + 可读 body 上下文；`--json` 无 context 字段；`moon test` js 249/249、native 250/250；0 warning |
| 2026-12-25 | W4 / IP-12（fuzz 归约） | `39fa6c5` | 新增 `docs/03-spec/reduction.md`（RD-01…RD-07）；`reduction.mbt`：`ReduceInput` 及 `drop_argv`/`replace_argv_arg`/`with_stdin`、`reduce_plan_text`（单 item c9999）、`expect_of_observed_line`、`expects_differ`（`compare_json`）、`reduction_json`；`cmd/.../reduce_runner.mbt`：`reduce_try`（两侧各跑一次单-item 计划）、`reduce_shrink_text`（码点 ddmin）、`reduce_plan_divergence`（argv-drop → argv-shrink → stdin-shrink → confirm-reduced，预算受限）；`cli_args` 新增 `Reduce` 命令（白名单 dir/root/per-input/original/port/out/budget）与帮助；`main.mbt` 接线 `reduce`；测试 `reduction_test.mbt` 3 则 + `cli_args_test` 更新；示例/技能中残留的 `driver.mjs` 命令改为 `replay/--plan`（examples/fuzz、examples/stateful、skills/port-unit、skills/record-fixture、skills/README）；文档同步 cli-surface（reduce 节 + CS-26）、architecture、traceability、status-audit、INDEX、README；CLI 实测：examples/fuzz 4/40 评估归约成功（phases `argv-drop+ stdin-shrink+ stdin-shrink- confirm-reduced+`），no-divergence 与 budget=1 语义正确，用法错误/ js 后端 Toolchain 3；`moon test` js 252/252、native 253/253；0 warning |
| 2026-12-25 | W4 / IP-14（真实覆盖/置信度）+ VR-37 error 归类修复 | `9216184` | `analysis.mbt` 重构：`Coverage` 增加 actions/argv/stdin/env 覆盖与五项 surfaces；`summarize_coverage` 真实统计；新增 `analyze_coverage(observed~)`（error_covered + evidence，仅真实 case_id）、`valid_evidence`、`error_diff_case_ids`、`coverage_json(unit~,target~,coverage~,error_covered~,evidence~,observed~,fuzz~)`（`coverage@1`：dimensions 3 项、surfaces 5 项、evidence、fuzz.status）；`not_proven_from` 输出真实的未覆盖维度/观测面；`compare_expect` 新增 `expect.error` 优先归类（VR-37：`error`/`error-missing` 单条 + `$.error` 字段，不再误归 body-field）；`main` coverage 读录制+可选 observed、confidence 输出 `coverage@1` + `verdict` + `not_proven`；测试 `analysis_test` +5、`compare_test` +2；文档 cli-surface（CS-07…09 重写 + 实现状态）、verdict（VR-37/VR-38）、architecture、traceability、status-audit；CLI 实测：hello coverage/confidence 字段与证据正确、临时单元 error 1/2 + 证据只给已覆盖分支、无 observed → covered 0、confidence not_proven「错误分支未覆盖 (1/2)」；`moon test` js 259/259、native 260/260 |
| 2026-12-25 | W4 / IP-15（trace 仓库自检） | `230ce12` | 新增 `trace.mbt`（`trace_scan_ids`/`trace_defined_ids`/`trace_mbt_refs`（跳过 `...`/`*`/`?`）/`trace_count_tests`/`trace_report_json`/`trace_summary_lines`）；`cmd/.../trace_runner.mbt`（native 递归遍历跳过 `.` 隐藏目录/`_build`/`node_modules`；js 报 Toolchain；根不存在 → NotFound）；`cli_args` 新增 `Trace`（白名单 root/json/check）与帮助；`main` 接线 `trace --json/--check`；测试 `trace_test.mbt` 4 则 + `cli_args_test` 1 则；CI 新增 `trace --check` 步骤；文档 cli-surface（trace 节 + CS-27）、architecture、traceability、status-audit、README；实测 `trace --root .` → tests=266 files=48、rules=333、mentioned=107、untraced=226、dangling=0；`moon test` js 264/264、native 265/265；0 warning |
| 2026-12-25 | W4 / IP-13（record --http-proxy 显式代理捕获） | `4073729` | 新增 `http_proxy.mbt`（`ProxyCapture`、`proxy_rewrite_url_port`（RF-41）、`proxy_target_url`（RF-40）、请求/响应头归一（RF-42）、`proxy_body_json`（RF-18）、`proxy_capture_actions`/`proxy_observed_text`、`validate_save_cases`/`resolve_proxy_target`（RF-20/RF-44））；`cmd/.../http_proxy_runner.mbt`（native：`@http.Server` 127.0.0.1:0、`HTTP_PROXY` 运行 `--entry`、缓冲转发上游、`connection: close`、CONNECT → 501 + 失败、30s 超时、哑连接唤醒 accept 收敛；js 报 Toolchain）；`cli_args` record 白名单加 `http-proxy/save-cases/synthetic/target`；`main` 代理模式接线；`examples/http-crud/client.mjs` 取代并删除 `capture.mjs`，样例录制重生成；文档：recording-format（RF-17/18/31 修订 + RF-39…RF-44 + RF-T13…T16）、cli-surface（record 节 + CS-28 + 偏差段）、traceability、status-audit、architecture、README、CI（http-crud 两次捕获 diff + hash 断言）；测试 `http_proxy_test.mbt` 7 则；`moon test` js 271/271、native 272/272；0 warning |
| 2026-12-25 | W4 / IP-16（组件拆包 C4 proc-capture + C1 harness） | `77266a7` | 新增独立包 `src/core/proc_capture`（`CapturedStream`/`CapturedStreamInfo`/`CapturedProcess`/`CaptureOutcome`、`captured_stream_info`（RF-14 文本/b64 + RF-15 截断 + 多字节边界回退）、`minimal_env`、native `run`（超时/临时 stdin/启动失败）、js 报 spawn-failed；`proc_capture_test.mbt` 3 则 + native 1 则）；新增独立包 `src/core/harness`（`replay_to_observed_native`/`replay_plan_native`/`write_replay_output`，复用 proc_capture；js 报 Toolchain）；`model/replay.mbt` 新增 `observed_call_line_json`/`observed_plan_line_json`（RF-14 流可为 `{"b64"}`）；cmd 删除 `replay_runner.mbt`/`replay_runner_js.mbt`，gate/version/http-proxy 改走 `@proc_capture`；文档：component-extraction（C1/C4 实现状态）、recording-format（RF-T03/T04）、architecture、traceability、status-audit、README；测试 `replay_test` +1 则；CLI 实测：`gate hello`、`diff --replay hello/stateful`、`replay --plan`、`replay`、`info --json`、`record --http-proxy` 均 exit 0；二进制 stdout（ff 00 fe）经 replay 输出 `{"b64":"/wD+"}`；`moon test` js 275/275、native 277/277；0 warning |
| 2026-12-25 | W5 / IP-17（文档互指）+ IP-18 部分（fuzz 结果持久化） | `cd82eb3` | IP-17：README「与既有项目的关系」与 PRD §2.6 表新增 casekit/moonsmith/turtles 边界与来源编号（moontest 补 S-46），一句话边界更新；IP-18：新增 `fuzz_report.mbt`（`fuzz_file`/`fuzz_status`/`fuzz_report_json`/`parse_fuzz_report`/`load_fuzz_summary`）、`evaluate_unit`/`run_unit` 透传 `fuzz?`、`fuzz --original/--port` 执行并写 fuzz.json（CS-29）、`coverage`/`confidence` 读取真实 fuzz 状态（mismatches>0 → fail + 真实 not_proven 行）、`contract`/`record`/`gate` 签名 fuzz.json、`cli_args` fuzz 白名单 + 帮助、CI 两步骤；文档：cli-surface（fuzz 节 + CS-09 改写 + CS-29）、PRD、README、traceability、status-audit；测试 `fuzz_report_test.mbt` 4 则；CLI 实测：hello fuzz passed → confidence ran=true/pass；examples/fuzz mismatches → confidence fail exit 1；单侧 flag exit 2；js exit 3；contract 签名 fuzz.json 且篡改 exit 4；`moon test` js 279/279、native 281/281；0 warning |
| 2026-12-25 | W6 / 声明选项收口（CS-30：selftest --only / bridge --lang --target / record --pin-clock） | `56c7fe7` | `selftest.mbt` 新增 `run_only`（未知 tactic → Usage 2）；`bridge.mbt` 新增 `resolve_bridge_lang`/`resolve_bridge_target`，`generate_port`/`generate_port_from_ir` 新增 `target~`（moon.mod preferred_target）；`record.mbt` 新增 `validate_pin_clock`，`record_from_observed` 新增 `clock~`（pins.clock）；`cli_args` 白名单与帮助更新；`main` 接线；文档 cli-surface（CS-30、record/selftest/bridge 节、偏差段收敛为 `--from-tests`/`--inputs`）、bridge-output（BG-17）；测试 selftest/bridge/record 各 +1 则 + cli_args_test 更新；CLI 实测见 status-audit §6；`moon test` js 282/282、native 284/284；0 warning |
| 2026-12-25 | W7 / info 真实化（CS-31：manifest 摘要 + MBT_ANY_OFFLINE） | `0cb264e` | 新增 `model/info.mbt`（`offline_from_env`、`manifest_summary_json`、`info_json`）；`main` info 支持 `[<unit>] [--dir|--root] [--json]`（读 manifest 并校验，人读追加 manifest 与 offline）；`cli_args` info 白名单加 `dir`/`root`、帮助更新；文档 cli-surface（CS-10 补 offline、CS-31、§1 网络行、§4 env、info 节、偏差③）；测试 `info_test.mbt` 3 则 + cli_args_test 更新；CLI 实测：`info --json` manifest=null/offline=true；`info hello --dir examples/hello --json` → manifest={unit:hello,targets:[js]}；`MBT_ANY_OFFLINE=0` → offline=false；`info nope --dir examples/hello` → exit 4 InvalidFormat；默认根缺文件 → exit 3 Io；`moon test` js 285/285、native 287/287；0 warning |
| 2026-12-25 | W8 / stateful protocol-desync 对齐（DR-22） | `36cf906` | `src/core/harness/replay.mbt` 新增 `stateful_has_pending`（`peek` + 0ms 超时的非阻塞探测）；stateful 回放读到响应后若仍有已缓冲多余行则标记 `desync`，后续动作直接记 `{"error":"protocol-desync"}` 不再发送请求（与旧 driver 语义对齐）；`docs/03-spec/driver-contract.md` §5 改写、ADR-0010 对齐注记、`examples/stateful/README.md` 陈旧 RF-28 说明修正；新增 `harness/replay_test.mbt`（多写一行端口 → c0002/c0003 protocol-desync；无 node 环境跳过）；CLI 实测多写一行端口由错位响应变为 `protocol-desync`，正常 stateful 回放仍 exit 0；`moon test` js 285/285、native 288/288；0 warning |
| 2026-12-25 | W9 / IP-18 剩余（性能基线回归警报 + CLI 失败路径反例） | `b3c2707` | 新增 `src/core/model/perf_test.mbt`（1000 条动作解析+比对+裁决 < 5s，`@async.now` 计时，阈值仅防量级回归；model `moon.pkg` 测试依赖 `core/async`）；`main` 的 `fuzz_per_input` 改为非法/非正 → Usage 2（与 cli-surface 一致），fuzz 的 `--original/--port` 成对校验提前到写 plan 之前（用法错误不产生文件）；CI 新增 `CLI failure paths` 步骤（CS-17 未实现选项 exit 2/stdout 空/stderr 含选项名、缺 unit 2、缺 manifest + --json 3 且 error.code=io/stderr 空、非法录制 4 invalid-format、fuzz 单侧与 --per-input 0 → 2 且不写 plan、selftest 未知 tactic 2、info 缺 manifest 3 io）；文档 traceability/status-audit/README；`moon test` js 286/286、native 289/289；0 warning |
| 2026-12-25 | W10 / IP-15 剩余（文档状态与索引勾选脚本化） | `4d16256` | `trace.mbt` 新增 `trace_docs_inventory`（docs/**.md 是否被 INDEX 提及、是否有状态行、INDEX 相对 `.md` 链接是否悬空（忽略 `#anchor`））；`trace_report_json` 新增 `docs:{total, missing_from_index[], missing_status[], index_dangling_links[]}`（只增字段）；`trace_summary_lines` 追加 docs 行；`main` trace `--check` 将三类文档问题计入 exit 1 条件；文档修复：`status-audit.md`/`sources.md` 补状态行，`INDEX.md` 补 `contest-fit.md`/`interop-and-formats.md` 条目；docs cli-surface（trace 节 + CS-27）；测试 `trace_test` +1 则；实测 `trace --root . --check` → docs total=53 missing_from_index=0 missing_status=0 index_dangling_links=0；`moon test` js 287/287、native 290/290；0 warning |
| 2026-12-25 | W11 / CS-32 `record --inputs`（输入集驱动录制） | `fcf8bf6` | 新增 `model/input_set.mbt`（`input_set_to_plan_text`：`input-set@1` 校验 schema/unit/items/id 形态/仅 `kind=argv`/argv 字符串数组/cwd/env 类型；按 items 顺序重编号为 `c0001…`，输出内建回放器 plan 文本；非法 → `InvalidFormat` 4）与 `input_set_test.mbt` 2 则；`cli_args` record 白名单加 `inputs` + 帮助；`main` record 新增 inputs 分支（与 `--http-proxy` 互斥；`--observed` 为输出路径；`--target` 缺省 js；`--save-cases/--synthetic` 拒绝；合成 header 调 `@harness.replay_plan_native` 产出 observed 后走 `record_from_observed`）；文档 cli-surface（CS-32 + record 节 + 偏差段收敛为 `--from-tests`）、recording-format（RF-32 + RF-T17）、traceability、status-audit；CI `record --inputs drives entry from an input-set` + failure path（kind=http → 4）；`moon test` js 289/289、native 292/292；0 warning |
| 2026-12-25 | W12 / IP-20 HTTP 录制回放（DR-26…DR-30 / CS-33） | `c456da8` | 新增 `model/http_replay.mbt`（`recording_is_http`、`parse_http_actions`（仅 `t=http`，混合动作 → 4）、`http_replay_url`（仅 loopback `$PORT`）、`http_replay_body_json`（哈希/明文/b64 镜像 RF-18）、`observed_http_line_json`、`sha256_hex_bytes`）与 `http_replay_test.mbt` 3 则；`harness/replay.mbt` 新增 `replay_http_native`（空闲端口 + `PORT` 注入 + TCP 就绪探测 + 逐条重放 + 日志排空）并在 `replay_to_observed_native` 自动分流；`harness/replay_test.mbt` +1 则（node 小服务器）；新增 `examples/http-crud/port/`（MoonBit HTTP 服务端口，读 `PORT`）；CI `HTTP port replay`（`diff http-crud --replay <port>` pass + 不监听入口 `port-exited` → diff exit 1）；文档 driver-contract（§4.6 + DR-26…DR-30 + DR-T05）、recording-format（RF-31 + RF-T18）、cli-surface（CS-33 + replay/http-proxy 节）、traceability、status-audit、README、examples/http-crud/README；`moon test` js 292/292、native 296/296；0 warning |
| 2026-12-25 | W13 / ADR-0014 撤回 `record --from-tests`（CS-34，选项面清零） | `4b48853` | 新增 ADR-0014（背景/备选/决策/后果/失效条件）；`cli-surface` 移除 record 的 `--from-tests` 选项行、偏差段清零（无未接线选项）、新增 CS-34；`recording-format` RF-32/§3.5 改写（输入集由 `--inputs`/`fuzz --plan` 使用）；`INDEX` 登记 ADR-0014；`status-audit`/`traceability`/`improvement-plan` IP-09 同步；无行为变化（该选项从未进白名单，仍 exit 2 且 stderr 含选项名，`cli_args_test`/CI 断言不变）；`moon test` js 292/292、native 296/296；0 warning |
| 2026-12-25 | W14 fuzz 拒绝非 call 录制（CS-35 / RF-45） | `53a3046` | `model/fuzz.mbt` 的 `build_fuzz_plan` 校验每条动作的 `t`：仅允许 `call`，遇 `http`/`ctor`/`method` 抛 `InvalidFormat`（`fuzz` 与 `reduce` 共用，均经 `die_engine` → 4，且不写 plan/reduction）；`fuzz_test.mbt` +1 则；文档 cli-surface（fuzz 节 + CS-35）、recording-format（RF-45 + RF-T19）、traceability、status-audit；CI `CLI failure paths` 新增 fuzz http-crud → 4 invalid-format 且不写 plan；`moon test` js 293/293、native 297/297；0 warning |
| 2026-12-25 | W15 HTTP 回放请求体哈希显式拒绝（DR-28 细化 / unreplayable-body） | `be6db3c` | `harness/replay.mbt` 的 `request_body_bytes` 失败改记 `{"error":"unreplayable-body"}`；文档 driver-contract（DR-28）、cli-surface（CS-33）、recording-format（RF-T18）、traceability、status-audit；harness 测试扩展（同一则内新增断言）；CI `HTTP port replay` 增加 hashed 录制 replay → grep `unreplayable-body`；实测 hash 录制 `diff --replay <port>` exit 1 且 diff kind=error；`moon test` js 293/293、native 297/297；0 warning |
| 2026-12-25 | W16 bridge 拒绝非 call 录制（BG-18 / CS-36）+ gate --replay HTTP CI | `0a603a8` | `model/bridge.mbt` 的 `generate_port` 校验动作 `kind`：仅允许 `call`，遇 `http`/`ctor`/`method` 抛 `InvalidFormat`（在写任何文件前失败，CLI → 4）；`bridge_test.mbt` +1 则；CI `HTTP port replay` 步骤增加 `gate http-crud --replay <port> --json`（verdict=pass + not_proven 含构建缺口），`CLI failure paths` 增加 bridge http-crud → 4 且不写骨架；文档 bridge-output（BG-18 + BG-T05）、cli-surface（bridge 状态 + CS-36）、traceability、status-audit；`moon test` js 294/294、native 298/298；0 warning |
| 2026-12-25 | W17 `--pin-clock` 透传 `--http-proxy` observed header（RF-36） | `ba5ecaf` | `model/http_proxy.mbt` 的 `proxy_observed_text` 新增 `clock~`（缺省 `2026-01-01T00:00:00Z`）并写入 `pins.clock`；`main` record 代理分支传入 `clock`；文档 cli-surface（`--pin-clock` 行）、recording-format（RF-36）、traceability、status-audit；`http_proxy_test` 既有用例新增断言；实测 observed 与 recording header `pins.clock` 一致；`moon test` js 294/294、native 298/298；0 warning |


> 下一波次：后续演进（`--from-tests` 已按 ADR-0014 撤回）。
