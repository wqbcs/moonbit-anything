# ADR-0009 CLI 后置：先交付纯函数判定核心，平台层独立演进

- 状态：Accepted
- 日期：2026-12-22
- 相关：ADR-0008、R-17、R-20、S-23、S-33

## 背景

M1 原计划直接交付 `record`/`diff`/`gate` 三个 CLI 命令。实施中撞到两个硬事实：

1. 随附 core **没有** `fs`/`io`/`process`（[S-23]）；`moonbitlang/x` 需从注册表安装，本环境超时（R-17）。
2. C FFI 可用但**字符串需 NUL 结尾**（`puts` 探针输出异常，S-33，未完整验证）；
   `#external` 不是 C FFI（是 inline-wasm）；main 包唯一可用写法是 `options("is-main": true)`。

也就是说：CLI 的第一行代码就要先解决"怎么读一个文件"，而这依赖一个尚未验证的平台层。

## 备选方案

| 方案 | 说明 | 风险 |
| --- | --- | --- |
| A 先做平台层再做 CLI | 立刻写 FFI/JS 双实现 | FFI 细节未验证，可能连片返工；阻塞全部验收 |
| B 先做纯函数判定核心，CLI 后置 | 判定逻辑与 IO 解耦（ADR-0008），验收以纯函数测试为准 | 交付物暂时"不像工具" |
| C 把 CLI 用 Rust/Node 写 | 立刻能跑 | 破坏"用目标语言写工具"的叙事，且与 ADR-0002 冲突 |

## 决策

采用 **B**。

- M1 的验收标准改为：`evaluate`（纯函数）在 `js` 与 `native` 双后端通过全部规格测试；
- CLI（`cmd/moonbit-anything`）与 `platform` 虚拟包作为 **M1.5**，单独排期；
- 平台层的最小接口先冻结为：

```moonbit
// platform/moon.pkg（virtual，has_default: true）
pub fn read_text_file(path : String) -> String raise EngineError
pub fn write_text_file(path : String, content : String) -> Unit raise EngineError
pub fn argv() -> Array[String]
```

## 理由

- 判定正确性是本项目唯一不可替代的价值；IO 是可替换的工程问题。
- 纯函数层已经产出可验证结果（88 个测试、双后端），比"能跑但判定不准"更有说服力。
- 平台层的三个函数足以支撑 CLI，且能用 `virtual` 的 fake 实现在 CI 无文件系统跑通。

## 后果

- 正面：M1 可验收、风险前移；平台层可以独立作为组件（C11）贡献。
- 负面：
  - 现阶段用户无法"装上就能用"，只能 `moon test`；
  - `record` 的驱动脚本（ADR-0008 的 `driver.mjs`）暂时由使用者手写。
- 约束：平台层落地前，任何"已实现 CLI"的表述都属不实（已在 `architecture.md` §1.6 标注未实现项）。

## 失效条件

- 若 `moonbitlang/x` 在干净环境可稳定安装 → 直接用其 `fs`，取消自建平台层的必要性评估。
- 若 FFI 文件读写验证通过（NUL 字符串 + `fread` 全流程）→ M1.5 可缩短为"只做 CLI 接线"。
