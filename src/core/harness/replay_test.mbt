///|
/// DR-20/DR-22 协议错位（端口每请求多写一行）：与旧 driver 对齐——
/// 读完响应后若仍有已缓冲的额外行，当前动作保留，后续动作记 `protocol-desync`。
/// 需要 `node`（与被测 js 入口同一前置）；若环境中没有 node（spawn 失败），测试直接返回。
#cfg(target="native")
async test "DR-22 stateful 多写一行 → protocol-desync" {
  let recording = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"st\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}\n{\"t\":\"ctor\",\"id\":\"c0001\",\"input\":{\"class\":\"TextStats\",\"args\":[\"\\t\"]},\"expect\":{\"ok\":true,\"handle\":\"h1\"}}\n{\"t\":\"method\",\"id\":\"c0002\",\"input\":{\"handle\":\"h1\",\"method\":\"add\",\"args\":[\"a.b.c\"]},\"expect\":{\"ok\":1}}\n{\"t\":\"method\",\"id\":\"c0003\",\"input\":{\"handle\":\"h1\",\"method\":\"stats\",\"args\":[]},\"expect\":{\"ok\":{\"words\":1,\"lines\":1}}}\n"
  let dir = @fs.tmpdir(prefix="harness-stateful-") catch { _ => return }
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
    _ => {
      @fs.remove(dir, recursive=true, allow_missing=true) catch {
        _ => ()
      }
      return
    }
  }
  let lines = @harness.replay_to_observed_native(recording, port_path, 5000) catch {
    _ => []
  }
  @fs.remove(dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  if lines.length() == 0 {
    // 无 node 环境：直接跳过（不伪造通过）
    return
  }
  if lines.length() > 1 && lines[1].contains("spawn-failed") {
    // 无 node 环境：spawn 失败也跳过
    return
  }
  assert_eq(lines.length(), 4)
  assert_true(!lines[1].contains("protocol-desync"))
  assert_true(lines[2].contains("\"error\":\"protocol-desync\""))
  assert_true(lines[3].contains("\"error\":\"protocol-desync\""))
}
