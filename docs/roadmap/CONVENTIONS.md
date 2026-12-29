# 项目规范

> 状态：Approved · 2026-12-25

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

## 领域索引

已写：架构、代码、测试、提交和文档（本文件表内各条）；提交和分支（checks.json 的 commit-format 规则引用 CONVENTIONS）。不适用：数据迁移（无数据库）、安全隐私（无服务端；录制合规见 recording-format.md）、界面和设计系统（无图形界面）、国际化和无障碍。待补（下一轮规划按现有代码多数写法提取）：目录和命名、状态和数据流、接口契约、错误处理和日志、性能预算、依赖。

## 来源

- AGENTS.md、现有代码多数写法、`docs/02-architecture/extending.md`、`docs/03-spec/`、`docs/06-ecosystem/contribution-charter.md`。
