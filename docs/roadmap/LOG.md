# 日志

> 状态：Approved · 2026-12-25

“记录”一节只追加，不改写旧记录，最新的写在最后。“更正记录”“待定事项”“未验证清单”“待远程验证”是当前状态，可以增删：验证过的从清单里删掉，在记录里写一行。执行者每次开始时读末尾 40 行，所以每条记录要短。

## 记录的格式

会话总结：

```
### 日期 时间 · 执行 · 会话标识
- 完成：编号、编号
- 阻塞：编号（一句话原因）
- 待远程验证：编号：验证什么
- 新登记：编号、编号
- 信号：CONTINUE
```

一行记录，用于 D0 决策、任务完成、评审结论、用到某个 skill 时它改变了什么：

```
- 日期 · 编号 · 做了什么或决定了什么
```

阻塞诊断，三行：

```
- 日期 · 编号 · 阻塞
  - 现象：
  - 试过什么：
  - 建议：
```

## 更正记录

- 2026-12-25 · 无（初始化前无 dev-loop 规划产物）。

## 待定事项

- 2026-12-25 · 暂无需规划侧决策的写法冲突；`docs/04-process/ddr.md` 与 `docs/05-roadmap` 的旧体系保留为历史文档，以本目录 R 为准（AGENTS.md 已加指引）。

## 未验证清单

- 远端 GitHub Actions、`action.yml` composite 与跨 OS `platform-matrix` 未实际运行（HUMAN-QUEUE H-02 人工推送后验证）。
- 子代理独立对抗审查未执行：本环境 subagent worktree fork 超时、directory worker 拒绝模块内路径，已按 review.md 降级为同一会话非独立审查（见 reports/2026-12-25-review.md）；用新会话重跑冷读与审查。
- 真实 JS/TS 项目的 `bridge --entry` typed/untyped 覆盖率未统计：目前只有合成夹具 57% typed（S-63），见 NORTH-STAR 假设 5；已排 CORE-008 验证。

## 待远程验证

- `.github/workflows/ci.yml` 全部步骤与 `action.yml` composite action：本地等价命令已实测，远端未运行。
- `mooncakes.io` 发布与 `moon.mod` namespace/repository 真实性：属人工队列 H-01。

## 记录

- 2026-12-25 · 初始化完成。分支 dev-loop 从 60b5bbe 创建；基线 fmt --check / check js+native --deny-warn exit 0、moon test js 506/506 native 526/526、trace --root . --check exit 0（接入前 docs=63）；Node v24.18.0、moon 0.1.20261218。
- 2026-12-25 · 规划完成（完整模式，非独立审查）。6 条任务：CORE-001~006（P1×2、P2×3、P3 冻结×1）；对照矩阵 17 个对象，全部有任务或写明为何没有；未验证清单 4 条；人工队列 H-01~H-03。
- 2026-12-25 · 集成 D0：docs/roadmap 下 Markdown 均补“状态：”行并登记到 docs/INDEX.md，保持仓库 trace --root . --check 为 0 dangling；同时在 docs/04-process/traceability.md 复核行更新 docs 统计。
- 2026-12-25 · 收尾校验：`node docs/roadmap/tools/validate.mjs docs/roadmap` 结果 0 问题（执行 22 项、跳过 11 项）；`node docs/roadmap/tools/gate.mjs docs/roadmap --retry` 5 条门禁全通过；`moon run --target native cmd/moonbit-anything -- trace --root . --check` exit 0（docs=78，dangling=0）；已记 skill 反馈 SF-001。

- 2026-12-25 · CORE-001 · 完成：根 LICENSE 替换为 Apache-2.0 全文（11408 字节，保留版权行与许可声明）；验收命令：gate.mjs 5 条全通过；分支 task/CORE-001 合并后删除。

- 2026-12-25 · CORE-003 · 完成：README 增加「从零创建最小端口」小节（record→bridge 可选→端口→replay→diff→gate）；在临时目录 m3-trial 按教程实测约 1.7 分钟 diff 3/3 pass、gate --port exit 0；docs/05-roadmap/milestones.md M3 验收项勾选。

- 2026-12-25 · CORE-002 · 完成：README 事实基线与 action.yml setup-moonbit pin 同步到 0.1.20261218（moonc v1.0.0-rc3）；同根因发现 .github/workflows/ci.yml 仍有 10 处 0.1.20261207 pin（另 11 处为 manifest fixture 的 toolchain 字段，不属 pin），已登记 CORE-007。

- 2026-12-25 · CORE-004 · 完成：为 src/core/proc_capture 与 src/core/harness 各补 README.md（支持后端/公开 API/最小示例/不做什么/Sandbox）与 CHANGELOG.md（0.1.0）。

### 2026-12-25 · 执行 · session 0
- 完成：CORE-001、CORE-003、CORE-002、CORE-004
- 阻塞：无
- 待远程验证：无新增
- 新登记：CORE-007
- 信号：CONTINUE

- 2026-12-25 · CORE-005 · 完成：docs/04-process/traceability.md §3 补充 2026-12-25 trace 权威统计（tests=509/files=89/rules=586/mentioned=394/untraced=192/docs=78）并保留手工基线说明；docs/INDEX.md 第 5 行改为以 trace 静态统计为权威口径。

- 2026-12-25 · CORE-007 · 完成：CI workflow 的 setup-moonbit version 与缓存 key 共 10 处 pin 更新为 0.1.20261218，manifest fixture 中 11 处历史 toolchain 字段保持原样。

### 2026-12-25 · 执行 · session 1
- 完成：CORE-005、CORE-007
- 阻塞：无
- 待远程验证：无新增
- 新登记：无
- 信号：REPLAN

- 2026-12-25 · 增量规划（模式 完整→增量）：配置模式改增量；drift 仅提示 self.md 超 20 提交未更新，已在末尾追加本轮更新；新增任务 CORE-008（P2/S/验证，真实风格 JS/TS bridge 覆盖率）、CORE-009（P2/S/收尾，CI 校验规划产物），新增后待做 2 条，信号 CONTINUE。
- 2026-12-25 · 本轮六个问题：①定位不变（跨语言端口可信验证）；②核心价值不变（可复核证据 + not_proven + 离线）；③当前方向问题：bridge 覆盖率证据只来自合成夹具、规划产物未进 CI，因此增 CORE-008/CORE-009；④低价值打磨：不加新命令、不扩展示例数量、不重写旧 docs/05-roadmap；⑤过度设计：不引入新依赖或新框架（R/tools 零依赖沿用）；⑥遗漏：真实项目覆盖率与 CI 防漂移已补任务，远端 CI 仍在 H-02。
- 2026-12-25 · 本轮反直觉想法：①把 README 从零教程做成 CI 冒烟（淘汰：每次构建端口成本高，保留手工实测记录）；②CI 校验规划产物（采纳：CORE-009）；③用真实风格夹具量化 bridge 覆盖率（采纳：CORE-008）；④把旧 docs/05-roadmap 合并进 dev-loop R（淘汰：历史决策记录有引用价值，保留并存以 R 为准）；⑤给 bridge 加更多类型推断（淘汰：先量化再决定，避免无证据写法）。
- 2026-12-25 · 增量对抗审查（非独立，沿用同一会话降级）：新增 2 条任务保留；修改 CORE-008 验收补充报告写状态行并登记 docs/INDEX.md（否则 trace 自检变红）；CORE-009 验收限定只新增 validate 步骤不重复跑全门禁。无阻断意见。

- 2026-12-25 · CORE-008 · 完成：lib.ts/counter.ts 两夹具 bridge --entry 验证 typed 14/19（73.7%）、UNTYPED 5 条；发现 unionArg(string | number) 误判为 String 与箭头参数名 text__string，已登记 CORE-010；报告已登记 docs/INDEX.md，trace docs=79。

- 2026-12-25 · CORE-009 · 完成：ci.yml check-test job 在 Toolchain evidence 前新增 Dev-loop planning validate step；本地 validate 0 问题、trace exit 0、gate 5 条全通过。

### 2026-12-25 · 执行 · session 2
- 完成：CORE-008、CORE-009
- 阻塞：无
- 待远程验证：无新增
- 新登记：CORE-010
- 信号：CONTINUE

