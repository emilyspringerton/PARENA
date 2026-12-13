// tests/shankpit_survival_ui_test.mjs -- SURVIVAL's MMO interface (stdlib/shankpit_survival/sv_ui.prn): the in-game FFXI-style menu, the
// action bars, the unit frames and the engage arc, all drawn by the wasm. Plays the page host's side of the table by hand, the way
// nk_host_svui.prn writes it from SVKIT / SVBAG / SVSHEET / SVSTAT.
//   node tests/shankpit_survival_ui_test.mjs <survival.wasm>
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
const pf = (p, k) => dv().getFloat32(x.sp_player_addr(p) + fields[k] * 4, true);
const pi = (p, k) => dv().getInt32(x.sp_player_addr(p) + fields[k] * 4, true);
const SV = 524288, MB = SV + 12288, T = x.sp_svm_tab(), U = x.sp_svu_tab();
const G = (k) => dv().getInt32(135168 + k * 4, true);
// a press only asks; the server's answer (GoblinFoxDragon svcast.go: SVCAST i, the instant/ability path) starts the hands
const serveI = (idx) => { const T = x.sp_svu_tab(), d = new DataView(x.memory.buffer), h = d.getInt32(T + 264, true), e = T + 272 + (h & 3) * 16;
  [3, idx, 0].forEach((v, j) => d.setInt32(e + j * 4, v, true)); d.setInt32(T + 264, h + 1, true); };
const tap = (code, mods = []) => { for (const m of mods) x.sp_key(m, 1); x.sp_key(code, 1); frame(1); x.sp_key(code, 0); for (const m of mods) x.sp_key(m, 0); frame(1); };
const cstr = (a, s, cap) => { const d = dv(); for (let k = 0; k < cap; k++) d.setUint8(a + k, k < s.length ? s.charCodeAt(k) : 0); };
const ui = (off, v) => dv().setInt32(U + off, v, true);
const uget = (off) => dv().getInt32(U + off, true);
const bump = (off) => ui(off, uget(off) + 1);
let seen = 0;
const reqs = () => { const out = []; const h = uget(108); for (; seen < h; seen++) { const e = U + 128 + (seen & 7) * 16; out.push([0, 4, 8, 12].map((o) => dv().getInt32(e + o, true))); } return out; };

// a GFD zone with the server's mobs (sv_srvmob.prn's table), one worm
x.sp_zone(111, 0, 1);
dv().setInt32(MB + 64, 1, true);
frame(3); x.sp_pointer(320, 204); x.sp_button(0, 1); x.sp_button(0, 0); x.sp_lock(1);
frame(160);                                               // past the start countdown (130 ticks)
const snap = () => {
  const d = dv(), e = T + 64;
  d.setFloat32(e, 30, true); d.setFloat32(e + 4, 0, true); d.setInt32(e + 8, 40, true); d.setInt32(e + 12, 50, true); d.setInt32(e + 20, 11, true);
  cstr(e + 32, 'worm', 32); d.setInt32(T + 4, 1, true); d.setInt32(T + 8, 1, true); d.setInt32(T, d.getInt32(T, true) + 1, true);
};
snap(); frame(3);
ok(G(700) === 0 && x.sp_menu_open() === 0, 'no frame from the server yet: no interface, no menu');
tap(77); ok(x.sp_menu_open() === 0, 'M does nothing before the server\'s first SVSTAT');

// the host's half: SVSTAT, SVKIT (2 abilities, 3 spells: Sleep not reached at Lv12), SVBAG, SVSHEET, the macros
const stat = (hp, hpmax, mp, mpmax, tp, combat) => {
  [hp, hpmax, mp, mpmax, tp, combat, 12].forEach((v, i) => ui(28 + i * 4, v));
  cstr(U + 56, 'WAR', 8); cstr(U + 64, '-', 8); cstr(U + 72, 'Hero', 24); bump(24);
};
const kit = [[0, 'Fire', 30, 1, 1, 0, 0], [1, 'Provoke', 0, 1, 1, 0, 0], [0, 'Sleep', 40, 20, 0, 0, 0], [1, 'Berserk', 0, 5, 1, 2, 2], [0, 'Blizzard', 35, 8, 1, 0, 0]];
kit.forEach(([k, n, mp, lvl, ready, tgt, rc], i) => {
  const e = U + 1024 + i * 64; [k, mp, lvl, ready, tgt, rc].forEach((v, j) => dv().setInt32(e + j * 4, v, true)); cstr(e + 24, n, 40);
});
ui(4, kit.length); bump(0);
[['Hi-Potion', 3, 1], ['Copper Ore', 2, 0]].forEach(([n, q, u], i) => { const e = U + 8192 + i * 48; ui(8192 + i * 48, q); ui(8192 + i * 48 + 4, u); cstr(e + 8, n, 40); });
ui(12, 2); bump(8);
['Hero  WAR Lv12', 'HP 80/100   MP 5/10   TP 0'].forEach((l, i) => cstr(U + 12800 + i * 64, l, 64)); ui(20, 2); bump(16);
['Attack', 'Stop', 'WeaponSk'].forEach((n, i) => cstr(U + 14336 + i * 32, n, 24)); ui(100, 3); bump(96);
stat(80, 100, 35, 50, 120, 0);
frame(2);
ok(x.svu_live_p() !== 0, 'SVSTAT in a GFD zone: the interface is live');

