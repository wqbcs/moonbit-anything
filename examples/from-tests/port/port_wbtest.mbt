///|
test "from-tests port: --help 与 JSON 结果（键序 args→stdin）" {
  assert_eq(render_result(["--help"], ""), "usage: from-tests [args...]")
  assert_eq(
    render_result(["greet", "world"], "hello\n"),
    "{\"args\":[\"greet\",\"world\"],\"stdin\":\"hello\\n\"}",
  )
  assert_eq(render_result([], ""), "{\"args\":[],\"stdin\":\"\"}")
  assert_eq(
    render_result(["a\"b"], ""),
    "{\"args\":[\"a\\\"b\"],\"stdin\":\"\"}",
  )
  assert_eq(
    render_result(["--help", "extra"], "ignored"),
    "usage: from-tests [args...]",
  )
}
