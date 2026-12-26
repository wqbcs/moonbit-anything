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

## 输入变异（fuzz，IP-29 / CS-44）

`fuzz` 支持 stateful 录制：生成 `kind=stateful` 计划项（`ctor`/`method` 按 RF-49 配方变异），
`replay --plan` / `fuzz --original/--port` 用单端口 JSON 行协议逐项执行（DR-32）。

```bash
# 生成计划（3 个动作 × per-input 2 = 6 项）
moon run --target native cmd/moonbit-anything -- fuzz stateful --dir examples/stateful \
  --plan .ci-stateful-plan.json --per-input 2
# 正例：同一端口两侧一致 → passed
moon run --target native cmd/moonbit-anything -- fuzz stateful --dir examples/stateful \
  --plan .ci-stateful-plan.json --original examples/stateful/port.js \
  --port examples/stateful/port.js --per-input 2
# 期望：fuzz: cases=6 mismatches=0 status=passed
# 反例：port-wrong.js 的 stats() 返回 lines+1 → mismatches
moon run --target native cmd/moonbit-anything -- fuzz stateful --dir examples/stateful \
  --plan .ci-stateful-plan.json --original examples/stateful/port.js \
  --port examples/stateful/port-wrong.js --per-input 2
# 期望：fuzz: cases=6 mismatches=1 status=mismatches
```

配方（`variant % 4`）：0 `class`/`method` 加 `__fuzz__`（未知类/方法）、1 最后参数加 `x`、
2 删最后参数、3 method 换未知 handle / ctor 追加空参数。
注意：运行 fuzz 会在 unit 目录写 `fuzz.json`（CI 用临时目录）；样例目录不提交该文件。

## 归约（reduce，IP-30 / RD-12…RD-15 / CS-45）

```bash
moon run --target native cmd/moonbit-anything -- reduce stateful --dir examples/stateful \
  --original examples/stateful/port.js --port examples/stateful/port-wrong.js \
  --out .ci-stateful/reduction.json --per-input 2 --budget 40
# 期望：exit 0；reduction@1 kind="stateful"；reduced = ctor TextStats args=[] + method stats args=[]；
#       diverges=true confirmed=true evaluations=11/40
```

归约算法：贪心删除状态项（保留仍分歧的最小子集）→ 逐项缩 `args`（末尾删除、字符串置空）→ 独立确认；
无分歧时输出 `diverges=false`；`--budget 1` → `budget_exhausted=true`、`confirmed=false`。

## 闭环证据（gate / next / drift / mutate；IP-31）

在含 `fuzz.json` 的副本目录（CI 的 `.ci-stateful/`）上：

```bash
# gate 消费 fuzz.json：passed → pass 且 not_proven 写实况；mismatches → fail（exit 1）
moon run --target native cmd/moonbit-anything -- gate stateful --dir .ci-stateful \
  --replay examples/stateful/port.js --json
# next：stateful 的补录建议用 --observed 而不是 --inputs（IP-31）
moon run --target native cmd/moonbit-anything -- next stateful --dir .ci-stateful --json
# drift：录制仍描述原程序（port.js → drifted=0；port-wrong.js → exit 1、drifted=1）
moon run --target native cmd/moonbit-anything -- drift stateful --dir .ci-stateful \
  --original examples/stateful/port.js --json
# mutate：基线一致，observed 变异 5/5 全部被录制集拒（survived=0）
moon run --target native cmd/moonbit-anything -- mutate stateful --dir .ci-stateful --json
```

## MoonBit native 状态端口（IP-32 / DR-25 原生入口）

`port-moonbit/` 是与 `port.js` 行为对齐的 MoonBit native 端口（同一 JSON 行协议 DR-20…DR-24；
`moonbit.pkg` `supported_targets="+native"`；`port_wbtest.mbt` 2 则白盒测试）。原生可执行文件可直接作为
`--entry`（DR-25），不需要 JS 包装：

```bash
moon build --target native examples/stateful/port-moonbit
MB_PORT_BIN=_build/native/debug/build/examples/stateful/port-moonbit/port-moonbit.exe   # Linux/macOS 无 .exe
moon run --target native cmd/moonbit-anything -- replay examples/stateful/recording.jsonl \
  --entry "$MB_PORT_BIN" --out .ci-stateful-mb/observed.jsonl
moon run --target native cmd/moonbit-anything -- diff stateful --dir .ci-stateful-mb --json
# 期望：verdict=pass cases=3 matched=3
moon run --target native cmd/moonbit-anything -- fuzz stateful --dir .ci-stateful-mb \
  --plan .ci-stateful-mb/plan.json \
  --original examples/stateful/port.js --port "$MB_PORT_BIN" --per-input 2
# 期望：cases=6 mismatches=0 status=passed（Node 原程序 vs MoonBit 端口，真跨语言 stateful fuzz）
moon run --target native cmd/moonbit-anything -- gate stateful --dir .ci-stateful-mb \
  --replay "$MB_PORT_BIN" --json
# 期望：verdict=pass（fuzz.json passed 参与 not_proven 第四维）
```

```bash
# W38 / CS-49：manifest.port + port_target 声明端口包（native）后，gate 自动 moon build/test
moon run --target native cmd/moonbit-anything -- gate stateful --dir examples/stateful --json
# 期望：verdict=pass；not_proven 含「端口构建/测试：在 target=native 上执行（manifest.port_target）」且不含「未执行」
```

> 说明（W38 / MF-18 / CS-49）：`manifest.json` 的录制 target 仍是 `js`（录制来自 JS 端口与 `port.js`），
> 但声明了 `port: "examples/stateful/port-moonbit"` 与 `port_target: "native"`：`gate` 会按 native 实际执行
> `moon build --release` / `moon test`，并在 `not_proven` 写明「端口构建/测试：在 target=native 上执行
> （manifest.port_target）；未在裁决 target=js 上构建/测试端口包」；`--replay` / `fuzz --port` 仍用于指定端口入口。
