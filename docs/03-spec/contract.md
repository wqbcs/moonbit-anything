# 可执行规格：contract（录制完整性指纹）

> 状态：Approved · ID 前缀 `CT-` · 2026-12-25 · ADR-0013 / IP-11
> 为什么需要：录像是判定的唯一事实来源（S-37）。若任何人都能改一行 `recording.jsonl` 或 `known-diffs.jsonl`
> 让 `gate` 变绿，`pass` 就不可信（rust-anything 的 contract 机制，S-35）。本规格给录制与豁免面加**指纹契约**，
> 让"改录制"变成**显式失败**而不是静默通过。

## 1. 文件与格式

| 规则 | 内容 |
| --- | --- |
| CT-01 | unit 目录下可选文件 `contract.json`：`{"schema":"moonbit-anything/contract@1","unit":"<unit>","files":{"<文件名>":{"sha256":"<64 位小写十六进制>","bytes":<UTF-8 字节数>}, ...}}`；`files` 的键按升序输出（确定性）；指纹为文件内容的 SHA-256（依赖生态包 `gmlewis/sha256@0.18.4`，见 ADR-0013） |
| CT-02 | 写入方：`record` 在写完 `recording.jsonl` 与 `manifest.json` 后自动写 `contract.json`（含 `manifest.json`（W53 / CS-63）、`recording.jsonl`，以及目录中已存在的 `known-diffs.jsonl` 与 fuzz 证据文件 `fuzz.json` / `fuzz.<target>.json`）；`contract <unit> --write` 显式重算并覆盖（用于有意修改后重新签名，同样含 `manifest.json`）；其他命令只读 |
| CT-03 | `gate` 校验：unit 目录存在 `contract.json` 时必须校验——指纹不匹配 / 契约列出的文件缺失 → `Contract` 错误（退出码 4，`error.code=contract-mismatch`），消息必须指明文件与期望/实际 sha256（或"缺失文件"）；**不得**给出 `pass`；`--accept-known-diffs` 不能绕过契约（只能 `contract --write` 重签或重新 `record`）。**W42 / CS-54**：`contract.files` 为空（空契约）→ `Contract`（4，消息含「contract.files 为空」）；实际存在但 contract 未列出的受保护文件（如事后新增 `known-diffs.jsonl` / fuzz 证据 / `manifest.json`）→ `Contract`（4，消息含「未签名文件 <name>」）。不存在 `contract.json` 不失败，但 `not_proven` 必须追加「录制完整性：未签名（缺少 contract.json；contract --write 可生成）」。**W53 / CS-63**：`manifest.json` 纳入保护（篡改 → 「指纹不匹配 manifest.json」；旧契约无 manifest 条目 → 「未签名文件 manifest.json」，需 `contract --write` 重签） |
| CT-04 | `contract.json` 的 `schema` 非 `moonbit-anything/contract@1`、缺 `files` 等格式错误，或 `unit` 与目录名不一致 → `InvalidFormat`（退出码 4） |
| CT-05 | 保护范围：`manifest.json` 本身（W53 / CS-63 / ADR-0016）+ manifest 声明的全部录制文件（多 target 时各自的 `recordings[T]`）+ 存在的 `known-diffs.jsonl` + 存在的 fuzz 证据（legacy `fuzz.json` 与目标级 `fuzz.<target>.json`，W34 / CS-46）。`observed.jsonl` 由回放产生（`gate --replay` 会重新生成），不纳入指纹；契约只保护**期望侧**。W45 / CS-57：非 `--replay` 的 `diff`/`gate` 在 `not_proven` 追加「观测来源：磁盘 observed.jsonl（未用 --replay 重新生成；observed 不在契约保护范围，CT-05）」。W53：`bridge` 更新 manifest 会使既有契约失效（需显式 `contract --write` 重签） |
| CT-06 | `contract <unit> [--dir <dir>] [--root <dir>] [--write]` 命令：无 `--write` 为校验模式——读 `contract.json` 与实际文件比对，一致 → stdout `contract: ok (N file(s))`、退出码 0；不匹配 → `Contract`（4）；`contract.json` 缺失 → `NotFound`（2，提示先 `--write`）。`--write` → 写 `contract.json` 并打印 `contract: wrote <path> (N file(s))`、退出码 0 |
| CT-07 | `selftest` 增第 7 类 `tamper-record`：对一份已签名的录制做"改 expected / 删文件"后，契约校验必须命中（`Rejected`）；未篡改的对照必须无误报。`selftest` 输出 17 行（`VR-21`；W83 / CS-88 增第 8 类 `loose-http`、W97 / CS-102 增第 9 类 `extra-sideeffect`、W101 / CS-106 增第 10 类 `swapped-cases`、W114 / CS-119 增第 11 类 `missing-case`；W115 / CS-120 增第 12 类 `extra-case` 后输出 14 行，第 7 类仍为 `tamper-record`；W129 / CS-134 增第 13 类 `unaccepted-exemption`；W137 / CS-142 增第 14 类 `tamper-fuzz`；W143 / CS-148 增第 15 类 `tamper-known-diffs`；W151 / CS-156 增第 16 类 `cross-target`；W191 / CS-197 增第 17 类 `fake-proven`） |

## 2. 威胁模型（诚实声明）

- 契约是**篡改证据**（tamper-evident），不是访问控制：有写权限的人可以同时改写 `contract.json`。
  它防的是"悄悄改录制/豁免让它变绿"，并让重签成为**显式动作**（`contract --write` / `record`），在 diff/评审中可见。
- 不保护 `observed.jsonl`（见 CT-05）；要验证端口真实行为请用 `gate --replay <entry>`（内建回放器重新生成 observed）。
- **不要把 `--json` 的 stdout 重定向到 `<dir>/contract.json`**（W242）：`contract --write` 写的就是该路径，
  shell 会先创建/截断它，`--write` 再用临时文件 `rename` 覆盖——Linux 上重定向的 inode 被顶掉（报告丢失，
  `grep '"mode": "write"'` 必失败），Windows 上 `rename` 因句柄被占用直接报 `io` 4。CI 因此用独立文件接
  stdout（`.ci-all/contract-write.json`）；同理 `check` 模式的输出也不要用契约文件名。

## 3. 对应测试

| 用例 ID | 测试点 |
| --- | --- |
| CT-T01 | `sha256_hex` 命中已知向量（空串 / `abc`），输出 64 位小写十六进制（`contract_test.mbt`） |
| CT-T02 | `contract_text` 确定性（输入顺序无关）+ `verify_contract` 对相同内容返回空（`contract_test.mbt`） |
| CT-T03 | 篡改一字节 / 文件缺失被命中；`unit` 不一致与坏 schema → `InvalidFormat`(4)（`contract_test.mbt`） |
| CT-T04 | `selftest` 第 7 类 `tamper-record` 被拒且不误报（`selftest_test.mbt`）；CLI 实测见 `status-audit.md` §6 |
| CT-T05 | `manifest.json` 纳入契约：篡改 manifest → 「指纹不匹配 manifest.json」；旧契约无 manifest 条目 → 「未签名文件 manifest.json」（W53 / CS-63 / ADR-0016） | `contract_test.mbt`（W53 / CT-05）；CLI 实测（样例契约重签、篡改 manifest → `contract`/`gate` 4） |
