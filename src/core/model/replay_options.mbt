///|
/// W183 / CS-190：`replay` 命令行必填项（录制路径 / `--entry` / `--out`）解析结果。
pub struct ReplayOptions(String, String, String)

///|
pub fn ReplayOptions::recording_path(self : ReplayOptions) -> String {
  self.0
}

///|
pub fn ReplayOptions::entry(self : ReplayOptions) -> String {
  self.1
}

///|
pub fn ReplayOptions::out_path(self : ReplayOptions) -> String {
  self.2
}

///|
/// 解析 replay 必填项：缺位置参数 / `--entry` / `--out` → `Usage` 2（消息与旧实现一致）。
pub fn resolve_replay_options(
  parsed : ParsedArgs,
) -> ReplayOptions raise EngineError {
  let positionals = parsed.positionals()
  if positionals.length() == 0 {
    raise error_usage("replay 需要 <recording.jsonl> 路径")
  }
  let recording_path = positionals[0]
  let entry = match parsed.flag("entry") {
    Some(path) => path
    None => raise error_usage("replay 需要 --entry <path>")
  }
  let out_path = match parsed.flag("out") {
    Some(path) => path
    None => raise error_usage("replay 需要 --out <observed.jsonl>")
  }
  ReplayOptions(recording_path, entry, out_path)
}

///|
/// W157 / CS-162：`replay --trace` 仅支持录制驱动回放（与 `--plan` 互斥）。
pub fn validate_replay_trace(parsed : ParsedArgs) -> Unit raise EngineError {
  if parsed.has_flag("trace") && parsed.flag("plan") is Some(_) {
    raise error_usage(
      "replay --trace 仅支持录制驱动回放（与 --plan 互斥；计划回放无录制期望可比）",
    )
  }
}
