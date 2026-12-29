///|
test "CS-15 子命令与位置参数解析" {
  let args : Array[String] = ["diff", "my-cli"]
  let parsed = @model.parse_args(args) catch {
    _ => @model.ParsedArgs::new(@model.Command::Unknown, Map([]), [])
  }
  assert_eq(parsed.command().to_string(), "diff")
  assert_eq(parsed.positionals().length(), 1)
  assert_eq(parsed.positionals()[0], "my-cli")
}

///|
test "gate 的 --target/--json/--accept-known-diffs 解析" {
  let args : Array[String] = [
    "gate", "my-cli", "--target", "js", "--json", "--accept-known-diffs", "2",
  ]
  let parsed = @model.parse_args(args) catch {
    _ => @model.ParsedArgs::new(@model.Command::Unknown, Map([]), [])
  }
  assert_eq(parsed.command().to_string(), "gate")
  match parsed.flag("target") {
    Some(value) => assert_eq(value, "js")
    None => assert_true(false)
  }
  assert_true(parsed.has_flag("json"))
  match parsed.flag("accept-known-diffs") {
    Some(value) => assert_eq(value, "2")
    None => assert_true(false)
  }
}

///|
test "未知子命令返回 Usage（退出码 2）" {
  let status = try {
    let _ = @model.parse_args(["panic"])
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 2)
}

///|
test "空 argv 返回 Usage（退出码 2）" {
  let empty : Array[String] = []
  let status = try {
    let _ = @model.parse_args(empty)
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 2)
}

///|
test "CS-17 未接线/未知选项一律 Usage（退出码 2）且报出选项名" {
  let cases : Array[(Array[String], String)] = [
    (["gate", "u", "--max-report", "5"], "--max-report"),
    (
      [
        "record", "u", "--observed", "o.jsonl", "--entry", "p.js", "--from-tests",
        "t",
      ],
      "--from-tests",
    ),
    (["selftest", "--bogus"], "--bogus"),
    (["coverage", "u", "--dir", "d", "-v"], "--verbose"),
    (["info", "--no-such"], "--no-such"),
    (["bridge", "hello", "--no-such"], "--no-such"),
    (["fuzz", "u", "--dir", "d", "--plan", "p.json", "--no-such"], "--no-such"),
    (["scan", "u", "--dir", "d", "--save-cases"], "--save-cases"),
    (["coverage", "u", "--dir", "d", "--max-report", "3"], "--max-report"),
    (["confidence", "u", "--dir", "d", "--report", "r.json"], "--report"),
    (["doctor", "--strict"], "--strict"),
  ]
  for case in cases {
    let args = case.0
    let expected = case.1
    let parsed = @model.parse_args(args)
    let message = try {
      @model.validate_flags(parsed)
      "<no-error>"
    } catch {
      err => {
        assert_eq(err.exit_code(), 2)
        err.message()
      }
    }
    assert_true(message.contains(expected))
  }
}

