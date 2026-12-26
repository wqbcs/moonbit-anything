# 可执行规格：JS 语义陷阱套件

> 状态：Implemented · 用例 ID 前缀 `JS-`（IP-27）
> 目的：以 Node 原程序为 oracle，验证 **MoonBit native 端口**能复现 JS 语义中最容易产生跨语言分歧的行为。
> 样例：`examples/js-semantics/`（`original.js` / `port/` / `port-wrong.js` / `input-set.json` / `recording.jsonl` / `observed.jsonl`）。

## 1. 用例协议

| 规则 | 内容 |
| --- | --- |
| JS-01 | 原程序（`original.js`，Node）与端口（`port/`，MoonBit native）共用 argv 协议：`argv[1]` 为用例名；stdout 输出**一行** JSON `{"case":<name>,"result":<value>}`（无空格、LF 结尾）；未知/缺失用例名 → `{"case":<name>,"result":{"error":"unknown-case","case":<name>}}`；一律 `exit 0`；确定性（无时间/随机/网络/locale） |

## 2. 陷阱用例（10 个，录制的 `expect.stdout` 即下方 JSON）

| 规则 | 用例名 | 断言（`result` 的精确值） |
| --- | --- | --- |
| JS-02 | `float-format` | `["0.30000000000000004","0.3333333333333333","1e+21","100000000000000000000","1e-7","0.000001","0","2","123456789.12345679","1.7976931348623157e+308","5e-324"]`（ECMAScript `Number::toString`：最短往返表示；指数阈值 1e21 / 1e-7；`-0` → `"0"`；`2.0` → `"2"`） |
| JS-03 | `json-numbers` | `{"nan":null,"inf":null,"ninf":null,"negzero":0,"big":1e+21,"frac":0.30000000000000004}`（`JSON.stringify`：非有限数 → `null`，`-0` → `0`） |
| JS-04 | `json-key-order` | `{"direct":{"1":4,"2":2,"10":5,"b":1,"a":3,"01":6},"parsed":{"0":3,"1":1,"a":2}}`（数组索引键 `"0"`…`"4294967294"` 且无前导零，按数值升序排在前；其余键保持插入序；`"01"` 不是索引键） |
| JS-05 | `array-sort` | `{"def":[1,10,100,2,9],"strs":["A","B","a","b","z","😀"],"num":[1,2,9,10,100]}`（缺省 `sort` 按 UTF-16 码元字符串比较，不是数值比较也不是 ShortLex；比较器排序按数值） |
| JS-06 | `utf16-string` | `{"len":2,"cp":128512,"hi":55357,"lo":56832,"spread":1,"slice":"😀","idx":"😀"}`（`"😀".length` 计 UTF-16 码元；`charCodeAt` 给代理对码元；`codePointAt` 还原码点；展开按码点计数；`slice`/索引按码元） |
| JS-07 | `number-coercion` | `{"hex":16,"empty":0,"exp":1000,"junk":null,"ws":42,"p08":8,"phex":31,"pneg":-12,"unary":3.5,"nulladd":1,"booladd":2,"sub":3,"concat":"52"}`（`Number(" 0x10 ")=16`、`Number("")=0`、`Number("12abc")=NaN`→JSON `null`；`parseInt("08")=8`、`parseInt("0x1f")=31`、`parseInt("  -12px")=-12`；`null+1=1`、`true+true=2`、`"5"-2=3`、`"5"+2="52"`） |
| JS-08 | `math-round` | `{"neg":0,"half":1,"twohalf":3,"negtwohalf":-2,"onehalf":2,"max":null,"min":null,"floor":-1,"ceil":0,"modneg":-1,"modneg2":1}`（`Math.round` 向 +∞ 取半：`-0.5→-0`、`2.5→3`、`-2.5→-2`；`Math.max()`=`-Infinity`→`null`、`Math.min()`=`Infinity`→`null`；`ceil(-0.5)=-0`；`-7%3=-1`、`7%-3=1`） |
| JS-09 | `js-coercion` | `{"arr":"1,23,4","obj":"[object Object]","empty":"[object Object]","both":"","nullArr":"","undefArr":"","sNull":"null","sNegZero":"0","sArr":"","sObj":"[object Object]"}`（`[1,2]+[3,4]="1,23,4"`；`{} + ""`/`[]+{}`/`String({})` 都是 `[object Object]`；`[]+[]=""`；数组的 `null`/`undefined` 元素 join 为空串） |
| JS-10 | `equality` | `{"looseStr":true,"strictStr":false,"nullUndef":true,"nullUndefStrict":false,"nan":false,"arrNum":true,"emptyZero":true,"arrNotArr":true}`（`0=="0"`、`0==="0"` 为假；`null==undefined`、`null===undefined` 为假；`NaN===NaN` 为假；`[1]==1`；`""==0`；`[]==![]` 为真） |
| JS-11 | `string-ops` | `{"sliceNeg":"bcde","upper":"SS","trim":"x","split":["a","","b"],"pad":"007"}`（负索引 `slice` 按 UTF-16 码元；`"ß".toUpperCase()="SS"`；`trim`；`split` 保留空段；`padStart`） |

