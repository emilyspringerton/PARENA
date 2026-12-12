// tests/shankpit_survival_craft_test.mjs -- the crafting window (stdlib/shankpit_survival/sv_craft.prn): K opens the
// list the server priced, the arrows move a cursor that is stable across snapshots, Enter asks for the selected
// recipe by (row, snapshot sequence), and a snapshot that shrinks or empties clamps it.
// Plays the page host's side of the table by hand, the way nk_host_svui.prn writes it from SVCRAFT.
//   node tests/shankpit_survival_craft_test.mjs <survival.wasm>
import fs from 'node:fs';
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };
const { instance } = await WebAssembly.instantiate(fs.readFileSync(process.argv[2]), {});
const x = instance.exports; x.sp_init();
let now = 1000;
const dv = () => new DataView(x.memory.buffer);
const frame = (n = 1) => { for (let i = 0; i < n; i++) { now += 16; x.sp_frame(now); } };
const tap = (code) => { x.sp_key(code, 1); frame(1); x.sp_key(code, 0); frame(1); };
const SV = 524288, MB = SV + 12288, A = x.sp_svcr_tab();
const U = x.sp_svu_tab();
const cstr = (a, s, cap) => { const d = dv(); for (let k = 0; k < cap; k++) d.setUint8(a + k, k < s.length ? s.charCodeAt(k) : 0); };
let seen = 0;
const reqs = () => { const out = []; const head = dv().getInt32(U + 108, true); for (; seen < head; seen++) { const e = U + 128 + (seen & 7) * 16; const d = dv(); out.push([0, 4, 8, 12].map((o) => d.getInt32(e + o, true))); } return out; };
const lastReq = () => { const r = reqs(); return r.length ? r[r.length - 1] : null; };

// ---- the table's own shape ---------------------------------------------------------------------------------
ok(A === SV + 114688, `the craft table sits at sv-base + 114688 (${A})`);
ok(x.sp_svcr_max() === 64, `it holds 64 rows (${x.sp_svcr_max()})`);
ok(x.sp_svcr_stride() === 192, `each row is 192 bytes (${x.sp_svcr_stride()})`);

let seq = 0;
// [id, max, guild, elem, kind, flags, name, reagents, stats] -- exactly the host's write order
function rows(list) {
  const d = dv();
  list.forEach(([id, max, guild, elem, kind, flags, name, reagents, stats], i) => {
    const e = A + 64 + i * 192;
    cstr(e, id, 32);
    d.setInt32(e + 32, max, true);
    d.setUint8(e + 36, guild); d.setUint8(e + 37, elem); d.setUint8(e + 38, kind); d.setUint8(e + 39, flags);
    cstr(e + 40, name, 32);
    cstr(e + 72, reagents, 72);
    cstr(e + 144, stats, 48);
  });
  d.setInt32(A + 4, list.length, true);
  d.setInt32(A + 8, 111, true);
  d.setInt32(A + 12, Math.max(list.length, 0), true);
  d.setInt32(A, ++seq, true);          // the sequence LAST, like the host
}

// ---- a live GFD zone ---------------------------------------------------------------------------------------
x.sp_zone(111, 0, 1);
frame(3); x.sp_pointer(320, 204); x.sp_button(0, 1); x.sp_button(0, 0); x.sp_lock(1); frame(240);   // past the countdown
ok(x.sp_svcr_open() === 0, 'the window starts closed');
tap(75);
ok(x.sp_svcr_open() === 0, 'K does nothing before the server connection is up');

dv().setInt32(MB + 64, 1, true); frame(5);
dv().setInt32(U + 24, 1, true); frame(2);   // SVSTAT's sequence: the menu is live (svu-live?)
rows([
  ['copper-ingot', 4, 1, 0, 0, 0, 'Copper Ingot', 'Fire Crystal x1\nCopper Ore x2', 'DEF+1'],
  ['bronze-ingot', 2, 1, 0, 0, 0, 'Bronze Ingot', 'Fire Crystal x1\nCopper Ore x3', 'DEF+2'],
]);
frame(2);
ok(x.sp_svcr_n() === 2, `the table reads both rows (${x.sp_svcr_n()})`);

// ---- opan: K sends "svcraft open", and the first tick applies the snapshot ------------------------------
tap(75);
ok(x.sp_svcr_open() === 1, 'K opens the crafting window');
let r = lastReq();
ok(r !== null && r[0] === 13 && r[1] === 1, `opening asks the host for a snapshot (kind 13 arg 1), got ${JSON.stringify(r)}`);
frame(2);
ok(x.sp_svcr_sel() === 0 && x.sp_svcr_top() === 0, 'the cursor starts on the first row');
ok(x.sp_svcr_seq() === seq, `the window applied the snapshot (${x.sp_svcr_seq()} vs ${seq})`);

