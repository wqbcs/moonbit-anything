# 可执行规格：录制格式

> 状态：Approved · 用例 ID 前缀 `RF-`（Recording Format）
> 实现必须逐条满足；每条规则对应一个测试用例（追踪矩阵见 `docs/INDEX.md`）

## 1. 文件与编码

| 规则 | 内容 |
| --- | --- |
| RF-01 | 录制文件为 **JSONL**（每行一个 JSON 对象，UTF-8，`\n` 结尾，无 BOM） |
| RF-02 | 首行为 `header` 行，其后每行为一条 `action` |
| RF-03 | 行序即执行序；回放必须保序 |
| RF-04 | 单文件不写注释；额外信息只允许出现在 `header.meta` |
| RF-05 | 空行非法（解析器必须报错，不得静默跳过） |
| RF-33 | 写入一律 UTF-8 无 BOM、LF；读取时容忍 CRLF（不视为差异）与 BOM（自动剥离；W43 / CS-55 已实现于录制 header/动作行、manifest、known-diffs、fuzz 报告解析）；非 UTF-8 字节必须走 base64 表示（RF-14），不得用替换字符 `U+FFFD` 静默丢字节 |

## 2. header 行

```json
{"t":"header","schema":"moonbit-anything/recording@1","unit":"my-cli",
 "target":"js","created_at":"2026-12-22T10:00:00Z",
 "entry":{"kind":"exec","path":"dist/index.js","argv":[]},
 "toolchain":{"moon":"0.x.y","node":"22.0.0"},
 "pins":{"clock":"2026-01-01T00:00:00Z","env":{"TZ":"UTC"}},
 "nondeterministic":["time","pid"]}
```

| 规则 | 内容 |
| --- | --- |
| RF-06 | 必填字段：`t`,`schema`,`unit`,`target`,`entry`。缺失即解析失败。**`schema` 必须是已知主版本全文**（当前仅 `moonbit-anything/recording@1`），`@2` 或 `@1junk` 一律拒绝 |
| RF-07 | `target` ∈ {`js`,`wasm-gc`,`native`}；其他值报错 |
| RF-08 | `pins.clock` 缺失时，必须在 `nondeterministic` 中声明 `time`。`pins` 必须是对象；`clock` 必须是非空字符串（`null`/空串视为缺失） |
| RF-09 | `nondeterministic` 中声明的维度，比对时按 `verdict-rules.md` 的宽松规则处理（已知维度：`time` → VR-01 第 6 步时间戳；`elapsed` → 第 7 步 `ms` 数字；`memory` → 第 7 步 `mb` 数字；`unicode-normalization` 见 VR-24（W227 实现：声明后比较前 NFC 归一）；未知维度忽略） |

## 3. action 行

### 3.1 通用形状

```json
{"t":"call","id":"c0001","input":{...},"expect":{...}}
```

| 规则 | 内容 |
| --- | --- |
| RF-10 | `id` 形如 `c` + 4 位以上十进制，文件内唯一，按序递增。比较按**数值**（忽略前导零：`c0001` 与 `c00001` 数值相等），且不得用定长整数解析（超长 id 必须安全） |
| RF-11 | 未知 `t` 值 → 解析器报错（禁止忽略，避免录制被截断而不自知） |
| RF-12 | `expect` 必须存在**且必须是 JSON 对象**，即使为空对象 `{}`（空即有意义的断言："无输出"）；`null`/数字/字符串一律拒绝 |

### 3.2 `call`（进程 / 函数调用）

```json
{"t":"call","id":"c0001",
 "input":{"kind":"argv","argv":["--version"],"stdin":"","env":{"TZ":"UTC"},"cwd":"."},
 "expect":{"exit":0,"stdout":"1.2.3\n","stderr":"","files":{}}}
```

