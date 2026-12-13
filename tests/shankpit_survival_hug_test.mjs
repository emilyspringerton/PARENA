// tests/shankpit_survival_hug_test.mjs -- hugging a tree in Hamr World (GoblinFoxDragon cozy.go; sv_trees.prn sp_tree_hug_near).
// The page sends a bare `hug` as `hug <kind>` for the standing tree within reach whose trunk is thick enough to hug: its width as
// permille of the thickest trunk (a full-scale oak) must reach the shared cosy rule's 400 (stdlib/shankpit/cozy_rules.prn).
//   node tests/shankpit_survival_hug_test.mjs <survival.wasm>
import fs from 'node:fs';
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };
const { instance } = await WebAssembly.instantiate(fs.readFileSync(process.argv[2]), {});
const x = instance.exports; x.sp_init(); x.sp_t_poke(663, 1);
let now = 1000;
const dv = () => new DataView(x.memory.buffer);
const frame = (n = 1) => { for (let i = 0; i < n; i++) { now += 16; x.sp_frame(now); } };
const G = (k) => dv().getInt32(135168 + k * 4, true);
const U = x.sp_svu_tab(), MB = 524288 + 12288, SV = U - 32768;

// the shared rule, as the wasm compiled it
ok(x.cozy_trunk_huggable_milli() === 400 && x.cozy_hug_cooldown_ms() === 8000, 'the cosy rules are in the build (400 permille, 8 s)');
ok(x.cozy_hug_allowed(399, 0) === 0 && x.cozy_hug_allowed(400, 0) === 1 && x.cozy_hug_allowed(1000, 1) === 0, 'cozy_hug_allowed: trunk and cooldown');

// a live GFD meadow (it has trees)
x.sp_zone(111, 0, 1); dv().setInt32(MB + 64, 1, true);
frame(3); x.sp_pointer(320, 204); x.sp_button(0, 1); x.sp_button(0, 0); x.sp_lock(1);
frame(160);

const T = (i) => { const a = SV + 6144 + i * 32, d = dv(); return { kind: d.getInt32(a, true), x: d.getFloat32(a + 12, true), z: d.getFloat32(a + 16, true), sc: d.getFloat32(a + 20, true), alive: d.getInt32(a + 28, true), a }; };
const trees = [...Array(G(623)).keys()].map(T).filter(t => t.kind > 0);
ok(trees.length > 3, `the meadow grew trees (${trees.length})`);
const trunk = { 1: 600, 2: 900, 3: 400 };   // tree_rules.prn part 0 width, milli-units
const permille = (t) => Math.min(1000, Math.trunc(trunk[t.kind] * t.sc / 0.9));
const heroAt = (hx, hz) => { x.sp_zone_pos(hx, hz); frame(2); };
const expect = (hx, hz) => { let best = 0, bd = 5.0; for (const t0 of trees) { const t = T((t0.a - SV - 6144) / 32); if (!t.alive || permille(t) < 400) continue; const d = Math.hypot(hx - t.x, hz - t.z); if (d <= bd) { bd = d; best = t.kind; } } return best; };

let open = null;
for (let gx = -60; gx <= 60 && !open; gx += 4) for (let gz = -60; gz <= 60 && !open; gz += 4) if (trees.every(t => Math.hypot(gx - t.x, gz - t.z) > 9)) open = [gx, gz];
heroAt(...open);
ok(x.sp_tree_hug_near() === 0, `in the open (${open}) there is nothing to hug`);

let agree = 0, bad = null;
for (const t of trees) {
  heroAt(t.x + 2.2, t.z);
  const want = expect(t.x + 2.2, t.z);
  if (x.sp_tree_hug_near() === want) agree++; else { bad = `at (${t.x.toFixed(1)}, ${t.z.toFixed(1)}) ${x.sp_tree_hug_near()}, want ${want}`; break; }
}
ok(!bad && agree === trees.length, `at every tree, the huggable kind or none (${agree}/${trees.length}) ${bad || ''}`);

// a sapling: shrink a lone tree to a thin birch at scale 0.8 (355 permille) -- attune still sees it, a hug does not
const lone = trees.find(t => trees.every(o => o === t || Math.hypot(o.x - t.x, o.z - t.z) > 8));
if (lone) {
  const d = dv(), k0 = d.getInt32(lone.a, true), s0 = d.getFloat32(lone.a + 20, true);
  d.setInt32(lone.a, 3, true); d.setFloat32(lone.a + 20, 0.8, true);
  heroAt(lone.x + 2.2, lone.z);
  ok(x.sp_tree_near() === 3 && x.sp_tree_hug_near() === 0, `a sapling birch can be attuned to but not hugged (${x.sp_tree_near()}, ${x.sp_tree_hug_near()})`);
  d.setFloat32(lone.a + 20, 1.0, true);
  ok(x.sp_tree_hug_near() === 3, `a full-size birch can be hugged (${x.sp_tree_hug_near()})`);
  d.setInt32(lone.a + 28, 0, true);
  ok(x.sp_tree_hug_near() === 0, 'a felled tree cannot be hugged');
  d.setInt32(lone.a + 28, 1, true); d.setInt32(lone.a, k0, true); d.setFloat32(lone.a + 20, s0, true);
} else ok(false, 'found a lone tree');

console.log(`\nshankpit_survival_hug_test: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