- 2026-12-25 · CORE-010 · 完成：ir_infer_type 对 union/交叉/泛型/函数对象类型返回 unknown（落 Json 并登记 untyped），箭头参数先取标识符名再清洗；ir_extract_test 既有用例扩展断言（js 506/native 526 总数不变）；counter 夹具复跑 union_arg : Json 且 UNTYPED 含 unionArg/value；docs/03-spec/bridge-output.md BG-11 注记同步。

### 2026-12-25 · 执行 · session 3
- 完成：CORE-010
- 阻塞：无
- 待远程验证：无新增
- 新登记：无
- 信号：REPLAN

### 2026-12-25 · 增量规划 · session 4

- 触发：执行侧 session 3 结束后信号 `REPLAN`（CORE-001~010 全部 done，CORE-006 冻结，待做 0 条）。
- 体检：`validate --drift` → “文档体检：没有要处理的”。配置模式=增量，跑道目标=饱和为止，冻结窗口=无；边界不变（规划侧只改 R 与 `docs/INDEX.md`/self.md 等既有文档，不改产品代码）。
- 本轮扫的视角：“内容和文案”（SWEEPS 里未用过）；四个核心镜头（减法/收尾/评分/增量）同时过了一遍，没找到其他可单独成条的问题。
- 扫描证据：
  - `examples/{hello,hello-fail,stateful,http-crud,fuzz,app-session}/manifest.json` 的 `toolchain.moon=0.1.20261207`（`js-semantics`、`from-tests` 已是 0.1.20261218）；实测 `moon run --target native cmd/moonbit-anything -- diff hello --dir examples/hello --json` 返回 `warnings[0].code=toolchain-mismatch（manifest=0.1.20261207, current=0.1.20261218）` 并在 `not_proven` 多一行；`docs/02-architecture/build-and-run.md:84` 与 `docs/06-ecosystem/toolchain-and-tools.md:3,77,78,118` 仍以 0.1.20261207 为当前工具链；README/action.yml/CI 已钉 0.1.20261218。
  - `docs/02-architecture/testing-strategy.md:38,41,42` 列了不存在的 `examples/hello-cli/`、`examples/error-paths/`、`examples/files-sideeffect/`（`examples/` 实际 9 个）；第 50 行写 selftest 8 个 tactic，实测 `selftest --only bogus` 列出 17 个；§3 CI 矩阵 job 名（check/test-fast/test-native/cli-e2e/matrix-os/release）与 `ci.yml` 顶层 job（check-test/fmt/cli-e2e/platform-matrix）不符；第 91 行把已存在的 stateful/http-crud 写成待补。
- 新增任务：CORE-011（P2/S/收尾/D0，同步 examples manifest 与两份工具链文档的当前口径到 0.1.20261218，含 6 个 contract 重签）、CORE-012（P2/S/收尾/D0，对齐 testing-strategy.md 的 fixture/selftest/CI 矩阵表）；更新 SWEEPS（内容和文案→2026-12-25，2 条）、MATRIX（+2 对象，共 21）、NORTH-STAR 假设 5（写入 CORE-008 的 73.7% 数据，仍 [U]）、research/self.md 末尾追加本轮更新。
- 六个问题（增量模式本轮只答一遍）：① 定位不变（把程序行为搬到 MoonBit 端口并用 gate 证明未变）；② 核心价值与三条绝不可破不变（不伪造证据 / 不为通过放宽规则 / 不泄露数据），本轮两条任务都不碰判定与规则；③ 当前方向的问题：仓库自带的样例数据与架构文档与自身当前工具链、目录、CI job 对不上，用户第一眼就撞见自相矛盾 → CORE-011、CORE-012；④ 低价值打磨陷阱：不新增子命令、不扩样例数量、不重写带日期的历史快照、不为“好看”重排文档；⑤ 过度设计：不新增检查脚本或依赖，验收用现成 CLI 与 rg；⑥ 漏了什么：本轮只扫了“内容和文案”，数据完整性、安全和隐私、可观测和运维、多端一致性、看不见的内容五个视角仍未用，已写进 MATRIX 饱和情况留待后续。
- 反直觉想法：① 让 MF-11 只对样例静默 → 淘汰（根因是没同步，不该改规则）；② 用 `contract --write` 重签 6 个样例契约 → 采纳（写进 CORE-011 做法）；③ 把 testing-strategy.md 的漂移表整表删掉 → 淘汰（表有导航价值，应改成现状）；④ 在 CI 断言 examples 跑 diff 时 `warnings` 为空 → 暂不做（属 CI 契约改动，留给后续视角评估）。
- 增量对抗审查（非独立，沿用同会话降级，环境说明见 CONFIG“可用能力”）：CORE-011 的验收补了“`rg -n "0\\.1\\.20261207" examples` 无输出”“6 个 contract 重签 ok”“recording/observed 字节不变、契约保护文件集不变”；CORE-012 的验收补了“job 名与 ci.yml 顶层 job 一致、不再出现 test-fast/test-native/matrix-os”“tactic 计数与 `selftest --only bogus` 列出的 17 个一致”。无阻断意见。
- 交规划侧事项：无（日志里没有未答复的“交给规划侧”条目）。
- 机械校验（`node docs/roadmap/tools/validate.mjs docs/roadmap`，exit 0）：任务：共 12 条；todo 2，done 9，blocked 0，frozen 1；可做：2 条；优先级：P0 0，P1 3，P2 8，P3 1；体量：S 11，M 1，L 0；S 占 92%；结果：0 问题。
- 信号：CONTINUE（待做 2 条，下一次执行从 CORE-011 开始）。

- 2026-12-25 · CORE-011 · 完成：6 个 examples manifest（hello、hello-fail、stateful、http-crud、fuzz、app-session）的 `toolchain.moon` 升到 `0.1.20261218`，并用 `contract <unit> --dir examples/<name> --write` 重签（contract 里只有 manifest 的 sha256 变化，recording 的 sha 与 bytes 不变）；6 个 unit `contract` 校验 `contract: ok (2 file(s))` exit 0；`diff hello --dir examples/hello --json` 在 `MBT_ANY_MOON_VERSION=0.1.20261218` 下 `warnings: []`、`toolchain.moon=0.1.20261218`（6 个样例同测，hello-fail 仍按设计 exit 1、fuzz 无参数 exit 2，则正常）；`rg -n "0\.1\.20261207" examples` 无输出；`docs/02-architecture/build-and-run.md:84` 与 `docs/06-ecosystem/toolchain-and-tools.md:3/77/78/81/118` 的当前工具链口径改为 `0.1.20261218`（保留 0.1.20260703/0.1.20261207 历史节点，沿用 [S-34]/[S-50]/[S-62]）；gate --affected 5 条全通过（含全套测试）。
- 2026-12-25 · CORE-011 · 环境观察：本机此刻 moon 启动很慢（`moon version` 1.2–6.8 秒，单次 CLI 8–25 秒），diff/gate 内部的 5 秒版本探测会超时并回落 `current=unknown`，此时 MF-11 仍报 `toolchain-mismatch`（消息里写明 current=unknown）；已作为视角“可观测和运维”的发现登记新任务。

- 2026-12-25 · CORE-012 · 完成：`docs/02-architecture/testing-strategy.md` 对齐现状——L2 fixture 表改为 `examples/` 实际 9 个目录（hello、hello-fail、stateful、http-crud、fuzz、text、js-semantics、from-tests、app-session）并写明覆盖点；L3 selftest 从“8 个 tactic”改为 `selftest --only` 实际列出的 17 个；§3 CI 矩阵表改为 `.github/workflows/ci.yml` 顶层 4 个 job（check-test、fmt、cli-e2e、platform-matrix）与各自内容；§5 第 91 行改为 9 个样例已完成。验收：`rg -n "hello-cli|error-paths|files-sideeffect" docs/02-architecture/testing-strategy.md` 与 `rg -n "test-fast|test-native|matrix-os" …` 均无输出；`trace --root . --check` exit 0（docs=79）；`validate docs/roadmap` 0 问题；gate --affected 5 条全通过（含全套测试）。观察（未改）：同文件 L5 的 `regress-<号>-<描述>` fixture 约定目前仓库里没有对应目录，属计划期表述，留待后续文档对齐时由规划侧决定取舍。

### 2026-12-25 · 执行 · session 4

