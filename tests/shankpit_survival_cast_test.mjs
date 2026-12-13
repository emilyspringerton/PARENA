// tests/shankpit_survival_cast_test.mjs -- a cast is the server's word (stdlib/shankpit_survival/sv_cast.prn, GoblinFoxDragon svcast.go).
// Founder 2026-12-13: "right now the animation and noise always plays if we dont have enough mp etc it shouldnt play; there should be a
// cast time; moving should interuupt casting".
//   node tests/shankpit_survival_cast_test.mjs <survival.wasm>
import fs from 'node:fs';
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };
const { instance } = await WebAssembly.instantiate(fs.readFileSync(process.argv[2]), {});
const x = instance.exports; x.sp_init(); x.sp_t_poke(663, 1);
let now = 1000;
const dv = () => new DataView(x.memory.buffer);
const frame = (n = 1) => { for (let i = 0; i < n; i++) { now += 16; x.sp_frame(now); } };
const G = (k) => dv().getInt32(135168 + k * 4, true);
const U = x.sp_svu_tab(), MB = 524288 + 12288;
const ui = (off, v) => dv().setInt32(U + off, v, true);
const uget = (off) => dv().getInt32(U + off, true);
const bump = (off) => ui(off, uget(off) + 1);
const cstr = (a, s, cap) => { const d = dv(); for (let k = 0; k < cap; k++) d.setUint8(a + k, k < s.length ? s.charCodeAt(k) : 0); };
const tap = (code, mods = []) => { for (const m of mods) x.sp_key(m, 1); x.sp_key(code, 1); frame(1); x.sp_key(code, 0); for (const m of mods) x.sp_key(m, 0); frame(1); };
// the page's half (nk_host_svui.prn svu-on-svcast!): SVCAST <b|g|i|x> posted to the cast mailbox
const serve = (kind, idx, ms = 0) => {
  const h = uget(264), e = 272 + (h & 3) * 16;
  ui(e, { b: 1, g: 2, i: 3, x: 4 }[kind]); ui(e + 4, idx); ui(e + 8, ms); ui(264, h + 1);
};
// the game's requests to the page (svu table +108 head, +128 + 16 (h & 7): kind, arg, key, extra)
const requests = () => { const out = []; for (let h = 0; h < uget(108); h++) out.push(uget(128 + (h & 7) * 16)); return out; };
const casting = () => G(720) > 0;
const channeling = () => G(720) > 0 && G(750) === 1;
const fbAddr = () => x.sp_fb_addr();
const barLit = () => {   // the cast bar's fill, over the action bars (x 225..415, y 299..302)
  const fb = new Uint32Array(x.memory.buffer, fbAddr(), 640 * 360);
  let n = 0; for (let px = 226; px < 414; px++) if (fb[300 * 640 + px] === fb[300 * 640 + 226] && fb[300 * 640 + px] !== 0) n++;
  return n;
};

// a live GFD zone, a BLM with Fire (a 2 s cast) and an RDM-style instant, in first person
x.sp_zone(111, 0, 1); dv().setInt32(MB + 64, 1, true);
frame(3); x.sp_pointer(320, 204); x.sp_button(0, 1); x.sp_button(0, 0); x.sp_lock(1);
frame(160);
[80, 100, 120, 150, 0, 0, 30].forEach((v, i) => ui(28 + i * 4, v));
cstr(U + 56, 'BLM', 8); cstr(U + 64, '-', 8); cstr(U + 72, 'Hero', 24); bump(24);
const kit = [[0, 'Fire', 30, 1, 1, 1, 0], [0, 'Sneak', 50, 1, 1, 2, 0]];
kit.forEach(([k, n, mp, lvl, ready, tgt, rc], i) => {
  const e = U + 1024 + i * 64;
  [k, mp, lvl, ready, tgt, rc].forEach((v, j) => dv().setInt32(e + j * 4, v, true));
  cstr(e + 24, n, 40);
});
ui(4, kit.length); bump(0); frame(3);

