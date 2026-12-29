///|
/// v0.1 支持的子命令（docs/01-product/cli-surface.md §2）
pub(all) enum Command {
  Record
  Diff
  Gate
  Selftest
  Info
  Bridge
  Coverage
  Obligations
  Prove
  Setup
  App
  Go
  Confidence
  Fuzz
  Scan
  Replay
  Reduce
  Contract
  Trace
  Next
  Drift
  Mutate
  Inputs
  Bench
  Doctor
  Unknown
}

///|
pub fn Command::to_string(self : Command) -> String {
  match self {
    Record => "record"
    Diff => "diff"
    Gate => "gate"
    Selftest => "selftest"
    Info => "info"
    Bridge => "bridge"
    Coverage => "coverage"
    Obligations => "obligations"
    Prove => "prove"
    Setup => "setup"
    App => "app"
    Go => "go"
    Confidence => "confidence"
    Fuzz => "fuzz"
    Scan => "scan"
    Replay => "replay"
    Reduce => "reduce"
    Contract => "contract"
    Trace => "trace"
    Next => "next"
    Drift => "drift"
    Mutate => "mutate"
    Inputs => "inputs"
    Bench => "bench"
    Doctor => "doctor"
    Unknown => "unknown"
  }
}

///|
pub fn Command::parse(raw : String) -> Command {
  match raw {
    "record" => Record
    "diff" => Diff
    "gate" => Gate
    "selftest" => Selftest
    "info" => Info
    "bridge" => Bridge
    "coverage" => Coverage
    "obligations" => Obligations
    "prove" => Prove
    "setup" => Setup
    "app" => App
    "go" => Go
    "confidence" => Confidence
    "fuzz" => Fuzz
    "scan" => Scan
    "replay" => Replay
    "reduce" => Reduce
    "contract" => Contract
    "trace" => Trace
    "next" => Next
    "drift" => Drift
    "mutate" => Mutate
    "inputs" => Inputs
    "bench" => Bench
    "doctor" => Doctor
    _ => Unknown
  }
}

///|
/// 解析结果：字段顺序 command, flags, positionals, subcommand（W217：`app` 子命令）
pub struct ParsedArgs(Command, Map[String, String], Array[String], String)

///|
pub fn ParsedArgs::new(
  command : Command,
  flags : Map[String, String],
  positionals : Array[String],
) -> ParsedArgs {
  ParsedArgs(command, flags, positionals, "")
}

///|
/// W217 / CS-206：`app` 子命令名（`record` / `replay`；其它命令为空串）。
pub fn ParsedArgs::subcommand(self : ParsedArgs) -> String {
  self.3
}

///|
pub fn ParsedArgs::command(self : ParsedArgs) -> Command {
  self.0
}

///|
pub fn ParsedArgs::flag(self : ParsedArgs, name : String) -> String? {
  self.1.get(name)
}

///|
pub fn ParsedArgs::has_flag(self : ParsedArgs, name : String) -> Bool {
  self.1.get(name) is Some(_)
}

///|
pub fn ParsedArgs::positionals(self : ParsedArgs) -> Array[String] {
  self.2
}

///|
/// W181 / CS-186：v0.2+ 预留命令（`go`/`app *`，见 `cli-surface.md` §3；
/// `obligations`（W185）、`prove`（W187）与 `setup`（W188）已实现，不再属于保留命令）。
/// 保留命令与拼写错误分开提示：仍为 `Usage`（退出码 2），但消息为“未实现的子命令”。
/// W210 / CS-198：`app replay` 已实现（`Command::App`）；W221 / CS-209：`go` 已实现（`Command::Go`）。
/// 当前已无保留命令（函数保留以兼容旧调用与未来预留）。
pub fn is_reserved_command(name : String) -> Bool {
  match name {
    _ => false
  }
}

