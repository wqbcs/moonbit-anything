# 可执行规格：bridge IR

> 状态：Approved · ID 前缀 `BI-` · 关联 ADR-0006（宿主侧 IR 为主）
> 为什么需要独立规格：`bridge` 的输入不是源码，而是"从源码解析出来的一份 IR"。IR 一旦漂移，
> 生成的端口骨架与实际调用面就会不一致，且这种不一致在 `diff` 阶段才会暴露，代价很高。

## 1. 文件与位置

| 规则 | 内容 |
| --- | --- |
| BI-01 | IR 文件名固定为 `bridge-ir.json`，写在 `.mbt-anything/units/<unit>/` 下 |
| BI-02 | IR **与录制分开存储**：录制描述"调用时发生了什么"，IR 描述"接口长什么样" |
| BI-03 | IR 必须可离线复用：存在时 `bridge` 不得重新解析源码（除非 `--refresh-ir`） |
| BI-04 | IR 顶部必须带 `parser` 字段（解析器名 + 版本）与 `toolchain` 字段（moon 版本） |

## 2. 顶层结构

```json
{
  "schema": "moonbit-anything/bridge-ir@1",
  "unit": "my-cli",
  "source": { "lang": "ts", "entry": "src/index.ts", "files": ["src/index.ts", "src/stats.ts"] },
  "parser": { "name": "typescript", "version": "5.x" },
  "toolchain": { "moon": "0.1.20260703" },
  "exports": [ ... ],
  "classes": [ ... ],
  "errors": [ ... ],
  "untyped": [ ... ]
}
```

| 规则 | 内容 |
| --- | --- |
| BI-05 | `schema` 主版本变更即不兼容；读取方遇未知主版本必须拒绝 |
| BI-06 | `untyped` 是数组，元素为 `{ "where": "<path>", "reason": "<why>" }`；凡是从样本推断不出类型的项都必须登记，**不得静默落成 `Json`** |

## 3. `exports`（函数/命令入口）

```json
{
  "name": "slugify",
  "kind": "function",
  "file": "src/text.ts",
  "line": 12,
  "params": [ { "name": "input", "ts_type": "string", "optional": false, "rest": false } ],
  "returns": "string",
  "is_async": false,
  "is_generator": false,
  "type_params": [],
  "raises": ["TypeError"]
}
```

| 规则 | 内容 |
| --- | --- |
| BI-07 | `name` 在 `exports` 内唯一；重载必须拍平（按录制中观测到的参数形态各生成一条，`name` 加后缀 `__1`、`__2`） |
| BI-08 | `type_params` 非空 → 必须走拍平流程（`#export_name` 不支持泛型，[S-05]） |
| BI-09 | `optional: true` 或 `rest: true` → 必须拍平为多条目或 `Array` 参数（同 BI-08 依据） |
| BI-10 | `is_generator: true` → 生成 `Array` 返回并登记 `untyped`（原因 `generator-materialized`） |
| BI-11 | `raises` 非空 → 生成的 MoonBit 签名必须 `raise`，错误类型按 `verdict-rules.md` VR-07 映射 |

## 4. `classes`（有状态对象）

```json
{
  "name": "TextStats",
  "file": "src/stats.ts",
  "line": 7,
  "constructor": [ { "name": "separator", "ts_type": "string", "optional": true, "rest": false } ],
  "methods": [
    { "name": "add", "params": [ ... ], "returns": "number", "is_async": false },
    { "name": "stats", "params": [], "returns": "Stats", "is_async": false }
  ]
}
```

| 规则 | 内容 |
| --- | --- |
| BI-12 | `classes` 只收录**录制中出现过**的类；未出现的类不进 IR（避免生成死代码） |
| BI-13 | 生成的 MoonBit 侧为 `struct` + 方法；构造器参数做不可变字段，方法可改字段时必须显式声明可变性 |
| BI-14 | `uses_instanceof` 一类"原型/继承"依赖必须在 IR 中标注；生成时降级为 `trait` 或标记 `untyped` |

## 5. `errors`

```json
[ { "js": "TypeError", "mbt": "InvalidArgument", "evidence": ["c0007"] } ]
```

