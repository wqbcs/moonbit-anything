// 有状态端口示例：通过 stdin/stdout 的 JSON 行协议接受 ctor/method 调用
// 协议见 docs/03-spec/driver-contract.md 的 DR-20…DR-23
import { createInterface } from "node:readline";

const objects = new Map();
let seq = 0;

class TextStats {
  constructor(separator = " ") {
    this.sep = separator;
    this.words = 0;
    this.lines = 0;
  }
  add(text) {
    this.words += 1;
    this.lines += 1;
    return 1;
  }
  stats() {
    return { words: this.words, lines: this.lines };
  }
}

const rl = createInterface({ input: process.stdin });
rl.on("line", (line) => {
  let req;
  try {
    req = JSON.parse(line);
  } catch {
    process.stdout.write(JSON.stringify({ err: "bad-request" }) + "\n");
    return;
  }
  if (req.op === "ctor") {
    if (req.class !== "TextStats") {
      process.stdout.write(JSON.stringify({ err: "unknown-class" }) + "\n");
      return;
    }
    seq += 1;
    const handle = `h${seq}`;
    objects.set(handle, new TextStats(...(req.args ?? [])));
    process.stdout.write(JSON.stringify({ ok: true, handle }) + "\n");
    return;
  }
  if (req.op === "method") {
    const target = objects.get(req.handle);
    if (!target) {
      process.stdout.write(JSON.stringify({ err: "unknown-handle" }) + "\n");
      return;
    }
    const fn = target[req.method];
    if (typeof fn !== "function") {
      process.stdout.write(JSON.stringify({ err: "unknown-method" }) + "\n");
      return;
    }
    process.stdout.write(JSON.stringify({ ok: fn.apply(target, req.args ?? []) }) + "\n");
    return;
  }
  process.stdout.write(JSON.stringify({ err: "unknown-op" }) + "\n");
});
