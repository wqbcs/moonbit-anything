# fuzz

验证"变异输入 → 两侧运行 → diff 发现不一致 → 归约到最小输入"的完整链路。

- `original.js`：忽略输入，总是输出 `ok`
- `port.js`：回显 stdin，行为与原程序不一致
- `recording.jsonl`：一条带 `argv`/`stdin` 的 action

```bash
# 1) 生成变异计划
moon run --target native cmd/moonbit-anything -- fuzz fuzz --dir examples/fuzz --per-input 2 --plan .ci-fuzz/plan.json
# 2) 两侧各跑一次（内建回放器，取代旧 driver.mjs --plan）
moon run --target native cmd/moonbit-anything -- replay examples/fuzz/recording.jsonl --plan .ci-fuzz/plan.json --entry examples/fuzz/original.js --out .ci-fuzz/recording.jsonl
moon run --target native cmd/moonbit-anything -- replay examples/fuzz/recording.jsonl --plan .ci-fuzz/plan.json --entry examples/fuzz/port.js --out .ci-fuzz/observed.jsonl
cp examples/fuzz/manifest.json .ci-fuzz/
moon run --target native cmd/moonbit-anything -- diff fuzz --dir .ci-fuzz
# 期望：verdict=fail（至少一条变异输入上行为不一致）

# 3) 归约（IP-12）：把首个分歧输入缩到最小，输出 reduction.json（候选/确认/预算/步骤）
moon run --target native cmd/moonbit-anything -- reduce fuzz --dir examples/fuzz \
  --original examples/fuzz/original.js --port examples/fuzz/port.js \
  --per-input 1 --budget 40 --out .ci-fuzz/reduction.json
# 期望：exit 0；reduced argv=[]、stdin="x"、confirmed=true
```

覆盖：RF-32（input-set）、DR-16（plan 执行）、VR-26 ④（新输入探测的执行前置）、RD-01…RD-07（归约）。
