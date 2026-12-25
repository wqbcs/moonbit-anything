///|
/// 一次被显式 HTTP 代理捕获的往返（IP-13；docs/03-spec/recording-format.md RF-39…RF-44）。
/// 字段顺序：method, url, request_headers, request_body, status, response_headers, response_body。
/// 原始捕获数据（未归一）；归一与 JSON 生成由本文件的纯函数完成，便于单测。
pub struct ProxyCapture(
  String,
  String,
  Array[(String, String)],
  Bytes,
  Int32,
  Array[(String, String)],
  Bytes,
)

///|
pub fn ProxyCapture::new(
  verb : String,
  url : String,
  request_headers : Array[(String, String)],
  request_body : Bytes,
  status : Int32,
  response_headers : Array[(String, String)],
  response_body : Bytes,
) -> ProxyCapture {
  ProxyCapture(
    verb, url, request_headers, request_body, status, response_headers, response_body,
  )
}

///|
fn proxy_lex_compare(a : String, b : String) -> Int32 {
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  let mut i = 0
  while i < n {
    if a[i] != b[i] {
      return if a[i] < b[i] { -1 } else { 1 }
    }
    i = i + 1
  }
  a.length().compare(b.length())
}

///|
fn proxy_is_loopback_host(host : String) -> Bool {
  let lower = host.to_lower()
  lower == "127.0.0.1" ||
  lower == "localhost" ||
  lower == "[::1]" ||
  lower == "::1"
}

///|
fn proxy_all_digits(text : String) -> Bool {
  if text.is_empty() {
    return false
  }
  for ch in text {
    if ch < '0' || ch > '9' {
      return false
    }
  }
  true
}

///|
/// RF-41：把 loopback 主机上 URL authority 的显式端口替换为 `$PORT`；其余原样保留。
pub fn proxy_rewrite_url_port(url : String) -> String {
  let scheme_end = match url.find("://") {
    Some(index) => index
    None => return url
  }
  let scheme = url[:scheme_end].to_owned()
  let rest = url[scheme_end + 3:].to_owned()
  let mut authority_end = rest.length()
  for sep in ["/", "?", "#"] {
    match rest.find(sep) {
      Some(index) => if index < authority_end { authority_end = index }
      None => ()
    }
  }
  let authority = rest[:authority_end].to_owned()
  let tail = rest[authority_end:].to_owned()
  let (host, port) = if authority.has_prefix("[") {
    match authority.find("]") {
      Some(close) => {
        let h = authority[:close + 1].to_owned()
        let after = authority[close + 1:].to_owned()
        let p = if after.has_prefix(":") {
          Some(after[1:].to_owned())
        } else {
          None
        }
        (h, p)
      }
      None => (authority, None)
    }
  } else {
    match authority.find(":") {
      Some(colon) => {
        let h = authority[:colon].to_owned()
        let p = authority[colon + 1:].to_owned()
        (h, Some(p))
      }
      None => (authority, None)
    }
  }
  match port {
    Some(p) =>
      if proxy_is_loopback_host(host) && proxy_all_digits(p) {
        return "\{scheme}://\{host}:$PORT\{tail}"
      }
    None => ()
  }
  url
}

///|
/// RF-40：由代理请求的 path 与 Host 头解析上游 URL。
/// absolute-form `http://…` 直接使用；origin-form `/…` + Host 补全为 `http://<host>/…`；
/// `https://` 或无法解析返回 None（`CONNECT` 由调用方识别）。
pub fn proxy_target_url(path : String, host : String?) -> String? {
  if path.has_prefix("http://") {
    return Some(path)
  }
  if path.has_prefix("https://") || path.has_prefix("//") {
    return None
  }
  match host {
    Some(h) =>
      if path.has_prefix("/") && !h.trim().is_empty() {
        Some("http://\{h.trim()}\{path}")
      } else {
        None
      }
    None => None
  }
}

///|
fn proxy_hop_by_hop(lower : String) -> Bool {
  lower == "connection" ||
  lower == "keep-alive" ||
  lower == "proxy-connection" ||
  lower == "transfer-encoding" ||
  lower == "te" ||
  lower == "trailer" ||
  lower == "upgrade" ||
  lower == "proxy-authorization" ||
  lower == "proxy-authenticate"
}

///|
fn proxy_sorted_headers(
  pairs : Array[(String, String)],
  request : Bool,
) -> Array[(String, String)] {
  let merged : Map[String, String] = Map([])
  for pair in pairs {
    let lower = pair.0.to_lower()
    if proxy_hop_by_hop(lower) {
      continue
    }
    if request && (lower == "host" || lower == "content-length") {
      continue
    }
    merged[lower] = pair.1
  }
  let out : Array[(String, String)] = []
  for entry in merged {
    out.push((entry.0, entry.1))
  }
  out.sort_by(fn(a : (String, String), b : (String, String)) -> Int32 {
    proxy_lex_compare(a.0, b.0)
  })
  out
}

///|
/// RF-42：请求头归一（小写、排序；丢弃 hop-by-hop、`host`、`content-length`）。
pub fn proxy_normalize_request_headers(
  headers : Array[(String, String)],
) -> Array[(String, String)] {
  proxy_sorted_headers(headers, true)
}

///|
/// RF-42：响应头归一（小写、排序；只丢弃 hop-by-hop）。易变头（date/etag/…）保留，
/// 由比对期 RF-19 归一化处理（使 `loosened` 能报告 `http-headers`）。
pub fn proxy_normalize_response_headers(
  headers : Array[(String, String)],
) -> Array[(String, String)] {
  proxy_sorted_headers(headers, false)
}

