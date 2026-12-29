#!/usr/bin/env node
// 把项目规范导出成各个 AI 编程工具自己认的规则文件，让不经过 dev-loop、直接在这些工具里写代码的 agent 也按同一套规范。
// 零依赖，需要 Node 18 以上。
//
// 用法：
//   node export-rules.mjs <规划目录> --to claude,cursor,copilot,kiro,agents
//   node export-rules.mjs <规划目录> --to ... --check     只检查导出的文件是不是最新的，不写
//
// 来源：dev-loop 的工作方式（每次都导出，见下面的 workflowText），<规划目录>/CONVENTIONS.md（每次都用），
// <规划目录>/standards/*.md（按头部的"适用文件"限定范围）。
// 去向（规则文件名都以 dev-loop- 开头）：
//   claude   .claude/rules/dev-loop-领域.md                   头部 paths 列表
//   cursor   .cursor/rules/dev-loop-领域.mdc                  头部 description、globs、alwaysApply
//   copilot  .github/instructions/dev-loop-领域.instructions.md 头部 applyTo
//   kiro     .kiro/steering/dev-loop-领域.md                  头部 inclusion: always 或 fileMatch
//   agents   AGENTS.md 里一段由标记包起来的索引（没有这个文件就新建）
// 没写"适用文件"的分领域规范：cursor 按描述由 agent 自己判断，claude 和 copilot 和 kiro 只在索引里列出，不单独导出。
//
// 退出码：0 成功（--check 时表示都是最新的）；1 --check 发现过期或缺少的文件；2 参数错误。

import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';

const args = process.argv.slice(2);
const value = (name) => { const i = args.indexOf(name); return i >= 0 ? args[i + 1] : null; };
const checkOnly = args.includes('--check');
const rArg = args.find((a, i) => !a.startsWith('--') && args[i - 1] !== '--to');
const TARGETS = ['claude', 'cursor', 'copilot', 'kiro', 'agents'];
const targets = (value('--to') || '').split(',').map((s) => s.trim()).filter(Boolean);

const die = (m) => { console.error(m); process.exit(2); };
if (!rArg || !targets.length) die(`用法：node export-rules.mjs <规划目录> --to ${TARGETS.join(',')} [--check]`);
const bad = targets.filter((t) => !TARGETS.includes(t));
if (bad.length) die(`不认识的去向：${bad.join('、')}。可选：${TARGETS.join('、')}`);

const R = path.resolve(rArg);
if (!fs.existsSync(R)) die(`找不到规划目录 ${R}`);
const top = spawnSync('git', ['rev-parse', '--show-toplevel'], { cwd: R, encoding: 'utf8' });
const ROOT = top.status === 0 ? top.stdout.trim() : path.resolve(R, '..', '..');
const rRel = path.relative(ROOT, R).split(path.sep).join('/');

const sha = (text) => crypto.createHash('sha256').update(text).digest('hex').slice(0, 12);
const MARK = '由 dev-loop 生成';

