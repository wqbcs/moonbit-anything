# 泳道 CORE · 核心收尾与验证

> 状态：Approved · 2026-12-25

> 一个泳道一个文件，放在 `R/lanes/前缀.md`。这里只写任务卡的正文。
> 元数据和状态只存在 `R/BACKLOG.json` 里，不要在这里重复。

## 任务卡

### CORE-001 把根 LICENSE 短声明替换为 Apache-2.0 全文

- 证据：`LICENSE` 仅 1146 字节，是 Apache-2.0 短声明（开头 “Licensed under the Apache License, Version 2.0”）；`docs/05-roadmap/contest-fit.md` §6 行 2 注明“LICENSE 为短声明，发布前替换为全文”；`docs/06-ecosystem/contribution-charter.md:86` 许可项未勾选 [V]
- 假设：无
- 预期收益：仓库具备 Apache-2.0 分发的完整法律文本，发布与赛事提交不再因许可证不完整被退回
- 做法：用 Apache License 2.0 官方全文（含 APPENDIX）替换根 `LICENSE`，保留首行版权声明 `Copyright 2026 the moonbit-anything contributors`；不改 NOTICE 上游列表与 moon.mod 的 license 字段
- 涉及文件：LICENSE
- 验收：当 `LICENSE` 字节数 ≥ 11000 且包含 `Apache License`、`Version 2.0, January 2004`、`TERMS AND CONDITIONS FOR USE, REPRODUCTION, AND DISTRIBUTION` 时；`moon test --target js && moon test --target native` 全通过且 `moon run --target native cmd/moonbit-anything -- trace --root . --check` exit 0
- 不做什么：不改许可证类型，不改 NOTICE 内容，不新增版权人
- 风险和回滚：只改一个文本文件，回滚对应合并提交即可

### CORE-002 同步 README/action.yml 的 MoonBit 工具链版本基线到 0.1.20261218

- 证据：`moon version --all` 实测 moon 0.1.20261218 / moonc v1.0.0-rc3 / moonrun 0.1.20261218；`README.md:75` 仍写 moon 0.1.20261207 / moonc v1.0.0-rc2；`action.yml` 的 setup-moonbit 输入 version 为 0.1.20261207 [V]
- 假设：远端 CI 与 action 可获取 0.1.20261218；若不可用则保留原 pin 并在日志说明 [U]
- 预期收益：README 事实基线、action 钉版本与本机验证版本一致，新人复现不再对不上版本号
- 做法：更新 README.md 事实基线行的版本与日期；更新 action.yml 的 setup-moonbit version；引用 docs/00-research/sources.md 已有 S-34/S-62 证据，不改历史 S 记录
- 涉及文件：README.md、action.yml
- 验收：当 `README.md` 与 `action.yml` 中写出的 moon 版本均为 0.1.20261218，且 `moon version --all` 输出以 `moon 0.1.20261218` 开头时；`moon test --target js && moon test --target native` 通过、`moon run --target native cmd/moonbit-anything -- trace --root . --check` exit 0
- 不做什么：不改变工具链实际安装方式，不改 `moon.mod` 依赖版本，不引入新依赖
- 不能变的行为：既有测试数 js 506/506、native 526/526 与全部通过状态保持不变；`docs/00-research/sources.md` 历史记录不修改
- 风险和回滚：action.yml 远端未运行（见 HUMAN-QUEUE H-02）；回滚单文件修改即可

### CORE-003 补齐 M3 验收：README 从零端口教程与实测计时

- 证据：`docs/05-roadmap/milestones.md:96` M3 验收项未勾选，注明“工具链部分已测 ≈0.6 s；实现环节未做真实 agent 计时”；`README.md` 快速开始只有 diff/contract 示例，没有从 JS 原程序创建录制的教程；`docs/00-research/deep-dive-rounds.md` R77 同注 [V]
- 假设：在临时目录按教程可在 30 分钟内完成并 gate 通过；若发现文档缺口，按实际补教程 [U]
- 预期收益：新用户按 README 能在 30 分钟内从零完成一个样例端口并让 gate 通过；北极星全链路指标有实测值
- 做法：在 README.md 增加“从零创建最小端口”一节，引用 skills/record-fixture 与 skills/port-unit 的命令（写小 JS 原程序 → input-set → record → bridge → 实现 MoonBit 端口 → replay → diff → gate --port）；在临时目录（不复制 examples/ 代码）按教程走通并记录耗时；在 docs/05-roadmap/milestones.md:96 勾选 [x] 并补用时与证据
- 涉及文件：README.md、docs/05-roadmap/milestones.md
- 验收：按 README 新增小节在临时目录从零执行，`diff` verdict=pass 且 `gate <unit> --dir <dir> --port <port-dir>` 退出码 0（not_proven 不含“端口构建/测试：未执行”）；README 写入命令与实测用时；`moon test --target js && moon test --target native` 全绿；`moon run --target native cmd/moonbit-anything -- trace --root . --check` exit 0
- 不做什么：不复制 examples/ 代码充当从零结果；不硬编码录制值或删除错误用例；不改 gate 判定规则；不修改既有样例录制
- 风险和回滚：只改 README 与里程碑文档；回滚合并提交即可

