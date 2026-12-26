# 追踪矩阵（规格 ↔ 测试 ↔ 代码）

> 状态：Approved · 2026-12-22 · 落实 `ddr.md` G2/G3 的"1:1 可查"
> 现状（2026-12-25）：M0–M2 已完成、M3 进行中；§3.1 是代码↔规格对照，§3 覆盖统计为手工基线（代码变动后需重算）；`trace --root .` 提供自动静态核对（CS-27）。每合并一个 PR 必须补行。

## 1. 列定义

| 列 | 含义 | 例 |
| --- | --- | --- |
| `ID` | 规格条目编号（RF-/VR-/MF-/BI-/HA-/ER-/VC-/PM-/BR-/PL-/TS-/IO-/JS-/IX-） | `VR-14` |
| `测试` | 测试文件:测试名 | `src/core/judge/judge_test.mbt:fail_on_missing` |
| `target` | 实际执行的 target | `native` / `js` / `both` |
| `门禁` | 是否阻断合并 | `是` / `否` |
| `绿于` | 最近一次通过的 commit 短哈希 | `a1b2c3d` |
| `备注` | 降级/豁免原因 | `Windows 实验平台跳过` |

## 2. 登记规则

| 规则 | 内容 |
| --- | --- |
| TR-01 | 新增一条规格（RF/VR/MF/BI/HA/ER/VC/PM）必须在**同一个 PR** 内登记一行 |
| TR-02 | 规格条目没有测试时，`测试` 列写 `TODO`，并且该条不得标 `门禁=是` |
| TR-03 | 测试被删除/改名时，必须同步本表，否则视为破坏追踪 |
| TR-04 | `绿于` 由 CI 自动回填（M1 起用脚本），人工不得手填 |
| TR-05 | 里程碑验收时统计：`TODO` 数量必须为 0（对声明为 S 的平台） |

## 3. 覆盖统计（M1 起自动生成）

| 前缀 | 条目数 | 已测 | TODO |
| --- | --- | --- | --- |
| RF | 33 | 13 | 20 |
| VR | 34 | 30 | 4 |
| MF | 14 | 6 | 8 |
| BI | 19 | 0 | 19 |
| HA | 21 | 0 | 21 |
| ER | 13 | 3 | 10 |
| VC | 11 | 0 | 11 |
| PM | 5 | 0 | 5 |
| BR | 14 | 0 | 14 |
| PL | 22 | 0 | 22 |
| TS | 12 | 0 | 12 |
| IO | 9 | 0 | 9 |

> 数字由脚本统计（M1 实现 `tools/trace.py`），此处为 **2026-12-22 手工基线**（S-30 脚手架）。

## 3.1 已实现清单（代码 ↔ 规格）

