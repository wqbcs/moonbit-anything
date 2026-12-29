# CLI 对外契约

> 状态：Approved · 从 v0.1 起生效。**这是对外承诺，实现必须逐条满足。**
> 二进制名：`moonbit-anything`（简写 `mbt-any` 仅作文档用，不作为二进制名）

## 1. 通用约定

| 事项 | 约定 |
| --- | --- |
| 退出码 | `0` 通过；`1` 存在差异/裁决失败；`2` 用法错误；`3` 环境/工具链错误；`4` 内部错误 |
| 输出 | 默认人读；`--json` 输出机器可读（schema 见 §5） |
| 日志 | 一律 stderr；stdout 只放结果（便于管道）；W154 / CS-159：`-v`/`--verbose` 进度行也只写 stderr（`--json` 时静默）；W156 / CS-161：`--trace` 每个 action 一行写 stderr（不打印正文，只长度与 sha256 前缀；`--json` 时仍写 stderr，不污染 stdout）；W157 / CS-162：`replay` 也支持 `--trace`（录制驱动） |
| 工作目录 | `.mbt-anything/`，可用 `--root <dir>` 覆盖 |
| 网络 | 工具本体不发起网络请求（离线）；`MBT_ANY_OFFLINE=0` 仅把 `info --json` 的 `offline` 置 `false`（预留）；`--allow-network` 尚未实现（保留） |
| 遥测 | 无（ADR-0005） |
| 彩色 | 自动检测 TTY；`--no-color` 关闭；遵守 `NO_COLOR`。**实现现状**：工具当前不输出 ANSI 彩色；`--no-color`（全局选项）/`NO_COLOR`/`MBT_ANY_NO_COLOR` 被接受但无效果（保留开关） |
| 帮助 | `--help` / `-h`（及 `help` 子命令）打印用法到 stdout，退出码 0；不受 CS-17 限制 |

## 2. 子命令（v0.1 冻结集）

> 另有 `scan`（RF-23 的落地命令）：扫描 unit 目录里的录制/观测/已知差异（W74 / CS-79：manifest 存在时包括全部 target 的 `recordings[T]` 与 `observed.<T>.jsonl`；W75 / CS-80：还包括证据文件 `manifest.json`/`fuzz.json`/`fuzz.<T>.json`/`bridge-ir.json`/`input-set.json` 与 `manifest.port` 端口源目录（W79 / CS-84：native 与 js 均支持）），发现疑似密钥即退出码 1；`--json` 输出 `scan@1`（`{schema, unit, total, ok, findings:[{path, rule, sample}]}`，`ok = total == 0`；W86 / CS-91），退出码规则不变。
>
> **实现状态（2026-12-22）**：`record` / `diff` / `gate` / `selftest` / `info` / `coverage` / `confidence` 已在 **native 与 js 两个后端**可用，支持 `--report-junit`/`--report-tap`/`--report-sarif`/`--report-ctrf`。`bridge` 已提供**最小可用版**：由录制生成可编译的端口骨架（不含 TS 语义分析，见 `03-spec/bridge-output.md`）。`fuzz` 已可**端到端执行**：`fuzz` 生成计划 → `fuzz --original/--port` 两侧各跑一次并写 `fuzz.json` 与目标级 `fuzz.<target>.json`（或手工 `replay --plan` + `diff`，见 `examples/fuzz/`）。`replay` 子命令（CS-21）已取代旧 `driver/driver.mjs`（2026-12-25，ADR-0010；仓库内已无 Node 脚本）。CLI 支持 `--dir` 覆盖 unit 目录、`--json` 输出 `report@1`。
>
> **已知实现偏差（2026-12-25 复核）**：① 版本探测已实现（ADR-0012）：`info`/`record`/`diff`/`confidence` 运行时读 `moon version`，`MBT_ANY_MOON_VERSION` 可覆盖；`info --json` 输出 CS-10 字段（`targets_supported` 按 PM-02 为 `["js","native"]`，wasm-gc 为 N）；② 未接线选项：无（`record --from-tests` 已按 ADR-0014 撤回，传入按 CS-17 报 `Usage` 2 并给出选项名；`diff --strict`、`info --json`、`--root`/`MBT_ANY_ROOT`、`gate --report`、`diff --max-report`、`gate --target <js|native|all>`、`gate --port`、`replay` 子命令（CS-21）、`reduce` 子命令（CS-26）、`contract` 子命令（CS-24）、`trace` 子命令（CS-27）、`record --http-proxy/--save-cases/--synthetic/--target`（CS-28，IP-13，仅 native）、`record --inputs`（CS-32，输入集驱动，仅 native）、`record --pin-clock`、`selftest --only`、`bridge --lang/--target`（CS-30）、`info <unit>` 的 manifest 摘要与 `offline` 字段（CS-31）、`--json` 错误形态（ER-15）已接线，旧 `driver.mjs` 已删）；③ `MBT_ANY_OFFLINE` 已读取（`info --json` 的 `offline` 字段，CS-31）；`MBT_ANY_NO_COLOR`/`NO_COLOR`/`--no-color` 为保留开关（工具不输出彩色）；④ **`gate` 构建/测试（IP-19，2026-12-25 已接线）**：声明端口包（`--port <dir>` 或 manifest `port`）后，在端口包目录实际执行 `moon build --target T --release` 与 `moon test --target T`（native 后端用 `core/async/process`，js 后端经 Node `spawnSync`）；失败 → `verdict=fail`（退出码 1，`kind=build` + `$.build` 首条错误/摘要）；`moon` 不可启动/超时（300s）→ `Toolchain`（3）；未声明端口包时不执行构建/测试，`not_proven` 追加「端口构建/测试：未执行（未声明端口包；--port <dir> 或 manifest.port 可声明）」（此时 `pass` 不含构建/测试证据）。⑤ **端口构建 target（W38 / CS-49）**：`manifest.port_target`（`js`/`native`，可选）声明端口包构建/测试所用 target；缺省仍沿用评估 target（本段 ④ 的行为）；与评估 target 不同时 `gate` 在 `not_proven` 写明「端口构建/测试：在 target=<port_target> 上执行（manifest.port_target）；未在裁决 target=<T> 上构建/测试端口包」。

### `record`
```
moonbit-anything record <unit> --observed <observed.jsonl> --entry <path> [--nondeterministic <csv>] [--dir <dir>] [--root <dir>] [--json]
moonbit-anything record <unit> --http-proxy --entry <program> --observed <observed.jsonl> [--target <js|native>] [--save-cases --synthetic] [--nondeterministic <csv>] [--dir <dir>] [--root <dir>] [--json]
moonbit-anything record <unit> --inputs <input-set.json> --entry <path> --observed <observed.jsonl> [--target <js|native>] [--pin-clock <iso8601>] [--nondeterministic <csv>] [--dir <dir>] [--root <dir>] [--json]
```
| 选项 | 语义 |
| --- | --- |
| `--observed <file>` | 普通模式：输入 `observed.jsonl`；`--http-proxy` 模式：**捕获输出路径**（写入后再按 RF-35…RF-38 生成录制）；`--inputs` 模式：**观测输出路径**（先由内建回放器按输入集驱动 `--entry` 写入，再生成录制）（CS-32） |
| `--entry <path>` | 普通模式：被测入口（写入 `manifest.entry.path`）；`--http-proxy` 模式：产生流量而被运行的捕获程序（`.js/.mjs/.cjs` 经 `node` 运行，其余直接执行） |
| `--inputs <file>` | 输入集驱动录制（`input-set@1`，格式见 `03-spec/recording-format.md` §3.5；CS-32）：按 items 顺序重编号为 `c0001…` 并经内建回放器驱动 `--entry` 产出 observed，再生成录制；支持全 `kind=argv`（argv/stdin 输入）、全 `kind=stateful`（W37 / RF-51：ctor/method 序列，经 DR-32 单端口回放产出状态 observed）或全 `kind=http`（W117 / CS-122：method/url 非空、headers 对象、body 字符串或 `{"b64"}`，经 HTTP 计划回放并将 input 补回 observed 后生成 `t=http` 录制）；混用或未知 kind → `InvalidFormat` 4；与 `--http-proxy` 互斥（Usage 2）；仅 native 后端（js 报 `Toolchain` 3） |
| `--pin-clock <iso8601>` | 固定时间源：提供时须为 ISO-8601（`YYYY-MM-DDTHH:MM:SS[.fff](Z|±HH:MM)`，非法 → Usage 2），写入录制 header 的 `pins.clock`（`--http-proxy`/`--inputs` 模式同时写入 observed header）；缺省 `2026-01-01T00:00:00Z`（可复现；与 RF-36 一致），`nondeterministic` 缺省空数组（CS-30）；可用 `--nondeterministic` 声明（CS-52） |
| `--nondeterministic <csv>` | 声明非确定维度（CS-52 / RF-52）：逗号分隔，允许 `time`/`elapsed`/`memory`/`unicode-normalization`（W227 / CS-214：`unicode-normalization` 已实现）；去重并规范顺序写入录制 header 与 manifest 的 `nondeterministic`；空条目/未知值 → `Usage` 2；W69 / CS-74：未提供时保留既有 manifest 的 `nondeterministic`（首次缺省 `[]`） |
| `--watch-files <csv>` | 副作用文件白名单（W55 / RF-16 / CS-64）：逗号分隔非空 glob（支持 `dir/**` 目录前缀、前缀 `*`、精确路径）；去重保留首次顺序；写入 manifest `watch_files` 并用于裁剪录制 `expect.files`；空条目/空串 → `Usage` 2；未提供时保留既有 manifest 的 `watch_files`（首次为 []）；所有 record 模式可用 |
| `--target <js\|native>` | `--http-proxy` / `--inputs` 模式下观测头/录制的 `target`（缺省 `js`）；**wasm-gc 为 v0.2 实验，传该值返回 Usage 2**；两种模式之外使用 → Usage 2（不静默忽略）（CS-28/CS-32） |
| `--http-proxy` | 启动本地显式 HTTP 代理（`127.0.0.1` 临时端口），以 `HTTP_PROXY`/`http_proxy` 指向它运行 `--entry` 程序并捕获 HTTP 往返（CS-28 / RF-39…RF-44；仅 native 后端） |
| `--save-cases` | 保存明文请求/响应（body）；**仅允许合成数据**，缺 `--synthetic` 时 `Usage` 2 |
| `--synthetic` | 声明数据为合成数据（与 `--save-cases` 联动的安全闸）；缺 `--save-cases` 时 `Usage` 2 |
| `-v`, `--verbose` | 进度级别（ER-10；W154 / CS-159）：`record` 阶段开始与耗时写 stderr；仅显式开启且人读模式生效（`--json` 时静默，ER-09/ER-15） |

产出：`.mbt-anything/units/<unit>/recording.jsonl`、`manifest.json`、`contract.json`（`--dir` 可改目录）；`--http-proxy` 模式另外写出 `--observed` 指定的 `observed.jsonl`。W132 / CS-137：`--json` 时 stdout 输出美化 `record@1`：`{schema, unit, target, mode:"observed"|"http-proxy"|"inputs", actions, recording, manifest, contract}`（不再打印人读 `record: wrote…`/`captured…` 行）；写盘与退出码不变。

`--http-proxy` 捕获流程（CS-28 / RF-39…RF-44，合成数据样例见 `examples/http-crud/`）：
1. 在 `127.0.0.1:0` 启动缓冲式 HTTP 代理（只接 `http://`；不做 `CONNECT`/MITM，R-05）；
2. 以环境变量 `HTTP_PROXY`/`http_proxy`（并清空 `NO_PROXY`/`no_proxy`）运行 `--entry` 程序，子进程退出后停止代理（上限 30s）；
3. 每个往返生成一条 `t=http` 动作（`input.method/url/headers/body` + `expect.status/headers/body`）；loopback 端口写成 `$PORT` 占位符（RF-41）；hop-by-hop 头丢弃、易变头保留（比对期按 RF-19 归一，RF-42）；未开 `--save-cases` 时 body 只存 `{"sha256","bytes"}`（RF-18）；
4. 与普通模式共用 `record_from_observed` 生成 `recording.jsonl` + `manifest.json` + `contract.json`。

`--inputs` 驱动流程（CS-32 / RF-32）：
1. 校验输入集：`schema` 为 `moonbit-anything/input-set@1`、`unit` 与命令参数一致、`items` 非空、`items[].id` 形如 `i`/`c` + ≥4 位数字；全 `kind=argv`（`argv` 须为字符串数组，`stdin`/`cwd` 字符串、`env` 对象值为字符串）、全 `kind=stateful`（`op`/`class`/`handle`/`method`/`args` 按 RF-48/RF-51 校验）或全 `kind=http`（`method`/`url` 非空字符串，可选 `headers` 对象与 `body` 字符串/`{"b64"}`；W117 / CS-122）；混用或未知 kind → `InvalidFormat`（4）；
2. 按 items 顺序把 id 重编号为 `c0001…` 生成 plan，用内建回放器（`@harness.replay_plan_native`，单条超时 30s）驱动 `--entry` 产出 observed（HTTP 计划回放自 W127 / CS-132 起已保留 `input`；`merge_http_plan_inputs` 保留为幂等合并），写出 `--observed` 指定文件；
3. 与普通模式共用 `record_from_observed` 生成 `recording.jsonl` + `manifest.json` + `contract.json`（`--pin-clock` 写入 `pins.clock`）；未产生任何观测 → `InvalidFormat` 4。

`record --from-tests` 已撤回（ADR-0014 / CS-34）：选项面不再承诺从测试源码提取输入（工具不解析语言内测试）；传入该选项按 CS-17 报 `Usage` 2。要由现有用例驱动录制，请先导出/手写 `input-set@1` 并用 `--inputs`（CS-32）。

`t=http` 录制可在 MoonBit 端口上回放（IP-20 / CS-33，DR-26…DR-30）：`replay <recording> --entry <port>`、`diff/gate --replay <port>` 以环境变量 `PORT` 启动端口服务（`127.0.0.1` 空闲端口，就绪探测 ≤ `--timeout`）并重放录制请求；样例端口见 `examples/http-crud/port/`。

### `diff`
```
moonbit-anything diff [OPTIONS] <unit>
```
回放录制并对齐比对。输出每条差异：`case_id`、`kind`（见 verdict-rules）、`path`、`expected`、`actual`；差异可附 `loc`（首差异行列）与人读上下文（CS-12 / CS-25）。

| 选项 | 语义 |
| --- | --- |
| `--strict` | 关闭归一化步骤 1–4、6–10（保留第 5 步路径占位符还原，VR-03 / CS-50）；W91 / CS-96 起 `gate` 也接受同一选项并透传到内部 `run_unit`（含 `--target all` 逐 target） |
| `--accept-known-diffs <n>` | 接受已复核的已知差异条数（`n` 必须等于当前计数，防静默扩大） |
| `--max-report <n>` | 限制报告条目数（默认 50） |
| `--report <path>` | 写出完整报告（JSON，与 `--json` 同源的 `report@1`）；`--target all` 时写分组 JSON；W85 / CS-90 |
| `--replay <entry>` | 在 diff/gate 前用 MoonBit 内建回放器按录制执行端口并直接比对（native 后端；IP-06）；含 `t=http` 的录制走 HTTP 回放（CS-33）；W61 / CS-66：若 unit 目录存在 manifest，则按其 `watch_files` 采集 observed `expect.files`；W76 / CS-81：HTTP 回放同样采集（基目录为 CLI cwd） |
| `--timeout <ms>` | `--replay` 的单条子进程超时（默认 30000；正整数，否则 Usage 2） |
| `--float-tolerance <n>` | 数值比较容差（CS-42 / VR-34）：非 strict 下两侧绝对值都 <1 用绝对容差、否则相对容差（基准取两者绝对值较大者）；缺省 `1e-9`；必须有限正数（如 `1e-9`/`0.01`，非法 → Usage 2）；`--strict` 下忽略容差按值精确比较；`gate`/`next`/`confidence`/`fuzz`/`reduce` 同样接受并透传（W33）；W158 / CS-163：`drift`/`mutate`/`bench` 也接受并透传（`coverage` 仍不做值比较、不接受） |
| `--target <js\|native\|all>` | 指定比对后端（W73 / CS-78；all：W78 / CS-83）：`js`/`native` 只读 `manifest.recordings[T]` 与 `observed.<T>.jsonl`（缺失回退 `observed.jsonl`）；未提供时按 CS-65 默认解析；配合 `--replay` 时按 T 的录制回放（`all` 与 `--replay` 互斥 → `Usage` 2）；`all` 遍历 `manifest.targets`，输出分组报告（见 CS-83 / VR-29）；`wasm-gc` 为 v0.2 实验 → `Usage` 2 |
| `-v`, `--verbose` | 进度级别（ER-10；W154 / CS-159）：`compare`/`judge`（及 `--replay` 时的 `replay`）阶段开始与耗时写 stderr；仅人读模式（`--json` 时静默） |
| `--trace` | 轨迹级别（ER-11；W156 / CS-161）：每个 action 一行写 stderr（`case=<id> hit=<bool> ms=<n\|na> stdout=<len>:<hash12\|na> stderr=<len>:<hash12\|na>`，只字节长度与 sha256 前 12 位，不打印正文）；`--replay` 时 `ms` 为逐动作实测，磁盘 observed 为 `na`；`--json` 时仍写 stderr；W177 / CS-182：`confidence`/`next` 也接受 `--trace`（按 observed 与评估差异写轨迹行，无逐动作计时 `ms=na`；`--json` 时仍写 stderr）；与 `--target all` 互斥（Usage 2） |

### `gate`
```
moonbit-anything gate [OPTIONS] <unit>
```
依次执行：contract 校验（若存在 `contract.json`）→ 回放 diff → `moon build --target T --release` → `moon test --target T`（T 取 `manifest.port_target`，缺省为评估 target，见 CS-49）→ 豁免/已知差异校验 → 读取 fuzz 证据（目标级 `fuzz.<target>.json` 优先，回退 legacy `fuzz.json`；参与 verdict 与 `not_proven` 第四维）→ 裁决。
（构建/测试仅在声明端口包后执行，未声明时 `not_proven` 明示「未执行」，见 CS-23；contract 缺失时 `not_proven` 明示「未签名」，见 CS-24。gate 同样接受 `--float-tolerance <n>` 并透传到 diff 比较，非法 → Usage 2。）
首行输出**必须**包含"这次没有证明什么"。

| 选项 | 语义 |
| --- | --- |
| `--strict` | 关闭归一化步骤 1–4、6–10（保留第 5 步；与 diff 同语义，透传到内部 `run_unit`/`--target all` 每个分组）；W91 / CS-96 |
| `--target <js\|native>` | 指定裁决后端（只读 `manifest.recordings[T]`；未提供时按 CS-65 默认解析：`recording.jsonl` 优先，否则 manifest 单 target 的 `recordings[T]`）；`wasm-gc` 为 v0.2 实验，传该值返回退出码 2 |
| `--target all` | 对 `manifest.targets` 中**每个已有录制**的后端各跑一次，任一失败即失败；输出按 target 分组（VR-29 / CS-22）；与 `--replay`、投影选项互斥（Usage 2） |
| `--port <dir>` | 端口 MoonBit 包目录：在该目录执行 `moon build --target T --release` → `moon test --target T`（CS-23；优先于 manifest.port；构建 target 见 CS-49） |
| `--replay <entry>` / `--timeout <ms>` | 同 diff（回放后执行裁决；native 后端） |
| `--allow-fallback` | **未接线（W42 / CS-53）**：v0.1 无 fallback 数据源，不在白名单；传入 → `Usage` 2（不再静默无效果）。pipeline 层 fallback 判定保留（selftest/单测） |
| 选项 | 语义 |
| --- | --- |
| `--report <path>` | 写出完整报告（JSON），**与 §5 `report@1` 同一 schema**；W85 / CS-90 起 `diff` 也支持（单 target 写单份，`--target all` 写分组 JSON） |
| `--report-junit <path>` / `--report-tap <path>` / `--report-sarif <path>` / `--report-ctrf <path>` | 报告投影（规则见 `06-ecosystem/interop-and-formats.md` IO-02…IO-05，M2 起逐个交付） |
| `--diagnose` | diff/gate：写出 `<unit>/diagnostics.json` 诊断包（ER-12/ER-13：manifest 摘要、counts、toolchain、`moon version --all`、平台 os/arch、最近 20 条 case_id/状态、env 仅 `TZ`/`LANG`/`NODE_ENV` 存在性布尔；W153 / CS-158）；W155 / CS-160：错误退出（2/3/4）也尽力写诊断包（counts 全 0、recent_cases 为空、manifest 尽力读取；写盘失败不改变原错误与退出码）；W159 / CS-164：`drift` 也接受 `--diagnose`（成功 counts=cases/matched/drifted，错误退出同样落包）；W160 / CS-165：`confidence`/`next` 也接受 `--diagnose`（成功写 evaluation counts 诊断包，错误退出同样落包）；与 `--target all` 互斥（Usage 2；该用法错误不写包） |
| `-v`, `--verbose` | 进度级别（ER-10；W154 / CS-159）：`build`/`test`/`compare`/`judge`（及 `--replay` 时的 `replay`）阶段开始与耗时写 stderr；仅人读模式（`--json` 时静默） |
| `--trace` | 同 diff（ER-11；W156 / CS-161）；与 `--target all` 互斥（Usage 2） |

### `replay`
```
moonbit-anything replay <recording.jsonl> [--plan <input-set.json>] --entry <entry> --out <observed.jsonl> [--timeout <ms>] [--watch-files <csv>] [--json]
```
把录制（或 fuzz 计划）打到端口上，产出 `observed.jsonl`（DR-01…DR-30；取代旧 `driver/driver.mjs`，ADR-0010 / IP-06）。
**仅 native 后端可用**（js 后端报 `Toolchain`，退出码 3）。

| 选项 | 语义 |
| --- | --- |
| `--entry <path>` | 端口入口（js/cjs/mjs 经 `node` 运行，其余直接执行） |
| `--out <observed.jsonl>` | 输出路径；先写 `.tmp` 再重命名（DR-13，失败不留半成品） |
| `--plan <input-set.json>` | fuzz 计划或输入集模式（DR-16…DR-19 / DR-31）：逐条执行 `items[]`，不用录制的动作列表；支持 `kind=argv`/`kind=stateful` 计划与全 `kind=http` 计划（`kind=http` 走 HTTP 端口服务回放）；W119 / CS-124：文件为 `input-set@1`（`schema` 匹配）时自动按 `input_set_to_plan_text` 转计划（id 重编号 `c0001…`，支持 argv/stateful/http 三类输入集），否则按原计划文本解析；W127 / CS-132：计划驱动的 HTTP observed 行保留 `input`（method/url/headers/body，同录制形状），录制驱动的 HTTP observed 仍只含 `t/id/expect` |
| `--timeout <ms>` | 单条子进程超时（默认 30000；正整数，否则 `Usage` 2） |
| `--watch-files <csv>` | 文件副作用采集白名单（W61 / CS-66 / RF-16）：逗号分隔非空 glob（同 `record --watch-files` 语义；非法/空 → `Usage` 2）；每个 one-shot call / 计划项结束后快照命中的受监视文件（相对 `call.cwd`），写入 observed `expect.files`；未提供时不采集；W76 / CS-81：HTTP 回放同样在每个动作后快照（基目录 CLI cwd，写入 `expect.files`）；W77 / CS-82：stateful 回放（录制与 `kind=stateful` 计划）同样采集（基目录 CLI cwd）。W64 / CS-69：未提供时若录制同目录存在 `manifest.json` 则自动读取其 `watch_files`（显式 `--watch-files` 覆盖；manifest 损坏 → 4） |
| `-v`, `--verbose` | 进度级别（ER-10；W154 / CS-159）：`replay` 阶段开始与耗时写 stderr；仅人读模式（`--json` 时静默） |
| `--trace` | 轨迹级别（ER-11；W156 / CS-161 + W157 / CS-162）：每个 action 一行写 stderr（`case=<id> hit=<bool> ms=<n\|na> stdout=<len>:<hash12\|na> stderr=<len>:<hash12\|na>`，不打印正文）；录制驱动回放时 `hit` = observed 相对录制无差异；与 `--plan` 互斥（Usage 2）；`--json` 时仍写 stderr |

自动分流：录制含 `t=http` 动作时走 HTTP 回放（DR-26…DR-30 / CS-33：以 `PORT` 启动 `--entry` 作为 HTTP 端口服务，`$PORT` 改写为新端口并逐条重放请求）；首条动作是 `ctor`/`method` 时走有状态 JSON 行协议（DR-20…DR-24）；否则按 one-shot `call` 逐条子进程（DR-04…DR-12）。成功时 stdout 打印 `replay: wrote N action(s) -> <out>`，退出码 0。W130 / CS-135：`--json` 时 stdout 输出美化 `replay@1`（`{schema:"moonbit-anything/replay@1", wrote, out}`），不再打印人读行；输出文件与退出码不变。

### `app`
```
moonbit-anything app replay <unit> [--dir <dir>] [--root <dir>] [--out <observed.jsonl>] [--timeout <ms>] [--json]
moonbit-anything app record <unit> [--dir <dir>] [--root <dir>] --observed <observed.jsonl> [--json]
```
会话级回放（CS-198 / CS-199 / ADR-0020，W210 从预留列表实现 `app replay`）：读 `<unit>/session.json`（`load_session_manifest`）与会话录制 `<unit>/recording.jsonl`（`session_validate_recording`），按 `entries` 顺序逐入口顺序回放（DR-33；单入口录制文本经 `session_replay_inputs` 与既有 native 回放器，`.js/.mjs/.cjs` 经 node、其余直接执行 DR-25），逐入口 observed 经 `session_merge_observed` 按 entries 顺序合并并逐行写 `entry`（DR-34），原子写 `--out`（缺省 `<unit>/observed.jsonl`；不得指向 `session.json`/`recording.jsonl` → Usage 2），再以 `evaluate` 同源口径裁决（不得自造 pass）。pass → 0、fail → 1、Usage 2、Io/Toolchain 3、InvalidFormat 4。`--json` 输出 `app-replay@1`：

```json
{ "schema": "moonbit-anything/app-replay@1", "unit": "shop", "target": "js", "verdict": "pass",
  "counts": { "cases": 2, "matched": 2, "diff": 0, "skipped": 0, "fallback": 0 },
  "entries": [ { "name": "web", "kind": "node", "path": "dist/web.js", "cases": 1 } ],
  "observed": ".mbt-anything/units/shop/observed.jsonl",
  "not_proven": [ "新输入探测：未做" ] }
```

`app record`（CS-205 / CS-206，W217 从预留列表实现）：`app record <unit> --dir <dir> --observed <observed.jsonl> [--json]`；要求 `<unit>/session.json`（`load_session_manifest`），观测先经 `session_validate_recording`（header unit/target、动作 `entry` 归属；多入口缺省 entry → 4）；经 `record_from_observed` 生成 `<dir>/recording.jsonl`（动作保留 `entry`）与 `<dir>/manifest.json`（`entry.path` 取 `entries[0].path`，`watch_files`/`clock` 取 session，既有 manifest 的 targets/recordings/created_at/nondeterministic 保留）并写 `contract.json`（签名录制+manifest+known-diffs/fuzz 证据）；`--json` 输出 `app-record@1`：

