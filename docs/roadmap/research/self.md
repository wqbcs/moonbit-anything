# 自我调研 · moonbit-anything

> 状态：已评审 · 2026-12-25

- 日期：2026-12-25
- 基于提交：60b5bbe

> 项目现在是什么样，不是想要它是什么样。每条发现都要有证据：文件和行号、命令和它的输出。没有证据的不写。

## 一句话现状

核心闭环可本地端到端跑通：25 个子命令、9 个样例、js 508/508 与 native 528/528 测试全绿、文档自检 0 dangling；技术债集中在发布物与文档收尾（LICENSE 短声明、工具链版本文字过时、M3 验收未做真实计时、组件缺 README/CHANGELOG、traceability 手工统计过期）。

## 结构

| 模块或目录 | 做什么 | 规模（文件数、行数） | 有没有测试 |
|---|---|---|---|
| `src/core/model` | 纯函数判定/录制/规格模型 | 169 文件、35,301 行（167 个 .mbt） | 有，92 个测试/白盒文件含在 totals 中；`moon test` 覆盖 |
| `src/core/proc_capture` | C4 子进程捕获组件（native） | 4 文件、413 行 | 有 `proc_capture_test.mbt` |
| `src/core/harness` | C1 回放共享层 | 5 文件、1,749 行 | 有 `replay_test.mbt` |
| `cmd/moonbit-anything` | CLI 接线与命令实现（25 子命令） | 19 文件、6,481 行 | 黑盒测试在 model/CI；CLI 本地实测 |
| `examples/` | 9 个端到端样例（hello、hello-fail、text、stateful、http-crud、fuzz、js-semantics、from-tests、app-session） | 76 文件、2,375 行 | 样例回放与 CI 步骤 |
| `skills/` | 3 个 agent 迁移流程 skill | 4 文件、272 行 | 人工走查（W152） |
| `docs/` | 63 篇文档（规划接入前）+ 规格/ADR/来源台账 | 78 文件、7,000+ 行 | `trace --root . --check` 文档自检 |

依赖方向和分层的实际情况：`cmd/moonbit-anything` 调用 `@model` 与 `@harness`/`@proc_capture`；`src/core/model` 不依赖 CLI；平台差异集中在 `platform_native.mbt`/`platform_js.mbt` 与 `#cfg(target="...")` 分支（`docs/02-architecture/extending.md` §6 记 121 处预算只减不增）。`trace` 在 js 后端返回 Toolchain 3，native 才可执行（`cmd/moonbit-anything/trace_runner.mbt`）。

## 质量基线

| 检查 | 命令 | 结果 |
|---|---|---|
| 格式化 | `moon fmt --check` | exit 0，无差异（2026-12-25） |
| 类型检查 js | `moon check --target js --deny-warn` | exit 0，0 warning（2026-12-25） |
| 类型检查 native | `moon check --target native --deny-warn` | exit 0，0 warning（2026-12-25） |
| 测试 js | `moon test --target js` | 508/508 通过（2026-12-25） |
| 测试 native | `moon test --target native` | 528/528 通过（2026-12-25） |
| 文档/测试自检 | `moon run --target native cmd/moonbit-anything -- trace --root . --check` | exit 0；接入 dev-loop 前 docs=63、tests=509、files=89、rules=586、mentioned=394、untraced=192、各 dangling=0（2026-12-25） |
| 依赖构建 | `moon.mod` 锁定 `gmlewis/sha256@0.18.4` | 本地缓存可用，离线门禁可跑（S-49） |

## 能留下的

