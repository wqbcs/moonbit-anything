///|
test "CS-48 doctor_checks / doctor_required_ok：必需项失败阻断、optional 失败不阻断" {
  let all_ok = @model.doctor_checks(
    moon="0.1.20261218",
    node="24.18.0",
    targets=["js", "native"],
    offline=true,
    env_detail="none",
    cwd="D:/work",
  )
  assert_true(@model.doctor_required_ok(all_ok))
  assert_eq(all_ok.length(), 5)
  assert_eq(all_ok[0].name(), "moon")
  assert_true(all_ok[0].ok())
  assert_true(all_ok[0].required())
  assert_eq(all_ok[1].name(), "node")
  assert_true(all_ok[1].ok())
  assert_false(all_ok[1].required())
  // node 缺失：optional 失败，不阻断
  let no_node = @model.doctor_checks(
    moon="0.1.20261218",
    node="",
    targets=["js", "native"],
    offline=true,
    env_detail="none",
    cwd="D:/work",
  )
  assert_false(no_node[1].ok())
  assert_true(@model.doctor_required_ok(no_node))
  // moon 未探测（unknown）/空：必需失败 → 阻断
  let bad_moon = @model.doctor_checks(
    moon="unknown",
    node="24.18.0",
    targets=["js", "native"],
    offline=true,
    env_detail="none",
    cwd="D:/work",
  )
  assert_false(bad_moon[0].ok())
  assert_false(@model.doctor_required_ok(bad_moon))
  let empty_moon = @model.doctor_checks(
    moon="",
    node="24.18.0",
    targets=["js", "native"],
    offline=true,
    env_detail="none",
    cwd="D:/work",
  )
  assert_false(@model.doctor_required_ok(empty_moon))
  // cwd 空：必需失败
  let bad_cwd = @model.doctor_checks(
    moon="0.1.20261218",
    node="24.18.0",
    targets=[],
    offline=true,
    env_detail="none",
    cwd="",
  )
  assert_false(bad_cwd[2].ok())
  assert_false(bad_cwd[4].ok())
  assert_false(@model.doctor_required_ok(bad_cwd))
}

///|
test "CS-48 doctor_json / doctor_summary_lines：形状与人读格式" {
  let json = @model.doctor_json(
    moon="0.1.20261218",
    mbt_any="0.0.1",
    node="24.18.0",
    targets_supported=["js", "native"],
    offline=false,
    env_detail="MBT_ANY_ROOT=.",
    cwd="D:/work",
  )
  guard json
    is {
      "schema": String(schema),
      "version": String(version),
      "targets_supported": Array(targets),
      "offline": False,
      "checks": Array(checks),
      ..
    } else {
    fail("doctor@1 shape")
  }
  assert_eq(schema, "moonbit-anything/doctor@1")
  assert_eq(version, "0.0.1")
  assert_eq(targets.length(), 2)
  assert_eq(checks.length(), 5)
  guard checks[0]
    is {
      "name": String(name),
      "required": True,
      "ok": True,
      "detail": String(detail),
      ..
    } else {
    fail("check 0 shape")
  }
  assert_eq(name, "moon")
  assert_eq(detail, "0.1.20261218")
  let checks_list = @model.doctor_checks(
    moon="unknown",
    node="",
    targets=["js"],
    offline=true,
    env_detail="",
    cwd="D:/work",
  )
  let lines = @model.doctor_summary_lines(checks_list)
  assert_eq(lines.length(), 5)
  assert_true(lines[0].has_prefix("[fail] moon (required): "))
  assert_true(lines[1].has_prefix("[fail] node (optional): "))
  assert_true(lines[2].has_prefix("[ok] targets (required): js"))
  assert_true(lines[3].contains("[ok] env (optional): none"))
}
