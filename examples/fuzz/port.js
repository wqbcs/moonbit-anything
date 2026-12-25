// "端口"：把输入回显，行为与原程序不一致 —— fuzz 应能发现
let data = "";
process.stdin.on("data", (c) => (data += c));
process.stdin.on("end", () => process.stdout.write(data || "ok"));