| 规则 | 内容 |
| --- | --- |
| RF-13 | `expect.exit` 必填（整数）；信号退出记为负数（`-9`）。**W50 实现**：`parse_actions` 对 `call` 动作校验 `expect.exit` 存在且为整数 JSON 数字（负整数允许；非整数/非数字/缺失 → `InvalidFormat` 4，消息含 `expect.exit`），在写盘前拒绝；observed 运行时错误记录同样带 `exit:-1` + `error`；`http`/`ctor`/`method` 不受 RF-13 约束；`action_test` 覆盖 |
| RF-14 | `stdout`/`stderr` 以字符串保存；二进制输出必须以 `{"b64": "..."}` 形式保存 |
| RF-15 | 超过 1 MiB 的 `stdout`/`stderr` 必须截断并在 `expect.truncated` 标注 `{"stream":"stdout","bytes":12345678}` |
| RF-16 | `expect.files` 仅记录 `manifest.watch_files` 声明的路径前缀；未声明则必须为空（W43 / CS-55 已实现：`record_from_observed` 按 `watch_files` 裁剪 `expect.files`——`dir/**` 目录前缀、`*` 后缀或精确路径；未声明或全部未命中时移除 `files` 键；CLI `record --watch-files <csv>` 声明（W55 / CS-64）；未声明时保留既有 manifest 的 watch_files，首次缺省 `[]`，故默认不保留 files）；W61 / CS-66：内建回放（`replay`/`replay --plan` 带 `--watch-files`、`diff`/`gate --replay` 从 manifest `watch_files` 读取、`record --inputs` 透传 `--watch-files`）在每个 one-shot call/计划项结束后按同一 glob 语义快照受监视文件（相对 `call.cwd`）并写入 observed `expect.files`；空快照不写 `files` 键；W76 / CS-81：HTTP 回放也在每个动作结束后按同一 glob 语义快照（基目录为 CLI cwd，写入 observed `expect.files`，空快照不写键）；W77 / CS-82：stateful 回放（录制驱动与 `kind=stateful` 计划）同样在每个动作结束后按同一 glob 语义快照（基目录 CLI cwd，写入 observed `expect.files`，空快照不写键）；W62 / CS-67：`drift`/`fuzz`/`reduce`/`bench` 也从 manifest `watch_files` 读取并透传给内建回放（one-shot），文件副作用参与漂移/fuzz/归约/耗时一致性判定，快照 key 按字典序输出；W64 / CS-69：`replay`/`replay --plan` 未提供 `--watch-files` 时自动读取录制同目录 manifest 的 `watch_files`（显式参数覆盖；manifest 损坏 → 4） |
| RF-34 | 错误分支的编码：`expect` 中出现 **`error` 键**（字符串，取值按 VR-07 的错误类别，如 `TypeError`）表示"该用例应当抛出"；不出现即表示应当正常返回。`error` 与 `exit` 可共存（先抛错后进程退出）。`not_proven` 的错误分支统计以本键为唯一依据 |

### 3.3 `http`（代理捕获）

```json
{"t":"http","id":"c0002",
 "input":{"method":"POST","url":"http://127.0.0.1:$PORT/posts","headers":{"content-type":"application/json"},"body":"{\"title\":\"a\"}"},
 "expect":{"status":200,"headers":{"content-type":"application/json"},"body":"{\"id\":1,\"title\":\"a\"}"}}
```

| 规则 | 内容 |
| --- | --- |
| RF-17 | `input.body` / `expect.body` 明文保存时，录制必须由 `--save-cases --synthetic` 生成；两选项必须成对出现（任一单独使用 → `Usage` 2），且 `--save-cases` 无 `--synthetic` 一律拒绝（RF-20） |
| RF-18 | 未开 `--save-cases` 时，body 只允许保存 `{"sha256":"<hex>","bytes":<n>}`（对原始字节求 SHA-256 与字节数）；`--save-cases --synthetic` 下非 UTF-8 的 body 存 `{"b64":"<base64>"}`（与 RF-14 同构） |
| RF-19 | 头部归一化：丢弃 `date`、`etag`、`set-cookie`、`server`、`content-length`；**`--strict` 下不丢弃**（实现与规格一致） |
| RF-39 | `record --http-proxy` 采集流程：在 `127.0.0.1` 临时端口启动显式 HTTP 代理，以 `HTTP_PROXY`/`http_proxy`（并清空 `NO_PROXY`/`no_proxy`）指向该代理运行 `--entry` 程序（`.js/.mjs/.cjs` 经 `node`），子进程退出后停止监听。子进程非 0 退出或超时（30s）→ `Toolchain`（3）；未捕获到任何往返 → 失败且不写产物 |
| RF-40 | 代理只接 HTTP：请求目标为 absolute-form `http://host[:port]/path`，或 origin-form `/path` 由 `Host` 头补全为 `http://<host>/path`；`CONNECT`/`https://` 不做 MITM（R-05）→ 回 `501` 并令本次采集失败（`Toolchain` 3） |
| RF-41 | 录制/观测里的 URL：loopback 主机（`127.0.0.1`、`localhost`、`[::1]`）上的显式端口替换为 `$PORT`；其余部分（host、path、query）原样保留（RF-31） |
| RF-42 | 捕获头部归一：键小写、按字典序输出；请求头丢弃 hop-by-hop（`connection`/`keep-alive`/`proxy-connection`/`transfer-encoding`/`te`/`trailer`/`upgrade`/`proxy-authorization`/`proxy-authenticate`）与 `host`/`content-length`；响应头只丢弃 hop-by-hop——`date`/`etag` 等易变头**保留在录制中**，留给比对期 RF-19 归一（使 `loosened` 能报告 `http-headers`）；`input.headers` 为空时省略该键 |
| RF-43 | 代理转发（缓冲式，不流式，每连接一条往返）：向上游重发方法、URL、端到端请求头与 body；客户端未带 `Accept-Encoding` 时以 `identity` 上行（避免自动解压与响应头不一致）。回传上游状态码/原因/头/body：按实际 body 长度设置 `content-length`、带 `connection: close`，`set-cookie` 原样回传，丢弃 hop-by-hop |
| RF-44 | `record --http-proxy` 仅 native 后端可用（js → `Toolchain` 3）；`--observed <file>` 在代理模式下是捕获输出路径（写入后再走 RF-35…RF-38 生成录制）；`--target <js\|native>` 决定观测头与录制的 `target`（缺省 `js`；`wasm-gc`/其它 → `Usage` 2；无 `--http-proxy` 时使用 → `Usage` 2） |

