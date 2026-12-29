# 架构设计

> 状态：Approved · 目标：v0.1（M1–M2）
> 前提约束见 ADR-0003（JS/TS 先行）与 ADR-0004（工具本体仅 native）

## 1. 组件划分

```
┌──────────────────────────────────────────────────────────────┐
│                    moonbit-anything (CLI)                     │
│                    MoonBit / native 后端                       │
├──────────────┬──────────────┬──────────────┬─────────────────┤
│  cli/        │  harness/    │  compare/    │  mooniface/     │
│  argparse    │  录制与回放   │  归一化与比对 │  调 moon 工具链  │
│  输出/退出码  │  进程/HTTP    │  差异建模     │  build/test/info │
└──────┬───────┴──────┬───────┴──────┬───────┴────────┬────────┘
       │              │              │                │
       │      core/async(process/    │  core/diff     │   外部进程 moon
       │      stdio/fs/http/tls)     │  recollect     │
       ▼              ▼              ▼                ▼
   .mbt-anything/  recording.jsonl  diff report   _build/*.js|*.wasm|bin
```

### 1.0 依赖原则（ADR-0007）

- 能用标准库的绝不自建：`core/argparse`（CLI）、`core/diff`（文本差异）、`core/quickcheck`（变异输入）、
  `core/coverage`、`core/test`（快照）、`core/async`（进程/网络）、`core/json`。
- 能用生态包的绝不重写：`tiye/recollect`（结构化 JSON diff）、`Omochice/schema`（schema 校验）、
  `moonbitlang/parser`（反造假的 AST 判定）。
- 自建的部分一律以独立组件形式存在（C1–C10），CLI 只做编排（ADR-0007）。

### 1.1 `cli/`
- 解析子命令与选项（对齐 `01-product/cli-surface.md`，逐项可对）
- 统一退出码、stdout/stderr 分流、`--json` 渲染
- 不做业务判断（判断下沉到 `compare/`）

### 1.2 `harness/`
- **record**：按输入集驱动被测程序；同时采集
  - `stdout` / `stderr` 字节流（去 ANSI 可选）
  - 退出码 / 信号
  - 期望内的文件副作用（按 manifest 声明的路径前缀）
  - HTTP 往返（代理模式，按顺序编号）
- **replay**：把同一输入集打到端口产物上（js 用 Node 加载；native 用子进程；wasm-gc 走 `moon runwasm` 或 Node + WebAssembly，**v0.2 实验、未验证**）；执行器是内建 `replay` 子命令（ADR-0010）
- 依赖：`core/async`（`process`/`stdio`/`fs`/`socket`/`http`/`tls`）

### 1.3 `compare/`
- 归一化管线（顺序固定，可 `--strict` 关闭）
- 差异模型：`{case_id, kind, path, expected, actual, loc}`
- 判定与裁决合成（规则表见 `03-spec/verdict-rules.md`）

### 1.4 `mooniface/`
- 封装 `moon build/check/test/info/coverage/bundle` 的调用与结果解析
- 解析 `pkg.generated.mbti` 作为接口契约来源
- 记录工具链版本，写入报告 `toolchain` 字段（R-02 缓解）

### 1.5 平台抽象（用官方 `virtual` 机制）[S-19]

不写 `#cfg` 散落分支，而是：

```moonbit
// platform/moon.pkg
virtual(has_default: true)

// platform_native/moon.pkg
virtual(implement: "moonbit-anything/platform")

// platform_test/moon.pkg（测试替身）
virtual(implement: "moonbit-anything/platform")
```

- 生产：native 实现（真实进程/网络）
- 测试：fake 实现（内存管道、假 HTTP），使 harness 自身可在 CI 无网络跑通
- 覆盖方式：`options(overrides: ["moonbit-anything/platform_test"])`

> **实现现状（W173 / CS-178，ADR-0018）**：仍以 `platform.mbt` + `platform_native.mbt`/`platform_js.mbt` 及 `#cfg` 分支落地（`src`+`cmd` 共 121 处，W173 实测）；`virtual` 机制按 [S-19] 存在但尚未在本仓库验证（未验证）。策略：`#cfg` 只减不增、业务纯函数不得新增；声明第三后端或需要 fake override 前必须先做 `virtual` spike 再决定迁移（ADR-0018）。