## 3. 端口、反例与证据链

| 规则 | 内容 |
| --- | --- |
| JS-12 | 端口必须**用 MoonBit native 计算**上述语义（不得读取录制回放/硬编码字符串）：`examples/js-semantics/port/`（白盒测试 `port_wbtest.mbt` 直接断言 `js_number`/`js_object`/`compare_code_units`/`js_string_to_number`/`js_parse_int`/`js_plus`/`js_loose_eq`/`js_to_upper`/`js_slice_units`/`js_math_round` 等助手，[S-50]）。验收：`diff js-semantics --dir examples/js-semantics --replay <port>` → `verdict=pass cases=10 matched=10`；`gate --replay <port>` → `verdict=pass` 且无「端口构建/测试：未执行」；反例 `port-wrong.js`（键序/默认排序/UTF-16/ß 四处实现错）→ `diff --replay` exit 1、`cases=10 matched=6 diff=4`（`c0003`/`c0004`/`c0005`/`c0010`） |

## 4. 对应测试

| 用例 ID | 测试点 |
| --- | --- |
| JS-T01 | `examples/js-semantics/port/port_wbtest.mbt` 8 则（主包只能白盒测试：`_wbtest.mbt`）：数值格式、JSON 键序、UTF-16 码元字典序、UTF-16 字符串、`Number`/`parseInt`、JS 值模型（`+`/`==`/`===`/真值）、`ß→SS`、`slice`/`Math.round`/`json_quote` |
| JS-T02 | CI `js-semantics example` 步骤：构建端口 → `diff --replay`（pass、cases=10）→ `gate --replay`（pass、无构建缺口行）→ `fuzz` 原程序 vs 端口（passed、cases=10）→ 反例 `port-wrong.js`（exit 1、`verdict=fail`、4 个 case_id） |

## 5. 诚实边界（未验证/未覆盖）

- `js_number` 复用 MoonBit native 的 `Double::to_string`：套件值与 Node 一致（[S-50]），**不是对所有 double 的证明**。
- `js_to_upper` 只覆盖套件出现的全大写特殊映射（`ß→SS`、`ﬁ→FI`），完整 Unicode `SpecialCasing` 表未实现（未验证）。
- 孤立代理项（lone surrogate）与 ES2019 `JSON.stringify` 的 well-formed 转义未覆盖。
- `Date`、`Intl`、locale 相关排序（不确定/依赖环境）不在套件内。
- `original.js` 以 Node 为 oracle；Node 版本差异不在此规格承诺范围内（录制由 CI 钉住的工具链生成/验证）。
- Windows 下 MoonBit `println` 输出 CRLF；`diff` 按 VR-02 归一（`loosened` 含 `crlf`，不影响裁决）；CI 的 Linux 运行无此归一。
