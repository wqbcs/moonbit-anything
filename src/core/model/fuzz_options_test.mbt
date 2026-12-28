///|
test "CS-190 resolve_fuzz_options 解析 --plan 与回放对" {
  let parsed = @model.parse_args([
    "fuzz", "u", "--plan", "p.json", "--original", "o.js", "--port", "p.js", "--json",
  ])
  let opts = @model.resolve_fuzz_options(parsed)
  assert_eq(opts.plan_path(), "p.json")
  match opts.entries() {
    Some((original_entry, port_entry)) => {
      assert_eq(original_entry, "o.js")
      assert_eq(port_entry, "p.js")
    }
    None => assert_true(false)
  }
  assert_true(opts.json_output())
  let opts2 = @model.resolve_fuzz_options(
    @model.parse_args(["fuzz", "u", "--plan", "p2.json"]),
  )
  assert_eq(opts2.plan_path(), "p2.json")
  assert_true(opts2.entries() is None)
  assert_true(!opts2.json_output())
}

///|
test "CS-190 resolve_fuzz_options 非法组合 Usage 2 同消息" {
  let (code1, message1) = try {
    let _ = @model.resolve_fuzz_options(@model.parse_args(["fuzz", "u"]))
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code1, 2)
  assert_eq(message1, "fuzz 需要 --plan <输出路径>")
  let (code2, message2) = try {
    let _ = @model.resolve_fuzz_options(
      @model.parse_args(["fuzz", "u", "--plan", "p.json", "--original", "o.js"]),
    )
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code2, 2)
  assert_eq(message2, "fuzz 的 --original 与 --port 必须同时提供")
  let (code3, message3) = try {
    let _ = @model.resolve_fuzz_options(
      @model.parse_args(["fuzz", "u", "--plan", "p.json", "--json"]),
    )
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code3, 2)
  assert_eq(message3, "fuzz 的 --json 需要 --original 与 --port")
}