### CORE-004 为 proc_capture 和 harness 组件补 README 与 CHANGELOG

- 证据：`src/core/proc_capture/` 只有 moon.pkg、pkg.generated.mbti、proc_capture.mbt、proc_capture_test.mbt 4 个文件；`src/core/harness/` 只有 moon.pkg、pkg.generated.mbti、replay.mbt、replay_js.mbt、replay_test.mbt 5 个文件，均无 README.md 与 CHANGELOG.md；`docs/06-ecosystem/contribution-charter.md:80-86` 质量门槛未勾选 [V]
- 假设：无
- 预期收益：C1/C4 组件具备贡献章程要求的 Sandbox 入口文档，外部使用者能看懂 API、后端支持和边界，减少接入成本
- 做法：为两个包各写 README.md（用途、公开 API 摘要、支持后端、不做什么、阶段 Sandbox、最小示例）与 CHANGELOG.md（0.1.0 初始条目，遵循语义化版本）；内容以现有 `pkg.generated.mbti` 与测试为准
- 涉及文件：src/core/proc_capture/README.md、src/core/proc_capture/CHANGELOG.md、src/core/harness/README.md、src/core/harness/CHANGELOG.md
- 验收：四个文件存在；两份 README 均包含非空的“支持后端”“不做什么”“Sandbox”小节，API 名称与现有 `pkg.generated.mbti` 一致（如 captured_stream_info、minimal_env、replay_to_observed_native、replay_plan_native）；两份 CHANGELOG 含 0.1.0 条目；`moon test --target js && moon test --target native` 全绿且 `moon run --target native cmd/moonbit-anything -- trace --root . --check` exit 0
- 不做什么：不改组件 API 或行为，不改 moon.pkg 依赖，不把组件发布到注册表
- 风险和回滚：只新增文档文件；回滚合并提交即可

### CORE-005 对齐 traceability 覆盖统计与 INDEX 状态口径

- 证据：`docs/04-process/traceability.md` §3 表格仍标注 2026-12-22 手工基线（如 RF 33/已测 13/TODO 20），与当前 `trace --root . --check` 输出的静态统计（tests=509、files=89、rules/mentioned/untraced 见当次输出）不一致；`docs/INDEX.md:5` 写“各前缀目前仍有 TODO（见 traceability §3）”容易让新人误判大量条目未实现 [V]
- 假设：无
- 预期收益：文档覆盖统计与机器自检同源，读者能一眼区分“规格条目总数 / 已测 / 剩余”与 trace 静态统计，减少重复核对
- 做法：更新 `docs/04-process/traceability.md` §3 的说明与表格，写明统计日期、口径（`trace --root . --check` 为准）并同步当前数字，保留“手工基线”说明或改为自动统计引用；更新 `docs/INDEX.md` 第 5 行为当前口径（引用 trace 输出与日期）
- 涉及文件：docs/04-process/traceability.md、docs/INDEX.md
- 验收：`moon run --target native cmd/moonbit-anything -- trace --root . --check` exit 0；traceability §3 注明的日期/数字与当次 trace 输出一致（tests/files/rules/mentioned/untraced）；INDEX 第 5 行不再用含混的“仍有 TODO”表述（当 `docs/INDEX.md` 同时登记本轮新增的 docs/roadmap 文档时保持 missing_from_index=0）
- 不做什么：不删除旧统计说明，不修改规格条目本身，不放宽 trace 检查规则
- 风险和回滚：只改两份文档；回滚合并提交即可

### CORE-006 评估 bridge 生成物切换到 foreign_library ESM 导出

- 证据：`docs/02-architecture/build-and-run.md` W235 注记与 `docs/03-spec/bridge-output.md` 明确 `bridge` 生成物仍按普通库包输出（未写 pkgtype）；S-62 已实测 `pkgtype(kind: "foreign_library")` + `#export_name` 在 js 后端产出 ESM 导出并可在 Node 加载 [V]
- 验收：当评估结论（切换或不切换、备选与退出条件、需要的生成物与测试变更）写入 `R/reports/` 或 `R/adr/` 后，若决定切换则 `moon build --target js --release` 生成的端口模块可被 Node import 且 `moon test --target js && moon test --target native` 全绿；若不切换则记录理由并保持现行为不变

### CORE-008 验证 bridge --entry 对真实风格 JS/TS 导出的签名覆盖率

