#!/usr/bin/env node
// moonbit-anything driver
// 契约：docs/03-spec/driver-contract.md（DR-01…DR-15）
// 职责：读 recording.jsonl，逐条 action 启动端口程序，把观测写成 observed.jsonl。
// 不做任何判定、不归一化（DR-15）。

import { readFileSync, writeFileSync, renameSync } from "node:fs";
import { spawnSync, spawn } from "node:child_process";
import { createInterface } from "node:readline";

const MAX_CAPTURE = 1024 * 1024; // DR-07 / RF-15

function usage() {
  console.error(
    "usage: node driver.mjs --recording <recording.jsonl> --entry <port.js> --out <observed.jsonl> [--timeout 30000] [--node <node-path>]",
  );
  console.error(
    "       node driver.mjs --plan <input-set.json> --recording <recording.jsonl> --entry <port.js> --out <observed.jsonl>",
  );
  process.exit(2); // DR-01
}

function parseArgs(argv) {
  const out = {};
  for (let i = 0; i < argv.length; i += 1) {
    const item = argv[i];
    if (!item.startsWith("--")) continue;
    const key = item.slice(2);
    const value = argv[i + 1] && !argv[i + 1].startsWith("--") ? argv[++i] : "true";
    out[key] = value;
  }
  return out;
}

// 截断超长输出，并如实记录原始字节数（DR-07）
function capture(text, stream = "stdout") {
  const buf = Buffer.from(text ?? "", "utf8");
  if (buf.length <= MAX_CAPTURE) {
    return { text: buf.toString("utf8"), truncated: null };
  }
  const slice = buf.subarray(0, MAX_CAPTURE).toString("utf8");
  return { text: slice, truncated: { stream, bytes: buf.length } };
}


// 有状态协议（DR-20…DR-23）：driver 与端口通过 stdin/stdout 传 JSON 行
//   -> {"op":"ctor","class":"C","args":[...]}
//   <- {"ok":true,"handle":"h1"}
//   -> {"op":"method","handle":"h1","method":"m","args":[...]}
//   <- {"ok":1}  | {"err":"..."}
// RF-32 的 input-set 用 `i0001` 编号，而录制要求 RF-10 的 `c` + 数字：这里做一次映射
function actionIdFromPlanItem(id) {
  if (typeof id !== "string" || id.length === 0) return "c0000";
  if (id[0] === "c") return id;
  const digits = id.replace(/[^0-9]/g, "") || "0";
  return "c" + digits.padStart(4, "0");
}