## 1.6 实现进度（2026-12-22 快照；2026-12-25 复核无变化）

| 模块 | 状态 | 覆盖规格 |
| --- | --- | --- |
| `core/model/normalize` | 已完成（10 步全部实现） | VR-01/VR-02/VR-03（W39/W40/W57/W58/W68/W94/W96：步骤 5 路径占位符/跨 OS 分隔符/Windows 根大小写、步骤 7 ms/mb 数字、占位符还原）、RF-21/RF-33、CS-50/51/73/99/101 |
| `core/model/unicode_norm`（W227） | 完成 | CS-214 / VR-24 / [S-52]：Unicode 15.1.0 NFC 规范化（`unicode_nfc`；Canonical Decomposition/Ordering/Composition + Hangul 算法；数据表 `unicode_norm_data.mbt`：922 ccc / 2061 decomp / 944 comp pairs） |
| `core/model/counts` | 已完成 | VR-31 |
| `core/model/error` | 已完成 | ER-01/02/04/09 |
| `core/model/diff_kind` | 已完成 | VR-04/VR-14 |
| `core/model/recording_header` | 已完成 | RF-06/07/08、RF-24/VC-03；`parse_header` 错误带「第 1 行」（W144 / CS-149） |
| `core/model/action` + `action_id` | 已完成 | RF-03/05/10/11/12、RF-13/27/28；错误带「第 N 行」（W144/W149 / CS-149/CS-154）；W171 / CS-176 动作种类封闭集 `ActionKind`（`action_kind.mbt`：to_string/parse/is_stateful）供 action/replay/fuzz 枚举分发，W172 / CS-177 迁移余下 action/op 比较（bridge/http_replay/stateful_plan/stateful_reduction/input_set/input_seed）；W174 / CS-179 录制类型封闭集 `RecordingKind`（`recording_kind.mbt`：RecordingCall/RecordingHttp/RecordingStateful + parse/to_string/of_action）供 replay/next 枚举分发；W175 / CS-180 输入集 kind 封闭集 `InputKind`（`input_kind.mbt`）供 input_set/input_seed 枚举分发 |
| `core/model/compare_json` | 已完成 | `body-field`、VR-23/33/34 |
| `core/model/sentinel` | 已完成 | RF-30、VR-22 |
| `core/model/compare` | 已完成（纯函数） | `missing`/`extra`/`stdout`/`stderr`/`exit`/`files`/`http-*`/`error`/`error-missing`（VR-37：error 归类优先）路由、VR-25 |
| `core/model/exemption` | 已完成 | VR-09…VR-12/VR-14 |
| `core/model/judge` | 部分完成 | VR-13/14/18（VR-29 的 `worst` 在 `verdict`，未在 judge 内；VR-18 的 error 路径仅在 `format_ok=false` 时可触发） |
| `core/model/report` | 完成（M2 范围） | `report@1` 与 VR-15；`diffs[].loc`（CS-12：可解码字符串值的首差异行列）、`truncated`（CS-19）、人读差异明细 + unified 上下文（CS-25，`core/diff` Myers）；`error_report_json`（ER-07/08）与 `group_target_reports`（VR-29）；`fallback` 恒 false、`skipped_reasons` 已结构化；JUnit/TAP/SARIF/CTRF 投影在 `junit`/`projections`（IO-02…IO-05）；`error_line_from_message`（W141）、`error_file_from_location`（W142/W144）、`error_target_merged`（W110） |
| `core/model/diagnostics` | 完成（W153 / CS-158） | ER-12/ER-13：`diagnostics_json`（`diagnostics@1`）、`diagnostics_recent_cases`、`diagnostics_file`；env 仅 `TZ`/`LANG`/`NODE_ENV` 存在性布尔；W155 / CS-160 `main` 错误退出路径复用同一 schema（counts 全 0、recent_cases 空）；W159 / CS-164 `drift --diagnose` 复用（成功 counts=cases/matched/drifted）；W160 / CS-165 `confidence`/`next --diagnose` 复用（成功 counts 来自 evaluation） |
| `core/model/action_trace` | 完成（W156 / CS-161） | ER-11：`trace_lines`（每 action 一行 `case/hit/ms/stdout/stderr`；只字节长度与 sha256 前 12 位，不输出正文） |
| `core/model/analysis` | 完成（IP-14） | VR-26/VR-38/CS-07…CS-09：真实 `dimensions`（argv/stdin/env）、`surfaces`（files/http/exit/stdout/stderr）、`analyze_coverage`（error_covered + evidence）、`valid_evidence`、`coverage_json`（`coverage@1`） |
| `core/model/manifest` | 完成 | MF-05…MF-10、MF-16（可选 `port` 字段）、MF-17（`contract.json`）、MF-18（可选 `port_target`） |
| `core/model/known_diffs` | 完成 | VR-09/VR-11/VR-28 |
| `core/model/unit` | 完成 | 读入文本后的单入口编排；W154 / CS-159 增 `stage_hook?` 进度事件透传（ER-10） |
| `core/model/contract`（IP-11 / ADR-0013） | 完成 | CT-01…CT-07：`sha256_hex` / `sha256_hex_bytes` / `contract_text` / `verify_contract`（依赖 `gmlewis/sha256@0.18.4`）；`record` 自动签名；`contract` 命令校验/重签；`gate` 校验契约 |
| `core/model/reduction`（IP-12） | 完成 | RD-01…RD-07：`ReduceInput` 及纯助手、`reduce_plan_text`（单 item）、`expect_of_observed_line`、`expects_differ`、`reduction_json`；`cmd/.../reduce_runner.mbt` 以回放器为 oracle 做 ddmin + 独立确认 |
| `core/model/trace`（IP-15） | 完成 | CS-27：规则 ID 定义/引用扫描（已知前缀白名单 + 可选后缀字母）、静态测试数、traceability 悬空检查；`trace_report_json`/`trace_summary_lines`；`cmd/.../trace_runner.mbt` native 遍历 |
| `core/model/http_proxy`（IP-13） | 完成 | RF-17/18/20/31/39…RF-44：显式代理捕获的纯函数层（`$PORT` 占位、目标解析、头归一、body 哈希/明文、http 动作渲染、`--save-cases`/`--target` 校验）；`cmd/.../http_proxy_runner.mbt` native 代理监听与缓冲转发 |
| `core/proc_capture`（组件 C4 / IP-16） | 完成 | RF-14/RF-15/DR-07/DR-12：`captured_stream_info`（文本/b64/截断/多字节边界）、`minimal_env`、native `run`（超时、临时 stdin、启动失败）；js 报 spawn-failed；独立包不依赖 CLI 与 model |
| `core/harness`（组件 C1 / IP-16） | 完成 | DR-04…DR-32：回放共享层（one-shot / `--plan` / stateful（含 `kind=stateful` 计划 DR-32）/ HTTP（`replay_http_native` + 计划驱动 `replay_http_plan_native`，IP-20/IP-21，W127 起计划驱动 observed 保留 `input`）/ `write_replay_output`），复用 `proc_capture`；CLI 仅做参数接线；W147 / CS-152 增 `watch_snapshot`/`watch_restore`（成对回放受监视文件隔离，js no-op）；W156 / CS-161 `replay_to_observed_native` 增 `timings?` 逐动作耗时（call/stateful/http）；js 回放报 Toolchain |
| `core/model/http_replay`（IP-20） | 完成 | DR-26…DR-31 / CS-33 / CS-122：`recording_is_http`、`parse_http_actions`（仅 `t=http`）、`parse_http_plan_actions`（`kind=http` 计划）、`http_replay_url`（仅 loopback `$PORT`）、`http_replay_body_json`（哈希/明文/b64 镜像 RF-18）、`observed_http_line_json`（W127 / CS-132 增 `input?`）、`http_replay_error_expect`、`HttpReplayAction::input_json`（W127：计划驱动 observed 保留 `input`）、`merge_http_plan_inputs`（W117：HTTP 计划 observed 行补齐 `input`，W127 起幂等保留）；`input_set_http_plan_text`（`input_set.mbt`）负责 `kind=http` 输入集校验/转换 |
| `core/model/selftest` | 完成（M2 范围） | VR-21 的 17 类全部可执行并被拒：6 类基于行为差异 + `hardcode` 启发式 + 第 7 类 `tamper-record`（契约校验）+ 第 8 类 `loose-http`（W83 / CS-88，HTTP 响应头差异）+ 第 9 类 `extra-sideeffect`（W97 / CS-102，`files` 多出未声明文件）+ 第 10 类 `swapped-cases`（W101 / CS-106，用例输出互换）+ 第 11 类 `missing-case`（W114 / CS-119，observed 漏掉一条录制用例）+ 第 12 类 `extra-case`（W115 / CS-120，observed 多出一条用例）+ 第 13 类 `unaccepted-exemption`（W129 / CS-134，known-diffs 豁免掩盖真实差异但未显式接受 → 必须报错 VR-10）+ 第 14 类 `tamper-fuzz`（W137 / CS-142，伪造 fuzz 证据 status↔mismatches 不一致/负数 → 必须报错 CS-29）+ 第 15 类 `tamper-known-diffs`（W143 / CS-148，伪造 known-diffs 豁免条目缺 reviewer/未知 kind/非法 JSON → 必须报错 VR-09/VR-11）+ 第 16 类 `cross-target`（W151 / CS-156，expected 与 observed 的 header target 不一致 → 必须报错 VR-25）；第 17 类 `fake-proven`（W191 / CS-197，缺契约/构建证据时 `prove` 不给 `proven`） |
| `core/model/fixtures` | 完成 | 真实 `moon build/test` 输出夹具（TS-13 的 oracle） |
| `core/model/mooniface` | 完成（纯解析） | BR-13/VR-30：解析 `moon build`/`moon test` 输出，失败取首条错误；无法识别一律判失败 |
| `core/model/platform` | 完成（抽象 + 内存实现） | `FileSystem` 接口与 fake：测试与 CI 无需真实磁盘（R-20 缓解） |
| `core/model/platform_js` | 完成（js only） | Node `fs`：`getBuiltinModule("fs")` + try/catch；读写均实现 |
| `core/model/platform_native` | 完成（native only） | C FFI `fopen/fread/fwrite/fclose`；UTF-8 解码；FS-03/04 已实测 |
| `src/core/harness` + `src/core/model/replay.mbt`（原 `driver/driver.mjs`，已删） | 完成（2026-12-25 迁入 MoonBit，ADR-0010 / IP-06） | DR-01…DR-32：one-shot 逐条 spawn / `--plan` / 有状态 JSON 行协议 / HTTP 回放（IP-20）/ 1 MiB 截断 / `.tmp`+rename 原子写 / `watch_snapshot`/`watch_restore`（W147）与 `watch_bases`（W148）；CLI `replay` 子命令与 `diff/gate --replay` 共用 |
| `core/model/bridge` | 完成（两模式） | BG-01…BG-12：录制模式（按 action id）与 IR 模式（按真实导出面）；桩一律 `raise`；生成物可编译 |
| `core/model/ir_extract.mbt`（原 `bridge/extract-ir.mjs`） | 完成（文本级，2026-12-25 迁入 MoonBit） | 从 TS/JS 提取 ESM 导出、箭头函数、class 方法；不做类型推断（BI-06）；`bridge --entry` 调用；旧 Node 脚本已删（ADR-0010 / IP-07） |
| `core/model/record` | 完成 | RF-35…RF-38：observed → `recording.jsonl` + `manifest.json`（纯函数）；`record_from_observed` 物理行号（含空行，W149 / CS-154） |
| `core/model/analysis`（coverage_json） | 完成 | CS-07…CS-09 的机器可读形态 |
| `core/model/obligations`（W185） | 完成 | CS-187 / CS-192：行为义务清单纯函数（`ObligationsReport` + `build_obligations_report`：observed/error-branches/dimensions/surfaces/new-input/contract；W223 / CS-212 可选 `session_entries?` 附加 `session:entries` 义务；status proven/unproven/excluded；无证据不 proven）；`obligations_summary_line`；W187 / CS-193 增 `BuildEvidence`（可选 `build?` 第 13 条义务）与 `unproven_lines` |
| `core/model/proof`（W187） | 完成 | CS-188 / CS-193 / ADR-0019：证明汇总裁决（`ProofReport` + `build_proof_report`：硬条件=契约已签通过 + 评估非 fail/error + `obligations` 无 `unproven`（含 `build`）；`proof@1` 含 `build` 证据与 `evidence_refs`） |
| `core/model/setup`（W188） | 完成 | CS-194：本地初始化纯函数（`resolve_setup_target` 缺省 js/仅 js|native；`setup_manifest_text` 生成 MF-01…MF-09 最小 manifest 骨架；`setup_report_json` `setup@1`；W204 `setup_session_text` 生成单入口 `session@1` 模板供 `--session` 写 `session.json`） |
| `core/model/go_plan`（W221） | 完成 | CS-209 / CS-210 / ADR-0009 / ADR-0010：`go` 编排纯函数（`resolve_go_mode`/`go_record_args`/`go_bridge_args`/`go_gate_args`/`go_gate_report`/`go_report_field_string`/`go_report_json`）；CLI 编排在 `commands_go.mbt` + `go_runner.mbt` |
| `core/model/app_replay`（W210） | 完成 | CS-198 / CS-199 / CS-205 / CS-206 / ADR-0020：`app replay`/`app record` 纯函数层（`resolve_app_subcommand`/`app_replay_output_path`/`app_replay_report_json`/`app_replay_summary_line`/`app_replay_entry_line`/`app_record_report_json`/`app_record_summary_line`）；CLI 编排在 `commands_app.mbt`（`cmd_app_replay`/`cmd_app_record`） |
| `core/model/session`（W193） | 部分（纯解析） | RF-54 / RF-55 / ADR-0020：`session@1` 会话清单解析/校验（`SessionManifest`/`SessionEntry` + `parse_session_manifest`）与动作 `entry` 归属校验（`validate_session_action_entry`）+ `session_route_actions`（W195，RF-55/DR-33 动作按入口分桶）+ `session_validate_recording`（W196，header 校验与各入口动作计数）+ `session_action_entry`（W197，单行动作入口解析/校验）+ `session_tag_observed_line`（W198，observed 行写入 entry）+ `session_merge_observed`（W199，按入口顺序合并 observed 并标注 entry）+ `session_replay_inputs`（W200，拆成按入口的单入口录制文本）+ `session_file()`（W201，固定 `session.json`）+ `load_session_manifest`（W202，从 unit 目录读取并校验）+ `session_entry_names`（W203，按 entries 顺序返回入口名）+ `session_entry`（W208，按入口名查找会话入口）；W210 `app replay` 已接线（`commands_app.mbt`），W217 `app record` 亦已接线（`cmd_app_record`）+ `validate_session_if_present`（W213 / CS-202，存在 `session.json` 时证据消费校验）+ `load_session_entry_counts`（W223 / CS-212，会话各入口动作数，供 obligations/prove） |
| `cmd/moonbit-anything` | 完成（native + js 可运行） | 25 个子命令接线（`record`/`diff`/`gate`/`selftest`/`info`/`bridge`/`coverage`/`obligations`/`prove`/`setup`/`app`/`go`/`confidence`/`fuzz`/`scan`/`replay`/`reduce`/`contract`/`trace`/`next`/`drift`/`mutate`/`inputs`/`bench`/`doctor`，全部接受 `--json`，W124–W132）；`record --http-proxy` 显式代理捕获（仅 native；`cmd/.../http_proxy_runner.mbt`）；`t=http` 录制回放（仅 native；`harness/replay_http_native`，样例端口 `examples/http-crud/port/`）；`--dir`/`--json`/`gate --target <js|native|all>`；`gate --port` 真实执行 `moon build --target T --release` + `moon test --target T`（native `core/async/process` / js Node `spawnSync`；`cmd/.../gate_runner.mbt`）；gate 校验 `contract.json`（CT-03）；`--json` 错误对象（ER-15）；退出码 0/1/2/3/4；`targets_supported = ["js","native"]`（PM-02；wasm-gc 为 N）；W154 / CS-159 `-v`/`--verbose` 进度级别（ER-10，仅人读模式写 stderr）；W156 / CS-161 `--trace`（diff/gate，ER-11）；W157 / CS-162 `replay --trace`（录制驱动）；W158 / CS-163 `drift`/`mutate`/`bench` 接受 `--float-tolerance`；W159 / CS-164 `drift --trace`/`--diagnose`（共用 `diagnose_begin`/`write_diagnostics_success`）；W160 / CS-165 `confidence`/`next --diagnose`；W161 / CS-166 `support.mbt` `resolve_unit_paths` 统一路径解析、版本改 `@model.mbt_any_version()`、命令/选项元数据表 `command_specs()` 单源；W162 / CS-167 选项类型表 `flag_specs()`；W163 / CS-168 进度/诊断助手拆到 `observability.mbt`、`support.mbt` 增 `resolve_dir_for` 并归位 `optional_single_target`；W164 / CS-169 `commands_utility.mbt` 承载 info/selftest/trace/inputs/doctor/scan（`cmd_*`），路径规则下沉 model（`resolved_unit_dir`/`default_unit_recording_paths`/`unit_recording_paths`）；W165 / CS-170 `commands_evidence.mbt` 承载 coverage/confidence/next/drift（`cmd_*(parsed, path_roots)`），main 只留分发；W166 / CS-171 `commands_quality.mbt` 承载 contract/reduce/mutate/bench；W167 / CS-172 `commands_runtime.mbt` 承载 bridge/fuzz/replay；W168 / CS-173 `commands_record.mbt` 承载 record；W169 / CS-174 `commands_diff.mbt` 承载 diff/gate（`cmd_diff_gate(parsed, path_roots)`），20 子命令实现全部迁出 main；W170 / CS-175 `support.mbt` 新增 `UnitContext`（`unit_context`/`with_target`）收敛 10 个命令的命令头解析；W176 / CS-181 `input.stdin` 路径占位符闭环；W177 / CS-182 `--trace` 扩展到 confidence/next（写逐 action 轨迹行，`ms=na`）；W178 / CS-183 diff/gate `--target` 语法下沉 model（`target_mode.mbt` `resolve_target_mode`）；W179 / CS-184 `record` 命令头/模式校验下沉 model（`record_mode.mbt` `RecordMode`/`RecordPlan`/`resolve_record_mode`/`resolve_record_plan`/`record_mode_flag_error`）；W180 / CS-185 `record` 可选项下沉 model（`record_options.mbt` `RecordOptions`/`resolve_record_options`）；W181 / CS-186 预留能力族实现前规格草案（`setup`/`go`/`app`/`obligations`/`prove` 契约与 `extending.md` §7 接口草案，未实现仍返回 2）；W182 / CS-189 CLI 数值选项解析下沉 model（`numeric_options.mbt` `resolve_timeout`/`resolve_budget`/`resolve_repeat`/`resolve_per_input`）；W183 / CS-190 `fuzz`/`replay` 必填项与选项组合下沉 model（`fuzz_options.mbt`/`replay_options.mbt`）；W184 / CS-191 `reduce`/`bench`/`drift`/`inputs` 必填项收口（`command_options.mbt`）；W185 / CS-192 `obligations` 命令实现（预留族首个命令；`commands_evidence.mbt` `cmd_obligations`）；W186 / CS-188 ADR-0019 细化 `prove` 构建证据归属（声明端口包时复用 `gate_build_test`）与 `proof@1` `build` 字段；W187 / CS-193 `prove` 命令实现（`model/proof.mbt` + `cmd_prove`；`obligations` 增 `BuildEvidence`/第 13 条 `build` 义务）；W188 / CS-194 `setup` 命令实现（`setup.mbt` + `cmd_setup`）；W192 / ADR-0020 `app record`/`app replay` 边界与最小切片（session@1 + 动作 `entry` 字段）；W210 / CS-199 `app replay` 实现；W217 / CS-206 `app record` 实现；W221 / CS-210 `go` 实现（`commands_go.mbt` + `go_runner.mbt`）；保留命令清零 |
| `core/model/run` | 完成（无 IO 依赖） | `run_unit`：读 manifest/recording/observed/known-diffs → `evaluate`；缺 observed → `NotFound`（退出码 2）；`target?` 选择 `manifest.recordings[T]` + `observed.<T>.jsonl`（MF-15/CS-22）；`validate_recording_lines` 以文件路径标注行解析错误（W144 / CS-149）；W154 / CS-159 增 `stage_hook?` 透传（compare/judge 阶段事件）；W213 / CS-202 调用 `validate_session_if_present` 校验会话证据 |
| `core/model/cli_args` | 完成（纯解析） | 子命令与 `--flag value` 解析；空 argv/未知子命令 → `Usage`（退出码 2）；W161 / CS-166 命令元数据表 `command_specs()` 单源（flags+帮助行）、`Command::all()`；help 覆盖全部白名单/命令由 `cli_args_test` 守卫；W162 / CS-167 选项类型表 `flag_specs()`（bool/value）+ `flag_kind_name`，`parse_args` 按类型解析并拒绝取值缺失；W181 / CS-186 `is_reserved_command` 识别保留命令并报"未实现的子命令"（仍 `Usage` 2）；W185 / CS-192 新增 `Command::Obligations`（白名单 dir/root/json/target/strict；从 `is_reserved_command` 移除）；W187 / CS-193 新增 `Command::Prove`（白名单 dir/root/json/target/port/strict/float-tolerance/accept-known-diffs/report；保留列表只剩 3 个）；W188 / CS-194 新增 `Command::Setup`（白名单 dir/root/entry/target/force/json；保留列表只剩 `go`/`app *`） |
| `core/model/fuzz` | 完成 | `build_fuzz_plan`：录制 → 计划（`kind=argv` RF-32、`kind=http` RF-46/47、`kind=stateful` RF-48/49；W18/W29/W98–W100 6 变体）；执行侧由内建 `replay --plan` / `fuzz --original/--port` 承担（CI 已端到端验证） |
| `core/model/mutation` | 完成 | 确定性变异（6 变体：`variant % 6`，W98 / W99 / W100；供 fuzz 使用）与观测变异（`observed_mutants`，供 mutate 命令，IP-25 / CS-41） |
| `core/model/projections` | 完成（M2 范围） | JUnit（IO-02/03）、TAP 14（IO-03）、SARIF 2.1.0（IO-04）、CTRF |
| `core/model/hardcode` | 完成 | VR-19：字面量提取（≥8 字符）、命中计数、命中明细（`HardcodeHit`）、≥3 判疑似、短串不误报 |
| `core/model/pipeline` | 完成（M1 范围） | 端到端纯函数；VR-31 一致性、VR-30 `kind=build`、VR-02 `loosened[crlf]`、VR-05 排序、VR-28 `skipped`（剔除对应 missing）、VR-17 `fallback`、VR-19 疑似硬编码 → fail + `warnings[]`；W154 / CS-159 `evaluate` 增 `stage_hook?`（compare/judge begin/end 事件） |

