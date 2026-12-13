// tests/nk_host_hug_test.mjs -- the page host names the tree a bare `hug` is for (nk_host_survival.prn surv-hug-cmd, chained after
// surv-attune-cmd in nk_host_gfd.prn gfd-command!). Runs the GENERATED functions out of nk-host.js against a fake survival module.
//   node tests/nk_host_hug_test.mjs <nk-host.js>
import fs from 'node:fs';
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };
const js = fs.readFileSync(process.argv[2], 'utf8');
const fn = (name) => { const i = js.indexOf(`export function ${name}(`); if (i < 0) throw new Error(`${name} not in the host`);
  let d = 0, j = js.indexOf('{', i); for (; j < js.length; j++) { if (js[j] === '{') d++; else if (js[j] === '}' && --d === 0) break; }
  return js.slice(i + 'export '.length, j + 1); };
ok(/survHugCmd\(survAttuneCmd\(raw\)\)/.test(js), 'gfd-command! sends every command through the attune and hug rewrites');
const mod = new Function('S', `let survRun = S.run, survX = S.x;\n${fn('survTreeName')}\n${fn('survAttuneCmd')}\n${fn('survHugCmd')}\n` +
  'return (t) => survHugCmd(survAttuneCmd(t));');
const run = (x, t, live = true) => mod({ run: live, x })(t);

const atOak = { sp_tree_hug_near: () => 2, sp_tree_near: () => 2 };
const atSapling = { sp_tree_hug_near: () => 0, sp_tree_near: () => 3 };
const oldWasm = { sp_tree_near: () => 1 };
ok(run(atOak, 'hug') === 'hug oak', '`hug` at an oak is `hug oak`');
ok(run(atOak, '/hug') === 'hug oak' && run(atOak, '  HUG tree ') === 'hug oak', '`/hug` and `hug tree` too');
ok(run(atSapling, 'hug') === 'hug', 'at a sapling it goes out bare (the server asks for a tree)');
ok(run(atOak, 'hug bob') === 'hug bob' && run(atOak, 'hug birch') === 'hug birch', '`hug <other>` is left alone');
ok(run(atOak, 'hug', false) === 'hug', 'not in Hamr World: left alone');
ok(run(oldWasm, 'hug') === 'hug pine', 'a wasm without sp_tree_hug_near falls back to the nearest tree');
ok(run(atOak, 'ja attune') === 'ja attune oak' && run(atOak, 'say hug') === 'say hug', 'attune still works, and other commands pass through');

console.log(`\nnk_host_hug_test: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
