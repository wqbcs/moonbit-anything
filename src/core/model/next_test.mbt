///|
test "CS-39 plan_next_steps：按证据给出确定性建议与顺序" {
  let gaps : Array[String] = [
    "错误分支：无法计算（录制未标注错误类型）", "未覆盖输入维度：argv、stdin、env",
    "未校验观测面：files、stderr、exit、stdout", "新输入探测：未做",
    "端口构建/测试：未执行（未声明端口包；--port <dir> 或 manifest.port 可声明）",
  ]
  let steps = @model.plan_next_steps(
    unit="u",
    verdict="fail",
    not_proven=gaps,
    fuzz=@model.FuzzSummary::none(),
    port_declared=false,
    dir="d",
  )
  let ids = steps.map(s => s.id())
  assert_eq(ids, [
    "review-diff", "run-fuzz", "record-error-branches", "cover-dimensions", "cover-surfaces",
    "declare-port",
  ])
  assert_true(steps[1].command().contains("moonbit-anything fuzz u --dir d"))
  // fuzz mismatches>0 → reduce 建议替代 run-fuzz；端口已声明 → 不再建议 declare-port
  let steps2 = @model.plan_next_steps(
    unit="u",
    verdict="fail",
    not_proven=["新输入探测：已运行 4 条，发现 2 处不一致"],
    fuzz=@model.FuzzSummary::new(true, 4, 2, target="native").for_target(
      "native",
    ),
    port_declared=true,
    dir="d",
  )
  let ids2 = steps2.map(s => s.id())
  assert_eq(ids2, ["review-diff", "reduce-divergence"])
  assert_true(ids2.contains("reduce-divergence"))
  assert_false(ids2.contains("run-fuzz"))
  assert_true(steps2[1].command().contains("moonbit-anything reduce u --dir d"))
  // 证据齐全 → 只给最终 gate 复核建议
  let steps3 = @model.plan_next_steps(
    unit="u",
    verdict="pass",
    not_proven=["新输入探测：已运行 4 条，无不一致"],
    fuzz=@model.FuzzSummary::new(true, 4, 0, target="native").for_target(
      "native",
    ),
    port_declared=true,
    dir="d",
  )
  assert_eq(steps3.map(s => s.id()), ["confirm-gate"])
  // W82 / CS-87：指定 target 时 diff/gate/fuzz/reduce 建议带 --target
  let steps_t = @model.plan_next_steps(
    unit="u",
    verdict="fail",
    not_proven=gaps,
    fuzz=@model.FuzzSummary::none(),
    port_declared=false,
    dir="d",
    target="native",
  )
  assert_true(steps_t[0].command().contains("--target native"))
  assert_true(steps_t[1].command().contains("--target native"))
  assert_true(steps_t[2].command().contains("--target native"))
}

///|
test "CS-39 next_json 形状：schema/unit/target/verdict/fuzz/steps" {
  let steps = @model.plan_next_steps(
    unit="u",
    verdict="fail",
    not_proven=[],
    fuzz=@model.FuzzSummary::new(true, 4, 2, target="native"),
    port_declared=true,
    dir="d",
  )
  let json = @model.next_json(
    unit="u",
    target="native",
    verdict="fail",
    fuzz=@model.FuzzSummary::new(true, 4, 2, target="native"),
    steps~,
  )
  let text = json.stringify()
  assert_true(text.contains("\"schema\":\"moonbit-anything/next@1\""))
  assert_true(text.contains("\"unit\":\"u\""))
  assert_true(text.contains("\"verdict\":\"fail\""))
  assert_true(text.contains("\"ran\":true"))
  assert_true(text.contains("\"id\":\"reduce-divergence\""))
  assert_true(text.contains("\"command\":"))
}

