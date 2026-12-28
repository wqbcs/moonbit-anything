# 错误模型与诊断

> 状态：Approved · ID 前缀 `ER-` · 2026-12-22
> 关联：`cli-surface.md` §1（退出码）、`verdict-rules.md` VR-18/VR-30、`project-layout.md` PL-08…PL-14

## 1. 错误类型（封闭集）

```moonbit
pub suberror EngineError {
  Usage(String)                    // 参数/用法错误
  NotFound(String)                 // unit/文件/驱动不存在
  InvalidFormat(String, String)    // 位置, 原因（录制/IR/manifest/report 解析失败）
  Io(String)                       // 读写失败
  Toolchain(String)                // moon/node 不可用、构建失败、产物缺失
  Internal(String)                 // 不变量被破坏（不应发生）
  Contract(String)                 // 录制完整性契约不匹配（CT-03；ADR-0013）
}
```

| 规则 | 内容 |
| --- | --- |
| ER-01 | 只允许这 7 类；新增必须走 ADR 并同步本文件与 `cli-surface.md`（`Contract` 由 ADR-0013 新增） |
| ER-02 | `Internal` 不得用于可恢复情形；出现即视为实现缺陷，报告中必须带 `verdict=error` |
| ER-03 | 错误消息不得包含录制正文、HTTP body、环境变量值（只允许长度/哈希前缀/`case_id`） |

## 2. 错误 → 退出码 → 报告

| 变体 | 退出码 | `verdict` | `error.code` |
| --- | --- | --- | --- |
| `Usage` | 2 | `error` | `usage` |
| `NotFound` | 2 | `error` | `not-found` |
| `InvalidFormat` | 4 | `error` | `invalid-format` |
| `Io` | 3 | `error` | `io` |
| `Toolchain` | 3 | `error` | `toolchain`（细分见 `build-and-run.md` §4） |
| `Internal` | 4 | `error` | `internal` |
| `Contract` | 4 | `error` | `contract-mismatch` |

| 规则 | 内容 |
| --- | --- |
| ER-04 | 退出码映射是**唯一权威表**；其它文档引用本表，不各自定义 |
| ER-05 | 任何错误都不得输出 `pass`；也不得吞掉已有差异（先写 `diffs[]` 再报错） |
| ER-06 | "工具错误（`error`）"与"证据不足（`pass` + `not_proven` 非空）"必须区分：前者退出码非 0，后者退出码 0 |
| ER-14 | 未知选项与未接线选项是 `Usage` 错误（对应 `cli-surface.md` CS-17）：退出码 2，消息含选项名；不得以警告替代，也不得静默继续 |
| ER-15 | `--json` 且命令已声明支持 `--json`（diff/gate/info/coverage/confidence/next/drift/mutate/bench/inputs/doctor/trace/scan/contract/selftest/fuzz/reduce/replay/bridge/record）时，任何 error 退出（2/3/4）只把 §3 的 report@1 错误对象写到 stdout（单一 JSON 文档），**不写 stderr**；`error_code` 取 ER-02/ER-04 的 `error.code`（`Usage`→usage、`InvalidFormat`→invalid-format、`Io`→io、`Toolchain`→toolchain、`NotFound`→not-found、`Internal`→internal）；`not_proven` 写「未执行回放：<message>」；**Usage 错误发生在 `--json` 被接受之前**（parse_args / validate_flags），仍按 ER-09 走人读 stderr（退出码 2）；不支持 `--json` 的命令一律人读 stderr；W89 / CS-94：错误对象的 `unit` 字段填命令所属 unit（info/contract/scan/selftest/… 均设置 `ErrorMode.unit`；无 unit 的命令为空串），`target` 在已知时填写；**W110 / CS-115**：显式 `--target` 时取之，未指定时由命令从录制 header/manifest 解析出 target 后回填到后续错误（diff/gate/record/fuzz/reduce/drift/mutate/bench/coverage/confidence/next）；解析前或无法解析（缺 manifest/录制、非法 header）仍为空串；W124 / CS-129 起 `fuzz`、W126 / CS-131 起 `reduce`、W130 / CS-135 起 `replay`、W131 / CS-136 起 `bridge`、W132 / CS-137 起 `record` 也声明支持 `--json` |

