///|
/// W25 / CS-41：观测变异存活检查（mutation survival）的纯函数层。
/// 把 observed 的 expect 逐字段改坏（模拟端口行为变异），看录制集 + 比较器能否拒（killed）。
/// 不重建端口、不执行命令：与 `selftest`（内置假端口）互补，针对用户自己的单元找盲区。

///|
fn json_copy_map(map : Map[String, Json]) -> Map[String, Json] {
  let out : Map[String, Json] = Map([])
  for entry in map {
    out[entry.0] = entry.1
  }
  out
}

///|
fn mutant_name(key : String) -> String {
  match key {
    "exit" => "exit+1"
    "stdout" => "stdout+"
    "stderr" => "stderr+"
    "status" => "status+1"
    "headers" => "headers-value"
    "body" => "body+"
    "files" => "files-value"
    "ok" => "ok-mutated"
    "error" => "error+"
    _ => key + "-mutated"
  }
}

///|
fn mutate_string(text : String) -> String {
  text + "MUTANT"
}

///|
fn mutate_hash_hex(hex : String) -> String {
  if hex.is_empty() {
    return "0"
  }
  let first = hex.get_char(0)
  let rest = hex[1:].to_owned()
  match first {
    Some(ch) => if ch == '0' { "1" + rest } else { "0" + rest }
    None => "0"
  }
}

///|
/// 字典序（逐 UTF-16 码元比较；不用 ShortLex 的 `<`，否则会优先选短键如 date）。
fn lex_less(a : String, b : String) -> Bool {
  let al = a.length()
  let bl = b.length()
  let n = if al < bl { al } else { bl }
  let mut i = 0
  while i < n {
    let ca = a[i]
    let cb = b[i]
    if ca != cb {
      return ca < cb
    }
    i = i + 1
  }
  al < bl
}

///|
fn mutate_header_value(headers : Map[String, Json]) -> Json? {
  if headers.length() == 0 {
    return None
  }
  // 确定性选键：字典序最小（避免依赖 Map 迭代顺序；不用 ShortLex）
  let mut chosen : String? = None
  for entry in headers {
    match chosen {
      None => chosen = Some(entry.0)
      Some(current) => if lex_less(entry.0, current) { chosen = Some(entry.0) }
    }
  }
  match chosen {
    Some(key) =>
      match headers.get(key) {
        Some(String(text)) => {
          let copy = json_copy_map(headers)
          copy[key] = Json::string(mutate_string(text))
          Some(Json::object(copy))
        }
        _ => None
      }
    None => None
  }
}

///|
/// W63 / CS-68：files 变异——按字典序选确定的最小键，内容追加 MUTANT；空对象 → None。
fn mutate_files_value(files : Map[String, Json]) -> Json? {
  if files.length() == 0 {
    return None
  }
  let mut chosen : String? = None
  for entry in files {
    match chosen {
      None => chosen = Some(entry.0)
      Some(current) => if lex_less(entry.0, current) { chosen = Some(entry.0) }
    }
  }
  match chosen {
    Some(key) =>
      match files.get(key) {
        Some(String(text)) => {
          let copy = json_copy_map(files)
          copy[key] = Json::string(mutate_string(text))
          Some(Json::object(copy))
        }
        _ => None
      }
    None => None
  }
}

///|
fn mutate_field_value(key : String, value : Json) -> Json? {
  match (key, value) {
    ("exit", Number(v, ..)) => Some(Json::number(v + 1.0))
    ("status", Number(v, ..)) => Some(Json::number(v + 1.0))
    ("stdout", String(text)) => Some(Json::string(mutate_string(text)))
    ("stderr", String(text)) => Some(Json::string(mutate_string(text)))
    ("error", String(text)) => Some(Json::string(mutate_string(text)))
    ("headers", Object(map)) => mutate_header_value(map)
    ("files", Object(map)) => mutate_files_value(map)
    ("body", String(text)) => Some(Json::string(mutate_string(text)))
    ("body", Object(map)) =>
      match map.get("sha256") {
        Some(String(hex)) => {
          let copy = json_copy_map(map)
          copy["sha256"] = Json::string(mutate_hash_hex(hex))
          Some(Json::object(copy))
        }
        _ =>
          match map.get("b64") {
            Some(String(text)) => {
              let copy = json_copy_map(map)
              copy["b64"] = Json::string(mutate_string(text))
              Some(Json::object(copy))
            }
            _ => None
          }
      }
    ("ok", True) => Some(Json::boolean(false))
    ("ok", False) => Some(Json::boolean(true))
    ("ok", Number(v, ..)) => Some(Json::number(v + 1.0))
    ("ok", String(text)) => Some(Json::string(mutate_string(text)))
    _ => None
  }
}

///|
/// 从一行 observed 动作生成确定性变异体（固定字段顺序：exit/stdout/stderr/status/headers/body/files/ok/error）。
/// 返回 `(mutant_name, mutated_line)`；不可解析/无 expect/无可变异字段 → 空数组。
pub fn observed_mutants(action_line : String) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  let parsed = @json.parse(action_line.clamped_view()) catch { _ => return out }
  let root = match parsed {
    Object(map) => map
    _ => return out
  }
  let expect = match root.get("expect") {
    Some(Object(map)) => map
    _ => return out
  }
  for
    key in [
      "exit", "stdout", "stderr", "status", "headers", "body", "files", "ok", "error",
    ] {
    match expect.get(key) {
      Some(value) =>
        match mutate_field_value(key, value) {
          Some(mutated) => {
            let new_expect = json_copy_map(expect)
            new_expect[key] = mutated
            let new_root = json_copy_map(root)
            new_root["expect"] = Json::object(new_expect)
            out.push((mutant_name(key), Json::object(new_root).stringify()))
          }
          None => ()
        }
      None => ()
    }
  }
  out
}

///|
/// CS-41：`mutation@1` 机器可读形态。
pub fn mutation_report_json(
  unit~ : String,
  target~ : String,
  baseline_ok~ : Bool,
  cases~ : Int32,
  mutants~ : Int32,
  killed~ : Int32,
  survived~ : Array[(String, String)],
) -> Json {
  let items : Array[Json] = []
  for pair in survived {
    let item : Map[String, Json] = Map([])
    item["case_id"] = Json::string(pair.0)
    item["mutant"] = Json::string(pair.1)
    items.push(Json::object(item))
  }
  let top : Map[String, Json] = Map([])
  top["schema"] = Json::string("moonbit-anything/mutation@1")
  top["unit"] = Json::string(unit)
  top["target"] = Json::string(target)
  top["baseline_ok"] = Json::boolean(baseline_ok)
  top["cases"] = Json::number(cases.to_double())
  top["mutants"] = Json::number(mutants.to_double())
  top["killed"] = Json::number(killed.to_double())
  top["survived"] = Json::number(survived.length().to_double())
  top["survived_mutants"] = Json::array(items)
  Json::object(top)
}

///|
pub fn mutation_summary_line(
  unit~ : String,
  target~ : String,
  baseline_ok~ : Bool,
  mutants~ : Int32,
  killed~ : Int32,
  survived~ : Int32,
) -> String {
  if !baseline_ok {
    return "mutate: unit=" +
      unit +
      " target=" +
      target +
      " baseline=fail（observed 与录制已有差异；先修复再跑 mutate）"
  }
  "mutate: unit=" +
  unit +
  " target=" +
  target +
  " mutants=" +
  mutants.to_string() +
  " killed=" +
  killed.to_string() +
  " survived=" +
  survived.to_string()
}
