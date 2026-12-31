# 文档索引

> 状态：`Draft`（起草）/ `Review`（待评审）/ `Approved`（已批准，可据此实现）/ `Implemented`（已实现并与代码对齐）/ `Superseded`（被取代）
> 最后更新：2026-12-26
> 口径：`Implemented` 要求该文档的可执行条目在 `04-process/traceability.md` 中 `TODO = 0`（TR-05）。覆盖统计以 `moon run --target native cmd/moonbit-anything -- trace --root . --check` 的静态统计为权威口径（2026-12-25：tests=509、files=89、rules=586、mentioned=394、untraced=192、docs=78；前缀维度手工基线见 traceability §3）；新落地的 JS 语义陷阱套件（`03-spec/js-semantics.md`，JS-01…JS-12）条目均已登记测试/CI，标 `Implemented`。已实现的部分以 traceability §3.1 与 `04-process/status-audit.md` §1 为准（2026-12-25 复核）。

## 00 调研

| 文档 | 状态 | 说明 |
| --- | --- | --- |
| [prior-art.md](00-research/prior-art.md) | Approved | rust-anything 家族对标分析，决定抄什么、不抄什么 |
| [moonbit-capability-audit.md](00-research/moonbit-capability-audit.md) | Approved（§4 为 Review） | MoonBit 工具链/后端/FFI 能力盘点；**含本机实测纠错**（随附 core 无 async/diff） |
| [ecosystem-inventory.md](00-research/ecosystem-inventory.md) | Approved | 生态可复用件（core + 生态包）与缺口清单 |
| [deep-dive-rounds.md](00-research/deep-dive-rounds.md) | Approved | R1–R81 深度调研轮次日志（含自我纠错） |
| [differential-testing-method.md](00-research/differential-testing-method.md) | Approved | 差分验证方法论：能证明什么、不能证明什么 |
| [blockers-and-risks.md](00-research/blockers-and-risks.md) | Approved | 卡点与风险登记册（R-xx） |
| [sources.md](00-research/sources.md) | Approved | 来源台账 [S-xx]，含抓取日期 |

## 01 产品

| 文档 | 状态 | 说明 |
| --- | --- | --- |
| [prd.md](01-product/prd.md) | Approved | 问题、用户、MVP 范围、非目标、成功指标 |
| [cli-surface.md](01-product/cli-surface.md) | Approved | CLI 子命令与对外契约（退出码、输出语义） |

## 02 架构

| 文档 | 状态 | 说明 |
| --- | --- | --- |
| [architecture.md](02-architecture/architecture.md) | Approved | 组件划分、数据流、仓库/产物布局 |
| [project-layout.md](02-architecture/project-layout.md) | Approved | 工程目录、包依赖方向、错误类型与退出码、编码/并发/超时约定（PL-xx） |
| [testing-strategy.md](02-architecture/testing-strategy.md) | Approved | 工具自身的分层测试（L0–L5）、CI 矩阵、覆盖与置信（TS-xx） |
| [build-and-run.md](02-architecture/build-and-run.md) | Approved | 构建命令、产物路径与加载方式、宿主驱动协议、失败语义（BR-xx） |
| [moonbit-api-notes.md](02-architecture/moonbit-api-notes.md) | Approved | 本仓库实测的 MoonBit 踩坑记录（可见性、API 弃用、Json 模型、包清单） |
| [binding-strategy.md](02-architecture/binding-strategy.md) | Approved | bridge 绑定策略：为什么 JS/TS 先行 |
| [extending.md](02-architecture/extending.md) | Approved | 扩展指南：新增子命令/选项/动作种类/`@1` schema/规则/后端与绑定语言的检查单及预留扩展点（W161） |

## 03 规格（可执行）