> 已实现：纯函数层全部模块（含 manifest / known-diffs / unit 编排 / JUnit 投影 / report）。
> 部分实现：`bridge` 的 **class→struct 生成**已落地（BG-15：`pub struct <Class>(Json)` + 构造器/方法桩，见 `bridge.mbt`/`bridge_test.mbt`）；**`.mbti` 接口入口已实现**（W93 / CS-98 `--entry <pkg.generated.mbti>`、W108 / CS-113 `--ir <file.mbti>` 走 `extract_ir_from_mbti`，BI-20：顶层 `pub fn` 与 `Type::method`、类型映射与 `untyped` 登记，manifest `bridge.lang="mbti"`）。仍属文本级提取（无宿主 IR/类型检查器，ADR-0006 的完全体未落地）；录制模式仍按 action id 造桩，`--target T` 在 manifest 含 T 时选 `recordings[T]`（W128 / CS-133），`--json` 输出 `bridge@1`（W131 / CS-136）。
> **已端到端可用**：`moon run --target native cmd/moonbit-anything -- diff hello --dir examples/hello`。
> 已达成：参数解析、报告投影、判定链、unit 编排、内存文件系统下的端到端。`mooniface` 的**命令执行**部分随 CLI 一起落地，纯解析已实现。

## 2. 数据流（一次 gate）

