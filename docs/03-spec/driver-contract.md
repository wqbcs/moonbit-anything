# 可执行规格：driver 契约（ADR-0008）

> 状态：Approved · ID 前缀 `DR-` · 2026-12-22
> 为什么需要：纯函数层不执行任何程序（ADR-0008）。"跑原程序/端口并采集观测"由宿主脚本承担，
> 它的输出必须是 `observed.jsonl`，结构与本规格一致，否则 `diff` 无法消费。

## 1. 调用方式

```bash
moonbit-anything replay <recording.jsonl> --entry <path-to-port> --out <observed.jsonl> [--timeout 30000]
```

> **2026-12-25 迁移完成（ADR-0010 / IP-06）**：驱动已是 CLI 内建 `replay` 子命令（`src/core/harness/replay.mbt` + `src/core/model/replay.mbt`，IP-16 后逻辑在独立包 `harness`），旧 `node driver.mjs` 已删除。下表规则不变，仅把“驱动”理解为 `replay` 命令。

| 规则 | 内容 |
| --- | --- |
| DR-01 | 必填 `--recording`、`--entry`、`--out`；缺任一即退出码 2 且打印用法 |
| DR-02 | 只读 `--recording`，只写 `--out`；不得修改录制与端口源码 |
| DR-03 | 不依赖网络；不安装依赖；实现只用 MoonBit core（`core/async/process` + `fs`）与 Node 内置模块（仅当端口入口为 js/cjs/mjs 时经 `node`） |

## 2. 输出格式

| 规则 | 内容 |
| --- | --- |
| DR-04 | `--out` 首行必须是录制里的 **header 原样复制**（保证 `diff_recordings` 的 unit/target 校验通过） |
| DR-05 | 其后每个 action 一行：`{"t":"call","id":"<录制里的 id>","input":<原 input>,"expect":{...}}` |
| DR-06 | `expect` 至少包含 `exit`（整数；信号退出为负数）与 `stdout`/`stderr`（字符串）；可选 `files`：受监视文件在动作结束后的内容快照（`watch_files` glob 语义见 RF-16；未声明或未命中时不出现该键，W61 / CS-66） |
| DR-07 | 超过 1 MiB 的输出必须截断并加 `"truncated":{"stream":"stdout","bytes":N}`（与 RF-15 一致） |
| DR-08 | 顺序必须与录制一致（RF-03）；不得跳过任何 action |

## 3. 执行语义

| 规则 | 内容 |
| --- | --- |
| DR-09 | 每个 action 启动一个独立子进程（不复用状态），`cwd` 取 action.input.cwd（缺省为 `.`）；W68 / CS-73：若 `cwd` 含 `$HOME`/`$ROOT`/`$TMP` 占位符，内建回放在启动前还原为当前环境根；W94 / CS-99：`input.argv` 字符串元素与 `input.env` 值的占位符同样在启动前还原（W176 / CS-181：`input.stdin` 同样在启动前还原占位符） |
| DR-10 | 超时（默认 30s）→ 杀掉进程并写 `{"error":"timeout"}` 到 `expect`，不得静默跳过 |
| DR-11 | 子进程启动失败 → `expect` 写 `{"error":"spawn-failed","detail":"..."}`（同时保留 `stderr` 原文），退出码仍为 0（由 `diff` 判失败） |
| DR-12 | `env` 只传 action.input.env 与最小必要变量（`PATH`），不继承全部环境（RF-22） |
| DR-13 | 驱动自身失败（参数错误/录制不可解析）→ 非 0 退出码，且**不写半成品** `--out` |

## 4. 与 `diff` 的关系

| 规则 | 内容 |
| --- | --- |
| DR-14 | `diff` 只消费 `observed.jsonl` + `recording.jsonl`；两者 target 必须一致（VR-25） |
| DR-15 | driver 不做任何判定，不比较、不归一化（归一化在 `compare`/`normalize`） |

## 4.4 有状态协议（ctor / method）

录制里出现 `ctor`/`method` 时，driver 不再逐条 spawn，而是**启动一次端口**，用 stdin/stdout 的 JSON 行协议交互：

```
-> {"op":"ctor","class":"TextStats","args":["	"]}
<- {"ok":true,"handle":"h1"}
-> {"op":"method","handle":"h1","method":"add","args":["a.b.c"]}
<- {"ok":1}
```

