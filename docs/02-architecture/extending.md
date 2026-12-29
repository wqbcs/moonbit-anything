# 扩展指南（Extending）

> 状态：Approved · 2026-12-25
> 关联：`architecture.md`、`project-layout.md`、`../01-product/cli-surface.md`、`../03-spec/`、`../04-process/traceability.md`

## 0. 目标与原则

最终目标与 rust-anything 对齐：把任意可录制行为的项目**可验证地**移植到 MoonBit（`record → port → replay → diff → gate` 闭环）。因此每个扩展点都按"未来会有更多命令 / 语言 / 动作种类 / 后端 / schema"设计：

1. **文档先行**：先写规格（PRD/CS/RF/DR/ER…），再改代码。
2. **单一来源**：命令/选项元数据集中在 `cli_args.mbt` 的 `command_specs()`（W161 / CS-166）与 `flag_specs()`（W162 / CS-167）；版本号集中在 `model/version.mbt` 的 `mbt_any_version()`；公共路径/目标解析在 model 纯函数 `resolved_unit_dir` / `default_unit_recording_paths` / `unit_recording_paths`（W164 / CS-169），`cmd/moonbit-anything/support.mbt` 的 `resolve_dir_for` / `resolve_unit_paths` / `optional_single_target` 只是薄包装（错误转 CLI 退出）；诊断/轨迹/进度助手集中在 `cmd/moonbit-anything/observability.mbt`（W163 / CS-168）；命令头解析用 `support.mbt` 的 `UnitContext`（`unit_context(parsed)` / `ctx.with_target(parsed, command)`，W170 / CS-175）；命令实现按类别放 `cmd/moonbit-anything/commands_*.mbt`（W164：`commands_utility.mbt`；W165：`commands_evidence.mbt`；W166：`commands_quality.mbt`；W167：`commands_runtime.mbt`；W168：`commands_record.mbt`；W169：`commands_diff.mbt`；W210：`commands_app.mbt`）；新命令一律复用而非复制。
3. **白名单 fail-fast**：未实现选项绝不静默忽略（CS-17 / ER-14）。
4. **编译期穷尽与封闭集**：枚举 match 必须穷尽；新增封闭集成员必须同步所有 match 点与测试。
5. **schema 版本化**：`@1` 只增不改；破坏性变化走新版本 + ADR + `compatibility-and-versioning.md`。
6. **诚实边界**：未验证/未实现写"未验证"或进 `not_proven`，不写成事实。

## 1. 新增子命令

检查单：

1. **规格**：`cli-surface.md` §2 小节 + CS 行（选项/退出码/输出/schema）；影响判定/录制时同步更新 `03-spec/`。
2. **枚举**：`cli_args.mbt` 的 `Command`、`Command::to_string`、`Command::parse`。
3. **元数据**：`command_specs()` 加一项（flags 白名单 + 帮助行）——`allowed_flag_names`/`Command::all`/`help_text` 自动生效；`cli_args_test` 的 help 覆盖守卫会检查每个 flag 出现在 `help_text` 中。
4. **分派**：`cmd/moonbit-anything/main.mbt` 只保留 `if command == ... { cmd_xxx(parsed) }` 一行分发；命令头统一用 `support.mbt` 的 `unit_context(parsed)` + `ctx.with_target(parsed, command)`（unit/dir/fs/target，自动回填 `g_error_mode`）；命令实现放 `commands_*.mbt`（按类别分文件；现有 `commands_utility.mbt` 含 `cmd_info`/`cmd_selftest`/`cmd_trace`/`cmd_inputs`/`cmd_doctor`/`cmd_scan`/`cmd_setup`；`commands_evidence.mbt` 含 `cmd_coverage`/`cmd_obligations`/`cmd_prove`/`cmd_confidence`/`cmd_next`/`cmd_drift`，统一签名为 `(parsed, path_roots)`；`commands_quality.mbt` 含 `cmd_contract`/`cmd_reduce`/`cmd_mutate`/`cmd_bench`；`commands_runtime.mbt` 含 `cmd_bridge`/`cmd_fuzz`/`cmd_replay`；`commands_record.mbt` 含 `cmd_record`；`commands_diff.mbt` 含 `cmd_diff_gate`（diff/gate 共享，命令名取自 `parsed.command()`）；`commands_app.mbt` 含 `cmd_app`（`app record`/`app replay`，W210/W217）；`commands_go.mbt` 含 `cmd_go`（`go` 编排，W221）），函数签名 `fn cmd_xxx(parsed : @model.ParsedArgs) -> Unit`（需 `detect_path_roots()` 的命令加 `path_roots : @model.PathRoots`），结束时 `exit_with(code)`；优先复用：
   - 路径/目标：`support.mbt` 的 `resolve_dir_for`、`resolve_unit_paths(fs, dir, unit, target_opt)`、`optional_single_target`
   - 错误：`die_engine*` + `context_file_line`（ER-08 白名单 context）
   - 诊断：`observability.mbt` 的 `diagnose_begin` / `write_diagnostics_success` / `write_diagnostics_on_error`（`--diagnose`）
   - 轨迹：`trace_lines`（`--trace`，经 `timings?` 逐动作耗时）
   - 进度：`observability.mbt` 的 `progress_begin` / `progress_end`（`-v/--verbose`）
   - 版本：`@model.mbt_any_version()`
