# 可执行规格：外部输入集互操作（input-seed → input-set@1）

> 状态：Implemented · 用例 ID 前缀 `IX-`（IP-28 / CS-43）
> 背景：ADR-0014 撤回了 `record --from-tests`（工具不解析语言内测试源码）。外部测试套件
> （Jest/Vitest/node:test/MoonBit 测试/fuzzer/语料库）只需把「用到的输入」写成种子行（seed JSONL），
> 用 `inputs` 子命令转成标准 `input-set@1`，再交给 `record --inputs`（CS-32）完成录制。
> 样例：`examples/from-tests/`。

## 1. 种子格式（seed JSONL）

| 规则 | 内容 |
| --- | --- |
| IX-01 | 种子文件为 JSONL（UTF-8，LF；读取容忍 CRLF 与 BOM）：每行一个 JSON 值，四种形状：① 字符串数组 `["arg1","arg2"]` → `argv=[...]`、`stdin=""`；② argv 对象 `{"argv":[...],"stdin":"...","cwd":"...","env":{...}}`（字段均可选；`argv` 缺省 `[]`、`stdin` 缺省 `""`、空 `cwd`/空 `env` 省略不输出）；③ stateful 对象 `{"op":"ctor","class":"...","args":[...]}` 或 `{"op":"method","handle":"...","method":"...","args":[...]}`（W102 / CS-107：`args` 缺省 `[]`；与 `record --inputs` 的全 stateful 输入集 RF-51 衔接）；④ HTTP 对象 `{"kind":"http","method":"GET","url":"...","headers":{...},"body":...}`（W118 / CS-123：`method`/`url` 非空；可选 `headers` 字符串值对象与 `body` 字符串或 `{"b64"}`；与 `record --inputs` 的 HTTP 输入集 RF-46 / CS-122 衔接）。同一份种子内不得混用任意两种形状（argv/stateful/http）（→ `InvalidFormat` 4，带行号）。末尾空行忽略；中间空行非法。 |
| IX-02 | 种子只含输入：argv 对象行只允许 `argv`/`stdin`/`cwd`/`env` 四个键；stateful 行（含 `op` 键）按 op 限定：`ctor` 只允许 `op`/`class`/`args`，`method` 只允许 `op`/`handle`/`method`/`args`；HTTP 行（`kind:"http"`）只允许 `kind`/`method`/`url`/`headers`/`body`；出现任何其它键（含 `expect`/`stdout`/`stderr`/`exit` 等观测字段）→ `InvalidFormat`（4）。类型错误（`argv` 非字符串数组、`stdin`/`cwd` 非字符串、`env` 非对象或值非字符串、stateful `op` 非 ctor/method、ctor 缺非空 `class`、method 缺非空 `handle`/`method`、`args` 非数组、HTTP `method`/`url` 非字符串或空白、`headers` 非对象或值非字符串、`body` 非字符串或 `{"b64"}`）、任意两种形状混用、非 JSON 行、中间空行、空种子（0 条）同样 `InvalidFormat`（4）；错误消息必须带行号（空种子除外）。空 `--unit` / 空白 `--unit` → `Usage`（2）。 |
| IX-03 | 转换：按行序生成 `input-set@1` 条目，`id` 依次为 `i0001`、`i0002`…（RF-10 形态）；argv 形状 `kind="argv"`（`argv`/`stdin` 始终输出，`cwd`/`env` 仅在非空时输出）；stateful 形状 `kind="stateful"`（`op` 必出，ctor 带 `class`、method 带 `handle`/`method`，`args` 始终输出数组缺省 `[]`）；HTTP 形状 `kind="http"`（`method`/`url` 必出，`headers`/`body` 仅在非空/存在时输出）；`unit` 取命令参数并原样写入（不校验是否与任何 manifest 一致）。输出为单行 JSON + LF（确定性、无时间/随机）。 |

## 2. `inputs` 子命令（CS-43）

