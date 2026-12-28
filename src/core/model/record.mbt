///|
/// 录制产物：字段顺序 recording_text, manifest_text
pub struct RecordedFiles(String, String)

///|
pub fn RecordedFiles::new(
  recording_text : String,
  manifest_text : String,
) -> RecordedFiles {
  RecordedFiles(recording_text, manifest_text)
}

///|
pub fn RecordedFiles::recording_text(self : RecordedFiles) -> String {
  self.0
}

///|
pub fn RecordedFiles::manifest_text(self : RecordedFiles) -> String {
  self.1
}

///|
fn json_line(value : Json) -> String {
  value.stringify()
}

///|
/// W68 / CS-73 + W94 / CS-99 + W176 / CS-181：把动作 `input.cwd`/`input.argv` 字符串元素/
/// `input.env` 值/`input.stdin` 中的环境根替换为占位符（无替换时不重建对象）。
fn placeholder_action_input(value : Json, roots : PathRoots) -> Json {
  match value {
    Object(map) =>
      match map.get("input") {
        Some(Object(input)) => {
          let new_input : Map[String, Json] = Map([])
          let mut changed = false
          for entry in input {
            match entry.0 {
              "cwd" =>
                match entry.1 {
                  String(cwd) =>
                    if !cwd.is_empty() {
                      let replaced = placeholder_path_with(cwd, roots)
                      if replaced != cwd {
                        changed = true
                      }
                      new_input[entry.0] = Json::string(replaced)
                    } else {
                      new_input[entry.0] = entry.1
                    }
                  _ => new_input[entry.0] = entry.1
                }
              "stdin" =>
                match entry.1 {
                  String(text) =>
                    if !text.is_empty() {
                      let replaced = placeholder_path_with(text, roots)
                      if replaced != text {
                        changed = true
                      }
                      new_input[entry.0] = Json::string(replaced)
                    } else {
                      new_input[entry.0] = entry.1
                    }
                  _ => new_input[entry.0] = entry.1
                }
              "argv" =>
                match entry.1 {
                  Array(items) => {
                    let out : Array[Json] = []
                    for item in items {
                      match item {
                        String(text) =>
                          if !text.is_empty() {
                            let replaced = placeholder_path_with(text, roots)
                            if replaced != text {
                              changed = true
                            }
                            out.push(Json::string(replaced))
                          } else {
                            out.push(item)
                          }
                        _ => out.push(item)
                      }
                    }
                    new_input[entry.0] = Json::array(out)
                  }
                  _ => new_input[entry.0] = entry.1
                }
              "env" =>
                match entry.1 {
                  Object(env) => {
                    let out : Map[String, Json] = Map([])
                    for pair in env {
                      match pair.1 {
                        String(text) =>
                          if !text.is_empty() {
                            let replaced = placeholder_path_with(text, roots)
                            if replaced != text {
                              changed = true
                            }
                            out[pair.0] = Json::string(replaced)
                          } else {
                            out[pair.0] = pair.1
                          }
                        _ => out[pair.0] = pair.1
                      }
                    }
                    new_input[entry.0] = Json::object(out)
                  }
                  _ => new_input[entry.0] = entry.1
                }
              _ => new_input[entry.0] = entry.1
            }
          }
          if !changed {
            value
          } else {
            let out : Map[String, Json] = Map([])
            for entry in map {
              if entry.0 == "input" {
                out[entry.0] = Json::object(new_input)
              } else {
                out[entry.0] = entry.1
              }
            }
            Json::object(out)
          }
        }
        _ => value
      }
    _ => value
  }
}

///|
/// CS-50 / RF-21：只对动作的 `expect` 字符串做环境根 → 占位符替换（输出面）。
fn placeholder_action_expect(value : Json, roots : PathRoots) -> Json {
  match value {
    Object(map) =>
      match map.get("expect") {
        Some(expect) => {
          let out : Map[String, Json] = Map([])
          for entry in map {
            if entry.0 == "expect" {
              out[entry.0] = placeholder_json_paths(expect, roots)
            } else {
              out[entry.0] = entry.1
            }
          }
          Json::object(out)
        }
        None => value
      }
    _ => value
  }
}

