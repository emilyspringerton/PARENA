// tests/shankpit_survival_drops_test.mjs -- the server's ground drops in a live GFD zone (sv_drops.prn; GoblinFoxDragon grounddrops.go).
// Founder 2026-11-30: regular mobs drop an extra crystal or nothing, anyone picks it up by running over it; guns only from NMs.
// Plays the page host's side (nk_host_svui.prn svd-apply!) by hand.
//   node tests/shankpit_survival_drops_test.mjs <survival.wasm>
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
const pf = (p, k) => dv().getFloat32(x.sp_player_addr(p) + fields[k] * 4, true);
const pi = (p, k) => dv().getInt32(x.sp_player_addr(p) + fields[k] * 4, true);
const setI = (p, k, v) => dv().setInt32(x.sp_player_addr(p) + fields[k] * 4, v, true);
const SV = 524288, MB = SV + 12288, T = x.sp_svm_tab();
const name = (p) => { const b = new Uint8Array(x.memory.buffer, 172032 + p * 32, 32); let s = ''; for (const c of b) { if (!c) break; s += String.fromCharCode(c); } return s; };
const alive = () => { const z = []; for (let p = 1; p <= 9; p++) if (pi(p, 'active') && pi(p, 'state') === 0) z.push(p); return z; };
const slotNamed = (n) => alive().find((p) => name(p) === n);

let seq = 0;
// the host's half: one SVMOBS snapshot into the table (entries: [key, x, z, hp, hpmax, state, name])
function snapshot(ents, live = 1) {
  const d = dv();
  ents.forEach(([key, ex, ez, hp, hpmax, st, nm], i) => {
    const e = T + 64 + i * 96;
    d.setFloat32(e, ex, true); d.setFloat32(e + 4, ez, true); d.setInt32(e + 8, hp, true); d.setInt32(e + 12, hpmax, true);
    d.setInt32(e + 16, st, true); d.setInt32(e + 20, key, true);
    for (let k = 0; k < 32; k++) d.setUint8(e + 32 + k, k < nm.length ? nm.charCodeAt(k) : 0);
  });
  d.setInt32(T + 4, ents.length, true); d.setInt32(T + 8, live, true);
  d.setInt32(T, ++seq, true);
}
const vitals = (hp, hpmax) => { dv().setInt32(T + 12, hp, true); dv().setInt32(T + 16, hpmax, true); };

const D = x.sp_svd_tab(), U = x.sp_svu_tab();
let dseq = 0;
function drops(ents) {   // [kind, x, z, arg]
  const d = dv();
  ents.forEach(([kind, ex, ez, arg], i) => { const e = D + 64 + i * 32; d.setInt32(e, kind, true); d.setInt32(e + 4, arg, true);
    d.setFloat32(e + 8, ex, true); d.setFloat32(e + 12, ez, true); d.setInt32(e + 16, 0, true); });
  d.setInt32(D + 4, ents.length, true); d.setInt32(D, ++dseq, true);
}
let seen = 0;
const reqs = () => { const out = []; const h = dv().getInt32(U + 108, true); for (; seen < h; seen++) { const e = U + 128 + (seen & 7) * 16; out.push([0, 4].map((o) => dv().getInt32(e + o, true))); } return out; };
const guns = () => { let n = 0; for (let i = 0; i < 64; i++) if (dv().getInt32(SV + 1024 + i * 16, true)) n++; return n; };

x.sp_zone(111, 0, 1);
dv().setInt32(MB + 64, 1, true);
frame(3); x.sp_pointer(320, 204); x.sp_button(0, 1); x.sp_button(0, 0); x.sp_lock(1);
vitals(90, 90);
snapshot([[11, 40, 0, 40, 50, 0, 'worm'], [22, 0, 240, 90, 90, 0, 'Goblin the Bold']]);
frame(30);
const g0 = guns();
snapshot([[22, 0, 240, 90, 90, 0, 'Goblin the Bold']]);   // the worm dies on the server
frame(200);
ok(guns() === g0, `a dead mob in a GFD zone never rolls the client's own gun drop (${g0} -> ${guns()})`);

const hx = pf(0, 'x'), hz = pf(0, 'z');
reqs();
drops([[1, hx + 60, hz, 0]]);
frame(10);
ok(reqs().length === 0, 'a crystal far away is not asked for');
drops([[1, hx + 60, hz, 0], [1, hx + 0.5, hz, 0]]);
frame(2);
let r = reqs();
ok(r.length === 1 && r[0][0] === 11 && r[0][1] === 1, `standing on a crystal asks the host to claim entry 1 (${JSON.stringify(r)})`);
frame(20);
ok(reqs().length === 0, 'and does not ask again at once');
frame(60);
ok(reqs().length === 1, 'still there a second later: asked once more');
drops([[1, hx + 60, hz, 0]]);
frame(80);
ok(reqs().length === 0, 'claimed (gone from SVDROPS): nothing more to ask');

const w0 = pi(0, 'weapon');
x.sp_take_gun(95);
frame(2);
ok(pi(0, 'weapon') !== w0 || w0 !== 0, `SVPICKED for a gun equips it (weapon ${w0} -> ${pi(0, 'weapon')})`);

dv().setInt32(MB + 64, 0, true);   // offline
drops([[1, hx, hz, 0]]);
frame(80);
ok(reqs().length === 0, 'offline: ground drops are not the game\'s');
console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