///|
test "IP-31 / CS-39 next 按录制类型给出可执行命令模板（stateful/http 不用 --inputs）" {
  let gaps : Array[String] = [
    "错误分支：无法计算（录制未标注错误类型）", "未覆盖输入维度：argv、stdin、env",
    "未校验观测面：files、http、exit",
  ]
  let stateful_steps = @model.plan_next_steps(
    unit="s",
    verdict="pass",
    not_proven=gaps,
    fuzz=@model.FuzzSummary::new(true, 6, 0, target="js"),
    port_declared=true,
    dir="d",
    kind=@model.RecordingStateful,
  )
  let stateful_record_steps = stateful_steps.filter(s => {
    s.id() != "confirm-gate"
  })
  assert_true(stateful_record_steps.length() > 0)
  for step in stateful_record_steps {
    assert_true(step.command().contains("--observed"))
    assert_false(step.command().contains("--inputs"))
  }
  assert_true(stateful_record_steps[0].reason().contains("不支持输入集"))
  let http_steps = @model.plan_next_steps(
    unit="h",
    verdict="pass",
    not_proven=gaps,
    fuzz=@model.FuzzSummary::new(true, 4, 0, target="native"),
    port_declared=true,
    dir="d",
    kind=@model.RecordingHttp,
  )
  let http_record_steps = http_steps.filter(s => s.id() != "confirm-gate")
  assert_true(http_record_steps.length() > 0)
  for step in http_record_steps {
    assert_true(step.command().contains("--http-proxy"))
    assert_false(step.command().contains("--inputs"))
  }
  let call_steps = @model.plan_next_steps(
    unit="c",
    verdict="pass",
    not_proven=gaps,
    fuzz=@model.FuzzSummary::new(true, 2, 0, target="js"),
    port_declared=true,
    dir="d",
  )
  let call_record_steps = call_steps.filter(s => s.id() != "confirm-gate")
  assert_true(call_record_steps.length() > 0)
  for step in call_record_steps {
    assert_true(step.command().contains("--inputs"))
  }
  // recording_kind_of：call / stateful / http
  let header =
    #|{"t":"header","schema":"moonbit-anything/recording@1","unit":"u","target":"js","entry":{},"pins":{"clock":"2026-01-01T00:00:00Z"}}
  let stateful_rec = header +
    "\n" +
    "{\"t\":\"ctor\",\"id\":\"c0001\",\"input\":{\"class\":\"T\"},\"expect\":{\"ok\":true,\"handle\":\"h1\"}}\n"
  let http_rec = header +
    "\n" +
    "{\"t\":\"http\",\"id\":\"c0001\",\"input\":{\"method\":\"GET\",\"url\":\"http://127.0.0.1:$PORT/x\"},\"expect\":{\"status\":200}}\n"
  let call_rec = header +
    "\n" +
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{\"argv\":[]},\"expect\":{\"exit\":0}}\n"
  assert_eq(
    @model.recording_kind_of(stateful_rec) catch {
      _ => "?"
    },
    "stateful",
  )
  assert_eq(@model.recording_kind_of(http_rec) catch { _ => "?" }, "http")
  assert_eq(@model.recording_kind_of(call_rec) catch { _ => "?" }, "call")
}

///|
/// W111 / CS-116：next --strict 时，比较/探测类建议命令带 --strict，record 补录命令不带。
test "W111 / CS-116 plan_next_steps strict 透传（diff/gate/fuzz/reduce 带 --strict；record 不带）" {
  let gaps : Array[String] = [
    "错误分支：无法计算（录制未标注错误类型）", "未覆盖输入维度：argv、stdin、env",
    "未校验观测面：files、stderr、exit、stdout", "新输入探测：未做",
    "端口构建/测试：未执行（未声明端口包；--port <dir> 或 manifest.port 可声明）",
  ]
  let steps = @model.plan_next_steps(
    unit="u",
    verdict="fail",
    not_proven=gaps,
    fuzz=@model.FuzzSummary::none(),
    port_declared=false,
    dir="d",
    strict=true,
  )
  assert_true(steps.length() > 0)
  for step in steps {
    if step.command().contains("moonbit-anything record ") {
      assert_false(step.command().contains("--strict"))
    } else {
      assert_true(step.command().contains("--strict"))
    }
  }
  // 非 strict 时全部不带 --strict
  let loose = @model.plan_next_steps(
    unit="u",
    verdict="fail",
    not_proven=gaps,
    fuzz=@model.FuzzSummary::none(),
    port_declared=false,
    dir="d",
  )
  for step in loose {
    assert_false(step.command().contains("--strict"))
  }
  // confirm-gate / reduce-divergence 同样遵循
  let gate_steps = @model.plan_next_steps(
    unit="u",
    verdict="pass",
    not_proven=["新输入探测：已运行 4 条，无不一致"],
    fuzz=@model.FuzzSummary::new(true, 4, 0, target="js"),
    port_declared=true,
    dir="d",
    strict=true,
  )
  assert_eq(gate_steps.map(s => s.id()), ["confirm-gate"])
  assert_true(gate_steps[0].command().contains("--strict"))
  let reduce_steps = @model.plan_next_steps(
    unit="u",
    verdict="fail",
    not_proven=["新输入探测：已运行 4 条，发现 2 处不一致"],
    fuzz=@model.FuzzSummary::new(true, 4, 2, target="native"),
    port_declared=true,
    dir="d",
    strict=true,
  )
  assert_eq(reduce_steps.map(s => s.id()), ["review-diff", "reduce-divergence"])
  assert_true(reduce_steps[0].command().contains("--strict"))
  assert_true(reduce_steps[1].command().contains("--strict"))
}

///|
/// W112 / CS-117：next 显式传 --float-tolerance 时，比较/探测类建议命令透传该值；record 补录命令不带。
test "W112 / CS-117 plan_next_steps float-tolerance 透传（diff/gate/fuzz/reduce 带；record 不带）" {
  let gaps : Array[String] = [
    "错误分支：无法计算（录制未标注错误类型）", "未覆盖输入维度：argv、stdin、env",
    "未校验观测面：files、stderr、exit、stdout", "新输入探测：未做",
    "端口构建/测试：未执行（未声明端口包；--port <dir> 或 manifest.port 可声明）",
  ]
  let steps = @model.plan_next_steps(
    unit="u",
    verdict="fail",
    not_proven=gaps,
    fuzz=@model.FuzzSummary::none(),
    port_declared=false,
    dir="d",
    float_tolerance="0.5",
    strict=true,
  )
  assert_true(steps.length() > 0)
  for step in steps {
    if step.command().contains("moonbit-anything record ") {
      assert_false(step.command().contains("--float-tolerance"))
    } else {
      assert_true(step.command().contains("--float-tolerance 0.5"))
      assert_true(step.command().contains("--strict"))
    }
  }
  // 未提供容差时全部不带；纯空白也不带
  let loose = @model.plan_next_steps(
    unit="u",
    verdict="fail",
    not_proven=gaps,
    fuzz=@model.FuzzSummary::none(),
    port_declared=false,
    dir="d",
  )
  for step in loose {
    assert_false(step.command().contains("--float-tolerance"))
  }
  let blank = @model.plan_next_steps(
    unit="u",
    verdict="pass",
    not_proven=["新输入探测：已运行 4 条，无不一致"],
    fuzz=@model.FuzzSummary::new(true, 4, 0, target="js"),
    port_declared=true,
    dir="d",
    float_tolerance="   ",
  )
  assert_eq(blank.map(s => s.id()), ["confirm-gate"])
  assert_false(blank[0].command().contains("--float-tolerance"))
  // confirm-gate / reduce-divergence 带值（去首尾空白）
  let gate_steps = @model.plan_next_steps(
    unit="u",
    verdict="pass",
    not_proven=["新输入探测：已运行 4 条，无不一致"],
    fuzz=@model.FuzzSummary::new(true, 4, 0, target="js"),
    port_declared=true,
    dir="d",
    float_tolerance=" 0.01 ",
  )
  assert_true(gate_steps[0].command().contains("--float-tolerance 0.01"))
  let reduce_steps = @model.plan_next_steps(
    unit="u",
    verdict="fail",
    not_proven=["新输入探测：已运行 4 条，发现 2 处不一致"],
    fuzz=@model.FuzzSummary::new(true, 4, 2, target="native"),
    port_declared=true,
    dir="d",
    float_tolerance="0.01",
  )
  assert_eq(reduce_steps.map(s => s.id()), ["review-diff", "reduce-divergence"])
  assert_true(reduce_steps[0].command().contains("--float-tolerance 0.01"))
  assert_true(reduce_steps[1].command().contains("--float-tolerance 0.01"))
}

///|
/// W125 / CS-130：next 显式传 --port 时，gate 建议命令（declare-port/confirm-gate）带实际值；
/// 未提供或空白时保持旧行为（confirm-gate 不带 --port，declare-port 用占位符）。
test "W125 / CS-130 plan_next_steps port 透传（--port 写入 gate 建议）" {
  let gate_steps = @model.plan_next_steps(
    unit="u",
    verdict="pass",
    not_proven=["新输入探测：已运行 4 条，无不一致"],
    fuzz=@model.FuzzSummary::new(true, 4, 0, target="js"),
    port_declared=true,
    dir="d",
    port=" examples/hello/port ",
  )
  assert_eq(gate_steps.map(s => s.id()), ["confirm-gate"])
  assert_true(gate_steps[0].command().contains("--port examples/hello/port"))
  assert_false(gate_steps[0].command().contains("<port-dir>"))
  // 未提供 --port：confirm-gate 不带 --port；declare-port 保留占位符
  let no_port = @model.plan_next_steps(
    unit="u",
    verdict="pass",
    not_proven=["新输入探测：已运行 4 条，无不一致"],
    fuzz=@model.FuzzSummary::new(true, 4, 0, target="js"),
    port_declared=true,
    dir="d",
  )
  assert_eq(no_port.map(s => s.id()), ["confirm-gate"])
  assert_false(no_port[0].command().contains("--port"))
  let declare_steps = @model.plan_next_steps(
    unit="u",
    verdict="pass",
    not_proven=[],
    fuzz=@model.FuzzSummary::new(true, 4, 0, target="js"),
    port_declared=false,
    dir="d",
  )
  assert_eq(declare_steps.map(s => s.id()), ["declare-port"])
  assert_true(declare_steps[0].command().contains("--port <port-dir>"))
  // 与 target/strict/float-tolerance 同时生效
  let combined = @model.plan_next_steps(
    unit="u",
    verdict="pass",
    not_proven=["新输入探测：已运行 4 条，无不一致"],
    fuzz=@model.FuzzSummary::new(true, 4, 0, target="native"),
    port_declared=true,
    dir="d",
    target="native",
    strict=true,
    float_tolerance="0.5",
    port="d/port",
  )
  let cmd = combined[0].command()
  assert_true(cmd.contains("--port d/port"))
  assert_true(cmd.contains("--target native"))
  assert_true(cmd.contains("--strict"))
  assert_true(cmd.contains("--float-tolerance 0.5"))
  // declare-port 在显式 --port 时给出实际路径而非占位符
  let declare_with_port = @model.plan_next_steps(
    unit="u",
    verdict="pass",
    not_proven=[],
    fuzz=@model.FuzzSummary::new(true, 4, 0, target="js"),
    port_declared=false,
    dir="d",
    port="d/port",
  )
  assert_eq(declare_with_port.map(s => s.id()), ["declare-port"])
  assert_true(declare_with_port[0].command().contains("--port d/port"))
  assert_false(declare_with_port[0].command().contains("<port-dir>"))
  // 纯空白 --port 视为未提供
  let blank = @model.plan_next_steps(
    unit="u",
    verdict="pass",
    not_proven=["新输入探测：已运行 4 条，无不一致"],
    fuzz=@model.FuzzSummary::new(true, 4, 0, target="js"),
    port_declared=true,
    dir="d",
    port="   ",
  )
  assert_false(blank[0].command().contains("--port"))
}

///|
/// W134 / CS-139：缺少 contract.json 时 next 给出 sign-contract 建议（命令不带 target/strict/tolerance）。
test "W134 / CS-139 plan_next_steps sign-contract：未签名时给出 contract --write 建议" {
  let signed = @model.plan_next_steps(
    unit="u",
    verdict="pass",
    not_proven=["新输入探测：已运行 4 条，无不一致"],
    fuzz=@model.FuzzSummary::new(true, 4, 0, target="js"),
    port_declared=true,
    dir="d",
  )
  assert_eq(signed.map(s => s.id()), ["confirm-gate"])
  let unsigned = @model.plan_next_steps(
    unit="u",
    verdict="pass",
    not_proven=["新输入探测：已运行 4 条，无不一致"],
    fuzz=@model.FuzzSummary::new(true, 4, 0, target="js"),
    port_declared=true,
    dir="d",
    contract_signed=false,
  )
  assert_eq(unsigned.map(s => s.id()), ["sign-contract"])
  assert_eq(
    unsigned[0].command(),
    "moonbit-anything contract u --dir d --write",
  )
  let both = @model.plan_next_steps(
    unit="u",
    verdict="pass",
    not_proven=["新输入探测：已运行 4 条，无不一致"],
    fuzz=@model.FuzzSummary::new(true, 4, 0, target="native"),
    port_declared=true,
    dir="d",
    target="native",
    strict=true,
    float_tolerance="0.5",
    port="d/port",
    contract_signed=false,
  )
  assert_eq(both.map(s => s.id()), ["sign-contract"])
  assert_eq(both[0].command(), "moonbit-anything contract u --dir d --write")
}

///|
/// W138 / CS-143：next 接受 known-diffs 豁免时，diff/gate 建议带 --accept-known-diffs N（其余建议不带）。
test "W138 / CS-143 plan_next_steps accepted-known-diffs 透传" {
  let gaps : Array[String] = [
    "错误分支：无法计算（录制未标注错误类型）", "新输入探测：未做",
    "端口构建/测试：未执行（未声明端口包；--port <dir> 或 manifest.port 可声明）",
  ]
  let steps = @model.plan_next_steps(
    unit="u",
    verdict="fail",
    not_proven=gaps,
    fuzz=@model.FuzzSummary::none(),
    port_declared=false,
    dir="d",
    accepted_known_diffs=2,
  )
  let diff_step = steps.filter(s => s.id() == "review-diff")[0]
  assert_true(diff_step.command().contains(" --accept-known-diffs 2"))
  let gate_step = steps.filter(s => s.id() == "declare-port")[0]
  assert_true(gate_step.command().contains(" --accept-known-diffs 2"))
  for step in steps {
    if step.id() == "run-fuzz" ||
      step.id() == "record-error-branches" ||
      step.id() == "cover-dimensions" ||
      step.id() == "cover-surfaces" {
      assert_false(step.command().contains("--accept-known-diffs"))
    }
  }
  // confirm-gate 同样带；0 / None 不带
  let passed = @model.plan_next_steps(
    unit="u",
    verdict="pass",
    not_proven=["新输入探测：已运行 4 条，无不一致"],
    fuzz=@model.FuzzSummary::new(true, 4, 0, target="js"),
    port_declared=true,
    dir="d",
    accepted_known_diffs=1,
  )
  assert_eq(passed.map(s => s.id()), ["confirm-gate"])
  assert_true(passed[0].command().contains(" --accept-known-diffs 1"))
  let zero = @model.plan_next_steps(
    unit="u",
    verdict="pass",
    not_proven=["新输入探测：已运行 4 条，无不一致"],
    fuzz=@model.FuzzSummary::new(true, 4, 0, target="js"),
    port_declared=true,
    dir="d",
    accepted_known_diffs=0,
  )
  assert_false(zero[0].command().contains("--accept-known-diffs"))
  // fix-error 的 diff --json 命令同样带（顺序在 --json 之前）
  let errored = @model.plan_next_steps(
    unit="u",
    verdict="error",
    not_proven=[],
    fuzz=@model.FuzzSummary::none(),
    port_declared=true,
    dir="d",
    accepted_known_diffs=3,
  )
  assert_true(errored[0].command().contains("--accept-known-diffs 3 --json"))
}

///|
test "W190 / CS-196 plan_next_steps 在存在未证明义务时给出 close-obligations" {
  let with_gaps = @model.plan_next_steps(
    unit="demo",
    verdict="pass",
    not_proven=[],
    fuzz=@model.FuzzSummary::new(true, 2, 0, target="js"),
    port_declared=true,
    dir="units/demo",
    kind=@model.RecordingKind::RecordingCall,
    target="js",
    strict=false,
    contract_signed=true,
    unproven_obligations=3,
  )
  let mut found = false
  for step in with_gaps {
    if step.id() == "close-obligations" {
      found = true
      assert_true(step.reason().contains("3 条未证明"))
      assert_true(step.command().contains("moonbit-anything obligations demo"))
      assert_true(step.command().contains("--json"))
    }
  }
  assert_true(found)
  let without_gaps = @model.plan_next_steps(
    unit="demo",
    verdict="pass",
    not_proven=[],
    fuzz=@model.FuzzSummary::new(true, 2, 0, target="js"),
    port_declared=true,
    dir="units/demo",
    kind=@model.RecordingKind::RecordingCall,
    target="js",
    strict=false,
    contract_signed=true,
    unproven_obligations=0,
  )
  assert_eq(without_gaps.length(), 1)
  assert_eq(without_gaps[0].id(), "confirm-gate")
}
