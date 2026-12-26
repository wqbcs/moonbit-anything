# js-semantics

JS 语义陷阱套件（CS-43 / IP-27；规格见 `docs/03-spec/js-semantics.md` JS-01…JS-12）：
以 Node 原程序 `original.js` 为 oracle，验证 MoonBit native 端口 `port/` 复现 JS 语义中最容易
产生跨语言分歧的行为（数值格式、JSON 键序、UTF-16 字符串、类型强制、`==` / `+`、字符串 API）。

- `original.js`：Node 原程序，`argv[1]` 选择用例，输出一行 `{"case":<name>,"result":<value>}`（合成数据）
- `port/`：MoonBit native 端口（`main.mbt` 实现；`port_wbtest.mbt` 8 则白盒测试）
- `port-wrong.js`：反例端口（4 个陷阱故意实现错），证明套件真的能抓住分歧
- `input-set.json`：10 个用例的 `input-set@1`（`record --inputs` 驱动原程序产出 recording）
- `recording.jsonl` / `observed.jsonl` / `manifest.json` / `contract.json`：录制与签名

```bash
# 1) 由输入集驱动 Node 原程序生成录制（oracle）
moon run --target native cmd/moonbit-anything -- record js-semantics --dir examples/js-semantics \
  --inputs examples/js-semantics/input-set.json \
  --entry examples/js-semantics/original.js \
  --observed examples/js-semantics/observed.jsonl \
  --target native --pin-clock 2026-01-01T00:00:00Z
# （record 生成的 manifest 不含 port 字段；样例已手工补上 "port":"examples/js-semantics/port"）

# 2) 构建 MoonBit 端口，把录制回放到端口上得到 observed，再比对
moon build --target native examples/js-semantics/port
PORT_BIN=_build/native/debug/build/examples/js-semantics/port/port.exe   # Linux/macOS 无 .exe
moon run --target native cmd/moonbit-anything -- replay examples/js-semantics/recording.jsonl \
  --entry "$PORT_BIN" --out examples/js-semantics/observed.jsonl
moon run --target native cmd/moonbit-anything -- diff js-semantics --dir examples/js-semantics
# 期望：verdict=pass cases=10 matched=10 diff=0

# 3) gate：manifest.port 已声明 → 真实执行 moon build/test（端口包 8 则白盒测试）
moon run --target native cmd/moonbit-anything -- gate js-semantics --dir examples/js-semantics \
  --replay "$PORT_BIN"
# 期望：verdict=pass，且 not_proven 无「端口构建/测试：未执行」

# 4) 反例：错误端口必须被抓住（4 个用例）
moon run --target native cmd/moonbit-anything -- diff js-semantics --dir examples/js-semantics \
  --replay examples/js-semantics/port-wrong.js
# 期望：exit 1、verdict=fail cases=10 matched=6 diff=4
#   c0003 json-key-order / c0004 array-sort / c0005 utf16-string / c0010 string-ops
```

## 用例（10 个）

| argv | 陷阱 |
| --- | --- |
| `float-format` | `Number::toString` 最短往返与指数阈值（`0.1+0.2`、`1e21`、`1e-7`、`-0`、`MAX_VALUE`、`5e-324`） |
| `json-numbers` | `JSON.stringify` 对 `NaN`/`±Infinity` → `null`、`-0` → `0` |
| `json-key-order` | 整数形索引键升序在前、其余保持插入序（`"01"` 不是索引键） |
| `array-sort` | 缺省 `sort` 按 UTF-16 码元字符串比较（`"A"<"B"<"a"<"b"<"z"<"😀"`），不是数值也不是 ShortLex |
| `utf16-string` | `.length` 计码元、`charCodeAt` 给代理对码元、`codePointAt` 还原码点、切片按码元 |
| `number-coercion` | `Number()`/`parseInt()` 的空白、十六进制、非法输入；`+`/`-` 隐式转换 |
| `math-round` | `Math.round` 向 +∞ 取半、`max()`/`min()` 无参、`floor`/`ceil` 的 `-0`、`%` 符号 |
| `js-coercion` | `ToPrimitive`/`ToString`（数组 join、`[object Object]`、`null`/`undefined` 元素） |
| `equality` | `==` 与 `===`、`null == undefined`、`NaN !== NaN`、`[] == ![]` |
| `string-ops` | 负索引 `slice`、全大写展开 `ß → SS`、`trim`、`split`、`padStart` |

## 诚实边界（未验证/未覆盖）

- `js_number` 复用 MoonBit native 的 `Double::to_string`：本套件实测值与 Node 一致（见
  `port_wbtest.mbt` 与 [S-50]），**不是对所有 double 的证明**。
- `js_to_upper` 只覆盖套件出现的全大写特殊映射（`ß→SS`、`ﬁ→FI`），完整 Unicode
  `SpecialCasing` 表未实现。
- 孤立代理项（lone surrogate）与 ES2019 之后 `JSON.stringify` 的 well-formed 转义未覆盖。
- `Date`、`Intl`、locale 相关排序（不确定/依赖环境）不在套件内；默认排序按 UTF-16 码元。
- Windows 下 MoonBit `println` 输出 CRLF；`diff` 按 VR-02 归一并在 `loosened` 报 `crlf`（不影响裁决）。CI 的 Linux 环境无此归一。
