# fuzz

验证"变异输入 → 两侧运行 → diff 发现不一致"的完整链路。

- `original.js`：忽略输入，总是输出 `ok`
- `port.js`：回显 stdin，行为与原程序不一致
- `recording.jsonl`：一条带 `argv`/`stdin` 的 action

```bash
moon run --target native cmd/moonbit-anything -- fuzz fuzz --dir examples/fuzz --per-input 2 --plan plan.json
node driver/driver.mjs --plan plan.json --recording examples/fuzz/recording.jsonl --entry examples/fuzz/original.js --out a.jsonl
node driver/driver.mjs --plan plan.json --recording examples/fuzz/recording.jsonl --entry examples/fuzz/port.js --out b.jsonl
cp examples/fuzz/manifest.json .
cp a.jsonl recording.jsonl && cp b.jsonl observed.jsonl
moon run --target native cmd/moonbit-anything -- diff fuzz --dir .
# 期望：verdict=fail（至少一条变异输入上行为不一致）
```

覆盖：RF-32（input-set）、DR-16（driver `--plan`）、VR-26 ④（新输入探测的执行前置）。
