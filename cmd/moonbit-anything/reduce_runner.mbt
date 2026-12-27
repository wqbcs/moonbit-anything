///|
/// fuzz 归约（IP-12 / RD-01…RD-07，借鉴 moonsmith 的"候选 → 独立确认 → 保留证据"流程 [S-43]）：
/// 在 CLI 侧用内建回放器作为 oracle（对两侧各跑一次单-item 计划，比较 expect），
/// 把分歧输入缩到最小（argv 删除 → argv 文本 ddmin → stdin ddmin → 独立确认）。
enum ReduceTarget {
  ArgvArg(Int32)
  Stdin
}

///|
struct ReduceState {
  mut current : @model.ReduceInput
  mut evaluations : Int32
  budget : Int32
  tolerance : Double
  strict : Bool
  watch_files : Array[String]
  cwd : String
  env : Map[String, String]
  roots : @model.PathRoots
  steps : Array[(String, @model.ReduceInput, Bool)]
}

///|
/// 归约结果：字段顺序 json, diverges, confirmed, evaluations, budget
struct ReduceResult(Json, Bool, Bool, Int32, Int32)

///|
fn ReduceState::new(
  src : @model.ReduceInput,
  budget : Int32,
  tolerance : Double,
  strict : Bool,
  watch_files : Array[String],
  cwd : String,
  env : Map[String, String],
  roots : @model.PathRoots,
) -> ReduceState {
  let steps : Array[(String, @model.ReduceInput, Bool)] = []
  {
    current: src,
    evaluations: 0,
    budget,
    tolerance,
    strict,
    watch_files,
    cwd,
    env,
    roots,
    steps,
  }
}

///|
fn reduce_target_text(
  input : @model.ReduceInput,
  target : ReduceTarget,
) -> String {
  match target {
    ArgvArg(i) => {
      let argv = input.argv()
      if i >= 0 && i < argv.length() {
        argv[i]
      } else {
        ""
      }
    }
    Stdin => input.stdin_text()
  }
}

///|
fn reduce_apply_text(
  input : @model.ReduceInput,
  target : ReduceTarget,
  text : String,
) -> @model.ReduceInput {
  match target {
    ArgvArg(i) => @model.replace_argv_arg(input, i, text)
    Stdin => @model.with_stdin(input, text)
  }
}

///|
/// RD-04：单次候选评估——对两侧各跑一次单-item 计划，比较 expect；记录步骤并计数。
async fn reduce_try(
  st : ReduceState,
  recording_text : String,
  header_line : String,
  original_entry : String,
  port_entry : String,
  timeout_ms : Int32,
  phase : String,
  candidate : @model.ReduceInput,
) -> Bool {
  if st.evaluations >= st.budget {
    return false
  }
  st.evaluations = st.evaluations + 1
  let plan = @model.reduce_plan_text(
    header_line,
    candidate,
    cwd=st.cwd,
    env=st.env,
  ) catch {
    err => die_engine(err)
  }
  let original_lines = @harness.replay_plan_native(
    recording_text,
    plan,
    original_entry,
    timeout_ms,
    watch_files=st.watch_files,
    roots=st.roots,
  ) catch {
    err => die_engine(err)
  }
  let port_lines = @harness.replay_plan_native(
    recording_text,
    plan,
    port_entry,
    timeout_ms,
    watch_files=st.watch_files,
    roots=st.roots,
  ) catch {
    err => die_engine(err)
  }
  let diverges = if original_lines.length() > 1 && port_lines.length() > 1 {
    match
      (
        @model.expect_of_observed_line(original_lines[1]),
        @model.expect_of_observed_line(port_lines[1]),
      ) {
      (Some(a), Some(b)) =>
        @model.expects_differ(a, b, tolerance=st.tolerance, strict=st.strict)
      _ => false
    }
  } else {
    false
  }
  st.steps.push((phase, candidate, diverges))
  if diverges {
    st.current = candidate
  }
  diverges
}