- 完成：CORE-011、CORE-012
- 阻塞：无
- 待远程验证：无新增
- 新登记：CORE-013（P1/S/修复，当前工具链探测失败时 MF-11 不应报“不一致”）
- 补给：本泳道待做 < 3 → 用未用过的视角“可观测和运维”扫描（SWEEPS 已更新）。发现并登记 CORE-013，证据是 PATH 去掉 moon 时 `diff hello --json` 仍报 `toolchain-mismatch（manifest=0.1.20261218, current=unknown）`；本机负载下 12 次探测 8 次落 unknown 同样触发。同轮观察：testing-strategy.md L5 的 `regress-*` 约定目前没有对应目录，属计划期表述，未单独立任务。
- 每完成 10 项的三行对照（累计 done 11）：① 服务定位：CORE-011/012 让仓库自带样例与架构文档和当前工具链、实现一致，服务“可复核证据”这一定位；② 未触碰三条绝不可破：只改样例数据、契约指纹与文档，CORE-013 也只动告警分支不碰 verdict；③ 最近完成的不是 P3（CORE-010 为 P1 修复，CORE-011/012 为 P2 收尾），未见收益递减。
- 本机环境提示：moon 进程启动很慢（`moon version` 1.2–6.8 秒，单次 CLI 8–25 秒），diff/gate 的 5 秒版本探测多次超时；要确定性版本时用 `MBT_ANY_MOON_VERSION=<版本>`（ADR-0012），已记入 LESSONS。
- 信号：CONTINUE（待做 1 条：CORE-013）

- 2026-12-25 · CORE-013 · 完成：`src/core/model/pipeline.mbt` 的 MF-11 分支新增 `moon_version == "unknown" || ""` 判断——探测失败时不再报 `toolchain-mismatch`，改报 `warnings[].code="toolchain-unknown"` 与 `not_proven`「当前工具链版本无法探测（current=unknown），未比较 manifest.toolchain.moon=…（只告警；MF-11）」；`src/core/model/pipeline_test.mbt` 既有 MF-11 用例扩展断言（测试总数不变）；`docs/03-spec/manifest-format.md` MF-11 与 `docs/01-product/cli-surface.md` CS-55 各追加 unknown 分支说明。验收：PATH 只剩 `C:\Windows\System32;C:\Windows` 时 `diff hello --dir examples/hello --json` 不含 `code="toolchain-mismatch"`、含 `toolchain-unknown` 与探测失败文案、verdict 仍 pass exit 0；`MBT_ANY_MOON_VERSION=0.1.20261218` 时 `warnings: []`；`MBT_ANY_MOON_VERSION=0.1.20261207` 时仍报原文案的 `toolchain-mismatch`；gate --affected 5 条全通过（含全套测试）。
- 2026-12-25 · CORE-013 · 审查：改动落在判定高风险区 `pipeline.mbt`，但只动告警分支、不碰 verdict 计算；本环境子代理不可用（见 CONFIG“可用能力”），按同会话非独立评审核对 diff 与三条绝不可破，无阻断意见。另注：本轮门禁中“静态检查（快）”耗时 1311 秒（平时约 6.6 秒），机器负载异常，但 5 条均通过。

### 2026-12-25 · 执行 · session 5

- 完成：CORE-013
- 阻塞：无
- 待远程验证：无新增
- 新登记：无
- 补给（本泳道待做 0 < 3，补了未用视角“数据完整性”，并顺带抽查 js 后端）：
  - 数据完整性探针（scratch 夹具，未入库）：`bridge --out` 目标已有文件且无 `--force` → exit 2「目标已存在…（用 --force 覆盖）」，用户手写 `src/port.mbt` 与无关文件原样保留；`setup` 目标已有 manifest 且无 `--force` → exit 2 同款提示；损坏/截断的 `recording.jsonl` 与缺失 manifest → exit 4/3 并带文件/行号上下文；6 个样例 `contract.json` 保护 manifest 与 recording 的 sha256（CORE-011 重签后校验 ok）。均符合契约，没有发现通过价值测试的新任务。
  - js 后端抽查（用仓库已有 `_build/js/release/.../moonbit-anything.js`）：`doctor`/`info`/`diff hello` 按契约行为，`trace` 返回 `Toolchain` 3 并说明“仅支持 native 后端”；该 js 产物是 CORE-013 之前的构建，属未提交的构建产物，不算缺陷。视角“多端一致性”仍未做完整扫描。
  - 结论：补给后待做仍为 0 条 → 信号写 `REPLAN`，交规划侧重新规划（未用过的视角还剩：安全和隐私、多端一致性、看不见的内容）。
- 审查：CORE-013 触及判定高风险区，按同会话非独立评审核对；无阻断意见。
- 本机提示：本轮门禁中“静态检查（快）”耗时 1311 秒（平时约 6.6 秒），机器负载异常；5 条门禁仍全部通过。
- 信号：REPLAN

### 2026-12-25 · 增量规划 · session 6

- 触发：执行侧 session 5 结束后信号 `REPLAN`（待做 0 条；已扫视角：质量维度、用户旅程、失败模式预演、新贡献者体验、内容和文案、可观测和运维、数据完整性）。
- 体检：`validate --drift` → “文档体检：没有要处理的”；配置模式=增量，冻结窗口=无。
- 本轮视角：“安全和隐私”。证据：
  - `src/core/model/secrets.mbt` 的 private-key 分支只判 `BEGIN RSA PRIVATE KEY` / `BEGIN PRIVATE KEY`；实测 scratch 夹具（`scan <unit> --json`）`---BEGIN OPENSSH PRIVATE KEY---`、`---BEGIN EC PRIVATE KEY---`、`---BEGIN ENCRYPTED PRIVATE KEY---` 与 `github_pat_…` 都是 `total:0, ok:true, exit 0`，对照 `BEGIN RSA PRIVATE KEY`、`ghp_…`、`AKIA…` 命中 exit 1；RF-23（`docs/03-spec/recording-format.md:151`）承诺的是「PEM 私钥头」→ 登记 **CORE-014**（P0/S/修复，含现代 GitHub token 前缀）。
  - 无问题的：HTTP 代理与端口回放只绑 `127.0.0.1`（`src/core/harness/replay.mbt:809-823`）；`--diagnose` 的 env 字段只有存在性布尔；`scan` 不扫 `contract.json` 是有意取舍（RF-23 / CS-80）；`scan_unit_paths` 覆盖录制/观测/证据文件与端口源目录。
- 新增任务：CORE-014 1 条（P0/S/修复/D0）；更新 SWEEPS（安全和隐私→2026-12-25，1 条）、MATRIX（+1 对象共 22，有任务 14）、research/self.md 末尾追加本轮更新。待做 1 条 → 信号 CONTINUE。
- 六个问题（增量模式只答一遍）：① 定位不变（把程序行为搬到 MoonBit 端口并用 gate 证明未变）；② 核心价值与三条绝不可破不变，本条任务正是守住第 3 条「不泄露用户数据与凭据」；③ 当前方向的问题：`scan` 在常见私钥格式上给出 `ok:true`，属于假保证 → CORE-014；④ 低价值打磨陷阱：不加新命令、不扩样例数量、不重写带日期的历史快照；⑤ 过度设计：只改纯函数匹配并补断言，不引入依赖或规则引擎；⑥ 漏了什么：视角“多端一致性”“看不见的内容”仍未扫。
- 反直觉想法：① 改用高熵/通用检测 → 淘汰（误报高，违背 RF-23「高精度、宁漏勿误」）；② 用 `PRIVATE KEY-----` 一次性覆盖所有 PEM 头 → 采纳（CORE-014 做法，并补一条反例测试）；③ 让 `record` 写盘前自动跑 `scan` 并拒绝含密钥的录制 → 实验（先不排任务，会改变 record 契约，等有证据再议）；④ CI 对 examples 跑 `scan` → 淘汰（已有 `scan clean fixtures` 步骤）。
- 增量对抗审查（非独立，沿用同会话降级）：CORE-014 验收限定为“夹具内容命中 + rule 名 + 既有反例仍通过”，避免宽泛正则蒙过验收；不做什么里点名不改 `scan` 退出码/`scan@1` schema/扫描范围。无阻断意见。
- 交规划侧事项：无。
- 机械校验（`node docs/roadmap/tools/validate.mjs docs/roadmap`，exit 0）：任务 14 条；todo 1，done 12，blocked 0，frozen 1；可做 1 条；优先级 P0 1、P1 4、P2 8、P3 1；体量 S 13、M 1、L 0；S 占 93%；结果：0 问题。
- 信号：CONTINUE（待做 1 条：CORE-014）。

