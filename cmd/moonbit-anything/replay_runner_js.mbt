///|
/// js 后端没有 core/async/process：内建回放器只声明 native（ADR-0004 / ADR-0010）。
#cfg(target="js")
async fn replay_to_observed_native(
  _recording_text : String,
  _entry : String,
  _timeout_ms : Int32,
) -> Array[String] raise @model.EngineError {
  @async.sleep(0)
  raise @model.error_toolchain(
    "内建回放器仅支持 native 后端（ADR-0004）",
  )
}
