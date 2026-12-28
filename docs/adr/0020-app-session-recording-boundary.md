# ADR-0020 `app record` / `app replay` 整应用录制与回放的范围与最小切片

- 状态：Accepted
- 日期：2026-12-25
- 相关：`cli-surface.md` §3/§3.1、CS-186、`extending.md` §7、`recording-format.md`（RF）、`driver-contract.md`（DR）、`harness`、`proc_capture`、ADR-0010、ADR-0018、IP-192

## 背景

- 预留能力族中 `setup`（W188）、`obligations`（W185）、`prove`（W187）已实现；`go`（编排入口）与 `app record` / `app replay`（整应用录制与回放）仍是草案（CS-186：调用返回 `Usage` 2）。
- §3.1 草案对 `app *` 只写了「多入口/多进程/多文件的会话级录制，复用 `recording.jsonl`/`observed.jsonl` 与 `harness` 回放器；会话级元数据走 RF 扩展」，没有定义：会话索引长什么样、动作如何归属到入口、哪些能力明确不做、以及它与既有 `diff`/`gate`/`obligations`/`prove` 的裁决关系。
- 不先定边界就实现，容易把「整应用」扩成系统调用追踪/UI 自动化/远程采集，偏离本地优先（ADR-0005）、跨语言原程序 oracle 与证据诚实（VR-26）的定位；也容易绕过既有判定链自造 `pass`。

## 备选方案

| 方案 | 说明 | 风险 |
| --- | --- | --- |
| A 单入口复用 unit | 把 app 当作单入口 unit 的别名 | 无法表达多入口/多进程/多文件会话，等于不解决需求 |
| B 系统调用/插桩追踪 | 用平台追踪或注入采集所有进程行为 | 平台绑定重（会新增 `#cfg`，违反 ADR-0018 预算只减不增）；跨语言原程序（Node/MoonBit 原生）不统一，且未在本仓库验证 |
| C 会话清单 + 既有动作行扩展（选择） | 新增最小会话清单 `session@1` 列出入口；动作行沿用 `recording.jsonl`/`observed.jsonl` 格式并增加可选 `entry` 归属字段；回放与比较复用 `harness`/`proc_capture`/`diff_recordings`/`evaluate` | 需要 RF/DR 扩展与新的会话编排代码；范围必须严格限定 |

## 决策

采用 **C**（仅定边界与最小切片；当前 CLI 行为不变，`app *` 仍返回 `Usage` 2）：

1. **会话清单 `moonbit-anything/session@1`**（新文件格式，后续实现时写规格并登记到 `cli-surface.md` §5 文件清单）：
   `{ "schema": "moonbit-anything/session@1", "unit": "<unit>", "target": "js|native", "entries": [ { "name": "<entry-name>", "kind": "exec"|"node"|"moonbit", "path": "<相对/占位符路径>" } ], "watch_files": [...], "clock": "<ISO-8601>" }`；
   字段只增不改；`entries` 顺序即录制/回放顺序（确定性）。
2. **动作行扩展（向后兼容）**：`recording.jsonl` / `observed.jsonl` 的 header 与动作行保持既有 RF 格式；动作可选字段 `entry`（字符串，对应 session `entries[].name`）标识该动作所属入口；缺省视为单入口会话（与既有 unit 录制等价）。路径/环境/标准输入仍使用既有占位符闭环（RF-21、CS-50/CS-99/CS-181），不新造占位符体系。
3. **执行与比较复用既有组件**：录制/回放编排复用 `harness` + `proc_capture`（不新增平台 `#cfg`，遵守 ADR-0018）；比较与裁决继续走 `diff_recordings` / `evaluate` / `gate` 的证据口径，`app` 自身**不得自造 `pass`**，未证明项必须进入 `not_proven`（VR-26）；`obligations`/`prove` 对会话级录制的义务口径在实现波次补充（仍遵守 CS-187/CS-188 与 ADR-0019）。
4. **非目标（明确不做）**：不做 GUI/窗口/输入注入；不做系统调用/内核追踪；不做跨机远程录制或云端上传（本地优先，ADR-0005）；不自动改写原程序；不引入 Node/Python 作为工具运行时；不为整应用新增平台能力分支（需要时先按 ADR-0018 触发 `virtual` spike）。
5. **实现前置清单**（后续波次按 CS-186 解除保留前完成）：`recording-format.md` RF 扩展（session@1、动作 `entry` 字段与校验）、`driver-contract.md` DR 扩展（多入口回放生命周期）、`model/session.mbt` 纯函数（清单解析/校验、入口引用、确定性顺序）+ 测试、`cli-surface.md` §2 `app` 小节与 CS 规则、`commands_*.mbt` 编排实现与退出码（0 成功；1 分歧；2 Usage；3 Io/Toolchain；4 InvalidFormat）、`obligations`/`prove` 的会话口径、样例与 CI。

## 后果

- 正面：`app *` 的边界、最小数据模型与复用路径清晰；不引入平台追踪/`#cfg` 负担；会话级动作仍可被既有 `diff`/`gate`/`obligations`/`prove` 消费，证据链不断。
- 负面：新增一种文件格式 `session@1` 与 RF/DR 扩展；多入口回放编排仍待实现；§3.1 草案表保留 `app *` 直至实现完成。
- 不影响现有 23 个子命令的 CLI 契约、schema 与判定规则；`app *` 当前仍返回 `Usage` 2。

## 失效条件

- 未来需要跨进程系统调用级观测且 ADR-0018 触发 `virtual` spike 通过后，可另立 ADR 扩展采集层（新 ADR supersede 本文相关限制）。
- 若业务决定放弃整应用场景（不实现 `app *`），本文随之失效。
