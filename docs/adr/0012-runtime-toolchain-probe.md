# ADR-0012 工具链版本运行时探测（取代硬编码）

- 状态：Accepted
- 日期：2026-12-25
- 相关：CS-10、BR-17、ADR-0004、ADR-0010、IP-04、S-34

## 背景

`cmd/moonbit-anything/main.mbt` 把 `moon_version` 寫死为 `"0.1.20260703"`（`info` 输出、`record`/`diff`/`gate`/`confidence` 传给 `run_unit` 或 `record_from_observed`）。
实际工具链（本机）是 `moon 0.1.20261207`，因此：

- `report.toolchain.moon` / `manifest.toolchain.moon` 记录的是错的版本；
- `info` 报的版本与实机不符，违背 CS-10 / BR-17（"实际版本、最小自检"）；
- 每次升级工具链都要改代码字面量（硬编码 = 反演进），且 `examples/*/manifest.json` 与字面量强耦合，曾造成"不敢升级"。

本机验证（[S-34]）：`core/async/process` 在 native 下可用；`core/async` 在 js 下可用（`@async.sleep` 可编译运行），且 MoonBit 的 `#cfg(target="...")` 可在函数/文件级分流。

## 备选方案

| 方案 | 说明 | 风险 |
| --- | --- | --- |
| A 保留字面量，升级时手改 | 零成本 | 永远滞后；报告失真；再犯"硬编码"错误 |
| B 编译期注入（构建脚本读取 `moon version`） | 无需运行时 spawn | 需要构建系统钩子（MoonBit 无标准预构建步骤）；跨后端产物难以单测 |
| C 运行时探测 + 环境变量覆盖 | `info`/`record`/`diff`/`confidence` 调一次 `moon version`；`MBT_ANY_MOON_VERSION` 可覆盖（CI/离线/测试）；解析失败回落 `"unknown"`，不阻塞主流程 | 每次命令多一次子进程（毫秒级）；js 后端依赖 Node `child_process` |
| D 从 manifest 读回显 | 无 spawn | `info` 无 manifest 时无从得知；报告仍是旧值 |

## 决策

采用 **C**：

- 纯函数层（`src/core/model/version.mbt`）：
  - `parse_moon_version(output) -> String`：取首行 `moon <version> (...)` 的第二段；非法/空 → `""`。
  - `parse_node_version(output) -> String`：去首尾空白与可选 `v` 前缀。
  - `resolve_moon_version(env_override, probed) -> String`：env 非空优先 → 探测值 → `"unknown"`。
- CLI 层（`cmd/moonbit-anything/version_probe.mbt`）：
  - native：`@process.run("moon", ["version"], stdin=Empty, stdout=Collect, stderr=Collect)`；js：`globalThis.process.getBuiltinModule("child_process").execFileSync("moon", ["version"])`。
  - 仅在需要的子命令上探测（`info` / `record` / `diff` / `gate` / `confidence`），`selftest`/`coverage`/`bridge`/`fuzz`/`scan` 不付 spawn 成本。
  - CLI 入口改为 `async fn main`（native/js 均验证可编译运行；js 侧用 `@async.sleep(0)` 满足 async 语义）。
- `info --json` 按 CS-10/BR-17 输出 `{ "moon", "mbt_any", "node", "targets_supported", "manifest" }`；
  `targets_supported` 取 `["js","native"]`（wasm-gc 按 PM-02 为 N，不得声明）。
- `MBT_ANY_MOON_VERSION` 为显式覆盖（测试、CI 或无 `moon` 环境）；文档写入 `cli-surface.md` §4 环境变量表。

## 理由

- 报告如实反映实际工具链（可信裁决的一部分：`toolchain` 字段本来就是为了溯源）；
- 环境变量覆盖让测试与 CI 可确定性、无副作用；
- 不引入新依赖：native 用 `core/async/process`（ADR-0010 同一路线），js 用已有 Node 内置能力；
- 失败降级 `"unknown"` 而非报错：`info` 是信息命令，探测失败不应让用户无法查看其他状态。

## 后果

- 正面：去掉裸字面量；升级工具链不再需要改代码；`report.toolchain`/`manifest.toolchain` 真实；`info --json` 可被 CI 断言。
- 负面：
  - `diff`/`gate` 每次调用多一次 `moon version` spawn（毫秒级；若未来有性能顾虑可按 env 缓存或并入已有 `moon` 调用）；
  - js 目标要求 `process.getBuiltinModule`（Node ≥ 20.16；与现有 `platform_js` 同前提）；
  - `main` 变为 async，native 产物需 async runtime（随 core/async 带来；体积/启动成本需在后续基准里量化）。
- 约束：`MBT_ANY_MOON_VERSION` 只影响报告与工具链元数据，不改变判定结果；设置非法值必须原样进入报告（可追溯），不静默清洗。

## 失效条件

- 若 `core/async/process` 被移除或 js 目标不再支持 `async fn main`，则改为构建期注入或仅保留 env 覆盖；
- 若出现官方的"编译期嵌入工具链版本"能力，改用该方式（更少 spawn）。