| 规则 | 内容 |
| --- | --- |
| DR-20 | 端口必须逐行读取 stdin、逐行写 stdout；每行一个 JSON 对象，不得输出其它内容 |
| DR-21 | `ctor` 响应必须含 `handle`（字符串）；`method` 响应必须含 `ok` 或 `err` |
| DR-22 | driver 按录制顺序逐条发送并等待响应；超时按 DR-10 处理 |
| DR-23 | 响应 JSON 非法时，driver 记 `error:"bad-response"` 并继续下一条，不中断整体回放 |
| DR-25 | `--entry` 契约：`.js/.mjs/.cjs` 经 `node` 运行，其余按**可直接执行的原生入口**运行（MoonBit 端口先构建出可执行文件，如 `examples/http-crud/port/`、`examples/stateful/port-moonbit/`）；不需要 JS 包装；入口不得依赖工具未提供的额外参数 |
| DR-24 | 端口提前退出时，未完成的请求必须立刻记为 `{"err":"port-exited"}`，**不得**等到超时（否则每条用例白等 30s） |

## 4.5 `--plan` 模式（fuzz）

```bash
moonbit-anything replay <recording.jsonl> --plan <input-set.json> --entry <port> --out <observed.jsonl>
```

| 规则 | 内容 |
| --- | --- |
| DR-16 | `--plan` 模式下逐条执行 `items[]`，用 item 的 `argv`/`stdin`/`env`/`cwd`；输出 id 直接用 item 的 `id`；observed 行 `input` 为 `{argv, stdin}`，若 item 声明了非默认 `cwd`（≠ `.`）或非空 `env` 则同时写入 `cwd`/`env`（W65 / CS-70：保证 `record --inputs` 录制的调用能被内建回放忠实重放）；W68 / CS-73：计划项 `cwd` 含占位符时由内建回放还原为当前环境根；W94 / CS-99：计划项 `argv`/`env`/`stdin` 中的占位符同样还原（W176 / CS-181） |
| DR-17 | 仍以 `--recording` 的 header 作为首行（unit/target 必须一致） |
| DR-18 | 计划里的 `id` 必须满足 RF-10（`c` + ≥4 位数字），由 `fuzz` 生成时保证 |
| DR-19 | 两侧（原程序 / 端口）各跑一次，产出两份 observed，用 `diff` 的 recording/observed 位置比对 |
| DR-19a | `--plan` 模式同样适用 DR-07（>1 MiB 截断并标注 `truncated`）与 DR-10（超时） |
| DR-31 | HTTP 计划（CS-37 / RF-46）：计划含 `kind=http` 项时，`replay --plan` 与 `fuzz --original/--port` 把 `--entry` 按 DR-26 当作 HTTP 端口服务（`PORT` 注入），逐项发送计划请求（`method`/`url`/`headers`/`body`，`$PORT` 改写按 DR-28）并输出 `{"t":"http","id":"<id>","input":{method,url,headers?,body?},"expect":{...}}`（W127 / CS-132：计划驱动 observed 保留请求 `input`，与 DR-05 形状对齐）；错误码同 DR-27/DR-28（`port-exited`/`ready-timeout`/`spawn-failed`/`unreplayable-url`/`unreplayable-body`/`timeout`/`request-failed`）；计划必须全为 `kind=http`（混入 argv 项 → `InvalidFormat` 4） |
| DR-32 | stateful 计划（CS-44 / RF-48…RF-50）：计划含 `kind=stateful` 项时，`replay --plan` 与 `fuzz --original/--port` 启动**单个**端口进程（与 DR-20 同一 JSON 行协议），按项顺序发送 `ctor`/`method` 请求并逐行读响应；observed 每行 `{"t":"ctor"|"method","id":"<item id>","input":{class/args 或 handle/method/args},"expect":<响应或错误>}`；超时/坏响应/早退/协议错位/spawn 失败的错误码与恢复语义同 DR-20…DR-24；计划必须全为 `kind=stateful`（混入其它 kind → `InvalidFormat` 4）；W77 / CS-82：带 `watch_files` 时每条 observed `expect` 追加 `files`（每动作结束后快照，基目录 CLI cwd；空快照不写键） |

## 4.6 HTTP 回放（`t=http`，IP-20 / CS-33）

当录制含 `t=http` 动作时，`replay`（以及 `diff/gate --replay`）把 `--entry` 当作**端口 HTTP 服务**启动并重放请求：