### 3.4 `ctor` / `method`（有状态对象，源自对标格式 [S-20]）

```json
{"t":"ctor","id":"c0003","input":{"class":"TextStats","args":["\\t"]},"expect":{"ok":true}}
{"t":"method","id":"c0004","input":{"handle":"h1","method":"add","args":["a.b.c"]},"expect":{"ok":3}}
{"t":"method","id":"c0005","input":{"handle":"h1","method":"stats","args":[]},"expect":{"ok":{"$undefined":true}}}
```

对标项目的 `cases.jsonl` 用一条记录承载"构造器 + 调用序列 + 结果序列"（600 行样例）[S-20]；
本项目保留其信息量，但**拆成独立 action 行**，原因是：
- 每行可单独定位差异与 `id`，便于 `--max-report` 与增量回放；
- 与 `call`/`http` 共用同一套 `id` 序列与保序语义。

| 规则 | 内容 |
| --- | --- |
| RF-27 | `ctor` 必须有非空 `input.class`；`method` 必须有 `input.handle` 与非空 `input.method`；缺失即 `InvalidFormat` |
| RF-28 | `ctor` 必须在 `expect.handle` 中建立唯一 handle；`method` 的 `input.handle` 必须引用**先前** `ctor` 建立过的 handle，否则解析失败（`InvalidFormat`） |
| RF-29 | `expect.ok` 为 `true` 表示无异常返回；为对象/字符串/数字时表示返回值；为 `{"err":{...}}` 表示抛出 |
| RF-30 | 跨语言哨兵：`{"$undefined":true}`（JS `undefined`）、`{"$null":true}`（显式 null）、`{"$nan":true}`、`{"$inf":1}` / `{"$inf":-1}`（**`$inf` 只接受 ±1**，其余值视为普通对象而非哨兵）。除 `$undefined` 外，其余哨兵在 `native` target 下不得作为 `expect` 出现 |

### 3.5 输入集（`input-set@1`：`record --inputs` / `replay --plan` 使用；`fuzz --plan` 产出的计划同形）

```json
{"schema":"moonbit-anything/input-set@1","unit":"my-cli",
 "items":[{"id":"i0001","kind":"argv","argv":["--help"],"stdin":""},
          {"id":"i0002","kind":"http","method":"POST","url":"http://127.0.0.1:$PORT/posts","body":"{\"title\":\"a\"}"}]}
```

- `kind=argv` 项：`id`（RF-10）、`argv`、`stdin`（可选 `cwd`/`env`/`from`/`variant`）；
- `kind=http` 项（RF-46；fuzz 计划可带 `from`/`variant`）：`id`、`method`、`url`（含 `$PORT`）、可选 `headers`（对象）、`body`（字符串或 `{"b64"}`）；`kind=http` 输入集项（`record --inputs` / `replay --plan`，W117 / W119）使用同一组字段中的 `id`/`method`/`url` 与可选 `headers`/`body`；
- `kind=stateful` 项（RF-48）：`id`、`op`（`ctor`/`method`）、`ctor` 的 `class`，`method` 的 `handle`/`method`，`args`（JSON 数组，缺省 `[]`）、`from`、`variant`。
- `kind=stateful` 输入集项（RF-51 / W37，`record --inputs` 用）：`id`、`op`（`ctor`/`method`）、`ctor` 的 `class`、`method` 的 `handle`/`method`、可选 `args`（数组）。

