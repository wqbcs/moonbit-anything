///|
test "BI-01…BI-06 MoonBit 提取器：typed 函数、箭头函数与 untyped 登记" {
  let src = "// demo\nexport function slugify(input: string): string {\n  return input;\n}\nexport async function add(a: number, b: number): number {\n  return a + b;\n}\nexport const greet = (name) => name;\nexport function list(items: string[]): array {\n  return items;\n}\nexport function risky(x: Foo) { return x; }\n"
  let ir_text = @model.extract_ir(
    unit="demo",
    entry="demo.ts",
    source=src,
    moon_version="0.1.20261207",
  )
  let ir = @json.parse(ir_text.clamped_view())
  guard ir
    is {
      "schema": String(schema),
      "unit": String(unit),
      "source": { "lang": String(lang), .. },
      "parser": { "name": String(parser), .. },
      "exports": Array(exports),
      "untyped": Array(untyped),
      ..
    } else {
    fail("bad ir shape")
  }
  assert_eq(schema, "moonbit-anything/bridge-ir@1")
  assert_eq(unit, "demo")
  assert_eq(lang, "ts")
  assert_eq(parser, "moonbit-text-extractor")
  assert_eq(exports.length(), 5)
  guard exports[0] is { "name": String(n0), "params": Array(p0), .. } else {
    fail("missing export 0")
  }
  assert_eq(n0, "slugify")
  guard p0[0] is { "name": String(pn), "ts_type": String(pt), .. } else {
    fail("missing param")
  }
  assert_eq(pn, "input")
  assert_eq(pt, "string")
  guard exports[1] is { "name": String(n1), "is_async": True, .. } else {
    fail("missing export 1")
  }
  assert_eq(n1, "add")
  guard exports[2] is { "name": String(n2), .. } else { fail("missing arrow") }
  assert_eq(n2, "greet")
  // W235 / BG-11：`string[]` 必须归 array（修复前被前缀误归 string）
  guard exports[3] is { "name": String(n3), "params": Array(p3), .. } else {
    fail("missing list export")
  }
  assert_eq(n3, "list")
  guard p3[0] is { "ts_type": String(array_type), .. } else {
    fail("missing list param")
  }
  assert_eq(array_type, "array")
  // untyped: arrow 一次 + risky 的未知参数一次
  let reasons : Array[String] = []
  for item in untyped {
    match item {
      Object(map) =>
        match map.get("reason") {
          Some(String(reason)) => reasons.push(reason)
          _ => ()
        }
      _ => ()
    }
  }
  assert_true(reasons.contains("arrow-params-untyped"))
  assert_true(reasons.contains("type-unknown"))
  // CORE-010：union / 交叉 / 泛型类型必须落 unknown（Json），箭头参数名要清洗
  let src2 = "export function pick(x: string | number) { return x; }\nexport function inter(x: Foo & Bar) { return x; }\nexport function generic(items: Array<string>) { return items; }\nexport const up = (text: string) => text;\n"
  let ir2_text = @model.extract_ir(
    unit="demo2",
    entry="demo2.ts",
    source=src2,
    moon_version="0.1.20261207",
  )
  let ir2 = @json.parse(ir2_text.clamped_view())
  guard ir2 is { "exports": Array(ex2), "untyped": Array(un2), .. } else {
    fail("bad ir2 shape")
  }
  assert_eq(ex2.length(), 4)
  guard ex2[0] is { "params": Array(p20), .. } else { fail("missing pick") }
  guard p20[0] is { "ts_type": String(t20), .. } else {
    fail("missing pick param")
  }
  assert_eq(t20, "unknown")
  guard ex2[1] is { "params": Array(p21), .. } else { fail("missing inter") }
  guard p21[0] is { "ts_type": String(t21), .. } else {
    fail("missing inter param")
  }
  assert_eq(t21, "unknown")
  guard ex2[2] is { "params": Array(p22), .. } else { fail("missing generic") }
  guard p22[0] is { "ts_type": String(t22), .. } else {
    fail("missing generic param")
  }
  assert_eq(t22, "unknown")
  guard ex2[3] is { "params": Array(p23), .. } else { fail("missing up") }
  guard p23[0] is { "name": String(n23), "ts_type": String(t23), .. } else {
    fail("missing up param")
  }
  assert_eq(n23, "text")
  assert_eq(t23, "unknown")
  assert_true(un2.length() >= 4)
}

///|
test "BI-15/BI-16 MoonBit 提取器：export class 的 constructor 与方法" {
  let src = "export class Counter {\n  constructor(start = 0) {\n    this.value = start;\n  }\n  inc(step: number) {\n    return this.value;\n  }\n  label() {\n    return \"x\";\n  }\n}\n"
  let ir_text = @model.extract_ir(
    unit="c",
    entry="counter.js",
    source=src,
    moon_version="0.1.20261207",
  )
  let ir = @json.parse(ir_text.clamped_view())
  guard ir
    is { "source": { "lang": String(lang), .. }, "classes": Array(classes), .. } else {
    fail("bad class ir")
  }
  assert_eq(lang, "js")
  assert_eq(classes.length(), 1)
  guard classes[0]
    is {
      "name": String(name),
      "constructor": Array(ctor),
      "methods": Array(methods),
      ..
    } else {
    fail("bad class")
  }
  assert_eq(name, "Counter")
  assert_eq(ctor.length(), 1)
  assert_eq(methods.length(), 2)
}
