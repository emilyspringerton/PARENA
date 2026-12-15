// tests/shankpit_survival_say_test.mjs -- what a townsperson says, on screen (sv_say.prn draws the box; nk_host_svsay.prn queues the
// server's SVSAY pages, wraps them and runs the box's requests). Runs the real survival.wasm with the GENERATED host functions out of
// nk-host.js (the hug test's way), and plays the server's side by hand: SVACTORS rows, then SVSAY lines.
//   node tests/shankpit_survival_say_test.mjs <survival.wasm> <nk-host.js> [shot.png]
import fs from 'node:fs';
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };
const [wasmPath, hostPath, shot] = process.argv.slice(2);
const { load } = await import(new URL('./shankpit460_shot.mjs', import.meta.url));
const g = await load(wasmPath); const x = g.x;
const dv = () => new DataView(x.memory.buffer);
const frame = (n = 1) => g.frame(n);
const SV = 524288, MB = SV + 12288, A = x.sp_sva_tab(), M = SV + 16384, B = x.sp_svsay_tab(), U = x.sp_svu_tab();

// ---- the host: the generated functions, against this wasm ----
const js = fs.readFileSync(hostPath, 'utf8');
const fn = (name) => { const i = js.indexOf(`export function ${name}(`); if (i < 0) throw new Error(`${name} not in the host`);
  let d = 0, j = js.indexOf('{', i); for (; j < js.length; j++) { if (js[j] === '{') d++; else if (js[j] === '}' && --d === 0) break; }
  return js.slice(i + 'export '.length, j + 1); };
ok(/kind === 15\)\) \{\s*svsayTalkBang\(arg\)/.test(js) && /kind === 16\)\) \{\s*svsayAnswerBang\(arg\)/.test(js),
  'the request ring runs kind 15 (talk) and kind 16 (the box\'s answer) through nk_host_svsay.prn');
ok(/startsWith\("SVSAY "\)[^]{0,40}svsayOnWireBang\(text\)/.test(js), 'SVSAY lines reach svsay-on-wire!');
const names = ['svsayCols', 'svsayRows', 'svsayAscii', 'svsayWrap', 'svsayUnesc', 'survUnescape', 'survView', 'svsayOnWireBang', 'svsayBox',
  'svsayPutBang', 'svsayMoreBang', 'svsayNextBang', 'svsayCloseBang', 'svsayTalkBang', 'svsayAnswerBang'];
const sent = [];
const host = new Function('X', 'SENT', `let survX = X, survMem = X.memory, svsayQ = [], svsayCur = null, svsaySeq = 0, survActorIds = [];
  const gfdSendTextBang = (t) => SENT.push(t);
  ${names.map(fn).join('\n')}
  return { wire: svsayOnWireBang, talk: svsayTalkBang, answer: svsayAnswerBang, ids: survActorIds, q: () => svsayQ };`)(x, sent);

// the wasm's request ring (sv_ui.prn svu-req!), as nk_host_svui.prn svu-requests! runs kinds 15 and 16
let seen = dv().getInt32(U + 108, true);
const requests = () => { const out = []; const head = dv().getInt32(U + 108, true);
  for (; seen < head; seen++) { const e = U + 128 + (seen & 7) * 16; const kind = dv().getInt32(e, true), arg = dv().getInt32(e + 4, true);
    out.push([kind, arg]); if (kind === 15) host.talk(arg); if (kind === 16) host.answer(arg); }
  return out; };
const tap = (code) => { x.sp_key(code, 1); frame(1); x.sp_key(code, 0); frame(1); };
const F = 70, ENTER = 13, DOWN = 40, ESC = 27;
const cstr = (a, max) => { let s = ''; for (let k = 0; k < max; k++) { const c = dv().getUint8(a + k); if (!c) break; s += String.fromCharCode(c); } return s; };
const box = () => ({ seq: dv().getInt32(B, true), open: dv().getInt32(B + 4, true), nopts: dv().getInt32(B + 8, true), more: dv().getInt32(B + 12, true),
  name: cstr(B + 16, 32), text: cstr(B + 48, 480), opts: [0, 1, 2, 3, 4, 5].map((k) => cstr(B + 528 + 40 * k, 40)).filter(Boolean) });

// a live GFD zone with the docks' people in it
x.sp_zone(111, 0, 1);
frame(3); x.sp_pointer(320, 204); x.sp_button(0, 1); x.sp_button(0, 0); x.sp_lock(1); frame(240);
dv().setInt32(MB + 64, 1, true);
{ const d = dv(); d.setInt32(M + 64 + 20, 0x1111, true); d.setInt32(M + 4, 1, true); d.setInt32(M + 8, 1, true); d.setInt32(M, 1, true); }
const people = [['npc:rust-link', 'Rust-Link', 60, 0, 1], ['npc:meat-hook', 'Meat-Hook', -80, 30, 0], ['mob:crab-1', 'harbour crab', 20, 0, 0]];
{ const d = dv();
  people.forEach(([id, nm, px, pz, flags], i) => { const e = A + 64 + i * 96;
    d.setInt32(e, id.startsWith('npc:') ? 3 : 2, true); d.setInt32(e + 4, 0, true);
    d.setFloat32(e + 8, px, true); d.setFloat32(e + 12, 0, true); d.setFloat32(e + 16, pz, true);
    d.setInt32(e + 20, 10, true); d.setInt32(e + 24, 10, true); d.setInt32(e + 28, 0x2000 + i, true);
    for (let k = 0; k < 32; k++) d.setUint8(e + 32 + k, k < nm.length ? nm.charCodeAt(k) : 0);
    d.setInt32(e + 80, flags, true); host.ids[i] = id; });
  d.setInt32(A + 4, people.length, true); d.setInt32(A + 8, 111, true); d.setInt32(A, 1, true); }