function runStateful(actions, entry, nodePath, timeout) {
  return new Promise((resolve) => {
    const child = spawn(nodePath, [entry], { stdio: ["pipe", "pipe", "inherit"] });
    let spawnError = null;
    child.on("error", (error) => {
      spawnError = error;
      while (pending.length > 0) {
        const waiter = pending.shift();
        if (waiter) waiter(JSON.stringify({ err: "spawn-failed", detail: String(error.message ?? error) }));
      }
    });
    child.stdin.on("error", () => {
      /* EPIPE：端口已退出，交给 exit 处理 */
    });
    const rl = createInterface({ input: child.stdout });
    const pending = [];
    let buffer = [];
    rl.on("line", (line) => {
      const waiter = pending.shift();
      if (waiter) {
        waiter(line);
      } else {
        buffer.push(line);
      }
    });
    // 端口提前退出时，等待中的请求必须立刻收到错误，而不是干等到 30s 超时
    let exited = false;
    child.on("exit", () => {
      exited = true;
      while (pending.length > 0) {
        const waiter = pending.shift();
        if (waiter) waiter(JSON.stringify({ err: "port-exited" }));
      }
    });

    const nextLine = () =>
      new Promise((resolveLine, rejectLine) => {
        if (exited && buffer.length === 0) {
          // 进程已退出且无缓冲输出：立刻失败，避免等待到超时
          resolveLine(JSON.stringify({ err: "port-exited" }));
          return;
        }
        if (buffer.length > 0) {
          resolveLine(buffer.shift());
          return;
        }
        const timer = setTimeout(() => rejectLine(new Error("timeout")), timeout);
        pending.push((line) => {
          clearTimeout(timer);
          resolveLine(line);
        });
      });

    const results = [];
    let desync = false;
    (async () => {
      try {
        for (const action of actions) {
          const req =
            action.t === "ctor"
              ? { op: "ctor", class: action.input?.class, args: action.input?.args ?? [] }
              : { op: "method", handle: action.input?.handle, method: action.input?.method, args: action.input?.args ?? [] };
          if (spawnError) {
            results.push({ t: action.t, id: action.id, input: action.input, expect: { error: "spawn-failed" } });
            continue;
          }
          if (desync) {
            results.push({ t: action.t, id: action.id, input: action.input, expect: { error: "protocol-desync" } });
            continue;
          }
          child.stdin.write(JSON.stringify(req) + String.fromCharCode(10));
          const line = await nextLine();
          if (buffer.length > 0) {
            // 端口多写了行：后面的响应会整体错位，标记并清空
            desync = true;
            buffer = [];
          }
          let parsed;
          try {
            parsed = JSON.parse(line);
          } catch {
            results.push({ t: action.t, id: action.id, input: action.input, expect: { error: "bad-response", detail: line } });
            continue;
          }
          results.push({ t: action.t, id: action.id, input: action.input, expect: parsed });
        }
      } catch (error) {
        // 超时/异常归因到"当前正在等待的 action"，不能伪造 c0000
        const current = actions[results.length] ?? { t: "call", id: "unknown", input: {} };
        results.push({
          t: current.t,
          id: current.id,
          input: current.input ?? {},
          expect: { error: String(error.message ?? error) },
        });
        // 剩余动作不得静默丢弃（DR-08）
        for (const rest of actions.slice(results.length)) {
          results.push({ t: rest.t, id: rest.id, input: rest.input ?? {}, expect: { error: "not-executed" } });
        }
      } finally {
        child.stdin.end();
        child.kill();
        resolve(results);
      }
    })();
  });
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  if (!args.recording || !args.entry || !args.out) usage();

  const timeout = Number(args.timeout ?? 30000);
  const nodePath = args.node ?? process.execPath;

  let lines;
  try {
    lines = readFileSync(args.recording, "utf8")
      .split("\n")
      .map((l) => l.trim())
      .filter((l) => l.length > 0);
  } catch (error) {
    console.error(`driver: 无法读取录制: ${error.message}`);
    process.exit(3); // DR-13
  }
  if (lines.length === 0) {
    console.error("driver: 录制为空");
    process.exit(3);
  }

  const header = lines[0];
  const actions = [];
  try {
    for (const line of lines.slice(1)) actions.push(JSON.parse(line));
  } catch (error) {
    console.error(`driver: 录制不是合法 JSONL: ${error.message}`);
    process.exit(3); // DR-13
  }

  // DR-16 优先：有 --plan 时按计划执行，即使录制里含 ctor/method
  const stateful = !args.plan && actions.some((a) => a.t === "ctor" || a.t === "method");
  if (stateful) {
    const results = await runStateful(actions, args.entry, nodePath, timeout);
    const out = [header];
    for (const item of results) out.push(JSON.stringify(item));
    const NL0 = String.fromCharCode(10);
    const tmp0 = `${args.out}.tmp`;
    writeFileSync(tmp0, out.join(NL0) + NL0, "utf8");
    renameSync(tmp0, args.out);
    console.log(`driver: wrote ${out.length - 1} stateful action(s) -> ${args.out}`);
    return;
  }

  const observedLines = [header]; // DR-04：header 原样复制（不能再 JSON.stringify）

  // DR-16：--plan 模式（fuzz 用），逐个 input-set item 执行
  if (args.plan) {
    let plan;
    try {
      plan = JSON.parse(readFileSync(args.plan, "utf8"));
    } catch (error) {
      console.error(`driver: 无法读取计划: ${error.message}`);
      process.exit(3);
    }
    const items = Array.isArray(plan.items) ? plan.items : [];
    for (const item of items) {
      const argv = Array.isArray(item.argv) ? item.argv : [];
      const env = { PATH: process.env.PATH ?? "", ...(item.env ?? {}) };
      const result = spawnSync(nodePath, [args.entry, ...argv], {
        cwd: item.cwd ?? ".",
        env,
        input: item.stdin ?? "",
        timeout,
        maxBuffer: MAX_CAPTURE * 4,
        encoding: "utf8",
      });
      const planOut = capture(result.stdout ?? "", "stdout");
      const planErr = capture(result.stderr ?? "", "stderr");
      const expect =
        result.error?.code === "ETIMEDOUT"
          ? { exit: -1, stdout: "", stderr: "", error: "timeout" }
          : result.error
            ? {
                exit: -1,
                stdout: "",
                stderr: String(result.error.message ?? result.error),
                error: "spawn-failed",
                detail: String(result.error.message ?? result.error),
              }
            : { exit: result.status ?? -1, stdout: planOut.text, stderr: planErr.text };
      observedLines.push(
        JSON.stringify({ t: "call", id: actionIdFromPlanItem(item.id), input: { argv, stdin: item.stdin ?? "" }, expect }),
      );
    }
    const NL2 = String.fromCharCode(10);
    const tmp2 = `${args.out}.tmp`;
    writeFileSync(tmp2, observedLines.join(NL2) + NL2, "utf8");
    renameSync(tmp2, args.out);
    console.log(`driver: wrote ${observedLines.length - 1} plan action(s) -> ${args.out}`);
    return;
  }

  for (const action of actions) {
    const input = action.input ?? {};
    const argv = Array.isArray(input.argv) ? input.argv : [];
    const env = { PATH: process.env.PATH ?? "", ...(input.env ?? {}) }; // DR-12
    const cwd = input.cwd ?? ".";

    const result = spawnSync(nodePath, [args.entry, ...argv], {
      cwd,
      env,
      input: input.stdin ?? "",
      timeout, // DR-10
      maxBuffer: MAX_CAPTURE * 4,
      encoding: "utf8",
    });

    if (result.error && result.error.code === "ETIMEDOUT") {
      observedLines.push(
        JSON.stringify({
          t: "call",
          id: action.id,
          input,
          expect: { exit: -1, stdout: "", stderr: "", error: "timeout" },
        }),
      );
      continue;
    }
    if (result.error) {
      observedLines.push(
        JSON.stringify({
          t: "call",
          id: action.id,
          input,
          expect: {
            exit: -1,
            stdout: "",
            stderr: String(result.error.message ?? result.error),
            error: "spawn-failed",
          },
        }),
      );
      continue; // DR-11
    }

    const stdout = capture(result.stdout, "stdout");
    const stderr = capture(result.stderr, "stderr");
    const expect = {
      exit: result.status === null ? -(result.signal ? 1 : 0) : result.status, // DR-06
      stdout: stdout.text,
      stderr: stderr.text,
    };
    if (stdout.truncated) expect.truncated = stdout.truncated;
    if (stderr.truncated) expect.truncated = stderr.truncated;
    observedLines.push(JSON.stringify({ t: "call", id: action.id, input, expect }));
  }

  // DR-13：先写临时文件再改名，避免留下半成品
  const tmp = `${args.out}.tmp`;
  const NL = String.fromCharCode(10);
  writeFileSync(tmp, observedLines.join(NL) + NL, "utf8");
  renameSync(tmp, args.out);
  console.log(`driver: wrote ${observedLines.length - 1} observed action(s) -> ${args.out}`);
}

main().catch((error) => {
  console.error(`driver: ${error.message ?? error}`);
  process.exit(4);
});
