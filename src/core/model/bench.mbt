///|
/// IP-35 / CS-47：`bench` 的纯函数层——对比原程序与端口在同一录制上的回放耗时。
/// 仅作观测提示（不参与 verdict/gate）：计时包含进程启动/回放器开销，非统计显著性检验。

///|
pub struct BenchStats(Array[Int64], Int64, Int64)

///|
pub fn BenchStats::runs_ms(self : BenchStats) -> Array[Int64] {
  self.0
}

///|
pub fn BenchStats::min_ms(self : BenchStats) -> Int64 {
  self.1
}

///|
pub fn BenchStats::median_ms(self : BenchStats) -> Int64 {
  self.2
}

///|
/// 统计：min 取最小值；median 取排序后的中位数（偶数取中间两数整数均值；空数组 → 0）。
pub fn bench_stats(runs : Array[Int64]) -> BenchStats {
  let sorted = runs.copy()
  sorted.sort()
  let n = sorted.length()
  if n == 0 {
    return BenchStats([], 0, 0)
  }
  let median = if n % 2 == 1 {
    sorted[n / 2]
  } else {
    (sorted[n / 2 - 1] + sorted[n / 2]) / 2
  }
  BenchStats(sorted, sorted[0], median)
}

///|
fn bench_runs_json(runs : Array[Int64]) -> Json {
  let out : Array[Json] = []
  for value in runs {
    out.push(Json::number(value.to_double()))
  }
  Json::array(out)
}

///|
fn bench_side_json(stats : BenchStats) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["runs_ms"] = bench_runs_json(stats.runs_ms())
  obj["min_ms"] = Json::number(stats.min_ms().to_double())
  obj["median_ms"] = Json::number(stats.median_ms().to_double())
  Json::object(obj)
}

///|
/// `bench@1`：`{schema, unit, target, cases, repeat, matched, original:{runs_ms,min_ms,median_ms},
/// port:{...}, ratio}`；`ratio = port.median_ms / original.median_ms`（original 中位数 0 → null）。
pub fn bench_report_json(
  unit~ : String,
  target~ : String,
  cases~ : Int32,
  repeat~ : Int32,
  original~ : BenchStats,
  port~ : BenchStats,
  matched~ : Bool,
) -> Json {
  let top : Map[String, Json] = Map([])
  top["schema"] = Json::string("moonbit-anything/bench@1")
  top["unit"] = Json::string(unit)
  top["target"] = Json::string(target)
  top["cases"] = Json::number(cases.to_double())
  top["repeat"] = Json::number(repeat.to_double())
  top["matched"] = Json::boolean(matched)
  top["original"] = bench_side_json(original)
  top["port"] = bench_side_json(port)
  if original.median_ms() > 0L {
    top["ratio"] = Json::number(
      port.median_ms().to_double() / original.median_ms().to_double(),
    )
  } else {
    top["ratio"] = Json::null()
  }
  Json::object(top)
}

///|
/// 人读摘要行；ratio 在 original 中位数为 0 时显示 `n/a`。
pub fn bench_summary_line(
  unit~ : String,
  target~ : String,
  cases~ : Int32,
  repeat~ : Int32,
  original~ : BenchStats,
  port~ : BenchStats,
  matched~ : Bool,
) -> String {
  let ratio = if original.median_ms() > 0L {
    (port.median_ms().to_double() / original.median_ms().to_double()).to_string()
  } else {
    "n/a"
  }
  "bench: unit=" +
  unit +
  " target=" +
  target +
  " cases=" +
  cases.to_string() +
  " repeat=" +
  repeat.to_string() +
  " matched=" +
  matched.to_string() +
  " original_median=" +
  original.median_ms().to_string() +
  "ms port_median=" +
  port.median_ms().to_string() +
  "ms ratio=" +
  ratio
}
