///|
test "ER-07/ER-08 --json 错误形态：必填字段齐全且 context 仅保留白名单键" {
  let json = @model.error_report_json(
    unit="hello",
    target="js",
    code="invalid-format",
    message="无法解析录制第 3 行",
    context=[
      ("file", "recording.jsonl"),
      ("line", "3"),
      ("bogus", "x"),
      ("command", "moon build"),
    ],
    not_proven=["未执行回放：录制解析失败"],
    toolchain=@model.toolchain_json(
      moon_version="0.1.20261207",
      mbt_any_version="0.0.1",
    ),
  )
  guard json
    is {
      "schema": String(schema),
      "unit": String(unit),
      "target": String(target),
      "verdict": String(verdict),
      "error": {
        "code": String(code),
        "message": String(message),
        "context": Object(ctx),
        ..
      },
      "counts": { "cases": Number(cases, ..), .. },
      "not_proven": Array(np),
      "toolchain": { "moon": String(moon), .. },
      ..
    } else {
    fail("bad error report")
  }
  assert_eq(schema, "moonbit-anything/report@1")
  assert_eq(unit, "hello")
  assert_eq(target, "js")
  assert_eq(verdict, "error")
  assert_eq(code, "invalid-format")
  assert_eq(message, "无法解析录制第 3 行")
  assert_eq(cases.to_int(), 0)
  assert_eq(np.length(), 1)
  assert_eq(moon, "0.1.20261207")
  // ER-08：非法键 bogus 被丢弃
  assert_eq(ctx.length(), 3)
  assert_true(ctx.get("file") is Some(_))
  assert_true(ctx.get("line") is Some(_))
  assert_true(ctx.get("command") is Some(_))
  assert_true(ctx.get("bogus") is None)
}

///|
test "VR-29 分组报告：targets 分组 + 顶层取最差 verdict（CS-04 不混用 target）" {
  let toolchain = @model.toolchain_json(
    moon_version="0.1.20261207",
    mbt_any_version="0.0.1",
  )
  let pass_report = @model.build_report(
    unit="multi",
    target="js",
    verdict=@model.Verdict::Pass,
    counts=[1, 1, 0, 0, 0],
    loosened=[],
    not_proven=[],
    skipped_reasons=[],
    diffs=[],
    toolchain~,
  )
  let fail_report = @model.build_report(
    unit="multi",
    target="native",
    verdict=@model.Verdict::Fail,
    counts=[1, 0, 1, 0, 0],
    loosened=[],
    not_proven=[],
    skipped_reasons=[],
    diffs=[],
    toolchain~,
  )
  let (overall, grouped) = @model.group_target_reports(unit="multi", targets=[
    ("js", pass_report),
    ("native", fail_report),
  ])
  assert_eq(overall.to_string(), "fail")
  guard grouped
    is {
      "schema": String(schema),
      "unit": String(unit),
      "verdict": String(verdict),
      "targets": Object(map),
      ..
    } else {
    fail("bad grouped report")
  }
  assert_eq(schema, "moonbit-anything/report@1")
  assert_eq(unit, "multi")
  assert_eq(verdict, "fail")
  assert_eq(map.length(), 2)
  assert_eq(@model.verdict_of_report(grouped).to_string(), "fail")
  // CS-04：有 targets 时不得混用顶层 target
  assert_eq(@model.report_string_field(grouped, "target"), "")
}

///|
/// W110 / CS-115：ER-15 错误报告 target 合并规则（显式优先；空/空白回退 header target）。
test "W110 / CS-115 error_target_merged：显式 target 优先，空串回退 detected" {
  assert_eq(@model.error_target_merged("native", "js"), "native")
  assert_eq(@model.error_target_merged("", "js"), "js")
  assert_eq(@model.error_target_merged("  ", " native "), "native")
  assert_eq(@model.error_target_merged("", ""), "")
  assert_eq(@model.error_target_merged("js", ""), "js")
}