- 纯函数核心与 CLI 分层清晰，规则可在 model 层单测（`docs/02-architecture/extending.md` §1）。
- 录制/契约/裁决规格完整（`docs/03-spec/`），有 `selftest` 17/17 反造假夹具与 `not_proven` 强制输出。
- 平台差异集中 `#cfg` 成对实现，js/native 双后端 CI 已存在（`action.yml`、`docs/02-architecture/build-and-run.md`）。
- 文档来源台账与 trace 自检机制成熟，可发现索引缺失/规则悬空（`src/core/model/trace.mbt`）。
- 样例覆盖宽：call/stateful/http/fuzz/reduce/contract/gate 均有可运行样例（`examples/`）。

## 技术债

| 问题 | 证据 | 影响 | 建议 |
|---|---|---|---|
| 根 LICENSE 仍是 1146 字节短声明，未替换为 Apache-2.0 全文 | `LICENSE` 全长 1146 B；`docs/05-roadmap/contest-fit.md` §6 行 2 写“发布前替换为全文”；`docs/06-ecosystem/contribution-charter.md:86` 未勾选 | 发布/赛事合规不完整 | CORE-001 |
| README 与 action.yml 的工具链版本基线停在 0.1.20261207 | `README.md:75` 写 moon 0.1.20261207 / moonc v1.0.0-rc2；`action.yml` setup-moonbit version 0.1.20261207；本机 `moon version --all` 为 0.1.20261218 / moonc v1.0.0-rc3 | 复现基线漂移，新人按 README 对不上当前工具链 | CORE-002 |
| M3 验收未做真实从零计时，README 也缺从零创建端口的步骤 | `docs/05-roadmap/milestones.md:96` 未勾选且注明“实现环节未做真实 agent 计时”；README 只有 diff/contract 快速开始 | 北极星全链路指标无法度量 | CORE-003 |
| C1/C4 组件缺 README 与 CHANGELOG，贡献轨道质量门槛未满足 | `src/core/proc_capture/` 4 文件（仅 moon.pkg/pkg.generated.mbti/proc_capture.mbt/测试）、`src/core/harness/` 5 文件无 README/CHANGELOG；`docs/06-ecosystem/contribution-charter.md:80-86` 未勾选 | 组件无法按章程进入 Sandbox 发布 | CORE-004 |
| traceability §3 覆盖统计仍是 2026-12-22 手工基线，INDEX 口径含混 | `docs/04-process/traceability.md` §3 表格（RF 33/已测 13/TODO 20 等）与 `trace --check` 当前静态统计不一致；`docs/INDEX.md:5` 写“各前缀目前仍有 TODO” | 新人/评审误判还有大量未实现条目 | CORE-005 |
| bridge 生成物仍按普通库包输出，未利用已可用的 foreign_library/#export_name | `docs/02-architecture/build-and-run.md` W235 注记：工具链已支持但 `bridge` 生成物未切换；S-62 | 路线 A 的 Node 直接 import 尚未贯通 | CORE-006（P3 冻结，按触发条件解冻） |

## 和北极星的差距

| 北极星或业务目标里的要求 | 现在 | 差距 |
|---|---|---|
| 全链路快速跑通（从零端口 < 30 分钟） | 工具链部分约 0.6s（R77），实现环节与教程未计时 | CORE-003 |
| 可信通过（反造假 + not_proven） | selftest 17/17、not_proven 恒输出，测试全绿 | 无基线差距，保持门禁 |
| 语言原生 / 本地优先 | 25 子命令 + 9 样例 js/native 本地离线可跑；发布物缺完整许可证与组件文档 | CORE-001、CORE-004 |
| 文档与实现可追溯 | 文档自检 0 dangling；traceability §3 手工统计过期 | CORE-005 |
| 生态回馈（组件独立发布） | proc_capture/harness 独立包已有测试，但无 README/CHANGELOG 与发布记录 | CORE-004 + HUMAN-QUEUE H-01（发布 D2） |

## 本轮更新（2026-12-25 增量规划）

