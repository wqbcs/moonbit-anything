///|
/// 组件 C1（harness）：内建回放器（ADR-0010 / DR-04…DR-12 / IP-06）的共享层。
/// 脱离 CLI 的独立包：输入录制/计划文本与入口，产出 observed 行。
/// 进程捕获（超时、环境、截断、二进制 b64）复用组件 C4 `src/core/proc_capture`。
/// stateful 协议（ctor/method）在同一个端口上按 JSON 行往返（DR-20…DR-24）。

///|
#cfg(target="native")
priv enum ReplayOutcome {
  ReplayDone(@proc_capture.CapturedProcess)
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
  match
    @proc_capture.run(
      program,
      args,
      stdin_text~,
      cwd~,
      extra_env~,
      inherit_env=false,
      timeout_ms~,
    ) {
    @proc_capture.CaptureCompleted(proc) => ReplayDone(proc)
    @proc_capture.CaptureTimedOut => ReplayTimeout
    @proc_capture.CaptureSpawnFailed(detail) => ReplaySpawnFailed(detail)
  }
}

///|
#cfg(target="native")
fn push_observed_call(
  observed : Array[String],
  call : @model.ReplayCall,
  proc : @proc_capture.CapturedProcess,
  files? : Json,
) -> Unit {
  let stdout_json = proc.stdout().to_json()
  let stderr_json = proc.stderr().to_json()
  let out_total = proc.stdout().truncated_bytes()
  let err_total = proc.stderr().truncated_bytes()
  if err_total > 0 {
    observed.push(
      @model.observed_call_line_json(
        call,
        proc.exit_code(),
        stdout_json,
        stderr_json,
        truncated_stream="stderr",
        truncated_bytes=err_total,
        files?,
      ),
    )
  } else if out_total > 0 {
    observed.push(
      @model.observed_call_line_json(
        call,
        proc.exit_code(),
        stdout_json,
        stderr_json,
        truncated_stream="stdout",
        truncated_bytes=out_total,
        files?,
      ),
    )
  } else {
    observed.push(
      @model.observed_call_line_json(
        call,
        proc.exit_code(),
        stdout_json,
        stderr_json,
        files?,
      ),
    )
  }
}

///|
#cfg(target="native")
fn push_observed_plan(
  observed : Array[String],
  item : @model.PlanItem,
  proc : @proc_capture.CapturedProcess,
  files? : Json,
) -> Unit {
  let stdout_json = proc.stdout().to_json()
  let stderr_json = proc.stderr().to_json()
  let out_total = proc.stdout().truncated_bytes()
  let err_total = proc.stderr().truncated_bytes()
  if err_total > 0 {
    observed.push(
      @model.observed_plan_line_json(
        item,
        proc.exit_code(),
        stdout_json,
        stderr_json,
        truncated_stream="stderr",
        truncated_bytes=err_total,
        files?,
      ),
    )
  } else if out_total > 0 {
    observed.push(
      @model.observed_plan_line_json(
        item,
        proc.exit_code(),
        stdout_json,
        stderr_json,
        truncated_stream="stdout",
        truncated_bytes=out_total,
        files?,
      ),
    )
  } else {
    observed.push(
      @model.observed_plan_line_json(
        item,
        proc.exit_code(),
        stdout_json,
        stderr_json,
        files?,
      ),
    )
  }
}

///|
/// W94 / CS-99：把 argv 元素里的 `$HOME`/`$ROOT`/`$TMP` 占位符还原为当前环境根。
#cfg(target="native")
fn restore_argv_placeholders(
  argv : Array[String],
  roots : @model.PathRoots,
) -> Array[String] {
  let out : Array[String] = []
  for item in argv {
    out.push(@model.restore_path_placeholders(item, roots))
  }
  out
}

///|
/// W94 / CS-99：把 env 值里的占位符还原为当前环境根。
#cfg(target="native")
fn restore_env_placeholders(
  env : Map[String, String],
  roots : @model.PathRoots,
) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  for entry in env {
    out[entry.0] = @model.restore_path_placeholders(entry.1, roots)
  }
  out
}

