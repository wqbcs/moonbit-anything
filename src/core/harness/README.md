# harness（C1）

> 状态：Sandbox · 版本 0.1.0

回放共享层：把录制或输入集计划重放到入口程序（Node 脚本、原生可执行、HTTP 服务、stateful 端口），产出 observed JSONL 行。供 CLI 的 `replay` / `diff --replay` / `gate --replay` / `drift` / `fuzz` / `reduce` / `bench` 复用。

## 支持后端

- **native**：真实回放（复用 `src/core/proc_capture`；支持 one-shot call、HTTP、stateful JSON 行协议、计划回放与 `watch_files` 文件副作用快照/还原）。
- **js**：仅编译桩，调用回放函数报 `Toolchain` 3（js 后端无目录遍历与子进程能力）。

## 公开 API

- `replay_to_observed_native(recording_path, entry, timeout_ms, watch_files?, roots?, timings?) -> Array[String]`（async，raise EngineError）：按录制动作重放并生成 observed 行。
- `replay_plan_native(plan_text, entry, header_line, timeout_ms, watch_files?, roots?) -> Array[String]`（async）：按输入集/变异计划重放。
- `write_replay_output(out_path, lines) -> Unit`（async）：原子写出 observed 文件。
- `watch_snapshot(target_dir, watch_files) -> Map[String, String]` / `watch_restore(dir, watch_files, snapshot)`（async，noraise）：受监视文件副作用快照与还原。

## 最小示例

```bash
moon test --target js
moon test --target native
```

## 不做什么

- 不做差异比较或裁决（由 `src/core/model` 的 compare/verdict/pipeline 负责）。
- 不生成驱动脚本（驱动是 CLI 内建子命令，ADR-0010）。
- 不解析语言内测试源码，不修改录制的 `expect` 或错误用例。
- 不自动联网或调用外部服务（HTTP 回放只访问被测端口声明的本地服务）。

## 阶段

Sandbox（贡献轨道入口阶段，尚未发布到 mooncakes.io）。变更见 `CHANGELOG.md`。
