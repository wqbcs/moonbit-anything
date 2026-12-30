# 覆盖矩阵

> 状态：Approved · 更新日期：2026-12-25

先列出对象全集，再逐个说明它对应哪些任务，或者为什么没有任务。目的是让“找任务”靠枚举而不是靠灵感，同时让人一眼看出哪里没被覆盖。

每个活跃的对象都要有一行。“任务编号”和“为何没有”两栏至少填一栏。

| 对象类型 | 对象 | 检查过的状态点位 | 任务编号 | 为何没有 |
|---|---|---|---|---|
| 模块 | src/core/model | 正常路径、边界、回归锁、反造假、录制篡改 | — | 已有 92 个测试/白盒文件与 js 508/528 全绿；selftest 17/17、hardcode/contract 均有测试，本轮未发现新缺口 |
| 模块 | src/core/proc_capture | 文档入口、API 说明、后端声明、发布阶段 | CORE-004 | — |
| 模块 | src/core/harness | 文档入口、API 说明、后端声明、发布阶段 | CORE-004 | — |
| 命令或接口 | 25 个子命令（record/diff/gate/selftest/contract/info/coverage/obligations/prove/setup/confidence/next/drift/mutate/inputs/bench/doctor/bridge/fuzz/reduce/scan/replay/app/go/trace） | 正常路径、参数错误、边界输入、失败输出和退出码、帮助文档 | — | 均由 docs/01-product/cli-surface.md 契约、cli_args_test 与 9 样例/CI 覆盖；本轮不新增命令或接口 |
| 文档 | README.md 快速开始与从零旅程 | 新人能否照着跑通、全链路 | CORE-003 | — |
| 文档 | LICENSE | 发布合规、许可证全文 | CORE-001 | — |
| 文档 | README.md 事实基线、action.yml 工具链版本 | 和实际是否一致 | CORE-002 | — |
| 文档 | docs/04-process/traceability.md §3、docs/INDEX.md | 和实际是否一致、统计口径 | CORE-005 | — |
| 文档 | docs/04-process/ddr.md、docs/06-ecosystem/contribution-charter.md 的模板复选框 | 内容和文案 | — | 属于按轮次/按发布逐项勾选的流程模板，不是仓库待办；本轮保留原样 |
| 外部依赖 | moonbit core/async 与 core/diff、gmlewis/sha256@0.18.4 | 升级评估、替代方案、使用面核查 | — | 依赖锁定在 moon.mod，核心能力已实测（S-34/S-62），无新升级或替换需求 |
| 脚本和持续集成 | .github/workflows/ci.yml、action.yml | 本地复现、远端执行、权限边界 | CORE-002 | 远端执行属 D2 人工队列 H-02；本地等价命令在门禁表内 |
| 平台目标 | js、native、wasm-gc（实验） | 各后端测试与产物 | — | js 508/508 与 native 528/528 已覆盖；wasm-gc 探针已记 S-55/S-62，v0.2 才进入计划 |
| 用户旅程 | 从零写原程序→record→bridge→端口→replay→diff→gate | 首次接触、完成核心任务、失败恢复 | CORE-003 | — |
| 失败模式 | 造假/录制篡改/进程失败/离线/密钥泄露 | 检测、恢复、回归验证 | — | selftest 17/17、VR-19/VR-21、contract 指纹、scan（含各类 PEM 头与 GitHub 前缀）与离线门禁已覆盖；无新证据表明缺口 |
| 遗留资产 | bridge 生成物未切换 foreign_library ESM 导出 | 判定采用还是放弃 | CORE-006 | — |
| 内容 | examples/ 9 个样例、帮助文本、模板 | 准确、前后一致、第一次使用够用 | — | 样例由 CI 与 examples 一致性检查覆盖，帮助文本由 cli_args_test 查 flag 出现；本轮未发现缺口 |
| 评分标准 | OSC 2026 历史赛事规则 | 当前得分证据、差距 | — | 本地快照已过截止日期且无本轮有效截止；官网未规定项在 H-03 等主办方确认 |
| 模块/能力 | bridge --entry 对真实风格 JS/TS 的签名推导覆盖率 | typed/untyped 比例、UNTYPED 可解释性 | CORE-008 | — |
| 脚本和持续集成 | CI 对 docs/roadmap 规划产物的校验 | 本地复现、远端执行 | CORE-009 | — |
| 内容 | examples/*/manifest.json 的 toolchain 与 build-and-run / toolchain-and-tools 的当前工具链口径 | 准确、前后一致 | CORE-011 | — |
| 内容 | docs/02-architecture/testing-strategy.md 的 fixture / selftest / CI 矩阵表 | 和实际是否一致 | CORE-012 | — |
| 内容/安全 | 密钥扫描规则（`scan` / RF-23） | 检出格式、误报、回归锁 | CORE-014 | — |
| 内容 | README.md 的测试计数事实基线 | 和实际是否一致 | CORE-015 | — |
| 文档 | docs/04-process/traceability.md 的“当前口径”统计与测试合计行 | 和实际是否一致 | CORE-017 | — |
| 内容 | docs/05-roadmap/milestones.md 的首屏状态行与各里程碑标注 | 和实际是否一致 | CORE-018 | — |

## 饱和情况

- 对象总数：25；有任务的：17；写明为何没有的：8
- 最近一轮扫描（2026-12-26 增量规划 session 11，DONE 后重开检查，收尾/内容和文案镜头）：新增 1 条（P2），占现有 17 条任务的 6%；同轮补齐 `R/CONVENTIONS.md` 的 6 个待补领域
- 已扫过的视角：质量维度、用户旅程、失败模式预演、新贡献者体验、内容和文案（2 条）、可观测和运维（1 条）、数据完整性（0 条）、安全和隐私（1 条）、多端一致性（0 条）、看不见的内容（1 条）；未用过的视角：无
- 饱和结论：每个对象都有任务或写明为何没有；session 10 曾按“新增 0 条 < 5%”写 `DONE`，session 11 补查仓库其它“当前状态”文档找到 CORE-018 后改回 `CONTINUE`；重开条件见 `LOG.md` session 10/11
