// tests/shankpit_survival_druid_test.mjs -- the Druid's Attune and Tree Form in Hamr World (GoblinFoxDragon druid.go; sv_trees.prn).
// Founder 2026-12-01: "an ability at level 10 called atune where you stand next to a tree and it absorbs the energy so you turn into that
// specific type of tree in tree form". The page asks sp_tree_near which tree the hero stands at and sends `ja attune <kind>`; in Tree Form
// (SVBUFFS kind 112 pine / 113 oak / 114 birch) the hero is drawn as that tree.
//   node tests/shankpit_survival_druid_test.mjs <survival.wasm> [shots-dir]
import fs from 'node:fs';
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };
const { instance } = await WebAssembly.instantiate(fs.readFileSync(process.argv[2]), {});
const shots = process.argv[3];
const x = instance.exports; x.sp_init(); x.sp_t_poke(663, 1);   // the regular scheme (V): these checks are framed for first person; the top-down default is the camera test's
let now = 1000;
const dv = () => new DataView(x.memory.buffer);
const frame = (n = 1) => { for (let i = 0; i < n; i++) { now += 16; x.sp_frame(now); } };
const G = (k) => dv().getInt32(135168 + k * 4, true);
const U = x.sp_svu_tab(), MB = 524288 + 12288, SV = U - 32768;
const ui = (off, v) => dv().setInt32(U + off, v, true);
const uget = (off) => dv().getInt32(U + off, true);
const bump = (off) => ui(off, uget(off) + 1);
const cstr = (a, s, cap) => { const d = dv(); for (let k = 0; k < cap; k++) d.setUint8(a + k, k < s.length ? s.charCodeAt(k) : 0); };
const px = (sx, sy) => { const a = x.sp_fb_addr() + (sy * 640 + sx) * 4, d = dv(); return [d.getUint8(a), d.getUint8(a + 1), d.getUint8(a + 2)]; };
const shot = (name) => {
  if (!shots) return;
  const fb = new Uint8Array(x.memory.buffer, x.sp_fb_addr(), 640 * 360 * 4), out = Buffer.alloc(640 * 360 * 3);
  for (let i = 0; i < 640 * 360; i++) { out[i * 3] = fb[i * 4]; out[i * 3 + 1] = fb[i * 4 + 1]; out[i * 3 + 2] = fb[i * 4 + 2]; }
  fs.writeFileSync(`${shots}/${name}.ppm`, Buffer.concat([Buffer.from('P6\n640 360\n255\n'), out]));
};
const buffs = (list) => {
  list.forEach(([cat, kind, secs, pot, name], i) => { const e = 23568 + i * 28; ui(e, cat); ui(e + 4, kind); ui(e + 8, secs); ui(e + 12, pot); cstr(U + e + 16, name, 12); });
  ui(23556, list.length); bump(23552);
};

// a live GFD zone (a meadow: it has trees), the interface up, a DRU Lv40
x.sp_zone(111, 0, 1); dv().setInt32(MB + 64, 1, true);
frame(3); x.sp_pointer(320, 204); x.sp_button(0, 1); x.sp_button(0, 0); x.sp_lock(1);
frame(160);
[80, 100, 90, 120, 0, 0, 40].forEach((v, i) => ui(28 + i * 4, v)); cstr(U + 56, 'DRU', 8); cstr(U + 64, '-', 8); cstr(U + 72, 'Hero', 24); bump(24);
frame(3);

// the zone's trees (sv_trees.prn: sv-base + 6144 + 32 i: kind, box, hp, x, z, scale, regrow, alive)
const T = (i) => { const a = SV + 6144 + i * 32, d = dv(); return { kind: d.getInt32(a, true), x: d.getFloat32(a + 12, true), z: d.getFloat32(a + 16, true), alive: d.getInt32(a + 28, true), a }; };
const trees = [...Array(G(623)).keys()].map(T).filter(t => t.kind > 0);
ok(trees.length > 3, `the meadow grew trees (${trees.length})`);
const heroAt = (hx, hz) => { x.sp_zone_pos(hx, hz); frame(2); };
// the expected answer, from the trees as they stand now (alive re-read), nearest first within the 5-unit reach
const nearest = (hx, hz) => { let best = 0, bd = 5.0; for (const t0 of trees) { const t = T((t0.a - SV - 6144) / 32); if (!t.alive || t.kind <= 0) continue; const d = Math.hypot(hx - t.x, hz - t.z); if (d <= bd) { bd = d; best = t.kind; } } return best; };

