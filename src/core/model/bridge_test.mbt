///|
fn bridge_recording() -> Array[String] {
  [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{\"argv\":[\"alpha-value-1\"]},\"expect\":{\"exit\":0,\"stdout\":\"alpha-value-1\"}}",
    "{\"t\":\"call\",\"id\":\"c0002\",\"input\":{},\"expect\":{\"exit\":0}}",
  ]
}

///|
test "BG-03/BG-05/BG-19 生成五个文件且每个 case 一个桩" {
  let files = @model.generate_port(bridge_recording(), unit="hello") catch {
    _ => []
  }
  assert_eq(files.length(), 5)
  let mut port = ""
  let mut err = ""
  let mut pkg = ""
  for file in files {
    if file.path() == "src/port.mbt" {
      port = file.content()
    }
    if file.path() == "src/error.mbt" {
      err = file.content()
    }
    if file.path() == "src/moon.pkg" {
      pkg = file.content()
    }
  }
  assert_true(port.contains("pub fn c0001("))
  assert_true(port.contains("pub fn c0002("))
  // BG-19：桩里 raise 的 EngineError / error_io 必须在生成物内定义，否则 BG-16 编译不成立
  assert_true(err.contains("pub suberror EngineError"))
  assert_true(err.contains("pub fn error_io(message : String) -> EngineError"))
  // BG-20：无人使用的 import 会触发 unused_package，pkg 只留提示注释
  // 用 contains 判定：`starts_with` 在新工具链上已弃用（`has_prefix`），
  // 旧工具链又没有 `has_prefix`，两边都要能编译。
  assert_true(pkg.contains("// 无外部依赖"))
  assert_true(pkg.contains("在此加"))
}

///|
test "BG-07 桩函数体必须是 raise 而不是默认返回" {
  let files = @model.generate_port(bridge_recording(), unit="hello") catch {
    _ => []
  }
  let mut port = ""
  for file in files {
    if file.path() == "src/port.mbt" {
      port = file.content()
    }
  }
  assert_true(port.contains("raise error_io"))
  assert_false(port.contains("Json::null()"))
}

///|
test "BG-04 生成物不得包含录制字面量" {
  let files = @model.generate_port(bridge_recording(), unit="hello") catch {
    _ => []
  }
  for file in files {
    assert_false(file.content().contains("alpha-value-1"))
  }
}

///|
fn sample_ir() -> String {
  "{\"schema\":\"moonbit-anything/bridge-ir@1\",\"unit\":\"text\",\"source\":{\"lang\":\"ts\",\"entry\":\"text.ts\",\"files\":[\"text.ts\"]},\"parser\":{\"name\":\"regex-extractor\",\"version\":\"0.1.0\"},\"toolchain\":{\"moon\":\"0.1.20260703\"},\"exports\":[{\"name\":\"slugify\",\"kind\":\"function\",\"file\":\"text.ts\",\"line\":1,\"params\":[{\"name\":\"input\",\"ts_type\":\"string\",\"optional\":false,\"rest\":false}],\"returns\":\"string\",\"is_async\":false,\"is_generator\":false,\"type_params\":[],\"raises\":[]}],\"classes\":[],\"errors\":[],\"untyped\":[]}"
}

///|
test "BI IR 驱动：函数名与参数类型映射" {
  let files = @model.generate_port_from_ir(sample_ir(), unit="text") catch {
    _ => []
  }
  let mut port = ""
  for file in files {
    if file.path() == "src/port.mbt" {
      port = file.content()
    }
  }
  assert_true(port.contains("pub fn slugify(input : String)"))
  assert_true(port.contains("raise error_io"))
  // BG-19：IR 路径同样要生成自洽的错误定义
  let mut has_err = false
  for file in files {
    if file.path() == "src/error.mbt" {
      has_err = true
    }
  }
  assert_true(has_err)
}

///|
test "BI IR schema 不匹配必须报错" {
  let status = try {
    let _ = @model.generate_port_from_ir("{\"schema\":\"x\"}", unit="text")
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 4)
}

///|
fn untyped_ir() -> String {
  "{\"schema\":\"moonbit-anything/bridge-ir@1\",\"unit\":\"t\",\"exports\":[],\"classes\":[],\"errors\":[],\"untyped\":[{\"where\":\"t:greet/name\",\"reason\":\"type-unknown\"}]}"
}

///|
test "BG-13 untyped 报告列出位置与原因" {
  let report = @model.untyped_report(untyped_ir()) catch { _ => "" }
  assert_true(report.contains("t:greet/name"))
  assert_true(report.contains("type-unknown"))
  assert_true(report.contains("请人工确认"))
}

///|
test "BG-13 没有 untyped 项时返回空串" {
  let clean = "{\"schema\":\"moonbit-anything/bridge-ir@1\",\"unit\":\"t\",\"exports\":[],\"classes\":[],\"errors\":[],\"untyped\":[]}"
  assert_eq(@model.untyped_report(clean) catch { _ => "x" }, "")
}

///|
fn class_ir() -> String {
  "{\"schema\":\"moonbit-anything/bridge-ir@1\",\"unit\":\"c\",\"exports\":[],\"errors\":[],\"untyped\":[],\"classes\":[{\"name\":\"Counter\",\"file\":\"c.ts\",\"line\":1,\"constructor\":[{\"name\":\"start\",\"ts_type\":\"number\",\"optional\":false,\"rest\":false}],\"methods\":[{\"name\":\"inc\",\"params\":[{\"name\":\"step\",\"ts_type\":\"number\",\"optional\":false,\"rest\":false}],\"returns\":\"unknown\",\"is_async\":false}]}]}"
}

///|
test "BG-15 class 生成 struct + 构造器 + 方法桩" {
  let files = @model.generate_port_from_ir(class_ir(), unit="c") catch {
    _ => []
  }
  let mut port = ""
  for file in files {
    if file.path() == "src/port.mbt" {
      port = file.content()
    }
  }
  assert_true(port.contains("pub struct Counter(Json)"))
  assert_true(port.contains("pub fn counter_new(start : Double)"))
  assert_true(
    port.contains("pub fn Counter::inc(self : Counter, step : Double)"),
  )
  assert_true(port.contains("raise error_io"))
}

///|
test "BG-15 全大写缩写类名转 snake（URLParser → url_parser）" {
  let ir = "{\"schema\":\"moonbit-anything/bridge-ir@1\",\"unit\":\"u\",\"exports\":[],\"errors\":[],\"untyped\":[],\"classes\":[{\"name\":\"URLParser\",\"file\":\"u.ts\",\"line\":1,\"constructor\":[],\"methods\":[{\"name\":\"parse\",\"params\":[],\"returns\":\"unknown\",\"is_async\":false}]}]}"
  let files = @model.generate_port_from_ir(ir, unit="u") catch { _ => [] }
  let mut port = ""
  for file in files {
    if file.path() == "src/port.mbt" {
      port = file.content()
    }
  }
  assert_true(port.contains("pub fn url_parser_new()"))
  assert_true(port.contains("pub struct URLParser(Json)"))
}

///|
fn hostile_ir() -> String {
  "{\"schema\":\"moonbit-anything/bridge-ir@1\",\"unit\":\"h\",\"exports\":[{\"name\":\"3d-render\",\"kind\":\"function\",\"params\":[]},{\"name\":\"3d-render\",\"kind\":\"function\",\"params\":[]}],\"errors\":[],\"untyped\":[],\"classes\":[{\"name\":\"3DThing\",\"file\":\"h.ts\",\"line\":1,\"constructor\":[],\"methods\":[{\"name\":\"doIt\",\"params\":[]},{\"name\":\"do-it\",\"params\":[]}]}]}"
}

///|
test "BG-15 非法标识符与重名必须被清洗/去重，生成物仍可解析" {
  let files = @model.generate_port_from_ir(hostile_ir(), unit="h") catch {
    _ => []
  }
  let mut port = ""
  for file in files {
    if file.path() == "src/port.mbt" {
      port = file.content()
    }
  }
  // 数字开头被加前缀，重名加 _2
  assert_true(port.contains("pub fn x3d_render"))
  assert_true(port.contains("x3d_render_2"))
  // 类型名首字母大写
  assert_true(port.contains("pub struct X3DThing(Json)"))
  // 方法名清洗后不重名
  assert_true(port.contains("::do_it("))
  assert_true(port.contains("::do_it_2("))
}

///|
test "CS-30 bridge --lang/--target 校验与 preferred_target 输出" {
  assert_eq(@model.resolve_bridge_lang(None), "js")
  assert_eq(@model.resolve_bridge_lang(Some("js")), "js")
  let lang_bad = try {
    ignore(@model.resolve_bridge_lang(Some("ts")))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(lang_bad, 2)
  assert_eq(@model.resolve_bridge_target(None), "js")
  assert_eq(@model.resolve_bridge_target(Some("native")), "native")
  let target_bad = try {
    ignore(@model.resolve_bridge_target(Some("wasm-gc")))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(target_bad, 2)
  let files = @model.generate_port(
    bridge_recording(),
    unit="hello",
    target="native",
  ) catch {
    _ => []
  }
  let mut mod_text = ""
  for file in files {
    if file.path() == "moon.mod" {
      mod_text = file.content()
    }
  }
  assert_true(mod_text.contains("preferred_target = \"native\""))
  let ir_files = @model.generate_port_from_ir(
    sample_ir(),
    unit="text",
    target="native",
  ) catch {
    _ => []
  }
  let mut ir_mod = ""
  for file in ir_files {
    if file.path() == "moon.mod" {
      ir_mod = file.content()
    }
  }
  assert_true(ir_mod.contains("preferred_target = \"native\""))
}

///|
test "BG-18 bridge 录制模式仅支持 call：http / stateful → InvalidFormat（4）" {
  let http_rec : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"h\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"http\",\"id\":\"c0001\",\"input\":{\"method\":\"GET\",\"url\":\"http://127.0.0.1:$PORT/x\"},\"expect\":{\"status\":200}}",
  ]
  let http_status = try {
    ignore(@model.generate_port(http_rec, unit="h"))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(http_status, 4)
  let stateful_rec : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"s\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"ctor\",\"id\":\"c0001\",\"input\":{\"class\":\"T\"},\"expect\":{\"ok\":true,\"handle\":\"h1\"}}",
  ]
  let stateful_status = try {
    ignore(@model.generate_port(stateful_rec, unit="s"))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(stateful_status, 4)
}

///|
/// W122 / CS-127：生成的 README 不得再指向已删除的 driver 脚本，应指引内建 replay。
test "W122 / CS-127 bridge README 指向内建 replay（不再提及已删除 driver）" {
  let files = @model.generate_port(bridge_recording(), unit="hello") catch {
    _ => []
  }
  let mut readme = ""
  for file in files {
    if file.path() == "README.md" {
      readme = file.content()
    }
  }
  assert_true(readme.contains("moonbit-anything replay"))
  assert_false(readme.contains("driver"))
  let ir_files = @model.generate_port_from_ir(sample_ir(), unit="text") catch {
    _ => []
  }
  let mut ir_readme = ""
  for file in ir_files {
    if file.path() == "README.md" {
      ir_readme = file.content()
    }
  }
  assert_true(ir_readme.contains("内建回放器"))
  assert_false(ir_readme.contains("driver"))
}

///|
/// W131 / CS-136：bridge --json 报告形状（schema/unit/target/source/out/files/untyped/manifest_updated）。
test "W131 / CS-136 bridge_report_json 形状" {
  let report = @model.bridge_report_json(
    unit="demo",
    target="native",
    source="ir",
    out="port",
    files=[
      "moon.mod", "src/moon.pkg", "src/port.mbt", "README.md", "UNTYPED.md",
    ],
    untyped=true,
    manifest_updated=true,
  )
  let text = report.stringify()
  assert_true(text.contains("\"schema\":\"moonbit-anything/bridge@1\""))
  assert_true(text.contains("\"unit\":\"demo\""))
  assert_true(text.contains("\"target\":\"native\""))
  assert_true(text.contains("\"source\":\"ir\""))
  assert_true(text.contains("\"out\":\"port\""))
  assert_true(text.contains("\"files\":[\"moon.mod\""))
  assert_true(text.contains("\"untyped\":true"))
  assert_true(text.contains("\"manifest_updated\":true"))
}
