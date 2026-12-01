// tests/shankpit_survival_buffs_test.mjs -- the buff bar (stdlib/shankpit_survival/sv_buffs.prn): the hero's buffs and debuffs at the top
// right, WoW style, from GoblinFoxDragon's SVBUFFS (written into the table here the way nk_host_svui.prn svu-apply-buffs! writes it).
//   node tests/shankpit_survival_buffs_test.mjs <survival.wasm> [shots-dir]
import fs from 'node:fs';
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };
const { instance } = await WebAssembly.instantiate(fs.readFileSync(process.argv[2]), {});
const shots = process.argv[3];
const x = instance.exports; x.sp_init(); x.sp_t_poke(663, 1);   // the regular scheme (V): these checks are framed for first person; the top-down default is the camera test's
let now = 1000;
const dv = () => new DataView(x.memory.buffer);
const frame = (n = 1) => { for (let i = 0; i < n; i++) { now += 16; x.sp_frame(now); } };
const U = x.sp_svu_tab(), MB = 524288 + 12288;
const ui = (off, v) => dv().setInt32(U + off, v, true);
const uget = (off) => dv().getInt32(U + off, true);
const bump = (off) => ui(off, uget(off) + 1);
const cstr = (a, s, cap) => { const d = dv(); for (let k = 0; k < cap; k++) d.setUint8(a + k, k < s.length ? s.charCodeAt(k) : 0); };
const px = (sx, sy) => { const a = x.sp_fb_addr() + (sy * 640 + sx) * 4, d = dv(); return [d.getUint8(a), d.getUint8(a + 1), d.getUint8(a + 2)]; };
const near = (p, c, t = 40) => p.every((v, k) => Math.abs(v - c[k]) <= t);
const shot = (name) => {
  if (!shots) return;
  const fb = new Uint8Array(x.memory.buffer, x.sp_fb_addr(), 640 * 360 * 4), out = Buffer.alloc(640 * 360 * 3);
  for (let i = 0; i < 640 * 360; i++) { out[i * 3] = fb[i * 4]; out[i * 3 + 1] = fb[i * 4 + 1]; out[i * 3 + 2] = fb[i * 4 + 2]; }
  fs.writeFileSync(`${shots}/${name}.ppm`, Buffer.concat([Buffer.from('P6\n640 360\n255\n'), out]));
};
// the host's svu-apply-buffs!: "cat,kind,secs,potency,name" entries
const buffs = (list) => {
  list.forEach(([cat, kind, secs, pot, name], i) => { const e = 23568 + i * 28; ui(e, cat); ui(e + 4, kind); ui(e + 8, secs); ui(e + 12, pot); cstr(U + e + 16, name, 12); });
  ui(23556, list.length); bump(23552);
};

// a live GFD zone with the interface up (SVSTAT)
x.sp_zone(111, 0, 1); dv().setInt32(MB + 64, 1, true);
frame(3); x.sp_pointer(320, 204); x.sp_button(0, 1); x.sp_button(0, 0); x.sp_lock(1);
frame(160);
[80, 100, 90, 120, 0, 0, 50].forEach((v, i) => ui(28 + i * 4, v)); cstr(U + 56, 'BRD', 8); cstr(U + 64, '-', 8); cstr(U + 72, 'Hero', 24); bump(24);
frame(3);
const HASTE = [236, 150, 60], ATK = [220, 80, 70], PSN = [96, 170, 60], PRO = [150, 170, 190];
// icon k of a row anchored top right (6 in from the edge, 7 down; 28 apart, growing left): its fill at (x + 12, y + 18)
const iconAt = (k, row) => [640 - 6 - 24 - k * 28 + 12, 7 + row * 40 + 18];
ok(!near(px(...iconAt(0, 0)), HASTE), 'no effects: no icons');