| 规则 | 内容 |
| --- | --- |
| DR-26 | 端口契约：`--entry` 进程以环境变量 `PORT=<端口>` 启动（回放器选取空闲 loopback 端口，绑定 127.0.0.1）；`--entry` 为 `.js/.mjs/.cjs` 时经 `node` 运行，其余直接执行；端口必须监听 `127.0.0.1:PORT`；录制只允许 `t=http` 动作（混合动作 → `InvalidFormat` 4） |
| DR-27 | 启动与就绪：启动后轮询 TCP 连接 `127.0.0.1:PORT`（50ms 间隔，总上限 `--timeout`，默认 30000ms）；端口提前退出 → 所有动作 `{"error":"port-exited"}`；超时未就绪 → 所有动作 `{"error":"ready-timeout"}`；启动失败 → `{"error":"spawn-failed","detail":...}`。**W243**：空闲端口由「绑定 `127.0.0.1:0` 后释放」取得（DR-27 `http_free_port`），释放与端口进程 `listen` 之间有小窗口，并发测试/并发 CI 上会撞 `EADDRINUSE`（表现为端口立即退出）；因此整段回放**若全部动作都失败在 `port-exited` 上，则重试至多 3 次**（重新取端口重启），真实业务分歧（`protocol-desync`、状态码/body 不一致、超时）一律不重试 |
| DR-28 | 逐条重放：按录制顺序对每条动作发送请求；`input.url` 仅接受 `http://127.0.0.1:$PORT...` 或 `http://localhost:$PORT...`，把 `$PORT` 替换为回放端口（RF-31）；其余 URL → `{"error":"unreplayable-url"}`；`input.method` 映射 HTTP 方法（未知方法作为扩展方法原样发送）；`input.headers` 原样上行；`input.body`（字符串或 `{"b64"}`）作为请求体；若 `input.body` 为哈希形态（录制未开 `--save-cases`，RF-18）则无法重放 → `{"error":"unreplayable-body"}`（不猜明文；重放带请求体的 HTTP 录制需 `--save-cases --synthetic`，响应 body 仍可哈希镜像）；单条请求超时（`--timeout`）→ `{"error":"timeout"}`；请求异常 → `{"error":"request-failed","detail":...}` |
| DR-29 | observed 输出：每动作一行 `{"t":"http","id":"<id>","expect":{"status":<int>,"headers":{...},"body":...}}`；响应头按 RF-42 归一（小写、排序、丢 hop-by-hop；易变头保留，比对期按 RF-19 归一）；body 形态**镜像录制该动作的 `expect.body`**：录制为 `{"sha256","bytes"}` → 回放侧同样输出 SHA-256 + 字节数（RF-18）；否则 UTF-8 文本；非 UTF-8 → `{"b64":...}`；W76 / CS-81：带 `watch_files` 时 `expect` 追加 `files`（每动作结束后快照，基目录 CLI cwd；空快照不写键） |
| DR-30 | 端口日志不进入 `--out` 也不污染 CLI stdout（独立排空）；回放结束后端口进程被终止（cancel + wait）；observed 首行仍原样复制录制 header（DR-04） |

样例端口：`examples/http-crud/port/`（MoonBit HTTP 服务，读 `PORT`，行为对齐 `examples/http-crud/server.js`）。

## 4.7 会话级回放（`session@1`，ADR-0020 规格先行，W194）

> 本节为 `app replay` 的实现前规格（ADR-0020 前置清单的 DR 扩展）；当前命令仍为保留（`Usage` 2），实现波次按 CS-186 流程接线。

| 规则 | 内容 |
| --- | --- |
| DR-33 | 会话级回放编排：读取 `session@1`（RF-54）与录制/观测（RF-55 可选 `entry`）。按 `entries` 顺序**逐个**入口启动进程并回放其动作（动作 `entry` 等于该入口 name；缺省 `entry` 等价单入口会话）；不并发执行（确定性顺序）；每个入口的启动/超时/提前退出/结束语义沿用 DR-09/DR-10/DR-24；不支持的 `kind` 或找不到可执行入口 → 明确错误（`InvalidFormat` 4 / `Toolchain` 3），不得静默跳过该入口 |
| DR-34 | 会话观测与比较：observed 每动作行保留录制的 `entry` 字段（若有）并维持 `{t,id,input,expect}` 形状；header 原样复制录制 header（DR-04）；比较沿用 `diff_recordings` / `evaluate`（`entry` 参与配对与差异定位；缺省等价单入口，不改变既有单入口 unit 行为）；回放器不得自造 `pass`，未证明项进入 `not_proven`（VR-26） |
| DR-35 | 会话回放错误与退出：缺 session 文件 / 非法 `session@1` → `InvalidFormat` 4；单条动作的启动失败/提前退出/超时沿用 DR-05/DR-07/DR-10 的 `error` 码（`spawn-failed`/`port-exited`/`timeout`）并继续后续动作，不中断整场回放；入口日志不进入 observed 文件也不污染 CLI stdout（独立排空，同 DR-30）；`app replay` 退出码 0 成功 / 1 存在差异 / 2 Usage / 3 Io·Toolchain / 4 InvalidFormat |

## 5. 实现状态

