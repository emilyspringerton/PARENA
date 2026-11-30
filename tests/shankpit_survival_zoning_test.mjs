// tests/shankpit_survival_zoning_test.mjs -- SURVIVAL's WoW-style zone transfer (stdlib/shankpit_survival/sv_zone.prn): walking off an
// edge the hero arrives inside the opposite edge still running, the server's SVZONE point (sp_zone_pos) wins over the client's guess,
// and a respawn in the same zone puts the hero where the server has them.
//   node tests/shankpit_survival_zoning_test.mjs <survival.wasm>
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
const SV = 524288;
const G = (k) => dv().getInt32(135168 + k * 4, true);
const at = (px, pz) => { setpf(0, 'x', px); setpf(0, 'z', pz); setpf(0, 'vx', 0); setpf(0, 'vz', 0); };

// a live GFD meadow, past the countdown (the same start as the edges test)
x.sp_zone(111, 0, 1);
dv().setInt32(SV + 12288 + 64, 1, true);
frame(3); x.sp_pointer(320, 204); x.sp_button(0, 1); x.sp_button(0, 0); x.sp_lock(1);
frame(160);
{ const T = x.sp_svm_tab(), d = dv(); d.setInt32(T + 4, 0, true); d.setInt32(T + 8, 1, true); d.setInt32(T, d.getInt32(T, true) + 1, true); }
frame(3);
const e = 420 - 40;

// walking east into the next zone: arrive on its west edge, z kept, still running, not dropped from the sky
at(e + 30, 55); frame(1);
const y0 = pf(0, 'y');
setpf(0, 'vx', 0.9);
x.sp_zone(98765, 3, 1); frame(1);
ok(Math.abs(pf(0, 'x') + e) < 2 && Math.abs(pf(0, 'z') - 55) < 1, `east -> the next zone's west edge, z kept (${pf(0, 'x').toFixed(1)}, ${pf(0, 'z').toFixed(1)})`);
ok(pf(0, 'vx') > 0.1, `still running east (vx ${pf(0, 'vx').toFixed(2)})`);
ok(Math.abs(pf(0, 'y') - y0) < 1.5, `not dropped in from above (y ${y0.toFixed(1)} -> ${pf(0, 'y').toFixed(1)})`);
ok(Math.hypot(pf(0, 'x'), pf(0, 'z')) > 300, 'nowhere near the centre');
frame(30);
ok(x.sp_zone_exit() === 0 && pf(0, 'x') > -e, `and it runs on into the zone, no bounce back out (x ${pf(0, 'x').toFixed(1)})`);

// the server's point wins: SVZONE before the scene is built (sp_zone then sp_zone_pos, the host's order)
at(0, 0); frame(1);
x.sp_zone(4242, 4, 1); x.sp_zone_pos(371, -120); frame(2);
ok(Math.abs(pf(0, 'x') - 371) < 2 && Math.abs(pf(0, 'z') + 120) < 2, `SVZONE's arrival point is where the hero lands (${pf(0, 'x').toFixed(1)}, ${pf(0, 'z').toFixed(1)})`);
ok(G(692) === 0, 'and it is used once');
x.sp_zone(4242, 4, 1); frame(2);
ok(Math.abs(pf(0, 'x') - e) < 2, 'the next zone change goes back to the side rule');

// a respawn in this zone (no zone change pending): put there now, standing still
at(-200, 200); setpf(0, 'vx', 0.8); frame(1);
x.sp_zone_pos(-30, 45); frame(1);
ok(Math.abs(pf(0, 'x') + 30) < 1.5 && Math.abs(pf(0, 'z') - 45) < 1.5, `a same-zone SVZONE moves the hero there (${pf(0, 'x').toFixed(1)}, ${pf(0, 'z').toFixed(1)})`);
ok(Math.abs(pf(0, 'vx')) < 0.2, 'standing');
ok(G(669) > 0, 'with the travel cooldown, so a respawn by an edge does not zone at once');

// no side (the first room, a teleport): the centre, dropped in as before
at(300, 300); setpf(0, 'vx', 0.8);
x.sp_zone(777, 0, 1); frame(1);
ok(Math.hypot(pf(0, 'x'), pf(0, 'z')) < 5 && Math.abs(pf(0, 'vx')) < 0.05, 'side 0: the centre, standing');

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
