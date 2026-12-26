///|
test "IP-15 trace_scan_ids：已知前缀 + 后缀字母，排除 UTF-8/S-35" {
  let text = "见 VR-26 与 DR-19a，以及 CS-07；排除 UTF-8、S-35、ISO-8601，还有 ER-01；JS-09 与 JS-12（IP-27）、IX-05（IP-28）。\nVR-26 重复。"
  let ids = @model.trace_scan_ids(text)
  assert_eq(ids, [
    "VR-26", "DR-19a", "CS-07", "ER-01", "JS-09", "JS-12", "IX-05",
  ])
}

///|
test "IP-15 trace_defined_ids：只收表格首格恰为规则 ID 的行" {
  let docs : Array[(String, String)] = [
    (
      "docs/a.md", "# 标题\n| 规则 | 内容 |\n| --- | --- |\n| VR-01 | 归一化顺序 |\n| CS-07 | 覆盖字段 |\n| 说明 | VR-01 引用不算定义 |\n",
    ),
  ]
  let defined = @model.trace_defined_ids(docs)
  assert_eq(defined, ["VR-01", "CS-07"])
}

///|
test "IP-15 trace_count_tests 与 trace_mbt_refs（通配跳过）" {
  let content = "///|\ntest \"a\" {\n}\n  test \"b\" {\n}\n#[cfg]\nfn x() {}\n"
  assert_eq(@model.trace_count_tests(content), 2)
  let text = "行 `run_test.mbt` 与 `src/core/model/report.mbt`，通配 `cmd/.../replay_runner.mbt`，非 mbt `moon.mod`，重复 `run_test.mbt`。"
  let refs = @model.trace_mbt_refs(text)
  assert_eq(refs, ["run_test.mbt", "src/core/model/report.mbt"])
}

///|
test "IP-15 trace_report_json：统计与悬空引用（VR-99 / missing_test.mbt）" {
  let docs : Array[(String, String)] = [
    ("docs/a.md", "| VR-01 | 规则一 |\n| CS-07 | 规则二 |\n"),
  ]
  let traceability = "见 `VR-01` 与未定义的 `VR-99`；测试 `a_test.mbt`、`missing_test.mbt`。"
  let tests : Array[(String, String)] = [
    ("src/a_test.mbt", "///|\ntest \"a\" {\n}\n///|\ntest \"b\" {\n}\n"),
  ]
  let all_files : Array[String] = ["src/a_test.mbt", "docs/a.md"]
  let report = @model.trace_report_json(
    root=".",
    all_files~,
    docs~,
    test_files=tests,
    traceability_text=traceability,
  )
  guard report
    is {
      "schema": String(schema),
      "tests": { "total": Number(tests_total, ..), "files": Array(files), .. },
      "rules": {
        "total": Number(rules_total, ..),
        "prefixes": Object(prefixes),
        ..
      },
      "traceability": {
        "mentioned_rules": Number(mentioned, ..),
        "untraced_rules": Array(untraced),
        "dangling_rules": Array(dangling_rules),
        "dangling_test_files": Array(dangling_files),
        "test_files_without_traceability": Array(untested),
        ..
      },
      ..
    } else {
    fail("bad trace report")
  }
  assert_eq(schema, "moonbit-anything/trace@1")
  assert_eq(tests_total.to_int(), 2)
  assert_eq(files.length(), 1)
  assert_eq(rules_total.to_int(), 2)
  assert_true(prefixes.get("VR") is Some(_))
  assert_eq(mentioned.to_int(), 2)
  assert_eq(untraced.length(), 1)
  assert_eq(untraced[0], "CS-07")
  assert_eq(dangling_rules.length(), 1)
  assert_eq(dangling_rules[0], "VR-99")
  assert_eq(dangling_files.length(), 1)
  assert_eq(dangling_files[0], "missing_test.mbt")
  assert_eq(untested.length(), 0)
  let summary = @model.trace_summary_lines(report)
  assert_true(summary.length() >= 3)
  assert_true(summary[0].contains("tests=2"))
  assert_true(summary[2].contains("dangling_rules=1"))
}

///|
test "IP-15 trace_docs_inventory：INDEX 覆盖/状态行/悬空链接与报告 docs 段" {
  let docs : Array[(String, String)] = [
    (
      "docs/INDEX.md", "> 状态：Approved\n- [a](a.md)\n- [gone](gone.md)\n- [锚点](a.md#section)\n",
    ),
    ("docs/a.md", "> 状态：Approved\n| VR-01 | 规则 |\n"),
    ("docs/b.md", "# 无状态\n"),
  ]
  let (total, missing_index, missing_status, dangling) = @model.trace_docs_inventory(
    docs,
  )
  assert_eq(total, 3)
  assert_eq(missing_index, ["docs/b.md"])
  assert_eq(missing_status, ["docs/b.md"])
  assert_eq(dangling, ["gone.md"])
  let report = @model.trace_report_json(
    root=".",
    all_files=[],
    docs~,
    test_files=[],
    traceability_text="",
  )
  guard report
    is {
      "docs": {
        "total": Number(docs_total, ..),
        "missing_from_index": Array(missing_from_index),
        "missing_status": Array(missing_status),
        "index_dangling_links": Array(dangling_links),
        ..
      },
      ..
    } else {
    fail("missing docs section")
  }
  assert_eq(docs_total.to_int(), 3)
  assert_eq(missing_from_index.length(), 1)
  assert_eq(missing_status.length(), 1)
  assert_eq(dangling_links.length(), 1)
  let summary = @model.trace_summary_lines(report)
  assert_true(summary.length() >= 4)
  assert_true(summary[3].contains("missing_from_index=1"))
  assert_true(summary[3].contains("missing_status=1"))
  assert_true(summary[3].contains("index_dangling_links=1"))
}
