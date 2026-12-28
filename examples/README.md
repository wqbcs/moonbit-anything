# examples

每个目录是一个可直接运行的 unit（合成数据，不含任何真实用户信息）。

| 目录 | 场景 | 期望裁决 |
| --- | --- | --- |
| [`hello/`](hello/) | 最小闭环：1 个调用，退出码与 stdout 都一致 | `pass`，退出码 0 |
| [`hello-fail/`](hello-fail/) | 同一录制，端口退出码变成 1 | `fail`，退出码 1 |
| [`stateful/`](stateful/) | 有状态对象：`ctor` 建 handle + 两次 `method` | `pass`（改一个方法结果即 `fail`）|
| [`fuzz/`](fuzz/) | 变异输入两侧运行，行为不一致 | `fail` |
| [`text/`](text/) | TS 导出面 → `bridge --ir` 骨架 | 生成物可编译 |
| [`http-crud/`](http-crud/) | 真实 HTTP 往返，`date`/`etag` 每次不同 | `pass`（改 body 即 `fail`）|
| [`js-semantics/`](js-semantics/) | JS 语义陷阱套件（10 个用例）：Node 原程序 oracle ↔ MoonBit native 端口 | `pass`（`port-wrong.js` 反例 → `fail`，4 处差异）|
| [`from-tests/`](from-tests/) | 外部测试（node:test）→ seed JSONL → `inputs` → `input-set@1` → `record --inputs` | `pass`（5 个用例）|
| [`app-session/`](app-session/) | 多入口整应用会话（`session@1` + 动作 `entry`）：两个 Node 入口各一条 `call` → `app replay` 顺序回放并合并 observed | `pass`（2 个入口 / 2 个用例）|

每个 unit 至少包含：

- `manifest.json` —— unit 索引（MF-01…MF-14）
- `recording.jsonl` —— 录制（RF-01…RF-34）
- `observed.jsonl` —— 端口回放观测（`expect` 结构同录制，ADR-0008）

运行方式（native 后端）：

```bash
moon run --target native cmd/moonbit-anything -- diff hello --dir examples/hello
moon run --target native cmd/moonbit-anything -- diff hello --dir examples/hello-fail
```

规则：

- 录制与观测必须是**合成数据**（RF-20…RF-23）；
- 新增 example 必须同时更新本表与 CI 的 `cli-e2e` job。
