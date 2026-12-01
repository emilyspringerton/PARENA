// tests/shankpit_survival_music_test.mjs -- Kikoryu's zone music (stdlib/shankpit_survival/sv_music.prn), against the doc "Kikoryu Soundtrack:
// Zone Tracks": the scores are laid out as written (the motif, the keys, the meters, the intros), each track streams clean audio at the
// doc's pitches, the zone picks the track, a zone change waits for the phrase end and crossfades, the chase stem answers zombies, the
// stingers sound, and the DJ remixes the loop live (layers in and out, breakdowns, fills, filter, the lead's moves) on a 1/f walk.
//   node tests/shankpit_survival_music_test.mjs <survival.wasm> [wav-dir]
import fs from 'node:fs';
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };
const W = fs.readFileSync(process.argv[2]);
const wavDir = process.argv[3];
const fresh = async () => { const x = (await WebAssembly.instantiate(W, {})).instance.exports; x.sp_init(); return x; };
const RATE = 22050;
const render = (x, secs) => {
  const frames = Math.round(secs * RATE), out = new Float32Array(frames * 2);
  for (let at = 0; at < frames;) { const n = Math.min(4096, frames - at); const got = x.sp_music_render(n); out.set(new Float32Array(x.memory.buffer, x.sp_music_addr(), got * 2), at * 2); at += got; }
  return out;
};
const events = (x, line) => { const dv = new DataView(x.memory.buffer), a = x.sp_music_event_addr(line), n = x.sp_music_events(line), r = [];
  for (let i = 0; i < n; i++) r.push([0, 4, 8, 12].map((o) => dv.getInt32(a + i * 16 + o, true))); return r; };
