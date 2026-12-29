#!/usr/bin/env node
// 合回检查：集成分支能不能合回主分支，合之前要先处理什么。只读，不切分支、不合并、不改任何文件。
// 为什么要它：集成分支一轮轮往前走，主分支一直不动，几周后积了上百个提交、几百个文件，
// 用户只能问"该不该合"。合并本身是 D2（由人做），但"能不能合、先处理什么"可以机械地查清楚，交给人一份清单。
// 零依赖，需要 Node 18 以上和 git（判断冲突要 git 2.38 以上，旧版本这一项报"查不了"）。
//
// 用法：
//   node merge-check.mjs <规划目录>                 主分支按配置里的"主分支"，没写就找 main、master
//   node merge-check.mjs <规划目录> --main 分支名
//   node merge-check.mjs <规划目录> --json
//
// 退出码：0 没有阻断项，可以交给人合并；1 有阻断项；2 参数错误或找不到分支。

import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const args = process.argv.slice(2);
const value = (name) => { const i = args.indexOf(name); return i >= 0 ? args[i + 1] : null; };
const rArg = args.find((a, i) => !a.startsWith('--') && args[i - 1] !== '--main');
const asJson = args.includes('--json');
const die = (m) => { console.error(m); process.exit(2); };
if (!rArg) die('用法：node merge-check.mjs <规划目录> [--main 分支名] [--json]');

const R = path.resolve(rArg);
const cfgPath = path.join(R, 'CONFIG.md');
if (!fs.existsSync(cfgPath)) die(`找不到 ${cfgPath}`);
const cfg = fs.readFileSync(cfgPath, 'utf8');
const git = (cwd, ...a) => spawnSync('git', ['-c', 'core.quotepath=false', ...a], { cwd, encoding: 'utf8', maxBuffer: 1 << 28 });
const top = git(R, 'rev-parse', '--show-toplevel');
if (top.status !== 0) die(`${R} 不在 git 仓库里`);
const ROOT = top.stdout.trim();
const ok = (...a) => git(ROOT, ...a).status === 0;
const out = (...a) => git(ROOT, ...a).stdout.trim();

const cfgValue = (name) => (new RegExp(`^-\\s*${name}[:：]\\s*\`?([^\`\\s]+)\`?`, 'm').exec(cfg) || [])[1];
const integ = cfgValue('集成分支') || 'dev-loop';
const main = value('--main') || cfgValue('主分支') || ['main', 'master'].find((b) => ok('rev-parse', '-q', '--verify', `refs/heads/${b}`));
if (!main) die('找不到主分支：配置里写"- 主分支：名字"，或加 --main');
for (const b of [integ, main]) if (!ok('rev-parse', '-q', '--verify', `refs/heads/${b}`)) die(`没有本地分支 ${b}`);
const rRel = path.relative(ROOT, R).split(path.sep).join('/') || '.';
// 规划目录以外的路径：规划目录就是仓库根时没有"以外"，不加排除
const outsideR = rRel === '.' ? ['.'] : ['.', `:(exclude)${rRel}`];
const codeChanged = out('diff', '--name-only', `${main}...${integ}`, '--', ...outsideR).split('\n').filter(Boolean).length > 0;

const items = [];
const add = (level, name, detail) => items.push({ level, name, detail });

// 1. 领先和落后
const [behind, ahead] = out('rev-list', '--left-right', '--count', `${main}...${integ}`).split(/\s+/).map(Number);
if (!ahead) add('阻断', '有东西可合', `${integ} 没有 ${main} 之外的提交，不用合`);
else add('信息', '有东西可合', `${integ} 比 ${main} 多 ${ahead} 个提交`);

// 2. 快进还是要合并、有没有冲突
let conflict = null;
if (behind === 0) add('信息', '合并方式', `${main} 分叉之后没有新提交，可以快进（--ff-only）`);
else {
  const mt = git(ROOT, 'merge-tree', '--write-tree', '--name-only', main, integ);
  if (mt.status === 0) add('注意', '合并方式', `${main} 分叉之后又有 ${behind} 个提交，要做一次合并提交；预演没有冲突`);
  else if (mt.status === 1) {
    // 输出：第一行是树，接着是冲突的文件，空行之后是说明
    conflict = mt.stdout.split(/\n\s*\n/)[0].split('\n').slice(1).map((s) => s.trim()).filter(Boolean);
    add('阻断', '合并方式', `${main} 分叉之后又有 ${behind} 个提交，预演有冲突：${conflict.slice(0, 10).join('、')}${conflict.length > 10 ? ` 等 ${conflict.length} 个文件` : ''}。先在集成分支上合进 ${main} 解决冲突，跑完整套门禁再来`);
  } else add('注意', '合并方式', `${main} 分叉之后又有 ${behind} 个提交；git 版本太旧（要 2.38 以上），查不了会不会冲突`);
}

// 3. 主分支所在的工作目录干不干净：合并要在那里做，未提交的改动会挡住合并或混进去
const wt = out('worktree', 'list', '--porcelain').split(/\n\n+/).map((b) => ({
  dir: (/^worktree (.+)$/m.exec(b) || [])[1], branch: (/^branch refs\/heads\/(.+)$/m.exec(b) || [])[1],
}));
const mainWt = wt.find((w) => w.branch === main);
if (!mainWt) add('信息', `${main} 的工作目录`, `${main} 没有检出在任何工作目录里，合并时先检出它`);
else {
  const dirty = git(mainWt.dir, 'status', '--porcelain').stdout.split('\n').filter(Boolean);
  if (dirty.length) add('阻断', `${main} 的工作目录`, `${mainWt.dir} 有 ${dirty.length} 处未提交的改动（例如 ${dirty.slice(0, 3).map((s) => s.slice(3)).join('、')}）。先由人决定这些改动提交、另存还是丢弃，再合并`);
  else add('信息', `${main} 的工作目录`, `${mainWt.dir} 是干净的`);
}

