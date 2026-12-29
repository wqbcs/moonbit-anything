#!/usr/bin/env node
// dev-loop 规划产物校验脚本。零依赖，需要 Node 18 以上。
//
// 用法：node validate.mjs <规划目录> [--json]
//       node validate.mjs <规划目录> --ready [条数] [--lane 泳道] [--claims 认领目录] [--json]
//       node validate.mjs <规划目录> --append-card 泳道 卡片文件 | --append-log 日志文件
//       （从文件追加任务卡、日志，内容不经过 shell 解释，反引号和 $ 原样保留）
// 退出码：0 表示 0 问题；1 表示有问题；2 表示用法错误或目录不存在。
//
// --ready 不做校验汇报，只列出现在可以做的任务，已按选择顺序排好：P0 先于 P3，S 先于 M，
// 能解锁更多后续任务的优先。执行者用它选任务，不必把整份台账读进上下文。
//
// 检查项（环境里跑不了本脚本时，照这个清单逐项手查，并在日志里注明是手查）：
//   1  台账 BACKLOG.json 可以解析
//   2  每个任务的字段取值合法
//   3  编号唯一，并且和泳道前缀一致
//   4  依赖的任务存在
//   5  依赖没有环
//   6  优先级没有倒挂：被依赖的任务优先级不低于依赖它的任务
//   7  冻结的任务写了触发条件
//   8  完成的任务写了验证结果
//   9  体量为 L 的任务不处于待做状态（应先拆分）
//   10 每个任务都有任务卡，每张任务卡都在台账里
//   11 P0、P1 的任务卡字段完整，证据标了 [V] 或 [U]（方括号里可以带说明，如 [V 见日志]）；类型是"修复"的还要写"不能变的行为"
//   12 P2、P3 的任务卡至少有验收
//   13 决策记录有备选对比和退出条件
//   14 人工队列每一项的 8 个字段都填了
//   15 D2 任务出现在人工队列里，并且不处于待做状态
//   16 状态文件的信号合法
//   17 执行者提示词不超过 90 行、5000 个字符
//   18 没有未填的占位符和未删的填写说明
//   19 相对链接指向的文件存在
//   20 文档里引用的任务编号都存在
//   21 D1 任务指向已有的决策记录
//   22 任务卡的"适用规范"指向已有的规范文件
//   23 已评审的规格里，每条需求都有任务（写明不做的除外）
//   24 任务引用的需求存在，待做任务引用的规格已经评审过
//   25 做完的任务实现的需求，至少有一个含测试代码的测试文件提到它的编号（标了 [人工] 的除外）
//   26 规范文件的头部合法，规则文件引用的领域存在
//   27 已评审的规格里，需求没有含糊的词（同一行有数字的除外）
//   28 导出到各个 AI 编程工具的规则文件和源规范一致
//   29 配置的"文档"一节里标"要"的文档都在，并写了状态
//   30 编号链完整：业务目标 → 产品需求的功能 → 规格
//   31 接口编号不重复，被引用的接口编号存在
//   32 调研文档引用的结论都在结论台账里，台账里每条结论都写了来源或标了 [U]
//   33 skill 反馈（SKILL-FEEDBACK.md）每一条有编号、日期、版本、角色，写了位置、现象、绕法
//
// --trace 列出每份规格的需求、实现它的任务、提到它的测试文件，不做校验汇报。
// --drift 文档体检，不做校验汇报：哪些文档可能落后于代码或进度，规划侧在定向和检查点时看。

import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import crypto from 'node:crypto';

const args = process.argv.slice(2);
const asJson = args.includes('--json');
const opts = { ready: null, lane: null, claims: null, archive: false, set: null, add: null, trace: false, drift: false };
const positional = [];
for (let i = 0; i < args.length; i += 1) {
  const a = args[i];
  if (a === '--ready') { opts.ready = /^\d+$/.test(args[i + 1] || '') ? Number(args[++i]) : 10; continue; }
  if (a === '--archive') { opts.archive = true; continue; }
  if (a === '--trace') { opts.trace = true; continue; }
  if (a === '--drift') { opts.drift = true; continue; }
  if (a === '--add') { opts.add = { id: args[++i] || '', pairs: [], plan: false }; while (i + 1 < args.length && (/^[a-z]+=/.test(args[i + 1]) || args[i + 1] === '--plan')) { const x = args[++i]; if (x === '--plan') opts.add.plan = true; else opts.add.pairs.push(x); } continue; }
  if (a === '--set') { opts.set = { id: args[++i] || '', pairs: [] }; while (i + 1 < args.length && (/^[a-z]+=/.test(args[i + 1]) || args[i + 1] === '--plan')) { const x = args[++i]; if (x !== '--plan') opts.set.pairs.push(x); } continue; }
  if (a === '--lane' || a === '--claims') { opts[a.slice(2)] = args[++i] || null; continue; }
  if (a === '--append-card') { opts.appendCard = { lane: args[++i] || '', file: args[++i] || '' }; continue; }
  if (a === '--append-log') { opts.appendLog = args[++i] || ''; continue; }
  if (a === '--append-feedback') { opts.appendFeedback = args[++i] || ''; continue; }
  if (a.startsWith('--')) continue;
  positional.push(a);
}
const dirArg = positional[0];
if (!dirArg) {
  console.error('用法：node validate.mjs <规划目录> [--json]');
  console.error('      node validate.mjs <规划目录> --ready [条数] [--lane 泳道] [--claims 认领目录] [--json]');
  console.error('      node validate.mjs <规划目录> --set 编号 status=done result="命令和输出摘要"');
  console.error('      node validate.mjs <规划目录> --set 编号 --plan p=P1 type=收尾 size=S deps=A-001 reqs=REQ-X-01（规划侧）');
  console.error('      node validate.mjs <规划目录> --add 编号 title=标题 type=修复 p=P1 size=S [decision=D0] [deps=A-001,A-002] [reqs=REQ-X-01]（定 D1 要规划侧加 --plan）');
  console.error('      node validate.mjs <规划目录> --append-card 泳道 卡片文件（追加到 lanes/泳道.md）');
  console.error('      node validate.mjs <规划目录> --append-log 日志文件（追加到 LOG.md）');
  console.error('      node validate.mjs <规划目录> --append-feedback 反馈文件（追加到 SKILL-FEEDBACK.md，补上编号、日期、skill 版本）');
  console.error('      node validate.mjs <规划目录> --archive');
  console.error('      node validate.mjs <规划目录> --trace | --drift [--json]');
  process.exit(2);
}
const root = path.resolve(dirArg);
if (!fs.existsSync(root) || !fs.statSync(root).isDirectory()) {
  console.error(`找不到规划目录：${root}`);
  process.exit(2);
}

const PRIORITIES = ['P0', 'P1', 'P2', 'P3'];
const SIZES = ['S', 'M', 'L'];
const DECISIONS = ['D0', 'D1', 'D2'];
const REQ_RE = /^REQ-[A-Z][A-Z0-9]*-\d{2,3}$/;

// 台账的写法：顶层每个键一行，lanes 和 tasks 里每一项占一行。改一条任务的状态，差异只有一行。
const inline = (v) => (Array.isArray(v) ? `[${v.map(inline).join(', ')}]`
  : v && typeof v === 'object' ? `{ ${Object.entries(v).map(([k, x]) => `${JSON.stringify(k)}: ${inline(x)}`).join(', ')} }` : JSON.stringify(v));
function formatLedger(j) {
  const body = Object.entries(j).map(([k, v]) => (Array.isArray(v) && v.some((x) => x && typeof x === 'object')
    ? `  ${JSON.stringify(k)}: [\n${v.map((x) => `    ${inline(x)}`).join(',\n')}\n  ]`
    : `  ${JSON.stringify(k)}: ${inline(v)}`));
  return `{\n${body.join(',\n')}\n}\n`;
}

