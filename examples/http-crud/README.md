# http-crud

真实 HTTP 往返的捕获与比对，用来验证 **VR-01 第 8 步（HTTP 头归一）** 在真实数据上有效，
以及 **IP-13 `record --http-proxy`** 的显式代理捕获（CS-28 / RF-39…RF-44）。

合成数据：`client.mjs` 在本机 127.0.0.1 启动 `server.js`，按 `HTTP_PROXY` 经 `record --http-proxy`
发出的显式代理发送两条请求；不访问外网。

```bash
# 1) 代理捕获并生成 recording.jsonl / manifest.json / contract.json / observed.jsonl
moon run --target native cmd/moonbit-anything -- record http-crud --dir examples/http-crud \
  --http-proxy --save-cases --synthetic \
  --entry examples/http-crud/client.mjs --observed examples/http-crud/observed.jsonl

# 2) 再捕获一次作为 observed（date/etag 每次不同），再 diff
rm -rf .ci-http .ci-http-b && mkdir -p .ci-http .ci-http-b
moon run --target native cmd/moonbit-anything -- record http-crud --dir .ci-http \
  --http-proxy --save-cases --synthetic \
  --entry examples/http-crud/client.mjs --observed .ci-http/observed.jsonl
moon run --target native cmd/moonbit-anything -- record http-crud --dir .ci-http-b \
  --http-proxy --save-cases --synthetic \
  --entry examples/http-crud/client.mjs --observed .ci-http-b/observed.jsonl
cp .ci-http-b/recording.jsonl .ci-http/observed.jsonl
moon run --target native cmd/moonbit-anything -- diff http-crud --dir .ci-http
# 期望：verdict=pass，且报告的 loosened 含 "http-headers"
```

覆盖：RF-17…RF-19（body 明文/哈希闸门、头部归一）、RF-39…RF-44（显式代理捕获、`$PORT` 占位符、hop-by-hop 归一）、
VR-01 第 8 步（丢弃 `date`/`etag` 等易变头）、`http-status`/`http-body` 差异类型。

> 约束（R-05）：只支持显式 HTTP 代理（`http://`）；`CONNECT`/HTTPS/MITM 不做（遇到即失败）。
> 不带 `--save-cases --synthetic` 时，录制里的 body 只保存 `{"sha256","bytes"}`（RF-18）。
> `server.js`、`client.mjs` 都是**合成数据**，只在本机 127.0.0.1 上跑。
