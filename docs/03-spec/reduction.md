# 可执行规格：fuzz 归约（reduction）

> 状态：Approved · ID 前缀 `RD-` · 2026-12-25 · IP-12
> 为什么需要：大录制/fuzz 会产生大量变异输入，人工从里面找出"到底是哪一小段输入让两侧行为不同"成本很高。
> 借鉴 moonsmith 的"候选 → 独立确认 → 保留证据"流程 [S-43]：把分歧输入缩到最小可复现输入，并把每一步做成可复核证据。

## 1. 命令与流程

```bash
moonbit-anything reduce <unit> --dir <unit-dir> --original <entry> --port <entry> --out <reduction.json> [--per-input N] [--budget N]
```

| 规则 | 内容 |
| --- | --- |
| RD-01 | 输入来源：用 `build_fuzz_plan` 从 unit 的 `recording.jsonl` 生成计划（`--per-input` 同 fuzz，默认 3）；用内建回放器把同一份计划分别打到 `--original` 与 `--port` 两侧（`replay_plan_native`，每条超时 30s）；按计划顺序取**首个两侧 `expect` 有差异**的项作为归约源（`compare_json` 判定，RD-04）。两侧全部一致 → 产出 `diverges=false` 的 `reduction.json`，退出码 0 |
| RD-02 | 归约输入模型 `ReduceInput { argv, stdin }`：fuzz 计划只变异这两项；cwd/env 不参与归约（不输出不变异）。纯助手：`ReduceInput::new/argv/stdin_text`、`drop_argv`、`replace_argv_arg`、`with_stdin`（越界返回副本）。**W67 / CS-72**：执行候选时仍从分歧源计划项继承 `cwd`/`env`（否则自定义执行环境的单元归约判定失真） |
| RD-03 | 候选执行与计划构造：`reduce_plan_text(header_line, input, cwd?, env?)` 把候选包成单-item input-set（id=`c9999`，满足 RF-10；unit/target 取录制 header）；W67 / CS-72：可选 `cwd`（非空且 ≠ `.`）与 `env`（非空、按 key 字典序）写入计划项；每次评估对两侧各跑一次单-item 计划，比较两侧 `expect` |
| RD-04 | 分歧判定与 diff 同源：`expect_of_observed_line(line)` 取 observed 行的 `expect`（解析失败/缺字段 → None）；`expects_differ(a,b) := compare_json(a,b).length() > 0` |
| RD-05 | 输出 `reduction.json`（schema `moonbit-anything/reduction@1`）：`{schema, unit, source:{argv,stdin}, reduced:{argv,stdin}, diverges, confirmed, evaluations, budget, budget_exhausted, steps:[{phase, candidate:{argv,stdin}, diverges}]}`。`confirmed` = 对最终 `reduced` 重新评估一次仍分歧（独立确认）；`evaluations` = 已执行的候选评估次数（含被拒候选与确认） |
| RD-06 | 算法（确定性贪心 + ddmin，预算受限）：① 先试删光 argv；② 逐个删 argv 元素（仍分歧则保留删除）；③ 对每个剩余 argv 文本按码点 ddmin（切块删除，粒度 2→翻倍，自适应收缩）；④ 对 stdin 同样 ddmin；⑤ 独立确认（RD-05）。`evaluations ≥ budget` 立即停止并置 `budget_exhausted=true`；预算不足做确认时 `confirmed=false`（允许）；遇到 `confirm-reduced` 仍分歧即 `confirmed=true` |
| RD-07 | 退出码与写盘：归约流程完成即 0（是否找到分歧/是否确认看 JSON 字段）；缺 `<unit>`/`--original`/`--port`/`--out` 或 `--budget` 非正整数 → `Usage`（2）；录制/IO 错误按 ER-04；仅 native 后端可执行（js 后端报 `Toolchain` 3，因内建回放仅 native）；`--out` 写盘走 `.tmp` + rename（DR-13） |
| RD-08 | HTTP 归约输入模型 `HttpReduceRequest { method, url, headers, body }`；`reduction@1` 在 HTTP 归约时顶层带 `kind:"http"`（argv 形状保持不变），`source`/`reduced`/`steps[].candidate` 为请求对象；从首个分歧的 `kind=http` 计划项取源请求，按 `from` 找到录制原请求用于 method-restore |
| RD-09 | HTTP 候选执行：`http_reduce_plan_text` 构造单-item `kind=http` 计划（`id=c9999`，unit/target 取录制 header）；两侧 `replay_plan_native` 比较 `expect`（RD-04 同源） |
| RD-10 | HTTP 归约算法（确定性贪心 + ddmin，预算受限）：① body 文本按码点 ddmin（同 RD-06，末尾尝试清空）；② 丢弃全部 headers；③ 去掉 URL 的 `/__fuzz__` 变异后缀；④ 方法还原为录制原请求的方法（`from` 可解析时）；⑤ 独立确认（同 RD-05）；预算耗尽语义同 RD-06 |
| RD-11 | HTTP 分支写盘/退出码同 RD-07；`reduction.json` 写 `.tmp` + rename；`--per-input`/`--budget` 校验不变；仅 native |
| RD-12 | stateful 归约输入模型 = `ctor`/`method` 状态项数组（`Array[StatefulAction]`，仅功能字段）；`reduction@1` 在 stateful 归约时顶层带 `kind:"stateful"`，`source`/`reduced`/`steps[].candidate` 为 `{"items":[{op,class|handle+method,args}]}`（不含 id/from/variant）；初始两侧无分歧 → `source=reduced=全部计划项`、`diverges=false`、`confirmed=false`、`evaluations=0`（不伪造） |
| RD-13 | stateful 候选执行：`stateful_reduce_plan_text(header_line, items)` 构造 `kind=stateful` 计划（重新编号 `c9990…`，满足 RF-10/RF-48；unit/target 取录制 header；空候选 → `InvalidFormat` 4）；两侧 `replay_plan_native` 按 DR-32 回放；`stateful_plan_diverges(original_lines, port_lines)` 按行成对比较 `expect`（`expects_differ` 同源；行数不等/缺 expect 视为分歧） |
| RD-14 | stateful 归约算法（确定性贪心，预算受限）：① 贪心删除状态项（重复扫描，删除后仍分歧才接受；至少保留 1 项，空候选不评估）；② 逐项缩 `args`：末尾删除直到不可删，再逐个把字符串参数置空（`arg-empty`）；③ 独立确认 `confirm-reduced`；预算耗尽语义同 RD-06（`budget_exhausted=true` / 预算不足时 `confirmed=false`） |
| RD-15 | stateful 分支写盘/退出码同 RD-07（`reduction.json` `.tmp`+rename、退出码 0）；`--per-input`/`--budget` 校验不变；仅 native |