///|
/// RD-06：对当前 argv 元素或 stdin 做 ddmin（按码点切块删除；预算耗尽即停）。
async fn reduce_shrink_text(
  st : ReduceState,
  recording_text : String,
  header_line : String,
  original_entry : String,
  port_entry : String,
  timeout_ms : Int32,
  phase : String,
  target : ReduceTarget,
) -> Unit {
  let initial = reduce_target_text(st.current, target)
  let chars = initial.to_array()
  let mut units : Array[String] = []
  for ch in chars {
    units.push(String::from_array([ch]))
  }
  let mut n = 2
  while units.length() > 0 && st.evaluations < st.budget {
    let len = units.length()
    let granularity = if n > len { len } else { n }
    let mut changed = false
    let mut i = 0
    while i < granularity && st.evaluations < st.budget {
      let start = len * i / granularity
      let end = len * (i + 1) / granularity
      if start == end {
        i = i + 1
        continue
      }
      let rest : Array[String] = []
      let mut j = 0
      while j < len {
        if j < start || j >= end {
          rest.push(units[j])
        }
        j = j + 1
      }
      let candidate = reduce_apply_text(st.current, target, rest.join(""))
      if reduce_try(
          st, recording_text, header_line, original_entry, port_entry, timeout_ms,
          phase, candidate,
        ) {
        units = rest
        changed = true
        if n > 2 {
          n = n - 1
        }
        break
      }
      i = i + 1
    }
    if !changed {
      if granularity >= len {
        break
      }
      let next_n = n * 2
      n = if next_n > len { len } else { next_n }
    }
  }
}

///|
/// RD-01…RD-07 主流程：取计划中首个分歧项，逐步缩小并独立确认。
async fn reduce_plan_divergence(
  unit : String,
  recording_text : String,
  items : Array[@model.PlanItem],
  original_lines : Array[String],
  port_lines : Array[String],
  original_entry : String,
  port_entry : String,
  timeout_ms : Int32,
  budget : Int32,
  tolerance : Double,
  strict : Bool,
  watch_files : Array[String],
  roots : @model.PathRoots,
) -> ReduceResult {
  let recording_lines = @model.split_text_lines(recording_text)
  let header_line = if recording_lines.length() == 0 {
    ""
  } else {
    recording_lines[0]
  }
  let mut source : @model.ReduceInput? = None
  let mut source_cwd = "."
  let mut source_env : Map[String, String] = Map([])
  let mut found = false
  let mut i = 0
  while i < items.length() && !found {
    let oi = i + 1
    if oi < original_lines.length() && oi < port_lines.length() {
      match
        (
          @model.expect_of_observed_line(original_lines[oi]),
          @model.expect_of_observed_line(port_lines[oi]),
        ) {
        (Some(a), Some(b)) =>
          if @model.expects_differ(a, b, tolerance~, strict~) {
            let item = items[i]
            source = Some(
              @model.ReduceInput::new(item.argv(), item.stdin_text()),
            )
            source_cwd = item.cwd()
            source_env = item.env()
            found = true
          }
        _ => ()
      }
    }
    i = i + 1
  }
  match source {
    None => {
      let empty = @model.ReduceInput::new([], "")
      let json = @model.reduction_json(
        unit~,
        source=empty,
        reduced=empty,
        diverges=false,
        confirmed=false,
        evaluations=0,
        budget~,
        budget_exhausted=false,
        steps=[],
      )
      ReduceResult(json, false, false, 0, budget)
    }
    Some(src) => {
      let st = ReduceState::new(
        src, budget, tolerance, strict, watch_files, source_cwd, source_env, roots,
      )
      // Phase 1：先试一把删光 argv（若仍分歧，直接省掉逐项删除）
      if st.current.argv().length() > 0 && st.evaluations < budget {
        let emptied = @model.ReduceInput::new([], st.current.stdin_text())
        let _ = reduce_try(
          st, recording_text, header_line, original_entry, port_entry, timeout_ms,
          "argv-drop", emptied,
        )
      }
      // Phase 2：逐个尝试删除 argv 元素
      let mut idx = 0
      while idx < st.current.argv().length() && st.evaluations < st.budget {
        let cand = @model.drop_argv(st.current, idx)
        let accepted = reduce_try(
          st, recording_text, header_line, original_entry, port_entry, timeout_ms,
          "argv-drop", cand,
        )
        if !accepted {
          idx = idx + 1
        }
      }
      // Phase 3：缩小剩余 argv 文本
      let mut arg_index = 0
      while arg_index < st.current.argv().length() && st.evaluations < budget {
        reduce_shrink_text(
          st,
          recording_text,
          header_line,
          original_entry,
          port_entry,
          timeout_ms,
          "argv-shrink",
          ArgvArg(arg_index),
        )
        arg_index = arg_index + 1
      }
      // Phase 4：缩小 stdin 文本
      if st.evaluations < budget {
        reduce_shrink_text(
          st,
          recording_text,
          header_line,
          original_entry,
          port_entry,
          timeout_ms,
          "stdin-shrink",
          Stdin,
        )
      }
      // Phase 5：独立确认（对缩小后的候选重新跑一次）
      let exhausted = st.evaluations >= budget
      let mut confirmed = false
      if st.evaluations < budget {
        confirmed = reduce_try(
          st,
          recording_text,
          header_line,
          original_entry,
          port_entry,
          timeout_ms,
          "confirm-reduced",
          st.current,
        )
      }
      let final_exhausted = exhausted || st.evaluations >= budget
      let json = @model.reduction_json(
        unit~,
        source=src,
        reduced=st.current,
        diverges=true,
        confirmed~,
        evaluations=st.evaluations,
        budget~,
        budget_exhausted=final_exhausted,
        steps=st.steps,
      )
      ReduceResult(json, true, confirmed, st.evaluations, budget)
    }
  }
}

