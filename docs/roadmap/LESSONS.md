# 经验

> 状态：Approved · 2026-12-25

执行者每次开始时读全文。这里只记下次还会遇到的事：环境里的坑、会卡住的命令、不稳定的检查、这个项目特有的做法。任务进度不写在这里，写在日志里。能写成测试或静态检查规则的，优先写成检查，不记在这里。仓库概览和通用常识也不写：agent 自己读得到，写进来只会增加每次会话的开销。

一条一行，不超过 30 行。超了由规划侧在检查点整理：重复的合并，过时的删掉，稳定下来的搬进配置的“环境注意事项”。

## 记录

- 2026-12-25 · 本环境 `moon run --target native cmd/moonbit-anything -- ...` 可直接运行 CLI；`node` 脚本需要沙箱升级执行 · 用 `moon` 调用 CLI，校验脚本直接 `node`。
- 2026-12-25 · docs/roadmap 下新增 Markdown 会被 `trace --root . --check` 扫描 · 每个文件写“状态：”行并登记 docs/INDEX.md。
- 2026-12-25 · `moon fmt --check` 会把格式不合的文件判红 · 提交前跑 `moon fmt`。
- 2026-12-25 · 本机负载高时 `moon version` 要跑几秒，diff/gate 的 5 秒版本探测会超时回落 `current=unknown`；要确定性版本时用 `MBT_ANY_MOON_VERSION=<版本>` 覆盖（ADR-0012） · 验收版本相关现象先看 toolchain.moon 是不是 unknown。
- 2026-12-25 · 机器负载极高时 `proc_capture_test` 的“C4 native run”（spawn `moon version`，30 秒超时）会假红，单独重跑 `moon test --target native -p src/core/proc_capture` 可通过 · 门禁「测试（全）」出红先单独重跑该包确认是否负载抖动（已登记 CORE-016）。