> 实现状态（2026-12-25）：ER-09 人读错误写 stderr（native fd 2 / js `process.stderr`）；ER-07/ER-08/ER-15 已实现（`@model.error_report_json` + `main.mbt` 的 `ErrorMode`/`die_with`），CLI 实测：`gate hello --target native --json` → exit 4、stdout 为错误对象、stderr 为空；`diff --json --max-report 0` → exit 2、`error.code=usage`；`coverage --json` 缺失目录 → exit 3、`error.code=io`；`diff --json --bogus` 仍人读 stderr（validate_flags 先于 json 接受）；IP-19 的 `gate --port` 构建/测试不可启动或超时 → Toolchain 3 且 `error.context.command` 记录对应 moon 命令（ER-08 白名单内的 `command` 键）；IP-11 的契约不匹配 → `Contract` 4（`error.code=contract-mismatch`，`--json` 时输出错误对象）；W110 / CS-115：错误对象 `target` 回填为录制 header target（如 `coverage` 坏 `fuzz.json` → `target=js`；显式 `--target` 优先）；W141 / CS-146：录制行解析错误（消息含「第 N 行」）写 `context.file`（录制路径）与 `context.line`（行号），如 `replay`/`diff --replay` 坏录制第 3 行 → `context={"file":"…/recording.jsonl","line":"3"}`；无行号错误不带 `line`；W142 / CS-147：`InvalidFormat` 的 loc 可唯一映射文件名时（`manifest`/`contract`/`known-diffs`/`fuzz.json`/`fuzz.<target>.json`）`die_engine` 自动写 `context.file`（如 `diff --json` 坏 manifest → `file="manifest.json"`；坏 known-diffs 第 3 行 → `file="known-diffs.jsonl", line="3"`），`recording`/`action`/`header` 等不唯一不写。W144 / CS-149：diff/gate/confidence/next 读录制/观测时的行解析错误带 `file`（录制或观测文件路径）与 `line`（物理行号，header=1、动作从 2 起）；drift 等直读 `parse_header` 处用 `die_engine_recording` 显式给路径。W145 / CS-150：补齐 `coverage`/`fuzz`/`reduce`/`bench` 的同类路径（含 `build_fuzz_plan` 的「第 N 行」）。W146 / CS-151：`inputs --seed` / `record --inputs` / `replay --plan` 的 plan、input-set、input-seed 解析错误带 `file`（传入路径）与可得的 `line`（`input-seed` 行号）。W149 / CS-154：`record --observed` 解析错误带 `file`/`line`（物理行号，含空行）；`--inputs`/`--http-proxy` 模式不标。W153 / CS-158：`diff`/`gate --diagnose` 写 `<unit>/diagnostics.json`（ER-12/ER-13，schema `moonbit-anything/diagnostics@1`）。W154 / CS-159：ER-10 进度级别已实现（`-v`/`--verbose`；diff/gate/record/replay；阶段 record/replay/build/test/compare/judge 的开始与耗时写 stderr，仅人读模式，`--json` 时静默）；`--trace` 轨迹级别于 W156 / CS-161 实现（W157/W159 扩展到 replay/drift）。W155 / CS-160：`diff`/`gate --diagnose` 的错误退出（2/3/4）也尽力写 `<unit>/diagnostics.json`（counts 全 0、recent_cases 为空、manifest 尽力读取；写盘失败静默不掩盖原错误）；`--target all` 互斥的 Usage 2 不写包。W156 / CS-161：ER-11 轨迹级别已实现（`diff`/`gate --trace`：每个 action 一行写 stderr，`case_id`/耗时（`--replay` 逐动作实测，否则 `na`）/是否命中/输出字节长度与 sha256 前 12 位；不打印 stdout/stderr 正文；`--json` 时仍写 stderr）。W157 / CS-162：`replay --trace`（录制驱动）也写逐 action 轨迹行（`hit` 由 observed 对录制比较得出）；与 `--plan` 互斥（Usage 2）。W159 / CS-164：`drift --trace` 同样写逐 action 轨迹行（`hit` = 原程序重放相对录制无差异）。W160 / CS-165：`confidence`/`next --diagnose` 落诊断包（成功 counts 来自 evaluation、recent_cases 取 observed 与差异；W177 / CS-182：`confidence`/`next --trace` 也写逐 action 轨迹行（`ms=na`；`--json` 时仍写 stderr）。