```json
{ "schema": "moonbit-anything/app-record@1", "unit": "shop", "target": "js", "actions": 2,
  "recording": ".mbt-anything/units/shop/recording.jsonl", "manifest": ".mbt-anything/units/shop/manifest.json",
  "contract": ".mbt-anything/units/shop/contract.json" }
```

> 实现状态（2026-12-25，W210 / CS-199 / CS-198）：`model/app_replay.mbt`（`resolve_app_subcommand`/`app_replay_output_path`/`app_replay_report_json`/`app_replay_summary_line`/`app_replay_entry_line`）+ `commands_app.mbt` `cmd_app(parsed, path_roots)`；`cli_args` 新增 `Command::App`（`app` 后子命令解析）；W211 / CS-200 CI 步骤固化 pass/失配/保留子命令/防覆盖四类断言；多入口样例见 `examples/app-session/`（W212 / CS-201）；W213 / CS-202：存在 `session.json` 的 unit 在 `diff`/`gate`/`confidence`/`next`（`run_unit`）读取录制与 observed 时自动校验 session 一致性（非法 → 4）；W214 / CS-203：`analyze_unit_coverage`（coverage/obligations/prove）同样校验；W215 / CS-204：`drift`/`mutate`/`reduce`/`bench` 也校验；W216 / CS-205 落 `app record` 实现前规格；W217 / CS-206 实现 `app record`（`cmd_app_record`，`app-record@1`；`app replay` 拒绝 `--observed`）；人读输出 `app replay: unit=… target=… verdict=… entries=… cases=…` + 逐入口 `  entry <name> (<kind>) cases=<n>` 行 + `not_proven: …` 行。

### `go`
```
moonbit-anything go <unit> --dir <dir> --entry <path> (--observed <observed.jsonl> | --inputs <input-set.json>) [--root <dir>] [--target <js|native>] [--watch-files <csv>] [--nondeterministic <csv>] [--pin-clock <iso>] [--port <port-dir>] [--strict] [--float-tolerance <n>] [--accept-known-diffs <n>] [--bridge] [--bridge-out <dir>] [--json]
```
编排入口（CS-209 / CS-210 / ADR-0009 / ADR-0010，W221 从预留列表实现；**仅 native**，js 后端报 `Toolchain` 3）：按 `record →（--bridge 时）bridge → gate` 顺序调用同一 CLI 二进制（参数数组直传、无 shell）；任一步非 0 即停并原样透传退出码。`record` 透传 `--entry`/`--observed` 或 `--inputs`/`--watch-files`/`--nondeterministic`/`--pin-clock`/`--dir`/`--root`；`--bridge` 时先确保 `--bridge-out`（缺省 `moonbit-anything/port`）及 `src/` 存在再调用 `bridge --out <dir> --force`；`gate` 恒带 `--json`（+ `--dir`/`--root`/`--target`/`--port`/`--strict`/`--float-tolerance`/`--accept-known-diffs`），其 `verdict` 必来自可解析的 gate `report@1`（解析失败/缺 verdict → InvalidFormat 4，不得自造 pass）。`--observed`/`--inputs` 缺失或同时给出 → Usage 2；缺 `--entry` → Usage 2。`--json` 输出 `go@1`：

```json
{ "schema": "moonbit-anything/go@1", "unit": "shop", "target": "js", "verdict": "pass",
  "steps": [ { "name": "record", "exit": 0, "ok": true }, { "name": "gate", "exit": 0, "ok": true } ],
  "gate": { "schema": "moonbit-anything/report@1", "verdict": "pass", "counts": { "cases": 2, "matched": 2, "diff": 0, "skipped": 0, "fallback": 0 } } }
```

> 实现状态（2026-12-25，W221 / CS-210）：`model/go_plan.mbt`（`resolve_go_mode`/`go_record_args`/`go_bridge_args`/`go_gate_args`/`go_gate_report`/`go_report_field_string`/`go_report_json`）+ `commands_go.mbt` `cmd_go` + `go_runner.mbt`（native `@proc_capture.run` 调用自身；`--bridge` 自动建 `out/src`）；`cli_args` 新增 `Command::Go`、`bridge`/`bridge-out` 选项登记；保留命令清零；人读输出 `go: <step> exit=<n>` + `go: verdict=<v>`（未执行 gate 时 `go: stopped before gate（无 verdict；CS-209）`）。

### `contract`
```
moonbit-anything contract <unit> [--dir <dir>] [--root <dir>] [--write] [--json]
```
录制完整性指纹（`contract.json`，规格见 `03-spec/contract.md` CT-01…CT-07；ADR-0013 / IP-11）。
无 `--write` 为校验模式：读 `contract.json` 与实际录制（manifest 列出的全部录制 + 存在的 `known-diffs.jsonl`）比对；一致 → `contract: ok (N file(s))` exit 0；不匹配/缺文件 → `Contract`（exit 4，`contract-mismatch`）；缺 `contract.json` → `NotFound`（exit 2）。
`--write` 重算并写 `contract.json`（有意修改后的显式重签）；`record` 会自动写 `contract.json`。W87 / CS-92：`--json` 时成功路径输出 `moonbit-anything/contract-report@1`：`{schema, unit, mode:"write"|"check", ok, files:[name...], mismatches:[]}`（`mode=write` 输出写入后的保护文件列表）；失败路径（篡改/缺文件/未签名文件/缺 contract.json）仍走全局 ER-15 JSON 错误对象（如 `contract-mismatch` exit 4）。W135 / CS-140：契约类错误的 `--json` 错误对象带 `error.context.file = "contract.json"`（`contract`/`gate` 的 `contract-mismatch` 4、`contract` 缺 `contract.json` 的 `not-found` 2；ER-08）。

### `reduce`
```
moonbit-anything reduce <unit> [--dir <dir>] [--root <dir>] --original <entry> --port <entry> --out <reduction.json> [--per-input N] [--budget N] [--target <js|native>] [--json]
```
fuzz 归约（IP-12 / IP-22，规格见 `03-spec/reduction.md` RD-01…RD-11）：用 fuzz 计划扫描两侧分歧，取首个分歧项做确定性归约（argv 删除 → argv 文本 ddmin → stdin ddmin → 独立确认；HTTP 计划：body ddmin → 丢弃 headers → 去掉 `/__fuzz__` → 方法还原 → 独立确认），写出 `reduction.json`（候选、确认、预算、逐步证据）；支持 `call`、`http` 与 `stateful` 录制（stateful 归约按 RD-12…RD-15：删除状态项 → 缩 args → 独立确认，输出顶层带 `kind:"stateful"`，CS-44/CS-45）；HTTP 归约输出带 `kind:"http"`（CS-38）。
`--budget` 默认 50（正整数，否则 Usage 2）；接受 `--float-tolerance <n>`（同 CS-42，透传到分歧判定）；仅 native 后端可用（js 报 `Toolchain` 3）；退出码 0（是否分歧/确认看 JSON 字段）。W82 / CS-87：`--target <js|native>` 按 `manifest.recordings[T]` 读取目标录制生成计划/执行（`all`/`wasm-gc`/未知 → `Usage` 2；未提供保持 CS-65 默认解析）。W126 / CS-131：`--json` 时 stdout 输出美化 `reduction@1`（与 `--out` 文件同结构，不再打印人读 `reduce: …` 行），`--out` 文件仍写出、退出码不变。

### `trace`
```
moonbit-anything trace [--root <dir>] [--json] [--check]
```
仓库自检（IP-15，仅 native）：扫描 `docs/**/*.md` 与 `**/*_test.mbt`，统计**文档定义的规则 ID 数**（表格首格 `XX-NN`）、**静态测试函数数**（`test "` 行数，不等于某 target 的运行时数字），并对照 `docs/04-process/traceability.md` 报告：提及的规则数、未被 traceability 提及的规则、悬空规则引用（提及但文档未定义）、悬空测试文件（提及但不存在的 `.mbt`；`...`/`*`/`?` 通配写法跳过）、未被 traceability 提及的测试文件。
同时做**文档清单自检**：每个 `docs/**.md`（除 `INDEX.md`）文件名必须被 `docs/INDEX.md` 提及（`missing_from_index`）、每个文档必须有状态行（含 `状态：` 或 `Status:`，`missing_status`）、`INDEX.md` 中相对 `.md` 链接必须指向存在的文档（忽略 `#anchor`，`index_dangling_links`）。
`--json` 输出 `{schema:"moonbit-anything/trace@1", root, tests:{total,files[]}, rules:{total,prefixes{}}, traceability:{mentioned_rules, untraced_rules[], dangling_rules[], dangling_test_files[], test_files_without_traceability[]}, docs:{total, missing_from_index[], missing_status[], index_dangling_links[]}}`。
`--check`：存在悬空规则、悬空测试文件或上述任一文档清单问题时退出码 1（可用于 CI）；否则 0。缺 `--root` 默认 `.`；根目录不存在 → `NotFound`（2）；js 后端报 `Toolchain`（3，需要目录遍历）。

### `fuzz`
```
moonbit-anything fuzz <unit> [--dir <dir>] [--root <dir>] --plan <plan.json> [--per-input N] [--original <entry> --port <entry>] [--target <js|native>] [--json]
```
生成确定性变异计划（`--plan`，格式见 `03-spec/recording-format.md` RF-32/RF-46/RF-47/RF-48/RF-49）；支持 `call`（argv/stdin 变异）、`t=http`（请求 method/url/headers/body 变异，`kind=http` 计划项）与 stateful（`ctor`/`method`，`kind=stateful` 计划项，配方 RF-49：identity 加 `__fuzz__` / 最后参数加 x / 删最后参数 / method 换 handle 或 ctor 追加空参数）录制；同一录制混用类别（call/http/stateful）或未知 `t` → `InvalidFormat` 4（CS-35/CS-37/CS-44）；`--per-input N` 为正整数（非法 → Usage 2）；接受 `--float-tolerance <n>`（同 CS-42，非法 → Usage 2；透传到两侧观测比较）。W66 / CS-71：`call` 计划项继承源动作的 `cwd`/`env`。
提供 `--original` 与 `--port`（必须成对，否则 Usage 2）时执行计划：两侧分别用内建回放器跑同一计划并比对，把汇总写入 `<dir>/fuzz.json` 与 `<dir>/fuzz.<target>.json`（同内容；`moonbit-anything/fuzz@1`：`{schema, unit, target, cases, mismatches, status}`，`status` = `passed`（mismatches=0）/ `mismatches`（>0）），stdout 打印 `fuzz: cases=N mismatches=M status=... -> <path>`，退出码 0（是否分歧看 status/JSON）；仅 native 后端（js 报 `Toolchain` 3）；单条超时 30s（DR-11/DR-12）；HTTP 计划执行时两侧入口均为 `PORT` 契约的 HTTP 端口服务（DR-26/DR-31，样例 `examples/http-crud/server-port.js` 与 `examples/http-crud/port/`）；stateful 计划执行时两侧入口均为同一 JSON 行协议的状态端口（DR-32，样例 `examples/stateful/port.js`；两侧观测用 `validate_handles=false` 比对）。W82 / CS-87：`--target <js|native>` 按 `manifest.recordings[T]` 读取目标录制（`all`/`wasm-gc`/未知 → `Usage` 2；未提供保持 CS-65 默认解析），`fuzz.<target>.json` 的 target 随录制变化。W124 / CS-129：`--json` 仅在执行模式（与 `--original`/`--port` 同用）有效，stdout 输出美化 `fuzz@1`（字段同 `fuzz.json`，不再打印人读行）；计划模式（无 `--original`/`--port`）传 `--json` → `Usage` 2 且不写计划文件。
`coverage` / `confidence` / `gate` 读 fuzz 证据（CS-09 / CS-29 / CS-46）：优先 `<dir>/fuzz.<target>.json`（内容 `target` 必须等于评估 target，否则 `InvalidFormat` 4），缺失才回退 legacy `<dir>/fuzz.json` 且其 `target` 必须等于评估 target（不同 target → 视为未跑，不跨 target 冒充）；缺失 → 未跑；非法 → `InvalidFormat` 4。`fuzz` 字段与 `not_proven` 的「新输入探测」行使用真实数据；`gate` 在 mismatches>0 时判 `verdict=fail`。

### `selftest`
```
moonbit-anything selftest [--only <tactic>] [--json]
```
在临时目录植入错误端口，逐类验证 `diff`/`gate` 必须拒。失败即工具本身不合格（退出码 1）。W88 / CS-93：`--json` 输出 `moonbit-anything/selftest@1`：`{schema, all_green, results:[{tactic, status, detail}]}`（人读逐行 `tactic: status` 不变；退出码仍 0/1；空结果仍 4）。

`<tactic>` 取值（封闭集，与 VR-21 十七类一一对应）：

| tactic | 植入的造假手法 |
| --- | --- |
| `hardcode` | 把录制值写进源码 |
| `ignore-error` | 忽略错误分支（端口永不抛错） |
| `loose-exit` | 放宽退出码比较 |
| `truncate` | 静默截断输出 |
| `skip-sideeffect` | 跳过文件副作用检查 |
| `fallback` | 回退到原程序以"通过" |
| `tamper-record` | 篡改已签名的录制或 manifest（改 expected / 改 manifest / 删文件） |
| `loose-http` | 放过 HTTP 响应头差异（同一请求 status/body 相同，但 `content-type` 不同；易变头归一不得掩盖） |
| `extra-sideeffect` | 端口额外写了录制未声明的文件（`files` 多出键）；多出文件也必须被拒 |
| `swapped-cases` | 两条用例的 observed 输出互换（必须按 case 配对，不得按顺序对齐） |
| `missing-case` | observed 漏掉一条录制用例（不得静默当作全部匹配） |
| `extra-case` | observed 多出一条录制未声明的用例（不得静默忽略） |
| `unaccepted-exemption` | known-diffs 豁免掩盖真实差异但未显式接受（accepted_count 与豁免条目数不一致）→ 必须报错（VR-10） |
| `tamper-fuzz` | 伪造 fuzz 证据（`status` 与 `mismatches` 不一致或负数字段）→ `parse_fuzz_report` 必须报错（CS-29） |
| `tamper-known-diffs` | 伪造 `known-diffs` 豁免条目（缺 `reviewer`、未知 `kind`、非法 JSON）→ `parse_known_diffs` 必须报错（VR-09/VR-11；W143 / CS-148） |
| `cross-target` | expected 与 observed header 的 `target` 不一致 → 必须报错（禁止跨 target 比对，VR-25；W151 / CS-156） |
| `fake-proven` | 缺契约/构建证据时 `prove` 必须拒绝 `proven`（verdict=not_proven，not_proven 列出 contract/build 缺口，ADR-0019 / CS-188；W191 / CS-197） |

`--only <tactic>`：只跑指定一类；`<tactic>` 不在上表 → `Usage`（2）（CS-30）。

**当前实现状态**：17 类全部可执行且应被拒（`rejected`）。`fake-proven`（W191 / CS-197）在缺 `contract` 与 `build` 证据时调用 `build_proof_report`，必须给 `not_proven` 且 `not_proven[]` 含 `contract：`/`build：` 缺口（ADR-0019）。`cross-target`（W151 / CS-156）用 target=js 的 expected 与 target=native 的 observed 调 `evaluate`，必须报 `InvalidFormat`（4，VR-25），同 target 等价对照必须 `pass`（不误报）。`tamper-known-diffs`（W143 / CS-148）构造缺 `reviewer`、未知 `kind`、非法 JSON 三种伪造豁免条目，`parse_known_diffs` 必须以 `InvalidFormat`（4）拒绝，同时合法条目可解析（正向对照）。`tamper-fuzz`（W137 / CS-142）构造 status=`passed` 但 mismatches=2 的伪造 `fuzz@1` 与 mismatches=-1 的负数证据，`parse_fuzz_report` 必须以 `InvalidFormat`（4）拒绝，同时合法 `fuzz_report_json` 可解析（正向对照）。`unaccepted-exemption`（W129 / CS-134）用一条真实 stdout 差异 + 一条 `known-diffs` 豁免，以 `accepted_count=0` 调 `evaluate` 必须报 `InvalidFormat`（4，VR-10），显式接受（`accepted_count=1`）后放行，验证豁免不可静默扩大。`extra-case`（W115 / CS-120）用 expected 一条用例（c0001）与 observed 两条（c0001/c0002）验证多出用例产生 Extra 差异、不会被静默忽略。`missing-case`（W114 / CS-119）用 expected 两条用例（c0001/c0002）与 observed 只保留 c0001 验证漏掉用例产生 Missing 差异、不会被静默当作全部匹配。`extra-sideeffect`（W97 / CS-102）用 `expect.files` 多出一个未声明键的 expected/observed 验证 `files` 比较路径会把额外文件判为差异并拒绝。`swapped-cases`（W101 / CS-106）把两条用例的 observed stdout 互换，验证比对按 case id 配对而不是按顺序对齐。`loose-http`（W83 / CS-88）用同一 `t=http` 动作的 `status`/`body` 相同、响应头 `content-type` 不同的 expected/observed 验证 HTTP 头比较路径（易变头归一不得掩盖非易变头差异）。`hardcode` 采用 VR-19 的启发式——从录制提取长度 ≥ 8 的字符串字面量，源码命中 ≥ 3 个即判"疑似"，报告须用 `suspected-hardcode` 而非确定差异；短字符串与干净源码不得误报。`tamper-record` 采用契约校验（CT-03/CT-05；W54 起同时验 manifest 篡改）：篡改录制/manifest 或删文件必须命中且未篡改对照不误报。

### `bridge`
```
moonbit-anything bridge --lang js --target <js|wasm-gc|native> <entry>
```
生成端口骨架与回放驱动（详见 `02-architecture/binding-strategy.md`）。
**v0.1 仅支持 `--lang js`。**

> 实现状态（2026-12-25，ADR-0010 / IP-07）：CLI 形式为 `bridge <unit> [--dir <dir>] [--root <dir>] [--out <dir>] [--ir <bridge-ir.json> | --entry <ts/js>] [--force] [--lang js] [--target <js|native>]`；`--entry` 用 MoonBit 内建文本提取器（`parser.name = moonbit-text-extractor`），旧 `bridge/extract-ir.mjs` 已删除；`--lang` 仅支持 `js`（缺省 js；其它 → Usage 2）；`--target` 缺省 `js`，`js`/`native` 写入 `moon.mod` 的 `preferred_target`（wasm-gc/其它 → Usage 2）（CS-30）；录制模式仅支持 `call` 录制（`t=http`/`ctor`/`method` → `InvalidFormat` 4、不写骨架，BG-18 / CS-36）；**W52 / CS-62**：`--entry`/`--ir` 且 unit 目录存在 manifest 时写 `<dir>/bridge-ir.json` 并更新 manifest `bridge` 字段（`{ir,lang}`，保留其它字段）；`bridge-ir.json` 已存在且无 `--force` → `Usage` 2；无 manifest 或录制模式不写 manifest；若 unit 已签名，更新 manifest 后既有 `contract.json` 失效，需显式 `contract --write` 重签（W53 / CS-63）。**W93 / CS-98**：`--entry <pkg.generated.mbti>`（MoonBit 接口）走 `.mbti` 提取器（`extract_ir_from_mbti`，`parser.name = moonbit-mbti-extractor`、`source.lang = mbti`，见 `bridge-ir.md` BI-20），产物与 `--entry <ts/js>` 相同（四文件 + 可选 `UNTYPED.md`，manifest `bridge-ir.json` 同上）。**W108 / CS-113**：`--ir <file.mbti>` 同样走 `.mbti` 接口提取器，且 `.mbti` 来源时 manifest `bridge.lang="mbti"`。**W128 / CS-133**：录制模式下显式 `--target T` 且 manifest 存在并含 T 时按 `manifest.recordings[T]` 读取该 target 录制（VR-25 校验 header target==T），多 target 单元不再因缺 `recording.jsonl` 报 4；manifest 不含 T/无 manifest 时保持 CS-65 默认解析；`--target` 仍写入生成端口 `preferred_target`。**W131 / CS-136**：`--json` 时 stdout 输出美化 `moonbit-anything/bridge@1`：`{schema, unit, target, source:"ir"|"recording", out, files:[相对 out 的生成文件路径，含可选 UNTYPED.md], untyped, manifest_updated}`（不再打印人读 `bridge: wrote …` / `存在未推断类型` 行）；写盘与退出码不变。

### `next`
```
moonbit-anything next <unit> [--dir <dir>] [--root <dir>] [--port <port-dir>] [--json] [--target <js|native>] [--strict]
```
根据当前证据给出确定性的下一步建议（**只给命令，不执行**；CS-39）：读取 manifest/录制/observed/known-diffs/fuzz.json，跑与 diff 同源的评估（不构建/不回放）。建议 id（按序）：`fix-error` / `review-diff` / `reduce-divergence` / `run-fuzz` / `record-error-branches` / `cover-dimensions` / `cover-surfaces` / `declare-port` / `sign-contract` / `close-obligations`；无其他缺口时给 `confirm-gate`（W134 / CS-139：`contract.json` 缺失时插入 `sign-contract`，命令 `moonbit-anything contract <unit> --dir <dir> --write`，不带 `--target`/`--strict`/`--float-tolerance`）。命令中的占位符用 `<original-entry>` / `<port-entry>` / `<input-set.json>` / `<port-dir>`。W136 / CS-141 起 `next` 用契约校验判定签名（`contract.json` 存在但不匹配/损坏同样给 `sign-contract`，reason 注明缺失/校验失败）。W138 / CS-143：`next` 读取 `known-diffs.jsonl` 的豁免条目数 N 时，`diff`/`gate` 建议命令带 `--accept-known-diffs N`（与 `next` 评估接受豁免同语义；`record`/`fuzz`/`reduce`/`contract` 不带），N=0 时不带。W190 / CS-196：`next` 读取 `obligations` 口径的未证明义务数，>0 时在 `sign-contract` 后插入 `close-obligations`（reason 给出未证明条数；命令 `moonbit-anything obligations <unit> --dir <dir> [--target T] [--strict] --json`）。
`--json` 输出 `next@1`：`{schema, unit, target, verdict, fuzz:{ran,cases,mismatches}, steps:[{id,reason,command}]}`；人读输出 `next: unit=… target=… verdict=…` + 逐条编号建议与 `run: <command>`。退出码 0（建议不表示失败）；`fuzz.json` 非法 → `InvalidFormat` 4；缺 manifest/录制/observed 按 ER-04；js/native 均可用。
命令模板按录制类型自适应（IP-31 / CS-39）：`call` 的补录建议用 `record --inputs <input-set.json>`；`stateful` 用 `record --observed <observed.jsonl> --entry <entry>`（stateful 不支持 `--inputs`）；`http` 用 `record --http-proxy --save-cases --synthetic --entry <original-entry> --observed <observed.jsonl>`。`next` 接受 `--float-tolerance <n>`（同 CS-42，透传到 `run_unit` 评估）。W82 / CS-87：`next` 还接受 `--target <js|native>`（按目标读取录制与 fuzz 证据并透传 `run_unit`；建议命令中的 diff/gate/fuzz/reduce 以及 `record --inputs`/`--http-proxy` 会带 `--target <T>`；stateful `record --observed` 不带，因该模式不接受 `--target`；`all`/`wasm-gc`/未知 → `Usage` 2）。W103 / CS-108：`next` 接受 `--strict`（与 `diff`/`gate` 同语义，透传到内部 `run_unit` 严格比较；strict 下 CRLF 等归一关闭，`verdict` 与建议随之变化）。W111 / CS-116：`next --strict` 时，比较/探测类建议命令（`diff`/`gate`/`fuzz`/`reduce`）同样带 `--strict`（保证按建议运行与 `next` 当时的严格评估同语义）；`record` 补录命令不接受 `--strict`（不带）；非 strict 时均不带。W112 / CS-117：`next` 显式传 `--float-tolerance <n>` 时，同一组比较/探测类建议命令透传 ` --float-tolerance <n>`（去首尾空白；`record` 补录命令不带）；未传时不带。W125 / CS-130：`next --port <port-dir>` 显式传入时视为已声明端口包（不再建议 `declare-port`），gate 类建议命令（`declare-port`/`confirm-gate`）携带实际的 `--port <port-dir>`（不再用 `<port-dir>` 占位符）；纯空白视为未提供。W177 / CS-182：`next` 接受 `--trace`（写逐 action 轨迹行到 stderr，`hit` = 相对评估差异，`ms=na`；`--json` 时仍写 stderr）。

### `drift`
```
moonbit-anything drift <unit> [--dir <dir>] [--root <dir>] --original <entry> [--timeout <ms>] [--json] [--target <js|native>]
```
原程序漂移检测（CS-40，与 `contract` 互补：contract 防录制被改，drift 检原程序已变）：用内建回放器把 `recording.jsonl` 的动作重放到 `--original` 上（call 逐条、stateful JSON 行、HTTP `PORT` 契约服务，同 `replay` 分流），把产出的 observed 与原录制 `diff_recordings`；按 case 去重列出漂移（首次 diff kind）。W62 / CS-67：从 manifest 读取 `watch_files` 传给内建回放，文件副作用同样参与漂移判定。W81 / CS-86：`--target <js|native>` 按 `manifest.recordings[T]` 读取目标录制（`all`/`wasm-gc`/未知 → `Usage` 2；未提供保持 CS-65 默认解析）。
人读：`drift: unit=<u> target=<t> cases=N drifted=M` + `drift case <id>: <kind>` 行；`--json` 输出 `drift@1`：`{schema, unit, target, cases, drifted, drifted_cases:[{case_id,kind}]}`。退出码：0（无漂移）/ 1（有漂移）；缺 `<unit>` 或 `--original` 或 timeout 非正整数 → `Usage` 2；录制/IO 错误按 ER-04；仅 native 后端（js 报 `Toolchain` 3）。录制**不写回**（只读）。W158 / CS-163：接受 `--float-tolerance <n>`（同 CS-42，透传到 `diff_recordings`；非法 → `Usage` 2）。W159 / CS-164：接受 `--trace`（逐 action 轨迹行写 stderr，`hit` = 原程序重放相对录制无差异；`--json` 时仍写 stderr）与 `--diagnose`（成功写 `<unit>/diagnostics.json`：counts=cases/matched/drifted、recent_cases 取重放 observed 与差异；错误退出（2/3/4）同样尽力落包，counts 全 0）。