///|
#cfg(target="native")
async fn run_one_shot(
  program : String,
  args : Array[String],
  call : @model.ReplayCall,
  timeout_ms : Int32,
  cwd? : String,
  extra_env? : Map[String, String],
  stdin_text? : String,
) -> ReplayOutcome {
  let dir = match cwd {
    Some(value) => value
    None => call.cwd()
  }
  let env = match extra_env {
    Some(value) => value
    None => call.env()
  }
  let std_in = match stdin_text {
    Some(value) => value
    None => call.stdin_text()
  }
  run_capture(program, args, std_in, dir, env, timeout_ms)
}

///|
#cfg(target="native")
fn watch_pattern_root(pattern : String) -> String {
  if pattern.has_suffix("/**") {
    return pattern[:pattern.length() - 3].to_owned()
  }
  if pattern.has_suffix("*") {
    let head = pattern[:pattern.length() - 1].to_owned()
    match head.rev_find("/") {
      Some(index) => return head[:index].to_owned()
      None => return ""
    }
  }
  ""
}

///|
/// W61 / CS-66：读取文件文本；不存在或不可读 → `None`。
#cfg(target="native")
async fn read_text_opt(path : String) -> String? noraise {
  let text = @fs.read_text(path) catch { _ => return None }
  Some(text)
}

///|
/// W61 / CS-66：分类路径（0=跳过、1=目录、2=常规文件）。
#cfg(target="native")
async fn watch_kind(path : String) -> Int32 noraise {
  let kind = @fs.kind(path) catch { _ => return 0 }
  match kind {
    Directory => 1
    Regular => 2
    _ => 0
  }
}

///|
/// W61 / CS-66：递归收集 `base/rel_root` 下的常规文件相对路径（相对 `base`）。
#cfg(target="native")
async fn walk_watch_dir(
  base : String,
  rel_root : String,
  out : Array[String],
) -> Unit noraise {
  let dir = if rel_root.is_empty() {
    base
  } else if base.is_empty() {
    rel_root
  } else {
    base + "/" + rel_root
  }
  let entries = @fs.readdir(dir) catch { _ => return }
  for name in entries {
    let rel = if rel_root.is_empty() { name } else { rel_root + "/" + name }
    let path = if base.is_empty() { rel } else { base + "/" + rel }
    let kind = watch_kind(path)
    if kind == 1 {
      walk_watch_dir(base, rel, out)
    } else if kind == 2 {
      out.push(rel)
    }
  }
}

///|
/// W61 / CS-66：按 watch_files 快照相关文件（相对路径 → 文本内容）。
/// 含 `*` 的 pattern 遍历其根后按 `watch_path_matches` 过滤；精确路径直接作为候选。
#cfg(target="native")
async fn snapshot_watch_files(
  base : String,
  patterns : Array[String],
) -> Map[String, String] noraise {
  let candidates : Array[String] = []
  for pattern in patterns {
    if pattern.has_suffix("*") {
      let root = watch_pattern_root(pattern)
      let found : Array[String] = []
      walk_watch_dir(base, root, found)
      for rel in found {
        if @model.watch_path_matches(rel, pattern) && !candidates.contains(rel) {
          candidates.push(rel)
        }
      }
    } else if !candidates.contains(pattern) {
      candidates.push(pattern)
    }
  }
  let snapshot : Map[String, String] = Map([])
  for rel in candidates {
    let path = if base.is_empty() { rel } else { base + "/" + rel }
    match read_text_opt(path) {
      Some(text) => snapshot[rel] = text
      None => ()
    }
  }
  snapshot
}

///|
/// W61 / CS-66：把快照转成 observed `files` JSON；空快照 → `None`（不写 `files` 键）。
#cfg(target="native")
fn snapshot_files_json(snapshot : Map[String, String]) -> Json? {
  if snapshot.is_empty() {
    return None
  }
  let keys : Array[String] = []
  for entry in snapshot {
    keys.push(entry.0)
  }
  keys.sort()
  let files : Map[String, Json] = Map([])
  for key in keys {
    files[key] = Json::string(snapshot[key])
  }
  Some(Json::object(files))
}

