///|
/// W188 / CS-194：`setup` 子命令的纯函数部分——本地初始化：生成最小可解析的
/// `manifest.json` 骨架（不构建、不回放、不给裁决）。目录必须已存在（平台层无 mkdir；ADR-0018 禁新增 `#cfg`）。

///|
/// 解析 `--target`：缺省 `js`；仅允许 `js`/`native`（`all`/`wasm-gc`/未知 → `Usage` 2）。
pub fn resolve_setup_target(raw : String?) -> String raise EngineError {
  match raw {
    None => "js"
    Some(value) =>
      match value.trim() {
        "js" => "js"
        "native" => "native"
        _ =>
          raise error_usage(
            "setup 的 --target 仅支持 js/native，实际: " + value,
          )
      }
  }
}

///|
/// 生成 manifest 骨架（MF-01…MF-09 最小必填集，紧凑单行、键顺序固定）：
/// `schema, unit, entry{kind,path}, targets, recordings, watch_files, toolchain{ moon }`。
/// 该文本可被 `parse_manifest` 原样接受（测试覆盖）。
pub fn setup_manifest_text(
  unit~ : String,
  target~ : String,
  entry~ : String,
  moon_version~ : String,
) -> String {
  let entry_obj : Map[String, Json] = Map([])
  entry_obj["kind"] = Json::string("exec")
  entry_obj["path"] = Json::string(entry)
  let recordings : Map[String, Json] = Map([])
  recordings[target] = Json::string(recording_file())
  let toolchain : Map[String, Json] = Map([])
  toolchain["moon"] = Json::string(moon_version)
  let root : Map[String, Json] = Map([])
  root["schema"] = Json::string("moonbit-anything/manifest@1")
  root["unit"] = Json::string(unit)
  root["entry"] = Json::object(entry_obj)
  root["targets"] = Json::array([Json::string(target)])
  root["recordings"] = Json::object(recordings)
  root["watch_files"] = Json::array([])
  root["toolchain"] = Json::object(toolchain)
  Json::object(root).stringify()
}

///|
/// `setup --json` 报告（schema `moonbit-anything/setup@1`）。
pub fn setup_report_json(
  unit~ : String,
  dir~ : String,
  target~ : String,
  entry~ : String,
  written~ : Array[String],
) -> Json {
  let files : Array[Json] = []
  for path in written {
    files.push(Json::string(path))
  }
  let root : Map[String, Json] = Map([])
  root["schema"] = Json::string("moonbit-anything/setup@1")
  root["unit"] = Json::string(unit)
  root["dir"] = Json::string(dir)
  root["target"] = Json::string(target)
  root["entry"] = Json::string(entry)
  root["files"] = Json::array(files)
  Json::object(root)
}

///|
/// W204 / RF-54 / ADR-0020：生成单入口 `session@1` 模板（`--session` 时写入 `session.json`）。
/// 入口名固定 `main`、kind `exec`、path 取 `--entry`；clock 固定 `2026-01-01T00:00:00Z`（确定性）。
pub fn setup_session_text(
  unit~ : String,
  target~ : String,
  entry~ : String,
) -> String {
  let entry_obj : Map[String, Json] = Map([])
  entry_obj["name"] = Json::string("main")
  entry_obj["kind"] = Json::string("exec")
  entry_obj["path"] = Json::string(entry)
  let root : Map[String, Json] = Map([])
  root["schema"] = Json::string("moonbit-anything/session@1")
  root["unit"] = Json::string(unit)
  root["target"] = Json::string(target)
  root["entries"] = Json::array([Json::object(entry_obj)])
  root["watch_files"] = Json::array([])
  root["clock"] = Json::string("2026-01-01T00:00:00Z")
  Json::object(root).stringify()
}