// ---------- 读来源 ----------
function parse(file) {
  const text = fs.readFileSync(file, 'utf8');
  const fm = /^---\r?\n([\s\S]*?)\r?\n---\r?\n/.exec(text);
  const head = {};
  if (fm) for (const line of fm[1].split(/\r?\n/)) { const m = /^\s*([^:：]+)[:：]\s*(.*)$/.exec(line); if (m) head[m[1].trim()] = m[2].trim().replace(/^["']|["']$/g, ''); }
  const body = (fm ? text.slice(fm[0].length) : text).trim();
  const title = (/^#\s+(.+)$/m.exec(body) || [])[1] || '';
  return { text, body, title, globs: (head['适用文件'] || '').split(/\s*[,，、]\s*/).filter(Boolean), desc: head['说明'] || '' };
}

// dev-loop 的工作方式：不经过 skill、直接打开仓库的 agent 也知道该读什么、不能做什么。
function workflowText() {
  const cfg = path.join(R, 'CONFIG.md');
  const branch = (fs.existsSync(cfg) && (/^-\s*集成分支[:：]\s*`?([^`\s]+)`?/m.exec(fs.readFileSync(cfg, 'utf8')) || [])[1]) || 'dev-loop';
  return `# dev-loop 工作方式

本仓库用 dev-loop 推进，规划产物在 \`${rRel}/\`。

- 被要求"继续"或推进任务时，读 \`${rRel}/EXECUTOR-PROMPT.md\` 并照做；它比这里具体，冲突时以它为准。
- 被要求规划、重新规划、准备发布、文档体检时，有 dev-loop skill 就用它；没有就先读 \`${rRel}/CONFIG.md\` 和 \`${rRel}/state.json\`。
- 只在集成分支 \`${branch}\` 上提交。不推送，不合并到主分支，不改写历史。
- 写代码的一方不改 \`${rRel}/\` 下的北极星、配置、规格、业务和产品需求、数据流和接口文档、规范、检查规则、已有的决策记录；觉得它们有问题，写进日志，交回规划。
- 台账用 \`node ${rRel}/tools/validate.mjs ${rRel} --set 编号 字段=值\` 改，不手改 JSON。
- 交代码之前跑 \`${rRel}/CONFIG.md\` 门禁表里的命令，全部达到"目标"。
- 不可逆的事、要账号或付款的事，写进 \`${rRel}/HUMAN-QUEUE.md\`，不自己做，也不停下来等。`;
}

const sources = [];
{
  const text = workflowText();
  sources.push({ name: 'workflow', src: 'dev-loop 工作方式（scripts/export-rules.mjs 生成）', always: true, text, body: text, title: 'dev-loop 工作方式', globs: [], desc: '' });
}
const conv = path.join(R, 'CONVENTIONS.md');
if (fs.existsSync(conv)) sources.push({ name: 'conventions', src: `${rRel}/CONVENTIONS.md`, always: true, ...parse(conv) });
const stdDir = path.join(R, 'standards');
if (fs.existsSync(stdDir)) {
  for (const f of fs.readdirSync(stdDir).filter((x) => x.endsWith('.md')).sort()) {
    const p = parse(path.join(stdDir, f));
    sources.push({ name: path.basename(f, '.md'), src: `${rRel}/standards/${f}`, always: false, ...p });
  }
}
if (sources.length < 2) die(`${rRel} 下没有 CONVENTIONS.md，也没有 standards/，没有可导出的规范`);

// ---------- 生成 ----------
const note = (s) => `<!-- ${MARK}，${s.name === 'workflow' ? '来源' : '源文件'} ${s.src}，sha ${sha(s.text)}。不要直接改这里：改源文件，再运行 node ${rRel}/tools/export-rules.mjs ${rRel} --to 配置里"导出规范到"的那几个 -->`;
const describe = (s) => s.desc || `${s.title || s.name}。改动${s.globs.length ? ` ${s.globs.join('、')} ` : '相关代码'}时遵守`;
const yamlList = (xs) => xs.map((g) => `  - "${g}"`).join('\n');
const files = new Map();

for (const s of sources) {
  const content = `${note(s)}\n\n${s.body}\n`;
  const scoped = s.globs.length > 0;
  const base = `dev-loop-${s.name}`;
  if (targets.includes('claude') && (s.always || scoped)) {
    files.set(`.claude/rules/${base}.md`, `${scoped ? `---\npaths:\n${yamlList(s.globs)}\n---\n` : ''}${content}`);
  }
  if (targets.includes('cursor')) {
    const head = s.always ? 'alwaysApply: true' : scoped ? `description: "${describe(s).replace(/"/g, "'")}"\nglobs: ${s.globs.join(',')}\nalwaysApply: false` : `description: "${describe(s).replace(/"/g, "'")}"\nalwaysApply: false`;
    files.set(`.cursor/rules/${base}.mdc`, `---\n${head}\n---\n${content}`);
  }
  if (targets.includes('copilot') && (s.always || scoped)) {
    files.set(`.github/instructions/${base}.instructions.md`, `---\napplyTo: "${s.always ? '**' : s.globs.join(',')}"\n---\n${content}`);
  }
  if (targets.includes('kiro') && (s.always || scoped)) {
    const head = s.always ? 'inclusion: always' : `inclusion: fileMatch\nfileMatchPattern:\n${yamlList(s.globs)}`;
    files.set(`.kiro/steering/${base}.md`, `---\n${head}\n---\n${content}`);
  }
}

// AGENTS.md 里的索引：只改标记之间的部分，文件里其他内容不动。
const BEGIN = '<!-- dev-loop:规范索引 开始。这一段由 dev-loop 生成，不要直接改 -->';
const END = '<!-- dev-loop:规范索引 结束 -->';
function agentsBlock() {
  const lines = [BEGIN, workflowText().replace(/^# /, '## '), '', '## 项目规范', '', `写代码之前读 \`${rRel}/CONVENTIONS.md\`。改动下面这些路径时，再读对应的规范：`, ''];
  for (const s of sources.filter((x) => !x.always)) lines.push(`- \`${s.src}\`${s.globs.length ? `：${s.globs.map((g) => `\`${g}\``).join('、')}` : `：${describe(s)}`}`);
  lines.push('', `能让机器查的规范在 \`${rRel}/checks.json\`，用 \`node ${rRel}/tools/check.mjs ${rRel}\` 检查。`, END);
  return lines.join('\n');
}
if (targets.includes('agents')) {
  const p = path.join(ROOT, 'AGENTS.md');
  const old = fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : '';
  const block = agentsBlock();
  const i = old.indexOf(BEGIN); const j = old.indexOf(END);
  const next = i >= 0 && j > i ? `${old.slice(0, i)}${block}${old.slice(j + END.length)}` : `${old}${old && !old.endsWith('\n') ? '\n' : ''}${old ? '\n' : ''}${block}\n`;
  files.set('AGENTS.md', next);
}

// 以前导出过、现在源文件已经没了的
const dirs = { claude: '.claude/rules', cursor: '.cursor/rules', copilot: '.github/instructions', kiro: '.kiro/steering' };
const stale = [];
for (const t of targets.filter((x) => dirs[x])) {
  const d = path.join(ROOT, dirs[t]);
  if (!fs.existsSync(d)) continue;
  for (const f of fs.readdirSync(d).filter((x) => x.startsWith('dev-loop-'))) {
    const rel = `${dirs[t]}/${f}`;
    if (!files.has(rel) && fs.readFileSync(path.join(d, f), 'utf8').includes(MARK)) stale.push(rel);
  }
}

const differ = [...files].filter(([rel, text]) => { const p = path.join(ROOT, rel); return !fs.existsSync(p) || fs.readFileSync(p, 'utf8') !== text; }).map(([rel]) => rel);
if (checkOnly) {
  if (!differ.length && !stale.length) { console.log(`导出的规则都是最新的（${files.size} 个文件）。`); process.exit(0); }
  differ.forEach((f) => console.log(`过期或缺少：${f}`));
  stale.forEach((f) => console.log(`源文件已经没有了：${f}`));
  console.log(`\n运行 node ${rRel}/tools/export-rules.mjs ${rRel} --to ${targets.join(',')} 更新。`);
  process.exit(1);
}
for (const rel of differ) {
  const p = path.join(ROOT, rel);
  fs.mkdirSync(path.dirname(p), { recursive: true });
  fs.writeFileSync(p, files.get(rel));
}
console.log(`写了 ${differ.length} 个文件，${files.size - differ.length} 个没有变化。`);
differ.forEach((f) => console.log(`  ${f}`));
if (stale.length) { console.log('下面这些是以前导出的，源文件已经没有了。确认之后自己删掉：'); stale.forEach((f) => console.log(`  ${f}`)); }
process.exit(0);
