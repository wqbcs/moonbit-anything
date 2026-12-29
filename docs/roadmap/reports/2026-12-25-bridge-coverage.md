# bridge --entry 覆盖验证报告 · 2026-12-25

> 状态：Approved · 2026-12-25

任务：CORE-008（验证 NORTH-STAR 假设 5）。结论：两个真实风格夹具合计参数槽 19 个，typed 14（73.7%）、Json 5（26.3%），高于 70% 门槛；但发现 1 处类型误判（union 类型被前缀当 string）和 1 处箭头参数名问题，已登记 CORE-010。

## 复现命令

夹具与输出都在临时目录 `scratch/w237/bridgecov/`（未提交仓库）：

```bash
moon run --target native cmd/moonbit-anything -- bridge cov-lib \
  --entry <tmp>/lib.ts --out <tmp>/lib-out --force --json
moon run --target native cmd/moonbit-anything -- bridge cov-counter \
  --entry <tmp>/counter.ts --out <tmp>/counter-out --force --json
```

## 夹具 A：ESM/TS 库（lib.ts）

源导出：`slugify(string)`、`clamp(number,number,number)`、`isEnabled(boolean)`、`splitLines(string)`、`parseArgs(string[])`、`const toUpper = (text:string)=>`、`const noop = ()=>`、`export default function main`、`export { slugify as slug }`。

- 生成 7 个桩，全部 7 个 named 可调用导出均生成；默认导出 `main` 与重导出别名 `slug` 被忽略（未在 UNTYPED.md 列出，属已记录限制）。
- 参数槽 8 个：typed 7（87.5%），Json 1（`toUpper` 的箭头参数）。
- `UNTYPED.md` 2 条：`cov-lib:toUpper` / `cov-lib:noop`，原因都是 `arrow-params-untyped`。
- 正常：`splitLines(string)`/`parseArgs(string[])` 均正确得到 `String`/`Array[Json]`（W235 的数组修复生效）。

## 夹具 B：class + 重载 + 动态类型（counter.ts）

源导出：`class Counter`（constructor(start:number)、inc(number)、reset()、label(string)）、`overloaded` 重载 3 条（string/number/any）、`fetchThing(url:string)`、`withDynamic(value)`、`unionArg(value: string | number)`、`undefArg(value: unknown)`。

- 生成 11 个桩：`overloaded`/`overloaded_2`/`overloaded_3` 拍平；`Counter` 构造与 3 个方法；其余 4 个函数。
- 参数槽 11 个：typed 7（63.6%），Json 4（36.4%）。
- `UNTYPED.md` 3 条：`overloaded/x`（type-unknown，any）、`withDynamic/value`、`undefArg/value`。
- **缺陷 1（已登记 CORE-010）**：`unionArg(value: string | number)` 被生成为 `value : String`（`ir_infer_type` 以 `has_prefix("string")` 命中 `string | number`），未落 Json、也未进 UNTYPED.md；违反 BG-12（未推断类型不得猜测）。
- **缺陷 2（并入 CORE-010）**：箭头函数 `toUpper = (text: string) => ...` 的参数名生成为 `text__string`（冒号未在 names-only 分支清洗），且类型恒为 Json。
- `fetchThing(url:string)` 生成 `url : String`（async 标记保留在 IR）；`reset()` 零参数方法生成正确。

## 结论与后续

| 夹具 | 桩数 | 参数槽 | typed | Json | typed 比例 | UNTYPED 条数 |
|---|---|---|---|---|---|---|
| lib | 7 | 8 | 7 | 1 | 87.5% | 2 |
| counter | 11 | 11 | 7 | 4 | 63.6% | 3 |
| 合计 | 18 | 19 | 14 | 5 | 73.7% | 5 |

- 按既定 70% 门槛：合计 73.7% 达标；但样本仅 2 个合成夹具，不能代表任意真实项目，NORTH-STAR 假设 5 仍保留 [U] 并附本次数据。
- 发现显式误判，按任务卡要求登记修复任务 **CORE-010**（P1/S）：union/交叉/泛型等无法安全映射的类型必须落 Json/untyped，并清洗箭头参数名，补回归测试。
- 默认导出与重导出被忽略且未进 UNTYPED.md：记为已知限制，待 CORE-010 评估是否需要一并显式披露。