| 规则 | 内容 |
| --- | --- |
| RF-31 | 代理采集：loopback 监听端口写入录制/观测时必须替换为 `$PORT` 占位符（RF-41）；**HTTP 回放侧**（`replay` / `diff --replay` / `gate --replay`，IP-20 / DR-26…DR-30）以 `PORT` 启动端口服务并把 `$PORT` 改写为新端口，逐条重放录制的 `t=http` 请求 |
| RF-32 | 输入集格式独立且**只含输入不含观测**；`items[].id` 与录制中的 `id` 一一对应（`iNNNN`/`cNNNN` 按 items 顺序重编号为录制的 `c0001…`）；`record --inputs` 已接线（CS-32：`kind=argv`、`kind=stateful`（W37）与 `kind=http`（W117 / CS-122，按 RF-46 字段校验并经 HTTP 计划回放，observed 行补齐 input 后生成 `t=http` 录制）；混用或未知 kind → `InvalidFormat` 4）；`--from-tests` 已按 ADR-0014 撤回（CS-34，工具不解析测试源码；输入集由外部导出/手写后用 `--inputs` 提供）；W66 / CS-71：`fuzz` 生成的 `kind=argv` 计划项继承源动作的 `cwd`（非空时）与 `env`（仅字符串值、按 key 字典序；空则不写）；W119 / CS-124：`replay --plan` 接受 `input-set@1`（按本规则重编号后走计划回放） |
| RF-45 | `fuzz` 的输入变异支持 `call`（argv/stdin）、`http`（RF-47 配方）与 `stateful`（`ctor`/`method`，RF-48/RF-49）录制；同一录制混用类别（call/http/stateful）或未知 `t` → `InvalidFormat`（退出码 4），不得静默生成无意义变体；`reduce` 支持 `call`、`http` 与 `stateful` 计划（RD-08…RD-15）（CS-35 / CS-44 / CS-45） |
| RF-46 | `kind=http` 计划项：`id` 满足 RF-10；必须有非空 `method`/`url`；`headers` 为对象；`body` 为字符串或 `{"b64"}`；HTTP 计划回放只接受全部 `kind=http` 的计划（混入其它 kind → `InvalidFormat` 4）（DR-31 / CS-37） |
| RF-47 | HTTP 变异配方确定性（`variant % 6`，W100 / CS-105）：0 请求体加 `x`、1 删请求体末字符、2 URL 路径追加 `/__fuzz__`（保留查询串、请求体不变）、3 方法改 `OPTIONS` 且请求体置空、4 URL 追加查询参数 `__fuzz__=1`（已有 `?` 用 `&`，方法/请求体不变）、5 请求体替换为 `__fuzz__`（方法/URL 不变）；`headers` 原样透传；计划项 id 用 `c9xxx` 独立号段；`per_input > 6` 时按 `variant % 6` 循环 |
| RF-48 | `kind=stateful` 计划项：`id` 满足 RF-10；`op` ∈ {`ctor`,`method`}；`ctor` 必须有非空 `class`，`method` 必须有非空 `handle` 与 `method`；`args` 必须是 JSON 数组（缺省 `[]`，元素可为任意 JSON 值）；stateful 计划必须全为 `kind=stateful`（混入其它 kind → `InvalidFormat` 4）；拒绝空 items（CS-44 / DR-32） |
| RF-49 | stateful 变异配方确定性（`variant % 6`，W99 / CS-104）：0 identity 加 `__fuzz__`（`ctor` 的 `class` / `method` 的 `method`，探测未知类/方法）；1 最后参数加 `x`（末项为字符串则末尾加 `x`，否则替换为 `"x"`；空 `args` → `["x"]`）；2 删最后参数（空 `args` → `[""]`）；3 `method` → `handle + "__fuzz__"`（未知 handle）、`ctor` → `args` 追加 `""`；4 `args` 置空 `[]`；5 `args` 末尾追加空对象 `{}`；`from`/`variant` 透传；计划项 id 用 `c9xxx` 独立号段；`per_input > 6` 时按 `variant % 6` 循环 |
| RF-50 | stateful 计划回放（DR-32）：全为 `kind=stateful` 的计划由单个端口进程按项顺序执行（JSON 行协议 DR-20…DR-24）；observed 每行 `{"t":"ctor"|"method","id":"<item id>","input":{class/args 或 handle/method/args},"expect":<端口响应或错误码>}`（`observed_stateful_line`）；`ctor` 失败（如 `{"err":"unknown-class"}`）合法；两侧比对用 `diff_recordings(validate_handles=false)`（不要求录制侧 `ctor` 必建 handle） |
| RF-51 | stateful 输入集（`kind=stateful` 项）校验与录制捕获（W37 / CS-32）：`op` ∈ {`ctor`,`method`}；`ctor` 需非空 `class`，`method` 需非空 `handle` 与 `method`；`args` 若存在必须是数组（缺省 `[]`，元素为任意 JSON）；`id` 满足 RF-10（`i`/`c` + ≥4 位数字）；按 items 顺序重编号 `c0001…` 生成 `kind=stateful` 计划（全部项必须同 kind，与 argv/http 混用 → `InvalidFormat` 4）；`record --inputs` 经 DR-32 单端口回放原程序产出 observed（`{t:"ctor"|"method",id,input,expect}`），再走 `record_from_observed` 生成录制/manifest/contract（RF-28 handle 校验复用） |
| RF-54 | 整应用会话清单 `moonbit-anything/session@1`（ADR-0020 / W193）：JSON 对象必填 `schema`（固定 `moonbit-anything/session@1`）、`unit`（与期望 unit 一致）、`target`（仅 `js`/`native`）、`entries`（非空数组；每项 `name` 非空唯一、`kind` ∈ {`exec`,`node`,`moonbit`}、`path` 非空）、`clock`（非空字符串）；`watch_files` 可选字符串数组；未知字段忽略（RF-25）；非法 → `InvalidFormat` 4；固定文件名 `session.json`（unit 目录内，`session_file()`，W201；W202 `load_session_manifest` 读取并校验，格式/unit 不一致 → 4 并带文件上下文）；解析实现 `model/session.mbt` `parse_session_manifest`（W193；`app *` 命令仍保留）；W196 `session_validate_recording` 校验录制 header 的 `unit`/`target` 与 session 一致并返回各入口动作数（空录制/不一致/路由失败 → 4）；W208 `session_entry` 按入口名查找会话入口（不存在 → `None`） |
| RF-55 | 会话动作行可选字段 `entry`（ADR-0020 / W193）：字符串，对应 `session@1` 的 `entries[].name`；缺省等价单入口会话（与既有 unit 录制兼容）；给出时若不在 `entries[].name` 中 → `InvalidFormat` 4（`validate_session_action_entry`）；路径/环境/stdin 仍用 RF-21 占位符体系；W195 / DR-33：`session_route_actions` 按 `entry` 分桶并保持 `entries` 顺序，缺省 `entry` 仅允许单入口会话（多入口缺省 → 4），未知 `entry`/非对象/非 JSON → 4；W197 `session_action_entry` 提供单行动作入口解析/校验；W198 `session_tag_observed_line` 为 observed 动作行写入/覆盖 `entry` 字段（保留其余字段，紧凑单行；非对象/非 JSON → 4）；W199 `session_merge_observed` 按 `entries` 顺序合并各入口动作行并写入 `entry`（header unit/target 不一致、未知/重复入口 → 4）；W200 `session_replay_inputs` 把会话录制拆成按 `entries` 顺序的 `(入口名, 入口路径, 单入口录制文本)`（无动作入口仅 header）；W203 `session_entry_names` 按 `entries` 顺序返回入口名（`session_route_actions` 复用）；W213 `validate_session_if_present` 在 `run_unit`（diff/gate/confidence/next）对存在 `session.json` 的 unit 校验录制与 observed 的 header/entry（多入口缺省/未知 entry → 4）；W219 `record --observed` 同样在生成录制前校验会话观测；W223 / CS-212 会话 unit 在 `obligations`/`prove` 中附加 `session:entries` 义务（全部入口有动作才 proven） |
| RF-52 | `record --nondeterministic <csv>`（CS-52 / W41）：逗号分隔声明非确定维度，允许值 ∈ {`time`,`elapsed`,`memory`,`unicode-normalization`}（W227 / CS-214：`unicode-normalization` 已实现；W42 / CS-52 曾因未实现而拒绝声明）；去空白/去重/规范顺序输出；空条目或未知值 → `Usage` 2；写入录制 header 的 `nondeterministic` 与 manifest 的同名字段（两者一致）；缺省空数组；仅 `record` 接受（其他子命令 → `Usage` 2）；W69 / CS-74：重录时未提供 `--nondeterministic` 保留既有 manifest 的 `nondeterministic` 并写入新 header/manifest（显式参数覆盖） |