///|
/// 由内建回放器/外部驱动产出的 observed 文本生成 `recording.jsonl` 与 `manifest.json`（RF-01…RF-34）。
/// CS-50 / RF-21：提供 `roots` 时把 `expect` 与 `entry.path` 中的环境根替换为 `$HOME`/`$ROOT`/`$TMP`。
/// 纯函数：不写文件；写盘由 CLI 负责（ADR-0008）。
pub fn record_from_observed(
  observed_text : String,
  unit~ : String,
  entry_path~ : String,
  watch_files~ : Array[String],
  moon_version~ : String,
  clock~ : String = "2026-01-01T00:00:00Z",
  created_at? : String,
  nondeterministic~ : Array[String] = [],
  port? : String,
  port_target? : String,
  bridge? : Json,
  input_source? : Json,
  existing_targets? : Array[String],
  existing_recordings? : Map[String, String],
  roots? : PathRoots,
) -> RecordedFiles raise EngineError {
  let all : Array[String] = []
  // W149 / CS-154：记录每行物理行号（含被跳过的空行也计入），错误消息/行号上下文才准确
  let line_nos : Array[Int32] = []
  let mut raw_no = 0
  for raw in observed_text.split(nl()) {
    raw_no += 1
    let text = raw.to_owned()
    if !text.trim().is_empty() {
      all.push(text)
      line_nos.push(raw_no)
    }
  }
  if all.length() == 0 {
    raise error_invalid_format("observed", "观测文件为空")
  }
  let header = parse_header(all[0])
  if header.unit() != unit {
    raise error_invalid_format(
      "observed",
      "unit 不一致: \{header.unit()} != \{unit}",
    )
  }
  let target = header.target()
  let actions : Array[String] = []
  let action_lines : Array[Int32] = []
  let mut index = 1
  while index < all.length() {
    let value = @json.parse(all[index].clamped_view()) catch {
      _ =>
        raise error_invalid_format(
          "observed",
          "第 \{line_nos[index]} 行不是合法 JSON",
        )
    }
    let value = filter_action_files(value, watch_files)
    let value = match roots {
      Some(r) =>
        placeholder_action_expect(placeholder_action_input(value, r), r)
      None => value
    }
    actions.push(json_line(value))
    action_lines.push(line_nos[index])
    index = index + 1
  }
  let parsed = parse_actions(actions, first_line=2, line_numbers=action_lines)
  if parsed.length() != actions.length() {
    raise error_invalid_format("observed", "动作数量校验失败")
  }
  let entry_path_out = match roots {
    Some(r) => placeholder_path_with(entry_path, r)
    None => entry_path
  }
  let recording_header : Map[String, Json] = Map([])
  recording_header["t"] = Json::string("header")
  recording_header["schema"] = Json::string("moonbit-anything/recording@1")
  recording_header["unit"] = Json::string(unit)
  recording_header["target"] = Json::string(target)
  let entry : Map[String, Json] = Map([])
  entry["kind"] = Json::string("exec")
  entry["path"] = Json::string(entry_path_out)
  recording_header["entry"] = Json::object(entry)
  let pins : Map[String, Json] = Map([])
  pins["clock"] = Json::string(clock)
  recording_header["pins"] = Json::object(pins)
  // CS-52 / RF-52 / MF-13：录制 header 与 manifest 写入同一 nondeterministic 维度
  let nondeterministic_items : Array[Json] = []
  for dim in nondeterministic {
    nondeterministic_items.push(Json::string(dim))
  }
  recording_header["nondeterministic"] = Json::array(nondeterministic_items)
  let recording_lines : Array[String] = [
    json_line(Json::object(recording_header)),
  ]
  for action in actions {
    recording_lines.push(action)
  }
  let manifest : Map[String, Json] = Map([])
  manifest["schema"] = Json::string("moonbit-anything/manifest@1")
  manifest["unit"] = Json::string(unit)
  // W48 / W52 / MF-14：首次 record 写 created_at = clock；重录由调用方传入既有 created_at；
  // updated_at 始终为本次 pin clock（确定性，与 header pins.clock 同源）
  let created_value = match created_at {
    Some(value) => if value.trim().is_empty() { clock } else { value }
    None => clock
  }
  manifest["created_at"] = Json::string(created_value)
  manifest["updated_at"] = Json::string(clock)
  manifest["entry"] = Json::object(entry)
  // W72 / CS-77：多 target 合并——保留既有 targets/recordings；已有 target 重录沿用其录制文件名，
  // 新 target 在已有其他 target 时用 `recording.<T>.jsonl`，首个 target 仍为 `recording.jsonl`。
  let prior_targets : Array[String] = match existing_targets {
    Some(v) => v
    None => []
  }
  let prior_recordings : Map[String, String] = match existing_recordings {
    Some(m) => m
    None => Map([])
  }
  let target_order : Array[String] = []
  for item in prior_targets {
    if !target_order.contains(item) {
      target_order.push(item)
    }
  }
  if !target_order.contains(target) {
    target_order.push(target)
  }
  let new_recording_name = match prior_recordings.get(target) {
    Some(name) => name
    None =>
      if prior_targets.length() > 0 {
        "recording." + target + ".jsonl"
      } else {
        "recording.jsonl"
      }
  }
  let recording_names : Map[String, String] = Map([])
  for item in target_order {
    if item == target {
      recording_names[item] = new_recording_name
    } else {
      match prior_recordings.get(item) {
        Some(name) => recording_names[item] = name
        None => recording_names[item] = "recording." + item + ".jsonl"
      }
    }
  }
  let targets_json : Array[Json] = []
  for item in target_order {
    targets_json.push(Json::string(item))
  }
  manifest["targets"] = Json::array(targets_json)
  let recordings : Map[String, Json] = Map([])
  for item in target_order {
    recordings[item] = Json::string(recording_names[item])
  }
  manifest["recordings"] = Json::object(recordings)
  let watches : Array[Json] = []
  for item in watch_files {
    watches.push(Json::string(item))
  }
  manifest["watch_files"] = Json::array(watches)
  // W46：重录时保留既有 manifest 的 port / port_target 声明（不静默丢失）
  match port {
    Some(value) =>
      if !value.trim().is_empty() {
        manifest["port"] = Json::string(value)
      }
    None => ()
  }
  match port_target {
    Some(value) =>
      if !value.trim().is_empty() {
        manifest["port_target"] = Json::string(value)
      }
    None => ()
  }
  manifest["nondeterministic"] = Json::array(nondeterministic_items)
  // W70 / CS-75：重录时保留既有 manifest 的 bridge 对象（ir/lang 等）
  match bridge {
    Some(value) => manifest["bridge"] = value
    None => ()
  }
  // W71 / CS-76：重录时保留既有 manifest 的 input_source 对象（kind/spec 等）
  match input_source {
    Some(value) => manifest["input_source"] = value
    None => ()
  }
  let toolchain : Map[String, Json] = Map([])
  toolchain["moon"] = Json::string(moon_version)
  manifest["toolchain"] = Json::object(toolchain)
  RecordedFiles::new(
    recording_lines.join(nl()) + nl(),
    json_line(Json::object(manifest)) + nl(),
  )
}

