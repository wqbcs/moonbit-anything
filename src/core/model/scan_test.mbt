///|
test "CS-80 scan_unit_paths 无 manifest 时列出默认与证据文件" {
  let paths = @model.scan_unit_paths("u", None)
  assert_eq(paths, [
    "u/recording.jsonl", "u/observed.jsonl", "u/known-diffs.jsonl", "u/manifest.json",
    "u/fuzz.json", "u/bridge-ir.json", "u/input-set.json",
  ])
  // 契约文件只含 sha256 指纹，不得纳入扫描（否则必报 hex-40）
  assert_true(!paths.contains("u/contract.json"))
}

///|
test "CS-80 scan_unit_paths 多 target 补录制、目标级证据并去重" {
  let manifest = @model.Manifest::new(
    "u",
    ["js", "native"],
    { "js": "recording.jsonl", "native": "recording.native.jsonl" },
    [],
    "0.1.20261207",
  )
  let paths = @model.scan_unit_paths("u", Some(manifest))
  assert_true(paths.contains("u/recording.native.jsonl"))
  assert_true(paths.contains("u/observed.js.jsonl"))
  assert_true(paths.contains("u/observed.native.jsonl"))
  assert_true(paths.contains("u/fuzz.js.json"))
  assert_true(paths.contains("u/fuzz.native.json"))
  let mut recording_count = 0
  for p in paths {
    if p == "u/recording.jsonl" {
      recording_count += 1
    }
  }
  assert_eq(recording_count, 1)
}
