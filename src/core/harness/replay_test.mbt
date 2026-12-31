///|
/// DR-20/DR-22 协议错位（端口每请求多写一行）：与旧 driver 对齐——
/// 读完响应后若仍有已缓冲的额外行，当前动作保留，后续动作记 `protocol-desync`。
/// 需要 `node`（与被测 js 入口同一前置）；若环境中没有 node（spawn 失败），测试直接返回。
#cfg(target="native")
async test "DR-22 stateful 多写一行 → protocol-desync" {
  let recording = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"st\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}\n{\"t\":\"ctor\",\"id\":\"c0001\",\"input\":{\"class\":\"TextStats\",\"args\":[\"\\t\"]},\"expect\":{\"ok\":true,\"handle\":\"h1\"}}\n{\"t\":\"method\",\"id\":\"c0002\",\"input\":{\"handle\":\"h1\",\"method\":\"add\",\"args\":[\"a.b.c\"]},\"expect\":{\"ok\":1}}\n{\"t\":\"method\",\"id\":\"c0003\",\"input\":{\"handle\":\"h1\",\"method\":\"stats\",\"args\":[]},\"expect\":{\"ok\":{\"words\":1,\"lines\":1}}}\n"
  let dir = @fs.tmpdir(prefix="harness-stateful-") catch {
    _ => fail("tmpdir failed")
  }
  let port_path = dir + "/port.js"
  let port =
    #|import { createInterface } from "node:readline";
    #|const rl = createInterface({ input: process.stdin });
    #|let first = true;
    #|rl.on("line", () => {
    #|  if (first) {
    #|    first = false;
    #|    process.stdout.write(JSON.stringify({ ok: true, handle: "h1" }) + "\n" + JSON.stringify({ extra: true }) + "\n");
    #|  } else {
    #|    process.stdout.write(JSON.stringify({ ok: 1 }) + "\n");
    #|  }
    #|});
  @fs.write_text(port_path, port) catch {
    _ => fail("write port failed")
  }
  let lines = @harness.replay_to_observed_native(recording, port_path, 20000) catch {
    _ => fail("replay failed")
  }
  @fs.remove(dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  if lines.length() == 0 {
    fail("replay 未返回任何行")
  }
  if lines.length() > 1 && lines[1].contains("spawn-failed") {
    fail("需要 node 环境（spawn-failed）")
  }
  assert_eq(lines.length(), 4)
  assert_true(!lines[1].contains("protocol-desync"))
  assert_true(lines[2].contains("\"error\":\"protocol-desync\""))
  assert_true(lines[3].contains("\"error\":\"protocol-desync\""))
}

///|
/// CS-33 / DR-26…DR-30：HTTP 回放端到端——node 起一个读 `PORT` 的极简 HTTP 服务端口，
/// 重放两条 `t=http` 动作；无 node 环境（spawn-failed）跳过，不伪造通过。
#cfg(target="native")
async test "DR-28/DR-29 HTTP 回放：PORT 注入、$PORT 重写、status/headers/body" {
  let recording =
    #|{"t":"header","schema":"moonbit-anything/recording@1","unit":"hp","target":"js","entry":{},"pins":{"clock":"2026-01-01T00:00:00Z"}}
    #|{"t":"http","id":"c0001","input":{"method":"POST","url":"http://127.0.0.1:$PORT/posts","headers":{"content-type":"application/json"},"body":"{\"title\":\"a\"}"},"expect":{"status":201,"headers":{"content-type":"application/json"},"body":"{\"id\":1,\"title\":\"a\"}"}}
    #|{"t":"http","id":"c0002","input":{"method":"GET","url":"http://127.0.0.1:$PORT/posts/1","body":""},"expect":{"status":200,"headers":{"content-type":"application/json"},"body":"{\"id\":1,\"title\":\"a\"}"}}
  let dir = @fs.tmpdir(prefix="harness-http-") catch {
    _ => fail("tmpdir failed")
  }
  let port_path = dir + "/server.js"
  let server =
    #|import { createServer } from "node:http";
    #|const port = Number(process.env.PORT ?? "0");
    #|const server = createServer((req, res) => {
    #|  if (req.method === "POST" && req.url === "/posts") {
    #|    res.writeHead(201, { "content-type": "application/json" });
    #|    res.end('{"id":1,"title":"a"}');
    #|    return;
    #|  }
    #|  if (req.method === "GET" && req.url === "/posts/1") {
    #|    res.writeHead(200, { "content-type": "application/json" });
    #|    res.end('{"id":1,"title":"a"}');
    #|    return;
    #|  }
    #|  res.writeHead(404, { "content-type": "text/plain" });
    #|  res.end("not found");
    #|});
    #|server.listen(port, "127.0.0.1");
  @fs.write_text(port_path, server) catch {
    _ => fail("write port failed")
  }
  let lines = @harness.replay_to_observed_native(recording, port_path, 30000) catch {
    _ => fail("replay failed")
  }
  // 未开 --save-cases 的录制：请求体只有哈希，无法重放 → 显式 unreplayable-body（不猜明文）
  let hashed_recording =
    #|{"t":"header","schema":"moonbit-anything/recording@1","unit":"hp","target":"js","entry":{},"pins":{"clock":"2026-01-01T00:00:00Z"}}
    #|{"t":"http","id":"c0001","input":{"method":"POST","url":"http://127.0.0.1:$PORT/posts","body":{"sha256":"x","bytes":13}},"expect":{"status":201,"headers":{},"body":{"sha256":"y","bytes":17}}}
  let hashed_lines = @harness.replay_to_observed_native(
    hashed_recording, port_path, 30000,
  ) catch {
    _ => fail("replay failed")
  }
  // 计划驱动（DR-31）：kind=http 计划项经 PORT 端口服务重放
  let plan =
    #|{"schema":"moonbit-anything/input-set@1","unit":"hp","target":"js","items":[{"id":"c9001","kind":"http","method":"GET","url":"http://127.0.0.1:$PORT/posts/1"}]}
  let plan_lines = @harness.replay_plan_native(
    recording, plan, port_path, 30000,
  ) catch {
    _ => fail("replay failed")
  }
  @fs.remove(dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  if lines.length() == 0 {
    fail("replay 未返回任何行")
  }
  if lines.length() > 1 && lines[1].contains("spawn-failed") {
    fail("需要 node 环境（spawn-failed）")
  }
  assert_eq(lines.length(), 3)
  // W243：断言失败时把实到的 observed 行打出来，远端 flaky 可从日志直接判因
  if !lines[1].contains("\"status\":201") {
    fail("c0001 未返回 201：" + lines[1])
  }
  assert_true(lines[1].contains("\"content-type\":\"application/json\""))
  assert_true(
    lines[1].contains("\"body\":\"{\\\"id\\\":1,\\\"title\\\":\\\"a\\\"}\""),
  )
  assert_true(lines[2].contains("\"status\":200"))
  assert_true(!lines[1].contains("\"error\""))
  // W127 / CS-132：录制驱动 observed 不写 input（形状不变）
  assert_true(!lines[1].contains("\"input\""))
  if hashed_lines.length() == 0 {
    fail("replay 未返回任何行")
  }
  if hashed_lines.length() > 1 && hashed_lines[1].contains("spawn-failed") {
    fail("需要 node 环境（spawn-failed）")
  }
  assert_eq(hashed_lines.length(), 2)
  assert_true(hashed_lines[1].contains("\"error\":\"unreplayable-body\""))
  if plan_lines.length() == 0 {
    fail("replay 未返回任何行")
  }
  if plan_lines.length() > 1 && plan_lines[1].contains("spawn-failed") {
    fail("需要 node 环境（spawn-failed）")
  }
  assert_eq(plan_lines.length(), 2)
  assert_true(plan_lines[1].contains("\"id\":\"c9001\""))
  assert_true(plan_lines[1].contains("\"status\":200"))
  // W127 / CS-132：计划驱动 observed 保留请求 input（DR-31）
  assert_true(plan_lines[1].contains("\"input\":"))
  assert_true(plan_lines[1].contains("\"method\":\"GET\""))
  assert_true(
    plan_lines[1].contains("\"url\":\"http://127.0.0.1:$PORT/posts/1\""),
  )
}

///|
/// DR-32 / RF-48：stateful 计划回放——单端口按项顺序发送 ctor/method，observed 行 `{t,id,input,expect}`；
/// 无 node 环境（spawn-failed）跳过，不伪造通过。
#cfg(target="native")
async test "DR-32 stateful 计划回放：ctor/method 项走同一端口 JSON 行协议" {
  let recording = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"sp\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}\n{\"t\":\"ctor\",\"id\":\"c0001\",\"input\":{\"class\":\"TextStats\",\"args\":[]},\"expect\":{\"ok\":true,\"handle\":\"h1\"}}\n"
  let plan =
    #|{"schema":"moonbit-anything/input-set@1","unit":"sp","target":"js","items":[
    #| {"id":"c9001","kind":"stateful","op":"ctor","class":"TextStats","args":[]},
    #| {"id":"c9002","kind":"stateful","op":"method","handle":"h1","method":"add","args":["x"]},
    #| {"id":"c9003","kind":"stateful","op":"method","handle":"h1","method":"stats"}
    #|]}
  let dir = @fs.tmpdir(prefix="harness-stateful-plan-") catch {
    _ => fail("tmpdir failed")
  }
  let port_path = dir + "/port.js"
  let port =
    #|import { createInterface } from "node:readline";
    #|const rl = createInterface({ input: process.stdin });
    #|rl.on("line", (line) => {
    #|  const req = JSON.parse(line);
    #|  if (req.op === "ctor") {
    #|    process.stdout.write(JSON.stringify({ ok: true, handle: "h1" }) + "\n");
    #|  } else if (req.method === "add") {
    #|    process.stdout.write(JSON.stringify({ ok: 1 }) + "\n");
    #|  } else {
    #|    process.stdout.write(JSON.stringify({ ok: { words: 1, lines: 1 } }) + "\n");
    #|  }
    #|});
  @fs.write_text(port_path, port) catch {
    _ => fail("write port failed")
  }
  let lines = @harness.replay_plan_native(recording, plan, port_path, 20000) catch {
    _ => fail("replay failed")
  }
  @fs.remove(dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  if lines.length() == 0 {
    fail("replay 未返回任何行")
  }
  if lines.length() > 1 && lines[1].contains("spawn-failed") {
    fail("需要 node 环境（spawn-failed）")
  }
  assert_eq(lines.length(), 4)
  assert_true(lines[1].contains("\"id\":\"c9001\""))
  assert_true(lines[1].contains("\"ok\":true"))
  assert_true(lines[1].contains("\"handle\":\"h1\""))
  assert_true(lines[2].contains("\"id\":\"c9002\""))
  assert_true(lines[2].contains("\"ok\":1"))
  assert_true(lines[3].contains("\"id\":\"c9003\""))
  assert_true(lines[3].contains("\"words\":1"))
}

///|
/// W61 / CS-66：replay 按 watch_files 在 call 之后快照受监视文件，写入 observed `expect.files`
/// （不依赖调用前状态：文件已存在同内容也照样采集）；未声明 watch_files 时不产生 `files` 键。
/// 无 node 环境（spawn-failed）跳过，不伪造通过。
#cfg(target="native")
async test "W61 / CS-66 replay 按 watch_files 采集文件副作用" {
  let dir = @fs.tmpdir(prefix="harness-watch-") catch {
    _ => fail("tmpdir failed")
  }
  let script_path = dir + "/side.js"
  let script =
    #|import { mkdirSync, writeFileSync } from "node:fs";
    #|mkdirSync("out", { recursive: true });
    #|writeFileSync("out/a.txt", "x");
    #|writeFileSync("out/b.txt", "y");
    #|process.stdout.write("ok");
  @fs.write_text(script_path, script) catch {
    _ => fail("write script failed")
  }
  let cwd = dir.replace_all(old="\\", new="/")
  let recording = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"watch\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}\n{\"t\":\"call\",\"id\":\"c0001\",\"input\":{\"argv\":[],\"cwd\":\"" +
    cwd +
    "\"},\"expect\":{\"exit\":0,\"stdout\":\"ok\",\"stderr\":\"\"}}\n"
  let lines = @harness.replay_to_observed_native(
    recording,
    script_path,
    20000,
    watch_files=["out/**"],
  ) catch {
    _ => fail("replay failed")
  }
  if lines.length() == 0 {
    fail("replay 未返回任何行")
  }
  if lines.length() > 1 && lines[1].contains("spawn-failed") {
    fail("需要 node 环境（spawn-failed）")
  }
  assert_eq(lines.length(), 2)
  assert_true(
    lines[1].contains("\"files\":{\"out/a.txt\":\"x\",\"out/b.txt\":\"y\"}"),
  )
  let plain = @harness.replay_to_observed_native(recording, script_path, 20000) catch {
    _ => fail("replay failed")
  }
  // 再次带 watch_files 回放（文件已存在同内容）：快照语义仍到出 files（不因无变化而漏报）
  let again = @harness.replay_to_observed_native(
    recording,
    script_path,
    20000,
    watch_files=["out/**"],
  ) catch {
    _ => fail("replay failed")
  }
  // 计划驱动（kind=call 项）同样采集
  let plan = "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"watch\",\"target\":\"js\",\"items\":[{\"id\":\"c9001\",\"argv\":[],\"cwd\":\"" +
    cwd +
    "\"}]}"
  let plan_lines = @harness.replay_plan_native(
    recording,
    plan,
    script_path,
    20000,
    watch_files=["out/**"],
  ) catch {
    _ => fail("replay failed")
  }
  @fs.remove(dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  assert_eq(plain.length(), 2)
  assert_true(!plain[1].contains("\"files\""))
  assert_eq(again.length(), 2)
  assert_true(
    again[1].contains("\"files\":{\"out/a.txt\":\"x\",\"out/b.txt\":\"y\"}"),
  )
  assert_eq(plan_lines.length(), 2)
  assert_true(
    plan_lines[1].contains(
      "\"files\":{\"out/a.txt\":\"x\",\"out/b.txt\":\"y\"}",
    ),
  )
}

///|
/// W147 / CS-152：成对回放前后快照/恢复受监视文件——删除新出现文件、还原被改写内容。
#cfg(target="native")
async test "W147 / CS-152 watch_snapshot/watch_restore 隔离残留文件" {
  let dir = @fs.tmpdir(prefix="harness-watch-restore-") catch {
    _ => fail("tmpdir failed")
  }
  @fs.mkdir(dir + "/out", recursive=true) catch {
    _ => fail("mkdir failed")
  }
  @fs.write_text(dir + "/out/a.txt", "old") catch {
    _ => fail("write failed")
  }
  let patterns : Array[String] = ["out/**"]
  let before = @harness.watch_snapshot(dir, patterns)
  assert_eq(before.get("out/a.txt"), Some("old"))
  // 模拟一侧回放：改写 a.txt、新建 b.txt
  @fs.write_text(dir + "/out/a.txt", "new") catch {
    _ => fail("write failed")
  }
  @fs.write_text(dir + "/out/b.txt", "x") catch {
    _ => fail("write failed")
  }
  @harness.watch_restore(dir, patterns, before)
  let restored = @fs.read_text(dir + "/out/a.txt") catch { _ => "" }
  assert_eq(restored, "old")
  let b_exists = try {
    ignore(@fs.kind(dir + "/out/b.txt"))
    true
  } catch {
    _ => false
  }
  assert_true(!b_exists)
  @fs.remove(dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
}

///|
/// W176 / CS-181：内建回放的 `input.stdin` 占位符还原——one-shot 与计划项均把
/// `$HOME`/`$ROOT`/`$TMP` 还原为当前环境根后喂给子进程（端口回显 stdin）。
/// 无 node 环境（spawn-failed）跳过，不伪造通过。
#cfg(target="native")
async test "W176 / CS-181 stdin 占位符在 one-shot 与计划回放中还原" {
  let recording = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"sd\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}\n{\"t\":\"call\",\"id\":\"c0001\",\"input\":{\"argv\":[],\"stdin\":\"$ROOT/in.txt\"},\"expect\":{\"exit\":0,\"stdout\":\"\",\"stderr\":\"\"}}\n"
  let dir = @fs.tmpdir(prefix="harness-stdin-") catch {
    _ => fail("tmpdir failed")
  }
  let port_path = dir + "/echo.js"
  @fs.write_text(port_path, "process.stdin.pipe(process.stdout);") catch {
    _ => fail("write port failed")
  }
  let roots = @model.PathRoots::new("", dir, "")
  let lines = @harness.replay_to_observed_native(
    recording,
    port_path,
    60000,
    roots~,
  ) catch {
    _ => fail("replay failed")
  }
  let plan = "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"sd\",\"target\":\"js\",\"items\":[{\"id\":\"c9001\",\"kind\":\"argv\",\"argv\":[],\"stdin\":\"$ROOT/in.txt\"}]}"
  let plan_lines = @harness.replay_plan_native(
    recording,
    plan,
    port_path,
    60000,
    roots~,
  ) catch {
    _ => fail("plan replay failed")
  }
  @fs.remove(dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  if lines.length() < 2 || plan_lines.length() < 2 {
    fail("replay 未返回动作行")
  }
  if lines[1].contains("spawn-failed") || plan_lines[1].contains("spawn-failed") {
    fail("需要 node 环境（spawn-failed）")
  }
  let stdout_part = match lines[1].split_once("\"stdout\":") {
    Some((_, rest)) => rest.to_owned()
    None => ""
  }
  if !stdout_part.contains("in.txt") {
    fail(
      "one-shot 回放 stdout 缺 in.txt：observed=\{lines[1][:240].to_owned()}",
    )
  }
  assert_true(stdout_part.contains("in.txt"))
  assert_true(!stdout_part.contains("$ROOT"))
  let plan_stdout_part = match plan_lines[1].split_once("\"stdout\":") {
    Some((_, rest)) => rest.to_owned()
    None => ""
  }
  if !plan_stdout_part.contains("in.txt") {
    fail(
      "plan 回放 stdout 缺 in.txt：observed=\{plan_lines[1][:240].to_owned()}",
    )
  }
  assert_true(plan_stdout_part.contains("in.txt"))
  assert_true(!plan_stdout_part.contains("$ROOT"))
}