## 3. `--json` 的错误形态

```json
{
  "schema": "moonbit-anything/report@1",
  "unit": "my-cli",
  "target": "js",
  "verdict": "error",
  "error": { "code": "invalid-format", "message": "无法解析录制第 3 行", "context": { "file": "recording.jsonl", "line": 3 } },
  "counts": { "cases": 0, "matched": 0, "diff": 0, "skipped": 0, "fallback": 0 },
  "not_proven": ["未执行回放：录制解析失败"],
  "toolchain": { "moon": "0.1.20260703", "mbt_any": "0.1.0" }
}
```

| 规则 | 内容 |
| --- | --- |
| ER-07 | 错误形态仍必须满足 `report@1` 的必填字段（含 `counts` 与 `not_proven`）：`schema`/`unit`/`target`/`verdict=error`/`error`/`counts`（全 0）/`loosened`/`not_proven`/`skipped_reasons`/`diffs`/`warnings`/`toolchain`（实现：`@model.error_report_json`） |
| ER-08 | `error.context` 只允许：`file`、`line`、`case_id`、`command`（构建命令）四类键；实现必须过滤掉其它键（`error_report_json` 白名单）；无合法键时省略 `context`。W135 / CS-140：契约类错误（`contract`/`gate` 的 `contract-mismatch` 4、`contract` 缺 `contract.json` 的 `not-found` 2）写 `file="contract.json"`；`gate` 构建/测试工具链失败写 `command=<moon 命令>`（IP-19）；W141 / CS-146：录制行解析错误（消息含「第 N 行」）写 `file=<录制文件路径>` 与 `line=<N>`（`model/report.mbt` `error_line_from_message` + `main` `die_engine_recording`；`diff`/`gate --replay`、`replay`、`next` 接线；无行号时仍省略上下文）；W142 / CS-147：`die_engine` 对 loc 可唯一映射文件名的 `invalid-format` 自动写 `file`（`manifest.json`/`contract.json`/`known-diffs.jsonl`/`fuzz.json`/`fuzz.<target>.json`；消息含「第 N 行」时加 `line`），`recording`/`action`/`header` 等不唯一映射不伪造上下文；`parse_known_diffs` 消息带物理「第 N 行」；W144 / CS-149：录制/观测行解析错误（`parse_actions`/`parse_header` 消息带「第 N 行」）经 `validate_recording_lines` 把 `loc` 换成文件路径，`die_engine` 写 `file=<路径>` 与 `line=<N>`（diff/gate/confidence/next 经 `run_unit`，`recording_header_target`、confidence/drift/mutate/record 的 `parse_header` 用 `die_engine_recording`）；W145 / CS-150：`coverage`（`analyze_unit_coverage`）、`fuzz`/`reduce` 的 `parse_header` 与 `build_fuzz_plan`（错误消息带「第 N 行」）、`bench` 的录制读取同样写 `file`/`line`（空录制仅 `file`）；W146 / CS-151：用户传入的 plan/input-set/input-seed 解析错误（`loc` ∈ `plan`/`input-set`/`input-seed`）写 `context.file=<传入文件路径>`（`input-seed` 另带「第 N 行」`line`）；`main` `die_engine_source` 不把其它 loc 误标到该文件；W149 / CS-154：`record --observed` 读观测文本的错误（`loc=observed` 或消息含「第 N 行」）写 `file=<observed 路径>`（有行号时写 `line` 物理行号）；`record.mbt` 行号改为物理行号（含空行） |
| ER-09 | 人读模式下一律 `moonbit-anything: <message>` 到 stderr；`--json` 时不得再往 stdout 混日志（错误只写 stdout 的 JSON，见 ER-15） |

## 4. 日志与诊断