- 2026-12-25 · CORE-014 · 完成：`src/core/model/secrets.mbt` 的 private-key 规则改为 `text =~ re"-----BEGIN [A-Z ]*PRIVATE KEY-----"`（覆盖 RSA/EC/DSA/OPENSSH/ENCRYPTED/PKCS#8，`-----BEGIN CERTIFICATE-----` 不命中）；新增 GitHub 前缀 `github_pat_`（11 字符）与 `gho_/ghu_/ghs_/ghr_`（与 `ghp_` 同 4 字符规则，后缀允许字母/数字/下划线，总长 ≥40，rule 仍 `github-token`）；`secrets_test.mbt` 增 2 则测试（PEM 各格式 + 公钥/文本反例、GitHub 前缀 + 短后缀/词内反例）；`docs/03-spec/recording-format.md:151` RF-23 行写明覆盖范围。验收：scratch 夹具 `scan --json` 中 secssh/secec/secenc 命中 `private-key` exit 1、secpat 命中 `github-token` exit 1、seccert（`-----BEGIN CERTIFICATE-----`）exit 0 `ok:true`、secrsa/secghp/secaws 仍 exit 1；`moon test -p src/core/model --target native` 506/506；gate --affected 5 条全通过（首次被作业时限杀掉，重跑通过）。
- 2026-12-25 · CORE-014 · 观察（交规划侧）：新增 2 则测试让 `moon test` 计数各加 2（js 506→508、native 526→528），CONFIG 基线、NORTH-STAR 指标、research/self.md 与 traceability 中 506/526 的表述待规划侧同步。

### 2026-12-25 · 执行 · session 6

- 完成：CORE-014
- 阻塞：无
- 待远程验证：无新增
- 新登记：无
- 补给（待做 0 < 3，补了未用视角“多端一致性”静态抽查）：`go`（`cmd/moonbit-anything/commands_go.mbt:8`）、`record --http-proxy`（`http_proxy_runner.mbt:327`）、`trace`（`trace_runner.mbt:79`）在 js 后端都有明确的 Toolchain 3 守卫并说明原因；`record --inputs`/`drift`/`replay` 走 harness 桩报 Toolchain；与 help / cli-surface 的“仅 native”声明一致。没有发现通过价值测试的新任务。
- 结论：补给后待做 0 条 → 信号写 `REPLAN`，交规划侧重新规划（未用过的视角只剩“看不见的内容”）。
- 需规划侧同步：新增 2 则测试后 `moon test` 总数 506/526 → 508/528，CONFIG 基线、NORTH-STAR 指标、research/self.md 与 traceability 里的 506/526 表述待同步。
- 本机提示：本轮首次 `gate --affected` 被作业时限杀掉（CPU 负载 76%），重跑后 5 条全通过。
- 信号：REPLAN

### 2026-12-25 · 增量规划 · session 7

- 触发：执行侧 session 6 结束后信号 `REPLAN`（待做 0 条；已扫视角 9 个，只剩“看不见的内容”）。
- 体检：`validate --drift` → “文档体检：没有要处理的”；配置模式=增量，冻结窗口=无。
- 本轮视角：“看不见的内容”——检查人为不可见的信息面：`warnings`/`loosened`/`skipped` 是否都出现在人读输出或 `--json` 里。实测（PATH 去掉 moon 的夹具）人读 `diff hello` 首行“未证明：…”里包含 `当前工具链版本无法探测（current=unknown），未比较 manifest.toolchain.moon=0.1.20261218（只告警；MF-11）`，`--json` 同字段一致；没有发现被藏起来的项。至此 10 个轮换视角全部至少扫过一次。
- 同轮校基线（执行侧交接）：实测 `moon test` js 508/508、native 528/528（CORE-014 加 2 则测试）；`selftest --json` 17 类 tactic、17/17 rejected、`all_green=true`。规划侧已更新 `R/CONFIG.md`（门禁基线 508/528、质量线“全链路”补 1.7 分钟实测、“可信通过”改 17/17、测试基线 508/528）、`R/NORTH-STAR.md`（假设 2 的 8/8→17/17、假设 4 与指标行 506/526→508/528）、`R/MATRIX.md`、`R/research/self.md`。
- 新增任务：**CORE-015**（P2/S/收尾）—— `README.md:10` 的 506/506、526/526 同步为 508/508、528/528（README 是产品文档，留给执行侧改）；待做 1 条 → 信号 CONTINUE。
- SWEEPS：看不见的内容→2026-12-25，0 条；10 个视角全部用过一轮（MATRIX 已注明“未用过的视角：无”）。
- 六个问题：① 定位不变（把程序行为搬到 MoonBit 端口并用 gate 证明未变）；② 核心价值与三条绝不可破不变；③ 当前方向的问题：仓库当前事实数字（测试总数、selftest 类数）在多处文档里仍是旧值，会让读者怀疑门禁是否真跑过 → 本轮校基线 + CORE-015；④ 低价值打磨：不新增命令、不扩样例、不重写带日期的历史记录（traceability W 行与 status-audit 保留旧数）；⑤ 过度设计：不引入自动同步脚本，只改数字并在验收里给 rg 命令；⑥ 漏了什么：10 个视角都已扫过，下一轮如仍无新证据，可按规划流程考虑写 `DONE`。
- 反直觉想法：① 把 506/526 这类数字从文档里全部删掉只留“门禁为准”→ 淘汰（读者需要可核对的当前值）；② 让 `gate` 把测试总数写进报告并让文档引用它 → 实验（会扩 `report@1` schema，收益暂不明确，先记下）；③ 给 `selftest` 的 tactic 数写进 README 首屏 → 淘汰（README 已够长，`--help` 与 arch 文档已写 17 类）。
- 增量对抗审查（非独立，沿用同会话降级）：CORE-015 验收同时给“旧数字零命中”和“新数字命中”两条 rg，避免只删不写；不做什么点名不改历史记录。CONFIG/NORTH-STAR 的数字以本轮实测命令输出为准（`Total tests: 508/528`、`17 rejected`）。无阻断意见。
- 交规划侧事项：已在本轮处理（执行侧 session 6 的“需规划侧同步”）。
- 机械校验（`node docs/roadmap/tools/validate.mjs docs/roadmap`，exit 0）：任务 15 条；todo 1，done 13，blocked 0，frozen 1；优先级 P0 1、P1 4、P2 9、P3 1；体量 S 14、M 1、L 0；结果：0 问题。
- 信号：CONTINUE（待做 1 条：CORE-015）。

- 2026-12-25 · CORE-015 · 完成：`README.md:10` 的测试计数从 506/506、526/526 改为 508/508、528/528（日期保持 2026-12-25）；验收：`rg -n "506/506|526/526|506/526" README.md` 无输出、`rg -n "508/508|528/528" README.md` 命中第 10 行；`trace --root . --check` exit 0（docs=79）；`validate docs/roadmap` 0 问题；gate --affected 其余 4 条通过，「测试（全）」的红是 proc_capture_test 的负载抖动（单独重跑通过，已登记 CORE-016）。

### 2026-12-25 · 执行 · session 7

- 完成：CORE-015
- 阻塞：无
- 待远程验证：无新增
- 新登记：CORE-016（P1/S/修复，proc_capture 原生测试在负载高时因 moon 启动超时失败）
- 门禁与判定：CORE-015 的 `gate --affected` 里「测试（全）」在 `src/core/proc_capture/proc_capture_test.mbt:52` 失败（`528, passed: 527, failed: 1`）；该文件未改、单独重跑 `moon test --target native -p src/core/proc_capture` 5/5 通过，判定为负载相关不稳定（本机 `moon version` 负载下 1.2–6.8 秒），与 README 改动无关，按提示词 §4.6 可合并、按 §5 登记 CORE-016 并在 LESSONS 记一行；收尾整套门禁重跑以结果为准。
- 视角用尽：10 个轮换视角都已在 2026-12-25 各扫过一轮（SWEEPS / MATRIX），本轮没有可选的未用视角，不凑数；CORE-016 是本轮门禁失败产生的任务，待做 1 条 → 信号 CONTINUE。
- 信号：CONTINUE