// 4. 集成分支的状态：最后一次整套门禁、信号、进行中的任务
let state = {};
try { state = JSON.parse(fs.readFileSync(path.join(R, 'state.json'), 'utf8')); } catch { /* 没有状态文件按空处理 */ }
const lastGood = state.last_good;
if (!codeChanged) add('信息', '整套门禁', `${integ} 只改了规划目录，没有代码改动，不需要整套门禁的证据`);
else if (!lastGood || !ok('rev-parse', '-q', '--verify', `${lastGood}^{commit}`)) add('阻断', '整套门禁', `state.json 里没有有效的 last_good：先在 ${integ} 上跑一次整套门禁（不带 --affected）`);
else if (!ok('merge-base', '--is-ancestor', lastGood, integ)) add('阻断', '整套门禁', `last_good（${lastGood}）不在 ${integ} 上`);
else {
  const codeAfter = out('diff', '--name-only', lastGood, integ, '--', ...outsideR).split('\n').filter(Boolean);
  if (codeAfter.length) add('阻断', '整套门禁', `last_good（${lastGood}）之后还改了 ${codeAfter.length} 个规划目录以外的文件，这些改动没有整套门禁的证据：先在 ${integ} 上跑一次整套门禁`);
  else add('信息', '整套门禁', `${integ} 的代码和 last_good（${lastGood}）一致，整套门禁通过过`);
}
if (state.signal && state.signal !== 'CONTINUE' && state.signal !== 'DONE') add('注意', '信号', `信号是 ${state.signal}：先看日志末尾为什么`);
const claims = path.join(ROOT, '.claims');
const claimed = fs.existsSync(claims) ? fs.readdirSync(claims).filter((d) => fs.statSync(path.join(claims, d)).isDirectory()) : [];
if (claimed.length) add('阻断', '进行中的任务', `还有认领中的任务：${claimed.join('、')}。等它做完或放弃再合`);
const taskBranches = out('for-each-ref', '--format=%(refname:short)', 'refs/heads/task/').split('\n').filter(Boolean)
  .filter((b) => !ok('merge-base', '--is-ancestor', b, integ));
if (taskBranches.length) add('注意', '没合进集成分支的任务分支', `${taskBranches.join('、')}：它们的改动不会跟着合回去`);
const integWt = wt.find((w) => w.branch === integ);
if (integWt) {
  const dirty = git(integWt.dir, 'status', '--porcelain').stdout.split('\n').filter(Boolean);
  if (dirty.length) add('注意', `${integ} 的工作目录`, `${integWt.dir} 有 ${dirty.length} 处未提交的改动，它们不会跟着合回去`);
}

// 5. 还没修的高优先级问题：合并不会让它们变糟（多半是原来就有的），但人要知道
let tasks = [];
try { tasks = JSON.parse(fs.readFileSync(path.join(R, 'BACKLOG.json'), 'utf8')).tasks || []; } catch { /* 台账读不了就不报这一项 */ }
const openHigh = tasks.filter((t) => t && ['P0', 'P1'].includes(t.p) && ['todo', 'blocked'].includes(t.status));
const p0 = openHigh.filter((t) => t.p === 'P0');
if (p0.length) add('注意', '没修的 P0', `${p0.map((t) => `${t.id} ${t.title}`).join('；')}。是集成分支引入的就先修，原来就有的写进合并说明`);
if (openHigh.length > p0.length) add('信息', '没修的 P1', `${openHigh.length - p0.length} 条：${openHigh.filter((t) => t.p === 'P1').map((t) => t.id).join('、')}`);

// 6. 规模：人要看的东西有多少
const stat = (...p) => out('diff', '--shortstat', `${main}...${integ}`, '--', ...p) || '没有改动';
const deleted = out('diff', '--name-only', '--diff-filter=D', `${main}...${integ}`, '--', ...outsideR).split('\n').filter(Boolean).length;
add('信息', '改动规模', `规划目录以外：${stat(...outsideR)}；其中删除的文件 ${deleted} 个。规划目录（${rRel}）：${stat(rRel)}`);

const blockers = items.filter((x) => x.level === '阻断');
const commands = behind === 0
  ? [`git switch ${main}`, `git merge --ff-only ${integ}`]
  : [`git switch ${main}`, `git merge --no-ff ${integ} -m "merge: ${integ}"`];
const result = { main, integration: integ, ahead, behind, canMerge: blockers.length === 0, items, commands };

if (asJson) { console.log(JSON.stringify(result, null, 2)); process.exit(blockers.length ? 1 : 0); }
console.log(`合回检查：${integ} → ${main}\n`);
for (const level of ['阻断', '注意', '信息']) for (const x of items.filter((i) => i.level === level)) console.log(`${level}  ${x.name}：${x.detail}`);
console.log(blockers.length
  ? `\n结论：有 ${blockers.length} 项阻断，先处理再合。`
  : `\n结论：没有阻断项，可以交给人合并（合并和推送是 D2，规划侧和执行侧都不做）。在 ${mainWt ? mainWt.dir : '检出了主分支的工作目录'} 里运行：\n${commands.map((c) => `  ${c}`).join('\n')}`);
process.exit(blockers.length ? 1 : 0);
