// tests/shankpit_survival_bard_test.mjs -- the Bard's songs (stdlib/shankpit_survival/sv_song.prn) and the bard cast (sv_cast.prn): each of the
// eleven songs of the design doc "Bard Songs: Melodies and Synth Notes" is laid out note for note, sounds at the doc's pitches, renders to a
// clean buffer the hosts can play, and casting one plays the lyre for as long as the melody lasts.
//   node tests/shankpit_survival_bard_test.mjs <survival.wasm> [shots-dir]
import fs from 'node:fs';
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };
const { instance } = await WebAssembly.instantiate(fs.readFileSync(process.argv[2]), {});
const shots = process.argv[3];
const x = instance.exports; x.sp_init(); x.sp_t_poke(663, 1);   // the regular scheme (V): these checks are framed for first person; the top-down default is the camera test's
let now = 1000;
const dv = () => new DataView(x.memory.buffer);
const frame = (n = 1) => { for (let i = 0; i < n; i++) { now += 16; x.sp_frame(now); } };
const G = (k) => dv().getInt32(135168 + k * 4, true);
const U = x.sp_svu_tab(), MB = 524288 + 12288, NOTES = 5369856;
const ui = (off, v) => dv().setInt32(U + off, v, true);
const uget = (off) => dv().getInt32(U + off, true);
const bump = (off) => ui(off, uget(off) + 1);
const cstr = (a, s, cap) => { const d = dv(); for (let k = 0; k < cap; k++) d.setUint8(a + k, k < s.length ? s.charCodeAt(k) : 0); };
const tap = (code, mods = []) => { for (const m of mods) x.sp_key(m, 1); x.sp_key(code, 1); frame(1); x.sp_key(code, 0); for (const m of mods) x.sp_key(m, 0); frame(1); };
const shot = (name) => {
  if (!shots) return;
  const fb = new Uint8Array(x.memory.buffer, x.sp_fb_addr(), 640 * 360 * 4), out = Buffer.alloc(640 * 360 * 3);
  for (let i = 0; i < 640 * 360; i++) { out[i * 3] = fb[i * 4]; out[i * 3 + 1] = fb[i * 4 + 1]; out[i * 3 + 2] = fb[i * 4 + 2]; }
  fs.writeFileSync(`${shots}/${name}.ppm`, Buffer.concat([Buffer.from('P6\n640 360\n255\n'), out]));
};

