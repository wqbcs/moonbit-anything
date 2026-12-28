///|
/// unit 目录下的固定文件名（docs/03-spec/manifest-format.md MF-01/MF-03）
pub fn manifest_file() -> String {
  "manifest.json"
}

///|
pub fn recording_file() -> String {
  "recording.jsonl"
}

///|
/// 端口回放观测文件（由内建 replay 产出，ADR-0008/ADR-0010）
pub fn observed_file() -> String {
  "observed.jsonl"
}

///|
pub fn known_diffs_file() -> String {
  "known-diffs.jsonl"
}

///|
pub fn split_text_lines(text : String) -> Array[String] {
  let out : Array[String] = []
  for line in text.split("\n") {
    out.push(line.to_owned())
  }
  // 文件末尾换行会split出一个空元素；它不是"空行"，必须丢掉（RF-05 只对内容空行报错）
  let mut last = out.length()
  while last > 0 && out[last - 1].trim().is_empty() {
    last = last - 1
  }
  let trimmed : Array[String] = []
  let mut i = 0
  while i < last {
    trimmed.push(out[i])
    i = i + 1
  }
  trimmed
}

///|
/// 从文件系统读一个 unit 并完成完整评估（CLI 的核心逻辑，已无 argv/stdout 依赖）。
/// `unit_dir` 形如 `.mbt-anything/units/hello`；`unit_name` 用于 manifest 的 MF-06 校验。
pub fn run_unit(
  fs : FileSystem,
  unit_dir : String,
  unit_name : String,
  build_ok : Bool,
  tests_ok : Bool,
  moon_version~ : String,
  mbt_any_version~ : String,
  accepted_count? : Int32,
  allow_fallback? : Bool,
  roots? : PathRoots,
  strict? : Bool,
  tolerance? : Double,
  target? : String,
  build_detail? : String,
  fuzz? : FuzzSummary,
  port_source? : String,
  stage_hook? : (String, String) -> Unit,
) -> Evaluation raise EngineError {
  let dir = if unit_dir.has_suffix("/") {
    unit_dir[:unit_dir.length() - 1].to_owned()
  } else {
    unit_dir
  }
  let manifest_text = fs.read(dir + "/" + manifest_file())
  let manifest = parse_manifest(manifest_text, unit_name)
  // W48 / MF-12：bridge.ir 必须指向真实文件（相对 unit 目录）
  validate_bridge_ir(fs, dir, manifest)
  // MF-11 / binding-strategy §5：指定 target 时只读该 target 的录制；
  // 观测文件优先 `observed.<target>.jsonl`，不存在则回退 `observed.jsonl`（FS-15）。
  let (recording_name, observed_path) = match target {
    Some(requested) => {
      if !manifest.targets().contains(requested) {
        raise error_invalid_format(
          "manifest",
          "manifest 中没有 target=\{requested} 的录制；先 record --target \{requested}（MF-11）",
        )
      }
      let name = match manifest.recording_for(requested) {
        Some(file) => file
        None => recording_file()
      }
      let specific = dir + "/observed." + requested + ".jsonl"
      let observed_file_path = if fs.exists(specific) {
        specific
      } else {
        dir + "/" + observed_file()
      }
      (name, observed_file_path)
    }
    None => {
      let (name, observed_name) = default_recording_for(fs, dir, manifest)
      (name, dir + "/" + observed_name)
    }
  }
  let recording_path = dir + "/" + recording_name
  let expected = split_text_lines(fs.read(recording_path))
  if expected.length() == 0 {
    raise error_invalid_format("recording", "录制不能为空")
  }
  // W144 / CS-149：行解析错误带文件路径与行号（ER-08 context.file/line）
  validate_recording_lines(expected, recording_path)
  match target {
    Some(requested) => {
      let header = parse_header(expected[0])
      if header.target() != requested {
        raise error_invalid_format(
          "recording",
          "manifest.recordings[\{requested}] 指向的录制 target=\{header.target()}，与请求不一致（VR-25）",
        )
      }
    }
    None => ()
  }
  let observed = if fs.exists(observed_path) {
    split_text_lines(fs.read(observed_path))
  } else {
    let empty : Array[String] = []
    empty
  }
  if observed.length() > 0 {
    validate_recording_lines(observed, observed_path, validate_handles=false)
  }
  // W213 / CS-202：存在 session.json 时校验会话录制与观测（header 与 entry 归属）
  let observed_text : String? = if observed.length() > 0 {
    Some(observed.join("\n") + "\n")
  } else {
    None
  }
  validate_session_if_present(
    fs,
    dir,
    unit_name,
    expected.join("\n") + "\n",
    observed_text?,
  )
  let roots_unwrapped = match roots {
    Some(value) => value
    None => PathRoots::none()
  }
  let accepted = match accepted_count {
    Some(count) => count
    None => 0
  }
  let allow_fb = match allow_fallback {
    Some(flag) => flag
    None => false
  }
  let is_strict = match strict {
    Some(flag) => flag
    None => false
  }
  let known = if fs.exists(dir + "/" + known_diffs_file()) {
    fs.read(dir + "/" + known_diffs_file())
  } else {
    ""
  }
  if observed.length() == 0 {
    raise error_not_found(
      "缺少 " +
      observed_file() +
      "（请先运行 `moonbit-anything replay` 或 `record` 生成，ADR-0008/ADR-0010）",
    )
  }
  evaluate_unit(
    manifest_text,
    unit_name,
    expected,
    observed,
    known,
    build_ok,
    tests_ok,
    moon_version~,
    mbt_any_version~,
    accepted_count=accepted,
    allow_fallback=allow_fb,
    roots=roots_unwrapped,
    strict=is_strict,
    tolerance?,
    build_detail?,
    fuzz?,
    port_source?,
    stage_hook?,
  )
}