- CORE-001~007 中 5 条已完成、CORE-006 冻结；LICENSE 替换为完整 Apache-2.0（11408 B）；README 增加从零端口教程并在临时目录 m3-trial 实测约 1.7 分钟 gate exit 0；proc_capture/harness 补 README/CHANGELOG；traceability §3 与 INDEX 口径更新；README/action.yml/CI 工具链 pin 对齐 0.1.20261218。
- 基线仍为：fmt/check 0 warning；`moon test` js 506/506、native 526/526；`trace --root . --check` exit 0（docs=78，dangling=0）；`validate docs/roadmap` 0 问题。
- 新的待验证项：真实风格 JS/TS 的 bridge --entry typed/untyped 覆盖率（NORTH-STAR 假设 5，仍 [U]）→ CORE-008；规划产物只在本地校验 → CORE-009。

## 本轮更新（2026-12-25 增量规划 · session 4）

- 视角“内容和文案”扫描（CORE-010 合并后所有任务已 done 或 frozen）：新增 2 条 P2/S 收尾任务。
  - CORE-011：6 个 `examples/*/manifest.json`（hello、hello-fail、stateful、http-crud、fuzz、app-session）的 `toolchain.moon` 仍是 0.1.20261207，而 `js-semantics`、`from-tests` 与 README/action.yml/CI 已是 0.1.20261218；实测 `diff hello --dir examples/hello --json` 每次输出 `toolchain-mismatch` 告警并追加一条 `not_proven`。同一根因还包括 `docs/02-architecture/build-and-run.md:84` 与 `docs/06-ecosystem/toolchain-and-tools.md:3,77,78,118` 的当前工具链口径。改 manifest 需用 `contract --write` 重签（6 个 contract.json 都保护 manifest 的 sha256）。
  - CORE-012：`docs/02-architecture/testing-strategy.md` 的 L2 fixture 表列 `examples/hello-cli/`、`examples/error-paths/`、`examples/files-sideeffect/` 三个不存在的目录（实际 9 个样例）；第 50 行写 selftest 8 个 tactic 实为 17 个；§3 CI 矩阵 job 名与 `.github/workflows/ci.yml`（check-test、fmt、cli-e2e、platform-matrix）不符；第 91 行把已存在的 stateful/http-crud 写成待补。
- 基线未变：fmt/check 0 warning；`moon test` js 506/506、native 526/526；`trace --root . --check` exit 0（docs=79，dangling=0）；`validate docs/roadmap` 0 问题（台账 12 条）；`validate --drift` 没有要处理的。
- 本轮明确不改：`docs/00-research/*`、`docs/adr/*`、`docs/04-process/status-audit.md`、`docs/05-roadmap/improvement-plan.md`、`docs/04-process/traceability.md` 中带日期的 0.1.20261207 记录是历史快照，保留原样。

## 本轮更新（2026-12-25 增量规划 · session 6）

- 视角“安全和隐私”扫描：新增 **CORE-014**（P0/S/修复）——`src/core/model/secrets.mbt` 的 private-key 分支只匹配 `BEGIN RSA PRIVATE KEY` 与 `BEGIN PRIVATE KEY`，实测夹具里 `-----BEGIN OPENSSH PRIVATE KEY-----`、`-----BEGIN EC PRIVATE KEY-----`、`-----BEGIN ENCRYPTED PRIVATE KEY-----` 与 `github_pat_…` 都是 `scan --json` 的 `total:0, ok:true, exit 0`，而 RF-23 写的是匹配「PEM 私钥头」，`ghp_…`/`AKIA…`/`BEGIN RSA PRIVATE KEY` 正常命中 exit 1。
- 同视角核对无问题的：HTTP 代理与端口回放只绑 `127.0.0.1`（`src/core/harness/replay.mbt:809-823`）；`--diagnose` 的环境字段只有存在性布尔；`scan` 不扫 `contract.json` 是有意的精度取舍（RF-23 / CS-80）。
- 待做 1 条（CORE-014）→ 信号 CONTINUE；未用过的视角还剩：多端一致性、看不见的内容。
- 基线未变：fmt/check 0 warning；`moon test` js 506/506、native 526/526；`trace --root . --check` exit 0（docs=79）；`validate docs/roadmap` 0 问题；`validate --drift` 没有要处理的。

