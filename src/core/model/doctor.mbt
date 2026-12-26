///|
/// IP-36 / CS-48：`doctor` 的纯函数层——环境自检（moon/node/目标/环境变量/当前目录）。
/// 必需项（moon、targets、current_dir）任一失败 → 退出码 1；optional 项（node、env）失败不阻断。

///|
pub struct DoctorCheck(String, Bool, Bool, String)

///|
pub fn DoctorCheck::name(self : DoctorCheck) -> String {
  self.0
}

///|
pub fn DoctorCheck::required(self : DoctorCheck) -> Bool {
  self.1
}

///|
pub fn DoctorCheck::ok(self : DoctorCheck) -> Bool {
  self.2
}

///|
pub fn DoctorCheck::detail(self : DoctorCheck) -> String {
  self.3
}

///|
pub fn doctor_checks(
  moon~ : String,
  node~ : String,
  targets~ : Array[String],
  offline~ : Bool,
  env_detail~ : String,
  cwd~ : String,
) -> Array[DoctorCheck] {
  let checks : Array[DoctorCheck] = []
  let moon_ok = !moon.trim().is_empty() && moon != "unknown"
  checks.push(
    DoctorCheck(
      "moon",
      true,
      moon_ok,
      if moon_ok {
        moon
      } else {
        "未探测到 moon 版本（检查 PATH，或用 MBT_ANY_MOON_VERSION 覆盖）"
      },
    ),
  )
  let node_ok = !node.trim().is_empty()
  checks.push(
    DoctorCheck(
      "node",
      false,
      node_ok,
      if node_ok {
        node
      } else {
        "未找到 node（仅 .js/.mjs/.cjs 端口/前端需要；native 端口不需要）"
      },
    ),
  )
  let targets_ok = targets.length() > 0
  checks.push(
    DoctorCheck(
      "targets",
      true,
      targets_ok,
      if targets_ok {
        targets.join(",")
      } else {
        "没有可用后端"
      },
    ),
  )
  checks.push(
    DoctorCheck(
      "env",
      false,
      true,
      if env_detail.is_empty() {
        "none"
      } else {
        env_detail
      },
    ),
  )
  let cwd_ok = !cwd.trim().is_empty()
  checks.push(
    DoctorCheck(
      "cwd",
      true,
      cwd_ok,
      if cwd_ok {
        cwd
      } else {
        "无法读取当前目录（@env.current_dir 返回空）"
      },
    ),
  )
  ignore(offline)
  checks
}

///|
/// 必需检查是否全部通过（false → CLI 退出码 1）。
pub fn doctor_required_ok(checks : Array[DoctorCheck]) -> Bool {
  for check in checks {
    if check.required() && !check.ok() {
      return false
    }
  }
  true
}

///|
/// `doctor@1`：`{schema, version, targets_supported, offline, checks:[{name, required, ok, detail}]}`。
pub fn doctor_json(
  moon~ : String,
  mbt_any~ : String,
  node~ : String,
  targets_supported~ : Array[String],
  offline~ : Bool,
  env_detail~ : String,
  cwd~ : String,
) -> Json {
  let checks = doctor_checks(
    moon~,
    node~,
    targets=targets_supported,
    offline~,
    env_detail~,
    cwd~,
  )
  let items : Array[Json] = []
  for check in checks {
    let item : Map[String, Json] = Map([])
    item["name"] = Json::string(check.name())
    item["required"] = Json::boolean(check.required())
    item["ok"] = Json::boolean(check.ok())
    item["detail"] = Json::string(check.detail())
    items.push(Json::object(item))
  }
  let targets : Array[Json] = []
  for target in targets_supported {
    targets.push(Json::string(target))
  }
  let top : Map[String, Json] = Map([])
  top["schema"] = Json::string("moonbit-anything/doctor@1")
  top["version"] = Json::string(mbt_any)
  top["targets_supported"] = Json::array(targets)
  top["offline"] = Json::boolean(offline)
  top["checks"] = Json::array(items)
  Json::object(top)
}

///|
/// 人读逐行检查结果：`[ok|fail] <name> (<required|optional>): <detail>`。
pub fn doctor_summary_lines(checks : Array[DoctorCheck]) -> Array[String] {
  let lines : Array[String] = []
  for check in checks {
    let mark = if check.ok() { "ok" } else { "fail" }
    let kind = if check.required() { "required" } else { "optional" }
    lines.push(
      "[" + mark + "] " + check.name() + " (" + kind + "): " + check.detail(),
    )
  }
  lines
}