// ---- 1. a press only asks: nothing is drawn or heard until the server answers ---------------------------------------
let seq0 = x.sp_sfx_seq();
const req0 = uget(108);
tap(49, [16]);                       // Shift+1 = Fire
ok(uget(108) === req0 + 1 && requests().at(-1) === 1, 'the press asks the server to cast (request kind 1)');
frame(10);
ok(!casting() && x.sp_sfx_seq() === seq0, `no answer (no MP, no target ...): no hands, no sound (t ${G(720)}, sfx ${x.sp_sfx_seq() - seq0})`);
// the client's own MP copy is no longer the judge either: with 0 MP showing, the press is still only a request
ui(36, 0); bump(24); frame(2);
tap(49, [16]); frame(5);
ok(!casting() && x.sp_sfx_seq() === seq0, 'a press with no MP shows and sounds nothing');
ui(36, 120); bump(24); frame(2);

// ---- 2. b: the server's cast time, a cast bar, and the effect only on its go ----------------------------------------
serve('b', 0, 2000); frame(1);
ok(channeling(), 'SVCAST b starts the channel');
ok(G(721) === 120, `the channel lasts the server's 2000 ms = 120 ticks (${G(721)})`);
ok(x.sp_sfx_seq() === seq0 + 1, 'the cast sound plays once the server says so');
ok(G(764) > 0, `the effect to come is queued (kind ${G(764)})`);
frame(60);
ok(channeling() && G(720) > 50 && G(720) < 70, `halfway through, still channelling (${G(720)} ticks left)`);
ok(barLit() > 60 && barLit() < 140, `the cast bar is about half full (${barLit()} px of 188)`);
frame(70);
ok(channeling() && G(720) === 1, 'the channel ran out before the go: it holds its last frame');
const seqHold = x.sp_sfx_seq();
ok(x.sp_sfx_seq() === seqHold && G(764) > 0, 'nothing has landed without the go');
serve('g', 0); frame(2);
ok(!casting() && G(764) === 0, 'SVCAST g: the cast goes off, its effect launched');
frame(20);   // Fire flies to its target as a bolt first (sv_spellfx.prn sfx-travel: 14 ticks), then sounds
ok(x.sp_sfx_seq() === seqHold + 1, 'and the bolt lands with its sound');
frame(120);

// ---- 3. moving off the spot breaks the channel, here and (told) on the server ----------------------------------------
serve('b', 0, 2000); frame(10);
ok(channeling(), 'a second Fire channels');
const seqMove = x.sp_sfx_seq(), reqMove = uget(108), hx = x.sp_hero_x(), hz = x.sp_hero_z();
x.sp_key(87, 1); let k = 0; while (channeling() && k < 60) { frame(1); k++; } x.sp_key(87, 0); frame(2);
const moved = Math.hypot(x.sp_hero_x() - hx, x.sp_hero_z() - hz);
ok(!casting(), `walking forward broke the cast (after ${k} ticks, ${moved.toFixed(2)} units)`);
ok(k <= 20, `it broke within the first step (${k} ticks)`);
ok(uget(108) === reqMove + 1 && requests().at(-1) === 14, 'and the page is asked to tell the server: svcast stop (request 14)');
ok(x.sp_sfx_seq() === seqMove + 1 && G(764) === 0, 'a fizzle, and no effect will land');
serve('x', 0); frame(2);   // the server's own word arrives after: harmless
ok(!casting() && x.sp_sfx_seq() === seqMove + 1, 'the server\'s x after a local break changes nothing');
frame(60);

// ---- 4. x: the server broke it (left the zone, refused at completion) ------------------------------------------------
serve('b', 0, 2000); frame(30);
const seqX = x.sp_sfx_seq();
serve('x', 0); frame(1);
ok(!casting() && G(764) === 0, 'SVCAST x drops the hands and the effect');
ok(x.sp_sfx_seq() === seqX + 1, 'with a fizzle');
frame(60);

// ---- 5. i: an instant one plays the short animation and lands on its own ---------------------------------------------
const seqI = x.sp_sfx_seq();
serve('i', 1); frame(1);
ok(casting() && G(750) === 0, 'SVCAST i plays at once, not as a channel');
ok(x.sp_sfx_seq() === seqI + 1, 'with its sound');
let n = 0; while (casting() && n < 200) { frame(1); n++; }
ok(n > 30 && n < 100, `and lands on its own after its short animation (${n} ticks)`);
ok(x.sp_sfx_seq() === seqI + 2, 'with its landing sound');

// ---- 6. no go at all: the hold gives up after 1.5 s, with nothing landing ---------------------------------------------
serve('b', 0, 500); frame(30);
const seqLost = x.sp_sfx_seq();
frame(100);
ok(!casting() && x.sp_sfx_seq() === seqLost, 'a go that never comes: the cast is dropped quietly, nothing lands');

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
