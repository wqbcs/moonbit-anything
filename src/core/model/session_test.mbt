///|
test "RF-54 parse_session_manifest 解析 session@1 并保留入口顺序" {
  let text = "{\"schema\":\"moonbit-anything/session@1\",\"unit\":\"demo\",\"target\":\"native\",\"entries\":[{\"name\":\"api\",\"kind\":\"node\",\"path\":\"dist/api.js\"},{\"name\":\"cli\",\"kind\":\"moonbit\",\"path\":\"dist/cli\"}],\"watch_files\":[\"tmp/**\"],\"clock\":\"2026-01-01T00:00:00Z\",\"unknown\":1}"
  let session = @model.parse_session_manifest(text, "demo")
  assert_eq(session.unit(), "demo")
  assert_eq(session.target(), "native")
  assert_eq(session.entries().length(), 2)
  assert_eq(session.entries()[0].name(), "api")
  assert_eq(session.entries()[0].kind(), "node")
  assert_eq(session.entries()[0].path(), "dist/api.js")
  assert_eq(session.entries()[1].name(), "cli")
  assert_eq(session.entries()[1].kind(), "moonbit")
  assert_eq(session.watch_files(), ["tmp/**"])
  assert_eq(session.clock(), "2026-01-01T00:00:00Z")
  let header = "{\"schema\":\"moonbit-anything/session@1\",\"unit\":\"demo\",\"target\":\"js\",\"entries\":[{\"name\":\"only\",\"kind\":\"exec\",\"path\":\"p\"}],\"clock\":\"c\"}"
  let minimal = @model.parse_session_manifest(header, "demo")
  assert_eq(minimal.watch_files().length(), 0)
  assert_eq(minimal.entries()[0].kind(), "exec")
}

///|
test "RF-54 / RF-55 session@1 非法输入与动作 entry 校验" {
  let cases : Array[(String, String)] = [
    (
      "{\"schema\":\"moonbit-anything/session@1\",\"unit\":\"demo\",\"target\":\"js\",\"entries\":[],\"clock\":\"c\"}",
      "entries 不能为空",
    ),
    (
      "{\"schema\":\"moonbit-anything/session@1\",\"unit\":\"demo\",\"target\":\"wasm-gc\",\"entries\":[{\"name\":\"a\",\"kind\":\"exec\",\"path\":\"p\"}],\"clock\":\"c\"}",
      "不支持的 target",
    ),
    (
      "{\"schema\":\"moonbit-anything/session@1\",\"unit\":\"other\",\"target\":\"js\",\"entries\":[{\"name\":\"a\",\"kind\":\"exec\",\"path\":\"p\"}],\"clock\":\"c\"}",
      "unit 与期望不一致",
    ),
    (
      "{\"schema\":\"moonbit-anything/session@1\",\"unit\":\"demo\",\"target\":\"js\",\"entries\":[{\"name\":\"a\",\"kind\":\"shell\",\"path\":\"p\"}],\"clock\":\"c\"}",
      "不支持的 entry.kind",
    ),
    (
      "{\"schema\":\"moonbit-anything/session@1\",\"unit\":\"demo\",\"target\":\"js\",\"entries\":[{\"name\":\"a\",\"kind\":\"exec\",\"path\":\"p\"},{\"name\":\"a\",\"kind\":\"exec\",\"path\":\"q\"}],\"clock\":\"c\"}",
      "entries.name 重复",
    ),
    (
      "{\"schema\":\"moonbit-anything/session@1\",\"unit\":\"demo\",\"target\":\"js\",\"entries\":[{\"name\":\"a\",\"kind\":\"exec\",\"path\":\"p\"}]}",
      "缺少必填字段 clock",
    ),
  ]
  for case in cases {
    let (code, message) = try {
      let _ = @model.parse_session_manifest(case.0, "demo")
      (0, "")
    } catch {
      err => (err.exit_code(), err.message())
    }
    assert_eq(code, 4)
    assert_true(message.contains(case.1))
  }
  let session = @model.parse_session_manifest(
    "{\"schema\":\"moonbit-anything/session@1\",\"unit\":\"demo\",\"target\":\"js\",\"entries\":[{\"name\":\"api\",\"kind\":\"node\",\"path\":\"dist/api.js\"}],\"clock\":\"c\"}",
    "demo",
  )
  let no_entry : String? = None
  assert_eq(@model.validate_session_action_entry(no_entry, session), "")
  assert_eq(@model.validate_session_action_entry(Some("api"), session), "api")
  let (code, message) = try {
    let _ = @model.validate_session_action_entry(Some("ghost"), session)
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code, 4)
  assert_true(message.contains("entry 未在 session entries 中声明"))
}

