///|
test "CS-190 resolve_replay_options 读取录制路径与 --entry/--out" {
  let opts = @model.resolve_replay_options(
    @model.parse_args([
      "replay", "rec.jsonl", "--entry", "port.js", "--out", "obs.jsonl",
    ]),
  )
  assert_eq(opts.recording_path(), "rec.jsonl")
  assert_eq(opts.entry(), "port.js")
  assert_eq(opts.out_path(), "obs.jsonl")
  @model.validate_replay_trace(
    @model.parse_args([
      "replay", "rec.jsonl", "--entry", "p.js", "--out", "o.jsonl", "--trace",
    ]),
  )
  let (code, message) = try {
    @model.validate_replay_trace(
      @model.parse_args([
        "replay", "rec.jsonl", "--entry", "p.js", "--out", "o.jsonl", "--trace",
        "--plan", "plan.json",
      ]),
    )
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code, 2)
  assert_true(message.contains("replay --trace 仅支持录制驱动回放"))
}

///|
test "CS-190 resolve_replay_options 缺必填项 Usage 2 同消息" {
  let (code1, message1) = try {
    let _ = @model.resolve_replay_options(@model.parse_args(["replay"]))
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code1, 2)
  assert_eq(message1, "replay 需要 <recording.jsonl> 路径")
  let (code2, message2) = try {
    let _ = @model.resolve_replay_options(
      @model.parse_args(["replay", "rec.jsonl", "--out", "o.jsonl"]),
    )
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code2, 2)
  assert_eq(message2, "replay 需要 --entry <path>")
  let (code3, message3) = try {
    let _ = @model.resolve_replay_options(
      @model.parse_args(["replay", "rec.jsonl", "--entry", "p.js"]),
    )
    (0, "")
  } catch {
    err => (err.exit_code(), err.message())
  }
  assert_eq(code3, 2)
  assert_eq(message3, "replay 需要 --out <observed.jsonl>")
}