// ---- the songbook, against the doc --------------------------------------------------------------------------------------------------
// [name, bpm, eighths per beat, keys, lengths in eighths (e 1, q 2, h 4, dh 6, five beats 10), rests as key 0]
const DOC = [
  ['March', 132, 2, [2, 2, 4, 5, 4, 5, 6], [1, 1, 2, 4, 1, 1, 6]],
  ['Paeon', 76, 2, [4, 5, 6, 5, 4, 2], [2, 2, 2, 1, 1, 4]],
  ['Ballad', 66, 2, [6, 5, 4, 5, 3, 2, 3], [2, 1, 1, 4, 2, 2, 4]],
  ['Minne', 88, 2, [2, 5, 2, 3, 4, 2], [2, 2, 2, 2, 4, 4]],
  ['Lullaby', 60, 3, [4, 3, 2, 3, 1], [2, 1, 2, 1, 6]],
  ['Mambo', 120, 2, [5, 6, 0, 4, 5, 3, 2, 0], [1, 1, 1, 1, 4, 2, 2, 4]],
  ['Madrigal', 100, 2, [5, 6, 5, 4, 2, 4, 5], [1, 1, 2, 4, 2, 2, 4]],
  ['Minuet', 108, 2, [2, 4, 5, 6, 5, 4, 5], [2, 2, 2, 4, 1, 1, 6]],
  ['Requiem', 54, 2, [6, 5, 4, 3, 2, 1], [4, 2, 2, 2, 2, 4]],
  ['Elegy', 50, 2, [2, 4, 3, 2, 1], [4, 2, 2, 2, 6]],
  ['Threnody', 72, 2, [1, 4, 3, 6, 5, 4], [2, 2, 2, 2, 2, 10]],
];
const HZ = { 1: 293.66, 2: 349.23, 3: 392, 4: 440, 5: 523.25, 6: 587.33 };
const notes = () => { const d = dv(), n = G(734), out = []; for (let i = 0; i < n; i++) out.push([0, 4, 8].map((o) => d.getInt32(NOTES + i * 16 + o, true))); return out; };
let seq0 = x.sp_song_seq();
DOC.forEach(([name, bpm, per, keys, lens], i) => {
  const s = i + 1;
  x.sp_song_render(s);
  const e8 = Math.floor(22050 * 60 / (bpm * per));
  const want = []; let at = 0;
  keys.forEach((k, j) => { if (k) want.push([at, lens[j] * e8, k]); at += lens[j] * e8; });
  const got = notes();
  ok(JSON.stringify(got) === JSON.stringify(want) && G(735) === at,
     `${name}: keys ${keys.filter(Boolean).join(' ')}, rhythm and ${bpm} bpm as the doc (${got.length} notes, ${(at / 22050).toFixed(2)} s)`);
  // every note at the doc's pitch: the strongest partial within +-150 cents of the note (or an octave off: the organ's sub, the choir's formant)
  const f = new Float32Array(x.memory.buffer, x.sp_song_addr(), x.sp_song_frames() * 2);
  const off = got.map(([st, len, key]) => {
    const W = Math.min(len - 600, 4096), s0 = st + Math.floor((len - W) / 2);
    const pw = (fr) => { let re = 0, im = 0; for (let k = 0; k < W; k += 1) { const w = 0.5 - 0.5 * Math.cos(2 * Math.PI * k / W), v = f[(s0 + k) * 2] * w, ph = 2 * Math.PI * fr * k / 22050; re += v * Math.cos(ph); im += v * Math.sin(ph); } return re * re + im * im; };
    let best = -1, bc = 0;
    for (const oct of [-1, 0, 1]) for (let c = -150; c <= 150; c += 10) { const p = pw(HZ[key] * 2 ** (oct + c / 1200)); if (p > best) { best = p; bc = c; } }
    return bc;
  });
  ok(off.every((c) => Math.abs(c) <= 25), `${name}: every note sounds at its pitch (cents off: ${off.join(' ')})`);
  let peak = 0, bad = 0; for (const v of f) { if (!Number.isFinite(v)) bad++; else peak = Math.max(peak, Math.abs(v)); }
  const n = x.sp_song_frames();
  ok(bad === 0 && peak > 0.59 && peak <= 0.601 && n > at && n <= 264600 && Math.abs(f[(n - 1) * 2]) < 0.01,
     `${name}: a clean buffer (peak ${peak.toFixed(3)}, ${(n / 22050).toFixed(2)} s with the tail, ends at silence)`);
});
ok(x.sp_song_seq() === seq0 + 11 && x.sp_song_rate() === 22050, 'each render bumps sp_song_seq, for the hosts; 22050 Hz');
x.sp_song_render(5); const lull = Array.from(new Float32Array(x.memory.buffer, x.sp_song_addr(), 20000));
x.sp_song_render(5); const lull2 = Array.from(new Float32Array(x.memory.buffer, x.sp_song_addr(), 20000));
ok(lull.every((v, i) => v === lull2[i]), 'a song renders the same every time (the crackle is seeded)');
x.sp_song_render(11); { const f = new Float32Array(x.memory.buffer, x.sp_song_addr(), 60000); let d = 0; for (let i = 20000; i < 30000; i++) d += Math.abs(f[i * 2] - f[i * 2 + 1]); ok(d > 50, `Threnody is wide: its sides differ (${d.toFixed(0)})`); }
x.sp_song_render(3); { const f = new Float32Array(x.memory.buffer, x.sp_song_addr(), 60000); let d = 0; for (let i = 20000; i < 30000; i++) d += Math.abs(f[i * 2] - f[i * 2 + 1]); ok(d > 1, `Ballad's hall reverb is stereo (${d.toFixed(1)})`); }