///|
/// W22 / RD-08…RD-11：HTTP 归约状态。
struct HttpReduceState {
  mut current : @model.HttpReduceRequest
  mut evaluations : Int32
  budget : Int32
  tolerance : Double
  strict : Bool
  steps : Array[(String, @model.HttpReduceRequest, Bool)]
}

///|
fn HttpReduceState::new(
  src : @model.HttpReduceRequest,
  budget : Int32,
  tolerance : Double,
  strict : Bool,
) -> HttpReduceState {
  let steps : Array[(String, @model.HttpReduceRequest, Bool)] = []
  { current: src, evaluations: 0, budget, tolerance, strict, steps, }
}

///|
/// RD-09：HTTP 单候选评估（两侧各跑一次单-item kind=http 计划，比较 expect）。
async fn http_reduce_try(
  st : HttpReduceState,
  recording_text : String,
  header_line : String,
  original_entry : String,
  port_entry : String,
  timeout_ms : Int32,
  phase : String,
  candidate : @model.HttpReduceRequest,
) -> Bool {
  if st.evaluations >= st.budget {
    return false
  }
  st.evaluations = st.evaluations + 1
  let plan = @model.http_reduce_plan_text(header_line, candidate) catch {
    err => die_engine(err)
  }
  let original_lines = @harness.replay_plan_native(
    recording_text, plan, original_entry, timeout_ms,
  ) catch {
    err => die_engine(err)
  }
  let port_lines = @harness.replay_plan_native(
    recording_text, plan, port_entry, timeout_ms,
  ) catch {
    err => die_engine(err)
  }
  let diverges = if original_lines.length() > 1 && port_lines.length() > 1 {
    match
      (
        @model.expect_of_observed_line(original_lines[1]),
        @model.expect_of_observed_line(port_lines[1]),
      ) {
      (Some(a), Some(b)) =>
        @model.expects_differ(a, b, tolerance=st.tolerance, strict=st.strict)
      _ => false
    }
  } else {
    false
  }
  st.steps.push((phase, candidate, diverges))
  if diverges {
    st.current = candidate
  }
  diverges
}

