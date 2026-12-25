# 互操作与报告格式

> 状态：Approved · 2026-12-22 · 对应组件 C5
> 目标：不与生态各写一套报告格式，而是**输出既有生态习惯的格式**，降低接入摩擦（R-13）。

## 1. 事实基线

- MoonBit 生态里的 `moontest` 已支持 **TAP 14 / JUnit / CTRF / SARIF / JSONL** 报告 [S-16]。
- `moon test` 自身有快照测试（`inspect(x, content=...)`，快照落在 `__snapshot__/`）[S-17]。
- `moon testcli`（mooncram）面向 CLI 的命令/输出快照 [S-06]。

结论：报告格式不必创新，必须**可被既有工具链消费**。

## 2. 我们的报告与转换矩阵

| 我们的输出 | 次要输出 | 面向谁 |
| --- | --- | --- |
| `moonbit-anything/report@1`（JSON，见 cli-surface §5） | — | 机器/工具 |
| 人读文本（首行含 `not_proven`） | — | 开发者 |
| — | JUnit XML（`--report-junit <path>`） | GitHub Actions / Jenkins 直接展示 |
| — | TAP 14（`--report-tap <path>`） | 任意 TAP 消费者 |
| — | SARIF（`--report-sarif <path>`） | 代码扫描面板 |
| — | CTRF（`--report-ctrf <path>`） | 与 `moontest` 对齐 |

| 规则 | 内容 |
| --- | --- |
| IO-01 | 主格式永远是 `report@1`；其它格式都是它的投影，不得承载主格式没有的信息 |
| IO-02 | 差异条目必须落在 JUnit 的 `<failure>` 里，message 含 `kind` 与 `path`，body 含 expected/actual |
| IO-03 | `not_proven` 必须进 TAP 的 `# SKIP` 注释块，**不得**直接丢弃（这是我们的可信度卖点） |
| IO-04 | SARIF 的 `ruleId` 用我们的 `kind`；`level` 映射与实现一致：**硬失败集合**（`exit`/`error`/`error-missing`/`missing`/`extra`/`timeout`/`build`）→ `error`，其余 → `warning` |
| IO-05 | 转换不得改变裁决结果（`pass`/`fail`/`error` 必须一一对应） |
| IO-10 | 含换行的文本（`not_proven`、warning）投影前必须压成一行；TAP 的 `# SKIP` 行被拆行会直接破坏格式 |
| IO-11 | CTRF 在 `pass` 且无差异/未证明时必须产出 1 条 `passed`，否则消费方会看到 `tests=0` 而误判为"没跑" |

## 2.5 字段映射表（实现与投影的对应关系）

| 我们的字段 | JUnit | TAP 14 | SARIF 2.1.0 | CTRF |
| --- | --- | --- | --- | --- |
| `unit` / `target` | `<testsuite name>` | YAML 诊断块 `unit/target` | `runs[0].properties` | `extra.unit/target` |
| `verdict` | 决定 `failures`/`skipped` 计数 | YAML 块 `verdict` | `runs[0].properties.verdict` | `extra.verdict` |
| 差异条目 `case_id` | `<testcase name>` | `not ok N - <case_id>` | `results[].message` | `tests[].name` |
| `kind` | `<failure message>` 前缀 + `classname` | `kind:` | `results[].ruleId` | `tests[].message` 前缀 |
| `fields[].path/expected/actual` | `<failure>` 正文 | `path/expected/actual` 键 | `message.text` | `message` |
| `not_proven[]` | `<skipped>` 用例 | `# SKIP` | （不入 SARIF，避免误报） | `tests[].status=skipped` |
| `warnings[]` | `<system-out>` | （不入 TAP） | （不入 SARIF） | （不入 CTRF） |

> 说明：SARIF 只承载"可定位的问题"；`not_proven` 与 `warnings` 属于置信度信息，硬塞进 SARIF 会被代码扫描面板误读，因此**有意不投影**（IO-05 只要求裁决一致，不要求信息完全等价）。

## 3. 与 `moontest` 的互操作（不集成，只对齐）

| 维度 | 我们的做法 |
| --- | --- |
| 报告字段命名 | 采用其 `Score`/`LtpEvent` 的语义习惯（每条差异 = 一个事件 + 一个 score），但字段名以我们 schema 为准 |
| 归一化器 | 概念对齐（我们叫 `normalize` 管线），实现独立 |
| 假时钟 | 我们提供 `@deterministic::Scope`（C2）；若 `moontest` 的 `FakeClock` 够用，用户可自行组合 |
| 代码归属 | 不复制其代码；如在同仓协作，遵守 Apache-2.0 + NOTICE |

| 规则 | 内容 |
| --- | --- |
| IO-06 | 不得依赖 `moontest` 作为运行期依赖；互操作只能是"格式层"或"用户自行组合" |
| IO-07 | 若未来做集成，必须先写 ADR 并说明"为什么不直接贡献给 `moontest`" |

## 4. 与 `moon test` / `mooncram` 的关系

| 场景 | 用什么 |
| --- | --- |
| 端口内部的逻辑正确性 | `moon test`（含 `inspect` 快照） |
| 端口的 CLI 输出快照 | `moon testcli`（mooncram） |
| 端口与原程序的**跨语言**行为对比 | `moonbit-anything diff/gate` |
| 工具自身的黄金报告 | 我们自己的 `__snapshot__`（用 `inspect`） |

| 规则 | 内容 |
| --- | --- |
| IO-08 | 我们的测试不得替代 `moon test`；`gate` 会把 `moon test` 的结果作为一票（VR-13） |
| IO-09 | 若 `mooncram` 增加行为回放能力（C10 提案被接受），我们的 `diff` 应改为调用它，而不是并行维护两套 |

## 5. 路线

| 阶段 | 交付 |
| --- | --- |
| M2 | `report@1` + JUnit + TAP + SARIF 输出（纯函数层已完成，CLI 接线后可用） |
| M2 | TAP/SARIF/CTRF 输出（纯函数层 + CLI `--report-*` 均已接线） |
| M3 | `--report-*` 选项接线进 CLI |
| M4 | 视 C10 结果，决定是否把 CLI 层交给 mooncram |