///|
/// 纯参数解析（不做 IO、不读环境变量）。
/// 规则：首个非选项是子命令；取值选项按 `flag_specs()` 取下一 token，布尔选项记为 `"true"`；
/// 取值选项缺失值（末尾或下一 token 以 `--` 开头）→ `Usage`（退出码 2，CS-167）；
/// 空 argv 或未知子命令返回 `Usage`（退出码 2）。
pub fn parse_args(argv : Array[String]) -> ParsedArgs raise EngineError {
  if argv.length() == 0 {
    raise error_usage(
      "缺少子命令（可用：record/diff/gate/selftest/info/bridge/coverage/confidence）",
    )
  }
  let command = Command::parse(argv[0])
  if command.to_string() == "unknown" {
    if is_reserved_command(argv[0]) {
      raise error_usage(
        "未实现的子命令: \{argv[0]}（v0.2+ 保留；见 cli-surface §3）",
      )
    }
    raise error_usage("未知子命令: \{argv[0]}")
  }
  let flags : Map[String, String] = Map([])
  let positionals : Array[String] = []
  // W210 / CS-198：`app` 需要子命令（`app replay` 已实现；`app record` 仍保留）
  let mut index = match command {
    App => resolve_app_subcommand(argv)
    _ => 1
  }
  let subcommand = match command {
    App => argv[1]
    _ => ""
  }
  while index < argv.length() {
    let item = argv[index]
    // W154 / CS-159：短选项 `-v`（ER-10 进度级别）等价 --verbose
    if item == "-v" {
      flags["verbose"] = "true"
      index = index + 1
    } else if item.has_prefix("--") {
      let name = item[2:].to_owned()
      if name.is_empty() {
        raise error_usage("非法的空选项")
      }
      match flag_kind(name) {
        Some(ValueFlag) => {
          if index + 1 >= argv.length() || argv[index + 1].has_prefix("--") {
            raise error_usage("选项 --" + name + " 需要取值")
          }
          flags[name] = argv[index + 1]
          index = index + 2
        }
        _ => {
          flags[name] = "true"
          index = index + 1
        }
      }
    } else {
      positionals.push(item)
      index = index + 1
    }
  }
  ParsedArgs(command, flags, positionals, subcommand)
}

///|
/// W161 / CS-166：命令元数据单一来源（命令 → 选项白名单 + 帮助行）。
/// 新增子命令/选项只需在这里登记；`allowed_flag_names`/`Command::all`/`help_text` 均由本表派生。
priv struct CommandSpec {
  command : Command
  flags : Array[String]
  help : Array[String]
}

