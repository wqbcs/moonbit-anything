///|
/// W182 / CS-189：CLI 数值选项的统一解析（cmd 层只接线；错误消息与退出码保持原样）。
/// 全部非法值 → `Usage`（退出码 2）；未提供时返回各选项的默认值。

///|
/// `--timeout <ms>`（diff/gate `--replay`、replay、drift）：缺省 30000，必须正整数。
pub fn resolve_timeout(raw : String?) -> Int32 raise EngineError {
  match raw {
    None => 30000
    Some(text) => {
      let value : Int32 = @string.parse_int(text) catch {
        _ => raise error_usage("--timeout 需要正整数（毫秒）")
      }
      if value <= 0 {
        raise error_usage("--timeout 需要正整数（毫秒）")
      }
      value
    }
  }
}

///|
/// `--budget <n>`（reduce）：缺省 50，必须正整数。
pub fn resolve_budget(raw : String?) -> Int32 raise EngineError {
  match raw {
    None => 50
    Some(text) => {
      let value : Int32 = @string.parse_int(text) catch {
        _ => raise error_usage("--budget 需要正整数")
      }
      if value <= 0 {
        raise error_usage("--budget 需要正整数")
      }
      value
    }
  }
}

///|
/// `--repeat <n>`（bench）：缺省 3，必须 1..100。
pub fn resolve_repeat(raw : String?) -> Int32 raise EngineError {
  match raw {
    None => 3
    Some(text) => {
      let value : Int32 = @string.parse_int(text) catch {
        _ => raise error_usage("--repeat 需要正整数（1..100）")
      }
      if value <= 0 || value > 100 {
        raise error_usage("--repeat 需要正整数（1..100）")
      }
      value
    }
  }
}

///|
/// `--per-input <n>`（fuzz/reduce）：缺省 3，必须正整数。
pub fn resolve_per_input(raw : String?) -> Int32 raise EngineError {
  match raw {
    None => 3
    Some(text) => {
      let value : Int32 = @string.parse_int(text) catch {
        _ => raise error_usage("--per-input 需要正整数，实际: " + text)
      }
      if value <= 0 {
        raise error_usage("--per-input 需要正整数，实际: " + text)
      }
      value
    }
  }
}
