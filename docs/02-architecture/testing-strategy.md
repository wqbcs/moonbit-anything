# 工具自身的测试策略

> 状态：Approved · 2026-12-22
> 为什么需要单独一份：`selftest` 只证明"能抓造假"，不证明"工具本身正确"。两者是不同的信任问题。

## 1. 分层（L0–L5）

| 层 | 测什么 | 跑在哪 | 是否进 `gate` |
| --- | --- | --- | --- |
| **L0 单元** | 纯函数：归一化管线、差异对齐、计数恒等式、错误映射 | `js` 后端（快）+ `native` 抽样 | 是（`moon test`） |
| **L1 快照** | `report@1` 的稳定形态、各格式投影（JUnit/TAP） | `js` | 是 |
| **L2 集成** | 用 `examples/<unit>/` 的真实录制跑 `record → bridge → diff → gate` | `native` | 是 |
| **L3 selftest** | 17 类造假手法必须被拒（含 `tamper-record` 契约校验、`loose-http` HTTP 响应头差异（W83 / CS-88）、`extra-sideeffect` 额外文件副作用（W97 / CS-102）、`swapped-cases` 用例互换（W101 / CS-106）、`missing-case` 用例漏报（W114 / CS-119）、`extra-case` 用例多报（W115 / CS-120）、`unaccepted-exemption` 未显式接受的豁免（W129 / CS-134）、`tamper-fuzz` 伪造 fuzz 证据（W137 / CS-142）、`tamper-known-diffs` 伪造 known-diffs 豁免条目（W143 / CS-148）、`cross-target` 跨 target 比较（W151 / CS-156）与 `fake-proven` 缺契约/构建证据仍宣称 `proven`（W191 / CS-197）） | `native` | 是（M2 起） |
| **L4 跨后端** | 同一 unit 在 `js` / `native` 的录制各自回放；禁止跨 target 比对 | `js` + `native` | M4 起 |
| **L5 回归** | 历史 bug 的最小复现（每条一个 fixture） | `native` | 是 |

| 规则 | 内容 |
| --- | --- |
| TS-01 | L0/L1 必须能在**无网络、无外部进程**下跑（依赖 `platform_test` 的 fake 实现，`architecture.md` §1.5） |
| TS-02 | L2 起允许依赖 Node（被测程序本来就是 Node 程序）；CI 里显式声明 Node 版本 |
| TS-03 | 每层都必须有"失败样例"（故意写错的输入），只测通过路径的层不算完成 |
| TS-04 | L3 的 17 类手法与 `cli-surface.md` 的 `selftest` tactic 标识一一对应（含 `tamper-record`、`loose-http`、`extra-sideeffect`、`swapped-cases`、`missing-case`、`extra-case`、`unaccepted-exemption`、`tamper-fuzz`、`tamper-known-diffs`、`cross-target` 与 `fake-proven`） |

## 2. 每层的具体做法

### L0 单元
- 纯函数直接 `test`；用 `inspect(x, content=...)` 做黄金值。
- 归一化管线：逐步骤、逐顺序写用例（VR-T01…VR-T03）。
- 计数恒等式：随机生成 counts 三元组，断言 `cases = matched + diff + skipped`（VR-31）。

### L1 快照
- `report@1` 固定输入 → `inspect` 快照；改动 schema 必须显式 `moon test -u` 并 review 快照 diff。
- JUnit/TAP 投影：快照 + 再用标准工具解析一次（避免"自己生成自己校验"）。

### L2 集成（fixtures）
| fixture | 覆盖点 |
| --- | --- |
| `examples/hello/` | 最小闭环：argv、stdout、退出码（js target，期望 `pass`、退出码 0） |
| `examples/hello-fail/` | 同一录制 + 失败端口：期望 `fail`（退出码 1） |
| `examples/stateful/` | `ctor`/`method`/`handle`（RF-27…RF-29）；MoonBit native 状态端口 `port-moonbit/` |
| `examples/http-crud/` | 代理录制、`$PORT` 占位、头部归一化（RF-17…RF-19/RF-31）；MoonBit HTTP 端口 `port/` |
| `examples/fuzz/` | 变异计划与 `fuzz.json`（双侧运行，行为不一致 → `fail`） |
| `examples/text/` | TS 导出面 → `bridge --ir` 骨架，生成物可编译 |
| `examples/js-semantics/` | JS 语义陷阱 10 个用例（Node oracle ↔ MoonBit native 端口；反例 `port-wrong.js`） |
| `examples/from-tests/` | 外部 `node:test` 测试 → seed JSONL → `inputs` → `input-set@1` → `record --inputs` |
| `examples/app-session/` | 多入口 `session@1` 会话：`app replay` 顺序回放并合并 observed |

| 规则 | 内容 |
| --- | --- |
| TS-05 | 每个 fixture 必须自带 `README.md`（一句场景 + 期望裁决 + 如何跑），且**只含合成数据** |
| TS-06 | fixture 的录制必须由 `record` 命令生成，不得手写"看起来对"的 JSONL |

