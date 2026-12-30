# 里程碑与验收门槛

> 状态：Approved · 2026-12-26
> 每个里程碑的"完成"定义见 `AGENTS.md` §4 与 `04-process/ddr.md` 阶段门。

> **当前状态（2026-12-26 复核）**：M0 / M1 / M1.5 / M2 / M3 已完成（M3 两条验收均已勾选：CORE-003 从零实测、W152 skill 走查）；M4 的交付项（`--target native` 录制与回放、`app record`/`app replay`、`fuzz`）已落地（样例与 CI 证据见 `examples/stateful`、`examples/http-crud`、`examples/app-session`、`examples/fuzz`），M5 的 `contract`/`prove`/`bench` 子命令已实现，`moon prove`/Why3 实验未验证；M4/M5 没有单独定义验收门槛。
> 证据：`moon test --target js` 508/508、`--target native` 528/528；`diff hello` → 0、`diff hello-fail` → 1、`selftest` 17/17 `rejected`（native 与 js 实测）；追踪见 `docs/04-process/traceability.md`。

## M0 — 文档基础设施——已完成

**目标**：把前置调研、产品意图、技术契约、流程规则全部固化，使后续实现"照文档施工"。

交付：
- [x] `docs/00-research/`：对标分析、MoonBit 能力盘点、风险登记册、来源台账
- [x] `docs/01-product/`：PRD、CLI 对外契约
- [x] `docs/02-architecture/`：架构、绑定策略
- [x] `docs/03-spec/`：录制格式、判定规则
- [x] `docs/04-process/`：DDR 流程
- [x] `docs/06-ecosystem/`：生态清单、工具链用法、贡献章程、组件拆包清单
- [x] `docs/adr/` 0001–0007
- [x] `docs/00-research/deep-dive-rounds.md`：R1–R22 调研与评审轮次（含 4 处自我纠错 + 2 轮子智能体评审）
- [x] `docs/00-research/differential-testing-method.md`：方法论依据
- [x] `docs/INDEX.md` 索引
- [x] 两轮子智能体评审（规格一致性 R21 / 事实来源 R22）并完成修复
- [x] 工具链实测：`moon version` + `moon build -h` 与 `sources.md` S-06 核对（S-15）
      → 最初实测 `moon 0.1.20260703`；2026-12-25 复核为 `moon 0.1.20261207`（S-34），`--target` 仍支持 `wasm / wasm-gc / js / native / llvm / all`

**验收**：`docs/INDEX.md` 中除本项外全部为 `Approved`，无 `Draft` 遗留。

## M1 — record + diff 打通（js 目标）——已完成

**落点（2026-12-25 复核）**：`moon.mod` + `src/core/model` + `cmd/moonbit-anything` 已落地；
`moon test --target js|native` js 211/211、native 212/212 通过（明细见 `04-process/traceability.md` §3.1）。
已落 `LICENSE` / `NOTICE` / `.gitattributes` / `.github/workflows/ci.yml`。

**目标**：能录一个 Node CLI，把同一批输入打到 MoonBit(js) 端口上并报告差异。

交付：
- **开工三件套**先落地：`02-architecture/project-layout.md` 的目录骨架、`build-and-run.md` 的驱动协议、`errors-and-diagnostics.md` 的错误码表
- **垂直切片**：一个真实小 CLI 的 `record → 驱动 → diff → gate` 全链路（不依赖 async，ADR-0008）
- 向上游提 **C8（native 共享库导出）issue + 最小复现**（评委视角的"真实参与"证据）
- `record` / `diff` / `info` 三命令按 `cli-surface.md` 实现
- 依赖锁定：`moon.mod` 固定版本 + `moon.work` 工作区组织组件，README 标注验证于 `<moon version>`（R-17、PL-22）
- 录制格式 RF-01…RF-32 全绿（RF-T01…RF-T13 测试通过）；manifest 格式 MF-01…MF-14 全绿（MF-T01…MF-T06）
- 归一化管线 VR-01…VR-03 + 差异 kind 全集 VR-04/VR-05
- 样例：`hello` 级 CLI ≥ 3 个真实小工具（如 zoxide 类跳转脚本的简化版）

**验收**：
- [x] 对 3 个样例零假阳性（`hello`/`hello-fail`/`stateful`，CI 各自断言；`http-crud` 另作为 HTTP 样例）
- [x] 人为改动端口 1 行 → `diff` 报出差异（`examples/hello-fail`，退出码 1）；**M1 不提供 `<loc>`**（CS-12），原措辞已更正
- [x] `moon test` 通过；文档状态更新

## M1.5 — CLI 接线（平台层，ADR-0009）

**已完成（2026-12-22）**：native 与 js 两个后端的文件系统、CLI、driver 全部落地；
`diff`/`gate`/`selftest`/`info`/`coverage`/`confidence`/`record`/`bridge`/`fuzz` 九个命令可用，
CI 覆盖 11 条端到端链路。

**目标**：让 `moon-anything diff` 能读真实文件跑通 `evaluate`。

