// 抓取一次真实 HTTP 往返，写成 observed.jsonl（合成数据；date/etag 每次不同）
import { writeFileSync } from "node:fs";
import { startServer } from "./server.js";

const server = await startServer();
const { port } = server.address();
const base = `http://127.0.0.1:${port}`;

const requests = [
  { method: "POST", path: "/posts", body: JSON.stringify({ title: "a" }) },
  { method: "GET", path: "/posts/1" },
];

const header = JSON.stringify({
  t: "header",
  schema: "moonbit-anything/recording@1",
  unit: "http-crud",
  target: "js",
  entry: {},
  pins: { clock: "2026-01-01T00:00:00Z" },
});

const lines = [header];
let index = 1;
for (const req of requests) {
  const response = await fetch(base + req.path, {
    method: req.method,
    headers: { "content-type": "application/json" },
    body: req.body,
  });
  const body = await response.text();
  // 故意保留 date/etag：它们每次抓取都不同，用来验证 VR-01 第 8 步的头归一
  const headers = {};
  response.headers.forEach((value, key) => {
    if (!["content-length", "connection", "keep-alive"].includes(key.toLowerCase())) {
      headers[key] = value;
    }
  });
  lines.push(
    JSON.stringify({
      t: "http",
      id: `c${String(index).padStart(4, "0")}`,
      input: { method: req.method, url: req.path, body: req.body ?? "" },
      expect: { status: response.status, headers, body },
    }),
  );
  index += 1;
}

server.close();
const NL = String.fromCharCode(10);
writeFileSync(process.argv[2] ?? "observed.jsonl", lines.join(NL) + NL, "utf8");
console.log(`captured ${lines.length - 1} http action(s)`);