///|
fn proxy_sha256_bytes_hex(bytes : Bytes) -> String {
  let digest = @sha256.Digest::new()
  for b in bytes {
    digest.write(b)
  }
  digest.check_sum()
}

///|
fn proxy_b64_json(bytes : Bytes) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["b64"] = Json::string(@base64.encode(bytes))
  Json::object(obj)
}

///|
/// RF-17 / RF-18：body 的 JSON 表示。
/// `save_cases=true`（仅在 `--save-cases --synthetic` 下由 CLI 传入）：UTF-8 明文或 `{"b64"}`；
/// 否则只保存 `{"sha256":"<hex>","bytes":<n>}`。
pub fn proxy_body_json(bytes : Bytes, save_cases~ : Bool = false) -> Json {
  if save_cases {
    let text = @utf8.decode(bytes) catch { _ => return proxy_b64_json(bytes) }
    return Json::string(text)
  }
  let obj : Map[String, Json] = Map([])
  obj["sha256"] = Json::string(proxy_sha256_bytes_hex(bytes))
  obj["bytes"] = Json::number(bytes.length().to_double())
  Json::object(obj)
}

///|
fn proxy_headers_json(pairs : Array[(String, String)]) -> Json {
  let obj : Map[String, Json] = Map([])
  for pair in pairs {
    obj[pair.0] = Json::string(pair.1)
  }
  Json::object(obj)
}

///|
fn proxy_action_id(index : Int32) -> String {
  let digits = index.to_string()
  let buf = StringBuilder()
  buf.write_char('c')
  let mut pad = 4 - digits.length()
  while pad > 0 {
    buf.write_char('0')
    pad = pad - 1
  }
  buf.write_string(digits)
  buf.to_string()
}

///|
fn proxy_capture_action_json(
  capture : ProxyCapture,
  index : Int32,
  save_cases : Bool,
) -> Json {
  let (verb, url, request_headers, request_body) = (
    capture.0,
    capture.1,
    capture.2,
    capture.3,
  )
  let (status, response_headers, response_body) = (
    capture.4,
    capture.5,
    capture.6,
  )
  let input : Map[String, Json] = Map([])
  input["method"] = Json::string(verb)
  input["url"] = Json::string(proxy_rewrite_url_port(url))
  let req_headers = proxy_normalize_request_headers(request_headers)
  if req_headers.length() > 0 {
    input["headers"] = proxy_headers_json(req_headers)
  }
  input["body"] = proxy_body_json(request_body, save_cases~)
  let expect : Map[String, Json] = Map([])
  expect["status"] = Json::number(status.to_double())
  expect["headers"] = proxy_headers_json(
    proxy_normalize_response_headers(response_headers),
  )
  expect["body"] = proxy_body_json(response_body, save_cases~)
  let action : Map[String, Json] = Map([])
  action["t"] = Json::string("http")
  action["id"] = Json::string(proxy_action_id(index))
  action["input"] = Json::object(input)
  action["expect"] = Json::object(expect)
  Json::object(action)
}

///|
/// RF-39…RF-43：把捕获列表渲染为 `t=http` 动作行（id 从 c0001 起）。
pub fn proxy_capture_actions(
  captures : Array[ProxyCapture],
  save_cases~ : Bool = false,
) -> Array[String] {
  let lines : Array[String] = []
  let mut index = 1
  for capture in captures {
    lines.push(
      proxy_capture_action_json(capture, index, save_cases).stringify(),
    )
    index = index + 1
  }
  lines
}

///|
/// RF-20 / RF-17：`--save-cases` 与 `--synthetic` 必须成对使用（任一单独 → Usage 2）。
pub fn validate_save_cases(
  save_cases : Bool,
  synthetic : Bool,
) -> Unit raise EngineError {
  if save_cases && !synthetic {
    raise error_usage("--save-cases 需要与 --synthetic 同用（RF-20）")
  }
  if synthetic && !save_cases {
    raise error_usage("--synthetic 需要与 --save-cases 同用（RF-20）")
  }
}

///|
/// RF-44：`record --target`（仅 `--http-proxy` 模式）取值校验；缺省 `js`。
pub fn resolve_proxy_target(raw : String?) -> String raise EngineError {
  match raw {
    None => "js"
    Some(text) =>
      if text == "js" || text == "native" {
        text
      } else {
        raise error_usage(
          "record --target 仅支持 js/native（wasm-gc 为 v0.2 实验）",
        )
      }
  }
}

///|
/// 生成代理捕获的 `observed.jsonl` 文本（header + http 动作）；`clock` 写入 `pins.clock`（与录制一致，RF-36）。
pub fn proxy_observed_text(
  unit~ : String,
  target~ : String,
  captures : Array[ProxyCapture],
  save_cases~ : Bool = false,
  clock~ : String = "2026-01-01T00:00:00Z",
) -> String {
  let header : Map[String, Json] = Map([])
  header["t"] = Json::string("header")
  header["schema"] = Json::string("moonbit-anything/recording@1")
  header["unit"] = Json::string(unit)
  header["target"] = Json::string(target)
  header["entry"] = Json::object(Map([]))
  let pins : Map[String, Json] = Map([])
  pins["clock"] = Json::string(clock)
  header["pins"] = Json::object(pins)
  let lines : Array[String] = [Json::object(header).stringify()]
  for line in proxy_capture_actions(captures, save_cases~) {
    lines.push(line)
  }
  lines.join(nl()) + nl()
}
