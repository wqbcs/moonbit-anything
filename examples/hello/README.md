# hello

最小闭环示例：一个调用，录制与观测完全一致。

```bash
moon run --target native cmd/moonbit-anything -- diff hello --dir examples/hello
# 期望：verdict=pass，退出码 0
```

覆盖：`RF-06`（header 必填）、`RF-10`（id 形式）、`MF-05…MF-10`（manifest 校验）、`VR-13`（pass 三条件）。