- 2026-12-25 · session 7 · 收尾整套门禁两次重跑才全过：第一次在 `src/core/harness/replay_test.mbt:322`（W176 stdin 占位符，spawn node，`timeout 20000`）假红，单独重跑 `moon test --target native -p src/core/harness` 6/6 通过；判定与 CORE-016 同根因，已把 CORE-016 的证据/涉及文件/验收扩到 harness 测试（标题保留原名以维持台账一致）。另修正 CORE-016 卡片字段名为“做法：”（第一版写成“做法（…）”，validate 报 P0/P1 卡缺“做法”）。整套门禁在 `7d37bd3` 5 条全通过。

- 2026-12-26 · CORE-016 · 完成：`src/core/proc_capture/proc_capture_test.mbt` 的“C4 native run”不再 spawn `moon version`，改用 `probe_capture_command()`（Windows `cmd /C echo moon`、其它平台 `sh -c echo moon`，`#cfg(all(target="native", platform="windows"))` 分派），超时 30s→60s，失败分支用 `capture_outcome_detail` 打印捕获变体（completed / timed out / spawn failed）与 stdout/stderr 片段，不再有裸 `assert_true(false)`；`src/core/harness/replay_test.mbt` 的 W176 回放测试把 `timeout` 20000→60000，并在 stdout 缺 `in.txt` 时 `fail` 打印 observed 行前 240 字符。验收：`moon test --target native -p src/core/proc_capture` 连跑 3 次均 5/5、`-p src/core/harness` 连跑 3 次均 6/6；未新增测试函数（计数仍为 508/528）；gate --affected 5 条全通过。

### 2026-12-26 · 执行 · session 8

- 完成：CORE-016
- 阻塞：无
- 待远程验证：无新增
- 新登记：无
- 补给：10 个轮换视角都已在 2026-12-25 各扫过一轮，SWEEPS 里没有未用过的视角可选，不重复凑数；待做 0 条 → 信号写 `REPLAN`，交规划侧决定再扫一轮还是收尾。
- 备注：CORE-016 的修法走了卡片做法①（换成各平台自带轻量程序）并叠加诊断输出；两处原生测试都连跑 3 次通过，收尾整套门禁再确认一次。
- 信号：REPLAN

### 2026-12-26 · 增量规划 · session 8（合回检查 + 收尾）

- 触发：执行侧 session 8 结束后信号 `REPLAN`（待做 0 条；10 个视角都已在 2026-12-25 扫过一轮）。
- 合回检查（满足触发条件：`dev-loop` 比 `main` 多 63 个提交 > 50，且 P0 刚清零）：`node docs/roadmap/tools/merge-check.mjs docs/roadmap` → 无阻断项；唯一“注意”是信号 REPLAN（本轮处理，见下）；可快进（`main` 分叉后无新提交，未检出在任何工作目录）。产出：`R/reports/merge-back-2026-12-26.md`（已登记 `docs/INDEX.md`，状态行齐全），`R/HUMAN-QUEUE.md` 新增 D2 条目 **H-04**（合回 dev-loop → main，含 5 分钟动作与合完核对步骤）。
- 收尾镜头（核对“当前口径”类数字）：`docs/04-process/traceability.md:29` 的当前口径仍是 `tests=509`、`docs=78`，`:372` 合计仍是 js 506/526（CORE-014 新增 2 则测试、本轮新增合回报告后应为 tests=511、docs=80，js 508/528 已由 CORE-015 同步到 README、session 7 同步到 R）→ 登记 **CORE-017**（P2/S/收尾）交执行侧同步。
- 体检：`validate --drift` 没有要处理的；配置模式=增量；外部调研沿用 30 天内的结论（sources.md 2026-12-25）。
- 新增任务：CORE-017 1 条（P2/S/收尾/D0）→ 待做 1 条 → 信号 CONTINUE（本轮仍找到通过价值测试的任务，不写 DONE）。
- 六个问题：① 定位不变（把程序行为搬到 MoonBit 端口并用 gate 证明未变）；② 核心价值与三条绝不可破不变；③ 当前方向的问题：代码与 R 侧基线已同步，但仓库自检文档的“当前口径”还写旧数字（CORE-017），合回决定权在人（H-04）；④ 低价值打磨：不扩功能、不加命令、不重写历史记录；⑤ 过度设计：不加自动同步脚本，验收用 trace 与 rg；⑥ 漏了什么：本地 AI 可做的事已基本清空——待做只剩 1 条文档同步、CORE-006 冻结、人工队列 H-01~H-04；下一轮若无新任务可按流程写 DONE。
- 反直觉想法：① 把 traceability 的“当前口径”改成只写“见 trace 输出”不带数字 → 淘汰（读者仍需要可核对的当前值，每次跑命令反而增加负担）；② 给 trace 加 `--write` 自动回写文档数字 → 实验（会改 CLI 契约，收益不明确，先记下）；③ 顺手在 H-04 里建议打 tag / 做发布准备 → 淘汰（发布是 D2 且 `moon.mod` 命名空间还待 H-01）。
- 增量对抗审查（非独立，沿用同会话降级）：合回报告第 6 节的核对命令都是本机可跑命令（`git merge-base --is-ancestor 33e144e main`、整套门禁、validate）；H-04 的 8 个字段都填了“不做的后果/替代路径/为什么 AI 做不了”；CORE-017 的验收同时限“旧数字只允许在历史 W 行”“新数字命中合计行”，避免只删不写。无阻断意见。
- 交规划侧事项：无。
- 机械校验（`node docs/roadmap/tools/validate.mjs docs/roadmap`，exit 0）：任务 17 条；todo 1，done 15，blocked 0，frozen 1；优先级 P0 1、P1 5、P2 10、P3 1；体量 S 16、M 1、L 0；结果：0 问题。
- 信号：CONTINUE（待做 1 条：CORE-017）。

- 2026-12-26 · CORE-017 · 完成：`docs/04-process/traceability.md:29` 的当前口径改为 2026-12-26 复核（`tests=511`、`docs=80`，files/rules/mentioned/untraced 与 dangling 计数不变）；`:372` 合计改为“507 个共享测试（js 508/508、native 528/528）”，native-only 21 个 = `platform_native_test` 2 + `proc_capture_test` 2 + `harness/replay_test` 6 + `examples/js-semantics` 8 + `examples/from-tests` 1 + `examples/stateful` 2，js-only 1 个 = `platform_js_test`（按 `test "` 行数与 `#cfg` 属性实际重数，507+1=508、507+21=528）；尾注改为 2026-12-26 复核 js 508/508、native 528/528、tests=511、docs=80。验收：`trace --root . --check` 输出 tests=511/docs=80 与 §3 一致；`rg "506/506|526/526"` 只命中历史 W 行（333、363–368）；`rg "508/508"` 命中合计行 372；gate --affected 5 条全通过。

### 2026-12-26 · 执行 · session 9

- 完成：CORE-017
- 阻塞：无
- 待远程验证：无新增
- 新登记：无
- 补给：10 个轮换视角都已在 2026-12-25 扫过一轮，SWEEPS 没有未用视角可选；待做 0 条 → 信号 `REPLAN`。
- 当前剩下的事：人工队列 H-01（moon.mod/发布）、H-02（推送与远端 CI）、H-03（OSC 规则确认）、H-04（把 dev-loop 合回 main，报告 `docs/roadmap/reports/merge-back-2026-12-26.md`）；CORE-006 冻结（触发条件未满足）。
- 信号：REPLAN

### 2026-12-26 · 增量规划 · session 10（收尾）