// the experience bar across the top edge (SVSTAT's xp / xpnext at +256 / +260): filled to the fraction, full at the cap
const px = (sx, sy) => { const a = x.sp_fb_addr() + (sy * 640 + sx) * 4, d = dv(); return [d.getUint8(a), d.getUint8(a + 1), d.getUint8(a + 2)]; };
const lilac = ([r, g, b]) => b > 200 && r > 150 && g < 180 && b > g + 40;
ui(256, 750); ui(260, 3000); frame(2);
ok(lilac(px(100, 1)) && lilac(px(150, 1)) && !lilac(px(170, 1)) && !lilac(px(600, 1)), `xp 750/3000: the top bar is a quarter full (${px(150, 1)} | ${px(170, 1)})`);
ok(x.svu_xp_frac() > 0.249 && x.svu_xp_frac() < 0.251, `svu-xp-frac ${x.svu_xp_frac()}`);
ui(256, 0); ui(260, 0); frame(2);
ok(lilac(px(630, 1)) && x.svu_xp_frac() === 1, 'at the level cap (needs 0) the bar is full');
ui(256, 0); ui(260, 3000); frame(2);
ok(!lilac(px(10, 1)) && x.svu_xp_frac() === 0, 'a fresh level: empty');

// the menu: M opens it (and asks the server for fresh lists), Down/Enter go into Magic, Enter casts the row
reqs();
tap(77);
ok(x.sp_menu_open() === 1, 'M opens the in-game menu');
let r = reqs();
ok(r.length === 1 && r[0][0] === 5, `opening it asks for svkit (${JSON.stringify(r)})`);
const hx = pf(0, 'x'), hz = pf(0, 'z');
x.sp_key(87, 1); frame(30); x.sp_key(87, 0); frame(2);
ok(Math.hypot(pf(0, 'x') - hx, pf(0, 'z') - hz) > 0.5, 'W with the menu up still walks the hero');
ok(G(702) === 0 && x.sp_menu_open() === 1, `and leaves the menu alone (row ${G(702)})`);
tap(83); tap(68); ok(G(702) === 0 && G(701) === 0, 'S and D do not move through or choose in the menu either');
tap(38); ok(G(702) === 7 && x.sp_menu_open() === 1, `Up wraps the cursor to Craft, the last row, without choosing it (row ${G(702)})`);
tap(38); ok(G(702) === 6, `Up again: System (row ${G(702)})`);
tap(13); ok(G(701) === 7, 'Enter: the SYSTEM page');
reqs(); tap(13); { const q = reqs(); ok(q.length === 1 && q[0][0] === 10 && q[0][1] === 0, `Enter on Debug logging asks the host to toggle it (${JSON.stringify(q)})`); }
tap(8); ok(G(701) === 0 && G(702) === 6, 'Backspace: back to the main menu, on System');
tap(40); tap(40); tap(40); ok(G(702) === 1, 'Down three times (past Craft, wrapping): Magic');
tap(13); ok(G(701) === 2, 'Enter: the MAGIC list');
ok(x.svu_row_n() === 2, `MAGIC lists only the spells the job casts at its level: Fire and Blizzard, not Sleep (Lv20) (${x.svu_row_n()} rows)`);
tap(40); ok(G(702) === 1, 'Down: Blizzard');
reqs(); tap(13); r = reqs();
ok(r.length === 1 && r[0][0] === 1 && r[0][1] === 4, `Enter on Blizzard asks the host to use kit entry 4 (${JSON.stringify(r)})`);
tap(8); ok(G(701) === 0 && G(702) === 1, 'Backspace: back to the main menu, on Magic');
tap(40); tap(13); ok(G(701) === 3, 'Abilities');
tap(66); ok(G(704) === 1, 'B: bind mode, waiting for a bar key');
reqs(); tap(51, [16]); r = reqs();   // Shift+3
ok(r.length === 1 && r[0][0] === 7 && r[0][1] === 2 * 65536 + 1 && r[0][3] === 2 * 16 + 3,
   `Shift+3 binds Provoke (kit 1) to bar 2 slot 3 (${JSON.stringify(r)})`);
