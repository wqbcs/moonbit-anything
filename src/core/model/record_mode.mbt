///|
/// W179 / CS-184：`record` 输入模式封闭集（`--http-proxy` / `--inputs` / `--observed`）。
/// 构造子带 `Record` 前缀避免歧义；`to_string` 与 `record@1` 的 `mode` 字段一致。
pub(all) enum RecordMode {
  RecordProxy
  RecordInputs
  RecordObserved
}

///|
pub fn RecordMode::to_string(self : RecordMode) -> String {
  match self {
    RecordProxy => "http-proxy"
    RecordInputs => "inputs"
    RecordObserved => "observed"
  }
}

///|
pub fn RecordMode::parse(raw : String) -> RecordMode? {
  match raw {
    "http-proxy" => Some(RecordProxy)
    "inputs" => Some(RecordInputs)
    "observed" => Some(RecordObserved)
    _ => None
  }
}

///|
pub fn RecordMode::is_proxy(self : RecordMode) -> Bool {
  match self {
    RecordProxy => true
    _ => false
  }
}

///|
pub fn RecordMode::is_inputs(self : RecordMode) -> Bool {
  match self {
    RecordInputs => true
    _ => false
  }
}

///|
/// `record` 命令头解析结果：`--entry`、`--observed` 与模式。
pub struct RecordPlan(String, String, RecordMode)

///|
pub fn RecordPlan::entry(self : RecordPlan) -> String {
  self.0
}

///|
pub fn RecordPlan::observed(self : RecordPlan) -> String {
  self.1
}

///|
pub fn RecordPlan::mode(self : RecordPlan) -> RecordMode {
  self.2
}

///|
/// 解析 `record` 模式：`--http-proxy` 与 `--inputs` 互斥（Usage 2），否则按标志给模式。
pub fn resolve_record_mode(parsed : ParsedArgs) -> RecordMode raise EngineError {
  let proxy_mode = parsed.has_flag("http-proxy")
  let inputs_mode = parsed.flag("inputs") is Some(_)
  if proxy_mode && inputs_mode {
    raise error_usage("record 的 --http-proxy 与 --inputs 不能同时使用")
  }
  if proxy_mode {
    RecordProxy
  } else if inputs_mode {
    RecordInputs
  } else {
    RecordObserved
  }
}

///|
/// 解析 `record` 命令头（顺序与旧 CLI 一致：模式互斥 → `--entry` → `--observed`）。
/// `--observed` 缺省消息按模式区分（`--http-proxy` / `--inputs` / 普通）。
pub fn resolve_record_plan(parsed : ParsedArgs) -> RecordPlan raise EngineError {
  let mode = resolve_record_mode(parsed)
  let entry = match parsed.flag("entry") {
    Some(path) => path
    None => raise error_usage("record 需要 --entry <port.js>")
  }
  let observed = match parsed.flag("observed") {
    Some(path) => path
    None =>
      match mode {
        RecordProxy =>
          raise error_usage(
            "record --http-proxy 需要 --observed <observed.jsonl>（捕获输出路径）",
          )
        RecordInputs =>
          raise error_usage(
            "record --inputs 需要 --observed <observed.jsonl>（观测输出路径）",
          )
        RecordObserved =>
          raise error_usage("record 需要 --observed <observed.jsonl>")
      }
  }
  RecordPlan(entry, observed, mode)
}

///|
/// 模式专属标志校验（返回首条错误消息，None 表示通过）：
/// - `--observed`：`--target` 仅与 `--http-proxy`/`--inputs` 同用（CS-28/CS-32）；
///   然后 `--save-cases`/`--synthetic` 仅与 `--http-proxy` 同用（RF-20）；
/// - `--inputs`：`--save-cases`/`--synthetic` 仅与 `--http-proxy` 同用（RF-20）；
/// - `--http-proxy`：由 `validate_save_cases` 在捕获前校验，无前置错误。
pub fn record_mode_flag_error(
  parsed : ParsedArgs,
  mode : RecordMode,
) -> String? {
  let forbidden_save = parsed.has_flag("save-cases") ||
    parsed.has_flag("synthetic")
  match mode {
    RecordObserved =>
      if parsed.flag("target") is Some(_) {
        Some(
          "record --target 仅与 --http-proxy/--inputs 同用（CS-28/CS-32）",
        )
      } else if forbidden_save {
        Some("--save-cases/--synthetic 仅与 --http-proxy 同用（RF-20）")
      } else {
        None
      }
    RecordInputs =>
      if forbidden_save {
        Some("--save-cases/--synthetic 仅与 --http-proxy 同用（RF-20）")
      } else {
        None
      }
    RecordProxy => None
  }
}
