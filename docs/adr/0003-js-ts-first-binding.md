# ADR-0003 绑定层 JS/TS 先行

- 状态：Accepted
- 日期：2026-12-22

## 背景

`diff` 需要"同一输入打两侧"，因此必须能从宿主调端口。
rust-anything 靠 napi / pyo3 生成绑定实现这一点。
MoonBit 现状 [S-05]：

- native `foreign_library` 只产出静态库 `.a`/`.lib`，**不产出 `.so`/`.dll`**
- 宿主必须调 `moonbit_init()`
- 无 PyO3 / napi 等价物
- js 后端可直接输出 cjs / esm / iife
- wasm / wasm-gc 可导出函数供宿主加载

## 备选方案

| 方案 | 说明 |
| --- | --- |
| A | js 后端 ESM 模块 + Node `import` |
| B | 进程内协议桥（stdio JSONL / 本地 HTTP） |
| C | wasm-gc 嵌入（Node / wasmtime） |
| D | 自写 C shim 把 `.a` 包成 `.so`，Python `ctypes` 加载 |

## 决策

v0.1 采用 **A 为主 + B 为兜底**；C 进 v0.2 实验；**D 明确不采用**。

## 理由

- A 零 C 层、零 ABI 风险、无额外构建链，且 Node 是首版源语言生态的运行时。
- B 是语言无关的通用退路，成本低（复用 `async/process`），可平滑扩展到 Python/Go。
- D 需要 MSVC/clang 链、静态库链接、手写绑定，且官方不保证 ABI —— 投入产出比最差。

## 后果

- 正面：v0.1 能快速闭环；不阻塞在 C 工具链上。
- 负面：**首版无法支持 Python 源语言**（PRD 已列为非目标）。
- 技术债：B 路径若成为主路径，需要补"协议 schema 版本化"规格。

## 失效条件

任一条件成立即重评：

1. MoonBit 支持 native 共享库导出
2. 官方出现 Node/Python 绑定框架
3. wasm-gc 宿主支持在所有目标平台稳定