///|
/// W61 / CS-66：one-shot 回放；带 `watch_files` 时在每个 call 之后快照受监视文件，
/// 写入 observed `expect.files`（动作结束后受监视文件的内容，不依赖调用前状态）。
/// W68 / CS-73：`roots` 用于把 `input.cwd` 中的 `$HOME`/`$ROOT`/`$TMP` 还原为当前环境根。
#cfg(target="native")
pub async fn replay_to_observed_native(
  recording_text : String,
  entry : String,
  timeout_ms : Int32,
  watch_files? : Array[String],
  roots? : @model.PathRoots,
  timings? : Array[Int64],
) -> Array[String] raise @model.EngineError {
  let patterns = match watch_files {
    Some(values) => values
    None => []
  }
  if @model.recording_is_stateful(recording_text) {
    return replay_stateful_native(
      recording_text,
      entry,
      timeout_ms,
      patterns,
      timings?,
    )
  }
  if @model.recording_is_http(recording_text) {
    return replay_http_native(
      recording_text,
      entry,
      timeout_ms,
      patterns,
      timings?,
    )
  }
  let calls = @model.parse_replay_calls(recording_text)
  let capture_files = patterns.length() > 0
  let observed : Array[String] = [@model.replay_header_line(recording_text)]
  for call in calls {
    let action_started = @async.now()
    let resolved_cwd = match roots {
      Some(r) => @model.restore_path_placeholders(call.cwd(), r)
      None => call.cwd()
    }
    let resolved_argv : Array[String] = match roots {
      Some(r) => restore_argv_placeholders(call.argv(), r)
      None => call.argv()
    }
    let resolved_env : Map[String, String] = match roots {
      Some(r) => restore_env_placeholders(call.env(), r)
      None => call.env()
    }
    let resolved_stdin = match roots {
      Some(r) => @model.restore_path_placeholders(call.stdin_text(), r)
      None => call.stdin_text()
    }
    let is_js = @model.is_js_entry(entry)
    let outcome = try {
      if is_js {
        let args : Array[String] = [entry]
        for extra in resolved_argv {
          args.push(extra)
        }
        run_one_shot(
          "node",
          args,
          call,
          timeout_ms,
          cwd=resolved_cwd,
          extra_env=resolved_env,
          stdin_text=resolved_stdin,
        )
      } else {
        run_one_shot(
          entry,
          resolved_argv,
          call,
          timeout_ms,
          cwd=resolved_cwd,
          extra_env=resolved_env,
          stdin_text=resolved_stdin,
        )
      }
    } catch {
      err => ReplaySpawnFailed("回放进程异常：\{@debug.to_string(err)}")
    }
    let changed_files = if capture_files {
      snapshot_files_json(snapshot_watch_files(resolved_cwd, patterns))
    } else {
      None
    }
    match outcome {
      ReplayDone(proc) =>
        push_observed_call(observed, call, proc, files?=changed_files)
      ReplayTimeout =>
        observed.push(
          @model.observed_call_line(
            call,
            -1,
            "",
            "",
            error_code="timeout",
            files?=changed_files,
          ),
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
            files?=changed_files,
          ),
        )
    }
    // W156 / CS-161：逐动作耗时（ER-11 --trace 用；无 timings 时零成本）
    match timings {
      Some(list) => list.push(@async.now() - action_started)
      None => ()
    }
  }
  observed
}

///|
/// 非阻塞探测：读完一行响应后，若端口已经多写出下一行（已缓冲）即视为协议错位。
#cfg(target="native")
async fn stateful_has_pending(reader : @process.ReadFromProcess) -> Bool {
  let outcome = @async.with_timeout_opt(0, async fn() {
    let pending = reader.peek() catch { _ => return false }
    match pending {
      Some(_) => true
      None => false
    }
  })
  match outcome {
    Some(value) => value
    None => false
  }
}

///|
/// W77 / CS-82：stateful 回放每个动作结束后快照 `watch_files` 受监视文件并写入 observed `expect.files`；
/// 空快照不写键（基目录为 CLI 当前工作目录，stateful 端口进程继承同一 cwd）。
#cfg(target="native")
async fn push_stateful_observed(
  observed : Array[String],
  action : @model.StatefulAction,
  expect : Json,
  watch_files : Array[String],
) -> Unit noraise {
  let files = if watch_files.length() > 0 {
    snapshot_files_json(snapshot_watch_files(".", watch_files))
  } else {
    None
  }
  observed.push(@model.observed_stateful_line(action, expect, files?))
}

