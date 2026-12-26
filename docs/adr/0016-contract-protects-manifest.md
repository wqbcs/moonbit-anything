# ADR-0016 录制完整性契约纳入 `manifest.json`（扩展 CT-05 保护范围）

- 状态：Accepted
- 日期：2026-12-25
- 相关：`contract.md` CT-02 / CT-03 / CT-05 / CT-06、`cli-surface.md` CS-63、`manifest-format.md`、IP-53

## 背景

`contract.json`（CT-01…CT-07）为判定的**期望侧**提供 SHA-256 篡改证据：保护的受保护文件是 manifest 声明的录制文件、`known-diffs.jsonl` 与 fuzz 证据（CT-05）。
`manifest.json` 自身不在保护范围。但 manifest 是**目录的唯一索引**（MF-03），控制：

- `recordings` / `targets`：gate 读取哪些录制；
- `port` / `port_target`：gate 在哪里执行 `moon build/test`；
- `watch_files`：录制侧文件副作用白名单；
- `nondeterministic` / `toolchain`：评估期警告与归一化声明（部分以录制 header 为准，但 manifest 不一致会触发告警）。

因此有写权限者可以只改 manifest（不改录制）就改变 gate 的行为/证据面（例如把 `port` 指向另一目录，或改 `targets`），契约不会报警——这与"让改录制变成显式失败"的信任目标不一致。

## 备选方案

| 方案 | 说明 | 风险 |
| --- | --- | --- |
| A 继续不保护 manifest，仅文档说明 | 不改契约格式与旧数据 | 篡改 manifest 可影响 gate 行为而不可见；已存在 W52 `bridge` 写 manifest 的合法写操作更凸显边界 |
| B 把 `manifest.json` 加入 `contract.json` 的 `files`（chosen） | 复用现有 SHA-256 机制；读/校验路径只多列一个文件 | 旧契约（无 manifest 条目）按 W42 规则会报「未签名文件 manifest.json」，需显式 `contract --write` 重签 |
| C 对 manifest 单独签名或签链 | 可区分"谁签的 manifest" | 增加第二套契约格式与校验链，超出本工具当前威胁模型（tamper-evident，非访问控制） |

## 决策

采用 **B**：

- **写入**：`record` 在写完 manifest 后自动把它列入 `contract.json` 的 `files`（与 `recording.jsonl`、已有 `known-diffs.jsonl`、fuzz 证据一起）；`contract <unit> --write` 同样纳入 manifest。
- **校验**：`gate` 的契约校验与 `contract` 校验模式把 `<dir>/manifest.json` 作为受保护文件加入 present 列表：
  - manifest 内容被改 → `Contract`（4，消息含「指纹不匹配 manifest.json」）；
  - 旧契约未列 manifest（文件却在）→ `Contract`（4，消息含「未签名文件 manifest.json」），需显式 `contract --write` 重签；
  - 缺失契约仍按 CT-03 不失败，但 `not_proven` 提示未签名。
- **不改变**：`observed.jsonl` 仍不纳入（CT-05：由回放产生，期望侧才受保护）；契约仍是 tamper-evident 而非访问控制。
- **与 `bridge` 的关系**（W52 / CS-62）：`bridge --entry/--ir` 会更新 manifest `bridge` 字段；若 unit 已有 `contract.json`，更新后契约失效，需显式 `contract --write` 重签（明确动作，不自动重签）。
- 所有仓库样例的 `contract.json` 以新规则重签；规格同步 `contract.md` CT-02/03/05、`cli-surface.md` CS-63、`traceability.md` / `status-audit.md` / `improvement-plan.md`。

## 后果

- 正面：manifest 篡改（`port`/`port_target`/`recordings`/`targets`/`watch_files`/`toolchain` 等）被显式检出；`bridge` 的合法写操作也留下可见的重签动作；保护范围与"目录唯一索引"一致。
- 负面 / 兼容性：既有契约缺少 manifest 条目时 gate/contract 会 fail-closed（4），必须 `contract --write` 重签；这是有意的显式动作。契约 `files` 多一项，文件略大。
- 测试：`contract_test` 增 `W53 / CT-05` 场景（manifest 篡改命中、旧契约未签名命中）；CLI 实测 record 写入契约含 manifest、篡改 manifest → `contract`/`gate` 4；仓库样例契约已重签并验证 `contract: ok (2 file(s))`。

## 失效条件

- 若未来 manifest 不再是人工可维护的索引（例如完全由 `record` 派生且不含策略字段）→ 可重新评估是否仍需单独签名；
- 若引入更完整的供应链签名（例如签整棵 unit 目录）→ 新 ADR 取代本决策，旧契约保持只读兼容或显式失效。
