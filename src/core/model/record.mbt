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
/// 由 driver 产出的 observed 文本生成 `recording.jsonl` 与 `manifest.json`（RF-01…RF-34）。
/// 纯函数：不写文件；写盘由 CLI 负责（ADR-0008）。
pub fn record_from_observed(
  observed_text : String,
  unit~ : String,
  entry_path~ : String,
  watch_files~ : Array[String],
  moon_version~ : String,
) -> RecordedFiles raise EngineError {
  let all : Array[String] = []
  for raw in observed_text.split(nl()) {
    let text = raw.to_owned()
    if !text.trim().is_empty() {
      all.push(text)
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
  let mut index = 1
  while index < all.length() {
    let value = @json.parse(all[index].clamped_view()) catch {
      _ =>
        raise error_invalid_format(
          "observed",
          "第 \{index} 行不是合法 JSON",
        )
    }
    actions.push(json_line(value))
    index = index + 1
  }
  let parsed = parse_actions(actions)
  if parsed.length() != actions.length() {
    raise error_invalid_format("observed", "动作数量校验失败")
  }
  let recording_header : Map[String, Json] = Map([])
  recording_header["t"] = Json::string("header")
  recording_header["schema"] = Json::string("moonbit-anything/recording@1")
  recording_header["unit"] = Json::string(unit)
  recording_header["target"] = Json::string(target)
  let entry : Map[String, Json] = Map([])
  entry["kind"] = Json::string("exec")
  entry["path"] = Json::string(entry_path)
  recording_header["entry"] = Json::object(entry)
  let pins : Map[String, Json] = Map([])
  pins["clock"] = Json::string("2026-01-01T00:00:00Z")
  recording_header["pins"] = Json::object(pins)
  recording_header["nondeterministic"] = Json::array([])
  let recording_lines : Array[String] = [
    json_line(Json::object(recording_header)),
  ]
  for action in actions {
    recording_lines.push(action)
  }
  let manifest : Map[String, Json] = Map([])
  manifest["schema"] = Json::string("moonbit-anything/manifest@1")
  manifest["unit"] = Json::string(unit)
  manifest["entry"] = Json::object(entry)
  manifest["targets"] = Json::array([Json::string(target)])
  let recordings : Map[String, Json] = Map([])
  recordings[target] = Json::string("recording.jsonl")
  manifest["recordings"] = Json::object(recordings)
  let watches : Array[Json] = []
  for item in watch_files {
    watches.push(Json::string(item))
  }
  manifest["watch_files"] = Json::array(watches)
  let toolchain : Map[String, Json] = Map([])
  toolchain["moon"] = Json::string(moon_version)
  manifest["toolchain"] = Json::object(toolchain)
  RecordedFiles::new(
    recording_lines.join(nl()) + nl(),
    json_line(Json::object(manifest)) + nl(),
  )
}
