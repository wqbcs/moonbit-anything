# 对标分析：rust-anything 家族

> 状态：Approved · 调研快照：2026-12-22 · 来源：[S-01] [S-02] [S-03]

## 1. 目标对象

`erkamyaman/rust-anything`（17,962 ★，创建于 2026-11-16，MIT）。官方定位：

> "Check a Rust port against the program it replaces." —— 记录程序做了什么，把同样的输入重放到 Rust 上，指出两者差异。
> 支持 TS / JS / Python / Go / Ruby / Java / C / PHP / C# / Kotlin / PowerShell / Swift 作为**源语言**。

分发渠道：crates.io + npm + Homebrew + Scoop + Debian + Nix，另有 `rustanything.ai` 官网与 Pro 版。

## 2. 命令面（照此设计我们的 CLI）

| 命令 | 职责 |
| --- | --- |
| `setup` | 把 agent（Claude Code / Codex）接到项目上 |
| `go -- <bench>` | 对给定 workload 做剖析并生成移植任务单；可切换调用方 |
| `bridge` | 生成目标语言 crate 及其绑定（napi / pyo3） |
| `record` | 录制原程序的返回、抛错、输出（`--inputs`、`--pin-clock`；`--from-tests` 已按 ADR-0014 撤回） |
| `build` | 构建端口产物 |
| `diff` | 端口 vs 录制，给出差异 |
| `bench` | 在录制用例上给原程序与端口计时（含 bridge 开销） |
| `fuzz` | 用新输入打两侧，覆盖录制没覆盖的路径 |
| `gate` | 综合裁决：录制回放 + 行为 + 构建 + 测试 + 人工决议 |
| `selftest` | 在临时目录植入错误端口，验证 `diff`/`gate` 确实会拒 |
| `contract` | 独立校验"原程序录制"与"已构建绑定"两端 |
| `coverage` / `confidence` | 报告录制覆盖了什么、没覆盖什么，给出证据 |
| `app record` / `app front-door` / `app replay` / `app lift` | 整应用级：抓真实交互 → 前置门分流 → 回放统计 → 摘除原实现 |
| `app shadow-replay` / `app client-check` | 按序回放依赖调用并定位首个不一致 / 客户端行为校验 |
| `obligations --check` | 找出迁移欠账与豁免申请 |

## 3. 方法论要点（必须继承的）

1. **先录再用**：录制在写端口之前完成，端口只是被对比的对象，不是被信任的对象。
2. **逐块移植 + 双跑**：保留原实现，一次搬一个可独立回滚的切片。
3. **显式接口**：语言绑定 / C ABI / 共享的请求-响应 schema，三选一，不许"隐式约定"。
4. **"仅目标语言"计数**：如果请求需要回退到原程序才算跑通，就不算完成 —— 这个指标必须显式统计。
5. **裁决要有置信度说明**：通过的 `gate` 首行必须写清"这次没证明什么"（例如某错误分支的输入未被覆盖）。

## 4. 值得抄的两个"反造假"设计

- **`selftest`**：v6.1.0 记录里，第一个自动端口把 **35 个录制值硬编码**进源码，被 gate 抓住。工具自身必须有"证明自己抓得住造假"的测试。
- **新输入探测**：three-rs 案例中，植入的捷径通过了 4,308 项检查，直到 **504 条新输入**才被抓出。说明"只回放录制"不足以防过拟合 → `fuzz` 不是可选项。

## 5. 家族与邻近项目（判断赛道拥挤度）

| 项目 | ★ | 关系 |
| --- | --- | --- |
| `erkamyaman/rust-anything` | 18,665 | 主对标 |
| `morluto/rea` | 514,197¹ | 逆向工程一切（逆向方向，方法论同源） |
| `EL4CTEO/fast-anything` | 8,160 | 性能方向 |
| `erkamyaman/unslop-anything` | 5,029 | 修复 "AI 味" 界面 |
| `erkamyaman/safe-anything` | 1,337 | 安全审计方向 |
| `erkamyaman/rustify` | 215 | 同作者的端口工作流前端 |
| `erkamyaman/angular-anything` | 29 | 同方法论换 Angular |
| `erkamyaman/rattle-anything` | 1 | **第三方**把 rust-anything 移植到 Rattle 语言，并加了"证明契约"第三段 |

¹ 星级取自 GitHub Search API（`sort=stars`），抓取于 2026-12-22；W236 于 2026-12-25 以 GitHub REST API 复核：`morluto/rea`=514,197★、`erkamyaman/rust-anything`=18,665★（数值量级确为 API 返回，S-65）；其余行未复核。

**关键结论**：这套方法论已被反复复制到其他语言（Angular、Rattle），说明"换目标语言"是被验证的扩张路径；
而 **MoonBit 方向上 0 命中**（GitHub / Gitee / AtomGit / mooncakes.io 全查，见 [S-04]），赛道为空。

## 5.1 同生态内的相邻项目（R8 补充，详见 `ecosystem-inventory.md` §3）

| 项目 | 范围 | 与本项目的关系 |
| --- | --- | --- |
| `moonbitstack/moontest` | 语言内测试：四维差分仲裁、归一化器、假时钟、TAP/JUnit/CTRF/SARIF | 互补；我们不重做语言内测试，只补"另一个语言的原程序"这一侧 |
| `chenqi-arch/moonbit-project` | MoonBit 侧 HTTP 录制/回放与契约校验 | 互补；不涉及外部进程 |
| `weopqrst/mooncassette` | LLM 调用 cassette | 场景不同 |
| `LAOBIAO656/moonreplaykit` | 状态机回放与分歧诊断 | 思路同源，作用域不同 |

> 这条补充修正了早期"赛道全空"的过度自信：**空的是跨语言那一段，不是验证这一段。**

## 5.2 对标项目的交付形态（R1）

除 CLI 外还有：`action.yml`（GitHub Action）、`.mcp.json`（MCP server）、`.agents/plugins/marketplace.json`（agent 插件清单）、
`crates/js-compat`（JS 语义 oracle + node 对照测试）、`demo/fixtures/<lang>-rs/`（每语言可复现样例）、`DECISIONS.md`。
→ 我们的对应交付项：`action.yml`、MCP server、`examples/<unit>/`、决策用 ADR，见 `milestones.md` M3。

## 6. 抄什么、不抄什么

| 抄 | 理由 |
| --- | --- |
| record / diff / gate 三件套 | 闭环最小集 |
| selftest 反造假 | 没有它工具不可信 |
| `--inputs` 与 `--pin-clock` | 决定可重放性的关键开关（`--from-tests` 已按 ADR-0014 撤回） |
| "仅目标语言" 指标 | 防止端口偷偷回退 |
| 置信度报告（coverage / confidence） | 决定用户敢不敢上线 |

| 不抄（首版） | 理由 |
| --- | --- |
| `app front-door` / 影子流量 | 需要长期运行的代理与生产流量，成本高，放 M4+ |
| "值不值得移植" 评估 | 依赖真实端口数据池（其 Pro 版用 32 个端口样本），我们没有 |
| 52 个 migration skill | 体量与语言强相关，MoonBit 版需重写，先做 3–5 个 |
| 多源语言同时支持 | 绑定层成本见 `binding-strategy.md` |