5. **测试**：`cli_args_test`（白名单/非法选项）+ 逻辑单测放 `src/core/model`（`_test.mbt`）。注意 main 包（executable）只生成黑盒测试，私有 `cmd_*`/助手不可测：凡需断言的规则先提取为 model 纯函数（W164 先例：`resolved_unit_dir`/`unit_recording_paths`）；CI 增加端到端断言。
6. **文档/追踪**：`traceability.md` W 行、`status-audit.md` §6、`improvement-plan.md` IP + §7、`README.md` 测试数、`milestones.md` 状态（如适用）。
7. **校验**：`moon fmt`、`moon check --target js/native --deny-warn`、`moon test --target js/native`、`trace --root . --check`。

> 预留命令：当前已全部实现（`setup`/`obligations`/`prove`/`app record`/`app replay`/`go`）；无保留命令。实现前规格草案保留在 `cli-surface.md` §3.1 与本文 §7 作为设计记录（解除条件见 CS-186）。

## 2. 新增 / 扩展选项

- **值形式**：布尔（`"true"`）或取值（下一 token 作为值）；类型登记在 `flag_specs()`（W162 / CS-167）。布尔选项不吞后续位置参数（`diff --strict hello` 可正确解析 unit）；取值选项缺值或下一 token 以 `--` 开头 → `Usage` 2（`选项 --<name> 需要取值`）。短选项只允许显式别名（见 `parse_args` 对 `-v` 的处理）。
- **集中登记**：新选项必须同时登记 `command_specs()` 的对应命令 `flags`（以及必要时 `global_flag_names()`）与 `flag_specs()` 的布尔/取值类型（测试会检查所有白名单/全局选项均有类型）。
- **帮助**：在对应帮助行或通用选项区写出该选项（`help_text` 测试会检查 `--<flag>` 出现）。
- **解析与 fail-fast**：非法值在 main 用 `die(2, ...)` 或 `@model.resolve_*`（如 `resolve_float_tolerance` / `resolve_max_report` / `resolve_accepted_count` / `model/numeric_options.mbt` 的 `resolve_timeout`/`resolve_budget`/`resolve_repeat`/`resolve_per_input`，W182 / CS-189；`fuzz_options.mbt`/`replay_options.mbt` 的 `resolve_fuzz_options`/`resolve_replay_options`/`validate_replay_trace`，W183 / CS-190；`command_options.mbt` 的 `resolve_reduce_options`/`resolve_bench_options`/`resolve_drift_options`/`resolve_inputs_options`，W184 / CS-191）。
- **跨命令透传**：涉及比较/探测语义的选项（`--target`、`--strict`、`--float-tolerance`、`--trace`、`--diagnose`、`--verbose`）必须逐个命令审计是否有意义并接线；无意义的命令不要加入白名单（fail-fast）。
- **与 `--target all` 的互斥/限制**（如投影、`--diagnose`、`--trace`、`--replay`）在 main 的 target 解析处显式校验并写 Usage 消息。
- **测试**：`cli_args_test` 正反例（白名单通过 / 其它命令拒绝并含选项名）+ CI 行为断言。

## 3. 新增动作种类 / 输入种类

当前动作 `t`：`call`、`ctor`、`method`（stateful）、`http`；输入集 kind 同集合；封闭集见 `model/action_kind.mbt` 的 `ActionKind`（W171 / CS-176）。新增种类（例如未来 websocket 或文件系统会话）需同时覆盖七件事：