- 证据：NORTH-STAR 假设 5 仍为 [U]；S-63 只在合成夹具上测得 typed 8/14（57%），真实风格模块（默认导出、重导出、class、重载/泛型、动态属性、箭头函数）未统计 [V/U]
- 假设：可在临时目录构造不依赖网络的真实风格 JS/TS 夹具覆盖常见导出形式；若发现解析缺陷则登记修复任务 [U]
- 预期收益：知道 bridge 文本级签名推导在常见 JS/TS 模块上的 typed 比例与失败模式，决定是否需要对提取器做下一轮升级
- 做法：在临时目录写至少 2 个真实风格模块（一个 ESM/TS 库、一个带 class 与重载的模块），运行 `moon run --target native cmd/moonbit-anything -- bridge <unit> --entry <file> --out <临目录> --force --json`（先建 out/src），统计生成桩的参数 typed/Json 比例、UNTYPED.md 条目与遗漏导出；把命令、数字与缺口写入 `R/reports/2026-12-25-bridge-coverage.md`；若 typed < 70% 或出现误判定，用 `--add` 登记修复任务
- 涉及文件：R/reports/2026-12-25-bridge-coverage.md（运行产物留在临时目录）、docs/INDEX.md（登记新报告）
- 验收：报告存在、含状态行并已登记 `docs/INDEX.md`，包含两个夹具的复现命令、typed/Json 计数与比例、UNTYPED 条目解释、与 70% 门槛的结论；若低于门槛或发现缺陷，台账里存在对应新任务编号；`node docs/roadmap/tools/validate.mjs docs/roadmap` 0 问题；`moon run --target native cmd/moonbit-anything -- trace --root . --check` exit 0
- 不做什么：不修改 bridge 实现或生成器（发现缺陷只登记）；不把临时夹具提交仓库；不修改既有录制/样例
- 风险和回滚：只新增一份报告与可能的台账任务；回滚合并提交即可

### CORE-009 CI 校验 dev-loop 规划产物

- 证据：`.github/workflows/ci.yml` 现有步骤只跑仓库校验（fmt/check/test/trace 等），没有运行 `docs/roadmap/tools/validate.mjs docs/roadmap`；本地产物当前 0 问题，但未来改动可能悄悄破坏规划产物而 CI 不拦 [V]
- 假设：CI 运行环境有 Node（现有 setup-node 步骤），`validate.mjs` 零依赖可直接跑 [V]
- 预期收益：任何破坏 docs/roadmap 台账/任务卡/执行者提示词格式的提交会在 CI 失败，规划产物不腐化
- 做法：在 `.github/workflows/ci.yml` 已有 Node 的 job 中加一步运行 `node docs/roadmap/tools/validate.mjs docs/roadmap`（只加 validate，不重复运行全量测试/门禁）；加步骤前确认 checkout 后的工作目录含 docs/roadmap
- 涉及文件：.github/workflows/ci.yml
- 验收：当 `.github/workflows/ci.yml` 含 `node docs/roadmap/tools/validate.mjs docs/roadmap` 步骤时；本地 `node docs/roadmap/tools/validate.mjs docs/roadmap` 输出结果：0 问题；`moon run --target native cmd/moonbit-anything -- trace --root . --check` exit 0；`moon test --target js && moon test --target native` 全绿
- 不做什么：不在 CI 重复执行 gate/全套测试（已有步骤），不修改 validate 脚本，不删减现有 CI 步骤
- 风险和回滚：YAML 改动仅新增一个 step；远端未运行（H-02），回滚合并提交即可

### CORE-010 修复 bridge 类型推断把 union 当 string 且箭头参数名未清洗

- 证据：CORE-008 报告 `R/reports/2026-12-25-bridge-coverage.md`：`unionArg(value: string | number)` 在 counter.ts 生成 `pub fn union_arg(value : String)`（未落 Json 也未进 UNTYPED.md）；`toUpper = (text: string) =>` 生成参数名 `text__string` 且类型 Json；`src/core/model/ir_extract.mbt` 的 `ir_infer_type` 以 `has_prefix("string")` 先命中联合类型，`ir_parse_params` 的 `names_only=true` 分支直接 sanitize 原始参数文本 [V]
- 假设：无
- 预期收益：unknown/union/交叉/泛型类型不再被错误标成 String/Double/Bool，bridge 生成的签名不误导用户且 UNTYPED.md 如实登记未推断类型；箭头参数名正常
- 做法：在 `ir_infer_type` 中先排除包含 `|`、`&`、`<`、`>` 等复合类型（返回 unknown 并登记 untyped）再匹配标量/数组；在 `names_only` 分支先取参数名再 sanitize；补 `ir_extract_test` 回归测试覆盖 union、箭头带类型注解、泛型/交叉类型；必要时同步 `docs/03-spec/bridge-output.md`
- 涉及文件：src/core/model/ir_extract.mbt、src/core/model/ir_extract_test.mbt、docs/03-spec/bridge-output.md（如需）
- 验收：构造含 `value: string | number` 与箭头 `(text: string) =>` 的 TS 源，`bridge --entry` 后 `value` 生成为 `Json`、`UNTYPED.md` 含该参数且原因 type-unknown，箭头参数名不含 `__` 且类型 Json/untyped；`moon test --target js && moon test --target native` 全绿；`moon run --target native cmd/moonbit-anything -- trace --root . --check` exit 0；`node docs/roadmap/tools/validate.mjs docs/roadmap` 0 问题
- 不做什么：不改录制/回放/判定规则；不猜测联合类型的具体成员；不动 CORE-008 的报告
- 不能变的行为：既有 `string`/`number`/`boolean`/`T[]`/class/重载/默认导出忽略等行为与既有测试断言保持不变；`bridge` 输出文件集合与 schema 不变
- 风险和回滚：提取器纯函数局部修改，回滚合并提交即可

## 新问题登记

执行者在工作中发现的新问题写在这里。取本泳道的下一个编号，同时在台账里加一条。每条都要过价值测试：对应谁的什么任务或哪个失败模式；不做的代价；能被一条命令或一个看得见的现象验证。

