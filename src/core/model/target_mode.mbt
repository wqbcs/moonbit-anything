///|
/// W178 / CS-183：`diff`/`gate` 的 `--target` 语法解析结果：`all` 或单个 `js`/`native`。
/// 把原先散在 cmd 层的分支（含与 `--replay`/投影/`--diagnose`/`--trace` 的互斥）下沉到
/// model 纯函数，可直接单测（cmd 层只把 EngineError 转成 CLI 退出）。
pub struct TargetMode(Bool, String?)

///|
pub fn TargetMode::is_all(self : TargetMode) -> Bool {
  self.0
}

///|
pub fn TargetMode::single(self : TargetMode) -> String? {
  self.1
}

///|
/// 解析 `--target`：
/// - 缺省 → `all=false, single=None`；
/// - `js`/`native` → `all=false, single=Some(T)`；
/// - `all` → 校验 `--replay`/`--report-junit|tap|sarif|ctrf`/`--diagnose`/`--trace` 互斥后 `all=true`；
/// - `wasm-gc`/未知 → `Usage` 2（与 CS-22/CS-83 消息一致）。
pub fn resolve_target_mode(parsed : ParsedArgs) -> TargetMode raise EngineError {
  match parsed.flag("target") {
    None => TargetMode(false, None)
    Some(value) =>
      if value == "all" {
        if parsed.has_flag("replay") {
          raise error_usage(
            "--target all 不能与 --replay 同用（请按单个 target 各跑一次）",
          )
        }
        for
          projection in [
            "report-junit", "report-tap", "report-sarif", "report-ctrf",
          ] {
          if parsed.has_flag(projection) {
            raise error_usage(
              "--target all 暂不支持 --" +
              projection +
              " 投影（请按单个 target 各跑一次）",
            )
          }
        }
        if parsed.has_flag("diagnose") {
          raise error_usage(
            "--target all 暂不支持 --diagnose（请按单个 target 各跑一次）",
          )
        }
        if parsed.has_flag("trace") {
          raise error_usage(
            "--target all 暂不支持 --trace（请按单个 target 各跑一次）",
          )
        }
        TargetMode(true, None)
      } else if value == "js" || value == "native" {
        TargetMode(false, Some(value))
      } else if value == "wasm-gc" {
        raise error_usage(
          "--target wasm-gc 为 v0.2 实验（PM-02）；v0.1 支持 js/native（diff/gate 另支持 all）",
        )
      } else {
        raise error_usage(
          "未知的 --target: " +
          value +
          "（可用: js/native，diff/gate 另支持 all）",
        )
      }
  }
}