///|
/// RD-10：body 文本按码点 ddmin（粒度 2→翻倍，预算受限）；最后尝试清空。
async fn http_reduce_shrink_body(
  st : HttpReduceState,
  recording_text : String,
  header_line : String,
  original_entry : String,
  port_entry : String,
  timeout_ms : Int32,
) -> Unit {
  let initial = st.current.body()
  let chars = initial.to_array()
  let units : Array[String] = []
  for ch in chars {
    units.push(String::from_array([ch]))
  }
  let mut current_units = units
  let mut n = 2
  while current_units.length() > 0 && st.evaluations < st.budget {
    let len = current_units.length()
    let granularity = if n > len { len } else { n }
    let mut changed = false
    let mut i = 0
    while i < granularity && st.evaluations < st.budget {
      let start = len * i / granularity
      let end = len * (i + 1) / granularity
      if start == end {
        i = i + 1
        continue
      }
      let rest : Array[String] = []
      let mut j = 0
      while j < len {
        if j < start || j >= end {
          rest.push(current_units[j])
        }
        j = j + 1
      }
      let candidate = @model.http_reduce_with_body(st.current, rest.join(""))
      if http_reduce_try(
          st, recording_text, header_line, original_entry, port_entry, timeout_ms,
          "body-shrink", candidate,
        ) {
        current_units = rest
        changed = true
        if n > 2 {
          n = n - 1
        }
        break
      }
      i = i + 1
    }
    if !changed {
      if granularity >= len {
        break
      }
      let next_n = n * 2
      n = if next_n > len { len } else { next_n }
    }
  }
  if st.current.body() != "" && st.evaluations < st.budget {
    let emptied = @model.http_reduce_with_body(st.current, "")
    let _ = http_reduce_try(
      st, recording_text, header_line, original_entry, port_entry, timeout_ms, "body-empty",
      emptied,
    )
  }
}

///|
/// RD-08…RD-11 主流程：取 HTTP 计划中首个分歧项，逐步简化请求并独立确认。
async fn reduce_http_plan_divergence(
  unit : String,
  recording_text : String,
  actions : Array[@model.HttpReplayAction],
  original_lines : Array[String],
  port_lines : Array[String],
  original_entry : String,
  port_entry : String,
  timeout_ms : Int32,
  budget : Int32,
  tolerance : Double,
  strict : Bool,
) -> ReduceResult {
  let recording_lines = @model.split_text_lines(recording_text)
  let header_line = if recording_lines.length() == 0 {
    ""
  } else {
    recording_lines[0]
  }
  let mut source : @model.HttpReduceRequest? = None
  let mut from_id = ""
  let mut found = false
  let mut i = 0
  while i < actions.length() && !found {
    let oi = i + 1
    if oi < original_lines.length() && oi < port_lines.length() {
      match
        (
          @model.expect_of_observed_line(original_lines[oi]),
          @model.expect_of_observed_line(port_lines[oi]),
        ) {
        (Some(a), Some(b)) =>
          if @model.expects_differ(a, b, tolerance~, strict~) {
            source = Some(@model.http_reduce_request_of_action(actions[i]))
            from_id = actions[i].from_id()
            found = true
          }
        _ => ()
      }
    }
    i = i + 1
  }
  match source {
    None => {
      let empty = @model.HttpReduceRequest::new("", "", [], "")
      let json = @model.http_reduction_json(
        unit~,
        source=empty,
        reduced=empty,
        diverges=false,
        confirmed=false,
        evaluations=0,
        budget~,
        budget_exhausted=false,
        steps=[],
      )
      ReduceResult(json, false, false, 0, budget)
    }
    Some(src) => {
      let st = HttpReduceState::new(src, budget, tolerance, strict)
      // Phase 1：body 码点 ddmin
      if st.evaluations < budget {
        http_reduce_shrink_body(
          st, recording_text, header_line, original_entry, port_entry, timeout_ms,
        )
      }
      // Phase 2：丢弃 headers
      if st.current.headers().length() > 0 && st.evaluations < budget {
        let dropped = @model.http_reduce_with_headers(st.current, [])
        let _ = http_reduce_try(
          st, recording_text, header_line, original_entry, port_entry, timeout_ms,
          "headers-drop", dropped,
        )
      }
      // Phase 3：去掉 URL 的 /__fuzz__ 变异后缀
      if st.evaluations < budget {
        let stripped = @model.http_reduce_strip_fuzz_url(st.current)
        if stripped.url() != st.current.url() {
          let _ = http_reduce_try(
            st, recording_text, header_line, original_entry, port_entry, timeout_ms,
            "url-restore", stripped,
          )
        }
      }
      // Phase 4：method 还原为录制原请求的方法
      if st.evaluations < budget && from_id != "" {
        match @model.http_recording_request(recording_text, from_id) {
          Some(orig) =>
            if orig.request_method() != st.current.request_method() {
              let restored = @model.http_reduce_with_method(
                st.current,
                orig.request_method(),
              )
              let _ = http_reduce_try(
                st, recording_text, header_line, original_entry, port_entry, timeout_ms,
                "method-restore", restored,
              )
            }
          None => ()
        }
      }
      // Phase 5：独立确认
      let exhausted = st.evaluations >= budget
      let mut confirmed = false
      if st.evaluations < budget {
        confirmed = http_reduce_try(
          st,
          recording_text,
          header_line,
          original_entry,
          port_entry,
          timeout_ms,
          "confirm-reduced",
          st.current,
        )
      }
      let final_exhausted = exhausted || st.evaluations >= budget
      let json = @model.http_reduction_json(
        unit~,
        source=src,
        reduced=st.current,
        diverges=true,
        confirmed~,
        evaluations=st.evaluations,
        budget~,
        budget_exhausted=final_exhausted,
        steps=st.steps,
      )
      ReduceResult(json, true, confirmed, st.evaluations, budget)
    }
  }
}

