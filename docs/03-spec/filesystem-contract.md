# 可执行规格：FileSystem 契约（C11）

> 状态：Approved · ID 前缀 `FS-` · 2026-12-22
> 目的：让 `platform` 的 **native（C FFI）/ js（Node fs）/ test（内存）** 三种实现对着同一份契约开发，避免"内存实现能跑、真实实现踩坑"。

## 1. 接口

```moonbit
pub struct FileSystem(read : (String) -> String raise EngineError,
                      exists : (String) -> Bool)

pub fn FileSystem::read(self, path : String) -> String raise EngineError
pub fn FileSystem::exists(self, path : String) -> Bool
```

| 规则 | 内容 |
| --- | --- |
| FS-01 | 路径统一使用 `/` 作为分隔符；实现负责转成平台格式（Windows `\`） |
| FS-02 | `read` 返回**解码后的文本**（UTF-8）；不做换行转换（`\r\n` 原样保留，由上层归一化处理，RF-33） |
| FS-03 | 文件不存在 → `Io` 错误（退出码 3），消息含路径；**不得**返回空串 |
| FS-04 | 空文件 → 返回 `""`，**不是**错误 |
| FS-05 | UTF-8 BOM 原样保留，由上层 `strip_bom` 处理（RF-33） |
| FS-06 | 至少支持 1 MiB 文件（RF-15 的上限）；不得因大小拒读 |
| FS-07 | `exists` 对目录返回 `false`（只关心普通文件） |
| FS-08 | 非法 UTF-8 字节必须报 `Io`，不得静默替换为 `U+FFFD` |

| 规则 | 内容 |
| --- | --- |
| FS-09 | 三种实现（native/js/test）对同一路径必须给出相同的 `exists` 结果 |
| FS-10 | `read` 与 `exists` 不得有副作用；`read` 可被重复调用 |

## 2. 内存实现（`FileSystem::memory`）的行为

| 规则 | 内容 |
| --- | --- |
| FS-11 | 以 `Map[String, String]` 为存储；键是 `/` 分隔的完整路径 |
| FS-12 | 缺失键 → `Io`（与 FS-03 一致） |
| FS-13 | 空串值的键视为"存在且为空文件"（与 FS-04 一致） |

## 3. 上层使用约定

| 规则 | 内容 |
| --- | --- |
| FS-14 | `run_unit` 读 `manifest.json`/`recording.jsonl`/`known-diffs.jsonl` 缺失时按 `Io` 报错；唯独 `observed.jsonl` 缺失报 `NotFound`（提示先跑 driver） |
| FS-15 | 上层不得假设文件以换行结尾；切分后必须丢弃尾部空元素（R47 的实际事故） |

## 4. 对应测试

> 状态：FS-T01/T02/T04 在 **native 与 js** 两个实现上均已实测通过（`platform_native_test.mbt` / `platform_js_test.mbt`）。

| 用例 ID | 测试点 |
| --- | --- |
| FS-T01 | 缺失文件 → 退出码 3 |
| FS-T02 | 空文件 → `""` 且 `exists=true` |
| FS-T03 | 同一路径 `read`/`exists` 结果一致（重复调用无副作用） |
| FS-T04 | 路径尾斜杠不影响定位（上层规范化，FS-01） |
| FS-T05 | 1 MiB 文本可读（native 已可读小文件；1 MiB 压测待补） |
