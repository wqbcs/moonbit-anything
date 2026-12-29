# MoonBit 生态清单（可复用件与缺口）

> 状态：Approved · 快照：2026-12-22 · 数据源：mooncakes.io `search` 接口 + 各仓库 README [S-16][S-17][S-18]
> 用途：决定"哪些不自己写"，并把缺口转成 `component-extraction.md` 的组件候选。
> 下载量为 mooncakes.io 返回的相对热度指标，用于判断"是否已被广泛验证"，不作为质量断言。

## 1. 标准库（`moonbitlang/core`）—— 标注"本机可用性"

> **重要**：下表混有两类事实 ——（a）仓库主干存在的包；（b）本机 `moon 0.1.20260703` 随附 core 里真实存在的包。
> 已按本机实测标注 [S-23][S-27]，未标注"(本机不可用)"的才是可直接依赖的。

| 包 | 能力 | 对本项目的作用 |
| --- | --- | --- |
| `diff`（**本机不可用**，开发仓有） | Myers / patience，`Hunk` 分组，unified / HTML / word 渲染 | 文本差异底座；M1 需降级（`piediff`/`difflib`/自建） |
| `quickcheck`（可用，但**接口有限**） | 本机实测仅 `Arbitrary` / `gen` / `samples`；**无 `Shrink`/`filter`/`check`** | 变异输入可用；属性收缩需自建 |
| `test` | `inspect(x, content=...)` 快照测试 + `__snapshot__/` | 工具自身的黄金文件测试 |
| `coverage` | `CoverageCounter` | 覆盖率统计；配合 `moon coverage` 出报告 |
| `async`（475 文件，**开发仓专有**） | `process / fs / http / tls / socket / shell / stdio / signal / tty / websocket / aqueue / semaphore` | **本机不可用**；是 record/replay 的主要 IO 依赖，但必须有兜底与版本锁定（R-17） |
| `argparse` | 命令、参数组、帮助渲染 | CLI 层（含 `--help` 渲染） |
| `json` | JSON 解析/序列化 | 录制格式与报告 |
| `net/url`（**本机不可用**） | URL 解析与查询串 | HTTP 录制的 URL 归一化 → 需自建最小解析或生态包 |
| `mime`（**本机不可用**） | MIME 类型 | 录制的 `content-type` 归类 → 可先按字符串前缀处理 |
| `encoding`（可用）/ `compress`·`crypto`（**本机不可用**） | 编解码、压缩、哈希 | 录制摘要与 gzip 抓包；sha256 需自建或生态包 |
| `bench` | 基准框架 | `bench` 命令的基础 |
| `lexbuf`（**本机不可用**） | 词法缓冲 | 输出流式切分 → 用 `bytes`/`buffer` 替代 |

## 2. 生态包 —— 复用（不重写）