### CORE-007 同步 CI workflow 的 MoonBit 工具链 pin 到 0.1.20261218

- 证据：`.github/workflows/ci.yml` 仍有 10 处 `0.1.20261207` pin（setup-moonbit 的 version 与缓存 key，行 22/31/33/54/71/77/79/1920/1926/1928）；另有 11 处 manifest fixture 的 `toolchain` 字段含旧版本，这是测试数据不是 pin [V]
- 验收：当 `.github/workflows/ci.yml` 的 setup-moonbit version 与缓存 key 的 moon 版本字符串均为 `0.1.20261218`，且 manifest fixture 的历史 `toolchain` 字段保持原样时；`node docs/roadmap/tools/validate.mjs docs/roadmap` 0 问题；`moon run --target native cmd/moonbit-anything -- trace --root . --check` exit 0

### CORE-011 同步仓库内仍写 0.1.20261207 的当前工具链口径到 0.1.20261218

- 证据：`examples/{hello,hello-fail,stateful,http-crud,fuzz,app-session}/manifest.json` 的 `toolchain.moon` 仍是 `0.1.20261207`（`examples/js-semantics`、`examples/from-tests` 已是 `0.1.20261218`）；实测 `moon run --target native cmd/moonbit-anything -- diff hello --dir examples/hello --json` 输出 `warnings[0].code="toolchain-mismatch"`（manifest=0.1.20261207, current=0.1.20261218）且在 `not_proven` 追加一行；`docs/02-architecture/build-and-run.md:84` 写“2026-12-25 复核 `0.1.20261207`”；`docs/06-ecosystem/toolchain-and-tools.md:3,77,78,118` 仍把 `0.1.20261207` 当本机/当前工具链（第 118 行还写 action.yml 用 0.1.20261207）；而 `README.md:112`、`action.yml`、`.github/workflows/ci.yml` 已钉 `0.1.20261218`（CORE-002、CORE-007），本机 `moon version --all` 为 0.1.20261218 / moonc v1.0.0-rc3 [V]
- 假设：无
- 预期收益：新用户按 README 快速开始跑样例时不再看到仓库自带样例与当前工具链矛盾的 `toolchain-mismatch` 告警，`not_proven` 首行只保留真实的未证明项；按 build-and-run / toolchain-and-tools 判断所需 moon 版本时得到当前基线而不是落后 11 天的版本
- 做法：把 6 个 `examples/*/manifest.json` 的 `toolchain.moon` 改为 `0.1.20261218`（只改这个字段）；这 6 个样例的 `contract.json` 都保护 `manifest.json` 的 sha256，改完必须用 `moon run --target native cmd/moonbit-anything -- contract <unit> --dir examples/<name> --write` 重签；更新 `docs/02-architecture/build-and-run.md` 依赖表的 moon 行与 `docs/06-ecosystem/toolchain-and-tools.md` 的快照/复核行、实测补充第 1–2 条和 action.yml 行，写成 `0.1.20261218` 并保留 `0.1.20260703`、`0.1.20261207` 作为历史节点，沿用已有来源编号（[S-34]/[S-50]/[S-62] 等），不新增来源台账条目
- 涉及文件：examples/{hello,hello-fail,stateful,http-crud,fuzz,app-session}/manifest.json 与对应 contract.json；docs/02-architecture/build-and-run.md；docs/06-ecosystem/toolchain-and-tools.md
- 验收：当 `moon run --target native cmd/moonbit-anything -- diff hello --dir examples/hello --json` 的 `warnings` 为空数组且 `not_proven` 不含 `toolchain-mismatch` 时；`rg -n "0\\.1\\.20261207" examples` 无输出；对 6 个 unit 各跑 `moon run --target native cmd/moonbit-anything -- contract <unit> --dir examples/<name>` 输出 `contract: ok` 且 exit 0；`rg -n "0\\.1\\.20261207" docs/02-architecture/build-and-run.md docs/06-ecosystem/toolchain-and-tools.md` 的每一处都只出现在标明“最初/历史”的句中，当前口径行均写 `0.1.20261218`；`moon test --target js && moon test --target native` 全绿；`moon run --target native cmd/moonbit-anything -- trace --root . --check` exit 0；`node docs/roadmap/tools/validate.mjs docs/roadmap` 0 问题
- 不做什么：不改任何 `recording.jsonl`/`observed.jsonl`，不重跑 `record`；不改 `docs/00-research/*`、`docs/adr/*`、`docs/04-process/status-audit.md`、`docs/05-roadmap/improvement-plan.md`、`docs/04-process/traceability.md` 等历史快照/记录；不改 `.github/workflows/ci.yml` 内联 fixture 与单元测试里的 `0.1.20261207` 字面量；不放宽 MF-11 的告警规则
- 不能变的行为：6 个样例的 `recording.jsonl` 与 `observed.jsonl` 字节不变；它们的 `diff`/`gate` 裁决仍为 pass、cases/matched 计数不变；每个 `contract.json` 仍保护同一组文件（只更新 sha256 与 bytes）；`moon test` js 506/native 526 计数不变
- 风险和回滚：manifest 改动会让 contract 失配，必须同一次提交内重签；回滚合并提交即可（只涉及数据与文档文件）

