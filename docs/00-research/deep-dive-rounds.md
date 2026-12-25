# 深度调研轮次日志（R1–R61）

> 状态：Approved · 快照：2026-12-22
> 目的：记录每一轮"问什么 → 查什么 → 发现了什么 → 改了哪份文档"，保证后续任何人能重放这次调研。
> 只写**有证据**的结论；证据缺失的写"未验证"。
>
> ⚠️ **事故记录**：本文件曾在 R61 期间被一次失败的重写脚本截断为 0 字节（`io.open(...,'w')` 先截断后写入失败）。
> 现内容为**据原始结论重建**，轮次结论与证据编号（S-xx）保持原样；具体措辞可能与初版略有差异。

## 第一轮（R1–R12）：对标与生态摸底

| 轮次 | 问题 | 查询对象 | 关键发现 | 影响的文档 |
| --- | --- | --- | --- | --- |
| **R1** | 对标仓库交付了什么？ | rust-anything 文件树 [S-01][S-20] | 4,715 文件：`action.yml`、`.mcp.json`、agent 插件清单、`crates/js-compat`（JS 语义 oracle）、`demo/fixtures/<lang>-rs/`、`DECISIONS.md`、27 种语言 README | 交付项补 Action/MCP/插件/fixtures |
| **R2** | 它的产品原则？ | `DECISIONS.md` [S-20] | D1 工具由 agent 驱动、不自己调模型；D2 TS/JS 先行（C/C++/Python 已拥挤）；D3 core + 每源语言一插件；D4 用目标语言写工具；D5 shadow mode | PRD 价值主张、架构目录约定、ADR-0002 |
| **R3** | 用例数据长什么样？ | `cases.jsonl`（600 行）[S-20] | 单文件存输入+结果；`{"$undefined":true}` 哨兵；支持 class/ctor/method | recording-format 增 RF-27…RF-30 |
| **R4** | 标准库有什么？ | core 仓库 tree + 各包 README [S-17] | 已有 `diff`（Myers/patience）、`quickcheck`、`coverage`、`test` 快照、`argparse`、`json` | capability-audit 修正（fuzz 底座不再缺） |
| **R5** | 异步/系统能力？ | `core/async` 子包 [S-18] | `process/fs/http/tls/socket/shell/stdio/signal/tty`，475 文件 | 架构依赖改为 core/async（后被 R13 修正） |
| **R6** | 工具链能提供什么机制？ | `package.md` [S-19]、`commands.md` [S-06] | `supported_targets`、`targets`、`virtual` 包、native `cc/cc-flags`、`moon bundle --all`、`--target all` | 架构用 virtual 做平台抽象；CLI 支持 `--target all` |
| **R7** | 生态有什么可复用？ | mooncakes 关键词检索 [S-16] | tree-sitter-javascript、`downdiness/js_engine`、`moonbitlang/parser`、`moondiff`、`recollect`、`schema` | ecosystem-inventory；自建清单 14→6 |
| **R8** | MoonBit 内有同类工具吗？ | `moontest`、`mooncassette`、`chenqi-arch`、`moonreplaykit` [S-16] | `moontest` 已做"语言内四维差分仲裁 + 假时钟 + TAP/JUnit/CTRF/SARIF"，但不做跨语言 | PRD §2.6 边界；prior-art §5.1 |
| **R9** | 跨语言移植工具全景？ | GitHub 检索 + 家族 [S-01][S-03] | rust-anything / rustify / angular-anything / rattle-anything / rea / fast-anything / shrink-anything / safe-anything；MoonBit 方向 0 命中 | prior-art 家族矩阵；PRD |
| **R10** | 方法论依据？ | 差分测试 / oracle problem / DST / 影子流量 | 回放只证明已覆盖输入；必须声明未证明；DST+假时钟是重放前提；影子流量是上线前最后一门 | differential-testing-method.md；VR-26 维度 |
| **R11** | 分发与 CI？ | setup-moonbit / moonup / nix overlay / `moon install` [S-06][S-22] | Actions 支持三平台；moonup 管多版本；`moon install` 可全局装二进制 | milestones 增发布轨道；toolchain-and-tools |
| **R12** | 给生态贡献的门槛？ | core CONTRIBUTING [S-21] | 稳定通道、`moon check/test`、`moon bundle --all`、命名与 fmt、公开项需文档与测试、Apache-2.0 | contribution-charter（准入门槛） |

