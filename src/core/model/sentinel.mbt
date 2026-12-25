///|
/// 跨语言哨兵（docs/03-spec/recording-format.md RF-30、verdict-rules.md VR-22）
pub(all) enum Sentinel {
  Undefined
  Null
  Nan
  InfPositive
  InfNegative
  Plain
}

///|
fn is_marker(obj : Map[String, Json], key : String) -> Bool {
  match obj.get(key) {
    Some(value) =>
      match value {
        True => true
        _ => false
      }
    None => false
  }
}

///|
/// 识别哨兵对象；普通对象一律视为 Plain（哨兵键必须唯一且值为 true）。
pub fn Sentinel::classify(value : Json) -> Sentinel {
  match value {
    Object(obj) => {
      let keys = obj.length()
      if keys == 1 {
        if is_marker(obj, "$undefined") {
          return Undefined
        }
        if is_marker(obj, "$null") {
          return Null
        }
        if is_marker(obj, "$nan") {
          return Nan
        }
        match obj.get("$inf") {
          Some(inner) =>
            match inner {
              Number(number, ..) =>
                if number == 1.0 {
                  return InfPositive
                } else if number == -1.0 {
                  return InfNegative
                }
              _ => ()
            }
          None => ()
        }
      }
      Plain
    }
    _ => Plain
  }
}

///|
/// VR-22：undefined 与 null 不等价；NaN 只与 NaN 相等；±inf 必须同号。
pub fn Sentinel::equal(self : Sentinel, other : Sentinel) -> Bool {
  match (self, other) {
    (Undefined, Undefined) => true
    (Null, Null) => true
    (Nan, Nan) => true
    (InfPositive, InfPositive) => true
    (InfNegative, InfNegative) => true
    // Plain 的值相等性由 compare_json 负责；哨兵层不得把任意两个普通值判为相等
    (Plain, Plain) => false
    _ => false
  }
}

///|
/// 哨兵在 `native` target 下是否允许作为 expect（RF-30：除 undefined 外不允许）。
pub fn Sentinel::allowed_on_native(self : Sentinel) -> Bool {
  match self {
    Undefined => true
    Plain => true
    _ => false
  }
}

///|
pub fn Sentinel::to_string(self : Sentinel) -> String {
  match self {
    Undefined => "Undefined"
    Null => "Null"
    Nan => "Nan"
    InfPositive => "InfPositive"
    InfNegative => "InfNegative"
    Plain => "Plain"
  }
}