// a bard song's Haste (3 min), Attack Up, Protect with no end, and Poison (20 s)
buffs([[2, 1, 20, 3, 'Poison'], [1, 10, 180, 10, 'Haste'], [1, 13, -1, 12, 'Protect'], [1, 15, 172, 8, 'Attack Up']]);
frame(2); shot('buffs');
ok(near(px(...iconAt(0, 0)), HASTE), `the first buff (Haste) is the top-right icon (${px(...iconAt(0, 0))})`);
ok(near(px(...iconAt(1, 0)), PRO, 0) && near(px(...iconAt(2, 0)), ATK, 0), 'the next buffs grow leftward: Protect, Attack Up');
ok(near(px(...iconAt(0, 1)), PSN), `the debuff (Poison) is on its own row below (${px(...iconAt(0, 1))})`);
ok(x.sp_svb_left_ms(1) > 179000 && x.sp_svb_left_ms(1) <= 180000 && x.sp_svb_left_ms(2) === -1, `Haste has ~3 min left (${x.sp_svb_left_ms(1)} ms); Protect has no end`);
// the timer under an icon: some light text pixels below Haste's box
const textUnder = (k, row) => { let n = 0; const [cx, cy] = iconAt(k, row); for (let yy = cy + 8; yy < cy + 22; yy++) for (let xx = cx - 12; xx < cx + 12; xx++) { const p = px(xx, yy); if (p[0] > 200 && p[1] > 180) n++; } return n; };
ok(textUnder(0, 0) > 5 && textUnder(1, 0) === 0, `Haste shows its time left (3m) under it; Protect (no end) none (${textUnder(0, 0)} / ${textUnder(1, 0)} px)`);

// time passes: the timers count down between the server's updates
frame(625);   // 10 s
ok(Math.abs(x.sp_svb_left_ms(0) - 10000) < 100, `10 s later Poison has ~10 s left (${x.sp_svb_left_ms(0)} ms)`);
frame(700);
ok(x.sp_svb_left_ms(0) === 0 && !near(px(...iconAt(0, 1)), PSN), 'when it runs out it is gone, before the server even says so');
// a fresh list from the server resets the clock
buffs([[1, 10, 160, 10, 'Haste']]); frame(2);
ok(Math.abs(x.sp_svb_left_ms(0) - 160000) < 100 && near(px(...iconAt(0, 0)), HASTE) && !near(px(...iconAt(1, 0)), PRO, 0), `a new SVBUFFS replaces the list and restarts the timers (slot 2 now ${px(...iconAt(1, 0))})`);

// the tooltip lookup: over an icon -> that effect
ok(x.sp_svb_at(...iconAt(0, 0)) === 0 && x.sp_svb_at(300, 200) === -1, 'the pointer over an icon finds its effect (the tooltip); elsewhere none');

// movable: frame 1 (buffs) placed top-left, 10 in and 100 down; the old corner is empty
buffs([[1, 10, 160, 10, 'Haste'], [2, 1, 30, 3, 'Poison']]); frame(2);
x.sp_svf_place(1, 0, 10, 100); frame(2); shot('buffs_moved');
ok(near(px(10 + 12, 100 + 18), HASTE) && !near(px(...iconAt(0, 0)), HASTE), 'the buffs frame moved where edit mode puts it (sp_svf_place)');
x.sp_svf_place(2, 3, 20, 60); frame(2);
ok(near(px(640 - 20 - 24 + 12, 360 - 60 - 40 + 18), PSN), 'and the debuffs frame on its own, to the bottom right');

// the Druid's forms and effects (GoblinFoxDragon druid.go, kinds 100+): their own icons, not the grey "???"
const TREE = [70, 150, 60], BRK = [130, 100, 60], GREY = [160, 160, 160];
buffs([[1, 100, -1, 1, 'Tree Form'], [1, 103, 30, 20, 'Barkskin']]); frame(2); shot('buffs_druid');
ok(near(px(10 + 12, 100 + 18), TREE, 25) && !near(px(10 + 12, 100 + 18), GREY, 25), `Tree Form has its own green icon (${px(10 + 12, 100 + 18)})`);
ok(near(px(10 + 28 + 12, 100 + 18), BRK, 25), `Barkskin has its own bark icon (${px(10 + 28 + 12, 100 + 18)})`);

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
