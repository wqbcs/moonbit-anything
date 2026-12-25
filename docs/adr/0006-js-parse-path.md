# ADR-0006 JS/TS 解析路径：宿主侧 IR 为主，tree-sitter 为辅

- 状态：Accepted
- 日期：2026-12-22
- 相关：ADR-0003（JS/TS 先行）、C3（mbti-bindgen）、S-16、S-20

## 背景

`bridge` 需要知道"原程序导出了哪些函数/方法、参数与返回类型是什么"，才能生成端口骨架。
对标项目用 Rust + oxc 在 Rust 内解析 TS/JS（DECISIONS D4 [S-20]）。MoonBit 侧有两条路：

1. 在 MoonBit 内用 tree-sitter 解析：生态已有 `moonbit-community/tree-sitter-javascript`、
   `tonyfettes/tree_sitter_javascript` [S-16]。
2. 交给宿主（Node）解析，输出一份稳定的 IR（JSON），MoonBit 只消费 IR。

## 备选方案

| 方案 | 优点 | 缺点 |
| --- | --- | --- |
| A 纯 tree-sitter（MoonBit 内） | 不依赖 Node、可离线、可复用到其他 JS 工具 | 需自建"语法树 → 导出面"的语义分析；CST 转 API 模型工作量大；TS 类型信息在 tree-sitter 里不完整 |
| B 宿主侧 IR（Node + TS 编译器/esbuild/acorn） | TS 类型信息直接可得；与"被测程序本来就跑在 Node 上"一致；IR 可缓存、可入库 | 需要 Node 参与 bridge 阶段；IR 需版本化 |
| C 混合：B 产 IR，A 做二次校验 | 兼顾准确性 | 两套解析器都要维护 |

## 决策

**B 为主（v0.1），A 为可选增强（M3 起评估）。**

- `bridge` 阶段允许依赖 Node（此时被测程序本来就需要 Node 才能跑）。
- IR schema 独立版本化，纳入 `03-spec/` 管理（后续补 `bridge-ir.md`）。
- 若后续要支持"无 Node 环境"（例如纯 TS 类型仓库），再切 A 作为 fallback。

## 后果

- 正面：v0.1 不必先写一个 JS/TS 语义分析器；TS 泛型/可选参数/重载信息可直接读取，正好对上 `#export_name` 的限制（不可用于泛型/可选参数，需在生成时拍平 [S-05]）。
- 负面：`bridge` 不再是"纯 MoonBit 工具"；离线环境需要预生成 IR。
- 缓解：IR 与录制一样落盘（`.mbt-anything/units/<unit>/bridge-ir.json`），支持脱离 Node 重放生成。

## 失效条件

- 若 `tree-sitter-javascript` 在 MoonBit 侧能稳定给出 TS 类型信息（含 `.d.ts` 关联）→ 重评方案 C。
- 若上游出现 MoonBit 原生 TS 解析器 → 直接切 A。
