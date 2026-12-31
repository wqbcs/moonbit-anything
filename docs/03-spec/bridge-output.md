# 可执行规格：bridge 产物

> 状态：Approved · ID 前缀 `BG-` · 2026-12-22
> 范围：v0.1 的 `bridge` **只生成端口骨架**，不做 TS/JS 语义分析（ADR-0006 的宿主 IR 属于 M3 后续）。

## 1. 输入与输出

```bash
moonbit-anything bridge <unit> --dir <unit目录> --out <骨架目录>
```

| 规则 | 内容 |
| --- | --- |
| BG-01 | 输入只需 `recording.jsonl`（不需要 `observed.jsonl`）；unit 目录由 `--dir` 指定，缺省 `.mbt-anything/units/<unit>` |
| BG-02 | 输出目录缺省 `moonbit-anything/port`，**必须已存在**；`<out>/src` 由 bridge 自动创建（`recursive`，W236），因为它是产物固定结构而非用户选择；目标文件已存在时**拒绝**（除非 `--force`）；是逐文件判断，不是目录级判空 |
| BG-03 | 生成文件固定为五个：`moon.mod`、`src/moon.pkg`、`src/port.mbt`、`src/error.mbt`、`README.md`（W109 / CS-114 校正：包清单与 `src/port.mbt` 同在 `src/` 下；BG-19 新增 `src/error.mbt`） |
| BG-04 | 生成物不得包含录制里的任何字面量值（防 VR-19 的硬编码） |
| BG-18 | 录制模式（`generate_port`）仅支持 `call` 录制；录制含 `t=http` / `ctor` / `method` → `InvalidFormat`（退出码 4），不写任何骨架文件（HTTP/stateful 端口请按对应回放契约手写入口，或用 `--entry`/`--ir` 由源码生成）（CS-36） |

## 2. 文件内容

| 文件 | 要求 |
| --- | --- |
| `moon.mod` | 新格式；`name` 用 `<unit>_port`；`preferred_target` 缺省 `"js"`（`bridge --target <js\|native>` 可覆盖，BG-17）；`license = "Apache-2.0"` |
| `src/moon.pkg` | 不 import 任何包，只留一行提示注释（BG-20）：桩函数只用预置 `Json` 类型，声明 `import { "moonbitlang/core/json" }` 会触发 `unused_package` 警告；若工具链支持则声明 `pkgtype(kind: "foreign_library")`（S-30 当时不支持故默认不写；W235 复核 0.1.20261218 已支持 `foreign_library` + `#export_name` 导出 [S-62]，生成物仍默认不写，待后续切换） |
| `src/port.mbt` | 每个 action 一个桩函数 `pub fn <case_id>(input : Json) -> Json raise EngineError`，函数体 `raise error_io("TODO: 实现 <case_id>")` |
| `src/error.mbt` | 定义桩引用的错误类型与构造器（BG-19）：`pub suberror EngineError { Io(String) }` + `pub fn error_io(message : String) -> EngineError`；实现方可按需扩展分支 |
| `README.md` | 打印三步说明：填桩（`src/port.mbt`）、补可执行入口（如 `cmd/main.mbt`）、用内建 `replay` 产出 observed 后跑 `diff`（W122 / CS-127 校正过期 driver 指引） |

| 规则 | 内容 |
| --- | --- |
| BG-05 | 桩函数名直接使用 action 的 `id`（`c0001`），保证与录制一一对应 |
| BG-06 | 桩函数只接收 `input`（录制里的 input 对象），返回 `Json`（端口产出的 expect 结构） |
| BG-07 | 不得生成"看似实现"的默认返回值；必须 `raise`，让未实现的用例在 diff 中表现为 `error` |
| BG-19 | 桩函数引用的 `EngineError` 与 `error_io` **必须由生成物自身定义**（`src/error.mbt`），不得依赖宿主包或外部模块：端口骨架要在独立目录里 `moon check` 通过，否则 BG-16"生成物必须可编译"不成立 |
| BG-20 | 生成物必须在 `moon check --deny-warn` 下零警告：`src/moon.pkg` 不写无人使用的 `import`（桩函数只用预置 `Json`），需要 `@json` 时由实现方自行加 import 并在 README 说明 |

## 2.5 IR 模式（`--ir` / `--entry`）