///|
test "RF-55 / DR-33 session_route_actions 按入口路由动作并保留顺序" {
  let multi = @model.parse_session_manifest(
    "{\"schema\":\"moonbit-anything/session@1\",\"unit\":\"demo\",\"target\":\"js\",\"entries\":[{\"name\":\"api\",\"kind\":\"node\",\"path\":\"a.js\"},{\"name\":\"cli\",\"kind\":\"exec\",\"path\":\"c\"}],\"clock\":\"c\"}",
    "demo",
  )
  let lines : Array[String] = [
    "{\"t\":\"header\"}", "{\"t\":\"call\",\"id\":\"c0001\",\"entry\":\"api\"}",
    "{\"t\":\"call\",\"id\":\"c0002\",\"entry\":\"cli\"}", "{\"t\":\"call\",\"id\":\"c0003\",\"entry\":\"api\"}",
  ]
  let routed = @model.session_route_actions(lines, multi)
  assert_eq(routed.length(), 2)
  assert_eq(routed[0].0, "api")
  assert_eq(routed[0].1.length(), 2)
  assert_true(routed[0].1[0].contains("c0001"))
  assert_true(routed[0].1[1].contains("c0003"))
  assert_eq(routed[1].0, "cli")
  assert_eq(routed[1].1.length(), 1)
  assert_true(routed[1].1[0].contains("c0002"))
  let single = @model.parse_session_manifest(
    "{\"schema\":\"moonbit-anything/session@1\",\"unit\":\"demo\",\"target\":\"js\",\"entries\":[{\"name\":\"only\",\"kind\":\"exec\",\"path\":\"p\"}],\"clock\":\"c\"}",
    "demo",
  )
  let default_routed = @model.session_route_actions(
    ["{\"t\":\"header\"}", "{\"t\":\"call\",\"id\":\"c0001\"}"],
    single,
  )
  assert_eq(default_routed.length(), 1)
  assert_eq(default_routed[0].0, "only")
  assert_eq(default_routed[0].1.length(), 1)
  let (code, message) = try {
    let _ = @model.session_route_actions(
      ["{\"t\":\"header\"}", "{\"t\":\"call\",\"id\":\"c0001\"}"],
      multi,
    )
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code, 4)
  assert_true(message.contains("必须声明 entry"))
  let (code2, message2) = try {
    let _ = @model.session_route_actions(
      [
        "{\"t\":\"header\"}", "{\"t\":\"call\",\"id\":\"c0001\",\"entry\":\"ghost\"}",
      ],
      multi,
    )
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code2, 4)
  assert_true(message2.contains("entry 未在 session entries 中声明"))
}

