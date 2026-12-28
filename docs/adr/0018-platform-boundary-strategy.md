# ADR-0018 平台边界策略：`#cfg` 维持到第三后端前，先立规则再做 `virtual` spike

- 状态：Accepted
- 日期：2026-12-25
- 相关：`architecture.md` §1.5、`extending.md` §6、`platform-matrix.md` PM-02、`project-layout.md`、`cli-surface.md` CS-178、IP-173
- 基线计数：`rg -c -F '#cfg' src cmd` 合计 **121 处**（W173 实测；分布：`src/core/harness/replay.mbt` 32、`cmd/.../main.mbt` 20、`cmd/.../version_probe.mbt` 18、`cmd/.../http_proxy_runner.mbt` 8、`src/core/model/platform_js.mbt` 7、其余 12 个文件 36）

## 背景

- `architecture.md` §1.5 原设想平台差异统一走官方 `virtual` 机制（`virtual(has_default: true)` / `virtual(implement: ...)` / `options(overrides: ...)`，来源 [S-19]）。
- 实际落地采用的是 `#cfg(target="native"/"js")` 分支 + `platform.mbt` / `platform_native.mbt` / `platform_js.mbt` 的成对实现；`src` + `cmd` 共 121 处 `#cfg`（W173 复核，此前文档写「约 115 处」为旧估计）。
- 当前支持 target 只有 `js`/`native`（PM-02）；尚无第三后端，也还没有 fake harness 测试替身。
- 本仓库**尚未实测** `virtual(implement/overrides)` 的构建行为（未验证；按 AGENTS 事实纪律不得写成现状能力）。[S-19] 只证明官方文档记载了该机制。

## 备选方案

| 方案 | 说明 | 风险 |
| --- | --- | --- |
| A 立即全量迁 `virtual` | 抽 platform 包 + native/js/test 三实现 | 机制未在本仓库验证；改动面大（121 处）；当前仅两后端，收益不确定 |
| B 保持 `#cfg` 无约束 | 继续现状，新增能力随手写 `#cfg` | 平台分支继续扩散；第三后端 / fake 测试替身成本递增 |
| C 阶段化：先定边界规则与计数预算，设触发条件并先做 spike 再迁 | 不做大规模迁移，但禁止新裸 `#cfg` 扩散；触发前先验证 `virtual` | 需要纪律与每次审计；spike 尚未做 |

## 决策

采用 **C**：

1. **边界规则（立即生效）**
   - 平台能力只允许落在既有平台模块/文件：`src/core/model/platform*.mbt`、`src/core/proc_capture/*`、`src/core/harness/replay*.mbt`、`cmd/moonbit-anything/{main,gate_runner,http_proxy_runner,trace_runner,version_probe}.mbt`（现有 121 处）。业务纯函数（上述文件之外的 `src/core/model/*.mbt`）**不得新增** `#cfg`。
   - 新增 `#cfg` 必须「同签名成对」：native/js（或 windows/非 windows）各一份同签名实现，并附 `#cfg` 测试或跨后端 CI；不得出现只在单一后端编译的公开业务函数。
   - `#cfg` 数量**只减不增**：审计命令 `moonx cli/rg@0.1.1 -- -c -F -e '#cfg' src cmd`（W173 基线 121 处）；每个波次在 status-audit 记录增减。
2. **触发条件**（满足任一即必须先做 `virtual` 迁移 spike，再另立 ADR 决定是否全量迁移；spike 结论 supersede 本文）
   - 声明支持第三个 target（wasm-gc / llvm 等）之前（PM-02 / 平台矩阵变更前）。
   - 需要 fake 平台实现跑无进程/无网络 harness 测试或 `options(overrides)` 注入之前。
   - `#cfg` 预算连续两个波次上升。
3. **spike 验收（迁前验证；未验证 → 验证后才可写事实）**
   - 在最小包上复现 `architecture.md` §1.5 的 `virtual(has_default: true)` + `virtual(implement)` + `options(overrides)`（依 [S-19]），`moon check --target js/native` 通过；
   - 把实测版本、命令与结论登记到 `docs/00-research/sources.md` 与 `status-audit.md`；
   - 成功后再开迁移波次（按模块分批：platform → proc_capture → harness → cmd），每批保持 `moon test` 双后端绿。
4. **文档**：`architecture.md` §1.5 注记改为本 ADR 决策；`extending.md` §6 引用本 ADR 与基线计数；`platform-matrix.md` 的 PM-02 变更前需回看本文触发条件。

## 后果

- 正面：不阻塞 v0.1；第三后端与 fake 测试有明确前置步骤；新增平台分支的风险用预算与检查单控制。
- 负面：短期仍保留 `#cfg` 分支；新增平台能力需成对写两套实现；`virtual` 机制仍未实测（风险留在 spike 阶段）。
- 不影响现有 20 个子命令的 CLI 契约、schema 与判定规则。

## 失效条件

- 完成 `virtual` spike 并决定全量迁移（新 ADR supersede 本文）。
- 平台能力脱离 `#cfg`（例如标准库提供统一抽象）使预算清零。
- 平台矩阵变更（PM-02 支持第三后端）时本文进入待复核（superseded 前必须先出 spike 结论）。
