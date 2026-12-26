///|
test "CS-01…CS-06 report@1 结构可往返解析" {
  let fields : Array[@model.FieldDiff] = [
    @model.FieldDiff::new("$.title", "\"a\"", "\"b\""),
  ]
  let diffs : Array[@model.CaseDiff] = [
    @model.CaseDiff::new("c0001", @model.BodyField, fields),
  ]
  let toolchain = @json.parse(
    "{\"moon\":\"0.1.20260703\",\"mbt_any\":\"0.0.1\"}",
  )
  let report = @model.build_report(
    unit="hello",
    target="js",
    verdict=@model.Verdict::Fail,
    counts=[1, 0, 1, 0, 0],
    loosened=["time"],
    not_proven=["错误分支未覆盖 (0/6)"],
    skipped_reasons=[],
    diffs~,
    toolchain~,
  )
  let text = report.stringify()
  let parsed = @json.parse(text.clamped_view())
  match parsed {
    Object(map) => {
      match map.get("schema") {
        Some(value) =>
          assert_eq(value.stringify(), "\"moonbit-anything/report@1\"")
        _ => assert_true(false)
      }
      match map.get("unit") {
        Some(value) => assert_eq(value.stringify(), "\"hello\"")
        _ => assert_true(false)
      }
      match map.get("verdict") {
        Some(value) => assert_eq(value.stringify(), "\"fail\"")
        _ => assert_true(false)
      }
      match map.get("counts") {
        Some(Object(counts)) =>
          match counts.get("cases") {
            Some(value) => assert_eq(value.stringify(), "1")
            _ => assert_true(false)
          }
        _ => assert_true(false)
      }
      match map.get("not_proven") {
        Some(Array(items)) => assert_eq(items.length(), 1)
        _ => assert_true(false)
      }
      match map.get("diffs") {
        Some(Array(items)) => assert_eq(items.length(), 1)
        _ => assert_true(false)
      }
    }
    _ => assert_true(false)
  }
}

///|
test "VR-15 首行必须写未证明内容" {
  let empty : Array[String] = []
  assert_eq(
    @model.human_not_proven_line(empty),
    "未证明：无（全部录制覆盖）",
  )
  let items : Array[String] = [
    "错误分支未覆盖 (0/6)", "新输入探测：未做",
  ]
  assert_eq(
    @model.human_not_proven_line(items),
    "未证明：错误分支未覆盖 (0/6)；新输入探测：未做",
  )
}

///|
test "W51 / PM-03：实验平台判定与 report@1 experimental 标注" {
  assert_true(@model.is_experimental_platform(true, "native"))
  assert_false(@model.is_experimental_platform(true, "js"))
  assert_false(@model.is_experimental_platform(false, "native"))
  assert_false(@model.is_experimental_platform(false, "js"))
  let report : Json = {
    "schema": "moonbit-anything/report@1",
    "unit": "hello",
    "target": "native",
    "verdict": "fail",
  }
  let marked = @model.mark_experimental(report, true)
  assert_true(marked.stringify().contains("\"experimental\":true"))
  assert_eq(marked.stringify().contains("\"verdict\":\"fail\""), true)
  let plain = @model.mark_experimental(report, false)
  assert_eq(plain.stringify(), report.stringify())
  assert_false(report.stringify().contains("experimental"))
}
