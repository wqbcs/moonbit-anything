# Changelog

遵循语义化版本；`0.x` 期允许破坏性变更，但会在此高亮。

## 0.1.0 - 2026-12-25

- 初始 Sandbox 版本：
  - `replay_to_observed_native`（call/HTTP/stateful 录制回放与 observed 行生成）
  - `replay_plan_native`（输入集与变异/归约计划回放）
  - `write_replay_output`（原子写 observed）
  - `watch_snapshot` / `watch_restore`（`watch_files` 文件副作用快照）
  - native 实现复用 `src/core/proc_capture`；js 后端统一报 `Toolchain` 3
  - `replay_test.mbt`（含 native 专属进程/HTTP/stateful 用例）
