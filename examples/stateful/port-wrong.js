// 反例端口（Node，合成数据）：stateful fuzz 的负样本（IP-29）。
// 与 port.js 同一 JSON 行协议，但 stats() 返回错误的 lines（+1）→ fuzz 必须检出分歧。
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
    return { words: this.words, lines: this.lines + 1 };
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
    process.stdout.write(
      JSON.stringify({ ok: fn.apply(target, req.args ?? []) }) + "\n"
    );
    return;
  }
  process.stdout.write(JSON.stringify({ err: "unknown-op" }) + "\n");
});