///|
fn pin_clock_error(raw : String) -> EngineError {
  error_usage(
    "--pin-clock 需要 ISO-8601 时间（如 2026-01-01T00:00:00Z），实际: " +
    raw,
  )
}

///|
fn pin_clock_two(text : String, start : Int32) -> Int32? {
  match (text.get_char(start), text.get_char(start + 1)) {
    (Some(a), Some(b)) => {
      if !(a.is_ascii_digit() && b.is_ascii_digit()) {
        return None
      }
      Some((a.to_int() - 48) * 10 + (b.to_int() - 48))
    }
    _ => None
  }
}

///|
fn pin_clock_is_digit(text : String, index : Int32) -> Bool {
  match text.get_char(index) {
    Some(c) => c.is_ascii_digit()
    None => false
  }
}

///|
/// CS-30：`--pin-clock` 校验并归一（trim）：`YYYY-MM-DDTHH:MM:SS[.fff](Z|±HH:MM)`；
/// 非法 → `Usage`（2）。返回值写入录制 header 的 `pins.clock`（RF-08）。
pub fn validate_pin_clock(raw : String) -> String raise EngineError {
  let text = raw.trim().to_owned()
  let len = text.length()
  if len < 20 {
    raise pin_clock_error(raw)
  }
  if !(text[4] == '-' &&
    text[7] == '-' &&
    (text[10] == 'T' || text[10] == 't') &&
    text[13] == ':' &&
    text[16] == ':') {
    raise pin_clock_error(raw)
  }
  match pin_clock_two(text, 0) {
    Some(_) => ()
    None => raise pin_clock_error(raw)
  }
  let month = match pin_clock_two(text, 5) {
    Some(v) => v
    None => raise pin_clock_error(raw)
  }
  let day = match pin_clock_two(text, 8) {
    Some(v) => v
    None => raise pin_clock_error(raw)
  }
  let hour = match pin_clock_two(text, 11) {
    Some(v) => v
    None => raise pin_clock_error(raw)
  }
  let minute = match pin_clock_two(text, 14) {
    Some(v) => v
    None => raise pin_clock_error(raw)
  }
  let second = match pin_clock_two(text, 17) {
    Some(v) => v
    None => raise pin_clock_error(raw)
  }
  if month < 1 ||
    month > 12 ||
    day < 1 ||
    day > 31 ||
    hour > 23 ||
    minute > 59 ||
    second > 59 {
    raise pin_clock_error(raw)
  }
  let mut pos = 19
  if pos < len && text[pos] == '.' {
    pos = pos + 1
    let frac_start = pos
    while pos < len && pin_clock_is_digit(text, pos) {
      pos = pos + 1
    }
    if pos == frac_start {
      raise pin_clock_error(raw)
    }
  }
  if pos >= len {
    raise pin_clock_error(raw)
  }
  let zone = text[pos]
  if zone == 'Z' || zone == 'z' {
    if pos + 1 != len {
      raise pin_clock_error(raw)
    }
    return text
  }
  if zone != '+' && zone != '-' {
    raise pin_clock_error(raw)
  }
  if len - pos != 6 || text[pos + 3] != ':' {
    raise pin_clock_error(raw)
  }
  let off_hour = match pin_clock_two(text, pos + 1) {
    Some(v) => v
    None => raise pin_clock_error(raw)
  }
  let off_min = match pin_clock_two(text, pos + 4) {
    Some(v) => v
    None => raise pin_clock_error(raw)
  }
  if off_hour > 23 || off_min > 59 {
    raise pin_clock_error(raw)
  }
  text
}