///|
/// stateful 回放（DR-20…DR-24）：启动一个端口进程，逐条发送 JSON 行并读回一行响应。
/// W77 / CS-82：带 `watch_files` 时每个动作的 observed `expect` 追加 `files`（快照受监视文件）。
#cfg(target="native")
async fn replay_stateful_actions_native(
  recording_text : String,
  actions : Array[@model.StatefulAction],
  entry : String,
  timeout_ms : Int32,
  watch_files : Array[String],
  timings? : Array[Int64],
) -> Array[String] raise @model.EngineError {
  let observed : Array[String] = [@model.replay_header_line(recording_text)]
  let is_js = @model.is_js_entry(entry)
  let program = if is_js { "node" } else { entry }
  let args : Array[String] = if is_js { [entry] } else { [] }
  let env = @proc_capture.minimal_env()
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
      let mut desync = false
      let mut index = 0
      while index < actions.length() {
        let action_started = @async.now()
        let action = actions[index]
        if stopped {
          push_stateful_observed(
            observed,
            action,
            @model.stateful_error_expect("not-executed"),
            watch_files,
          )
          match timings {
            Some(list) => list.push(@async.now() - action_started)
            None => ()
          }
          index = index + 1
          continue
        }
        if desync {
          push_stateful_observed(
            observed,
            action,
            @model.stateful_error_expect("protocol-desync"),
            watch_files,
          )
          match timings {
            Some(list) => list.push(@async.now() - action_started)
            None => ()
          }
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
            push_stateful_observed(
              observed,
              action,
              @model.stateful_error_expect("timeout"),
              watch_files,
            )
            stopped = true
          }
          Some(inner) =>
            match inner {
              Some(line) => {
                if stateful_has_pending(reader) {
                  desync = true
                }
                match @model.parse_response_json(line) {
                  Some(value) =>
                    push_stateful_observed(observed, action, value, watch_files)
                  None =>
                    push_stateful_observed(
                      observed,
                      action,
                      @model.stateful_error_expect("bad-response", detail=line),
                      watch_files,
                    )
                }
              }
              None =>
                push_stateful_observed(
                  observed,
                  action,
                  @model.stateful_err_expect("port-exited"),
                  watch_files,
                )
            }
        }
        match timings {
          Some(list) => list.push(@async.now() - action_started)
          None => ()
        }
        index = index + 1
      }
      writer.close()
      reader.close()
      proc.cancel()
      // W45：cancel 后等待最多 2s（防止端口不退出导致 CLI 无限挂起）
      ignore(
        @async.with_timeout_opt(2000, async fn() {
          ignore(proc.wait() catch { _ => 0 })
        }),
      )
    } catch {
      err => spawn_failed.push(@debug.to_string(err))
    }
  }) catch {
    err => spawn_failed.push(@debug.to_string(err))
  }
  if spawn_failed.length() > 0 {
    // spawn 失败：每个动作记 spawn-failed（旧 driver 行为），不伪造响应
    let detail = spawn_failed[0]
    for action in actions {
      push_stateful_observed(
        observed,
        action,
        @model.stateful_error_expect("spawn-failed", detail~),
        watch_files,
      )
    }
    match timings {
      Some(list) => {
        let mut zero_index = 0
        while zero_index < actions.length() {
          list.push(0)
          zero_index += 1
        }
      }
      None => ()
    }
  }
  observed
}

///|
/// 录制驱动的 stateful 回放（DR-20…DR-24）：动作来自录制里的 `ctor`/`method`。
#cfg(target="native")
async fn replay_stateful_native(
  recording_text : String,
  entry : String,
  timeout_ms : Int32,
  watch_files : Array[String],
  timings? : Array[Int64],
) -> Array[String] raise @model.EngineError {
  replay_stateful_actions_native(
    recording_text,
    @model.parse_stateful_actions(recording_text),
    entry,
    timeout_ms,
    watch_files,
    timings?,
  )
}

///|
/// 计划驱动的 stateful 回放（DR-32 / RF-48）：动作来自 `kind=stateful` 计划项。
#cfg(target="native")
async fn replay_stateful_plan_native(
  recording_text : String,
  plan_text : String,
  entry : String,
  timeout_ms : Int32,
  watch_files : Array[String],
) -> Array[String] raise @model.EngineError {
  replay_stateful_actions_native(
    recording_text,
    @model.parse_stateful_plan_actions(plan_text),
    entry,
    timeout_ms,
    watch_files,
  )
}

