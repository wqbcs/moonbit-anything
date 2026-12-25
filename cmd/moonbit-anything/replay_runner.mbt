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
#cfg(target="native")
async fn run_one_shot(
  program : String,
  args : Array[String],
  call : @model.ReplayCall,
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
  for entry in call.env() {
    env[entry.0] = entry.1
  }
  let stdin_text = call.stdin_text()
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
      cwd=call.cwd(),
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
async fn replay_to_observed_native(
  recording_text : String,
  entry : String,
  timeout_ms : Int32,
) -> Array[String] raise @model.EngineError {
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
