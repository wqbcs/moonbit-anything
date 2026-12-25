# ADR-0002 目标语言只支持 MoonBit

- 状态：Accepted
- 日期：2026-12-22

## 背景

rust-anything 支持 12+ 种源语言、单一目标语言（Rust）。
本项目名字与定位都锚定 MoonBit。是否要像 `rea` 那样做"任意源 → 任意目标"？

## 备选方案

1. 单一目标语言：MoonBit
2. 多目标语言（MoonBit + Rust + Zig）
3. 通用 port 框架（目标语言由插件提供）

## 决策

采用方案 1。目标语言只支持 MoonBit。

## 理由

- 判定规则与语言语义强绑定（错误映射 `TypeError→InvalidArgument` 等见 `verdict-rules.md` VR-07），
  多语言会让规则表指数膨胀。
- MoonBit 的多后端（js/wasm-gc/native）已经是足够的"横向维度"，把复杂度花在这里更有差异化。
- 单目标才能做到"工具本身用目标语言写"的自举叙事。

## 后果

- 正面：规格封闭、可维护；叙事清晰。
- 负面：不做 Rust 用户，市场更小（见 R-09）。
- 架构影响：`bridge` 只实现 MoonBit 侧（见 ADR-0003）。

## 失效条件

若 MoonBit 用户基数增长 10 倍以上，或多目标需求有明确付费意愿，重新评估方案 3（插件化）。
