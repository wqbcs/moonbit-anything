///|
/// CS-33 / DR-26：http-crud 的 MoonBit 端口（合成数据）。
/// 契约：读环境变量 `PORT`，在 127.0.0.1 上监听；行为对齐 `examples/http-crud/server.js`：
/// POST /posts → 201 `{"id":1,"title":"a"}`；GET /posts/1 → 200 同 body；其余 404。
/// 仅 native（作为 `replay` / `diff --replay` / `gate --replay` 的 `--entry`）。

///|
#cfg(target="native")
async fn port_reply(
  conn : @http.ServerConnection,
  status : Int32,
  reason : String,
  content_type : String,
  body : String,
) -> Unit {
  let bytes = @utf8.encode(body)
  let headers : Map[@http.CaseInsensitiveString, String] = Map([])
  headers[@http.CaseInsensitiveString("Content-Length")] = bytes
    .length()
    .to_string()
  headers[@http.CaseInsensitiveString("Connection")] = "close"
  headers[@http.CaseInsensitiveString("Content-Type")] = content_type
  conn.send_response(status, reason, extra_headers=headers) catch {
    _ => ()
  }
  if bytes.length() > 0 {
    conn.write(bytes.clamped_view()) catch {
      _ => ()
    }
  }
  conn.end_response() catch {
    _ => ()
  }
}

///|
#cfg(target="native")
async fn port_handle(conn : @http.ServerConnection) -> Unit {
  defer conn.close()
  let req = conn.read_request()
  let verb = @debug.to_string(req.meth).to_upper()
  let _ = conn.read_all() catch { _ => Bytes::make(0, b'\x00') }
  if verb == "POST" && req.path == "/posts" {
    port_reply(
      conn, 201, "Created", "application/json", "{\"id\":1,\"title\":\"a\"}",
    )
    return
  }
  if verb == "GET" && req.path == "/posts/1" {
    port_reply(
      conn, 200, "OK", "application/json", "{\"id\":1,\"title\":\"a\"}",
    )
    return
  }
  port_reply(conn, 404, "Not Found", "text/plain", "not found")
}

///|
#cfg(target="native")
async fn main {
  let port : Int32 = match @env.get_env_var("PORT") {
    Some(text) => @string.from_str(text.trim()) catch { _ => 0 }
    None => 0
  }
  if port <= 0 {
    println("PORT is required (replay sets it)")
    return
  }
  let addr = @socket.Addr::parse("127.0.0.1:\{port}") catch {
    _ => {
      println("invalid PORT: \{port}")
      return
    }
  }
  let server = @http.Server(addr)
  for ;; {
    let conn = server.accept() catch { _ => break }
    port_handle(conn) catch {
      _ => ()
    }
  }
}
