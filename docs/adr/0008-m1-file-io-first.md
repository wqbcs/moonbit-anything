# ADR-0008 M1 不依赖异步运行时（纯文件 IO + 宿主驱动先行）

- 状态：Accepted
- 日期：2026-12-22
- 相关：R-17、S-23、C1

## 背景

架构最初把 record/replay 建在 `core/async` 上。实测 [S-23]：

- 随附 core **没有** `async`（import 直接失败）；
- `moonbitlang/async` 在本环境 `moon add` 超时，安装未验证；
- 即使用户环境能装，版本锁与 registry 可达性仍是长期负担。

若 M1 依赖 async，则"第一天就跑不起来"的概率极高，而 async 只影响**执行**，不影响**格式与判定**——
后者才是本项目的价值核心。

## 备选方案

| 方案 | 说明 | 风险 |
| --- | --- | --- |
| A 继续依赖 async | record 用 `@process` 直接驱动被测程序 | 干净环境装不上就全盘阻塞（R-17） |
| B 纯文件 IO + 宿主驱动 | 工具只负责：生成驱动脚本、读录制、比对、裁决；由宿主（Node/shell）执行端口与原程序，把观测写到文件，工具再消费 | 需要设计"观测文件"协议；进程控制不在工具内 |
| C B 为默认、async 可选加速 | 同 B，但提供 async 路径作为后续优化 | 两套实现，维护成本 |

## 决策

采用 **B**（M1），并允许 C 在 M3 之后作为可选优化。

具体形态：

1. `record` 生成 `<unit>/driver.mjs`（或 `.sh`），由用户/CI 显式执行；
2. 驱动把每个 action 的观测写成 `observed.jsonl`（结构同 `recording.jsonl` 的 `expect` 部分）；
3. `moonbit-anything diff` 只做**纯函数比对**：读两份 JSONL → 归一化 → 差异 → 报告；
4. 工具本体只依赖文件 IO（`core/std` 级能力），不需要进程、网络、异步。

## 理由

- **判定逻辑与执行解耦**：本项目真正难的是"什么叫等价"，不是"怎么 spawn 进程"。
- 让 M1 在**任何**能跑 `moon build` 的环境跑通（含无网络、无 registry）。
- 与 `moontest`/`moon test` 的边界更清晰：执行层是宿主的事，证据层才是我们的事。
- 留给 C1 组件独立演进的空间：C1 将来接入 async 时，`diff` 层零改动。

## 后果

- 正面：M1 风险大幅下降；依赖面缩小到"文件读写 + 字符串/JSON"。
- 负面：
  - 进程控制（超时、信号、进程树）不在工具内 → `runtime-policy.md` 的超时语义由驱动脚本实现并在 `observed.jsonl` 里标注 `timeout: true`；
  - 用户体验多一步（先跑驱动再 diff）→ 提供 `moonbit-anything run <unit>` 作为薄封装（仍走宿主脚本）。
- 约束：`observed.jsonl` 与 `recording.jsonl` 必须共用格式（复用 `recording-format.md` 的 `expect` 结构），否则比对层要写两套。

## 失效条件

- 若 `core/async` 进入随附 core 且 `moon add` 在干净环境稳定成功（连续 2 个版本）→ 重评方案 C，把进程控制收进工具。
- 若用户调研显示"多一步执行"是主要流失原因 → 提前做方案 C。