///|
/// W43 / CS-55；W61：公开为 `watch_path_matches`（harness 快照也用同一套语义）。
pub fn watch_path_matches(name : String, pattern : String) -> Bool {
  if pattern.has_suffix("/**") {
    let prefix = pattern[:pattern.length() - 3].to_owned() + "/"
    name.has_prefix(prefix)
  } else if pattern.has_suffix("*") {
    name.has_prefix(pattern[:pattern.length() - 1])
  } else {
    name == pattern
  }
}

///|
/// RF-16 / CS-55：按 watch_files 裁剪 expect.files；未声明或未命中则清空（移除 files 键）。
fn filter_action_files(value : Json, watch_files : Array[String]) -> Json {
  match value {
    Object(map) =>
      match map.get("expect") {
        Some(Object(expect_map)) =>
          match expect_map.get("files") {
            Some(Object(files_map)) => {
              let kept : Map[String, Json] = Map([])
              for entry in files_map {
                let mut allowed = false
                for pattern in watch_files {
                  if watch_path_matches(entry.0, pattern) {
                    allowed = true
                  }
                }
                if allowed {
                  kept[entry.0] = entry.1
                }
              }
              let new_expect : Map[String, Json] = Map([])
              for entry in expect_map {
                if entry.0 == "files" {
                  if kept.length() > 0 {
                    new_expect["files"] = Json::object(kept)
                  }
                } else {
                  new_expect[entry.0] = entry.1
                }
              }
              let out : Map[String, Json] = Map([])
              for entry in map {
                if entry.0 == "expect" {
                  out["expect"] = Json::object(new_expect)
                } else {
                  out[entry.0] = entry.1
                }
              }
              Json::object(out)
            }
            _ => value
          }
        _ => value
      }
    _ => value
  }
}

///|
/// W55 / RF-16：解析 `record --watch-files <csv>`（逗号分隔非空 glob；去重保留首次顺序；空条目/空串 → Usage 2）。
pub fn parse_watch_files(raw : String) -> Array[String] raise EngineError {
  let out : Array[String] = []
  for item in raw.split(",") {
    let text = item.trim()
    if text.is_empty() {
      raise error_usage(
        "--watch-files 需要逗号分隔的非空 glob 列表（如 dist/**,*.txt）",
      )
    }
    let owned = text.to_owned()
    if !out.contains(owned) {
      out.push(owned)
    }
  }
  if out.length() == 0 {
    raise error_usage("--watch-files 不能为空")
  }
  out
}

///|
/// W132 / CS-137：`record --json` 报告（`moonbit-anything/record@1`）：
/// `{schema, unit, target, mode, actions, recording, manifest, contract}`——
/// `mode` 为 `observed`/`http-proxy`/`inputs`；`actions` 为录制动作数（不含 header）。
pub fn record_report_json(
  unit~ : String,
  target~ : String,
  mode~ : String,
  actions~ : Int32,
  recording~ : String,
  manifest~ : String,
  contract~ : String,
) -> Json {
  let top : Map[String, Json] = Map([])
  top["schema"] = Json::string("moonbit-anything/record@1")
  top["unit"] = Json::string(unit)
  top["target"] = Json::string(target)
  top["mode"] = Json::string(mode)
  top["actions"] = Json::number(actions.to_double())
  top["recording"] = Json::string(recording)
  top["manifest"] = Json::string(manifest)
  top["contract"] = Json::string(contract)
  Json::object(top)
}