| 规则 | 内容 |
| --- | --- |
| BI-15 | 每个映射必须带 `evidence`（录制中的 case_id）；无证据的映射只能是 VR-07 的默认表 |
| BI-16 | 未在 VR-07 表中且无证据的错误类型 → 落为 `External` 并在 `untyped` 登记 |

## 6. 类型映射表（IR → MoonBit）

| IR `ts_type` | MoonBit 类型 | 备注 |
| --- | --- | --- |
| `string` | `String` | |
| `number` | `Double` | 整型语义需在端口内自行约束（VR-23） |
| `boolean` | `Bool` | |
| `T[]` / `Array<T>` | `Array[T]` | |
| `{...}` 对象字面量 | `Json` | 必须登记到 `untyped` |
| `Promise<T>` | `async` + `T` | |
| `null` / `undefined` 联合 | `T?` + 哨兵区分（RF-30） | `undefined` 与 `null` 不可合并 |
| 其余 | `Json` + `untyped` 登记 | |

## 7. 时效性与失效

| 规则 | 内容 |
| --- | --- |
| BI-17 | IR 内 `toolchain.moon` 与当前工具链不一致时，`bridge` 必须警告并建议重新生成（R-02） |
| BI-18 | 源码文件的 `mtime`/`sha256` 与 IR 记录不一致时，`diff` 必须提示"IR 可能过期"，但不阻断 |
| BI-19 | IR 不得包含源码正文（只含路径、行号、签名），避免把用户代码写进产物 |

## 7.5 `.mbti` 接口入口（W93 / CS-98）

| 规则 | 内容 |
| --- | --- |
| BI-20 | `bridge --entry <file.mbti>` 以 `moon info` 产出的 MoonBit 包接口（`.mbti`）为签名来源（`extract_ir_from_mbti`，`is_mbti_path` 按 `.mbti` 后缀分流）：只收录顶层 `pub fn`（`exports[]`）与同文件声明的 `pub struct`/`pub(all) struct`/`pub enum`/`pub(all) enum` 类型的 `Type::method`（`classes[]`）；`Type::new(...) -> Self` 归该类的 `constructor` 而不进 `methods`；接收者参数（首参为 `Self`/类型名本身/`self : …`）不进 `params`；无参数名的位置参数命名 `arg1`、`arg2`…；类型映射 `String`→`string`、`Int`/`Int32`/`Int64`/`Double`/`Float`/`Byte`/`UInt`/`UInt32`/`UInt64`→`number`、`Bool`→`boolean`、`Array[…]`→`array`，其余（`Map`/`@json.Json`/函数类型/`T?`/`Self` 等）→`unknown` 并把参数登记 `untyped`（reason `type-unknown`）、未知返回登记 `untyped`（`<unit>:<fn>/return`，reason `return-type-unknown`）；带类型参数 `[T]` 仍生成但登记 `untyped`（`type-params-unflattened`）；非声明类型的方法不进 IR 并登记 `method-owner-unknown`；签名含 `raise` 时 `raises=["Error"]`；`parser.name="moonbit-mbti-extractor"`、`source.lang="mbti"`；无 `pub` 的私有项不进 IR；W108 / CS-113：`--ir <file.mbti>` 同样走本提取器（与 `--entry <file.mbti>` 一致），且写 manifest 时 `bridge.lang="mbti"` |

## 8. 对应测试（M3 交付，组件 C3）

| 用例 ID | 测试点 |
| --- | --- |
| BI-T01 | 未知主版本被拒；未知字段被忽略 |
| BI-T02 | 泛型/可选/rest 参数被正确拍平 |
| BI-T03 | `generator` 登记 `untyped` |
| BI-T04 | 未观测到的类不进 IR |
| BI-T05 | 无证据的错误映射落 `External` |
| BI-T06 | 源码变更触发"IR 过期"提示 |
| BI-T07 | `.mbti` 入口：顶层 `pub fn` 提取与类型映射、声明类型的构造器/方法、接收者跳过、未映射类型登记 `untyped`、IR 可直接生成桩 | `mbti_extract_test.mbt` 3 则；CLI 实测（scratch w93） |