///|
/// W56 / MF-15：默认录制选择（无 `--target`）。
/// 1) `recording.jsonl` 存在 → 沿用（legacy）；
/// 2) 否则 manifest 只有一个 target → 该 target 的 `recordings[T]` + `observed.<T>.jsonl`（缺失回退 observed.jsonl）；
/// 3) 多 target 且无 recording.jsonl → InvalidFormat 4（提示用 --target）。
pub fn default_recording_for(
  fs : FileSystem,
  dir : String,
  manifest : Manifest,
) -> (String, String) raise EngineError {
  if fs.exists(dir + "/" + recording_file()) {
    return (recording_file(), observed_file())
  }
  let targets = manifest.targets()
  if targets.length() == 1 {
    let t = targets[0]
    let name = match manifest.recording_for(t) {
      Some(file) => file
      None => recording_file()
    }
    let specific = "observed." + t + ".jsonl"
    let obs = if fs.exists(dir + "/" + specific) {
      specific
    } else {
      observed_file()
    }
    (name, obs)
  } else if targets.length() > 1 {
    raise error_invalid_format(
      "manifest", "缺少 recording.jsonl 且 manifest 有多个 target；请使用 --target <T> 或 --target all（MF-15）",
    )
  } else {
    (recording_file(), observed_file())
  }
}

///|
/// W80 / CS-85：按 `--target T` 解析 unit 的录制/观测路径（MF-11 / MF-15 / VR-25）：
/// manifest 必须含 T；录制取 `recordings[T]`；观测优先 `observed.<T>.jsonl`，回退 `observed.jsonl`；
/// 录制 header 的 target 必须等于 T，否则 InvalidFormat 4。
pub fn target_recording_paths(
  fs : FileSystem,
  dir : String,
  unit : String,
  target : String,
) -> (String, String) raise EngineError {
  let manifest_text = fs.read(dir + "/" + manifest_file())
  let manifest = parse_manifest(manifest_text, unit)
  validate_bridge_ir(fs, dir, manifest)
  if !manifest.targets().contains(target) {
    raise error_invalid_format(
      "manifest",
      "manifest 中没有 target=\{target} 的录制；先 record --target \{target}（MF-11）",
    )
  }
  let name = match manifest.recording_for(target) {
    Some(file) => file
    None => recording_file()
  }
  let rec_path = dir + "/" + name
  let lines = split_text_lines(fs.read(rec_path))
  if lines.length() == 0 {
    raise error_invalid_format("recording", "录制不能为空")
  }
  let header = parse_header(lines[0])
  if header.target() != target {
    raise error_invalid_format(
      "recording",
      "manifest.recordings[\{target}] 指向的录制 target=\{header.target()}，与请求不一致（VR-25）",
    )
  }
  let specific = dir + "/observed." + target + ".jsonl"
  let observed_path = if fs.exists(specific) {
    specific
  } else {
    dir + "/" + observed_file()
  }
  (rec_path, observed_path)
}

