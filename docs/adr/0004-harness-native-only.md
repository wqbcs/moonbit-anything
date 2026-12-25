# ADR-0004 工具本体仅 native 后端

- 状态：Accepted
- 日期：2026-12-22

## 背景

工具需要：启动子进程、捕获 stdio、文件系统遍历、TLS、本地 HTTP 代理监听。
第三方包 `moonbitlang/async` README 的能力分布 [S-07]（**注意：这是第三方包，不等于随附 core；本机实测 core 无 async，见 [S-23]**）：

> "full support on Wasm1/native backend on Linux/MacOS/Windows, and has limited, browser-compatible support on JavaScript backend"

## 备选方案

1. 仅 native（C 后端 release）
2. native + wasm（希望单文件免安装，但进程/网络能力在 wasm 上依赖宿主）
3. 用 Rust/Node 写工具，只把"端口"限制在 MoonBit

## 决策

采用方案 1。

## 理由

- `process` / `socket` / `tls` 是硬需求，wasm 侧只能靠宿主导入，等于把复杂度转嫁给用户。
- 方案 3 会破坏"用目标语言写工具"的核心叙事，也让工具无法复用 MoonBit 的测试与覆盖率设施。

## 后果

- 正面：能力完整、行为可预测。
- 负面：
  - 必须为 Linux x64 / macOS arm64 / macOS x64 / Windows x64 各出二进制
  - 无法 `moon run` 一键试用 wasm 版本
  - Windows 上依赖 OpenSSL 分发（风险 R-06 相邻）
- 缓解：用 `moon install` 作为 MoonBit 用户的主分发，另出独立二进制包。

## 失效条件

若 `core/async` 在 wasm 后端提供宿主无关的进程/网络抽象，重评方案 2。
