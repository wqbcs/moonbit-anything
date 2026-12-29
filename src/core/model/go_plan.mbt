///|
/// W221 / CS-209 / ADR-0009 / ADR-0010：`go` 编排纯函数层——选项组合校验、
/// 子命令参数数组（直传、无 shell）、gate 报告解析（verdict 只能来自 gate `report@1`）
/// 与 `go@1` 报告。

///|
/// W221 / CS-209：`go` 录制输入模式校验——`--observed` 与 `--inputs` 必须且只能给一个。
/// 返回 `(mode, path)`，`mode` ∈ {`observed`,`inputs`}；缺失/同时给出 → `Usage` 2。
pub fn resolve_go_mode(
  observed : String?,
  inputs : String?,
) -> (String, String) raise EngineError {
  let obs = match observed {
    Some(text) if !text.trim().is_empty() => Some(text)
    _ => None
  }
  let inp = match inputs {
    Some(text) if !text.trim().is_empty() => Some(text)
    _ => None
  }
  match (obs, inp) {
    (Some(path), None) => ("observed", path)
    (None, Some(path)) => ("inputs", path)
    (Some(_), Some(_)) =>
      raise error_usage("go 的 --observed 与 --inputs 只能二选一")
    (None, None) =>
      raise error_usage(
        "go 需要 --observed <observed.jsonl> 或 --inputs <input-set.json>",
      )
  }
}

///|
/// W221 / CS-209：`record` 步骤子命令参数（含命令名，不含 `--json`）。
pub fn go_record_args(
  unit~ : String,
  dir~ : String,
  entry~ : String,
  mode~ : String,
  mode_path~ : String,
  root? : String,
  watch_files? : String,
  nondeterministic? : String,
  pin_clock? : String,
) -> Array[String] {
  let args : Array[String] = ["record", unit, "--dir", dir, "--entry", entry]
  if mode == "inputs" {
    args.push("--inputs")
    args.push(mode_path)
  } else {
    args.push("--observed")
    args.push(mode_path)
  }
  let opts : Array[(String, String?)] = [
    ("--root", root),
    ("--watch-files", watch_files),
    ("--nondeterministic", nondeterministic),
    ("--pin-clock", pin_clock),
  ]
  for pair in opts {
    match pair.1 {
      Some(value) if !value.trim().is_empty() => {
        args.push(pair.0)
        args.push(value)
      }
      _ => ()
    }
  }
  args
}

///|
/// W221 / CS-209：`bridge` 步骤子命令参数（含命令名；固定 `--force`）。
pub fn go_bridge_args(
  unit~ : String,
  dir~ : String,
  out~ : String,
  root? : String,
) -> Array[String] {
  let args : Array[String] = [
    "bridge", unit, "--dir", dir, "--out", out, "--force",
  ]
  match root {
    Some(value) if !value.trim().is_empty() => {
      args.push("--root")
      args.push(value)
    }
    _ => ()
  }
  args
}

///|
/// W221 / CS-209：`gate` 步骤子命令参数（含命令名，不含 `--json`——调用方恒追加）。
pub fn go_gate_args(
  unit~ : String,
  dir~ : String,
  root? : String,
  target? : String,
  port? : String,
  strict~ : Bool,
  float_tolerance? : String,
  accept_known_diffs? : String,
) -> Array[String] {
  let args : Array[String] = ["gate", unit, "--dir", dir]
  match root {
    Some(value) if !value.trim().is_empty() => {
      args.push("--root")
      args.push(value)
    }
    _ => ()
  }
  match target {
    Some(value) if !value.trim().is_empty() => {
      args.push("--target")
      args.push(value)
    }
    _ => ()
  }
  match port {
    Some(value) if !value.trim().is_empty() => {
      args.push("--port")
      args.push(value)
    }
    _ => ()
  }
  if strict {
    args.push("--strict")
  }
  match float_tolerance {
    Some(value) if !value.trim().is_empty() => {
      args.push("--float-tolerance")
      args.push(value)
    }
    _ => ()
  }
  match accept_known_diffs {
    Some(value) if !value.trim().is_empty() => {
      args.push("--accept-known-diffs")
      args.push(value)
    }
    _ => ()
  }
  args
}

///|
/// W221 / CS-209：解析 gate `--json` 输出并校验其 schema 与 verdict。
/// 非 JSON / 非 report@1 / 缺合法 verdict → `InvalidFormat` 4（不得自造 pass）。
pub fn go_gate_report(report_text : String) -> Json raise EngineError {
  let parsed = @json.parse(report_text) catch {
    _ =>
      raise error_invalid_format(
        "go", "go: gate 输出不是合法 JSON（CS-209）",
      )
  }
  match parsed {
    Object(map) =>
      match map.get("schema") {
        Some(String(schema)) if schema == "moonbit-anything/report@1" =>
          match map.get("verdict") {
            Some(String(v)) if v == "pass" || v == "fail" || v == "error" =>
              parsed
            _ =>
              raise error_invalid_format(
                "go", "go: gate 报告缺少合法 verdict（CS-209）",
              )
          }
        _ =>
          raise error_invalid_format(
            "go", "go: gate 报告 schema 不符（CS-209）",
          )
      }
    _ =>
      raise error_invalid_format(
        "go", "go: gate 报告不是 JSON 对象（CS-209）",
      )
  }
}

///|
/// W221：读取 report JSON 的字符串字段（缺失/非字符串 → `None`）。
pub fn go_report_field_string(report : Json, key : String) -> String? {
  match report {
    Object(map) =>
      match map.get(key) {
        Some(String(text)) => Some(text)
        _ => None
      }
    _ => None
  }
}

///|
/// W221 / CS-209：`go@1` 报告 JSON。
/// `verdict` 仅来自 gate（未执行 gate 时为 `null`）；`gate` 为 gate 的 `report@1`（未执行时为 `null`）。
pub fn go_report_json(
  unit~ : String,
  target~ : String,
  verdict? : String,
  steps~ : Array[(String, Int32, String)],
  gate? : Json,
) -> Json {
  let steps_json : Array[Json] = []
  for step in steps {
    let obj : Map[String, Json] = Map([])
    obj["name"] = Json::string(step.0)
    obj["exit"] = Json::number(step.1.to_double())
    obj["ok"] = Json::boolean(step.1 == 0)
    if step.2 != "" {
      obj["detail"] = Json::string(step.2)
    }
    steps_json.push(Json::object(obj))
  }
  let root : Map[String, Json] = Map([])
  root["schema"] = Json::string("moonbit-anything/go@1")
  root["unit"] = Json::string(unit)
  root["target"] = Json::string(target)
  root["verdict"] = match verdict {
    Some(text) => Json::string(text)
    None => Json::null()
  }
  root["steps"] = Json::array(steps_json)
  root["gate"] = match gate {
    Some(report) => report
    None => Json::null()
  }
  Json::object(root)
}