///|
fn command_specs() -> Array[CommandSpec] {
  [
    {
      command: Command::Record,
      flags: [
        "observed", "entry", "dir", "root", "http-proxy", "save-cases", "synthetic",
        "target", "pin-clock", "inputs", "nondeterministic", "watch-files", "json",
        "verbose",
      ],
      help: [
        "  record <unit>      生成 recording.jsonl + manifest.json（--observed 普通模式；--http-proxy 显式代理捕获；--inputs 输入集驱动，仅 native；--pin-clock 固定时钟；--nondeterministic <csv> 声明非确定维度 time,elapsed,memory,unicode-normalization；--watch-files <csv> 声明副作用白名单；--json 输出 record@1）",
      ],
    },
    {
      command: Command::Diff,
      flags: [
        "dir", "root", "accept-known-diffs", "json", "strict", "max-report", "replay",
        "timeout", "float-tolerance", "report-junit", "report-tap", "report-sarif",
        "report-ctrf", "target", "report", "diagnose", "verbose", "trace",
      ],
      help: [
        "  diff <unit>        回放录制并比对端口（--json 输出 report@1；--report <path> 写文件；--strict；--float-tolerance <n>；--target <js|native|all>；--diagnose 写 diagnostics.json）",
      ],
    },
    {
      command: Command::Gate,
      flags: [
        "dir", "root", "accept-known-diffs", "json", "report", "replay", "timeout",
        "float-tolerance", "report-junit", "report-tap", "report-sarif", "report-ctrf",
        "target", "port", "strict", "diagnose", "verbose", "trace",
      ],
      help: [
        "  gate <unit>        合成裁决（diff + 构建/测试 + 豁免/已知差异；--target <js|native|all>；--strict；--diagnose 写 diagnostics.json）",
      ],
    },
    {
      command: Command::Selftest,
      flags: ["only", "json"],
      help: [
        "  selftest           植入造假端口并验证工具会拒绝（17 类；--only <tactic> 只跑一类；--json 输出 selftest@1）",
      ],
    },
    {
      command: Command::Info,
      flags: ["json", "dir", "root"],
      help: [
        "  info [unit]        打印工具链版本与支持的 target（--json；给 unit 时附 manifest 摘要）",
      ],
    },
    {
      command: Command::Coverage,
      flags: ["dir", "root", "json", "target", "strict"],
      help: [
        "  coverage <unit>    录制覆盖的行为面（--json；--target <js|native>；--strict）",
      ],
    },
    {
      command: Command::Obligations,
      flags: ["dir", "root", "json", "target", "strict"],
      help: [
        "  obligations <unit> 行为义务清单（只读已有证据；--json 输出 obligations@1；--target <js|native>；--strict）",
      ],
    },
    {
      command: Command::Prove,
      flags: [
        "dir", "root", "json", "target", "port", "strict", "float-tolerance", "accept-known-diffs",
        "report",
      ],
      help: [
        "  prove <unit>       证明汇总裁决（契约+评估+义务+构建证据；--json 输出 proof@1；--target <js|native>；--port <port-dir>；--strict；--float-tolerance <n>；--accept-known-diffs <n>；--report <path>）",
      ],
    },
    {
      command: Command::Setup,
      flags: ["dir", "root", "entry", "target", "force", "session", "json"],
      help: [
        "  setup <unit>       初始化 unit 模板（--dir <已存在目录>；--entry <path>；--target <js|native>；--force；--session 同写 session.json；--json 输出 setup@1）",
      ],
    },
    {
      command: Command::Go,
      flags: [
        "dir", "root", "entry", "observed", "inputs", "target", "watch-files", "nondeterministic",
        "pin-clock", "port", "strict", "float-tolerance", "accept-known-diffs", "bridge",
        "bridge-out", "json",
      ],
      help: [
        "  go <unit>          编排 record →（--bridge）bridge → gate（仅 native；--dir/--root/--entry/--observed <observed.jsonl> 或 --inputs <input-set.json>；--target <js|native>；--watch-files <csv>；--nondeterministic <csv>；--pin-clock <iso>；--port <port-dir>；--strict；--float-tolerance <n>；--accept-known-diffs <n>；--bridge；--bridge-out <dir>；--json 输出 go@1）",
      ],
    },
    {
      command: Command::App,
      flags: ["dir", "root", "out", "timeout", "observed", "json"],
      help: [
        "  app replay|record <unit>  会话级回放（replay：--out <observed.jsonl>/--timeout <ms>）或由会话观测生成录制（record：--observed <observed.jsonl>）；--dir/--root；--json 输出 app-replay@1 / app-record@1",
      ],
    },
    {
      command: Command::Confidence,
      flags: [
        "dir", "root", "json", "accept-known-diffs", "float-tolerance", "target",
        "strict", "trace", "diagnose",
      ],
      help: [
        "  confidence <unit>  覆盖 + 新输入验证证据（--json；--target <js|native>；--strict；--trace 逐动作轨迹行；--diagnose 写 diagnostics.json）",
      ],
    },
    {
      command: Command::Bridge,
      flags: [
        "dir", "root", "out", "ir", "entry", "force", "lang", "target", "json",
      ],
      help: [
        "  bridge <unit>      生成端口骨架（--out / --ir / --force；--lang js --target <js|native>；--json 输出 bridge@1）",
      ],
    },
    {
      command: Command::Fuzz,
      flags: [
        "dir", "root", "plan", "per-input", "original", "port", "float-tolerance",
        "target", "strict", "json",
      ],
      help: [
        "  fuzz <unit>        生成变异计划（--plan / --per-input）；--original/--port 执行并写 fuzz.json（--json 输出 fuzz@1）；--target <js|native>；--strict",
      ],
    },
    {
      command: Command::Scan,
      flags: ["dir", "root", "json"],
      help: [
        "  scan <unit>        扫描疑似密钥（命中即退出码 1；--json 输出 scan@1）",
      ],
    },
    {
      command: Command::Contract,
      flags: ["dir", "root", "write", "json"],
      help: [
        "  contract <unit>    校验录制契约指纹（contract.json）；--write 重签；--json 输出 contract-report@1",
      ],
    },
    {
      command: Command::Reduce,
      flags: [
        "dir", "root", "per-input", "original", "port", "out", "budget", "float-tolerance",
        "target", "strict", "json",
      ],
      help: [
        "  reduce <unit>      对 fuzz 发现的分歧输入做归约（--original / --port / --out / --budget / --target / --strict；--json 输出 reduction@1）",
      ],
    },
    {
      command: Command::Trace,
      flags: ["root", "json", "check"],
      help: [
        "  trace              仓库自检：规则/测试/traceability 统计（--root / --json / --check）",
      ],
    },
    {
      command: Command::Next,
      flags: [
        "dir", "root", "json", "port", "float-tolerance", "target", "strict", "trace",
        "diagnose",
      ],
      help: [
        "  next <unit>        根据当前证据给出下一步命令（不执行；--json；--target <js|native>；--strict；--trace 逐动作轨迹行；--diagnose 写 diagnostics.json）",
      ],
    },
    {
      command: Command::Drift,
      flags: [
        "dir", "root", "original", "json", "timeout", "target", "strict", "float-tolerance",
        "trace", "diagnose",
      ],
      help: [
        "  drift <unit>       检查原程序是否已漂移（重放 --original 与原录制比对；--json；--target <js|native>；--strict；--float-tolerance <n>；--trace；--diagnose 写 diagnostics.json）",
      ],
    },
    {
      command: Command::Mutate,
      flags: ["dir", "root", "json", "target", "strict", "float-tolerance"],
      help: [
        "  mutate <unit>      观测变异存活检查（改动 observed 期望看录制集能否拒；--json；--target <js|native>；--strict；--float-tolerance <n>）",
      ],
    },
    {
      command: Command::Inputs,
      flags: ["seed", "unit", "out", "json"],
      help: [
        "  inputs --seed <seed.jsonl> --unit <unit> --out <input-set.json>", "                    外部输入种子（JSONL）→ input-set@1（--json 输出 inputs@1 摘要）",
      ],
    },
    {
      command: Command::Bench,
      flags: [
        "dir", "root", "original", "port", "repeat", "json", "target", "strict",
        "float-tolerance",
      ],
      help: [
        "  bench <unit>      对比原程序与端口的回放耗时（--original/--port/--repeat/--json；--target <js|native>；--strict；--float-tolerance <n>）",
      ],
    },
    {
      command: Command::Doctor,
      flags: ["json"],
      help: [
        "  doctor            环境自检：moon/node/目标/环境变量/当前目录（--json 输出 doctor@1；必需项失败 exit 1）",
      ],
    },
    {
      command: Command::Replay,
      flags: [
        "entry", "plan", "out", "timeout", "watch-files", "json", "verbose", "trace",
      ],
      help: [
        "  replay <recording.jsonl> --entry <port> --out <observed.jsonl> [--plan <input-set.json>] [--timeout ms] [--watch-files <csv>] [--trace] [--json]",
        "                     用内建回放器执行录制（含 stateful / --plan），不依赖 driver.mjs；--watch-files 采集文件副作用；--json 输出 replay@1",
      ],
    },
  ]
}