## 第二轮（R13–R24）：把文档压到"可开工"

| 轮次 | 问题/实验 | 关键发现 | 影响的文档 |
| --- | --- | --- | --- |
| **R13** | 文档承诺的标准库能力本机真能用吗？ | 随附 core **无** `async`/`diff`/`net`；`moon search` 不存在；`moon add moonbitlang/async` 超时 [S-23] | capability-audit §4.1；R-17 风险 |
| **R14** | `moontest` 占了多少地盘？ | 语言内八步测量链、`FakeClock`、`for "test"` 条件导入 [S-26] | interop-and-formats.md |
| **R15** | `recollect` 能做路径定位吗？ | 面向状态同步的 PatchOp，路径非人读 JSON Pointer [S-25] | 改用 RFC 6902 包或自建 |
| **R16** | 参赛硬要求？ | 4k–10k 行参考、CI/示例/测试/mooncakes 就绪、根 LICENSE、申报书 ≤30 行、≤10 commits 高风险 [S-24] | contest-fit.md；M0.5 |
| **R17** | `moon install/test/bundle/info` 参数？ | install 支持 `--bin/--path/--rev`；test/bundle/info 支持 `--target all`；info 支持 `-p` | toolchain-and-tools |
| **R18** | 进程 API？ | `@process.run`、`@process.Cmd`、`Collect/FeedFromParent`；示例测试排除 Windows | harness-api；R-18 |
| **R19** | `moon new` 生成什么？ | 新格式 `moon.pkg`；`preferred_target`/`license`/`repository`；`.githooks`、`AGENTS.md` | contest-fit M0.5 |
| **R20** | 生态包 API 成熟度 | `js_engine` 可 `Engine::new()`；tree-sitter 存在但 TS 类型未知；jsonpatch 有 RFC 6902 | binding-strategy 保持宿主 IR 决策 |
| **R21** | 子智能体：规格一致性审查 | 8 条阻断（manifest 无规格、`suspected-hardcode` 不在 kind 集、schema 缺 `loosened`/`skipped`/`fallback`、`--target all` 无聚合、build/test 失败未映射） | 新增 manifest-format.md、VR-28…VR-32、CS-01…CS-10 |
| **R22** | 子智能体：事实与来源审查 | 10 条致命（把开发仓当随附库、`moon search/testcli/deprecate` 不存在、quickcheck 无 Shrink/filter） | capability-audit 重写 §4；S-23/S-27 |
| **R23** | 子智能体：可执行性与评委视角 | 10 条可执行缺口 + 10 条测试缺口 + 5 条评委硬伤 | project-layout、testing-strategy、build-and-run、errors-and-diagnostics、platform-matrix、compatibility-and-versioning、traceability、review-protocol、ADR-0008 |
| **R24** | 清单格式与本地依赖 | `moon.mod.json` 已不被接受；本地依赖只认 `moon.work`；`moon runwasm` 存在 [S-29] | 全仓改新格式；PL-21/PL-22 |

## 第三轮（R25–R61）：实现驱动

