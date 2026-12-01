// tests/shankpit_survival_edges_test.mjs -- SURVIVAL's seamless zone edges (stdlib/shankpit_survival/sv_zone.prn): sp_zone_near, the
// see-through wall where a room has no exit, the walk-off where it has one, and the next zone drawn past the edge before the hero is in it.
//   node tests/shankpit_survival_edges_test.mjs <survival.wasm>
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const here = path.dirname(fileURLToPath(import.meta.url));
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };
const fields = {};
for (const m of fs.readFileSync(path.join(here, '../stdlib/shankpit460/sp_fields.prn'), 'utf8').matchAll(/\(defn k-([a-z0-9-]+) \[\] : I32 (\d+)\)/g)) fields[m[1]] = +m[2];

const { instance } = await WebAssembly.instantiate(fs.readFileSync(process.argv[2]), {});
const x = instance.exports; x.sp_init(); x.sp_t_poke(663, 1);   // the regular scheme (V): these checks are framed for first person; the top-down default is the camera test's
let now = 1000;
const dv = () => new DataView(x.memory.buffer);
const frame = (n = 1) => { for (let i = 0; i < n; i++) { now += 16; x.sp_frame(now); } };
const pa = (p, k) => x.sp_player_addr(p) + fields[k] * 4;
const pf = (p, k) => dv().getFloat32(pa(p, k), true);
const setpf = (p, k, v) => dv().setFloat32(pa(p, k), v, true);
const SV = 524288, NB = SV + 20480;
const G = (k) => dv().getInt32(135168 + k * 4, true);
const fb = () => Uint8Array.from(new Uint8Array(x.memory.buffer, 1048576, 640 * 360 * 4));
// the minimap (sv_minimap.prn, 410..490 x 4..84) lights an edge that has a neighbour: it is the HUD, not the world past the edge
const inMinimap = (i) => { const p = i / 4, x = p % 640, y = Math.floor(p / 640); return x >= 408 && x < 492 && y >= 2 && y < 86; };
const differs = (a, b) => { let n = 0; for (let i = 0; i < a.length; i += 4) if (!inMinimap(i) && Math.abs(a[i] - b[i]) + Math.abs(a[i + 1] - b[i + 1]) + Math.abs(a[i + 2] - b[i + 2]) > 30) n++; return n; };
const yellowish = (a) => { let n = 0; for (let i = 0; i < a.length; i += 4) if (a[i] > 150 && a[i + 1] > 130 && a[i + 2] < a[i + 1] - 50) n++; return n; };
const at = (px, pz, yaw) => { setpf(0, 'x', px); setpf(0, 'z', pz); setpf(0, 'vx', 0); setpf(0, 'vz', 0); if (yaw !== undefined) setpf(0, 'yaw', yaw); };

x.sp_zone(111, 0, 1);
dv().setInt32(SV + 12288 + 64, 1, true);   // a live GFD link: the server owns the mobs (no client waves)
frame(3); x.sp_pointer(320, 204); x.sp_button(0, 1); x.sp_button(0, 0); x.sp_lock(1);
frame(160);
{ const T = x.sp_svm_tab(), d = dv(); d.setInt32(T + 4, 0, true); d.setInt32(T + 8, 1, true); d.setInt32(T, d.getInt32(T, true) + 1, true); }
frame(3);
for (let i = 0; i < 12; i++) { x.sp_zoom(-1); frame(2); }
const edge = 420, lim = edge - 14;

// the host's half: north no exit, east a swamp room, south a meadow room, west unknown
const EAST_SEED = 98765, SOUTH_SEED = 4242;
x.sp_zone_near(1, 2, 0, 0);
x.sp_zone_near(3, 1, EAST_SEED, 2);
x.sp_zone_near(2, 1, SOUTH_SEED, 1);
ok(x.svn_state(1) === 2 && x.svn_state(3) === 1 && x.svn_state(4) === 0, 'sp_zone_near: N wall, E exit, W unknown');
const eastN = dv().getInt32(NB + 2 * 16 + 12, true);
ok(eastN > 10, `the east room's trees are grown ahead of time (${eastN})`);
ok(G(664) === 1 && G(665) === 111, 'and this zone\'s own biome and seed are back in place');