///|
/// W161 / CS-166：全部已实现子命令（不含 Unknown）；供帮助/文档/测试遍历，新增命令必须入表。
pub fn Command::all() -> Array[Command] {
  let out : Array[Command] = []
  for spec in command_specs() {
    out.push(spec.command)
  }
  out
}

///|
/// W162 / CS-167：选项取值类型（布尔 vs 取值）。新增选项必须在 `flag_specs()` 登记类型。
priv enum FlagKind {
  BoolFlag
  ValueFlag
}

///|
priv struct FlagSpec {
  name : String
  kind : FlagKind
}

///|
/// W162 / CS-167：全部已实现选项的类型表（唯一来源；新增选项/全局选项必须在此登记）。
fn flag_specs() -> Array[FlagSpec] {
  [
    { name: "observed", kind: ValueFlag, },
    { name: "entry", kind: ValueFlag, },
    { name: "dir", kind: ValueFlag, },
    { name: "root", kind: ValueFlag, },
    { name: "http-proxy", kind: BoolFlag, },
    { name: "save-cases", kind: BoolFlag, },
    { name: "synthetic", kind: BoolFlag, },
    { name: "target", kind: ValueFlag, },
    { name: "pin-clock", kind: ValueFlag, },
    { name: "inputs", kind: ValueFlag, },
    { name: "nondeterministic", kind: ValueFlag, },
    { name: "watch-files", kind: ValueFlag, },
    { name: "json", kind: BoolFlag, },
    { name: "verbose", kind: BoolFlag, },
    { name: "accept-known-diffs", kind: ValueFlag, },
    { name: "strict", kind: BoolFlag, },
    { name: "max-report", kind: ValueFlag, },
    { name: "replay", kind: ValueFlag, },
    { name: "timeout", kind: ValueFlag, },
    { name: "float-tolerance", kind: ValueFlag, },
    { name: "report-junit", kind: ValueFlag, },
    { name: "report-tap", kind: ValueFlag, },
    { name: "report-sarif", kind: ValueFlag, },
    { name: "report-ctrf", kind: ValueFlag, },
    { name: "report", kind: ValueFlag, },
    { name: "diagnose", kind: BoolFlag, },
    { name: "trace", kind: BoolFlag, },
    { name: "only", kind: ValueFlag, },
    { name: "out", kind: ValueFlag, },
    { name: "ir", kind: ValueFlag, },
    { name: "force", kind: BoolFlag, },
    { name: "session", kind: BoolFlag, },
    { name: "lang", kind: ValueFlag, },
    { name: "plan", kind: ValueFlag, },
    { name: "per-input", kind: ValueFlag, },
    { name: "original", kind: ValueFlag, },
    { name: "port", kind: ValueFlag, },
    { name: "budget", kind: ValueFlag, },
    { name: "write", kind: BoolFlag, },
    { name: "check", kind: BoolFlag, },
    { name: "seed", kind: ValueFlag, },
    { name: "unit", kind: ValueFlag, },
    { name: "repeat", kind: ValueFlag, },
    { name: "no-color", kind: BoolFlag, },
    { name: "bridge", kind: BoolFlag, },
    { name: "bridge-out", kind: ValueFlag, },
  ]
}

