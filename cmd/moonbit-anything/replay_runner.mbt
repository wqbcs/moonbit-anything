///|
/// 内建回放器（ADR-0010 / DR-04…DR-12 / IP-06 第一阶段）：
/// one-shot `call` 动作逐条 spawn；js/cjs/mjs 入口经 `node` 运行，其余入口直接执行（native 端口）。
/// 1 MiB 截断由 `@model.truncate_capture` 实现（DR-07）；stateful 协议（ctor/method）仍由 driver.mjs 兼容层承担（后续阶段迁入）。
#cfg(target="native")
enum ReplayOutcome {
  ReplayDone(Int32, String, String, Int32, Int32)
  ReplayTimeout
  ReplaySpawnFailed(String)
}

///|
/// 运行一次子进程并收集 stdout/stderr/exit（DR-06/07/09/10/12）；供 one-shot 与 --plan 复用。
#cfg(target="native")
async fn run_capture(
  program : String,
  args : Array[String],
  stdin_text : String,
  cwd : String,
  extra_env : Map[String, String],
  timeout_ms : Int32,
) -> ReplayOutcome {
  let env : Map[String, String] = Map([])
  match @env.get_env_var("PATH") {
    Some(p) => env["PATH"] = p
    None => ()
  }
  // DR-12 "最小必要变量"：Windows 上 Node 初始化（CSPRNG）需要 SystemRoot/WINDIR
  for key in ["SystemRoot", "SYSTEMROOT", "WINDIR"] {
    match @env.get_env_var(key) {
      Some(value) => env[key] = value
      None => ()
    }
  }
  for entry in extra_env {
    env[entry.0] = entry.1
  }
  let mut tmp_dir : String? = None
  let stdin_input : @process.ProcessInput = if stdin_text.is_empty() {
    @process.Empty
  } else {
    let dir = @fs.tmpdir(prefix="mbt-any-replay-") catch {
      _ => return ReplaySpawnFailed("无法创建 stdin 临时目录")
    }
    let path = dir + "/stdin.txt"
    @fs.write_text(path, stdin_text) catch {
      _ => return ReplaySpawnFailed("无法写入 stdin 临时文件")
    }
    tmp_dir = Some(dir)
    @process.FromFile(path)
  }
  let outcome = @async.with_timeout_opt(timeout_ms, async fn() {
    let result = @process.run(
      program,
      args,
      extra_env=env,
      inherit_env=false,
      stdin=stdin_input,
      stdout=@process.Collect,
      stderr=@process.Collect,
      cwd~,
    )
    let stdout = result.stdout_text() catch { _ => "" }
    let stderr = result.stderr_text() catch { _ => "" }
    let (out_text, out_total) = @model.truncate_capture(stdout, 1048576)
    let (err_text, err_total) = @model.truncate_capture(stderr, 1048576)
    ReplayDone(result.exit_code, out_text, err_text, out_total, err_total)
  })
  match tmp_dir {
    Some(dir) =>
      @fs.remove(dir, recursive=true, allow_missing=true) catch {
        _ => ()
      }
    None => ()
  }
  match outcome {
    Some(value) => value
    None => ReplayTimeout
  }
}

///|
#cfg(target="native")
async fn run_one_shot(
  program : String,
  args : Array[String],
  call : @model.ReplayCall,
  timeout_ms : Int32,
) -> ReplayOutcome {
  run_capture(
    program,
    args,
    call.stdin_text(),
    call.cwd(),
    call.env(),
    timeout_ms,
  )
}

///|
#cfg(target="native")
async fn replay_to_observed_native(
  recording_text : String,
  entry : String,
  timeout_ms : Int32,
) -> Array[String] raise @model.EngineError {
  if @model.recording_is_stateful(recording_text) {
    return replay_stateful_native(recording_text, entry, timeout_ms)
  }
  let calls = @model.parse_replay_calls(recording_text)
  let observed : Array[String] = [@model.replay_header_line(recording_text)]
  for call in calls {
    let is_js = entry.has_suffix(".js") ||
      entry.has_suffix(".mjs") ||
      entry.has_suffix(".cjs")
    let outcome = try {
      if is_js {
        let args : Array[String] = [entry]
        for extra in call.argv() {
          args.push(extra)
        }
        run_one_shot("node", args, call, timeout_ms)
      } else {
        run_one_shot(entry, call.argv(), call, timeout_ms)
      }
    } catch {
      err => ReplaySpawnFailed("回放进程异常：\{err}")
    }
    match outcome {
      ReplayDone(code, stdout, stderr, out_total, err_total) =>
        if err_total > 0 {
          observed.push(
            @model.observed_call_line(
              call,
              code,
              stdout,
              stderr,
              truncated_stream="stderr",
              truncated_bytes=err_total,
            ),
          )
        } else if out_total > 0 {
          observed.push(
            @model.observed_call_line(
              call,
              code,
              stdout,
              stderr,
              truncated_stream="stdout",
              truncated_bytes=out_total,
            ),
          )
        } else {
          observed.push(@model.observed_call_line(call, code, stdout, stderr))
        }
      ReplayTimeout =>
        observed.push(
          @model.observed_call_line(call, -1, "", "", error_code="timeout"),
        )
      ReplaySpawnFailed(detail) =>
        observed.push(
          @model.observed_call_line(
            call,
            -1,
            "",
            detail,
            error_code="spawn-failed",
            detail~,
          ),
        )
    }
  }
  observed
}