```
manifest.json ──┐
                ├─> harness.replay(输入集) ──> observed[]
recording.jsonl ┘                                   │
                                                    ▼
                                    compare.normalize(observed, expected)
                                                    │
                              ┌─────────────────────┼──────────────────┐
                              ▼                     ▼                  ▼
                        build/test 结果       diff 列表          覆盖率/置信度
                              └─────────────────────┴──────────────────┘
                                                    ▼
                                              verdict + not_proven
```

## 3. 产物布局

```
.mbt-anything/
├── units/
│   └── <unit>/
│       ├── manifest.json        # 单元元数据、target、入口、输入集来源
│       ├── recording.jsonl      # 录制的行为（格式见 03-spec）
│       ├── known-diffs.jsonl    # 人工复核过的差异
│       └── cases/               # 可选：保存的输入（合成数据）
└── cache/
    └── <toolchain-version>/     # 绑定/回放驱动的构建缓存（版本变化即失效）
```

## 4. 关键设计决定

| 决定 | 理由 |
| --- | --- |
| 录制与端口**分开存储**（不混进源仓库） | 录制可能含敏感样例；`--save-cases` 需显式安全闸 |
| 录制**绑定 target** | 规避跨后端语义差异造成的假阳性（R-03） |
| 归一化管线**固定顺序**且可关闭 | 可解释性优先于"通过率" |
| 差分结论**必须**带 `not_proven` | 对齐 rust-anything 的置信度约定，防止"通过即安全"的误解 |
| 绑定产物不入库、按工具链版本缓存 | ABI 不保证（R-02） |