### 3.6 由 `record` 生成（observed → recording）

| 规则 | 内容 |
| --- | --- |
| RF-35 | `record` 以 driver 产出的 `observed.jsonl` 为输入，**不重新执行程序**；header 的 `unit` 必须与目标 unit 一致，否则 `InvalidFormat` |
| RF-36 | 生成的 header 必须含 `entry`（`kind=exec` + 路径）与 `pins.clock`；`nondeterministic` 缺省为空数组；`--http-proxy`/`--inputs` 模式的 observed header 写入同一 `pins.clock`（`record --pin-clock` 透传） |
| RF-37 | 生成的 `manifest.json` 的 `targets`/`recordings` 必须自洽（MF-07），且能通过 `parse_manifest` 校验 |
| RF-38 | 生成过程必须复用 `parse_actions` 的校验（RF-03/10/11/12）；校验失败不得写出半成品 |

| RF-53 | call 变异配方确定性（`variant % 6`，W98 / CS-103）：0 末尾加 `x`、1 删末字符（空 → `x`）、2 复制末字符（空 → `xx`）、3 复制首字符前置（空 → `X`）、4 整串替换为 `__fuzz__`、5 首字符替换为 `x`（空 → `x`）；`fuzz` 对每条 `call` 动作的 argv 元素与 stdin 各生成 `variant=0…per_input-1` 个变体（`per_input > 6` 时按 `variant % 6` 循环）；（W109 / CS-114 校正）HTTP 变异自 W100 / CS-105 起同样按 RF-47 的 `variant % 6`（variant 6 回绕 mode 0），与 call 配方一致 |

