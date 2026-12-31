# 来源台账

> 状态：Approved · 2026-12-22

> 规则：`docs/` 里任何"MoonBit 支持 X / 不支持 X"的断言，都必须能在这里找到对应编号。
> 抓取日期为实际访问日。超过 60 天需复核后更新日期。

| 编号 | 来源 | 链接 | 抓取日期 | 用于 |
| --- | --- | --- | --- | --- |
| S-01 | `erkamyaman/rust-anything` 仓库与 README | https://github.com/erkamyaman/rust-anything | 2026-12-22 | 对标命令面、方法论、selftest 案例、Pro 评估依据 |
| S-02 | Rust Anything 官网 / 文档入口 | https://rustanything.ai | 2026-12-22 | 产品定位、Pro 能力边界 |
| S-03 | `erkamyaman` 仓库列表（家族项目） | https://github.com/erkamyaman?tab=repositories | 2026-12-22 | 家族矩阵、`rattle-anything` 为第三方移植的先例 |
| S-04 | 赛道查重（GitHub / Gitee / AtomGit / mooncakes.io） | GitHub API `q=moonbit-anything`、`q=topic:moonbit`；https://gitee.com/api/v5/search/repositories 、https://mooncakes.io | 2026-12-22 | 结论："moonbit-anything" 无同名/同类项目 |
| S-05 | MoonBit 官方文档 `next/language/ffi.md` | https://github.com/moonbitlang/moonbit-docs/blob/main/next/language/ffi.md | 2026-12-22 | 五后端矩阵、`#external`/`#export_name`、静态库限制、ABI 免责声明、`moonbit_init` |
| S-06 | MoonBit 官方文档 `next/toolchain/moon/commands.md` | https://github.com/moonbitlang/moonbit-docs/blob/main/next/toolchain/moon/commands.md | 2026-12-22 | `build/check/test/bench/coverage/info/install/publish/search/prove/testcli` 参数与语义 |
| S-07 | `moonbitlang/async` README | https://github.com/moonbitlang/async | 2026-12-22 | process / stdio / pipe / fs / socket / tls / http(CONNECT) / signal / shell；平台与后端支持范围；将并入 `core/async` |
| S-08 | MoonBit 生态快照（`topic:moonbit` 检索 + `moonbit-community` 组织仓库） | https://github.com/search?q=topic%3Amoonbit 、https://github.com/orgs/moonbit-community/repositories | 2026-12-22 | 755 仓库 / rabbita 137★ / 社区包清单（无 port/rewrite 工具） |
| S-09 | `moonbitlang/moon` 仓库语言统计 | https://github.com/moonbitlang/moon | 2026-12-22 | 官方构建工具为 Rust 实现（Rust 8.59MB / MoonBit 0.41MB） |
| S-10 | `moonbitlang/moonbit-agent-guide` | https://github.com/moonbitlang/moonbit-agent-guide | 2026-12-22 | 官方 SKILLs 先例（76★），agent 集成可行 |
| S-11 | MoonBit 官方文档 `next/language/error-handling.md`、`fundamentals.md` | https://github.com/moonbitlang/moonbit-docs/tree/main/next/language | 2026-12-22 | `suberror`/`raise`/`try..catch` 语义；无 class 继承 |
| S-12 | `moonbitlang/x` 包清单 | https://github.com/moonbitlang/x | 2026-12-22 | fs/sys/path/time/encoding 等基础件；无 process/net |
| S-13 | mooncakes.io 检索接口 | https://mooncakes.io/api/v0/search?kw=port | 2026-12-22 | 包仓无 anything/rewrite 类工具，`re-mbt`/`moonantlr` 为普通移植/运行时 |
| S-14 | ~~OSC 2026 参赛指引~~ | 与 S-24 重复，**以 S-24 为准**；本地路径不可复现，正式引用需补官方链接 | 2026-12-22 | — |
| S-15 | 本机 `moon version` / `moon build -h` 实测 | 本机：`moon 0.1.20260703 (6fbf8c3 2026-07-03)` | 2026-12-22 | 校验 S-06：`--target` 可取 `wasm / wasm-gc / js / native / llvm / all`；`-g/--debug`、`--release`、`--strip/--no-strip`、`--enable-coverage`、`--output-wat` 均存在 |

