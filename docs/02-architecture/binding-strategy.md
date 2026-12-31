# 绑定策略（bridge）

> 状态：Approved · 对应 ADR-0003 · 风险 R-01 / R-02

## 1. bridge 要解决什么

`diff` 需要"用同一份输入打两侧"。要做到这点，必须能在**宿主语言里**调用端口产物，
或者让端口产物表现为一个可独立驱动的进程。两种路径的可行性差别很大，必须先在文档里定死。

## 2. 事实基线 [S-05]

| 事实 | 后果 |
| --- | --- |
| native 后端 `foreign_library` 只出静态库 `.a` / `.lib`，"does not produce a shared library such as a `.dll` or `.so`" | Python `ctypes`/`cffi` 无法直接加载 → 必须自写 C shim 把静态库包成 `.so` |
| 宿主必须先调 `moonbit_init()` | 任何嵌入式宿主都得带初始化样板；Node/Python 侧要额外封装 |
| `#export_name` 不可用于泛型函数、可选参数、方法 | 导出的接口面必须拍平成"具体类型 + 固定参数" |
| js 后端可输出 cjs / esm / iife | Node 侧 `import` 直接可用，无需 C 层 |
| wasm / wasm-gc 可导出函数，宿主通过 WebAssembly API 加载 | 可作为"零原生依赖"的跨语言通道，但需宿主支持 GC 提案 |
| ABI "aims to preserve ... but does not guarantee" | 绑定必须现生现用，不能入库 |
| 无 PyO3 / napi 等价物 | 没有"一条命令生成 Python/Node 原生扩展"的能力 |

## 3. 三条候选路径

| 路径 | 机制 | 优点 | 缺点 | 采用 |
| --- | --- | --- | --- | --- |
| **A. js 后端模块加载** | `moon build --target js --release` → ESM/CJS → Node `import` | 零 C 层、零 ABI 风险、启动快 | 只适用于 Node 宿主；无法给 Python | ✅ v0.1 主路径 |
| **B. 进程内协议桥** | 端口产物作为子进程，用 stdin/stdout(JSONL) 或本地 HTTP 交换输入输出 | 语言无关、天然隔离、可复用于 Python/Go | 每次调用进程开销；需要协议设计 | ✅ v0.1 兜底 / v0.2 扩展 |
| **C. wasm-gc 嵌入** | `moon build --target wasm-gc` → Node / wasmtime 加载 | 跨语言、沙箱、单文件 | GC 提案依赖、启动与序列化开销未验证 | ⚠️ v0.2 实验 |

**明确不采用**：自写 C shim 生成 `.so` + Python `ctypes`（成本高、需 MSVC/clang 链，且 ABI 无保证）。理由记入 ADR-0003。

> 注：rust-anything 的 `bridge` 之所以能"一条命令出 PyO3/napi 绑定"，是因为 Rust 生态已有这两套成熟框架。
> MoonBit 侧没有对应物，因此我们把"绑定"降级为"模块加载或进程协议"，把复杂度转移到协议设计上。

## 4. v0.1 `bridge` 的实际行为

```
moonbit-anything bridge --lang js --target js <entry>
```

产出（写入 `moonbit-anything/port/`，不入 `.mbt-anything/`）：

1. `moon.mod` —— `name = "<unit>_port"`、`preferred_target = "<js|native>"`（`--target` 缺省 js；BG-17）、`license = "Apache-2.0"`（新格式；`moon.mod.json` 已不被普通命令接受 [S-29]）
2. `src/moon.pkg` —— 不 import 任何包、只留提示注释（BG-20：桩只用预置 `Json`，写 `import { "moonbitlang/core/json" }` 会因为无人使用触发 `unused_package` 警告；本机对 `pkgtype(kind: "foreign_library")` 的支持未验证 [S-30]，生成物保持可编译的最小包；BG-17/BG-16）
3. `src/error.mbt` —— 桩引用的 `EngineError`（`Io(String)`）与 `error_io(...)`（BG-19：生成物必须自洽才能在独立目录编译）
4. `src/port.mbt` —— 待实现的端口桩，函数签名由录制中观测到的调用面 / IR 导出面推导
5. `README.md` —— 三步说明（填桩 / 补可执行入口 / 用内建 `replay` 产出 observed 后 `diff`）；**不生成驱动脚本**：驱动是 CLI 内建 `replay` 子命令（原 `driver/run.mjs` / `driver.mjs` 已于 2026-12-25 删除，ADR-0010 / BG-09）

