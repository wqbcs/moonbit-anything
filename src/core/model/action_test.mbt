///|
fn actions_status(lines : Array[String]) -> Int32 {
  try {
    let _ = @model.parse_actions(lines)
    0
  } catch {
    err => err.exit_code()
  }
}

///|
test "RF-10/RF-12 合法动作序列解析成功" {
  let lines : Array[String] = [
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}", "{\"t\":\"http\",\"id\":\"c0002\",\"input\":{},\"expect\":{}}",
    "{\"t\":\"ctor\",\"id\":\"c0003\",\"input\":{\"class\":\"C\"},\"expect\":{\"ok\":true,\"handle\":\"h1\"}}",
    "{\"t\":\"method\",\"id\":\"c0004\",\"input\":{\"handle\":\"h1\",\"method\":\"m\"},\"expect\":{\"ok\":1}}",
  ]
  assert_eq(actions_status(lines), 0)
  let actions = @model.parse_actions(lines)
  assert_eq(actions.length(), 4)
  assert_eq(actions[0].id(), "c0001")
  assert_eq(actions[3].kind(), "method")
}

///|
test "RF-11 未知 t 必须被拒" {
  assert_eq(
    actions_status(["{\"t\":\"panic\",\"id\":\"c0001\",\"expect\":{}}"]),
    4,
  )
}

///|
test "RF-12 缺少 expect 必须被拒" {
  assert_eq(
    actions_status(["{\"t\":\"call\",\"id\":\"c0001\",\"input\":{}}"]),
    4,
  )
}

///|
test "RF-10 id 必须递增且唯一" {
  assert_eq(
    actions_status([
      "{\"t\":\"call\",\"id\":\"c0002\",\"expect\":{\"exit\":0}}", "{\"t\":\"call\",\"id\":\"c0001\",\"expect\":{\"exit\":0}}",
    ]),
    4,
  )
  assert_eq(
    actions_status([
      "{\"t\":\"call\",\"id\":\"c0001\",\"expect\":{\"exit\":0}}", "{\"t\":\"call\",\"id\":\"c0001\",\"expect\":{\"exit\":0}}",
    ]),
    4,
  )
}

///|
test "RF-10 非法 id 形式必须被拒" {
  assert_false(@model.is_valid_action_id("c001"))
  assert_false(@model.is_valid_action_id("x0001"))
  assert_false(@model.is_valid_action_id("c00a1"))
  assert_true(@model.is_valid_action_id("c0001"))
  assert_true(@model.is_valid_action_id("c12345"))
}

///|
test "RF-05 空行必须被拒" {
  assert_eq(
    actions_status([
      "{\"t\":\"call\",\"id\":\"c0001\",\"expect\":{\"exit\":0}}", "   ",
    ]),
    4,
  )
}

///|
test "RF-12 expect 必须是对象" {
  assert_eq(
    actions_status(["{\"t\":\"call\",\"id\":\"c0001\",\"expect\":null}"]),
    4,
  )
  assert_eq(
    actions_status(["{\"t\":\"call\",\"id\":\"c0001\",\"expect\":1}"]),
    4,
  )
}

///|
test "RF-28 method 引用未建立的 handle 必须被拒" {
  let lines : Array[String] = [
    "{\"t\":\"method\",\"id\":\"c0001\",\"input\":{\"handle\":\"h9\",\"method\":\"m\"},\"expect\":{}}",
  ]
  assert_eq(actions_status(lines), 4)
}

///|
test "RF-28 ctor 缺少 expect.handle 必须被拒" {
  let lines : Array[String] = [
    "{\"t\":\"ctor\",\"id\":\"c0001\",\"input\":{\"class\":\"C\"},\"expect\":{\"ok\":true}}",
  ]
  assert_eq(actions_status(lines), 4)
}

///|
test "RF-27 ctor 缺 input.class 必须被拒" {
  assert_eq(
    actions_status([
      "{\"t\":\"ctor\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"ok\":true,\"handle\":\"h1\"}}",
    ]),
    4,
  )
}

///|
test "RF-27 method 缺 input.method 必须被拒" {
  assert_eq(
    actions_status([
      "{\"t\":\"ctor\",\"id\":\"c0001\",\"input\":{\"class\":\"C\"},\"expect\":{\"ok\":true,\"handle\":\"h1\"}}",
      "{\"t\":\"method\",\"id\":\"c0002\",\"input\":{\"handle\":\"h1\"},\"expect\":{}}",
    ]),
    4,
  )
}

///|
test "RF-28 handle 重复必须被拒" {
  assert_eq(
    actions_status([
      "{\"t\":\"ctor\",\"id\":\"c0001\",\"input\":{\"class\":\"C\"},\"expect\":{\"ok\":true,\"handle\":\"h1\"}}",
      "{\"t\":\"ctor\",\"id\":\"c0002\",\"input\":{\"class\":\"C\"},\"expect\":{\"ok\":true,\"handle\":\"h1\"}}",
    ]),
    4,
  )
}

///|
test "W50 / RF-13：call 动作的 expect.exit 必填且必须是整数" {
  assert_eq(
    actions_status(["{\"t\":\"call\",\"id\":\"c0001\",\"expect\":{\"exit\":0}}"]),
    0,
  )
  assert_eq(
    actions_status([
      "{\"t\":\"call\",\"id\":\"c0001\",\"expect\":{\"exit\":-9}}",
    ]),
    0,
  )
  assert_eq(
    actions_status(["{\"t\":\"call\",\"id\":\"c0001\",\"expect\":{}}"]),
    4,
  )
  assert_eq(
    actions_status([
      "{\"t\":\"call\",\"id\":\"c0001\",\"expect\":{\"stdout\":\"x\"}}",
    ]),
    4,
  )
  assert_eq(
    actions_status([
      "{\"t\":\"call\",\"id\":\"c0001\",\"expect\":{\"exit\":1.5}}",
    ]),
    4,
  )
  assert_eq(
    actions_status([
      "{\"t\":\"call\",\"id\":\"c0001\",\"expect\":{\"exit\":\"0\"}}",
    ]),
    4,
  )
  assert_eq(
    actions_status([
      "{\"t\":\"http\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"status\":200}}",
    ]),
    0,
  )
}