///|
test "CS-17 已实现选项白名单通过校验" {
  let cases : Array[Array[String]] = [
    ["record", "u", "--observed", "o.jsonl", "--entry", "p.js", "--dir", "d"],
    [
      "record", "u", "--observed", "o.jsonl", "--entry", "p.js", "--dir", "d", "--json",
    ],
    [
      "record", "hello", "--inputs", "in.json", "--entry", "port.js", "--observed",
      "o.jsonl", "--dir", "d", "--target", "js",
    ],
    [
      "record", "u", "--observed", "o.jsonl", "--entry", "p.js", "--pin-clock", "2026-01-01T00:00:00Z",
    ],
    ["selftest", "--only", "hardcode"],
    ["bridge", "u", "--lang", "js", "--target", "native", "--out", "o"],
    [
      "record", "u", "--http-proxy", "--save-cases", "--synthetic", "--target", "native",
      "--observed", "o.jsonl", "--entry", "client.mjs",
    ],
    [
      "diff", "u", "--dir", "d", "--json", "--strict", "--max-report", "5", "--replay",
      "port.js", "--timeout", "5000", "--accept-known-diffs", "2", "--report-junit",
      "a", "--report-tap", "b", "--report-sarif", "c", "--report-ctrf", "e",
    ],
    ["gate", "u", "--dir", "d", "--json", "--report", "r.json", "--root", "w"],
    ["gate", "u", "--dir", "d", "--target", "all"],
    ["gate", "u", "--dir", "d", "--strict"],
    ["gate", "u", "--target", "js"],
    ["diff", "u", "--dir", "d", "--target", "native"],
    ["diff", "u", "--dir", "d", "--target", "all"],
    ["diff", "u", "--dir", "d", "--report", "r.json"],
    ["coverage", "u", "--dir", "d", "--target", "native"],
    ["confidence", "u", "--dir", "d", "--target", "js"],
    ["drift", "u", "--dir", "d", "--original", "x.js", "--target", "native"],
    ["mutate", "u", "--dir", "d", "--target", "js"],
    [
      "bench", "u", "--dir", "d", "--original", "a.js", "--port", "b.js", "--target",
      "native",
    ],
    ["fuzz", "u", "--plan", "p.json", "--target", "native"],
    [
      "reduce", "u", "--original", "a.js", "--port", "b.js", "--out", "r.json", "--target",
      "js",
    ],
    ["next", "u", "--dir", "d", "--target", "native"],
    ["scan", "u", "--dir", "d", "--json"],
    ["gate", "u", "--dir", "d", "--port", "port"],
    ["contract", "u", "--dir", "d", "--write"],
    ["contract", "u", "--dir", "d", "--json"],
    ["selftest", "--only", "loose-http"],
    ["selftest", "--json"],
    [
      "reduce", "u", "--dir", "d", "--original", "o.js", "--port", "p.js", "--out",
      "r.json", "--budget", "20", "--per-input", "2",
    ],
    ["diff", "u", "--dir", "d", "--no-color"],
    ["scan", "u", "--no-color"],
    ["gate", "u", "--dir", "d", "--replay", "port.js", "--timeout", "5000"],
    ["selftest"],
    ["replay", "r.jsonl", "--entry", "p.js", "--out", "o.jsonl", "--json"],
    ["info"],
    ["info", "--json"],
    ["info", "hello", "--dir", "examples/hello", "--json"],
    ["info", "hello", "--root", ".ci-root"],
    ["coverage", "u", "--dir", "d", "--json", "--strict"],
    ["obligations", "u", "--dir", "d", "--json", "--strict", "--target", "js"],
    [
      "setup", "u", "--dir", "d", "--entry", "dist/u.js", "--target", "js", "--force",
    ],
    [
      "prove", "u", "--dir", "d", "--json", "--target", "js", "--port", "p", "--strict",
      "--float-tolerance", "1e-9", "--accept-known-diffs", "1", "--report", "r.json",
    ],
    ["confidence", "u", "--dir", "d", "--json", "--accept-known-diffs", "1"],
    ["bridge", "u", "--dir", "d", "--out", "o", "--ir", "i.json", "--force"],
    ["bridge", "u", "--entry", "text.ts", "--out", "o"],
    ["bridge", "u", "--entry", "text.ts", "--out", "o", "--json"],
    ["fuzz", "u", "--dir", "d", "--plan", "p.json", "--per-input", "2"],
    ["fuzz", "u", "--dir", "d", "--plan", "p.json", "--json"],
    [
      "fuzz", "u", "--dir", "d", "--plan", "p.json", "--original", "o.js", "--port",
      "p.js",
    ],
    ["scan", "u", "--dir", "d"],
    [
      "bench", "hello", "--dir", "examples/hello", "--original", "o.js", "--port",
      "p.js", "--repeat", "2", "--json",
    ],
    ["doctor"],
    ["doctor", "--json"],
    ["fuzz", "u", "--dir", "d", "--plan", "p.json", "--float-tolerance", "1e-9"],
    [
      "reduce", "u", "--dir", "d", "--original", "o.js", "--port", "p.js", "--out",
      "r.json", "--float-tolerance", "0.05",
    ],
    [
      "reduce", "u", "--dir", "d", "--original", "o.js", "--port", "p.js", "--out",
      "r.json", "--json",
    ],
    ["next", "u", "--dir", "d", "--json", "--float-tolerance", "1e-9"],
    ["confidence", "u", "--dir", "d", "--json", "--float-tolerance", "1e-9"],
    ["confidence", "u", "--dir", "d", "--json", "--strict"],
    ["next", "u", "--dir", "d", "--json", "--strict"],
    ["drift", "u", "--dir", "d", "--original", "x.js", "--strict"],
    ["mutate", "u", "--dir", "d", "--strict"],
    ["fuzz", "u", "--dir", "d", "--plan", "p.json", "--strict"],
    [
      "bench", "u", "--dir", "d", "--original", "a.js", "--port", "b.js", "--strict",
    ],
    ["reduce", "u", "--dir", "d", "--strict"],
  ]
  for args in cases {
    let parsed = @model.parse_args(args) catch {
      _ => fail("parse_args failed")
    }
    @model.validate_flags(parsed) catch {
      _ => fail("validate_flags failed")
    }
  }
  // 选项值必须真实解析（不得静默忽略）
  let p1 = @model.parse_args([
    "diff", "u", "--max-report", "5", "--dir", "d", "--strict",
  ])
  assert_eq(p1.flag("max-report"), Some("5"))
  assert_eq(p1.flag("dir"), Some("d"))
  assert_true(p1.has_flag("strict"))
  let p2 = @model.parse_args([
    "gate", "u", "--target", "native", "--port", "port",
  ])
  assert_eq(p2.flag("target"), Some("native"))
  assert_eq(p2.flag("port"), Some("port"))
  let p3 = @model.parse_args([
    "record", "u", "--observed", "o.jsonl", "--entry", "p.js", "--nondeterministic",
    "time,elapsed",
  ])
  assert_eq(p3.flag("nondeterministic"), Some("time,elapsed"))
  // W42 / CS-53：--allow-fallback 未接线（无 fallback 数据源）→ fail-fast Usage 2
  let rejected = try {
    let p = @model.parse_args(["diff", "u", "--allow-fallback"])
    @model.validate_flags(p)
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(rejected, 2)
}

///|
test "CS-53 resolve_accepted_count：非负十进制严格校验" {
  assert_eq(@model.resolve_accepted_count(None), 0)
  assert_eq(@model.resolve_accepted_count(Some("2")), 2)
  assert_eq(@model.resolve_accepted_count(Some(" 0 ")), 0)
  let code_of = fn(raw : String?) -> Int32 {
    let code = try {
      ignore(@model.resolve_accepted_count(raw))
      0
    } catch {
      err => err.exit_code()
    }
    code
  }
  assert_eq(code_of(Some("-1")), 2)
  assert_eq(code_of(Some("0x3")), 2)
  assert_eq(code_of(Some("3x")), 2)
  assert_eq(code_of(Some("")), 2)
}

///|
test "CS-18 help_text 覆盖所有命令与通用选项" {
  let text = @model.help_text()
  let tokens : Array[String] = [
    "record", "diff", "gate", "selftest", "info", "coverage", "confidence", "bridge",
    "fuzz", "scan", "reduce", "contract", "next", "drift", "mutate", "bench", "doctor",
    "help", "--help", "--dir", "--root", "--json", "退出码", "--verbose", "-v",
  ]
  for token in tokens {
    assert_true(text.contains(token))
  }
}

///|
test "IP-15 trace 子命令白名单与 help" {
  let parsed = @model.parse_args(["trace", "--root", ".", "--json", "--check"])
  @model.validate_flags(parsed)
  assert_true(@model.help_text().contains("trace"))
  let parsed2 = @model.parse_args(["trace", "--dir", "x"])
  let msg = try {
    @model.validate_flags(parsed2)
    "<ok>"
  } catch {
    err => err.message()
  }
  assert_true(msg.contains("--dir"))
  // CS-39 next 白名单：dir/root/json/port 合法；--plan 拒绝
  let next_parsed = @model.parse_args([
    "next", "u", "--dir", "d", "--port", "p", "--json",
  ])
  @model.validate_flags(next_parsed)
  assert_eq(next_parsed.command().to_string(), "next")
  // CS-40 drift 白名单：original/json/timeout 合法；--plan 拒绝
  let drift_parsed = @model.parse_args([
    "drift", "u", "--original", "o.js", "--json", "--timeout", "1000",
  ])
  @model.validate_flags(drift_parsed)
  assert_eq(drift_parsed.command().to_string(), "drift")
  let drift_bad = @model.parse_args(["drift", "u", "--plan", "p"])
  let drift_msg = try {
    @model.validate_flags(drift_bad)
    "<ok>"
  } catch {
    err => err.message()
  }
  assert_true(drift_msg.contains("--plan"))
  // CS-41 mutate 白名单：dir/root/json 合法；--plan 拒绝
  let mutate_parsed = @model.parse_args(["mutate", "u", "--dir", "d", "--json"])
  @model.validate_flags(mutate_parsed)
  assert_eq(mutate_parsed.command().to_string(), "mutate")
  let next_bad = @model.parse_args(["next", "u", "--plan", "p"])
  let next_msg = try {
    @model.validate_flags(next_bad)
    "<ok>"
  } catch {
    err => err.message()
  }
  assert_true(next_msg.contains("--plan"))
}

///|
test "CS-43 inputs 子命令白名单与 help" {
  let parsed = @model.parse_args([
    "inputs", "--seed", "s.jsonl", "--unit", "u", "--out", "in.json", "--json",
  ])
  @model.validate_flags(parsed)
  assert_eq(parsed.command().to_string(), "inputs")
  assert_true(@model.help_text().contains("inputs"))
  let bad = @model.parse_args(["inputs", "--dir", "d"])
  let msg = try {
    @model.validate_flags(bad)
    "<ok>"
  } catch {
    err => err.message()
  }
  assert_true(msg.contains("--dir"))
}

///|
test "W154 / CS-159：-v 与 --verbose 等价解析且不进 positionals" {
  let short = @model.parse_args(["diff", "hello", "-v"])
  assert_true(short.has_flag("verbose"))
  assert_eq(short.positionals().length(), 1)
  assert_eq(short.positionals()[0], "hello")
  let long = @model.parse_args(["diff", "hello", "--verbose"])
  assert_true(long.has_flag("verbose"))
  // 已接线命令白名单通过（diff/gate/record/replay）
  let cases : Array[Array[String]] = [
    ["diff", "u", "--dir", "d", "-v"],
    ["gate", "u", "--dir", "d", "--verbose"],
    ["record", "u", "--observed", "o.jsonl", "--entry", "p.js", "-v"],
    ["replay", "r.jsonl", "--entry", "p.js", "--out", "o.jsonl", "--verbose"],
  ]
  for args in cases {
    let parsed = @model.parse_args(args) catch {
      _ => fail("parse_args failed")
    }
    @model.validate_flags(parsed) catch {
      _ => fail("validate_flags failed")
    }
    assert_true(parsed.has_flag("verbose"))
  }
  // 未接线命令传入 -v → Usage 2，消息含 --verbose
  let bad = @model.parse_args(["coverage", "u", "--dir", "d", "-v"])
  let message = try {
    @model.validate_flags(bad)
    "<no-error>"
  } catch {
    err => {
      assert_eq(err.exit_code(), 2)
      err.message()
    }
  }
  assert_true(message.contains("--verbose"))
}

///|
test "W156 / W157：--trace 仅 diff/gate/replay 白名单，其它命令 Usage 2" {
  let cases : Array[Array[String]] = [
    ["diff", "u", "--dir", "d", "--trace"],
    ["gate", "u", "--dir", "d", "--trace"],
    ["replay", "r.jsonl", "--entry", "p.js", "--out", "o.jsonl", "--trace"],
  ]
  for args in cases {
    let parsed = @model.parse_args(args) catch {
      _ => fail("parse_args failed")
    }
    @model.validate_flags(parsed) catch {
      _ => fail("validate_flags failed")
    }
    assert_true(parsed.has_flag("trace"))
  }
  let bad = @model.parse_args(["coverage", "u", "--dir", "d", "--trace"])
  let message = try {
    @model.validate_flags(bad)
    "<no-error>"
  } catch {
    err => {
      assert_eq(err.exit_code(), 2)
      err.message()
    }
  }
  assert_true(message.contains("--trace"))
  assert_true(@model.help_text().contains("--trace"))
}

///|
test "W158 / CS-163：drift/mutate/bench 白名单接受 --float-tolerance" {
  let cases : Array[Array[String]] = [
    [
      "drift", "u", "--dir", "d", "--original", "x.js", "--float-tolerance", "0.01",
    ],
    ["mutate", "u", "--dir", "d", "--float-tolerance", "0.01"],
    [
      "bench", "u", "--dir", "d", "--original", "a.js", "--port", "b.js", "--float-tolerance",
      "0.01",
    ],
  ]
  for args in cases {
    let parsed = @model.parse_args(args) catch {
      _ => fail("parse_args failed")
    }
    @model.validate_flags(parsed) catch {
      _ => fail("validate_flags failed")
    }
    assert_eq(parsed.flag("float-tolerance"), Some("0.01"))
  }
  // coverage 不做值比较，仍拒绝（CS-42 口径不变）
  let coverage = @model.parse_args([
    "coverage", "u", "--dir", "d", "--float-tolerance", "0.01",
  ])
  let message = try {
    @model.validate_flags(coverage)
    "<no-error>"
  } catch {
    err => err.message()
  }
  assert_true(message.contains("--float-tolerance"))
}

///|
test "W159 / CS-164：drift 白名单接受 --trace 与 --diagnose" {
  let parsed = @model.parse_args([
    "drift", "u", "--dir", "d", "--original", "x.js", "--trace", "--diagnose",
  ])
  @model.validate_flags(parsed) catch {
    _ => fail("validate_flags failed")
  }
  assert_true(parsed.has_flag("trace"))
  assert_true(parsed.has_flag("diagnose"))
  assert_true(@model.help_text().contains("--diagnose 写 diagnostics.json"))
  // --diagnose 仍不是所有命令都接受（coverage → Usage 2）
  let bad = @model.parse_args(["coverage", "u", "--dir", "d", "--diagnose"])
  let message = try {
    @model.validate_flags(bad)
    "<no-error>"
  } catch {
    err => err.message()
  }
  assert_true(message.contains("--diagnose"))
}

///|
test "W160 / CS-165：confidence/next 白名单接受 --diagnose" {
  let cases : Array[Array[String]] = [
    ["confidence", "u", "--dir", "d", "--diagnose"],
    ["next", "u", "--dir", "d", "--diagnose"],
  ]
  for args in cases {
    let parsed = @model.parse_args(args) catch {
      _ => fail("parse_args failed")
    }
    @model.validate_flags(parsed) catch {
      _ => fail("validate_flags failed")
    }
    assert_true(parsed.has_flag("diagnose"))
  }
  assert_true(@model.help_text().contains("--diagnose 写 diagnostics.json"))
}

///|
test "W161 / CS-166：help_text 覆盖全部白名单选项与全部已实现子命令" {
  let help = @model.help_text()
  let commands = @model.Command::all()
  assert_eq(commands.length(), 25)
  for cmd in commands {
    let name = cmd.to_string()
    assert_true(name != "unknown")
    assert_true(help.contains("  " + name))
    assert_eq(@model.Command::parse(name).to_string(), name)
    let flags = @model.allowed_flag_names(cmd)
    assert_true(flags.length() > 0)
    for flag in flags {
      assert_true(help.contains("--" + flag))
    }
  }
  for flag in @model.global_flag_names() {
    assert_true(help.contains("--" + flag))
  }
}

///|
test "W162 / CS-167：选项类型化解析（布尔不吞位置参数、取值缺失 fail-fast、全选项已登记）" {
  // 布尔选项在前不吞掉后面的位置参数
  let p1 = @model.parse_args(["diff", "--strict", "hello"])
  assert_true(p1.has_flag("strict"))
  assert_eq(p1.positionals().length(), 1)
  assert_eq(p1.positionals()[0], "hello")
  let p2 = @model.parse_args([
    "record", "--json", "hello", "--observed", "o.jsonl", "--entry", "p.js",
  ])
  assert_true(p2.has_flag("json"))
  assert_eq(p2.positionals(), ["hello"])
  assert_eq(p2.flag("observed"), Some("o.jsonl"))
  assert_eq(p2.flag("entry"), Some("p.js"))
  // 取值选项正常取下一 token（不受后面位置参数干扰）
  let p3 = @model.parse_args(["diff", "--max-report", "5", "hello"])
  assert_eq(p3.flag("max-report"), Some("5"))
  assert_eq(p3.positionals(), ["hello"])
  // 缺失值 / 值以 -- 开头 → Usage 2 且消息含选项名
  let cases : Array[Array[String]] = [
    ["diff", "hello", "--max-report"],
    ["diff", "--dir", "--json", "hello"],
    ["record", "u", "--observed"],
  ]
  for args in cases {
    let message = try {
      ignore(@model.parse_args(args))
      "<no-error>"
    } catch {
      err => {
        assert_eq(err.exit_code(), 2)
        err.message()
      }
    }
    assert_true(message.contains("需要取值"))
  }
  // 所有白名单/全局选项必须在类型表登记
  for cmd in @model.Command::all() {
    for flag in @model.allowed_flag_names(cmd) {
      assert_true(@model.flag_kind_name(flag) != "unknown")
    }
  }
  for flag in @model.global_flag_names() {
    assert_true(@model.flag_kind_name(flag) != "unknown")
  }
  assert_eq(@model.flag_kind_name("strict"), "bool")
  assert_eq(@model.flag_kind_name("dir"), "value")
  assert_eq(@model.flag_kind_name("no-such"), "unknown")
}

///|
test "CS-182 confidence/next 接受 --trace 且帮助列出（未接命令仍拒绝）" {
  for cmd in ["confidence", "next"] {
    let parsed = @model.parse_args([cmd, "u", "--trace"]) catch {
      _ => @model.ParsedArgs::new(@model.Command::Unknown, Map([]), [])
    }
    assert_eq(parsed.command().to_string(), cmd)
    assert_true(parsed.has_flag("trace"))
    @model.validate_flags(parsed) catch {
      err => fail("validate_flags failed: " + err.message())
    }
  }
  let rejected = try {
    let parsed = @model.parse_args(["coverage", "u", "--trace"]) catch {
      _ => @model.ParsedArgs::new(@model.Command::Unknown, Map([]), [])
    }
    @model.validate_flags(parsed)
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(rejected, 2)
  assert_true(@model.help_text().contains("--trace"))
}

///|
test "CS-186 保留命令清零（go 已实现）与拼写错误区分" {
  assert_true(!@model.is_reserved_command("obligations"))
  assert_true(!@model.is_reserved_command("prove"))
  assert_true(!@model.is_reserved_command("setup"))
  assert_true(!@model.is_reserved_command("app"))
  assert_true(!@model.is_reserved_command("go"))
  assert_true(!@model.is_reserved_command("diff"))
  assert_eq(@model.Command::parse("obligations").to_string(), "obligations")
  assert_eq(@model.Command::parse("prove").to_string(), "prove")
  assert_eq(@model.Command::parse("setup").to_string(), "setup")
  assert_eq(@model.Command::parse("app").to_string(), "app")
  assert_eq(@model.Command::parse("go").to_string(), "go")
  let (typo_code, typo_message) = try {
    let _ = @model.parse_args(["panik"])
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(typo_code, 2)
  assert_true(typo_message.contains("未知子命令"))
  assert_true(!typo_message.contains("未实现的子命令"))
}

///|
test "W217 / CS-206 app record 子命令解析与白名单" {
  let parsed = @model.parse_args([
    "app", "record", "shop", "--observed", "obs.jsonl", "--json",
  ]) catch {
    _ => fail("parse_args failed")
  }
  assert_eq(parsed.command().to_string(), "app")
  assert_eq(parsed.subcommand(), "record")
  assert_eq(parsed.positionals()[0], "shop")
  assert_true(parsed.has_flag("observed"))
  @model.validate_flags(parsed) catch {
    _ => fail("validate_flags failed")
  }
  let replay = @model.parse_args(["app", "replay", "shop", "--out", "o.jsonl"]) catch {
    _ => fail("parse_args failed")
  }
  assert_eq(replay.subcommand(), "replay")
  assert_true(@model.help_text().contains("--observed"))
  assert_true(!@model.is_reserved_command("go"))
  assert_true(!@model.is_reserved_command("app"))
}

///|
test "W221 / CS-209 go 子命令解析与白名单" {
  let parsed = @model.parse_args([
    "go", "shop", "--dir", "d", "--entry", "e.js", "--observed", "obs.jsonl", "--bridge",
    "--bridge-out", "port", "--json",
  ]) catch {
    _ => fail("parse_args failed")
  }
  assert_eq(parsed.command().to_string(), "go")
  assert_eq(parsed.positionals()[0], "shop")
  assert_true(parsed.has_flag("bridge"))
  assert_true(parsed.has_flag("bridge-out"))
  @model.validate_flags(parsed) catch {
    _ => fail("validate_flags failed")
  }
  assert_true(@model.help_text().contains("--bridge-out"))
}