| 文档 | 状态 | 说明 |
| --- | --- | --- |
| [recording-format.md](03-spec/recording-format.md) | Approved | 录制文件格式（JSONL）与用例 ID 规则 |
| [verdict-rules.md](03-spec/verdict-rules.md) | Approved | diff/gate 判定规则、归一化、豁免 |
| [bridge-ir.md](03-spec/bridge-ir.md) | Approved | bridge 的中间表示（BI-xx）：接口拍平、类型映射、时效性 |
| [manifest-format.md](03-spec/manifest-format.md) | Approved | unit 的索引文件（MF-xx）：目标后端、观测白名单、生命周期 |
| [contract.md](03-spec/contract.md) | Approved | 录制完整性指纹（CT-xx）：`contract.json` 格式、校验/重签、威胁模型（ADR-0013 / IP-11） |
| [reduction.md](03-spec/reduction.md) | Approved | fuzz 归约（RD-xx）：`reduce` 命令、ddmin 算法、独立确认、`reduction.json`（IP-12） |
| [filesystem-contract.md](03-spec/filesystem-contract.md) | Approved | `FileSystem` 三种实现的统一契约（FS-xx）：缺失/空文件/BOM/换行/大小 |
| [driver-contract.md](03-spec/driver-contract.md) | Approved | 宿主驱动脚本契约（DR-xx）：读录制、跑子进程、写 `observed.jsonl` |
| [bridge-output.md](03-spec/bridge-output.md) | Approved | `bridge` 产出的端口骨架（BG-xx）：文件清单、桩函数、拒绝覆盖 |
| [harness-api.md](03-spec/harness-api.md) | Approved | harness / deterministic / proc-capture 三个可贡献包的 API 契约（HA-xx） |
| [errors-and-diagnostics.md](03-spec/errors-and-diagnostics.md) | Approved | 错误类型、退出码映射、`--json` 错误形态、日志与诊断包（ER-xx） |
| [compatibility-and-versioning.md](03-spec/compatibility-and-versioning.md) | Approved | 四条版本线与兼容规则、`migrate` 决策（VC-xx） |
| [platform-matrix.md](03-spec/platform-matrix.md) | Approved | 里程碑 × target × OS 支持矩阵（唯一权威，PM-xx） |
| [js-semantics.md](03-spec/js-semantics.md) | Implemented | JS 语义陷阱套件（JS-xx）：Node 原程序 oracle ↔ MoonBit native 端口，10 个陷阱用例、反例与诚实边界（IP-27） |
| [input-interop.md](03-spec/input-interop.md) | Implemented | 外部输入集互操作（IX-xx）：输入种子（seed JSONL）→ `input-set@1`（`inputs` 子命令，CS-43/IP-28） |

## 04 流程

| 文档 | 状态 | 说明 |
| --- | --- | --- |
| [ddr.md](04-process/ddr.md) | Approved | 文档驱动开发流程与阶段门 |
| [review-protocol.md](04-process/review-protocol.md) | Approved | 子智能体评审的角色、步骤、分级与收口检查（RV-xx） |
| [traceability.md](04-process/traceability.md) | Approved | 规格↔测试↔代码追踪矩阵的列语义与登记规则（TR-xx） |
| [status-audit.md](04-process/status-audit.md) | Approved | 状态审计：逐项核实"已完成"与证据，记录偏差与仍未完成项（含 2026-12-25 复核 §5） |
| [repo-presentation.md](04-process/repo-presentation.md) | Approved | 仓库展示规范：README 首屏顺序、`docs/assets/` 资产规格与生成方式、数字更新纪律 |

## ADR

| 编号 | 标题 | 状态 |
| --- | --- | --- |
| [0001](adr/0001-docs-are-source-of-truth.md) | 文档即事实源 | Accepted |
| [0002](adr/0002-target-moonbit-only.md) | 目标语言只支持 MoonBit | Accepted |
| [0003](adr/0003-js-ts-first-binding.md) | 绑定层 JS/TS 先行 | Accepted |
| [0004](adr/0004-harness-native-only.md) | 工具本体仅 native 后端 | Accepted |
| [0005](adr/0005-local-first-no-telemetry.md) | 本地优先、零遥测 | Accepted |
| [0006](adr/0006-js-parse-path.md) | JS/TS 解析路径：宿主侧 IR 为主 | Accepted |
| [0007](adr/0007-component-extraction.md) | 组件拆包与生态贡献优先 | Accepted |
| [0008](adr/0008-m1-file-io-first.md) | M1 不依赖异步运行时（纯文件 IO + 宿主驱动） | Accepted |
| [0009](adr/0009-cli-last.md) | CLI 后置：先交付纯函数判定核心 | Accepted |
| [0010](adr/0010-driver-in-moonbit.md) | 回放驱动迁入 MoonBit native（已实施：`replay` 子命令，`driver.mjs` 已删） | Accepted |
| [0011](adr/0011-cli-option-fail-fast.md) | CLI 选项面 fail-fast：未实现选项一律 Usage 错误 | Accepted |
| [0012](adr/0012-runtime-toolchain-probe.md) | 工具链版本运行时探测（取代硬编码） | Accepted |
| [0013](adr/0013-recording-integrity-contract.md) | 录制完整性契约（`contract.json` + SHA-256，依赖 `gmlewis/sha256`） | Accepted |
| [0014](adr/0014-retire-record-from-tests.md) | 撤回 `record --from-tests`：输入集统一为 `input-set@1` + `--inputs` | Accepted |
| [0015](adr/0015-report-experimental-flag.md) | 报告标注 `experimental: true`（PM-03 落地） | Accepted |
| [0016](adr/0016-contract-protects-manifest.md) | 录制完整性契约纳入 `manifest.json`（扩展 CT-05 保护范围） | Accepted |
| [0017](adr/0017-info-json-schema-field.md) | `info --json` 增加 `schema` 字段 | Accepted |
| [0018](adr/0018-platform-boundary-strategy.md) | 平台边界策略：`#cfg` 维持到第三后端前，先立规则再做 `virtual` spike | Accepted |
| [0019](adr/0019-obligations-proof-boundary.md) | `obligations`/`prove` 证据边界与构建证据归属 | Accepted |
| [0020](adr/0020-app-session-recording-boundary.md) | `app record`/`app replay` 整应用录制回放边界与最小切片 | Accepted |

