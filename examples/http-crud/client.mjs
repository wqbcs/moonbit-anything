// 合成客户端：按 HTTP_PROXY 配置经显式代理发送请求（供 `record --http-proxy` 捕获）。
// 只在本机 127.0.0.1 上运行，不访问外网；每次启动 server 的端口都是临时的。
import { request } from "node:http";
import { startServer } from "./server.js";

const server = await startServer();
const { port } = server.address();
const proxyUrl = process.env.HTTP_PROXY ?? process.env.http_proxy;
if (!proxyUrl) {
  console.error("HTTP_PROXY is required (run via `record --http-proxy`)");
  process.exit(2);
}
const proxy = new URL(proxyUrl);

function send(method, path, body) {
  return new Promise((resolve, reject) => {
    const headers = {};
    if (body !== undefined) {
      headers["content-type"] = "application/json";
      headers["content-length"] = Buffer.byteLength(body);
    }
    const req = request(
      {
        host: proxy.hostname,
        port: Number(proxy.port),
        method,
        path: `http://127.0.0.1:${port}${path}`, // 显式代理：absolute-form 请求目标
        headers: { ...headers, connection: "close" },
        agent: false, // 不复用连接：进程在响应结束后即可退出
      },
      (res) => {
        res.resume();
        res.on("end", () => resolve(res.statusCode));
      },
    );
    req.on("error", reject);
    if (body !== undefined) req.write(body);
    req.end();
  });
}

await send("POST", "/posts", JSON.stringify({ title: "a" }));
await send("GET", "/posts/1");
server.close();
