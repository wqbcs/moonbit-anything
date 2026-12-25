///|
test "CS-15 子命令与位置参数解析" {
  let args : Array[String] = ["diff", "my-cli"]
  let parsed = @model.parse_args(args) catch {
    _ => @model.ParsedArgs::new(@model.Command::Unknown, Map([]), [])
  }
  assert_eq(parsed.command().to_string(), "diff")
  assert_eq(parsed.positionals().length(), 1)
  assert_eq(parsed.positionals()[0], "my-cli")
}

///|
test "gate 的 --target/--json/--accept-known-diffs 解析" {
  let args : Array[String] = [
    "gate", "my-cli", "--target", "js", "--json", "--accept-known-diffs", "2",
  ]
  let parsed = @model.parse_args(args) catch {
    _ => @model.ParsedArgs::new(@model.Command::Unknown, Map([]), [])
  }
  assert_eq(parsed.command().to_string(), "gate")
  match parsed.flag("target") {
    Some(value) => assert_eq(value, "js")
    None => assert_true(false)
  }
  assert_true(parsed.has_flag("json"))
  match parsed.flag("accept-known-diffs") {
    Some(value) => assert_eq(value, "2")
    None => assert_true(false)
  }
}

///|
test "未知子命令返回 Usage（退出码 2）" {
  let status = try {
    let _ = @model.parse_args(["panic"])
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 2)
}

///|
test "空 argv 返回 Usage（退出码 2）" {
  let empty : Array[String] = []
  let status = try {
    let _ = @model.parse_args(empty)
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 2)
}