## 2. 与 fuzz / replay / diff 的关系

- `fuzz` 负责"生成变异输入计划"；`replay --plan` 负责"两侧执行"；`diff` 负责"逐条判定"；
  `reduce` 复用同一条链路（`replay_plan_native` + `compare_json`）把首个分歧缩到最小。
- 归约**只读** unit 目录（不改 recording/manifest/contract）。

## 3. 对应测试

| 用例 ID | 测试点 |
| --- | --- |
| RD-T01 | `ReduceInput` 纯助手：drop/replace/stdin/越界（`reduction_test.mbt`） |
| RD-T02 | `reduce_plan_text` 单-item 计划可被 `parse_plan_items` 回读（id `c9999`）；cwd/env 透传（W67 / CS-72）；`expect_of_observed_line` 与 `expects_differ`（`reduction_test.mbt`） |
| RD-T03 | `reduction_json` 结构：source/reduced/diverges/confirmed/evaluations/budget/budget_exhausted/steps（`reduction_test.mbt`） |
| RD-T04 | CLI 端到端：`examples/fuzz` 分歧归约到 `argv=[]`、`stdin="x"` 且 `confirmed=true`；无分歧 → `diverges=false`；`--budget 1` → `budget_exhausted=true`、`confirmed=false`；用法错误 exit 2；js 后端 Toolchain 3（见 `status-audit.md` §6） |
| RD-T05 | HTTP 归约：纯助手（请求变换/单-item 计划回读/`from` id/录制原请求 lookup）+ `reduction@1` http 形状（`http_reduction_test.mbt` 2 则）；CLI 端到端：分歧请求归约到 `body=""`、`headers={}`、`confirmed=true`（CI `HTTP port replay`） |
| RD-T06 | stateful 归约：纯助手（重新编号计划可回读、`with_args`/`drop_item`、item/reduction 形状、分歧判定、空候选 4）（`stateful_reduction_test.mbt` 2 则）；CLI 端到端：`examples/stateful` 分歧计划归约到 `[ctor TextStats args=[]] + [method h1 stats args=[]]`、`confirmed=true`、`evaluations=11/40`；无分歧 → `diverges=false`；`--budget 1` → `budget_exhausted=true`/`confirmed=false`（CI `stateful example`） |
