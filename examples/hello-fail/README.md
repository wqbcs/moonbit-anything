# hello-fail

故意让端口退出码与录制不一致，用来验证 `exit` 差异被判为**硬失败**（不可豁免）。

```bash
moon run --target native cmd/moonbit-anything -- diff hello --dir examples/hello-fail
# 期望：verdict=fail，退出码 1
```

覆盖：`VR-14`（exit 直接 fail）、`VR-30`（构建失败映射的同类路径）。