| 规则 | 内容 |
| --- | --- |
| IX-04 | `moonbit-anything inputs --seed <seed.jsonl> --unit <unit> --out <input-set.json> [--json]`：缺 `--seed`/`--unit`/`--out` 或值为空串 → `Usage`（2）；种子/输出读写失败 → Io（3）；种子格式错误 → `InvalidFormat`（4），且**失败时不得写出输出文件**；成功写出 `input-set@1`（LF 结尾）并打印 `inputs: wrote N item(s) -> <out>`，退出 0；`--json` 输出 `inputs@1`：`{schema:"moonbit-anything/inputs@1", unit, items, out}`。选项白名单：`seed`/`unit`/`out`/`json`（其它按 CS-17 报 `Usage` 2）。js/native 双后端可用（纯函数 + 文件 IO，无进程/网络）。 |
| IX-05 | 导出适配：工具不解析任何语言内测试源码（ADR-0014 / CS-34 不变）；外部运行器只需在每个用例执行处把输入写成一行种子（参考实现 `examples/from-tests/node/external.test.mjs`，Node 内置 `node:test`，零依赖 [S-51]）。Jest/Vitest/MoonBit 测试同理：在用例/夹具处向种子文件追加一行 JSON。种子内容确定性由调用方保证。参考脚本支持环境变量 `MBT_FROM_TESTS_SEED=<path>` 改写种子输出路径（仅示例脚本行为，非工具契约；缺省仍写 `seed/tests.jsonl`；W47 / CS-59）。 |
| IX-06 | 与 `record --inputs` 的衔接：`inputs` 输出的 `input-set@1` 必须能直接交给 `record --inputs`（CS-32 / RF-32）：id 按序重编号为 `c0001…`，`argv`/`stdin`/`cwd`/`env` 透传；W102 / CS-107：全 stateful 种子输出的 `kind=stateful` 输入集亦直接交 `record --inputs`（RF-51 / W37 单端口回放捕获状态 observed）；W118 / CS-123：全 HTTP 种子输出的 `kind=http` 输入集直接交 `record --inputs`（RF-46 / CS-122：HTTP 计划回放 + 补齐 input → `t=http` 录制）；`unit` 与 `record <unit>` 不一致时按 RF-32 报 `InvalidFormat`（4）。录制/回放/裁决仍走 `record` → `replay` → `diff`/`gate`；本子命令不执行被测程序、不含观测。 |
| IX-07 | 往返稳定：同一份种子两次转换输出逐字节相同；`inputs --out` 的结果可直接作为 `replay --plan` 的输入集（W119 / CS-124：`replay` 检测 `input-set@1` 并自动走 `input_set_to_plan_text` 重编号 `c0001…`；items 全为 `kind=argv`、全为 `kind=stateful` 或全为 `kind=http` 均可）或交 `record --inputs`（CS-32 / RF-32） |

## 3. 对应测试

| 用例 ID | 测试点 |
| --- | --- |
| IX-T01 | `src/core/model/input_seed_test.mbt` 5 则：数组+对象形状转换与字段透传、往返 `input_set_to_plan_text`；13 类非法种子 → `InvalidFormat` 4（含行号）与空白 unit → `Usage` 2；`inputs@1` 摘要；W102 / CS-107：stateful 种子（ctor/method/args 缺省）→ `kind=stateful` 输入集并往返 `input_set_to_plan_text`，7 类状态/混用非法 → 4；W118 / CS-123：HTTP 种子（`kind:"http"`）→ `kind=http` 输入集并往返 `input_set_to_plan_text`/`parse_http_plan_actions`，8 类混用/字段非法 → 4 |
| IX-T02 | `src/core/model/cli_args_test.mbt`（CS-43 白名单/help）；CI `from-tests example` 步骤：`node --test` 生成种子 → `inputs --json` → 与仓库内 `input-set.json` 逐字节一致 → `record --inputs` → 端口回放 `diff`/`gate` pass；`CLI failure paths`：坏种子（含 `expect` 字段）→ 4 且不写输出文件、缺必填参数 → 2；**W47 / CS-59**：CI 用 `MBT_FROM_TESTS_SEED` 指向临时种子并断言仓库内 `seed/tests.jsonl` 未被改写；W118 / W120：CI `record --inputs drives entry from an input-set` 增 `inputs --seed`（HTTP 种子）→ `from-seed.json`、`replay --plan from-seed.json` 与 HTTP 种子 → `inputs` → `record --inputs` 生成 `t=http` 录制断言 |