## 06 生态（贡献）

| 文档 | 状态 | 说明 |
| --- | --- | --- |
| [contribution-charter.md](06-ecosystem/contribution-charter.md) | Approved | 章程：使命、范围、三层结构、阶段与毕业条件、质量门槛、决策机制 |
| [component-extraction.md](06-ecosystem/component-extraction.md) | Approved | 难题 → 可独立开源组件 C1–C10（含 API 草案与验收） |
| [toolchain-and-tools.md](06-ecosystem/toolchain-and-tools.md) | Approved | 工具链与工具清单（含可直接复制的用法） |
| [interop-and-formats.md](06-ecosystem/interop-and-formats.md) | Approved | 互操作与报告格式（IO-xx）：JUnit/TAP/SARIF/CTRF 投影规则 |

## 05 路线图

| 文档 | 状态 | 说明 |
| --- | --- | --- |
| [milestones.md](05-roadmap/milestones.md) | Approved | M0–M5 里程碑与验收门槛 |
| [improvement-plan.md](05-roadmap/improvement-plan.md) | Approved | 2026-12 改进清单（IP-01…IP-18）、定位自审与外部调研复用决策 |
| [contest-fit.md](05-roadmap/contest-fit.md) | Approved | 参赛与交付适配（OSC 2026）与现状核查 |

## 追踪矩阵（规格 ↔ 测试）

见 [04-process/traceability.md](04-process/traceability.md)：列语义、登记规则、覆盖统计。

## dev-loop 规划（docs/roadmap）

> 由 dev-loop 3.15.0 规划侧生成；执行侧入口见 [EXECUTOR-PROMPT.md](roadmap/EXECUTOR-PROMPT.md)。文档状态行与索引同时满足仓库 trace 自检。

| 文档 | 状态 | 说明 |
| --- | --- | --- |
| [CONFIG.md](roadmap/CONFIG.md) | Approved | 项目配置、门禁与基线、决策分级 |
| [NORTH-STAR.md](roadmap/NORTH-STAR.md) | Approved | 定位、三条绝不可破、危险假设与成功指标 |
| [EXECUTOR-PROMPT.md](roadmap/EXECUTOR-PROMPT.md) | Approved | 执行者提示词（循环入口） |
| [CONVENTIONS.md](roadmap/CONVENTIONS.md) | Approved | 项目规范必读层与领域索引 |
| [MATRIX.md](roadmap/MATRIX.md) | Approved | 对象覆盖矩阵与饱和情况 |
| [LOG.md](roadmap/LOG.md) | Approved | 规划与执行日志、待定/未验证/待远程验证 |
| [SWEEPS.md](roadmap/SWEEPS.md) | Approved | 视角轮换记录 |
| [LESSONS.md](roadmap/LESSONS.md) | Approved | 执行者经验记录 |
| [HUMAN-QUEUE.md](roadmap/HUMAN-QUEUE.md) | Approved | 人工队列（D2 与外部确认） |
| [SKILL-FEEDBACK.md](roadmap/SKILL-FEEDBACK.md) | Approved | dev-loop 使用反馈 |
| [self.md](roadmap/research/self.md) | 已评审 | 自我调研（现状、基线、技术债） |
| [claims.md](roadmap/research/claims.md) | 已评审 | 结论台账（外部事实来源） |
| [CORE.md](roadmap/lanes/CORE.md) | Approved | CORE 泳道任务卡 |
| [2026-12-25-review.md](roadmap/reports/2026-12-25-review.md) | Approved | 对抗审查记录（非独立降级） |
| [review.prompt.md](roadmap/reports/review.prompt.md) | Approved | 审查提示词备份（供新会话重跑） |
| [2026-12-25-bridge-coverage.md](roadmap/reports/2026-12-25-bridge-coverage.md) | Approved | CORE-008 bridge --entry 真实风格夹具覆盖率验证（73.7% typed，登记 CORE-010） |
| [merge-back-2026-12-26.md](roadmap/reports/merge-back-2026-12-26.md) | Approved | 合回检查报告：dev-loop → main 可快进（63 个提交，无阻断项），对应人工队列 H-04 |
