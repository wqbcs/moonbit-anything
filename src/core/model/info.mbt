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
/// W48：已解析 manifest 的 `{unit, targets}` 摘要。
pub fn manifest_summary_of(manifest : Manifest) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["unit"] = Json::string(manifest.unit())
  let targets : Array[Json] = []
  for target in manifest.targets() {
    targets.push(Json::string(target))
  }
  obj["targets"] = Json::array(targets)
  Json::object(obj)
}

///|
/// CS-10 / CS-31：`info --json` 的 payload。
/// 字段顺序：moon, mbt_any, node, targets_supported, manifest, offline。
pub fn info_json(
  moon~ : String,
  mbt_any~ : String,
  node~ : String,
  targets_supported~ : Array[String],
  manifest_json~ : Json,
  offline~ : Bool,
) -> Json {
  let info : Map[String, Json] = Map([])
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