///|
fn flag_kind(name : String) -> FlagKind? {
  for spec in flag_specs() {
    if spec.name == name {
      return Some(spec.kind)
    }
  }
  None
}

///|
/// W162 / CS-167：选项类型名（`"bool"` / `"value"` / `"unknown"`），供测试/文档/工具校验。
pub fn flag_kind_name(name : String) -> String {
  match flag_kind(name) {
    Some(BoolFlag) => "bool"
    Some(ValueFlag) => "value"
    None => "unknown"
  }
}

///|
/// 已实现选项白名单（docs/01-product/cli-surface.md CS-17 / CS-166）
/// 未接线选项必须 fail-fast，不得静默忽略。
pub fn allowed_flag_names(command : Command) -> Array[String] {
  for spec in command_specs() {
    if spec.command.to_string() == command.to_string() {
      return spec.flags
    }
  }
  []
}

///|
/// 收集已解析的标志名（用于 CS-17 校验与诊断）
pub fn ParsedArgs::flag_names(self : ParsedArgs) -> Array[String] {
  self.1.keys().collect()
}

///|
/// 全局选项：对每个子命令都接受（不参与子命令白名单）。
/// 工具当前不输出 ANSI 彩色，`--no-color` / `NO_COLOR` / `MBT_ANY_NO_COLOR` 为保留开关（cli-surface §1）。
pub fn global_flag_names() -> Array[String] {
  ["no-color"]
}

///|
/// CS-17 / ER-14：未知或未接线的选项 → Usage（退出码 2），消息必须含选项名。
pub fn validate_flags(parsed : ParsedArgs) -> Unit raise EngineError {
  let command = parsed.command()
  let allowed = allowed_flag_names(command)
  let global = global_flag_names()
  let unknown : Array[String] = []
  for name in parsed.flag_names() {
    if !allowed.contains(name) && !global.contains(name) {
      unknown.push("--" + name)
    }
  }
  if unknown.length() > 0 {
    unknown.sort()
    raise error_usage(
      "未实现的选项: " +
      unknown.join(" ") +
      "（子命令: " +
      command.to_string() +
      "；见 docs/01-product/cli-surface.md CS-17）",
    )
  }
}