**签名推导规则**：
- 只导出录制中实际出现过的调用面（不做泛化）
- 参数类型从录制样本推断（`string` / `number` / `bool` / `json`），无法推断的落为 `Json` 并在报告里标 `untyped`
- 有错误抛出的用例 → 端口签名带 `raise`，错误类型按 `03-spec/verdict-rules.md` 的映射表生成
- 有 class/构造器/方法序列的用例（RF-27）→ 生成 MoonBit `struct` + 方法，状态在 `struct` 里持有

### 4.5 解析路径（ADR-0006）

| 阶段 | 做法 |
| --- | --- |
| v0.1 | `bridge` 调 Node（TS 编译器 / esbuild）产出 `bridge-ir.json`，MoonBit 侧只消费 IR |
| 版本化 | IR schema 见 `03-spec/bridge-ir.md`（BI-01…BI-19），与录制 schema 同等对待 |
| 离线复用 | IR 与录制一起落盘，允许在没有 Node 的环境下只做"生成骨架" |
| 可选增强 | `moonbit-community/tree-sitter-javascript` 做二次校验（M3 评估） |

**为什么不让 MoonBit 自己解析 TS**：`#export_name` 不支持泛型/可选参数/方法 [S-05]，
意味着必须拿到 TS 的完整类型信息才能正确拍平；tree-sitter 的 CST 不含完整类型信息，
自建语义分析的成本高于首版收益。

### 4.6 每源语言一个适配层（对标 D3 [S-20]）

目录约定（v0.1 只有 `src/js/`）：

```
src/
├── core/        # 与语言无关：录制、比对、裁决
├── lang/js/     # 该源语言的：入口探测、IR 产出、驱动模板
└── target/mbt/  # 目标语言侧：骨架生成、moon 调用
```

新增源语言 = 新增一个 `lang/<x>/`，不改 `core/`。这条约束决定了 `core/` 里**不能出现任何 JS 特有概念**。

## 5. 多后端差异处理

同一个 unit 允许记录多个 target 的录制（`manifest.targets[]`）。
- 每个 target 各自一份 `recording.jsonl`
- `gate --target T` 只读取 T 的录制，禁止跨 target 比对
- 若用户未提供 T 的录制，`gate` 直接失败并提示 `record --target T`

## 6. 待验证清单（进 M1）

- [x] js 后端 ESM 导出加载与调用开销（目标：单次调用 < 1ms 额外开销）——W235 / CS-221 / S-62：`pkgtype(kind: "foreign_library")` + `#export_name` 在 0.1.20261218 产出 ESM `src.js`；Node 24.18.0 首次加载 3.04 ms、缓存后 0.003–0.012 ms，500k 次调用 1.05–6.96 ms（2.1–13.9 ns/次，与纯 JS 基线同量级）；本地无 Node 22（实测 Node 24.18.0，V8 可能内联）
- [x] 端口桩签名推导对"重载/动态类型"JS 代码的覆盖率——W235 / CS-221 / S-63：合成混合夹具实测 14 个参数槽中 typed 8（57%）/Json 6（43%），`UNTYPED.md` 5 条，重载拍平 `parse/parse_2/parse_3`，默认导出被忽略；并修复 `string[]` 被前缀误归 `String`（现 `Array[Json]`，BG-11）；真实项目统计仍未做
- [x] JSON 序列化在录制体量 10k 用例时的耗时占比——W235 / CS-221 / S-64：`perf_large_test` 扩展测 stringify 10000 个 Json；js 总 270 ms/序列化 19 ms（7%），native 总 806 ms/序列化 26 ms（3%）（debug 单次运行，`@async.now` 毫秒粒度），新增 `serialize_elapsed < 30000` 断言
- [x] 进程协议（路径 B）在 Windows 上的管道行为——W234 核对：Windows 上 `moon test --target native` 526/526 通过，其中 `proc_capture_test`/`harness/replay_test` 覆盖子进程 stdin/stdout 管道捕获与超时；`diff`/`gate --replay` 在样例上经子进程协议回放

## 7. 失效条件

- 若 MoonBit 官方提供 native 共享库（`.so`/`.dll`）导出 → 路径 C 与 A 的取舍需重评，本文档回退为 `Review`
- 若官方提供 Node/Python 绑定框架 → 直接替换本文档 §3，转回 rust-anything 式 `bridge`
