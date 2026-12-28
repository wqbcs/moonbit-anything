///|
fn tm_parse(argv : Array[String]) -> @model.ParsedArgs {
  @model.parse_args(argv) catch {
    _ => @model.ParsedArgs::new(@model.Command::Unknown, Map([]), [])
  }
}

///|
test "CS-183 resolve_target_mode 缺省/单 target/all 解析" {
  let dflt = @model.resolve_target_mode(tm_parse(["diff", "u"])) catch {
    _ => fail("resolve_target_mode failed")
  }
  assert_false(dflt.is_all())
  assert_true(dflt.single() is None)
  let js = @model.resolve_target_mode(tm_parse(["diff", "u", "--target", "js"])) catch {
    _ => fail("resolve_target_mode js failed")
  }
  assert_false(js.is_all())
  assert_eq(js.single(), Some("js"))
  let native = @model.resolve_target_mode(
    tm_parse(["gate", "u", "--target", "native"]),
  ) catch {
    _ => fail("resolve_target_mode native failed")
  }
  assert_eq(native.single(), Some("native"))
  let all = @model.resolve_target_mode(
    tm_parse(["gate", "u", "--target", "all"]),
  ) catch {
    _ => fail("resolve_target_mode all failed")
  }
  assert_true(all.is_all())
  assert_true(all.single() is None)
}

///|
test "CS-183 resolve_target_mode 拒绝互斥选项与非法 target" {
  let cases : Array[(Array[String], String)] = [
    (["diff", "u", "--target", "all", "--replay", "p.js"], "不能与 --replay"),
    (
      ["gate", "u", "--target", "all", "--report-junit", "r.xml"],
      "--report-junit",
    ),
    (["diff", "u", "--target", "all", "--diagnose"], "--diagnose"),
    (["gate", "u", "--target", "all", "--trace"], "--trace"),
    (["diff", "u", "--target", "wasm-gc"], "wasm-gc"),
    (["diff", "u", "--target", "bogus"], "未知的 --target"),
  ]
  for case in cases {
    let parsed = tm_parse(case.0)
    let (code, message) = try {
      let _ = @model.resolve_target_mode(parsed)
      (0, "")
    } catch {
      err => (err.exit_code(), err.message())
    }
    assert_eq(code, 2)
    assert_true(message.contains(case.1))
  }
}
