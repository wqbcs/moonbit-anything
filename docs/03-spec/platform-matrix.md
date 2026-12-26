# 平台支持矩阵

> 状态：Approved · 2026-12-22 · 解决 PRD 与 R-18 的口径冲突
> 图例：**S** = 声明支持（进 CI，失败即阻断）｜**E** = 实验（不进阻断门）｜**N** = 不支持（明确报错）

## 1. 矩阵

| 里程碑 | js · Linux | js · macOS | js · Win | native · Linux | native · macOS | native · Win | wasm-gc（任意 OS） |
| --- | --- | --- | --- | --- | --- | --- | --- |
| M1 | S | S | E | S | S | N | N |
| M2 | S | S | E | S | S | E | N |
| M3 | S | S | S | S | S | E | N |
| M4 | S | S | S | S | S | S | E |
| M5 | S | S | S | S | S | S | E |

| 规则 | 内容 |
| --- | --- |
| PM-01 | 声明为 **S** 的组合必须有 CI 条目；无 CI 的组合不得标 S |
| PM-02 | 标 **N** 的组合必须在 `info --json` 的 `targets_supported` 中体现，并在使用时返回 `Usage`（退出码 2）并给出替代建议 |
| PM-03 | 标 **E** 的组合允许不稳定，但失败必须在报告中标注 `experimental: true`，不得伪装成 S |
| PM-04 | 矩阵升级（E→S）需要连续 2 个版本 CI 绿，并在 `milestones.md` 记录 |

## 2. 依据

| 结论 | 依据 |
| --- | --- |
| Windows 的进程语义存在差异（`process` 示例显式排除 Windows） | [S-18]、R-18 |
| 工具本体仅 native（js 后端 async 能力受限） | ADR-0004、[S-07] |
| wasm-gc 回放未验证 | R-03、`build-and-run.md` BR-07 |

## 3. 与 PRD 的一致性修正

PRD 原写"平台：Linux x64、macOS arm64、Windows x64"（MVP 全支持）。
按本矩阵更正为：

- **M1 声明支持**：Linux x64 + macOS arm64（js 与 native）
- Windows：M1 为实验，M3 起声明支持
- wasm-gc：M4 起实验

> 冲突已回填 `prd.md` §4，此后以本矩阵为准（PM-05：任何平台口径冲突以本文件为唯一权威）。

| 规则 | 内容 |
| --- | --- |
| PM-05 | 平台支持口径的唯一权威是本文件；其它文档引用而不得自述 |

> 实现口径注记（W46 / W51 / ADR-0015）：`info --json` / `doctor` 的 `targets_supported` 当前固定为 `["js","native"]`（按构建目标，不区分 OS；Windows 的 js 在 M3 为 S、native 为 E，均属支持面；wasm-gc 为 N 不声明）。PM-03 已实现：当前里程碑 M3 下，Windows × native（E）的报告顶层写 `experimental: true`（`diff`/`gate`/`confidence` 单 target、`gate --target all` 分组及顶层、`--json` 错误报告；target 未知回退工具自身 target；S 组合不写该字段）；人读输出追加一行提示。里程碑升级（如 M4 把 Windows × native 升 S）时必须同步 `is_experimental_platform` 与本注记。**W59**：CI 新增 `platform-matrix` job（ubuntu/macos/windows × js/native）为本矩阵各组合提供 CI 条目（PM-01）；Windows × native（E）用 `continue-on-error` 不阻断，其余 S 组合阻断（远端未实测）。
