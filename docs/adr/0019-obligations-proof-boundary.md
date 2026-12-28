# ADR-0019 `obligations` / `prove` 证据边界与构建证据归属

- 状态：Accepted
- 日期：2026-12-25
- 相关：`cli-surface.md` §2 `obligations`、§3.1、CS-187/CS-188/CS-192、`extending.md` §7、`obligations.mbt`、`commands_evidence.mbt`、IP-185 / IP-186

## 背景

- W181（CS-186…CS-188）为预留能力族写了实现前契约；W185（CS-187 / CS-192）把 `obligations` 落为真实子命令：只读已有证据（录制 / observed / fuzz / manifest / contract），推导 12 条行为义务，`status` ∈ `proven`/`unproven`/`excluded`，无证据一律 `unproven`，存在 `unproven` → 退出码 1。
- 下一条预留命令 `prove` 的草案（CS-188）同时写了两条互相冲突的要求：①「只汇总既有证据，不在内部隐式构建/回放」（只读，除 `--report`）；②「禁止在端口构建/测试未执行时给出 `proven`」。仓库目前没有任何持久化的构建/测试证据产物（`gate` 只在进程内执行 `moon build/test` 并把结果写进当次 `report@1`，不落盘可供回读）。
- 因此若两者同时成立，`prove` 在当前证据面下永远只能 `not_proven`。必须在实现前明确构建/测试证据从哪里来。

## 备选方案

| 方案 | 说明 | 风险 |
| --- | --- | --- |
| A `prove` 在声明端口包时复用 `gate` 的构建/测试 | `--port` 或 `manifest.port` 可解析时调用既有 `gate_build_test`（`moon build --target T --release` + `moon test --target T`，构建 target 取 `manifest.port_target`，缺省评估 target，与 CS-49 一致），把结果作为 `build` 义务；未声明端口包时固定为 `not_proven` 阻断项 | 违背草案「纯只读」字面；但只执行构建/测试、不回放端口程序、不发起网络，与 `gate` 同源 |
| B `prove` 严格只读并把构建/测试列为固定阻断 | 不改任何执行面；恒输出 `not_proven`（在缺证据文件的前提下） | 命令永远不可能 `proven`，兑现不了「证明」语义 |
| C 先做 `gate` 证据文件再让 `prove` 只读消费 | 新增 `gate` 落盘证据 schema（如 `gate-evidence@1`）与写盘选项，`prove` 只读该文件 | 新增数据格式与 schema 版本线，范围更大；需另立规格与 ADR |

## 决策

采用 **A**（并在后续实现波次按此落地；本文不改变当前 CLI 行为，`prove` 仍为保留命令返回 `Usage` 2）：

1. **构建/测试证据归属**：`prove` 允许在可解析端口包（`--port` 或 `manifest.port`）时复用 `gate_build_test` 执行 `moon build --target T --release` + `moon test --target T`，结果作为义务 `build`（`proven` = 构建与测试通过；失败 → `fail`；未声明端口包 → 固定 `not_proven` 并写明「端口构建/测试：未执行（未声明端口包；--port 或 manifest.port 可提供）」）。`prove` **不**隐式回放端口程序、不发起网络（回放证据只来自既有 `observed.jsonl` / `fuzz.json` / 录制）。
2. **`proven` 的硬条件**（全部满足才可 `verdict=proven`，否则 `not_proven` 或硬失败给 `fail`，并在 `not_proven[]` 逐条写明缺什么）：契约已签名且校验通过（`contract.json`，CT-03/CT-05）；评估非 `fail`（无硬失败差异、fuzz 无 `mismatches>0`、无疑似硬编码）；`obligations` 无 `unproven`（含 `build` 义务、`observed`、`error-branches`、维度、观测面、`new-input`、`contract`）；退出码 0=`proven`、1=`not_proven`/`fail`、2=Usage、3=Io/Toolchain、4=InvalidFormat。
3. **输出契约**：`proof@1` 在草案字段（`schema`/`unit`/`target`/`verdict`/`not_proven`/`obligations`/`evidence_refs`/`toolchain`）基础上增加 `build` 证据字段（`{checked, ok, target, detail?}`）；只增不改，实现时在 `cli-surface.md` §2 与 §5 登记。
4. **`obligations` 保持只读**：不因本决策改变（W185 已实现：只读已有证据、无证据不 `proven`、`status` 封闭集）。

## 后果

- 正面：`prove` 的构建证据来源明确，与 `gate` 同源且不新增数据格式；未声明端口包时诚实 `not_proven`；`obligations` 只读口径不受影响。
- 负面：`prove` 不再是纯只读（声明端口包时会执行 `moon build/test`）；文档需明确它与 `gate` 的分工（`gate` 做裁决，`prove` 做证据汇总 + 构建义务补齐）。
- 不影响现有 21 个子命令的 CLI 契约、schema 与判定规则；`prove` 当前仍返回 `Usage` 2。
- CS-188 由本 ADR 细化（构建证据归属 + `build` 义务 + `proof@1` 的 `build` 字段）。

## 失效条件

- 方案 C 落地（`gate` 持久化证据文件）后，`prove` 可改为纯只读消费（新 ADR supersede 本文）。
- 未来提供外部签名的构建证据包，使 `prove` 无需自行执行构建/测试。
- 若最终决定 `prove` 放弃构建证据维度（不再给 `proven`），本文随之失效。
