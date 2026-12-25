# http-crud

真实 HTTP 往返的录制与回放，用来验证 **VR-01 第 8 步（HTTP 头归一）** 在真实数据上有效。

```bash
# 抓两次：date/etag 每次不同
node examples/http-crud/capture.mjs examples/http-crud/recording.jsonl
node examples/http-crud/capture.mjs examples/http-crud/observed.jsonl

moon run --target native cmd/moonbit-anything -- diff http-crud --dir examples/http-crud
# 期望：verdict=pass，且报告的 loosened 含 "http-headers"
```

覆盖：RF-17（HTTP 动作形态）、VR-01 第 8 步（丢弃 `date`/`etag` 等易变头）、`http-status`/`http-body` 差异类型。

> 说明：`capture.mjs` 与 `server.js` 都是**合成数据**，只在本机 127.0.0.1 上跑，不访问外网。
> 代理录制（`--http-proxy`）尚未实现，本示例用直接抓取代替。
