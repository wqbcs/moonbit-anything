///|
fn tp_manifest() -> String {
  "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"u\",\"entry\":{},\"targets\":[\"js\",\"native\"],\"recordings\":{\"js\":\"rec-js.jsonl\",\"native\":\"rec-native.jsonl\"},\"watch_files\":[],\"toolchain\":{\"moon\":\"0.1.20261207\"}}"
}

///|
fn tp_rec(target : String) -> String {
  "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"u\",\"target\":\"" +
  target +
  "\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}\n{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"ok\"}}\n"
}

///|
test "CS-85 target_recording_paths 按 target 返回自定义录制与 observed.<T>.jsonl" {
  let files : Map[String, String] = {
    "u/manifest.json": tp_manifest(),
    "u/rec-js.jsonl": tp_rec("js"),
    "u/rec-native.jsonl": tp_rec("native"),
    "u/observed.js.jsonl": tp_rec("js"),
    "u/observed.native.jsonl": tp_rec("native"),
  }
  let fs = @model.FileSystem::memory(files)
  let paths = @model.target_recording_paths(fs, "u", "u", "native") catch {
    _ => fail("target_recording_paths failed")
  }
  assert_eq(paths, ("u/rec-native.jsonl", "u/observed.native.jsonl"))
}

///|
test "CS-85 target_recording_paths 回退 observed.jsonl 并拒绝缺失 target/录制 target 不一致" {
  let files : Map[String, String] = {
    "u/manifest.json": tp_manifest(),
    "u/rec-js.jsonl": tp_rec("js"),
    "u/rec-native.jsonl": tp_rec("native"),
    "u/observed.jsonl": tp_rec("native"),
  }
  let fs = @model.FileSystem::memory(files)
  let paths = @model.target_recording_paths(fs, "u", "u", "native") catch {
    _ => fail("target_recording_paths fallback failed")
  }
  assert_eq(paths, ("u/rec-native.jsonl", "u/observed.jsonl"))
  let code_missing = try {
    let _ = @model.target_recording_paths(fs, "u", "u", "wasm-gc")
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(code_missing, 4)
  let bad : Map[String, String] = {
    "u/manifest.json": tp_manifest(),
    "u/rec-js.jsonl": tp_rec("js"),
    "u/rec-native.jsonl": tp_rec("js"),
  }
  let fs_bad = @model.FileSystem::memory(bad)
  let code_mismatch = try {
    let _ = @model.target_recording_paths(fs_bad, "u", "u", "native")
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(code_mismatch, 4)
}

///|
test "CS-169 unit_recording_paths：显式 target 走 manifest，无 target 走 legacy 与单 target 回退" {
  let files : Map[String, String] = {
    "u/manifest.json": tp_manifest(),
    "u/rec-js.jsonl": tp_rec("js"),
    "u/rec-native.jsonl": tp_rec("native"),
    "u/observed.native.jsonl": tp_rec("native"),
    "u/recording.jsonl": tp_rec("js"),
  }
  let fs = @model.FileSystem::memory(files)
  assert_eq(
    @model.unit_recording_paths(fs, "u", "u", Some("native")) catch {
      _ => fail("unit_recording_paths target failed")
    },
    ("u/rec-native.jsonl", "u/observed.native.jsonl"),
  )
  assert_eq(
    @model.unit_recording_paths(fs, "u", "u", None) catch {
      _ => fail("unit_recording_paths legacy failed")
    },
    ("u/recording.jsonl", "u/observed.jsonl"),
  )
  // 无 legacy recording.jsonl：单 target manifest → recordings[T]
  let single = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"u\",\"entry\":{},\"targets\":[\"native\"],\"recordings\":{\"native\":\"rec-native.jsonl\"},\"watch_files\":[],\"toolchain\":{\"moon\":\"0.1.20261207\"}}"
  let single_files : Map[String, String] = {
    "u/manifest.json": single,
    "u/rec-native.jsonl": tp_rec("native"),
    "u/observed.native.jsonl": tp_rec("native"),
  }
  let fs_single = @model.FileSystem::memory(single_files)
  assert_eq(
    @model.default_unit_recording_paths(fs_single, "u") catch {
      _ => fail("default_unit_recording_paths single failed")
    },
    ("u/rec-native.jsonl", "u/observed.native.jsonl"),
  )
  // 多 target 且无 legacy → InvalidFormat 4
  let multi_files : Map[String, String] = {
    "u/manifest.json": tp_manifest(),
    "u/rec-js.jsonl": tp_rec("js"),
    "u/rec-native.jsonl": tp_rec("native"),
  }
  let fs_multi = @model.FileSystem::memory(multi_files)
  let code = try {
    let _ = @model.default_unit_recording_paths(fs_multi, "u")
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(code, 4)
}