ok(G(704) === 0 && pi(0, 'weapon') !== 2, 'and binding did not switch the weapon');
tap(8); tap(8); ok(x.sp_menu_open() === 0, 'Backspace twice closes it');

// the bars: 1-9 the job's macros (0 FISH), Shift = the job (abilities first), Ctrl = the macros after the ninth, Alt = usable items
const w0 = pi(0, 'weapon');
reqs(); tap(50); r = reqs();
ok(r.length === 1 && r[0][0] === 4 && r[0][1] === 1 && pi(0, 'weapon') === w0, `2 runs macro 2, not a gun (founder 2026-12-01) (${JSON.stringify(r)})`);
reqs(); tap(52); r = reqs();
ok(r.length === 0, `4 with only three macros: an empty slot, no gun (${JSON.stringify(r)})`);
reqs(); tap(49, [16]); r = reqs();
ok(r.length === 1 && r[0][0] === 1 && r[0][1] === 1, `Shift+1 = the first ability, Provoke (${JSON.stringify(r)})`);
ok(G(720) === 0, `the press alone draws nothing: the server has not said yet (sv_cast.prn: t ${G(720)})`);
serveI(r[0][1]); frame(1);
ok(G(720) > 0 && G(722) === 4, `a job ability plays the ability hands (sv_cast.prn: t ${G(720)}, school ${G(722)})`);
frame(40); ok(G(720) === 0, 'and it ends');
ok(pi(0, 'weapon') === w0, 'and does not switch weapons');
tap(51, [16]); r = reqs();
ok(r[0][0] === 1 && r[0][1] === 0, `Shift+3 = abilities, then spells: Fire (Sleep is Lv20, not reached) (${JSON.stringify(r)})`);
serveI(r[0][1]); frame(1);
ok(G(720) > 0 && G(722) === 1 && (G(723) >>> 0) === ((0xff000000 | 60 << 16 | 120 << 8 | 255) >>> 0), `Fire on an enemy: black magic, fire-red sparks (school ${G(722)}, colour ${G(723).toString(16)})`);
ok(x.sp_third_person() === 0, 'the cast shows the two-hand first-person view');
frame(70); ok(G(720) === 0, 'and the cast ends');
tap(50, [17]); r = reqs();
ok(r.length === 0, `Ctrl+2 would be macro 11: with three macros, nothing (${JSON.stringify(r)})`);
tap(49, [18]); r = reqs();
ok(r.length === 1 && r[0][0] === 3 && r[0][1] === 0, `Alt+1 uses the first usable item, the Hi-Potion (${JSON.stringify(r)})`);
// a bind beats the default: the host wrote bar 1 slot 4 = the Hi-Potion
ui(16384 + 4 * 3, 3 * 65536 + 0); bump(104);
tap(52); r = reqs();
ok(r.length === 1 && r[0][0] === 3 && pi(0, 'weapon') === w0, `a bind on 4 uses the Hi-Potion (${JSON.stringify(r)})`);

// recasts: Berserk came with 2 s; it counts down here
bump(0); frame(2);
ok(G(707) === uget(0), 'the kit\'s recasts were (re)loaded');
const cd0 = dv().getInt32(U + 7168 + 3 * 4, true);
frame(60);
const cd1 = dv().getInt32(U + 7168 + 3 * 4, true);
ok(cd0 > 0 && cd1 < cd0 && cd1 > 0, `Berserk's recast counts down (${cd0} -> ${cd1} ticks)`);
frame(80);
ok(x.svu_kit_ready_p(3) !== 0, 'and is ready after 2 s');
ok(x.svu_kit_ready_p(2) === 0, 'Sleep (Lv20 at Lv12, 40 MP at 35) is not');

// the frames and the engage arc
stat(80, 100, 35, 50, 120, 1); frame(2);
ok(uget(48) === 1, 'SVSTAT combat 1: the player frame shows COMBAT');
const fb = () => new Uint8Array(x.memory.buffer, 1048576, 640 * 360 * 4);
const whites = () => { const b = fb(); let n = 0; for (let i = 0; i < b.length; i += 4) if (b[i] >= 250 && b[i + 1] >= 250 && b[i + 2] >= 250) n++; return n; };
for (let i = 0; i < 12; i++) { x.sp_zoom(-1); frame(2); }
frame(60);
const before = whites();
// SVTGT: the worm is the server's target -> the arc
const d = dv(); d.setInt32(T + 964, 11, true); d.setFloat32(T + 968, 30, true); d.setInt32(T + 972, 1, true); d.setInt32(T + 960, d.getInt32(T + 960, true) + 1, true);
frame(3);
const during = whites();
ok(during > before + 20, `engaging draws the curved white engage line (${before} -> ${during} white pixels)`);
d.setInt32(T + 964, 0, true); d.setInt32(T + 960, d.getInt32(T + 960, true) + 1, true); frame(3);
ok(whites() < during - 20, 'and it goes when the fight does');