## 5. 不引入的东西

- 不引入 Node/Python 作为工具运行时依赖（仅作为被测程序的运行时）
- 不引入数据库；状态全在文件系统
- 不引入网络服务端（除代理录制所需的本地监听）
- 不用 LLVM 后端（不支持 FFI，见 S-05）

## 6. 待验证 / 已知空白

- [x] 端口包内 `moon test` 的超时/资源上限与并行构建的交互（W234 / CS-220 / S-61）：`main.mbt` `gate_build_test` 对 `moon build --target T --release` 与 `moon test --target T` 各设固定 `timeout_ms = 300000`（两次命令分别计时，非总预算），无 CPU/内存等资源上限；单次 gate 内顺序执行、不做并行构建；scratch 探针：热 `_build` 下两个并发 `moon test --target native` 均 exit 0（1 passed），冷 `_build` 下两个并发阻塞于 `_build/.moon-lock`（约 2 分钟无输出，终止后单跑 exit 0）→ 同一端口目录的并发 gate/构建需外部串行化；跨平台锁语义仍未验证
- [x] wasm-gc 产物构建与工具链执行（W231 探针）：`moon build --target wasm-gc --release` 产出 `_build/wasm-gc/release/build/wasmprobe.wasm`（exit 0）；`moon run --target wasm-gc .` exit 0 输出 `wasm-gc-ok`
- [x] wasm-gc 产物在 Node 宿主直接加载与启动开销（W232 / CS-218 / S-55）：`WebAssembly.Module` imports=`spectest.print_char`、exports=`_start`；以 `print_char` 桩实例化并调用 `_start` 输出 `wasm-gc-ok`；357 B 探针模块编译 0.286 ms、实例化+启动 0.013 ms（100 次均值，Node 24.18.0）；wasmtime 与大模块开销仍未验证
- [x] `async` 在 Windows 上 OpenSSL 依赖的分发方式（W233 / CS-219 / S-56）：不依赖 OpenSSL——`core/async/tls/openssl.mbt` 均 `#cfg(not(platform="windows"))`；Windows 走系统 Schannel（`schannel.mbt` 的 `extern "C" moonbit_rt_schannel_*`，工具链运行时提供）；wasm 走 `tls.wasm.mbt`
- [x] 大录制（>10k 用例）性能回归测试（W231 / CS-217）：`perf_large_test.mbt` 10000 条动作解析+比对+裁决 < 30s；整测试套件实测 js 3.6s / native 5.7s（流式处理仍未实现，当前为全量内存处理）