- 触发：执行侧 session 9 结束后信号 `REPLAN`（待做 0 条；CORE-017 已是最后一条）。
- 本轮检查：`validate --drift` → “没有要处理的”；`validate --ready` 只有冻结的 CORE-006；源码里 `TODO/FIXME/待补` 只命中 `bridge.mbt` 生成物中“未实现桩必须 raise”的预期文案；10 个轮换视角都在 2026-12-25 各扫过一轮；外部调研结论（`docs/00-research/sources.md` S-01~S-65，2026-12-25）在 30 天内可直接沿用；`dev-loop` 现比 `main` 多 68 个提交（合回报告 `reports/merge-back-2026-12-26.md` 的“63 个”是当时时点，合回命令仍为快进，H-04 里保留该报告引用）。
- 规划侧补齐 `R/CONVENTIONS.md` 的“待补”领域：目录和命名、状态和数据流、接口契约、错误处理和日志、性能预算、依赖；每条都按现有代码多数写法与已有规格（`docs/03-spec/`、`cli-surface.md`、`perf_large_test`、ADR-0013）提取，不新立规范；领域索引改为“已写全部、无待补”。
- 本轮没有找到通过价值测试的新任务（0 条）→ 按 `references/plan.md` §8.4 把信号写 `DONE`（条件已满足：增量模式走完，10 个视角自上次检查点起都扫过至少一遍，外部调研 30 天内可沿用，本轮新增 P0–P2 为 0 条 < 5% 饱和线）。
- 六个问题（最终）：① 定位不变——把任意程序的可观察行为录下来、在 MoonBit 端口回放并用 gate 证伪“行为未变”，每条 pass 同时给出 not_proven；② 核心价值与三条绝不可破不变；17 条任务里 CORE-014 直接守住第 3 条“不泄露用户数据与凭据”；③ 当前方向：本地 AI 可做的事已清空，剩下的都是人手里的动作（H-01 发布、H-02 远端 CI、H-03 规则确认、H-04 合回 main）；④ 低价值打磨：不新增命令/样例/自定义工具；⑤ 过度设计：`R/tools` 零依赖、规划产物随代码进仓库；⑥ 漏了什么：10 个视角已全覆盖，若合回或发布后出现新证据（远端 CI 失败、真实用户反馈、发布所需改动）再开新一轮。
- 重开条件（写进 state.json）：H-04 合回后按 merge-back 第 4 节确认（`git merge-base --is-ancestor 608cfca main`，确认后把 H-04 移到“已处理”）；H-01 发布、H-02 远端 CI、H-03 规则确认任一有结果可带着新证据重开规划；CORE-006 的触发条件满足时解冻。
- 机械校验（`node docs/roadmap/tools/validate.mjs docs/roadmap`，exit 0）：任务 17 条；todo 0，done 16，blocked 0，frozen 1；可做 0 条；优先级 P0 1、P1 5、P2 10、P3 1；体量 S 16、M 1、L 0；结果：0 问题。
- 信号：DONE（有 4 条人工队列与 1 条冻结任务；它们不是本地可做任务）

### 2026-12-26 · 增量规划 · session 11（DONE 后重开一轮检查）

- 触发：上一轮（session 10）把信号写成 `DONE`；用户再次说“推进项目”。按 skill 的“判断先行”重新取证，不凭上一轮结论直接复读。
- 检查：git 状态干净、仍在 `dev-loop`；`main` 仍是 `60b5bbe`（H-04 未做、无 remote、人工队列“已处理”为空）；`validate --drift` 没有要处理的；10 个视角在 2026-12-25 扫过一轮，但上一轮收尾只看了 R 与 traceability；这一轮补了仓库其它“当前状态”文档 → 在**收尾/内容和文案**镜头下找到一条新证据。
- 新证据：`docs/05-roadmap/milestones.md:6` 写“M3 进行中（1 项验收未勾选）；M4 / M5 未开始”，而全文件没有任何 `- [ ]`（`:96`、`:98` 的 M3 两条验收都已 `[x]`）；`:86` 标题仍是“（进行中）”；`:7` 证据行仍是 js 506/526（现 508/528）；`:102-110` 的 M4/M5 交付项在 CLI 与 examples 里已存在 → 登记 **CORE-018**（P2/S/收尾）。
- 新增任务：CORE-018（1 条，P2/S/收尾/D0）→ 按 plan §8.4 “有可做的任务，信号写 CONTINUE”，把 `DONE` 改为 `CONTINUE`。
- 六个问题：① 定位不变；② 核心价值与三条绝不可破不变；③ 当前方向的问题：里程碑首屏与实际进度自相矛盾，会让评审误判项目阶段 → CORE-018；④ 低价值打磨：不扩功能、不加命令；⑤ 过度设计：不加检查脚本，验收用 rg 与 trace；⑥ 漏了什么：上一轮 DONE 的判定基于“10 视角已扫”但未把仓库里所有“当前状态”类文档逐份对过；本轮补了这一类，若执行完 CORE-018 再无新证据可再写 DONE。
- 反直觉想法：① 把 milestones.md 首屏状态行整段删掉，只留各里程碑小节 → 淘汰（外部评审需要一眼看到当前阶段）；② 给 milestones.md 加自动生成状态（从 docs/roadmap 汇总）→ 淘汰（两套规划体系并存，生成器会引入维护成本）；③ 把 M4/M5 直接划成“已完成”→ 否决（M4/M5 没有定义验收门槛，只能如实写“交付项已落地/未落地”）。
- 增量对抗审查（非独立，沿用同会话降级）：CORE-018 验收用“全文件无 `- [ ]`”“无‘进行中/未勾选’字样”“508/528 命中首屏、506/526 不再命中首屏”三条可执行判据，并禁止改验收条目本身；不做什么点名不动历史记录与代码。无阻断意见。
- 机械校验（`node docs/roadmap/tools/validate.mjs docs/roadmap`，exit 0）：任务 18 条；todo 1，done 16，blocked 0，frozen 1；优先级 P0 1、P1 5、P2 11、P3 1；体量 S 17、M 1、L 0；结果：0 问题。
- 信号：CONTINUE（待做 1 条：CORE-018）。

- 2026-12-26 · CORE-018 · 完成：`docs/05-roadmap/milestones.md` 首屏改为 2026-12-26 复核——M0–M3 已完成（M3 两条验收均已勾选）、M4 的交付项已落地（`examples/stateful`、`examples/http-crud`、`examples/app-session`、`examples/fuzz`）、M5 的 `contract`/`prove`/`bench` 子命令已实现而 `moon prove`/Why3 实验未验证、M4/M5 没有单独定义验收门槛；`:86` 标题改“M3 — bridge + agent 集成——已完成”；`:7` 证据行测试数改 js 508/508、native 528/528；`docs/05-roadmap/contest-fit.md:16` 测试数改 508/528、`:79` 改“M0–M3 已落地（9 样例）”。验收：`rg "\[ \]"` 无输出、`rg "进行中|未勾选"` 两文件均无输出、`rg "508/508"` 命中里程碑第 7 行、`rg "506/506|526/526"` 两文件均无输出；`trace --root . --check` exit 0；gate --affected 5 条全通过。

### 2026-12-26 · 执行 · session 10

- 完成：CORE-018
- 阻塞：无
- 待远程验证：无新增
- 新登记：无
- 补给：10 个轮换视角都已用过，SWEEPS 没有未用视角；待做 0 条 → 信号 `REPLAN`。
- 剩余：人工队列 H-01（发布）、H-02（远端 CI）、H-03（OSC 规则确认）、H-04（合回 main，报告 `docs/roadmap/reports/merge-back-2026-12-26.md`）；CORE-006 冻结。
- 信号：REPLAN

### 2026-12-26 · 增量规划 · session 12（REPLAN 后重扫一轮）

- 触发：执行侧 session 10 结束后信号 `REPLAN`（待做 0 条，CORE-018 已是最后一条）。
- 检查：git 干净、仍在 `dev-loop`；`main` 仍 `60b5bbe`（H-04 未做、无 remote、人工队列“已处理”为空）；`validate --drift` 没有要处理的；`validate --ready` 只有冻结 CORE-006。
- 本轮把上一轮没扫完的“当前状态/未勾选”逐个对完：
  - `milestones.md`、`contest-fit.md`、`traceability.md`、`testing-strategy.md`、`build-and-run.md`、`toolchain-and-tools.md`、README、`CONFIG.md`、`NORTH-STAR.md`、`MATRIX.md`、`self.md`：已在 session 4–11 对齐，本轮复核无新矛盾（`rg "506/506|526/526"` 只剩带日期的历史行）。
  - 剩余未勾选复选框全在 `docs/04-process/ddr.md`（28–50 行）与 `docs/06-ecosystem/contribution-charter.md`（80–86 行）：这两处是按轮次/按提交逐条勾的流程模板（MATRIX 已注明“不是仓库待办”），不是当前状态声明；本轮维持原判，不改。
  - `docs/05-roadmap/contest-fit.md:65–67` 三条 `- [ ]` 是官网未规定、需主办方确认的规则，已挂人工队列 H-03，不是本地任务。
  - `docs/01-product/prd.md`：没有当前状态/数字类断言（`rg 未实现|计划中|待补|尚未|506|526` 零命中）；`docs/02-architecture/architecture.md` §6 的未验证项都带明确日期与 W 号（wasm-gc/并发锁/跨平台锁语义等，属真实未验证，不是陈旧表述）。
  - 规划侧自己的索引小账：`docs/INDEX.md:4` 的“最后更新”仍是 2026-12-25（昨天已加 12-26 的 merge-back 报告行），本轮顺手改为 2026-12-26。