| 包 | 热度 | 用途 | 在本项目里的角色 |
| --- | --- | --- | --- |
| `moonbitlang/parser` | 326k | MoonBit 语言 AST 与解析器 | **VR-19 反造假检测**用真实 AST 判"源码里出现录制值字面量"，替代正则 |
| `moonbit-community/moondiff` | 57k | MoonBit 语法感知 difftool（受 difftastic 启发，有在线 Review 站点）[S-13] | 差异渲染（带语法着色）可选 |
| `moonbit-community/piediff` | 14.9k | patience diff + 基础 Myers；API：`@piediff.Diff(old~, new~)` 与 `edits`；仓库带 `stable_check` CI [S-28] | **M1 首选降级方案**（本机 `core/diff` 不可用） |
| `bobzhang/difflib` | — | Python difflib 移植（SequenceMatcher/ndiff） | 差异格式对齐 Python 生态习惯 |
| `tiye/recollect` | 91 | 结构化 JSON diff/patch（面向状态同步，路径非 JSON Pointer） | **不用于路径定位**；路径用 RFC 6902 包或自建（R-15 调研结论） |
| `Xu107-hhh/moonbit-jsonpatch` | 71 | RFC 6902 + RFC 7386 | 差异的可回放补丁表达 |
| `Omochice/schema` | 2.7k | 类型派生 JSON Schema + 解码器 | 报告 schema 与录制 schema 的校验 |
| `tonyfettes/tree_sitter_javascript` | 198 | tree-sitter JS 语法（MoonBit 绑定） | bridge 在 MoonBit 内解析 JS 的可选路径 |
| `moonbit-community/tree-sitter-javascript` | 52 | 同上（社区维护版，v0.25.0） | **候选不可用（W236 复核：GitHub API 404，S-65）**；ADR-0006 仍以文本级提取为主路径，不依赖 tree-sitter |
| `dowdiness/js_engine` | 6.2k | 纯 MoonBit 跨后端 JS 引擎 | JS 语义 oracle 参考实现；可用于"端口 vs 原程序的第三解释器" |
| `moonbit-community/js-ffi` | — | 从 MoonBit 操作 JS 构造 | js 后端驱动的胶水 |
| `moonbit-community/evol-minifier` | 4.8k | JS 压缩/混淆器 | 参考其 JS 词法/AST 处理路径 |
| `kokic/talcparsec` / `moonbitstack/moonpsec` / `cogna-dev/parkit` | 8k / 3k / 212 | parser combinator | 自定义录制/协议语法时选用 |

## 3. 生态包 —— 相邻但**不复用**（边界要写清）

| 包 | 为什么不复用 |
| --- | --- |
| `moonbitstack/moontest` | 语言内测试框架（四维差分仲裁、归一化器、假时钟、TAP/JUnit/CTRF/SARIF）。**它是"同一进程内"的验证；我们的输入是"另一个语言的程序"。** 可选互操作：我们的报告输出对齐其报告字段命名 |
| `weopqrst/mooncassette` | LLM 交互的 cassette，场景固定为 LLM 调用 |
| `chenqi-arch/moonbit-project` | 已做 MoonBit 侧 HTTP 录制/回放，但只在语言内、不涉及外部进程与跨语言端口 |
| `LAOBIAO656/moonreplaykit` | 状态机回放，不处理进程 IO 与网络 |

## 4. 缺口清单（→ 组件候选，见 `06-ecosystem/component-extraction.md`）

| 缺口 | 现状证据 | 拟落地形态 | 优先级 |
| --- | --- | --- | --- |
| 进程级 record/replay（外部程序的 stdio/退出码/副作用） | 检索 `record/replay/cassette` 仅命中语言内场景 [S-16] | 社区包 `mbt-anything-harness` | P0 |
| 不确定性注入（时钟/随机/pid/TZ 统一钉住） | core 无对应包；`moontest` 只在测试进程内提供 FakeClock | 社区包 `deterministic`（可先做 `async` 之上的薄层） | P0 |
| `.mbti` → 绑定/骨架生成 | 无 `bindgen` 类包 | 工具内模块 + 可独立发布 `mbti-bindgen` | P1 |
| native 共享库（`.so`/`.dll`）导出 | 官方只有静态库 [S-05] | **上游 issue/RFC** 到 moon 工具链 | P1 |
| 结构化差异报告 schema（跨语言通用） | 各自定义，无统一 schema | 发布 JSON Schema 文件 + 校验包 | P1 |
| 录制夹具的脱敏与最小化 | 无包 | 工具内模块（`scan --secrets` / `minimize`） | P2 |
| MoonBit 二进制的多平台发布自动化（homebrew/scoop/deb） | 无 cargo-dist 等价物 | 独立工具 `moon-dist` | P2 |
| JS 语义兼容 oracle（number/string/regexp/Date 逐点对照） | rust-anything 有 `crates/js-compat`；MoonBit 无对应物 | 社区包 `js-semantics`（体量大，谨慎） | P3 |