// ---------- 从文件追加任务卡、日志（--append-card、--append-log）----------
// 为什么要它：agent 用 shell 拼字符串往 Markdown 里追加时，反引号和 $ 会被 shell 当成命令替换执行
// （试用中卡片里的 go test 真被执行过一次）。内容先用写文件的工具写进临时文件，再用这两个子命令追加，不经过 shell 解释。
const appendFrom = (target, file, check) => {
  let text;
  try { text = fs.readFileSync(path.resolve(file), 'utf8'); } catch (e) { console.error(`读不了 ${file}：${e.message}`); process.exit(2); }
  text = text.replace(/^﻿/, '').trim();
  if (!text) { console.error(`${file} 是空的`); process.exit(2); }
  const err = check ? check(text) : null;
  if (err) { console.error(err); process.exit(2); }
  const old = fs.existsSync(target) ? fs.readFileSync(target, 'utf8') : '';
  fs.writeFileSync(target, `${old.replace(/\s*$/, '')}${old.trim() ? '\n\n' : ''}${text}\n`);
};
if (opts.appendCard) {
  const { lane, file } = opts.appendCard;
  if (!/^[A-Za-z][A-Za-z0-9_-]*$/.test(lane) || !file) { console.error('写法：--append-card 泳道 卡片文件'); process.exit(2); }
  const target = path.join(root, 'lanes', `${lane}.md`);
  if (!fs.existsSync(target)) { console.error(`没有泳道文件 lanes/${lane}.md`); process.exit(2); }
  appendFrom(target, file, (t) => (/^### [A-Z][A-Z0-9]*-\d{3} /.test(t) ? null : '卡片文件要以"### 编号 标题"开头'));
  const ids = [...fs.readFileSync(path.join(root, 'lanes', `${lane}.md`), 'utf8').matchAll(/^### ([A-Z][A-Z0-9]*-\d{3}) /gm)].map((m) => m[1]);
  const cardId = (/^### ([A-Z][A-Z0-9]*-\d{3}) /.exec(fs.readFileSync(path.resolve(file), 'utf8').replace(/^﻿/, '').trim()) || [])[1];
  let inLedger = false;
  try { inLedger = (JSON.parse(fs.readFileSync(path.join(root, 'BACKLOG.json'), 'utf8')).tasks || []).some((x) => x && x.id === cardId); } catch { /* 台账读不了时按没登记提示 */ }
  console.log(`已追加到 lanes/${lane}.md（文件里现有 ${ids.length} 张卡）。${inLedger ? `${cardId} 台账里已经有了，` : `${cardId} 还要用 --add 登进台账，`}再运行一次校验。`);
  process.exit(0);
}
if (opts.appendLog) {
  appendFrom(path.join(root, 'LOG.md'), opts.appendLog);
  console.log('已追加到 LOG.md。');
  process.exit(0);
}

// ---------- 记一条 skill 反馈（--append-feedback）----------
// 用 skill 时碰到 skill 本身的毛病（歧义、矛盾、脚本出错、代价太大、没有规则），记进 R/SKILL-FEEDBACK.md，
// 攒下来交给维护者。编号、日期、skill 版本由这里补，格式统一，汇总工具（feedback.mjs）才读得出来。
const FEEDBACK_FIELDS = ['角色', '位置', '现象', '绕法', '建议'];
const FEEDBACK_REQUIRED = ['位置', '现象', '绕法'];
if (opts.appendFeedback) {
  let text;
  try { text = fs.readFileSync(path.resolve(opts.appendFeedback), 'utf8').replace(/^﻿/, ''); } catch (e) { console.error(`读不了 ${opts.appendFeedback}：${e.message}`); process.exit(2); }
  const fields = {};
  for (const line of text.split(/\r?\n/)) {
    const m = /^\s*-?\s*([^：:\s]+)[：:]\s*(.*)$/.exec(line);
    if (m && FEEDBACK_FIELDS.includes(m[1])) fields[m[1]] = m[2].trim();
  }
  const missing = FEEDBACK_REQUIRED.filter((k) => !fields[k]);
  if (missing.length) { console.error(`反馈缺少 ${missing.join('、')}。文件里一行一项，写成"位置：……""现象：……""绕法：……"（"角色""建议"可选）`); process.exit(2); }
  const target = path.join(root, 'SKILL-FEEDBACK.md');
  // 初始化时由模板生成；早期初始化的仓库还没有这个文件，就建一个最简的
  const old = fs.existsSync(target) ? fs.readFileSync(target, 'utf8')
    : '# dev-loop 反馈\n\n用 dev-loop 时碰到的 skill 本身的毛病记在这里，攒下来交给维护者改进 skill。写法见 skill 的 assets/templates/SKILL-FEEDBACK.md。\n\n## 记录\n';
  const nums = [...old.matchAll(/^### SF-(\d{3})/gm)].map((m) => Number(m[1]));
  const id = `SF-${String((nums.length ? Math.max(...nums) : 0) + 1).padStart(3, '0')}`;
  let version = '未知';
  try { version = (/^-\s*skill 版本[:：]\s*`?([^`\s（(]+)/m.exec(fs.readFileSync(path.join(root, 'CONFIG.md'), 'utf8')) || [])[1] || '未知'; } catch { /* 没有配置按未知 */ }
  // 本地日期：toISOString 给的是 UTC 日期，西半球晚上记的会写成第二天
  const now = new Date();
  const day = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')}`;
  const block = [`### ${id} · ${day} · ${version} · ${fields['角色'] || '未写角色'}`, '',
    ...FEEDBACK_FIELDS.filter((k) => k !== '角色' && fields[k]).map((k) => `- ${k}：${fields[k]}`)].join('\n');
  fs.writeFileSync(target, `${old.replace(/\s*$/, '')}\n\n${block}\n`);
  console.log(`已记为 ${id}（skill 版本 ${version}）。`);
  process.exit(0);
}

// ---------- 往台账里加一条任务（--add）----------
// 执行者登记新发现的问题用这个。任务卡由执行者另写进泳道文件的"新问题登记"。
if (opts.add) {
  const ledgerFile = path.join(root, 'BACKLOG.json');
  let ledger;
  try { ledger = JSON.parse(fs.readFileSync(ledgerFile, 'utf8')); }
  catch (e) { console.error(`读不了台账：${e.message}`); process.exit(1); }
  const id = opts.add.id;
  const m = /^([A-Z][A-Z0-9]*)-(\d{3})$/.exec(id);
  if (!m) { console.error(`编号应为"大写前缀-三位序号"，例如 CORE-014：${id}`); process.exit(2); }
  const archivedFile = path.join(root, 'archive', 'BACKLOG.json');
  const archivedTasks = fs.existsSync(archivedFile) ? (JSON.parse(fs.readFileSync(archivedFile, 'utf8')).tasks || []) : [];
  if ([...(ledger.tasks || []), ...archivedTasks].some((t) => t && t.id === id)) { console.error(`编号 ${id} 已经用过`); process.exit(2); }
  const t = { id, lane: m[1], title: '', type: '', p: '', size: '', decision: 'D0', deps: [], status: 'todo', trigger: null, result: null };
  const ALLOWED = { title: null, type: ['新增', '简化', '收尾', '修复', '验证'], p: ['P0', 'P1', 'P2', 'P3'], size: ['S', 'M', 'L'], decision: ['D0', 'D1', 'D2'], deps: 'list', reqs: 'list', status: ['todo', 'frozen'], trigger: null };
  for (const pair of opts.add.pairs) {
    const k = pair.slice(0, pair.indexOf('=')); const v = pair.slice(pair.indexOf('=') + 1);
    if (!(k in ALLOWED)) { console.error(`--add 只能写 ${Object.keys(ALLOWED).join('、')}，不能写 ${k}`); process.exit(2); }
    if (Array.isArray(ALLOWED[k]) && !ALLOWED[k].includes(v)) { console.error(`${k} 只能是 ${ALLOWED[k].join('、')}`); process.exit(2); }
    t[k] = ALLOWED[k] === 'list' ? v.split(',').map((x) => x.trim()).filter(Boolean) : v;
  }
  // 执行侧登记的任务不能定 D1：决策要在规划侧做（D1 任务要指向已有的决策记录），执行者填了 D1 之后自己也改不回来
  if (t.decision === 'D1' && !opts.add.plan) { console.error('执行侧登记的任务不能定 D1：决策要在规划侧做。改成 D0，只做不需要决策的部分；需要决策的部分写进日志交规划侧。规划侧登记 D1 任务加 --plan'); process.exit(2); }
  const missing = ['title', 'type', 'p', 'size'].filter((k) => !t[k]);
  if (missing.length) { console.error(`--add 缺少 ${missing.join('、')}`); process.exit(2); }
  // 泳道可以写成字符串，也可以写成 { prefix, title }。已有就不加；按已有的写法补新泳道。
  if (Array.isArray(ledger.lanes) && !ledger.lanes.some((l) => (typeof l === 'string' ? l : l && l.prefix) === t.lane)) {
    ledger.lanes.push(ledger.lanes.some((l) => l && typeof l === 'object') ? { prefix: t.lane, title: t.lane } : t.lane);
  }
  ledger.tasks = [...(ledger.tasks || []), t];
  fs.writeFileSync(ledgerFile, formatLedger(ledger));
  const laneFile = path.join(root, 'lanes', `${t.lane}.md`);
  const hasCard = fs.existsSync(laneFile) && new RegExp(`^### ${id} `, 'm').test(fs.readFileSync(laneFile, 'utf8'));
  console.log(`已加入 ${id}：${t.title}。${hasCard ? '' : `记得在 lanes/${t.lane}.md 里写它的任务卡（--append-card），`}再运行一次校验。`);
  process.exit(0);
}

// ---------- 改台账里的一条任务（--set）----------
// 执行者改状态和结果用这个，不手工改 JSON：格式保持一致，字段值当场校验。
// 规划侧加上 --plan，还能改标题、类型、优先级、体量、决策级别、依赖和需求编号。执行者不用 --plan。
if (opts.set) {
  const ALLOWED = { status: ['todo', 'done', 'blocked', 'frozen'], result: null, trigger: null };
  const PLAN = { title: null, type: ['新增', '简化', '收尾', '修复', '验证'], p: PRIORITIES, size: SIZES, decision: DECISIONS, deps: 'list', reqs: 'list' };
  if (args.includes('--plan')) Object.assign(ALLOWED, PLAN);
  const ledgerFile = path.join(root, 'BACKLOG.json');
  let ledger;
  try { ledger = JSON.parse(fs.readFileSync(ledgerFile, 'utf8')); }
  catch (e) { console.error(`读不了台账：${e.message}`); process.exit(1); }
  const t = (ledger.tasks || []).find((x) => x && x.id === opts.set.id);
  if (!t) { console.error(`台账里没有任务 ${opts.set.id}`); process.exit(1); }
  if (!opts.set.pairs.length) { console.error('没有要改的字段。写法：--set 编号 status=done result="..."'); process.exit(2); }
  for (const pair of opts.set.pairs) {
    const k = pair.slice(0, pair.indexOf('=')); const v = pair.slice(pair.indexOf('=') + 1);
    if (!(k in ALLOWED)) { console.error(`只能改 ${Object.keys(ALLOWED).join('、')}，不能改 ${k}${k in PLAN ? '（规划侧加 --plan 才能改）' : ''}`); process.exit(2); }
    if (Array.isArray(ALLOWED[k]) && !ALLOWED[k].includes(v)) { console.error(`${k} 只能是 ${ALLOWED[k].join('、')}`); process.exit(2); }
    if (ALLOWED[k] === 'list') { t[k] = v.split(',').map((x) => x.trim()).filter(Boolean); continue; }
    t[k] = v === '' || v === 'null' ? null : v;
  }
  if (t.status === 'done' && !t.result) { console.error(`${t.id} 改成 done 时要同时写 result`); process.exit(2); }
  fs.writeFileSync(ledgerFile, formatLedger(ledger));
  console.log(`${t.id}：${opts.set.pairs.join('，')}`);
  process.exit(0);
}
const STATUSES = ['todo', 'done', 'blocked', 'frozen'];
const TYPES = ['新增', '简化', '收尾', '修复', '验证'];
const SIGNALS = ['CONTINUE', 'REPLAN', 'BLOCKED', 'DONE'];
const ID_RE = /^([A-Z][A-Z0-9]*)-(\d{3})$/;
const FULL_FIELDS = ['证据', '预期收益', '做法', '涉及文件', '验收', '不做什么', '风险和回滚'];
const ALL_FIELDS = [...FULL_FIELDS, '假设', '适用规范', '先读', '不能变的行为'];
const MAX_PROMPT_LINES = 90;
const MAX_PROMPT_CHARS = 5000;

const problems = [];
const ran = [];
const skipped = [];
const problem = (check, msg) => problems.push({ check, msg });
const markRan = (name) => { if (!ran.includes(name)) ran.push(name); };
const markSkipped = (name, why) => skipped.push({ check: name, why });

const rel = (p) => path.relative(root, p).split(path.sep).join('/');
const readText = (p) => fs.readFileSync(p, 'utf8').replace(/^﻿/, '');
const exists = (p) => fs.existsSync(p);
const isEmpty = (v) => v === null || v === undefined || /^(无|没有|—|-|不涉及)?$/.test(String(v).trim());

// 去掉围栏代码块，保留行号。模板里的示例写在代码块里，不应被当成正文。
function stripFences(text) {
  let inFence = false;
  return text.split(/\r?\n/).map((line) => {
    if (/^\s*(```|~~~)/.test(line)) { inFence = !inFence; return ''; }
    return inFence ? '' : line;
  });
}

function listMarkdown(dir) {
  const out = [];
  if (!exists(dir)) return out;
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      if (entry.name === 'node_modules' || entry.name.startsWith('.')) continue;
      // archive/legacy-*/ 放接管时原样保留的别的体系的旧产物，格式不同，不按本 skill 的规则检查
      if (entry.name.startsWith('legacy') && dir === path.join(root, 'archive')) continue;
      out.push(...listMarkdown(full));
    } else if (entry.name.toLowerCase().endsWith('.md')) {
      out.push(full);
    }
  }
  return out;
}

// ---------- 台账 ----------
let tasks = [];
let ledgerOk = false;
const ledgerPath = path.join(root, 'BACKLOG.json');
if (!exists(ledgerPath)) {
  problem('台账可以解析', '找不到 BACKLOG.json');
} else {
  try {
    const ledger = JSON.parse(readText(ledgerPath));
    if (!ledger || !Array.isArray(ledger.tasks)) {
      problem('台账可以解析', 'BACKLOG.json 里没有 tasks 数组');
    } else {
      tasks = ledger.tasks;
      ledgerOk = true;
    }
  } catch (e) {
    problem('台账可以解析', `BACKLOG.json 不是合法的 JSON：${e.message}`);
  }
}
markRan('台账可以解析');

// 归档：做完的任务可以移到 archive/ 下，台账和泳道文件不随项目变大。归档的编号仍然算存在、算完成。
const archivePath = path.join(root, 'archive', 'BACKLOG.json');
let archived = [];
if (exists(archivePath)) {
  try { archived = JSON.parse(readText(archivePath)).tasks || []; }
  catch (e) { problem('台账可以解析', `archive/BACKLOG.json 不是合法的 JSON：${e.message}`); }
}
const archivedIds = new Set(archived.map((t) => t && t.id).filter(Boolean));

const byId = new Map();
if (ledgerOk) {
  markRan('字段取值合法');
  markRan('编号唯一并且和泳道前缀一致');
  tasks.forEach((t, i) => {
    const label = t && typeof t.id === 'string' ? t.id : `第 ${i + 1} 条`;
    if (!t || typeof t !== 'object') { problem('字段取值合法', `${label}：不是对象`); return; }
    const m = typeof t.id === 'string' ? ID_RE.exec(t.id) : null;
    if (!m) problem('字段取值合法', `${label}：编号应为"大写前缀-三位序号"，例如 CORE-001`);
    if (isEmpty(t.title)) problem('字段取值合法', `${label}：缺少标题`);
    if (!TYPES.includes(t.type)) problem('字段取值合法', `${label}：类型应为 ${TYPES.join('、')} 之一`);
    if (!PRIORITIES.includes(t.p)) problem('字段取值合法', `${label}：优先级应为 ${PRIORITIES.join('、')} 之一`);
    if (!SIZES.includes(t.size)) problem('字段取值合法', `${label}：体量应为 ${SIZES.join('、')} 之一`);
    if (!DECISIONS.includes(t.decision)) problem('字段取值合法', `${label}：决策级别应为 ${DECISIONS.join('、')} 之一`);
    if (!STATUSES.includes(t.status)) problem('字段取值合法', `${label}：状态应为 ${STATUSES.join('、')} 之一`);
    if (!Array.isArray(t.deps)) problem('字段取值合法', `${label}：deps 应为数组`);
    if (t.reqs !== undefined && (!Array.isArray(t.reqs) || t.reqs.some((x) => !REQ_RE.test(String(x))))) problem('字段取值合法', `${label}：reqs 应为需求编号的数组，例如 ["REQ-TAG-01"]`);
    if (m && t.lane !== m[1]) problem('编号唯一并且和泳道前缀一致', `${label}：泳道是 ${t.lane}，和编号前缀 ${m[1]} 不一致`);
    if (typeof t.id === 'string') {
      if (byId.has(t.id)) problem('编号唯一并且和泳道前缀一致', `${t.id}：编号重复`);
      if (archivedIds.has(t.id)) problem('编号唯一并且和泳道前缀一致', `${t.id}：这个编号已经在归档里用过`);
      else byId.set(t.id, t);
    }
  });

  markRan('依赖的任务存在');
  markRan('优先级没有倒挂');
  for (const t of byId.values()) {
    for (const d of Array.isArray(t.deps) ? t.deps : []) {
      if (archivedIds.has(d)) continue;
      const dep = byId.get(d);
      if (!dep) { problem('依赖的任务存在', `${t.id}：依赖的 ${d} 不在台账里`); continue; }
      const pi = PRIORITIES.indexOf(t.p);
      const di = PRIORITIES.indexOf(dep.p);
      if (pi >= 0 && di >= 0 && di > pi) {
        problem('优先级没有倒挂', `${t.id}（${t.p}）依赖 ${d}（${dep.p}）：被依赖的任务优先级不得更低`);
      }
    }
  }

  markRan('依赖没有环');
  const state = new Map();
  const reported = new Set();
  const visit = (id, trail) => {
    if (state.get(id) === 2) return;
    if (state.get(id) === 1) {
      const cycle = [...trail.slice(trail.indexOf(id)), id].join(' → ');
      const key = [...trail.slice(trail.indexOf(id))].sort().join(',');
      if (!reported.has(key)) { reported.add(key); problem('依赖没有环', `依赖成环：${cycle}`); }
      return;
    }
    state.set(id, 1);
    const t = byId.get(id);
    for (const d of Array.isArray(t.deps) ? t.deps : []) if (byId.has(d)) visit(d, [...trail, id]);
    state.set(id, 2);
  };
  for (const id of byId.keys()) visit(id, []);

  markRan('冻结的任务写了触发条件');
  markRan('完成的任务写了验证结果');
  markRan('体量为 L 的任务已先拆分');
  for (const t of byId.values()) {
    if (t.status === 'frozen' && isEmpty(t.trigger)) problem('冻结的任务写了触发条件', `${t.id}：状态是 frozen，但没有写 trigger`);
    if (t.status === 'done' && isEmpty(t.result)) problem('完成的任务写了验证结果', `${t.id}：状态是 done，但没有写 result`);
    if (t.size === 'L' && t.status === 'todo') {
      problem('体量为 L 的任务已先拆分', `${t.id}：体量是 L，应先拆成 S 和 M，再把它冻结或删掉`);
    }
  }
}

// ---------- 任务卡 ----------
const cards = new Map();
const lanesDir = path.join(root, 'lanes');
if (exists(lanesDir)) {
  for (const file of listMarkdown(lanesDir)) {
    const lines = stripFences(readText(file));
    let current = null;
    let field = null;
    lines.forEach((line, idx) => {
      const h = /^###\s+([A-Z][A-Z0-9]*-\d{3})(?:\s+(.*))?$/.exec(line);
      if (h) {
        current = { id: h[1], title: (h[2] || '').trim(), file: rel(file), line: idx + 1, fields: {} };
        field = null;
        if (cards.has(h[1])) problem('任务卡和台账一一对应', `${h[1]}：任务卡重复（${cards.get(h[1]).file} 和 ${rel(file)}）`);
        else cards.set(h[1], current);
        return;
      }
      if (/^#{1,3}\s/.test(line)) { current = null; field = null; return; }
      if (!current) return;
      const f = /^-\s*([^：:]+?)\s*[：:]\s*(.*)$/.exec(line);
      if (f && ALL_FIELDS.includes(f[1])) {
        field = f[1];
        current.fields[field] = f[2].trim();
        return;
      }
      if (field && /^\s+\S/.test(line)) current.fields[field] += ` ${line.trim()}`;
      else if (line.trim() !== '') field = null;
    });
  }
}

// ---------- 规范文件的适用范围 ----------
// 分领域规范的开头可以写：
//   ---
//   适用文件: lib/**/presentation/**, lib/**/widgets/**
//   说明: 改界面代码时读
//   ---
// 任务卡"涉及文件"里的路径落在适用文件里，--ready 就把这份规范列给执行者。没写适用文件的只能靠卡片的"适用规范"点名。
function globRe(glob) {
  let re = '';
  for (let i = 0; i < glob.length; i += 1) {
    const c = glob[i];
    if (c === '*') {
      if (glob[i + 1] === '*') { if (glob[i + 2] === '/') { re += '(?:.*/)?'; i += 2; } else { re += '.*'; i += 1; } } else re += '[^/]*';
    } else if (c === '?') re += '[^/]';
    else if (c === '{') { const end = glob.indexOf('}', i); if (end < 0) { re += '\\{'; continue; } re += `(?:${glob.slice(i + 1, end).split(',').map((s) => s.replace(/[.+^$()|[\]\\]/g, '\\$&')).join('|')})`; i = end; }
    else re += c.replace(/[.+^$()|[\]\\]/g, '\\$&');
  }
  return new RegExp(`^${re}$`);
}
const standardsDir = path.join(root, 'standards');
const standards = [];
const standardsHeadErrors = [];
const archDir = path.join(root, 'arch');
const scopedFiles = [...(exists(standardsDir) ? listMarkdown(standardsDir).map((f) => [f, path.basename(f, '.md')]) : []),
  ...(exists(archDir) ? listMarkdown(archDir).map((f) => [f, `arch/${path.basename(f, '.md')}`]) : [])];
if (scopedFiles.length) {
  for (const [file, name] of scopedFiles) {
    const text = readText(file);
    const fm = /^---\r?\n([\s\S]*?)\r?\n---\r?\n/.exec(text);
    const entry = { name, file: rel(file), globs: [], patterns: [], desc: '' };
    if (fm) {
      for (const line of fm[1].split(/\r?\n/)) {
        if (!line.trim()) continue;
        const m = /^\s*([^:：]+)[:：]\s*(.*)$/.exec(line);
        if (!m) { standardsHeadErrors.push(`${entry.file}：头部这一行看不懂：${line.trim()}`); continue; }
        const key = m[1].trim(); const val = m[2].trim().replace(/^["']|["']$/g, '');
        if (key === '适用文件') {
          entry.patterns = val.split(/\s*[,，、]\s*/).filter(Boolean);
          if (!entry.patterns.length) standardsHeadErrors.push(`${entry.file}：适用文件是空的`);
          entry.globs = entry.patterns.map(globRe);
        } else if (key === '说明') entry.desc = val;
        else standardsHeadErrors.push(`${entry.file}：头部只认"适用文件"和"说明"，不认"${key}"`);
      }
    }
    standards.push(entry);
  }
}
const pathTokens = (text) => (String(text || '').match(/[A-Za-z0-9_\-./*{}]+/g) || []).filter((s) => s.includes('/') || /\.[A-Za-z0-9]+$/.test(s)).map((s) => s.replace(/^\.\//, ''));
function cardStandards(card) {
  if (!card) return [];
  const named = String(card.fields['适用规范'] || '').split(/[、，,；;\s]+/).map((x) => x.replace(/`|\.md$/g, '').replace(/^.*standards\//, '')).filter(Boolean);
  const files = pathTokens(`${card.fields['涉及文件'] || ''} ${card.fields['先读'] || ''}`);
  const matched = standards.filter((s) => s.globs.length && files.some((f) => s.globs.some((re) => re.test(f)))).map((s) => s.name);
  return [...new Set([...named, ...matched])];
}

{
  const checksFile = path.join(root, 'checks.json');
  let ruleStds = [];
  if (exists(checksFile)) {
    try { ruleStds = (JSON.parse(readText(checksFile)).rules || []).filter((r) => r && r.standard).map((r) => ({ id: r.id, standard: String(r.standard) })); }
    catch (e) { standardsHeadErrors.push(`checks.json 不是合法的 JSON：${e.message}`); }
  }
  if (!standards.length && !ruleStds.length && !standardsHeadErrors.length) {
    markSkipped('规范文件的头部合法，规则引用的领域存在', '没有分领域规范，规则也没有写领域');
  } else {
    markRan('规范文件的头部合法，规则引用的领域存在');
    standardsHeadErrors.forEach((m) => problem('规范文件的头部合法，规则引用的领域存在', m));
    const names = new Set(standards.filter((s) => !s.name.startsWith('arch/')).map((s) => s.name));
    for (const r of ruleStds) {
      if (r.standard !== 'CONVENTIONS' && !names.has(r.standard)) problem('规范文件的头部合法，规则引用的领域存在', `checks.json 的规则 ${r.id}：standard 写的是"${r.standard}"，但没有 standards/${r.standard}.md。还没写分领域规范时写 CONVENTIONS`);
    }
  }
}

{
  const withStd = [...cards.values()].filter((c) => !isEmpty(c.fields['适用规范']));
  if (withStd.length === 0) {
    markSkipped('任务卡的"适用规范"指向已有的规范文件', '没有任务卡写了适用规范');
  } else {
    markRan('任务卡的"适用规范"指向已有的规范文件');
    for (const c of withStd) {
      for (const name of String(c.fields['适用规范']).split(/[、，,；;\s]+/).map((x) => x.replace(/`|\.md$/g, '').replace(/^.*standards\//, '')).filter(Boolean)) {
        if (!exists(path.join(root, 'standards', `${name}.md`))) problem('任务卡的"适用规范"指向已有的规范文件', `${c.id}：适用规范写了"${name}"，但没有 standards/${name}.md`);
      }
    }
  }
}

if (ledgerOk) {
  if (!exists(lanesDir)) {
    if (tasks.length > 0) problem('任务卡和台账一一对应', '台账里有任务，但找不到 lanes 目录');
    else markSkipped('任务卡相关的检查', '还没有任务');
  }
  if (exists(lanesDir) || tasks.length > 0) {
    markRan('任务卡和台账一一对应');
    markRan('P0、P1 的任务卡字段完整并标了 [V] 或 [U]');
    markRan('P2、P3 的任务卡有验收');
    for (const t of byId.values()) {
      const card = cards.get(t.id);
      if (!card) { problem('任务卡和台账一一对应', `${t.id}：台账里有，但 lanes 下没有它的任务卡`); continue; }
      if (t.p === 'P0' || t.p === 'P1') {
        for (const name of FULL_FIELDS) {
          if (isEmpty(card.fields[name])) problem('P0、P1 的任务卡字段完整并标了 [V] 或 [U]', `${t.id}（${card.file}）：缺少"${name}"`);
        }
        if (t.type === '修复' && isEmpty(card.fields['不能变的行为'])) problem('P0、P1 的任务卡字段完整并标了 [V] 或 [U]', `${t.id}（${card.file}）：类型是修复，缺少"不能变的行为"：修好之后哪些现有行为必须保持原样，验收里要有守住它们的测试`);
        if (!isEmpty(card.fields['证据']) && !/\[[VU](?:\]|[\s：:，,（(])/.test(card.fields['证据'])) {
          problem('P0、P1 的任务卡字段完整并标了 [V] 或 [U]', `${t.id}（${card.file}）：证据没有标 [V] 或 [U]`);
        }
      } else if (isEmpty(card.fields['验收'])) {
        problem('P2、P3 的任务卡有验收', `${t.id}（${card.file}）：缺少"验收"`);
      }
    }
    for (const card of cards.values()) {
      if (!byId.has(card.id)) problem('任务卡和台账一一对应', `${card.id}（${card.file}）：有任务卡，但不在台账里`);
    }
  }
}

// ---------- 决策记录 ----------
const adrDir = path.join(root, 'adr');
const adrFiles = listMarkdown(adrDir);
if (adrFiles.length === 0) {
  markSkipped('决策记录有备选对比和退出条件', '没有决策记录');
} else {
  markRan('决策记录有备选对比和退出条件');
  for (const file of adrFiles) {
    const lines = stripFences(readText(file));
    for (const section of ['备选', '退出条件']) {
      const start = lines.findIndex((l) => /^##\s/.test(l) && l.includes(section));
      if (start < 0) { problem('决策记录有备选对比和退出条件', `${rel(file)}：缺少"${section}"一节`); continue; }
      let body = '';
      for (let i = start + 1; i < lines.length && !/^##\s/.test(lines[i]); i++) body += lines[i].trim();
      if (body === '') problem('决策记录有备选对比和退出条件', `${rel(file)}："${section}"一节是空的`);
    }
  }
}

// ---------- 人工队列 ----------
const queuePath = path.join(root, 'HUMAN-QUEUE.md');
let queueText = null;
if (!exists(queuePath)) {
  markSkipped('人工队列每一项的 8 个字段都填了', '没有 HUMAN-QUEUE.md');
} else {
  markRan('人工队列每一项的 8 个字段都填了');
  queueText = readText(queuePath);
  const lines = stripFences(queueText);
  const header = lines.findIndex((l) => l.trim().startsWith('|') && l.includes('要做什么'));
  if (header < 0) {
    problem('人工队列每一项的 8 个字段都填了', 'HUMAN-QUEUE.md 里找不到表头（应包含"要做什么"）');
  } else {
    for (let i = header + 2; i < lines.length && lines[i].trim().startsWith('|'); i++) {
      const cells = lines[i].trim().replace(/^\|/, '').replace(/\|$/, '').split('|').map((c) => c.trim());
      if (cells.length !== 8) { problem('人工队列每一项的 8 个字段都填了', `HUMAN-QUEUE.md 第 ${i + 1} 行：应有 8 列，实际 ${cells.length} 列`); continue; }
      const empty = cells.findIndex((c) => c === '');
      if (empty >= 0) problem('人工队列每一项的 8 个字段都填了', `HUMAN-QUEUE.md 第 ${i + 1} 行：第 ${empty + 1} 列是空的`);
    }
  }
}

if (ledgerOk) {
  const d2 = [...byId.values()].filter((t) => t.decision === 'D2' && t.status !== 'done');
  if (d2.length === 0) {
    markSkipped('D2 任务出现在人工队列里', '没有未完成的 D2 任务');
  } else {
    markRan('D2 任务出现在人工队列里');
    for (const t of d2) {
      if (!queueText || !queueText.includes(t.id)) problem('D2 任务出现在人工队列里', `${t.id}：决策级别是 D2，但人工队列里没有提到它`);
      if (t.status === 'todo') problem('D2 任务出现在人工队列里', `${t.id}：决策级别是 D2 的任务不能是待做。状态写 frozen，触发条件写人工队列里对应的那一项`);
    }
  }

  const d1 = [...byId.values()].filter((t) => t.decision === 'D1' && (t.status === 'todo' || t.status === 'blocked'));
  if (d1.length === 0) {
    markSkipped('D1 任务指向已有的决策记录', '没有待做的 D1 任务');
  } else {
    markRan('D1 任务指向已有的决策记录');
    const adrDir = path.join(root, 'adr');
    const adrIds = new Set((exists(adrDir) ? listMarkdown(adrDir) : [])
      .map((f) => (/(ADR-\d{3})(?!\d)/.exec(path.basename(f)) || [])[1]).filter(Boolean));
    for (const t of d1) {
      const card = cards.get(t.id);
      const text = card ? `${card.title} ${Object.values(card.fields).map(String).join(' ')}` : '';
      // 项目自己的决策记录常用四位编号（ADR-0005），不是本 skill 的三位编号，不算引用
      const refs = text.match(/ADR-\d{3}(?!\d)/g) || [];
      if (refs.length === 0) problem('D1 任务指向已有的决策记录', `${t.id}：决策级别是 D1，任务卡里没有写依据哪一份决策记录。决策要在规划时做完`);
      refs.filter((r) => !adrIds.has(r)).forEach((r) => problem('D1 任务指向已有的决策记录', `${t.id}：任务卡引用的 ${r} 不存在`));
    }
  }
}

// ---------- skill 反馈（检查 33）----------
const feedbackPath = path.join(root, 'SKILL-FEEDBACK.md');
if (exists(feedbackPath)) {
  markRan('skill 反馈的每一条格式完整');
  const blocks = readText(feedbackPath).split(/^(?=### )/m).filter((b) => b.startsWith('### '));
  const seen = new Set();
  for (const b of blocks) {
    const head = b.split('\n')[0];
    const m = /^### (SF-\d{3}) · \d{4}-\d{2}-\d{2} · \S+ · \S+/.exec(head);
    if (!m) { problem('skill 反馈的每一条格式完整', `SKILL-FEEDBACK.md："${head.slice(0, 40)}"不是"### SF-编号 · 日期 · 版本 · 角色"。用 --append-feedback 追加，不要手写`); continue; }
    if (seen.has(m[1])) problem('skill 反馈的每一条格式完整', `SKILL-FEEDBACK.md：编号 ${m[1]} 重复`);
    seen.add(m[1]);
    for (const k of ['位置', '现象', '绕法']) {
      if (!new RegExp(`^- ${k}[：:]\\s*\\S`, 'm').test(b)) problem('skill 反馈的每一条格式完整', `SKILL-FEEDBACK.md：${m[1]} 缺少"${k}"`);
    }
  }
} else markSkipped('skill 反馈的每一条格式完整', '没有 SKILL-FEEDBACK.md');

// ---------- 状态文件 ----------
const statePath = path.join(root, 'state.json');
if (!exists(statePath)) {
  problem('状态文件的信号合法', '找不到 state.json');
} else {
  try {
    const st = JSON.parse(readText(statePath));
    if (!SIGNALS.includes(st.signal)) problem('状态文件的信号合法', `state.json 的 signal 应为 ${SIGNALS.join('、')} 之一，实际是 ${JSON.stringify(st.signal)}`);
  } catch (e) {
    problem('状态文件的信号合法', `state.json 不是合法的 JSON：${e.message}`);
  }
}
markRan('状态文件的信号合法');

// ---------- 执行者提示词 ----------
const promptPath = path.join(root, 'EXECUTOR-PROMPT.md');
if (!exists(promptPath)) {
  markSkipped('执行者提示词不超过 90 行、5000 个字符', '还没有生成 EXECUTOR-PROMPT.md');
} else {
  markRan('执行者提示词不超过 90 行、5000 个字符');
  const promptText = readText(promptPath).replace(/\s+$/, '');
  const count = promptText.split(/\r?\n/).length;
  const chars = [...promptText].length;
  if (count > MAX_PROMPT_LINES) problem('执行者提示词不超过 90 行、5000 个字符', `EXECUTOR-PROMPT.md 有 ${count} 行，上限是 ${MAX_PROMPT_LINES} 行`);
  if (chars > MAX_PROMPT_CHARS) problem('执行者提示词不超过 90 行、5000 个字符', `EXECUTOR-PROMPT.md 有 ${chars} 个字符，上限是 ${MAX_PROMPT_CHARS} 个`);
}

// ---------- 占位符和相对链接 ----------
markRan('没有未填的占位符和未删的填写说明');
markRan('相对链接指向的文件存在');
for (const file of listMarkdown(root)) {
  const lines = stripFences(readText(file));
  lines.forEach((line, idx) => {
    if (/(^|[^$]){{/.test(line) && line.includes('}}')) {
      problem('没有未填的占位符和未删的填写说明', `${rel(file)} 第 ${idx + 1} 行：有未填的占位符`);
    }
    if (/<!--/.test(line) && /填写说明/.test(line + (lines[idx + 1] || ''))) {
      problem('没有未填的占位符和未删的填写说明', `${rel(file)} 第 ${idx + 1} 行：模板的填写说明没有删除`);
    }
    const linkRe = /\]\(([^)\s]+)\)/g;
    let m;
    while ((m = linkRe.exec(line)) !== null) {
      const target = m[1];
      if (/^(https?:|mailto:|#)/i.test(target)) continue;
      const clean = decodeURIComponent(target.split('#')[0]);
      if (clean === '') continue;
      const resolved = path.resolve(path.dirname(file), clean);
      if (!exists(resolved)) problem('相对链接指向的文件存在', `${rel(file)} 第 ${idx + 1} 行：链接 ${target} 指向的文件不存在`);
    }
  });
}

// ---------- 引用的任务编号 ----------
if (ledgerOk && byId.size > 0) {
  markRan('文档里引用的任务编号都存在');
  const prefixes = new Set([...byId.keys()].map((id) => id.split('-')[0]));
  const refRe = /(?<![A-Za-z0-9-])([A-Z][A-Z0-9]*)-(\d{3})(?![0-9])/g;
  for (const file of listMarkdown(root)) {
    stripFences(readText(file)).forEach((line, idx) => {
      if (/^###\s/.test(line)) return; // 任务卡的标题行由"任务卡和台账一一对应"检查
      let m;
      refRe.lastIndex = 0;
      while ((m = refRe.exec(line)) !== null) {
        if (!prefixes.has(m[1])) continue;
        const id = `${m[1]}-${m[2]}`;
        if (!byId.has(id) && !archivedIds.has(id)) problem('文档里引用的任务编号都存在', `${rel(file)} 第 ${idx + 1} 行：引用了不存在的任务 ${id}。只是顺带提到一个还没建的编号时，换个说法（例如"下一个编号"）`);
      }
    });
  }
}

// ---------- 规格和追溯 ----------
// 规格在 specs/ 下，需求一行一条：`- **REQ-键-01** 当……时，系统应当……`。
// 行里写"（不做：理由）"或"（下一轮：理由）"的不要求任务；写 [人工] 的不要求测试，验收靠人工或远程验证。
const specsDir = path.join(root, 'specs');
const reqs = new Map();
const specs = [];
const SPEC_READY = ['已评审', '已实现'];
if (exists(specsDir)) {
  for (const file of listMarkdown(specsDir)) {
    const text = readText(file);
    const status = ((/^[>\-\s]*状态[：:]\s*\**([^\s*|，,。（(]+)/m.exec(text)) || [])[1] || '';
    const spec = { file: rel(file), status, reqs: [] };
    specs.push(spec);
    stripFences(text).forEach((line, idx) => {
      const m = /^\s*[-*]\s*\*\*(REQ-[A-Z][A-Z0-9]*-\d{2,3})\*\*\s*(.*)$/.exec(line);
      if (!m) return;
      if (reqs.has(m[1])) { problem('规格的需求都有任务', `${rel(file)} 第 ${idx + 1} 行：需求编号 ${m[1]} 重复`); return; }
      const r = { id: m[1], text: m[2], spec, line: idx + 1, notDoing: /（不做[：:]/.test(m[2]), deferred: /（下一轮[：:]\s*[^）\s]/.test(m[2]), manual: /\[人工\]/.test(m[2]), tasks: [], tests: [] };
      reqs.set(m[1], r);
      spec.reqs.push(r);
    });
  }
}
const allTasks = ledgerOk ? [...byId.values(), ...archived.filter((t) => t && t.id)] : [];
for (const t of allTasks) for (const id of Array.isArray(t.reqs) ? t.reqs : []) if (reqs.has(id)) reqs.get(id).tasks.push(t);

// 测试文件里要有测试代码，只在注释里提到需求编号不算。认得常见框架的写法；都不认得时宁可放过，不误报。
const TEST_CODE = /\b(test|it|describe|expect|assert\w*|should|check)\s*[(.]|\bdef\s+test_|\bfunc\s+Test|@Test\b|#\[test\]|\bTEST(_F)?\s*\(|\btestWidgets\s*\(/;
const hasTestCode = (text) => TEST_CODE.test(text.replace(/\/\*[\s\S]*?\*\//g, '').split('\n').filter((l) => !/^\s*(\/\/|#(?!\[)|--|;)/.test(l)).join('\n'));
let testIndex = null;
function testFiles() {
  if (testIndex) return testIndex;
  const top = spawnSync('git', ['rev-parse', '--show-toplevel'], { cwd: root, encoding: 'utf8' });
  if (top.status !== 0) return null;
  const repoRoot = top.stdout.trim();
  const ls = spawnSync('git', ['ls-files', '-co', '--exclude-standard', '-z'], { cwd: repoRoot, encoding: 'utf8', maxBuffer: 1 << 28 });
  const isTest = (f) => /(^|\/)(tests?|__tests__|spec|specs|integration_test|test_driver|androidTest|e2e)\//i.test(f) || /([._-](test|spec|e2e)|_test)\.[A-Za-z0-9]+$/.test(f) || /(^|\/)test_[^/]+\.py$/.test(f);
  const rootRel = path.relative(repoRoot, root).split(path.sep).join('/');
  testIndex = [];
  for (const f of ls.stdout.split('\0').filter(Boolean)) {
    if (!isTest(f) || (rootRel && f.startsWith(`${rootRel}/`))) continue;
    try { testIndex.push({ file: f, text: fs.readFileSync(path.join(repoRoot, f), 'utf8') }); } catch { /* 跳过读不了的 */ }
  }
  return testIndex;
}

if (reqs.size === 0) {
  markSkipped('规格的需求都有任务', '没有规格');
  markSkipped('任务引用的需求存在', '没有规格');
  markSkipped('做完的需求有测试', '没有规格');
  markSkipped('已评审的规格里需求没有含糊的词', '没有规格');
} else {
  markRan('规格的需求都有任务');
  for (const r of reqs.values()) {
    if (SPEC_READY.includes(r.spec.status) && !r.notDoing && !r.deferred && r.tasks.length === 0) problem('规格的需求都有任务', `${r.spec.file} 第 ${r.line} 行：${r.id} 没有任何任务实现它。要么排任务，要么在这一行写明"（不做：理由）"或"（下一轮：理由）"`);
  }
  if (specs.some((s) => !s.status)) specs.filter((s) => !s.status).forEach((s) => problem('规格的需求都有任务', `${s.file}：没有写"状态："（草稿、已评审、已实现、废弃）`));
  const VAGUE = /适当|尽量|尽可能|友好|合理|及时|方便|大概|大约|等等|之类|足够|高效|灵活|快速|良好|流畅|美观|简单易用|必要时/;
  const ready = [...reqs.values()].filter((r) => SPEC_READY.includes(r.spec.status) && !r.notDoing);
  if (!ready.length) markSkipped('已评审的规格里需求没有含糊的词', '没有已评审的规格');
  else {
    markRan('已评审的规格里需求没有含糊的词');
    for (const r of ready) {
      const w = VAGUE.exec(r.text);
      if (w && !/\d/.test(r.text)) problem('已评审的规格里需求没有含糊的词', `${r.spec.file} 第 ${r.line} 行：${r.id} 里的"${w[0]}"没法判断对错。写成一个数字、一个条件或一个看得见的结果`);
    }
  }
  markRan('任务引用的需求存在');
  for (const t of byId.values()) {
    for (const id of Array.isArray(t.reqs) ? t.reqs : []) {
      const r = reqs.get(id);
      if (!r) { problem('任务引用的需求存在', `${t.id}：引用的需求 ${id} 不在任何规格里`); continue; }
      if (['todo', 'blocked'].includes(t.status) && !SPEC_READY.includes(r.spec.status)) problem('任务引用的需求存在', `${t.id}：引用的 ${id} 所在的规格状态是"${r.spec.status || '没写'}"，评审通过之前不能交给执行者`);
      if (r.notDoing) problem('任务引用的需求存在', `${t.id}：引用的 ${id} 在规格里写明了不做`);
    }
  }
  const doneReqs = [...reqs.values()].filter((r) => !r.manual && r.tasks.some((t) => t.status === 'done'));
  const tf = doneReqs.length ? testFiles() : [];
  if (tf === null) markSkipped('做完的需求有测试', '不在 git 仓库里，找不到测试文件');
  else {
    markRan('做完的需求有测试');
    for (const r of doneReqs) {
      const mention = tf.filter((f) => f.text.includes(r.id));
      r.tests = mention.filter((f) => hasTestCode(f.text)).map((f) => f.file);
      if (mention.length && !r.tests.length) { problem('做完的需求有测试', `${r.id}：提到它的 ${mention.map((f) => f.file).join('、')} 里只有注释，没有测试代码。写一个真的测试`); continue; }
      if (r.tests.length === 0) problem('做完的需求有测试', `${r.id}：实现它的 ${r.tasks.filter((t) => t.status === 'done').map((t) => t.id).join('、')} 已经完成，但没有测试文件提到这个编号。在测试名或注释里写上它`);
    }
  }
}

// ---------- 文档驱动（检查 29 到 32）----------
const docText = (rp) => (exists(path.join(root, rp)) ? readText(path.join(root, rp)) : null);
const statusOf = (text) => ((/^[>\-\s]*状态[：:]\s*\**([^\s*|，,。（(]+)/m.exec(text || '')) || [])[1] || '';
const tableRows = (text, idRe) => stripFences(text || '').map((line, i) => ({ line, i })).filter(({ line }) => new RegExp(`^\\|\\s*${idRe}\\s*\\|`).test(line))
  .map(({ line, i }) => ({ cells: line.split('|').slice(1, -1).map((c) => c.trim()), line: i + 1 }));

// 29 配置要求的文档
{
  const conf = docText('CONFIG.md') || '';
  const sec = /^## 文档\s*\n([\s\S]*?)(?=^## |$(?![\s\S]))/m.exec(conf);
  const rows = sec ? sec[1].split('\n').filter((l) => /^\|/.test(l) && !/^\|\s*(文档|-)/.test(l)).map((l) => l.split('|').slice(1, -1).map((c) => c.trim())) : [];
  const wanted = rows.filter((c) => /^要/.test(c[1] || ''));
  if (!wanted.length) markSkipped('配置要求的文档都在', '配置里没有"文档"一节，或没有标"要"的文档');
  else {
    markRan('配置要求的文档都在');
    for (const [name, , rp] of wanted) {
      const p = (rp || '').replace(/`/g, '');
      let files = [];
      if (/能力名|\*/.test(p)) {
        const dir = path.join(root, path.dirname(p)); const pre = path.basename(p).split(/能力名|\*/)[0];
        files = exists(dir) ? fs.readdirSync(dir).filter((f) => f.startsWith(pre) && f.endsWith('.md')).map((f) => path.join(path.dirname(p), f)) : [];
      } else if (p && exists(path.join(root, p))) files = [p];
      if (!files.length) { problem('配置要求的文档都在', `配置要求写${name}（${p}），但还没有`); continue; }
      if (name !== '自我调研') for (const f of files) if (!statusOf(docText(f))) problem('配置要求的文档都在', `${f}：没有写"状态："（草稿、已评审、废弃）`);
    }
  }
}

// 30 编号链
const brd = docText('product/BRD.md');
const prd = docText('product/PRD.md');
const bos = new Map(tableRows(brd, 'BO-\\d{2,3}').map((r) => [r.cells[0], r]));
const prs = new Map(tableRows(prd, 'PR-\\d{2,3}').map((r) => [r.cells[0], r]));
{
  if (!brd && !prd) markSkipped('编号链完整', '没有业务需求和产品需求');
  else {
    markRan('编号链完整');
    if (brd && !bos.size) problem('编号链完整', 'product/BRD.md：业务目标表里没有编号是 BO-两位序号的行');
    if (prd && !prs.size) problem('编号链完整', 'product/PRD.md：功能清单里没有编号是 PR-两位序号的行');
    const used = new Set();
    for (const [id, r] of prs) {
      const [, , pri = '', goal = '', specCell = ''] = r.cells;
      if (!['必须', '应该', '可以', '不做'].includes(pri)) problem('编号链完整', `product/PRD.md 第 ${r.line} 行：${id} 的优先级只能是 必须、应该、可以、不做`);
      const goals = goal.match(/BO-\d{2,3}/g) || [];
      goals.forEach((g) => used.add(g));
      if (brd && pri !== '不做' && !goals.length) problem('编号链完整', `product/PRD.md 第 ${r.line} 行：${id} 没写服务哪个业务目标`);
      if (brd) goals.filter((g) => !bos.has(g)).forEach((g) => problem('编号链完整', `product/PRD.md 第 ${r.line} 行：${id} 引用的 ${g} 不在业务需求里`));
      if (['必须', '应该'].includes(pri)) {
        const c = specCell.replace(/`/g, '');
        const specPath = (/specs\/[^\s，,；;]+\.md/.exec(c) || [])[0];
        const taskId = (/\b[A-Z][A-Z0-9]*-\d{3}\b/.exec(c) || [])[0];
        const ok = /^不做/.test(c) || (pri === '应该' && /^(待规划|下一轮)[：:]\s*\S/.test(c)) || (specPath && exists(path.join(root, specPath))) || (taskId && (byId.has(taskId) || archivedIds.has(taskId)));
        if (!ok) problem('编号链完整', `product/PRD.md 第 ${r.line} 行：${id} 是"${pri}"，"规格"一栏要写一份存在的规格、一条存在的任务，或"不做：理由"${pri === '应该' ? '、"待规划：理由"' : ''}（现在是"${c || '空'}"）`);
      }
    }
    if (brd && prd) for (const id of bos.keys()) if (!used.has(id)) problem('编号链完整', `product/BRD.md：${id} 没有任何功能服务它。要么在产品需求里补功能，要么说明这个目标为什么不靠功能实现`);
    if (prd) {
      for (const s of specs) {
        const src = (/^[>\-\s]*来源[：:]\s*(.*)$/m.exec(readText(path.join(root, s.file))) || [])[1] || '';
        (src.match(/PR-\d{2,3}/g) || []).filter((p) => !prs.has(p)).forEach((p) => problem('编号链完整', `${s.file}：来源引用的 ${p} 不在产品需求里`));
        if (SPEC_READY.includes(s.status) && statusOf(prd) === '草稿' && /PR-\d{2,3}/.test(src)) problem('编号链完整', `${s.file}：规格已评审，但它依据的产品需求还是草稿。先评审产品需求`);
      }
    }
  }
}

// 31 接口编号。接口多时可以按模块拆成 arch/interfaces-模块.md，编号在所有接口文档里不重复。
{
  const ifFiles = exists(archDir) ? listMarkdown(archDir).filter((f) => /^interfaces([-_].+)?\.md$/.test(path.basename(f))) : [];
  const ifs = new Map();
  for (const file of ifFiles) {
    stripFences(readText(file)).forEach((line, i) => {
      const m = /^##\s+(IF-\d{2,3})\b/.exec(line);
      if (!m) return;
      const where = `${rel(file)} 第 ${i + 1} 行`;
      if (ifs.has(m[1])) problem('接口编号不重复，被引用的存在', `${where}：${m[1]} 重复（上一次在 ${ifs.get(m[1])}）`);
      else ifs.set(m[1], where);
    });
  }
  const refs = [];
  for (const file of [...(exists(specsDir) ? listMarkdown(specsDir) : []), ...listMarkdown(lanesDir)]) {
    stripFences(readText(file)).forEach((line, i) => { for (const m of line.matchAll(/(?<![A-Za-z0-9-])IF-\d{2,3}(?![0-9])/g)) refs.push({ id: m[0], where: `${rel(file)} 第 ${i + 1} 行` }); });
  }
  if (!ifFiles.length && !refs.length) markSkipped('接口编号不重复，被引用的存在', '没有接口文档');
  else {
    markRan('接口编号不重复，被引用的存在');
    for (const r of refs) if (!ifs.has(r.id)) problem('接口编号不重复，被引用的存在', `${r.where}：引用的 ${r.id} 不在任何接口文档（arch/interfaces*.md）里`);
  }
}

// 32 调研的来源
{
  const ctext = docText('research/claims.md');
  const claims = new Map(tableRows(ctext, 'C-\\d{3}').map((r) => [r.cells[0], r]));
  const citing = [];
  for (const dir of ['research', 'product']) {
    const d = path.join(root, dir);
    if (!exists(d)) continue;
    for (const file of listMarkdown(d)) {
      if (path.basename(file) === 'claims.md') continue;
      stripFences(readText(file)).forEach((line, i) => { for (const m of line.matchAll(/(?<![A-Za-z0-9-])C-\d{3}(?![0-9])/g)) citing.push({ id: m[0], where: `${rel(file)} 第 ${i + 1} 行` }); });
    }
  }
  if (!claims.size && !citing.length) markSkipped('调研有来源', '没有结论台账，也没有文档引用结论');
  else {
    markRan('调研有来源');
    for (const c of citing) if (!claims.has(c.id)) problem('调研有来源', `${c.where}：引用的 ${c.id} 不在结论台账 research/claims.md 里`);
    for (const [id, r] of claims) {
      const source = r.cells[2] || '';
      if (!/https?:\/\/|\[U\]|[\w.-]+\.(md|mjs|js|ts|dart|py|json|ya?ml)\b|:\d+/.test(source)) problem('调研有来源', `research/claims.md 第 ${r.line} 行：${id} 的来源要写链接或文件位置；没有来源就标 [U]`);
    }
  }
}

// ---------- 导出的规则文件（检查 28）----------
{
  const top = spawnSync('git', ['rev-parse', '--show-toplevel'], { cwd: root, encoding: 'utf8' });
  const repoRoot = top.status === 0 ? top.stdout.trim() : path.resolve(root, '..', '..');
  const found = [];
  for (const d of ['.claude/rules', '.cursor/rules', '.github/instructions', '.kiro/steering']) {
    const dir = path.join(repoRoot, d);
    if (!exists(dir)) continue;
    for (const f of fs.readdirSync(dir).filter((x) => x.startsWith('dev-loop-'))) {
      const m = /由 dev-loop 生成，源文件 (\S+?)，sha ([0-9a-f]{12})/.exec(fs.readFileSync(path.join(dir, f), 'utf8'));
      if (m) found.push({ file: `${d}/${f}`, src: m[1], sha: m[2] });
    }
  }
  if (!found.length) markSkipped('导出的规则文件和源规范一致', '没有导出过');
  else {
    markRan('导出的规则文件和源规范一致');
    for (const x of found) {
      const p = path.join(repoRoot, x.src);
      if (!exists(p)) { problem('导出的规则文件和源规范一致', `${x.file}：源文件 ${x.src} 已经没有了，删掉这个导出的文件`); continue; }
      const now = crypto.createHash('sha256').update(fs.readFileSync(p, 'utf8')).digest('hex').slice(0, 12);
      if (now !== x.sha) problem('导出的规则文件和源规范一致', `${x.file}：${x.src} 改过了，导出的还是旧的。运行 tools/export-rules.mjs 重新导出`);
    }
  }
}

if (opts.trace) {
  if (prs.size) {
    console.log('业务目标 → 功能 → 规格');
    const goalsOf = (r) => (r.cells[3] || '').match(/BO-\d{2,3}/g) || [];
    for (const [bo, b] of (bos.size ? bos : new Map([['（没有业务需求）', null]]))) {
      console.log(`${bo}${b ? `  ${b.cells[1] || ''}` : ''}`);
      for (const [pr, r] of prs) if (!b || goalsOf(r).includes(bo)) console.log(`  ${pr}  ${r.cells[1] || ''}（${r.cells[2] || ''}）  ${r.cells[4] || '没写规格'}`);
    }
  }
  if (specs.length === 0) { console.log('没有规格（specs/ 目录不存在或是空的）。'); process.exit(0); }
  const tf = testFiles() || [];
  for (const s of specs) {
    console.log(`\n${s.file}（${s.status || '没写状态'}）`);
    for (const r of s.reqs) {
      const tests = tf.filter((f) => f.text.includes(r.id)).map((f) => f.file);
      const tasks = r.tasks.map((t) => `${t.id}:${t.status}`).join(' ') || (r.notDoing ? '不做' : r.deferred ? '下一轮' : '没有任务');
      const mark = r.notDoing ? '不做' : r.manual ? '人工' : tests.length ? `测试 ${tests.length}` : '没有测试';
      console.log(`  ${r.id}  ${tasks}  ${mark}${tests.length ? `  ${tests.slice(0, 3).join(' ')}` : ''}`);
    }
  }
  process.exit(0);
}

// ---------- 文档体检（--drift）----------
// 文档写完之后最常见的问题是没人跟着改。这里只提示，不算校验问题：
//   1 规格的需求都做完、有测试了，状态还是"已评审"；或者状态写了"已实现"，却还有没做完的需求
//   2 数据流、接口这类描述现状的文档，它的适用文件在文档最后一次提交之后又被改过
//   3 自我调研是很多个提交之前写的
//   4 留到下一轮的：产品需求里"待规划"的功能，规格里"（下一轮：……）"的需求
//   5 一份规格里标 [人工] 的需求超过五分之一
if (opts.drift) {
  const notes = [];
  const note = (kind, file, msg) => notes.push({ kind, file, msg });
  const tf = testFiles() || [];
  const doneReq = (r) => r.tasks.some((t) => t.status === 'done') && (r.manual || tf.some((f) => f.text.includes(r.id) && hasTestCode(f.text)));
  for (const s of specs) {
    const live = s.reqs.filter((r) => !r.notDoing);
    if (!live.length) continue;
    const open = live.filter((r) => r.deferred || !doneReq(r));
    if (s.status === '已评审' && !open.length) note('规格状态', s.file, `${live.length} 条需求都有做完的任务，测试里也提到了编号，可能已经实现。逐条核实测试真的验证了需求，再改成"已实现"`);
    if (s.status === '已实现' && open.length) note('规格状态', s.file, `状态是"已实现"，但 ${open.map((r) => r.id).join('、')} 还没做完或没有测试`);
  }
  const top = spawnSync('git', ['rev-parse', '--show-toplevel'], { cwd: root, encoding: 'utf8' });
  if (top.status === 0) {
    const repoRoot = top.stdout.trim();
    const git = (...a) => spawnSync('git', a, { cwd: repoRoot, encoding: 'utf8', maxBuffer: 1 << 28 });
    const since = (file) => {
      const h = git('log', '-1', '--format=%H', '--', path.relative(repoRoot, file)).stdout.trim();
      if (!h) return null;
      const commits = [];
      let cur = null;
      for (const line of git('log', `${h}..HEAD`, '--name-only', '--format=@@%h').stdout.split('\n')) {
        if (line.startsWith('@@')) { cur = { hash: line.slice(2), files: [] }; commits.push(cur); } else if (line.trim() && cur) cur.files.push(line.trim());
      }
      return commits;
    };
    for (const d of standards.filter((x) => x.name.startsWith('arch/') && x.globs.length)) {
      const commits = since(path.join(root, d.file));
      if (!commits) continue;
      const hit = commits.filter((c) => c.files.some((f) => d.globs.some((re) => re.test(f))));
      if (!hit.length) continue;
      const files = [...new Set(hit.flatMap((c) => c.files.filter((f) => d.globs.some((re) => re.test(f)))))];
      note('架构文档', d.file, `最后一次提交之后，${hit.length} 个提交改了它管的文件（${files.slice(0, 3).join('、')}${files.length > 3 ? ' 等' : ''}）。对一遍文档还对不对`);
    }
    const self = path.join(root, 'research', 'self.md');
    if (exists(self)) {
      const commits = since(self);
      if (commits && commits.length >= 20) note('自我调研', 'research/self.md', `是 ${commits.length} 个提交之前写的。重新规划时更新：在末尾加一节"某轮更新"写变了什么；结构变化大时重写`);
    }
  }
  for (const [id, row] of prs) if (/^(待规划|下一轮)[：:]/.test((row.cells[4] || '').replace(/`/g, ''))) note('留到下一轮', 'product/PRD.md', `${id} ${row.cells[1] || ''}：${row.cells[4]}`);
  for (const r of reqs.values()) if (r.deferred) note('留到下一轮', r.spec.file, `${r.id} 第 ${r.line} 行`);
  // 标 [人工] 的需求太多，说明没先试过让机器验（specs.md 的三种办法）
  for (const s of specs) {
    const live = s.reqs.filter((r) => !r.notDoing);
    const manual = live.filter((r) => r.manual);
    if (live.length >= 4 && manual.length * 5 > live.length) note('人工验收偏多', s.file, `${live.length} 条需求里 ${manual.length} 条标了 [人工]，超过五分之一。逐条看能不能改成测试、脚本走查或全新上下文的评审`);
  }
  if (asJson) console.log(JSON.stringify({ notes }, null, 2));
  else if (!notes.length) console.log('文档体检：没有要处理的。');
  else {
    console.log(`文档体检：${notes.length} 条`);
    for (const kind of [...new Set(notes.map((n) => n.kind))]) {
      console.log(`\n${kind}`);
      for (const n of notes.filter((x) => x.kind === kind)) console.log(`  ${n.file}：${n.msg}`);
    }
  }
  process.exit(0);
}

// ---------- 归档（--archive）----------
// 把做完的任务连同任务卡一起移到 archive/ 下。有校验问题时不动。
if (opts.archive) {
  if (!ledgerOk || problems.length) {
    console.error(`有 ${problems.length} 个校验问题，先修掉再归档。`);
    process.exit(1);
  }
  const move = [...byId.values()].filter((t) => t.status === 'done');
  if (move.length === 0) { console.log('没有可以归档的任务。'); process.exit(0); }
  const moveIds = new Set(move.map((t) => t.id));
  fs.mkdirSync(path.join(root, 'archive', 'lanes'), { recursive: true });
  for (const file of listMarkdown(lanesDir)) {
    const lines = readText(file).split('\n');
    const keep = [];
    const gone = [];
    let target = keep;
    for (const line of lines) {
      const h = /^###\s+([A-Z][A-Z0-9]*-\d{3})\b/.exec(line);
      if (h) target = moveIds.has(h[1]) ? gone : keep;
      else if (/^#{1,2}\s/.test(line)) target = keep;
      target.push(line);
    }
    if (gone.length) {
      const dest = path.join(root, 'archive', 'lanes', path.basename(file));
      fs.appendFileSync(dest, `${exists(dest) ? '' : `# 归档 · ${path.basename(file, '.md')}\n\n`}${gone.join('\n').trimEnd()}\n\n`);
      fs.writeFileSync(file, keep.join('\n'));
    }
  }
  fs.writeFileSync(archivePath, formatLedger({ version: 1, tasks: [...archived, ...move] }));
  const ledger = JSON.parse(readText(ledgerPath));
  ledger.tasks = ledger.tasks.filter((t) => !moveIds.has(t.id));
  fs.writeFileSync(ledgerPath, formatLedger(ledger));
  console.log(`归档了 ${move.length} 条做完的任务，台账里还有 ${ledger.tasks.length} 条。归档在 archive/ 下。`);
  process.exit(0);
}

// ---------- 候选任务（--ready）----------
if (opts.ready !== null) {
  if (!ledgerOk) {
    console.error('台账读不了，先修好 BACKLOG.json：');
    problems.forEach((p) => console.error(`  - ${p.msg}`));
    process.exit(1);
  }
  const list = [...byId.values()];
  const depsDone = (t) => (Array.isArray(t.deps) ? t.deps : []).every((d) => archivedIds.has(d) || (byId.get(d) && byId.get(d).status === 'done'));
  const unlocks = (id) => list.filter((t) => t.status !== 'done' && Array.isArray(t.deps) && t.deps.includes(id)).length;
  const claimed = (id) => Boolean(opts.claims) && exists(path.join(opts.claims, id));
  const open = list.filter((t) => t.status === 'todo' && depsDone(t));
  const wantLane = opts.lane && opts.lane !== '全部' ? opts.lane : null;
  let pool = wantLane ? open.filter((t) => t.lane === wantLane) : open;
  const usable = (t) => t.size !== 'L' && t.decision !== 'D2' && !claimed(t.id);
  const crossed = Boolean(wantLane) && !pool.some(usable);
  if (crossed) pool = open;
  const candidates = pool.filter(usable)
    .map((t) => ({ id: t.id, p: t.p, size: t.size, type: t.type, decision: t.decision, unlocks: unlocks(t.id), title: t.title, reqs: Array.isArray(t.reqs) ? t.reqs : [], standards: cardStandards(cards.get(t.id)) }))
    .sort((a, b) => PRIORITIES.indexOf(a.p) - PRIORITIES.indexOf(b.p)
      || SIZES.indexOf(a.size) - SIZES.indexOf(b.size)
      || b.unlocks - a.unlocks
      || a.id.localeCompare(b.id));
  const out = {
    todo: list.filter((t) => t.status === 'todo').length,
    todoInLane: list.filter((t) => t.status === 'todo' && (!wantLane || t.lane === wantLane)).length,
    total: candidates.length,
    ready: candidates.slice(0, opts.ready),
    crossedLanes: crossed,
    inProgress: open.filter((t) => claimed(t.id)).map((t) => t.id),
    needSplit: pool.filter((t) => t.size === 'L').map((t) => t.id),
    frozen: list.filter((t) => t.status === 'frozen').map((t) => ({ id: t.id, trigger: t.trigger, title: t.title })),
    problems: problems.length,
  };
  if (asJson) {
    console.log(JSON.stringify(out, null, 2));
  } else {
    console.log(`待做的任务：全部 ${out.todo} 条${wantLane ? `，泳道 ${wantLane} ${out.todoInLane} 条` : ''}。补给和重新规划的水位按这个数算。`);
    console.log(`其中现在可做的，已按选择顺序排好（共 ${out.total} 条，显示前 ${out.ready.length} 条）：`);
    out.ready.forEach((t) => console.log(`  ${t.id}  ${t.p}  ${t.size}  ${t.type}  ${t.decision}  解锁 ${t.unlocks}  ${t.title}${t.reqs.length ? `  需求 ${t.reqs.join(' ')}` : ''}${t.standards.length ? `  要读 ${t.standards.join(' ')}` : ''}`));
    if (out.total === 0) console.log('  （没有）');
    if (crossed) console.log(`泳道 ${wantLane} 没有可做的任务，上面是全部泳道的候选。`);
    if (out.inProgress.length) console.log(`进行中（有认领目录）：${out.inProgress.join('、')}`);
    if (out.needSplit.length) console.log(`体量是 L，要先拆分：${out.needSplit.join('、')}`);
    if (out.frozen.length) {
      console.log(`冻结的任务和触发条件（共 ${out.frozen.length} 条${out.frozen.length > 30 ? '，显示前 30 条' : ''}）：`);
      out.frozen.slice(0, 30).forEach((t) => console.log(`  ${t.id}  触发：${t.trigger}  ${t.title}`));
    }
    if (out.problems) console.log(`台账另有 ${out.problems} 个校验问题。去掉 --ready 再运行一次查看，先修掉。`);
  }
  process.exit(0);
}

// ---------- 统计 ----------
const count = (arr, key, values) => Object.fromEntries(values.map((v) => [v, arr.filter((t) => t[key] === v).length]));
const all = [...byId.values()];
const ready = all.filter((t) => t.status === 'todo' && (t.deps || []).every((d) => archivedIds.has(d) || (byId.get(d) && byId.get(d).status === 'done')));
const stats = {
  total: all.length,
  status: count(all, 'status', STATUSES),
  priority: count(all, 'p', PRIORITIES),
  size: count(all, 'size', SIZES),
  ready: ready.length,
  sShare: all.length ? Math.round((all.filter((t) => t.size === 'S').length / all.length) * 100) : 0,
};

if (asJson) {
  console.log(JSON.stringify({ root, stats, ran, skipped, problems }, null, 2));
} else {
  const kv = (obj) => Object.entries(obj).map(([k, v]) => `${k} ${v}`).join('，');
  console.log(`dev-loop 校验 · ${root}`);
  console.log(`任务：共 ${stats.total} 条；${kv(stats.status)}`);
  console.log(`可做（待做并且依赖都已完成）：${stats.ready} 条`);
  console.log(`优先级：${kv(stats.priority)}`);
  console.log(`体量：${kv(stats.size)}；S 占 ${stats.sShare}%`);
  console.log(`\n已执行的检查（${ran.length} 项）：`);
  ran.forEach((name) => console.log(`  - ${name}`));
  if (skipped.length) {
    console.log(`\n跳过的检查（${skipped.length} 项）：`);
    skipped.forEach((s) => console.log(`  - ${s.check}：${s.why}`));
  }
  console.log(`\n问题（${problems.length} 个）：`);
  problems.forEach((p) => console.log(`  - [${p.check}] ${p.msg}`));
  console.log(`\n结果：${problems.length} 问题`);
}
process.exit(problems.length ? 1 : 0);
