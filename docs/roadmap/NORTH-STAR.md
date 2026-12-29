# 北极星 · moonbit-anything

> 状态：Approved · 更新日期：2026-12-25。标 `[V]` 的是亲自验证过并附了证据的；标 `[U]` 的是推断，需要验证。用户说过但没有证据的内容也标 `[U]`。

## 定位

把任意程序的可观察行为按录制回放到 MoonBit 端口上，并用可复现的 gate 证明行为未变；它给出的每个 pass 都同时写明没证明什么（not_proven）。当且仅当跨语言端口验证仍只能靠手写期望值或只能做语言内测试时，这个定位不成立。

## 核心价值

让“移植到 MoonBit 后行为没变”成为一份可复核的证据，而不是一句口头承诺：录制来自原程序真实运行，差异逐条定位，造假会被 selftest 抓住，失败路径和未证明项同样被诚实报告。所有核心校验在本地离线可跑，不依赖服务端、账号或网络。

## 三条绝不可破

执行和评审都以这三条为底线。任何改动破坏其中一条，都不能合并。

1. **不伪造证据**：录制只能来自原程序真实运行；不把手写值/推测写成事实；`not_proven` 必须输出，未验证项必须标“未验证”。
2. **不为通过而放宽规则**：不删除、跳过或弱化测试，不调低判定门槛，不用特判或 `known-diffs` 掩盖真实差异；`gate` 的失败路径必须保持 fail-closed。
3. **不泄露用户数据与凭据**：默认离线、不发起网络请求；录制仅允许合成数据，`scan` 拦截密钥；不把用户文件发到外部服务。

## 目标用户和他们要完成的事

| 用户 | 要完成的事 | 现在怎么凑合解决 |
|---|---|---|
| 把 Node/JS CLI 或库迁移到 MoonBit 的开发者 | 逐块重写并证明每块行为一致 | 手写单元测试或只跑语言内测试，跨语言 oracle 缺失 |
| MoonBit 库作者 | 同一份行为在 js/native 多后端验证 | 为每个后端手写断言或依赖 `moontest`/`casekit` 的语言内/跨后端比较 |
| 赛事或评审者 | 用可复核证据判断移植质量 | 看测试数量或人工读代码，难以识别硬编码与过拟合 |

## 最危险的假设

| # | 假设 | 证据强度 | 验证办法 | 成败标准 | 状态 |
|---|---|---|---|---|---|
| 1 | 新用户按 README 能在 30 分钟内从零完成一个样例端口并通过 gate | 强：CORE-003 在临时目录 m3-trial 按 README 从零实测约 1.7 分钟，diff 3/3 pass、gate --port exit 0；milestones.md:96 已勾选 | 在临时目录按 README 走 record→bridge→实现→replay→diff→gate 并计时 | 从零到 gate exit 0 < 30 分钟且有命令记录 | [V] 已证实（CORE-003） |
| 2 | 差分回放能抓住“过拟合录制”的造假 | 强：`selftest` 17/17 rejected（2026-12-25 实测，17 类 tactic，all_green=true），VR-19/VR-21 有测试 | `moon run --target native cmd/moonbit-anything -- selftest` 全绿 | 17/17 rejected 保持，新增造假类型有回归锁 | [V] 已证实（W152/W88 记录；2026-12-25 复核） |
| 3 | 核心校验可本地离线完成，不依赖网络或账号 | 强：本机全量测试、trace、selftest、gate 均在离线路径跑通；依赖仅锁定 gmlewis/sha256 且已缓存 | 断网或 `MBT_ANY_OFFLINE=1` 下跑门禁表 | 全部门禁 exit 0 | [V] 已证实（基线见 research/self.md） |
| 4 | Windows x64 是可用平台而非仅可编译 | 强：native 528/528、js 508/508 在 Windows 上通过；proc_capture/harness 子进程测试覆盖管道 | `moon test --target js && moon test --target native` | 不低于基线且全通过 | [V] 已证实（2026-12-25 基线） |
| 5 | bridge 的文本级签名推导对真实 JS/TS 足够可用 | 中：CORE-008 两个真实风格合成夹具 18 桩、19 参数槽 typed 14（73.7%），union 误判已由 CORE-010 修复；`string[]`→`Array[Json]` 已修（S-63）；仍无真实开源项目样本 | 用真实开源 JS/TS 项目跑 `bridge --entry` 统计 typed/untyped 比例（合成夹具只作下限） | 常见 CLI/库导出面 typed ≥ 70%，untyped 均在 UNTYPED.md 可解释 | [U] 部分证据（CORE-008 / CORE-010）；仍待在真实项目上验证 |
| 6 | 规划产物 docs/roadmap 与仓库既有文档自检可共存 | 强：本轮为 R 文档补状态行并登记 docs/INDEX.md 后，trace --root . --check 为 0 dangling | `moon run --target native cmd/moonbit-anything -- trace --root . --check` | exit 0 且 missing_from_index/missing_status 为 0 | [V] 已证实（W237 初始化后实测） |
| 7 | 现有 9 个样例与 25 个子命令覆盖了主要用户旅程 | 中：CI 本地等价命令与 trace/test 覆盖，远端 CI 未运行 | 本地跑门禁表并在干净检出复现 | js 508/508、native 528/528 全绿 | [V] 测试通过；远端 [U] 见 HUMAN-QUEUE H-02 |

## 成功指标

| 指标 | 怎么量 | 当前值 | 目标值 |
|---|---|---|---|
| 全链路：从零创建一个端口并通过 gate | 临时目录按 README 教程执行 record→bridge→实现→replay→diff→gate | 约 1.7 分钟（CORE-003：m3-trial，diff 3/3 pass，gate exit 0） | < 30 分钟且 gate exit 0 |
| 测试基线 | `moon test --target js && moon test --target native` | js 508/508、native 528/528 | 不低于 508/528 且全部通过 |
| 反造假 | `moon run --target native cmd/moonbit-anything -- selftest` | 17/17 rejected（17 类 tactic） | 保持 17/17 |
| 文档自检 | `moon run --target native cmd/moonbit-anything -- trace --root . --check` | 各 dangling=0（接入后） | 保持 0 |
| 离线与许可 | 门禁表全跑；根 LICENSE/ NOTICE 完整 | LICENSE 已替换为完整 Apache-2.0 全文（CORE-001）；门禁全绿 | LICENSE 完整 Apache-2.0 全文，门禁全绿 |

## 现实约束

- 时间：无有效截止时间（OSC 2026 截止日期已过，不作为本轮约束）
- 成本：本地开发与本地工具链，无外部付费服务
- 维护：仓库现有贡献者维护；变更必须保持文档、规格、测试同步

## 不做清单

- 不做 Rust / Python / Go 作为目标语言（首版只做 MoonBit）
- 不做 SaaS、账号体系、遥测、云端报表
- 不做“一键全自动改完整个仓库”，保留人工评审与回滚点
- 不重复实现语言内测试（`moon test` / `moontest`）与同语言跨后端比较（`casekit`）
- 不为了通过率放宽判定规则或隐藏 `not_proven`
- 不自动推送、发布、联系外部方（D2 由人执行）
