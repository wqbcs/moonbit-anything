# app-session

多入口整应用会话录制与回放（`session@1` + 动作 `entry` 字段；RF-54/RF-55、DR-33…DR-35、ADR-0020、CS-198/CS-199/CS-201）。

两个入口（`web`、`api`）各有一条 `call` 动作；`session.json` 按入口顺序声明路径，`recording.jsonl` 的动作用 `entry` 归属。

```bash
moon run --target native cmd/moonbit-anything -- app replay app-session --dir examples/app-session --out .ci-app-session/observed.jsonl --json
# 期望：exit 0；verdict=pass；cases=2；observed 行带 entry
moon run --target native cmd/moonbit-anything -- diff app-session --dir examples/app-session
# 期望：verdict=pass（会话证据可被既有 diff/gate 消费）
```

`observed.jsonl` 由 `app replay` 生成（不是手写）；`contract.json` 由 `contract --write` 签名（manifest + recording）。
