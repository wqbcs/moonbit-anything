# proc_capture（C4）

> 状态：Sandbox · 版本 0.1.0

子进程捕获共享组件：运行程序、捕获 stdout/stderr（文本或 base64 二进制并标注截断）、退出码与超时。CLI 的 gate/replay/version 探测等经此组件执行子进程，避免每处重复写进程代码。

## 支持后端

- **native**：真实执行子进程（`core/async/process`）。支持超时、stdin 文本、显式 cwd/环境变量、输出字节上限截断。
- **js**：仅编译桩，`run` 返回 `CaptureSpawnFailed`（js 后端没有子进程能力，由调用方降级或报错）。

## 公开 API

- `captured_stream_info(bytes, limit) -> CapturedStreamInfo`：按字节上限生成文本或 base64 二进制流信息（RF-14/RF-15）。
- `minimal_env(extra_env?) -> Map[String, String]`：构造最小环境变量（DR-12）。
- `run(program, args, stdin_text?, cwd?, extra_env?, inherit_env?, timeout_ms?, limit_bytes?) -> CaptureOutcome`（async）：执行子进程。
- `CaptureOutcome`：`CaptureCompleted(CapturedProcess)` / `CaptureTimedOut` / `CaptureSpawnFailed(String)`。
- `CapturedProcess::exit_code/stdout/stderr`；`CapturedStreamInfo::stream/text_lossy/truncated_bytes/to_json`。

## 最小示例

```bash
moon test --target js
moon test --target native
```

## 不做什么

- 不做 shell 解释：`args` 是 argv 数组，直接传给子进程，不展开通配符、不拼接命令。
- 不做重试、并发调度、网络访问或权限提升。
- 不负责录制、比对或裁决（分别由 `src/core/model` 与 `src/core/harness` 承担）。

## 阶段

Sandbox（贡献轨道入口阶段，尚未发布到 mooncakes.io）。变更见 `CHANGELOG.md`。
