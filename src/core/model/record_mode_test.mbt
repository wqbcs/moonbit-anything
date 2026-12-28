///|
fn rm_parse(argv : Array[String]) -> @model.ParsedArgs {
  @model.parse_args(argv) catch {
    _ => @model.ParsedArgs::new(@model.Command::Unknown, Map([]), [])
  }
}

///|
test "CS-184 resolve_record_mode 三种模式与互斥拒绝" {
  let observed = @model.resolve_record_mode(
    rm_parse(["record", "u", "--entry", "p.js", "--observed", "o.jsonl"]),
  ) catch {
    _ => fail("observed mode failed")
  }
  assert_eq(observed.to_string(), "observed")
  let inputs = @model.resolve_record_mode(
    rm_parse([
      "record", "u", "--entry", "p.js", "--observed", "o.jsonl", "--inputs", "in.json",
    ]),
  ) catch {
    _ => fail("inputs mode failed")
  }
  assert_eq(inputs.to_string(), "inputs")
  assert_true(inputs.is_inputs())
  let proxy = @model.resolve_record_mode(
    rm_parse([
      "record", "u", "--entry", "p.js", "--observed", "o.jsonl", "--http-proxy",
    ]),
  ) catch {
    _ => fail("proxy mode failed")
  }
  assert_eq(proxy.to_string(), "http-proxy")
  assert_true(proxy.is_proxy())
  let (code, message) = try {
    let _ = @model.resolve_record_mode(
      rm_parse([
        "record", "u", "--entry", "p.js", "--observed", "o.jsonl", "--inputs", "in.json",
        "--http-proxy",
      ]),
    )
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code, 2)
  assert_true(message.contains("不能同时使用"))
}

///|
test "CS-184 resolve_record_plan 校验 --entry/--observed 与按模式的缺省消息" {
  let plan = @model.resolve_record_plan(
    rm_parse([
      "record", "u", "--entry", "p.js", "--observed", "o.jsonl", "--inputs", "in.json",
    ]),
  ) catch {
    _ => fail("resolve_record_plan failed")
  }
  assert_eq(plan.entry(), "p.js")
  assert_eq(plan.observed(), "o.jsonl")
  assert_eq(plan.mode().to_string(), "inputs")
  let missing_entry = try {
    let _ = @model.resolve_record_plan(
      rm_parse(["record", "u", "--observed", "o.jsonl"]),
    )
    ""
  } catch {
    err => err.message()
  }
  assert_true(missing_entry.contains("--entry"))
  let missing_observed = try {
    let _ = @model.resolve_record_plan(
      rm_parse(["record", "u", "--entry", "p.js"]),
    )
    ""
  } catch {
    err => err.message()
  }
  assert_true(missing_observed.contains("record 需要 --observed"))
  let missing_proxy_observed = try {
    let _ = @model.resolve_record_plan(
      rm_parse(["record", "u", "--entry", "p.js", "--http-proxy"]),
    )
    ""
  } catch {
    err => err.message()
  }
  assert_true(missing_proxy_observed.contains("捕获输出路径"))
  let missing_inputs_observed = try {
    let _ = @model.resolve_record_plan(
      rm_parse(["record", "u", "--entry", "p.js", "--inputs", "in.json"]),
    )
    ""
  } catch {
    err => err.message()
  }
  assert_true(missing_inputs_observed.contains("观测输出路径"))
}

///|
test "CS-184 record_mode_flag_error 模式专属互斥" {
  assert_true(
    @model.record_mode_flag_error(
      rm_parse(["record", "u", "--target", "js"]),
      @model.RecordObserved,
    )
    is Some(_),
  )
  assert_true(
    @model.record_mode_flag_error(
      rm_parse(["record", "u", "--save-cases"]),
      @model.RecordObserved,
    )
    is Some(_),
  )
  assert_true(
    @model.record_mode_flag_error(
      rm_parse(["record", "u", "--synthetic"]),
      @model.RecordInputs,
    )
    is Some(_),
  )
  assert_true(
    @model.record_mode_flag_error(
      rm_parse(["record", "u", "--target", "js"]),
      @model.RecordInputs,
    )
    is None,
  )
  assert_true(
    @model.record_mode_flag_error(
      rm_parse(["record", "u", "--save-cases"]),
      @model.RecordProxy,
    )
    is None,
  )
}
