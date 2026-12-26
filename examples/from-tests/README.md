# from-tests

外部测试 → `input-set@1` → `record --inputs` 的互操作示例（IP-28 / IX-01…IX-07 / CS-43）。
工具不解析语言内测试源码（ADR-0014 / CS-34 不变）：现有测试只需把「用过的输入」写成种子行
（seed JSONL），`inputs` 子命令转成标准输入集，再交给 `record --inputs`。

- `original.js`：被测原程序（Node，合成数据；读 argv/stdin，输出一行 JSON，`--help` 打印 usage）
- `port/`：MoonBit native 端口（`main.mbt` + `port_wbtest.mbt`）
- `node/external.test.mjs`：**外部测试**示例（Node 内置 `node:test`，零依赖）：每个用例调用原程序，
  并顺手 `recordCase(input)` 追加一行种子
- `seed/tests.jsonl`：运行外部测试得到的种子（5 行：argv 对象/数组两种形状、stdin-only、空输入）
- `input-set.json`：`inputs` 子命令的输出（`input-set@1`，`i0001…i0005`）
- `recording.jsonl` / `observed.jsonl` / `manifest.json`（含 `port`）/ `contract.json`

```bash
# 1) 运行外部测试，生成种子（每次重写，内容确定）
node --test examples/from-tests/node/external.test.mjs
# 也可用环境变量改写输出路径（不覆盖受版本控制的 fixture；CI 即用此法）：
# MBT_FROM_TESTS_SEED=/tmp/seed.jsonl node --test examples/from-tests/node/external.test.mjs

# 2) 种子 → input-set@1（工具侧唯一入口；不解析测试源码）
moon run --target native cmd/moonbit-anything -- inputs \
  --seed examples/from-tests/seed/tests.jsonl --unit from-tests \
  --out examples/from-tests/input-set.json --json
# 期望：inputs@1 {unit: from-tests, items: 5}；输出与仓库内 input-set.json 逐字节一致

# 3) 输入集驱动录制（调用 Node 原程序产出 observed → recording/manifest/contract）
moon run --target native cmd/moonbit-anything -- record from-tests --dir examples/from-tests \
  --inputs examples/from-tests/input-set.json \
  --entry examples/from-tests/original.js \
  --observed examples/from-tests/observed.jsonl \
  --target native --pin-clock 2026-01-01T00:00:00Z
# （record 生成的 manifest 不含 port 字段；样例已手工补上 "port":"examples/from-tests/port"）

# 4) 构建端口 → 回放录制 → 比对 / gate
moon build --target native examples/from-tests/port
PORT_BIN=_build/native/debug/build/examples/from-tests/port/port.exe   # Linux/macOS 无 .exe
moon run --target native cmd/moonbit-anything -- replay examples/from-tests/recording.jsonl \
  --entry "$PORT_BIN" --out examples/from-tests/observed.jsonl
moon run --target native cmd/moonbit-anything -- diff from-tests --dir examples/from-tests
# 期望：verdict=pass cases=5 matched=5 diff=0
moon run --target native cmd/moonbit-anything -- gate from-tests --dir examples/from-tests \
  --replay "$PORT_BIN"
# 期望：verdict=pass，not_proven 无「端口构建/测试：未执行」
```

## 种子格式（`seed JSONL`，规格见 `docs/03-spec/input-interop.md`）

每行是一个 JSON 值，两种形状：

```json
["--help", "--verbose"]
{"argv":["greet","world"],"stdin":"hello\n","cwd":"sub","env":{"TZ":"UTC"}}
```

- 对象行只允许 `argv`/`stdin`/`cwd`/`env`（含 `expect`/`stdout` 等观测字段 → `InvalidFormat` 4）；
- 未知字段、类型错误、中间空行、全空种子 → `InvalidFormat` 4（带行号），且不写出输出文件；
- 转成 `input-set@1` 后按行序得到 `i0001…`，`kind=argv`，可直接 `record --inputs`。

## 适配到其它测试运行器

Jest / Vitest / MoonBit 测试只需一个等价于 `recordCase(input)` 的助手：在用例执行处把输入对象
（或纯 argv 数组）`JSON.stringify` 后追加一行到种子文件（见 `node/external.test.mjs`）。
工具本身不解析测试源码、不依赖任何测试框架；`inputs` 只消费种子/输出标准 `input-set@1`。
