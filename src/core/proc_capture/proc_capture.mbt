///|
/// proc-capture（组件 C4）：采集一个外部进程的 stdout/stderr/exit。
/// 规则来源：docs/06-ecosystem/component-extraction.md C4 + docs/03-spec/recording-format.md
/// RF-14（二进制走 `{"b64": "..."}`）、RF-15 / DR-07（超限截断并记录原始字节数）。
/// 纯函数部分与 native 执行部分分开，可脱离 CLI 独立使用。

///|
/// 一个被捕获的输出流：合法 UTF-8 存文本；否则存 base64（RF-14）。
pub(all) enum CapturedStream {
  StreamText(String)
  StreamBinary(String)
}

///|
pub fn CapturedStream::to_json(self : CapturedStream) -> Json {
  match self {
    StreamText(text) => Json::string(text)
    StreamBinary(b64) => {
      let obj : Map[String, Json] = Map([])
      obj["b64"] = Json::string(b64)
      Json::object(obj)
    }
  }
}

///|
/// 单个输出流 + 截断信息。`truncated_bytes`：0 表示未截断；>0 表示原始总字节数（DR-07）。
pub struct CapturedStreamInfo(CapturedStream, Int32)

///|
pub fn CapturedStreamInfo::stream(self : CapturedStreamInfo) -> CapturedStream {
  self.0
}

///|
pub fn CapturedStreamInfo::truncated_bytes(self : CapturedStreamInfo) -> Int32 {
  self.1
}

///|
pub fn CapturedStreamInfo::to_json(self : CapturedStreamInfo) -> Json {
  self.0.to_json()
}

///|
/// 展示/日志用文本：文本流原样返回；二进制流做 lossy 解码（不用于录制比对）。
pub fn CapturedStreamInfo::text_lossy(self : CapturedStreamInfo) -> String {
  match self.0 {
    StreamText(text) => text
    StreamBinary(b64) => {
      let bytes = @base64.decode(b64) catch { _ => return "" }
      @utf8.decode_lossy(bytes)
    }
  }
}

///|
fn decode_utf8_or_none(bytes : BytesView) -> String? {
  let text = @utf8.decode(bytes) catch { _ => return None }
  Some(text)
}

///|
/// 纯函数（RF-14/RF-15）：把原始输出字节转成 `CapturedStreamInfo`。
/// - 超过 `limit_bytes` 截断并记录原始总字节数；
/// - 截断落在多字节 UTF-8 码点中间时最多回退 3 字节（不产生替换字符）；
/// - 非法 UTF-8 存 base64；含 `\0` 的合法 UTF-8 仍走文本（JSON 转义可逐字节还原）。
pub fn captured_stream_info(
  raw : Bytes,
  limit_bytes : Int32,
) -> CapturedStreamInfo {
  let total = raw.length()
  let limit = if limit_bytes < 0 {
    0
  } else if limit_bytes < total {
    limit_bytes
  } else {
    total
  }
  let truncated = total > limit
  let truncated_bytes = if truncated { total } else { 0 }
  let head = raw.clamped_view(end=limit)
  match decode_utf8_or_none(head) {
    Some(text) => CapturedStreamInfo(StreamText(text), truncated_bytes)
    None => {
      if truncated {
        let mut back = 1
        while back <= 3 && back <= limit {
          match decode_utf8_or_none(raw.clamped_view(end=limit - back)) {
            Some(text) =>
              return CapturedStreamInfo(StreamText(text), truncated_bytes)
            None => ()
          }
          back = back + 1
        }
      }
      CapturedStreamInfo(StreamBinary(@base64.encode(head)), truncated_bytes)
    }
  }
}

///|
/// 一次成功捕获的进程结果：exit 码 + 两个流。
pub struct CapturedProcess(Int32, CapturedStreamInfo, CapturedStreamInfo)

///|
pub fn CapturedProcess::exit_code(self : CapturedProcess) -> Int32 {
  self.0
}

///|
pub fn CapturedProcess::stdout(self : CapturedProcess) -> CapturedStreamInfo {
  self.1
}

///|
pub fn CapturedProcess::stderr(self : CapturedProcess) -> CapturedStreamInfo {
  self.2
}

///|
pub(all) enum CaptureOutcome {
  CaptureCompleted(CapturedProcess)
  CaptureTimedOut
  CaptureSpawnFailed(String)
}

