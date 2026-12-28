///|
/// W168 / CS-173：cmd 层录制类子命令实现（`record`）。
/// 从 `main.mbt` 迁出；签名 `(parsed, path_roots)`，main 只保留分发一行
/// （约定见 extending.md §1）。

///|
/// `record <unit> --entry --observed [--inputs | --http-proxy]`：观测/捕获 → 录制/manifest/契约。
async fn cmd_record(
  parsed : @model.ParsedArgs,
  path_roots : @model.PathRoots,
) -> Unit {
  let positionals = parsed.positionals()
  if positionals.length() == 0 {
    die(2, "缺少 unit 名")
  }
  let unit = positionals[0]
  g_error_mode.unit = unit
  let record_started = @async.now()
  progress_begin("record")
  let proxy_mode = parsed.has_flag("http-proxy")
  let inputs_path_opt = parsed.flag("inputs")
  let inputs_mode = inputs_path_opt is Some(_)
  if proxy_mode && inputs_mode {
    die(2, "record 的 --http-proxy 与 --inputs 不能同时使用")
  }
  let entry_path = match parsed.flag("entry") {
    Some(path) => path
    None => die(2, "record 需要 --entry <port.js>")
  }
  let observed_path = match parsed.flag("observed") {
    Some(path) => path
    None =>
      if proxy_mode {
        die(
          2, "record --http-proxy 需要 --observed <observed.jsonl>（捕获输出路径）",
        )
      } else if inputs_mode {
        die(
          2, "record --inputs 需要 --observed <observed.jsonl>（观测输出路径）",
        )
      } else {
        die(2, "record 需要 --observed <observed.jsonl>")
      }
  }
  let dir = resolve_dir_for(parsed, unit)
  let fs = @model.default_filesystem()
  // W46：重录时保留既有 manifest 的 watch_files/port/port_target
  let existing_manifest : @model.Manifest? = if fs.exists(
      dir + "/" + @model.manifest_file(),
    ) {
    Some(load_manifest_checked(fs, dir, unit) catch { err => die_engine(err) })
  } else {
    None
  }
  let watches : Array[String] = match parsed.flag("watch-files") {
    Some(raw) => @model.parse_watch_files(raw) catch { err => die_engine(err) }
    None =>
      match existing_manifest {
        Some(m) => m.watch_files()
        None => []
      }
  }
  let port : String? = match existing_manifest {
    Some(m) => m.port()
    None => None
  }
  let port_target : String? = match existing_manifest {
    Some(m) => m.port_target()
    None => None
  }
  let created_at : String? = match existing_manifest {
    Some(m) => m.created_at()
    None => None
  }
  // W70 / CS-75：重录时保留既有 manifest 的 bridge 对象
  let bridge : Json? = match existing_manifest {
    Some(m) => m.bridge_json()
    None => None
  }
  // W71 / CS-76：重录时保留既有 manifest 的 input_source 对象
  let input_source : Json? = match existing_manifest {
    Some(m) => m.input_source_json()
    None => None
  }
  let moon_version = resolve_moon_version_now()
  let mut observed_text = ""
  let mut captured = 0
  let clock = match parsed.flag("pin-clock") {
    Some(raw) => @model.validate_pin_clock(raw) catch { err => die_engine(err) }
    None => "2026-01-01T00:00:00Z"
  }
  // W69 / CS-74：重录时未提供 --nondeterministic 则保留既有 manifest 的声明
  let nondeterministic : Array[String] = match parsed.flag("nondeterministic") {
    Some(raw) =>
      @model.parse_nondeterministic_dimensions(raw) catch {
        err => die_engine(err)
      }
    None =>
      match existing_manifest {
        Some(m) => m.nondeterministic()
        None => []
      }
  }
  if proxy_mode {
    let save_cases = parsed.has_flag("save-cases")
    let synthetic = parsed.has_flag("synthetic")
    @model.validate_save_cases(save_cases, synthetic) catch {
      err => die_engine(err)
    }
    let target = @model.resolve_proxy_target(parsed.flag("target")) catch {
      err => die_engine(err)
    }
    note_error_target(target)
    let captures = match http_proxy_capture_native(entry_path, 30000) {
      ProxyCaptureOk(list) => list
      ProxyCaptureError(message) => die_with(3, "toolchain", message)
    }
    if captures.length() == 0 {
      die(
        4, "http-proxy: 未捕获到任何 HTTP 往返（检查 --entry 是否经 HTTP_PROXY 发出请求）",
      )
    }
    captured = captures.length()
    observed_text = @model.proxy_observed_text(
      captures,
      unit~,
      target~,
      save_cases~,
      clock~,
    )
  } else if inputs_mode {
    if parsed.has_flag("save-cases") || parsed.has_flag("synthetic") {
      die(2, "--save-cases/--synthetic 仅与 --http-proxy 同用（RF-20）")
    }
    let target = @model.resolve_proxy_target(parsed.flag("target")) catch {
      err => die_engine(err)
    }
    note_error_target(target)
    let inputs_path = match inputs_path_opt {
      Some(path) => path
      None => die(2, "record --inputs 需要输入集文件")
    }
    let input_set_text = fs.read(inputs_path) catch { err => die_engine(err) }
    let plan_text = @model.input_set_to_plan_text(input_set_text, unit~) catch {
      err => die_engine_source(err, inputs_path)
    }
    // 合成 header（与输入集 unit/target 一致）供内建回放器产出 observed（CS-32）
    let header_map : Map[String, Json] = Map([])
    header_map["t"] = Json::string("header")
    header_map["schema"] = Json::string("moonbit-anything/recording@1")
    header_map["unit"] = Json::string(unit)
    header_map["target"] = Json::string(target)
    header_map["entry"] = Json::object(Map([]))
    let pins : Map[String, Json] = Map([])
    pins["clock"] = Json::string(clock)
    header_map["pins"] = Json::object(pins)
    let header_line = Json::object(header_map).stringify()
    let raw_observed = @harness.replay_plan_native(
      header_line,
      plan_text,
      entry_path,
      30000,
      watch_files=watches,
      roots=path_roots,
    ) catch {
      err => die_engine_source(err, inputs_path)
    }
    // W117 / CS-122：HTTP 计划回放的 observed 行只带 expect，录制前补齐 input
    let plan_is_http = @model.plan_is_http(plan_text) catch { _ => false }
    let observed_lines = if plan_is_http {
      @model.merge_http_plan_inputs(plan_text, raw_observed) catch {
        err => die_engine(err)
      }
    } else {
      raw_observed
    }
    if observed_lines.length() <= 1 {
      die(4, "record --inputs: 未产生任何观测")
    }
    captured = observed_lines.length() - 1
    observed_text = observed_lines.join("\n") + "\n"
  } else {
    if parsed.flag("target") is Some(_) {
      die(
        2, "record --target 仅与 --http-proxy/--inputs 同用（CS-28/CS-32）",
      )
    }
    if parsed.has_flag("save-cases") || parsed.has_flag("synthetic") {
      die(2, "--save-cases/--synthetic 仅与 --http-proxy 同用（RF-20）")
    }
    observed_text = fs.read(observed_path) catch { err => die_engine(err) }
  }
  // W72 / CS-77：从 observed header 取本次录制 target，供多 target manifest 合并命名
  let observed_lines = @model.split_text_lines(observed_text)
  if observed_lines.length() == 0 {
    die_engine(
      @model.error_with_file(
        @model.error_invalid_format("observed", "观测文件为空"),
        observed_path,
      ),
    )
  }
  let observed_header = @model.parse_header(observed_lines[0]) catch {
    err => die_engine_recording(err, observed_path)
  }
  let target_for_record = observed_header.target()
  note_error_target(target_for_record)
  let existing_targets : Array[String]? = match existing_manifest {
    Some(m) => Some(m.targets())
    None => None
  }
  let existing_recordings : Map[String, String]? = match existing_manifest {
    Some(m) => {
      let map : Map[String, String] = Map([])
      for t in m.targets() {
        match m.recording_for(t) {
          Some(name) => map[t] = name
          None => ()
        }
      }
      Some(map)
    }
    None => None
  }
  let files = @model.record_from_observed(
    observed_text,
    unit~,
    entry_path~,
    watch_files=watches,
    moon_version~,
    clock~,
    created_at?,
    nondeterministic~,
    port?,
    port_target?,
    bridge?,
    input_source?,
    existing_targets?,
    existing_recordings?,
    roots=path_roots,
  ) catch {
    err =>
      if inputs_mode || proxy_mode {
        die_engine(err)
      } else {
        die_engine_observed(err, observed_path)
      }
  }
  let record_manifest = @model.parse_manifest(files.manifest_text(), unit) catch {
    err => die_engine(err)
  }
  let recording_filename = match
    record_manifest.recording_for(target_for_record) {
    Some(name) => name
    None => "recording.jsonl"
  }
  let recording_path = dir + "/" + recording_filename
  let manifest_path = dir + "/manifest.json"
  let contract_path = dir + "/contract.json"
  // W72 / CS-77：契约签所有 target 的录制（先读齐，失败不留半成品）
  let signed : Array[(String, String)] = []
  let seen_recording : Array[String] = []
  for t in record_manifest.targets() {
    match record_manifest.recording_for(t) {
      Some(name) =>
        if !seen_recording.contains(name) {
          seen_recording.push(name)
          let content = if name == recording_filename {
            files.recording_text()
          } else {
            fs.read(dir + "/" + name) catch {
              err => die_engine(err)
            }
          }
          signed.push((name, content))
        }
      None => ()
    }
  }
  signed.push((@model.manifest_file(), files.manifest_text()))
  let kd_path = dir + "/" + @model.known_diffs_file()
  if fs.exists(kd_path) {
    let kd = fs.read(kd_path) catch { err => die_engine(err) }
    signed.push((@model.known_diffs_file(), kd))
  }
  for name in @model.fuzz_evidence_files(fs, dir, record_manifest.targets()) {
    let content = fs.read(dir + "/" + name) catch { err => die_engine(err) }
    signed.push((name, content))
  }
  if proxy_mode || inputs_mode {
    @model.write_text_file(observed_path, observed_text) catch {
      err => die_io("无法写入 " + observed_path + ": " + err.message())
    }
  }
  @model.write_text_file(recording_path, files.recording_text()) catch {
    err => die_io("无法写入 " + recording_path + ": " + err.message())
  }
  @model.write_text_file(manifest_path, files.manifest_text()) catch {
    err => die_io("无法写入 " + manifest_path + ": " + err.message())
  }
  @model.write_text_file(contract_path, @model.contract_text(unit, signed)) catch {
    err => die_io("无法写入 " + contract_path + ": " + err.message())
  }
  progress_end("record", record_started)
  if parsed.has_flag("json") {
    let record_mode = if proxy_mode {
      "http-proxy"
    } else if inputs_mode {
      "inputs"
    } else {
      "observed"
    }
    let record_lines = @model.split_text_lines(files.recording_text())
    let record_actions = if record_lines.length() > 0 {
      record_lines.length() - 1
    } else {
      0
    }
    println(
      @model.record_report_json(
        unit~,
        target=target_for_record,
        mode=record_mode,
        actions=record_actions,
        recording=recording_path,
        manifest=manifest_path,
        contract=contract_path,
      ).stringify(indent=2),
    )
  } else {
    println(
      if proxy_mode || inputs_mode {
        "record: captured " +
        captured.to_string() +
        " action(s); wrote " +
        observed_path +
        ", " +
        recording_path +
        ", " +
        manifest_path +
        " and " +
        contract_path
      } else {
        "record: wrote " +
        recording_path +
        ", " +
        manifest_path +
        " and " +
        contract_path
      },
    )
  }
  exit_with(0)
}
