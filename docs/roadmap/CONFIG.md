# 项目配置 · moonbit-anything

> 状态：Approved · dev-loop 3.15.0 · 2026-12-25

## 项目

- 类型：命令行工具
- 技术栈：MoonBit（CLI 与核心模型）+ Node.js（被测 JS 入口与 R/tools 脚本）
- 仓库根：D:\xinjian\project\moonbit-anything
- 规划目录：docs/roadmap
- 指令文件：AGENTS.md

## 运行参数

| 参数 | 值 | 说明 |
|---|---|---|
| 模式 | 增量 | 已有 R 产物；本轮按增量修订（不推翻既有决策） |
| 规划范围 | 全项目 | 范围之外只读，不产出任务 |
| 跑道目标 | 饱和为止 | |
| 并行执行者 | 1 | 单泳道 CORE |
| 每次会话最多完成 | 4 | 一次只做一项 |
| 泳道补给水位 | 3 | 9 个任务（含 done/frozen），四分之一低于下限，取 3 |
| 全局重规划水位 | 1 | 泳道补给水位 × 泳道数 ÷ 2 向下取整 |
| 联网检索上限 | 20 | 本轮沿用仓库已有来源，不重复广搜 |
| 子代理上限 | 12 | 本环境子代理启动失败时按降级办法执行 |
| 扫描轮数上限 | 4 | |
| 方向调整需要人工确认 | 否 | |
| 导出规范到 | 无 | 仓库未使用其他工具的规则目录 |
| 冻结窗口 | 无 | 当前无有效截止时间 |

## 文档

| 文档 | 要不要 | 路径 | 理由 |
|---|---|---|---|
| 自我调研 | 要 | research/self.md | 首次接入，需要记录现状、基线和技术债 |
| 市场调研 | 不要 | research/market.md | 定位与用户已在仓库既有调研中确定，本轮不变更定位 |
| 开源调研 | 不要 | research/oss-能力名.md | 本轮任务以收尾、验证、发布准备为主，不新增能力或依赖 |
| 业务需求 | 不要 | product/BRD.md | 方向与业务目标未变化 |
| 产品需求 | 不要 | product/PRD.md | 本轮不排两个以上新功能 |
| 数据流 | 不要 | arch/dataflow.md | 本轮不改数据流；现有规格已覆盖录制/回放数据格式 |
| 接口 | 不要 | arch/interfaces.md | 本轮不改对外接口；现有 CLI 契约见 docs/01-product/cli-surface.md |

## Git

- 模式：分支提交
- 集成分支：dev-loop
- 主分支：main
- skill 版本：3.15.0
- 提交说明格式：沿用仓库约定 docs: / spec: / feat: / fix: / chore:（Conventional Commits 兼容；合并提交用 merge:）
- 不推送，不改写历史。主分支由人合并。

## 门禁和基线

| 检查 | 命令 | 基线 | 目标 | 记录日期 |
|---|---|---|---|---|
| 静态检查（快） | `moon fmt --check && moon check --target js --deny-warn && moon check --target native --deny-warn` | fmt 无差异；js/native check 0 warning | 0 个问题 | 2026-12-25 |
| 测试（全） | `moon test --target js && moon test --target native` | js 508/508、native 528/528 | 不少于 508/528 且全部通过 | 2026-12-25 |
| 文档自检（快） | `moon run --target native cmd/moonbit-anything -- trace --root . --check` | exit 0；各 dangling=0 | exit 0 且各 dangling=0 | 2026-12-25 |
| 规划校验（快） | `node docs/roadmap/tools/validate.mjs docs/roadmap` | 结果：0 问题 | 0 问题 | 2026-12-25 |
| 规范规则（快） | `node docs/roadmap/tools/check.mjs docs/roadmap --base {base}` | 0 处违反 | 0 处违反 | 2026-12-25 |

项目规则，写不成命令的检查：

- 文档先行：任何新增或变更实现，先在 docs/ 落规格再改代码（AGENTS.md §1）。
- 不把未验证的能力写成事实；来源编号见 docs/00-research/sources.md（AGENTS.md §2）。
- 不放宽门禁、不删除或跳过测试来获得通过；not_proven 首行必须保留。

## 质量线

| 质量线 | 怎么量 | 当前 | 目标 | 对标 |
|---|---|---|---|---|
| 全链路真实跑通 | 按 README 从录制到 MoonBit 端口再到 gate 的命令退出码 | 9 个样例可本地跑通；从零端口教程实测约 1.7 分钟（CORE-003，diff 3/3 pass、gate exit 0） | 新用户按 README 30 分钟内跑通样例端口并 gate 通过 | rust-anything 的 record → diff → gate 闭环 |
| 可信通过 | selftest 造假夹具拒绝数与 not_proven 首行 | 17/17 rejected（2026-12-25 实测，17 类 tactic，all_green=true），报告恒有 not_proven | 保持 17/17 且不放宽任何判定规则 | rust-anything selftest 反硬编码 |
| 测试基线 | moon test --target js/native 的通过数 | js 508/508、native 528/528 | 不低于基线且全通过 | MoonBit 生态库 CI 要求 |
| 文档自检 | trace --root . --check 的 dangling 计数 | 0 dangling | 保持 0 | 仓库既有 trace 规则 |
| 可复现构建 | moon build --target js/native --release | 本地实测 exit 0（W229/W235） | 保持 exit 0 | MoonBit 官方构建文档 |