///|
/// `--plan` 模式（DR-16…DR-19）：逐条执行 input-set，header 取自录制（DR-17）。
/// W61 / CS-66：带 `watch_files` 时每个 one-shot 项之后快照受监视文件写入 `expect.files`。
/// W68 / CS-73：`roots` 用于把计划项 `cwd` 中的占位符还原为当前环境根。
#cfg(target="native")
pub async fn replay_plan_native(
  recording_text : String,
  plan_text : String,
  entry : String,
  timeout_ms : Int32,
  watch_files? : Array[String],
  roots? : @model.PathRoots,
) -> Array[String] raise @model.EngineError {
  let patterns = match watch_files {
    Some(values) => values
    None => []
  }
  if @model.plan_is_stateful(plan_text) {
    return replay_stateful_plan_native(
      recording_text, plan_text, entry, timeout_ms, patterns,
    )
  }
  if @model.plan_is_http(plan_text) {
    return replay_http_plan_native(
      recording_text, plan_text, entry, timeout_ms, patterns,
    )
  }
  let items = @model.parse_plan_items(plan_text)
  let observed : Array[String] = [@model.replay_header_line(recording_text)]
  let is_js = @model.is_js_entry(entry)
  let program = if is_js { "node" } else { entry }
  let capture_files = patterns.length() > 0
  for item in items {
    let resolved_cwd = match roots {
      Some(r) => @model.restore_path_placeholders(item.cwd(), r)
      None => item.cwd()
    }
    let resolved_argv : Array[String] = match roots {
      Some(r) => restore_argv_placeholders(item.argv(), r)
      None => item.argv()
    }
    let resolved_env : Map[String, String] = match roots {
      Some(r) => restore_env_placeholders(item.env(), r)
      None => item.env()
    }
    let resolved_stdin = match roots {
      Some(r) => @model.restore_path_placeholders(item.stdin_text(), r)
      None => item.stdin_text()
    }
    let args : Array[String] = if is_js { [entry] } else { [] }
    for extra in resolved_argv {
      args.push(extra)
    }
    let outcome = run_capture(
      program, args, resolved_stdin, resolved_cwd, resolved_env, timeout_ms,
    ) catch {
      err => ReplaySpawnFailed("回放进程异常：\{@debug.to_string(err)}")
    }
    let changed_files = if capture_files {
      snapshot_files_json(snapshot_watch_files(resolved_cwd, patterns))
    } else {
      None
    }
    match outcome {
      ReplayDone(proc) =>
        push_observed_plan(observed, item, proc, files?=changed_files)
      ReplayTimeout =>
        observed.push(
          @model.observed_plan_line(
            item,
            -1,
            "",
            "",
            error_code="timeout",
            files?=changed_files,
          ),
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
            files?=changed_files,
          ),
        )
    }
  }
  observed
}

