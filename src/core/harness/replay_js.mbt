///|
/// js 后端没有 core/async/process：内建回放器只声明 native（ADR-0004 / ADR-0010）。
#cfg(target="js")
pub async fn replay_to_observed_native(
  _recording_text : String,
  _entry : String,
  _timeout_ms : Int32,
  watch_files? : Array[String],
  roots? : @model.PathRoots,
  timings? : Array[Int64],
) -> Array[String] raise @model.EngineError {
  ignore(watch_files)
  ignore(roots)
  ignore(timings)
  @async.sleep(0)
  raise @model.error_toolchain(
    "内建回放器仅支持 native 后端（ADR-0004）",
  )
}

///|
#cfg(target="js")
pub async fn replay_plan_native(
  _recording_text : String,
  _plan_text : String,
  _entry : String,
  _timeout_ms : Int32,
  watch_files? : Array[String],
  roots? : @model.PathRoots,
) -> Array[String] raise @model.EngineError {
  ignore(watch_files)
  ignore(roots)
  @async.sleep(0)
  raise @model.error_toolchain(
    "内建回放器仅支持 native 后端（ADR-0004）",
  )
}

///|
#cfg(target="js")
pub async fn write_replay_output(
  _out_path : String,
  _text : String,
) -> Unit raise @model.EngineError {
  @async.sleep(0)
  raise @model.error_toolchain(
    "内建回放器仅支持 native 后端（ADR-0004）",
  )
}

///|
/// W147 / CS-152：js 后端无内建回放器，快照/恢复为 no-op（与 native 签名一致）。
#cfg(target="js")
pub async fn watch_snapshot(
  _base : String,
  _patterns : Array[String],
) -> Map[String, String] noraise {
  @async.sleep(0)
  Map([])
}

///|
#cfg(target="js")
pub async fn watch_restore(
  _base : String,
  _patterns : Array[String],
  _before : Map[String, String],
) -> Unit noraise {
  @async.sleep(0)
}
