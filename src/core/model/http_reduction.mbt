///|
/// W22 / RD-08…RD-11：HTTP 计划归约（kind=http）的纯函数层。
/// 请求模型：method/url/headers/body；候选包成单-item `kind=http` 计划（id=c9999）交给回放器两侧执行。

///|
pub struct HttpReduceRequest(String, String, Array[(String, String)], String)

///|
pub fn HttpReduceRequest::new(
  verb : String,
  url : String,
  headers : Array[(String, String)],
  body : String,
) -> HttpReduceRequest {
  HttpReduceRequest(verb, url, headers, body)
}

///|
pub fn HttpReduceRequest::request_method(self : HttpReduceRequest) -> String {
  self.0
}

///|
pub fn HttpReduceRequest::url(self : HttpReduceRequest) -> String {
  self.1
}

///|
pub fn HttpReduceRequest::headers(
  self : HttpReduceRequest,
) -> Array[(String, String)] {
  self.2
}

///|
pub fn HttpReduceRequest::body(self : HttpReduceRequest) -> String {
  self.3
}

///|
/// RD-08：由 HTTP 回放/计划动作构造归约请求（body 以 UTF-8 文本处理）。
pub fn http_reduce_request_of_action(
  action : HttpReplayAction,
) -> HttpReduceRequest {
  let body = @utf8.decode_lossy(
    action.request_body_bytes() catch {
      _ => @utf8.encode("")
    },
  )
  HttpReduceRequest::new(
    action.request_method(),
    action.request_url(),
    action.request_headers(),
    body,
  )
}

///|
pub fn http_reduce_with_method(
  req : HttpReduceRequest,
  verb : String,
) -> HttpReduceRequest {
  HttpReduceRequest::new(verb, req.url(), req.headers(), req.body())
}

///|
pub fn http_reduce_with_url(
  req : HttpReduceRequest,
  url : String,
) -> HttpReduceRequest {
  HttpReduceRequest::new(req.request_method(), url, req.headers(), req.body())
}

///|
pub fn http_reduce_with_headers(
  req : HttpReduceRequest,
  headers : Array[(String, String)],
) -> HttpReduceRequest {
  HttpReduceRequest::new(req.request_method(), req.url(), headers, req.body())
}

///|
pub fn http_reduce_with_body(
  req : HttpReduceRequest,
  body : String,
) -> HttpReduceRequest {
  HttpReduceRequest::new(req.request_method(), req.url(), req.headers(), body)
}

///|
/// RD-10：去掉 URL 里的 `/__fuzz__` 变异后缀（没有则原样返回副本）。
pub fn http_reduce_strip_fuzz_url(req : HttpReduceRequest) -> HttpReduceRequest {
  let url = req.url()
  match url.find("/__fuzz__") {
    Some(pos) =>
      HttpReduceRequest::new(
        req.request_method(),
        url[:pos].to_owned() + url[pos + 9:].to_owned(),
        req.headers(),
        req.body(),
      )
    None =>
      HttpReduceRequest::new(
        req.request_method(),
        url,
        req.headers(),
        req.body(),
      )
  }
}

///|
fn http_reduce_headers_json(headers : Array[(String, String)]) -> Json {
  let obj : Map[String, Json] = Map([])
  for pair in headers {
    obj[pair.0] = Json::string(pair.1)
  }
  Json::object(obj)
}

///|
pub fn http_reduce_request_json(req : HttpReduceRequest) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["method"] = Json::string(req.request_method())
  obj["url"] = Json::string(req.url())
  obj["headers"] = http_reduce_headers_json(req.headers())
  obj["body"] = Json::string(req.body())
  Json::object(obj)
}

///|
/// RD-09：为单个 HTTP 候选构造 input-set 计划文本（单条 `kind=http` 项，id=`c9999`）。
pub fn http_reduce_plan_text(
  header_line : String,
  req : HttpReduceRequest,
) -> String raise EngineError {
  let header = parse_header(header_line)
  let item : Map[String, Json] = Map([])
  item["id"] = Json::string("c9999")
  item["kind"] = Json::string("http")
  item["method"] = Json::string(req.request_method())
  item["url"] = Json::string(req.url())
  if req.headers().length() > 0 {
    item["headers"] = http_reduce_headers_json(req.headers())
  }
  item["body"] = Json::string(req.body())
  let root : Map[String, Json] = Map([])
  root["schema"] = Json::string("moonbit-anything/input-set@1")
  root["unit"] = Json::string(header.unit())
  root["target"] = Json::string(header.target())
  root["items"] = Json::array([Json::object(item)])
  Json::object(root).stringify()
}

///|
/// RD-05/RD-08：HTTP 归约结果 JSON（`reduction@1` + `kind:"http"`，request 形状的 source/reduced/steps）。
pub fn http_reduction_json(
  unit~ : String,
  source~ : HttpReduceRequest,
  reduced~ : HttpReduceRequest,
  diverges~ : Bool,
  confirmed~ : Bool,
  evaluations~ : Int32,
  budget~ : Int32,
  budget_exhausted~ : Bool,
  steps~ : Array[(String, HttpReduceRequest, Bool)],
) -> Json {
  let step_items : Array[Json] = []
  for step in steps {
    let item : Map[String, Json] = Map([])
    item["phase"] = Json::string(step.0)
    item["candidate"] = http_reduce_request_json(step.1)
    item["diverges"] = Json::boolean(step.2)
    step_items.push(Json::object(item))
  }
  let top : Map[String, Json] = Map([])
  top["schema"] = Json::string("moonbit-anything/reduction@1")
  top["unit"] = Json::string(unit)
  top["kind"] = Json::string("http")
  top["source"] = http_reduce_request_json(source)
  top["reduced"] = http_reduce_request_json(reduced)
  top["diverges"] = Json::boolean(diverges)
  top["confirmed"] = Json::boolean(confirmed)
  top["evaluations"] = Json::number(evaluations.to_double())
  top["budget"] = Json::number(budget.to_double())
  top["budget_exhausted"] = Json::boolean(budget_exhausted)
  top["steps"] = Json::array(step_items)
  Json::object(top)
}

///|
/// RD-10：从录制里按 action id 取原始 HTTP 请求（method-restore 阶段用）；缺失/非 http → None。
pub fn http_recording_request(
  recording_text : String,
  id : String,
) -> HttpReduceRequest? {
  let lines = split_text_lines(recording_text)
  let mut index = 1
  while index < lines.length() {
    let parsed = @json.parse(lines[index].clamped_view()) catch { _ => null }
    match parsed {
      Object(map) =>
        match (map.get("t"), map.get("id")) {
          (Some(String("http")), Some(String(found_id))) =>
            if found_id == id {
              let input = match map.get("input") {
                Some(Object(obj)) => obj
                _ => Map([])
              }
              let verb = http_replay_input_string(Json::object(input), "method")
              let url = http_replay_input_string(Json::object(input), "url")
              let headers : Array[(String, String)] = []
              match input.get("headers") {
                Some(Object(header_map)) =>
                  for entry in header_map {
                    match entry.1 {
                      String(text) => headers.push((entry.0, text))
                      _ => ()
                    }
                  }
                _ => ()
              }
              let body = match input.get("body") {
                Some(String(text)) => text
                _ => ""
              }
              return Some(HttpReduceRequest::new(verb, url, headers, body))
            }
          _ => ()
        }
      _ => ()
    }
    index = index + 1
  }
  None
}
