// tests/shankpit_survival_terrain_test.mjs -- SURVIVAL's ground features (stdlib/shankpit_survival/sv_terrain.prn): the meadow's pond,
// the swamp's bog pool, no trees in the water, nobody walking into it, and fishing at the shore (bar 1's 0 key -> request kind 8 -> the MUD's `fish`).
//   node tests/shankpit_survival_terrain_test.mjs <survival.wasm>
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const here = path.dirname(fileURLToPath(import.meta.url));
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };
const fields = {};
for (const m of fs.readFileSync(path.join(here, '../stdlib/shankpit460/sp_fields.prn'), 'utf8').matchAll(/\(defn k-([a-z0-9-]+) \[\] : I32 (\d+)\)/g)) fields[m[1]] = +m[2];

const { instance } = await WebAssembly.instantiate(fs.readFileSync(process.argv[2]), {});
const x = instance.exports; x.sp_init();
let now = 1000;
const dv = () => new DataView(x.memory.buffer);
const frame = (n = 1) => { for (let i = 0; i < n; i++) { now += 16; x.sp_frame(now); } };
const pa = (p, k) => x.sp_player_addr(p) + fields[k] * 4;
const pf = (p, k) => dv().getFloat32(pa(p, k), true);
const setpf = (p, k, v) => dv().setFloat32(pa(p, k), v, true);
const SV = 524288, MB = SV + 12288, T = x.sp_svm_tab(), U = x.sp_svu_tab();
const G = (k) => dv().getInt32(135168 + k * 4, true);
const GF = (k) => dv().getFloat32(135168 + k * 4, true);
const tap = (code) => { x.sp_key(code, 1); frame(1); x.sp_key(code, 0); frame(1); };
const cstr = (a, s, cap) => { const d = dv(); for (let k = 0; k < cap; k++) d.setUint8(a + k, k < s.length ? s.charCodeAt(k) : 0); };
const ui = (off, v) => dv().setInt32(U + off, v, true);
const uget = (off) => dv().getInt32(U + off, true);
let seen = 0;
const reqs = () => { const out = []; const h = uget(108); for (; seen < h; seen++) { const e = U + 128 + (seen & 7) * 16; out.push([0, 4, 8, 12].map((o) => dv().getInt32(e + o, true))); } return out; };

// a GFD meadow zone, the server's mob table on, past the countdown
x.sp_zone(111, 0, 1);
dv().setInt32(MB + 64, 1, true);
frame(3); x.sp_pointer(320, 204); x.sp_button(0, 1); x.sp_button(0, 0); x.sp_lock(1);
frame(160);
const d0 = dv(); d0.setInt32(T + 4, 0, true); d0.setInt32(T + 8, 1, true); d0.setInt32(T, d0.getInt32(T, true) + 1, true);
frame(3);

ok(x.svt_kind() === 1, `the meadow has a pond (kind ${x.svt_kind()})`);
const cx = x.svt_cx(), cz = x.svt_cz(), r = x.svt_r();
ok(r >= 9 && r <= 14 && Math.hypot(cx, cz) >= 45 && Math.hypot(cx, cz) <= 66, `a ${r}-unit pond ${Math.hypot(cx, cz).toFixed(1)} units from the centre`);
ok(x.svt_in_water_p(cx, cz, 0) !== 0, 'its middle is water');
ok(x.svt_in_water_p(0, 0, 0) === 0 && x.svt_in_water_p(cx + r + 6, cz, 0) === 0, 'the spawn and past its edge are dry');
let rows = 0, widths = new Set();
for (let j = -x.svt_rows(); j <= x.svt_rows(); j++) { const h = x.svt_row_half(j); if (h > 0) { rows++; widths.add(h); } }
ok(rows >= 10 && widths.size >= 4, `a blocky round shape: ${rows} rows, ${widths.size} different widths`);