1. **解析与校验**：`action.mbt` / `http_replay.mbt` / `stateful_plan.mbt` / `input_set.mbt` / `input_seed.mbt`（闭合集与错误带行号）。
2. **比较**：`compare.mbt` / `compare_json.mbt` / `diff_kind.mbt`（差异归类，保持 VR-04 封闭集）。
3. **回放**：`harness/replay.mbt`（native）与 `replay_js.mbt`（js 桩）——签名保持对称。
4. **录制**：`record.mbt`（observed → recording，占位符/行号/多 target）。
5. **变异/归约**：`fuzz.mbt` / `mutation.mbt` / `reduction*.mbt`（至少显式拒绝或给出配方，不得静默生成无效变体）。
6. **契约/诊断/轨迹**：`contract.mbt`（保护文件范围）、`diagnostics.mbt`、`action_trace.mbt`。
7. **文档/测试/样例**：`recording-format.md`（RF）、`driver-contract.md`（DR）、`verdict-rules.md`（VR）、示例 + CI。

> 已落地（W171 / CS-176）：`ActionKind` 枚举收敛 `action.mbt`/`replay.mbt`/`fuzz.mbt` 的核心分发；W172 / CS-177 完成其余 action/op 字符串比较迁移（action/bridge/replay/http_replay/stateful_plan/stateful_reduction/input_set/input_seed/fuzz）；W174 / CS-179 已建录制类型 `RecordingKind`（`recording_kind.mbt`，`plan_next_steps(kind? : RecordingKind)`）；W175 / CS-180 已建输入集 kind `InputKind`（`input_kind.mbt`）；三类封闭集（ActionKind/RecordingKind/InputKind）均已枚举化；新增种类前先评估是否可复用现有 `call` 的 argv/stdin/env 抽象。

## 4. 新增 `@1` schema / JSON 字段

- 只增不改（`compatibility-and-versioning.md` VC-*）；新 schema 名 `moonbit-anything/<name>@1`。
- 在 `cli-surface.md` §5 schema 索引表登记；对应 `model/<name>.mbt` 构造 + 字段测试；`--json` 只输出单一 JSON 文档（ER-09/ER-15）。
- 错误路径保持 ER-07/ER-08（仅白名单 context 键：`file`/`line`/`case_id`/`command`）。
- 涉及判定字段必须同步 `report@1` 与各投影（JUnit/TAP/SARIF/CTRF）与 `mark_experimental`。

## 5. 新增规则 / 测试 / 文档

- 规则 ID 前缀由 `model/trace.mbt` 白名单约束；新前缀需先更新该白名单 + 本文档/规格表。
- 每条新规则在规格表定义并在 `traceability.md` 登记测试/CI 证据；`trace --check` 必须全零（dangling_rules / dangling_test_files / docs 清单）。
- 新增文档必须有状态行并在 `docs/INDEX.md` 登记。

## 6. 新增目标后端 / 绑定语言 / 平台能力

- **现状（ADR-0018，W173 复核）**：平台 IO 以 `#cfg(target="native"/"js")` 的 `platform_native.mbt` / `platform_js.mbt` 与 `cmd`/`harness` 内 `#cfg` 分支落地（`src`+`cmd` 共 121 处，预算只减不增；业务纯函数不得新增）；`virtual` 平台包尚未迁移且未在本仓库实测（未验证）。
- 因此新增第三后端（wasm-gc / llvm）或 fake 测试替身前必须先做 `virtual` spike 并另立 ADR（见 ADR-0018 触发条件）；日常新增平台能力必须同签名成对（native/js）并附测试或跨后端 CI。
- **绑定语言/前端**：`ir_extract.mbt`（JS/TS 文本级）与 `mbti_extract.mbt`（MoonBit 接口）是独立提取器；新增源语言应新增独立提取器包/模块并走 `bridge` 的 IR 规则（BI-*），不要往 CLI 大分支里堆语言判断。
- **录制/回放适配**：新增运行时（如自定义协议）应作为 `harness` 的适配分支 + `proc_capture` 复用，保持"录制格式与执行器解耦"。

## 7. 面向"全项目转换"的扩展空间（与 rust-anything 对齐）

