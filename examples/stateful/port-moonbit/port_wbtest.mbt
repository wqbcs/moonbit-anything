///|
test "IP-32 stateful MoonBit 端口：ctor/method 协议与错误分支" {
  let port = PortState::new()
  assert_eq(port.handle_line("not json"), "{\"err\":\"bad-request\"}")
  assert_eq(port.handle_line("[]"), "{\"err\":\"bad-request\"}")
  assert_eq(
    port.handle_line("{\"op\":\"ctor\",\"class\":\"Other\",\"args\":[]}"),
    "{\"err\":\"unknown-class\"}",
  )
  assert_eq(
    port.handle_line(
      "{\"op\":\"ctor\",\"class\":\"TextStats\",\"args\":[\"\\t\"]}",
    ),
    "{\"ok\":true,\"handle\":\"h1\"}",
  )
  assert_eq(
    port.handle_line("{\"op\":\"ctor\",\"class\":\"TextStats\",\"args\":[]}"),
    "{\"ok\":true,\"handle\":\"h2\"}",
  )
  assert_eq(
    port.handle_line(
      "{\"op\":\"method\",\"handle\":\"h1\",\"method\":\"add\",\"args\":[\"a.b.c\"]}",
    ),
    "{\"ok\":1}",
  )
  assert_eq(
    port.handle_line(
      "{\"op\":\"method\",\"handle\":\"h1\",\"method\":\"stats\",\"args\":[]}",
    ),
    "{\"ok\":{\"words\":1,\"lines\":1}}",
  )
  assert_eq(
    port.handle_line(
      "{\"op\":\"method\",\"handle\":\"h9\",\"method\":\"stats\",\"args\":[]}",
    ),
    "{\"err\":\"unknown-handle\"}",
  )
  assert_eq(
    port.handle_line(
      "{\"op\":\"method\",\"handle\":\"h1\",\"method\":\"nope\",\"args\":[]}",
    ),
    "{\"err\":\"unknown-method\"}",
  )
  assert_eq(port.handle_line("{\"op\":\"nope\"}"), "{\"err\":\"unknown-op\"}")
}

///|
test "IP-32 stateful MoonBit 端口：句柄独立计数（h2 与 h1 互不影响）" {
  let port = PortState::new()
  ignore(
    port.handle_line("{\"op\":\"ctor\",\"class\":\"TextStats\",\"args\":[]}"),
  )
  ignore(
    port.handle_line("{\"op\":\"ctor\",\"class\":\"TextStats\",\"args\":[]}"),
  )
  ignore(
    port.handle_line(
      "{\"op\":\"method\",\"handle\":\"h2\",\"method\":\"add\",\"args\":[]}",
    ),
  )
  assert_eq(
    port.handle_line(
      "{\"op\":\"method\",\"handle\":\"h1\",\"method\":\"stats\",\"args\":[]}",
    ),
    "{\"ok\":{\"words\":0,\"lines\":0}}",
  )
  assert_eq(
    port.handle_line(
      "{\"op\":\"method\",\"handle\":\"h2\",\"method\":\"stats\",\"args\":[]}",
    ),
    "{\"ok\":{\"words\":1,\"lines\":1}}",
  )
}