///|
/// 最小必要环境变量（DR-12）：PATH + Windows 下 Node 初始化需要的 SystemRoot/WINDIR。
#cfg(target="native")
fn proc_capture_env(
  extra_env : Map[String, String],
  inherit_env : Bool,
) -> Map[String, String] {
  let env : Map[String, String] = Map([])
  if !inherit_env {
    for key in ["PATH", "SystemRoot", "SYSTEMROOT", "WINDIR"] {
      match @env.get_env_var(key) {
        Some(value) => env[key] = value
        None => ()
      }
    }
  }
  for entry in extra_env {
    env[entry.0] = entry.1
  }
  env
}

///|
/// 最小必要环境变量（DR-12）+ 额外项；供需要自己 spawn 的调用方（如 stateful 回放）复用。
#cfg(target="native")
pub fn minimal_env(
  extra_env~ : Map[String, String] = Map([]),
) -> Map[String, String] {
  proc_capture_env(extra_env, false)
}

///|
/// 运行一次子进程并捕获输出（native）。
/// 参数：`stdin_text` 为空时接 `Empty`；非空走临时文件（执行完清理）。
/// `inherit_env=false` 时只带最小必要变量（DR-12）+ `extra_env`。
/// 超时 → `CaptureTimedOut`；启动失败 → `CaptureSpawnFailed(detail)`。
#cfg(target="native")
pub async fn run(
  program : String,
  args : Array[String],
  stdin_text~ : String = "",
  cwd~ : String = ".",
  extra_env~ : Map[String, String] = Map([]),
  inherit_env~ : Bool = false,
  timeout_ms~ : Int32 = 30000,
  limit_bytes~ : Int32 = 1048576,
) -> CaptureOutcome {
  let mut tmp_dir : String? = None
  let stdin_input : @process.ProcessInput = if stdin_text.is_empty() {
    @process.Empty
  } else {
    let dir = @fs.tmpdir(prefix="proc-capture-") catch {
      _ => return CaptureSpawnFailed("无法创建 stdin 临时目录")
    }
    let path = dir + "/stdin.txt"
    @fs.write_text(path, stdin_text) catch {
      _ => {
        // W43：写 stdin 失败也必须清理刚创建的临时目录（避免泄漏）
        @fs.remove(dir, recursive=true, allow_missing=true) catch {
          _ => ()
        }
        return CaptureSpawnFailed("无法写入 stdin 临时文件")
      }
    }
    tmp_dir = Some(dir)
    @process.FromFile(path)
  }
  let env = proc_capture_env(extra_env, inherit_env)
  let outcome = @async.with_timeout_opt(timeout_ms, async fn() {
    let result = @process.run(
      program,
      args,
      extra_env=env,
      inherit_env~,
      stdin=stdin_input,
      stdout=@process.Collect,
      stderr=@process.Collect,
      cwd~,
    ) catch {
      err => return CaptureSpawnFailed(@debug.to_string(err))
    }
    CaptureCompleted(
      CapturedProcess(
        result.exit_code,
        captured_stream_info(result.stdout_binary(), limit_bytes),
        captured_stream_info(result.stderr_binary(), limit_bytes),
      ),
    )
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
    None => CaptureTimedOut
  }
}

///|
/// js 后端：proc-capture 只支持 native（ADR-0004）。
#cfg(target="js")
pub async fn run(
  program : String,
  args : Array[String],
  stdin_text~ : String = "",
  cwd~ : String = ".",
  extra_env~ : Map[String, String] = Map([]),
  inherit_env~ : Bool = false,
  timeout_ms~ : Int32 = 30000,
  limit_bytes~ : Int32 = 1048576,
) -> CaptureOutcome {
  ignore(program)
  ignore(args)
  ignore(stdin_text)
  ignore(cwd)
  ignore(extra_env)
  ignore(inherit_env)
  ignore(timeout_ms)
  ignore(limit_bytes)
  @async.sleep(0)
  // 不可达分支：为共享枚举在 js 目标上提供构造占位（避免 unused_constructor）
  let sample = CapturedProcess(
    0,
    CapturedStreamInfo(StreamBinary(""), 0),
    CapturedStreamInfo(StreamText(""), 0),
  )
  if sample.exit_code() > 1000000 {
    return CaptureCompleted(sample)
  }
  if sample.exit_code() < 0 {
    return CaptureTimedOut
  }
  CaptureSpawnFailed("proc-capture 仅支持 native 后端（ADR-0004）")
}