///|
/// W141 / CS-146：`error_line_from_message` 只认「第 N 行」且 N > 0；否则 None。
test "W141 / CS-146 error_line_from_message 提取 `第 N 行`" {
  assert_eq(
    @model.error_line_from_message(
      "recording: 录制第 3 行不是合法 JSON",
    ),
    Some(3),
  )
  assert_eq(
    @model.error_line_from_message("recording: 录制第 12 行缺少 t"),
    Some(12),
  )
  assert_eq(@model.error_line_from_message("recording: 录制为空"), None)
  assert_eq(@model.error_line_from_message("action: 空行非法"), None)
  assert_eq(@model.error_line_from_message("第 0 行"), None)
  assert_eq(@model.error_line_from_message("第 行"), None)
  assert_eq(@model.error_line_from_message("第 abc 行"), None)
}

///|
/// W142 / CS-147：loc 唯一对应文件时映射 `context.file`；无法确定（recording/action/header）返回 None。
test "W142 / CS-147 error_file_from_location 映射/不伪造" {
  assert_eq(@model.error_file_from_location("manifest"), Some("manifest.json"))
  assert_eq(@model.error_file_from_location("contract"), Some("contract.json"))
  assert_eq(
    @model.error_file_from_location("known-diffs"),
    Some("known-diffs.jsonl"),
  )
  assert_eq(@model.error_file_from_location("fuzz.json"), Some("fuzz.json"))
  assert_eq(
    @model.error_file_from_location("fuzz.js.json"),
    Some("fuzz.js.json"),
  )
  assert_eq(@model.error_file_from_location("recording"), None)
  assert_eq(@model.error_file_from_location("observed"), None)
  assert_eq(@model.error_file_from_location("action"), None)
  assert_eq(@model.error_file_from_location("header"), None)
  assert_eq(@model.error_file_from_location(""), None)
}

///|
/// W142 / CS-147：known-diffs 解析错误带物理行号（跳过的空行/注释也计入）。
test "W142 / CS-147 known-diffs 错误带 第 N 行" {
  let text = "{\"case_id\":\"c0001\",\"kind\":\"stdout\",\"reason\":\"r\",\"reviewer\":\"alice\"}\n\n{not json}\n"
  let message = try {
    let _ = @model.parse_known_diffs(text)
    ""
  } catch {
    err => err.message()
  }
  assert_true(message =~ re"第 3 行")
  assert_eq(@model.error_line_from_message(message), Some(3))
}

///|
/// W144 / CS-149：parse_actions/parse_header 错误消息带物理行号（第 N 行）。
test "W144 / CS-149 parse_actions/parse_header 错误带 第 N 行" {
  let lines : Array[String] = [
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}", "{not json}",
  ]
  let message = try {
    let _ = @model.parse_actions(lines, first_line=2)
    ""
  } catch {
    err => err.message()
  }
  assert_true(message =~ re"第 3 行")
  assert_eq(@model.error_line_from_message(message), Some(3))
  let default_message = try {
    let _ = @model.parse_actions(["{not json}"])
    ""
  } catch {
    err => err.message()
  }
  assert_true(default_message =~ re"第 1 行")
  let header_message = try {
    let _ = @model.parse_header("{not json}")
    ""
  } catch {
    err => err.message()
  }
  assert_true(header_message =~ re"第 1 行")
}

///|
/// W144 / CS-149：validate_recording_lines 把 loc 换成文件路径且消息带行号。
test "W144 / CS-149 validate_recording_lines：错误带文件路径与行号" {
  let lines : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"u\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}", "{not json}",
  ]
  let message = try {
    @model.validate_recording_lines(lines, "u/recording.jsonl")
    ""
  } catch {
    err => err.message()
  }
  assert_true(message =~ re"^u/recording.jsonl: 第 3 行")
  assert_eq(
    @model.error_file_from_location("u/recording.jsonl"),
    Some("u/recording.jsonl"),
  )
  assert_eq(
    @model.error_file_from_location("u/observed.jsonl"),
    Some("u/observed.jsonl"),
  )
  assert_eq(@model.error_file_from_location("recording"), None)
  assert_eq(@model.error_file_from_location("action"), None)
}

