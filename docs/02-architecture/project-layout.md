# 工程结构、包划分与公共约定

> 状态：Approved · 2026-12-22 · 服务于 M1 开工（此前文档只写"怎么验"，没写"代码放哪"）

## 1. 仓库结构

```
moonbit-anything/
├── moon.work                 # 工作区：CLI 与可独立发布的组件包同仓开发（本地依赖只认工作区）
├── moon.mod                  # 模块元数据（namespace = GitHub 用户名，见 contest-fit §6）
├── moon.pkg                  # 根包（通常只放共享约定）
├── LICENSE / NOTICE          # Apache-2.0 + 上游参考声明
├── README.md
├── AGENTS.md
├── docs/                     # 事实源（本目录）
├── src/
│   ├── cli/                  # 命令解析、退出码、输出渲染
│   ├── core/
│   │   ├── model/            # 纯数据：录制/IR/报告/差异/裁决（无 IO）
│   │   ├── record/           # 录制编排（依赖 platform）
│   │   ├── replay/           # 回放编排（依赖 platform）
│   │   ├── compare/          # 归一化 + 比对（纯函数）
│   │   ├── judge/            # 裁决合成、not_proven、计数恒等式
│   │   └── report/           # report@1 与各格式投影
│   ├── harness/              # C1 包（可独立发布）
│   ├── deterministic/        # C2 包
│   ├── proc-capture/         # C4 包
│   ├── lang/js/              # IR 产出（调宿主）+ 驱动模板
│   ├── target/mbt/           # 骨架生成 + moon 调用封装
│   └── platform/             # virtual 包：进程/时钟/网络抽象
│       ├── platform_native/  # 真实实现
│       └── platform_test/    # fake 实现（CI 无网络可跑）
├── examples/                 # 每个 unit 一个目录：recording + 端口 + README
└── tests/                    # 集成测试与 selftest 夹具
```

| 规则 | 内容 |
| --- | --- |
| PL-01 | `core/model` 与 `core/compare` 必须是**纯函数包**（不 import `platform`、不做 IO），以便在 `js` 后端下跑得快 |
| PL-02 | 一切 IO 只能出现在 `platform` 的实现包里；`core/*` 通过虚接口调用 |
| PL-03 | `lang/<x>` 只允许放"该源语言特有"的代码；`core` 内出现任何 JS 概念即视为违规（ADR-0007） |
| PL-04 | 可独立发布的包（`harness` / `deterministic` / `proc-capture`）不得反向依赖 `cli` 或 `core/record` |
| PL-05 | 每个包目录必须有 `README.mbt.md`（含 10 行内示例）与 `pkg.generated.mbti`（`moon info` 产出） |

## 2. 包依赖方向（单向）

```
cli ──> core/record ──> platform ──> platform_native
 │        core/replay ─┘              platform_test
 ├──> core/compare ──> core/model
 ├──> core/judge ────> core/model
 └──> core/report ───> core/model
lang/js ──> core/model（产出 IR）；target/mbt ──> core/model + mooniface
harness/deterministic/proc-capture ──> platform（仅此一条向上的边）
```

| 规则 | 内容 |
| --- | --- |
| PL-06 | 禁止环依赖；`core/model` 不得依赖任何其它内部包 |
| PL-07 | `platform` 是唯一允许"按后端分化实现"的地方；其它包写 `supported_targets` 后保持单一实现 |

## 3. 错误类型与诊断

| 规则 | 内容 |
| --- | --- |
| PL-08 | 统一错误类型：`suberror EngineError { Usage(String); NotFound(String); InvalidFormat(String, String); Io(String); Toolchain(String); Internal(String) }` |
| PL-09 | 错误 → 退出码映射：`Usage`→2、`NotFound`→2、`InvalidFormat`→4、`Io`→3、`Toolchain`→3、`Internal`→4（与 `cli-surface.md` §1 对齐） |
| PL-10 | 诊断输出统一前缀 `moonbit-anything: `，形如 `moonbit-anything: 无法解析录制第 3 行 (InvalidFormat)`；人读信息走 stderr，机器信息走 `--json` |
| PL-11 | 不得用 `panic` 表达可恢复错误；`panic` 仅用于内部不变量，且必须在报告中标记 `verdict=error` |

## 4. 日志与可观测

| 规则 | 内容 |
| --- | --- |
| PL-12 | 默认静默（除结果）；`-v` 输出阶段进度，`--trace` 输出每条 action 的执行轨迹（stderr） |
| PL-13 | 日志不得包含录制正文（stdout/stderr 内容、HTTP body）；只允许 `case_id`、长度、哈希前缀 |
| PL-14 | 每次运行结束输出一行摘要：`unit=<u> target=<t> verdict=<v> cases=<n> diff=<n> skipped=<n>` |

## 5. 编码与格式约定

| 规则 | 内容 |
| --- | --- |
| PL-15 | 源文件 UTF-8、LF；仓库根加 `.gitattributes`（`* text=auto eol=lf`） |
| PL-16 | 所有 JSON 输出两空格缩进、键序固定（按 spec 文档顺序），保证 diff 稳定 |
| PL-17 | 时间一律 RFC3339 UTC（`Z`），时长用毫秒整数 |
| PL-18 | 版本号语义化；报告与 IR 内嵌 `mbt_any` 版本与 `moon` 版本 |
| PL-19 | 并发：录制逐个 action 串行；回放中的 HTTP 与进程可并行，但必须**保持结果顺序**（按 `case_id` 排序后输出） |
| PL-20 | 超时：单个 action 默认 30s，可 `--timeout <sec>` 覆盖；超时记为 `kind=timeout`（已进 `verdict-rules.md` §2，VR-14 直接 fail） |
| PL-21 | **只用新格式** `moon.mod` / `moon.pkg`；`moon.mod.json` 已不被普通命令接受 [S-29]。任何生成器（含 `bridge`、`mbti-bindgen`）都不得产出 `.json` 清单 |
| PL-22 | 本地依赖只能通过 `moon.work` 的 `members` 解析；`@version` 在本地解析时被忽略 [S-29] → 组件包与 CLI 同仓用工作区，发布时仍各自独立发包 |

## 6. 与规格的对应

| 本文件规则 | 对应规格 |
| --- | --- |
| PL-09 退出码 | `01-product/cli-surface.md` §1 |
| PL-11/PL-14 诊断与摘要 | `03-spec/verdict-rules.md` VR-13…VR-18 |
| PL-15/PL-16 JSON | `03-spec/recording-format.md` RF-01…RF-05、`manifest-format.md` MF-02 |
| PL-19 顺序 | `recording-format.md` RF-03、`verdict-rules.md` VR-05 |
| PL-20 超时 | 已对齐（W236）：`verdict-rules.md` §2 封闭集含 `timeout`（VR-14 直接 fail）与 `build`（VR-30/VR-35） |
