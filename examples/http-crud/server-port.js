// 合成数据：http-crud 原程序（Node）的 PORT 契约入口（DR-26 / fuzz --original 用）。
// 读环境变量 PORT，在 127.0.0.1:PORT 启动 server.js 的同一服务；不访问外网。
import { startServer } from "./server.js";

const port = Number(process.env.PORT ?? "0");
if (!Number.isInteger(port) || port <= 0) {
  console.error("PORT is required (replay/fuzz sets it)");
  process.exit(2);
}
await startServer(port);
