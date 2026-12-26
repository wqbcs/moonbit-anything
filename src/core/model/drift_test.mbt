///|
test "CS-40 drift_report_json：按 case 去重、保留首次 kind、干净时 drifted=0" {
  let header =
    #|{"t":"header","schema":"moonbit-anything/recording@1","unit":"h","target":"native","entry":{},"pins":{"clock":"2026-01-01T00:00:00Z"}}
  let recording : Array[String] = [
    header, "{\"t\":\"http\",\"id\":\"c0001\",\"input\":{\"method\":\"POST\",\"url\":\"http://127.0.0.1:$PORT/posts\"},\"expect\":{\"status\":201,\"headers\":{},\"body\":\"a\"}}",
    "{\"t\":\"http\",\"id\":\"c0002\",\"input\":{\"method\":\"GET\",\"url\":\"http://127.0.0.1:$PORT/x\"},\"expect\":{\"status\":200,\"headers\":{},\"body\":\"a\"}}",
  ]
  let observed : Array[String] = [
    header, "{\"t\":\"http\",\"id\":\"c0001\",\"expect\":{\"status\":200,\"headers\":{},\"body\":\"WRONG\"}}",
    "{\"t\":\"http\",\"id\":\"c0002\",\"expect\":{\"status\":200,\"headers\":{},\"body\":\"a\"}}",
  ]
  let diffs = @model.diff_recordings(recording, observed) catch { _ => [] }
  let pairs = @model.drift_case_pairs(diffs)
  // 同一 case 多个 diff 只计一次
  assert_eq(pairs.length(), 1)
  assert_eq(pairs[0].0, "c0001")
  let json = @model.drift_report_json(
    unit="h",
    target="native",
    cases=2,
    diffs~,
  )
  let text = json.stringify()
  assert_true(text.contains("\"schema\":\"moonbit-anything/drift@1\""))
  assert_true(text.contains("\"cases\":2"))
  assert_true(text.contains("\"drifted\":1"))
  assert_true(text.contains("\"case_id\":\"c0001\""))
  assert_true(!text.contains("c0002"))
  // 干净：录制对自己的重放无差异（真实跑 diff_recordings，不伪造字面量）
  let clean_diffs = @model.diff_recordings(recording, recording) catch {
    _ => fail("diff_recordings failed")
  }
  assert_eq(clean_diffs.length(), 0)
  let clean = @model.drift_report_json(
    unit="h",
    target="native",
    cases=2,
    diffs=clean_diffs,
  )
  let clean_text = clean.stringify()
  assert_true(clean_text.contains("\"drifted\":0"))
  assert_true(clean_text.contains("\"drifted_cases\":[]"))
  assert_eq(
    @model.drift_summary_line(unit="h", target="native", cases=2, drifted=0),
    "drift: unit=h target=native cases=2 drifted=0",
  )
}