| 级别 | 触发 | 内容 |
| --- | --- | --- |
| 结果 | 始终 | 一行摘要：`unit=… target=… verdict=… cases=… diff=… skipped=…` |
| 进度（`-v`） | 显式 | 阶段：`record/replay/build/test/compare/judge` 的开始与耗时 |
| 轨迹（`--trace`） | 显式 | 每个 action 一行：`case_id`、耗时、是否命中录制 |

| 规则 | 内容 |
| --- | --- |
| ER-10 | 级别只有这三档；不引入 `--quiet`（默认已静默）。W154 / CS-159：进度级别（`-v`/`--verbose`）已实现于 diff/gate/record/replay（阶段开始/耗时行写 stderr，仅人读模式）；轨迹级别 `--trace` 已由 W156 / CS-161 实现（diff/gate：每 action 一行，仅长度与哈希前缀；W157 / CS-162 起 `replay` 录制驱动也支持） |
| ER-11 | `--trace` 不得打印 stdout/stderr 内容，只打印长度与哈希前缀（ER-03）。W156 / CS-161 已实现（diff/gate `--trace`）：每 action 一行 `case=<id> hit=<bool> ms=<n|na> stdout=<len>:<hash12|na> stderr=<len>:<hash12|na>`；call/plan 由 observed 的 stdout/stderr 字节算长度与 sha256 前 12 位（b64 先解码），stateful/http 无该字段为 `na`；绝不输出正文；`--target all` 互斥（Usage 2）。W157 / CS-162：`replay` 命令的录制驱动回放也支持 `--trace`（写盘后以 `diff_recordings` 判定 `hit`，逐动作耗时来自回放器；与 `--plan` 互斥 → Usage 2）。W159 / CS-164：`drift` 也支持 `--trace`（原程序重放轨迹）；W177 / CS-182：`confidence`/`next` 也支持 `--trace`（`hit` = 相对评估差异；`ms=na`；`--json` 时仍写 stderr） |
| ER-12 | 失败时自动收集诊断包（`--diagnose` 时输出到 `<unit>/diagnostics.json`）：`manifest` 摘要、`counts`、`toolchain`、`moon version --all`、平台（OS/arch）、最近 20 条 `case_id` 及其状态。W153 / CS-158 已实现（`diff`/`gate`）：schema `moonbit-anything/diagnostics@1`（`model/diagnostics.mbt` `diagnostics_json`/`diagnostics_recent_cases`/`diagnostics_file`）；`recent_cases` 取 observed 顺序最近 20 条（有差异取差异 kind，其余 `matched`）；与 `--target all` 互斥（Usage 2）。W159 / CS-164：`drift` 也支持（counts=cases/matched/drifted）；W160 / CS-165：`confidence`/`next` 也支持（成功 counts 来自 evaluation，错误退出同样落零计数包）。W155 / CS-160：错误退出（2/3/4）路径同样落包（counts 全 0、recent_cases 为空、manifest 尽力读取；写盘失败静默不掩盖原错误）；`--target all` 互斥的 Usage 2 不写包。W159 / CS-164：`drift --diagnose` 同样落包（成功 counts=cases/matched/drifted；错误退出零计数） |
| ER-13 | 诊断包不得包含环境变量值，只允许变量名白名单（`TZ`/`LANG`/`NODE_ENV` 的**是否存在**）。W153 / CS-158：`env` 仅输出这三个键的布尔存在性（值非空为 `true`），其它键在模型层丢弃 |

## 5. 对应测试（M1）

| 用例 ID | 测试点 |
| --- | --- |
| ER-T01 | 6 类错误 → 退出码映射逐条正确 |
| ER-T02 | 错误时仍输出 `counts`/`not_proven` |
| ER-T03 | `--json` 错误对象键集合受限（ER-08） |
| ER-T04 | `--trace` 不泄漏正文（W156 / CS-161：`action_trace_test` 断言 trace 行不含正文 + CI `trace per-action lines` 断言 stderr 不含 hello 输出 `ok`；W157 / CS-162：CI `replay --trace` 同断言） |
| ER-T05 | `error` 与 "pass + not_proven" 的区分（ER-06） |