```bash
# 方式 A：已有 bridge-ir.json（BI-01）
moonbit-anything bridge text --ir ir.json --out port
# 方式 B：由 MoonBit 内建文本提取器从 TS/JS 源码直接提取（ADR-0010 / IP-07）
moonbit-anything bridge text --entry src/text.ts --out port
```

| 规则 | 内容 |
| --- | --- |
| BG-10 | 提供 `--ir` 时**不需要录制**；函数名与参数来自 IR 的 `exports[]` |
| BG-11 | 类型映射：`string→String`、`number→Double`、`boolean→Bool`、`array→Array[Json]`、其余→`Json`（W235 / CS-221：`string[]`/`number[]`/`boolean[]` 归 `array`；CORE-010：标量仅精确匹配 `string`/`number`/`boolean`，union（`|`）/交叉（`&`）/泛型（`<...>`）/函数与对象类型一律 `unknown` 落 `Json`（BG-12），不再按前缀猜；箭头函数参数先取标识符名再清洗） |
| BG-12 | 函数名转 snake_case（MoonBit 命名要求）；`untyped[]` 中的项必须落 `Json` 而不是猜测 |

> 提取器已迁入 MoonBit（`core/model/ir_extract.mbt`，`bridge --entry`；文本级扫描，**不做类型推断**，复杂导出落 `untyped[]`，见 BI-06）；旧 `bridge/extract-ir.mjs` 已删除。
> `--entry` 与 `--ir` 共用同一套生成与 `UNTYPED.md` 规则（BG-10…BG-16）。
> **W93 / CS-98**：`--entry` 路径以 `.mbti` 结尾时改走 MoonBit 接口提取器（`extract_ir_from_mbti`，BI-20；`parser.name = moonbit-mbti-extractor`、`source.lang = mbti`），产物仍是同一套五个文件（含 BG-19 的 `src/error.mbt`）与 `UNTYPED.md` 规则。

| BG-13 | `--ir` 模式下，若 IR 的 `untyped[]` 非空，必须在输出目录写 `UNTYPED.md`（位置 + 原因），并在终端提示；没有项时不产生该文件 |
| BG-14 | `UNTYPED.md` 必须明写"兜底为 `Json`，请人工确认"，不得把未推断类型当作已确定 |
| BG-15 | IR 含 `classes[]` 时必须生成：`pub struct <Class>(Json)`（状态先由 `Json` 承载）、`<class>_new(...)` 构造桩、`<Class>::<method>(self, ...)` 方法桩；全部 `raise` |
| BG-17 | `--lang` 仅支持 `js`（v0.1，其它 → Usage 2）；`--target` 缺省 `js`，仅 `js`/`native`（wasm-gc/其它 → Usage 2），写入 `moon.mod` 的 `preferred_target`（CS-30） |
| BG-16 | 标识符必须清洗后才输出：只保留 `[A-Za-z0-9_]`、首字符不能是数字（数字开头加 `x`/`X` 前缀）、类型名首字母大写；函数/方法重名时追加 `_2`、`_3`；生成物必须可编译 |

## 3. 与驱动的衔接

| 规则 | 内容 |
| --- | --- |
| BG-08 | 端口包必须能被 js 后端构建（`moon build --target js`），产物由内建 `replay` 命令（或 `diff/gate --replay`）通过 `--entry` 指定 |
| BG-09 | `bridge` 不生成驱动脚本；驱动是 CLI 内建 `replay` 子命令（原 `driver/driver.mjs`，2026-12-25 已删，ADR-0010），由 `--entry` 指向端口入口 |

## 4. 对应测试

| 用例 ID | 测试点 |
| --- | --- |
| BG-T01 | 生成五个文件，`src/port.mbt` 含每个 case 的桩，`src/error.mbt` 含 `EngineError` / `error_io` 定义（BG-19） |
| BG-T02 | 桩函数体是 `raise`，不是默认返回 |
| BG-T03 | 生成物不含录制字面量 |
| BG-T04 | 目标目录非空时拒绝（`--force` 才覆盖） |
| BG-T05 | 录制模式拒绍非 call：http 动作与 stateful `ctor` → `InvalidFormat` 4（BG-18） | `bridge_test.mbt` 1 则；CI `CLI failure paths`（bridge http-crud → 4，不写骨架） |
| BG-T06 | `--entry <pkg.generated.mbti>` 走 `extract_ir_from_mbti`（BI-20）生成端口桩与 `UNTYPED.md` | `mbti_extract_test.mbt` 3 则；CLI 实测（scratch w93） |
