///|
fn hc_header() -> String {
  "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hc\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
}

///|
fn hc_lines() -> Array[String] {
  [
    hc_header(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"alpha-value-1\"}}",
    "{\"t\":\"call\",\"id\":\"c0002\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"beta-value-2\"}}",
    "{\"t\":\"call\",\"id\":\"c0003\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"gamma-value-3\"}}",
  ]
}

///|
test "VR-19 只收集长度 ≥ 8 的字符串字面量" {
  let literals = @model.collect_literals(hc_lines()) catch { _ => [] }
  assert_eq(literals.length(), 3)
  assert_true(literals.contains("alpha-value-1"))
}

///|
test "VR-19 命中 ≥3 判疑似，少于 3 不判" {
  let lines = hc_lines()
  let three = @model.is_suspected_hardcode(
    "alpha-value-1 beta-value-2 gamma-value-3", lines,
  ) catch {
    _ => false
  }
  let two = @model.is_suspected_hardcode("alpha-value-1 beta-value-2", lines) catch {
    _ => true
  }
  assert_true(three)
  assert_false(two)
}

///|
test "VR-19 干净源码不得误报" {
  let suspected = @model.is_suspected_hardcode(
    "fn port() -> String { compute() }",
    hc_lines(),
  ) catch {
    _ => true
  }
  assert_false(suspected)
}

///|
test "VR-19 短字符串不进入字面量集合（避免误报）" {
  let lines : Array[String] = [
    hc_header(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"ok\"}}",
  ]
  let literals = @model.collect_literals(lines) catch {
    _ => fail("collect_literals failed")
  }
  assert_eq(literals.length(), 0)
  let suspected = @model.is_suspected_hardcode("ok ok ok", lines) catch {
    _ => true
  }
  assert_false(suspected)
}

///|
test "VR-19 命中明细包含字面量与出现次数" {
  let hits = @model.scan_hits(
    "alpha-value-1 alpha-value-1 beta-value-2",
    hc_lines(),
  ) catch {
    _ => []
  }
  assert_eq(hits.length(), 2)
  assert_eq(hits[0].literal(), "alpha-value-1")
  assert_eq(hits[0].count(), 2)
  assert_eq(hits[1].count(), 1)
}

///|
test "VR-19 常见 MIME/协议字符串不计入证据（防误报）" {
  let lines : Array[String] = [
    hc_header(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"headers\":{\"content-type\":\"application/json\",\"x\":\"text/plain\"}}}",
  ]
  let literals = @model.collect_literals(lines) catch {
    _ => fail("collect_literals failed")
  }
  assert_eq(literals.length(), 0)
  let suspected = @model.is_suspected_hardcode(
    "application/json text/plain utf-8", lines,
  ) catch {
    _ => true
  }
  assert_false(suspected)
}