// a click on a bar slot (third person) is its key
reqs(); x.sp_click(206 + 5, 312 + 5); frame(2); r = reqs();
ok(r.length === 1 && r[0][0] === 1 && r[0][1] === 1, `clicking bar 2 slot 1 = Provoke (${JSON.stringify(r)})`);
x.sp_click(180, 340); frame(2);
ok(x.sp_menu_open() === 1, 'the in-game MENU button opens the menu');


// ---- the GEAR page (founder 2026-11-30: "add gear to the GFD gui survival menu") and click to move with the menu up ------------------
{
  const gear = [[0, 'main', 'Bronze Sword', 5, 1, 0], [0, 'head', '', 0, 1, 1], [1, 'ring-r', 'Copper Ring', 3, 1, 0], [1, 'main', 'Oak Staff', 9, 0, 0]];
  gear.forEach(([k, slot, name, n, okk, empty], i) => {
    const e = U + 20480 + i * 64; [k, n, okk, empty].forEach((v, j) => dv().setInt32(e + j * 4, v, true)); cstr(e + 16, slot, 8); cstr(e + 24, name, 40);
  });
  ui(120, gear.length); bump(116);
  if (x.sp_menu_open() === 0) tap(77);
  while (G(701) !== 0) { tap(8); if (x.sp_menu_open() === 0) tap(77); }
  while (G(702) !== 5) tap(40);
  tap(13);
  ok(G(701) === 6 && x.svu_row_n() === 4, `Gear opens the GEAR page: ${x.svu_row_n()} rows`);
  reqs(); tap(13); let q = reqs();
  ok(q.length === 1 && q[0][0] === 9 && q[0][1] === 0, `Enter on the worn sword asks the host to take it off (${JSON.stringify(q)})`);
  tap(40); reqs(); tap(13);
  ok(reqs().length === 0, 'an empty slot does nothing');
  tap(40); reqs(); tap(13); q = reqs();
  ok(q.length === 1 && q[0][0] === 9 && q[0][1] === 2, `the ring in the bag: wear it (${JSON.stringify(q)})`);
  tap(40); reqs(); tap(13);
  ok(reqs().length === 0, 'a staff this job cannot wear: nothing sent');
  // click to move with the menu open: a tap below the menu, in its column, walks the hero
  for (let i = 0; i < 12; i++) { x.sp_zoom(-1); frame(2); }
  ok(x.sp_menu_open() === 1, 'the menu is still up');
  const mx0 = pf(0, 'x'), mz0 = pf(0, 'z');
  x.sp_click(560, 300); frame(60);
  ok(Math.hypot(pf(0, 'x') - mx0, pf(0, 'z') - mz0) > 3, `a tap beside the menu walks the hero with the menu open (${Math.hypot(pf(0, 'x') - mx0, pf(0, 'z') - mz0).toFixed(1)} units)`);
  ok(x.sp_menu_open() === 1, 'and the menu stays open');
}
// Enter opens the menu as well as M (founder 2026-11-30), and that press is not also a choice
{
  if (x.sp_menu_open() === 1) tap(77);
  ok(x.sp_menu_open() === 0, 'M closes the menu');
  reqs(); tap(13);
  ok(x.sp_menu_open() === 1 && G(701) === 0, `Enter opens it, on the main menu (screen ${G(701)})`);
  const q = reqs(); ok(q.length === 1 && q[0][0] === 5, `and only asks for fresh lists (${JSON.stringify(q)})`);
  tap(13); ok(G(701) !== 0, 'the next Enter chooses the row');
  tap(8); tap(77);
}
// Escape closes the menu (founder 2026-12-06: "when escape is hit the menu closes"), from any page, without using the row
{
  if (x.sp_menu_open() === 0) tap(77);
  while (G(701) !== 0) { tap(8); if (x.sp_menu_open() === 0) tap(77); }
  while (G(702) !== 1) tap(40);
  tap(13);
  ok(G(701) === 2 && x.sp_menu_open() === 1, 'the MAGIC page is up');
  reqs(); tap(27);
  const q = reqs();
  ok(x.sp_menu_open() === 0, 'Escape closes the menu from a page');
  ok(q.length === 0, `and does not cast the selected row (${JSON.stringify(q)})`);
  tap(13); ok(x.sp_menu_open() === 1 && G(701) === 0, 'Enter opens it again: the close leaves no key stuck');
  tap(27); ok(x.sp_menu_open() === 0, 'Escape closes it from the main menu too');
  tap(77); while (G(702) !== 1) tap(40); tap(13); tap(66);
  ok(G(704) === 1, 'B waits for a bar key');
  tap(27);
  ok(x.sp_menu_open() === 0 && G(704) === 0, 'Escape with a bind waiting closes the menu and drops the bind');
}
console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