///|
/// DR-13：先写 `.tmp` 再重命名，失败不留半成品（`replay` 命令用）。
#cfg(target="native")
pub async fn write_replay_output(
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

///|
/// DR-28：HTTP 回放的单次请求结果。
#cfg(target="native")
priv enum HttpAttempt {
  HttpAttemptDone(Int32, Array[(String, String)], Bytes)
  HttpAttemptFailed(String)
}

///|
#cfg(target="native")
fn http_request_method(verb : String) -> @http.RequestMethod {
  match verb.to_upper() {
    "GET" => @http.RequestMethod::Get
    "POST" => @http.RequestMethod::Post
    "PUT" => @http.RequestMethod::Put
    "DELETE" => @http.RequestMethod::Delete
    "PATCH" => @http.RequestMethod::Patch
    "HEAD" => @http.RequestMethod::Head
    "OPTIONS" => @http.RequestMethod::Options
    other => @http.RequestMethod::Extension(other)
  }
}

///|
/// DR-27：取一个空闲的 loopback 端口（绑定 127.0.0.1:0 读取端口后立即释放）。
#cfg(target="native")
async fn http_free_port() -> UInt16? noraise {
  let addr = @socket.Addr::parse("127.0.0.1:0") catch { _ => return None }
  let server = @socket.TcpServer(addr) catch { _ => return None }
  let port = server.local_addr().port
  server.close()
  Some(port)
}

///|
/// DR-27：探测端口是否已开始接受 TCP 连接（单次上限 500ms）。
#cfg(target="native")
async fn http_tcp_ready(port : UInt16) -> Bool noraise {
  let addr = @socket.Addr::parse("127.0.0.1:\{port}") catch {
    _ => return false
  }
  let outcome = @async.with_timeout_opt(500, async fn() {
    let tcp = @socket.Tcp::connect(addr) catch { _ => return false }
    tcp.close()
    true
  }) catch {
    _ => None
  }
  match outcome {
    Some(flag) => flag
    None => false
  }
}

///|
/// DR-27：等待端口就绪。返回 0=ready、1=port-exited、2=ready-timeout。
#cfg(target="native")
async fn http_wait_ready(
  proc : @process.Process,
  port : UInt16,
  timeout_ms : Int32,
) -> Int32 noraise {
  let start = @async.now()
  let mut result = 2
  let mut waiting = true
  while waiting {
    let exited = match (proc.try_wait() catch { _ => None }) {
      Some(_) => true
      None => false
    }
    if exited {
      result = 1
      waiting = false
      continue
    }
    if http_tcp_ready(port) {
      result = 0
      waiting = false
      continue
    }
    if @async.now() - start >= timeout_ms.to_int64() {
      result = 2
      waiting = false
      continue
    }
    @async.sleep(50)
  }
  result
}

///|
/// W76 / CS-81：HTTP 回放每个动作结束后快照 `watch_files` 受监视文件并写入 observed `expect.files`；
/// 空快照不写键（基目录为 CLI 当前工作目录，HTTP 端口进程继承同一 cwd）。
/// W127 / CS-132：`input_opt` 存在时写入 observed `input`（计划驱动回放保留请求）。
#cfg(target="native")
async fn push_http_observed(
  observed : Array[String],
  id : String,
  expect : Json,
  watch_files : Array[String],
  input_opt : Json?,
) -> Unit noraise {
  let files = if watch_files.length() > 0 {
    snapshot_files_json(snapshot_watch_files(".", watch_files))
  } else {
    None
  }
  observed.push(
    @model.observed_http_line_json(id, expect, input?=input_opt, files?),
  )
}

///|
/// HTTP 回放引擎（DR-26…DR-31）：以 `PORT` 环境变量启动 `--entry` 作为端口服务，按顺序重放
/// 每条 `t=http` 动作，把响应写成 observed 的 `expect{status,headers,body}`。
/// 录制驱动（`replay`/`diff --replay`）与计划驱动（`replay --plan`/`fuzz --original/--port`）共用。
/// 端口提前退出 / 就绪超时 / 不可重放 URL / 不可重放 body / 单条超时 / 请求失败都显式记入 expect，不静默跳过。
/// W76 / CS-81：带 `watch_files` 时每个动作的 observed `expect` 追加 `files`（快照受监视文件）。
#cfg(target="native")
async fn replay_http_actions_native(
  header_line : String,
  actions : Array[@model.HttpReplayAction],
  entry : String,
  timeout_ms : Int32,
  watch_files : Array[String],
  plan_inputs : Bool,
  timings? : Array[Int64],
) -> Array[String] noraise {
  let observed : Array[String] = [header_line]
  // W127 / CS-132：计划驱动（replay_http_plan_native）保留请求 input；录制驱动不加（DR-05 形状不变）
  let action_input = fn(action : @model.HttpReplayAction) -> Json? {
    if plan_inputs {
      Some(action.input_json())
    } else {
      None
    }
  }
  let is_js = @model.is_js_entry(entry)
  let program = if is_js { "node" } else { entry }
  let args : Array[String] = if is_js { [entry] } else { [] }
  let port = match http_free_port() {
    Some(value) => value
    None => {
      for action in actions {
        push_http_observed(
          observed,
          action.id(),
          @model.http_replay_error_expect(
            "spawn-failed",
            detail="无法分配本地端口",
          ),
          watch_files,
          action_input(action),
        )
      }
      match timings {
        Some(list) => {
          let mut zero_index = 0
          while zero_index < actions.length() {
            list.push(0)
            zero_index += 1
          }
        }
        None => ()
      }
      return observed
    }
  }
  let spawn_failed : Array[String] = []
  @async.with_task_group(async fn(group) {
    try {
      let extra : Map[String, String] = Map([])
      extra["PORT"] = port.to_string()
      let env = @proc_capture.minimal_env(extra_env=extra)
      let proc = @process.spawn(
        group,
        program,
        args,
        extra_env=env,
        inherit_env=false,
        stdin=@process.Empty,
        stdout=@process.Collect,
        stderr=@process.Collect,
      )
      // 端口日志独立排空：既不污染 CLI 输出，也不因管道写满死锁
      group.spawn_bg(async fn() {
        ignore(proc.stdout.read_all() catch { _ => Bytes::make(0, b'\x00') })
      })
      group.spawn_bg(async fn() {
        ignore(proc.stderr.read_all() catch { _ => Bytes::make(0, b'\x00') })
      })
      let wait_code = http_wait_ready(proc, port, timeout_ms)
      if wait_code != 0 {
        let code = if wait_code == 1 { "port-exited" } else { "ready-timeout" }
        for action in actions {
          push_http_observed(
            observed,
            action.id(),
            @model.http_replay_error_expect(code),
            watch_files,
            action_input(action),
          )
        }
        match timings {
          Some(list) => {
            let mut zero_index = 0
            while zero_index < actions.length() {
              list.push(0)
              zero_index += 1
            }
          }
          None => ()
        }
      } else {
        let mut stopped = false
        for action in actions {
          let action_started = @async.now()
          if stopped {
            push_http_observed(
              observed,
              action.id(),
              @model.http_replay_error_expect("port-exited"),
              watch_files,
              action_input(action),
            )
            match timings {
              Some(list) => list.push(@async.now() - action_started)
              None => ()
            }
            continue
          }
          let exited = match (proc.try_wait() catch { _ => None }) {
            Some(_) => true
            None => false
          }
          if exited {
            stopped = true
            push_http_observed(
              observed,
              action.id(),
              @model.http_replay_error_expect("port-exited"),
              watch_files,
              action_input(action),
            )
            match timings {
              Some(list) => list.push(@async.now() - action_started)
              None => ()
            }
            continue
          }
          let url = match @model.http_replay_url(action.request_url(), port) {
            Some(value) => value
            None => {
              push_http_observed(
                observed,
                action.id(),
                @model.http_replay_error_expect(
                  "unreplayable-url",
                  detail=action.request_url(),
                ),
                watch_files,
                action_input(action),
              )
              match timings {
                Some(list) => list.push(@async.now() - action_started)
                None => ()
              }
              continue
            }
          }
          let body = action.request_body_bytes() catch {
            err => {
              push_http_observed(
                observed,
                action.id(),
                @model.http_replay_error_expect(
                  "unreplayable-body",
                  detail=err.message(),
                ),
                watch_files,
                action_input(action),
              )
              match timings {
                Some(list) => list.push(@async.now() - action_started)
                None => ()
              }
              continue
            }
          }
          let headers : Map[@http.CaseInsensitiveString, String] = Map([])
          for pair in action.request_headers() {
            headers[@http.CaseInsensitiveString(pair.0)] = pair.1
          }
          let verb = http_request_method(action.request_method())
          let attempt = @async.with_timeout_opt(timeout_ms, async fn() {
            let client = @http.Client()
            let result = client.request_binary(
              verb,
              url,
              body,
              extra_headers=headers,
            ) catch {
              err => {
                client.close()
                return HttpAttemptFailed(@debug.to_string(err))
              }
            }
            client.close()
            let (resp, msg) = result
            let pairs : Array[(String, String)] = []
            for entry in resp.headers {
              pairs.push((entry.0.to_string(), entry.1))
            }
            HttpAttemptDone(resp.code, pairs, msg.binary())
          })
          match attempt {
            None =>
              push_http_observed(
                observed,
                action.id(),
                @model.http_replay_error_expect("timeout"),
                watch_files,
                action_input(action),
              )
            Some(HttpAttemptDone(status, resp_headers, resp_body)) =>
              push_http_observed(
                observed,
                action.id(),
                action.observed_expect(status, resp_headers, resp_body),
                watch_files,
                action_input(action),
              )
            Some(HttpAttemptFailed(detail)) =>
              push_http_observed(
                observed,
                action.id(),
                @model.http_replay_error_expect("request-failed", detail~),
                watch_files,
                action_input(action),
              )
          }
          match timings {
            Some(list) => list.push(@async.now() - action_started)
            None => ()
          }
        }
      }
      proc.cancel()
      ignore(
        @async.with_timeout_opt(2000, async fn() {
          ignore(proc.wait() catch { _ => 0 })
        }),
      )
    } catch {
      err => spawn_failed.push(@debug.to_string(err))
    }
  }) catch {
    err => spawn_failed.push(@debug.to_string(err))
  }
  if spawn_failed.length() > 0 && observed.length() == 1 {
    let detail = spawn_failed[0]
    for action in actions {
      push_http_observed(
        observed,
        action.id(),
        @model.http_replay_error_expect("spawn-failed", detail~),
        watch_files,
        action_input(action),
      )
    }
    match timings {
      Some(list) => {
        let mut zero_index = 0
        while zero_index < actions.length() {
          list.push(0)
          zero_index += 1
        }
      }
      None => ()
    }
  }
  observed
}

///|
/// 由录制驱动的 HTTP 回放（DR-26…DR-30；`replay` / `diff --replay` / `gate --replay`）。
#cfg(target="native")
async fn replay_http_native(
  recording_text : String,
  entry : String,
  timeout_ms : Int32,
  watch_files : Array[String],
  timings? : Array[Int64],
) -> Array[String] raise @model.EngineError {
  let actions = @model.parse_http_actions(recording_text)
  let header = @model.replay_header_line(recording_text)
  let mut attempt = 0
  while true {
    let observed = replay_http_actions_native(
      header,
      actions,
      entry,
      timeout_ms,
      watch_files,
      false,
      timings?,
    )
    if attempt >= 2 || !http_replay_port_exited(observed) {
      return observed
    }
    attempt += 1
  }
  abort("unreachable")
}

///|
/// 由计划驱动的 HTTP 回放（DR-31 / CS-37；`replay --plan` / `fuzz --original/--port`）。
/// 计划项必须全部 `kind=http`；混合或其它 kind → `InvalidFormat`（RF-46）。
#cfg(target="native")
async fn replay_http_plan_native(
  recording_text : String,
  plan_text : String,
  entry : String,
  timeout_ms : Int32,
  watch_files : Array[String],
) -> Array[String] raise @model.EngineError {
  let actions = @model.parse_http_plan_actions(plan_text)
  let header = @model.replay_header_line(recording_text)
  let mut attempt = 0
  while true {
    let observed = replay_http_actions_native(
      header, actions, entry, timeout_ms, watch_files, true,
    )
    if attempt >= 2 || !http_replay_port_exited(observed) {
      return observed
    }
    attempt += 1
  }
  abort("unreachable")
}

///|
/// W243 / DR-27（补）：整段 HTTP 回放是否全部失败在「端口被占用」上
/// （`http_free_port` 释放端口与端口进程 `listen` 之间的窗口，在并发测试/并发 CI 上会撞）。
/// 只对这种「端口层面」失败重试；真实业务分歧（`protocol-desync`、状态码不一致）一律不重试。
#cfg(target="native")
fn http_replay_port_exited(observed : Array[String]) -> Bool {
  if observed.length() <= 1 {
    return false
  }
  let mut index = 1
  let mut all_exited = true
  while index < observed.length() {
    if !observed[index].contains("\"error\":\"port-exited\"") {
      all_exited = false
    }
    index += 1
  }
  all_exited
}

///|
/// W147 / CS-152：成对回放（原程序 vs 端口）前快照 `watch_files` 受监视文件（相对 base → 文本）。
/// 与 `watch_restore` 配合，使后跑一侧不看到前一侧残留文件（共用 cwd 假阴性）。
#cfg(target="native")
pub async fn watch_snapshot(
  base : String,
  patterns : Array[String],
) -> Map[String, String] noraise {
  snapshot_watch_files(base, patterns)
}

///|
/// W147 / CS-152：把受监视文件恢复到快照状态：删除快照后新出现的文件（不删目录），
/// 恢复被改写/删除的已存在文件内容。快照不包含的非文本文件不处理（已知限制）。
#cfg(target="native")
pub async fn watch_restore(
  base : String,
  patterns : Array[String],
  before : Map[String, String],
) -> Unit noraise {
  if patterns.length() == 0 {
    return
  }
  let now = snapshot_watch_files(base, patterns)
  for entry in now {
    if before.get(entry.0) is None {
      let path = if base.is_empty() { entry.0 } else { base + "/" + entry.0 }
      @fs.remove(path, recursive=false, allow_missing=true) catch {
        _ => ()
      }
    }
  }
  for entry in before {
    let needs = match now.get(entry.0) {
      Some(text) => text != entry.1
      None => true
    }
    if needs {
      let path = if base.is_empty() { entry.0 } else { base + "/" + entry.0 }
      @fs.write_text(path, entry.1) catch {
        _ => ()
      }
    }
  }
}
