///|
/// examples/stateful 的 MoonBit native 状态端口（IP-32 / DR-20…DR-24）。
/// 与 `examples/stateful/port.js` 行为对齐：stdin/stdout 每行一个 JSON：
///   {"op":"ctor","class":"TextStats","args":[...]} → {"ok":true,"handle":"hN"} / {"err":"unknown-class"}
///   {"op":"method","handle":"hN","method":"add","args":[...]} → {"ok":1}
///   {"op":"method","handle":"hN","method":"stats","args":[]} → {"ok":{"words":W,"lines":L}}
/// 错误：bad-request / unknown-handle / unknown-method / unknown-op。

///|
struct TextStats {
  mut words : Int32
  mut lines : Int32
}

///|
fn TextStats::new() -> TextStats {
  { words: 0, lines: 0, }
}

///|
struct PortState {
  objects : Map[String, TextStats]
  mut seq : Int32
}

///|
fn PortState::new() -> PortState {
  { objects: Map([]), seq: 0, }
}

///|
fn port_json_err(code : String) -> String {
  let obj : Map[String, Json] = Map([])
  obj["err"] = Json::string(code)
  Json::object(obj).stringify()
}

///|
fn port_field_string(map : Map[String, Json], key : String) -> String {
  match map.get(key) {
    Some(String(text)) => text
    _ => ""
  }
}

///|
fn PortState::handle_line(self : PortState, line : String) -> String {
  let parsed = @json.parse(line.clamped_view()) catch {
    _ => return port_json_err("bad-request")
  }
  let map = match parsed {
    Object(value) => value
    _ => return port_json_err("bad-request")
  }
  let op = port_field_string(map, "op")
  if op == "ctor" {
    let class_name = port_field_string(map, "class")
    if class_name != "TextStats" {
      return port_json_err("unknown-class")
    }
    self.seq += 1
    let handle = "h" + self.seq.to_string()
    self.objects[handle] = TextStats::new()
    let obj : Map[String, Json] = Map([])
    obj["ok"] = Json::boolean(true)
    obj["handle"] = Json::string(handle)
    return Json::object(obj).stringify()
  }
  if op == "method" {
    let handle = port_field_string(map, "handle")
    match self.objects.get(handle) {
      None => return port_json_err("unknown-handle")
      Some(target) => {
        let method_name = port_field_string(map, "method")
        if method_name == "add" {
          target.words += 1
          target.lines += 1
          let obj : Map[String, Json] = Map([])
          obj["ok"] = Json::number(1.0)
          return Json::object(obj).stringify()
        }
        if method_name == "stats" {
          let stats : Map[String, Json] = Map([])
          stats["words"] = Json::number(target.words.to_double())
          stats["lines"] = Json::number(target.lines.to_double())
          let obj : Map[String, Json] = Map([])
          obj["ok"] = Json::object(stats)
          return Json::object(obj).stringify()
        }
        return port_json_err("unknown-method")
      }
    }
  }
  port_json_err("unknown-op")
}

///|
async fn main {
  let port = PortState::new()
  for ;; {
    let line = @stdio.stdin.text.read_line() catch { _ => None }
    match line {
      None => break
      Some(text) => {
        let response = port.handle_line(text)
        @stdio.stdout.write(@utf8.encode(response + "\n").clamped_view()) catch {
          _ => break
        }
      }
    }
  }
}
