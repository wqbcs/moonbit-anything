///|
/// W184 / CS-191：`reduce` / `bench` / `drift` / `inputs` 的必填选项与相关数值选项统一解析。
/// 校验顺序与缺省消息与旧 cmd 实现逐字一致；非法/缺失 → `Usage`（退出码 2）。

///|
/// `reduce` 选项：original, port, out_path, budget, per_input。
pub struct ReduceOptions(String, String, String, Int32, Int32)

///|
pub fn ReduceOptions::original(self : ReduceOptions) -> String {
  self.0
}

///|
pub fn ReduceOptions::port(self : ReduceOptions) -> String {
  self.1
}

///|
pub fn ReduceOptions::out_path(self : ReduceOptions) -> String {
  self.2
}

///|
pub fn ReduceOptions::budget(self : ReduceOptions) -> Int32 {
  self.3
}

///|
pub fn ReduceOptions::per_input(self : ReduceOptions) -> Int32 {
  self.4
}

///|
/// 校验顺序：`--original` → `--port` → `--out` → `--budget` → `--per-input`。
pub fn resolve_reduce_options(
  parsed : ParsedArgs,
) -> ReduceOptions raise EngineError {
  let original = match parsed.flag("original") {
    Some(path) => path
    None => raise error_usage("reduce 需要 --original <entry>")
  }
  let port = match parsed.flag("port") {
    Some(path) => path
    None => raise error_usage("reduce 需要 --port <entry>")
  }
  let out_path = match parsed.flag("out") {
    Some(path) => path
    None => raise error_usage("reduce 需要 --out <reduction.json>")
  }
  let budget = resolve_budget(parsed.flag("budget"))
  let per_input = resolve_per_input(parsed.flag("per-input"))
  ReduceOptions(original, port, out_path, budget, per_input)
}

///|
/// `bench` 选项：original, port, repeat。
pub struct BenchOptions(String, String, Int32)

///|
pub fn BenchOptions::original(self : BenchOptions) -> String {
  self.0
}

///|
pub fn BenchOptions::port(self : BenchOptions) -> String {
  self.1
}

///|
pub fn BenchOptions::repeat(self : BenchOptions) -> Int32 {
  self.2
}

///|
/// 校验顺序：`--original` → `--port` → `--repeat`。
pub fn resolve_bench_options(
  parsed : ParsedArgs,
) -> BenchOptions raise EngineError {
  let original = match parsed.flag("original") {
    Some(path) => path
    None => raise error_usage("bench 需要 --original <entry>")
  }
  let port = match parsed.flag("port") {
    Some(path) => path
    None => raise error_usage("bench 需要 --port <entry>")
  }
  let repeat = resolve_repeat(parsed.flag("repeat"))
  BenchOptions(original, port, repeat)
}

///|
/// `drift` 选项：original, timeout_ms。
pub struct DriftOptions(String, Int32)

///|
pub fn DriftOptions::original(self : DriftOptions) -> String {
  self.0
}

///|
pub fn DriftOptions::timeout_ms(self : DriftOptions) -> Int32 {
  self.1
}

///|
/// 校验顺序：`--original` → `--timeout`。
pub fn resolve_drift_options(
  parsed : ParsedArgs,
) -> DriftOptions raise EngineError {
  let original = match parsed.flag("original") {
    Some(path) => path
    None => raise error_usage("drift 需要 --original <entry>")
  }
  let timeout_ms = resolve_timeout(parsed.flag("timeout"))
  DriftOptions(original, timeout_ms)
}

///|
/// `inputs` 选项：seed, unit, out_path（三者均要求去空白后非空）。
pub struct InputsOptions(String, String, String)

///|
pub fn InputsOptions::seed(self : InputsOptions) -> String {
  self.0
}

///|
pub fn InputsOptions::unit(self : InputsOptions) -> String {
  self.1
}

///|
pub fn InputsOptions::out_path(self : InputsOptions) -> String {
  self.2
}

///|
/// 校验顺序：`--seed` → `--unit` → `--out`；空白值视为缺失。
pub fn resolve_inputs_options(
  parsed : ParsedArgs,
) -> InputsOptions raise EngineError {
  let seed = match parsed.flag("seed") {
    Some(path) if !path.trim().is_empty() => path
    _ => raise error_usage("inputs 需要 --seed <seed.jsonl>")
  }
  let unit = match parsed.flag("unit") {
    Some(value) if !value.trim().is_empty() => value
    _ => raise error_usage("inputs 需要 --unit <unit>")
  }
  let out_path = match parsed.flag("out") {
    Some(path) if !path.trim().is_empty() => path
    _ => raise error_usage("inputs 需要 --out <input-set.json>")
  }
  InputsOptions(seed, unit, out_path)
}