// ---- moving: Down / Up, wrapping ---------------------------------------------------------------------------
tap(40);
ok(x.sp_svcr_sel() === 1, `Down moves the cursor (${x.sp_svcr_sel()})`);
tap(40);
ok(x.sp_svcr_sel() === 0, `Down past the last row wraps (${x.sp_svcr_sel()})`);
tap(38);
ok(x.sp_svcr_sel() === 1, `Up wraps the other way (${x.sp_svcr_sel()})`);

// ---- Enter: a row index and the snapshot it was read from --------------------------------------------------
tap(13);
r = lastReq();
ok(r !== null && r[0] === 12, `Enter sends a craft request (kind 12), got ${JSON.stringify(r)}`);
ok(r !== null && r[1] === 1, `the request carries the selected row (${r && r[1]})`);
ok(r !== null && r[3] === x.sp_svcr_seq(), `the request carries the snapshot sequence (${r && r[3]})`);
ok(x.sp_svcr_open() === 1, 'Enter does not close the window');

// a quiet server is not a stale one: SVCRAFT only arrives when the list changes, so Enter must still craft long after the
// last snapshot (until 2026-12-12 it gave up after 120 ticks, so the window never crafted once you had looked at it for 2 s)
frame(600);
ok(x.sp_svcr_wait() > 120, `ten seconds with no new snapshot (${x.sp_svcr_wait()} ticks)`);
tap(13);
r = lastReq();
ok(r !== null && r[0] === 12 && r[1] === 1 && r[3] === x.sp_svcr_seq(), `Enter still crafts the selected row off the quiet snapshot, got ${JSON.stringify(r)}`);

// ---- the cursor follows the recipe, not the index ----------------------------------------------------------
// bronze-ingot was row 1; the new snapshot lists it last, so the cursor must move with it
rows([
  ['alpha-ingot', 1, 1, 0, 0, 0, 'Alpha Ingot', 'Fire Crystal x1', ''],
  ['gamma-ingot', 3, 1, 0, 0, 0, 'Gamma Ingot', 'Fire Crystal x1', ''],
  ['bronze-ingot', 2, 1, 0, 0, 0, 'Bronze Ingot', 'Fire Crystal x1\nCopper Ore x3', 'DEF+2'],
]);
frame(2);
ok(x.sp_svcr_sel() === 2, `a new snapshot keeps the cursor on the same recipe (sel ${x.sp_svcr_sel()})`);

// bronze-ingot moves to row 0: the cursor follows it there
rows([
  ['bronze-ingot', 2, 1, 0, 0, 0, 'Bronze Ingot', 'Fire Crystal x1\nCopper Ore x3', 'DEF+2'],
  ['gamma-ingot', 3, 1, 0, 0, 0, 'Gamma Ingot', 'Fire Crystal x1', ''],
]);
frame(2);
ok(x.sp_svcr_sel() === 0, `the cursor follows the recipe to its new row (${x.sp_svcr_sel()})`);

// the selected recipe disappears: the cursor clamps to a real row and the scroll stays in range
tap(40);
ok(x.sp_svcr_sel() === 1, 'select the last row');
rows([['gamma-ingot', 3, 1, 0, 0, 0, 'Gamma Ingot', 'Fire Crystal x1', '']]);
frame(2);
ok(x.sp_svcr_sel() === 0, `a vanished recipe clamps the cursor (${x.sp_svcr_sel()})`);
ok(x.sp_svcr_top() === 0, `the scroll clamps too (${x.sp_svcr_top()})`);

// ---- scrolling a long list ---------------------------------------------------------------------------------
const many = [];
for (let i = 0; i < 12; i++) many.push([`scroll-ingot-${i}`, i + 1, 1, 0, 0, 0, `Scroll Ingot ${i}`, 'Fire Crystal x1', '']);
rows(many);
frame(2);
ok(x.sp_svcr_sel() === 0 && x.sp_svcr_top() === 0, 'a long list starts at the top');
for (let i = 0; i < 11; i++) tap(40);
ok(x.sp_svcr_sel() === 11, `the cursor reaches the last row (${x.sp_svcr_sel()})`);
ok(x.sp_svcr_top() === 6, `the viewport (6 rows) scrolls to keep it visible (top ${x.sp_svcr_top()})`);
for (let i = 0; i < 11; i++) tap(38);
ok(x.sp_svcr_sel() === 0 && x.sp_svcr_top() === 0, `Up walks back to the top (sel ${x.sp_svcr_sel()}, top ${x.sp_svcr_top()})`);

