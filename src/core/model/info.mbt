///|
/// CS-31 / CS-10：`info` 的纯函数层：env 解析、manifest 摘要与 payload 组装。

///|
/// `MBT_ANY_OFFLINE` 语义：默认离线（true）；显式 `0`/`false`/`no`/`off`（忽略大小写与空白）→ false。
pub fn offline_from_env(raw : String?) -> Bool {
  match raw {
    None => true
    Some(value) => {
      let text = value.trim().to_lower()
      !(text == "0" || text == "false" || text == "no" || text == "off")
    }
  }
}

///|
/// CS-31：`info <unit>` 的 manifest 摘要 `{unit, targets}`（经 `parse_manifest` 校验；非法 → InvalidFormat）。
pub fn manifest_summary_json(
  manifest_text : String,
  unit : String,
) -> Json raise EngineError {
  manifest_summary_of(parse_manifest(manifest_text, unit))
}

///|
/// W48：已解析 manifest 的 `{unit, targets}` 摘要；W107 / CS-112 扩展为
/// 含 `recordings`/`watch_files`/`nondeterministic` 与可选
/// `port`/`port_target`/`updated_at`/`created_at`/`bridge`/`input_source`。
pub fn manifest_summary_of(manifest : Manifest) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["unit"] = Json::string(manifest.unit())
  let targets : Array[Json] = []
  for target in manifest.targets() {
    targets.push(Json::string(target))
  }
  obj["targets"] = Json::array(targets)
  let recordings : Map[String, Json] = Map([])
  for target in manifest.targets() {
    match manifest.recording_for(target) {
      Some(file) => recordings[target] = Json::string(file)
      None => ()
    }
  }
  obj["recordings"] = Json::object(recordings)
  let watch : Array[Json] = []
  for pattern in manifest.watch_files() {
    watch.push(Json::string(pattern))
  }
  obj["watch_files"] = Json::array(watch)
  let nondet : Array[Json] = []
  for dim in manifest.nondeterministic() {
    nondet.push(Json::string(dim))
  }
  obj["nondeterministic"] = Json::array(nondet)
  match manifest.port() {
    Some(value) => obj["port"] = Json::string(value)
    None => ()
  }
  match manifest.port_target() {
    Some(value) => obj["port_target"] = Json::string(value)
    None => ()
  }
  match manifest.updated_at() {
    Some(value) => obj["updated_at"] = Json::string(value)
    None => ()
  }
  match manifest.created_at() {
    Some(value) => obj["created_at"] = Json::string(value)
    None => ()
  }
  match manifest.bridge_json() {
    Some(value) => obj["bridge"] = value
    None => ()
  }
  match manifest.input_source_json() {
    Some(value) => obj["input_source"] = value
    None => ()
  }
  Json::object(obj)
}

///|
/// CS-10 / CS-31：`info --json` 的 payload。
/// 字段顺序：schema, moon, mbt_any, node, targets_supported, manifest, offline。
/// W140 / CS-145 / ADR-0017：顶层增加 `schema: "moonbit-anything/info@1"`（只增不改）。
pub fn info_json(
  moon~ : String,
  mbt_any~ : String,
  node~ : String,
  targets_supported~ : Array[String],
  manifest_json~ : Json,
  offline~ : Bool,
) -> Json {
  let info : Map[String, Json] = Map([])
  info["schema"] = Json::string("moonbit-anything/info@1")
  info["moon"] = Json::string(moon)
  info["mbt_any"] = Json::string(mbt_any)
  info["node"] = Json::string(node)
  let targets : Array[Json] = []
  for target in targets_supported {
    targets.push(Json::string(target))
  }
  info["targets_supported"] = Json::array(targets)
  info["manifest"] = manifest_json
  info["offline"] = Json::boolean(offline)
  Json::object(info)
}