交付：
- 组件 **C11 `platform-io`**：`FileSystem` 接口已冻结；**native（libc）与 js（Node fs）两个实现均已完成并实测**
- `cmd/moonbit-anything`：参数解析（**已完成** `cli_args.mbt`）→ 读两份 JSONL → `evaluate` → 打印 `not_proven` 首行 + 摘要；`--json` 输出 `report@1`
- NUL 结尾字符串与 `fread` 全链路验证（S-33 的未验证项）

**验收**：
- [x] 用真实文件跑通 `diff`（`examples/hello`→0、`examples/hello-fail`→1，native/js 均实测）
- [x] 文件不存在 → 退出码 3 且消息含路径（实测 `文件不存在: …/manifest.json`，exit 3）
- [x] `moon build --target native --release` 产出可执行文件（`_build/native/release/build/cmd/moonbit-anything/moonbit-anything.exe`）

## M2 — gate + selftest（可信度门）——已完成

**目标**：让"通过"这件事值得相信。

交付：
- `gate` 按 VR-13…VR-18 实现，首行强制 `not_proven`
- `selftest` 覆盖 6 类造假手法（VR-21）：6/6 已可执行（`hardcode` 用 VR-19 启发式）
- `known-diffs` 复核流程（VR-09…VR-12）
- `coverage` / `confidence`：能输出未覆盖错误分支计数（`error_branches.covered/total`）并可直接喂给 VR-26

**验收**：
- [x] 6 类植入造假 100% 被拒（CLI `selftest` 实测 6/6 `rejected`）
- [x] 豁免 >20% 触发告警（报告 `warnings[exemption-ratio]` + `not_proven` 首行；`examples` 外的单测覆盖）
- [x] 1,000 条动作的 gate < 60s（release 实测 260 ms 全匹配 / 214 ms 全不一致）

## M3 — bridge + agent 集成——已完成

**目标**：让 AI agent 能在 gate 约束下干活。

交付：
- `bridge --lang js --target js` 生成端口骨架（回放驱动由内建 `replay` 承担，ADR-0010；不再有 `driver.mjs`）
- 3–5 个 migration skill（对标 rust-anything 的 52 个，先做高频场景）——**已完成 3 个**（`skills/`）
- `scan --secrets`（RF-23）——**已完成**：`scan` 子命令 + 5 个测试

**验收**：
- [x] 从零开始按 `README` 指引，agent 能在 30 分钟内完成一个样例端口并通过 gate
       （W237 / CORE-003：2026-12-25 按 README「从零创建最小端口」在临时目录 m3-trial 实测，从写原程序到 gate exit 0 约 1.7 分钟，diff pass 3/3，gate --port exit 0；工具链构建约 0.5 s）
- [x] skill 走查：不引导硬编码、不引导跳过错误分支（W152 / CS-157：3 个 skill + `skills/README.md` 逐条核对，修正命令约定与 `record-fixture` 非确定性指引、补「不得删改录制 `expect`/错误用例」禁止项；证据见 `status-audit.md` §3 skill 走查行 / §6 W152）

## M4 — 多后端与整应用（探索）

- `--target native` 录制与回放
- `app record` / `app replay`（显式代理抓真实交互，合成数据）
- `fuzz`：基于录制的变异输入（**计划生成 + driver `--plan` 执行 + diff 比对已闭环**，见 `examples/fuzz/`）

## M5 — 可选加分项

- `contract`（基于 `moon info` 的 `.mbti` 契约校验）
- `prove` 实验（`moon prove` / Why3，风险 R-08）
- `bench`

## 贡献轨道（与主轨道并行，规则见 `06-ecosystem/contribution-charter.md`）

| 里程碑 | 组件交付 | 生态验收 |
| --- | --- | --- |
| M1 | C1 `mbt-anything-harness`、C2 `deterministic`、C4 `proc-capture` 以 Sandbox 阶段发布 | 三者 `moon test` 绿；`js` + `native` 双后端 CI |
| M2 | C5 `verdict-report` schema 包；报告可转 JUnit/TAP/SARIF/CTRF（纯函数层已完成） | schema 通过 `Omochice/schema` 校验 |
| M2.5 | C7 `moon-dist` 打通 Linux x64 + macOS arm64 发布 | 一次 tag 产出产物 + 校验和 + Homebrew formula |
| M3 | C3 `mbti-bindgen`、C6 `fixture-guard` 发布；agent 插件 + `action.yml` | 有外部试用者（≥1） |
| M4 | C8 上游 issue/RFC（native 共享库）；C10 mooncram 提案 | 上游有明确回应（接受/拒绝/转 RFC 均计入） |
| M5+ | C9 `js-semantics`（先评估复用 `dowdiness/js_engine`） | — |

**章程 §9 的度量挂在 M4 门**：≥2 个组件被项目外使用、≥3 个上游 issue/RFC 已提交。

## 关键路径与依赖

```
M0 ─┬─> M1 ─> M2 ─┬─> M3 ─> M4 ─> M5
    │             │
    └─ 工具链实测 ─┘（S-15 补齐，否则 M1 的 build 参数可能过期）
```