///|
/// W145 / CS-150：build_fuzz_plan 解析错误消息带「第 N 行」（非法 JSON / 不支持的 t）。
test "W145 / CS-150 build_fuzz_plan 错误带 第 N 行" {
  let header = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"u\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let lines : Array[String] = [header, "{not json}"]
  let message = try {
    let _ = @model.build_fuzz_plan(lines, per_input=2)
    ""
  } catch {
    err => err.message()
  }
  assert_true(message =~ re"第 2 行")
  assert_eq(@model.error_line_from_message(message), Some(2))
  let bad_kind_lines : Array[String] = [
    header, "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}",
    "{\"t\":\"panic\",\"id\":\"c0002\",\"input\":{},\"expect\":{}}",
  ]
  let kind_message = try {
    let _ = @model.build_fuzz_plan(bad_kind_lines, per_input=2)
    ""
  } catch {
    err => err.message()
  }
  assert_true(kind_message =~ re"第 3 行")
  assert_eq(@model.error_line_from_message(kind_message), Some(3))
}

///|
/// W148 / CS-153：watch_bases 收集 one-shot 录制/计划项的 cwd 基目录（去重），恒含 "."。
test "W148 / CS-153 watch_bases 收集 cwd 基目录" {
  let header = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"u\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let recording = header +
    "\n{\"t\":\"call\",\"id\":\"c0001\",\"input\":{\"cwd\":\"outdir\"},\"expect\":{\"exit\":0}}\n"
  let bases = @model.watch_bases(recording)
  assert_eq(bases.length(), 2)
  assert_eq(bases[0], ".")
  assert_true(bases.contains("outdir"))
  let recording_default = header +
    "\n{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}\n"
  assert_eq(@model.watch_bases(recording_default).length(), 1)
  let plan = "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"u\",\"target\":\"js\",\"items\":[{\"id\":\"c9001\",\"argv\":[],\"cwd\":\"planout\"}]}"
  let bases3 = @model.watch_bases(recording_default, plan_text=plan)
  assert_true(bases3.contains("planout"))
  // 同一 cwd 在两个 call 上出现：去重
  let twice = header +
    "\n{\"t\":\"call\",\"id\":\"c0001\",\"input\":{\"cwd\":\"outdir\"},\"expect\":{\"exit\":0}}\n{\"t\":\"call\",\"id\":\"c0002\",\"input\":{\"cwd\":\"outdir\"},\"expect\":{\"exit\":0}}\n"
  assert_eq(@model.watch_bases(twice).length(), 2)
}

///|
/// W149 / CS-154：record_from_observed 行号为物理行号（修正 off-by-one，空行也计入）。
test "W149 / CS-154 record_from_observed 错误带物理行号" {
  let header = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"u\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let ok = "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}"
  let text = header + "\n" + ok + "\n\n{not json}\n"
  let message = try {
    let _ = @model.record_from_observed(
      text,
      unit="u",
      entry_path="x.js",
      watch_files=[],
      moon_version="0.1.20261207",
    )
    ""
  } catch {
    err => err.message()
  }
  assert_true(message =~ re"第 4 行")
  assert_eq(@model.error_line_from_message(message), Some(4))
}

///|
/// W149 / CS-154：parse_actions(line_numbers=...) 按给定物理行号报错。
test "W149 / CS-154 parse_actions 支持逐行物理行号" {
  let lines : Array[String] = [
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}", "{\"t\":\"call\",\"id\":\"c0002\",\"input\":{}}",
  ]
  let message = try {
    let _ = @model.parse_actions(lines, line_numbers=[2, 5])
    ""
  } catch {
    err => err.message()
  }
  assert_true(message =~ re"第 5 行")
  assert_eq(@model.error_line_from_message(message), Some(5))
}
