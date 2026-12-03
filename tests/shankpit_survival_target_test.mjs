// tests/shankpit_survival_target_test.mjs -- other players are Tab targetable, and the selection reaches a cast through REFLUX
// (sv_camera.prn publishes, sv_ui.prn subscribes: stdlib/reflux/reflux_local.prn). Founder 2026-12-03: "can we make it so that
// other players are tab targetable? currently you cant cast spells on other characters via the gui only via the chat".
//   node tests/shankpit_survival_target_test.mjs <survival.wasm>
import fs from 'node:fs';
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };
const { instance } = await WebAssembly.instantiate(fs.readFileSync(process.argv[2]), {});
const x = instance.exports; x.sp_init();
let now = 1000;
const dv = () => new DataView(x.memory.buffer);
const frame = (n = 1) => { for (let i = 0; i < n; i++) { now += 16; x.sp_frame(now); } };
const SV = 524288, MB = SV + 12288, U = x.sp_svu_tab(), P = x.sp_svp_tab();
const ui = (off, v) => dv().setInt32(U + off, v, true);
const uget = (off) => dv().getInt32(U + off, true);
const bump = (off) => ui(off, uget(off) + 1);
const cstr = (a, s, cap) => { const d = dv(); for (let k = 0; k < cap; k++) d.setUint8(a + k, k < s.length ? s.charCodeAt(k) : 0); };
const tap = (code, mods = []) => { for (const m of mods) x.sp_key(m, 1); x.sp_key(code, 1); frame(1); x.sp_key(code, 0); for (const m of mods) x.sp_key(m, 0); frame(1); };

// REFLUX's self-hosted ring (stdlib/reflux/reflux_local.prn): +0 total, entries from +64, 64 x 16 bytes
const RX = 655360, RXMAX = 64;
const rxLog = () => dv().getInt32(RX, true);
const rxEnt = (i) => { const e = RX + 64 + ((i % RXMAX) * 16); const d = dv(); return [d.getInt32(e, true), d.getInt32(e + 4, true), d.getInt32(e + 8, true), d.getInt32(e + 12, true)]; };

let seq = 0;
function peers(list) {
  const d = dv();
  list.forEach(([key, px, pz, lv, hp, fl, tk, job, nm], i) => {
    const e = P + 64 + i * 64;
    d.setFloat32(e, px, true); d.setFloat32(e + 4, pz, true); d.setInt32(e + 8, lv, true); d.setInt32(e + 12, hp, true);
    d.setInt32(e + 16, fl, true); d.setInt32(e + 20, key, true); d.setInt32(e + 24, tk, true);
    for (let k = 0; k < 4; k++) d.setUint8(e + 28 + k, k < job.length ? job.charCodeAt(k) : 0);
    for (let k = 0; k < 32; k++) d.setUint8(e + 32 + k, k < nm.length ? nm.charCodeAt(k) : 0);
  });
  d.setInt32(P + 4, list.length, true);
  d.setInt32(P, ++seq, true);
}

// a live GFD meadow, past the countdown, with one other hero nearby
x.sp_zone(111, 0, 1);
frame(3); x.sp_pointer(320, 204); x.sp_button(0, 1); x.sp_button(0, 0); x.sp_lock(1); frame(240);
dv().setInt32(MB + 64, 1, true);
const hx = x.sp_hero_x(), hz = x.sp_hero_z();
const PEER = 4242;
peers([[PEER, hx, hz + 8, 41, 100, 4, 0, 'RDM', 'Zzzvvi']]);
frame(3);
ok(x.sp_svp_drawn() === 1, `the other hero is drawn (${x.sp_svp_drawn()})`);

// a Refresh in the kit (target 3 = ally), so a bar press makes a real cast request
[80, 100, 120, 150, 0, 0, 41].forEach((v, i) => ui(28 + i * 4, v));
cstr(U + 56, 'RDM', 8); cstr(U + 72, 'Hero', 24); bump(24);   // stat seq: the interface is live
const e0 = U + 1024;
[0, 0, 41, 1, 3, 0].forEach((v, j) => dv().setInt32(e0 + j * 4, v, true));
cstr(e0 + 24, 'Refresh', 40);
ui(4, 1); bump(0); frame(3);

// no Tab yet: nothing published, and a cast carries no target
ok(rxLog() === 0, `nothing on REFLUX before a selection (${rxLog()})`);

// Tab: the other hero joins the ring
const before = rxLog();
tap(9);
frame(2);
ok(rxLog() > before, `Tab publishes the selection on REFLUX (${before} -> ${rxLog()})`);
const [t0, k0, key0] = rxEnt(rxLog() - 1);
ok(t0 === 40 && k0 === 2, `the action is TARGET SET kind 2 = another hero (type ${t0}, kind ${k0})`);
ok(key0 === PEER, `it carries the hero's SVPEERS key (${key0})`);

// and the cast request the menu hands the host carries that same key (the host turns it into `cast refresh Zzzvvi`)
tap(49, [16]);   // Shift+1 = the first kit row (Refresh)
frame(2);
const head = uget(108) - 1;
const req = U + 128 + ((head & 7) * 16);
const rkind = dv().getInt32(req, true), rarg = dv().getInt32(req + 4, true), rkey = dv().getInt32(req + 8, true);
ok(rkind === 1 && rarg === 0, `the bar press made a kit request (kind ${rkind}, arg ${rarg})`);
ok(rkey === PEER, `the request targets the other hero by key (${rkey}), so the host sends cast refresh Zzzvvi`);

// the hero leaves: the selection is dropped and published as "nothing"
const beforeGone = rxLog();
peers([]);
frame(3);
const [t1, k1] = rxEnt(rxLog() - 1);
ok(rxLog() > beforeGone && t1 === 40 && k1 === 0, `a hero that leaves is published as no target (type ${t1}, kind ${k1})`);

// and a fresh cast falls back to the old behaviour (no name: self/auto target)
tap(49, [16]);
frame(2);
const head2 = uget(108) - 1;
const req2 = U + 128 + ((head2 & 7) * 16);
ok(dv().getInt32(req2 + 8, true) === 0, `with no selection the request key is 0 (${dv().getInt32(req2 + 8, true)})`);

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