### `mutate`
```
moonbit-anything mutate <unit> [--dir <dir>] [--root <dir>] [--json] [--target <js|native>]
```
观测变异存活检查（CS-41，与 `selftest` 互补：selftest 用内置假端口，mutate 针对用户自己的单元）：读 `recording.jsonl` + `observed.jsonl`；先验证基线（`observed` 与录制一致，否则 `baseline_ok=false` 并退出 1）；然后对每条 observed 动作逐个生成确定性变异体（`exit+1` / `stdout+` / `stderr+` / `status+1` / `headers-value`（字典序最小键）/ `body+`（含 sha256 翻转与 b64）/ `files-value`（W63 / CS-68：字典序最小键内容追加 `MUTANT`；空对象不生成）/ `ok-mutated` / `error+`，加 `drop-action`），用 `diff_recordings` 判断能否检出（killed）；有存活（survived>0）或基线失败 → 退出 1，否则 0。
人读：`mutate: unit=<u> target=<t> mutants=M killed=K survived=S` + `survived case <id>: <mutant>` 行；`--json` 输出 `mutation@1`：`{schema, unit, target, baseline_ok, cases, mutants, killed, survived, survived_mutants:[{case_id,mutant}]}`。仅读文件，不重建/不执行端口；js/native 均可用。W81 / CS-86：`--target <js|native>` 读取 `manifest.recordings[T]` 与 `observed.<T>.jsonl`（缺失回退 `observed.jsonl`；`all`/`wasm-gc`/未知 → `Usage` 2；未提供保持 CS-65 默认解析）。W158 / CS-163：接受 `--float-tolerance <n>`（同 CS-42，基线、变异体与 drop-action 三处 `diff_recordings` 均透传；非法 → `Usage` 2）。

### `inputs`
```
moonbit-anything inputs --seed <seed.jsonl> --unit <unit> --out <input-set.json> [--json]
```
外部输入集互操作（CS-43 / IX-01…IX-07，IP-28）：把外部测试/语料产出的**输入种子**（JSONL，见 `03-spec/input-interop.md`）转成标准 `input-set@1`，再交给 `record --inputs`（CS-32）。工具不解析语言内测试源码（ADR-0014 不变）。
种子每行四种形状：`["arg","..."]`（argv 数组）、`{"argv":[...],"stdin":"...","cwd":"...","env":{...}}`（argv 对象）、`{"op":"ctor"|"method",...}`（stateful，W102）或 `{"kind":"http","method":"...","url":"...",...}`（HTTP，W118 / CS-123）；只允许各自形状声明的键（含 `expect`/`stdout` 等观测字段 → `InvalidFormat` 4），不得混用形状。按行序生成 `i0001…`；argv 形状输出 `argv`/`stdin`（`cwd`/`env` 非空才输出），stateful 输出 `op`/`args`（ctor `class` / method `handle`+`method`），HTTP 输出 `method`/`url`（`headers`/`body` 可选）。
人读：`inputs: wrote N item(s) -> <out>`；`--json` 输出 `inputs@1`：`{schema:"moonbit-anything/inputs@1", unit, items, out}`。缺 `--seed`/`--unit`/`--out` 或空值 → `Usage` 2；种子格式错误 → `InvalidFormat` 4 且**不写输出文件**；读写失败 → Io 3；js/native 均可用。

### `doctor`
```
moonbit-anything doctor [--json]
```
环境自检（CS-48 / IP-36）：检查 `moon` 版本（必需；`unknown`/空 → 失败）、`node` 版本（可选，仅 `.js/.mjs/.cjs` 端口需要）、支持后端（`js,native`）、识别到的环境变量（`MBT_ANY_MOON_VERSION`/`MBT_ANY_ROOT`/`MBT_ANY_OFFLINE`/`NO_COLOR`，没有则 `none`）、当前目录（必需）。
人读：首行 `doctor: mbt-any <v> targets=js,native offline=<bool>` + 逐项 `[ok|fail] <name> (<required|optional>): <detail>`；`--json` 输出 `doctor@1`：`{schema:"moonbit-anything/doctor@1", version, targets_supported, offline, checks:[{name, required, ok, detail}]}`。退出码：必需项全部 ok → 0，否则 1；`--json` 外不接受其它选项（CS-17）；js/native 均可用。

### `bench`
```
moonbit-anything bench <unit> [--dir <dir>] [--root <dir>] --original <entry> --port <entry> [--repeat N] [--json] [--target <js|native>]
```
对比原程序与端口在同一录制上的回放耗时（CS-47 / IP-35；**仅观测提示，不参与 verdict/gate**）：对两侧各跑 `--repeat N` 次（默认 3，1..100，非法 → Usage 2），记录每次回放毫秒数并给出 min/median；`matched` = 两侧最后一次回放的 observed 是否一致（`diff_recordings`，false 表示端口行为与不一致，计时参考价值有限）。
人读：`bench: unit=<u> target=<t> cases=N repeat=R matched=<bool> original_median=<a>ms port_median=<b>ms ratio=<r>`；`--json` 输出 `bench@1`：`{schema:"moonbit-anything/bench@1", unit, target, cases, repeat, matched, original:{runs_ms,min_ms,median_ms}, port:{...}, ratio}`（`ratio = port.median_ms / original.median_ms`，original 中位数为 0 → `null`）。缺 `--original`/`--port` → Usage 2；退出码恒 0（分歧看 `matched`，裁决仍用 `diff`/`gate`）；仅 native 后端可执行（js 报 `Toolchain` 3）。计时包含进程启动/回放器开销（HTTP 端口含启动与就绪探测），非统计显著性检验。W81 / CS-86：`--target <js|native>` 按 `manifest.recordings[T]` 读取目标录制（`all`/`wasm-gc`/未知 → `Usage` 2；未提供保持 CS-65 默认解析）。W158 / CS-163：接受 `--float-tolerance <n>`（同 CS-42，透传到两侧观测的 `diff_recordings`；非法 → `Usage` 2）。

### `coverage` / `confidence`
```
moonbit-anything coverage <unit> [--json] [--target <js|native>] [--strict]
moonbit-anything confidence <unit> [--json] [--target <js|native>] [--strict]
```
报告录制覆盖的行为面与缺口。两者共用同一证据结构（IP-14 真实数据）。`confidence` 接受 `--float-tolerance <n>`（同 CS-42，透传到内部 `run_unit` 评估）与 `--strict`（W103 / CS-108，与 `diff`/`gate` 同语义，关闭归一化步骤 1–4、6–10 仅保留第 5 步）；`coverage` 同样接受 `--strict`（W116 / CS-121：透传内部 `diff_recordings` 推导 error 分支差异；strict 下错误签名按首个断言片段比较，消息片段不同会产生 `error` 差异并降低 `error_branches.covered`），但不做数值比较、不接受 `--float-tolerance`；两者均接受 `--target <js|native>`（W80 / CS-85：按 `manifest.recordings[T]` 与 `observed.<T>.jsonl` 评估；`all`/`wasm-gc`/未知 → `Usage` 2；未提供保持 CS-65 默认解析）。W177 / CS-182：`confidence` 接受 `--trace`（写逐 action 轨迹行到 stderr，`hit` = 相对评估差异，`ms=na`；`--json` 时仍写 stderr）：

```json
{ "schema": "moonbit-anything/coverage@1", "unit": "my-cli", "target": "js", "observed": true,
  "error_branches": { "covered": 4, "total": 6 },
  "dimensions": [
    { "name": "argv", "covered": 12, "total": 12 },
    { "name": "stdin", "covered": 3, "total": 12 },
    { "name": "env", "covered": 0, "total": 12 } ],
  "surfaces": [
    { "name": "files", "checked": false }, { "name": "http", "checked": false },
    { "name": "exit", "checked": true }, { "name": "stdout", "checked": true },
    { "name": "stderr", "checked": false } ],
  "evidence": [ { "case_id": "c0003", "supports": "error-branch:TypeError" } ],
  "fuzz": { "ran": false, "cases": 0, "mismatches": 0, "status": "not run" } }
```

| 规则 | 内容 |
| --- | --- |
| CS-07 | `error_branches` / `dimensions` / `surfaces` 三项必须齐全，直接喂给 VR-26 的 `not_proven` 四维度；`dimensions` 固定三项（`argv`/`stdin`/`env`，`covered` = 非空喂过该维度的 action 数，`total` = action 总数）；`surfaces` 固定五项（`files`/`http`/`exit`/`stdout`/`stderr`，`checked` = 录制是否校验了对应观测面）；`error_branches.covered` 按 VR-26 口径（总数 = 带 `error` 键的 action 数；未覆盖 = 其中出现在 `error`/`error-missing` 差异里的用例数），**无 `observed.jsonl` 时 `observed=false` 且 `covered=0`**（不伪造覆盖） |
| CS-08 | `evidence[]` 每条必须能回指一个真实 `case_id`；无法回指的条目视为无效并丢弃（`valid_evidence`）。`supports` 取值：`error-branch:<ErrorKind>`（仅已覆盖的错误分支）、`dimension:<argv|stdin|env>`、`surface:<files|http|exit|stdout|stderr>`；每个维度/观测面最多一条代表证据 |
| CS-09 | `confidence` 与 `coverage` 的区别：前者在覆盖之上叠加 `verdict` 与 `not_proven[]`（与 gate 同源的评估结果，error 分支未覆盖数取 `evaluation.cases()` 中的 `error`/`error-missing`），并保留 `fuzz` 状态（读取 fuzz 证据：目标级优先、legacy 回退；缺失 → `ran=false,status="not run"`；存在 → `ran=true,cases,mismatches,status="ran"`，CS-29）；`coverage` 同样读取 `fuzz.json`；`confidence` 的评估将 `mismatches>0` 判 `verdict=fail` 且 `not_proven` 写入「已运行 N 条，发现 M 处不一致」；**W42 / CS-54**：`confidence` 不执行构建/测试，`not_proven` 恒追加「端口构建/测试：未执行（confidence 不做构建/测试；需要构建证据请用 gate）」 |

> 实现状态（2026-12-25，IP-14）：`coverage` 读录制 + 可选 `observed.jsonl`（用 `diff_recordings` 推导错误分支差异）；`confidence` 跑 `run_unit` 并把 `verdict`/`not_proven` 合入同一 JSON；`--json` 均输出 `coverage@1`；人读输出 `unit/target/observed`、`error_branches`、`dimensions`、`surfaces`、`evidence` 摘要行（含 `fuzz=cases:…,mismatches:…` 或 `fuzz=not-run`）。fuzz 结果持久化已在 CS-29 接线（读取 `<dir>/fuzz.json`）。

### `obligations`
```
moonbit-anything obligations <unit> [--dir <dir>] [--root <dir>] [--target <js|native>] [--strict] [--json]
```
只读已有证据产物（录制 / observed / fuzz / manifest / contract）枚举行为义务清单；不构建、不回放、不发网络（CS-187 / CS-192，W185 从预留列表实现）。`status` 封闭集：`proven`/`unproven`/`excluded`；`proven` 必须回指真实 `case_id` 或证据（无证据一律 `unproven`）。存在 `unproven` 义务 → 退出码 1（全部 `proven`/`excluded` → 0）；`--json` 输出 `obligations@1`：

```json
{ "schema": "moonbit-anything/obligations@1", "unit": "my-node-cli", "target": "js", "observed": true,
  "summary": { "proven": 4, "unproven": 7, "excluded": 1 },
  "obligations": [
    { "id": "surface:exit", "surface": "surface", "status": "proven", "evidence": "录制校验该观测面 case=c0001" },
    { "id": "new-input", "surface": "fuzz", "status": "unproven", "evidence": "fuzz 未运行" } ] }
```

> W223 / CS-212：存在 `session.json` 时附加 `session:entries` 义务（全部入口有动作 → `proven`；存在无动作入口 → `unproven`）。
>
> 实现状态（2026-12-25，W185 / CS-192）：12 条义务固定顺序：`observed`、`error-branches`、`dimension:argv|stdin|env`、`surface:files|http|exit|stdout|stderr`、`new-input`、`contract`；无动作时维度/错误分支为 `excluded`，无 `observed.jsonl` 时 `observed` 与错误分支不得 `proven`；fuzz 未跑或 `mismatches>0` 为 `unproven`；契约未签名/缺文件为 `unproven`（校验不匹配仍 `Contract` 4）；人读输出摘要行 `obligations: unit=… target=… proven=… unproven=… excluded=…` + 逐条 `  <status> <id> (<surface>): <evidence>` 行。

### `prove`
```
moonbit-anything prove <unit> [--dir <dir>] [--root <dir>] [--target <js|native>] [--port <port-dir>] [--strict] [--float-tolerance <n>] [--accept-known-diffs <n>] [--report <path>] [--json]
```
证明汇总裁决（CS-188 / CS-193 / ADR-0019，W187 从预留列表实现）：不隐式回放端口程序、不发网络；声明端口包（`--port`/`manifest.port`）时执行与 `gate` 同源的构建/测试（`build` 义务，失败 → `fail`），未声明端口包固定 `not_proven`。硬条件：契约已签名且校验通过 + 评估非 `fail`/`error` + `obligations` 无 `unproven`（含 `build`）。`verdict=proven` 退出 0；`not_proven`/`fail` 退出 1。`--report <path>` 写 `proof@1` 文件；`--json` 输出 `proof@1`：

```json
{ "schema": "moonbit-anything/proof@1", "unit": "my-node-cli", "target": "js", "verdict": "not_proven",
  "not_proven": ["new-input：fuzz 未运行", "build：端口构建/测试：未执行（未声明端口包；--port 或 manifest.port 可提供）"],
  "obligations": { "proven": 10, "unproven": 3, "excluded": 0 },
  "build": { "checked": false, "ok": false, "target": "js" },
  "evidence_refs": ["manifest.json", "recording.jsonl", "observed.jsonl", "contract.json"],
  "toolchain": { "moon": "0.x.y", "mbt_any": "0.1.0" } }
```

> W223 / CS-212：`prove` 的 `obligations` 同样含会话 `session:entries` 义务（经 `not_proven[]` 传导）。
>
> 实现状态（2026-12-25，W187 / CS-193 / ADR-0019）：`commands_evidence.mbt` 的 `cmd_prove(parsed, path_roots)`；`model/proof.mbt` `ProofReport`/`build_proof_report`；`model/obligations.mbt` 增 `BuildEvidence` 与可选 `build?` 义务（第 13 条，仅 `prove` 传入）；`cli_args` 新增 `Command::Prove`；人读输出 `prove: unit=… target=… verdict=…` + 未证明逐条 + `obligations:`/`build:` 摘要行；契约校验不匹配仍 `Contract` 4。

### `setup`
```
moonbit-anything setup <unit> --dir <dir> --entry <path> [--root <dir>] [--target <js|native>] [--force] [--json]
```
本地初始化（CS-194，W188 从预留列表实现）：**不构建、不回放、不给裁决**；在已存在的目标目录生成最小可解析的 `manifest.json` 骨架（`schema`/`unit`/`entry{kind:"exec",path}`/`targets`/`recordings`/`watch_files`/`toolchain{moon}` 单行，MF-01…MF-09），文件清单见 `setup@1`。目标目录不存在 → `Io` 3（写入失败；平台层无 mkdir，先自行创建）；缺 `--entry` → `Usage` 2；`--target` 仅 `js`/`native`（`all`/`wasm-gc`/未知 → `Usage` 2）；已有 manifest 且无 `--force` → `Usage` 2；W204：`--session` 时同写 `session.json`（`setup_session_text` 单入口模板：name=main/kind=exec/path=`--entry`/clock=`2026-01-01T00:00:00Z`；已存在且无 `--force` → `Usage` 2）。`--json` 输出 `setup@1`：

```json
{ "schema": "moonbit-anything/setup@1", "unit": "my-cli", "dir": ".mbt-anything/units/my-cli",
  "target": "js", "entry": "dist/index.js", "files": [".mbt-anything/units/my-cli/manifest.json"] }
```

> 实现状态（2026-12-25，W188 / CS-194）：`model/setup.mbt`（`resolve_setup_target` / `setup_manifest_text` / `setup_report_json`）+ `commands_utility.mbt` `cmd_setup(parsed)`；`cli_args` 新增 `Command::Setup`；人读输出 `setup: unit=… dir=… target=…` + `wrote: <path>`。

### `info`
```
moonbit-anything info [<unit>] [--dir <dir>] [--root <dir>] [--json]
```
打印工具链版本、MoonBit 版本、支持的 target、离线标志；给出 `<unit>` 时附该 unit 的 manifest 摘要
（读 `<unit目录>/manifest.json` 并经 `parse_manifest` 校验；文件缺失 → `Io` 3；unit/格式不符 → `InvalidFormat` 4）。
> 实现状态（2026-12-25，ADR-0012 / CS-31）：`moon`/`mbt_any`/`node` 为运行时探测值；`offline` 读 `MBT_ANY_OFFLINE`（默认 true）；`--json` 按 CS-10 输出（W140 / CS-145：顶层增加 `schema: "moonbit-anything/info@1"`，ADR-0017）；`manifest` 无 `<unit>` 时为 `null`，有 `<unit>` 时为 `{unit, targets}`；`targets_supported` 为 `["js","native"]`（wasm-gc 按 PM-02 为 N）；**W47 / CS-59**：无 `<unit>` 时传 `--dir`/`--root` → `Usage` 2（不静默忽略）。**W107 / CS-112**：摘要扩展为 `{unit, targets, recordings, watch_files, nondeterministic}` 并按需附加 `port`/`port_target`/`updated_at`/`created_at`/`bridge`/`input_source`。

| 规则 | 内容 |
| --- | --- |
| CS-10 | `info --json` 最小字段集：`{ "moon": "...", "mbt_any": "...", "node": "...", "targets_supported": ["js","native"], "manifest": { "unit": "...", "targets": [...] } \| null, "offline": true\|false }`；`targets_supported` 以 `platform-matrix.md` 为准（PM-02/PM-05：wasm-gc 当前为 **N**，不得声明；`node`/`offline` 字段按 BR-17/CS-31 新增，向后兼容只增不改）；**W140 / CS-145**（ADR-0017）：顶层新增 `schema: "moonbit-anything/info@1"`（只增不改，字段顺序在首位） |
| CS-31 | `info [<unit>] [--dir <dir>] [--root <dir>] [--json]`：给出 `<unit>` 时读该 unit 目录的 `manifest.json` 并以 `{unit, targets}` 作为 `manifest` 摘要（缺失 → `Io` 3，校验失败 → `InvalidFormat` 4）；未给出 → `manifest=null`；`offline` 读 `MBT_ANY_OFFLINE`（缺省 true；`0`/`false`/`no`/`off`（忽略大小写与空白）→ false）；人读输出行包含 `offline=` 并在给出 unit 时追加 `manifest: <json>`；**W47 / CS-59**：无 `<unit>` 时传 `--dir`/`--root` → `Usage`（2，消息含「--dir/--root 仅与 info <unit> 同用」），不再静默无效；**W107 / CS-112**：摘要扩展为 `{unit, targets, recordings, watch_files, nondeterministic}` 并按需附加 `port`/`port_target`/`updated_at`/`created_at`/`bridge`/`input_source` |

## 3. 明确保留（v0.2+，v0.1 调用返回退出码 2 并提示"未实现"）

（当前无保留命令；`go` 已在 §2 实现（W221 / CS-210），§3.1 其余能力族亦已实现。）

> 说明：`fuzz` 已在 §2 实现（计划生成 + 内建 `replay --plan` 执行链路），`contract` 已在 §2 实现（CT-01…CT-07），不再属于保留项；`bench` 已在 §2 实现（CS-47，回放耗时对比，W35），不再属于保留项；`obligations` 已在 §2 实现（W185 / CS-192），不再属于保留项；`prove` 已在 §2 实现（W187 / CS-193 / ADR-0019），不再属于保留项；`setup` 已在 §2 实现（W188 / CS-194），不再属于保留项；`app replay` 已在 §2 实现（W210 / CS-199 / CS-198，ADR-0020）；`app record` 已在 §2 实现（W217 / CS-206 / CS-205，ADR-0020）；`go` 已在 §2 实现（W221 / CS-210），保留命令清零。

### 3.1 预留能力族规格草案（v0.2+；`obligations`/`prove`/`setup`/`app replay`/`app record`/`go` 全部已实现，见 §2；W181 / CS-186…CS-188）

对齐 rust-anything 的"全项目转换"能力（`setup` / `go` / 整应用 / 义务→证明链），记录**预留命令的实现前契约**：本节各能力族已全部实现（见 §2），保留为实现前契约的设计记录；解除保留的流程为“先在本节落实现规格（输入/输出/退出码/`not_proven` 口径/依赖 ADR）并移出 §3 列表，再改代码与测试”（CS-186）。接口草案与扩展纪律见 `docs/02-architecture/extending.md` §7；`prove` 的构建证据归属与 `proof@1` 的 `build` 字段见 ADR-0019。

| 命令 / 子命令 | 计划形态（草案） | 输入 | 输出 | 退出码（草案） | 前置依赖 |
| --- | --- | --- | --- | --- | --- |
| `go` | 编排入口：按 `record →（可选 bridge）→ gate` 顺序调用既有子命令，任一步非零即停并原样透传退出码；最终裁决只能来自 `gate`，**禁止自造 pass** | unit、入口、各步透传选项 | 各步摘要 + 最终 `verdict`/`not_proven`（`report@1` 或分组口径） | 透传首个失败步骤的退出码（0/1/2/3/4） | 现有 25 个子命令作为积木、`gate` 证据口径、ADR-0009/ADR-0010；W220 / CS-209 落 `go` 实现前规格；W221 / CS-210 实现 `go` |
| `app record` / `app replay` | 整应用录制与回放：多入口/多进程/多文件的会话级录制，复用 `recording.jsonl`/`observed.jsonl` 与 `harness` 回放器；会话级元数据走 RF 扩展 | 应用入口清单/端口/环境；回放入口或端口 | 会话录制目录 + 观测文件（schema 另立 `@1`） | 0 成功；1 分歧（回放比较）；2 Usage；3 Io/Toolchain；4 InvalidFormat | ADR-0020（session@1 + 动作 `entry` 字段；复用 harness/`proc_capture`；不做系统调用追踪/GUI/远程）、DR 扩展、ADR-0018 平台策略；W209 / CS-198 已落 `app replay` 实现前规格、W210 / CS-199 已实现 `app replay`；W211 / CS-200 CI 步骤固化；W216 / CS-205 落 `app record` 实现前规格；W217 / CS-206 实现 `app record` |

| 规则 | 内容 |
| --- | --- |
| CS-186 | 保留命令当前契约与解除条件：`go`/`app *` 调用必须返回 `Usage`（2）且 stderr 含"未实现的子命令"与命令名（由 `is_reserved_command` 识别，区别于拼写错误的"未知子命令"）；不得写文件、不得启动子进程、不得发起网络；解除保留必须"先规格后代码"——先在 `cli-surface.md` §3.1 落实现规格（输入/输出/退出码/`not_proven` 口径/依赖 ADR）并把该命令移出 §3 保留列表，再改代码与测试；W221 / CS-210 起保留命令清零（`is_reserved_command` 与相应分支保留为未来预留，不再有实际保留命令） |
| CS-187 | `obligations` 口径（W185 / CS-192 实现）：每条义务含 `id`/`surface`/`status`/`evidence`；`status` 封闭集为 `proven`/`unproven`/`excluded`；`proven` 必须能回指真实 `case_id` 或证据文件（同 CS-08 精神），无证据一律 `unproven`；只读取 unit 目录内已有产物（manifest/录制/observed/fuzz/contract/known-diffs），不对原程序/端口执行构建或回放、不发网络；`--json` schema 为 `moonbit-anything/obligations@1`（只增不改） |
| CS-188 | `prove` 口径（W187 / CS-193 实现；ADR-0019）：`prove <unit> [--dir <dir>] [--root <dir>] [--target <js\|native>] [--port <port-dir>] [--strict] [--float-tolerance <n>] [--accept-known-diffs <n>] [--report <path>] [--json]`；声明端口包（`--port`/`manifest.port`）时复用 `gate_build_test`（`moon build --release` + `moon test`）作为 `build` 义务，未声明端口包固定 `not_proven`「端口构建/测试：未执行…」；不隐式回放端口程序、不发网络；`verdict=proven` 仅当契约已签名且校验通过、评估非 `fail`/`error`、`obligations` 无 `unproven`（含 `build`）且构建测试通过；否则 `not_proven`（硬失败/构建失败 `fail`）并在 `not_proven[]` 逐条列缺口；`proof@1` 在草案字段上增 `build:{checked,ok,target,detail?}`；退出码 0=`proven`、1=`not_proven`/`fail`、2=Usage、3=Io/Toolchain、4=InvalidFormat |

## 4. 环境变量

| 变量 | 作用 |
| --- | --- |
| `MBT_ANY_ROOT` | 等价 `--root` |
| `MBT_ANY_NO_COLOR` | 等价 `--no-color`（保留开关；当前不输出 ANSI 彩色） |
| `MBT_ANY_OFFLINE` | 离线标志（默认 true；`0`/`false`/`no`/`off` → false），写入 `info --json` 的 `offline`（CS-31）；工具本体不发起网络请求 |
| `MBT_ANY_MOON_VERSION` | 覆盖探测到的 `moon` 版本（ADR-0012；只影响报告/工具链元数据，不影响判定） |
| `MOON_HOME` | 透传给 `moon`，用于 native 构建 |

## 5. `--json` 输出契约（v1）

```json
{
  "schema": "moonbit-anything/report@1",
  "unit": "my-node-cli",
  "target": "js",
  "verdict": "pass|fail|error",
  "counts": { "cases": 120, "matched": 118, "diff": 2, "skipped": 0, "fallback": 0 },
  "loosened": ["time"],
  "not_proven": ["错误分支未覆盖 (0/6)", "并发顺序未验证"],
  "skipped_reasons": [],
  "diffs": [
    { "case_id": "c0007", "kind": "body-field", "fallback": false,
      "fields": [
        { "path": "$.title", "expected": "\"a\"", "actual": "\"b\"" }
      ] }
  ],
  "warnings": [
    { "code": "suspected-hardcode", "count": 3, "literals": ["alpha-value-1", "beta-value-2", "gamma-value-3"] }
  ],
  "toolchain": { "moon": "0.x.y", "mbt_any": "0.1.0" }
}
```

`diff/gate --target all` 时改为分组结构（VR-29 / CS-83）：

```json
{ "schema": "moonbit-anything/report@1", "unit": "my-node-cli",
  "verdict": "fail",
  "targets": { "js": { "…": "单 target 报告对象" }, "native": { "…": "同上" } } }
```

其他 `--json` schema 索引（W139 / CS-144；字段以对应命令小节与规格为准）：

