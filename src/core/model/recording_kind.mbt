///|
/// W174 / CS-179：录制类型封闭集（`call` / `http` / `stateful`）——`replay`/`next` 共用。
/// 与动作种类 `ActionKind` 区分：同一录制可含多条动作，类型由所含动作种类归并
/// （`http` → RecordingHttp；`ctor`/`method` → RecordingStateful；否则 RecordingCall）。
/// 构造子带 `Recording` 前缀以避免与 `ActionKind` 的 `Call`/`Http` 同名歧义。
pub(all) enum RecordingKind {
  RecordingCall
  RecordingHttp
  RecordingStateful
}

///|
pub fn RecordingKind::to_string(self : RecordingKind) -> String {
  match self {
    RecordingCall => "call"
    RecordingHttp => "http"
    RecordingStateful => "stateful"
  }
}

///|
/// 解析录制类型；不在封闭集内返回 None。
pub fn RecordingKind::parse(raw : String) -> RecordingKind? {
  match raw {
    "call" => Some(RecordingCall)
    "http" => Some(RecordingHttp)
    "stateful" => Some(RecordingStateful)
    _ => None
  }
}

///|
/// 动作种类 → 录制类型：`call` → RecordingCall；`http` → RecordingHttp；`ctor`/`method` → RecordingStateful。
pub fn RecordingKind::of_action(kind : ActionKind) -> RecordingKind {
  match kind {
    Call => RecordingCall
    Http => RecordingHttp
    Ctor | Method => RecordingStateful
  }
}
