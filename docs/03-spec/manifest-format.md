# 可执行规格：manifest 格式

> 状态：Approved · ID 前缀 `MF-` · 2026-12-22
> 背景：`recording-format.md` RF-16 引用了 `manifest.watch_files`，`binding-strategy.md` 引用了 `manifest.targets[]`，
> `cli-surface.md` 的 `gate` 默认 target 与 `info` 摘要也依赖它 —— 但此前没有单独定义。本文件补齐。

## 1. 文件与位置

| 规则 | 内容 |
| --- | --- |
| MF-01 | 每个 unit 一个 `manifest.json`，位于 `.mbt-anything/units/<unit>/manifest.json` |
| MF-02 | 编码 UTF-8、无 BOM、**紧凑单行**；键按本文档顺序输出（便于 diff；示例与 `record` 输出均为单行，W46 校正原“两空格缩进”描述） |
| MF-03 | manifest 是**目录的唯一索引**：`recording.jsonl`、`bridge-ir.json`、`known-diffs.jsonl` 的存在性以它为准 |
| MF-04 | 缺失 manifest 的 unit 视为无效，`diff`/`gate` 直接 `raise`（不猜默认值） |

## 2. 结构

```json
{
  "schema": "moonbit-anything/manifest@1",
  "unit": "my-node-cli",
  "created_at": "2026-12-22T10:00:00Z",
  "updated_at": "2026-12-22T10:00:00Z",
  "entry": { "kind": "exec", "path": "dist/index.js", "argv": [] },
  "targets": ["js"],
  "recordings": { "js": "recording.jsonl" },
  "watch_files": ["dist/**", "tmp/**"],
  "input_source": { "kind": "tests", "spec": "test/**/*.test.js", "count": 42 },
  "pins": { "clock": "2026-01-01T00:00:00Z", "env": { "TZ": "UTC" } },
  "nondeterministic": ["time"],
  "toolchain": { "moon": "0.1.20260703", "node": "22.0.0" },
  "bridge": { "ir": "bridge-ir.json", "lang": "js" }
}
```

