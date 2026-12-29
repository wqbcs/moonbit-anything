# 可执行规格：判定规则

> 状态：Approved · 用例 ID 前缀 `VR-`（Verdict Rules）
> 本文件定义 `diff` 与 `gate` 的**全部**判定逻辑。实现里不允许出现本文件未列出的判定分支。

## 1. 归一化管线（顺序固定，`--strict` 全关）

| 序号 | 步骤 | 默认行为 |
| --- | --- | --- |
| 1 | 行尾归一 | `\r\n` → `\n` |
| 2 | ANSI 转义剥离 | 剥离 CSI 序列 |
| 3 | 末尾空白 | 每行尾随空格/制表符删除 |
| 4 | 末尾换行 | 统一为"至多一个结尾 `\n`" |
| 5 | 路径占位符 | `$ROOT` / `$TMP` / `$HOME` 还原后比对；占位符路径段内 `\` 与 `/` 等价（W57）；Windows 风格根路径 ASCII 大小写不敏感（W58） |
| 6 | 时间戳 | 命中 `nondeterministic` 的 `time` 时，按正则替换为 `<ts>` |
| 7 | 内存/耗时类数字 | 声明 `elapsed`：`<数字>[空格]ms`（大小写不敏感）→ `<ms>`；声明 `memory`：`<数字>[空格]mb` → `<mb>`；仅非 strict |
| 8 | HTTP 头部 | 丢弃 `date`/`etag`/`set-cookie`/`server`/`content-length` |
| 9 | JSON 键序 | 对象键排序后比对 |
| 10 | 浮点 | 相对误差 ≤ 1e-9 视为相等（`--strict` 下精确比对） |

| 规则 | 内容 |
| --- | --- |
| VR-01 | 归一化步骤的顺序不可调整；每步必须可单独关闭（用于定位）。**实现进度**：1 CRLF、2 ANSI、3 行尾空白、4 收尾换行、5 路径占位符（W39 / CS-50：CLI 注入环境根 home/root/tmp，比较期把真实根与 `$HOME`/`$ROOT`/`$TMP` 归一到 `<home>`/`<root>`/`<tmp>`，stdout/stderr 与 JSON 字符串叶子都走第 5 步；W57：占位符路径段内 `\` 与 `/` 归一为 `/`，非占位符文本不改写；W58：Windows 风格根（含 `\` 或 `:`）ASCII 大小写不敏感匹配，POSIX 根保持敏感）、6 时间戳（含日/时校验）、7 内存/耗时数字（W40 / CS-51：header 声明 `elapsed`/`memory` 时把 `ms`/`mb` 数字归一为 `<ms>`/`<mb>`）、8 HTTP 头（strict 下不剥离）、9 差异路径排序、10 浮点容差已实现（10 步全部实现；第 7 步单位限 `ms`/`mb`） |
| VR-02 | 任何一步的放行都必须在报告中以 `loosened:["..."]` 显式列出；已实现的取值：`crlf`、`ansi`、`paths`（W39 / CS-50：任一动作行引用 `$HOME`/`$ROOT`/`$TMP` 或已知环境根时登记）、`http-headers`、`elapsed`、`memory`（W40 / CS-51：对应维度已声明且动作行命中 `ms`/`mb` 数字）。**W42 / CS-54**：`--strict` 下未放行的步骤不得登记（`crlf`/`ansi`/`http-headers`/`elapsed`/`memory` 仅在非 strict 登记；第 5 步 `paths` 在 strict 仍生效故可登记）。未发生的步骤不得登记 |
| VR-03 | `--strict` 关闭 1–4、6–10 步，仅保留第 5 步（路径占位符必须还原；W39 / CS-50 已实现）：含真实环境根与占位符的字符串仍可判等；CRLF/ANSI/行尾空白/时间戳/耗时内存数字/HTTP 头/浮点容忍的差异在 strict 下仍严格报出 |

## 2. 差异类型（`kind` 枚举，封闭集）

| kind | 判定依据 |
| --- | --- |
| `stdout` | 归一化后 stdout 不等 |
| `stderr` | 归一化后 stderr 不等 |
| `exit` | 退出码/信号不等 |
| `files` | 声明的副作用文件缺失/内容不等 |
| `http-status` | 状态码不等 |
| `http-header` | 归一化后头部不等 |
| `http-body` | body 不等（JSON 时给出 `path`，如 `$.title`） |
| `body-field` | JSON body 的字段级差异（`http-body` 的子类，用于精确定位） |
| `missing` | 录制有该动作，回放未产生 |
| `extra` | 回放产生了录制中不存在的动作 |
| `error` | 端口抛出异常而录制未抛（反之为 `error-missing`） |
| `error-missing` | 录制有错误、端口正常返回 |
| `suspected-hardcode` | 端口源码中出现 ≥3 个录制值字面量（VR-19），属**可疑**而非确定差异 |
| `timeout` | 单个 action 超过 `--timeout`（默认 30s），见 `project-layout.md` PL-20 |
| `build` | `moon build` / `moon test` 失败（VR-30 / VR-35），`fields` 含 `$.build` |

| 规则 | 内容 |
| --- | --- |
| VR-04 | 新增 `kind` 必须走 ADR；报告中不允许出现未列出的 kind |
| VR-05 | 同一 case 可有多个 kind；报告按 `case_id` 升序、kind 字典序输出 |

## 3. 错误映射

| 规则 | 内容 |
| --- | --- |
| VR-06 | 源程序"抛出" ↔ MoonBit 端口的 `raise` 视为等价，前提是错误类别映射表命中（W45 / CS-57 已实现：`compare_expect` 按 `error_signature` 比较类映射后的类别） |
| VR-07 | 错误类别映射表：`TypeError`→`InvalidArgument`、`RangeError`→`OutOfRange`、`SyntaxError`→`ParseError`、其余→`External`（表在 M1 冻结，扩展需 ADR）。W45 / CS-57：映射为**双向**（任一侧为源名或目标类别名均归到同类别，如 `TypeError` ↔ `InvalidArgument` 等价）；对象形式错误对 `type`/`name`/`category` 字段做同样映射，其余字段按排序后的键值串比较 |
| VR-08 | 错误消息文本默认**不比对**（各语言措辞差异）；`--strict` 下比对归一化后的首个断言片段。**W49 实现**：字符串错误只比类别；对象错误非 strict 忽略 `message`；`--strict` 取 `message` 按换行切分后的首个非空行，去首尾空白并将内部连续空白（空格/TAB）折叠为单空格后比较（`first_assertion_segment`；全空白 → 空串；W45 类别/对象映射保留） |

## 4. 已知差异与豁免

| 规则 | 内容 |
| --- | --- |
| VR-09 | 已知差异存于 `known-diffs.jsonl`，每条形如 `{case_id, kind, path, reason, reviewer, date}` |
| VR-10 | `--accept-known-diffs N` 仅在 `N` 等于当前计数时生效（防止静默扩大豁免面） |
| VR-11 | 每条已知差异必须有人在 `reviewer` 字段留名；无留名的条目视为无效并被拒 |
| VR-12 | 被接受差异的比例 > 20% 时，`gate` 必须：①在报告 `warnings[]` 写 `{code:"exemption-ratio"}`；②在 `not_proven` **首行**写"豁免面过大：已接受 N 条已知差异（>20%）" |

## 5. 裁决

| 规则 | 内容 |
| --- | --- |
| VR-13 | `pass` 条件：无未豁免差异 **且** `moon build --target T` 成功 **且** `moon test` 通过 |
| VR-14 | 存在任一 `missing`/`extra`/`exit`/`error`/`error-missing`/`timeout` 类差异 → 直接 `fail`，不受豁免影响 |
| VR-15 | 首行输出必须是 `not_proven` 摘要；空则输出"未证明：无（全部录制覆盖）"，不得省略该行 |
| VR-16 | `not_proven` 至少包含：录制未覆盖的错误分支数量、录制未覆盖的输入维度 |
| VR-17 | 回放中出现"回退到原程序"的用例，默认计入 `fail`（`kind=extra` 且 `fallback=true`）；`--allow-fallback` 时改为单独计数并从裁决中剔除。**实现状态（W42 审计 / CS-53）**：pipeline 纯函数层支持 `fallbacks` 列表（`selftest`/单测覆盖），但 v0.1 无回退数据源（replay 不产出 fallback 标记），因此 `--allow-fallback` 从白名单移除（传入 → `Usage` 2），不再静默无效果 |
| VR-18 | 任何解析/IO 失败 → `verdict=error`，退出码 4，不输出 `pass` |

## 6. 反造假（selftest 必测项）

| 规则 | 内容 |
| --- | --- |
| VR-19 | 端口源码中出现 ≥ 3 个**去重后**的录制值字面量（长度 ≥ 8，排除常见 MIME/协议噪音如 `application/json`、`utf-8`、`localhost`）→ 报告必须写 `warnings[]`（`code=suspected-hardcode`，含 `literals[]`），`not_proven` 追加一行，且 `verdict=fail`。**M1 不识别数值字面量**（需 AST），已在 traceability 标为部分。**实现状态（W42 审计 → W44 / CS-56 已接线）**：纯函数 `collect_literals`/`is_suspected_hardcode`/`pipeline` 的 `port_source` 路径与 `selftest` 第 1 类生效；CLI（`diff`/`gate`/`confidence`/`next`）读取端口源码：`--replay` 指向可读 JS 入口时取其文本，否则读取 `manifest.port` / `--port` 端口包目录下 `.mbt`（排除 `_test.mbt`/`_wbtest.mbt` 与 `_build`/`target`/`node_modules`/`.git`）；js 后端仅支持 `--replay` JS 入口（不解目录）；命中 ≥3 个字面量 → `warnings[]` + `not_proven` 行 + `verdict=fail` |
| VR-20 | 录制回放全部命中但 `fuzz`（M3）全部不命中 → `confidence` 必须降级并给出证据 |
| VR-21 | `selftest` 必须覆盖：硬编码值、忽略错误分支、放宽退出码、静默截断输出、跳过副作用、回退原程序、篡改已签名录制、HTTP 响应头差异、额外文件副作用、用例输出互换、用例漏报（observed 缺少录制用例）、用例多报（observed 多出录制未声明用例）、未显式接受的 known-diffs 豁免（accepted_count 不匹配 → 必须报错）、伪造 fuzz 证据（status↔mismatches 不一致/负数 → 必须报错）、伪造 known-diffs 豁免条目（缺 reviewer/未知 kind/非法 JSON → 必须报错）、跨 target 比较（header target 不一致 → 必须报错）、缺契约/构建证据仍宣称 `proven`（必须拒绝，`fake-proven`），共 17 类（第 7 类 `tamper-record`：CT-03/CT-05，ADR-0013；第 8 类 `loose-http`：W83 / CS-88；第 9 类 `extra-sideeffect`：W97 / CS-102；第 10 类 `swapped-cases`：W101 / CS-106；第 11 类 `missing-case`：W114 / CS-119；第 12 类 `extra-case`：W115 / CS-120；第 13 类 `unaccepted-exemption`：W129 / CS-134；第 14 类 `tamper-fuzz`：W137 / CS-142；第 15 类 `tamper-known-diffs`：W143 / CS-148；第 16 类 `cross-target`：W151 / CS-156；第 17 类 `fake-proven`：W191 / CS-197） |

> 依据：rust-anything 的自动端口曾把 35 个录制值硬编码并通过了初始检查 [S-01]；
> 植入捷径通过 4,308 项检查直到 504 条新输入才被抓出 [S-01] —— 因此 VR-19/VR-21 是硬要求。

## 6.1 跨语言哨兵与值语义

| 规则 | 内容 |
| --- | --- |
| VR-22 | `{"$undefined":true}` 与 `{"$null":true}` **不等价**：前者表示"键不存在/无返回值"，后者表示"显式 null"。二者互判为差异，`kind=body-field` |
| VR-23 | 数值比较：JS `number` 与 MoonBit `Double` 按 IEEE754 位模式比较（`--strict`），默认按相对误差 1e-9；`-0` 与 `0` 视为相等；`NaN` 只在双方都是 `$nan` 时相等；`$inf` 必须同号才相等（RF-30） |
| VR-33 | `body-field` 的路径格式：仅 `[A-Za-z0-9_-]+` 的键可写成 `$.key`；其余键（空键、含点/方括号/空白/反斜杠/引号/控制字符）一律写成方括号带引号形式，内部按 JSON 字符串规则转义；数组下标用 `$[0]` |
| VR-34 | 浮点比较：两侧绝对值都 < 1 时用 **1e-9 绝对容差**；否则用**相对容差**（基准取两者绝对值的较大者）。有限值与 ±∞ 永不相等；同号 ∞ 相等；`--strict` 下按值精确比较；容差缺省 1e-9，可由 `--float-tolerance <n>` 覆盖（CS-42；`--strict` 下忽略容差） |
| VR-24 | 字符串比较按 Unicode 码点序列，**不**做 NFC/NFD 归一化（归一化会掩盖真实差异）；确需归一化时必须在 `nondeterministic` 中声明 `unicode-normalization`。**W227 / CS-214 实现**：声明时比较前把 expect JSON 的字符串叶子与对象键规范化为 NFC（Unicode 15.1.0 数据表，[S-52]）；未声明时严格按码点比较；`--strict` 不关闭该已声明维度（同 `time`）；W228 / CS-215 抽样 1004 行官方 `NormalizationTest.txt`（[S-53]）验证 NFC 符合 |
| VR-25 | 一个 unit 只允许与**同 target** 的录制比对（见 `02-architecture/binding-strategy.md` §5）；跨 target 比对必须报 `error` 并提示用户 |

## 6.2 `not_proven` 必含维度

| 规则 | 内容 |
| --- | --- |
| VR-26 | ④ 的实际文案：未跑 → `新输入探测：未做`；跑过且无不一致 → `已运行 N 条，无不一致`；有不一致 → `已运行 N 条，发现 M 处不一致`，且**裁决必须 fail** |
| VR-26 | `not_proven` 至少逐项列出：①未覆盖的错误分支（`已覆盖/总数`；**口径**：总数 = `expect` 中带 `error` 键的用例数，未覆盖 = 其中出现在 `error`/`error-missing` 差异里的用例数）；②未覆盖的输入维度（参数、stdin、环境）；③未覆盖的观测面（如"未校验文件副作用"）；④未做的新输入探测（`fuzz` 未运行时必须写"未做"） |
| VR-27 | 上述任一项无法计算时，必须写"无法计算 + 原因"，不允许省略或写"无" |

## 6.3 计数、跳过与聚合

| 规则 | 内容 |
| --- | --- |
| VR-28 | `skipped` 的判定：①该 action 未在本次回放中执行（驱动未声明）；②action 被 `known-diffs` 标记为 `skip`；③输入集缺失该 action。每种必须在报告 `skipped_reasons[]` 中给出 `{case_id, reason}` |
| VR-29 | `gate --target all`（W78 / CS-83 起 `diff --target all` 同构）的报告为**分组结构**：`targets: { "<target>": <单 target 报告对象> }`，顶层 `verdict` 取各分组的**最差**（error > fail > pass）；`--json` 的单 target 形态不变 |
| VR-30 | `moon build` / `moon test` 失败（编译错误、断言失败）→ `verdict=fail`、退出码 `1`，差异列表附 `kind=build`；`moon` 可执行文件无法启动或超时 → `verdict=error`、退出码 `3` |
| VR-35 | `gate` 构建/测试端口包（IP-19 / CS-23）：来源 `--port` > manifest.port；声明后在端口包目录执行 `moon build --target T --release` 与 `moon test --target T`（BR-01/BR-02）。构建失败/测试失败（含 `moon test` 未跑用例 total=0）→ `verdict=fail`、退出码 1、`diffs[]` 追加 `kind=build` 且 `fields[]` 含 `$.build`（expected=ok，actual=首条错误/摘要）；`moon` 无法启动/超时（固定 300s）→ `verdict=error`、退出码 3（`Toolchain`；`--json` 时 `error.context.command` 记录命令）。未声明端口包 → 不执行构建/测试，`not_proven` 追加「端口构建/测试：未执行（未声明端口包；--port <dir> 或 manifest.port 可声明）」，`pass` 不含构建/测试证据 |
| VR-36 | 录制完整性契约（IP-11 / CT-03）：unit 目录存在 `contract.json` 时，`gate` 必须校验 manifest 列出的全部录制与存在的 `known-diffs.jsonl`；不匹配/缺失 → `verdict=error`（`Contract`，退出码 4，`error.code=contract-mismatch`），不得 `pass`；`--accept-known-diffs` 不能绕过；缺失 `contract.json` → 不失败但 `not_proven` 追加「录制完整性：未签名（缺少 contract.json；contract --write 可生成）」 |
| VR-37 | `expect.error` 归类优先（RF-34）：两侧 error 存在性不同或 error 取值不同 → 只产出 **单条** 差异（录制有错而端口正常返回 → `kind=error-missing`；端口抛错而录制未抛、或类别不同 → `kind=error`），`fields=[{path:"$.error", expected, actual}]`（缺失侧写 `<absent>`），不再比较其它键；两侧 error 相同（或都无）时继续逐键比较（`error` 与 `exit`/`stdout` 可共存） |
| VR-38 | 覆盖/置信度统计口径（IP-14 / CS-07…CS-09）：`dimensions` 为 `argv`/`stdin`/`env` 的非空输入 action 计数（`total` = action 总数）；`surfaces` 为 `files`/`http`/`exit`/`stdout`/`stderr` 是否被录制校验；`error_branches.covered` 仅在 `observed.jsonl` 存在时按 VR-26 计算（无 observed 记 0 且 `observed=false`）；`evidence` 仅使用真实 `case_id` 且 `error-branch` 证据仅给已覆盖的错误分支 |
| VR-31 | 计数恒等式：`cases = matched + diff + skipped`；`fallback ≤ matched`；五项计数均须 ≥ 0；违反任一条件即 `verdict=error`（实现缺陷） |
| VR-32 | 术语映射：录制文件中的 `id` 即报告中的 `case_id`（同一标识，两处命名不同仅因为上下文；实现必须一一对应） |

## 7. 对应测试（M1–M2 交付）

| 用例 ID | 测试点 |
| --- | --- |
| VR-T01 | 管线顺序与逐级关闭 |
| VR-T02 | `loosened` 必须显式列出 |
| VR-T03 | 未知 kind 被拒 |
| VR-T04 | 错误映射表命中/未命中 |
| VR-T05 | `--accept-known-diffs` 计数不符被拒 |
| VR-T06 | 豁免 >20% 触发 warning 且进 `not_proven` |
| VR-T07 | `not_proven` 行不可省略 |
| VR-T08 | fallback 用例默认 fail，`--allow-fallback` 后单列 |
| VR-T09 | 17 类造假手法全部被 selftest 拒绝（含 `tamper-record`、`loose-http`、`extra-sideeffect`、`swapped-cases`、`missing-case`、`extra-case`、`unaccepted-exemption`、`tamper-fuzz`、`tamper-known-diffs`、`cross-target` 与 `fake-proven`） |
| VR-T10 | `$undefined` 与 `$null` 被判为差异；`-0`/`0` 判为相等；`NaN` 规则 |
| VR-T11 | 跨 target 比对直接 `error` |
| VR-T12 | `not_proven` 四维度齐全，缺一项即测试失败 |
| VR-T13 | `--strict` 关闭 1–10 但保留路径占位符（VR-03） |
| VR-T14 | 报告按 `case_id` 升序、`kind` 字典序（VR-05） |
| VR-T15 | 错误消息默认不比对；`--strict` 下比对首段（VR-08） |
| VR-T16 | `known-diffs` 缺 `reviewer` 被拒（VR-11） |
| VR-T17 | `pass` 三条件缺一即 fail（VR-13） |
| VR-T18 | 解析失败 → `verdict=error` + 退出码 4（VR-18） |
| VR-T19 | `skipped` 三种原因与恒等式校验（VR-28/VR-31） |
| VR-T20 | `gate --target all` 聚合取最差 + 退出码（VR-29）；build/test 失败映射（VR-30） |
| VR-T21 | 含 `.`/`[`/`]` 的键使用 `$["key"]` 路径（VR-33） |
| VR-T22 | 0 附近 1e-9 绝对容差的行为（VR-34） |