- 本轮没有找到通过价值测试的新任务（0 条）→ 按 `plan.md` §8.4 再次把信号写 `DONE`；本轮已把“当前状态”类文档整体核过一遍，仓库里剩下的待办只有：人工队列 H-01（moon.mod/发布）、H-02（推送与远端 CI）、H-03（OSC 规则确认）、H-04（合回 main）与冻结的 CORE-006。
- 六个问题：① 定位不变；② 核心价值与三条绝不可破不变；③ 当前方向：本地 AI 可做的事已清空，继续“推进项目”需要人先做 H 项之一（合回/推送/发布/确认规则）带来新证据；④ 低价值打磨：不新增命令、样例、脚本，不再改流程模板复选框；⑤ 过度设计：不加自动同步检查；⑥ 漏了什么：无已知未扫视角（10 个都在 2026-12-25 覆盖），无未核对的“当前状态”文档。
- 重开条件（写进 state.json）：H-01/H-02/H-03/H-04 任一有结果；CORE-006 触发条件满足；仓库出现新证据（远端 CI 失败、发布/赛事要求变化、用户反馈）。
- 机械校验（`node docs/roadmap/tools/validate.mjs docs/roadmap`，exit 0）：任务 18 条；todo 0，done 17，blocked 0，frozen 1；优先级 P0 1、P1 5、P2 11、P3 1；体量 S 17、M 1、L 0；结果：0 问题。
- 信号：DONE

### 2026-12-26 · 增量规划 · session 13（DONE 后复核：刷新构建与冒烟证据）

- 触发：用户再次说“推进项目”，`state.json` 仍是 `DONE`（session 12）。
- 检查：git 干净、仍在 `dev-loop`；`dev-loop` 现领先 `main` 76 个提交（`main` 仍 `60b5bbe`、无 remote、人工队列“已处理”为空）；`validate --drift` 没有要处理的。
- 刷新证据（本机 2026-12-26，HEAD `535dadc`）：`moon build --target native --release` exit 0（产出 CLI 与 4 个原生端口 exe：from-tests/http-crud/js-semantics/stateful）；`moon build --target js --release` exit 0（产出 `moonbit-anything.js`）；用 release 二进制在 `MBT_ANY_MOON_VERSION=0.1.20261218` 下冒烟：`diff hello` exit 0（`verdict=pass cases=1 matched=1`）、`diff hello-fail` exit 1（`verdict=fail`，`case c0001 kind=exit`）、`contract hello` → `contract: ok (2 file(s))`、`selftest --json` → `all_green=true`（17/17 rejected）。CONFIG 质量线“可复现构建”的证据由 W229/W235 刷新到本次 HEAD。
- 账目修正：`R/HUMAN-QUEUE.md` H-04 的“63 个提交”改为“当时 63、现 76”；`R/reports/merge-back-2026-12-26.md` 末尾追加补记（76 个提交、`last_good` `685a186`、核对命令改 `git merge-base --is-ancestor 685a186 main`、含本轮 release build 与冒烟结果）。
- 本轮没有找到通过价值测试的新任务（0 条）→ 信号维持 `DONE`；剩余仍只有人工队列 H-01~H-04 与冻结的 CORE-006。
- 机械校验（`node docs/roadmap/tools/validate.mjs docs/roadmap`，exit 0）：任务 18 条；todo 0、done 17、blocked 0、frozen 1；结果：0 问题。
- 信号：DONE

### 2026-12-26 · 增量规划 · session 14（DONE 后：H-01 发布准备复核）

- 触发：用户再次说“推进项目”，`state.json` 仍是 `DONE`。
- 顺手审查：`skills/`（README + 3 个 SKILL.md）与 `action.yml` 没有陈旧引用（`mba` 别名、`replay`/`reduce`/`contract` 内建、`--allow-fallback` 未接线、不再有 `driver.mjs`、`scan` 脱敏步骤都写对了；`action.yml` 用 `0.1.20261218` 与 `--target native --release` 产物路径一致）。
- H-01 可逆准备复核（`moon publish --dry-run`，2026-12-26）：`Warning: 'repository' field is not set or empty in module manifest`；随后打包 zip、解包到 `_build/publish/verify/...` 并 `moon check` → `Check passed`；最后被服务端拦住：`403 Forbidden, detail: User mismatch: The username in the module config file (moonbit-anything) does not match the authenticated user's username (...)`。结论：① 打包本身可通过；② 本机已有 mooncakes 登录态；③ 只差把 `moon.mod` 的 `name` 换成已登录账号的用户名、并补 `repository`（用户名/仓库 URL 是人的公开身份，未写进仓库；发布 `moon publish` 仍是人做的 D2）。工作区在 dry-run 后仍干净（`_build/publish` 被忽略）。
- 更新：`R/HUMAN-QUEUE.md` 的 H-01 第一动作/默认建议按实测改写（先用 dry-run 看 403 指出的账号再改 `name` 与 `repository`）；H-04 的核对命令从 `33e144e` 同步为 `685a186`（与 merge-back 报告补记一致）。
- 本轮仍无本地可做任务（0 条）→ 信号维持 `DONE`。
- 机械校验（`node docs/roadmap/tools/validate.mjs docs/roadmap`，exit 0）：任务 18 条；todo 0、done 17、blocked 0、frozen 1；结果：0 问题。
- 信号：DONE

### 2026-12-26 · 增量规划 · session 15（DONE 后：全链路端到端复跑）

- 触发：用户再次说“推进项目”，`state.json` 仍是 `DONE`。
- 做了什么：按 NORTH-STAR 的“全链路：从零创建一个端口并通过 gate”指标，用当前 HEAD（`8f659b3`）在新 scratch 目录 `m3flow/` 把 README 的从零流程重跑了一遍（复用上次 m3-trial 的原程序 `original.mjs`、输入集 `input-set.json` 与端口实现，只重跑工具链步骤，入口用 release 二进制 + `MBT_ANY_MOON_VERSION=0.1.20261218`）：
  - `record m3-trial --inputs … --entry original.mjs --observed … --target native --pin-clock …` → `captured 3 action(s)`，写出 recording/manifest/contract；
  - `bridge m3-trial --dir … --out skeleton --force` → `wrote 4 file(s)`；
  - `moon build --target native --release <port>` → exit 0；
  - `replay recording.jsonl --entry <port exe> --out observed.jsonl` → `wrote 3 action(s)`；
  - `diff m3-trial --dir …` → `verdict=pass cases=3 matched=3 diff=0`，exit 0；
  - `gate m3-trial --dir … --port <port>` → `verdict=pass`，exit 0，`not_proven` 里没有“端口构建/测试：未执行”（说明 build/test 证据确实跑到了）。
  - CLI 六步合计约 4 秒（不含端口编译）；与 CORE-003 记的 1.7 分钟 / 30 分钟门槛相比余量充足。工作区仍干净（全部产物在 scratch）。
- 结论：CORE-010（bridge 类型推断）、CORE-011（manifest/contract 重签）、CORE-013（MF-11 文案）、CORE-014（scan）这些改动之后，从零录制的完整链路仍然跑通；北极星核心指标有 2026-12-26 的新证据。
- 本轮没有找到通过价值测试的新任务（0 条）→ 信号维持 `DONE`。
- 机械校验（`node docs/roadmap/tools/validate.mjs docs/roadmap`，exit 0）：任务 18 条；todo 0、done 17、blocked 0、frozen 1；结果：0 问题。
- 信号：DONE

