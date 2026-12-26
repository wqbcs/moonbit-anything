// 「外部测试」示例（Node 内置 node:test，无第三方依赖；IP-28 / IX-05）：
// 现有测试本来就在调用原程序；每个用例顺手把"用到的输入"写成一行种子（seed JSONL）。
// 运行：node --test examples/from-tests/node/external.test.mjs
// 产物：examples/from-tests/seed/tests.jsonl（每次运行重写，内容确定；
//   W47：可用环境变量 MBT_FROM_TESTS_SEED=<path> 改写输出路径，CI 用临时种子避免脏树）
//
// Jest / Vitest / MoonBit 测试只需照搬同样的 1 行 recordCase（把 input 追加到种子文件），
// 工具本身不解析测试源码（ADR-0014 / CS-34 不变）。
import test from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { appendFileSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const seedPath =
  process.env.MBT_FROM_TESTS_SEED ||
  fileURLToPath(new URL("../seed/tests.jsonl", import.meta.url));
const originalPath = fileURLToPath(new URL("../original.js", import.meta.url));
writeFileSync(seedPath, "");

function recordCase(input) {
  appendFileSync(seedPath, JSON.stringify(input) + "\n");
}

function runOriginal(input) {
  return execFileSync(process.execPath, [originalPath, ...(input.argv ?? [])], {
    input: input.stdin ?? "",
    encoding: "utf8",
  });
}

test("--help prints usage", () => {
  const input = { argv: ["--help"], stdin: "" };
  recordCase(input);
  assert.equal(runOriginal(input), "usage: from-tests [args...]\n");
});

test("echoes args and stdin as JSON", () => {
  const input = { argv: ["greet", "world"], stdin: "hello\n" };
  recordCase(input);
  const out = JSON.parse(runOriginal(input));
  assert.deepEqual(out, { args: ["greet", "world"], stdin: "hello\n" });
});

test("argv array shorthand seed line", () => {
  const argv = ["alpha", "beta"];
  // 种子也接受纯 argv 数组行
  appendFileSync(seedPath, JSON.stringify(argv) + "\n");
  const out = JSON.parse(runOriginal({ argv, stdin: "" }));
  assert.deepEqual(out, { args: ["alpha", "beta"], stdin: "" });
});

test("stdin-only input", () => {
  const input = { stdin: "line1\nline2\n" };
  recordCase(input);
  const out = JSON.parse(runOriginal(input));
  assert.deepEqual(out, { args: [], stdin: "line1\nline2\n" });
});

test("empty input", () => {
  const input = { argv: [], stdin: "" };
  recordCase(input);
  const out = JSON.parse(runOriginal(input));
  assert.deepEqual(out, { args: [], stdin: "" });
});