///|
/// stateful 回放（DR-20…DR-24）：启动一个端口进程，逐条发送 JSON 行并读回一行响应。
#cfg(target="native")
async fn replay_stateful_native(
  recording_text : String,
  entry : String,
  timeout_ms : Int32,
) -> Array[String] raise @model.EngineError {
  let actions = @model.parse_stateful_actions(recording_text)
  let observed : Array[String] = [@model.replay_header_line(recording_text)]
  let is_js = entry.has_suffix(".js") ||
    entry.has_suffix(".mjs") ||
    entry.has_suffix(".cjs")
  let program = if is_js { "node" } else { entry }
  let args : Array[String] = if is_js { [entry] } else { [] }
  let env : Map[String, String] = Map([])
  match @env.get_env_var("PATH") {
    Some(p) => env["PATH"] = p
    None => ()
  }
  for key in ["SystemRoot", "SYSTEMROOT", "WINDIR"] {
    match @env.get_env_var(key) {
      Some(value) => env[key] = value
      None => ()
    }
  }
  let spawn_failed : Array[String] = []
  @async.with_task_group(async fn(group) {
    try {
      let (incoming, writer) = @process.write_to_process()
      let (reader, outgoing) = @process.read_from_process()
      let proc = @process.spawn(
        group,
        program,
        args,
        extra_env=env,
        inherit_env=false,
        stdin=@process.Shared(incoming),
        stdout=@process.Shared(outgoing),
        stderr=@process.Inherit,
      )
      let mut stopped = false
      let mut index = 0
      while index < actions.length() {
        let action = actions[index]
        if stopped {
          observed.push(
            @model.observed_stateful_line(
              action,
              @model.stateful_error_expect("not-executed"),
            ),
          )
          index = index + 1
          continue
        }
        let req = @model.stateful_request_line(action)
        writer.write(@utf8.encode((req + "\n").clamped_view())) catch {
          _ => ()
        }
        let response = @async.with_timeout_opt(timeout_ms, async fn() {
          reader.text.read_line() catch {
            _ => None
          }
        })
        match response {
          None => {
            observed.push(
              @model.observed_stateful_line(
                action,
                @model.stateful_error_expect("timeout"),
              ),
            )
            stopped = true
          }
          Some(inner) =>
            match inner {
              Some(line) =>
                match @model.parse_response_json(line) {
                  Some(value) =>
                    observed.push(@model.observed_stateful_line(action, value))
                  None =>
                    observed.push(
                      @model.observed_stateful_line(
                        action,
                        @model.stateful_error_expect(
                          "bad-response",
                          detail=line,
                        ),
                      ),
                    )
                }
              None =>
                observed.push(
                  @model.observed_stateful_line(
                    action,
                    @model.stateful_err_expect("port-exited"),
                  ),
                )
            }
        }
        index = index + 1
      }
      writer.close()
      reader.close()
      proc.cancel()
      ignore(proc.wait() catch { _ => 0 })
    } catch {
      err => spawn_failed.push("\{err}")
    }
  }) catch {
    err => spawn_failed.push("\{err}")
  }
  if spawn_failed.length() > 0 {
    // spawn 失败：每个动作记 spawn-failed（旧 driver 行为），不伪造响应
    let detail = spawn_failed[0]
    for action in actions {
      observed.push(
        @model.observed_stateful_line(
          action,
          @model.stateful_error_expect("spawn-failed", detail~),
        ),
      )
    }
  }
  observed
}

///|
/// `--plan` 模式（DR-16…DR-19）：逐条执行 input-set，header 取自录制（DR-17）。
#cfg(target="native")
async fn replay_plan_native(
  recording_text : String,
  plan_text : String,
  entry : String,
  timeout_ms : Int32,
) -> Array[String] raise @model.EngineError {
  let items = @model.parse_plan_items(plan_text)
  let observed : Array[String] = [@model.replay_header_line(recording_text)]
  let is_js = entry.has_suffix(".js") ||
    entry.has_suffix(".mjs") ||
    entry.has_suffix(".cjs")
  let program = if is_js { "node" } else { entry }
  for item in items {
    let args : Array[String] = if is_js { [entry] } else { [] }
    for extra in item.argv() {
      args.push(extra)
    }
    let outcome = run_capture(
      program,
      args,
      item.stdin_text(),
      item.cwd(),
      item.env(),
      timeout_ms,
    ) catch {
      err => ReplaySpawnFailed("回放进程异常：\{err}")
    }
    match outcome {
      ReplayDone(code, stdout, stderr, out_total, err_total) =>
        if err_total > 0 {
          observed.push(
            @model.observed_plan_line(
              item,
              code,
              stdout,
              stderr,
              truncated_stream="stderr",
              truncated_bytes=err_total,
            ),
          )
        } else if out_total > 0 {
          observed.push(
            @model.observed_plan_line(
              item,
              code,
              stdout,
              stderr,
              truncated_stream="stdout",
              truncated_bytes=out_total,
            ),
          )
        } else {
          observed.push(@model.observed_plan_line(item, code, stdout, stderr))
        }
      ReplayTimeout =>
        observed.push(
          @model.observed_plan_line(item, -1, "", "", error_code="timeout"),
        )
      ReplaySpawnFailed(detail) =>
        observed.push(
          @model.observed_plan_line(
            item,
            -1,
            "",
            detail,
            error_code="spawn-failed",
            detail~,
          ),
        )
    }
  }
  observed
}

///|
/// DR-13：先写 `.tmp` 再重命名，失败不留半成品（`replay` 命令用）。
#cfg(target="native")
async fn write_replay_output(
  out_path : String,
  text : String,
) -> Unit raise @model.EngineError {
  let tmp = out_path + ".tmp"
  @fs.write_text(tmp, text) catch {
    _ => raise @model.error_io("无法写入 " + tmp)
  }
  @fs.rename(tmp, out_path, replace=true) catch {
    _ => {
      @fs.remove(tmp, allow_missing=true) catch {
        _ => ()
      }
      raise @model.error_io("无法重命名 " + tmp + " -> " + out_path)
    }
  }
}