///|
test "RF-54 / DR-34 session_validate_recording 校验 header 并统计各入口动作数" {
  let multi = @model.parse_session_manifest(
    "{\"schema\":\"moonbit-anything/session@1\",\"unit\":\"demo\",\"target\":\"js\",\"entries\":[{\"name\":\"api\",\"kind\":\"node\",\"path\":\"a.js\"},{\"name\":\"cli\",\"kind\":\"exec\",\"path\":\"c\"}],\"clock\":\"c\"}",
    "demo",
  )
  let header = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"demo\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let text = header +
    "\n{\"t\":\"call\",\"id\":\"c0001\",\"entry\":\"api\",\"input\":{},\"expect\":{\"exit\":0}}" +
    "\n{\"t\":\"call\",\"id\":\"c0002\",\"entry\":\"cli\",\"input\":{},\"expect\":{\"exit\":0}}" +
    "\n{\"t\":\"call\",\"id\":\"c0003\",\"entry\":\"api\",\"input\":{},\"expect\":{\"exit\":0}}\n"
  let counts = @model.session_validate_recording(text, multi)
  assert_eq(counts.length(), 2)
  assert_eq(counts[0].0, "api")
  assert_eq(counts[0].1, 2)
  assert_eq(counts[1].0, "cli")
  assert_eq(counts[1].1, 1)
  let wrong = header.replace(old="\"unit\":\"demo\"", new="\"unit\":\"other\"") +
    "\n{\"t\":\"call\",\"id\":\"c0001\",\"entry\":\"api\",\"input\":{},\"expect\":{\"exit\":0}}\n"
  let (code, message) = try {
    let _ = @model.session_validate_recording(wrong, multi)
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code, 4)
  assert_true(message.contains("session unit 不一致"))
  let (empty_code, empty_message) = try {
    let _ = @model.session_validate_recording("", multi)
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(empty_code, 4)
  assert_true(empty_message.contains("录制不能为空"))
}

///|
test "RF-55 session_action_entry 取动作入口并校验" {
  let multi = @model.parse_session_manifest(
    "{\"schema\":\"moonbit-anything/session@1\",\"unit\":\"demo\",\"target\":\"js\",\"entries\":[{\"name\":\"api\",\"kind\":\"node\",\"path\":\"a.js\"},{\"name\":\"cli\",\"kind\":\"exec\",\"path\":\"c\"}],\"clock\":\"c\"}",
    "demo",
  )
  assert_eq(
    @model.session_action_entry(
      "{\"t\":\"call\",\"id\":\"c0001\",\"entry\":\"cli\"}", multi,
    ),
    "cli",
  )
  let single = @model.parse_session_manifest(
    "{\"schema\":\"moonbit-anything/session@1\",\"unit\":\"demo\",\"target\":\"js\",\"entries\":[{\"name\":\"only\",\"kind\":\"exec\",\"path\":\"p\"}],\"clock\":\"c\"}",
    "demo",
  )
  assert_eq(
    @model.session_action_entry("{\"t\":\"call\",\"id\":\"c0001\"}", single),
    "only",
  )
  let bad_cases : Array[(String, String)] = [
    ("{\"t\":\"call\",\"id\":\"c0001\"}", "必须声明 entry"),
    (
      "{\"t\":\"call\",\"id\":\"c0001\",\"entry\":\"ghost\"}", "未在 session entries 中声明",
    ),
    ("{\"t\":\"call\",\"entry\":7}", "必须是字符串"),
    ("[]", "必须是 JSON 对象"),
    ("{not json}", "不是合法 JSON"),
  ]
  for case in bad_cases {
    let (code, message) = try {
      let _ = @model.session_action_entry(case.0, multi)
      (0, "")
    } catch {
      err => (err.exit_code(), err.message())
    }
    assert_eq(code, 4)
    assert_true(message.contains(case.1))
  }
}

///|
test "RF-55 session_tag_observed_line 写入/覆盖 entry 字段" {
  let tagged = @model.session_tag_observed_line(
    "{\"t\":\"call\",\"id\":\"c0001\",\"expect\":{\"exit\":0}}", "api",
  )
  assert_true(tagged.contains("\"entry\":\"api\""))
  assert_true(tagged.contains("\"c0001\""))
  assert_true(tagged.contains("\"exit\":0"))
  assert_true(!tagged.contains("\n"))
  let replaced = @model.session_tag_observed_line(tagged, "cli")
  assert_true(replaced.contains("\"entry\":\"cli\""))
  assert_true(!replaced.contains("\"entry\":\"api\""))
  let bad_cases : Array[String] = ["{not json}", "[]", "123"]
  for bad in bad_cases {
    let (code, message) = try {
      let _ = @model.session_tag_observed_line(bad, "api")
      (0, "")
    } catch {
      err => (err.exit_code(), err.message())
    }
    assert_eq(code, 4)
    assert_true(
      message.contains("动作行必须是 JSON 对象") ||
      message.contains("不是合法 JSON"),
    )
  }
}

///|
test "RF-55 / DR-34 session_merge_observed 按入口顺序合并并写入 entry" {
  let multi = @model.parse_session_manifest(
    "{\"schema\":\"moonbit-anything/session@1\",\"unit\":\"demo\",\"target\":\"js\",\"entries\":[{\"name\":\"api\",\"kind\":\"node\",\"path\":\"a.js\"},{\"name\":\"cli\",\"kind\":\"exec\",\"path\":\"c\"}],\"clock\":\"c\"}",
    "demo",
  )
  let header = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"demo\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let cli_lines : Array[String] = [
    "{\"t\":\"call\",\"id\":\"c0002\",\"expect\":{\"exit\":0}}",
  ]
  let api_lines : Array[String] = [
    "{\"t\":\"call\",\"id\":\"c0001\",\"expect\":{\"exit\":0}}", "{\"t\":\"call\",\"id\":\"c0003\",\"expect\":{\"exit\":1}}",
  ]
  let parts : Array[(String, Array[String])] = [
    ("cli", cli_lines),
    ("api", api_lines),
  ]
  let merged = @model.session_merge_observed(header, parts, multi)
  let lines = merged.split("\n").collect().filter(s => !s.is_empty())
  assert_eq(lines.length(), 4)
  assert_true(lines[1].contains("\"c0001\""))
  assert_true(lines[1].contains("\"entry\":\"api\""))
  assert_true(lines[2].contains("\"c0003\""))
  assert_true(lines[2].contains("\"entry\":\"api\""))
  assert_true(lines[3].contains("\"c0002\""))
  assert_true(lines[3].contains("\"entry\":\"cli\""))
  let bad_parts : Array[(String, Array[String])] = [("ghost", api_lines)]
  let (code, message) = try {
    let _ = @model.session_merge_observed(header, bad_parts, multi)
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code, 4)
  assert_true(message.contains("parts 含未知入口"))
  let dup_parts : Array[(String, Array[String])] = [
    ("api", api_lines),
    ("api", api_lines),
  ]
  let (code2, message2) = try {
    let _ = @model.session_merge_observed(header, dup_parts, multi)
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code2, 4)
  assert_true(message2.contains("parts 入口重复"))
  let wrong_header = header.replace(
    old="\"unit\":\"demo\"",
    new="\"unit\":\"other\"",
  )
  let (code3, message3) = try {
    let _ = @model.session_merge_observed(wrong_header, parts, multi)
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code3, 4)
  assert_true(message3.contains("session unit 不一致"))
}

