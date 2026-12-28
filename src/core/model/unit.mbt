///|
/// 读入一个 unit 的全部纯文本输入后完成评估（CLI 只需提供文件内容）。
/// 校验链：manifest（MF-05…MF-11）→ 录制头 → target 是否在 manifest 中 → 已知差异 → `evaluate`。
pub fn evaluate_unit(
  manifest_text : String,
  unit_dir_name : String,
  expected : Array[String],
  observed : Array[String],
  known_diffs_text : String,
  build_ok : Bool,
  tests_ok : Bool,
  moon_version~ : String,
  mbt_any_version~ : String,
  accepted_count? : Int32,
  allow_fallback? : Bool,
  roots? : PathRoots,
  strict? : Bool,
  tolerance? : Double,
  build_detail? : String,
  fuzz? : FuzzSummary,
  port_source? : String,
  stage_hook? : (String, String) -> Unit,
) -> Evaluation raise EngineError {
  let manifest = parse_manifest(manifest_text, unit_dir_name)
  if expected.length() == 0 {
    raise error_invalid_format("recording", "录制不能为空")
  }
  let header = parse_header(expected[0])
  if !manifest.targets().contains(header.target()) {
    raise error_invalid_format(
      "manifest",
      "manifest 中没有 target=\{header.target()} 的录制（MF-11）",
    )
  }
  if manifest.moon_version() != moon_version {
    // MF-11：工具链版本不一致只告警，不阻断；此处把告警放进 not_proven 由调用方决定展示
  }
  let (exemptions, skips) = parse_known_diffs(known_diffs_text)
  // VR-10：豁免必须由调用方显式确认条数，不能"读到几条就接受几条"
  let accepted = match accepted_count {
    Some(count) => count
    None => 0
  }
  if accepted != exemptions.length() {
    raise error_invalid_format(
      "known-diffs",
      "豁免条目数=\{exemptions.length()}，但显式接受数=\{accepted}（VR-10）",
    )
  }
  let roots_unwrapped = match roots {
    Some(value) => value
    None => PathRoots::none()
  }
  let allow_fb = match allow_fallback {
    Some(flag) => flag
    None => false
  }
  let is_strict = match strict {
    Some(flag) => flag
    None => false
  }
  evaluate(
    expected,
    observed,
    exemptions,
    accepted,
    build_ok,
    tests_ok,
    moon_version~,
    mbt_any_version~,
    skips~,
    allow_fallback=allow_fb,
    roots=roots_unwrapped,
    strict=is_strict,
    tolerance?,
    build_detail?,
    fuzz?,
    manifest_nondeterministic=manifest.nondeterministic(),
    manifest_moon_version=manifest.moon_version(),
    port_source?,
    stage_hook?,
  )
}