### CORE-012 把 testing-strategy.md 的 fixture、selftest 与 CI 矩阵表对齐现状

- 证据：`docs/02-architecture/testing-strategy.md:38,41,42` 的 L2 fixture 表列 `examples/hello-cli/`、`examples/error-paths/`、`examples/files-sideeffect/`，而 `examples/` 实际只有 fuzz/text/hello/stateful/http-crud/from-tests/hello-fail/app-session/js-semantics 共 9 个（无这三个）；第 50 行写 `selftest` 只有“8 个 tactic”，实测 `moon run --target native cmd/moonbit-anything -- selftest --only bogus` 报错列出 17 个（hardcode…fake-proven），`--help` 也写“17 类”；第 66–71 行 CI 矩阵表列 job `check`/`test-fast`/`test-native`/`cli-e2e`/`matrix-os`/`release`，`.github/workflows/ci.yml` 顶层 job 实际只有 `check-test`/`fmt`/`cli-e2e`/`platform-matrix`；第 91 行仍写 `stateful`/`http-crud` 待补而两者已存在并进 CI [V]
- 假设：无
- 预期收益：新人按架构文档找样例 fixture、selftest tactic 列表和 CI job 名时能直接对上仓库现状，不会照着不存在的目录或 job 名操作；文档与实现矛盾时不再需要逐个翻 ci.yml 核实
- 做法：把 L2 fixture 表改为 `examples/` 实际存在的 9 个样例并写清各自覆盖点；L3 的 tactic 列表按 `selftest --only` 报错里的 17 个更新；§3 CI 矩阵表按 `.github/workflows/ci.yml` 实际 job 名（check-test、fmt、cli-e2e、platform-matrix）与各 job 内容更新；第 91 行把已完成的样例标为完成；保留 TS-xx 规则编号与内容
- 涉及文件：docs/02-architecture/testing-strategy.md
- 验收：当 `rg -n "hello-cli|error-paths|files-sideeffect" docs/02-architecture/testing-strategy.md` 无输出；文档 §3 表里列出的 job 名与 `.github/workflows/ci.yml` 顶层 job 名（check-test、fmt、cli-e2e、platform-matrix）一致，不再出现 `test-fast`/`test-native`/`matrix-os`；文档里的 selftest tactic 计数与 `moon run --target native cmd/moonbit-anything -- selftest --only bogus` 报错列出的 17 个一致；`moon run --target native cmd/moonbit-anything -- trace --root . --check` exit 0；`node docs/roadmap/tools/validate.mjs docs/roadmap` 0 问题
- 不做什么：不改 `docs/01-product/cli-surface.md`、`docs/03-spec/`、`docs/adr/`、`docs/04-process/status-audit.md` 等其他文档；不改 `.github/workflows/ci.yml`；不改任何测试或产品代码；不删除 TS-xx 规则
- 风险和回滚：只改一份文档；回滚合并提交即可

### CORE-013 当前工具链探测失败时 MF-11 不应报“不一致”

- 证据：`src/core/model/pipeline.mbt:521-535` 的 MF-11 分支只判 `manifest_moon != "" && manifest_moon != moon_version`，不区分 `moon_version == "unknown"`；`cmd/moonbit-anything/version_probe.mbt:5-22,95-105` 的探测是 5 秒超时的子进程，失败回落到 `unknown`（ADR-0012）。确定性复现：把 PATH 缩到 `C:\Windows\System32;C:\Windows` 后运行 `_build/native/debug/build/cmd/moonbit-anything/moonbit-anything.exe diff hello --dir examples/hello --json` → `warnings[0].code="toolchain-mismatch"`，消息为「manifest.toolchain.moon 与当前工具链不一致（manifest=0.1.20261218, current=unknown；只告警；MF-11）」，verdict 仍 pass、exit 0；同条件加 `MBT_ANY_MOON_VERSION=0.1.20261218` 时 `warnings: []`。负载下实测：本机 `moon version` 用时 1.2–6.8 秒，diff/gate 的探测 12 次里 8 次超时回落 unknown，全部报出这条“不一致”，而 manifest 已是 `0.1.20261218`（CORE-011）[V]
- 假设：无
- 预期收益：探测失败时报告如实写“无法确定当前工具链、未做比较”，不再下“与当前工具链不一致”的结论；慢机器或没有 moon 的环境里 `not_proven` 不再出现误导性的版本漂移告警，用户也不会被引导去改 manifest
- 做法：在 `pipeline.mbt` 的 MF-11 分支先判 `moon_version == "unknown"`（或空串）：此时不发 `toolchain-mismatch`，改发一条不阻断的告警/`not_proven`，文案写明「当前工具链版本无法探测（current=unknown），未比较 manifest.toolchain.moon=<值>（MF-11）」，warning code 与 `toolchain-mismatch` 区分（如 `toolchain-unknown`）；在 `docs/03-spec/manifest-format.md` MF-11 与 `docs/01-product/cli-surface.md` CS-55 补一句 unknown 分支的行为（只在行尾追加说明，不改原有结论）；在 `src/core/model/pipeline_test.mbt` 的 MF-11 两则既有测试旁加回归测试（`moon_version="unknown"` 时不出现 `toolchain-mismatch`、出现无法探测的告警）；不改探测超时与探测方式
- 涉及文件：src/core/model/pipeline.mbt、src/core/model/pipeline_test.mbt、docs/03-spec/manifest-format.md、docs/01-product/cli-surface.md
- 验收：当运行进程的 PATH 只有 `C:\Windows\System32;C:\Windows` 时，`diff hello --dir examples/hello --json` 的 `warnings` 不含 `code="toolchain-mismatch"`，且 `not_proven`/`warnings` 里有一条写明无法探测当前工具链、未比较 manifest 版本；同条件加 `MBT_ANY_MOON_VERSION=0.1.20261218` 时 `warnings` 为空数组；`MBT_ANY_MOON_VERSION=0.1.20261207` 且 manifest 为 0.1.20261218 时仍报 `code="toolchain-mismatch"` 且文案与现在一致；`moon test --target js && moon test --target native` 全绿；`moon run --target native cmd/moonbit-anything -- trace --root . --check` exit 0；`node docs/roadmap/tools/validate.mjs docs/roadmap` 0 问题
- 不做什么：不改探测超时（5000 ms）与探测实现；不改真实不一致时的 warning code、文案与 not_proven 行；不放宽或收紧 verdict 判定；不改 CORE-011 已升到 0.1.20261218 的 examples manifest 与契约；不改 `doctor`/`info` 的 unknown 回落
- 不能变的行为：真实不一致（manifest 与当前版本都已知且不同）时仍输出 `warnings[].code="toolchain-mismatch"` 与原文案，`src/core/model/pipeline_test.mbt:754` 与 `:771` 两则既有断言保持成立；`info --json` 探测失败时仍输出 `"moon": "unknown"`；verdict 与退出码不变（仍只告警不阻断）
- 风险和回滚：`pipeline.mbt` 属判定高风险区，改的是告警分支、不碰 verdict 计算；完整评审要求独立上下文（本环境只能非独立，见 CONFIG“可用能力”）；回滚合并提交即可