///|
test "RF-55 / DR-33 session_replay_inputs 按入口拆分单入口录制文本" {
  let multi = @model.parse_session_manifest(
    "{\"schema\":\"moonbit-anything/session@1\",\"unit\":\"demo\",\"target\":\"js\",\"entries\":[{\"name\":\"api\",\"kind\":\"node\",\"path\":\"a.js\"},{\"name\":\"cli\",\"kind\":\"exec\",\"path\":\"c\"},{\"name\":\"idle\",\"kind\":\"exec\",\"path\":\"i\"}],\"clock\":\"c\"}",
    "demo",
  )
  let header = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"demo\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let text = header +
    "\n{\"t\":\"call\",\"id\":\"c0001\",\"entry\":\"api\",\"input\":{},\"expect\":{\"exit\":0}}" +
    "\n{\"t\":\"call\",\"id\":\"c0002\",\"entry\":\"cli\",\"input\":{},\"expect\":{\"exit\":0}}" +
    "\n{\"t\":\"call\",\"id\":\"c0003\",\"entry\":\"api\",\"input\":{},\"expect\":{\"exit\":0}}\n"
  let plans = @model.session_replay_inputs(text, multi)
  assert_eq(plans.length(), 3)
  assert_eq(plans[0].0, "api")
  assert_eq(plans[0].1, "a.js")
  assert_true(plans[0].2.contains("c0001"))
  assert_true(plans[0].2.contains("c0003"))
  assert_true(!plans[0].2.contains("c0002"))
  assert_eq(plans[1].0, "cli")
  assert_true(plans[1].2.contains("c0002"))
  assert_eq(plans[2].0, "idle")
  let idle_lines = plans[2].2.split("\n").collect().filter(s => !s.is_empty())
  assert_eq(idle_lines.length(), 1)
  assert_true(idle_lines[0].contains("\"t\":\"header\""))
  let bad = text.replace(old="\"unit\":\"demo\"", new="\"unit\":\"other\"")
  let (code, message) = try {
    let _ = @model.session_replay_inputs(bad, multi)
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code, 4)
  assert_true(message.contains("session unit 不一致"))
}

