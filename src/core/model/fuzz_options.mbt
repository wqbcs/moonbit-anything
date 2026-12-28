///|
/// W183 / CS-190：`fuzz` 命令行选项校验结果：
/// `--plan` 必填；`--original`/`--port` 必须同时提供或同时省略；`--json` 需要回放对。
pub struct FuzzOptions(String, (String, String)?, Bool)

///|
pub fn FuzzOptions::plan_path(self : FuzzOptions) -> String {
  self.0
}

///|
pub fn FuzzOptions::entries(self : FuzzOptions) -> (String, String)? {
  self.1
}

///|
pub fn FuzzOptions::json_output(self : FuzzOptions) -> Bool {
  self.2
}

///|
/// 解析 fuzz 选项：`--plan` 缺省 → `Usage` 2；`--original`/`--port` 只给一个 → `Usage` 2；
/// `--json` 未同时提供回放对 → `Usage` 2（消息与旧实现一致）。
pub fn resolve_fuzz_options(
  parsed : ParsedArgs,
) -> FuzzOptions raise EngineError {
  let plan_path = match parsed.flag("plan") {
    Some(path) => path
    None => raise error_usage("fuzz 需要 --plan <输出路径>")
  }
  let entries : (String, String)? = match
    (parsed.flag("original"), parsed.flag("port")) {
    (Some(original_entry), Some(port_entry)) =>
      Some((original_entry, port_entry))
    (None, None) => None
    _ => raise error_usage("fuzz 的 --original 与 --port 必须同时提供")
  }
  let json_output = parsed.has_flag("json")
  if json_output && entries is None {
    raise error_usage("fuzz 的 --json 需要 --original 与 --port")
  }
  FuzzOptions(plan_path, entries, json_output)
}