### L3 selftest
- 17 个 tactic：`hardcode` / `ignore-error` / `loose-exit` / `truncate` / `skip-sideeffect` / `fallback` / `tamper-record` / `loose-http` / `extra-sideeffect` / `swapped-cases` / `missing-case` / `extra-case` / `unaccepted-exemption` / `tamper-fuzz` / `tamper-known-diffs` / `cross-target` / `fake-proven`（`selftest --only` 列出的全集）
- 每个 tactic：植入 → 断言 `diff` 非 0 或 `gate` fail → 断言报告里出现对应 `kind`/`warnings`
- 反向：正确端口必须 pass（否则 selftest 会"宁杀错不放过"而失去意义）

### L4 跨后端
- 同一 unit 两套录制（`targets: ["js","native"]`）；`gate --target all` 分组输出（VR-29）
- 断言：跨 target 比对 → `error`（VR-25/VR-T11）

### L5 回归
- 每条历史 bug 一个 fixture 目录，命名 `regress-<issue号>-<短描述>`
- 修 bug 的 PR 必须同时加 fixture（DoD 的一部分）

## 3. CI 矩阵

| job | 内容 | 触发 |
| --- | --- | --- |
| `check-test` | 规划校验（`validate.mjs`）、`moon version --all`、`moon check --deny-warn --target js/native`、`moon test --target js` 与 `--target native` | push（所有分支）与 PR |
| `fmt` | `moon fmt --check` | push 与 PR |
| `cli-e2e` | 真实 CLI 端到端断言集：`examples/hello`（期望 0）、`hello-fail`（期望 1）、`stateful`、`http-crud`、`js-semantics`、`from-tests`、`app-session`，以及 `selftest`、`obligations`/`prove`、`go`、`app replay`/`record`、`gate --target all`、`trace` 自检、examples 索引一致性等 | push 与 PR（ubuntu-latest） |
| `platform-matrix` | `platform <os> (<target>)`：ubuntu/macos/windows-latest × js/native 的 check、test 与 CLI 冒烟；`continue-on-error` 仅 Windows × native（实验，见 R-18） | push 与 PR |

| 规则 | 内容 |
| --- | --- |
| TS-07 | 环境统一用 `hustcer/setup-moonbit@v1`，并缓存 `~/.moon`（R-17 的 registry 超时问题） |
| TS-08 | CI 必须打印 `moon version --all` 到日志，作为"验证于哪个工具链"的证据 |
| TS-09 | 任一 job 失败不得自动重试超过 1 次（避免掩盖不确定性） |

## 4. 覆盖与置信

| 规则 | 内容 |
| --- | --- |
| TS-10 | `moon coverage` 报告纳入 CI 产物；`core/compare` 与 `core/judge` 的覆盖目标 ≥ 80% |
| TS-11 | 覆盖率不作为合并硬门槛（避免为覆盖率写无意义测试），但下降超过 5% 必须在 PR 里解释 |
| TS-12 | 工具自身的 `not_proven` 也要输出：哪些规格条目尚无测试（由 `04-process/traceability.md` 核对） |
| TS-13 | **解析器需要 oracle**：`mooniface` 的解析用例必须基于**真实** `moon build/test` 输出。当前以 `src/core/model/fixtures.mbt` 里的常量保存真实抓取文本（构建成功/失败、测试汇总成功/失败），并由 `fixtures_test.mbt` 断言。之所以不用 `tests/fixtures/*.{json,txt}` 文件：纯函数层无 IO（R-20），读文件会引入平台依赖 |

## 5. 待补（M1 前）

- [x] `kind=timeout` 已补进 `verdict-rules.md` §2（VR-14 直接 fail）
- [x] 样例已补齐到 9 个（hello、hello-fail、stateful、http-crud、fuzz、text、js-semantics、from-tests、app-session，见 `examples/README.md`）；早期计划里两个未落地的样例场景（错误路径、文件副作用）没有单独立目录，相关覆盖改由 `examples/hello-fail` 与 CI 的 `watch_files`/失败路径步骤承担
- [x] `mooniface` 多包输出汇总行语义：W230 在仓库（多包工程）实测 `moon test --target js` 输出仅 1 条汇总行（`Total tests: 505, passed: 505, failed: 0.`，位于末尾）；解析器取各自汇总最后一条与当前工具链一致
- [x] CI 文件落地（`.github/workflows/ci.yml`；W229 复核：含 check/test/fmt、cli-e2e、platform-matrix、setup/obligations/prove、app replay/record、go、selftest、trace 等步骤）
- [x] 平台层 fake 边界（W230 对账）：`model/platform.mbt` 只抽象 `FileSystem`（内存 fake 供 `run_test`/`run_unit` 等纯函数测试）；进程/HTTP 不走该 fake，分别由 `harness/replay_js.mbt`（js 桩报 Toolchain）、`proc_capture_test`/`harness/replay_test`（native 真实进程，无 node 则跳过）与 `http_replay_test`/`http_proxy_test` 覆盖