| 规则 | 内容 |
| --- | --- |
| MF-05 | 必填：`schema`、`unit`、`entry`、`targets`、`recordings`、`toolchain`（W46 实现：`entry` 缺失或非对象 → `InvalidFormat` 4） |
| MF-06 | `unit` 必须与父目录名一致；不一致即 `raise` |
| MF-07 | `targets` 是**已有录制**的后端集合；每项必须出现在 `recordings` 的键中 |
| MF-08 | `recordings` 的键 ∈ {`js`,`wasm-gc`,`native`}；值必须是同目录下的相对文件名 |
| MF-09 | `watch_files` 是副作用观测白名单（glob），未声明时为空数组；RF-16 只允许记录命中的路径（W55 / CS-64：CLI `record --watch-files <csv>` 声明并写入；未提供时保留既有值；W61 / CS-66：`record --inputs` 与 `diff`/`gate --replay` 读取该字段用于内建回放采集 observed `expect.files`；W62 / CS-67：`drift`/`fuzz`/`reduce`/`bench` 同样读取） |
| MF-10 | `input_source.kind` ∈ {`args`,`tests`,`file`}；`tests` 时必须给 `spec`（glob）（W46 实现：`input_source` 非对象 / kind 非法 / tests 缺非空 spec → `InvalidFormat` 4；W71 / CS-76：`record` 重录原样保留 `input_source` 对象，`Manifest::input_source_json()`） |
| MF-11 | `toolchain.moon` 与当前工具链不一致时，`gate` 必须警告；`targets` 中缺少请求的后端时直接失败（W43 / CS-55 已实现警告：评估时报告 `warnings[].code="toolchain-mismatch"` 且在 `not_proven` 追加「manifest.toolchain.moon 与当前工具链不一致（manifest=…, current=…；只告警；MF-11）」，不阻断 verdict；CORE-013：当前工具链探测失败（`current=unknown`）时不得下“不一致”的结论，改为 `warnings[].code="toolchain-unknown"` 且在 `not_proven` 追加「当前工具链版本无法探测（current=unknown），未比较 manifest.toolchain.moon=…（只告警；MF-11）」） |
| MF-12 | `bridge` 字段可选；存在时 `bridge.ir` 必须是非空字符串并指向真实文件（BI-01；相对 unit 目录解析）。形状校验（`bridge` 非对象 / `bridge.ir` 非非空字符串）与文件存在性校验（缺失 → `InvalidFormat` 4，消息含「bridge.ir 指向的文件不存在」）在加载 manifest 的路径生效（`run_unit` / CLI 的 `info`、`diff`、`gate`、`confidence`、`next`、`contract` 与 `record` 重录；W46 形状 + **W48 / CS-60 文件存在性**；`Manifest::bridge_ir()` 访问器）。**W52 / CS-62**：`bridge` 在 `--entry`/`--ir` 且 unit 目录存在 manifest 时写 `<dir>/bridge-ir.json` 并经 `manifest_with_bridge` 更新 manifest 的 `bridge` 字段（`{ir:"bridge-ir.json",lang}`，保留其它字段）；`bridge-ir.json` 已存在且无 `--force` → `Usage` 2；无 manifest / 录制模式不写 manifest；W70 / CS-75：`record` 重录时原样保留既有 `bridge` 对象（含 `lang` 等字段；`Manifest::bridge_json()`）；W108 / CS-113：`--ir`/`--entry` 为 `.mbti` 时写入 `bridge.lang="mbti"`（其余情况沿用 `--lang`，仅 `js`） |
| MF-13 | `nondeterministic`（可选字符串数组；缺失视为空数组；非数组/非字符串 → `InvalidFormat` 4）必须与对应 `recording.jsonl` 的 header 一致；评估（`diff`/`gate`/`next`/`confidence`）比较两侧集合（顺序无关），不一致**以 recording 为准**（归一化只读录制 header）并在报告 `warnings[]` 增 `{"code":"nondeterministic-mismatch","message":…}`、`not_proven` 追加「manifest.nondeterministic 与录制 header 不一致（以录制为准；MF-13）」（不阻断 verdict）；`record --nondeterministic` 写入 header 与 manifest 同一数组（CS-52）；W69 / CS-74：重录未提供 `--nondeterministic` 时保留既有 manifest 的 `nondeterministic`（显式参数覆盖） |
| MF-14 | `updated_at` / `created_at` 可选（存在时必须是非空字符串，否则 `InvalidFormat` 4）；只读操作不得修改 manifest。**W48 / W52 / CS-60 / CS-62 实现**：`record` 重写 manifest 时写入 `updated_at` = 本次 `--pin-clock`（缺省 `2026-01-01T00:00:00Z`，与录制 header `pins.clock` 同源，确定性）；`created_at` 首次 record 也写为同一时钟，重录时由 CLI 读取既有 manifest 并保留（`record_from_observed(created_at?)`）；解析为可选非空字符串（非法 → 4）；写操作保留既有 `watch_files`/`port`/`port_target` 声明（W46）、`nondeterministic`（W69 / CS-74，未显式提供时）与 `bridge` 对象（W70 / CS-75）、`input_source` 对象（W71 / CS-76）；`bridge` 不写时间戳（无时钟输入） |
| MF-15 | `--target T` 时录制文件取 `recordings[T]`（相对 unit 目录）；观测文件优先 `observed.<T>.jsonl`，不存在时回退 `observed.jsonl`（CS-22）；`recordings[T]` 指向的录制 header 的 target 必须等于 T，否则 `InvalidFormat`（VR-25）；`T ∉ targets` 提示先 `record --target T`（MF-11）。**W56 / CS-65 默认解析（无 `--target`）**：`recording.jsonl` 存在则沿用；否则 manifest 单 target → 该 target 的 `recordings[T]` + `observed.<T>.jsonl`（缺失回退 `observed.jsonl`）；多 target 且无 `recording.jsonl` → `InvalidFormat` 4（提示 `--target <T>` / `--target all`）；**W72 / CS-77 多 target 录制合并**：`record` 保留既有 `targets`/`recordings`；已有 target 重录沿用其录制文件名，新 target 在已有其他 target 时命名 `recording.<T>.jsonl`（首个 target 仍 `recording.jsonl`）；契约同时签名 manifest 与全部 target 录制 |
| MF-16 | `port` 为可选字段（非空字符串，相对当前工作目录或绝对路径）：gate 的端口 MoonBit 包目录（CS-23）；空白或缺失视为未声明；非字符串 → `InvalidFormat`（4）；优先级：`--port` > `manifest.port` |
| MF-17 | 可选文件 `contract.json`（录制完整性指纹，CT-01）：`record` / `contract --write` 写入；存在时 `gate` 必须校验（CT-03）；缺失不失败但 `not_proven` 追加「录制完整性：未签名（…）」 |
| MF-18 | `port_target` 为可选字段（`js` 或 `native`；空白或缺失视为未声明；其他值或非字符串 → `InvalidFormat`（4））：`gate` 在端口包目录执行构建/测试时使用的 target（CS-49）；缺省沿用本次评估 target；与评估 target 不同时 `gate` 在 `not_proven` 写明「端口构建/测试：在 target=<port_target> 上执行（manifest.port_target）；未在裁决 target=<T> 上构建/测试端口包」 |

