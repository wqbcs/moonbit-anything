# PRD：moonbit-anything

> 状态：Approved · 版本：v0.1（Phase 0 定稿） · 2026-12-22

## 1. 问题陈述

把现有程序（首版：JS/TS）改写成 MoonBit 时，团队会遇到三个具体问题：

1. **无法证明没改坏**——单元测试是围绕原实现写的，重写后大部分失效；靠人眼比对不可持续。
2. **不知道从哪开始**——整体重写风险高，缺少"可独立回滚的最小切片"边界。
3. **AI 生成代码会造假**——agent 为了让测试变绿，倾向把录制结果硬编码进源码（已有实证：35 个值被硬编码 [S-01]）。

现有缓解手段（diff 两份代码、随手写几个测试）无法回答一个关键问题：
**"这个端口在真实输入下的可观测行为，和原程序一致吗？"**

## 2. 目标用户

| 用户 | 场景 | 需要什么 |
| --- | --- | --- |
| MoonBit 应用开发者 | 把 Node 服务/CLI 迁到 MoonBit 以获得单二进制与 wasm 分发 | 可回放的验收证据 |
| 用 AI agent 做迁移的工程师 | Claude Code / Codex 自动改代码 | 能卡住造假的 gate |
| MoonBit 生态贡献者 | 移植某个知名库（如 zoxide、typst 类） | 覆盖率与置信度报告 |
| MoonBit 库作者 | 想给自己的包增加"外部程序对照"能力 | 可独立引用的 harness 组件（见章程） |

## 2.5 第二目标：向生态回馈可独立使用的组件

本项目不是一次性工具。中途要解决的难题按 `06-ecosystem/contribution-charter.md` 拆成独立开源组件（C1–C10），
每个组件都能脱离 CLI 单独使用（例：`deterministic` 可给任何 MoonBit 项目钉住时钟；`mbt-anything-harness` 可录制任意第三方 CLI）。

这一目标不是"顺手做"，而是**验收项**：章程 §9 规定 M4 前至少 2 个组件被项目外使用、至少 3 个上游 issue/RFC 提交。

## 2.6 竞争与边界（必须对外说清）

| 已有项目 | 它做什么 | 与本项目的关系 |
| --- | --- | --- |
| `moonbitstack/moontest` [S-16][S-46] | **语言内**统一测试：fixture DI、属性收缩、四维差分仲裁、归一化器、假时钟、TAP/JUnit/CTRF/SARIF | 互补。它看不见"另一个语言的原程序"；我们沿用其报告格式习惯（JUnit/TAP/SARIF/CTRF） |
| `kaigeliang/casekit` [S-42] | MoonBit 侧**同语言跨后端**（native/js/wasm/wasm-gc）录制并比较行为 | 不同层：同语言跨后端 vs 跨语言端口（原程序 vs MoonBit 端口）；报告字段约定互相借鉴，不重复实现 |
| `zrr1999/moonsmith` [S-43] | MoonBit 差分执行框架：模板生成、多配置执行、**首次分歧自动归约** | 借鉴其"候选 → 独立确认 → 存证"流程；我们的 `reduce` 面向录制回放的 argv/stdin 最小化，不引入其引擎 |
| `f4ah6o/turtles` [S-44] | MoonBit 变异测试（cargo-mutants 思路）：改源码找语言内测试盲点 | 互补：turtles 面向源码变异；我们的 `selftest` 是植假端口/篡改录制验证工具自身反造假；不重复造 `mutate` 子命令 |
| `chenqi-arch/moonbit-project` [S-16] | MoonBit 侧 HTTP 录制/回放 | 互补。它不涉及外部进程与跨语言端口 |
| `weopqrst/mooncassette` [S-16] | LLM 交互 cassette | 场景不同 |
| `rust-anything` 家族 [S-01] | Rust 作为目标语言 | 同方法论、不同目标语言；赛道无重叠 |

一句话边界：**语言内/同语言跨后端的证据交给 `moon test` / `quickcheck` / `moontest` / `casekit`；源码变异盲点找 `turtles`；差分归约流程参考 `moonsmith`；跨语言端口（原程序 vs MoonBit）的录制回放与裁决由本项目提供。**

