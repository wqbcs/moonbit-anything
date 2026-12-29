# Changelog

遵循语义化版本；`0.x` 期允许破坏性变更，但会在此高亮。

## 0.1.0 - 2026-12-25

- 初始 Sandbox 版本：
  - `CapturedProcess`、`CapturedStreamInfo`、`CapturedStream`、`CaptureOutcome` 类型与访问器
  - `captured_stream_info`（RF-14 base64 二进制 / RF-15 字节截断）、`minimal_env`
  - native `run`（超时、临时 stdin、启动失败、输出上限）；js 返回 `CaptureSpawnFailed`
  - `proc_capture_test.mbt`（js/native 双目标）
