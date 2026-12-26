# ADR-0015 报告标注 `experimental: true`（PM-03 落地）

- 状态：Accepted
- 日期：2026-12-25
- 相关：`platform-matrix.md` PM-03、`cli-surface.md` §5 / CS-61、`status-audit.md` §3、IP-51

## 背景

`platform-matrix.md` 的 PM-03 规定：矩阵中标 **E**（实验，不进阻断门）的组合允许不稳定，但失败**必须在报告中标注 `experimental: true`**，不得伪装成 **S**。
W46 的实现口径注记已披露：`targets_supported` 固定为 `["js","native"]`，报告尚未携带 `experimental: true`（PM-03 未实现）。
按当前里程碑 **M3** 的矩阵，唯一属于 **E** 的已支持组合是 **Windows × native**（js 任意 OS、native Linux/macOS 均为 **S**；wasm-gc 为 **N** 不支持）。

## 备选方案

| 方案 | 说明 | 风险 |
| --- | --- | --- |
| A 只在人读输出追加提示，不改 report@1 | 不改 JSON schema | 机器消费者（CI/报告聚合）无法区分 E 与 S；违反"报告中标注" |
| B 在报告所有位置强制新增字段（即使 S 也写 `false`） | 字段形态统一 | 改变既有报告字节输出（大量测试/样例快照需更新），且与"只增不改、最小侵入"相悖 |
| C 在 report@1 顶层增加**可选** `experimental: true`：仅当当前 OS × 评估 target 组合为 **E** 时出现 | 向后兼容；未启用时输出保持不变 | 需要把平台矩阵的当前里程碑口径落进代码（里程碑升级需同步） |

## 决策

采用 **C**：

- 纯函数：`is_experimental_platform(os_windows, target)`（当前矩阵 M3：`os_windows && target == "native"`）；`mark_experimental(report, flag)` 在顶层写入 `"experimental": true`（仅 flag 为真；不修改其它字段）。
- CLI 计算当前 OS：native 编译期 `platform="windows"`；js 运行时读 `process.platform === "win32"`；报告 target 取评估 target，未知时（如 usage/io 错误报告）回退到工具自身构建目标。
- 标注范围：`diff`/`gate`/`confidence` 的单 target report@1（`--json` 与 `--report` 同源）；`gate --target all` 的每个分组报告按各自 target 标注，顶层仅在任一分组为 E 时标注；`--json` 错误报告（`verdict=error`）同样标注。
- 人读模式在对应报告行后追加一行 `experimental: true（平台矩阵 E：Windows × native；PM-03 / ADR-0015）`。
- **S** 组合（及 Linux/macOS）不出现该字段，现有报告字节不变；`targets_supported` 仍为 `["js","native"]`（E 仍属支持面，PM-02 只要求 N 不得声明；wasm-gc 为 N 不在列表）。
- 文档同步：`cli-surface.md` 新增 **CS-61** 并在 §5 schema 示例中列出可选字段；`platform-matrix.md` 更新实现口径注记；`traceability.md` / `status-audit.md` / `improvement-plan.md` 登记证据。

## 后果

- 正面：满足 PM-03；Windows × native 的通过/失败不再与 S 组合混淆；字段可选且只增不改（CS-06 兼容规则）。
- 负面：当前里程碑口径写在代码常量（M3）中；升级里程碑（如 M4 起 Windows × native 升 S、wasm-gc 进 E）时必须同步 `platform-matrix.md` 与 `is_experimental_platform` 并补测试。
- 投影（JUnit/TAP/SARIF/CTRF）暂不新增 experimental 投影字段；如需请另立 ADR（避免改变外部格式契约）。

## 失效条件

- 平台矩阵修改（里程碑升级、OS 组合变化）→ 更新 `is_experimental_platform`、测试与 `platform-matrix.md` 注记；若字段形态变化（例如要求 S 也写 `false`）→ 新 ADR 取代本决策。
