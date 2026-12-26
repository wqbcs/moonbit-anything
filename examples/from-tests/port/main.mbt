///|
/// examples/from-tests 的 MoonBit 端口（native，IP-28）。
/// 契约：读 argv 与 stdin；`--help` → 打印 usage；否则打印一行 JSON `{"args":[...],"stdin":"..."}`。

///|
fn render_result(args : ArrayView[String], stdin : String) -> String {
  if args.length() > 0 && args[0] == "--help" {
    return "usage: from-tests [args...]"
  }
  let root : Map[String, Json] = Map([])
  root["args"] = Json::array(args.map(arg => Json::string(arg)))
  root["stdin"] = Json::string(stdin)
  Json::object(root).stringify()
}

///|
async fn main {
  let args = @env.args()[1:]
  let stdin_text = @stdio.stdin.text.read_all()
  println(render_result(args, stdin_text))
}