// ---- empty: nothing affordable ------------------------------------------------------------------------------
rows([]);
frame(2);
ok(x.sp_svcr_n() === 0, 'an empty snapshot has no rows');
ok(x.sp_svcr_sel() === 0 && x.sp_svcr_top() === 0, 'the cursor resets');
tap(13);
r = lastReq();
ok(r === null || r[0] !== 12, 'Enter on an empty list sends no craft request');
const waitBefore = x.sp_svcr_wait();
frame(140);
ok(x.sp_svcr_wait() > 120, `an idle window counts the ticks it has waited (${waitBefore} -> ${x.sp_svcr_wait()})`);
rows([['copper-ingot', 4, 1, 0, 0, 0, 'Copper Ingot', 'Fire Crystal x1', '']]);
frame(1);
ok(x.sp_svcr_wait() === 0, 'a fresh snapshot resets the wait');

// ---- closing -------------------------------------------------------------------------------------------------
tap(75);
ok(x.sp_svcr_open() === 0, 'K closes the window');
r = lastReq();
ok(r !== null && r[0] === 13 && r[1] === 0, `closing tells the host (kind 13 arg 0), got ${JSON.stringify(r)}`);

// the menu and the crafting window never share the screen: M does not open the menu behind it
tap(75);
ok(x.sp_svcr_open() === 1, 'reopened');
tap(77);
ok(x.sp_menu_open() === 0, 'M does not open the menu while the crafting window is up');
tap(27);
ok(x.sp_svcr_open() === 0, 'Escape closes the crafting window');

// ---- the main menu's CRAFT row: the way a hero finds the window without knowing K ----------------------------
tap(77);
ok(x.sp_menu_open() === 1, 'M opens the FFXI menu');
tap(38);                                      // Up from Status wraps to the last row, which is CRAFT (8 rows)
tap(13);
ok(x.sp_svcr_open() === 1, 'Enter on the menu\'s CRAFT row opens the crafting window');
ok(x.sp_menu_open() === 0, 'and the menu does not stay behind it');
const openReqs = reqs();
ok(openReqs.some((q) => q[0] === 13 && q[1] === 1), 'it asks the host for a snapshot like K does (kind 13 arg 1)');
ok(!openReqs.some((q) => q[0] === 12), 'the Enter that opened the window is not also Enter-craft');
ok(x.sp_svcr_sel() === 0, `the cursor starts at the top (${x.sp_svcr_sel()})`);
tap(13);
r = lastReq();
ok(r !== null && r[0] === 12, 'the next Enter does craft, as it should');
tap(75);
ok(x.sp_svcr_open() === 0, 'K still closes it after the menu opened it');

// the connection gone: the window goes with it
tap(75);
dv().setInt32(MB + 64, 0, true);
frame(3);
ok(x.sp_svcr_open() === 0, 'losing the server connection closes the window');

// ---- layout: on screen, and clear of the page's chat pane (founder 2026-12-12: "move it to the right so its not under
// the chat log"). netkit.css #sv-chat covers at most x 0..275, y 122..252 of the 640x360 canvas; the minimap is x 410..490,
// y 4..84; the casting/travel panels are x 214..426 at the bottom centre; the weapon panel starts at y 308.
{
  const px = x.sp_svcr_px(), pw = x.sp_svcr_pw(), py = x.sp_svcr_py(), ph = x.sp_svcr_ph();
  const tx = x.sp_svcr_tx(), tw = x.sp_svcr_tw(), ty = x.sp_svcr_ty(), th = x.sp_svcr_th();
  ok(px >= 427 && px + pw <= 640, `the column is right of the chat pane and the casting panel, and on screen (x ${px}..${px + pw})`);
  ok(py >= 85 && py + ph <= ty && ty + th <= 307, `window under the minimap, details under it, above the weapon panel at y 308 (y ${py}..${py + ph}, ${ty}..${ty + th})`);
  ok(tx === px && tw === pw, `the detail box shares the column (x ${tx}..${tx + tw})`);
  ok(tw >= 28 * 7 + 10, `a 28-character server line (svCraftLineChars) fits (${tw} >= ${28 * 7 + 10})`);
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