///|
test "RF-54 session_file 固定会话清单文件名" {
  assert_eq(@model.session_file(), "session.json")
}

///|
test "RF-54 load_session_manifest 从 unit 目录读取 session.json" {
  let files : Map[String, String] = Map([])
  files["demo/session.json"] = "{\"schema\":\"moonbit-anything/session@1\",\"unit\":\"demo\",\"target\":\"js\",\"entries\":[{\"name\":\"only\",\"kind\":\"exec\",\"path\":\"p\"}],\"clock\":\"c\"}"
  let fs = @model.FileSystem::memory(files)
  let session = @model.load_session_manifest(fs, "demo", "demo")
  assert_eq(session.unit(), "demo")
  assert_eq(session.entries()[0].name(), "only")
  let (code, message) = try {
    let _ = @model.load_session_manifest(fs, "demo", "other")
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code, 4)
  assert_true(message.contains("unit 与期望不一致"))
  assert_true(message.contains("demo/session.json"))
  let empty : Map[String, String] = Map([])
  let fs_missing = @model.FileSystem::memory(empty)
  let (missing_code, _) = try {
    let _ = @model.load_session_manifest(fs_missing, "demo", "demo")
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_true(missing_code != 0)
}

///|
test "RF-54 session_entry_names 按 entries 顺序返回入口名" {
  let multi = @model.parse_session_manifest(
    "{\"schema\":\"moonbit-anything/session@1\",\"unit\":\"demo\",\"target\":\"js\",\"entries\":[{\"name\":\"api\",\"kind\":\"node\",\"path\":\"a.js\"},{\"name\":\"cli\",\"kind\":\"exec\",\"path\":\"c\"}],\"clock\":\"c\"}",
    "demo",
  )
  assert_eq(@model.session_entry_names(multi), ["api", "cli"])
}

///|
test "RF-54 session_entry 按入口名查找" {
  let multi = @model.parse_session_manifest(
    "{\"schema\":\"moonbit-anything/session@1\",\"unit\":\"demo\",\"target\":\"js\",\"entries\":[{\"name\":\"api\",\"kind\":\"node\",\"path\":\"a.js\"},{\"name\":\"cli\",\"kind\":\"exec\",\"path\":\"c\"}],\"clock\":\"c\"}",
    "demo",
  )
  match @model.session_entry(multi, "cli") {
    Some(entry) => {
      assert_eq(entry.kind(), "exec")
      assert_eq(entry.path(), "c")
    }
    None => assert_true(false)
  }
  assert_true(@model.session_entry(multi, "ghost") is None)
}

///|
test "W213 / CS-202 validate_session_if_present 校验会话录制与观测" {
  let session_text = "{\"schema\":\"moonbit-anything/session@1\",\"unit\":\"demo\",\"target\":\"js\",\"entries\":[{\"name\":\"web\",\"kind\":\"node\",\"path\":\"w.js\"},{\"name\":\"api\",\"kind\":\"node\",\"path\":\"a.js\"}],\"clock\":\"c\"}"
  let header = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"demo\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let act_web = "{\"t\":\"call\",\"id\":\"c0001\",\"entry\":\"web\",\"input\":{},\"expect\":{\"exit\":0}}"
  let act_api = "{\"t\":\"call\",\"id\":\"c0002\",\"entry\":\"api\",\"input\":{},\"expect\":{\"exit\":0}}"
  let no_entry = "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}"
  let files : Map[String, String] = Map([])
  files["demo/session.json"] = session_text
  let fs = @model.FileSystem::memory(files)
  let recording = header + "\n" + act_web + "\n" + act_api + "\n"
  let observed = header + "\n" + act_web + "\n" + act_api + "\n"
  @model.validate_session_if_present(
    fs,
    "demo",
    "demo",
    recording,
    observed_text=observed,
  )
  let empty : Map[String, String] = Map([])
  @model.validate_session_if_present(
    @model.FileSystem::memory(empty),
    "demo",
    "demo",
    header + "\n" + no_entry + "\n",
  )
  let (code1, _) = try {
    @model.validate_session_if_present(
      fs,
      "demo",
      "demo",
      header + "\n" + no_entry + "\n",
    )
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code1, 4)
  let (code2, _) = try {
    @model.validate_session_if_present(
      fs,
      "demo",
      "demo",
      recording,
      observed_text=header + "\n" + no_entry + "\n",
    )
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code2, 4)
  let bad_entry = "{\"t\":\"call\",\"id\":\"c0001\",\"entry\":\"ghost\",\"input\":{},\"expect\":{\"exit\":0}}"
  let (code3, _) = try {
    @model.validate_session_if_present(
      fs,
      "demo",
      "demo",
      header + "\n" + bad_entry + "\n",
    )
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code3, 4)
}

///|
test "W223 / CS-212 load_session_entry_counts 读取会话入口动作数" {
  let session_text = "{\"schema\":\"moonbit-anything/session@1\",\"unit\":\"demo\",\"target\":\"js\",\"entries\":[{\"name\":\"web\",\"kind\":\"node\",\"path\":\"w.js\"},{\"name\":\"api\",\"kind\":\"node\",\"path\":\"a.js\"}],\"clock\":\"c\"}"
  let header = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"demo\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let act_web = "{\"t\":\"call\",\"id\":\"c0001\",\"entry\":\"web\",\"input\":{},\"expect\":{\"exit\":0}}"
  let act_api = "{\"t\":\"call\",\"id\":\"c0002\",\"entry\":\"api\",\"input\":{},\"expect\":{\"exit\":0}}"
  let files : Map[String, String] = Map([])
  files["demo/session.json"] = session_text
  files["demo/recording.jsonl"] = header +
    "\n" +
    act_web +
    "\n" +
    act_api +
    "\n"
  let fs = @model.FileSystem::memory(files)
  match @model.load_session_entry_counts(fs, "demo", "demo") {
    Some(counts) => {
      assert_eq(counts.length(), 2)
      assert_eq(counts[0], ("web", 1))
      assert_eq(counts[1], ("api", 1))
    }
    None => assert_true(false)
  }
  let empty : Map[String, String] = Map([])
  assert_true(
    @model.load_session_entry_counts(
      @model.FileSystem::memory(empty),
      "demo",
      "demo",
    )
    is None,
  )
}