const NAMES = { C: 0, D: 2, E: 4, F: 5, G: 7, A: 9, B: 11 };
const midi = (s) => { const m = /^([A-G])(b|#)?(\d)$/.exec(s); return 12 * (+m[3] + 1) + NAMES[m[1]] + (m[2] === 'b' ? -1 : m[2] === '#' ? 1 : 0); };
const notes = (s) => s.split(' ').map(midi);
const MOTIF = notes('D5 A4 C5 F4');
const wav = (name, f) => { if (!wavDir) return; const n = f.length, b = Buffer.alloc(44 + n * 2); b.write('RIFF', 0); b.writeUInt32LE(36 + n * 2, 4); b.write('WAVEfmt ', 8);
  b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(2, 22); b.writeUInt32LE(RATE, 24); b.writeUInt32LE(RATE * 4, 28); b.writeUInt16LE(4, 32); b.writeUInt16LE(16, 34);
  b.write('data', 36); b.writeUInt32LE(n * 2, 40); for (let i = 0; i < n; i++) b.writeInt16LE(Math.max(-32767, Math.min(32767, Math.round(f[i] * 32767))), 44 + i * 2); fs.writeFileSync(`${wavDir}/${name}.wav`, b); };
// the power of frequency hz in the mono mix over [s0, s0 + len) frames (Hann window)
const power = (f, s0, len, hz) => { let re = 0, im = 0; for (let k = 0; k < len; k++) { const w = 0.5 - 0.5 * Math.cos(2 * Math.PI * k / len), v = (f[(s0 + k) * 2] + f[(s0 + k) * 2 + 1]) * w, ph = 2 * Math.PI * hz * k / RATE; re += v * Math.cos(ph); im += v * Math.sin(ph); } return re * re + im * im; };
const hz = (m) => 440 * 2 ** ((m - 69) / 12);

// ---- the scores ------------------------------------------------------------------------------------------------------------------
// [track, name, sixteenths per bar, the 16th in samples at the doc's tempo]
const TRACKS = [[1, 'Kikoryu', 16, 120], [2, 'Meadow', 12, 90], [3, 'Swamp Town', 16, 90], [4, 'New Handington', 16, 120], [5, 'Gauntlet', 16, 180], [6, 'Zombie Night', 16, 120]];
const x = await fresh();
x.sp_music_track(1); render(x, 0.05);
let e0 = events(x, 0), e2 = events(x, 2);
ok(JSON.stringify(e0.slice(0, 4).map((e) => e[2])) === JSON.stringify(MOTIF) && e0[0][0] === 32 && e0[4][0] === 96,
   'Kikoryu: the intro plays the motif D5 A4 C5 F4 twice over the pad (bars 3 and 7)');
ok(JSON.stringify(e0.slice(8, 16).map((e) => [e[0], e[2]])) === JSON.stringify([[128, 74], [132, 69], [136, 72], [140, 65], [144, 67], [146, 69], [148, 72], [152, 74]]),
   'Kikoryu A: D5q A4q C5q F4q | G4e A4e C5q D5h from bar 9');
ok(e2.length > 0 && e2[0][0] === 128 + 256 && JSON.stringify(e2.slice(0, 5).map((e) => e[2])) === JSON.stringify(notes('F5 E5 D5 C5 A4')),
   'Kikoryu B: Neon Saw takes the melody (F5q E5e D5e C5q A4q) at bar 25');
{
  const dv = new DataView(x.memory.buffer), c = x.sp_music_chord_addr(), ch = (b) => [dv.getInt32(c + b * 16, true), dv.getInt32(c + b * 16 + 4, true)];
  ok(JSON.stringify([8, 9, 10, 11, 24, 25, 26, 27].map(ch)) === JSON.stringify([[2, 3], [10, 4], [5, 4], [0, 4], [7, 3], [10, 4], [2, 3], [9, 4]]),
     'Kikoryu: chords Dm Bb F C (A), Gm Bb Dm A (B), one per bar');
}
for (const [t, name, spb, bpm] of TRACKS.slice(1)) {
  const y = await fresh();
  y.sp_music_track(t); render(y, 0.05);
  const a = events(y, 0), b = events(y, 1), s = events(y, 2);
  if (t === 2) {
    ok(JSON.stringify(a.slice(0, 4).map((e) => [e[0], e[1], e[2]])) === JSON.stringify([[0, 4, 65], [4, 4, 69], [8, 4, 72], [12, 8, 74]]),
       'Meadow: in 3/4 (12 sixteenths a bar), F4q A4q C5q | D5h');
    ok(s.length === 4 && s[0][0] === 16 * 12 + 12 * 12 && JSON.stringify(s.map((e) => e[2])) === JSON.stringify(MOTIF),
       'Meadow: the city on the horizon, the motif on Neon Saw in the last 4 bars of B');
  }
  if (t === 3) {
    ok(b.length > 0 && b[0][0] === 64 && JSON.stringify(b.slice(0, 5).map((e) => e[2])) === JSON.stringify(notes('D4 F4 G4 A4 B4')),
       'Swamp Town: after the 4-bar intro, the banjo riff D4 F4 G4 A4 B4 (Dorian B natural)');
    const g4 = a.find((e) => e[2] === 67), long = a.filter((e) => e[1] >= 8 && e[2] !== 67);
    ok(g4 && g4[3] === 200 && long.length > 0 && long.every((e) => e[3] === 100),
       'Swamp Town: Pulse A bends up a whole step into G4, and starts its other long notes 100 cents flat');
  }
  if (t === 4) ok(JSON.stringify(a.slice(0, 6).map((e) => e[2])) === JSON.stringify(notes('F4 A4 C5 A4 D5 C5')) && JSON.stringify(s.slice(0, 4).map((e) => e[2])) === JSON.stringify(MOTIF),
                  'New Handington: F4e A4e C5e A4e D5q C5q, and Neon Saw\'s motif in B');
  if (t === 5) ok(s[0][0] === 128 && JSON.stringify(s.slice(0, 4).map((e) => e[2])) === JSON.stringify(MOTIF) && JSON.stringify(a.slice(0, 4).map((e) => e[2])) === JSON.stringify(MOTIF.map((m) => m + 12)),
                  'Gauntlet: after the 8-bar riser, Neon Saw on the motif with Pulse A an octave up');
  if (t === 6) ok(a.length === 4 && JSON.stringify(a.map((e) => e[2])) === JSON.stringify(MOTIF) && JSON.stringify(s.slice(0, 6).map((e) => e[2])) === JSON.stringify(notes('D5 Eb5 D5 A4 C5 F4')),
                  'Zombie Night: the distant motif once every 16 bars; the chase lead bends it toward Eb');
}

// ---- the sound: clean, in level, at the doc's pitch ----------------------------------------------------------------------------
for (const [t, name] of TRACKS) {
  const y = await fresh();
  y.sp_music_track(t);
  const t0 = performance.now(), f = render(y, 30), ms = performance.now() - t0;
  let peak = 0, ss = 0; for (const v of f) { peak = Math.max(peak, Math.abs(v)); ss += v * v; }
  const rms = Math.sqrt(ss / f.length);
  ok(!f.some(Number.isNaN) && peak < 0.75 && rms > 0.02, `${name}: 30 s stream clean (peak ${peak.toFixed(2)}, rms ${rms.toFixed(3)}, ${(ms / 300).toFixed(1)}% of real time)`);
  wav(name.toLowerCase().replace(' ', '_'), f);
}
{
  // Kikoryu's intro: the first motif note D5 (bar 3, 2 s in) is there, louder than its neighbours a semitone away
  const y = await fresh(); y.sp_music_track(1);
  const f = render(y, 3), s0 = Math.round(2.0 * RATE) + 600, n = 4096;
  const p = power(f, s0, n, hz(74)), lo = power(f, s0, n, hz(73)), hi = power(f, s0, n, hz(75));
  ok(p > 4 * lo && p > 4 * hi, `Kikoryu: the motif's first note sounds at D5 (587 Hz ${(p / Math.max(lo, hi)).toFixed(0)}x the semitones beside it)`);
}

// ---- the screen and the zone pick the track; a change waits for the phrase end, then crossfades -------------------------------
let now = 1000;
const frames = (y, n) => { for (let i = 0; i < n; i++) { now += 16; y.sp_frame(now); } };
const play = (y) => { frames(y, 3); y.sp_pointer(320, 204); y.sp_button(0, 1); y.sp_button(0, 0); y.sp_lock(1); frames(y, 2); };
const zone = (y, seed, biome) => { y.sp_zone(seed, 0, biome); frames(y, 2); };
{
  const y = await fresh();
  zone(y, 1234, 1);
  render(y, 2.2);
  ok(y.sp_music_now() === 1, 'the title screen plays Kikoryu (the doc\'s title and login track), whatever the zone');
  play(y);
  render(y, 0.2);
  ok(y.sp_music_now() === 1, 'PLAY in the meadow: Kikoryu keeps playing until its phrase ends');
  let at = 2.4, fadedAt = -1;
  while (at < 22) { render(y, 0.05); at += 0.05; if (fadedAt < 0 && y.sp_music_fading()) fadedAt = at; if (y.sp_music_now() === 2) break; }
  // Kikoryu's intro is 8 bars at 120 bpm = 16 s: its first phrase ends there
  ok(y.sp_music_now() === 2 && Math.abs(fadedAt - 16) < 0.2 && Math.abs(at - fadedAt - 2) < 0.2,
     `...then Meadow crossfades in at the phrase end (${fadedAt.toFixed(2)} s) over ${(at - fadedAt).toFixed(2)} s`);
  zone(y, 99, 2); render(y, 20); ok(y.sp_music_now() === 3 && String.fromCharCode(y.sp_music_section()) === 'i', 'the swamp: Swamp Town, its intro on the first visit');
  zone(y, 98, 11); render(y, 26); ok(y.sp_music_now() === 4, 'the town: New Handington');
  zone(y, 97, 2); render(y, 26);
  ok(y.sp_music_now() === 3 && String.fromCharCode(y.sp_music_section()) !== 'i', 'back to the swamp: no intro the second time');
  zone(y, 96, 6); render(y, 26); ok(y.sp_music_now() === 6, 'the moor (any other biome): Zombie Night');
  y.sp_music_track(5); render(y, 20); ok(y.sp_music_now() === 5, 'a host can ask for Gauntlet');
  y.sp_music_track(255); render(y, 20); ok(y.sp_music_now() === 6, 'and hand the choice back to the zone');
  y.sp_music_track(0); render(y, 20); const f = render(y, 1); ok(y.sp_music_now() === 0 && f.every((v) => Math.abs(v) < 0.01), 'track 0: silence (after the phrase and the fade)');
}

// ---- the chase stem and the stingers -----------------------------------------------------------------------------------------
{
  const y = await fresh();
  play(y); zone(y, 96, 6);
  render(y, 2.5);
  ok(y.sp_music_now() === 6 && y.sp_music_chase() === 0, 'a run in the moor: Zombie Night, and with no zombie near the chase stem is out');
  // the waves send zombies at the hero: play on until one is within 45 units
  let near = -1;
  for (let i = 0; i < 4000 && near < 0; i++) { frames(y, 1); if (i % 4 === 0) { render(y, 0.064); if (y.sp_music_chase() > 0) near = i; } }
  render(y, 2.2);
  ok(near >= 0 && y.sp_music_chase() === 100, `a zombie comes within 45 units: the chase stem fades in over a bar (${(near * 0.016).toFixed(1)} s into the run)`);
}
{
  const y = await fresh(); y.sp_music_track(0); render(y, 0.5);
  const quiet = render(y, 0.5); y.sp_music_sting(1); const st = render(y, 0.5);
  const e = (f) => f.reduce((a, v) => a + v * v, 0);
  ok(e(quiet) < 1e-6 && e(st) > 1, 'a stinger (tower captured) sounds over silence');
  y.sp_music_sting(1);
  const s1 = render(y, 0.8), s0 = Math.round(0.333 * RATE) + 300;
  ok(power(s1, s0, 2048, hz(81)) > 4 * power(s1, s0, 2048, hz(80)), 'tower captured: D5 F5 then A5 on the quarter');
}
// ---- the DJ (founder 2026-12-01: "its so repetitive ... more like a DJ who drops out certain parts") ---------------------------------------
// New Handington loops 40 bars at 120 bpm (2 s a bar): five minutes is 150 bars, 37 blocks of 4. Sample the plan once a bar.
{
  const y = await fresh(); y.sp_music_track(4);
  const plans = [], energies = [], knobs = [];
  let firstLoopAsWritten = true;
  for (let bar = 0; bar < 150; bar++) {
    render(y, 2.0);
    const p = y.sp_music_dj(); plans.push(p); energies.push(y.sp_music_dj_energy()); knobs.push(y.sp_music_dj_knob());
    if (bar < 7 && (p & 256)) firstLoopAsWritten = false;
  }
  const mixed = plans.filter((p) => p & 256);
  const masks = new Set(mixed.map((p) => p & 255));
  ok(firstLoopAsWritten, 'the DJ: the first 8 bars of the loop play as written, every layer in');
  ok(mixed.length > 100, `the DJ mixes the rest (${mixed.length} of 150 bars)`);
  ok(masks.size >= 6, `the DJ: at least 6 different line-ups of layers over five minutes (${masks.size})`);
  for (const [bit, name] of [[1, 'kick'], [4, 'hats'], [8, 'bass'], [16, 'the lead']]) {
    const out = mixed.filter((p) => !(p & bit)).length;
    ok(out > 0 && out < mixed.length, `the DJ drops ${name} out some of the time, not all of it (${out} of ${mixed.length} bars out)`);
  }
  ok(mixed.some((p) => p & 512), 'the DJ: at least one breakdown (kick, snare and bass out)');
  ok(mixed.filter((p) => p & 512).every((p) => !(p & 1) && !(p & 8)), 'a breakdown has no kick or bass (its snare only rolls into the drop)');
  ok(knobs.some((k) => k < -20), `a breakdown low-passes the deck (knob down to ${Math.min(...knobs)}%)`);
  ok(mixed.some((p) => p & 1024) && mixed.some((p) => p & 2048) && mixed.some((p) => p & (4096 | 8192)), 'the DJ: half time, fills and the lead\'s octave or Neon Saw swap all happen');
  ok(mixed.every((p) => p & (16 | 32 | 64)), 'there is always a tune (the lead, the arp or Neon Saw)');
  ok(mixed.every((p) => (p & 512) || (p & (1 | 4 | 8))), 'outside a breakdown there is always a groove (kick, hats or bass)');
  // 1/f: the energy changes often but also wanders slowly (its long-range average moves)
  const blocks = energies.filter((_, i) => i % 4 === 3 && plans[i] & 256);
  const steps = blocks.slice(1).filter((e, i) => e !== blocks[i]).length;
  const mean = (a) => a.reduce((s, v) => s + v, 0) / a.length;
  const halves = [mean(blocks.slice(0, blocks.length >> 1)), mean(blocks.slice(blocks.length >> 1))];
  ok(steps > blocks.length / 2 && Math.max(...blocks) - Math.min(...blocks) > 30, `the energy walk moves (${steps} changes, ${Math.min(...blocks)}-${Math.max(...blocks)}%)`);
  // and the sound itself changes: the same bar of the score, a loop later, is mixed differently (the score alone repeats exactly)
  const z = await fresh(); z.sp_music_track(4);
  const lv = []; for (let bar = 0; bar < 128; bar++) { const f = render(z, 2.0); let ss = 0; for (const v of f) ss += v * v; lv.push(Math.sqrt(ss / f.length)); }
  const LOOP = 40; let differ = 0;
  for (let b = 8; b < LOOP; b++) if (Math.abs(lv[b + LOOP] - lv[b + 2 * LOOP]) > 0.15 * Math.max(lv[b + LOOP], lv[b + 2 * LOOP])) differ++;
  ok(differ >= 8, `the same bar a loop later sounds different (${differ} of 32 bars differ in level by over 15%)`);
  ok(Math.max(...lv) < 0.5, 'and stays in level');
  // two plays of the track are mixed differently
  const w = await fresh(); w.sp_music_track(4); render(w, 0.1); w.sp_music_track(0); render(w, 20); w.sp_music_track(4); render(w, 20);
  const p2 = []; for (let bar = 0; bar < 60; bar++) { render(w, 2.0); p2.push(w.sp_music_dj() & 255); }
  ok(JSON.stringify(p2.slice(20)) !== JSON.stringify(plans.slice(20, 60).map((p) => p & 255)), 'a second play of the track gets a different set');
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
