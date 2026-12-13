// tests/shankpit_survival_refresh_test.mjs -- Refresh's unique cast animation (1P + 3P), landing effect, and low-key synth sound
// (stdlib/shankpit_survival/sv_cast.prn, sv_spellfx.prn).
//   node tests/shankpit_survival_refresh_test.mjs <survival.wasm>
import fs from 'node:fs';
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };
const { instance } = await WebAssembly.instantiate(fs.readFileSync(process.argv[2]), {});
const x = instance.exports; x.sp_init(); x.sp_t_poke(663, 1);   // regular scheme (V) so 1P starts here; zoomed out below for 3P
let now = 1000;
const dv = () => new DataView(x.memory.buffer);
const frame = (n = 1) => { for (let i = 0; i < n; i++) { now += 16; x.sp_frame(now); } };
// the atmosphere (sv_sky.prn) grades the whole picture, so pin what the page would tell it: a clear noon. The cast's own
// colours are what this test asserts; the sky is not.
const AB = 656640;
const pin = (o, v) => dv().setInt32(AB + o, v, true);
pin(16, (Math.floor(Date.now() / 1000 / 1440) * 1440) + 720);   // the clock: 12:00
pin(4, 0); pin(0, 1);                                          // the weather: Clear (the snapshot counter last)
const G = (k) => dv().getInt32(135168 + k * 4, true);
// a press only asks; the server's answer (GoblinFoxDragon svcast.go: SVCAST i, the instant/ability path) starts the hands
const serveI = (idx) => { const T = x.sp_svu_tab(), d = new DataView(x.memory.buffer), h = d.getInt32(T + 264, true), e = T + 272 + (h & 3) * 16;
  [3, idx, 0].forEach((v, j) => d.setInt32(e + j * 4, v, true)); d.setInt32(T + 264, h + 1, true); };
const U = x.sp_svu_tab(), MB = 524288 + 12288;
const ui = (off, v) => dv().setInt32(U + off, v, true);
const uget = (off) => dv().getInt32(U + off, true);
const bump = (off) => ui(off, uget(off) + 1);
const cstr = (a, s, cap) => { const d = dv(); for (let k = 0; k < cap; k++) d.setUint8(a + k, k < s.length ? s.charCodeAt(k) : 0); };
const tap = (code, mods = []) => { for (const m of mods) x.sp_key(m, 1); x.sp_key(code, 1); frame(1); x.sp_key(code, 0); for (const m of mods) x.sp_key(m, 0); frame(1); };
const abgr = (r, g, b) => (0xff000000 | (b << 16) | (g << 8) | r) >>> 0;
const fbCount = (c) => {
  const fb = new Uint32Array(x.memory.buffer, x.sp_fb_addr(), 640 * 360);
  let n = 0; for (let i = 0; i < fb.length; i++) if (fb[i] === c) n++; return n;
};
const readSfx = () => {
  const n = x.sp_sfx_frames(), a = x.sp_sfx_addr();
  const f = new Float32Array(x.memory.buffer, a, n * 2);
  let peak = 0, sumSq = 0, zc = 0, prev = 0;
  for (let i = 0; i < n; i++) {
    const l = f[i * 2], r = f[i * 2 + 1];
    if (!Number.isFinite(l) || !Number.isFinite(r) || Math.abs(l - r) > 1e-5) return { ok: false, n };
    const abs = Math.abs(l); if (abs > peak) peak = abs; sumSq += l * l;
    if (i > 0 && ((prev < 0 && l >= 0) || (prev >= 0 && l < 0))) zc++;
    prev = l;
  }
  const rms = Math.sqrt(sumSq / Math.max(1, n));
  const hz = (zc / 2) / (n / x.sp_sfx_rate());
  return { ok: true, n, peak, rms, hz, samples: Float32Array.from(f) };
};

// Live GFD zone with RDM Lv41 carrying Refresh and Protect
x.sp_zone(111, 0, 1); dv().setInt32(MB + 64, 1, true);
frame(3); x.sp_pointer(320, 204); x.sp_button(0, 1); x.sp_button(0, 0); x.sp_lock(1);
frame(160);
[80, 100, 120, 150, 0, 0, 41].forEach((v, i) => ui(28 + i * 4, v));
cstr(U + 56, 'RDM', 8); cstr(U + 64, 'WHM', 8); cstr(U + 72, 'Hero', 24); bump(24);
const kit = [
  [0, 'Refresh', 50, 41, 1, 3, 0],
  [0, 'Protect', 60, 7, 1, 3, 0],
];
kit.forEach(([k, n, mp, lvl, ready, tgt, rc], i) => {
  const e = U + 1024 + i * 64;
  [k, mp, lvl, ready, tgt, rc].forEach((v, j) => dv().setInt32(e + j * 4, v, true));
  cstr(e + 24, n, 40);
});
ui(4, kit.length); bump(0); frame(3);

const CYAN = abgr(80, 185, 255);
const DEEP = abgr(45, 95, 215);
const ICE = abgr(210, 245, 255);
const CREAM = abgr(255, 246, 210);
const AMBER = abgr(232, 190, 112);

