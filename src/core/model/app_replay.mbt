///|
/// W210 / CS-198 / ADR-0020：`app replay` 的纯函数层（子命令解析、输出路径校验、
/// `app-replay@1` 报告与人读行）。会话级回放编排在 CLI 层复用
/// `session_replay_inputs` / `harness.replay_to_observed_native` /
/// `session_merge_observed` / `evaluate`。

///|
/// W210 / CS-198 + W217 / CS-206：`app` 子命令解析（`app replay` / `app record` 均已实现；
/// 未知子命令与缺少子命令 → `Usage` 2）。返回位置参数起始下标（跳过子命令 token）。
pub fn resolve_app_subcommand(argv : Array[String]) -> Int32 raise EngineError {
  if argv.length() < 2 {
    raise error_usage("app 需要子命令：app replay / app record")
  }
  match argv[1] {
    "replay" | "record" => 2
    other => raise error_usage("未知子命令: app " + other)
  }
}

///|
/// W210 / CS-198：`app replay` 输出路径——显式 `--out` 优先，缺省 `<unit 目录>/observed.jsonl`；
/// `--out` 不得指向 `session.json` / `recording.jsonl`（防覆盖证据）→ `Usage` 2。
pub fn app_replay_output_path(
  dir : String,
  out_opt : String?,
) -> String raise EngineError {
  let out = match out_opt {
    Some(path) => path
    None => dir + "/observed.jsonl"
  }
  if out == dir + "/" + session_file() || out == dir + "/recording.jsonl" {
    raise error_usage(
      "app replay 的 --out 不得指向 session.json 或 recording.jsonl",
    )
  }
  out
}

///|
/// W210 / CS-198：`app-replay@1` 报告 JSON（`entries` 为 `(name, kind, path, cases)`）。
pub fn app_replay_report_json(
  unit~ : String,
  target~ : String,
  verdict~ : Verdict,
  counts~ : Counts,
  entries~ : Array[(String, String, String, Int32)],
  observed~ : String,
  not_proven~ : Array[String],
) -> Json {
  let entries_json : Array[Json] = []
  for entry in entries {
    entries_json.push({
      "name": entry.0,
      "kind": entry.1,
      "path": entry.2,
      "cases": entry.3,
    })
  }
  let counts_obj : Map[String, Json] = Map([])
  counts_obj["cases"] = Json::number(counts.cases().to_double())
  counts_obj["matched"] = Json::number(counts.matched().to_double())
  counts_obj["diff"] = Json::number(counts.diff().to_double())
  counts_obj["skipped"] = Json::number(counts.skipped().to_double())
  counts_obj["fallback"] = Json::number(counts.fallback().to_double())
  let not_proven_json : Array[Json] = []
  for line in not_proven {
    not_proven_json.push(Json::string(line))
  }
  {
    "schema": "moonbit-anything/app-replay@1",
    "unit": unit,
    "target": target,
    "verdict": verdict.to_string(),
    "counts": Json::object(counts_obj),
    "entries": Json::array(entries_json),
    "observed": observed,
    "not_proven": Json::array(not_proven_json),
  }
}

///|
/// W210 / CS-198：`app replay` 人读摘要行。
pub fn app_replay_summary_line(
  unit~ : String,
  target~ : String,
  verdict~ : Verdict,
  entries~ : Int32,
  cases~ : Int32,
) -> String {
  "app replay: unit=\{unit} target=\{target} verdict=\{verdict.to_string()} entries=\{entries} cases=\{cases}"
}

///|
/// W210 / CS-198：`app replay` 人读逐入口行。
pub fn app_replay_entry_line(
  name~ : String,
  kind~ : String,
  cases~ : Int32,
) -> String {
  "  entry \{name} (\{kind}) cases=\{cases}"
}

///|
/// W217 / CS-205 / CS-206：`app-record@1` 报告 JSON。
pub fn app_record_report_json(
  unit~ : String,
  target~ : String,
  actions~ : Int32,
  recording~ : String,
  manifest~ : String,
  contract~ : String,
) -> Json {
  {
    "schema": "moonbit-anything/app-record@1",
    "unit": unit,
    "target": target,
    "actions": actions,
    "recording": recording,
    "manifest": manifest,
    "contract": contract,
  }
}

///|
/// W217 / CS-205：`app record` 人读摘要行。
pub fn app_record_summary_line(
  unit~ : String,
  target~ : String,
  actions~ : Int32,
  recording~ : String,
) -> String {
  "app record: unit=\{unit} target=\{target} actions=\{actions} -> \{recording}"
}
