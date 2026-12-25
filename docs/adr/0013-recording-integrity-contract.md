# ADR-0013 录制完整性契约（contract.json + SHA-256）

- 状态：Accepted
- 日期：2026-12-25
- 相关：IP-11、PRD §3、CT-01…CT-07、VR-21/VR-36、CS-24、ER-01/ER-04、S-35、S-49

## 背景

`gate` 的唯一事实来源是 `recording.jsonl` 与 `known-diffs.jsonl`（[S-37]）。
它们只是普通文件：任何人都能删掉一条失败用例、改掉 `expect`、或多写一条豁免，让 `gate` 变绿——`pass` 失去意义。
rust-anything 在 v6 提供了 contract SHA-256 机制（录制被削减需显式接受，[S-35]）；IP-11 要求我们做同等能力：
**改录制必须变成显式失败，重签必须成为显式动作**。

## 备选方案

| 方案 | 说明 | 风险 |
| --- | --- | --- |
| A 指纹写进 `manifest.json` | 少一个文件 | manifest 是索引，GATE 之外还涉及 MF-01…MF-17 的生命周期（MF-14 updated_at 等）；重签会扰动索引；且 manifest 本身本来就可以被写 |
| B 独立 `contract.json`（选） | 单职责：一个文件只放指纹；`contract` 子命令校验/重签；`record` 自动签名 | 多一个文件；需要 gate 增加一步校验 |
| C 外部签名/远端存证 | 强防篡改 | 违反本地优先、离线可复核（价值 #3）；过重 |

## 决策

采用 **B**，细则见 `docs/03-spec/contract.md`（CT-01…CT-07）：

1. unit 目录下可选 `contract.json`：`{"schema":"moonbit-anything/contract@1","unit":"…","files":{"<name>":{"sha256":"…","bytes":N}}}`；
   保护范围 = manifest 列出的全部录制 + 存在的 `known-diffs.jsonl`；`observed.jsonl` 不纳入（由回放产生，`--replay` 会重新生成）。
2. **SHA-256 用生态包 `gmlewis/sha256@0.18.4`**（Apache-2.0，纯 MoonBit，registry 可解析；本机 js/native 双后端用已知向量 `abc` 验证通过，S-49）。
   理由：不重复造轮子（奥卡姆剃刀）；比自写 150 行密码学更可审计。代价见"后果"。
3. 写入：`record` 自动写 `contract.json`；`contract <unit> --write` 显式重签（有意修改后）。
4. 校验：`contract <unit>` 校验模式；`gate` 在存在 `contract.json` 时必须校验，不匹配/文件缺失 → 新增错误变体 `Contract`（退出码 4，`error.code=contract-mismatch`，消息指明文件与期望/实际哈希），`--accept-known-diffs` 不能绕过。
5. 缺失 `contract.json` 不失败（向后兼容），但 `gate` 的 `not_proven` 必须追加「录制完整性：未签名（缺少 contract.json；contract --write 可生成）」。
6. `selftest` 增第 7 类 `tamper-record`（VR-21）：篡改/删文件后契约校验必须命中，未篡改对照不得误报。

## 理由

- 直接强化价值 #1「可信的通过」：堵住"改录制变绿"的路径；
- 契约只保护期望侧，职责清晰；与 `--replay`（重新生成 observed）互补；
- 诚实声明威胁模型：这是**篡改证据**（tamper-evident），不是访问控制——有写权限的人仍可同时改 `contract.json`，但必须显式执行重签动作。

## 后果

- 正面：`gate` 可检出录制/known-diffs 被削减或改写；`contract --write` 让"接受新事实"成为可审计动作；`selftest` 覆盖 7 类造假。
- 负面 / 约束：
  - 首次引入 registry 外部依赖 `gmlewis/sha256`（及其传递依赖 `gmlewis/base64`）：`moon check/test` 需要可达 mooncakes.io 或本地缓存（CI 原本就要拉工具链）；版本在 `moon.mod` 钉死 `@0.18.4`；`NOTICE` 与 `sources.md` 登记。
  - 新增错误变体 `Contract`（ER-01 封闭集 6→7）：按 ER-01 要求以本 ADR 记录并同步 `errors-and-diagnostics.md`。
  - 已有示例与临时测试单元默认未签名：不签名只产生 `not_proven` 行，不改变 verdict；仓库示例已补 `contract.json`。
  - 内存/多 target 场景：`contract` 保护 manifest 列出的全部录制文件；`observed.<T>.jsonl` 仍不在保护范围（与 CT-05 一致）。

## 失效条件

- 若 `gmlewis/sha256` 不可用/被 yank/行为不兼容：按 ADR 可替换为其它纯 MoonBit SHA-256 实现（接口只有 `sha256_hex(String) -> String`）。
- 若生态出现官方 `core/crypto` 级 SHA-256：迁移到 core，删除外部依赖。
- 若未来引入远端/签名存证：本 ADR 的 `contract.json` 格式保留，可增加签名字段（CT-01 只增不改）。