// open ground: no tree within reach
let open = null;
for (let gx = -60; gx <= 60 && !open; gx += 4) for (let gz = -60; gz <= 60 && !open; gz += 4) if (trees.every(t => Math.hypot(gx - t.x, gz - t.z) > 9)) open = [gx, gz];
heroAt(...open);
ok(x.sp_tree_near() === 0, `in the open (${open}) there is no tree to attune to`);

// next to a tree: its kind (1 pine, 2 oak, 3 birch), whichever kind it is
const kinds = new Set();
for (const t of trees.slice(0, 12)) {
  heroAt(t.x + 2.2, t.z);
  const want = nearest(t.x + 2.2, t.z);
  if (x.sp_tree_near() !== want) { ok(false, `at the tree (${t.x.toFixed(1)}, ${t.z.toFixed(1)}) sp_tree_near ${x.sp_tree_near()}, want ${want}`); break; }
  kinds.add(want);
}
ok(kinds.size >= 1 && [...kinds].every(k => k >= 1 && k <= 3), `standing at a tree names its kind (${[...kinds].join(', ')})`);

// a felled tree gives nothing (its stump is not a tree)
const t0 = trees.find(t => trees.every(o => o === t || Math.hypot(o.x - t.x, o.z - t.z) > 8));
if (t0) {
  heroAt(t0.x + 2.2, t0.z);
  const before = x.sp_tree_near();
  dv().setInt32(t0.a + 28, 0, true);
  ok(before === t0.kind && x.sp_tree_near() === 0, `a felled ${['', 'pine', 'oak', 'birch'][t0.kind]} cannot be attuned to (${before} -> ${x.sp_tree_near()})`);
  dv().setInt32(t0.a + 28, 1, true);
}

// Tree Form: in third person the hero is drawn as the attuned tree
heroAt(...open);
for (let i = 0; i < 4; i++) { x.sp_zoom(-1); frame(30); } frame(60);
ok(x.sp_third_person() === 1, 'zoomed out: third person');
const greenIn = () => { let n = 0; for (let yy = 120; yy < 330; yy++) for (let xx = 240; xx < 400; xx++) { const [r, g, b] = px(xx, yy); if (g > r + 25 && g > b + 15) n++; } return n; };
const bark = () => { let n = 0; for (let yy = 120; yy < 340; yy++) for (let xx = 240; xx < 400; xx++) { const [r, g, b] = px(xx, yy); if (Math.abs(r - 0x68) < 18 && Math.abs(g - 0x4e) < 18 && Math.abs(b - 0x36) < 18) n++; } return n; };
buffs([]); frame(3); shot('druid_hero');
const g0 = greenIn(), b0 = bark();
buffs([[1, 113, -1, 1, 'Tree Form (Oak)']]); frame(3); shot('druid_oak');
const g1 = greenIn(), b1 = bark();
ok(g1 > g0 + 300, `in Tree Form (oak) the hero is a canopy of leaves (${g0} -> ${g1} green px round the hero)`);
ok(b1 > b0 + 20, `...on an oak's dark bark trunk (${b0} -> ${b1} px)`);
buffs([[1, 114, -1, 1, 'Tree Form (Birch)']]); frame(3); shot('druid_birch');
const white = () => { let n = 0; for (let yy = 120; yy < 340; yy++) for (let xx = 240; xx < 400; xx++) { const [r, g, b] = px(xx, yy); if (Math.abs(r - 0xd6) < 16 && Math.abs(g - 0xd3) < 16 && Math.abs(b - 0xc8) < 16) n++; } return n; };
ok(white() > 20, `a birch's Tree Form has the birch's white bark (${white()} px)`);
buffs([[1, 116, -1, 2, 'Attuned: Oak']]); frame(3);
ok(Math.abs(greenIn() - g0) < 150, `attuned but out of Tree Form, the hero is the hero again (${greenIn()} green px)`);

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