| 文件 | 覆盖的规格条目 | 测试 |
| --- | --- | --- |
| `src/core/model/normalize.mbt` | VR-01 的 1/2/3/4/5/6 步、RF-33 | `normalize_test.mbt` 8 个 |
| `compare.normalize_headers` | VR-01 第 8 步：易变 HTTP 头不参与比对 | `compare_test.mbt` +2 |
| `src/core/model/counts.mbt` | VR-31（`cases = matched + diff + skipped`、`fallback ≤ matched`） | `counts_test.mbt` 2 个 |
| `src/core/model/error.mbt` | ER-01/ER-02/ER-04/ER-09（错误封闭集、退出码表、消息前缀） | `error_test.mbt` 3 个 |
| `src/core/model/diff_kind.mbt` | VR-04（封闭集与解析拒绝）、VR-14（硬失败集合） | `diff_kind_test.mbt` 3 个 |
| `src/core/model/recording_header.mbt` | RF-06/RF-07/RF-08（必填字段、target 取值、clock 与 time 声明） | `recording_header_test.mbt` 6 个 |
| `src/core/model/action.mbt` | RF-03（**部分**）、RF-05（空行非法）、RF-28（handle 建立与引用）、RF-10（id 形式/唯一/递增）、RF-11（未知 t）、RF-12（expect 必填） | `action_test.mbt` 6 个 |
| `src/core/model/compare_json.mbt` | `body-field` 的字段路径定位（`$.a[0].b`）、缺失/多余键、数组长度 | `compare_json_test.mbt` 6 个 |
| `src/core/model/sentinel.mbt` | RF-30（五种哨兵识别 + native 限制）、VR-22（undefined≠null）、VR-23（NaN/±inf） | `sentinel_test.mbt` 5 个 |
| `src/core/model/not_proven.mbt` | VR-26（四维度必出）、VR-27（无法计算要写原因） | `not_proven_test.mbt` 3 个 |
| `src/core/model/number_eq.mbt` | VR-23（-0/0、NaN、1e-9 相对误差、严格模式） | `number_eq_test.mbt` 4 个 |
| `src/core/model/verdict.mbt` | VR-13（无未豁免差异 + build/test）、VR-14（硬失败）、VR-18（格式失败优先）、VR-29（多 target 取最差） | `verdict_test.mbt` 5 个 |
| `src/core/model/compare.mbt` | `missing`/`extra` 判定、`body-field` 聚合、VR-25（禁止跨 target）、unit 一致性 | `compare_test.mbt` 6 个 |
| `src/core/model/action_id.mbt` | RF-10（数值序、忽略前导零、超长 id 安全） | `action_id_test.mbt` 3 个 |
| `src/core/model/exemption.mbt` | VR-09/10/11/14 | `exemption_test.mbt` 5 个 |
| `pipeline` 的豁免告警 | VR-12：`warnings[exemption-ratio]` + `not_proven` 置顶 | `pipeline_test.mbt` +1 |
| `src/core/model/judge.mbt` | 组装层：先豁免后裁决（VR-13/14/18 的实际执行路径）、豁免计数错误传播 | `judge_test.mbt` 5 个 |
| `src/core/model/report.mbt` | `report@1` 结构、`skipped_reasons` 结构化（CS-02）、VR-15 首行 | `report_test.mbt` 2 个 |
| `src/core/model/junit.mbt` | IO-02/IO-03/IO-05：failure 含 kind+path、`not_proven` 进 skipped、XML 转义 | `junit_test.mbt` 3 个 |
| 第 5 轮评审修复 | RF-06 schema 全文、RF-08 clock 类型、RF-12 expect 对象、RF-30 `$inf` ±1、VR-22/23 无穷与容差、VR-31 非负、VR-33 路径规则、重复 id/未知 t 入口校验、native 哨兵拒绝 | 分散在各 `*_test.mbt`（+14） |
| `src/core/model/analysis.mbt` | VR-26 的①③（**部分**：错误分支以 `expect.error` 为口径；仅 stdin，缺 argv/env；`files` 恒未校验） | `analysis_test.mbt` 3 个 |
| `src/core/model/pipeline.mbt` | 端到端纯函数；VR-31 一致性强制、VR-30 `kind=build`、VR-02 `loosened[crlf]`、VR-05 排序、VR-28 `skipped`、VR-17 `fallback` | `pipeline_test.mbt` 9 个 |
| `src/core/model/manifest.mbt` | MF-05…MF-10（schema、unit 一致性、targets↔recordings、watch_files、toolchain） | `manifest_test.mbt` 4 个 |
| `src/core/model/known_diffs.mbt` | VR-09/VR-11（条目结构、reviewer 必填、未知 kind 拒绝）、VR-28 skip 分流 | `known_diffs_test.mbt` 4 个 |
| `src/core/model/unit.mbt` | unit 级入口：manifest→target 校验（MF-11）→已知差异→`evaluate`；VR-10 入口强制（豁免必须显式接受） | `unit_test.mbt` 4 个 |
| `src/core/model/selftest.mbt` | VR-21：6 类造假全部可执行并被拒；`all_green` 要求全 `rejected` | `selftest_test.mbt` 4 个 |
| `src/core/model/hardcode.mbt` | VR-19：字面量提取（≥8 字符、去重、排除 MIME 噪音）、命中计数与明细、≥3 判疑似 | `hardcode_test.mbt` 6 个 |
| `src/core/model/mooniface.mbt` | VR-30/BR-13：构建输出判定与首条错误、测试汇总解析、无法识别默认失败 | `mooniface_test.mbt` 7 个 |
| `src/core/model/fixtures.mbt` | TS-13：真实 `moon` 输出夹具，作为解析器的 oracle | `fixtures_test.mbt` 4 个 |
| `src/core/model/projections.mbt` | IO-03/IO-04/IO-10/IO-11：TAP、SARIF、CTRF 投影，多行文本压行、CTRF pass 兜底 | `projections_test.mbt` 6 个 |
| `src/core/model/mutation.mbt` | VR-26 ④ 的前置件：确定性变异与批量生成 | `mutation_test.mbt` 3 个 |
| `src/core/model/cli_args.mbt` | CLI 参数解析：子命令、`--flag value`、空/未知 → Usage | `cli_args_test.mbt` 4 个 |
| `src/core/model/platform.mbt` | `FileSystem` 抽象与内存实现（C11 接口草案） | `run_test.mbt` 间接覆盖 |
| `src/core/model/run.mbt` | `run_unit` 端到端（内存文件系统）：pass/fail/missing-observed/尾斜杠 | `run_test.mbt` 4 个 |
| `src/core/model/platform_native.mbt` | FS-03/04/09：native 读写往返、缺失文件→Io、空文件→"" | `platform_native_test.mbt` 2 个（native only） |
| `src/core/model/platform_js.mbt` | FS-03/04/09：js 读真实文件、缺失文件→Io | `platform_js_test.mbt` 1 个（js only） |
| `cmd/moonbit-anything` | CLI 接线：退出码、`--dir`、`--json`、`not_proven` 首行 | `examples/hello`（0）与 `examples/hello-fail`（1）由 CI `cli-e2e` job 断言 |
| `src/core/harness/replay.mbt` + `src/core/model/replay.mbt`（原 `driver/driver.mjs`，已删） | DR-01…DR-31：one-shot 逐条 spawn / `--plan`（`parse_plan_items` + `observed_plan_line`；非 argv kind → 4）/ 有状态 JSON 行协议（含 DR-22 协议错位探测）/ HTTP（录制与计划共用 `replay_http_actions_native`）/ `write_replay_output`（DR-13） | `model/replay_test.mbt` + `harness/replay_test.mbt`；CI：`cli-e2e`、`fuzz loop`、`stateful`、早退、HTTP 六条链路 |
| `src/core/model/record.mbt` | RF-35…RF-38：observed → recording + manifest，复用 `parse_actions` 校验 | `record_test.mbt` 2 个 |
| `src/core/model/http_proxy.mbt` | RF-17/RF-18/RF-20/RF-31/RF-39…RF-44：URL `$PORT` 占位、代理目标解析、请求/响应头归一（hop-by-hop 丢弃、易变头保留）、body 哈希/明文/b64、http 动作渲染、`proxy_observed_text(clock~)`、`--save-cases`/`--synthetic` 与 `--target` 校验 | `http_proxy_test.mbt` 7 个 |
| `src/core/model/fuzz_report.mbt`（IP-18） | CS-29 / CS-09：fuzz 报告生成与校验（schema/unit/status↔mismatches 一致性）、`load_fuzz_summary`；`run_unit`/`evaluate_unit` 透传 `fuzz?`（mismatches>0 → fail + 真实 `not_proven` 行）；`contract` 纳入 fuzz.json | `fuzz_report_test.mbt` 4 个；CI `fuzz summary persists and feeds confidence/coverage` |
| CS-30 声明选项收口 | `selftest.run_only`、`bridge.resolve_bridge_lang`/`resolve_bridge_target` 与 `target~`（moon.mod preferred_target）、`record.validate_pin_clock` 与 `clock~`（pins.clock） | `selftest_test`/`bridge_test`/`record_test` 各 +1 则 + `cli_args_test` 更新；CLI 实测见 status-audit §6 |
| `src/core/model/info.mbt`（CS-31） | CS-10/CS-31：`offline_from_env`（MBT_ANY_OFFLINE）、`manifest_summary_json`（parse_manifest 校验 → `{unit,targets}`）、`info_json`（moon/mbt_any/node/targets_supported/manifest/offline） | `info_test.mbt` 3 则；CLI 实测见 status-audit §6 |
| `src/core/model/input_set.mbt`（CS-32） | RF-32 / CS-32：`input_set_to_plan_text`（`input-set@1` 校验 schema/unit/items/id 形态/仅 `kind=argv`/argv 字符串数组/cwd/env 类型；按 items 顺序重编号 `c0001…`，输出内建回放器 plan 文本；非法 → `InvalidFormat` 4） | `input_set_test.mbt` 2 则；CI `record --inputs drives entry from an input-set`；CLI 实测见 status-audit §6 |
| `src/core/model/http_replay.mbt` + `harness/replay_http_actions_native`（IP-20 / IP-21）/ `examples/http-crud/port/` | RF-31 / DR-26…DR-31 / CS-33 / CS-37：`recording_is_http`/`parse_http_actions`（仅 `t=http`，混合动作 → 4）、`plan_is_http`/`parse_http_plan_actions`（RF-46）、`http_replay_url`（仅 loopback `$PORT`）、`http_replay_body_json`（哈希/明文/b64 镜像 RF-18）、`observed_http_line_json`；请求体哈希形态不可重放（`unreplayable-body`）；`replay_http_actions_native`（`PORT` 注入启动端口、TCP 就绪探测、逐条重放、响应头 RF-42 归一、日志排空）；录制驱动与计划驱动两个入口；MoonBit HTTP 样例端口读 `PORT` | `http_replay_test.mbt` 5 则（含 HTTP 差异归类：http-status/http-header/body-field）+ `harness/replay_test.mbt` 1 则（native；含计划回放；无 node 跳过）；CI `HTTP port replay`（`diff/gate --replay <port>` pass + 假端口 fail + `fuzz` HTTP passed/mismatches + 不监听入口 `port-exited`） |
| gate 消费 `fuzz.json`（W19 / W20 / CS-29 / VR-26④） | `main.mbt` gate/coverage/confidence 按评估 target 过滤 fuzz 证据（`FuzzSummary::for_target`；不同 target → 未跑），mismatches>0 → `verdict=fail`，passed → `not_proven` 第四维实况；`examples/http-crud` `--target native` + `manifest.port = examples/http-crud/port` | `fuzz_report_test.mbt`（run_unit fuzz 汇总 + target()/for_target）+ `pipeline_test.mbt`（VR-26④ fail/pass）；CLI 实测与 CI `HTTP port replay`（gate pass / mismatches fail + 无构建缺口行） |
| IP-18 性能基线警报 + CLI 失败路径 | `perf_test.mbt`：1000 条动作解析+比对+裁决 < 5s（`@async.now`，阈值仅防量级回归）；CI `CLI failure paths`：CS-17 选项 / 缺 unit / 缺 manifest io / 非法录制 invalid-format / fuzz 单侧与非法 `--per-input` / selftest 未知 tactic / info 缺 manifest | `perf_test.mbt` 1 个（js/native）；CI `CLI failure paths` 步骤 |
| `cmd/.../http_proxy_runner.mbt` + `examples/http-crud/client.mjs` | IP-13 显式代理捕获（native）：监听 127.0.0.1:0、`HTTP_PROXY` 运行入口、缓冲转发、`connection: close`、CONNECT → 501 失败、超时、哑连接唤醒收敛 | CI：`http-crud example (proxy capture)` 与 `record --http-proxy hashes bodies` |
| `analysis.coverage_json` | CS-07…CS-09：覆盖/置信度机器可读形态 | `analysis_test.mbt` +1；CLI `coverage`/`confidence` 由 CI smoke 覆盖 |
| CLI `--report-*` | 四路投影接线（JUnit/TAP/SARIF/CTRF） | CI `report projections` 步骤断言文件非空与退出码 1 |
| 性能基线 | 1,000 条动作 < 60s（实测 260/214 ms） | `status-audit.md` 记录复现方式；未进 CI（避免跑时抖动） |
| `src/core/model/secrets.mbt` | RF-23：PEM/sk-/AKIA/ghp_/hex≥40、词边界不误报 | `secrets_test.mbt` 6 个；CLI `scan` 实测 clean=0 / dirty=1 |
| `src/core/model/bridge.mbt` | BG-01…BG-18 / CS-36：两模式、桩必 raise、类型映射、untyped 报告、class→struct；录制模式仅支持 `call`（`t=http`/`ctor`/`method` → `InvalidFormat` 4） | `bridge_test.mbt` 9 个；CI 断言 `UNTYPED.md` 与生成物可编译 + `CLI failure paths`（bridge http-crud → 4） |
| `src/core/model/fuzz.mbt` | RF-32 / RF-45 / RF-46 / RF-47 / CS-35 / CS-37：录制 → input-set 计划（确定性变异、每 action N 变体）；`call`（argv/stdin）与 `http`（`http_plan_item` 配方：体加 x / 删末字符 / URL+`/__fuzz__` / `OPTIONS` 空体）两种录制；stateful 或 call+http 混合 → `InvalidFormat` 4 | `fuzz_test.mbt` 5 个；CI 断言计划文件非空 + HTTP fuzz passed + `CLI failure paths`（fuzz stateful → 4） |
| `replay --plan`（`parse_plan_items` / `observed_plan_line`） | DR-16…DR-19：计划执行、两侧比对、非法 id → `InvalidFormat`(4) | `replay_test.mbt` 1 则；CI `fuzz loop detects divergence`（期望退出码 1） |
| `analysis.FuzzSummary` | VR-26 ④ 文案（含零样本"无法计算"）与 fail 规则 | `analysis_test.mbt` 5 个、`pipeline_test.mbt` 14 个 |
| `compare_json` 增补 | VR-33（特殊字符键路径）、VR-34（浮点容差与 strict） | `compare_json_test.mbt` 2 个 |
| `cli_args.validate_flags` | CS-17 / ER-14 / CS-34（未实现选项 fail-fast，ADR-0011；ADR-0014：`record --from-tests` 已撤回、不在白名单） | `cli_args_test.mbt` 2 个（拒绝 11 例 + 白名单 10 例）；CLI 未接线选项 exit 2 实测 |
| `diff --strict` 接线 | VR-03 / VR-23 / VR-34 的 strict 模式（CLI 选项） | `compare_json_test` / `compare_test` / `number_eq_test` 已有 strict 断言；CLI 实测 `diff hello --strict` exit 0 |
| `version.mbt` + `version_probe.mbt` | CS-10 / BR-17 / ADR-0012：`parse_moon_version` / `parse_node_version` / `resolve_moon_version`；`info --json` 与 `toolchain.moon` 运行时真实探测 | `version_test.mbt` 4 则；CLI 实测 native/js `info --json` 输出 moon=0.1.20261207、node=24.18.0；`diff hello --json` 的 `toolchain.moon` 同名 |
| `paths.default_unit_dir` + `gate --report` | cli-surface §1（`--root`/`MBT_ANY_ROOT` 覆盖工作目录）、gate `--report <path>` | `paths_test.mbt` 1 则；CLI 实测 `diff hello --root .ci-root` 报 `.ci-root/.mbt-anything/units/hello/manifest.json`；`gate --report` 写出 461B `report@1` |
| `help_text` + `--help`/`-h`/`help` | CS-18 帮助输出（stdout、exit 0、不受 CS-17 限制） | `cli_args_test.mbt` 1 则（含全部命令与通用选项）；CLI 实测 `--help` / `diff --help` / `help` 均 exit 0 且 stdout 含用法 |
| 人读错误 stderr（ER-09） | `die` 不再写 stdout：native fd 2（`_write`/`write`）/ js `process.stderr` | CLI 实测 `diff hello --root .ci-root`：exit 3、stdout 为空、stderr 为 `moonbit-anything: 文件不存在: …` |
| `report.limit_report_diffs` + `resolve_max_report` | CS-19（`--max-report` 截断 diffs / `truncated` 字段） | `max_report_test.mbt` 2 则；CLI 实测 `diff --json --max-report 1` exit 0、`--max-report 0` exit 2（stderr）、`gate --max-report` exit 2 |
| `report.human_diff_lines` | cli-surface §2（人读输出每条差异：case_id/kind/path/expected/actual）+ CS-19 上限与省略提示 | `human_diff_test.mbt` 2 则；CLI 实测 `diff hello-fail` 输出 `diff case=c0001 kind=exit` + `path=$ expected=0 actual=1`，退出码 1 |
| `report.first_diff_location` + `diffs[].loc` | CS-12：`$.stdout`/`$.stderr` 文本首差异行列（1-based，UTF-16 column）写入 report@1 的 `loc`，人读明细追加 `loc=行:列`；exit/JSON path 不产出 loc | `loc_test.mbt` 2 则（含前缀、相同串、loc 字段存在/缺失） |
| `ir_extract.extract_ir` + `bridge --entry` | BI-01…BI-06 / ADR-0010：`--entry <ts/js>` 生成 bridge-ir@1（exports/classes/untyped、`parser=moonbit-text-extractor`）；旧 `bridge/extract-ir.mjs` 删除 | `ir_extract_test.mbt` 2 则；CLI 实测 `bridge text --entry examples/text/text.ts` 产出含 `slugify` 且参数为 `input : String` 的骨架；`untyped.ts` 产出 `UNTYPED.md`（含 arrow-params-untyped） |
| `replay.*`（one-shot + stateful + plan）+ `replay`/`diff/gate --replay` | DR-04/05/06/07/08/09/10/11/12（one-shot）、DR-16…DR-19（plan）、DR-20…DR-24（stateful JSON 行协议）、DR-13（`.tmp`+rename）；`FileSystem.with_override` 不写盘注入 observed | `replay_test.mbt` 6 则；CLI 实测 `replay examples/hello/recording.jsonl --entry port.js --out …` 写 1 action、stateful 写 3 actions（与 `observed.jsonl` 逐字相同）、`replay --plan` 双跑 fuzz 后 `diff` exit 1（`kind=stdout … loc=1:1`）；`diff hello --replay port.js` exit 0；`--timeout 0` exit 2；非 call/ctor/method 动作明确报错 |
| `error_report_json` + `--json` 错误形态 | ER-07/ER-08/ER-15：错误时 stdout 只出 report@1 错误对象（counts 全 0、not_proven、toolchain），stderr 空；context 仅保留 file/line/case_id/command | `error_report_test.mbt` 1 则；CLI 实测 `gate hello --target native --json` exit 4 → `invalid-format` 对象；`diff --json --max-report 0` exit 2 → `usage`；`coverage --json` 缺失→exit 3 `io`；`diff --json --bogus` 仍人读 stderr |
| `group_target_reports`/`verdict_of_report` + `gate --target <T\|all>` | VR-29/CS-22/MF-11/MF-15：分组报告 + 最差 verdict；按 target 读 `manifest.recordings[T]` 与 `observed.<T>.jsonl`；互斥校验 | `error_report_test.mbt` 1 则 + `run_test.mbt` 2 则；CLI 实测 `gate hello --target all` exit 0（分组人读/JSON）、multi 双 target `--target all --json` exit 1（js pass/native fail）、`--target native`（无录制）exit 4、`--target wasm-gc`/`--target all --replay`/`--target all --report-junit` exit 2 |
| `global_flag_names` + `--no-color` + `gate --target` 白名单 | CS-17/CS-22/cli-surface §1：`--no-color` 为全局保留选项（no-op）；gate 白名单含 `target` | `cli_args_test` 拒绝/白名单用例更新；CLI 实测 `diff hello --no-color` exit 0 |
| `report.field_diff_loc`（泛化）+ `context_lines_for_field`（IP-08） | CS-12 解禁（可解码字符串值 loc，非字符串不伪造）+ CS-25（人读 unified 上下文：`core/diff` Myers、context=2、≤ 3 块、120 字截断） | `context_test.mbt` 5 则 + `human_diff_test`/`loc_test` 更新；CLI 实测多行 stdout 与 http-crud body 差异的人读输出（`@@`、`-`/`+`、`loc=`），`--json` 无 context |
| `contract.sha256_hex`/`contract_text`/`verify_contract` + `contract` 子命令 + gate 校验（IP-11，ADR-0013） | CT-01…CT-07 / MF-17 / VR-21（tamper-record）/ VR-36 / CS-24：契约指纹、篡改/缺失命中、未签名 `not_proven`、`record` 自动签名、selftest 第 7 类 | `contract_test.mbt` 3 则 + `selftest_test.mbt` 2 则更新 + `error_test.mbt` 补 Contract；CLI 实测：示例 5 个单元 `contract --write`；`contract check` ok；`gate hello` 无未签名行且 pass；篡改录制 → `contract` 与 `gate` 均 exit 4（`--json` 为 `contract-mismatch` 错误对象）；删录制 → 「缺失文件」；未签名单元 → gate pass + 未签名行；`contract` 缺文件 → exit 2；`record` 自动写 contract.json；known-diffs 篡改命中；selftest 7 行全 rejected |
| `manifest.port` + `paths.resolve_port_dir` + `gate_runner`（IP-19） | MF-16 / CS-23 / VR-30 / VR-35：`--port` > manifest.port；`moon build --target T --release` → `moon test --target T`（300s）；`kind=build` 带 `$.build` 首条错误/摘要；未声明 → `not_proven` 缺口行；Toolchain 3 + `context.command` | `manifest_test` 1 则 + `paths_test` 1 则 + `run_test` 1 则；CLI 实测见 status-audit §6（good/broken/testfail/notests/missing-dir/js 后端） |
| `reduction.*` + `reduce` 子命令（IP-12 / IP-22） | RD-01…RD-11 / CS-26 / CS-38：首个分歧项扫描、`ReduceInput` 纯助手、`reduce_plan_text`（单 item c9999）、`expects_differ`、`reduction_json`（候选/确认/预算/steps）、ddmin + 独立确认 + 预算耗尽；HTTP 计划（RD-08…RD-11）见下一行 | `reduction_test.mbt` 3 则；CLI 实测：examples/fuzz 归约到 `argv=[] stdin="x"` confirmed、no-divergence、budget=1、用法错误、js 后端 Toolchain 3（见 status-audit §6） |
| `src/core/model/http_reduction.mbt` + `reduce_http_plan_divergence`（IP-22） | RD-08…RD-11 / CS-38：`HttpReduceRequest` 请求变换、`http_reduce_strip_fuzz_url`、`http_reduce_plan_text`（单 item `c9999`/`kind=http`）、`http_reduction_json`（`kind:"http"`）、`http_recording_request`；`reduce_runner.mbt` HTTP 归约（body ddmin → headers-drop → url-restore → method-restore → confirm）；`HttpReplayAction::from_id` | `http_reduction_test.mbt` 2 则；CI `HTTP port replay`（HTTP reduce：`kind:"http"`、`confirmed: true`、`body: ""`） |
| `src/core/model/next.mbt` + `next` 子命令（IP-23） | CS-39：`NextStep` / `plan_next_steps`（9 类建议、按证据确定性排序、`--port`/manifest.port 判断端口声明）/ `next_json`（`next@1`）；`cli_args` `Next` 白名单 dir/root/json/port；`main` 只读评估、fuzz 按 target 作用域、永不执行建议 | `next_test.mbt` 2 则 + `cli_args_test` 扩展；CLI 实测 `next hello --json`、`next http-crud`；CI `HTTP port replay`（`next@1` + `run-fuzz` + 无 `declare-port`） |
| `src/core/model/drift.mbt` + `drift` 子命令（IP-24） | CS-40：`drift_case_pairs`（按 case 去重保留首次 kind）、`drift_report_json`（`drift@1`）、`drift_summary_line`；`cli_args` `Drift` 白名单 dir/root/original/json/timeout；`main` 重放 `--original` → `diff_recordings`（退出 0/1、只读） | `drift_test.mbt` 1 则 + `cli_args_test` 扩展；CLI 实测 clean（hello/http-crud server-port.js）与 drifted（假服务 → 2）；CI `HTTP port replay`（drift clean + drifted） |
| `src/core/model/mutate.mbt` + `mutate` 子命令（IP-25） | CS-41：`observed_mutants`（exit/stdout/stderr/status/headers/body/ok/error + 固定顺序；`lex_less` 字典序选键；sha256/b64/ok bool），`mutation_report_json`（`mutation@1`）、`mutation_summary_line`；`cli_args` `Mutate` 白名单 dir/root/json；`main` 基线校验 + 字段/drop 变异 + `diff_recordings` 判 killed（退出 0/1） | `mutate_test.mbt` 2 则 + `cli_args_test` 扩展；CLI 实测 hello(4/4) / http-crud(8/8) / stateful(5/5) 全 killed；CI `HTTP port replay`（`baseline_ok: true` + `mutants: 8` + `survived: 0`） |
| `number_eq.resolve_float_tolerance` + 容差透传（IP-26） | CS-42 / VR-34：`numbers_equal(tolerance?)`（绝对值<1 绝对容差 / 否则相对容差）；`resolve_float_tolerance`（JSON 数字解析，非有限正数 → Usage 2）；`compare_json`/`compare_expect`/`diff_recordings`/`evaluate`/`evaluate_unit`/`run_unit` 透传 `tolerance?`（缺省 1e-9）；`cli_args` diff/gate 白名单；`main` 接线 | `number_eq_test.mbt` +1 则（含 diff_recordings 透传）；CLI 实测 `--float-tolerance 0/abc` → 2、`1e-9` gate pass；CI failure path + gate pass 步骤 |
| `trace.*` + `trace` 子命令（IP-15） | CS-27：规则定义/静态测试数统计、traceability 悬空规则与悬空测试文件检测（`...`/`*`/`?` 通配跳过）；文档清单自检（`trace_docs_inventory`：INDEX 覆盖 / 状态行 / INDEX 相对链接悬空；`--check` 阻断） | `trace_test.mbt` 5 则 + `cli_args_test` 1 则；CLI 实测 `trace --root .`（docs total=53 all zero）与 `--json`（CI 运行 `trace --check`） |
| `src/core/proc_capture/`（组件 C4 / IP-16） | RF-14/RF-15/DR-07/DR-12：`captured_stream_info` 纯函数（UTF-8 文本 / 非法 UTF-8 → b64 / 超限截断 + 原始字节数 / 多字节边界回退 3 字节）、`minimal_env`、native `run`（超时、临时 stdin 文件与清理、启动失败；js 报 spawn-failed）；CLI 的 replay/gate/version/record --http-proxy 共用 | `proc_capture_test.mbt` 4 则（js 3 + native 1） |
| `src/core/harness/`（组件 C1 / IP-16） | DR-04…DR-31：`replay_to_observed_native` / `replay_plan_native`（argv + HTTP 计划分流）/ `write_replay_output`（复用 C4；二进制经 `observed_call_line_json`/`observed_plan_line_json`）；DR-22 协议错位（`protocol-desync`）；HTTP（`replay_http_actions_native`，IP-20/IP-21）；js 报 Toolchain | `harness/replay_test.mbt`（stateful 多写一行 → protocol-desync；HTTP 回放/计划/unreplayable-body）+ `model/replay_test.mbt` + CI replay/gate/fuzz/stateful/HTTP |
| `analysis`（真实覆盖）+ VR-37 error 归类（IP-14） | VR-26 / VR-37 / VR-38 / CS-07…CS-09：`summarize_coverage` 真实 dimensions/surfaces；`analyze_coverage(observed~)` 的 error_covered 与 evidence；`valid_evidence`；`coverage_json`（coverage@1）；`error_diff_case_ids`；`compare_expect` 的 error/error-missing 优先归类 | `analysis_test` +5 则、`compare_test` +2 则；CLI 实测：`coverage hello --json`（schema/unit/target/observed/dims 0/1/surfaces exit+stdout/evidence 2/fuzz not run）、`confidence hello --json`（+verdict pass+not_proven）、临时单元 error 分支 1/2 与证据限制、无 observed → covered 0 且无 error-branch 证据、confidence `错误分支未覆盖 (1/2)` |
| `examples/js-semantics/port/main.mbt`（IP-27） | JS-01、JS-02、JS-03、JS-04、JS-05、JS-06、JS-07、JS-08、JS-09、JS-10、JS-11：JS 语义陷阱的 MoonBit native 端口（argv 协议、`js_number`/`json_number`/`js_object` 整数形键升序、`compare_code_units`、UTF-16 码元、`js_string_to_number`/`js_parse_int`、JS 值模型 ToPrimitive/`+`/`==`/`===`、`js_math_round`、`js_slice_units`、`js_to_upper` ß→SS） | `examples/js-semantics/port/port_wbtest.mbt` 8 则（白盒测试；主包不适用黑盒测试） |
| `examples/js-semantics/` 样例 + `port-wrong.js`（IP-27 / JS-12） | Node 原程序 oracle + `record --inputs` 录制 + `manifest.port` 声明；反例端口在键序/默认排序/UTF-16/ß 四处实现错 | `diff --replay <port>` pass（cases=10 matched=10）、`gate --replay` pass 且无构建缺口、`fuzz` passed、`diff --replay port-wrong.js` exit 1（4 diffs：c0003/c0004/c0005/c0010）；CI `js-semantics example` |
| `src/core/model/input_seed.mbt` + `inputs` 子命令（IP-28） | CS-43 / IX-01、IX-02、IX-03、IX-04、IX-05、IX-06、IX-07：种子 JSONL（数组/对象两形状）→ `input-set@1`（`i0001…`、`kind=argv`、字段透传、只含输入拒绝观测字段）；`seed_to_input_set` / `inputs_report_json`（`inputs@1`）；`cli_args` 新增 `Inputs`（白名单 `seed/unit/out/json`）+ 帮助；`main` 接线（缺必填 → Usage 2、格式错误 → InvalidFormat 4 不写输出、IO → 3） | `input_seed_test.mbt` 3 则 + `cli_args_test.mbt` 1 则；CI `from-tests example`；CLI 实测见 status-audit §6 |
| `model/stateful_reduction.mbt` + `reduce_runner.mbt`（stateful 归约）+ `main` reduce 分支（IP-30） | RD-12、RD-13、RD-14、RD-15、CS-45：stateful 归约输入/输出模型（顶层 `kind:"stateful"`）、重新编号候选计划 `c9990…`、args 变换/drop-item、`stateful_plan_diverges`、贪心删除 + 缩 args + 独立确认、无分歧/预算语义 | `stateful_reduction_test.mbt` 2 则；CI `stateful example`（reduce kind=stateful/confirmed/diverges/无分歧）与 `CLI failure paths`（非法 `--budget`/`--per-input` → 2） |
| `model/next.mbt`（kind 参数）+ `model/replay.mbt`（`recording_kind_of`）+ `main` next + CI stateful 闭环证据（IP-31） | CS-39 / CS-09 / CS-29 / CS-40 / CS-41：next 按录制类型给可执行模板（stateful → `--observed`、http → `--http-proxy`、call → `--inputs`）；CI 断言 stateful 的 gate 消费 fuzz.json（passed→pass / mismatches→fail）、next 无 `--inputs`、drift 0/1、mutate 5/5 killed | `next_test.mbt` +1 则（三类型模板 + `recording_kind_of`）；CI `stateful example` |
| `model/input_set.mbt`（stateful 输入集）+ `input_set_stateful_plan_text` + `record --inputs`（W37） | RF-32、RF-51、CS-32、DR-32：`input-set@1` 支持全 `kind=stateful` 项（op/class/handle/method/args 校验、重编号 `c0001…`）与 argv 项分流（混用/其它 kind → 4）；`record --inputs` 经单端口状态回放产出 observed → recording/manifest/contract | `input_set_test.mbt` +1 则；CI `stateful example`（record --inputs 状态录制 + replay/diff pass）与 `CLI failure paths`（混用 kind → 4） |
| `model/doctor.mbt` + `doctor` 子命令（IP-36） | CS-48：`doctor_checks`（moon 必需/node 可选/targets/env/cwd 必需）、`doctor_required_ok`、`doctor_json`（`doctor@1`）、`doctor_summary_lines`；`main` doctor 分支（读版本/env/cwd，人读与 `--json`，必需项失败 exit 1）；`cli_args` `Doctor` 白名单（json）+ 帮助 | `doctor_test.mbt` 2 则 + `cli_args_test` 扩展；CI `doctor smoke`（正常 exit 0 + `MBT_ANY_MOON_VERSION=unknown` exit 1）与 js 后端 doctor |
| `model/bench.mbt` + `bench` 子命令（IP-35） | CS-47：`bench_stats`（min/median 奇偶/空）、`bench_report_json`（`bench@1`：runs/min/median/ratio，原中位数 0 → null）、`bench_summary_line`；`main` bench 分支（两侧各回放 repeat 次计时、`matched`= 两侧 observed 一致、缺参/非法 repeat → 2、恒退出 0）；`cli_args` `Bench` 白名单 + 帮助 | `bench_test.mbt` 2 则 + `cli_args_test` 扩展；CI `bench smoke`（hello matched=true、fuzz matched=false）与 `CLI failure paths`（缺 --port/非法 repeat → 2） |
| `model/fuzz_report.mbt` + `main` gate/coverage/confidence/next/record/contract（IP-34） | CS-46 / CS-29 / CS-09 / CT-02 / CT-05：fuzz 双写 `fuzz.json` + `fuzz.<target>.json`；目标级读取优先（文件名/内容 target 不一致 → 4）、legacy 回退且要求 target 一致（不同 → 未跑）；契约签名/校验纳入两类 fuzz 证据 | `fuzz_report_test.mbt` +1 则（目标级/回退/不一致/文件列表）；CI `fuzz summary persists` 步骤（目标级文件、隔离、不一致 4、契约含 fuzz.js.json） |
| `model/reduction.mbt`（`expects_differ`）+ `model/stateful_reduction.mbt`（`stateful_plan_diverges`）+ `reduce_runner.mbt` + `main` fuzz/reduce/next/confidence（IP-33） | CS-42 / VR-34 / RD-04 / RD-14：`--float-tolerance` 透传到 fuzz 两侧观测比较、reduce 分歧判定（call/http/stateful 三 reducer 与首分歧扫描）、next/confidence 的 `run_unit` 评估；非法容差 → Usage 2 且不写 plan/reduction | `reduction_test.mbt` +1 则（容差透传）、`cli_args_test.mbt` 白名单扩展；CI `CLI failure paths`（fuzz/reduce/next/confidence 非法容差 → 2）与正例 |
| `examples/stateful/port-moonbit/`（IP-32）+ `driver-contract.md` DR-25 修订 | DR-20、DR-21、DR-22、DR-23、DR-24、DR-25、DR-32：MoonBit native 状态端口（JSON 行协议 ctor/method/add/stats 与错误分支；`PortState::handle_line` 纯函数 + `@stdio` 逐行交互）；原生可执行文件直接作 `--entry`（无需 JS 包装）；录制回放 `diff` pass（3/3）、Node 原程序 vs MoonBit 端口 `fuzz` passed（6 例）、`gate` pass | `examples/stateful/port-moonbit/port_wbtest.mbt` 2 则；CI `stateful example`（MoonBit 端口 replay/diff/fuzz/gate 断言） |
| `examples/from-tests/` 样例（IP-28） | 外部测试（Node 内置 `node:test`，零依赖 `node/external.test.mjs`，5 用例写种子 `seed/tests.jsonl`）→ `inputs` → `input-set.json` → `record --inputs`（Node `original.js`）→ `port/`（MoonBit native）回放 `diff`/`gate` pass（5/5）；`manifest.port` 声明 | `examples/from-tests/port/port_wbtest.mbt` 1 则；CI `from-tests example` 步骤（`node --test`、`input-set` 逐字节一致、`diff`/`gate` pass） |
| `model/fuzz.mbt`（stateful 配方）+ `model/stateful_plan.mbt` + `harness/replay.mbt`（`replay_stateful_plan_native`）+ `model/compare.mbt`（`validate_handles?`）+ `main` fuzz/reduce（IP-29） | RF-48、RF-49、RF-50、DR-32、CS-44：`kind=stateful` 计划项（`op`/`class`/`handle`/`method`/`args`）与解析校验；RF-49 配方（`variant % 4`：`__fuzz__` 身份 / 最后参数加 x / 删最后参数 / method 换 handle 或 ctor 追加空参数）；单端口 JSON 行协议计划回放；`diff_recordings(validate_handles=false)` 两侧观测比对；`reduce` 拒绝 stateful 计划（4） | `fuzz_test.mbt`（stateful 配方 + 混合仍 4）+ `stateful_plan_test.mbt` 3 则 + `harness/replay_test.mbt` 1 则（native；无 node 跳过）；CI `stateful example`（fuzz passed + `port-wrong.js` mismatches）与 `CLI failure paths`（reduce stateful → 4） |
| `manifest.port_target` + `paths.resolve_port_target`/`port_target_note` + `main` gate（IP-38） | MF-18 / CS-49：`port_target` 可选（`js`/`native`，空白视为未声明，其它/非字符串 → 4）；gate 端口构建/测试 target = `manifest.port_target` 缺省评估 target；与评估 target 不同时 `not_proven` 写明构建 target 与未覆盖的裁决 target；`--target all` 逐 target 沿用同一 `port_target` | `manifest_test.mbt` +1 则（MF-18 解析/非法 4）、`paths_test.mbt` +1 则（`resolve_port_target`/`port_target_note`）；CI `stateful example` 断言 `gate` 在 target=native 构建并写入 note（且无「未执行」）、`CLI failure paths` 非法 `port_target` → 4 |
| `normalize.path_roots_from_env`/`placeholder_paths_with`/`placeholder_json_paths` + `compare.mbt`/`compare_json.mbt`（第 5 步）+ `pipeline.any_path_reference` + `record_from_observed(roots?)` + `main.detect_path_roots`（IP-39） | VR-01（第 5 步实现）、VR-02（`loosened:["paths"]`）、VR-03（strict 仅保留第 5 步）、RF-21（录制期 expect/entry.path 占位符）、CS-50：环境根（HOME/USERPROFILE、TMPDIR/TMP/TEMP、cwd）注入比较与录制；stdout/stderr 与 JSON 字符串叶子归一路径；`--strict` 保留第 5 步 | `normalize_test.mbt` +1 则、`compare_test.mbt` +2 则、`pipeline_test.mbt` +1 则、`record_test.mbt` +1 则；CI `path placeholders` 步骤（placeholder diff/loosened/strict 保留与关闭其它步骤 + record 占位符/replay/diff） |
| `normalize.normalize_elapsed_numbers`/`normalize_memory_numbers`/`normalize_metric_numbers` + `compare.mbt`/`compare_json.mbt`（第 7 步）+ `pipeline.header_declares_dimension`/`lines_have_metric`（IP-40） | VR-01（第 7 步实现，10 步全部实现；单位限 `ms`/`mb`）、VR-02（`loosened:["elapsed"]`/`["memory"]`）、VR-03（strict 关闭第 7 步）、RF-09（`nondeterministic` 维度语义）、CS-51：非 strict 下按 header 声明把 `ms`/`mb` 数字归一为 `<ms>`/`<mb>`（stdout/stderr 与 JSON 字符串叶子） | `normalize_test.mbt` +1 则、`compare_test.mbt` +1 则、`pipeline_test.mbt` +1 则；CI `metrics normalization` 步骤（声明 pass/loosened、strict fail、未声明 fail） |
| `recording_header.parse_nondeterministic_dimensions`/`nondeterminism_matches` + `manifest.nondeterministic` + `record_from_observed(nondeterministic~)` + `evaluate(manifest_nondeterministic?)` + `main` record 选项（IP-41） | MF-13（manifest 与 header 一致；不一致以录制为准并警告）、RF-52（`record --nondeterministic <csv>` 封闭集/去重/规范顺序/非法 2）、CS-52：header+manifest 写入、manifest 解析（非法 4）、评估期 `warnings[] nondeterministic-mismatch` + `not_proven` 行 | `manifest_test.mbt` +1 则、`recording_header_test.mbt` +1 则、`record_test.mbt` +1 则、`pipeline_test.mbt` +1 则；CI `metrics normalization` 步骤增 record `--nondeterministic` 写入与不一致警告断言、`CLI failure paths` 增非法维度 → 2 |
| W42 反假绿与诚实披露加固（IP-42） | CS-53（`selftest` 不吞错/空结果 4、`resolve_accepted_count` 非负十进制、`--allow-fallback` 未接线 2、拒未实现 `unicode-normalization`）、CS-54（`strict` 下未放行步骤不登记 `loosened`、`contract.files` 空/未签名文件命中 `Contract`、confidence 构建未执行 note、next 读 known-diffs 豁免数）：`main`/`cli_args`/`recording_header`/`pipeline`/`contract` 接线；测试假绿修复（harness replay_test 失败即失败、analysis_test 改用生产 `Coverage::actions`、perf/number_eq/hardcode/fuzz_report catch 改 fail、next 非空守卫、cli_args_test 真实断言、compare/drift/model replay/platform_native 收紧）；CI 修 `set +e` 泄漏/doctor 空断言/selftest 7 行断言/契约与失败路径；AGENTS 本地验证命令同步 | `contract_test.mbt`/`pipeline_test.mbt`/`cli_args_test.mbt` 各 +1 则；`moon test` js 339/339、native 355/355；CI 未远端运行 |
| W43 审计收尾小修（IP-43 / CS-55） | MF-11（manifest.toolchain.moon 不一致 → `warnings[].code="toolchain-mismatch"` + `not_proven`，只告警）、RF-33（header/动作行/manifest/known-diffs/fuzz 报告 BOM 剥离）、RF-16（`record_from_observed` 按 `watch_files` 裁剪 `expect.files`，`dir/**`/`*`/精确）、CS-55（`.js/.mjs/.cjs` 入口判定大小写不敏感；`proc_capture` 临时目录失败清理） | `pipeline_test.mbt` +1 则、`manifest_test.mbt` +1 则、`recording_header_test.mbt` +1 则、`record_test.mbt` +1 则、`model/replay_test.mbt` +1 则；`moon test` js 344/344、native 360/360 |
| W44 硬编码告警 CLI 接线 + skip 一致性 + 原子写（IP-44 / CS-56） | VR-19 / CS-16（端口源码来自 `--replay` JS 入口或 `manifest.port`/`--port` 端口包的 MoonBit 源文件（排除测试文件）；命中 ≥3 → warnings + not_proven + fail）、skip 先剔除再 judge、RV-10 写文件 `.tmp`+rename（native/js） | `run_test.mbt` +1 则、`pipeline_test.mbt` 更新（skip verdict=pass）、`platform_native_test` 更新（原子写无 .tmp）；CI hardcode 步骤；`moon test` js 345/345、native 361/361 |
| W45 VR-06/07/08 错误映射 + 观测来源披露 + 健壮性/CI 加固（IP-45 / CS-57） | VR-06/VR-07/VR-08（类别双向映射表、对象错误 type/name/category 映射、非 strict 忽略 message、strict 比对完整 message；首段切分未实现标限制）、CT-05（非 `--replay` 的 diff/gate not_proven 明示 observed 来自磁盘）、CS-57（http-proxy 单连接 5s 超时、回放 wait 2s 上限、CI timeout/node 固定/缓存 key/11 处 `! grep` 前 test -s） | `compare_test.mbt` +1 则；`moon test` js 346/346、native 362/362；CI 未远端运行 |
| W46 manifest 校验与重录保留（IP-46 / CS-58） | MF-05/10/12/14（`entry` 必填对象、`input_source` 形状与 tests spec、`bridge` 形状、`updated_at` 诚实校正）、CS-58（`record` 保留 `watch_files`/`port`/`port_target`；MF-02 紧凑单行；平台口径注记） | `manifest_test.mbt` +1 则、`record_test.mbt` +1 则；`moon test` js 348/348、native 364/364；CI test -x 补强 |
| W47 info 选项 fail-fast + from-tests 种子隔离（IP-47 / CS-59） | 无 `<unit>` 时 `info --dir/--root` → `Usage` 2；`external.test.mjs` 支持 `MBT_FROM_TESTS_SEED`；CI 临时种子 + fixture 未改写断言 | CI 未远端运行 |
| W48 manifest 校验闭环：bridge.ir 存在性 + updated_at（IP-48 / CS-60） | MF-12 `bridge.ir` 相对 unit 目录必须指向真实文件（缺失 → 4）；MF-14 `record` 以 `--pin-clock` 写入 `updated_at`，解析为可选非空字符串（非法 → 4） | `manifest_test.mbt` +2 则（`bridge_ir` 访问器/`validate_bridge_ir` 存在与缺失、`updated_at` 解析/非法）、`record_test.mbt` +1 则；CLI 实测 bridge.ir 缺失 `info`/`diff` → 4、`record` 写 `updated_at`；`moon test` js 351/351、native 367/367；CI 未远端运行 |
| W49 VR-08 首个断言片段 + RF-22 env 白名单口径（IP-49） | VR-08（`--strict` 只比对 `message` 首个非空行，trim + 内部空白折叠为单空格）、RF-22（`minimal_env` 仅最小必要变量 + 显式 `extra_env`，不继承全量环境） | `compare_test.mbt` +1 则（W49 / VR-08）、`proc_capture_test.mbt` +1 则（native；RF-22 / DR-12）；`moon test` js 352/352、native 369/369；CI 未远端运行 |
| W50 RF-13 `expect.exit` 必填校验（IP-50） | RF-13：`call` 动作 `expect.exit` 必填且为整数（负整数允许；缺失/非整数/非数字 → 4）；修正样例/测试夹具并重签 fuzz 契约 | `action_test.mbt` +1 则（W50 / RF-13：合法 exit=0/-9、缺 exit、仅 stdout、1.5、字符串 exit 均对应 4；http 不受限）；`moon test` js 353/353、native 370/370；CI 未远端运行 |
| W51 PM-03 report@1 `experimental: true`（IP-51 / CS-61 / ADR-0015） | PM-03：当前里程碑 E 组合（M3：Windows × native）的报告写可选顶层 `experimental: true`；S 组合不写（只增不改）；覆盖 diff/gate/confidence、gate --target all 分组与顶层、错误报告及人读提示 | `report_test.mbt` +1 则（W51 / PM-03：平台判定与 `mark_experimental`）；CLI 实测 native/js target、gate all、错误报告标注；`moon test` js 354/354、native 371/371；CI 未远端运行 |
| W52 manifest 写操作闭环：created_at + bridge 写 bridge 字段（IP-52 / CS-62） | MF-14 `record` 写 `created_at`（首次=时钟、重录保留）；MF-12 `bridge` 写 `<dir>/bridge-ir.json` 并更新 `manifest.bridge`（保留其余字段；无 manifest/录制模式不写）；`manifest_with_bridge` 纯函数 | `manifest_test.mbt` +2 则（created_at 解析/非法、manifest_with_bridge 保字段/非法 JSON 4）、`record_test.mbt` +1 则（created_at 首次/保留）；CLI 实测 record 重录保留、bridge 更新 manifest/info 0/no-force 2；`moon test` js 357/357、native 374/374；CI 未远端运行 |
| W53 contract 保护 manifest.json（IP-53 / CS-63 / ADR-0016） | CT-05 扩展：manifest.json 纳入 contract（篡改命中、旧契约未签名命中）；record/contract --write 签名 manifest；bridge 更新 manifest 需显式重签 | `contract_test.mbt` +1 则（W53 / CT-05）；7 个样例契约重签并验证；CLI 实测篡改 manifest → contract/gate 4；`moon test` js 358/358、native 375/375；CI 未远端运行 |
| W54 `gate --target all` 自定义录制名修复 + selftest manifest 篡改（IP-54） | CS-22：`--target all` 逐 target 读 manifest.recordings[T]，不要求默认 recording.jsonl；selftest tamper-record 同时覆盖 manifest 篡改；CI 回归步骤 + known-diffs 夹具补 exit（RF-13）；native 测试子进程超时放宽 | CLI 实测无 recording.jsonl 的多 target 单元 gate all/single 均 exit 0；`selftest` 7/7 rejected；`moon test` js 358/358、native 375/375；CI 未远端运行 |
| W55 `record --watch-files` 副作用白名单 CLI 闭环（IP-55 / CS-64） | RF-16 / CS-64：`record --watch-files <csv>` 解析、写入 manifest `watch_files` 并裁剪 `expect.files`；未提供保留既有值；空条目→2 | `record_test.mbt` +1 则（parse_watch_files + record 写 watch_files/裁剪）；CLI 实测 `--watch-files` 正例与非法 2；`moon test` js 359/359、native 376/376；CI 未远端运行 |
| W56 默认录制解析支持 manifest 自定义 recordings[T]（IP-56 / CS-65） | MF-15 / CS-65：无 target 时 legacy recording.jsonl 优先；单 target 回退 manifest.recordings[T] 与 observed.<T>.jsonl；多 target 无 recording.jsonl → 4；接入 run_unit/recording_header_target/coverage/confidence/next/fuzz/drift/mutate/bridge/bench/scan/replay | `run_test.mbt` +1 则（default_recording_for legacy/单/多）；CLI 实测单 target 自定义录制 diff/gate/coverage/confidence/next 均 exit 0、多 target default diff exit 4；`moon test` js 360/360、native 377/377；CI 未远端运行 |
| W57 占位符路径跨 OS 分隔符等价（IP-57 / VR-01 第 5 步补全） | VR-01 第 5 步：占位符路径段内 `\` 与 `/` 归一为 `/`；非占位符文本不改写；终止符停止 | `normalize_test.mbt` +1 则（W57 / VR-01：占位符路径跨 OS 等价、非占位符不改写、终止符停止）；`moon test` js 361/361、native 378/378；CI 未远端运行 |
| W58 Windows 风格根路径大小写不敏感（IP-58 / VR-01 第 5 步补全） | VR-01 第 5 步：Windows 风格根（含 `\` 或 `:`）ASCII 大小写不敏感替换；POSIX 根保持大小写敏感 | `normalize_test.mbt` +1 则（W58 / VR-01：Windows 根小写匹配、POSIX 根不匹配）；`moon test` js 362/362、native 379/379；CI 未远端运行 |
| W59 CI `platform-matrix` 跨 OS × target 矩阵 job（IP-59 / PM-01） | PM-01：CI 提供 ubuntu/macos/windows × js/native 六组合 check/test/CLI smoke；Windows × native（E）非阻断，其余 S 组合阻断 | `.github/workflows/ci.yml` `platform-matrix` job；本地 Windows 以同命令验证 js 362/362、native 379/379；远端 GitHub Actions 未运行 |
| W60 GitHub Action `action.yml` 交付 + 文件副作用限制披露（IP-60） | 根目录 `action.yml`（composite：setup-moonbit → build native release → 以 inputs.args 调用）；status-audit §3 登记内置 replay 不采集文件副作用 | PyYAML 解析通过（composite 3 steps）；临 unit `diff` 实测 files `<absent>` 差异；无 MoonBit 源码改动（测试数不变）；远端 Action 未运行 |
| W61 内建回放按 `watch_files` 采集文件副作用（IP-61 / CS-66） | RF-16 / DR-06 / CS-66：`replay`/`replay --plan` 新增 `--watch-files`（解析同 CS-64；非法 → 2）；`diff`/`gate --replay` 从 manifest 读 `watch_files`；`record --inputs` 透传；one-shot call / 计划项后按 RF-16 glob 语义快照受监视文件写入 observed `expect.files`（空快照不写键；stateful/HTTP 暂不采集） | `model/replay_test.mbt` +1 则（observed call/plan 行 `files?`）；`harness/replay_test.mbt` +1 则（native：watch_files 采集/再次回放/计划回放/无参数无 files 键）；CLI 实测 `replay --watch-files`、`diff --replay` pass、`record --inputs --watch-files` 生成 expect.files；`moon test` js 363/363、native 381/381；远端 CI 未运行 |
| W62 文件副作用采集在 drift/fuzz/reduce/bench 一致化（IP-62 / CS-67） | RF-16 / CS-67：`manifest_watch_files(fs, dir, unit)` 模型化（无 manifest → `[]`，损坏 → 4）；`drift`/`fuzz --original/--port`/`reduce`（argv 计划）/`bench` 读取 manifest `watch_files` 传给内建回放；`reduce_runner` `ReduceState.watch_files` 透传；`snapshot_files_json` 字典序输出 | `model/manifest_test.mbt` +1 则（无 manifest/有 watch_files/损坏 → 4）；`harness/replay_test.mbt` 双文件字典序断言；CLI 实测 drift 误报修复（`drifted=0`）与文件漂移检出（`kind=files`）、bench matched true/false、fuzz 0/1 mismatch、reduce no-divergence/diverges；`moon test` js 364/364、native 382/382；远端 CI 未运行 |
| W63 `mutate` 覆盖 files 观测面（IP-63 / CS-68） | CS-41 / CS-68：`observed_mutants` 对 `expect.files` 生成 `files-value` 变异（字典序最小键内容追加 MUTANT；空对象不生成），被 `diff_recordings` 以 `kind=files` 检出 | `model/mutate_test.mbt` +1 则（files-value 变异名/内容/字典序选键/检出/空对象）；CLI 实测 scratch unit `mutate --json` → mutants=5 killed=5（含 files-value）；`moon test` js 365/365、native 383/383；远端 CI 未运行 |
| W64 `replay` 自动读取录制同目录 manifest `watch_files`（IP-64 / CS-69） | RF-16 / CS-69：`replay`/`replay --plan` 未提供 `--watch-files` 时自动读取录制同目录 manifest 的 `watch_files`（显式参数优先；无 manifest/空数组不采集；manifest 损坏 → 4；`parent_dir_of` 兼容 `/` 与 `\`） | `model/manifest_test.mbt` +1 则（unit 为空跳过 MF-06）；CLI 实测 auto/override/no-manifest/corrupt（4）/`--plan` 自动读取；`moon test` js 366/366、native 384/384；远端 CI 未运行 |
| W65 计划回放 observed 行保留 `cwd`/`env`（IP-65 / CS-70） | DR-16 / CS-70：`observed_plan_line_json` 对非默认 `cwd`（≠ `.`）与非空 `env` 写入 `input`（env 按 key 排序）；默认不写键；`record --inputs` 录制可忠实重放 | `model/replay_test.mbt` +1 则（cwd/env 写入、`parse_replay_calls` 还原、默认不写键）；CLI 实测 `record --inputs`（cwd+env）→ recording 含 cwd/env，`diff --replay` pass；`moon test` js 367/367、native 385/385；远端 CI 未运行 |
| W66 fuzz 计划项继承源动作 `cwd`/`env`（IP-66 / CS-71） | RF-32 / CS-71：`build_fuzz_plan` 的 argv 计划项继承源动作 `input.cwd`（非空）与 `input.env`（字符串值按 key 排序）；无则省略；`plan_item` 增 `cwd`/`env` 参数 | `model/fuzz_test.mbt` +1 则（继承 cwd/env、env 排序、parse_plan_items 还原、无 cwd/env 不写键）；CLI 实测 w65 计划含 cwd/env、`replay --plan` 输出 `MARK:hi`、fuzz 同端口 passed / 错端口 mismatches=1；`moon test` js 368/368、native 386/386；远端 CI 未运行 |
| W67 `reduce` 候选评估保持源计划项 `cwd`/`env`（IP-67 / CS-72） | RD-02 / RD-03 / CS-72：`reduce_plan_text` 可选 `cwd`/`env`（非默认/非空写入，env 排序）；`ReduceState` 保存并透传源项 cwd/env；`reduction@1` 形状不变（仍 argv/stdin） | `model/reduction_test.mbt` +1 则（cwd/env 透传、默认不写键、env 排序、parse_plan_items 还原）；CLI 实测 w65 reduce 分歧 confirmed=true；同端口 no-divergence；`moon test` js 369/369、native 387/387；远端 CI 未运行 |
| W68 `input.cwd` 跨机占位符闭环（IP-68 / CS-73） | RF-21 / DR-09 / CS-73：`record` 对 `input.cwd` 做占位符替换（Windows 分隔符/大小写变体）；内建回放按 `roots` 还原 cwd（含计划项与 watch 快照基目录）；`restore_path_placeholders`/`placeholder_path_with` | `model/normalize_test.mbt` +1 则、`model/record_test.mbt` +1 则；CLI 实测 w68 recording cwd=`$ROOT/…`、diff --replay pass、replay/fuzz 还原后成功；`moon test` js 371/371、native 389/389；远端 CI 未运行 |
| W69 `record` 重录保留既有 manifest `nondeterministic`（IP-69 / CS-74） | MF-13 / MF-14 / RF-52 / CS-74：`record` 未提供 `--nondeterministic` 时保留既有 manifest 的 `nondeterministic`（显式覆盖；无 manifest → `[]`），并写入新 header/manifest | CLI 实测 w69：带参录制 → 无参重录保留 `["time","elapsed"]`（manifest 与 header）→ 显式覆盖 `["memory"]`；无新增单元测试（main 接线，模型解析/写入已有 CS-52 测试）；`moon test` js 371/371、native 389/389；远端 CI 未运行 |
| W70 `record` 重录保留既有 manifest `bridge` 对象（IP-70 / CS-75） | MF-12 / MF-14 / CS-75：`Manifest` 保存原始 `bridge_json`（`bridge_json()` 访问器）；`record_from_observed(bridge?)` 写回；`record` 从既有 manifest 透传 | `model/manifest_test.mbt` +1 则（bridge_json 保留 ir/lang、无 bridge 为 None）、`model/record_test.mbt` +1 则（写入 bridge、缺省不写）；CLI 实测 w70 重录保留 bridge 且 info exit 0；`moon test` js 373/373、native 391/391；远端 CI 未运行 |
| W71 `record` 重录保留既有 manifest `input_source` 对象（IP-71 / CS-76） | MF-10 / MF-14 / CS-76：`Manifest` 保存原始 `input_source_json`（`input_source_json()`）；`record_from_observed(input_source?)` 写回；`record` 从既有 manifest 透传 | `model/manifest_test.mbt` +1 则（input_source_json 保留 kind/spec、无则 None）、`model/record_test.mbt` +1 则（写入 input_source、缺省不写）；CLI 实测 w71 重录保留 input_source 且 info exit 0；`moon test` js 375/375、native 393/393；远端 CI 未运行 |
| W72 `record` 多 target 录制合并与录制文件命名（IP-72 / CS-77） | MF-15 / CS-77：`record_from_observed(existing_targets?/existing_recordings?)` 合并 targets/recordings；已有 target 沿用文件名，新 target `recording.<T>.jsonl`；契约签 manifest + 全部录制 | `model/record_test.mbt` +1 则（单 target 命名、新增 native 命名、自定义录制名重用）；CLI 实测 w72 js+native 两 target 合并、contract ok 3 files、重录 js 保留 native；`moon test` js 376/376、native 394/394；远端 CI 未运行 |
| W73 `diff --target <js\|native>`（IP-73 / CS-78） | CS-78：diff 接受 `--target js/native`（按 T 读 `recordings[T]`/`observed.<T>.jsonl`；`--replay` 也按 T）；`all`/`wasm-gc`/未知 → 2；`cli_args` Diff 白名单加 `target`；文档陈旧修正（CS-50 / 选项行 / normalize 注释） | `cli_args_test` 白名单用例扩展；CLI 实测 w72 `diff --target native` pass、`--replay` pass、`--target all`/`wasm-gc` exit 2；`moon test` js 376/376、native 394/394；远端 CI 未运行 |
| W74 `scan` 扫描多 target 录制与 `observed.<T>.jsonl`（IP-74 / CS-79） | RF-23 / CS-79：scan 读取 manifest 全部 target 的 `recordings[T]` 与 `observed.<T>.jsonl`（去重并保留默认路径）；manifest 解析失败 → 4 | CLI 实测 w74 双 target 单元：native 录制与 `observed.native.jsonl` 中假密钥被报出（exit 1），干净单元 exit 0；无新增单测（main 接线）；`moon test` js 376/376、native 394/394；远端 CI 未运行 |

> 统计口径：`已测` = 有**直接断言该规则**的测试；标「部分」的条目只覆盖规则的子集（例如尚未实现完整子集的规则），
> 不得在里程碑验收时算作完成。

合计：**376 个共享测试**（js 376/376、native 394/394；差异来自平台专属 `#cfg` 用例：native-only 18 个 = `platform_native_test` 2 + `proc_capture_test` 真实进程 1 + `harness/replay_test` stateful 协议错位 1 + HTTP 回放 1 + stateful 计划回放（DR-32）1 + watch_files 文件副作用（CS-66）1 + `examples/js-semantics/port/port_wbtest.mbt` 8（仅 native 端口包）+ `examples/from-tests/port/port_wbtest.mbt` 1 + `examples/stateful/port-moonbit/port_wbtest.mbt` 2；js-only 1 个 = `platform_js_test` 1）。2026-12-25 复核：js 376/376、native 394/394；静态统计（`trace`）tests=379 files=65、rules=436、mentioned=230、untraced=206、dangling_rules=0、dangling_test_files=0、docs=58（missing_from_index=0/missing_status=0/index_dangling_links=0）。

> 已知未覆盖的历史条目：RF-14 二进制/base64 策略已由 C4 `src/core/proc_capture`（IP-16）落地并实现（`proc_capture_test.mbt` + `replay_test.mbt`）；`parse_actions` 的 RF-28/RF-30 校验已在 `action.mbt`/`sentinel.mbt` 实现。


## 4. 与规模估算的关系（回应 contest-fit §3）

`contest-fit.md` 的 4k–10k 行估算是自述数字。本表提供**可核验替代**：

- 每个 `ID` 对应一个实现点 + 至少一个测试；
- 规模 = Σ(ID 的实现点行数) + 测试行数，可由代码统计得出；
- 评审若质疑"凑行数"，直接指向本表的行级映射。

| 规则 | 内容 |
| --- | --- |
| TR-06 | 申报书/README 中的规模数字必须能由本表推导，不得只写估算 |

## 5. 维护时机

| 时机 | 动作 |
| --- | --- |
| 新 PR | 补行 / 更新测试路径 |
| 合并后 CI | 回填 `绿于` |
| 里程碑验收（G4） | 统计 TODO，清零声明平台 |
| 每次评审（`review-protocol.md`） | 核对阻断级规格是否都有测试 |
