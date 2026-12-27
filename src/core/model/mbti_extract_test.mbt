///|
fn mbti_sample() -> String {
  let text =
    #|// Generated file, DON'T EDIT IT
    #|package "demo"
    #|
    #|pub fn greet(name : String) -> String
    #|
    #|fn hidden(x : Int) -> Int
    #|
    #|pub fn add(a : Double, b : Int) -> Double
    #|
    #|pub fn read_map(m : Map[String, String]) -> @json.Json
    #|
    #|pub fn parse_any(raw : String) -> Int? raise EngineError
    #|
    #|pub fn first[T](items : Array[Item]) -> T
    #|
    #|pub struct Counter(Int)
    #|pub fn Counter::new(start : Int) -> Self
    #|pub fn Counter::inc(Self, step : Int) -> Int
    #|pub fn Counter::label(self : Counter) -> String
    #|
    #|pub fn Orphan::run(Self) -> Int
    #|pub struct FuzzSummary(Target, Int32)
    #|pub fn FuzzSummary::new(ran~ : Bool, cases? : Int32) -> Self
    #|pub fn FuzzSummary::ran(self : FuzzSummary) -> Bool
  text
}

///|
test "BI-20 .mbti 提取顶层 pub fn 与类型映射、parser/source 标识" {
  let ir = @model.extract_ir_from_mbti(
    unit="demo",
    entry="pkg.generated.mbti",
    source=mbti_sample(),
    moon_version="0.1.20261218",
  )
  assert_true(ir.contains("\"schema\": \"moonbit-anything/bridge-ir@1\""))
  assert_true(ir.contains("\"name\": \"greet\""))
  assert_true(ir.contains("\"name\": \"add\""))
  assert_true(ir.contains("\"ts_type\": \"number\""))
  assert_true(ir.contains("\"ts_type\": \"string\""))
  assert_false(ir.contains("\"name\": \"hidden\""))
  assert_true(ir.contains("\"name\": \"moonbit-mbti-extractor\""))
  assert_true(ir.contains("\"lang\": \"mbti\""))
}

///|
test "BI-20 .mbti 类/构造器/方法、接收者跳过与 untyped 登记" {
  let ir = @model.extract_ir_from_mbti(
    unit="demo",
    entry="pkg.generated.mbti",
    source=mbti_sample(),
    moon_version="0.1.20261218",
  )
  assert_true(ir.contains("\"name\": \"Counter\""))
  assert_true(ir.contains("\"name\": \"inc\""))
  assert_true(ir.contains("\"name\": \"label\""))
  assert_false(ir.contains("\"name\": \"self\""))
  assert_true(ir.contains("\"where\": \"demo:read_map/m\""))
  assert_true(ir.contains("\"reason\": \"type-unknown\""))
  assert_true(ir.contains("\"where\": \"demo:parse_any/return\""))
  assert_true(ir.contains("\"reason\": \"return-type-unknown\""))
  assert_true(ir.contains("\"where\": \"demo:Orphan::run\""))
  assert_true(ir.contains("\"reason\": \"method-owner-unknown\""))
  assert_true(ir.contains("\"where\": \"demo:first\""))
  assert_true(ir.contains("\"reason\": \"type-params-unflattened\""))
  assert_true(ir.contains("\"Error\""))
  assert_true(@model.is_mbti_path("pkg.generated.mbti"))
  assert_false(@model.is_mbti_path("src/text.ts"))
}

///|
test "BI-20 .mbti 提取的 IR 可直接生成端口骨架与 untyped 报告" {
  let ir = @model.extract_ir_from_mbti(
    unit="demo",
    entry="pkg.generated.mbti",
    source=mbti_sample(),
    moon_version="0.1.20261218",
  )
  let files = @model.generate_port_from_ir(ir, unit="demo") catch { _ => [] }
  let mut port = ""
  for file in files {
    if file.path() == "src/port.mbt" {
      port = file.content()
    }
  }
  assert_true(port.contains("pub fn greet(name : String)"))
  assert_true(port.contains("pub fn add(a : Double, b : Double)"))
  assert_true(port.contains("pub struct Counter(Json)"))
  assert_true(port.contains("pub fn counter_new(start : Double)"))
  assert_true(
    port.contains("pub fn Counter::inc(self : Counter, step : Double)"),
  )
  let report = @model.untyped_report(ir) catch { _ => "" }
  assert_true(report.contains("demo:first"))
}