达标按每条单独算，任何一条低于目标都算没达标。

## 状态矩阵

| 对象类型 | 状态点位 |
|---|---|
| 命令或接口 | 正常路径、参数错误、边界输入、失败输出和退出码、帮助文档 |
| 没有测试的模块 | 正常路径、边界、回归锁 |
| 文档 | 和实际是否一致，新人能否照着跑通 |
| 外部依赖 | 升级评估、替代方案、使用面核查 |
| 脚本和持续集成 | 本地复现、远端执行、权限边界 |
| 平台目标 | js、native、wasm-gc（实验）；各后端测试与产物 |
| 用户旅程 | 首次接触、从零创建端口、diff、gate、失败恢复 |
| 失败模式 | 造假、录制篡改、进程/网络不可用、数据泄露 |
| 遗留资产 | 已实现能力与未切换的新工具链能力 |
| 内容 | 样例、帮助文本、模板复选框 |

## 高风险区

改动触及这些地方时，必须做独立评审：

- `src/core/model/compare.mbt`、`normalize.mbt`、`verdict.mbt`、`pipeline.mbt`（判定正确性）
- `src/core/model/recording_header.mbt`、`manifest.mbt`、`contract.mbt`（录制完整性与契约）
- `src/core/model/cli_args.mbt` 与 CLI 退出码/JSON schema 契约
- `docs/03-spec/` 可执行规格与 `docs/01-product/cli-surface.md`
- `.github/workflows/ci.yml`、`action.yml`、根 `LICENSE`/`NOTICE`

## 决策

预先授权的 D1，执行者可以直接做：

- 删除没有调用方的代码，或行为不变的重构
- 依赖的小版本升级与工具链版本基线同步（需保持门禁通过）
- 按 Apache-2.0 把根 LICENSE 短声明替换为完整许可证文本（现有 LICENSE 已声明 Apache-2.0）
- 测试与文档的重构、补齐与基线数字同步

D2 清单，执行者不做，写进人工队列：

- 推送到远端、发布到 mooncakes.io、上传 Release、打标签
- 需要账号、证书、付款的步骤
- 删除用户数据、改写历史
- 以真实个人身份署名、联系赛事主办方

## 赛事信息

无（历史 OSC 2026 适配记录见 docs/05-roadmap/contest-fit.md；本地快照时间 2026-12-25 已晚于其截止日期，不作本轮约束）。

## 环境注意事项

- 操作系统和 shell：Windows x64；gate.mjs 用 cmd.exe 执行门禁命令，命令里不用管道到 tail/grep，不用 `变量=值 命令`。
- 本会话中 `node` 需要通过沙箱升级执行；`moon run --target native cmd/moonbit-anything -- ...` 可直接运行 CLI。
- 本机工具链：moon 0.1.20261218、moonc v1.0.0-rc3、Node v24.18.0；native 测试需要可用的 C 工具链（已具备）。
- `moon test` 整套缓存后数秒完成；native 测试输出会有编译/链接日志，不代表失败。
- docs/roadmap 下的 Markdown 会被仓库 trace --root . --check 扫描：新增文档必须写“状态：”并登记到 docs/INDEX.md，否则文档自检变红。
- 规划产物与产品代码分开：规划侧只改 docs/roadmap 与 AGENTS.md 的一行指引；执行者不改规划文档。

## 可用能力

| 能力 | 有没有 | 降级做法 |
|---|---|---|
| 子代理或新会话 | 部分可用：subagent 工具存在，但 worktree fork 在本机 git 超时、directory worker 拒绝模块内路径 | 同一会话换到评审者立场做非独立审查，记录注明非独立 |
| 另一个模型或 agent，用于评审 | 无 | 用全新上下文；本环境做不到时用非独立评审 |
| 联网搜索 | 有（web_search；HTTP API 探针可用） | 跳过外部调研并标 [U] |
| 浏览器或设备自动化 | 无 | 用命令行和本地探针验证 |
| 脚本运行环境 | 有：Node v24.18.0、moon 0.1.20261218 | 校验脚本可跑；不能跑时逐项手查并注明 |

和本项目有关的已安装 skill：

| skill | 环节 | 什么时候调用 |
|---|---|---|
| dev-loop | 规划侧初始化、规划、检查点 | 初始化与重新规划时；执行侧只读 EXECUTOR-PROMPT.md |
