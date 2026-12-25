///|
test "RF-30 识别五种哨兵" {
  assert_eq(
    @model.Sentinel::classify(@json.parse("{\"$undefined\":true}")).to_string(),
    "Undefined",
  )
  assert_eq(
    @model.Sentinel::classify(@json.parse("{\"$null\":true}")).to_string(),
    "Null",
  )
  assert_eq(
    @model.Sentinel::classify(@json.parse("{\"$nan\":true}")).to_string(),
    "Nan",
  )
  assert_eq(
    @model.Sentinel::classify(@json.parse("{\"$inf\":1}")).to_string(),
    "InfPositive",
  )
  assert_eq(
    @model.Sentinel::classify(@json.parse("{\"$inf\":-1}")).to_string(),
    "InfNegative",
  )
}

///|
test "RF-30 普通值不会被误判为哨兵" {
  assert_eq(@model.Sentinel::classify(@json.parse("null")).to_string(), "Plain")
  assert_eq(
    @model.Sentinel::classify(@json.parse("{\"$undefined\":false}")).to_string(),
    "Plain",
  )
  assert_eq(
    @model.Sentinel::classify(@json.parse("{\"$undefined\":true,\"x\":1}")).to_string(),
    "Plain",
  )
}

///|
test "VR-22 undefined 与 null 不等价" {
  let undefined = @model.Sentinel::classify(
    @json.parse("{\"$undefined\":true}"),
  )
  let null = @model.Sentinel::classify(@json.parse("{\"$null\":true}"))
  assert_true(undefined.equal(undefined))
  assert_true(null.equal(null))
  assert_false(undefined.equal(null))
  assert_false(null.equal(undefined))
}

///|
test "VR-23 NaN 与 ±inf 的相等规则" {
  let nan = @model.Sentinel::classify(@json.parse("{\"$nan\":true}"))
  let inf_pos = @model.Sentinel::classify(@json.parse("{\"$inf\":1}"))
  let inf_neg = @model.Sentinel::classify(@json.parse("{\"$inf\":-1}"))
  assert_true(nan.equal(nan))
  assert_true(inf_pos.equal(inf_pos))
  assert_false(inf_pos.equal(inf_neg))
  assert_false(nan.equal(inf_pos))
}

///|
test "RF-30 native target 只允许 undefined 与普通值" {
  assert_true(@model.Sentinel::Undefined.allowed_on_native())
  assert_true(@model.Sentinel::Plain.allowed_on_native())
  assert_false(@model.Sentinel::Null.allowed_on_native())
  assert_false(@model.Sentinel::Nan.allowed_on_native())
  assert_false(@model.Sentinel::InfPositive.allowed_on_native())
}

///|
test "Sentinel 不负责普通值相等（Plain vs Plain 为 false）" {
  let a = @model.Sentinel::classify(@json.parse("1"))
  let b = @model.Sentinel::classify(@json.parse("2"))
  assert_false(a.equal(b))
  assert_false(a.equal(@model.Sentinel::Plain))
}

///|
test "RF-30 $inf 只接受 ±1" {
  assert_eq(
    @model.Sentinel::classify(@json.parse("{\"$inf\":123}")).to_string(),
    "Plain",
  )
  assert_eq(
    @model.Sentinel::classify(@json.parse("{\"$inf\":0}")).to_string(),
    "Plain",
  )
}
