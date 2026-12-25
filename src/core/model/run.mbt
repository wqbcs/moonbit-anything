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
/// 端口回放观测文件（由 driver 产出，ADR-0008）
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
) -> Evaluation raise EngineError {
  let dir = if unit_dir.has_suffix("/") {
    unit_dir[:unit_dir.length() - 1].to_owned()
  } else {
    unit_dir
  }
  let manifest_text = fs.read(dir + "/" + manifest_file())
  let expected = split_text_lines(fs.read(dir + "/" + recording_file()))
  let observed = if fs.exists(dir + "/" + observed_file()) {
    split_text_lines(fs.read(dir + "/" + observed_file()))
  } else {
    let empty : Array[String] = []
    empty
  }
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
      "缺少 " + observed_file() + "（请先运行 driver，ADR-0008）",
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
  )
}
