# 项目规范

> 状态：Approved · 2026-12-26

| 领域 | 规范 | 怎么检查 |
|---|---|---|
| 架构 | `src/core/model` 是纯函数核心，不直接做文件/进程/网络 IO；平台能力经 `platform*.mbt`/`@fs` 注入 | 评审；`moon check --target js --deny-warn` |
| 架构 | CLI 只做参数解析与接线，命令放 `cmd/moonbit-anything/commands_*.mbt`，可测规则先落 model 纯函数 | 评审；model 测试 |
| 架构 | 平台差异用 `#cfg(target="native"/"js")` 成对实现；共享能力放组件包 `proc_capture`/`harness` | 评审；双后端 check 与组件测试 |
| 代码 | 新子命令/选项先改 `docs/01-product/cli-surface.md` 规格，再改 `cli_args.mbt` 的 `command_specs()`/`flag_specs()` 与帮助 | 评审；`cli_args_test` |
| 代码 | 错误统一走 `EngineError` 与固定退出码（0/1/2/3/4），不吞异常、不写假成功；生成物不含录制字面量，未实现桩必须 `raise` | 评审；`error_test`/`selftest`/`bridge_test` |
| 测试 | 修复缺陷先补回归测试；不删除、不跳过、不弱化已有测试或放宽判定规则来换取通过 | `moon test --target js && moon test --target native`；评审 |
| 测试 | 行为同时覆盖 js 与 native（平台专属用 `#cfg` 并列入 traceability 说明） | 双后端测试；`trace --check` |
| 提交和文档 | 提交说明用 `docs:` / `spec:` / `feat:` / `fix:` / `chore:`（合并提交 `merge:`） | `node docs/roadmap/tools/check.mjs docs/roadmap --base {base}` |
| 提交和文档 | 先文档后代码；规格与实现同步更新；未验证能力标“未验证”并挂来源编号 | 评审；`trace --root . --check` |
| 提交和文档 | 新增 docs/ 下 Markdown 必须有“状态：”行并登记到 docs/INDEX.md | `moon run --target native cmd/moonbit-anything -- trace --root . --check` |
| 目录和命名 | docs 用四位编号前缀与 kebab-case 文件名；MoonBit 文件 snake_case，测试 `xxx_test.mbt`、白盒 `xxx_wbtest.mbt`；包路径即目录（`src/core/model`、`src/core/harness`、`cmd/moonbit-anything`）；命令实现放 `commands_*.mbt` | 评审；`check.mjs` 的 commit-format 规则；`trace --check` |
| 状态和数据流 | unit 目录是状态单位：`manifest.json`、`recording.jsonl`、`observed.jsonl`、`contract.json`、`fuzz.json`、`bridge-ir.json`、`input-set.json`、`session.json` 等固定文件名由 CLI 读写，语义以 `docs/03-spec/` 的 MF/RF/CT 条目为准；不新增隐式状态文件 | 评审；`docs/03-spec/` 与 `scan_unit_paths` |
| 接口契约 | 对外 CLI 契约的唯一来源是 `docs/01-product/cli-surface.md`；`--json` schema 一律 `moonbit-anything/<name>@1`；新增/改动先改规格与 CS 条目再改 `cli_args.mbt` | 评审；`cli_args_test`；`check.mjs` |
| 错误处理和日志 | 错误走 `EngineError` + 固定退出码（0/1/2/3/4）；消息用中文并带上下文（文件/行号/规则号如 MF-06）；`--json` 出错走 `report@1` 的 `error` 字段（`--diagnose` 写诊断包）；不静默吞错 | 评审；`error_test`/`error_report_test`；`--json` 断言 |
| 性能预算 | 大录制回归锁：`perf_large_test` 的 10000 条动作解析+比对+裁决 < 30s（js/native）；热路径改动须保持该测试通过 | `moon test --target js && moon test --target native` |
| 依赖 | 运行时依赖仅 `gmlewis/sha256@0.18.4`（ADR-0013）；新增依赖需 ADR（备选对比、许可证、退出成本）并在 `docs/00-research/sources.md` 登记来源；`R/tools` 与 mbtx 脚本零新依赖 | 评审；`moon.mod` 变更评审 |

## 领域索引

已写：架构、代码、测试、提交和文档、目录和命名、状态和数据流、接口契约、错误处理和日志、性能预算、依赖（本文件表内各条）；提交和分支（checks.json 的 commit-format 规则引用 CONVENTIONS）。不适用：数据迁移（无数据库）、界面和设计系统（无图形界面）、国际化和无障碍；安全隐私无服务端，录制与密钥合规见 `docs/03-spec/recording-format.md`（RF-23）与 `scan`。

## 来源

- AGENTS.md、现有代码多数写法、`docs/02-architecture/extending.md`、`docs/03-spec/`、`docs/06-ecosystem/contribution-charter.md`。