| 轮次 | 内容 | 关键发现 | 产出 |
| --- | --- | --- | --- |
| **R25** | 脚手架实测 | 库包 release 只产 `.core`/`.mi`；`pkgtype`/`is_main` 被拒 [S-30] | S-30；BR-18/BR-19；首个 3 个测试 |
| **R26** | 子智能体：代码-文档一致性 | 计数口径、skipped、fallback、build/test 映射 | （并入后续修复） |
| **R27** | 自查：实现与规格偏差 | `decide()` 把普通差异判 pass；id Int 溢出；路径歧义；浮点容差未接入 | 修 4 项；VR-33/VR-34 |
| **R28** | 子智能体：对抗性代码评审（第 5 轮） | 20 条，12 条真实缺陷（∞ 容差、`repr` 丢失、kind 全归 body-field、schema 前缀匹配、`pins.clock:null`、`expect:null`、O(N²) 归一化、BOM、`$inf` 任意正数、路径未转义、计数可为负、入口绕过 RF-10/11） | 修 12 项；+14 测试 |
| **R29** | 端到端纯函数链 | 组装缺口：Counts 无访问器、header 被算成用例、错误分支覆盖推不出 | `pipeline.mbt`；architecture 实现进度表 |
| **R30** | CLI 依赖探针（FFI） | `#external` 是 inline-wasm；C FFI 需 `#borrow`；main 用 `options("is-main": true)`；`puts` 输出异常（NUL 未验证） | S-33；R-20 |
| **R31** | 自查：流水线漂移 | `loosened` 恒空、`counts.diff` 口径、`loc` 不产出、strict 第 5 步缺失 | CS-11/CS-12；VR-02/03/26 口径 |
| **R32** | 子智能体：流水线评审（第 6 轮） | 19 条，9 条真实缺陷（extra 扣 matched、一致性未强制、skipped 形状、build kind、排序、schema 形状、`expect.error` 未定义、analysis 只 stdin、文档夸大） | 修 7 项 + junit.mbt；RF-34 |
| **R33** | 补 VR-28/VR-17 产生路径 | `Evaluation` 返回中间 verdict 导致 VR-31/fallback 全丢 | 修 + 3 测试；CS-13/CS-14 |
| **R34** | manifest/known-diffs 读入纯函数层 | CLI 只需"读文件 + 传文本" | manifest.mbt、known_diffs.mbt、unit.mbt；MF-11 |
| **R35** | 堵 VR-10 入口绕过 | unit 入口把"读到几条"当"接受几条" | `accepted_count?`；CS-15 |
| **R36** | selftest 6 类纯函数夹具 | `Unsupported` 不算通过；`all_green` 会拒绝它 | selftest.mbt（5/6） |
| **R37** | VR-19 落地 | 无 AST 时用文本级启发式（≥8 字符、命中 ≥3） | hardcode.mbt；selftest 6/6 |
| **R38** | 硬编码证据化 | 只报"可疑"不足以复核 | `scan_hits`/`HardcodeHit`；`warnings[]`；CS-16 |
| **R39** | `mooniface` 纯解析 | 成功只认 `Finished.`；无法识别一律失败；无汇总行不算通过 | mooniface.mbt；TS-13 标"部分" |
| **R40** | 解析器 oracle | 纯函数层无 IO → 夹具以 `.mbt` 常量保存；修 CRLF 夹具 | fixtures.mbt；TS-13 满足 |
| **R41** | TAP/SARIF 投影 | 转义地狱 → 用字符码构造（`dq()`/`nl()`） | projections.mbt；API notes §4.5 |
| **R42** | CTRF + 五路映射表 | SARIF 有意不投影 `not_proven`（避免误报） | interop §2.5；M3 收敛为"CLI 接线" |
| **R43** | not_proven ④ 可变 | 变异 + `FuzzSummary`；不一致必须 fail | mutation.mbt；VR-26 ④ 文案 |
| **R44** | 投影边界自查 | TAP SKIP 行拆行、JUnit 属性换行、CTRF pass 空结果 tests=0 | IO-10/IO-11 |
| **R45** | hardcode 降误报 | MIME 噪音（`application/json` 等）必须排除 | 噪音列表；VR-19 改"去重后" |
| **R46** | CLI 参数解析 | 不引入 argparse（API 未验证），手写 60 行 | cli_args.mbt；空/未知→2 |
| **R47** | 无真实 IO 跑端到端 | 文件按 `\n` 切分尾部空串被 RF-05 判空行；可选参数不能跨层转发 | platform.mbt（内存）、run.mbt；修 2 项 |
| **R48** | 第 7 轮评审 | 20 条，12 条真实缺陷（JUnit 计数、XML 控制字符、TAP 字段换行、CTRF fail 注入 passed、多包汇总被吞、passed+failed≠total、变异切代理对、fuzz 零样本、Error 优先级） | 修 12 项；+9 测试 |
| **R49** | native 文件系统 | `to_unchecked_string` 按 UTF-16 解码 → 乱码；`to_bytes` 弃用；`makei` 不抛错 | platform_native.mbt；API notes §4.6 |
| **R50** | 第一次真跑 CLI | `env.args()[0]` 是可执行文件；标准库无 `exit`；cfg FFI 需 `supported_targets` 隔离 | cmd/moonbit-anything；S-33 补充 |
| **R51** | CLI 自动化端到端 | 手工跑不算测试，CI 必须断言退出码 | examples/hello-fail；CI `cli-e2e` |
| **R51b** | driver 实现 | header 被二次编码；driver 总写 `stderr:""` 导致误报 | driver.mjs；缺失与空串等价 |
| **R52** | record 闭环 | record 只做规范化（不重跑），生成后自校验 | record.mbt；RF-35…RF-38 |
| **R53** | coverage/confidence 接线 | 覆盖没有机器可读形态 | `coverage_json`；CS-07…CS-09 |
| **R54** | js 文件系统 + 双后端 CLI | `getBuiltinModule` 才在 ESM/CJS 可用；js argv 前缀是 2；`native_write` 在 js 不存在 | platform_js.mbt；`default_filesystem()` |
| **R55** | `--report-*` 接线 | 投影需 CaseDiff 与 target；不想改 20 处测试 → `without_cases` | CLI 四路报告；CI 断言 |
| **R56** | bridge 最小版 | 不做 TS 解析，按 action id 造桩；桩必 raise；不含字面量 | bridge.mbt；BG-01…BG-09；生成物可编译 |
| **R57** | fuzz 计划生成 | 复用 RF-32 而非新造格式；`--per-input` 非法回退 3 | fuzz.mbt |
| **R58** | fuzz 执行侧 | 计划 id 违反 RF-10（`i0001_0`）→ 改 `c9000+`；fmt 折行导致文本补丁失效 | driver `--plan`；examples/fuzz；CI |
| **R59** | bridge IR 模式 | `--ir` 不应强制读录制；`Array<>` 又写错；`Char` 只有 `to_ascii_lowercase` | extract-ir.mjs；IR 生成；examples/text |
| **R60** | untyped 可见化 | 兜底成 Json 的签名不可见会被误信；`where` 是保留字 | UNTYPED.md；BG-13/BG-14 |
| **R61** | 全量状态审计 | 7 处文档偏差（`<loc>` 与 CS-12 冲突、验收未勾选、豁免告警夸大、fuzz/bridge 状态过期、cli-surface 保留项未更新）；**本文件被脚本截断为 0 字节** | status-audit.md；本文件重建 |
| **R62** | 补全归一化管线（VR-01 剩余可做步骤） | 实现 ANSI 剥离、行尾空白、路径占位符、时间戳、差异路径排序；接入 compare 与 loosened | 两个实现细节：①ANSI 用 CSI 终止符 0x40–0x7E 扫描，避免误吞普通字符；②时间戳按固定位形（`YYYY-MM-DDTHH:MM:SS`）匹配，无正则依赖；排序改动让既有测试的期望顺序失效 → 改为"集合断言 + 独立排序用例" | VR-01 由 3 步提升到 8 步（缺 7/8）；新增 6 个测试（182/183）；status-audit 与 traceability 同步 |
| **R63** | 归一化第 8 步：HTTP 头 | 比对前丢弃 `date/etag/set-cookie/server/content-length`（大小写不敏感），并在 `loosened` 登记 | 踩到 `String` 没有 `to_ascii_lowercase`（只有 `to_lower`）；另一次"辅助函数插在调用点之后"导致 unbound，改为按索引插入 | VR-01 只剩第 7 步未实现；新增 3 个测试（185/186）；`http-headers` 进入 `loosened` 取值集合 |
| **R64** | 让豁免告警可见（VR-12 收口） | 报告 `warnings[exemption-ratio]` + `not_proven` 首行置顶 | 补上 status-audit 里"核心已实现但用户看不到"的缺口；`not_proven` 用 `insert(0, ...)` 置顶，避免被"pass"掩盖；顺带修掉自己写错的 `Array<Json>`（第 4 次） | 新增 1 个测试（186/187）；VR-12 规格改写为可判定；M2 该验收项勾选 |
| **R65** | M2 最后一项：1,000 条动作压测 | 生成 1,000 条 call 的 recorded/observed，用 release 二进制计时 | 全匹配 **260 ms**、全不一致（1,000 条差异、报告 247 KB JSON）**214 ms**，远低于 60s 门槛；注意：用 `moon run` 计时会把构建时间算进去（首次 9.7s 是假数字），必须用 release 产物 | status-audit 记录数字与复现方式；M2 该验收项勾选；traceability 增性能基线行（刻意不进 CI，避免抖动导致假红） |
| **R66** | 补有状态样例（`ctor`/`method`） | 新建 `examples/stateful`，跑 CLI 并改一处方法结果验证能报差异 | 发现两个事实：①`compare` 对 `ctor`/`method` 走的是通用 `body-field` 比对，能正确报出方法结果差异（改 words 1→2 → fail）；②RF-28（handle 必须由先前 ctor 建立）**并未实现校验**，README 起初写成"已覆盖"属夸大，已改正并登记到 status-audit；③driver 仍不支持 ctor/method 序列，故 observed 为手写合成数据（README 明示） | 新增样例 + README + CI 步骤；里程碑"3 个样例"勾选（仍缺 http-crud） |
| **R67** | 实现 RF-28（handle 关系校验） | `parse_actions` 维护 handle 集合：ctor 必须建 handle、method 必须引用已建 handle | 实现时踩到 `@json.parse` 的 `ParseError` 与 `EngineError` 类型不匹配（同一行解析两次），用 `try ... catch { _ => Json::null() }` 兜住；既有测试里有一个"method 无 handle"的非法样例被新规则精确抓出 → 改为 ctor+method 合法序列，并补两条失败用例 | RF-28 由"未实现"变"已实现"；测试 186/187→188/189；status-audit 与 traceability 同步 |
| **R68** | driver 支持有状态回放（DR-20…DR-23） | 用 stdin/stdout JSON 行协议驱动 `ctor`/`method`；新增 `examples/stateful/port.js` | 设计取舍：不发明新进程模型，只约定"逐行请求/响应"；driver 用 `spawn` + readline 维护 pending 队列，超时按 DR-10；响应非法 JSON 记 `bad-response` 并继续（DR-23）。`examples/stateful/observed.jsonl` 改为 driver 真实生成，README 删掉"手写"说明 | CI 增 stateful driver→diff 链路；status-audit 清理已完成项；architecture/traceability 状态更新 |
| **R69** | HTTP 真实数据验证（第 8 步归一化） | 建 `examples/http-crud`：本地 Node HTTP 服务 + 抓取脚本，连续抓两次 | 实测：两次抓取的 `date`/`etag` 必然不同，但 `diff` 仍 `verdict=pass` 且 `loosened=["http-headers"]` —— 证明头归一对真实数据有效；改 body 后 2 条全被报出（防"归一把真差异也滤掉"）。踩到 sed 无法改转义字符串里的 JSON，改用 Node 解析后改 | 新增样例 + README + CI 步骤；"3 个样例"补齐到 6 个；status-audit 该项标完成（代理录制仍缺） |
| **R70** | 实现 RF-23（秘密扫描） | 高精度模式匹配 + CLI `scan` 子命令 | 取舍："宁漏勿误"——只匹配 PEM 私钥头、`sk-`、`AKIA…`、`ghp_`、40 位十六进制；不做泛化的"高熵字符串"（误报会让人直接关掉检查）。`scan` 同时扫描 recording/observed/known-diffs 三类文件；命中退出码 1 | 新增 `secrets.mbt` + 5 个测试（193/194）；CLI 实测 clean=0 / dirty=1；CI 增 clean 断言；cli-surface/RF-23/status-audit 同步 |
| **R71** | bridge 的 class→struct 生成（BG-15） | 提取器补 constructor；生成 `struct(Json)` + `class_new` + `Class::method` | 三个实现问题：①class 代码块首次被插进**非 IR** 函数（同一锚点出现两次）→ 按索引移到第二处；②`method` 是保留字；③`camel_to_snake("Counter")` 产出 `_counter` → 新增 `lower_first` | 生成物含 `pub struct Counter(Json)`、`counter_new`、`Counter::inc`，实测 `moon check` 通过；测试 194/195 |
| **R72** | 自查：driver 有状态模式的挂起风险 | 用"端口立即退出"的入口跑 driver | 发现真实缺陷：端口提前退出时，等待响应的 promise 永不 resolve，每条用例要白等 30s（实测 `timeout 10` 被杀）→ 加 `exited` 标志与 exit 处理，未完成请求立刻记 `port-exited`；同时启动子智能体对近期模块做对抗性评审（secrets/归一化/bridge class/driver 协议） | DR-24 写入规格；CI 增"端口早退必须快速失败"步骤；测试数不变（194/195） |
| **R73** | 自查：近期模块的边界（评审预演） | 构造 OSC 序列、非法日期、超长 hex、全大写缩写类名 | 修 4 处：①`strip_ansi` 不认 OSC（`ESC ] … BEL`）→ 增加分支；②`normalize_timestamps` 会吞非法日期 → 校验月份；③hex 规则只匹配**恰好** 40 位 → 改 ≥40 并截断 sample；④`lower_first("URLParser")` 产出 `urlparser` → 重写为按缩写边界插入下划线（`url_parser`） | 新增 4 个测试（198/199）；RF-23 与 BG-15 规格同步 |
| **R74** | 自查：`--plan` 模式的输出截断 | 审查 driver 计划分支是否复用 DR-07 | 发现计划模式直接把 `result.stdout` 塞进 expect，没有走 `capture()`，>1 MiB 输出会原样落地（与 DR-07 不一致）→ 改用 capture 并保留 truncated 标注；同步补 DR-19a | 规格与实现对齐；测试数不变（198/199） |
| **R75** | 仓库卫生审计（样例索引 / 生成物 / CI） | 脚本比对 `examples/` 目录与索引、检查 `*.ci.*` 残留、审阅 `.gitignore` | 样例一致（6 目录、全有 README、全被索引）；但 `.gitignore` 未覆盖 CI 临时产物（`.ci-*`、`*.ci.jsonl`、`plan.json`、生成骨架目录）→ 补齐；把"样例索引一致性"做成 CI 步骤，防止新增样例忘记登记 | `.gitignore` 扩充；CI 增 examples 一致性检查；测试数不变（198/199） |
| **R76** | 编写 migration skills（M3 交付项） | 写 3 个面向 agent 的流程：port-unit / review-diff / record-fixture | 写作时以**已实现的命令与规则**为准（不写未来功能）：所有命令都在仓库里实测过；每个 skill 都列"禁止事项"并对应到 VR-14/17/19；review-diff 明确"改归一化不能为提高通过率" | 新增 `skills/`（3 个 SKILL.md + README）；README 增加入口；status-audit 与里程碑同步 |
| **R77** | M3 验收试跑：从 TS 到可编译骨架要多久 | 用 release 二进制计时 extract→bridge→check | 工具链部分 **≈0.6 s**（160+132+304 ms）；用 `moon run` 计时会得到 7.9 s（含构建），与 R65 同一陷阱。因此 30 分钟预算基本被"实现端口"占据，工具链不是瓶颈；实现耗时需真实 agent 试用，标为未验证 | status-audit 与 M3 验收项补充实测数据与"未验证"标注；测试数不变（198/199） |
| **R78** | 复核 skills 的可执行性 | 对照 CLI 参数与 driver 实现读三个 skill | 发现一个**会误导使用者的错误**：`port-unit` 让 driver 以 MoonBit 端口为 `--entry`，但 driver 只能执行 Node 脚本（`spawn(node, [entry,...])`），MoonBit 产物是模块不是脚本 → 补 \(	ext{薄 JS 包装入口}\) 的说明，并在 DR-25 与 status-audit 明示"bridge 尚未生成包装" | skills/README 补构建步骤；driver-contract 增 DR-25；status-audit 增未完成项；测试数不变（198/199） |
| **R79** | 子智能体评审（第 8 轮）：近期模块 | 20 条发现（driver 协议 4、secrets 1、normalize 3、compare 3、action 2、bridge 1、测试假绿 5） | 修掉 12 条：driver 的超时归属 c0000→正确 id+剩余记 `not-executed`、多行输出错位→`protocol-desync`、spawn/EPIPE 未捕获、stderr 截断流标记；secrets 左边界；未终止 CSI/OSC 吞文本；时间声明未生效、strict 仍丢易变头、`stderr:null` 不等于空串；RF-27 必填字段、RF-28 handle 去重；observed 侧不再做 handle 校验（端口分配不同 handle 属行为差异）；**未修 2 条**：第 5 步路径占位符方向（需环境根，已标部分）、bridge 非法类名 sanitize（已记录待办）。新增 13 个测试（209/210） |
| **R80** | 子智能体评审（第 9 轮）：skills 与文档诚实性 | 18 条：CLI 未接 `--accept-known-diffs`/`--allow-fallback`、skills 用未安装的裸命令、input-set id 与 record 冲突、driver `--plan` 被 stateful 分支吞掉、CI 从未跑 gate、多处数字/状态过期 | 修 10 项：**CLI 接线两个 flag**（带 known-diffs 的 gate 从 exit 4 变可 pass）；**driver 把 `iNNNN` 映射为 `cNNNN`** 且 plan 优先于 stateful；spawn-failed 补 detail；skills 改用 `mba` 别名并补 mkdir/入口步骤；status-audit 清理已完成项与数字；BG-02 改逐文件语义；DR 实现列表更新；**CI 增 gate 与 known-diffs 接受用例** | 未修：bridge 非法类名 sanitize、代理录制、`.mbti`（均已在 status-audit 列明）。测试 209/210 |
| **R81** | bridge 标识符 sanitize（BG-16） | 清洗非法字符、数字开头、类型首字母、重名去重 | 敌意 IR（`3DThing`、`3d-render` 双份、`doIt`/`do-it`）生成物实测 `moon check` 通过；实现时第三次踩"辅助函数插进错误函数"的坑（`used` 列表），改为在 IR 函数内精确插入 | 新增 `sanitize_ident/sanitize_type_name/unique_fn_name` + 1 个测试（211/212）；BG-16 写入规格；status-audit 该项标已修 |

## 复现方式

- 仓库/数据类：GitHub REST API（`/repos/.../git/trees/HEAD?recursive=1`、`/contents/<path>`）
- 包仓类：`https://mooncakes.io/api/v0/search?kw=<kw>`
- 工具链类：本机 `moon version` / `moon <sub> -h`
- 代码事实类：`moon test`、`moon run cmd/moonbit-anything -- …`、`node driver/driver.mjs …`
- 每一轮的原始查询串与返回摘要记录在 `sources.md` 对应条目。

## 自我纠错（重要）

1. **R4** 纠正"fuzz 底座缺失"：core 已有 `quickcheck`（虽无 Shrink/filter）。
2. **R7** 纠正"什么都要自建"：tree-sitter、AST、结构化 JSON diff 都已有包。
3. **R8** 纠正"赛道全空"：`moontest` 已覆盖语言内差分；空的是跨语言。
4. **R13/R22** 纠正"标准库能力"整层判断：把开发仓 `main` 当随附 core，导致 async/diff/net 一批结论失效。
5. **R61** 记录一次**文档工程事故**：重写脚本先截断后失败，导致本文件清零；由此在 `review-protocol.md` 增补"写文件必须临时文件 + rename"的纪律（与 driver 的 DR-13 同源）。