### CORE-014 补齐密钥扫描规则：PEM 私钥各格式与现代 GitHub token 前缀

- 证据：`src/core/model/secrets.mbt` 的 private-key 分支只匹配 `BEGIN RSA PRIVATE KEY` 与 `BEGIN PRIVATE KEY`，而 RF-23（`docs/03-spec/recording-format.md:151`）写的是匹配「PEM 私钥头」。实测（scratch 夹具，`manifest.json` + `recording.jsonl` 的 `expect.stdout` 分别放各格式密钥头，跑 `scan <unit> --dir <dir> --json`）：`-----BEGIN OPENSSH PRIVATE KEY-----`、`-----BEGIN EC PRIVATE KEY-----`、`-----BEGIN ENCRYPTED PRIVATE KEY-----` 都是 `total:0, ok:true, exit 0`；对照 `-----BEGIN RSA PRIVATE KEY-----`、`ghp_…`、`AKIA…` 都命中 `exit 1`；`github_pat_…`（GitHub fine-grained PAT）也 `exit 0` 未命中 [V]
- 假设：无
- 预期收益：录制里出现现代格式私钥（OpenSSH / EC / 加密 PEM）或 fine-grained PAT 时 `scan` 会和 RSA 一样命中并 exit 1，不再对含私钥的文件报 `ok:true`；消掉“`scan` 通过 = 无密钥”的假保证
- 做法：在 `secrets.mbt` 的 private-key 判断改为识别任意 `-----BEGIN … PRIVATE KEY-----`（至少覆盖 RSA/EC/DSA/OPENSSH/ENCRYPTED/PKCS#8，sample 仍写 `-----BEGIN ... PRIVATE KEY-----`）；在 `ghp_` 分支旁补现代 GitHub token 前缀 `github_pat_`、`gho_`、`ghu_`、`ghs_`、`ghr_`（后缀允许字母/数字/下划线，长度阈值与 `ghp_` 一致，rule 沿用 `github-token`）；`secrets_test.mbt` 补对应断言；RF-23 行写明覆盖的 PEM 头与 GitHub 前缀
- 涉及文件：src/core/model/secrets.mbt、src/core/model/secrets_test.mbt、docs/03-spec/recording-format.md（RF-23 行）
- 验收：当 `scan <unit> --json` 的夹具 `expect.stdout` 含 `-----BEGIN OPENSSH PRIVATE KEY-----`、`-----BEGIN EC PRIVATE KEY-----`、`-----BEGIN ENCRYPTED PRIVATE KEY-----` 时各返回 exit 1 且 `findings[0].rule == "private-key"`；含 `github_pat_` 后跟 ≥40 个字母/数字/下划线的夹具返回 exit 1 且 `rule == "github-token"`；现有 `secrets_test.mbt` 各用例（含“普通录制文本零命中”“单词内部前缀不误报”）继续通过；`moon test --target js && moon test --target native` 全绿；`moon run --target native cmd/moonbit-anything -- trace --root . --check` exit 0；`node docs/roadmap/tools/validate.mjs docs/roadmap` 0 问题
- 不做什么：不放宽或删除任何已有限定（词边界、hex-40 截断、`contract.json` 例外）；不改 `scan` 的退出码与 `scan@1` schema；不改 `scan_unit_paths` 的扫描范围；不改 `selftest`、`gate` 或判定规则
- 不能变的行为：既有五类规则的 rule 名与 sample 文案不变（`private-key`/`openai-key`/`aws-access-key`/`github-token`/`hex-40`）；`secrets_test.mbt` 第 32 行的“普通录制文本不得误报”与第 46 行的“单词内部前缀不得误报”断言继续成立；`scan` 无命中 exit 0、有命中 exit 1 不变
- 风险和回滚：只改纯函数扫描规则与规格一行；别把普通文本里出现的 `PRIVATE KEY-----` 字样误判（补一条反例测试）；回滚合并提交即可

