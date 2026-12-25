# ADR-0010 回放驱动迁入 MoonBit native（driver.mjs 降级为兼容层）

- 状态：Accepted（2026-12-25 实施完成：`replay` 子命令 + `--plan` + stateful 全部迁入，`driver/driver.mjs` 已删除）
- 日期：2026-12-25
- 相关：ADR-0004、ADR-0008、PRD §3、DR-01…DR-25、S-34、IP-06/IP-07

## 背景

PRD §3 的价值主张是「语言原生：命令行用 MoonBit 写，不引入 Node/Python 作为工具运行时」。
但现状是工具本体仍带两个 Node 脚本：

- `driver/driver.mjs`（328 行）：逐条 spawn 端口、有状态 JSON 行协议、`--plan` 变异执行、超时与截断；
- `bridge/extract-ir.mjs`（169 行）：文本级导出面提取（ESM/CJS/class/方法）。

这直接违背价值主张，而且把"驱动能力"这一核心资产锁在 Node 里，无法作为 MoonBit 组件（C1/C4）复用。

ADR-0008 当时选择"纯文件 IO + 宿主脚本"的理由是 `core/async` 在 `0.1.20260703` 上不可用。
2026-12-25 复核（[S-34]，工具链 `0.1.20261207`）：

- 有效 core（SeekMoon 工具链 `lib/core`，77 包）已含 `async/{process,fs,shell,http,socket,tls,signal}`、`diff`、`path`、`lexbuf`、`compress`；
- `core/async/fs`、`process` 的 `moon.pkg` 用 `#cfg(any(target="native", target="wasm"))` 门控：**native/wasm 可用，js 目标无这些 API**；
- 实测：scratch 工程在 native 下 import `core/async/process` + `fs`，`@process.run("moon", ["version"], stdin=Empty, stdout=Collect)` 成功；
- API 面覆盖 driver 需要的一切：`run` / `spawn(@async.TaskGroup, …, stdin, stdout, stderr, cwd, cancel_handler, accepted_exit_code)`、`Process::wait`、`SharedProcessInput`/`WriteToProcess`/`ReadFromProcess`（`read_line`/`read_until`/`read_all`）、`graceful_cancel(timeout)`/`hard_cancel`、`@async.with_timeout_opt`。
- 注意：`core/async/shell.Cmd` 已标记 deprecated，迁移应直接用 `process` / `spawn`，不再引入 `shell`。

## 备选方案

| 方案 | 说明 | 风险 |
| --- | --- | --- |
| A 维持 Node 驱动 + 提取器 | 现状，零改动 | 违背价值主张；核心能力寄生在外部运行时；组件无法复用 |
| B 用 C FFI 自己封 `fork/exec`/`_popen` | 不改依赖 | 重复造轮子；Windows/Unix 语义与管道/超时处理易错；jS 后端仍要另写 |
| C 用 `core/async/process`+`fs` 在 CLI 内实现驱动（native/wasm），`driver.mjs` 先留作兼容 | 复用标准库；与 ADR-0004「工具本体仅 native」一致 | js 目标不能用 async/process（本来工具本体也不以 js 为发布目标）；Windows 上交互式管道需实测 |
| D 把驱动写成 js 目标程序 | 用 Node 运行时 | 把外部运行时依赖内部化，没解决问题 |

## 决策

采用 **C**，分两步实施：

1. **驱动**：在 MoonBit native 侧新增回放执行能力（复用 `core/async/process` + `fs`），覆盖：
   - 录制回放（逐条 action spawn 端口，stdout/stderr/exit/截断规则按 RF-15/DR-07）；
   - 有状态 JSON 行协议（DR-20…DR-23）；
   - `--plan` 变异执行（DR-16…DR-19）；
   - 超时/取消（`cancel_handler` 或 `with_timeout_opt`）。
   `driver.mjs` 保留为兼容层（CI 双跑一个周期），语义以 `docs/03-spec/driver-contract.md` 为准，**DR 编号与行为不变**。
2. **IR 提取**：用纯 MoonBit 文本级提取器替换 `bridge/extract-ir.mjs`（BI-06 明确不做类型推断，现有实现也是正则级）；`bridge --ir` 的产物格式（`bridge-ir.md`）不变。

工具本体的 async 部分**只声明 native（后续可评估 wasm）**；js 后端 CLI 若保留，则不使用 `core/async/fs|process`，保持现状的 `extern "js"` 平台层，或按 ADR-0004 收敛掉。

## 理由

- 消除「工具依赖 Node」的架构债，兑现 PRD §3；
- 复用标准库而非自建 FFI，符合奥卡姆剃刀；
- 解耦方向正确：驱动能力变成纯 MoonBit 组件，可拆为 C1/C4 回馈生态；
- 行为契约不变（DR 编号），迁移风险可用双路径 + E2E 对比控制。

## 后果

- 正面：native 二进制自包含（除被测 js 端口仍需 Node 运行时外）；`record`/`diff`/`gate` 可在无 Node 的机器上验证 native 端口；驱动可作为组件复用。
- 负面：
  - CLI 将分为 native（含 async 驱动）与 js（仅静态判定？）两套能力，需要文档明确平台矩阵；
  - Windows 上 `core/async/process` 的交互式 stdin/stdout / 超时需真实样例验证（[S-18] 旧注：官方示例曾排除 Windows；本次只验证了一次性 `run`）。
- 约束：迁移期间 `driver.mjs` 与 MoonBit 驱动必须对同一录制产出字节一致的 `observed.jsonl`，否则不得删旧脚本。

## 失效条件

- `core/async` 的 `process`/`fs` 在未来工具链版本中被移除或行为不兼容（需在 CI 钉版本并跑 E2E）；
- 出现官方/生态的进程驱动组件能直接满足 DR-01…DR-25（优先复用）；
- 若测量证明 native 驱动在 Windows 上无法稳定支持有状态协议，则该部分保留脚本兼容层并在 platform-matrix 标明。

## 实施结果（2026-12-25）

- `driver/driver.mjs` 已删除；回放能力由 CLI 内建 `replay` 子命令（`cmd/moonbit-anything/replay_runner.mbt`）与纯函数层 `src/core/model/replay.mbt` 承担：one-shot `call`、`--plan`（DR-16…DR-19）、有状态 JSON 行协议（DR-20…DR-24）、超时与 1 MiB 截断、DR-13 原子写（`.tmp` + rename）。
- `diff/gate --replay <entry>` 复用同一回放器，经 `FileSystem::with_override` 不写盘注入 observed（CS-20）。
- `bridge/extract-ir.mjs` 亦已删除，由 `ir_extract.mbt` 取代（IP-07）。
- 仓库内已无 Node 脚本；Node 仅作为“被测 js 端口”的运行时保留。
- 协议错位（每请求多写一行）：**已对齐**（2026-12-25）——`replay_stateful_native` 读完响应后用非阻塞 `peek`（0ms 超时）发现已缓冲的多余行，标记当前动作保留、后续动作 `protocol-desync`（见 driver-contract §5 与 `src/core/harness/replay_test.mbt`）。
- 测试：`replay_test.mbt` 6 则；CI 四条链路（one-shot / `--plan` / early-exit / stateful）全部走 `replay`。