///|
/// IP-30 / RD-12…RD-15：stateful 归约状态（候选 = 状态项数组）。
struct StatefulReduceState {
  mut current : Array[@model.StatefulAction]
  mut evaluations : Int32
  budget : Int32
  tolerance : Double
  strict : Bool
  steps : Array[(String, Array[@model.StatefulAction], Bool)]
}

///|
fn StatefulReduceState::new(
  src : Array[@model.StatefulAction],
  budget : Int32,
  tolerance : Double,
  strict : Bool,
) -> StatefulReduceState {
  let steps : Array[(String, Array[@model.StatefulAction], Bool)] = []
  { current: src, evaluations: 0, budget, tolerance, strict, steps, }
}

///|
/// RD-13：stateful 单候选评估（两侧各跑一次候选状态计划，任一行 expect 分歧即分歧）。
async fn stateful_reduce_try(
  st : StatefulReduceState,
  recording_text : String,
  header_line : String,
  original_entry : String,
  port_entry : String,
  timeout_ms : Int32,
  phase : String,
  candidate : Array[@model.StatefulAction],
) -> Bool {
  if st.evaluations >= st.budget || candidate.length() == 0 {
    return false
  }
  st.evaluations = st.evaluations + 1
  let plan = @model.stateful_reduce_plan_text(header_line, candidate) catch {
    err => die_engine(err)
  }
  let original_lines = @harness.replay_plan_native(
    recording_text, plan, original_entry, timeout_ms,
  ) catch {
    err => die_engine(err)
  }
  let port_lines = @harness.replay_plan_native(
    recording_text, plan, port_entry, timeout_ms,
  ) catch {
    err => die_engine(err)
  }
  let diverges = @model.stateful_plan_diverges(
    original_lines,
    port_lines,
    tolerance=st.tolerance,
    strict=st.strict,
  )
  st.steps.push((phase, candidate, diverges))
  if diverges {
    st.current = candidate
  }
  diverges
}

