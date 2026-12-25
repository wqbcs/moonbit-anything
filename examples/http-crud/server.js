// 极简 HTTP 服务：用于 http-crud 样例（合成数据）
import { createServer } from "node:http";

export function startServer(port = 0) {
  const server = createServer((req, res) => {
    if (req.method === "POST" && req.url === "/posts") {
      res.writeHead(201, { "content-type": "application/json", date: new Date().toUTCString(), etag: `"${Date.now()}"` });
      res.end(JSON.stringify({ id: 1, title: "a" }));
      return;
    }
    if (req.method === "GET" && req.url === "/posts/1") {
      res.writeHead(200, { "content-type": "application/json", date: new Date().toUTCString(), etag: `"${Date.now()}"` });
      res.end(JSON.stringify({ id: 1, title: "a" }));
      return;
    }
    res.writeHead(404, { "content-type": "text/plain" });
    res.end("not found");
  });
  return new Promise((resolve) => {
    server.listen(port, "127.0.0.1", () => resolve(server));
  });
}

if (import.meta.url === `file://${process.argv[1]}` || process.argv[1]?.endsWith("server.js")) {
  const server = await startServer();
  console.log(`listening on ${server.address().port}`);
}