///|
/// 帮助文本（CS-18 / CS-166）：用法写 stdout、退出码 0；命令帮助行由 `command_specs()` 表驱动，
/// 全部白名单选项必须在帮助中出现（`cli_args_test` 守卫）。
pub fn help_text() -> String {
  let lines : Array[String] = [
    "moonbit-anything — 把程序逐块移植到 MoonBit，并用录制回放证明行为一致",
    "", "用法:", "  moonbit-anything <命令> [选项] <unit>", "", "命令:",
  ]
  for spec in command_specs() {
    for line in spec.help {
      lines.push(line)
    }
  }
  let tail : Array[String] = [
    "  help               显示本帮助（同 --help / -h）", "", "通用选项:",
    "  --dir <path>       unit 目录（优先于 --root）", "  --root <path>      工作目录根（等价 MBT_ANY_ROOT；默认 .）",
    "  --json             机器可读输出（report@1）", "  --replay <entry>   diff/gate 前用内建回放器执行端口（native 后端）",
    "  --timeout <ms>     --replay 的子进程超时（默认 30000）", "  --target <t|all>   diff/gate/coverage/confidence/next/drift/mutate/bench/fuzz/reduce 指定后端（diff/gate 另支持 all）",
    "  --port <dir>       gate 的端口 MoonBit 包目录（执行 moon build/test；优先于 manifest.port）",
    "  --accept-known-diffs <n>  接受已复核的已知差异条数（diff/gate/confidence/next）",
    "  --max-report <n>          限制报告差异条目数（diff/gate，默认 50）",
    "  --report-junit/--report-tap/--report-sarif/--report-ctrf <path>  报告投影（diff/gate）",
    "  --save-cases / --synthetic  record --http-proxy 保存明文 body（仅合成数据，必须成对）",
    "  --no-color         关闭彩色（当前工具不输出 ANSI 彩色，保留开关）",
    "  -v, --verbose      进度级别（ER-10）：阶段 record/replay/build/test/compare/judge 的开始与耗时写 stderr（仅人读模式；--json 时静默）",
    "  --trace            轨迹级别（ER-11）：每个 action 一行（case_id/耗时/命中/输出长度与哈希前缀）写 stderr，不打印 stdout/stderr 正文（diff/gate/replay；replay 与 --plan 互斥）",
    "  --help, -h         显示帮助并退出 0", "", "退出码: 0 通过 / 1 差异或裁决失败 / 2 用法错误 / 3 环境或工具链错误 / 4 内部错误",
    "未实现的选项会明确报错（退出码 2），不会静默忽略（CS-17）。",
    "详见 docs/01-product/cli-surface.md。",
  ]
  for line in tail {
    lines.push(line)
  }
  lines.join("\n")
}

///|
/// CS-53：解析 `--accept-known-diffs <n>`：缺省 0；必须是非负十进制整数（拒绝 `0x3` 等非十进制写法），
/// 否则 Usage（退出码 2）；不得静默按 0 处理。
pub fn resolve_accepted_count(raw : String?) -> Int32 raise EngineError {
  match raw {
    None => 0
    Some(text) => {
      let trimmed = text.trim()
      let mut all_digits = trimmed.length() > 0
      let mut i = 0
      while i < trimmed.length() {
        match trimmed.get_char(i) {
          Some(ch) => if !ch.is_ascii_digit() { all_digits = false }
          None => all_digits = false
        }
        i = i + 1
      }
      if !all_digits {
        raise error_usage(
          "--accept-known-diffs 需要非负十进制整数，实际: " + text,
        )
      }
      let value : Int32 = @string.parse_int(trimmed) catch {
        _ =>
          raise error_usage(
            "--accept-known-diffs 需要非负十进制整数，实际: " + text,
          )
      }
      if value < 0 {
        raise error_usage(
          "--accept-known-diffs 需要非负十进制整数，实际: " + text,
        )
      }
      value
    }
  }
}

///|
/// 解析 `--max-report`（CS-19）：未提供默认 50；必须是正整数，否则 Usage（退出码 2）。
pub fn resolve_max_report(raw : String?) -> Int32 raise EngineError {
  match raw {
    None => 50
    Some(text) => {
      let value = @string.parse_int(text.trim()) catch {
        _ => raise error_usage("--max-report 需要正整数，实际: " + text)
      }
      if value <= 0 {
        raise error_usage("--max-report 需要正整数，实际: " + text)
      }
      value
    }
  }
}