### CORE-015 README 的测试计数事实基线同步到 508/528

- 证据：`README.md:10` 写「`moon test --target js` 506/506、`--target native` 526/526（2026-12-25 实测）」；CORE-014 新增 2 则测试后实测为 js 508/508、native 528/528（`moon test --target js` 与 `--target native` 的 `Total tests` 行，2026-12-25）[V]；规划侧已把 CONFIG 基线、NORTH-STAR 指标、MATRIX 与 research/self.md 的同一数字改成 508/528
- 假设：无
- 预期收益：新人按 README 首屏核对测试数时看到的是当前真实数字，不再与门禁基线矛盾
- 做法：把 `README.md:10` 的数字改为 508/508、528/528（日期保持 2026-12-25）
- 涉及文件：README.md
- 验收：当 `rg -n "506/506|526/526|506/526" README.md` 无输出，且 `rg -n "508/508" README.md` 与 `rg -n "528/528" README.md` 都能命中时；`moon run --target native cmd/moonbit-anything -- trace --root . --check` exit 0；`node docs/roadmap/tools/validate.mjs docs/roadmap` 0 问题
- 不做什么：不改 README 其他段落；不改 `docs/04-process/traceability.md`、`status-audit.md` 等带日期的历史记录；不改测试或放宽门禁
- 风险和回滚：只改一行文档；回滚合并提交即可

### CORE-016 修复 proc_capture 原生测试在负载高时因 moon 启动超时而失败

- 证据：`src/core/proc_capture/proc_capture_test.mbt:37-53` 的 `#cfg(target="native") async test` spawn `moon version`（`timeout_ms=30000`），任何非 `CaptureCompleted` 的结果都走 `_ => assert_true(false)`，没有诊断信息；本轮 session 7 的 `gate --affected` 里「测试（全）」失败于 `proc_capture_test.mbt:52`（`Total tests: 528, passed: 527, failed: 1`），而当时工作区只有 README 一行改动、不可能影响它；单独跑 `moon test --target native -p src/core/proc_capture` 为 5/5 通过；本机 `moon version` 在负载下 1.2–6.8 秒、极端时更久（此前静态检查曾耗时 1311 秒）[V]；同类第二例（本轮收尾整套门禁）：`src/core/harness/replay_test.mbt:322`（W176 stdin 占位符，spawn node `echo.js`，`timeout 20000`）在 `:364` 断言失败（`528, passed: 527, failed: 1`），单独重跑 `moon test --target native -p src/core/harness` 6/6 通过；两例同为“原生测试 spawn 外部子进程 + 固定短超时 + 失败只报 false”（卡片标题为台账一致保留原名，范围含两处）[V]
- 假设：无
- 预期收益：门禁不再因机器负载抖动出现与改动无关的假红；即便真的超时，失败信息也能指出是超时还是启动失败，不靠重跑碰运气
- 做法：任选其一（执行者定）。① 把被测进程换成启动开销小、各平台都有把握的程序（如 Windows 用 `cmd /C echo`、类 Unix 用 `sh -c echo`，或优先 `node -e`，不可用时按现有“无 node 则跳过”惯例跳过）；② 或保留 `moon version` 但把 `timeout_ms` 提到 ≥120000，并在 `_` 分支输出实际捕获变体（`CaptureTimeout`/`CaptureSpawnFailed`/`exit_code`、耗时）而不是裸 `assert_true(false)`；无论哪种，失败断言都要带诊断，不得改成无条件跳过或删掉对真实进程捕获的覆盖
- 涉及文件：src/core/proc_capture/proc_capture_test.mbt、src/core/harness/replay_test.mbt
- 验收：当 `moon test --target native -p src/core/proc_capture` 与 `-p src/core/harness` 各连续跑 3 次都全过；测试里不再有裸 `assert_true(false)`（失败路径要带捕获变体/耗时信息）；`moon test --target js && moon test --target native` 全绿且计数不少于 508/528；`moon run --target native cmd/moonbit-anything -- trace --root . --check` exit 0；`node docs/roadmap/tools/validate.mjs docs/roadmap` 0 问题
- 不做什么：不删除“真实进程 stdout 捕获”与“启动失败（不存在的程序）”两个场景的覆盖；不把测试改成无条件跳过；不改 `@proc_capture` 产品代码语义或超时策略；不放宽门禁
- 不能变的行为：`captured_stream_info`、`minimal_env` 等其余 4 则测试与 `proc_capture` 公开 API 行为不变；gate 失败路径仍 fail-closed
- 风险和回滚：只改测试文件；若换被测程序方案不可行，退回“提高超时 + 加诊断”方案；回滚合并提交即可