- 价值闭环不变：可信裁决 > 真跨语言 > 语言原生 > 本地优先；新能力不得削弱 `not_proven`/证据诚实。
- 预留能力族（`obligations` 已在 W185 / CS-192、`prove` 已在 W187 / CS-193、`setup` 已在 W188 / CS-194 实现，见 `cli-surface.md` §2；其余实现前规格草案与退出码见 §3.1，W181 / CS-186…CS-188，当前调用仍返回 `Usage` 2）：
  - `setup`：**已实现（W188 / CS-194）**——在已存在目录生成最小 `manifest.json` 骨架（`setup_manifest_text`），不构建、不回放、不给裁决（`commands_utility.mbt` `cmd_setup`；平台层无 mkdir）。
  - `go`：编排入口 `record →（可选 bridge）→ gate`；任一步非零即停并透传退出码；最终裁决只来自 `gate`，禁止自造 pass；W220 / CS-209 落实现前规格；W221 / CS-210 已实现（`commands_go.mbt` + `go_runner.mbt`：仅 native；同 CLI 二进制顺序调用；`go@1` 报告；保留命令清零）。
  - `app record` / `app replay`：整应用（多入口/多进程/多文件）会话级录制与回放；在现有 `recording.jsonl`/`observed.jsonl` 与 `harness` 回放器上扩展会话级元数据（需新 ADR 与 RF/DR 扩展）；平台能力遵守 ADR-0018（业务纯函数不得新增 `#cfg`）；范围与最小切片见 ADR-0020（session@1 清单 + 动作行可选 `entry`；不做系统调用追踪/GUI/远程）；W193 已备 `model/session.mbt`（RF-54/55 解析与 entry 校验）；DR-33…DR-35（W194 规格先行）定会话级回放编排/观测/错误映射；W209 / CS-198 落 `app replay` 实现前规格（单入口回放复用 `session_replay_inputs` + native 回放器 + `session_merge_observed`）；W210 / CS-199 已实现 `app replay`；W217 / CS-206 已实现 `app record`（`commands_app.mbt` `cmd_app_record`：session 校验 + `record_from_observed` 保留 entry + recording/manifest/contract）；`app *` 不再保留（仅 `go` 保留）。
  - `obligations`：**已实现（W185 / CS-192）**——从已有证据产物枚举 12 条行为义务（只读；`status` 封闭集 `proven`/`unproven`/`excluded`；无证据不得 `proven`，CS-187；`commands_evidence.mbt` `cmd_obligations`）。
  - `prove`：**已实现（W187 / CS-193 / ADR-0019）**——汇总 `gate` 同源评估 + 契约 + fuzz + `obligations`（含 `build` 义务）合成证明结论；缺任一硬条件必须 `not_proven`/`fail`（CS-188）；声明端口包时复用 `gate_build_test`，否则固定 `not_proven`；不回放端口程序、不发网络（`commands_evidence.mbt` `cmd_prove`）。
  - 共同纪律：沿用 `not_proven` 四维度与证据诚实（VR-26）；实现仍走 §1 检查单（model 纯函数 + `commands_*.mbt` + `command_specs()`/`flag_specs()` 单源 + `--json` 的 `@1` schema）；解除保留列表须先写实现规格后改代码（CS-186）。
- 其它预留：多文件/整应用录制；更多输入维度；多目标语言（ADR-0002 目前限定 MoonBit，变更须新 ADR）；远程/增量回放（需新 ADR）。
- 架构预留：命令元数据表（已完成 W161）→ 按命令拆分 main 文件（W164 起：`commands_utility.mbt` 承载 6 个只读/工具命令；W165：`commands_evidence.mbt` 承载 coverage/confidence/next/drift；W166：`commands_quality.mbt` 承载 contract/reduce/mutate/bench；W167：`commands_runtime.mbt` 承载 bridge/fuzz/replay；W168：`commands_record.mbt` 承载 record；W169：`commands_diff.mbt` 承载 diff/gate；全部 20 个子命令实现已迁出 main；W170：`UnitContext` 收敛 10 个命令的命令头解析；main 仅保留启动/分派与共享助手）→ 动作种类 `ActionKind`（W171–W172）、录制类型 `RecordingKind`（W174）、输入集 kind `InputKind`（W175）三类封闭集均已枚举化 → 平台抽象（再做多后端前必须完成，见 ADR-0018）→ 预留能力族实现前规格草案（W181 / CS-186：`setup`/`go`/`app`/`obligations`/`prove` 的形态/输入/输出/退出码与接口草案，见 `cli-surface.md` §3.1 与本文 §7）→ `obligations` 激活（W185 / CS-192，预留族首个命令实现，CS-186 解除流程）→ `prove` 激活（W187 / CS-193 / ADR-0019：构建证据归属与证明汇总裁决）→ `setup` 激活（W188 / CS-194）。