## 本轮更新（2026-12-25 增量规划 · session 7）

- 视角“看不见的内容”：人读输出与 `--json` 都带着每条机器告警（实测 PATH 无 moon 时 `diff hello` 首行含「当前工具链版本无法探测（current=unknown）…」），没有被藏起来的项；10 个轮换视角至此全部扫过一轮。
- 校基线（执行侧交接）：`moon test` js 508/508、native 528/528（CORE-014 新增 2 则测试）；`selftest --json` 17 类 tactic、17/17 rejected、`all_green=true`。已更新 CONFIG 门禁基线（508/528）与质量线（测试基线 508/528、可信通过 17/17、全链路补 1.7 分钟实测）、NORTH-STAR 假设 2/4 与指标行、MATRIX、本文件顶部的基线表。
- 新增 CORE-015（P2/S/收尾）：`README.md:10` 的 506/506、526/526 同步为 508/508、528/528（README 属产品文档，交执行侧改）。待做 1 条 → 信号 CONTINUE。

## 本轮更新（2026-12-26 增量规划 · session 8：合回检查）

- 合回检查（触发条件：dev-loop 领先 main 63 个提交 > 50，且 P0 刚清零）：`merge-check` 无阻断项、可快进；报告 `R/reports/merge-back-2026-12-26.md`（已登记 docs/INDEX.md），人工队列新增 **H-04**（把 dev-loop 合回 main）。
- 收尾镜头：`docs/04-process/traceability.md:29` 的当前口径仍写 `tests=509`/`docs=78`、`:372` 合计仍写 js 506/native 526，而现为 `tests=511`、`docs=80`、js 508/528 → 登记 **CORE-017**（P2/S/收尾）交执行侧同步。
- 本轮后待做 1 条（CORE-017）→ 信号 CONTINUE；本地 AI 可做的事已接近清空（另剩 CORE-006 冻结与 H-01~H-04 人工队列）。

## 本轮更新（2026-12-26 增量规划 · session 10：收尾）

- 本轮无新任务：10 个轮换视角都在 2026-12-25 扫过一轮、外部调研结论（sources.md，2026-12-25）在 30 天内可沿用、`validate --drift` 没有要处理的、源码里没有真正的待办标记。
- 补齐 `R/CONVENTIONS.md` 的 6 个“待补”领域：目录和命名、状态和数据流、接口契约、错误处理和日志、性能预算、依赖，均按现有代码与规格提取；领域索引改为“无待补”。
- 状态信号写 `DONE`（本地可做的任务 0 条）。重开条件：H-04 合回后的核对（`git merge-base --is-ancestor 608cfca main`）、H-01 发布、H-02 远端 CI、H-03 规则确认任一有结果；CORE-006 触发条件满足时解冻。

## 本轮更新（2026-12-26 增量规划 · session 11：DONE 后重开检查）

- session 10 写的 `DONE` 被本轮新证据重开（用户再次说“推进项目”，重新取证而不是复读结论）：git/人工队列无变化，但仓库其它“当前状态”文档没在上一轮对过。
- 收尾/内容和文案镜头：`docs/05-roadmap/milestones.md:6` 写“M3 进行中（1 项验收未勾选）；M4 / M5 未开始”，而全文件没有 `- [ ]`（M3 两条验收已 `[x]`），`:86` 标题仍“（进行中）”，`:7` 证据行仍是 js 506/526（现 508/528），`:102-110` 的 M4/M5 交付项在 CLI/examples 里已存在 → 登记 **CORE-018**（P2/S/收尾）。
- 状态信号由 `DONE` 改回 `CONTINUE`（待做 1 条：CORE-018）。
