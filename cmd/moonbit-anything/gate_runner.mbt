///|
/// gate 的 moon 阶段（IP-19 / CS-23）：在端口包目录执行 `moon build/test`（携带用户环境，如 MOON_HOME）。
/// 结果用 `MoonRun` 表达；失败原因交给调用方按 ER-15 / Toolchain 处理。
enum MoonRun {
  MoonRan(Int32, String)
  MoonError(String)
}

///|
#cfg(target="native")
async fn run_moon_command(
  port_dir : String,
  args : Array[String],
  timeout_ms : Int32,
) -> MoonRun {
  let outcome : MoonRun? = @async.with_timeout_opt(timeout_ms, async fn() {
    let result = @process.run(
      "moon",
      args,
      stdin=@process.Empty,
      stdout=@process.Collect,
      stderr=@process.Collect,
      cwd=port_dir,
    ) catch {
      err => return MoonError("moon 无法启动：" + err.to_string())
    }
    let stdout = result.stdout_text() catch { _ => "" }
    let stderr = result.stderr_text() catch { _ => "" }
    MoonRan(result.exit_code, stdout + "\n" + stderr)
  })
  match outcome {
    Some(result) => result
    None =>
      MoonError(
        "moon 命令超时（" +
        timeout_ms.to_string() +
        "ms）：moon " +
        args.join(" "),
      )
  }
}

///|
/// js 后端：经 Node `child_process.spawnSync` 执行（与 version_probe_js 同一模式）。
/// 参数用 JSON 字符串传递（避开 js FFI 的 Array 弃用告警）；
/// 返回 `"ERR:<reason>"`（启动失败/超时）或 `"OK:<exit>\n<stdout>\n<stderr>"`。
#cfg(target="js")
extern "js" fn js_run_moon(
  port_dir : String,
  args_json : String,
  timeout_ms : Int32,
) -> String =
  #|(cwd, argsJson, timeoutMs) => {
  #|  try {
  #|    const cp = globalThis.process.getBuiltinModule("child_process");
  #|    const args = JSON.parse(argsJson);
  #|    const r = cp.spawnSync("moon", args, {
  #|      cwd, encoding: "utf8", timeout: timeoutMs, maxBuffer: 16 * 1024 * 1024 });
  #|    if (r.error) return "ERR:" + (r.error.code || r.error.message || "spawn failed");
  #|    const code = typeof r.status === "number" ? r.status : -1;
  #|    return "OK:" + code + "\n" + (r.stdout || "") + "\n" + (r.stderr || "");
  #|  } catch (e) {
  #|    return "ERR:" + (e && e.message ? e.message : "spawn failed");
  #|  }
  #|}

///|
#cfg(target="js")
async fn run_moon_command(
  port_dir : String,
  args : Array[String],
  timeout_ms : Int32,
) -> MoonRun {
  @async.sleep(0)
  let args_json = Json::array(args.map(fn(arg) { Json::string(arg) })).stringify()
  let raw = js_run_moon(port_dir, args_json, timeout_ms)
  if raw.has_prefix("ERR:") {
    return MoonError("moon 无法启动：" + raw[4:].to_owned())
  }
  let body = raw[3:].to_owned()
  match body.split_once("\n") {
    Some(pair) => {
      let head = pair.0.to_owned()
      let rest = pair.1.to_owned()
      let code : Int32 = @string.parse_int(head.trim()) catch { _ => -1 }
      MoonRan(code, rest)
    }
    None => MoonError("moon 输出无法解析")
  }
}