`replay` 子命令已实现 DR-01…DR-30（取代旧 `driver/driver.mjs`，仓库内已无 Node 脚本，ADR-0010 / IP-06）：
- one-shot `call`：DR-04（header 原样复制）、DR-05/06（observed 行）、DR-07（>1 MiB 截断并用 `truncated{stream,bytes}` 标注，`@model.truncate_capture`）、DR-08（不跳动作）、DR-09（逐条独立子进程 + cwd）、DR-10（超时→`error:timeout`）、DR-11（启动失败→`spawn-failed`）、DR-12（env 仅 action.env + PATH；Windows 额外必要变量 SystemRoot/WINDIR）；
- `--plan`（DR-16…DR-19）：`@model.parse_plan_items`（id 必须 `c`+≥4 位数字，否则 `InvalidFormat` 退出码 4）、`@model.observed_plan_line`（`input = {argv, stdin}` + 非默认 `cwd` / 非空 `env`（W65 / CS-70））、`replay_plan_native` 两侧各跑一次；
- HTTP（DR-26…DR-31）：`@model.parse_http_actions` / `http_replay_url` / `http_replay_body_json` / `observed_http_line_json`（纯函数，`http_replay_test.mbt` 4 则）+ `replay_http_native`（录制驱动）/ `replay_http_plan_native`（计划驱动，`replay_plan_native` 自动分流），共用一个 `replay_http_actions_native` 引擎（启动 `PORT` 端口服务、就绪探测、逐条重放、响应头归一）；`diff http-crud --replay <port>` 实测 pass（cases=2 matched=2）；`fuzz http-crud --original server-port.js --port <port> --per-input 2` 实测 cases=4 mismatches=0（passed）；CI 步骤 `HTTP port replay`；
- stateful（DR-20…DR-24 / DR-32）：`replay_stateful_native`（录制驱动）/ `replay_stateful_plan_native`（`kind=stateful` 计划驱动，`replay_plan_native` 自动分流）共用 `replay_stateful_actions_native`：spawn 单端口 + shared stdin/stdout 管道逐行交互，超时→本动作 `timeout` + 后续 `not-executed`，非法响应→`bad-response` 并继续，早退→`{err:"port-exited"}`；MoonBit native 状态端口样例 `examples/stateful/port-moonbit/`（DR-25 原生入口）：`replay`/`diff --replay`/`fuzz --port` 均直接以构建产物为 `--entry`；
- DR-13：`write_replay_output` 先写 `.tmp` 再 rename，失败不留半成品；`diff/gate --replay <entry>` 复用同一回放器（不写盘，经 `FileSystem::with_override` 注入）；
- 仅 native 后端可用（js 后端报 `Toolchain` 退出码 3）。

CI 覆盖 `replay`（one-shot / `--plan` / 早退 port-exited / stateful / HTTP / HTTP fuzz）六条链路。与旧 driver 对齐：同步逐行读在“端口每请求多写一行”时会用非阻塞探测（`peek`，0ms 超时）发现已缓冲的多余行，标记后续动作为 `{"error":"protocol-desync"}`（当前动作保留已读响应）；若多余行在探测之后才到达，则仍会被下一动作读到并表现为响应不一致（diff 可见，不会静默通过）。

## 6. 对应测试

| 用例 ID | 测试点 |
| --- | --- |
| DR-T01 | 用 `examples/hello` 的录制跑驱动，输出与仓库内 `observed.jsonl` 等价 |
| DR-T02 | 端口退出码非 0 时，`expect.exit` 如实记录 |
| DR-T03 | 超时被记录为 `error=timeout` |
| DR-T04 | 缺参数 → 退出码 2 |
| DR-T05 | HTTP 回放：`PORT` 注入、`$PORT` 重写、`status/headers/body` 写入 observed（DR-26…DR-30） | `src/core/harness/replay_test.mbt` 1 则（native；无 node 跳过）；`http_replay_test.mbt` 4 则；CI `HTTP port replay` 步骤 |
| DR-T06 | HTTP 计划回放：`kind=http` 计划项经 `PORT` 端口服务逐项执行（DR-31） | `harness/replay_test.mbt` 扩展断言；CI `HTTP port replay`（HTTP fuzz passed / 坏端口 mismatches） |
| DR-T07 | stateful 计划回放：`kind=stateful` 计划项经单端口 JSON 行协议逐项执行，observed 行 `{t,id,input,expect}`（DR-32） | `harness/replay_test.mbt` 1 则（native；无 node 跳过）；CI `stateful fuzz` 步骤 |
| DR-T08 | stateful MoonBit native 端口（DR-25 原生入口）：同协议 JSON 行交互，录制回放 `diff` pass（3/3）且与原程序 `fuzz` passed（6 例） | `examples/stateful/port-moonbit/port_wbtest.mbt` 2 则；CI `stateful example` 步骤（replay/diff/fuzz/gate） |