> **版本号口径提醒**：本机工具链报 `0.1.20260703`（日期式），而官方文档里出现的是 `v0.10.4` 这类编号 [S-05]。
> 两者不是同一口径，任何"从某版本起行为变化"的断言在使用前必须用 `moon version` 现场核对。

| S-16 | mooncakes.io 生态检索（12 组关键词：javascript / parser / ast / diff / record / replay / cassette / snapshot / golden / schema / patch / migrate） | https://mooncakes.io/api/v0/search?kw=&lt;kw&gt; | 2026-12-22 | 复用件清单（tree-sitter-javascript、js_engine、moonbitlang/parser、moondiff、recollect、schema、mooncassette、moontest）；缺口判定 |
| S-17 | `moonbitlang/core` 包清单与 `diff`/`quickcheck`/`test`/`coverage`/`argparse`/`net` README | https://github.com/moonbitlang/core | 2026-12-22 | 标准库已有能力；**修正了"fuzz 底座缺失"的错误结论** |
| S-18 | `moonbitlang/core/async` 子包清单（475 文件）与 `MIGRATION.md` | https://github.com/moonbitlang/core/tree/main/async | 2026-12-22 | process/fs/http/tls/socket/shell/stdio/signal/tty；与 `moonbitlang/async` 的关系 |
| S-19 | MoonBit 文档 `next/toolchain/moon/package.md` | https://github.com/moonbitlang/moonbit-docs/blob/main/next/toolchain/moon/package.md | 2026-12-22 | `supported_targets` target-set、`targets`、`preferred_target`、`virtual`/`implement`/`overrides`、native `cc`/`cc-flags`/`cc-link-flags` |
| S-20 | rust-anything 工程文件：`DECISIONS.md`、`CONTRIBUTING.md`、`demo/fixtures/classes-rs/{rust-anything.json,cases.jsonl}`、`action.yml`、`.mcp.json`、`.agents/plugins/marketplace.json`、`crates/js-compat` | https://github.com/erkamyaman/rust-anything | 2026-12-22 | 产品原则 D1–D6、用例格式与 `$undefined` 哨兵、交付形态（Action/MCP/插件/fixture） |
| S-21 | `moonbitlang/core/CONTRIBUTING.md` | https://github.com/moonbitlang/core/blob/main/CONTRIBUTING.md | 2026-12-22 | 稳定通道要求、`moon check/test`、`moon bundle --all`、命名与格式化、文档测试要求、许可 |
| S-22 | 分发/CI 工具：`hustcer/setup-moonbit`、`chawyehsu/moonup`、`moonbit-community/moonbit-overlay`、`extism/moonbit-pdk` | 各仓库 README | 2026-12-22 | CI 环境、版本管理、可复现构建、wasm 插件 |
| S-23 | 本机实测：随附 core 包清单与 import 探针 | 本机 `moon 0.1.20260703`：`ls ~/.moon/lib/core`、`moon check --target native`（import async/process、diff、quickcheck）、`moon search`、`moon add moonbitlang/async` | 2026-12-22 | **随附 core 无 async/diff/net，有 quickcheck/test/coverage/argparse/json；`moon search` 不存在；registry 更新可能超时** |
| S-24 | OSC 2026 参赛指引（本地技能文本） | `C:/Users/gwc/.agents/skills/osc2026-guide/SKILL.md` | 2026-12-22 | 4k–10k 行规模参考、CI/示例/测试/许可/mooncakes 就绪、申报书 ≤30 行、≤10 commits 高风险、2026-04-29 之后的开发价值 |
| S-25 | `tiye/recollect` README | https://github.com/Cumulo/recollect.mbt | 2026-12-22 | PatchOp 面向状态同步，非"人读路径定位"→ 路径定位改用 RFC 6902 包 |
| S-26 | `moonbitstack/moontest` 指南页 | https://moonbitstack.github.io/moontest/guide.html | 2026-12-22 | 八步测量链、`FakeClock`、四维差分仲裁、`for "test"` 条件导入、TAP/JUnit/CTRF/SARIF |
| S-33 | 本机 FFI 与包类型探针 | 临时工程：`extern "C" fn c_puts(s : Bytes) -> Int = "puts"` + `#borrow(s)` 编译通过；`#external` 被判为 inline-wasm（报 `invalid_inline_wasm`）；main 包必须写 `options("is-main": true)` | 2026-12-22 | C FFI 可用（需 `#borrow`）；`pkgtype`/`is_main` 在本机均不可用；字符串需 NUL 结尾（`puts` 输出异常，**未完成验证**） |
| S-32 | 本机 `moonbitlang/core/json` 数字解析行为（经本项目测试观察） | `@json.parse("10000000000000000000")` 等超范围整数返回 `Number(+inf, repr~=原文)`；`Json::Number` 的第二个字段保留原始字面量 | 2026-12-22 | 大整数比较必须用 `repr`，否则两个不同大整数会被判相等 |
| S-31 | 本机标准库 `moon.pkg` 实例 | `~/.moon/lib/core/quickcheck/moon.pkg`、`core/builtin/moon.pkg`、`core/test/moon.pkg` | 2026-12-22 | 条件导入语法：多个 `import { ... } for "test"` 块；标准库未使用 `pkgtype` |
| S-30 | 本机构建实测（脚手架 + 产物观察） | 本机 `moon 0.1.20260703`：`src/core/model` 包 `moon test --target js/native` 3/3 通过；库包 `moon build --target js --release` 只产出 `model.core`/`model.mi`（无 `.js`）；`moon.pkg` 写 `pkgtype(...)` 或 `is_main` 均报 `Unexpected key` | 2026-12-22 | 库包产物形态；**本机 moon.pkg 不接受 `pkgtype`/`is_main` 键**（文档描述的 `foreign_library` 导出在本机未验证） |
| S-29 | MoonBit 文档 `next/toolchain/moon/module.md` | https://github.com/moonbitlang/moonbit-docs/blob/main/next/toolchain/moon/module.md | 2026-12-22 | **`moon.mod.json` 已不被普通命令接受**（`moon fmt` 迁移）；依赖版本必须在注册表存在；本地依赖推荐用 `moon.work` 工作区（`@version` 被忽略） |
| S-28 | `moonbit-community/piediff` 仓库与 README | https://github.com/moonbit-community/piediff | 2026-12-22 | patience + Myers 的 MoonBit 实现；`Diff(old~, new~)`/`edits` API；带 stable check CI → M1 的 `core/diff` 降级首选 |
| S-27 | 本机 `moon -h` 全量子命令表 + `moon runwasm -h` + `moon test -h` + `moon bundle -h` + `~/.moon/lib/core/quickcheck/pkg.generated.mbti` | 本机 `moon 0.1.20260703` / `moonc v0.10.3` | 2026-12-22 | **无** `search/view/testcli/deprecate/fix` 子命令；有 `runwasm`（`--experimental-policy`）；`test -u/--test-failure-json/-j/--no-parallelize`；`bundle --all`；quickcheck 仅 `Arbitrary/gen/samples` |
| S-34 | 本机工具链复核（`moon version --all` + 临时工程探针，native/js 双目标） | 本机 `moon 0.1.20261207 (454d7df 2026-12-07)` / `moonc v1.0.0-rc2+ca74ebe6d` / `moonrun 0.1.20261207`；`pkgtype(kind: "executable")` 编译通过；**有效 core 为 `<SeekMoon>/toolchains/moonbit/windows-x64/lib/core`（77 包，含 `async` / `diff` / `path` / `lexbuf` / `compress`）**；scratch 工程在 native 目标 import `moonbitlang/core/async/process` + `fs` 并 `@process.run("moon", ["version"], …)` 成功；js 目标同样 import 失败（两包用 `#cfg(any(target="native", target="wasm"))` 门控） | 2026-12-25 | 复核 S-15 / S-23 / S-27 / S-30：版本升到 `0.1.20261207`；`pkgtype` 已可用（`is-main: true` 报弃用警告）；**`core/async` 与 `core/diff` 现随工具链提供（native/wasm）**，`~/.moon/lib/core` 是旧副本（70 包、无 async/diff）不可作判据；`StringBuilder::new()` / `.view()` 报弃用 |
| S-35 | `rust-anything` v6.0.0 / v5.x 发布说明 | https://newreleases.io/project/github/erkamyaman/rust-anything/release/v6.0.0 | 2026-12-25 | 对标能力演进：差异首定位（行/列、JSON path、状态变化）、coverage/confidence/mutate/next、held-out 检查、contract SHA-256、录制削弱需显式接受 |
| S-36 | rust-anything CLI reference | https://rustanything.ai/docs/reference/cli | 2026-12-25 | 命令面与产品边界（analyze/record/diff/gate/contract/coverage/confidence/next 等）；不照抄整应用/shadow |
| S-37 | rust-anything how-it-works / the-loop | https://raw.githubusercontent.com/erkamyaman/rust-anything/refs/heads/main/docs/how-it-works.md | 2026-12-25 | 闭环叙事（record → port → diff → gate）与"录制是唯一事实来源"原则 |
| S-38 | `thinx-pro/port-diff` | https://github.com/thinx-pro/port-diff | 2026-12-25 | CLI 黑盒差分：归一化噪音（时间/路径/指针/JSON 键序）后逐条评级 |
| S-39 | `pgchangeling`（PyPI） | https://pypi.org/project/pgchangeling/0.2.0/ | 2026-12-25 | 库级录制回放：JSONL 一行一次调用、错误类型比较、mismatch 聚类与匹配率 |
| S-40 | `behave` MCP（CLI 行为录制） | https://mcp-marketplace.io/server/io-github-emirmrkaljevic-behave | 2026-12-25 | 从 `--help` 自动生成 CLI 用例（flag/边界/坏值/缺文件）并回放对比 |
| S-41 | `socialgouv/iterion` golden-master 技能 | https://github.com/socialgouv/iterion/blob/main/bots/golden-master/skills/golden-master.md | 2026-12-25 | golden master 方法论："证明罗网不是瞎的"、确定性工程、状态 quo（含 bug）忠实保留 |
| S-42 | `kaigeliang/casekit` | https://github.com/kaigeliang/moonbit-casekit | 2026-12-25 | MoonBit 同语言跨后端（native/js/wasm/wasm-gc）行为录制对比；相邻但不同层，边界说明 |
| S-43 | `zrr1999/moonsmith` | https://mooncakes.io/docs/zrr1999/moonsmith | 2026-12-25 | MoonBit 差分执行 + 首次分歧自动归约（候选/确认/存证流程）→ 借鉴到 IP-12 |
| S-44 | `f4ah6o/turtles` | https://mooncakes.io/docs/f4ah6o/turtles@0.2.0 | 2026-12-25 | MoonBit 变异测试（cargo-mutants 思路）→ 与我们的 selftest 互为边界 |
| S-45 | `moonbitlang/awesome-moonbit` | https://github.com/moonbitlang/awesome-moonbit | 2026-12-25 | 生态索引；找可复用组件入口 |
| S-46 | `moonbitstack/moontest` | https://mooncakes.io/docs/moonbitstack/moontest@0.2.0 | 2026-12-25 | 语言内统一测试（fixture DI、属性收缩、四维差分、报告格式）；边界：不重复实现 |
| S-47 | `golden-parity` 技能（gitweb-rs 生态） | https://tessl.io/registry/skills/github/igouss/gitweb-rs/golden-parity/quality | 2026-12-25 | golden-master 差分对拍技能的要点：两层 oracle、capture 期确定性、分歧围栏、golden ratchet |
| S-48 | `hustcer/setup-moonbit` 输入参数与示例 | https://github.com/hustcer/setup-moonbit 、https://actionaut.dev/a/hustcer/setup-moonbit | 2026-12-25 | CI 钉工具链：输入 `version`（默认 latest）、`setup-core`、`core-version`；示例 `with: version: ...` → IP-05 |
| S-49 | `gmlewis/sha256` MoonBit 包（0.18.4，Apache-2.0，传递依赖 `gmlewis/base64@0.16.16`） | https://mooncakes.io/docs/gmlewis/sha256 、https://github.com/gmlewis/moonbit-sha256 | 2026-12-25 | IP-11 契约指纹的 SHA-256 实现（`Digest::new`/`write`/`check_sum` 返回小写 hex）；本机 js/native 双后端以已知向量 `abc` 验证通过（probe-sha 探针）；`moon.mod` 钉 `0.18.4` |
| S-50 | 本机 MoonBit 语义探针（0.1.20261218 / moonc v1.0.0-rc3+59b6157b9） | 本地实测（`moon ide doc String`、mbtx 探针、`examples/js-semantics/port/port_wbtest.mbt`） | 2026-12-25 | `Double::to_string` 为最短往返表示（0.1+0.2=`0.30000000000000004`、1e21=`1e+21`、1e-7=`1e-7`、5e-324=`5e-324`、MAX_VALUE=`1.7976931348623157e+308`，与 Node 24.18.0 一致）；`String::length()` 为 UTF-16 码元数、`char_length()` 为码点数；`String::compare` 为 ShortLex（"z" < "aa"）；`"ß".to_upper()` 仍为 "ß"（不做全大写展开）；`Json::object` 保留插入序；主包只能用白盒 `_wbtest.mbt` 测试（`_test.mbt` 黑盒测试不适用，`moon check` 报 4021/警告） |
| S-51 | Node 内置测试运行器 `node --test`（Node.js v24.18.0，本机实测） | 本地实测（`node --version`、`node --test examples/from-tests/node/external.test.mjs`） | 2026-12-25 | 零依赖运行 `node:test` 文件：5 tests / 5 pass / 0 fail，`execFileSync(process.execPath, [original.js, ...argv], { input })` 驱动原程序；用例顺序确定性写出 5 行种子 JSONL（IP-28 / IX-05 参考适配） |
| S-52 | Unicode 15.1.0 UCD `UnicodeData.txt` 与 `CompositionExclusions.txt` | https://www.unicode.org/Public/15.1.0/ucd/UnicodeData.txt 、https://www.unicode.org/Public/15.1.0/ucd/CompositionExclusions.txt | 2026-12-25 | Unicode NFC 规范化数据表生成（W227 / CS-214 / VR-24）：canonical combining class（922 项）、canonical decomposition（2061 项）、composition pairs（944 项，已排 CompositionExclusions）；运行时二分查找 |
| S-53 | Unicode 15.1.0 `NormalizationTest.txt` | https://www.unicode.org/Public/15.1.0/ucd/NormalizationTest.txt | 2026-12-25 | W228 / CS-215：NFC 实现符合性验证（19074 行官方向量；每 19 行抽样 1004 行写入 `unicode_norm_conformance_test.mbt`） |
| S-54 | 本机 registry 安装探针 `moon add moonbitlang/async` | 本地实测（scratch 模块 `probe/asyncprobe`；`moon add moonbitlang/async` 输出 `Registry index updated successfully` + `Downloading moonbitlang/async@0.22.11`，exit 0） | 2026-12-25 | W230 / CS-216：关闭来源待补项“`moonbitlang/async` registry 安装” |
| S-55 | 本机 wasm-gc 产物 Node 加载探针（Node 24.18.0） | 本地实测：scratch `probe/wasmprobe`（357 B `wasmprobe.wasm`）经 MoonBit js 探针 `probe/nodewasmprobe` 在 Node 中 `WebAssembly.Module` 加载；imports=`spectest.print_char`，exports=`_start`；以 `print_char` 桩实例化并调用 `_start` 输出 `wasm-gc-ok`；编译 0.286 ms、实例化+启动 0.013 ms（100 次均值，小模块仅作量级参考） | 2026-12-25 | W232 / CS-218：关闭“wasm-gc 产物在 Node 宿主加载方式与启动开销”待补项（wasmtime 未测） |
| S-56 | 本机工具链 `core/async/tls` 源码（moon 0.1.20261218，`C:/Users/gwc/AppData/Local/SeekMoon/toolchains/moonbit/windows-x64/lib/core/async/tls`） | 本地文件：`moon.pkg`（`openssl.mbt`/`schannel.mbt` 均仅 native）、`openssl.mbt`（各定义 `#cfg(not(platform="windows"))`）、`schannel.mbt`（各定义 `#cfg(platform="windows")`，`extern "C"` 绑定 `moonbit_rt_schannel_*`） | 2026-12-25 | W233 / CS-219：关闭“OpenSSL 依赖在 Windows 分发”待补项——Windows 走系统 Schannel（工具链运行时提供 `moonbit_rt_schannel_*`），OpenSSL 仅非 Windows 路径；wasm 走 `tls.wasm.mbt` |
| S-57 | William M. McKeeman, “Differential Testing for Software”, Digital Technical Journal 10(1):100–107 (1998) | https://dblp.org/rec/journals/dtj/McKeeman98.html | 2026-12-25 | W234 / CS-220：差分测试（oracle problem）的学术出处；关闭 `differential-testing-method.md` §8 待补项 |
| S-58 | FoundationDB 论文：CACM 66(6):97–105 (2023) “FoundationDB: A Distributed Key-Value Store” 与 SIGMOD 2021 “FoundationDB: A Distributed Unbundled Transactional Key Value Store” §4 Simulation Testing | https://dl.acm.org/doi/fullHtml/10.1145/3592838 （DOI 10.1145/3592838） | 2026-12-25 | W234 / CS-220：DST（deterministic simulation testing）的工业实践出处；关闭 §8 待补项 |
| S-59 | OSC 2026 官网与站点源码 + GitLink 报名页 | https://moonbitlang.github.io/OSC2026/index.html 、https://github.com/moonbitlang/OSC2026/blob/main/main/main.mbt 、https://www.gitlink.org.cn/competitions/track1_2026MoonBit | 2026-12-25 | W234 / CS-220：核对赛事规则——申报 4/29–7/12（早期推文曾写 7/10）、验收 7/13–17、决赛 8/4–14（线下终审 8/13–14）、展示与颁奖 8/16；4~10k LOC 为参考范围；有效工作量只统计 2026-04-29 后新增 commits/功能/测试/文档/发布改进；验收要求公开仓库、README、可运行示例、CI、测试与 mooncakes.io 发布；OSI 许可；移植需注明上游；多仓库与测试/生成代码 LOC 口径官网未规定 |
| S-60 | 本机 .mbt 行数统计（W234 脚本遍历 src/ 与 cmd/） | 本地实测（2026-12-25）：189 个 .mbt 文件；非测试源码 27,548 行、测试 15,066 行；最大的生成文件 `src/core/model/unicode_norm_data.mbt` 933 行、`unicode_norm_conformance_test.mbt` 1,382 行 | 2026-12-25 | W234 / CS-220：更新 contest-fit §1/§2 规模现状（旧记 5,747 + 3,404 已过时） |
| S-61 | 本机 gate 超时与并发 moon test 探针（W234，moon 0.1.20261218 / Windows） | 本地实测：`cmd/moonbit-anything/main.mbt` `gate_build_test` 对 `moon build --target T --release` 与 `moon test --target T` 各设 `timeout_ms = 300000`（两次命令分别计时；无 CPU/内存上限；单次 gate 内顺序执行）；scratch 模块 `probe/par` 热 `_build` 下两个并发 `moon test --target native` 均 exit 0（`Total tests: 1, passed: 1, failed: 0.`）；`probe/par2` 冷 `_build` 下两个并发 `moon test --target native` 卡在 `_build/.moon-lock`，约 2 分钟无输出（终止 job；停后单独重跑 exit 0） | 2026-12-25 | W234 / CS-220：关闭 `architecture.md` §6 “超时/资源上限与并行构建交互”待验证项（同目录冷构建并发需外部串行化；跨平台锁语义未测） |
| S-62 | 本机 js 后端 `foreign_library` + `#export_name` ESM 导出与 Node 加载/调用开销探针（W235，moon 0.1.20261218 / Node 24.18.0） | 本地实测：scratch `probe/jsmod`（`pkgtype(kind: "foreign_library")` + `#export_name("add")`/`greet`）经 `moon build --target js --release` 产出 `_build/js/release/build/src/src.js`（ESM `export { …, as add }`）与带类型 `src.d.ts`；Node 24.18.0 经 `createRequire` 加载该 ESM：首次加载 3.0378 ms、缓存后 0.003–0.012 ms；500k 次调用 1.045–6.960 ms（2.09–13.92 ns/次，纯 JS 基线 2.08–6.12 ns/次）；本地无 Node 22（实测 Node 24.18.0）；参考本地 `doc/moonbit/language/ffi.md` “Export Functions”/`export_name.md` | 2026-12-25 | W235 / CS-221：关闭 binding-strategy §6 “js ESM 加载与调用开销”项；更新 capability-audit “导出函数给宿主”与 build-and-run js 产物状态 |
| S-63 | 本机 `bridge --entry` 动态/重载 TS 夹具探针（W235，scratch `w235/fixture.ts`） | 本地实测：混合夹具（typed 函数、无标注/`any` 参数、箭头函数、3 个 `parse` 重载签名、默认导出、class ctor/方法）→ `bridge cov --entry fixture.ts --out ... --json` exit 0，生成 13 个桩（含 parse/parse_2/parse_3 拍平、Counter 类与 2 方法），`UNTYPED.md` 5 条（dynamicPick/value、anyBox/value、arrowSum、parse/value、Counter/start）；参数槽 14 个：typed 8（57%）/Json 6（43%）；默认导出函数被忽略；修复前 `string[]` 被前缀误归 `String`，修复后 `list_items(items : Array[Json])`（BG-11） | 2026-12-25 | W235 / CS-221：关闭 binding-strategy §6 “桩签名推导对重载/动态类型覆盖率”项（合成夹具量化；真实项目统计未做）；BG-11 数组类型回归 |
| S-64 | 本机 10k 用例 JSON 序列化耗时占比探针（W235，`perf_large_test.mbt` 扩展） | 本地实测（debug 测试构建，单次运行，`@async.now` 毫秒粒度）：10000 条动作端到端解析+比对+裁决 + 单独 stringify 10000 个 Json 对象——js 总 270 ms / 序列化 19 ms（7%）；native 总 806 ms / 序列化 26 ms（3%）；测试新增断言 `serialize_elapsed < 30000` 并打印占比行 | 2026-12-25 | W235 / CS-221：关闭 binding-strategy §6 “10k 用例 JSON 序列化耗时占比”项（单次样本量级参考） |
| S-66 | 远端 CI 日志（W238，2026-12-31） | https://github.com/wqbcs/moonbit-anything/actions/runs/52898860807/job/163768451058 | 2026-12-31 | W238：CI 用的 `latest` 工具链把 `String::starts_with` 标记 deprecated（原文 `Error Warning (deprecated): starts_with is deprecated, use has_prefix instead`，位置 `src/core/model/bridge_test.mbt:36:19`），`moon check --deny-warn` 因此报 error；本机 `0.1.20261218` 接受 `starts_with` 且无 `has_prefix` → 跨世代可用的写法只有 `contains` |
| S-65 | GitHub REST API 快照（W236，2026-12-25） | https://api.github.com/repos/morluto/rea 、https://api.github.com/repos/erkamyaman/rust-anything 、https://api.github.com/repos/moonbit-community/tree-sitter-javascript | 2026-12-25 | W236 / CS-222：复核 prior-art 星级异常——`morluto/rea` 514,197★、`erkamyaman/rust-anything` 18,665★（API 返回值即如此）；`moonbit-community/tree-sitter-javascript` 404（Not Found）→ 更新 ecosystem-inventory 候选状态 |