// ---- names -> songs ---------------------------------------------------------------------------------------------------------------------
const NAMEBUF = U + 1024 + 63 * 64 + 24;
[['Foe Lullaby', 5], ['Horde Lullaby', 5], ['Valor Minuet II', 8], ['Sword Madrigal', 7], ['Sheepfoe Mambo', 6], ['Carnage Elegy', 10],
 ['Foe Requiem II', 9], ['Threnody', 11], ['March', 1], ['Paeon', 2], ['Ballad', 3], ['Minne', 4], ['Magic Finale', 0], ['Fire', 0]].forEach(([n, s]) => {
  cstr(NAMEBUF, n, 40); ok(x.sp_song_of(NAMEBUF) === s, `"${n}" is song ${s}`);
});

// ---- casting one: a GFD zone, a BRD Lv50 with five songs and Fire on the job bar (Shift + 1-6) ----------------------------------------
x.sp_zone(111, 0, 1);
dv().setInt32(MB + 64, 1, true);
frame(3); x.sp_pointer(320, 204); x.sp_button(0, 1); x.sp_button(0, 0); x.sp_lock(1);
frame(160);
[80, 100, 90, 120, 0, 0, 50].forEach((v, i) => ui(28 + i * 4, v)); cstr(U + 56, 'BRD', 8); cstr(U + 64, '-', 8); cstr(U + 72, 'Hero', 24); bump(24);
const kit = [['Valor Minuet', 4], ['Foe Lullaby', 1], ['March', 2], ['Magic Finale', 4], ['Fire', 0], ['Threnody', 1]];
kit.forEach(([n, tgt], i) => { const e = U + 1024 + i * 64; [0, 10, 1, 1, tgt, 0].forEach((v, j) => dv().setInt32(e + j * 4, v, true)); cstr(e + 24, n, 40); });
ui(4, kit.length); bump(0);
frame(3);
// a press only asks; the server's answer (GoblinFoxDragon svcast.go: SVCAST i, posted to the cast mailbox by the page) starts the song
const serveI = (idx) => { const h = dv().getInt32(U + 264, true), e = U + 272 + (h & 3) * 16;
  [3, idx, 0].forEach((v, j) => dv().setInt32(e + j * 4, v, true)); dv().setInt32(U + 264, h + 1, true); };
const cast = (slot) => { const s = x.sp_song_seq(); tap(49 + slot, [16]); serveI(slot); frame(1); return x.sp_song_seq() - s; };

let d = cast(0);
const melMs = G(735) / 22.05;
ok(d === 1 && G(722) === 3 && G(732) === 8, `Valor Minuet: a song cast (school ${G(722)}), Minuet renders and plays (song ${G(732)})`);
ok(Math.abs(G(721) - Math.floor((melMs + 700) / 16)) <= 1, `the lyre is up for the melody (${(melMs / 1000).toFixed(2)} s) and a beat more (${G(721)} ticks)`);
ok(x.sp_third_person() === 0, 'in the two-hand first-person view');
// the hands keep the music's time: at each note's onset (the song's clock) the lit string is the note's key
// (the boxes are shaded, so a pixel of the song's colour is any bright pixel with the colour's proportions)
const fbHas = (col) => {
  const c = [col & 255, (col >> 8) & 255, (col >> 16) & 255], cm = Math.max(...c), fb = new Uint8Array(x.memory.buffer, x.sp_fb_addr(), 640 * 360 * 4);
  let n = 0;
  for (let i = 0; i < 640 * 300; i++) {
    const p = [fb[i * 4], fb[i * 4 + 1], fb[i * 4 + 2]], pm = Math.max(...p);
    if (pm > 110 && p.every((v, k) => Math.abs(v / pm - c[k] / cm) < 0.07)) n++;
  }
  return n;
};
const minuetCol = G(723) >>> 0;
frame(5); shot('bard_minuet_start');
let seen = 0;
for (let k = 0; k < 40; k++) { frame(4); if (fbHas(minuetCol) > 20) seen++; if (k === 12) shot('bard_minuet_mid'); }
ok(seen > 10, `the song's colour plays across the strings and notes while it lasts (${seen}/40 samples)`);
frame(Math.ceil(melMs / 16)); ok(G(720) === 0, 'and the cast ends after the melody');

