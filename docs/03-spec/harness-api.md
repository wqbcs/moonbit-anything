# 可执行规格：harness / deterministic API

> 状态：Approved · ID 前缀 `HA-` · 对应组件 C1（harness）、C2（deterministic）、C4（proc-capture）
> 作用：把"要贡献给生态的三个包"的对外 API 冻结在这里，实现与文档同源。
> 这些包**必须能脱离 `moonbit-anything` 独立使用**（章程 §10）。

## 1. 共同约束

| 规则 | 内容 |
| --- | --- |
| HA-01 | 三个包都声明 `supported_targets`；`harness`/`proc-capture` 为 `native`（依赖进程与文件），`deterministic` 为 `+all`（可用 `js` 后端在测试里跑） |
| HA-02 | 公开 API 不得泄漏 `Json` 之外的动态类型；`Json` 只用于可跨语言传输的值 |
| HA-03 | 所有错误用 `suberror` 表达，不得 `panic`；`panic` 只允许出现在"不可恢复的内部不变量" |
| HA-04 | 测试必须能在无网络环境跑（用 `virtual` 平台包注入 fake 实现，见 `architecture.md` §1.5） |
| HA-04a | 本文件引用的 `@process` API 来自开发仓文档 [S-18]，**本机 stable 工具链不可用**（[S-23]）；实现前必须在目标工具链上重新核对签名（R-17） |

## 2. `@deterministic`（C2）

```moonbit
/// 一个确定性作用域：时间、随机、环境、PID 全部由 scope 决定
pub struct Scope

/// 创建作用域；tz 缺省 "UTC"
pub fn Scope::new(clock? : String, seed? : UInt64, tz? : String, pid? : Int) -> Scope

pub fn Scope::now(self : Scope) -> @time.Instant     // 固定时间，多次调用返回同一值
pub fn Scope::now_rfc3339(self : Scope) -> String
pub fn Scope::random_uint(self : Scope, bound : UInt64) -> UInt64   // 由 seed 派生，序列确定
pub fn Scope::env(self : Scope) -> Map[String, String]              // 白名单 env
pub fn Scope::pid(self : Scope) -> Int                             // 假 PID
pub fn Scope::advance(self : Scope, ms : Int64) -> Unit            // 手动推进虚拟时钟
```

| 规则 | 内容 |
| --- | --- |
| HA-05 | 同一 `seed` + 同一调用序列 → `random_uint` 序列完全一致（跨进程、跨平台一致） |
| HA-06 | `Scope::advance` 只能前进，不能回退（回退直接 `raise`） |
| HA-07 | `Scope` 未显式使用时，包不得改变宿主程序的默认行为（无全局副作用） |
| HA-08 | 序列算法必须在文档中固定（记录算法名与参数），否则跨版本无法复现 |

## 3. `@proc-capture`（C4）

```moonbit
pub struct Capture

pub fn Capture::from_streams(stdout : Bytes, stderr : Bytes, exit : Int) -> Capture

/// 归一化前的原始观测
pub fn Capture::stdout(self : Capture) -> Bytes
pub fn Capture::stderr(self : Capture) -> Bytes
pub fn Capture::exit(self : Capture) -> Int          // 信号为负数

/// 编码策略：>1MiB 截断、二进制 base64、ANSI 剥离
pub fn Capture::encode(self : Capture, policy : EncodePolicy) -> Json
```

```moonbit
pub enum EncodePolicy {
  Strict          // 原样，超出上限报错
  Truncate(Int)   // 超限截断并标注
  B64             // 一律 base64
}
```

| 规则 | 内容 |
| --- | --- |
| HA-09 | 默认策略为 `Truncate(1_048_576)`，与 `recording-format.md` RF-15 一致 |
| HA-10 | 含 `\0` 的流必须走 base64（RF-14）；`encode` 必须在 `truncated` 字段写出原始字节数 |
| HA-11 | ANSI 剥离是**可选**步骤，默认关闭；开启时必须在编码结果里标记 `ansi_stripped: true`（对应 VR-02 的 `loosened`） |
| HA-12 | 10 MiB 输入不得 OOM（流式处理，缓冲上限 2 MiB） |

## 4. `@harness`（C1）

```moonbit
pub struct Recorder

pub fn Recorder::new(unit : String, target : Target) -> Recorder
pub fn Recorder::record_cmd(self : Recorder, cmd : @process.Cmd, policy : CapturePolicy) -> Unit
pub fn Recorder::record_http(self : Recorder, req : Request, resp : Response) -> Unit
pub fn Recorder::save(self : Recorder, path : String) -> Unit      // JSONL，格式见 RF-01…RF-30

pub struct Replayer

pub fn Replayer::load(path : String) -> Replayer raise HarnessError
pub fn Replayer::run(self : Replayer, driver : Driver) -> Array[Diff]
```

```moonbit
pub enum Target { Js; WasmGc; Native }

pub struct CapturePolicy {
  watch_files : Array[String]   // 副作用观测白名单（RF-16）
  env_allow : Array[String]     // RF-22
  pin_clock : String?           // RF-08
}
```

| 规则 | 内容 |
| --- | --- |
| HA-13 | `Replayer::load` 必须校验 `schema` 主版本与 `target`；非法即 `raise`（对齐 RF-06/RF-07） |
| HA-14 | `Replayer` 必须保序回放（RF-03），且遇到 `id` 不连续时 `raise`（录制被截断） |
| HA-15 | `Diff` 结构固定为 `{case_id, kind, path, expected, actual, loc}`；`kind` 取值域见 `verdict-rules.md` §2 |
| HA-16 | `Recorder` 与 `Replayer` 都不得读取用户源码；只看录制与驱动 |
| HA-17 | `driver` 是宿主侧适配层（js 后端用 Node 脚本），不得要求 harness 认识具体语言 |

## 5. 包级质量门槛（章程 §6 的落地）

| 规则 | 内容 |
| --- | --- |
| HA-18 | 三个包各自 README 必须含：一段 10 行内可跑通的示例、支持矩阵、不做什么 |
| HA-19 | 每个公开函数至少一个测试；错误路径至少一个测试（`raise` 断言） |
| HA-20 | `moon test --target native` 与（对 `deterministic`）`--target js` 都必须绿 |

## 6. 对应测试（M1 交付）

| 用例 ID | 测试点 |
| --- | --- |
| HA-T01 | 同 seed 跨进程随机序列一致 |
| HA-T02 | `advance` 回退被拒 |
| HA-T03 | 截断 + 原始字节数正确 |
| HA-T04 | 含 `\0` 输出走 base64 |
| HA-T05 | 10 MiB 输入不 OOM |
| HA-T06 | 录制/回放 1000 条 ≤ 10s |
| HA-T07 | `id` 不连续时 `raise` |
| HA-T08 | 非法 schema/target 时 `raise` |