// ---- 1. Protect baseline: generic white magic -----------------------------------------------------------------------
const seq0 = x.sp_sfx_seq();
tap(50, [16]); serveI(1); frame(1);   // Shift+2 = Protect
ok(G(720) > 0 && G(722) === 2 && G(748) === 0, `Protect uses generic white magic (school ${G(722)}, fx ${G(748)})`);
ok(G(764) === 10, `Protect queues buff landing kind 10 (${G(764)})`);
ok(x.sp_sfx_seq() === seq0 + 1, 'Protect cast start triggers a sound');
const proStartSfx = readSfx();
ok(proStartSfx.ok && proStartSfx.n === Math.floor(900 * 22.05) && proStartSfx.hz > 600,
  `Protect start sound is white magic chime (${proStartSfx.n} frames, ~${proStartSfx.hz.toFixed(0)} Hz)`);
frame(72);       // finish Protect cast -> lands buff effect
const proLandSfx = readSfx();
ok(G(720) === 0 && x.sp_sfx_seq() === seq0 + 2 && proLandSfx.n === Math.floor(800 * 22.05),
  `Protect lands with generic buff sound (${proLandSfx.n} frames)`);
frame(60);

// ---- 2. Refresh in first person: unique palette, animation, and low-key sound ---------------------------------------
const seq1 = x.sp_sfx_seq();
tap(49, [16]); serveI(0); frame(1);   // Shift+1 = Refresh
ok(G(720) > 0 && G(722) === 2 && G(748) === 1, `Refresh uses white magic school with Refresh fx=1 (school ${G(722)}, fx ${G(748)})`);
ok((G(723) >>> 0) === CYAN, `Refresh colour is mana-cyan (${(G(723) >>> 0).toString(16)})`);
ok(G(764) === 15, `Refresh queues fxk-refresh=15 (${G(764)})`);
ok(x.sp_sfx_seq() === seq1 + 1, 'Refresh cast start triggers its sound');

const refStartSfx = readSfx();
ok(refStartSfx.ok && refStartSfx.n === Math.floor(620 * 22.05),
  `Refresh start sound is 620 ms stereo (${refStartSfx.n} frames)`);
ok(refStartSfx.peak > 0.05 && refStartSfx.peak < 0.30 && refStartSfx.rms < 0.12,
  `Refresh start sound is low-key (peak ${refStartSfx.peak.toFixed(3)}, rms ${refStartSfx.rms.toFixed(3)})`);
ok(refStartSfx.hz > 150 && refStartSfx.hz < 500 && refStartSfx.hz < proStartSfx.hz * 0.7,
  `Refresh start sound sits in a calm lower register than white chime (${refStartSfx.hz.toFixed(0)} vs ${proStartSfx.hz.toFixed(0)} Hz)`);

// sample 1P animation mid-cast and near release
const baseCream1p = fbCount(CREAM), baseAmber1p = fbCount(AMBER);
let seen1p = 0, extraCream1p = 0;
for (let k = 0; k < 20; k++) {
  frame(3);
  const c = fbCount(CYAN), d = fbCount(DEEP), i = fbCount(ICE);
  if (c > 0 && d > 0 && i > 0) seen1p++;
  if (fbCount(CREAM) > baseCream1p || fbCount(AMBER) > baseAmber1p) extraCream1p++;
}
ok(seen1p >= 12, `1P Refresh cast draws mana-cyan + sapphire + ice-cyan prism/helices (${seen1p}/20 frames)`);
ok(extraCream1p === 0, `1P Refresh does not draw extra white magic cream/amber (${extraCream1p}/20)`);

// finish Refresh cast -> unique low-key settle sound
while (G(720) > 0) frame(1);
frame(2);
ok(x.sp_sfx_seq() === seq1 + 2, 'Refresh landing triggers its settle sound');
const refLandSfx = readSfx();
ok(refLandSfx.ok && refLandSfx.n === Math.floor(750 * 22.05),
  `Refresh settle sound is 750 ms stereo (${refLandSfx.n} frames)`);
ok(refLandSfx.peak > 0.05 && refLandSfx.peak < 0.30 && refLandSfx.hz < proLandSfx.hz,
  `Refresh settle sound is lower and softer than generic buff chime (${refLandSfx.hz.toFixed(0)} vs ${proLandSfx.hz.toFixed(0)} Hz, peak ${refLandSfx.peak.toFixed(3)})`);
frame(70);

// ---- 3. Refresh in third person: stays 3P, draws the full mana-weave + crown, and landing aura ----------------------
for (let i = 0; i < 4; i++) { x.sp_zoom(-1); frame(30); } frame(60);
ok(x.sp_third_person() === 1, 'zoomed out to third person');
const baseCyan3 = fbCount(CYAN), baseDeep3 = fbCount(DEEP), baseIce3 = fbCount(ICE);
tap(49, [16]); serveI(0); frame(1);   // Shift+1 = Refresh in 3P
ok(x.sp_third_person() === 1 && G(748) === 1, 'Refresh in third person stays in third person');
let seen3p = 0;
for (let k = 0; k < 20; k++) {
  frame(3);
  if (fbCount(CYAN) > baseCyan3 + 10 && fbCount(DEEP) > baseDeep3 + 10 && fbCount(ICE) > baseIce3 + 5) seen3p++;
}
ok(seen3p >= 12, `3P Refresh draws ground diamond rune, dual mana helices, and crown (${seen3p}/20 frames)`);
while (G(720) > 0) frame(1);
frame(4);
ok(fbCount(DEEP) > baseDeep3 + 5 && fbCount(ICE) > baseIce3 + 2,
  `3P Refresh landing aura draws sapphire/ice-cyan spirals (${fbCount(DEEP) - baseDeep3} deep, ${fbCount(ICE) - baseIce3} ice px)`);

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
