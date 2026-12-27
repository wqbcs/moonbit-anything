# text

演示 `bridge --entry`：从 TS 导出面生成端口骨架。

```bash
mkdir -p port/src
moon run --target native cmd/moonbit-anything -- bridge text --entry examples/text/text.ts --out port
cd port && moon check --target js
```

生成物中 `slugify(input : String)`、`add(a : Double, b : Double)` 对应源文件的真实导出，
未实现前一律 `raise`（BG-07）。

## 未推断类型

`untyped.ts` 里有一个无注解的箭头函数，`bridge --entry`（或 `--ir`）会在输出目录写 `UNTYPED.md`：

```bash
mkdir -p /tmp/u-port/src
moon run --target native cmd/moonbit-anything -- bridge untyped --entry examples/text/untyped.ts --out /tmp/u-port
cat /tmp/u-port/UNTYPED.md
```
