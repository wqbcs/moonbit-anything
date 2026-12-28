///|
/// W156 / CS-161：ER-11 `--trace` 轨迹行。不输出 stdout/stderr 正文（ER-03/ER-11），
/// 只输出字节长度与 sha256 前 12 位十六进制。
fn trace_stream_meta(value : Json?) -> (Int32, String)? {
  match value {
    Some(String(text)) => {
      let bytes = @utf8.encode(text)
      Some((bytes.length(), sha256_hex_bytes(bytes)[:12].to_owned()))
    }
    Some(Object(map)) =>
      match map.get("b64") {
        Some(String(encoded)) => {
          let bytes = @base64.decode(encoded) catch { _ => return None }
          Some((bytes.length(), sha256_hex_bytes(bytes)[:12].to_owned()))
        }
        _ => None
      }
    _ => None
  }
}

///|
fn trace_meta_field(label : String, meta : (Int32, String)?) -> String {
  match meta {
    Some(pair) => label + "=" + pair.0.to_string() + ":" + pair.1
    None => label + "=na"
  }
}

///|
/// 解析动作行的 `id` 与 `expect`（非对象/无 id → None）。
fn trace_action_entry(line : String) -> (String, Json)? {
  let parsed = @json.parse(line.clamped_view()) catch { _ => return None }
  match parsed {
    Object(map) =>
      match map.get("id") {
        Some(String(id)) =>
          Some(
            (
              id,
              match map.get("expect") {
                Some(value) => value
                None => Json::null()
              },
            ),
          )
        _ => None
      }
    _ => None
  }
}

///|
/// 从 expect 对象取 stdout/stderr 摘要（非对象或缺失 → 均 None）。
fn trace_expect_streams(expect : Json) -> ((Int32, String)?, (Int32, String)?) {
  match expect {
    Object(map) =>
      (
        trace_stream_meta(map.get("stdout")),
        trace_stream_meta(map.get("stderr")),
      )
    _ => (None, None)
  }
}

///|
/// W156 / CS-161：ER-11 `--trace` 每个 action 一行：
/// `case=<id> hit=<true|false> ms=<n|na> stdout=<len>:<hash12|na> stderr=<len>:<hash12|na>`。
/// `hit` = 该 case 同时在录制与 observed 中且相对录制无差异；
/// `ms` 仅在 `timings` 与 observed 动作数一致时给出（`--replay` 的逐动作计时），否则 `na`；
/// stdout/stderr 只给字节长度与 sha256 前 12 位，绝不输出正文（ER-03/ER-11）。
/// 顺序：录制动作顺序在前，录制外的 observed 动作（extra）在后。
pub fn trace_lines(
  recording_text : String,
  observed_text : String,
  diffs : Array[CaseDiff],
  timings : Array[Int64],
) -> Array[String] {
  let diff_ids : Array[String] = []
  for diff in diffs {
    let id = diff.case_id()
    if !diff_ids.contains(id) {
      diff_ids.push(id)
    }
  }
  let recording_lines = split_text_lines(recording_text)
  let expected_ids : Array[String] = []
  let mut ri = 1
  while ri < recording_lines.length() {
    match trace_action_entry(recording_lines[ri]) {
      Some((id, _)) => if !expected_ids.contains(id) { expected_ids.push(id) }
      None => ()
    }
    ri += 1
  }
  let observed_lines = split_text_lines(observed_text)
  let observed_ids : Array[String] = []
  let observed_index : Map[String, Int32] = Map([])
  let observed_expect : Map[String, Json] = Map([])
  let mut oi = 1
  while oi < observed_lines.length() {
    match trace_action_entry(observed_lines[oi]) {
      Some((id, expect)) =>
        if observed_index.get(id) is None {
          observed_ids.push(id)
          observed_index[id] = oi - 1
          observed_expect[id] = expect
        }
      None => ()
    }
    oi += 1
  }
  let timing_ok = timings.length() == observed_ids.length()
  let order : Array[String] = []
  for id in expected_ids {
    order.push(id)
  }
  for id in observed_ids {
    if !expected_ids.contains(id) {
      order.push(id)
    }
  }
  let out : Array[String] = []
  for id in order {
    let obs_idx = observed_index.get(id)
    let observed = obs_idx is Some(_)
    let hit = observed && expected_ids.contains(id) && !diff_ids.contains(id)
    let ms = match (obs_idx, timing_ok) {
      (Some(index), true) => timings[index].to_string()
      _ => "na"
    }
    let (out_meta, err_meta) = match obs_idx {
      Some(_) =>
        match observed_expect.get(id) {
          Some(expect) => trace_expect_streams(expect)
          None => (None, None)
        }
      None => (None, None)
    }
    out.push(
      "case=" +
      id +
      " hit=" +
      hit.to_string() +
      " ms=" +
      ms +
      " " +
      trace_meta_field("stdout", out_meta) +
      " " +
      trace_meta_field("stderr", err_meta),
    )
  }
  out
}
