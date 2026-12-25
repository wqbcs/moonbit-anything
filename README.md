# moonbit-anything

> 把程序逐块移植到 MoonBit，并在每一步拿原程序做对比验证。

方法论参考 [`erkamyaman/rust-anything`](https://github.com/erkamyaman/rust-anything)（record → port → replay → diff → gate，MIT），
代码为本仓库独立实现、未复制其代码；参考范围见 [`NOTICE`](NOTICE)。目标语言为 MoonBit。

**当前阶段：M0–M2 已完成，M3 进行中（2 项验收未勾选）。**
已有可运行代码：纯函数判定核心 + CLI（10 个子命令）+ 宿主驱动 / IR 提取脚本 + 6 个样例 + CI；
`moon test --target js` 211/211、`--target native` 212/212（2026-12-25 实测）。
状态与证据见 [`docs/04-process/status-audit.md`](docs/04-process/status-audit.md)，里程碑见 [`docs/05-roadmap/milestones.md`](docs/05-roadmap/milestones.md)。

> **现在可以真的跑一次**（native 后端）：
>
> ```bash
> moon run --target native cmd/moonbit-anything -- diff hello --dir examples/hello
> # 没有 C 工具链也可以：moon run --target js cmd/moonbit-anything -- diff hello --dir examples/hello
> # 未证明：…（首行恒为"没证明什么"）
> # unit=hello verdict=pass cases=1 matched=1 diff=0 skipped=0   → exit 0
>
> moon run --target native cmd/moonbit-anything -- diff hello --dir examples/hello-fail
> # 没有 C 工具链也可以：moon run --target js cmd/moonbit-anything -- diff hello --dir examples/hello-fail
> # unit=hello verdict=fail cases=1 matched=0 diff=1 skipped=0   → exit 1
> ```
>
> `examples/hello/` 里的 `manifest.json` / `recording.jsonl` / `observed.jsonl` 都是合成数据。

实现形态（[ADR-0008](docs/adr/0008-m1-file-io-first.md)）：**不依赖异步运行时**——M1 立项时 `core/async` 不可用；当前工具链（`0.1.20261207`）的 `core/async`、`core/diff` 只在 native/wasm 目标提供（js 目标缺 `fs`/`process`，[S-34]），本仓库尚未迁移，
仍用「纯文件 IO + 宿主驱动脚本 + 纯函数比对」跑通闭环。
任何代码必须先在 `docs/` 里有对应规格，否则不写。

## 这个项目解决什么

跨语言重写最大的风险不是"写不出来"，而是"写出来了但悄悄变了行为"。
本项目提供三条命令撑起闭环：

1. `record` —— 把原程序的行为录下来（输出、错误、退出码、副作用、HTTP 往返）
2. `diff` —— 把同一批输入打到 MoonBit 端口上，逐点比对
3. `gate` —— 把录制回放、构建质量、测试、人工豁免合成一个 CI 可用的裁决

差异化：MoonBit 有 wasm / wasm-gc / js / native 四个可执行后端（另有实验 LLVM 后端，不支持 FFI）[S-05][S-15]，
同一份原程序可以对着多个 target 各跑一遍对比。注意 wasm 的 `println` 依赖宿主导入，实用上受限 [S-05]。

## 与既有项目的关系

- **语言内**的验证（单元测试、属性测试、覆盖率、语言内差分仲裁）：交给 `moon test` / `core/quickcheck` / `moontest`。
- **跨语言**的端口验证（拿另一个语言的原程序当 oracle）：由本项目提供。
- 本项目的中间件（录制、非确定性钉住、绑定生成、发布自动化）会作为**独立组件**回馈生态，规则见
  [`docs/06-ecosystem/contribution-charter.md`](docs/06-ecosystem/contribution-charter.md)。

## 文档地图

| 入口 | 内容 |
| --- | --- |
| [`docs/INDEX.md`](docs/INDEX.md) | 全量文档索引与状态 |
| [`docs/00-research/`](docs/00-research/) | 前置调研：对标分析、MoonBit 能力盘点、风险、来源台账 |
| [`docs/01-product/`](docs/01-product/) | PRD、CLI 对外契约 |
| [`docs/02-architecture/`](docs/02-architecture/) | 架构、绑定策略 |
| [`docs/03-spec/`](docs/03-spec/) | 录制格式、判定规则（可执行规格） |
| [`docs/04-process/`](docs/04-process/) | 文档驱动开发流程 |
| [`docs/06-ecosystem/`](docs/06-ecosystem/) | 生态贡献章程、组件清单、工具链用法 |
| [`skills/`](skills/) | 面向 agent 的三个流程：port-unit / review-diff / record-fixture |
| [`docs/adr/`](docs/adr/) | 架构决策记录 |
| [`docs/05-roadmap/`](docs/05-roadmap/) | 里程碑与验收门槛 |

## 事实基线

本仓库所有技术断言都必须在 `docs/00-research/sources.md` 找到来源。
调研快照时间：**2026-12-22**。工具链复核：`moon 0.1.20261207` / `moonc v1.0.0-rc2`（2026-12-25，[S-34]）。超过 60 天的能力断言在使用前需复核。

## 非目标（首版明确不做）

- 不做 Rust / Python / Go 作为**目标语言**（只做 MoonBit）
- 不做 SaaS、账号体系、遥测、云端报表
- 不做"一键全自动改完整个仓库"——保留人工评审与回滚点