### 2026-12-26 · 增量规划 · session 16（DONE 后：处理 merge-check 阻断项）

- 触发：用户再次说“推进项目”，`state.json` 仍是 `DONE`；重跑 `node docs/roadmap/tools/merge-check.mjs docs/roadmap`（此前只在 63 个提交时跑过一次）发现 **1 项阻断**：
  - `阻断 整套门禁：last_good（685a186）之后还改了 1 个规划目录以外的文件，这些改动没有整套门禁的证据：先在 dev-loop 上跑一次整套门禁`
  - 原因：session 12 把 `docs/INDEX.md:4` 的“最后更新”改成 2026-12-26，`docs/INDEX.md` 不在 `docs/roadmap` 下；当时只跑了 `validate`/`trace`，没跑整套门禁并更新 `last_good`。
- 处理（按 merge-back 阻断处理表“在集成分支上跑一次整套门禁，通过后更新 last_good”）：在 `af4db18` 上跑 `node docs/roadmap/tools/gate.mjs docs/roadmap --retry` → 5/5 全通过（静态检查 0.7s、测试（全）2.7s、文档自检 0.2s、规划校验 0.1s、规范规则 0.3s）；`state.json` 的 `last_good` 由 `685a186` 更新为 `af4db18`；`merge-check` 复跑无阻断项（79 个提交、可快进、main 未检出、规划目录以外 40 files changed / 删除 0）。
- 账目同步：`R/HUMAN-QUEUE.md` H-04 改“现 79 个提交”与核对命令 `git merge-base --is-ancestor af4db18 main`；`R/reports/merge-back-2026-12-26.md` 追加“再补记（session 16）”。
- 本轮仍无本地可做任务（0 条）→ 信号维持 `DONE`。
- 机械校验（`node docs/roadmap/tools/validate.mjs docs/roadmap`，exit 0）：任务 18 条；todo 0、done 17、blocked 0、frozen 1；结果：0 问题。
- 信号：DONE

### 2026-12-26 · 增量规划 · session 17（DONE 后：js 后端冒烟 + 合回状态复核）

- 触发：用户再次说“推进项目”，`state.json` 仍是 `DONE`。
- js 后端冒烟（`moon run --target js cmd/moonbit-anything -- …`，`MBT_ANY_MOON_VERSION=0.1.20261218`，2026-12-26）：
  - `selftest --json` → 17 类 tactic、17/17 `rejected`、`all_green=true`（`docs/05-roadmap/milestones.md:7` 写的“selftest 17/17 rejected（native 与 js 实测）”在 js 后端也成立）；
  - `diff hello --dir examples/hello --json` → `verdict=pass`、`warnings: []`，exit 0；
  - `info hello --json` → `moon` 为 `0.1.20261218`；
  - `contract hello --dir examples/hello` → `contract: ok (2 file(s))`，exit 0。
- 合回状态复核：`node docs/roadmap/tools/merge-check.mjs docs/roadmap` → 无阻断项（`dev-loop` 比 `main` 多 81 个提交、可快进、`last_good` `af4db18` 与代码一致、规划目录以外 40 files changed / 删除 0）。
- 本轮没有找到通过价值测试的新任务（0 条）→ 信号维持 `DONE`。
- 机械校验（`node docs/roadmap/tools/validate.mjs docs/roadmap`，exit 0）：任务 18 条；todo 0、done 17、blocked 0、frozen 1；结果：0 问题。
- 信号：DONE

### 2026-12-26 · 增量规划 · session 18（DONE 后：记录 skill 反馈 SF-002）

- 触发：用户再次说“推进项目”，`state.json` 仍是 `DONE`；本轮没有新任务（仓库状态与上一轮一致：git 干净、`main` 60b5bbe、人工队列 H-01~H-04 未处理）。
- 做了什么：把连续几轮“DONE 后用户仍说继续”暴露的 skill 规则空白记成反馈 **SF-002**（`docs/roadmap/SKILL-FEEDBACK.md`）：① SKILL.md 判断表缺 `DONE` 一行（信号 DONE 且用户仍要求推进时怎么办）；② plan.md §8.4 写 `DONE` 前应先全量对照仓库里“当前状态/统计/勾选”的文档（本项目第一次 DONE 就是被 milestones/contest-fit 的过期表述推翻的）。
- 结论：本地可做任务仍 0 条 → 信号维持 `DONE`；待人工项不变（H-04 合回、H-02 远端 CI、H-01 发布、H-03 OSC 规则确认）。
- 机械校验（`node docs/roadmap/tools/validate.mjs docs/roadmap`，exit 0）：任务 18 条；todo 0、done 17、blocked 0、frozen 1；结果：0 问题。
- 信号：DONE

### 2026-12-26 · 执行 · session 19（用户明确指示：执行 H-04、尝试 H-02）

- 触发：用户明确指示执行 H-04（合回主分支）与 H-02（推送并跑远端 CI），视为人对这两项 D2 的授权。
- H-04：先在 `dev-loop` 落本账目提交，再 `git switch main && git merge --ff-only dev-loop`（fast-forward，无冲突；`main` 从 `60b5bbe` 前进到本提交）；核对 `git merge-base --is-ancestor af4db18 main` exit 0；在 `main` 上跑整套门禁 5/5 通过；切回 `dev-loop`；`HUMAN-QUEUE.md` 的 H-04 移到「已处理」。
- H-02：尝试但无法完成——`git remote -v` 为空（没有远端）、`gh auth status` 未登录任何 GitHub 主机；按规则不自行创建远端仓库或登录账号。已把前置步骤（`gh auth login` + `git remote add origin <仓库 URL>`）写回 H-02 行，仍需人提供远端与登录态。
- 对 R 的影响：`R/HUMAN-QUEUE.md`（移 H-04、更新 H-02 前置、已处理记两条）；其余不变；本地可做任务仍 0 条 → 信号维持 `DONE`。
- 机械校验（`node docs/roadmap/tools/validate.mjs docs/roadmap`，exit 0）：任务 18 条；todo 0、done 17、blocked 0、frozen 1；结果：0 问题。
- 信号：DONE

### 2026-12-26 · 执行 · session 20（用户指示：写入 moon.mod 的 name/repository，完成 H-01 准备）

- 触发：用户明确指示“把 `moon.mod` 的 name 改成 `wqbcs/moonbit-anything`，repository 填 `https://github.com/wqbcs/moonbit-anything`”。
- 改动：`moon.mod` 的 `name` = `wqbcs/moonbit-anything`、`repository` = `https://github.com/wqbcs/moonbit-anything`、文件头注释更新；模块改名后同步包内引用：`cmd/moonbit-anything/moon.pkg`（3 处）与 `src/core/harness/moon.pkg`（2 处）由 `moonbit-anything/moonbit-anything/…` 改为 `wqbcs/moonbit-anything/…`；`moon check` 重新生成 7 个 `pkg.generated.mbti`（包路径头同步）。文档：`docs/05-roadmap/contest-fit.md:77` 从“⚠️ 当前占位”改为“✅ `wqbcs/moonbit-anything`（2026-12-26 写入，dry-run 202 Accepted）”；`R/HUMAN-QUEUE.md` 的 H-01 行改为“只剩 `moon publish`”。
- 验证：`moon check --target js --deny-warn` 与 `--target native --deny-warn` exit 0；改动后整套门禁 5/5 通过（静态检查 / 测试（全） / 文档自检 / 规划校验 / 规范规则）；`moon publish --dry-run` → **`Server status: 202 Accepted`**（不再 403、不再报 repository 为空），本地打包 `wqbcs-moonbit-anything-0.0.1.zip` 并解包 `Check passed`。
- 后续：`moon publish` 是 H-01 最后一个 D2 动作，留给人执行；`dev-loop` 现在在 `main`（`a4fb693`）之后新增了本次模块名/仓库改动，人可再按 `git switch main && git merge --ff-only dev-loop` 追平，或等 H-02 配好远端后一起推。
- 机械校验（`node docs/roadmap/tools/validate.mjs docs/roadmap`，exit 0）：任务 18 条；todo 0、done 17、blocked 0、frozen 1；结果：0 问题。
- 信号：DONE
