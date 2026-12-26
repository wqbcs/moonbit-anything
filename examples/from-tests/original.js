// 被测原程序（Node，合成数据；IX-01 / IP-28）：
// 一个极小的 CLI —— 读取 argv 与 stdin，输出一行 JSON（`--help` 打印 usage）。
// 行为确定性（无时间/随机/网络/locale），供 examples/from-tests 的外部测试与录制使用。
const args = process.argv.slice(2);
let stdin = "";
process.stdin.on("data", (chunk) => (stdin += chunk));
process.stdin.on("end", () => {
  if (args[0] === "--help") {
    process.stdout.write("usage: from-tests [args...]\n");
    process.exit(0);
  }
  process.stdout.write(JSON.stringify({ args, stdin }) + "\n");
  process.exit(0);
});