## 待补来源（Phase 1 前完成）

- [x] `moon version` / `moon build -h` 本机实测（S-15）
- [x] `moon test -h` / `moon info -h` / `moon coverage -h` / `moon bundle -h` 本机实测（S-27）
- [x] `moonbitlang/core/async` 本机可用性 → 2026-12-22 判"不可用"（`ls ~/.moon/lib/core` 无 async）；**2026-12-25 复核：有效工具链 `0.1.20261207` 的 `lib/core` 已含 `async` / `diff`，native/wasm 可用（S-34）**
- [x] `moonbitlang/async` registry 安装：已实测（S-54）——scratch 模块执行 `moon add moonbitlang/async` exit 0，下载 `moonbitlang/async@0.22.11`（仅关闭安装可达性；工具本体仍不依赖它，优先 `core/async`）
- [x] ~~`moonbit-community/piediff` / `bobzhang/difflib` 的实际 API 与许可证~~ → 有效工具链已含 `core/diff`（S-34），M1 不再需要第三方 diff 降级方案；不引入
- [x] `moonbitstack/moontest` 的实际 API 面：已读指南页（S-46）——语言内统一测试（fixture DI/属性收缩/四维差分/报告格式）；结论：分层边界清晰（语言内归 moontest），不集成、只借鉴报告约定
- [x] ~~`moonbit-community/tree-sitter-javascript` 的真实可用度~~ → ADR-0006 已决策：不做宿主 IR/类型推断，采用 MoonBit 文本级提取（BI-06）；不依赖 tree-sitter
- [x] `tiye/recollect` 的 PatchOp 语义：不采用（S-25：PatchOp 面向状态同步，非人读路径定位）；`body-field` 路径定位用自有 JSON path（VR-33）
- [x] `moonbitlang/core/async` 的包清单与迁移说明（MIGRATION.md）：已读（S-18）；有效工具链已含 `core/async`（S-34）
- [x] wasm-gc 产物构建与工具链执行（W231）：scratch 模块 `moon build --target wasm-gc --release` 产出 `_build/wasm-gc/release/build/wasmprobe.wasm`（exit 0）；`moon run --target wasm-gc .` exit 0 输出 `wasm-gc-ok`
- [x] wasm-gc 产物在 Node 宿主直接加载与启动开销：已实测（S-55）——`WebAssembly.Module` imports=`spectest.print_char`/exports=`_start`，桩实例化并运行输出 `wasm-gc-ok`；357 B 小模块编译 0.286 ms、实例化+启动 0.013 ms（Node 24.18.0，100 次均值）；Python(wasmtime) 未测
- [x] OpenSSL 依赖在 Windows 上的分发方式：不依赖 OpenSSL（S-56）——`core/async/tls` 的 `openssl.mbt` 全部定义 `#cfg(not(platform="windows"))`；Windows 使用系统 Schannel（`schannel.mbt` 的 `extern "C" moonbit_rt_schannel_*`，由工具链运行时提供）；wasm 使用 `tls.wasm.mbt`

- [x] 差分测试 / oracle problem 学术出处：已补 McKeeman 1998（S-57）
- [x] DST 工业实践出处：已补 FoundationDB CACM 2023 / SIGMOD 2021 §4（S-58）
- [x] OSC 2026 规则核对（S-59）：申报 4/29–7/12、验收 7/13–17、展示 8/16；4~10k 为参考、只统计 4/29 后新增、验收需公开仓库+示例+CI+测试+mooncakes.io；仍待主办方确认：多仓库、GitLink/GitHub 是否二选一、测试与生成代码是否计入 LOC

- [x] binding-strategy §6 三项前瞻验证：js ESM 加载/调用开销（S-62）、桩签名推导覆盖率（S-63，含 `string[]`→`Array[Json]` 修复）、10k JSON 序列化占比（S-64）
