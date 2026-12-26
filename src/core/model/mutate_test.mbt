///|
test "CS-41 observed_mutants：call/http/stateful 字段变异均被 diff 检出" {
  let header =
    #|{"t":"header","schema":"moonbit-anything/recording@1","unit":"h","target":"js","entry":{},"pins":{"clock":"2026-01-01T00:00:00Z"}}
  let call_line =
    #|{"t":"call","id":"c0001","input":{},"expect":{"exit":0,"stdout":"ok","stderr":""}}
  let call_rec : Array[String] = [header, call_line]
  let call_mutants = @model.observed_mutants(call_line)
  assert_eq(call_mutants.map(p => p.0), ["exit+1", "stdout+", "stderr+"])
  for pair in call_mutants {
    let diffs = @model.diff_recordings(call_rec, [header, pair.1]) catch {
      _ => []
    }
    assert_true(diffs.length() > 0)
  }
  let http_line =
    #|{"t":"http","id":"c0001","expect":{"status":201,"headers":{"content-type":"application/json","date":"A"},"body":"{\"id\":1}"}}
  let http_rec : Array[String] = [header, http_line]
  let http_mutants = @model.observed_mutants(http_line)
  assert_eq(http_mutants.map(p => p.0), ["status+1", "headers-value", "body+"])
  for pair in http_mutants {
    let diffs = @model.diff_recordings(http_rec, [header, pair.1]) catch {
      _ => []
    }
    assert_true(diffs.length() > 0)
  }
  // 哈希形态 body：变异 sha256 也会被检出
  let hashed_line =
    #|{"t":"http","id":"c0002","expect":{"status":200,"headers":{},"body":{"sha256":"abc","bytes":2}}}
  let hashed_mutants = @model.observed_mutants(hashed_line)
  assert_eq(hashed_mutants.length(), 2)
  assert_eq(hashed_mutants[1].0, "body+")
  assert_true(hashed_mutants[1].1.contains("\"sha256\":\"0bc\""))
  // stateful：ok 翻转
  let ctor_line =
    #|{"t":"ctor","id":"c0001","input":{"class":"T"},"expect":{"ok":true,"handle":"h1"}}
  let ctor_mutants = @model.observed_mutants(ctor_line)
  assert_eq(ctor_mutants.map(p => p.0), ["ok-mutated"])
  // headers 变异选字典序最小键（content-type，非短键 date），不能被归一化吞掉
  let header_pick =
    #|{"t":"http","id":"c0009","expect":{"status":200,"headers":{"date":"A","content-type":"application/json"}}}
  let picked = @model.observed_mutants(header_pick)
  let mut header_found = false
  for p in picked {
    if p.0 == "headers-value" {
      header_found = p.1.contains("application/jsonMUTANT")
    }
  }
  assert_true(header_found)
}

///|
test "W63 / CS-68 observed_mutants：files-value 变异被 diff 检出" {
  let header =
    #|{"t":"header","schema":"moonbit-anything/recording@1","unit":"h","target":"js","entry":{},"pins":{"clock":"2026-01-01T00:00:00Z"}}
  let line =
    #|{"t":"call","id":"c0001","input":{},"expect":{"exit":0,"files":{"out/b.txt":"y","out/a.txt":"x"}}}
  let rec : Array[String] = [header, line]
  let mutants = @model.observed_mutants(line)
  assert_eq(mutants.map(p => p.0), ["exit+1", "files-value"])
  assert_true(mutants[1].1.contains("\"out/a.txt\":\"xMUTANT\""))
  assert_false(mutants[1].1.contains("\"out/b.txt\":\"yMUTANT\""))
  let diffs = @model.diff_recordings(rec, [header, mutants[1].1]) catch {
    _ => []
  }
  assert_true(diffs.length() > 0)
  // 空 files 对象无可变异字段（不生成 files-value）
  let empty_line =
    #|{"t":"call","id":"c0002","input":{},"expect":{"exit":0,"files":{}}}
  assert_eq(@model.observed_mutants(empty_line).map(p => p.0), ["exit+1"])
}

///|
test "CS-41 mutation_report_json 与 summary：baseline_ok / 存活清单" {
  let json = @model.mutation_report_json(
    unit="h",
    target="native",
    baseline_ok=true,
    cases=2,
    mutants=8,
    killed=7,
    survived=[("c0002", "body+")],
  )
  let text = json.stringify()
  assert_true(text.contains("\"schema\":\"moonbit-anything/mutation@1\""))
  assert_true(text.contains("\"baseline_ok\":true"))
  assert_true(text.contains("\"mutants\":8"))
  assert_true(text.contains("\"killed\":7"))
  assert_true(text.contains("\"survived\":1"))
  assert_true(text.contains("\"case_id\":\"c0002\""))
  assert_true(text.contains("\"mutant\":\"body+\""))
  assert_eq(
    @model.mutation_summary_line(
      unit="h",
      target="native",
      baseline_ok=true,
      mutants=8,
      killed=7,
      survived=1,
    ),
    "mutate: unit=h target=native mutants=8 killed=7 survived=1",
  )
  assert_true(
    @model.mutation_summary_line(
      unit="h",
      target="native",
      baseline_ok=false,
      mutants=0,
      killed=0,
      survived=0,
    ).contains("baseline=fail"),
  )
}