## 4. 安全与合规

| 规则 | 内容 |
| --- | --- |
| RF-20 | 录制文件不得包含真实用户数据；`--save-cases` 未与 `--synthetic` 同用时必须拒绝执行（退出码 2） |
| RF-21 | 录制中出现的绝对路径必须替换为占位符（`$HOME`/`$ROOT`/`$TMP`；W39 / CS-50：`record` 把 `expect` 字符串与 `entry.path` 中命中环境根（home/root/tmp）的子串替换为占位符；W68 / CS-73：`input.cwd` 同样替换（Windows 根支持 `\`/`/` 与 ASCII 大小写变体），内建回放时把占位符还原为当前环境根（`restore_path_placeholders`；空根不还原）；W94 / CS-99：`input.argv` 字符串元素与 `input.env` 值同样替换（同 Windows 变体规则），内建回放（one-shot 与计划）把 argv/env 中占位符还原为当前环境根；W176 / CS-181：`input.stdin` 字符串同样替换为占位符（record）并在内建回放（one-shot 与计划项）还原（同 Windows 变体规则）；W96 / CS-101：`expect` 字符串与 `entry.path` 的占位符替换同用 `placeholder_path_with`（Windows 根分隔符/大小写变体）；根外绝对路径不替换） |
| RF-22 | 环境变量白名单：仅保存 `TZ`、`LANG`、`NODE_ENV` 等显式声明项，禁止全量 `env` 快照。**W49 实现口径**：子进程捕获/回放只传 DR-12 最小必要变量（PATH + Windows `SystemRoot`/`WINDIR`）与显式 `extra_env`（`proc_capture.minimal_env`），不继承全量进程环境；录制 `input.env` 只来自显式输入集/代理输入，不自动快照；`proc_capture_test` 校验仅白名单键与显式项 |
| RF-23 | 录制文件入库前必须过 `moonbit-anything scan <unit>`：高精度匹配 PEM 私钥头（`-----BEGIN … PRIVATE KEY-----`，含 RSA/EC/DSA/OPENSSH/ENCRYPTED/PKCS#8，`-----BEGIN CERTIFICATE-----` 不算）、`sk-`、`AKIA…`、GitHub token 前缀（`ghp_`/`gho_`/`ghu_`/`ghs_`/`ghr_`/`github_pat_`，后缀允许字母/数字/下划线，总长 ≥40，rule 统一 `github-token`；CORE-014）、**≥40 位**十六进制（sample 截断前 40 位）；**前缀必须位于词边界**（`task-…` 中的 `sk-` 不算）；命中即退出码 1；**W75 / CS-80**：`scan` 除录制/观测/已知差异外还覆盖 unit 证据文件（`manifest.json`、`fuzz.json`/`fuzz.<T>.json`、`bridge-ir.json`、`input-set.json`）与 `manifest.port` 端口源目录（native；非测试 `.mbt`/`.js`/`.mjs`/`.cjs`）；`contract.json` 除外（只有 sha256 指纹，纳入会触发 hex-40 误报） |

## 5. 版本与兼容

| 规则 | 内容 |
| --- | --- |
| RF-24 | `schema` 主版本不兼容变更时递增（`@1` → `@2`），旧解析器遇未知主版本必须拒绝并提示升级 |
| RF-25 | 新增可选字段不递增主版本；解析器必须忽略未知字段 |
| RF-26 | 录制与端口产物之间只通过本文件耦合，禁止隐式依赖目录结构 |

## 6. 示例（最小可回放）

```
{"t":"header","schema":"moonbit-anything/recording@1","unit":"hello","target":"js","created_at":"2026-12-22T00:00:00Z","entry":{"kind":"exec","path":"dist/hello.js","argv":[]},"toolchain":{"moon":"0.x.y","node":"22.0.0"},"pins":{"clock":"2026-01-01T00:00:00Z","env":{"TZ":"UTC"}},"nondeterministic":[]}
{"t":"call","id":"c0001","input":{"kind":"argv","argv":[],"stdin":"","env":{},"cwd":"."},"expect":{"exit":0,"stdout":"hello\n","stderr":"","files":{}}}
{"t":"call","id":"c0002","input":{"kind":"argv","argv":["--help"],"stdin":"","env":{},"cwd":"."},"expect":{"exit":0,"stdout":"usage: hello\n","stderr":"","files":{}}}
```

## 7. 对应测试（M1 交付）

| 用例 ID | 测试点 |
| --- | --- |
| RF-T01 | 空行 / 未知 `t` 必须报错 |
| RF-T02 | 缺 `expect` 必须报错 |
| RF-T03 | 二进制输出走 `b64`（C4 `proc_capture_test.mbt` 纯函数 + `replay_test.mbt` observed 行） | `proc_capture_test.mbt`、`replay_test.mbt` |
| RF-T04 | >1MiB 截断 + `truncated` 标注（`proc_capture_test.mbt` + `replay_test.mbt` DR-07） | `proc_capture_test.mbt`、`replay_test.mbt` |
| RF-T05 | `--save-cases` 无 `--synthetic` 被拒 |
| RF-T06 | 绝对路径占位符替换（`record_test` / `normalize_test`；CI `path placeholders` 步骤） |
| RF-T07 | 未知字段被忽略、主版本不符被拒 |
| RF-T08 | `id` 唯一且递增；回放遇不连续即报错（RF-10/RF-03） |
| RF-T09 | `expect.exit` 必填且为整数（负整数允许；缺失/非整数/非数字 → 4；RF-13 / W50）；信号退出记为负数 | `action_test.mbt`（W50 / RF-13） |
| RF-T10 | 未开 `--save-cases` 时 body 落 `sha256` + 长度（RF-18） |
| RF-T11 | `method` 的 `handle` 未由 `ctor` 建立时被拒（RF-28） |
| RF-T12 | 跨语言哨兵在 `native` target 下的禁用规则（RF-30） |
| RF-T13 | `--http-proxy` 采集：端口替换为 `$PORT` 占位符、头部归一化（RF-19/RF-31/RF-41/RF-42） | `http_proxy_test.mbt`；CI `http-crud` 步骤 |
| RF-T14 | body 表示与安全闸门：无 `--save-cases` → `sha256`+`bytes`；`--save-cases --synthetic` 明文 / 非 UTF-8 → `b64`；单独 `--save-cases`/`--synthetic` → `Usage` 2（RF-17/RF-18/RF-20） | `http_proxy_test.mbt` + `cli_args_test.mbt` |
| RF-T15 | 代理目标解析与 HTTP 方法映射（absolute-form / origin-form+Host / CONNECT 拒绝）（RF-40） | `http_proxy_test.mbt` |
| RF-T16 | `record --http-proxy` 端到端：两次捕获 → `diff` 通过（易变头不导致失败）（RF-43） | CI `http-crud` 步骤；`examples/http-crud/client.mjs` |
| RF-T17 | 输入集 → 回放 plan：`iNNNN`/`cNNNN` 按 items 顺序重编号为 `c0001…`、字段透传（argv/stdin/cwd/env；stateful op/class/handle/method/args；http method/url/headers/body）；schema/unit 不一致/空 items/混用 kind/未知 kind/坏 id/字段类型错 → `InvalidFormat` 4；`replay --plan` 直收 `input-set@1` 自动转计划（W119 / CS-124） | `input_set_test.mbt` 6 则；CI `record --inputs drives entry from an input-set`（含 HTTP 与 `replay --plan`）与 `stateful example`（stateful 输入集） |
| RF-T18 | HTTP 录制回放：`$PORT` 重写仅 loopback、body 形态镜像（sha256/明文/b64）、响应头归一；非 loopback URL → `unreplayable-url`；请求体哈希形态 → `unreplayable-body`（RF-31 / DR-28/DR-29） | `http_replay_test.mbt` 3 则 + `harness/replay_test.mbt` 1 则（native；含 unreplayable-body；无 node 跳过）；CI `HTTP port replay` 步骤 |
| RF-T19 | fuzz 录制类型校验：call/http/stateful 混用或未知 `t` → `InvalidFormat` 4；stateful 录制生成 `kind=stateful` 计划项（RF-45 / CS-35 / CS-44） | `fuzz_test.mbt` 1 则（配方 + 混合仍 4）；CI `CLI failure paths`（reduce stateful → 4，不写 reduction） |
| RF-T20 | HTTP 变异计划与回放：配方确定性（含 W100 / CS-105 的查询参数与 body `__fuzz__` 两个新变体）/ headers 透传 / URL 后缀 / `OPTIONS`；`kind=http` 计划解析与混合拒绝；fuzz 原服务 vs 端口 `cases=4 mismatches=0`（RF-46 / RF-47） | `fuzz_test.mbt` 2 则 + `http_replay_test.mbt` 1 则 + `harness/replay_test.mbt` 扩展；CI `HTTP port replay`（HTTP fuzz passed + 坏端口 mismatches） |
| RF-T21 | stateful 变异计划：每 action 每 variant 一项，配方（identity/last-arg-x/drop-last-arg/handle 或 append-empty，以及 W99 / CS-104 的 clear-args / append-object）符合 RF-49；`kind=stateful` 计划项解析与 `stateful_request_line` 请求行（RF-48 / RF-49） | `fuzz_test.mbt`（stateful 用例 + W99 6 变体用例）+ `stateful_plan_test.mbt` 2 则；CI `stateful fuzz`（plan 含 kind=stateful、passed/mismatches） |
| RF-T22 | stateful 计划回放：单端口逐项执行、observed 行 `{t,id,input,expect}`、两侧比对 `validate_handles=false`（RF-50 / DR-32） | `harness/replay_test.mbt` 1 则（native；无 node 跳过）+ `stateful_plan_test.mbt` 1 则；CI `stateful fuzz`（`fuzz --original/--port` passed/mismatches） |
| RF-T23 | stateful 输入集：`kind=stateful` 项重编号/字段透传、混用/非法项 → 4（RF-51）；`record --inputs` 驱动原程序捕获状态录制并回放 `diff` pass（CI `stateful example`）；`replay --plan` 可直收 stateful `input-set@1` | `input_set_test.mbt`（W37 用例）；CI `stateful example`（record --inputs 状态录制 + replay/diff + `replay --plan`）与 `CLI failure paths`（混用 kind → 4） |
| RF-T24 | `record --nondeterministic` 解析与写入 header/manifest（RF-52 / CS-52） | `recording_header_test.mbt` +1 则、`record_test.mbt` +1 则；CI `metrics normalization`（record `--nondeterministic` + MF-13 警告）与 `CLI failure paths`（非法维度 → 2） |
| RF-T25 | BOM 容忍读取（RF-33）与 watch_files 裁剪 expect.files（RF-16） | `manifest_test.mbt` +1 则、`recording_header_test.mbt` +1 则、`record_test.mbt` +1 则 |
| RF-T27 | 会话清单 `session@1` 解析/校验与动作 `entry` 归属（RF-54 / RF-55；W193 / ADR-0020） | `session_test.mbt` 2 则 |
| RF-T26 | call 变异配方 6 变体（`__fuzz__` / 首字符替换）与 HTTP 配方 6 变体（W100 / CS-105 起；W109 / CS-114 校正原「`variant % 4` 不变」表述）（RF-53 / RF-47 / CS-103 / CS-105） | `mutation_test.mbt` 扩展断言 + `fuzz_test.mbt` +1 则（含 HTTP 变体与回绕断言） |