// the trees grew round it
const nt = G(623); let wet = 0;
for (let i = 0; i < nt; i++) { const a = SV + 6144 + i * 32; if (x.svt_in_water_p(dv().getFloat32(a + 12, true), dv().getFloat32(a + 16, true), 2.5)) wet++; }
ok(nt > 0 && wet === 0, `${nt} trees, none in or at the water's edge`);

// the same seed, the same pond; another seed, another pond
const pond = [cx, cz, r];
x.sp_zone(4242, 0, 1); frame(3);
ok(x.svt_cx() !== pond[0] || x.svt_r() !== pond[2], 'another meadow zone, another pond');
x.sp_zone(111, 0, 2); frame(3);
ok(x.svt_kind() === 2 && x.svt_cx() === pond[0], 'a swamp on the same seed: a bog pool in the same place');
x.sp_zone(111, 0, 3); frame(3);
ok(x.svt_kind() === 0 && x.svt_in_water_p(pond[0], pond[1], 0) === 0, 'the hills: no pond');
x.sp_zone(111, 0, 1); frame(3);

// walking in: the hero stops at the shore
const ux = -cx / Math.hypot(cx, cz), uz = -cz / Math.hypot(cx, cz);   // from the far side of the pond, towards the zone centre
let hx = cx - ux * (r + 8), hz = cz - uz * (r + 8);
setpf(0, 'x', hx); setpf(0, 'z', hz); frame(2);
let deepest = 99;
for (let i = 0; i < 80; i++) {
  setpf(0, 'x', pf(0, 'x') + ux * 0.5); setpf(0, 'z', pf(0, 'z') + uz * 0.5); frame(1);
  deepest = Math.min(deepest, Math.hypot(pf(0, 'x') - cx, pf(0, 'z') - cz));
}
ok(x.svt_in_water_p(pf(0, 'x'), pf(0, 'z'), 0) === 0, `pushed into the water 80 times, the hero is still dry (closest ${deepest.toFixed(1)} from the middle)`);
ok(x.svt_at_shore_p() !== 0, 'and stands at the shore');

// fishing: 0 with no server frame does nothing
reqs(); tap(48);
ok(reqs().length === 0 && G(646) === 0, '0 before the server is live: no cast');

// the server's frame in: F casts, the host is asked for `fish`
[80, 100, 35, 50, 0, 0, 12].forEach((v, i) => ui(28 + i * 4, v)); cstr(U + 56, 'WAR', 8); cstr(U + 72, 'Hero', 24); ui(24, uget(24) + 1);
frame(2);
ok(x.svu_live_p() !== 0, 'SVSTAT: live');
reqs(); tap(70); ok(reqs().length === 0 && G(646) === 0, 'F is interact, not fishing: no cast');
reqs(); tap(48); let q = reqs();
ok(q.length === 1 && q[0][0] === 8, `0 (bar 1, slot 0 = FISH) at the shore asks the host to fish (${JSON.stringify(q)})`);
ok(G(646) === 1 && G(640) > 0, 'the bobber is out');
ok(x.svt_in_water_p(GF(644), GF(645), 0.5) !== 0, `on the water (${GF(644).toFixed(1)}, ${GF(645).toFixed(1)})`);
tap(48); ok(reqs().length === 0, 'a second 0 while the line is out: no second cast');
frame(210);
ok(G(640) === 0 && G(641) === 0, 'the cast ends and the cooldown runs out');
// a tap on bar 1's 0 slot
x.sp_click(x.svu_slot_x(10) + 5, x.svu_bar_y(0) + 5); frame(2); q = reqs();
ok(q.length === 1 && q[0][0] === 8 && G(646) === 2, `a tap on the FSH slot casts too (${JSON.stringify(q)})`);

// away from the shore: no cast
frame(210);
setpf(0, 'x', 0); setpf(0, 'z', 0); frame(2);
ok(x.svt_at_shore_p() === 0, 'back at the zone centre: not at the shore');
tap(48); ok(reqs().length === 0, 'and 0 does not cast there');

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