// ---- F talks to the nearest townsperson in reach ----
x.sp_zone_pos(300, 300); frame(3);
ok(x.sp_svsay_target() === -1, 'far from everyone: nobody to talk to');
tap(F); requests();
ok(sent.length === 0, 'F with nobody near sends nothing');
x.sp_zone_pos(25, 2); frame(3);
ok(x.sp_svsay_target() === -1, 'a crab close by is not someone to talk to, and Rust-Link is out of reach');
x.sp_zone_pos(45, 6); frame(3);
ok(x.sp_svsay_target() === 0, `within reach of Rust-Link, F talks to Rust-Link (${x.sp_svsay_target()})`);
tap(F); const r1 = requests();
ok(r1.length === 1 && r1[0][0] === 15 && r1[0][1] === 0, `F asks the host to talk to actor 0 (${JSON.stringify(r1)})`);
ok(sent[0] === 'talk rust-link', `the host sends \`talk rust-link\` (${sent[0]})`);

// ---- the server's pages, on screen ----
const esc = (s) => encodeURIComponent(s).replace(/%20/g, '+');
const long = 'You made it into Ysolde’s ledger. Good — now the hard part. The chain on my ankle has a shackle the Crown ' +
  'forged too well. Bring me three shell fragments off the crabs on the tide-line and I can file through it. Then we talk about ' +
  'the Long Pier, and what a beacon there would mean to every Red Wake hull still out in the Strait tonight.';
host.wire(`SVSAY rust-link ${esc('Rust-Link')} ${esc(long)} ${esc('Ask about: Cut It When You’re Ready=svtalk rust-link docks-rust-link-shackle')} ${esc('Goodbye=')}`);
frame(1);
let b = box();
ok(b.open === 1 && b.name === 'Rust-Link', `the box opens with the speaker's name (${b.name})`);
const lines = b.text.split('\n');
ok(lines.length === 5 && lines.every((l) => l.length <= 56), `the words are wrapped to the box: 5 lines of at most 56 (${lines.map((l) => l.length)})`);
ok(!/[^\x20-\x7e\n]/.test(b.text) && b.text.includes("Ysolde's") && b.text.includes('Good - now'), 'curly quotes and dashes become the font\'s ASCII');
ok(b.nopts === 0 && b.more === 1, `a page too long for the box becomes two: the replies wait for the last (${b.nopts} replies, ${b.more} more)`);
ok(x.sp_svsay_typed() > 0 && x.sp_svsay_typed() < b.text.length, `the page types out a few letters a tick (${x.sp_svsay_typed()} of ${b.text.length})`);
ok(x.sp_svsay_target() === -1, 'while someone is talking, F is not "talk" any more');
tap(F); requests();
ok(x.sp_svsay_typed() >= b.text.length && box().seq === b.seq, 'F mid-page shows the whole page at once, and stays on it');
tap(F); requests(); frame(1);
b = box();
ok(b.open === 1 && b.nopts === 2 && b.more === 0, `F again turns the page: the last one, with its two replies (${b.opts})`);
ok(b.opts[0] === "Ask about: Cut It When You're Ready" && b.opts[1] === 'Goodbye', 'the replies are the server\'s labels');
frame(200);
ok(dv().getInt32(U + 112, true) === 0, 'the menu is shut');
tap(DOWN);
ok(x.sp_svsay_sel() === 1, 'Down moves to the next reply');
tap(DOWN);
ok(x.sp_svsay_sel() === 0, 'and wraps round');
tap(ENTER); requests(); frame(2);
ok(sent[1] === 'svtalk rust-link docks-rust-link-shackle', `Enter on a reply sends its command (${sent[1]})`);
ok(box().open === 0, 'and the box closes until the server answers');
ok(dv().getInt32(U + 112, true) === 0, 'Enter in the box does not also open the main menu');

host.wire(`SVSAY rust-link ${esc('Rust-Link')} ${esc('Three shell fragments. Take it on?')} ${esc('Take it on=quest-accept docks-rust-link-shackle')} ${esc('Not now=')}`);
frame(60);
if (shot) { tap(DOWN); fs.writeFileSync(shot, g.png()); }
b = box();
ok(b.open === 1 && b.text === 'Three shell fragments. Take it on?', 'the server\'s answer opens the box again');
tap(ESC); requests(); frame(1);
ok(box().open === 0 && host.q().length === 0, 'Esc closes the box and drops what was left');
ok(sent.length === 2, 'a reply with no command, or Esc, sends nothing');
x.sp_zone_pos(45, 6); frame(2);
ok(x.sp_svsay_target() === 0, 'with the box shut, F talks again');

console.log(`\nshankpit_survival_say_test: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