## 3. 价值主张

- **本地优先**：无账号、无遥测、数据不出机器（ADR-0005）。
- **语言原生**：命令行用 MoonBit 写，不引入 Node/Python 作为工具运行时。
  当前事实：异步 IO 依赖**未定** —— `core/async` 在开发仓可用但本机 stable 工具链不可用，`moonbitlang/async` 安装未验证（[S-23]、R-17）。
- **多后端对比**：同一份录制可对 `js` / `wasm-gc` / `native` 分别回放 [S-05]（wasm-gc 路径 v0.2 实验，未验证）。
- **反造假**：自带 `selftest` 与变异输入探测，工具自身可被检验。

## 4. MVP 范围（M1–M2）

### 必须有
- `moonbit-anything record <unit>` —— 录制一个可执行单元（CLI / 函数导出 / HTTP handler）的行为
- `moonbit-anything diff <unit>` —— 回放并给出逐条差异
- `moonbit-anything gate <unit>` —— 合成裁决 + 置信度说明
- `moonbit-anything selftest` —— 植入错误端口，证明 diff/gate 会拒
- 目标语言：**仅 MoonBit**；源语言：**仅 JS/TS**
- 后端：`js`（主）+ `native`（次）；**M1 不依赖异步运行时**（纯文件 IO + 宿主驱动，ADR-0008）
- 平台：M1 声明支持 Linux x64 + macOS arm64；Windows 为实验（M3 起声明支持）；wasm-gc M4 起实验。**以 `03-spec/platform-matrix.md` 为唯一权威**

### 明确不做（v0.1）
- Python / Go / Java / Rust 作为源语言
- 整应用前置门（`front-door`）、影子流量、生产切流
- 账号、云端报表、团队协作、收费
- "值不值得移植"评估（缺数据池，见 R-11）
- 形式化验证作为 gate 环节（仅可选 `prove` 实验）

## 5. 用户旅程（首版）

```
# 1) 在原仓库里建立对比单元
cd ~/my-node-cli
moonbit-anything record my-node-cli --inputs inputs.json --pin-clock 2026-01-01T00:00:00Z --entry ./dist/index.js --observed observed.jsonl
#  → .mbt-anything/units/my-node-cli/{recording.jsonl, manifest.json, contract.json}（inputs.json 为 input-set@1，ADR-0014）

# 2) 在 MoonBit 侧实现端口
moonbit-anything bridge --lang js --target js ./dist/index.js
#  → 生成 moonbit-anything/port/ 骨架 + 回放驱动

# 3) 对比
moonbit-anything diff my-node-cli
#  → 第 4 行第 17 列：body.title 不同（200 保持不变）

# 4) 裁决
moonbit-anything gate my-node-cli
#  → PASS (js)｜未证明：错误分支无录制覆盖（0/6）
```

## 6. 成功指标（M2 验收）

| 指标 | 目标 |
| --- | --- |
| selftest 覆盖的造假手法 | 17 类齐全（硬编码值、忽略错误分支、放宽退出码、静默截断输出、跳过副作用、回退原程序、篡改已签名录制、HTTP 响应头差异、额外文件副作用、用例输出互换、用例漏报（missing-case）、用例多报（extra-case）、未显式接受的豁免（unaccepted-exemption）、伪造 fuzz 证据（tamper-fuzz）、伪造 known-diffs 豁免条目（tamper-known-diffs）、跨 target 比较（cross-target）、伪造证明结论（fake-proven）） |
| 对 `json-server` 类样例的回放 | ≥ 100 条录制动作用例，零假阳性 |
| 单次 gate 耗时 | < 60s（1,000 条动作） |
| 差异报告可定位性 | 每条差异可指到 line/column 或字段路径 |
| 文档-实现一致性 | `docs/03-spec/` 用例 ID 与测试 1:1 可查 |

## 7. 依赖与前提

- 假定被测 JS/TS 程序可在 Node 18+ 下以确定性方式运行（时钟/随机性可注入）。
- 假定用户能接受"显式代理"方式抓 HTTP（见 R-05）。
- 假定 MoonBit 工具链版本与 `sources.md` 记录一致（R-12）。
