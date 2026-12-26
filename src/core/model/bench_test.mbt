///|
test "CS-47 bench_stats：min/median（奇偶/空/乱序）" {
  assert_eq(@model.bench_stats([]).min_ms(), 0L)
  assert_eq(@model.bench_stats([]).median_ms(), 0L)
  let odd = @model.bench_stats([30L, 10L, 20L])
  assert_eq(odd.runs_ms(), [10L, 20L, 30L])
  assert_eq(odd.min_ms(), 10L)
  assert_eq(odd.median_ms(), 20L)
  let even = @model.bench_stats([40L, 10L, 30L, 20L])
  assert_eq(even.min_ms(), 10L)
  assert_eq(even.median_ms(), 25L)
  let single = @model.bench_stats([7L])
  assert_eq(single.min_ms(), 7L)
  assert_eq(single.median_ms(), 7L)
}

///|
test "CS-47 bench_report_json / bench_summary_line：形状、ratio 与原中位数 0 的 null" {
  let original = @model.bench_stats([10L, 20L, 30L])
  let port = @model.bench_stats([15L, 25L, 35L])
  let json = @model.bench_report_json(
    unit="u",
    target="js",
    cases=2,
    repeat=3,
    original~,
    port~,
    matched=true,
  )
  guard json
    is {
      "schema": String(schema),
      "unit": String(unit),
      "target": String(target),
      "cases": Number(cases, ..),
      "repeat": Number(rep, ..),
      "matched": True,
      "original": Object(orig),
      "port": Object(port_obj),
      "ratio": Number(ratio, ..),
      ..
    } else {
    fail("bench@1 shape")
  }
  assert_eq(schema, "moonbit-anything/bench@1")
  assert_eq(unit, "u")
  assert_eq(target, "js")
  assert_eq(cases.to_int(), 2)
  assert_eq(rep.to_int(), 3)
  assert_eq(orig.length(), 3)
  assert_eq(port_obj.length(), 3)
  assert_true(ratio > 1.2 && ratio < 1.3)
  match orig.get("median_ms") {
    Some(Number(omed, ..)) => assert_eq(omed.to_int(), 20)
    _ => fail("orig median")
  }
  let line = @model.bench_summary_line(
    unit="u",
    target="js",
    cases=2,
    repeat=3,
    original~,
    port~,
    matched=false,
  )
  assert_true(line.contains("matched=false"))
  assert_true(line.contains("original_median=20ms"))
  assert_true(line.contains("port_median=25ms"))
  // original 中位数 0 → ratio null 且人读 n/a
  let zero = @model.bench_stats([0L])
  let json_zero = @model.bench_report_json(
    unit="u",
    target="js",
    cases=1,
    repeat=1,
    original=zero,
    port~,
    matched=false,
  )
  guard json_zero is { "ratio": Null, .. } else { fail("ratio null") }
  let line_zero = @model.bench_summary_line(
    unit="u",
    target="js",
    cases=1,
    repeat=1,
    original=zero,
    port~,
    matched=false,
  )
  assert_true(line_zero.contains("ratio=n/a"))
}