///|
/// W128 / CS-133：bridge 录制模式的录制选择——显式 `--target T` 且 manifest 存在并含 T 时，
/// 按 `target_recording_paths` 读取 `manifest.recordings[T]`（VR-25 校验 header target==T）；
/// 否则保持 CS-65 默认解析（legacy `recording.jsonl` 优先；单 target 回退 recordings[T]；多 target 报 4）。
pub fn bridge_source_recording_path(
  fs : FileSystem,
  dir : String,
  unit : String,
  target? : String,
) -> String raise EngineError {
  match target {
    Some(t) =>
      if fs.exists(dir + "/" + manifest_file()) {
        let manifest_text = fs.read(dir + "/" + manifest_file())
        let manifest = parse_manifest(manifest_text, "")
        if manifest.targets().contains(t) {
          let (path, _) = target_recording_paths(fs, dir, unit, t)
          return path
        }
      }
    None => ()
  }
  let default_rec = dir + "/" + recording_file()
  if fs.exists(default_rec) {
    return default_rec
  }
  if fs.exists(dir + "/" + manifest_file()) {
    let manifest_text = fs.read(dir + "/" + manifest_file())
    let manifest = parse_manifest(manifest_text, "")
    let (rec_name, _) = default_recording_for(fs, dir, manifest)
    return dir + "/" + rec_name
  }
  default_rec
}

///|
/// W144 / CS-149：以文件路径标注录制/观测行解析错误（`loc` 换成 file，消息带「第 N 行」）。
/// header 校验第 1 行；动作从第 2 行起；`validate_handles=false` 用于观测侧。
pub fn validate_recording_lines(
  lines : Array[String],
  file : String,
  validate_handles? : Bool,
) -> Unit raise EngineError {
  if lines.length() == 0 {
    return
  }
  let _ = parse_header(lines[0]) catch {
    err => raise error_with_file(err, file)
  }
  let check = match validate_handles {
    Some(flag) => flag
    None => true
  }
  let _ = parse_actions(tail(lines), validate_handles=check, first_line=2) catch {
    err => raise error_with_file(err, file)
  }
}

///|
/// W164 / CS-169：无 `--target` 时的默认录制/观测路径（legacy `recording.jsonl` 优先；
/// 否则若 manifest 存在则走 `default_recording_for`（单 target 回退 recordings[T]；多 target 报 4））。
/// 与 CLI 层 `default_recording_paths` 同语义，提取到 model 以便单测覆盖。
pub fn default_unit_recording_paths(
  fs : FileSystem,
  dir : String,
) -> (String, String) raise EngineError {
  let default_rec = dir + "/" + recording_file()
  if fs.exists(default_rec) {
    return (default_rec, dir + "/" + observed_file())
  }
  if fs.exists(dir + "/" + manifest_file()) {
    let manifest_text = fs.read(dir + "/" + manifest_file())
    let manifest = parse_manifest(manifest_text, "")
    let (recording_name, observed_name) = default_recording_for(
      fs, dir, manifest,
    )
    (dir + "/" + recording_name, dir + "/" + observed_name)
  } else {
    (default_rec, dir + "/" + observed_file())
  }
}

///|
/// W164 / CS-169：unit 录制/观测路径解析（`--target` 显式 → `target_recording_paths`；
/// 无 target → `default_unit_recording_paths`）。CLI 助手 `resolve_unit_paths` 的唯一实现。
pub fn unit_recording_paths(
  fs : FileSystem,
  dir : String,
  unit : String,
  target_opt : String?,
) -> (String, String) raise EngineError {
  match target_opt {
    Some(t) => target_recording_paths(fs, dir, unit, t)
    None => default_unit_recording_paths(fs, dir)
  }
}