### CORE-017 同步 traceability 的“当前口径”统计与测试合计行

- 证据：`docs/04-process/traceability.md:29` 写“当前口径（2026-12-25 复核…）：`tests=509`、`files=89`、`rules=586`、`mentioned=394`、`untraced=192`、`docs=78`”，而 CORE-014 新增 2 则测试、本轮新增合回报告后 `trace --root . --check` 现为 `tests=511`、`docs=80`；`:372` 的合计行写“共享 506 个测试（js 506/506、native 526/526）”与 native-only 18 个，现为 js 508/508、native 528/528（README 已由 CORE-015 同步，规划侧 CONFIG/NORTH-STAR 已在 session 7 同步）[V]
- 假设：无
- 预期收益：traceability 的“当前口径”与实际 `trace` 输出一致，评审者不会再误判为统计漂移或测试被删
- 做法：用 `moon run --target native cmd/moonbit-anything -- trace --root . --check` 的最新输出更新第 29 行的数字与日期；第 372 行合计改为当前 js/native 通过数与差额说明（native-only 用例数按实际重算，不凭印象）；历史 W 行与 `status-audit.md` 不动
- 涉及文件：docs/04-process/traceability.md
- 验收：当 `trace --root . --check` 输出里的 `tests` 与 `docs` 数字与 traceability.md 第 29 行一致；`rg -n "506/506|526/526" docs/04-process/traceability.md` 只命中带日期的历史 W 行；`rg -n "508/508" docs/04-process/traceability.md` 命中合计行；`trace --root . --check` exit 0；`node docs/roadmap/tools/validate.mjs docs/roadmap` 0 问题
- 不做什么：不改历史 W 行、`docs/04-process/status-audit.md`、`docs/05-roadmap/improvement-plan.md`；不改 README / CONFIG（已同步）；不放宽 trace 检查
- 风险和回滚：只改一份文档的数字；回滚合并提交即可

### CORE-018 对齐 milestones.md 的首屏状态行与各里程碑标注

- 证据：`docs/05-roadmap/milestones.md:6` 写“M3 进行中（1 项验收未勾选）；M4 / M5 未开始”，但 `rg -n "\[ \]" docs/05-roadmap/milestones.md` 没有任何未勾选复选框（M3 的第 96、98 行两条验收都是 `[x]`，分别有 CORE-003 与 W152 的证据）；`:86` 的标题仍写“M3 — bridge + agent 集成（进行中）”；`:7` 的证据行仍写 `moon test` js 506/506、native 526/526（现为 508/508、528/528）；另外 `:102-110` 列的 M4 三项（`--target native` 录制与回放、`app record/replay`、`fuzz`）与 M5 的 `contract`/`prove`/`bench` 子命令在 CLI 帮助与样例/ADR 里都已存在（`examples/stateful`、`examples/http-crud`、`examples/app-session`、`examples/fuzz`、ADR-0019）；同根因：`docs/05-roadmap/contest-fit.md:16` 写“✅ js 506/506、native 526/526（2026-12-25 复核）”、`:79` 写“M3 进行中” [V]
- 假设：无
- 预期收益：外部评审与新人看里程碑首屏，不会再得到“M3 没收尾、M4/M5 没做”的错误结论
- 做法：把 `:6` 的当前状态行按实际改写（M3 两条验收都已勾选、可标已完成；M4/M5 按交付项是否落地逐条写现状，拿不准的标“未验证”而不是“未开始”）；`:86` 标题去掉“（进行中）”与首屏一致；`:7` 证据行测试数改 js 508/508、native 528/528；`:33` 的 M1 落点（js 211/native 212）是带日期的落点记录，保留；同批把 `docs/05-roadmap/contest-fit.md:16` 的测试数改 508/528、`:79` 的里程碑状态改成与 milestones 首屏一致的措辞
- 涉及文件：docs/05-roadmap/milestones.md、docs/05-roadmap/contest-fit.md
- 验收：当 `rg -n "\[ \]" docs/05-roadmap/milestones.md` 无输出，且 `rg -n "进行中|未勾选" docs/05-roadmap/milestones.md` 无输出时；`rg -n "508/508|528/528" docs/05-roadmap/milestones.md` 命中首屏证据行；`rg -n "506/506|526/526" docs/05-roadmap/milestones.md` 不再命中首屏（只允许留在带日期的落点/历史行）；`moon run --target native cmd/moonbit-anything -- trace --root . --check` exit 0；`node docs/roadmap/tools/validate.mjs docs/roadmap` 0 问题；`rg -n "进行中|未勾选" docs/05-roadmap/milestones.md docs/05-roadmap/contest-fit.md` 无输出；`rg -n "506/506|526/526" docs/05-roadmap/contest-fit.md` 无输出
- 不做什么：不删改 M0–M5 的交付清单与验收条目本身（不放宽门槛）；不改 `docs/04-process/status-audit.md`、`docs/05-roadmap/improvement-plan.md` 等历史记录；不改代码或测试
- 风险和回滚：只改一份文档；回滚合并提交即可