///|
/// RD-12 / RD-14：stateful 计划归约主流程——初始有分歧时：
/// ① 贪心删除状态项（保留仍分歧的最小子集，至少 1 项）；
/// ② 逐项缩 args（末尾删除直到不可删，再尝试把字符串参数置空）；
/// ③ 独立确认（confirm-reduced）；预算耗尽即停。
async fn reduce_stateful_plan_divergence(
  unit : String,
  recording_text : String,
  actions : Array[@model.StatefulAction],
  original_lines : Array[String],
  port_lines : Array[String],
  original_entry : String,
  port_entry : String,
  timeout_ms : Int32,
  budget : Int32,
  tolerance : Double,
  strict : Bool,
) -> ReduceResult {
  let recording_lines = @model.split_text_lines(recording_text)
  let header_line = if recording_lines.length() == 0 {
    ""
  } else {
    recording_lines[0]
  }
  if !@model.stateful_plan_diverges(
      original_lines,
      port_lines,
      tolerance~,
      strict~,
    ) {
    let json = @model.stateful_reduction_json(
      unit~,
      source_items=actions,
      reduced_items=actions,
      diverges=false,
      confirmed=false,
      evaluations=0,
      budget~,
      budget_exhausted=false,
      steps=[],
    )
    return ReduceResult(json, false, false, 0, budget)
  }
  let st = StatefulReduceState::new(actions, budget, tolerance, strict)
  // Phase 1：贪心删除状态项（删除后仍分歧才接受；至少保留 1 项）
  let mut changed = true
  while changed && st.evaluations < budget {
    changed = false
    let mut i = 0
    while i < st.current.length() && st.evaluations < budget {
      if st.current.length() <= 1 {
        break
      }
      let candidate = @model.stateful_reduce_drop_item(st.current, i)
      if stateful_reduce_try(
          st, recording_text, header_line, original_entry, port_entry, timeout_ms,
          "drop-item", candidate,
        ) {
        changed = true
      } else {
        i = i + 1
      }
    }
  }
  // Phase 2：缩 args——末尾删除，之后尝试把字符串参数置空
  let mut index = 0
  while index < st.current.length() && st.evaluations < budget {
    let mut shrinking = true
    while shrinking && st.evaluations < budget {
      let current_args = @model.stateful_reduce_item_args(st.current[index])
      if current_args.length() == 0 {
        shrinking = false
      } else {
        let next : Array[Json] = []
        let mut k = 0
        while k + 1 < current_args.length() {
          next.push(current_args[k])
          k = k + 1
        }
        let candidate = @model.stateful_reduce_with_args(
          st.current,
          index,
          next,
        )
        if stateful_reduce_try(
            st, recording_text, header_line, original_entry, port_entry, timeout_ms,
            "arg-drop", candidate,
          ) {

        } else {
          shrinking = false
        }
      }
    }
    let mut arg_index = 0
    while st.evaluations < budget {
      let current_args = @model.stateful_reduce_item_args(st.current[index])
      if arg_index >= current_args.length() {
        break
      }
      match current_args[arg_index] {
        String(text) =>
          if !text.is_empty() {
            let replaced : Array[Json] = []
            let mut m = 0
            while m < current_args.length() {
              if m == arg_index {
                replaced.push(Json::string(""))
              } else {
                replaced.push(current_args[m])
              }
              m = m + 1
            }
            let candidate = @model.stateful_reduce_with_args(
              st.current,
              index,
              replaced,
            )
            let _ = stateful_reduce_try(
              st, recording_text, header_line, original_entry, port_entry, timeout_ms,
              "arg-empty", candidate,
            )
          }
        _ => ()
      }
      arg_index = arg_index + 1
    }
    index = index + 1
  }
  // Phase 3：独立确认
  let exhausted = st.evaluations >= budget
  let mut confirmed = false
  if st.evaluations < budget {
    confirmed = stateful_reduce_try(
      st,
      recording_text,
      header_line,
      original_entry,
      port_entry,
      timeout_ms,
      "confirm-reduced",
      st.current,
    )
  }
  let final_exhausted = exhausted || st.evaluations >= budget
  let json = @model.stateful_reduction_json(
    unit~,
    source_items=actions,
    reduced_items=st.current,
    diverges=true,
    confirmed~,
    evaluations=st.evaluations,
    budget~,
    budget_exhausted=final_exhausted,
    steps=st.steps,
  )
  ReduceResult(json, true, confirmed, st.evaluations, budget)
}
