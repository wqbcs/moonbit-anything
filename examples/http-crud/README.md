# http-crud

真实 HTTP 往返的捕获与比对，用来验证 **VR-01 第 8 步（HTTP 头归一）** 在真实数据上有效，
以及 **IP-13 `record --http-proxy`** 的显式代理捕获（CS-28 / RF-39…RF-44）。

合成数据：`client.mjs` 在本机 127.0.0.1 启动 `server.js`，按 `HTTP_PROXY` 经 `record --http-proxy`
发出的显式代理发送两条请求；不访问外网。

```bash
# 1) 代理捕获并生成 recording.jsonl / manifest.json / contract.json / observed.jsonl
moon run --target native cmd/moonbit-anything -- record http-crud --dir examples/http-crud \
  --http-proxy --save-cases --synthetic --target native \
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

## MoonBit 端口（HTTP 回放验证，IP-20 / CS-33）

`port/` 是与 `server.js` 行为对齐的 **MoonBit HTTP 服务端口**（读环境变量 `PORT`，监听 `127.0.0.1:PORT`）。
用内建回放器把录制打到端口上（`$PORT` 改写为新端口，状态码/响应头/body 与录制比对；DR-26…DR-30）：

```bash
moon build --target native examples/http-crud/port
# Windows 为 port.exe；Linux/macOS 为 port
PORT_BIN=_build/native/debug/build/examples/http-crud/port/port.exe
moon run --target native cmd/moonbit-anything -- diff http-crud --dir examples/http-crud \
  --replay "$PORT_BIN"
# 期望：verdict=pass cases=2 matched=2（loosened 含 http-headers：date/etag 为易变头）

# gate：manifest.port 已声明端口包 → 真实执行 moon build/test；verdict=pass 且无构建缺口行
moon run --target native cmd/moonbit-anything -- gate http-crud --dir examples/http-crud \
  --replay "$PORT_BIN"
```

不监听 `PORT` 的入口会被显式记为 `{"error":"port-exited"}`（未就绪 → `ready-timeout`），`diff` 必失败，不会静默通过。

## HTTP 输入变异（IP-21 / CS-37）

`server-port.js` 是原程序（Node）的 `PORT` 契约入口；`fuzz` 对 `t=http` 录制生成确定性变异请求，
两侧（Node 原服务与 MoonBit 端口）各跑一遍并写 `fuzz.json`：

```bash
moon run --target native cmd/moonbit-anything -- fuzz http-crud --dir .ci-http-fuzz \
  --plan .ci-http-fuzz/plan.json \
  --original examples/http-crud/server-port.js \
  --port _build/native/debug/build/examples/http-crud/port/port.exe --per-input 2
# 期望：fuzz: cases=4 mismatches=0 status=passed -> .ci-http-fuzz/fuzz.json
```

变异配方（`variant % 4`）：0 请求体加 `x`、1 删末字符、2 URL 追加 `/__fuzz__`、3 方法改 `OPTIONS` 且体置空。
`gate` 读取 `fuzz.json`：mismatches>0 即 `verdict=fail`；passed 时 `not_proven` 第四维写实况（已运行 N 条，无/发现 M 处不一致）。
`reduce` 暂不支持 HTTP 计划（`InvalidFormat` 4）。
