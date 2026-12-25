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
  Confidence
  Fuzz
  Scan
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
    Confidence => "confidence"
    Fuzz => "fuzz"
    Scan => "scan"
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
    "confidence" => Confidence
    "fuzz" => Fuzz
    "scan" => Scan
    _ => Unknown
  }
}

///|
/// 解析结果：字段顺序 command, flags, positionals
pub struct ParsedArgs(Command, Map[String, String], Array[String])

///|
pub fn ParsedArgs::new(
  command : Command,
  flags : Map[String, String],
  positionals : Array[String],
) -> ParsedArgs {
  ParsedArgs(command, flags, positionals)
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
/// 纯参数解析（不做 IO、不读环境变量）。
/// 规则：首个非选项是子命令；`--key value` 收集为标志；`--flag` 记为 `"true"`；
/// 空 argv 或未知子命令返回 `Usage`（退出码 2）。
pub fn parse_args(argv : Array[String]) -> ParsedArgs raise EngineError {
  if argv.length() == 0 {
    raise error_usage(
      "缺少子命令（可用：record/diff/gate/selftest/info/bridge/coverage/confidence）",
    )
  }
  let command = Command::parse(argv[0])
  if command.to_string() == "unknown" {
    raise error_usage("未知子命令: \{argv[0]}")
  }
  let flags : Map[String, String] = Map([])
  let positionals : Array[String] = []
  let mut index = 1
  while index < argv.length() {
    let item = argv[index]
    if item.has_prefix("--") {
      let name = item[2:].to_owned()
      if name.is_empty() {
        raise error_usage("非法的空选项")
      }
      if index + 1 < argv.length() && !argv[index + 1].has_prefix("--") {
        flags[name] = argv[index + 1]
        index = index + 2
      } else {
        flags[name] = "true"
        index = index + 1
      }
    } else {
      positionals.push(item)
      index = index + 1
    }
  }
  ParsedArgs::new(command, flags, positionals)
}

///|
/// 已实现选项白名单（docs/01-product/cli-surface.md CS-17 / ADR-0011）
/// 未接线选项必须 fail-fast，不得静默忽略。
pub fn allowed_flag_names(command : Command) -> Array[String] {
  match command {
    Record => ["observed", "entry", "dir", "root"]
    Diff =>
      [
        "dir", "root", "accept-known-diffs", "allow-fallback", "json", "strict",
        "report-junit", "report-tap", "report-sarif", "report-ctrf",
      ]
    Gate =>
      [
        "dir", "root", "accept-known-diffs", "allow-fallback", "json", "report",
        "report-junit", "report-tap", "report-sarif", "report-ctrf",
      ]
    Selftest => []
    Info => ["json"]
    Bridge => ["dir", "root", "out", "ir", "force"]
    Coverage => ["dir", "root", "json"]
    Confidence =>
      ["dir", "root", "json", "accept-known-diffs", "allow-fallback"]
    Fuzz => ["dir", "root", "plan", "per-input"]
    Scan => ["dir", "root"]
    Unknown => []
  }
}

///|
/// 收集已解析的标志名（用于 CS-17 校验与诊断）
pub fn ParsedArgs::flag_names(self : ParsedArgs) -> Array[String] {
  self.1.keys().collect()
}

///|
/// CS-17 / ER-14：未知或未接线的选项 → Usage（退出码 2），消息必须含选项名。
pub fn validate_flags(parsed : ParsedArgs) -> Unit raise EngineError {
  let command = parsed.command()
  let allowed = allowed_flag_names(command)
  let unknown : Array[String] = []
  for name in parsed.flag_names() {
    if !allowed.contains(name) {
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
