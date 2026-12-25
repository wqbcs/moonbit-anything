# stateful

有状态对象的录制形态：`ctor` 建立 handle，后续 `method` 作用于同一 handle（RF-27…RF-29）。

```bash
moon run --target native cmd/moonbit-anything -- diff stateful --dir examples/stateful
# 期望：verdict=pass
```

覆盖：RF-27（`ctor.class` 与 `method.handle` 的字段形态）、RF-29（`expect.ok` 的返回/抛错形态）。

> 说明：RF-28（`handle` 必须由先前的 `ctor` 建立）已在 `src/core/model/action.mbt` 的 `parse_actions` 中校验（重复 handle / 引用未建立 handle 均报 `InvalidFormat`）。

## 回放（内建 replay）

```bash
moon run --target native cmd/moonbit-anything -- replay examples/stateful/recording.jsonl --entry examples/stateful/port.js --out examples/stateful/observed.jsonl
moon run --target native cmd/moonbit-anything -- diff stateful --dir examples/stateful
```

`port.js` 通过 stdin/stdout 的 JSON 行协议接受 `ctor`/`method` 调用（DR-20…DR-23），
`observed.jsonl` 即由该命令生成（不是手写）；`replay` 会自动识别有状态录制。