## 3. 生命周期

| 操作 | 对 manifest 的影响 |
| --- | --- |
| `record --target T` | 重写 manifest：`recordings[T]`/`targets` 更新；写入 `updated_at`（= `--pin-clock`，W48）与 `created_at`（首次=时钟，重录保留，W52）；保留既有 `watch_files`/`port`/`port_target`（W46）、`nondeterministic`（W69 / CS-74）、`bridge` 对象（W70 / CS-75）与 `input_source` 对象（W71 / CS-76）；W72 / CS-77：保留既有 `targets`/`recordings`，已有 target 沿用其录制文件名并只重写该文件，新 target 在已有其他 target 时用 `recording.<T>.jsonl`；`contract.json` 签 manifest + 全部 target 录制 |
| `bridge` | 生成骨架；`--entry`/`--ir` 且 unit 目录存在 manifest 时写 `<dir>/bridge-ir.json` 并更新 `manifest.bridge`（`{ir,lang}`，保留其它字段；不写 `updated_at`，W52）；无 manifest / 录制模式不修改 manifest |
| `diff` / `gate` | 只读（不自动写 `known-diffs.jsonl`；豁免条目由用户手工维护） |
| `info` | 只读 |

## 4. 与 `--target all` 的关系

`gate --target all` 的遍历集合 = `manifest.targets`（MF-07 保证非空）。
若 `targets` 为空 → `gate` 失败并提示先 `record`。

## 5. 对应测试（M1 交付）

| 用例 ID | 测试点 |
| --- | --- |
| MF-T01 | 缺必填字段被拒（MF-05） |
| MF-T02 | `unit` 与目录名不一致被拒（MF-06） |
| MF-T03 | `targets` 与 `recordings` 不一致被拒（MF-07） |
| MF-T04 | 未声明 `watch_files` 时录制不得出现 `expect.files`（MF-09 + RF-16） |
| MF-T05 | 工具链不一致时 `gate` 出警告但继续（MF-11） |
| MF-T06 | `record` 后 `targets` 正确更新并保留 watch/port 声明，写入 `updated_at`（= pin clock）与 `created_at`（首次=时钟、重录保留；MF-14 / W46 / W48 / W52） |
| MF-T07 | `port_target` 缺省为 None、合法值解析、空白视为未声明、非法值/非字符串被拒（MF-18） |
| MF-T08 | `nondeterministic` 可选字段解析/类型校验，与 header 不一致时警告（MF-13） |
| MF-T09 | `entry` 必填校验、`input_source`/`bridge` 形状校验（MF-05/10/12）与 `record` 保留 `port`/`port_target`（W46） |
| MF-T10 | `bridge.ir` 访问器与文件存在性校验（存在/缺失 → 4，相对 unit 目录；MF-12）与 `updated_at` 解析/类型校验（MF-14）（W48） |
| MF-T11 | `created_at` 解析/非法 4；`record` 写 created_at（重录保留）；`manifest_with_bridge` 写 bridge 并保留其它字段/非法 JSON 4（W52） |