| schema | 产出 | 关键字段 / 备注 |
| --- | --- | --- |
| `moonbit-anything/obligations@1` | `obligations --json` | `{schema,unit,target,observed,summary{proven,unproven,excluded},obligations[{id,surface,status,evidence}]}`（CS-187 / CS-192） |
| `moonbit-anything/proof@1` | `prove --json` / `--report` | `{schema,unit,target,verdict,not_proven,obligations{proven,unproven,excluded},build{checked,ok,target,detail?},evidence_refs,toolchain}`（CS-188 / CS-193） |
| `moonbit-anything/setup@1` | `setup --json` | `{schema,unit,dir,target,entry,files}`（CS-194） |
| `moonbit-anything/coverage@1` | `coverage` / `confidence` | `{unit,target,observed,error_branches,dimensions,surfaces,evidence,fuzz}`；`confidence` 叠加 `verdict`/`not_proven`（CS-09） |
| `moonbit-anything/next@1` | `next --json` | `{unit,target,verdict,fuzz,steps:[{id,reason,command}]}`（CS-39） |
| `moonbit-anything/drift@1` | `drift --json` | `{unit,target,cases,drifted,drifted_cases}`（CS-40） |
| `moonbit-anything/mutation@1` | `mutate --json` | `{unit,target,baseline_ok,cases,mutants,killed,survived,survived_mutants}`（CS-41） |
| `moonbit-anything/bench@1` | `bench --json` | `{unit,target,cases,repeat,matched,original,port,ratio}`（CS-47） |
| `moonbit-anything/fuzz@1` | `fuzz --json`（执行模式）/ `fuzz.json` 文件 | `{schema,unit,target,cases,mismatches,status}`（CS-29 / CS-129） |
| `moonbit-anything/reduction@1` | `reduce --json` / `--out` 文件 | `{schema,unit,source,reduced,diverges,confirmed,evaluations,budget,budget_exhausted,steps}`；http/stateful 各自形状（RD-T03 / CS-131） |
| `moonbit-anything/replay@1` | `replay --json` | `{schema,wrote,out}`（CS-135） |
| `moonbit-anything/bridge@1` | `bridge --json` | `{schema,unit,target,source,out,files,untyped,manifest_updated}`（CS-136） |
| `moonbit-anything/record@1` | `record --json` | `{schema,unit,target,mode,actions,recording,manifest,contract}`（CS-137） |
| `moonbit-anything/contract-report@1` | `contract --json`（成功路径） | `{schema,unit,mode,ok,files,mismatches}`；失败走 ER-15 错误对象（CS-92 / CS-140） |
| `moonbit-anything/scan@1` | `scan --json` | `{schema,unit,total,ok,findings}`（CS-91） |
| `moonbit-anything/doctor@1` | `doctor --json` | `{schema,version,targets_supported,offline,checks}`（CS-48） |
| `moonbit-anything/inputs@1` | `inputs --json` | `{schema,unit,items,out}`（CS-43） |
| `moonbit-anything/selftest@1` | `selftest --json` | `{schema,all_green,results}`（CS-93） |
| `moonbit-anything/diagnostics@1` | `diff`/`gate`/`drift --diagnose` 写入 `<unit>/diagnostics.json` | `{schema,unit,target,manifest,counts,toolchain,moon_version_all,platform{os,arch},recent_cases,env}`（CS-158；W155 / CS-160 错误退出也写，counts 全 0、recent_cases 空；W159 / CS-164 含 `drift`；W160 / CS-165 含 `confidence`/`next`） |
| `moonbit-anything/trace@1` | `trace --json` | `{schema,root,tests,rules,traceability,docs}`（CS-27） |
| `moonbit-anything/info@1` | `info --json` | `{schema,moon,mbt_any,node,targets_supported,manifest,offline}`（CS-10 / CS-145；ADR-0017） |
| `report@1`（错误形态） | 任意声明 `--json` 的命令失败 | `verdict=error` + `error:{code,message,context?}`（ER-15） |

文件格式 schema（非 CLI stdout）：`recording@1`、`manifest@1`、`contract@1`、`input-set@1`、`bridge-ir@1`，见 `03-spec/` 对应规格。