// walking into the north wall: stopped, flashed, no travel
at(0, lim - 5); frame(2);
for (let i = 0; i < 30; i++) { setpf(0, 'z', pf(0, 'z') + 1.0); frame(1); }
ok(pf(0, 'z') <= lim && pf(0, 'z') > lim - 3 && x.sp_zone_exit() === 0, `the north wall holds the hero (z ${pf(0, 'z').toFixed(1)}, limit ${lim})`);
ok(G(688) > 0 && G(689) === 1, 'and flashes');
// it is drawn: yellow, see-through, from close by
// (the wall pulses: the most yellow over a full pulse)
const peakYellow = () => { let m = 0; for (let i = 0; i < 70; i++) { frame(1); m = Math.max(m, yellowish(fb())); } return m; };
// (the test camera looks south: the south edge made a wall for this part)
x.sp_zone_near(2, 2, 0, 0);
at(0, -(lim - 60), 0); frame(50);
const wallOn = peakYellow();
x.sp_zone_near(2, 0, 0, 0);
const wallOff = peakYellow();
x.sp_zone_near(2, 1, SOUTH_SEED, 1);
ok(wallOn > wallOff + 500, `the wall is drawn yellow (${wallOff} -> ${wallOn} yellow pixels at its brightest)`);
x.sp_zone_near(1, 2, 0, 0);
x.sp_zone_near(2, 2, 0, 0);
at(0, 0, 0); frame(4); const midOn = peakYellow();
x.sp_zone_near(2, 0, 0, 0); const midOff = peakYellow(); x.sp_zone_near(2, 1, SOUTH_SEED, 1);
ok(Math.abs(midOn - midOff) < 60, `from the middle of the zone it is not drawn (${midOff} / ${midOn})`);
// right after arriving (the travel cooldown) the wall holds too
x.sp_zone(111, 0, 1); x.sp_zone_near(1, 2, 0, 0); frame(2);
ok(G(669) > 0, 'a fresh zone: the travel cooldown is running');
at(0, lim - 2); for (let i = 0; i < 10; i++) { setpf(0, 'z', pf(0, 'z') + 1.0); frame(1); }
ok(pf(0, 'z') <= lim, `and the wall still holds (z ${pf(0, 'z').toFixed(1)})`);
x.sp_zone_near(3, 1, EAST_SEED, 2); x.sp_zone_near(2, 1, SOUTH_SEED, 1); frame(130);

// the preview: past a quarter of the way east, the swamp room is drawn beyond the edge
let best = 0;
for (const yaw of [0, 90, 180, 270]) {
  at(edge * 0.6, 0, yaw); frame(4); const on = fb();
  x.sp_zone_near(3, 0, 0, 0); frame(4); const off = fb();
  x.sp_zone_near(3, 1, EAST_SEED, 2);
  best = Math.max(best, differs(on, off));
}
ok(best > 2000, `60% of the way east, the next zone shows past the edge (${best} pixels differ)`);
at(-edge * 0.6, 0, 90); frame(4); const farOn = fb();
x.sp_zone_near(3, 0, 0, 0); frame(4); const farOff = fb(); x.sp_zone_near(3, 1, EAST_SEED, 2);
ok(differs(farOn, farOff) < 50, 'on the far side of the zone it is not drawn');

// an exit edge still travels
at(lim - 3, 0); frame(2);
for (let i = 0; i < 10 && x.sp_zone_exit() === 0; i++) { setpf(0, 'x', pf(0, 'x') + 1.0); frame(1); }
ok(x.sp_zone_exit() === 3, `off the east edge: travel east (${x.sp_zone_exit()})`);

// arriving: the trees stand where the preview drew them
const preview = [];
for (let i = 0; i < eastN; i++) { const a = NB + 64 + 2 * 768 + i * 16; preview.push([dv().getInt32(a, true), dv().getFloat32(a + 4, true), dv().getFloat32(a + 8, true)]); }
x.sp_zone(EAST_SEED, 3, 2); frame(3);
ok(x.svn_state(1) === 0 && x.svn_state(3) === 0, 'a new zone forgets the old one\'s edges');
const real = [];
for (let i = 0; i < G(623); i++) { const a = SV + 6144 + i * 32; real.push([dv().getInt32(a, true), dv().getFloat32(a + 12, true), dv().getFloat32(a + 16, true)]); }
const key = (t) => `${t[0]}:${t[1].toFixed(2)}:${t[2].toFixed(2)}`;
const rs = new Set(real.map(key));
const same = preview.filter((t) => rs.has(key(t))).length;
ok(same >= Math.min(preview.length, real.length) - 2, `the swamp's trees stand where they were previewed (${same} of ${preview.length} previewed, ${real.length} grown)`);
ok(G(664) === 2 && pf(0, 'x') < -edge + 60, 'the hero is in the swamp, on its west edge');

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