d = cast(1);
ok(d === 1 && G(722) === 3 && G(732) === 5, `Foe Lullaby (aimed at enemies) is still a song, not black magic (school ${G(722)}, song ${G(732)})`);
frame(60); shot('bard_lullaby'); frame(Math.ceil(G(720)) + 2);
d = cast(2);
ok(d === 1 && G(732) === 1, `March (aimed at the caster) plays March (song ${G(732)})`);
frame(30); shot('bard_march'); frame(G(720) + 2);
d = cast(3);
ok(d === 1 && G(732) === 12 && G(722) === 3, `Magic Finale (no melody in the doc) plays the bard's flourish (song ${G(732)})`);
frame(G(720) + 2);
d = cast(4);
ok(d === 0 && G(722) === 1, `Fire is black magic and plays no song (school ${G(722)})`);
frame(G(720) + 2);
d = cast(5);
ok(d === 1 && G(732) === 11, 'Threnody plays Threnody');
frame(50); shot('bard_threnody');
// a new song cuts off the one before (the hosts replace the buffer on every bump)
frame(G(720) + 2);

// ---- third person: the camera stays out, the cast is drawn on the hero ("it shouldnt zoom in to first person when casting if in 3p")
for (let i = 0; i < 4; i++) { x.sp_zoom(-1); frame(30); } frame(60);
ok(x.sp_third_person() === 1, 'zoomed out: third person');
const camY0 = dv().getFloat32(135168 + 55 * 4, true);
const hue0 = fbHas((150 | 120 << 8 | 230 << 16) >>> 0);
d = cast(1);
frame(40);
ok(d === 1 && x.sp_third_person() === 1, `casting Foe Lullaby in third person stays in third person (song ${G(732)})`);
ok(Math.abs(dv().getFloat32(135168 + 55 * 4, true) - camY0) < 1.5, 'the camera does not move to the hero\'s eyes');
let lit3 = 0;
for (let k = 0; k < 30; k++) { frame(4); if (fbHas(G(723) >>> 0) > 8) lit3++; if (k === 10) shot('bard_3p'); }
ok(hue0 < 3 && lit3 > 8, `the lyre's lit string, the notes and the song's ring show round the hero in Lullaby's violet (${lit3}/30 samples; none before: ${hue0} px)`);
frame(G(720) + 2);
d = cast(4); frame(20); shot('black_3p');
const fire3 = fbHas((255 | 120 << 8 | 60 << 16) >>> 0);
ok(x.sp_third_person() === 1 && G(722) === 1 && fire3 > 10, `black magic in third person stays in third person too, Fire's swirl showing round the hero (${fire3} px)`);
frame(G(720) + 2);

// ---- the Druid (GoblinFoxDragon druid.go): Nature Magic aimed at the whole party is white magic, not a song ----------------------
const dru = [['Tranquility', 4], ['Moonfire', 0], ['Mark of the Wild', 4], ['Bramble Patch', 1]];
dru.forEach(([n, tgt], i) => { const e = U + 1024 + i * 64; [0, 10, 1, 1, tgt, 0].forEach((v, j) => dv().setInt32(e + j * 4, v, true)); cstr(e + 24, n, 40); });
ui(4, dru.length); bump(0); frame(3);
d = cast(0);
ok(d === 0 && G(722) === 2, `Tranquility (the whole zone) is white magic and plays no song (school ${G(722)})`);
frame(G(720) + 2);
d = cast(1);
const moonCol = G(723) >>> 0;
ok(d === 0 && G(722) === 1 && (moonCol & 0xffffff) === (200 | 200 << 8 | 255 << 16), `Moonfire is black magic in moonlight (school ${G(722)}, colour ${moonCol.toString(16)})`);
frame(G(720) + 2);
d = cast(2);
ok(d === 0 && G(722) === 2, `Mark of the Wild is white magic, no lyre (school ${G(722)})`);
frame(G(720) + 2);
d = cast(3);
ok(d === 0 && G(722) === 1, `Bramble Patch (an area of foes) is black magic (school ${G(722)})`);
frame(G(720) + 2);

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