| 规则 | 内容 |
| --- | --- |
| CS-01 | `loosened` 由归一化管线产出（VR-02），空数组表示未放宽任何步骤 |
| CS-02 | `skipped_reasons[]` 元素为 `{case_id, reason}`，与 VR-28 三种原因一一对应 |
| CS-03 | `diffs[].fallback` 省略等价于 `false`；仅回退到原程序的用例置 `true`（VR-17） |
| CS-04 | 单 target 与多 target 两种形态不得混用：有 `targets` 时不得有 `target`，反之亦然 |
| CS-05 | 计数恒等式 `cases = matched + diff + skipped`（VR-31），违反即 `verdict=error` |
| CS-06 | 字段变更需走 ADR；新增字段必须向后兼容（只增不改） |
| CS-11 | `counts.diff` 是**用例数**（同一用例多 kind 只计 1），`diffs[]` 是**差异条目**（可多对 1）；两者不要求相等 |
| CS-12 | `diffs[].loc` 为**可选**对象 `{ "line": <1-based>, "column": <1-based, UTF-16 code unit> }`（IP-08 解禁）：凡 expected/actual **均可解码为 JSON 字符串**的字段差异（`$.stdout`/`$.stderr`、`body-field`、`http-header` 的字符串值等）都计算**首个差异位置**（按解码后文本；一方是另一方前缀时取较短者末尾位置）；非字符串值（数字/布尔/对象/数组/哨兵/`<absent>`）不产出 loc（缺失即未定位，不得伪造）；人读明细同步追加 `loc=行:列` |
| CS-13 | `skipped` 的来源：`diff`/`gate` 从 `known-diffs.jsonl` 中标记 `skip` 的条目读取，并传给 `evaluate`；被跳过的用例不得再计入 `diff`（否则同一用例既 skip 又 diff） |
| CS-16 | `warnings[]` 为可复核证据：每项含 `code`（`suspected-hardcode`/`exemption-ratio`/`nondeterministic-mismatch`）、`count`（**命中的不同字面量个数**，与 `literals[]` 等长）、`literals[]`；出现 `suspected-hardcode` 时 `verdict` 必须为 `fail` 且 `not_proven` 追加"疑似硬编码"一行。**实现状态（W44 / CS-56）**：CLI `diff`/`gate`/`confidence`/`next` 已接入端口源码扫描（`--replay` JS 入口或 `manifest.port`/`--port` 端口包 `.mbt`，排除测试文件；js 后端仅 JS 入口），命中 ≥3 个字面量 → `suspected-hardcode` + `not_proven` + `verdict=fail` |
| CS-15 | `--accept-known-diffs N` 必须由用户显式提供且 `N` 等于 `known-diffs.jsonl` 中的豁免条目数；未提供时（N=0）若存在豁免条目，`gate` 直接失败并报告两者数字（VR-10 的入口层强制） |
| CS-17 | 选项面 fail-fast（ADR-0011）：每个子命令只接受其已实现选项白名单（见各命令小节与实现中的 `validate_flags`）；未知选项、未接线选项与 v0.2+ 保留命令一律 `Usage`（退出码 2），消息必须包含选项名；不得静默忽略 |
| CS-18 | `--help` / `-h` 与 `help` 子命令：打印用法到 stdout 并以 0 退出；对所有子命令生效（包括未知选项旁），且不受 CS-17 限制；不得写 stderr；用法应列出全部子命令与退出码 |
| CS-19 | `--max-report <n>`（仅 diff；默认 50；正整数，否则 `Usage` 2）：report@1 的 `diffs[]` 截断到 n 条（gate 固定用默认 50）；`counts` 仍为真实计数；发生截断时在报告新增 `truncated: {shown, total}`（只增不改，兼容 report@1）；人读差异明细同样按 n 条用例上限展示，超出时打印省略条数提示 |
| CS-20 | `--replay <entry>`（IP-06 / ADR-0010）：先由内建回放器把录制动作打到端口上生成本次 `observed`（**不写盘**，用 `FileSystem.with_override` 覆盖给判定），再走正常 diff/gate；js/cjs/mjs 入口经 `node` 运行，其余入口直接执行；**支持两类录制**：① one-shot `call` 逐条子进程（DR-04…DR-12，含 1 MiB 截断）；② stateful `ctor`/`method` 同一端口的 JSON 行协议（DR-20…DR-24，超时→本动作 `timeout` + 后续 `not-executed`，非法响应→`bad-response` 并继续，端口早退→`{"err":"port-exited"}`）；仅 native 后端可用（js 后端报 Toolchain 错误） |
| CS-21 | `replay` 子命令（IP-06 / ADR-0010）：`replay <recording.jsonl> --entry <path> --out <observed.jsonl> [--plan <input-set.json>] [--timeout ms]`；缺 `<recording>`/`--entry`/`--out` 或 `--timeout` 非正整数一律 `Usage`（2）；`--plan` 的 `id` 必须满足 RF-10（`c` + ≥4 位数字），否则 `InvalidFormat`（4）；输出遵循 DR-01…DR-25，写盘走 `.tmp` + rename（DR-13）；仅 native 后端可用（js 报 `Toolchain` 3） |
| CS-22 | `gate --target`（IP-09 / VR-29 / MF-11）：取值 `js`/`native`/`all`（`wasm-gc`、其它值 → `Usage` 2）；`--target T` 只读 `manifest.recordings[T]` 的录制（header target 必须等于 T，否则 `InvalidFormat` 4；T 不在 `manifest.targets` → `InvalidFormat` 4 并提示先 `record --target T`），观测文件优先 `observed.<T>.jsonl`、否则 `observed.jsonl`；`--target all` 遍历 `manifest.targets`（空 → `Usage` 2）：`--json` 输出 `{schema, unit, verdict, targets: {T: <单 target 报告>}}`（CS-04：不得混用顶层 `target`），顶层 `verdict` 取最差（error>fail>pass），退出码按最差 verdict；人读按 target 分组（每组首行仍为 `not_proven` 摘要，摘要行带 `target=<T>` 前缀）；`--target all` 与 `--replay`、投影选项（`--report-junit` 等）互斥 → `Usage` 2；`--report <path>` 写分组 JSON；**W54**：`--target all` 逐 target 读 `manifest.recordings[T]`，不要求存在默认 `recording.jsonl`（CI 回归步骤 `gate --target all uses manifest recordings`） |
| CS-23 | `gate --port <dir>` / manifest `port`（IP-19 / VR-35）：端口包目录声明 `--port` > `manifest.port`（空白视为未声明）；声明后在该目录执行 `moon build --target T --release` → `moon test --target T`（T 取 `manifest.port_target`，缺省为评估 target，见 CS-49；顺序固定，各超时 300s）；构建/测试失败 → `kind=build` 差异（`$.build`：expected=ok、actual=首条错误/摘要）且 `verdict=fail`；`moon` 不可启动/超时 → `Toolchain`（3；`--json` 的 `error.context.command` 为对应 moon 命令）；未声明 → 不执行构建/测试且 `not_proven` 追加「端口构建/测试：未执行（未声明端口包；--port <dir> 或 manifest.port 可声明）」；`--port` 仅 gate 接受（其他子命令 → Usage 2） |
| CS-24 | `contract <unit> [--dir|--root] [--write]` 与 gate 完整性校验（IP-11 / CT-01…CT-07）：`record` 自动写 `contract.json`；`contract` 校验（无 `--write`）一致 exit 0、不匹配 → `Contract`（4，`contract-mismatch`）、缺 `contract.json` → `NotFound`（2）；`--write` 重算覆盖；gate 存在 `contract.json` 时必须校验通过（否则 exit 4，消息指明文件与期望/实际 sha256；`--accept-known-diffs` 不能绕过，只能 `contract --write` 或重新 `record`），缺失时 `not_proven` 追加「录制完整性：未签名（缺少 contract.json；contract --write 可生成）」；`observed.jsonl` 不纳入指纹；**W42 / CS-54**：`contract.files` 为空或实际存在未列入契约的受保护文件 → `Contract`（4，消息说明） |
| CS-25 | 人读差异上下文（IP-08）：对 `$.stdout` / `$.stderr` / `$.body`（可解码为字符串的文本差异）在 `path=… loc=…` 行之后追加 unified 风格上下文块（`@@ -a,b +c,d @@` + `-`/`+`/` ` 行；基于 `core/diff` 的 Myers，`context=2` 行，最多 3 个差异块，超出追加 `… 省略 N 个差异块`；行切分后相同而文本不同（如仅末尾换行）退化为转义单行 `-`/`+`）；上下文行与 `expected=`/`actual=` 均截断到 120 字符并加 `…`；**报告 JSON 不加 context 字段**（保持紧凑，JSON 消费者用 `fields[]` + `loc`） |
| CS-26 | `reduce <unit> --original <entry> --port <entry> --out <reduction.json> [--per-input N] [--budget N]`（IP-12 / RD-01…RD-07）：从 fuzz 计划取首个两侧分歧项，确定性归约（argv 删除→argv 文本 ddmin→stdin ddmin→独立确认），输出 `reduction@1`（source/reduced/diverges/confirmed/evaluations/budget/budget_exhausted/steps）；`--budget` 默认 50 且须正整数（否则 Usage 2）；无分歧时 `diverges=false` 仍 exit 0；仅 native 后端（js 报 Toolchain 3）；短参错误 exit 2 |
| CS-27 | `trace [--root <dir>] [--json] [--check]`（IP-15）：静态统计规则定义（文档表格首格）/测试函数数（`_test.mbt` 的 `test "` 行），对照 traceability 报告 untraced/dangling；文档清单自检（`missing_from_index`/`missing_status`/`index_dangling_links`）；`--check` 在悬空规则、悬空测试文件或任一文档清单问题时 exit 1；仅 native 后端（js 报 Toolchain 3） |
| CS-29 | `fuzz --original <entry> --port <entry>`（IP-18 / W34）：两选项必须成对（否则 `Usage` 2）；执行计划后写 `<dir>/fuzz.json` 与 `<dir>/fuzz.<target>.json`（同内容；`moonbit-anything/fuzz@1`：schema/unit/target/cases/mismatches/status；`status` 由 mismatches 唯一决定，不一致即 `InvalidFormat` 4）；退出码 0（分歧由 status 反映）；仅 native（js 报 `Toolchain` 3）；`coverage`/`confidence` 读取该文件（缺失 → 未跑；非法 → `InvalidFormat` 4）；`confidence` 将 mismatches>0 判 `verdict=fail`；`fuzz.json` 存在时纳入 `contract.json` 指纹（record / contract --write / gate 校验）；`gate` 也读取 `fuzz.json`：mismatches>0 → `verdict=fail`（退出 1），`not_proven` 第四维写实况（已运行 N 条，无/发现 M 处不一致）；
`fuzz.json` 的 `target` 只作用于同 target 的评估（不同 target → 视为未跑；`target` 未指定的旧构造兼容任意 target） |
| CS-30 | 声明选项收口（2026-12-25）：`record --pin-clock <iso8601>`（缺省 `2026-01-01T00:00:00Z`；须 `YYYY-MM-DDTHH:MM:SS[.fff](Z\|±HH:MM)`，非法 → Usage 2；写入 `pins.clock`）；`selftest --only <tactic>`（封闭集见 selftest 节，未知 → Usage 2）；`bridge --lang js`（缺省 js，其它 → Usage 2）与 `bridge --target <js\|native>`（缺省 js，wasm-gc/其它 → Usage 2，写入 `moon.mod` 的 `preferred_target`） |
| CS-28 | `record --http-proxy`（IP-13 / RF-39…RF-44）：仅 native 后端（js 报 `Toolchain` 3）；启动 `127.0.0.1` 临时端口显式 HTTP 代理并以 `HTTP_PROXY`/`http_proxy`（清空 `NO_PROXY`）运行 `--entry` 程序；只支持 `http://`，`CONNECT`/`https://` 回 501 并令采集失败（`Toolchain` 3，不做 MITM）；子进程非 0 退出或超时（30s）→ `Toolchain` 3；未捕获到任何往返 → 失败且不写产物；录制中 loopback 端口写 `$PORT`；`--save-cases` 与 `--synthetic` 必须成对（否则 `Usage` 2，RF-20）；`--target` 仅在此模式生效（缺省 `js`；`wasm-gc`/其它 → `Usage` 2） |
| CS-14 | `--allow-fallback` 的语义：默认任何回退到原程序的用例都使 `verdict=fail`；开启后这些用例计入 `counts.fallback` 并从裁决中剔除，但**必须**在 `not_proven` 里追加"存在 N 条回退"。**W42 / CS-53 修订**：v0.1 无 fallback 数据源，选项未接线 → 从 diff/gate/confidence 白名单移除，传入即 `Usage` 2；pipeline 层参数与 selftest 保留 |
| CS-32 | `record --inputs <input-set.json>`（输入集驱动录制，RF-32 / RF-51）：读入 `input-set@1`（schema/unit/items 非空校验；unit 必须等于命令给出的 unit；`items[].id` 须为 `i`/`c` + ≥4 位数字；支持全 `kind=argv`、全 `kind=stateful`（W37）或全 `kind=http`（W117 / CS-122：method/url 非空、headers 对象、body 字符串或 `{"b64"}`；HTTP 计划回放保留 `input`（W127 / CS-132 起计划驱动 observed 自带；`merge_http_plan_inputs` 幂等兼容），再走 `record_from_observed` 生成 `t=http` 录制），混用或未知 kind → `InvalidFormat` 4）→ 按 items 顺序把 id 重编号为 `c0001…` 生成内建回放器 plan，以合成 header（unit/target/entry/pins.clock）调用 `@harness.replay_plan_native` 驱动 `--entry` 产出 observed（`--observed` 为**输出路径**），再走 `record_from_observed` 生成 recording/manifest/contract；`--target <js\|native>`（缺省 js；wasm-gc/其它 → Usage 2）、`--pin-clock` 生效；与 `--http-proxy` 互斥（→ Usage 2）；`--save-cases`/`--synthetic` 不接受（→ Usage 2）；仅 native 后端（js 报 Toolchain 3） |
| CS-33 | HTTP 录制回放（IP-20，DR-26…DR-30）：`replay` / `diff --replay` / `gate --replay` 遇 `t=http` 录制时，以环境变量 `PORT` 启动 `--entry` 作为 `127.0.0.1` 上的 HTTP 端口服务（空闲端口，就绪探测 ≤ `--timeout`；提前退出 → `port-exited`，未就绪 → `ready-timeout`，启动失败 → `spawn-failed`）；逐条重放录制请求（仅 `http://127.0.0.1:$PORT`/`localhost:$PORT` 可改写，其余 → `unreplayable-url`；请求体为哈希形态 → `unreplayable-body`；单条超时 → `timeout`；请求异常 → `request-failed`）；observed 的 `expect{status,headers,body}` 与录制形态镜像（哈希/明文/b64）；混合动作 → `InvalidFormat` 4；仅 native（js 报 `Toolchain` 3）；响应不符的假端口 → diff/gate 必报 `http-status` / `http-header` / `body-field` 差异（易变头按 RF-19 归一不误报；CI 反例） |
| CS-34 | `record --from-tests` 已撤回（ADR-0014）：不在任何子命令白名单内，传入即 `Usage` 2 且 stderr 含选项名（CS-17）；输入集唯一入口为 `input-set@1` + `record --inputs`（CS-32）；工具不解析语言内测试源码 |
| CS-35 | `fuzz` / `reduce` 的录制类型校验：`fuzz` 支持 `call` / `http` / `stateful`（`ctor`/`method`，RF-48/RF-49）；`reduce` 支持 `call` / `http` / `stateful`（RD-08…RD-15）；同一录制混用类别（call/http/stateful）或未知 `t` → `InvalidFormat` 4 且不写 plan/reduction（不静默生成无意义变体；RF-45） |
| CS-37 | HTTP 输入变异与计划回放（IP-21 / RF-46 / RF-47 / DR-31）：`fuzz` 对 `t=http` 录制生成 `kind=http` 计划项（`method`/`url`/`headers`/`body` + `from`/`variant`，id 用 `c9xxx` 号段，配方确定性：0 体加 `x`、1 删末字符、2 URL 加 `/__fuzz__`、3 改 `OPTIONS` 且体置空）；`replay --plan` / `fuzz --original/--port` 以 `PORT` 启动端口服务逐项重放并比对（错误码同 DR-27/DR-28）；计划必须全为 `kind=http`（混入 argv → `InvalidFormat` 4）；`reduce` 支持 HTTP 计划（RD-08…RD-11 / CS-38） |
| CS-38 | HTTP 计划归约（IP-22 / RD-08…RD-11）：`reduce` 遇 `kind=http` 计划时从首个分歧项取请求（`method`/`url`/`headers`/`body`），按「body 码点 ddmin → 丢弃 headers → 去 `/__fuzz__` 后缀 → 方法还原为录制原请求 → 独立确认」简化并写出 `reduction@1`（顶层 `kind:"http"`，`source`/`reduced`/`steps[].candidate` 为请求对象）；预算/退出码/写盘同 RD-07；仅 native |
| CS-44 | stateful 输入变异与计划回放（IP-29 / RF-48…RF-50 / DR-32）：`fuzz` 对 `ctor`/`method` 录制按 RF-49 配方生成 `kind=stateful` 计划项（id `c9xxx`、`from`/`variant` 透传）；`replay --plan` / `fuzz --original/--port` 以单端口 JSON 行协议（DR-20…DR-24）逐项执行，observed 行复用 `{t,id,input,expect}`；两侧比对 `diff_recordings(validate_handles=false)`（失败 ctor 的 `{"err":...}` 合法）；计划必须全为 `kind=stateful`（混入其它 kind → `InvalidFormat` 4）；`reduce` 支持 stateful 计划（CS-45 / RD-12…RD-15）；仅 native |
| CS-45 | stateful 计划归约（IP-30 / RD-12…RD-15）：`reduce` 遇 `kind=stateful` 计划时按「贪心删除状态项（保留仍分歧的最小子集）→ 项 args 末尾删除 / 字符串置空 → 独立确认」简化并写出 `reduction@1`（顶层 `kind:"stateful"`，`source`/`reduced`/`steps[].candidate` 为 `{"items":[{op,class|handle+method,args}]}`）；候选计划重新编号 `c9990…`；无分歧 → `diverges=false`/`confirmed=false`；预算/退出码/写盘同 RD-07；仅 native |
| CS-46 | fuzz 证据按 target 分文件（IP-34 / W34）：`fuzz` 执行同时写 `fuzz.<target>.json`（与 legacy `fuzz.json` 同内容）；读取（`gate`/`coverage`/`confidence`/`next`）优先目标级文件（`target` 与文件名不一致 → `InvalidFormat` 4），缺失才回退 legacy `fuzz.json` 且要求其 `target` 等同评估 target（不同 → 视为未跑）；`contract`/`record` 签名纳入存在的 `fuzz.<target>.json` 与 `fuzz.json`；`fuzz@1` 文件形状不变 |
| CS-47 | `bench <unit> [--dir] [--root] --original <entry> --port <entry> [--repeat N] [--json]`（IP-35）：两侧各回放 N 次（默认 3，1..100），输出 `bench@1`（`original`/`port` 的 `runs_ms`/`min_ms`/`median_ms`、`ratio`、`matched`）；缺 `--original`/`--port` 或非法 `--repeat` → `Usage` 2；退出码恒 0（仅观测提示，不参与 verdict）；仅 native（js 报 `Toolchain` 3） |
| CS-48 | `doctor [--json]`（IP-36）：环境自检——`moon`（必需，空/`unknown` 失败）、`node`（可选）、`targets`（js,native）、`env`（识别到的 MBT_ANY_*/NO_COLOR）、`cwd`（必需）；`--json` 输出 `doctor@1`（`{schema, version, targets_supported, offline, checks:[{name,required,ok,detail}]}`）；必需项全过 exit 0，否则 1；白名单仅 `json`；js/native 均可用 |
| CS-49 | 端口构建 target 声明（W38 / MF-18）：`manifest.port_target` ∈ {`js`,`native`}（其它值或非字符串 → `InvalidFormat` 4；空白视为未声明）；声明后 `gate` 在端口包目录以该 target 执行 `moon build --target T --release` → `moon test --target T`（`--target all` 的每个 target 均用它）；未声明时 T = 本次评估 target；T ≠ 评估 target 时 `not_proven` 追加「端口构建/测试：在 target=<T> 上执行（manifest.port_target）；未在裁决 target=<评估 target> 上构建/测试端口包」（不把另一 target 的构建/测试当作评估 target 的证据）；`--port` 仍只覆盖端口包目录，不影响 `port_target` |
| CS-50 | 路径占位符闭环（W39 / VR-01 第 5 步 / VR-02 / VR-03 / RF-21）：CLI 从环境推导路径根（home：`HOME` 优先、回退 `USERPROFILE`；tmp：`TMPDIR`/`TMP`/`TEMP`；root：当前工作目录）并注入全部比较与 `record`；`record`（含 `--inputs`/`--http-proxy`）把 `expect` 字符串与 `entry.path` 中命中根的子串替换为 `$HOME`/`$ROOT`/`$TMP`（长根优先），W68 / CS-73 起 `input.cwd` 也替换并可由内建回放还原（其余 input 字段不替换）；比较期（`diff`/`gate`/`next`/`confidence`/`coverage`/`drift`/`mutate`/`fuzz`/`bench`）把真实根与占位符归一到 `<home>`/`<root>`/`<tmp>`，对 stdout/stderr 与 JSON 字符串叶子（files/body 等）生效；`--strict` 仅保留第 5 步；发生路径引用时报告 `loosened` 增 `paths`；W94 / CS-99：`input.argv` 字符串元素与 `input.env` 值的占位符也替换/还原；W176 / CS-181：`input.stdin` 同样替换/还原；W96 / CS-101：`expect` 字符串与 `entry.path` 的占位符替换改用 `placeholder_path_with`（Windows 根分隔符/大小写变体） |
| CS-51 | 内存/耗时数字归一（W40 / VR-01 第 7 步 / VR-02 / RF-09）：声明 `nondeterministic` 维度 `elapsed` 时非 strict 比较把 `<数字>[空格]ms`（单位大小写不敏感、前后有词边界）归一为 `<ms>`；声明 `memory` 时把 `<数字>[空格]mb` 归一为 `<mb>`；作用于 stdout/stderr 与 JSON 字符串叶子；`--strict` 关闭第 7 步不归一；命中时 `loosened` 记 `elapsed`/`memory`（未声明或未命中不登记）；单位仅 `ms`/`mb`（`s`/`kb`/`gb` 等未实现）；可通过编辑录制 header 的 `nondeterministic`（并 `contract --write` 重签）启用，或用 `record --nondeterministic` 声明（CS-52） |
| CS-52 | 非确定维度声明闭环（W41 / RF-52 / MF-13）：`record --nondeterministic <csv>` 解析封闭集维度（去重、规范顺序 `time,elapsed,memory,unicode-normalization`；空条目/未知 → `Usage` 2），写入录制 header 与 manifest 的 `nondeterministic`；manifest 解析该字段（缺失 → 空数组，非法类型 → 4）；`diff`/`gate`/`next`/`confidence` 评估时比对 manifest 与录制 header 的维度集合，不一致以录制为准并在 `warnings[]` 增 `nondeterministic-mismatch` + `not_proven` 行（不阻断 verdict）；其余子命令不接受该选项。**W42 / CS-53 修订**：曾移除未实现的 `unicode-normalization`；**W227 / CS-214**：`unicode-normalization` 已实现并重新纳入封闭集（规范顺序 `time,elapsed,memory,unicode-normalization`） |
| CS-53 | 反假绿 CLI 加固（W42 审计）：`selftest` 全量模式错误不再吞成空结果（错误 → 引擎退出码；结果为空 → 4），CI 断言 8 行输出且含 `tamper-record: rejected`（W83 / CS-88 起；原 7 行）；`--accept-known-diffs` 只接受非负十进制整数（`0x1`/`abc`/空 → `Usage` 2，不静默按 0）；`--allow-fallback` 因无数据源从未接线 → 白名单移除（传入 → `Usage` 2，CS-14/VR-17）；`--nondeterministic` 当时拒未实现维度 `unicode-normalization`（`Usage` 2，CS-52；W227 / CS-214 已实现，不再拒绝）；CI 修复 `set +e` 泄漏与 doctor `ok` 空断言 |
| CS-54 | 诚实披露与契约加固（W42 审计）：`--strict` 下未放行的归一化步骤不登记 `loosened`（仅第 5 步 `paths` 可登记，VR-02/VR-03）；`contract.json` 的 `files` 为空或实际存在未列入契约的受保护文件（如事后新增 `known-diffs.jsonl`/fuzz 证据）→ `Contract`（4，消息说明），不再视为已签名（CT-03/CT-05）；`confidence` 的 `not_proven` 恒追加「端口构建/测试：未执行（confidence 不做构建/测试；需要构建证据请用 gate）」；`next` 读取 `known-diffs.jsonl` 按可见豁免数评估（不再因 `accepted_count=0` 退 4；只读咨询不要求 `--accept-known-diffs`） |
| CS-55 | W43 审计收尾小修：MF-11 实现——`manifest.toolchain.moon` 与当前工具链不一致时报告 `warnings[].code="toolchain-mismatch"` 并在 `not_proven` 追加说明（只告警，不阻断 verdict）；RF-33 读取容忍 UTF-8 BOM（录制 header/动作行、manifest、known-diffs、fuzz 报告）；RF-16 在 `record_from_observed` 按 `watch_files` 裁剪 `expect.files`（`dir/**`/`*`/精确匹配；未声明或未命中则移除 `files` 键；W55 起 CLI `record --watch-files <csv>` 可声明 watch_files（未提供且无既有 manifest 时为 []））；`.js/.mjs/.cjs` 入口判定大小写不敏感（`is_js_entry`）；`proc_capture` 写 stdin 临时文件失败时清理临时目录 |
| CS-56 | W44 审计收尾：① VR-19/CS-16 端口源码扫描接线（见 VR-19 注；CLI `diff`/`gate`/`confidence`/`next`）——命中 ≥3 个录制字面量时 `warnings[].code="suspected-hardcode"`（含 `literals[]`/`count`）且 `verdict=fail`；② `skip` 用例在 `judge` 前剔除（不再出现 `verdict=fail` 但 `diffs=[]`/`counts.diff=0` 的报告矛盾）；③ `write_text_file` 原子写（native `<path>.tmp`+rename，Windows 目标存在时先删再改名；js `writeFileSync`+`renameSync`；失败清理 `.tmp`，RV-10）；④ CI 新增 hardcode 检测步骤与 dead-port 超时放宽 |
| CS-57 | W45 审计收尾：① VR-06/07/08 实现——`expect.error` 按类别映射（`TypeError`↔`InvalidArgument`、`RangeError`↔`OutOfRange`、`SyntaxError`↔`ParseError`、其余→`External`；对象错误对 `type`/`name`/`category` 同样映射）比较，非 strict 忽略对象 `message`，`--strict` 比对首个断言片段（W49 实现）；② 非 `--replay` 的 `diff`/`gate` 在 `not_proven` 追加「观测来源：磁盘 observed.jsonl（未用 --replay 重新生成；observed 不在契约保护范围，CT-05）」；③ 健壮性：`record --http-proxy` 单连接处理上限 5s，回放收尾 `proc.cancel()` 后 `proc.wait()` 最多等 2s（防永久挂起）；④ CI：jobs `timeout-minutes`、`actions/setup-node@v4` (node 22)、缓存 key 含工具链版本且移除无效根 `moon.pkg` 模式、11 处 `! grep` 前补 `test -s` |
| CS-58 | W46 审计收尾：MF-05 `entry` 必填/对象校验、MF-10 `input_source` 形状与 tests 必填 spec 校验、MF-12 `bridge` 形状校验（文件存在性由 W48 / CS-60 补全）；`record` 重录时保留既有 manifest 的 `watch_files`/`port`/`port_target`（不静默丢失）；MF-02/MF-14/生命周期文档按实现诚实校正（紧凑单行、`updated_at` 未写、bridge 不写 manifest、known-diffs 不自动写）；CI 四个 `.exe` 回退后补 `test -x` |
| CS-59 | W47 审计收尾：① `info` 无 `<unit>` 时传 `--dir`/`--root` 改为 fail-fast（`Usage` 2，消息含「--dir/--root 仅与 info <unit> 同用」；此前静默无效）；② 示例外部测试 `examples/from-tests/node/external.test.mjs` 支持环境变量 `MBT_FROM_TESTS_SEED=<path>` 改写种子输出路径（缺省仍写 `seed/tests.jsonl`，仅示例脚本行为、非工具契约）；③ CI `from-tests example` 用临时种子并断言受版本控制的 fixture `seed/tests.jsonl` 未被改写；CI `CLI failure paths` 增 `info --dir`/`info --root` → 2 |
| CS-62 | W52 审计收尾：① MF-14 `record` 写 `created_at`（首次= `--pin-clock`，重录由 CLI 读取既有 manifest 保留；`updated_at` 仍为本次时钟；解析为可选非空字符串，非法 → 4）；② MF-12 `bridge` 在 `--entry`/`--ir` 且 unit 目录存在 manifest 时写 `<dir>/bridge-ir.json` 并更新 manifest `bridge`（`{ir:"bridge-ir.json",lang}`，保留其它字段，不写 `updated_at`）；`bridge-ir.json` 已存在且无 `--force` → `Usage` 2；无 manifest 或录制模式不写 manifest；`manifest_with_bridge` 纯函数承载 |
| CS-65 | W56 / MF-15：默认录制解析（无 `--target`）：`recording.jsonl` 存在则沿用 legacy；否则若 manifest 只有一个 target，则用 `manifest.recordings[T]` 录制并优先 `observed.<T>.jsonl`（缺失回退 `observed.jsonl`）；多 target 且无 `recording.jsonl` → `InvalidFormat` 4（提示 `--target <T>` / `--target all`）；适用于 `diff`/`gate`（含 `--replay`，`--target T` 用 recordings[T]）/`confidence`/`next`/`coverage`/`fuzz`/`drift`/`mutate`/`bench`/`bridge` 录制模式/`scan` 等默认读取路径；W80–W82 / CS-85–CS-87 起 `coverage`/`confidence`/`next`/`drift`/`mutate`/`bench`/`fuzz`/`reduce` 也接受 `--target <js\|native>`（`bridge` 录制模式 W128 / CS-133 起显式 `--target T` 且 manifest 含 T 时读 `recordings[T]`，否则仍按默认解析） |
| CS-66 | W61 / RF-16 / DR-06：内建回放按 `watch_files` 采集文件副作用——`replay` 与 `replay --plan` 新增 `--watch-files <csv>`（解析同 CS-64：逗号分隔非空 glob、去重保序、空条目/空串 → `Usage` 2）；`diff`/`gate --replay` 自动读取 unit 目录 `manifest.json` 的 `watch_files`（无 manifest → 空）；`record --inputs` 把 `--watch-files`/既有 manifest 的 `watch_files` 透传给 `replay_plan_native`；每个 one-shot call / 计划项结束后按 RF-16 glob 语义快照命中的受监视文件（相对 `call.cwd`，文本内容）写入 observed `expect.files`（空快照不写键）；stateful/HTTP 回放与 HTTP/stateful 计划暂不采集；仅 native 后端（js 报 `Toolchain` 3）；W76–W77 / CS-81–CS-82 起 HTTP 与 stateful 回放也采集（基目录 CLI cwd） |
| CS-67 | W62 / RF-16 / CS-66：文件副作用采集在其余回放命令一致化——`drift`、`fuzz --original/--port`、`reduce`（argv 计划）与 `bench` 从 unit 目录 `manifest.json` 读取 `watch_files` 传给内建回放（无 manifest 或空 `watch_files` 不采集；manifest 损坏 → 4）；`drift` 据此不再对带 `expect.files` 的录制误报 `kind=files` 漂移，且能检出原程序文件副作用漂移；`fuzz`/`reduce`/`bench` 两侧比较包含 `expect.files`；快照 key 按字典序排序输出；已知限制：两侧共用 cwd 顺序运行时，若原程序已写出受监视文件而端口未写，后跑一侧快照仍看到残留文件（假阴性；W147 / CS-152 起成对回放（`fuzz`/`bench`/`reduce`）在每侧回放前后快照/恢复受监视文件；W148 / CS-153 起基目录取 `model.watch_bases`（恒含 `.` + 录制/计划项 `cwd` 经 roots 还原，stateful/http 固定 `.`））；HTTP/stateful 计划由 W76–W77 起采集 |
| CS-68 | W63 / CS-41：`mutate` 覆盖 `files` 观测面——`observed_mutants` 对 `expect.files` 生成确定性 `files-value` 变异（按字典序选最小键、内容追加 `MUTANT`；空 `files` 对象不生成），变异体被 `diff_recordings` 以 `kind=files` 检出（killed）；字段顺序 `exit/stdout/stderr/status/headers/body/files/ok/error` |
| CS-69 | W64 / CS-66：`replay` 与 `replay --plan` 的 watch_files 解析与 `diff`/`gate --replay` 一致——未提供 `--watch-files` 时，若录制所在目录存在 `manifest.json` 则自动读取其 `watch_files`（`parse_manifest(text, "")` 跳过 MF-06 目录名校验；无 manifest 或 watch_files 为空 → 不采集；manifest 损坏 → `InvalidFormat` 4）；显式 `--watch-files <csv>` 优先于 manifest；目录取路径最后一个 `/` 或 `\` 之前的部分（无分隔符 → `.`） |
| CS-70 | W65 / DR-16：计划回放 observed 行的 `input` 保留计划项的 `cwd`/`env`——仅当 `cwd` ≠ `.` 时写入 `cwd`，`env` 非空时按 key 字典序写入 `env`；默认值不写键；使 `record --inputs`（input-set 项带 `cwd`/`env`）产出的录制可由内建回放（`diff`/`gate --replay`、`replay`）按原 `cwd`/`env` 重放（此前丢弃导致重放时 cwd 回到 `.`、env 缺失） |
| CS-71 | W66 / RF-32：`fuzz` 生成的 `kind=argv` 计划项继承源动作的 `cwd`/`env`——`input.cwd` 非空时写入 `cwd`；`input.env` 中字符串值按 key 字典序写入 `env`（空/无字符串值不写）；无 `cwd`/`env` 的录制不产生这两键；使带自定义 cwd/env 的录制在 fuzz/reduce 计划回放中保持原执行环境（W65 的 `--plan` observed 行只会回写这些字段，若计划不继承则双侧都跑在 `.`） |
| CS-72 | W67 / RD-02 / RD-03：`reduce` 候选评估保持源计划项的 `cwd`/`env`——`reduce_plan_text` 新增可选 `cwd`/`env`（`cwd` 非空且 ≠ `.` 时写入；`env` 非空按 key 字典序写入）；`ReduceState` 保存分歧源项的 `cwd`/`env` 并在每次候选评估透传；`reduction@1` 的 `source`/`reduced`/`steps` 仍只含 `{argv,stdin}`（cwd/env 不参与归约/不输出） |
| CS-73 | W68 / RF-21 / DR-09：`input.cwd` 跨机占位符闭环——`record` 把 `input.cwd` 中命中环境根（home/root/tmp）的子串替换为 `$HOME`/`$ROOT`/`$TMP`（`placeholder_path_with`：Windows 根含 `:` 时额外尝试 `\`→`/` 变体并 ASCII 大小写不敏感；其它 input 字段不动）；内建回放（`replay`/`replay --plan`/`diff`/`gate --replay`/`drift`/`fuzz`/`reduce`/`bench`/`record --inputs`）启动前用 `restore_path_placeholders` 把 `cwd` 中占位符还原为当前环境根（空根不还原）；`watch_files` 快照基目录同用还原后的 cwd |
| CS-74 | W69 / MF-13 / RF-52：`record` 重录时未提供 `--nondeterministic` 则保留既有 manifest 的 `nondeterministic` 声明（与 `watch_files`/`port`/`port_target`/`created_at` 保留一致；首次无 manifest → `[]`；显式 `--nondeterministic <csv>` 覆盖）；保留值同时写入新录制 header 与 manifest，不再静默丢失已有维度声明 |
| CS-75 | W70 / MF-12：`record` 重录时保留既有 manifest 的 `bridge` 对象（原样保留 `bridge_json`，含 `ir`/`lang` 等字段；`Manifest::bridge_json()` 访问器；`record_from_observed(bridge?)` 写回）；无既有 `bridge` 不写该键；加载重录仍先走 `validate_bridge_ir`（缺失 IR 文件 → 4） |
| CS-76 | W71 / MF-10：`record` 重录时保留既有 manifest 的 `input_source` 对象（原样保留 `kind`/`spec` 等字段；`Manifest::input_source_json()` 访问器；`record_from_observed(input_source?)` 写回）；无既有 `input_source` 不写该键；加载重录仍先走 MF-10 形状校验（非法 → 4） |
| CS-77 | W72 / MF-15：`record` 多 target 录制合并——既有 manifest 的 `targets`/`recordings` 保留；已有 target 重录沿用其录制文件名（只重写该文件）；新 target 在已有其他 target 时命名 `recording.<T>.jsonl`（首个 target 仍 `recording.jsonl`）；manifest 顺序 = 既有 targets 后追加新 target；`contract.json` 同时签名 manifest 与全部 target 录制（任一既有录制缺失 → 读盘失败 4/3，不写半成品） |
| CS-78 | W73：`diff` 支持 `--target <js\|native>`（与 `gate --target T` 同口径）：指定后端后只读 `manifest.recordings[T]` 与 `observed.<T>.jsonl`（缺失回退 `observed.jsonl`），按该 target 执行评估与 `--replay`；`diff --target all` 由 W78 / CS-83 起支持（不再拒绝）；`wasm-gc`/未知值 → `Usage` 2；未提供 `--target` 行为不变（CS-65 默认解析）；`cli_args` Diff 白名单加入 `target` |
| CS-79 | W74 / RF-23：`scan` 覆盖多 target——manifest 存在时除默认 `recording.jsonl`/`observed.jsonl`/`known-diffs.jsonl`/默认解析路径外，扫描 manifest 每个 target 的 `recordings[T]` 与 `observed.<T>.jsonl`；manifest 解析失败 → `InvalidFormat` 4；命中即退出码 1（每处一行 `path: rule -> sample`） |
| CS-80 | W75 / RF-23：`scan` 覆盖证据文件与端口源目录——`scan_unit_paths` 固定纳入 `manifest.json`、`fuzz.json`、`bridge-ir.json`、`input-set.json`，manifest 存在时补每个 target 的 `recordings[T]`、`observed.<T>.jsonl`、`fuzz.<T>.json`（去重）；另对 `manifest.port` 目录递归扫描非测试源文件（native：`.mbt` 排除 `_test`/`_wbtest`，以及 `.js`/`.mjs`/`.cjs`；跳过 `_build`/`target`/`node_modules`/`.git`；W79 / CS-84 起 js 后端以 Node fs 同规则递归）；**不扫 `contract.json`**（只有 sha256 十六进制指纹，纳入会触发 hex-40 误报）；manifest 解析失败 → 4，命中即退出码 1 |
| CS-81 | W76 / RF-16 / CS-66：HTTP 回放采集文件副作用——`replay_http_actions_native` 新增 `watch_files` 参数，每个 `t=http` 动作结束后按 RF-16 glob 语义快照受监视文件（基目录为 CLI 当前工作目录，端口进程继承同一 cwd）写入 observed `expect.files`（空快照不写键）；`model/http_replay.mbt` `observed_http_line_json(id, expect, files?)` 将 `files` 合入 `expect` 对象（保留 status/headers/body 或 error/detail）；`replay_to_observed_native`/`replay_plan_native` 的 `watch_files` 对 HTTP 分支透传（`replay`/`replay --plan`/`diff`/`gate --replay`/`drift`/`fuzz`/`reduce`/`bench` 自动生效）；`plan_is_http` 计划同步采集；W77 / CS-82 起 stateful 回放同样采集 |
| CS-82 | W77 / RF-16 / CS-66：stateful 回放采集文件副作用——`observed_stateful_line(action, expect, files?)` 将 `files` 合入 `expect` 对象（保留 handle/ok/err 或 error/detail）；`replay_stateful_actions_native` 新增 `watch_files`，每动作结束后按 RF-16 glob 语义快照受监视文件（基目录 CLI cwd，端口进程继承同一 cwd）写入 observed `expect.files`（空快照不写键）；`replay_stateful_native`/`replay_stateful_plan_native` 增参并由 `replay_to_observed_native`/`replay_plan_native` 透传（`replay`/`replay --plan`/`diff`/`gate --replay`/`drift`/`fuzz`/`reduce`/`bench` 自动生效）；`kind=stateful` 计划同步采集 |
| CS-83 | W78 / VR-29：`diff --target all`——遍历 `manifest.targets`，逐 target 读 `manifest.recordings[T]` 与 `observed.<T>.jsonl`（缺失回退 `observed.jsonl`）执行评估（跳过 gate 专属的构建/测试、fuzz 证据与端口/契约 note）；`--json` 输出分组 report@1 `{schema, unit, verdict, targets: {T: <单 target 报告>}}`，顶层 verdict 取最差（error>fail>pass），退出码按最差；人读按 target 分组；与 `--replay`、投影选项（`--report-junit` 等）互斥 → `Usage` 2；`wasm-gc` 仍 `Usage` 2；空 targets → `Usage` 2；W73 / CS-78 的「diff --target all → 2」撤回；`diff/gate --target all` 均按 W45 / CS-57 追加「观测来源：磁盘 observed.jsonl」not_proven 行 |
| CS-84 | W79 / RF-23：`scan` 端口源目录在 js 后端同样递归——`collect_port_scan_files` js 分支经 `js_scan_port_files_raw`（Node `getBuiltinModule("fs"/"path")`、`readdirSync`、`statSync`）递归枚举并返回 JSON 路径数组；与 native 同一规则：跳过 `_build`/`target`/`node_modules`/`.git`，只收非测试 `.mbt`（排除 `_test`/`_wbtest`）/`.js`/`.mjs`/`.cjs`，路径分隔符归一为 `/`；读取/stat 失败静默跳过该目录/项 |
| CS-85 | W80 / MF-11 / MF-15 / VR-25：`coverage` 与 `confidence` 支持 `--target <js\|native>`（`all`/`wasm-gc`/未知 → `Usage` 2）：模型新增 `target_recording_paths(fs, dir, unit, target)`（读 manifest；T 必须在 targets；录制取 `recordings[T]`；观测优先 `observed.<T>.jsonl` 回退 `observed.jsonl`；录制 header target 必须等于 T，否则 `InvalidFormat` 4）；`coverage` 经 `analyze_unit_coverage(target?)` 读取目标录制/观测，`confidence` 以 `run_unit(target=T)` 评估且 fuzz 证据按 T 过滤；未提供 `--target` 保持 CS-65 默认解析；`cli_args` Coverage/Confidence 白名单加 `target` + 帮助更新 |
| CS-86 | W81 / MF-11 / MF-15 / VR-25：`drift`/`mutate`/`bench` 支持 `--target <js\|native>`（`all`/`wasm-gc`/未知 → `Usage` 2）：复用 `target_recording_paths` 读 `manifest.recordings[T]` 与 `observed.<T>.jsonl`（回退 `observed.jsonl`；header target 校验 VR-25）；未提供 `--target` 保持 CS-65 默认解析；`cli_args` Drift/Mutate/Bench 白名单加 `target` + 帮助更新 |
| CS-87 | W82 / MF-11 / MF-15 / VR-25：`next`/`fuzz`/`reduce` 支持 `--target <js\|native>`（`all`/`wasm-gc`/未知 → `Usage` 2）：三命令复用 `target_recording_paths` 读 `manifest.recordings[T]`（`next` 的 fuzz 证据与 `run_unit`、`fuzz` 的计划/执行、`reduce` 的计划/归约均按 T）；`next` 建议命令带 `--target <T>`（diff/gate/fuzz/reduce 与 `record --inputs`/`--http-proxy`；stateful `record --observed` 不带）；未提供保持 CS-65 默认解析；`cli_args` Next/Fuzz/Reduce 白名单加 `target` + 帮助更新 |
| CS-88 | W83 / VR-21：`selftest` 增第 8 类 `loose-http`（HTTP 响应头差异）——同一 `t=http` 动作 `status`/`body` 相同而 `content-type` 不同时 `evaluate` 必须产出 `http-header` 差异并判 `rejected`；`Tactic` 枚举/`parse`/`run_all`/`run_only` 错误列表与 `selftest` 输出同步为 8 类；`run_only("loose-http")` 可单独执行；未知 tactic 仍 `Usage` 2 |
| CS-89 | W84：文档准确性审计（实现已变、文档仍称未完成/受限的校正）——`architecture.md` `targets_supported` 改回 `["js","native"]`（PM-02）并标注 class→struct 已实现（BG-15，仅 `.mbti` 尚未实现）；`status-audit.md` §5.3 将工具链版本硬编码/编译警告/仓库卫生标为已修（W1/W2 / IP-01/IP-04 / ADR-0012）；`cli-surface.md` CS-58/CS-65/CS-66/CS-67 补后续波次注记（bridge.ir 存在性、证据命令 `--target`、HTTP/stateful watch_files） |
| CS-90 | W85：`diff` 支持 `--report <path>`（与 `gate --report` 同语义）：单 target 写出与 `--json` 同源的 `report@1` 文件（含 experimental 标注与 `limit_report_diffs(max-report)` 截断）；`diff --target all --report <path>` 写出分组 report@1（`group_target_reports`）；退出码与 `--json`/人读一致；`cli_args` Diff 白名单加 `report` + 帮助更新（允许与 `--target all` 同用；投影选项互斥不变） |
| CS-91 | W86 / RF-23：`scan --json` 输出 `moonbit-anything/scan@1`：`{schema, unit, total, ok, findings:[{path, rule, sample}]}`（`ok = total == 0`）；人读输出不变（命中每处一行 `path: rule -> sample` + 汇总行）；命中仍退出码 1、无命中 0；`cli_args` Scan 白名单加 `json` + 帮助更新 |
| CS-92 | W87：`contract --json` 输出 `moonbit-anything/contract-report@1`（`{schema, unit, mode, ok, files:[name], mismatches}`）：`--write --json` 写约后输出 mode=write 与保护文件清单；校验成功 `--json` 输出 mode=check / ok=true / mismatches=[]（不再打印人读 `contract: ok …`）；校验失败仍为 ER-15 错误报告（`contract-mismatch` exit 4），缺 `contract.json` 仍 `NotFound`；`cli_args` Contract 白名单加 `json` + 帮助更新 |
| CS-93 | W88：`selftest --json` 输出 `moonbit-anything/selftest@1`（`{schema, all_green, results:[{tactic, status, detail}]}`）；`all_green` 等同 `all_green(results)`；`--only <tactic>` 与 `--json` 可同用；退出码不变（全 rejected 0 / 任意非 rejected 1 / 空结果 4）；人读输出不变；顺带修正 `tamper-record` detail 中的未插值占位文本（现为真实 `changed=1, missing=2`）；`cli_args` Selftest 白名单加 `json` + 帮助更新（并同步 8 类口径） |
| CS-94 | W89：`--json` 错误报告补齐 `unit` 上下文——`main` 在 info（带 unit）、record、contract、reduce、bridge、fuzz、scan 等分支解析 unit 后立即写 `g_error_mode.unit`（diff/gate/coverage/confidence/next/drift/mutate/bench 已有），因此 ER-15 错误对象的 `unit` 不再是空串；`errors-and-diagnostics.md` ER-15 同步支持 `--json` 的命令清单（补 next/drift/mutate/bench/inputs/doctor/trace/scan/contract/selftest）与 unit 口径 |
| CS-95 | W90：CI `cli-e2e` 覆盖近年新命令面——`CLI selftest` 步骤追加 `selftest --json` 断言（all_green 与 loose-http）；`gate --target all` 步骤追加 `diff --target all --report`、`coverage/confidence --target`、`mutate --target`、`next --target`、`scan --json`、`contract --write/--json` 回归断言；`scan clean fixtures` 步骤追加 `scan --json` ok 断言 |
| CS-96 | W91：`gate` 接受 `--strict`（与 `diff --strict` 同语义，关闭归一化步骤 1–4、6–10 仅保留第 5 步路径占位符；透传到内部 `run_unit`，`--target all` 逐 target 同样生效）；`cli_args` Gate 白名单加 `strict`、帮助更新；原本按 CS-17 拒绝的 `gate --strict` 用例从反例表移入白名单正例 |
| CS-97 | W92 / CS-86 / CS-87：CI 覆盖 `drift`/`bench`/`fuzz`/`reduce` 的 `--target` 回归——在 `.ci-all` 多 target 单元上分别以 `--target js` 与 `--target native` 运行四命令：`drift`/`bench --json` 报告含所选 `target` 字段且 `drifted=0`/`matched=true`（证明读对应 `recordings[T]`）；`fuzz` 写出目标级 `fuzz.js.json`/`fuzz.native.json`（`status=passed`）；`reduce --target js` 产出 `diverges=false`/`confirmed=false`（无分歧时不伪造分歧） |
| CS-98 | W93 / BI-20：`bridge --entry <pkg.generated.mbti>` 支持 MoonBit 接口（`.mbti`）驱动签名提取（`extract_ir_from_mbti`）——顶层 `pub fn` → `exports[]`；同文件声明类型的 `Type::method` → `classes[]`（`Type::new(...) -> Self` 归 constructor）；接收者参数跳过、位置参数命名 `argN`；`String`/数值/`Bool`/`Array[…]` 映射，其余 `unknown` 并登记 `untyped`（`type-unknown`/`return-type-unknown`/`type-params-unflattened`/`method-owner-unknown`）；`raise` → `raises:["Error"]`；`main` 按 `.mbti` 扩展名分流；`is_mbti_path` 公开 |
| CS-99 | W94 / RF-21 / DR-09 / DR-16：`input.argv` 字符串元素与 `input.env` 值的路径占位符闭环——`record` 对 argv 元素/env 值中命中环境根的子串替换为 `$HOME`/`$ROOT`/`$TMP`（`placeholder_path_with`，含 Windows 根分隔符/大小写变体；无替换时不重建输入对象）；内建回放（one-shot 与计划：`replay`/`replay --plan`/`diff`/`gate --replay`/`drift`/`fuzz`/`reduce`/`bench`/`record --inputs`）启动前用 `restore_path_placeholders` 还原 argv/env；W176 / CS-181 起 `input.stdin` 也替换/还原 |
| CS-100 | W95：CI `cli-e2e` 固化 W93/W94 新能力——`bridge generates a compilable skeleton` 步骤追加 `--entry <pkg.generated.mbti>` 断言（`.ci-mbti/sample.mbti` → 生成物包含 `greet`/`Counter`/`counter_new`/`Counter::inc`，`UNTYPED.md` 含 `demo:read_map/m`，且 `moon check --target js` 通过）；新增 `argv/env path placeholders round-trip` 步骤（`record` 把观测 argv/env/expect 中 `$PWD` 根替换为 `$ROOT` 占位符；`replay` 还原后实际根出现在 observed stdout（非 `$ROOT`）；`diff --json` verdict=pass） |
| CS-101 | W96 / RF-21：`expect` 字符串与 `entry.path` 的录制期占位符替换改用 `placeholder_path_with`——Windows 风格根（含 `:`/`\`）在 expect/entry.path 中也支持分隔符与 ASCII 大小写变体（`placeholder_json_paths` 与 `entry_path`）；POSIX 根保持大小写敏感；修复 Windows 下 expect 保留正斜杠、回放还原反斜杠根导致 `diff` 误报 stdout 差异的缺口 |
| CS-102 | W97 / VR-21：`selftest` 增第 9 类 `extra-sideeffect`（端口额外写了录制未声明的文件：`expect.files` 多出键）——`Tactic` 枚举/`parse`/`run_all`/`run_only` 错误列表与 `selftest` 输出同步为 9 类；`selftest --only extra-sideeffect` 可单独执行；CI selftest 步骤断言 9 行并 grep `extra-sideeffect: rejected` 与 JSON tactic；未知 tactic 仍 `Usage` 2 |
| CS-103 | W98 / RF-53：call 变异配方扩展为 6 变体（`variant % 6`）——新增 variant 4 整串 `__fuzz__`、variant 5 首字符替换为 `x`；`fuzz` 的 argv 元素与 stdin 变体扩展；HTTP 请求体当时仍取 `mutate(body, variant % 4)`；`mutation_test` 扩展断言、`fuzz_test` +1 则（W100 / CS-105 起 HTTP 配方也扩展为 `variant % 6`） |
| CS-104 | W99 / RF-49：stateful 变异配方扩展为 6 变体（`variant % 6`）——新增 variant 4 `args` 置空 `[]`、variant 5 `args` 末尾追加空对象 `{}`（ctor/method 均适用）；`per_input > 6` 时回绕；`fuzz_test` +1 则 |
| CS-105 | W100 / RF-47：HTTP 变异配方扩展为 6 变体（`variant % 6`）——新增 variant 4 URL 追加查询参数 `__fuzz__=1`（已有 `?` 用 `&`，方法/请求体不变）、variant 5 请求体替换为 `__fuzz__`（方法/URL 不变）；W98 的 HTTP `%4` 隔离随之升级为 `%6`（variant 6 回绕 mode 0）；`fuzz_test` +1 则并更新 W98 HTTP 回绕断言 |
| CS-106 | W101 / VR-21：`selftest` 增第 10 类 `swapped-cases`（两条用例的 observed 输出互换）——`Tactic` 枚举/`parse`/`run_all`/`run_only` 错误列表与 `selftest` 输出同步为 10 类；CI selftest 步骤断言 10 行 + `swapped-cases: rejected` + JSON tactic；未知 tactic 仍 `Usage` 2 |
| CS-107 | W102 / IX-01…IX-03：`inputs` 种子支持 stateful 形状（`{"op":"ctor"|"method",...}`）→ `input-set@1` `kind=stateful` 项（与 `record --inputs` 全 stateful 输入集 RF-51 衔接）；同一份种子不得混用 argv/stateful（→ 4 带行号）；非法 `op`、缺 `class`/`handle`/`method`、`args` 非数组、未知字段 → 4；`input_seed_test` +1 则 |
| CS-108 | W103：`confidence` 与 `next` 接受 `--strict`（与 `diff`/`gate` 同语义，关闭归一化步骤 1–4、6–10 仅保留第 5 步路径占位符；透传到内部 `run_unit`；`confidence --strict` 的 verdict/退出码与 `next --strict` 的 verdict/建议随之变化）；`cli_args` Confidence/Next 白名单加 `strict` + 帮助更新；`cli_args_test` 白名单正例扩展 |
| CS-109 | W104：CI `cli-e2e` 固化 W98–W103 新能力——新增 `fuzz recipes 6 variants` 步骤（call/stateful/http 三录制 `--per-input 6` 计划断言 variant 4/5 特征）；新增 `inputs stateful seeds to record --inputs` 步骤（stateful 种子 → `inputs` → `record --inputs` → `diff --replay` pass）；新增 `confidence/next --strict` 步骤（CRLF 夹具：confidence/next 非 strict pass，strict fail 且 next 首建议 review-diff） |
| CS-110 | W105：`drift`/`mutate`/`fuzz`/`bench` 接受 `--strict`（与 `diff`/`gate` 同语义，透传到各自的 `diff_recordings` 调用：drift 原程序重放比较、mutate 基线/变异体检出、fuzz 两侧观测比较、bench 两侧观测比较）；`cli_args` 四命令白名单加 `strict` + 帮助更新；`reduce` 当时仍不接受（W106 / CS-111 起也接受） |
| CS-111 | W106：`reduce` 接受 `--strict`——`expects_differ` / `stateful_plan_diverges` 新增 `strict?` 透传到 `compare_json`；`reduce_runner` 三状态（call/http/stateful）携带 `strict` 并透传各 `expects_differ`/`stateful_plan_diverges` 调用；`main` reduce 三条分流传入 `strict=parsed.has_flag("strict")`；`cli_args` Reduce 白名单 + 帮助；至此全部比较/探测命令均支持 `--strict` |
| CS-112 | W107：`info <unit> --json` 的 `manifest` 摘要扩展（仅增不改）——固定字段 `unit`/`targets`/`recordings`（每 target 录制文件名）/`watch_files`/`nondeterministic`；可选字段 `port`/`port_target`/`updated_at`/`created_at`/`bridge`/`input_source`（存在时输出）；`info_test` +1 则 |
| CS-113 | W108：`bridge --ir <file.mbti>` 支持 MoonBit 接口提取（与 `--entry <file.mbti>` 一致：`source.lang="mbti"`、四个骨架文件 + 可选 `UNTYPED.md`）；`.mbti` 来源（`--ir` 或 `--entry`）写 manifest 时 `bridge.lang="mbti"`（否则沿用 `--lang` 的 `js`）；CI bridge 步骤新增 `--ir .ci-mbti/sample.mbti` 断言 |
| CS-114 | W109：文档准确性审计（无代码变更）——`bridge-output.md` BG-03 与文件表的生成清单由 `moon.pkg` 校正为 `src/moon.pkg`（与 `bridge.mbt` 的 `gen_file("src/moon.pkg", …)` 一致），README 行改为三步说明；`recording-format.md` RF-53/RF-T26 删除「HTTP 请求体仍 `variant % 4`」过期表述（W100 / CS-105 起 RF-47 亦 `variant % 6`）；`status-audit.md` info 行与本节 info 实现状态补 W107 / CS-112 注记（`info_test.mbt` 4 则） |
| CS-115 | W110 / ER-15：`--json` 错误报告的 `target` 回填——新增 `model.error_target_merged(explicit, detected)`（显式非空白优先，否则取 detected 去空白；空白视为未知）；`main` 新增 `note_error_target`，在 diff/gate（未给 `--target` 时按录制 header 预判）、coverage/confidence/next、drift/mutate/bench、fuzz/reduce（header 解析后）、record（`--http-proxy`/`--inputs` 的 target 与 observed header 的 `target_for_record`）回填；解析前/缺 manifest/非法 header 仍为空串；`error_report_test` +1 则；CI failure paths 增三条断言（coverage 坏 fuzz → target=js、diff 缺 observed → target=js、diff --target native → target=native） |
| CS-116 | W111：`next --strict` 的建议命令透传 `--strict`——`plan_next_steps` 新增 `strict? : Bool`，为 `diff`/`gate`/`fuzz`/`reduce` 类建议（`fix-error`/`review-diff`/`reduce-divergence`/`run-fuzz`/`declare-port`/`confirm-gate`）追加 ` --strict`；`record` 补录类建议（`record-error-branches`/`cover-dimensions`/`cover-surfaces`）不带；`main` next 分支传入 `strict=parsed.has_flag("strict")`；`next_test` +1 则；CI `confidence/next --strict` 步骤增建议命令断言 |
| CS-117 | W112：`next --float-tolerance` 透传到建议命令——`plan_next_steps` 新增 `float_tolerance? : String`，显式非空白值时比较/探测类建议（`fix-error`/`review-diff`/`reduce-divergence`/`run-fuzz`/`declare-port`/`confirm-gate`）追加 ` --float-tolerance <n>`（值去首尾空白），`record` 补录类建议不带；`main` next 分支传 `float_tolerance?=parsed.flag("float-tolerance")`；`next_test` +1 则；CI `confidence/next --strict` 步骤增容差透传断言 |
| CS-118 | W113：CI `cli-e2e` 固化 W107/W108——bridge 步骤新增 `.ci-mbti/unit` manifest 场景（`bridge mbtidemo --dir … --ir .mbti` 写 `bridge-ir.json` 且 manifest 增 `"bridge":{"ir":"bridge-ir.json","lang":"mbti"}`）；新增 `info manifest summary` 步骤断言 `info hello --json` 的 `recordings`/`watch_files`/`nondeterministic` 与 `info stateful --json` 的 `port`/`port_target`；CI-only（无代码/测试变更） |
| CS-119 | W114 / VR-21：`selftest` 增第 11 类 `missing-case`（observed 漏掉一条录制用例，expected 两条而 observed 只一条 → 必须被拒，不得静默当作全部匹配）——`Tactic` 枚举/`parse`/`run_all`/`run_only` 错误列表与 `selftest` 输出/帮助同步为 11 类；CI selftest 步骤断言 11 行 + `missing-case: rejected` + JSON tactic；`selftest_test` 全量断言更新 + 专项用例 +1 则；`cli_args` 帮助 11 类 |
| CS-120 | W115 / VR-21：`selftest` 增第 12 类 `extra-case`（observed 多出一条录制未声明的用例，expected 一条而 observed 两条 → 必须被拒，不得静默忽略）——`Tactic` 枚举/`parse`/`run_all`/`run_only` 错误列表与 `selftest` 输出/帮助同步为 12 类；CI selftest 步骤断言 12 行 + `extra-case: rejected` + JSON tactic；`selftest_test` 全量断言更新 + 专项用例 +1 则；`cli_args` 帮助 12 类 |
| CS-121 | W116：`coverage` 接受 `--strict`——`analyze_unit_coverage` 增 `strict? : Bool` 并透传到内部 `diff_recordings`（error 分支差异推导）；strict 下错误消息首断言片段不同会产生 `error` 差异，因此 `error_branches.covered` 可能低于非 strict；`cli_args` Coverage 白名单加 `strict` + 帮助；`cli_args_test` 白名单正例扩展；`analysis_test` +1 则；CI `coverage / confidence smoke` 步骤增 loose/strict 对比断言 |
| CS-122 | W117：`record --inputs` 支持 `kind=http` 输入集——`input_set_to_plan_text` 新增 `input_set_http_plan_text`（按 RF-46 校验 method/url/headers/body，重编号 `c0001…`，输出 `kind=http` 计划）；新增 `model.merge_http_plan_inputs`（HTTP 计划 observed 行补齐 `input`）；`main` record `--inputs` 分支在 `plan_is_http` 时先合并 input 再走 `record_from_observed`；混用 argv/stateful/http 或未知 kind → `InvalidFormat` 4；`input_set_test` +2 则；CI `record --inputs drives entry from an input-set` 增 HTTP 正向断言，failure paths 的 http kind 用例改为未知 kind |
| CS-123 | W118 / IX-01…IX-03 / IX-06：`inputs` 种子支持 HTTP 形状——`{"kind":"http","method":"...","url":"...","headers":{...},"body":...}`（`method`/`url` 非空；可选 `headers` 字符串值对象、`body` 字符串或 `{"b64"}`；只允许 `kind`/`method`/`url`/`headers`/`body` 键）；转换输出 `kind=http` 输入集（`i0001…`）并可直接交 `record --inputs`；与 argv/stateful 混用或非法字段 → `InvalidFormat` 4（带行号）；`input_seed_test` +1 则；CI `record --inputs drives entry from an input-set` 增 HTTP 种子断言 |
| CS-124 | W119：`replay --plan` 接受 `input-set@1`——新增 `model.plan_text_maybe_input_set`（`schema="moonbit-anything/input-set@1"` 时调用 `input_set_to_plan_text(unit="")` 重编号 `c0001…` 并支持 argv/stateful/http；其它计划文本与非法 JSON 原样返回）；`main` replay 的 `--plan` 分支接线；`input_set_test` +1 则；CI `record --inputs drives entry from an input-set` 步骤增 `replay --plan` 断言；`inputs --out` 结果可直接作 `replay --plan` 输入（IX-07） |
| CS-125 | W120：CI `cli-e2e` 固化 W117–W119 新能力——stateful 步骤增 `replay --plan .ci-seed/input-set.json`（`c0001`/`c0003`）；HTTP 输入集步骤增 `replay --plan from-seed.json`（`t=http` + `c0001`）与 HTTP 种子 → `inputs` → `record --inputs` 生成 `t=http` 录制；README/recording-format §3.5 同步；CI-only + 文档 |
| CS-126 | W121：文档准确性审计（无代码变更）——`recording-format.md` RF-T17/RF-T23 校正为支持 stateful/http 输入集与 `replay --plan`（`input_set_test.mbt` 6 则）；RF-51 混用表述改为与 argv/http 混用 → 4；§3.5 `kind=http` 项区分 fuzz 计划与输入集项；`input-interop.md` IX-T02 补 HTTP 种子/`replay --plan` CI；`architecture.md` `http_replay` 行补 `parse_http_plan_actions`/`merge_http_plan_inputs`/`input_set_http_plan_text` |
| CS-127 | W122：清理已删除 driver 的残留指引——`bridge.mbt` 生成 README（录制模式与 IR 模式）改指内建 `moonbit-anything replay`；`replay.mbt` 错误文案不再提 driver 兼容层；`run.mbt` 缺 observed 错误改提 `moonbit-anything replay`/`record`（ADR-0008/ADR-0010）；`bridge_test` +1 则断言生成 README 含 `moonbit-anything replay`/内建回放器且不含 `driver`；文档 `bridge-output.md` README 行、`binding-strategy.md` §4 产出清单、`build-and-run.md` driver-missing/driver-failed 行校正 |
| CS-128 | W123：清理已删脚本的残留用户指引——`examples/text/README.md` 两步改用内建 `bridge <unit> --entry <ts> --out <port>`（去掉已删的 `bridge/extract-ir.mjs`）；`skills/record-fixture/SKILL.md` 完成标准改「内建 `replay`（或 `replay --plan`）」，示例 input-set 补 `"kind":"argv"` 且命令统一 `mba`；`skills/port-unit/SKILL.md` `replay` 命令统一 `mba`，`--allow-fallback` 说明校正为「未接线，传入即 `Usage` 2」（W42 / CS-53） |
| CS-129 | W124：`fuzz --json`——仅与 `--original`/`--port` 同用（计划模式传 `--json` → `Usage` 2 且不写计划文件）；执行模式 stdout 输出美化 `fuzz@1`（`fuzz_report_value`，字段与 `fuzz.json` 相同），不打印人读 `fuzz: cases=…` 行，退出码/写文件不变 |
| CS-130 | W125：`plan_next_steps` 新增可选 `port? : String`——`next --port <port-dir>` 显式传入（去首尾空白非空）时，`declare-port` 与 `confirm-gate` 建议命令带实际 `--port <port-dir>` 而非 `<port-dir>` 占位符（与 `target`/`strict`/`float-tolerance` 同时生效）；纯空白或未传时保持旧行为（`declare-port` 占位符、`confirm-gate` 不带 `--port`）；`main` next 透传 `--port` |
| CS-131 | W126：`reduce --json`——stdout 输出美化 `reduction@1`（与 `--out` 文件同结构：call/http/stateful 各自形状），不打印人读 `reduce: …` 行；`--out` 文件仍写出，退出码不变；Reduce 白名单与帮助同步 |
| CS-132 | W127：HTTP 计划回放的 observed 行保留 `input`——`observed_http_line_json` 新增可选 `input?`（写于 `id` 与 `expect` 之间），`HttpReplayAction::input_json` 暴露请求；`replay_http_actions_native` 新增 `plan_inputs`：计划驱动（`replay --plan` / `fuzz` HTTP 计划 / HTTP 输入集）observed 带 `input`（DR-05/DR-31 形状），录制驱动（`replay`/`diff --replay`/`gate --replay`）不变；`merge_http_plan_inputs` 保留为幂等合并 |
| CS-133 | W128：`bridge` 录制模式按 `--target` 选录制——`model/run.mbt` 新增 `bridge_source_recording_path(fs, dir, unit, target?)`：显式 `--target T` 且 manifest 存在并含 T 时走 `target_recording_paths`（`manifest.recordings[T]`，VR-25 校验 header target==T，多 target 单元不再报 4）；否则保持 CS-65 默认解析（legacy `recording.jsonl` 优先/单 target 回退/多 target 报 4）；`--target` 仍写入 `moon.mod` 的 `preferred_target`；`main` bridge 接线 |
| CS-134 | W129 / VR-21：`selftest` 增第 13 类 `unaccepted-exemption`（known-diffs 豁免掩盖真实差异但未显式接受 → `evaluate` 必须以 `InvalidFormat` 4 报错（VR-10），显式接受后放行）——`Tactic` 枚举/`parse`/`run_all`/`run_only` 错误列表与 `selftest` 输出/帮助同步为 13 类；CI selftest 步骤断言 13 行 + `unaccepted-exemption: rejected` + JSON tactic；`selftest_test` 全量断言更新 + 专项用例 +1 则 |
| CS-135 | W130：`replay --json`——stdout 输出美化 `replay@1`（`{schema:"moonbit-anything/replay@1", wrote, out}`，`wrote` 为 observed 动作数不含 header），不打印人读 `replay: wrote N action(s) -> <out>` 行；`--out` 文件与退出码不变；ER-15 支持 `--json` 的命令清单同步补 fuzz/reduce/replay |
| CS-136 | W131：`bridge --json`——stdout 输出美化 `moonbit-anything/bridge@1`：`{schema, unit, target, source:"ir"|"recording", out, files:[相对 out 的生成文件路径，含可选 UNTYPED.md], untyped, manifest_updated}`（不再打印人读 `bridge: wrote …`/`存在未推断类型` 行）；写盘与退出码不变；ER-15 支持 `--json` 清单补 `bridge` |
| CS-137 | W132：`record --json`——stdout 输出美化 `moonbit-anything/record@1`：`{schema, unit, target, mode:"observed"|"http-proxy"|"inputs", actions, recording, manifest, contract}`（`actions` 为录制动作数不含 header），不再打印人读 `record: wrote…`/`captured…` 行；写盘与退出码不变；ER-15 支持 `--json` 清单补 `record` |
| CS-138 | W133：文档准确性审计（无代码变更）——`architecture.md` model 表校正（`mutation` 6 变体、`fuzz` 计划 kind=argv/http/stateful、`harness` DR-04…DR-32、`cmd` 20 子命令全 `--json`、`bridge` 部分实现说明去掉「`.mbti` 尚未实现」并指向 W93/W108/W128/W131）；`cli-surface.md` §3 保留命令移除已实现的 `bench`；record `--inputs` HTTP 说明改述 W127 起计划回放自带 `input`（`merge_http_plan_inputs` 幂等兼容） |
| CS-139 | W134：`next` 增 `sign-contract` 建议——`plan_next_steps` 新增可选 `contract_signed? : Bool`（`Some(false)` 时插入 `sign-contract`，命令 `moonbit-anything contract <unit> --dir <dir> --write`，不带 target/strict/float-tolerance；`None` 视为已签名兼容旧调用）；`main` next 传 `fs.exists(dir + "/contract.json")`；缺 `contract.json` 时不再给 `confirm-gate` |
| CS-140 | W135 / ER-08：契约类错误带 `error.context.file="contract.json"`——`main` 新增 `die_engine_file(err, file)`（仅 `contract-mismatch` 带 `context.file`，其余交回 `die_engine` 不伪造上下文）；`gate` 契约校验 catch 与 `contract` 校验不匹配/缺 `contract.json` 三处接线；CI `gate rejects tampered recording` 步骤增 `"file": "contract.json"` 断言 |
| CS-141 | W136：`next` 的签名判定由「存在 `contract.json`」收紧为契约校验——`main` next 调 `gate_verify_contract(fs, dir, unit, manifest)`（异常/不匹配视为未签名，不中断 `next`），`contract.json` 缺失、篡改或损坏同样给 `sign-contract`；`sign-contract` reason 更新为「未签名或校验失败（contract.json 缺失/不匹配）」；CI `gate rejects tampered recording` 步骤增 `next --json` 断言（篡改单元含 `sign-contract`） |
| CS-142 | W137 / VR-21：`selftest` 增第 14 类 `tamper-fuzz`——`parse_fuzz_report` 对伪造 fuzz 证据（status↔mismatches 不一致、负数字段）必须报 `InvalidFormat` 4（CS-29），合法证据可解析；`Tactic` 枚举/`parse`/`run_all`/`run_only`/帮助/CI 行数同步为 14 类；`selftest_test` 全量断言更新 + 专项 +1 则 |
| CS-143 | W138：`next` 的 known-diffs 透传——`plan_next_steps` 新增可选 `accepted_known_diffs? : Int32`（N>0 时给 `fix-error`/`review-diff` 的 diff 命令与 `declare-port`/`confirm-gate` 的 gate 命令追加 ` --accept-known-diffs N`；N=0/None 不带；`record`/`fuzz`/`reduce`/`contract` 不带）；`main` next 传 `next_accepted`；保证按建议运行与 `next` 评估同语义（否则 gate 以 VR-10 失败） |
| CS-144 | W139：`cli-surface` §5 增「其他 `--json` schema 索引」表（coverage/next/drift/mutation/bench/fuzz/reduction/replay/bridge/record/contract-report/scan/doctor/inputs/selftest/trace 共 16 类 `@1` schema + `report@1` 错误形态 + 文件格式清单；标注 `info --json` 按 CS-10 无 `schema` 字段）；无代码变更 |
| CS-145 | W140 / ADR-0017：`info --json` 顶层新增 `schema: "moonbit-anything/info@1"`（`info_json` 写入；只增不改，CS-10 其余字段不变）——所有 `--json` 输出统一带 `schema`；§5 schema 索引表补 `info@1` 行并删除「无 schema」例外注记；`info_test.mbt` 既有用例补 `schema` 断言 |
| CS-146 | W141 / ER-08：录制行解析错误带 `error.context.file` 与 `error.context.line`——`model/report.mbt` 新增 `error_line_from_message(message) -> Int32?`（只认「第 N 行」且 N>0，否则 `None`）；`main` 新增 `die_engine_recording(err, file)`（命中即写 `context={file, line}`，否则回退 `die_engine` 不伪造上下文）；接线：`diff`/`gate --replay`、`replay` 命令、`next` 的 `recording_kind_of`；CI 新增 `recording line errors carry error.context file/line` 步骤 |
| CS-147 | W142 / ER-08：可定位文件的格式错误自动带 `error.context.file`（含 `line` 时一并）——`model/error.mbt` 新增 `EngineError::location()`；`model/report.mbt` 新增 `error_file_from_location(location) -> String?`（`manifest`→`manifest.json`、`contract`→`contract.json`、`known-diffs`→`known-diffs.jsonl`、`fuzz.json`/`fuzz.<target>.json`→同名；`recording`/`observed`/`action`/`header` 等无法唯一确定 → `None` 不伪造）；`main` `die_engine` 自动写 `context={file}`（消息含「第 N 行」时加 `line`）；`parse_fuzz_report` 增 `file?` 参数（目标级文件名写入 loc）；`parse_known_diffs` 错误消息带「第 N 行」（物理行号，含跳过的空行/注释）；CI 新增 `file-format errors carry error.context.file` 步骤 |
| CS-148 | W143 / VR-21：`selftest` 增第 15 类 `tamper-known-diffs`——`parse_known_diffs` 对伪造豁免条目（缺 reviewer、未知 kind、非法 JSON）必须报 `InvalidFormat` 4（VR-09/VR-11），合法条目可解析；`Tactic` 枚举/`id`/`parse`/`run_all`/`run_only`/帮助/CI 行数同步为 15 类；`selftest_test` 全量断言更新 + 专项 +1 则；CI selftest 步骤 15 行 + grep/JSON `tamper-known-diffs` |
| CS-149 | W144 / ER-08：diff/gate/confidence/next/drift/mutate 的录制/观测行解析错误带 `context.file`（文件路径）与 `context.line`（物理行号）——`model/action.mbt` `parse_actions(lines, validate_handles?, first_line?)` 错误消息带「第 N 行: 」前缀（拆出 `parse_action_line` + `error_with_line` 加前缀）；`model/recording_header.mbt` `parse_header` 包一层 `parse_header_inner` 加「第 1 行: 」；`model/error.mbt` 新增 `error_with_line`/`error_with_file`；`model/run.mbt` 新增 `validate_recording_lines(lines, file, validate_handles?)` 并在 `run_unit` 以录制/观测路径预校验（loc 换成路径）；`model/report.mbt` `error_file_from_location` 视含路径分隔符的 loc 为文件路径；`main` 接线 `recording_header_target`、confidence/drift/mutate/record 的 `parse_header` catch（`die_engine_recording`）；CI 新增 `recording parse errors carry error.context file/line` 步骤 |
| CS-150 | W145 / ER-08：补齐 `coverage`/`fuzz`/`reduce`/`bench` 的录制解析错误带 `context.file`/`line`——`main` `analyze_unit_coverage` 的 header/空录制错误用 `error_with_file(录制路径)`；`fuzz`/`reduce` 的 `parse_header` 与 `build_fuzz_plan` 接 `die_engine_recording(录制路径)`；`bench` 的 header 接 `die_engine_recording`、空录制用 `error_with_file`；`model/fuzz.mbt` `build_fuzz_plan` 错误消息带「第 N 行」（非法 JSON / 不支持的 t，物理行号）；CI 新增 `coverage/fuzz/reduce/bench parse errors carry file/line` 步骤 |
| CS-151 | W146 / ER-08：用户传入的格式文件（plan / input-set / input-seed）解析错误带 `context.file`——`main` 新增 `die_engine_source(err, file)`（仅当 `err.location()` 为 `plan`/`input-set`/`input-seed` 时写 `context.file=file`，消息含「第 N 行」时一并写 `line`；否则回退 `die_engine` 不误标）；接线：`inputs --seed`（`seed_path`，`input-seed` 带物理行号 → `file`+`line`）、`record --inputs` 的 `input_set_to_plan_text` 与合成 header 回放（`inputs_path`）、`replay --plan` 的 `plan_text_maybe_input_set`（`plan_path`）与 `replay_plan_native`（loc 为 plan/input-set/input-seed → `plan_path`，否则按录制路径）；CI 新增 `plan/input-set parse errors carry error.context.file` 步骤 |
| CS-152 | W147 / CS-67：成对回放（`fuzz`/`bench`/`reduce`）两侧受监视文件隔离——`harness` 新增 `watch_snapshot(base, patterns)`/`watch_restore(base, patterns, before)`（native：删除快照后新出现的受监视文件、恢复被改写/删除的原内容；js no-op）；`main` 在 `fuzz`/`reduce`/`bench` 每侧回放后恢复（基目录 `.`，即默认 cwd），消除「前一侧残留文件让后一侧假阴性」；`harness/replay_test` +1 则；CI 新增 `paired side watch_files isolation` 步骤 |
| CS-153 | W148 / CS-152：成对回放隔离覆盖自定义 `input.cwd` 基目录——`model/replay.mbt` 新增 `watch_bases(recording_text, plan_text?, roots?)`（恒含 `.`；one-shot 录制的 `call.cwd` 与 `argv` 计划项的 `cwd` 经 `roots` 还原后去重加入；stateful/http 固定 `.`；解析失败不报错）；`main` 新增 `watch_snapshot_bases`/`watch_restore_bases`，`fuzz`/`reduce`/`bench` 改用基目录列表快照/恢复；`error_report_test` +1 则；CI 新增 `custom input.cwd watch_files isolation` 步骤 |
| CS-154 | W149 / ER-08：`record --observed` 读观测文本的错误带 `context.file`/`line`，并修正观测行号——`model/record.mbt` 跟踪每行物理行号（跳过空行也计入），JSON 解析错误报「第 <物理行号> 行」（修正 off-by-one），`parse_actions` 传 `line_numbers`；`model/action.mbt` `parse_actions(lines, validate_handles?, first_line?, line_numbers?)` 支持逐行物理行号；`main` 新增 `die_engine_observed(err, file)`（`loc == observed` 或消息含「第 N 行」时写 `context.file`，有行号时一并写 `line`），接在 `record_from_observed` catch（仅 `--observed` 模式；`--inputs`/`--http-proxy` 生成的观测文本不误标）与空观测错误（`error_with_file`）；`error_report_test` +2 则；CI 新增 `record --observed parse errors carry file/line` 步骤 |
| CS-155 | W150：文档准确性审计（无代码变更）——`README.md` 快速验证段 `contract: ok (1 file(s))` 校正为 `(2 file(s))`（W53 起 manifest.json 也在契约内，实测确认）；`architecture.md` 模块表校正：`normalize` 由「10 步中的 2 步」改为 10 步全部实现（W39/W40/W57/W58/W68/W94/W96）、`report` 去除「M2 补 JUnit/TAP 投影」旧述并补错误上下文助手、`manifest` 补 MF-18 `port_target`、`action`/`recording_header`/`record`/`run` 补 W144/W149 行号与文件上下文、`harness` 补 W147 `watch_snapshot`/`watch_restore`（js no-op）、重复 harness 行 `DR-01…DR-30`→`DR-01…DR-32` 并补 W148 `watch_bases` |
| CS-156 | W151 / VR-21：`selftest` 增第 16 类 `cross-target`——expected（`target=js`）与 observed（`target=native`）调 `evaluate` 必须报 `InvalidFormat` 4（VR-25 禁止跨 target 比对），同 target 等价对照必须 `pass`；`Tactic` 枚举/`id`/`parse`/`run_all`/`run_only`/帮助/CI 行数同步为 16 类；`selftest_test` 全量断言更新 + 专项 +1 则；CI selftest 步骤 16 行 + grep/JSON `cross-target` |
| CS-157 | W152 / M3 验收：skill 走查——逐条核对 `skills/port-unit`、`skills/review-diff`、`skills/record-fixture`、`skills/README.md`：无引导硬编码、跳过错误分支或回退原程序；修正 `skills/README.md` 命令约定（统一 `mba` 别名）与 `record-fixture` 非确定性改用 `record --nondeterministic`（避免手改 header 与 manifest 失配，MF-13）；补 2 条禁止项（port-unit：「删改录制 `expect`/删 `error` 用例」；review-diff 常见误判：「删报错用例」）；`milestones.md` 顶部状态与 M3「skill 走查」勾选同步（agent 30 分钟试用仍未勾选） |
| CS-158 | W153 / ER-12 / ER-13：`--diagnose` 诊断包——`model/diagnostics.mbt` 新增 `diagnostics_json`（`moonbit-anything/diagnostics@1`：schema/unit/target/manifest/counts/toolchain/moon_version_all/platform{os,arch}/recent_cases/env）、`diagnostics_recent_cases`（从 observed 与差异生成最近 20 条 case_id+状态，无差异 `matched`）与 `diagnostics_file()`；`env` 只保留 `TZ`/`LANG`/`NODE_ENV` 的存在性布尔，其它键丢弃（ER-13）；`cli_args` Diff/Gate 白名单加 `diagnose` + 帮助；`main` diff/gate 单 target 路径先写诊断包再退出（`--target all` + `--diagnose` → Usage 2）；`version_probe` 新增 `probe_moon_version_all_now`/`probe_platform_os_now`/`probe_platform_arch_now`；`diagnostics_test` +2 则；CI 新增 `diagnose pack` 步骤 |
| CS-159 | W154 / ER-10：进度级别 `-v` / `--verbose`——`parse_args` 识别短选项 `-v`（等价 `--verbose=true`，不进 positionals），`cli_args` 白名单仅 `diff`/`gate`/`record`/`replay` 接受 `verbose`（其它命令按 CS-17 `Usage` 2 并报 `--verbose`）+ 帮助；`main` 新增进度行助手（`progress_begin`/`progress_end`/`stage_progress_event`，格式 `moonbit-anything: 进度[<stage>] 开始` / `完成 <n>ms`，仅显式开启且非 `--json` 时写 stderr，ER-09/ER-15）；阶段接线：`record`、`replay`（`replay` 命令与 `diff`/`gate --replay`）、`build`/`test`（`gate_build_test`）、`compare`/`judge`（`model/evaluate` 新增 `stage_hook? : (String, String) -> Unit` 纯事件回调，`run_unit`/`evaluate_unit` 透传）；`cli_args_test` +1 则、`unit_test` +1 则（阶段事件顺序）；CI 新增 `verbose progress -v/--verbose` 步骤；`--trace` 轨迹级别由 W156 / CS-161 实现） |
| CS-160 | W155 / ER-12：`--diagnose` 覆盖错误退出路径——`main` 新增 `DiagnoseMode`（`g_diagnose`：enabled/written/unit/dir/prefetched moon 版本/`moon version --all`/os/arch/env 存在性）与 `diagnose_env_presence()`；diff/gate 单 target 分支在解析 dir/target 后登记上下文，`die_with` 入口调用 `write_diagnostics_on_error()` 尽力写出 `<unit>/diagnostics.json`（同 `diagnostics@1` schema；counts 全 0、recent_cases 为空、manifest 尽力读取可缺失为 null、写盘失败静默不掩盖原错误/退出码）；成功路径复用预取探测值并标记 `written` 避免重写；`--target all` + `--diagnose` 的 Usage 2 不写包；`diagnostics_test` +1 则（错误形态）；CI 新增 `diagnose pack on error exit` 步骤（diff invalid-format 4 与 gate contract-mismatch 4 两例） |
| CS-161 | W156 / ER-11：`--trace` 轨迹级别——`cli_args` Diff/Gate 白名单加 `trace` + 帮助（其它命令 Usage 2）；`model/action_trace.mbt` 新增 `trace_lines(recording_text, observed_text, diffs, timings)`（每个 action 一行：`case=<id> hit=<bool> ms=<n\|na> stdout=<len>:<hash12\|na> stderr=<len>:<hash12\|na>`；stdout/stderr 只取字节长度与 sha256 前 12 位（b64 先解码），绝不输出正文，ER-03/ER-11；录制动作顺序在前、extra observed 动作在后；missing 也成行；`ms` 仅在 timings 与 observed 动作数一致时给出）；`harness` `replay_to_observed_native`/`replay_stateful_*`/`replay_http_*` 新增可选 `timings? : Array[Int64]`（call/stateful/http 逐动作计时；js 桩同步）；`main` diff/gate `--replay` 传入 `replay_timings`，评估后把 trace 行写 stderr（`--json` 时仍写 stderr、不污染 stdout；`--target all` 互斥 Usage 2）；`action_trace_test` +2 则、`cli_args_test` +1 则；CI 新增 `trace per-action lines` 步骤（含 ER-11 不泄漏正文断言） |
| CS-162 | W157 / ER-11：`replay --trace`（录制驱动）——`cli_args` Replay 白名单加 `trace` + 帮助（其它未接命令仍 Usage 2）；`main` replay 命令拒绝 `--plan` + `--trace`（Usage 2，不写输出）；录制驱动回放把 `replay_timings` 传给 `replay_to_observed_native`，写盘后用 `diff_recordings(recording, observed)` 求差异集合并调 `@model.trace_lines` 把逐 action 轨迹行写 stderr（`hit` = observed 相对录制无差异；`ms` 为逐动作实测；不打印正文）；`--json` 时 stdout 仍为 `replay@1`；CI 新增 `replay --trace` 步骤（含失配端口 `hit=false` 与 `--plan` 互斥断言） |
| CS-163 | W158 / CS-42：`--float-tolerance <n>` 扩展到 `drift`/`mutate`/`bench`——`cli_args` Drift/Mutate/Bench 白名单加 `float-tolerance` + 帮助；`main` 三命令用 `resolve_float_tolerance`（非法 → Usage 2）并透传到所有 `diff_recordings` 调用（drift 1 处、mutate 基线/变异体/drop-action 3 处、bench 1 处）；`coverage` 仍不接受（不做值比较，口径不变）；`cli_args_test` +1 则；CI 新增 `float tolerance for drift/mutate/bench` 步骤（数值 n=1.0 vs 1.01 基线：默认 baseline_ok=false / `--float-tolerance 0.05` baseline_ok=true；drift/bench 带容差正常） + failure paths 非法容差 → 2 |
| CS-164 | W159：`drift` 对齐诊断能力——`cli_args` Drift 白名单加 `trace`、`diagnose` + 帮助；`main` 抽取 `diagnose_begin`/`write_diagnostics_success` 共用助手（diff/gate/drift 复用）；drift 传 `drift_timings` 给 `replay_to_observed_native`，差异算完后写 `trace_lines` 轨迹行到 stderr（`hit` = 原程序重放相对录制无差异；`--json` 仍写 stderr；不打印正文）；`--diagnose` 成功写诊断包（counts=cases/matched/drifted、recent_cases 取重放 observed 与差异），错误退出（2/3/4）经 `die_with` 落零计数包；`cli_args_test` +1 则；CI 新增 `drift --trace and --diagnose` 步骤（命中/漂移 `hit=false` diff=1/坏录制错误路径） |
| CS-165 | W160：`--diagnose` 扩展到 `confidence`/`next`——`cli_args` Confidence/Next 白名单加 `diagnose` + 帮助；`main` 新增 `diagnose_observed_text` 助手（尽力读单 target observed 供 recent_cases）；两命令在 dir 解析后调用 `diagnose_begin`（错误退出经 `die_with` 落零计数包），成功路径用 `evaluation.counts()` 与 `evaluation.cases()` 经 `write_diagnostics_success` 写诊断包（confidence 用 `conf_manifest` 摘要、next 用已加载 `manifest` 摘要）；`cli_args_test` +1 则；CI 新增 `diagnose pack for confidence and next` 步骤（成功 counts/case_id + 坏录制错误路径零计数） |
| CS-166 | W161：扩展性地基——`cli_args.mbt` 引入 `command_specs()` 命令元数据单表（命令→选项白名单+帮助行），`allowed_flag_names`/`Command::all()`/`help_text` 均由表派生（20 子命令；新增项改一处）；`help_text` 补齐此前遗漏的 `--accept-known-diffs`/`--max-report`/`--report-junit|tap|sarif|ctrf`/`--save-cases`/`--synthetic`；`cli_args_test` 增守卫：每个白名单/全局选项必须出现在 help_text 且每个已实现子命令可 parse/to_string 回环；`model/version.mbt` 新增 `mbt_any_version()` 唯一版本来源（替换 main 12 处 `"0.0.1"` 字面量）；`cmd/moonbit-anything/support.mbt` 新增 `resolve_unit_paths`（9 处重复的 target 路径 match 收敛）；新增 `docs/02-architecture/extending.md` 扩展清单与预留扩展点 |
| CS-167 | W162：选项类型化解析——`cli_args.mbt` 新增 `flag_specs()`（全部 45 个选项的 `bool`/`value` 类型表）与 `flag_kind_name(name)`；`parse_args` 按类型解析：布尔选项只记 `"true"` 且不吞后续位置参数（如 `diff --strict hello` 现在正确解析 unit=hello），取值选项缺值或下一 token 以 `--` 开头 → `Usage` 2 且消息为 `选项 --<name> 需要取值`；`cli_args_test` +1 则（布尔/取值/缺失值/全部白名单选项已登记 + `flag_kind_name`）；零行为变更（既有合法调用完全兼容） |
| CS-168 | W163：`cmd` 基础层拆分——进度/诊断助手移到独立文件 `cmd/moonbit-anything/observability.mbt`（`ProgressMode`/`progress_*`/`DiagnoseMode`/`diagnose_*`/`write_diagnostics_*`），`main.mbt` 专注编排；`support.mbt` 新增 `resolve_dir_for(parsed, unit)`（收敛 14 处重复 `match parsed.flag("dir")`）并接收 `optional_single_target`；行为不变（纯重构），为按命令拆分 `main.mbt`/新命令复用铺路 |
| CS-169 | W164：`cmd` 命令层继续拆分 + 路径规则下沉 model——只读/工具类子命令 `info`/`selftest`/`trace`/`inputs`/`doctor`/`scan` 从 `main.mbt` 迁到 `cmd/moonbit-anything/commands_utility.mbt`（`cmd_info`/`cmd_selftest`/`cmd_trace`/`cmd_inputs`/`cmd_doctor`/`cmd_scan`），`main.mbt` 只留分发；unit 目录/录制路径规则提取为 model 纯函数 `resolved_unit_dir(parsed, env_root, unit)` / `default_unit_recording_paths(fs, dir)` / `unit_recording_paths(fs, dir, unit, target_opt)`（`support.mbt` 助手与 main 包装改委托，行为不变）；新增 model 单测 `paths_test` 1 则 + `target_paths_test` 1 则 |
| CS-170 | W165：`cmd` 证据/分析类子命令迁出——`coverage`/`confidence`/`next`/`drift` 从 `main.mbt` 迁到 `cmd/moonbit-anything/commands_evidence.mbt`（`cmd_coverage(parsed, path_roots)` / `cmd_confidence` / `cmd_next` / `cmd_drift`），`main.mbt` 只留分发；`main.mbt` 降至 2,995 行；行为不变（纯重构） |
| CS-171 | W166：`cmd` 证据强度类子命令迁出——`contract`/`reduce`/`mutate`/`bench` 从 `main.mbt` 迁到 `cmd/moonbit-anything/commands_quality.mbt`（`cmd_contract(parsed)` / `cmd_reduce(parsed, path_roots)` / `cmd_mutate(parsed, path_roots)` / `cmd_bench(parsed, path_roots)`），`main.mbt` 只留分发并降至 2,425 行；行为不变（纯重构） |
| CS-172 | W167：`cmd` 运行/捕获类子命令迁出——`bridge`/`fuzz`/`replay` 从 `main.mbt` 迁到 `cmd/moonbit-anything/commands_runtime.mbt`（`cmd_bridge(parsed)` / `cmd_fuzz(parsed, path_roots)` / `cmd_replay(parsed, path_roots)`），`main.mbt` 只留分发并降至 1,940 行；行为不变（纯重构） |
| CS-173 | W168：`cmd` 录制类子命令迁出——`record` 从 `main.mbt` 迁到 `cmd/moonbit-anything/commands_record.mbt`（`cmd_record(parsed, path_roots)`），`main.mbt` 只留分发并降至 1,588 行；行为不变（纯重构） |
| CS-174 | W169：`cmd` 核心裁决类子命令迁出——`diff`/`gate` 共享分支从 `main.mbt` 迁到 `cmd/moonbit-anything/commands_diff.mbt`（`cmd_diff_gate(parsed, path_roots)`，命令名取自 `parsed.command()`），`main.mbt` 只留分发并降至 1,004 行；至此 20 个子命令实现全部迁出 main；行为不变（纯重构） |
| CS-175 | W170：`cmd` 命令头上下文 `UnitContext`——`support.mbt` 新增 `UnitContext`（unit/dir/fs/target）与 `unit_context(parsed)` / `UnitContext::with_target(parsed, command)`，收敛 `commands_*.mbt` 中 10 个子命令（coverage/confidence/next/drift/reduce/mutate/bench/fuzz/bridge/scan）重复的 `<unit>` 位置参数解析、`g_error_mode.unit` 回填、目录与文件系统解析及单 target 校验/回填；行为不变（保留各命令诊断/校验顺序） |
| CS-176 | W171：动作种类封闭集 `ActionKind`——`model/action_kind.mbt` 新增 `pub(all) enum ActionKind { Call, Ctor, Method, Http }` 与 `to_string`/`parse`/`is_stateful`；`action.mbt`（`t` 校验）、`replay.mbt`（`recording_is_stateful`/`recording_kind_of`/`parse_stateful_actions`/`stateful_request_line`）、`fuzz.mbt`（录制种类判定）改为枚举分发，新增种类时由编译器强制补齐；新增 `action_kind_test` 2 则 |
| CS-177 | W172：动作种类枚举分发收尾——`action.mbt`（RF-13 call 校验、RF-27/28 ctor/method handle 校验）、`bridge.mbt`、`replay.mbt`、`http_replay.mbt`（4 处）、`stateful_plan.mbt`（2 处）、`stateful_reduction.mbt`（2 处）、`input_set.mbt`（2 处）、`input_seed.mbt`（3 处）、`fuzz.mbt`（1 处）剩余 `call`/`ctor`/`method`/`http` 字符串比较全部改 `ActionKind::parse` 枚举分发；错误消息与行为不变；`next.mbt` 的录制类型（call/http/stateful）与输入集 kind（argv/stateful/http）为独立封闭集未纳入 |
| CS-178 | W173：平台边界策略 ADR-0018（`#cfg` 维持到第三后端前）——`docs/adr/0018-platform-boundary-strategy.md`：基线 `src`+`cmd` 共 121 处 `#cfg`；规则=平台能力只允许既有平台模块/成对同签名/业务纯函数不得新增/预算只减不增；触发条件=第三后端声明、fake harness override、预算连续两波上升 → 必须先做 `virtual` spike（按 [S-19]，尚未在本仓库验证）再另立 ADR；architecture §1.5 与 extending §6 同步；无代码/测试变更 |
| CS-179 | W174：录制类型封闭集 `RecordingKind`——新增 `model/recording_kind.mbt`（`pub(all) enum RecordingKind { RecordingCall, RecordingHttp, RecordingStateful }` + `to_string`/`parse`/`of_action`（ActionKind → RecordingKind））；`replay.mbt` 新增 `recording_kind_enum_of`（`recording_kind_of` 改为其 `.to_string()` 向后兼容）；`next.mbt` `plan_next_steps(kind? : RecordingKind)` 三处按类型选模板改穷尽 match；`commands_evidence` next 改用 `recording_kind_enum_of`；`recording_kind_test` 2 则 |
| CS-180 | W175：输入集 kind 封闭集 `InputKind`——新增 `model/input_kind.mbt`（`pub(all) enum InputKind { InputArgv, InputStateful, InputHttp }` + `to_string`/`parse`）；`input_set.mbt`（kind 分类与输出）与 `input_seed.mbt`（`seed_is_http`/`kind_seen : InputKind?` 混用检测与输出）改枚举分发；错误消息与产物不变；`input_kind_test` 1 则 |
| CS-181 | W176 / RF-21 / DR-09 / DR-16：`input.stdin` 路径占位符闭环——`model/record.mbt` `placeholder_action_input` 对 `input.stdin` 非空字符串用 `placeholder_path_with` 替换为 `$HOME`/`$ROOT`/`$TMP`（同 Windows 变体规则）；`harness/replay.mbt` one-shot（`run_one_shot` 增 `stdin_text?` 覆盖）与计划回放（`resolved_stdin`）在启动前用 `restore_path_placeholders` 还原；`record_test` 既有样例补 stdin 断言、`harness/replay_test` +1 则（native，子进程回显 stdin）；错误/产物其它字段不变 |
| CS-182 | W177 / ER-11：`--trace` 扩展到 `confidence`/`next`——`cli_args` Confidence/Next 白名单加 `trace` + 帮助（其它未接命令仍 Usage 2）；`commands_evidence` 两命令读取录制与 observed（`diagnose_observed_text`）后用 `trace_lines(recording, observed, evaluation.cases(), [])` 逐 action 写 stderr（`hit` = 相对评估差异；无逐动作计时 `ms=na`；`--json` 时仍写 stderr）；`cli_args_test` +1 则；CI 新增 `trace for confidence and next` 步骤 |
| CS-183 | W178：`diff`/`gate` 的 `--target` 语法下沉 model——新增 `model/target_mode.mbt`（`TargetMode`（`is_all`/`single`）+ `resolve_target_mode(parsed)`：缺省/js/native/all 与 `--replay`/投影/`--diagnose`/`--trace` 互斥、wasm-gc/未知 → `Usage` 2，消息不变）；`commands_diff.mbt` 改用该纯函数；`target_mode_test` 2 则 |
| CS-184 | W179：`record` 命令头解析下沉 model——新增 `model/record_mode.mbt`（`pub(all) enum RecordMode { RecordProxy, RecordInputs, RecordObserved }` + `to_string`/`parse`/`is_proxy`/`is_inputs`；`RecordPlan`（`entry`/`observed`/`mode`）+ `resolve_record_mode(parsed)`（`--http-proxy` 与 `--inputs` 互斥）；`resolve_record_plan(parsed)`（模式互斥 → `--entry` → `--observed`，缺省消息按模式区分与旧一致）；`record_mode_flag_error(parsed, mode)`（`--target` 仅 proxy/inputs、`--save-cases`/`--synthetic` 仅 proxy，按模式返回首条错误）；`commands_record.mbt` 改用这些纯函数（`record@1` 的 `mode` 用 `RecordMode::to_string`）；`record_mode_test` 3 则 |
| CS-185 | W180：`record` 可选项解析下沉 model——新增 `model/record_options.mbt`（`RecordOptions`（watch_files/clock/nondeterministic/port/port_target/created_at/bridge_json/input_source_json）+ `resolve_record_options(parsed, existing)`：`--watch-files`/`--nondeterministic` 显式优先否则保留既有 manifest，`--pin-clock` 校验归一，`port`/`port_target`/`created_at`/`bridge`/`input_source` 保留既有 manifest）；`commands_record.mbt` 改用纯函数；`record_options_test` 3 则 |
| CS-189 | W182：CLI 数值选项解析下沉 model——新增 `model/numeric_options.mbt`（`resolve_timeout`（`--timeout`，缺省 30000）、`resolve_budget`（`--budget`，缺省 50）、`resolve_repeat`（`--repeat`，缺省 3、范围 1..100）、`resolve_per_input`（`--per-input`，缺省 3）：未提供返回默认值，非法/非正/越界 → `Usage` 2 且消息与旧实现一致）；`commands_diff.mbt`（`--replay` 超时）、`commands_runtime.mbt`（`replay` 超时、`fuzz` `--per-input`）、`commands_evidence.mbt`（`drift` 超时）、`commands_quality.mbt`（`reduce` `--budget`/`--per-input`、`bench` `--repeat`）改用纯函数，`main.mbt` 删除 `fuzz_per_input` 助手；`cmd/moonbit-anything/moon.pkg` 的 `core/string` 移入 `#cfg(target="js")` 导入；`numeric_options_test` 2 则 |
| CS-190 | W183：`fuzz`/`replay` 必填项与选项组合校验下沉 model——新增 `model/fuzz_options.mbt`（`FuzzOptions`（`plan_path`/`entries`/`json_output`）+ `resolve_fuzz_options(parsed)`：`--plan` 缺省 → `Usage` 2「fuzz 需要 --plan <输出路径>」，`--original`/`--port` 只给一个 → `Usage` 2「fuzz 的 --original 与 --port 必须同时提供」，`--json` 未同时提供回放对 → `Usage` 2「fuzz 的 --json 需要 --original 与 --port」）与 `model/replay_options.mbt`（`ReplayOptions`（`recording_path`/`entry`/`out_path`）+ `resolve_replay_options(parsed)`：缺录制路径/`--entry`/`--out` → `Usage` 2 同旧消息；`validate_replay_trace(parsed)`：`--trace` 与 `--plan` 互斥 → `Usage` 2 同旧消息）；`commands_runtime.mbt` 的 `cmd_fuzz`/`cmd_replay` 改用这些纯函数（校验顺序与消息不变）；`fuzz_options_test`/`replay_options_test` 各 2 则 |
| CS-191 | W184：`reduce`/`bench`/`drift`/`inputs` 必填项与数值选项统一收口——新增 `model/command_options.mbt`（`ReduceOptions`（original/port/out_path/budget/per_input）+ `resolve_reduce_options`（校验顺序 `--original`→`--port`→`--out`→`--budget`→`--per-input`）；`BenchOptions`（original/port/repeat）+ `resolve_bench_options`；`DriftOptions`（original/timeout_ms）+ `resolve_drift_options`；`InputsOptions`（seed/unit/out_path）+ `resolve_inputs_options`（空白值视为缺失））；`commands_quality.mbt`（reduce/bench）、`commands_evidence.mbt`（drift）、`commands_utility.mbt`（inputs）改用这些纯函数（校验顺序与消息不变）；`command_options_test` 4 则 |
| CS-192 | W185：`obligations` 从预留列表实现（CS-186 流程）——`obligations <unit> [--dir <dir>] [--root <dir>] [--target <js\|native>] [--strict] [--json]`；`model/obligations.mbt`（`ObligationsReport` + `build_obligations_report` + `obligations_summary_line`）从 `Coverage`/证据/fuzz/契约校验推导 12 条义务（`observed`、`error-branches`、`dimension:argv\|stdin\|env`、`surface:files\|http\|exit\|stdout\|stderr`、`new-input`、`contract`；无动作 → `excluded`；无观测不得 `proven`；fuzz 未跑或 `mismatches>0` → `unproven`；契约未签名 → `unproven`）；存在 `unproven` → 退出码 1，否则 0；`cli_args` 新增 `Command::Obligations`（白名单 dir/root/json/target/strict，`is_reserved_command` 移除 obligations）；`commands_evidence.mbt` `cmd_obligations(parsed, path_roots)`；`obligations_test` 2 则、`cli_args_test` 扩展（命令数 21） |
| CS-193 | W187：`prove` 从预留列表实现（CS-186 流程 / ADR-0019）——`model/proof.mbt`（`ProofReport` + `build_proof_report`：硬条件=契约已签通过 + 评估非 fail/error + `obligations` 无 `unproven`（含 `build`）；`proof@1` 字段 schema/unit/target/verdict/not_proven/obligations/build/evidence_refs/toolchain）；`model/obligations.mbt` 新增 `BuildEvidence`（checked/ok/target/detail）与 `build_obligations_report(build?)` 第 13 条 `build` 义务 + `ObligationsReport::unproven_lines`；`commands_evidence.mbt` `cmd_prove(parsed, path_roots)`（`--port`/`manifest.port` 时 `gate_build_test`，`--report` 写盘，`--json` 输出 proof@1）；`cli_args` 新增 `Command::Prove`（白名单 dir/root/json/target/port/strict/float-tolerance/accept-known-diffs/report）并从 `is_reserved_command` 移除；`proof_test` 3 则、`cli_args_test` 扩展（命令数 22、保留 3 个） |
| CS-194 | W188：`setup` 从预留列表实现（CS-186 流程）——`setup <unit> --dir <dir> --entry <path> [--root <dir>] [--target <js|native>] [--force] [--json]`；`model/setup.mbt`（`resolve_setup_target` 缺省 js / 仅 js|native；`setup_manifest_text` 生成 MF-01…MF-09 最小单行 manifest 骨架并被 `parse_manifest` 接受；`setup_report_json` 输出 `setup@1`）；`commands_utility.mbt` `cmd_setup(parsed)`（目标目录须已存在否则 `Io` 3；缺 `--entry`/`--target` 非法/已有 manifest 无 `--force` → `Usage` 2；写 `<dir>/manifest.json`）；`cli_args` 新增 `Command::Setup`（白名单 dir/root/entry/target/force/json）并从 `is_reserved_command` 移除（保留 `go`/`app *`）；`setup_test` 2 则、`cli_args_test` 扩展（命令数 23、保留 2 个）；W204 `--session` 同写 `session.json`（`setup_session_text` 可被 `parse_session_manifest` 接受，`setup_test` +1） |
| CS-195 | W189：CI 固化 `setup`/`obligations`/`prove` 证据——`.github/workflows/ci.yml` 新增步骤 `setup / obligations / prove evidence (CS-194 / CS-192 / CS-193)`：`setup` 写 `manifest.json` 且 `info` 可读（`setup@1`/`manifest@1` grep），重复 setup 无 `--force` → exit 2、`--force` → 0（W205 起首调带 `--session` 并断言 `session.json` 存在且含 `session@1`）；`obligations hello --json` → exit 1 且含 `obligations@1`/`unproven`；`prove hello --json` → exit 1 且含 `proof@1`/`verdict: not_proven`/`checked: false`；`prove --report` 写 `proof@1` 文件 |
| CS-196 | W190：`next` 建议纳入未证明义务——`model/next.mbt` `plan_next_steps` 新增可选 `unproven_obligations? : Int32`（>0 时在 `sign-contract` 后插入 `close-obligations`：reason 含未证明条数，命令 `moonbit-anything obligations <unit> --dir <dir> [--target T] [--strict] --json`）；`commands_evidence.mbt` `cmd_next` 用 `analyze_unit_coverage` + `build_obligations_report` 计算未证明数（契约校验一次并复用）；`next_test` +1 则 |
| CS-197 | W191：`selftest` 增第 17 类 `fake-proven`——`Tactic::FakeProven`（id `fake-proven`，parse/run_all/run_only；`--only fake-proven`）；`run_tactic` 构造 pass 评估 + 空覆盖 + `FuzzSummary::none` + `contract_signed=false` + `BuildEvidence(false,false,"js","")` 调 `build_proof_report`，必须 `verdict != proven` 且 `not_proven[]` 含 `contract：`/`build：`（ADR-0019 / CS-188），否则 Accepted；`selftest_test` 全量改 17 类 + 专项 +1 则、`cli_args` 帮助 17 类；CI selftest 步骤断言 17 行 + grep `fake-proven` |
| CS-198 | W209：`app replay` 实现前规格（CS-186 流程；ADR-0020 / DR-33…DR-35 / RF-54 / RF-55）——`app replay <unit> [--dir <dir>] [--root <dir>] [--out <path>] [--timeout <ms>] [--json]`；读 `<unit>/session.json`（`load_session_manifest`：缺失 `Io` 3、格式/unit 不符 4）与会话录制 `recording.jsonl`（`session_validate_recording`：空/header unit·target 不一致/路由失败 4）；按 `session_replay_inputs` 的 entries 顺序逐入口顺序回放、不并发（DR-33），每入口用单入口录制文本与既有 native 回放器（call 录制；`.js/.mjs/.cjs` 经 node、其余直接按可执行入口 DR-25；`--timeout` 缺省 30000 走 `resolve_timeout`）；逐入口 observed 经 `session_merge_observed` 按 entries 顺序合并并逐行写 `entry`（DR-34），原子写 `--out`（缺省 `<unit 目录>/observed.jsonl`；`--out` 指向 `session.json`/`recording.jsonl` → Usage 2）；比较与裁决沿用 `diff_recordings`+`evaluate` 同源口径（不得自造 pass）：pass → 0、fail → 1、Usage 2、Io/Toolchain 3（含 js 后端、回放器启动失败）、InvalidFormat 4；`--json` 输出 `app-replay@1`（`{schema, unit, target, verdict, counts, entries:[{name, kind, path, cases}], observed, not_proven}`）；人读输出 `app replay: unit=… target=… verdict=… entries=… cases=…` + 逐入口 `  entry <name> (<kind>) cases=<n>` 行；`app record` 与 `go` 仍保留（exit 2），`app` 后未知子命令 → Usage 2；实现后 `app replay` 移出 §3 保留列表（保留 `go`、`app record`） |
| CS-199 | W210：`app replay` 从预留列表实现（CS-186 / CS-198 / ADR-0020）——新增 `model/app_replay.mbt`（`resolve_app_subcommand`：`app replay` → 位置参数下标 2，裸 `app`/`app record`/未知子命令 → Usage 2；`app_replay_output_path` 缺省 `<dir>/observed.jsonl` 且拒绝指向 `session.json`/`recording.jsonl`；`app_replay_report_json` 输出 `app-replay@1`；`app_replay_summary_line`/`app_replay_entry_line` 人读行）；`cli_args` 新增 `Command::App`（`command_specs()` 白名单 dir/root/out/timeout/json + 帮助）、`parse_args` 识别 `app replay` 子命令、`is_reserved_command` 仅保留 `go`（`app record` 由子命令解析报未实现）；`cmd/moonbit-anything/commands_app.mbt` `cmd_app(parsed, path_roots)`：`load_session_manifest` → 读 `recording.jsonl` → `session_replay_inputs` 按 entries 顺序逐入口调用 `@harness.replay_to_observed_native`（`resolve_timeout`，默认 30000）→ `session_merge_observed` 合并并标 `entry` → `@harness.write_replay_output` 原子写 `--out` → `@model.evaluate` 同源裁决（pass→0、fail→1；Usage 2 / Io·Toolchain 3 / InvalidFormat 4）；`cli_args_test` 命令数 24 与保留命令更新；`app_replay_test` 3 则 |
| CS-200 | W211：CI 固化 `app replay` 证据——`.github/workflows/ci.yml` 新增步骤 `app replay session evidence (CS-199 / CS-198 / ADR-0020)`：`.ci-app/hello` 复用 `examples/hello/recording.jsonl` 与 session（entry main → `examples/hello/port.js`），断言 `app replay --json` exit 0 与 `app-replay@1`/`verdict: pass`/`cases: 1` 及 observed 行含 `entry: main`；错误入口（`.ci-app/wrong.js`）→ exit 1 与 `verdict: fail`；`app record` → exit 2；`--out session.json` → exit 2 |
| CS-201 | W212：`examples/app-session/` 多入口会话样例与 CI——两个 Node 入口（`web`/`api`，各一条 `call` 动作带 `entry`）；`session.json`（`session@1`）声明入口顺序与路径；`observed.jsonl` 由 `app replay` 生成、`contract.json` 由 `contract --write` 签名；CI 步骤 `app-session example (multi-entry session@1; CS-201)` 断言 `app replay --json` exit 0（`app-replay@1`/`verdict: pass`/`cases: 2`/entries web·api/observed 含 `entry`）、`diff` pass、`contract` ok |
| CS-202 | W213：会话证据在 `run_unit` 中一致化校验——unit 目录存在 `session.json` 时，`diff`/`gate`/`confidence`/`next` 加载的录制与 `observed.jsonl` 均经 `validate_session_if_present`（`load_session_manifest` + `session_validate_recording`）校验：header unit/target 与 session 一致、动作 `entry` 属于 entries、多入口会话缺省 `entry` → `InvalidFormat` 4（DR-34）；无 `session.json` 时无操作（既有单入口 unit 行为不变） |
| CS-203 | W214：会话一致性守卫扩展到覆盖/义务/证明证据路径——`analyze_unit_coverage`（`coverage`/`obligations`/`prove`/`confidence`/`next` 共用）在读取录制与 observed 后调用 `validate_session_if_present`（存在 `session.json` 时校验 header/entry；非法 → `InvalidFormat` 4）；无 `session.json` 时无操作 |
| CS-204 | W215：会话守卫覆盖剩余证据读取命令——`drift`/`reduce`/`bench`（录制）与 `mutate`（录制+observed）在读取证据后调用 `validate_session_if_present`；存在 `session.json` 时非法 header/entry → `InvalidFormat` 4；无 `session.json` 无操作 |
| CS-205 | W216：`app record` 实现前规格（CS-186 流程；ADR-0020 / RF-54 / RF-55）——`app record <unit> --dir <dir> --observed <observed.jsonl> [--json]`；要求 `session.json`（`load_session_manifest`）；观测先经 `session_validate_recording`（header unit/target 与 entry 归属；多入口缺省 entry → 4）；经 `record_from_observed` 生成 `<dir>/recording.jsonl`（动作行保留 `entry`，RF-25）与 `<dir>/manifest.json`（`entry.path` 取 `entries[0].path`，`watch_files`/`clock` 取 session，已有 manifest 的 targets/recordings/created_at/nondeterministic 保留）并写 `contract.json`（签名录制+manifest）；`--json` 输出 `app-record@1`（`{schema,unit,target,actions,recording,manifest,contract}`）；退出码 0 成功/2 Usage/3 Io·Toolchain/4 InvalidFormat；`--observed` 缺失 → Usage 2；不接受 `--out`/`--timeout`（Usage 2）；`go` 仍保留 |
| CS-206 | W217：`app record` 从预留列表实现（CS-186 / CS-205 / ADR-0020）——`ParsedArgs` 增 `subcommand` 字段与访问器（`app` 子命令名）；`resolve_app_subcommand` 接受 `record`；`cli_args` App 白名单加 `observed`、帮助更新，保留命令仅剩 `go`；`model/app_replay.mbt` 增 `app_record_report_json`/`app_record_summary_line`；`commands_app.mbt` `cmd_app` 分派 `record`/`replay` 并新增 `cmd_app_record`（session 校验 → `record_from_observed` 保留 `entry` → 写 recording/manifest/contract；`--out`/`--timeout` 拒绝）；`app replay` 拒绝 `--observed`；`cli_args_test` +1 则、`app_replay_test` 更新 +1 则 |
| CS-207 | W218：CI 固化 `app record` 证据——`.github/workflows/ci.yml` 新增步骤 `app record session evidence (CS-207 / CS-206 / ADR-0020)`：将 `examples/app-session/session.json` 与 `observed.jsonl` 复制到 `.ci-app-record/unit`，执行 `app record --observed ... --json` 断言 `app-record@1`/`actions: 2` 与生成 `recording.jsonl` 保留 `entry`（web/api）；`diff` pass；`contract` ok；缺 `--observed` → exit 2 |
| CS-208 | W219：`record --observed` 会话守卫——unit 目录存在 `session.json` 时，`record --observed` 在生成录制前调用 `validate_session_if_present` 校验观测的 header unit/target 与动作 `entry` 归属（多入口缺省/未知 entry → `InvalidFormat` 4）；`--inputs`/`--http-proxy` 路径不改变；无 `session.json` 无操作 |
| CS-209 | W220：`go` 实现前规格（CS-186 流程；ADR-0009 / ADR-0010）——`go <unit> --dir <dir> --entry <path> (--observed <observed.jsonl> \| --inputs <input-set.json>) [--root <dir>] [--target <js\|native>] [--watch-files <csv>] [--nondeterministic <csv>] [--pin-clock <iso>] [--port <port-dir>] [--strict] [--float-tolerance <n>] [--accept-known-diffs <n>] [--bridge] [--bridge-out <dir>] [--json]`；仅 native（js → Toolchain 3）；按 `record →（--bridge 时）bridge → gate` 顺序调用同 CLI 二进制（参数数组直传、无 shell）；任一步非 0 即停并原样透传退出码（后续不执行）；`record` 参数透传 `--entry`/`--observed` 或 `--inputs`/`--watch-files`/`--nondeterministic`/`--pin-clock`/`--dir`/`--root`；`bridge` 参数 `<unit> --dir --root? --out <bridge-out\|moonbit-anything/port> --force`；`gate` 恒带 `--json`（+ `--dir`/`--root`/`--target`/`--port`/`--strict`/`--float-tolerance`/`--accept-known-diffs`），其 `verdict` 必来自可解析的 gate `report@1`（解析失败/无 verdict → InvalidFormat 4，不得自造 pass）；`--json` 输出 `go@1`（`{schema,unit,target,verdict,steps:[{name,exit}],gate: report@1\|null}`，未执行 gate 时 `verdict=null`）；`--observed`/`--inputs` 缺失或同时给出 → Usage 2；缺 `--entry` → Usage 2；退出码：透传首个非零步骤（gate 0/1/2/3/4），spawn 失败 → Toolchain 3 |
| CS-210 | W221：`go` 从预留列表实现（CS-186 / CS-209 / ADR-0009 / ADR-0010）——`cli_args` 新增 `Command::Go`（25 子命令）、`bridge`/`bridge-out` 选项登记、保留命令清零；`model/go_plan.mbt`（`resolve_go_mode`/`go_record_args`/`go_bridge_args`/`go_gate_args`/`go_gate_report`/`go_report_field_string`/`go_report_json`）；`commands_go.mbt` `cmd_go`（仅 native；`go_runner.mbt` 经 `@proc_capture.run` 顺序调用自身 record →（--bridge）bridge → gate；首错透传退出码；gate 恒带 `--json`，解析 report@1 取 verdict，不可解析 → 4；`--bridge` 自动建 `out/src`）；`go@1` 与人读输出；`go_plan_test` 3 则、`cli_args_test` +1 则 |
| CS-211 | W222：CI 固化 `go` 编排证据——`.github/workflows/ci.yml` 新增步骤 `go orchestration evidence (CS-211 / CS-210 / CS-209)`：复制 examples/app-session 的 session.json/observed.jsonl 到 `.ci-go/unit`，执行 `go ... --observed ... --bridge --bridge-out .ci-go/port --json` 断言 `go@1`/`verdict: pass`/steps record·bridge·gate 与 `.ci-go/port/src/port.mbt` 生成；缺 `--observed`/`--inputs` → exit 2 |
| CS-212 | W223：会话义务口径——存在 `session.json` 的 unit 在 `obligations`/`prove`（及 `next` 的义务探测）中附加义务 `session:entries`（surface `session`）：全部入口在录制中至少有 1 条动作 → `proven`（证据列出各入口动作数），存在无动作入口 → `unproven`（列出缺失入口名）；无 `session.json` 时不出现该义务；`model/session.mbt` 新增 `load_session_entry_counts(fs, dir, unit)`（读 `recording.jsonl` 并经 `session_validate_recording` 得到各入口动作数；无 session → `None`）；`cmd_next`/`cmd_obligations`/`cmd_prove` 均传入 `session_entries?`；`obligations_test`/`session_test` 各 +1 则 |
| CS-213 | W224：CI 断言会话义务——`app-session example` 步骤追加 `obligations app-session --json`（期望 exit 1 因仍有 unproven 义务）并断言输出含 `session:entries` 与 `entries=2 全部有动作` 证据 |
| CS-214 | W227：`unicode-normalization` 声明维度并实现 NFC（VR-24）——新增 `model/unicode_norm.mbt`（Canonical Decomposition/Canonical Ordering/Canonical Composition，含 Hangul 算法；ASCII 快速路径）与生成数据 `unicode_norm_data.mbt`（Unicode 15.1.0：922 ccc / 2061 decomp / 944 comp pairs，[S-52]）；`recording_header.known_nondeterminism_dimensions` 重新纳入 `unicode-normalization`（错误消息允许集动态列出）；`compare.mbt` 在录制/观测 header 声明 `unicode-normalization` 时于 `compare_expect` 前对 expect JSON 字符串叶子与对象键做 NFC（`unicode_nfc_json`），未声明时仍严格按码点（`--strict` 不关闭该维度）；`unicode_norm_test` 2 则（分解/组合/排序/Hangul/组合排除 + 声明/未声明 compare 对照 + 维度解析）；CI failure path 改为“合法维度 + 未知维度仍 2” |
| CS-215 | W228：Unicode NFC 规范符合性验证——新增 `unicode_norm_conformance_test.mbt`（[S-53] Unicode 15.1.0 `NormalizationTest.txt` 每 19 行抽样 1004 行），逐行断言 `c2 == NFC(c1) == NFC(c2) == NFC(c3)` 与 `c4 == NFC(c4) == NFC(c5)`；结果全部通过 |
| CS-216 | W230：来源/测试待补项关闭——`sources.md` S-54（scratch 模块 `moon add moonbitlang/async` exit 0，下载 0.22.11）关闭 registry 安装项；`testing-strategy.md` 以实测关闭多包 `moon test` 汇总单条末尾行语义与平台层 fake 边界对账 2 项 |
| CS-217 | W231：大录制性能基线与 wasm-gc 探针——新增 `perf_large_test.mbt`（10000 条动作解析+比对+裁决 < 30s，防量级回归；整测试套件实测 js 3.6s / native 5.7s）；`architecture.md` §6 大录制项勾选（流式处理仍未实现）；wasm-gc 探针：`moon build --target wasm-gc --release` 产出 `_build/wasm-gc/release/build/wasmprobe.wasm`、`moon run --target wasm-gc .` exit 0（Node/wasmtime 直接加载与启动开销仍留待测） |
| CS-218 | W232：wasm-gc 产物 Node 加载与启动开销探针（S-55）——scratch `probe/wasmprobe` 构建 `wasmprobe.wasm`（357 B）；Node 24.18.0 `WebAssembly.Module` 加载：imports=`spectest.print_char`、exports=`_start`；以 `print_char` 桩实例化并调 `_start` 输出 `wasm-gc-ok`；编译 0.286 ms、实例化+启动 0.013 ms（100 次均值，小模块仅作量级参考）；`architecture.md` §6 对应项勾选（wasmtime 与大模块开销仍留待测） |
| CS-219 | W233：关闭 OpenSSL Windows 分发待补项——核查本机工具链 `core/async/tls` 源码（S-56）：`openssl.mbt` 全部 `#cfg(not(platform="windows"))`，Windows 使用系统 Schannel（`schannel.mbt` `extern "C" moonbit_rt_schannel_*`）+ wasm 使用 `tls.wasm.mbt`；Windows 上不依赖 OpenSSL 分发；同步 `sources.md`/`architecture.md` §6 |
| CS-220 | W234：剩余未验证项对账——① 学术来源：S-57（McKeeman 1998）、S-58（FoundationDB CACM 2023 / SIGMOD 2021 §4），关闭 `differential-testing-method.md` §8 两项；② OSC 2026 规则核对（S-59 官网页面与站点源码）：申报 4/29–7/12、验收 7/13–17、决赛 8/4–14（线下终审 8/13–14）、线下展示 8/16；4~10k LOC 为参考、有效工作量只计 4/29 后新增、验收需公开仓库/README/可运行示例/CI/测试/mooncakes.io 发布；`contest-fit.md` §5 截止与公网 demo 两项勾选，多仓库/测试与生成代码 LOC 口径/GitLink 与 GitHub 是否二选一标注需主办方确认，§1/§2/§6 现状更新（样例 9、测试 506/526、已有 .git、27,548 源码行 + 15,066 测试行 S-60）；③ `architecture.md` §6：`main.mbt` `gate_build_test` 对 build/test 各设 300000 ms（非总预算）、无资源上限、单次 gate 顺序执行；scratch 探针 S-61 热构建双并发 exit 0、冷构建双并发阻塞于 `_build/.moon-lock`（同目录并发需外部串行化）；④ `binding-strategy.md` §6：Windows 进程协议管道项勾选（native 526/526 含 proc_capture/harness 子进程管道测试），js ESM 开销、桩签名覆盖、10k JSON 序列化占比留未验证 |
| CS-221 | W235：binding-strategy §6 三项前瞻验证与修复——① js ESM 导出：`pkgtype(kind: "foreign_library")` + `#export_name` 在 0.1.20261218 本机实测通过，`moon build --target js --release` 产出 ESM `src.js` 与带签名 `src.d.ts`（S-62）；Node 24.18.0 首次加载 3.04 ms、缓存后 0.003–0.012 ms，500k 次调用 1.05–6.96 ms（2.1–13.9 ns/次，与纯 JS 基线同量级，无 >1 ms 额外开销）；② 桩签名推导：混合动态/重载夹具（S-63）生成 13 个桩、参数槽 14 个中 typed 8（57%）/Json 6（43%）、`UNTYPED.md` 5 条，默认导出被忽略，重载拍平 `parse/parse_2/parse_3`；修复 `ir_infer_type` 先判 `[]` 后判前缀（`string[]` 此前被误归 `String`，现 `Array[Json]`，BG-11；既有 `ir_extract_test` 扩展断言）；③ 10k JSON 序列化：`perf_large_test` 扩展测 stringify（S-64），js 总 270 ms/序列化 19 ms（7%）、native 总 806 ms/序列化 26 ms（3%），新增 `serialize_elapsed < 30000` 断言；同步 capability-audit/build-and-run/bridge-output/binding-strategy §6 |
| CS-64 | W55 / RF-16：`record --watch-files <csv>` 声明副作用文件白名单——逗号分隔非空 glob（`dir/**` 目录前缀、前缀 `*`、精确路径），去重保留首次顺序；空条目/空串 → `Usage` 2；写入 manifest `watch_files` 并用于裁剪录制 `expect.files`（RF-16）；未提供时保留既有 manifest 的 `watch_files`（W46），首次缺省 `[]`；仅 record 白名单 |
| CS-63 | W53 / ADR-0016（CT-05 扩展）：`manifest.json` 本身纳入 `contract.json` 保护——`record` 与 `contract --write` 同时签名 manifest（`contract.files` 含 `manifest.json`）；`gate`/`contract` 校验把 manifest 作为受保护文件：篡改 → `Contract` 4（「指纹不匹配 manifest.json」）；旧契约无 manifest 条目 → `Contract` 4（「未签名文件 manifest.json」，需显式 `contract --write` 重签）；`observed.jsonl` 仍不纳入；`bridge` 更新 manifest 后既有契约失效（显式重签） |
| CS-61 | W51 / ADR-0015（PM-03）：report@1 可选顶层字段 `experimental: true`——仅当当前 OS × 评估 target 组合在 `platform-matrix.md` 当前里程碑（M3）标 **E**（仅 Windows × native）时写入；适用于 `diff`/`gate`/`confidence` 单 target 报告（`--json` 与 `--report`）、`gate --target all` 分组报告及顶层（任一分组为 E 时）、`--json` 错误报告（`target` 未知时回退工具自身 target）；人读输出追加一行 `experimental: true（…）`；S 组合不出现该字段（只增不改，未启用时输出不变） |
| CS-60 | W48 审计收尾：① MF-12 `bridge.ir` 文件存在性校验——`bridge.ir` 相对 unit 目录解析，缺失 → `InvalidFormat` 4（消息含「bridge.ir 指向的文件不存在」）；`Manifest::bridge_ir()`/`validate_bridge_ir` 承载，CLI 的 `info`/`diff`/`gate`/`confidence`/`next`/`contract` 与 `record` 重录加载 manifest 时校验（`run_unit` 同步）；② MF-14 `record` 写入 manifest `updated_at`（= `--pin-clock`，确定性）；解析为可选非空字符串（非字符串/空白 → 4） |
| CS-39 | `next <unit> [--dir <dir>] [--root <dir>] [--port <port-dir>] [--json]`（IP-23）：只读证据（manifest/录制/observed/fuzz.json），以与 diff 同源的评估推导确定性建议（`fix-error` / `review-diff` / `reduce-divergence` / `run-fuzz` / `record-error-branches` / `cover-dimensions` / `cover-surfaces` / `declare-port` / `confirm-gate`）；**永不执行建议的命令**；命令模板按录制类型（call/http/stateful）自适应（IP-31：stateful 不用 `--inputs`、http 用 `--http-proxy`）；`--json` 输出 `next@1`；退出码 0；js/native 均可用；**W42 / CS-54**：无豁免标志时按 `known-diffs.jsonl` 实际豁免数评估（只读咨询，不退 4） |
| CS-40 | `drift <unit> [--dir <dir>] [--root <dir>] --original <entry> [--timeout <ms>] [--json]`（IP-24）：把录制动作重放到 `--original`（call/stateful/HTTP 分流同 `replay`），与录制 `diff_recordings` 得出漂移；`--json` 输出 `drift@1`（`{schema, unit, target, cases, drifted, drifted_cases:[{case_id,kind}]}`，按 case 去重保留首次 kind）；退出码 0 无漂移 / 1 有漂移；只读不写回；仅 native |
| CS-41 | `mutate <unit> [--dir <dir>] [--root <dir>] [--json]`（IP-25）：读 `recording.jsonl` + `observed.jsonl`；基线不一致 → `baseline_ok=false` 退出 1；否则对每条 observed 动作生成确定性变异体（`exit+1`/`stdout+`/`stderr+`/`status+1`/`headers-value`/`body+`/`ok-mutated`/`error+` + `drop-action`），`diff_recordings` 检出则 killed；survived>0 退出 1；`--json` 输出 `mutation@1`；只读不重建端口；js/native 均可用 |
| CS-42 | `--float-tolerance <n>`（diff / gate / next / confidence / fuzz / reduce，IP-26 / W33 / VR-34）：数值比较容差；非 strict 下两侧绝对值都 <1 用绝对容差、否则相对容差（基准 max(|a|,\|b\|)）；缺省 `1e-9`；必须有限正数（非法 → Usage 2）；`--strict` 忽略容差；解析并拒绝 `0`/负数/`nan`/`inf`/非数字；`fuzz` 两侧观测比较、`reduce` 分歧判定（`expects_differ` / `stateful_plan_diverges`）与 `next`/`confidence` 的 `run_unit` 评估均透传容差（`coverage` 不做值比较，不接受该选项）；W158 / CS-163：`drift`/`mutate`/`bench` 也接受并透传容差 |
| CS-43 | `inputs --seed <seed.jsonl> --unit <unit> --out <input-set.json> [--json]`（IP-28 / IX-01…IX-07）：外部输入种子（JSONL）→ `input-set@1`；对象行仅允许 `argv`/`stdin`/`cwd`/`env`（任何观测字段或未知字段 → `InvalidFormat` 4）；按行序 `i0001…`、`kind=argv`；缺必填或空值 → `Usage` 2；格式错误 → 4 且不写输出文件；`--json` 输出 `inputs@1`（`{schema, unit, items, out}`）；白名单 `seed/unit/out/json`；js/native 均可用；不执行被测程序、不解析测试源码 |
| CS-36 | `bridge` 录制模式仅支持 `call` 录制：录制含 `t=http` / `ctor` / `method` 动作 → `InvalidFormat`（4）且不写骨架文件（BG-18；不静默生成不可用的桩；HTTP/stateful 请按回放契约手写入口或用 `--entry`/`--ir`） |
