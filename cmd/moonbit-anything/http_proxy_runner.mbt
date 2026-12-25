///|
/// IP-13：`record --http-proxy` 的捕获取证结果（native 实做，js 报 Toolchain）。
enum ProxyCaptureOutcome {
  ProxyCaptureOk(Array[@model.ProxyCapture])
  ProxyCaptureError(String)
}

///|
#cfg(target="native")
fn http_proxy_empty_bytes() -> Bytes {
  Bytes::make(0, b'\x00')
}

///|
/// IP-13 / RF-39…RF-43：本地显式 HTTP 代理捕获取证（仅 native）。
/// 只接 `http://`（absolute-form 或 origin-form + Host）；不做 CONNECT/MITM（R-05）。
#cfg(target="native")
fn http_proxy_skip_header(lower : String) -> Bool {
  lower == "host" ||
  lower == "content-length" ||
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
#cfg(target="native")
async fn http_proxy_reply(
  conn : @http.ServerConnection,
  status : Int32,
  reason : String,
  body : Bytes,
) -> Unit {
  let headers : Map[@http.CaseInsensitiveString, String] = Map([])
  headers[@http.CaseInsensitiveString("Content-Length")] = body
    .length()
    .to_string()
  headers[@http.CaseInsensitiveString("Connection")] = "close"
  if body.length() > 0 {
    headers[@http.CaseInsensitiveString("Content-Type")] = "text/plain; charset=utf-8"
  }
  conn.send_response(status, reason, extra_headers=headers) catch {
    _ => ()
  }
  if body.length() > 0 {
    conn.write(body.clamped_view()) catch {
      _ => ()
    }
  }
  conn.end_response() catch {
    _ => ()
  }
}

///|
#cfg(target="native")
async fn http_proxy_handle(
  req : @http.RequestHeader,
  conn : @http.ServerConnection,
  captures : Array[@model.ProxyCapture],
  failure : Ref[String?],
) -> Unit {
  let verb = @debug.to_string(req.meth).to_upper()
  if verb == "CONNECT" {
    failure.val = Some(
      "http-proxy: 不支持 CONNECT/HTTPS（R-05；仅显式 HTTP 代理）",
    )
    http_proxy_reply(conn, 501, "Not Implemented", http_proxy_empty_bytes())
    return
  }
  let mut host_text : String? = None
  let mut has_accept_encoding = false
  let forward : Map[@http.CaseInsensitiveString, String] = Map([])
  let req_headers : Array[(String, String)] = []
  for entry in req.headers {
    let name = entry.0.0
    let lower = name.to_lower()
    req_headers.push((name, entry.1))
    if lower == "host" {
      host_text = Some(entry.1)
    }
    if lower == "accept-encoding" {
      has_accept_encoding = true
    }
    if http_proxy_skip_header(lower) {
      continue
    }
    forward[@http.CaseInsensitiveString(name)] = entry.1
  }
  let url = match @model.proxy_target_url(req.path, host_text) {
    Some(value) => value
    None => {
      failure.val = Some(
        "http-proxy: 不支持的请求目标（仅 http://；https/CONNECT 未实现）",
      )
      http_proxy_reply(conn, 501, "Not Implemented", http_proxy_empty_bytes())
      return
    }
  }
  let body = conn.read_all() catch { _ => http_proxy_empty_bytes() }
  if !has_accept_encoding {
    forward[@http.CaseInsensitiveString("Accept-Encoding")] = "identity"
  }
  if body.length() > 0 {
    forward[@http.CaseInsensitiveString("Content-Length")] = body
      .length()
      .to_string()
  }
  let upstream = @http.request_binary(
    req.meth,
    url,
    body.clamped_view(),
    headers=forward,
  ) catch {
    err => {
      failure.val = Some(
        "http-proxy: 上游请求失败: \{@debug.to_string(err)}",
      )
      http_proxy_reply(conn, 502, "Bad Gateway", http_proxy_empty_bytes())
      return
    }
  }
  let (resp_header, message_body) = upstream
  let resp_body = message_body.binary()
  let resp_headers : Array[(String, String)] = []
  for entry in resp_header.headers {
    resp_headers.push((entry.0.0, entry.1))
  }
  captures.push(
    @model.ProxyCapture::new(
      verb,
      url,
      req_headers,
      body,
      resp_header.code,
      resp_headers,
      resp_body,
    ),
  )
  let relay : Map[@http.CaseInsensitiveString, String] = Map([])
  for entry in resp_header.headers {
    let lower = entry.0.0.to_lower()
    if lower == "content-length" ||
      lower == "connection" ||
      lower == "keep-alive" ||
      lower == "proxy-connection" ||
      lower == "transfer-encoding" ||
      lower == "te" ||
      lower == "trailer" ||
      lower == "upgrade" {
      continue
    }
    relay[@http.CaseInsensitiveString(entry.0.0)] = entry.1
  }
  relay[@http.CaseInsensitiveString("Content-Length")] = resp_body
    .length()
    .to_string()
  relay[@http.CaseInsensitiveString("Connection")] = "close"
  conn.send_response(
    resp_header.code,
    resp_header.reason,
    extra_headers=relay,
    cookies=resp_header.cookies,
  ) catch {
    err => {
      failure.val = Some(
        "http-proxy: 回传响应失败: \{@debug.to_string(err)}",
      )
      return
    }
  }
  conn.write(resp_body.clamped_view()) catch {
    err => {
      failure.val = Some(
        "http-proxy: 回传响应体失败: \{@debug.to_string(err)}",
      )
      return
    }
  }
  conn.end_response() catch {
    _ => ()
  }
}

///|
/// 每个连接只处理一条往返（响应带 `Connection: close`），避免 keep-alive 悬挂。
#cfg(target="native")
async fn http_proxy_conn(
  conn : @http.ServerConnection,
  captures : Array[@model.ProxyCapture],
  failure : Ref[String?],
) -> Unit {
  defer conn.close()
  let req = conn.read_request()
  http_proxy_handle(req, conn, captures, failure)
}

///|
/// 用一条哑连接唤醒阻塞在 `accept` 的监听循环，使 task group 能正常收敛。
#cfg(target="native")
async fn http_proxy_wake(listen_addr : @socket.Addr) -> Unit {
  let _ = @async.with_timeout_opt(2000, async fn() {
    let tcp = @socket.Tcp::connect(listen_addr)
    tcp.close()
  }) catch {
    _ => None
  }
  ()
}

///|
/// RF-39：启动代理 → 以 HTTP_PROXY 运行入口程序 → 收敛捕获。
#cfg(target="native")
async fn http_proxy_capture_native(
  entry : String,
  timeout_ms : Int32,
) -> ProxyCaptureOutcome {
  let captures : Array[@model.ProxyCapture] = []
  let failure : Ref[String?] = Ref(None)
  let stop : Ref[Bool] = Ref(false)
  let mut child_exit = 0
  let mut child_stderr = ""
  let mut timed_out = false
  @async.with_task_group(group => {
    let addr = @socket.Addr::parse("127.0.0.1:0") catch {
      _ => {
        failure.val = Some("http-proxy: 无法解析监听地址 127.0.0.1:0")
        return
      }
    }
    let server = @http.Server(addr)
    let listen_addr = server.local_addr()
    let port = listen_addr.port
    group.spawn_bg(async fn() {
      for ;; {
        let conn = server.accept() catch { _ => break }
        if stop.val {
          conn.close()
          break
        }
        http_proxy_conn(conn, captures, failure) catch {
          _ => ()
        }
      }
      server.close()
    })
    let proxy_url = "http://127.0.0.1:\{port}"
    let env : Map[String, String] = Map([])
    for
      key in [
        "PATH", "SystemRoot", "SYSTEMROOT", "WINDIR", "TEMP", "TMP", "HOME", "USERPROFILE",
      ] {
      match @env.get_env_var(key) {
        Some(value) => env[key] = value
        None => ()
      }
    }
    env["HTTP_PROXY"] = proxy_url
    env["http_proxy"] = proxy_url
    env["NO_PROXY"] = ""
    env["no_proxy"] = ""
    let is_js = entry.has_suffix(".js") ||
      entry.has_suffix(".mjs") ||
      entry.has_suffix(".cjs")
    let program = if is_js { "node" } else { entry }
    let args : Array[String] = if is_js { [entry] } else { [] }
    let ran = @async.with_timeout_opt(timeout_ms, async fn() {
      @process.run(
        program,
        args,
        extra_env=env,
        inherit_env=false,
        stdin=@process.Empty,
        stdout=@process.Collect,
        stderr=@process.Collect,
      )
    }) catch {
      err => {
        failure.val = Some(
          "http-proxy: 无法运行入口程序 \{entry}: \{@debug.to_string(err)}",
        )
        None
      }
    }
    match ran {
      Some(result) => {
        child_exit = result.exit_code
        child_stderr = result.stderr_text() catch { _ => "" }
      }
      None => ()
    }
    if ran is None && failure.val is None {
      timed_out = true
    }
    stop.val = true
    http_proxy_wake(listen_addr)
  })
  match failure.val {
    Some(message) => return ProxyCaptureError(message)
    None => ()
  }
  if timed_out {
    return ProxyCaptureError("http-proxy: 捕获超时（\{timeout_ms} ms）")
  }
  if child_exit != 0 {
    let tail = if child_stderr.length() > 400 {
      child_stderr[child_stderr.length() - 400:].to_owned()
    } else {
      child_stderr
    }
    return ProxyCaptureError(
      "http-proxy: 入口程序退出码 \{child_exit}: \{tail.trim()}",
    )
  }
  ProxyCaptureOk(captures)
}

///|
/// js 后端：显式代理捕获仅 native 支持（CS-28）。
#cfg(target="js")
async fn http_proxy_capture_native(
  _entry : String,
  _timeout_ms : Int32,
) -> ProxyCaptureOutcome {
  @async.sleep(0)
  // 不可达分支仅为共享枚举在 js 目标上的构造占位（js 后端始终报 Toolchain）
  let empty : Array[@model.ProxyCapture] = []
  if empty.length() > 0 {
    return ProxyCaptureOk(empty)
  }
  ProxyCaptureError("record --http-proxy 仅 native 后端可用（CS-28）")
}
