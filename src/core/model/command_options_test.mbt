///|
test "CS-191 resolve_reduce_options 必填项与 budget/per-input" {
  let opts = @model.resolve_reduce_options(
    @model.parse_args([
      "reduce", "u", "--original", "o.js", "--port", "p.js", "--out", "r.json", "--budget",
      "7", "--per-input", "2",
    ]),
  )
  assert_eq(opts.original(), "o.js")
  assert_eq(opts.port(), "p.js")
  assert_eq(opts.out_path(), "r.json")
  assert_eq(opts.budget(), 7)
  assert_eq(opts.per_input(), 2)
  let defaults = @model.resolve_reduce_options(
    @model.parse_args([
      "reduce", "u", "--original", "o.js", "--port", "p.js", "--out", "r.json",
    ]),
  )
  assert_eq(defaults.budget(), 50)
  assert_eq(defaults.per_input(), 3)
  let (code, message) = try {
    let _ = @model.resolve_reduce_options(
      @model.parse_args(["reduce", "u", "--port", "p.js", "--out", "r.json"]),
    )
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code, 2)
  assert_eq(message, "reduce 需要 --original <entry>")
  let (code2, message2) = try {
    let _ = @model.resolve_reduce_options(
      @model.parse_args([
        "reduce", "u", "--original", "o.js", "--port", "p.js", "--out", "r.json",
        "--budget", "0",
      ]),
    )
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code2, 2)
  assert_eq(message2, "--budget 需要正整数")
}

///|
test "CS-191 resolve_bench_options 必填项与 repeat" {
  let opts = @model.resolve_bench_options(
    @model.parse_args([
      "bench", "u", "--original", "o.js", "--port", "p.js", "--repeat", "10",
    ]),
  )
  assert_eq(opts.original(), "o.js")
  assert_eq(opts.port(), "p.js")
  assert_eq(opts.repeat(), 10)
  let defaults = @model.resolve_bench_options(
    @model.parse_args(["bench", "u", "--original", "o.js", "--port", "p.js"]),
  )
  assert_eq(defaults.repeat(), 3)
  let (code, message) = try {
    let _ = @model.resolve_bench_options(
      @model.parse_args(["bench", "u", "--port", "p.js"]),
    )
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code, 2)
  assert_eq(message, "bench 需要 --original <entry>")
  let (code2, message2) = try {
    let _ = @model.resolve_bench_options(
      @model.parse_args(["bench", "u", "--original", "o.js"]),
    )
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code2, 2)
  assert_eq(message2, "bench 需要 --port <entry>")
}

///|
test "CS-191 resolve_drift_options 必填项与 timeout" {
  let opts = @model.resolve_drift_options(
    @model.parse_args(["drift", "u", "--original", "o.js", "--timeout", "1200"]),
  )
  assert_eq(opts.original(), "o.js")
  assert_eq(opts.timeout_ms(), 1200)
  let defaults = @model.resolve_drift_options(
    @model.parse_args(["drift", "u", "--original", "o.js"]),
  )
  assert_eq(defaults.timeout_ms(), 30000)
  let (code, message) = try {
    let _ = @model.resolve_drift_options(@model.parse_args(["drift", "u"]))
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code, 2)
  assert_eq(message, "drift 需要 --original <entry>")
  let (code2, message2) = try {
    let _ = @model.resolve_drift_options(
      @model.parse_args(["drift", "u", "--original", "o.js", "--timeout", "0"]),
    )
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code2, 2)
  assert_eq(message2, "--timeout 需要正整数（毫秒）")
}

///|
test "CS-191 resolve_inputs_options 必填项且空白视为缺失" {
  let opts = @model.resolve_inputs_options(
    @model.parse_args([
      "inputs", "--seed", "s.jsonl", "--unit", "u", "--out", "set.json",
    ]),
  )
  assert_eq(opts.seed(), "s.jsonl")
  assert_eq(opts.unit(), "u")
  assert_eq(opts.out_path(), "set.json")
  let (code1, message1) = try {
    let _ = @model.resolve_inputs_options(
      @model.parse_args(["inputs", "--unit", "u", "--out", "set.json"]),
    )
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code1, 2)
  assert_eq(message1, "inputs 需要 --seed <seed.jsonl>")
  let (code2, message2) = try {
    let _ = @model.resolve_inputs_options(
      @model.parse_args([
        "inputs", "--seed", "s.jsonl", "--unit", "  ", "--out", "set.json",
      ]),
    )
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code2, 2)
  assert_eq(message2, "inputs 需要 --unit <unit>")
  let (code3, message3) = try {
    let _ = @model.resolve_inputs_options(
      @model.parse_args(["inputs", "--seed", "s.jsonl", "--unit", "u"]),
    )
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code3, 2)
  assert_eq(message3, "inputs 需要 --out <input-set.json>")
}
