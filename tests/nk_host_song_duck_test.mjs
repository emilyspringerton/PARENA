// tests/nk_host_song_duck_test.mjs -- the page host makes room in the zone music for a bard's song (nk_host_survival.prn
// surv-music-duck! / surv-song-fade-in!): the music crossfades down as the song comes in, stays down under the melody, and crossfades
// back under the song's tail. Runs the GENERATED functions out of nk-host.js against a fake WebAudio AudioParam that evaluates the
// automation timeline the way the spec does (setValueAtTime steps, linearRampToValueAtTime ramps from the previous event).
//   node tests/nk_host_song_duck_test.mjs <nk-host.js>
import fs from 'node:fs';
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };
const js = fs.readFileSync(process.argv[2], 'utf8');

// pull the two functions and the constants they read out of the generated module
const fn = (name) => { const i = js.indexOf(`export function ${name}(`); if (i < 0) throw new Error(`${name} not in the host`);
  let d = 0, j = js.indexOf('{', i); for (; j < js.length; j++) { if (js[j] === '{') d++; else if (js[j] === '}' && --d === 0) break; }
  return js.slice(i + 'export '.length, j + 1); };
const cst = (name) => { const m = js.match(new RegExp(`let ${name}\\s*=\\s*([0-9.]+)`)); if (!m) throw new Error(`${name} not in the host`); return `const ${name} = ${m[1]};`; };
const consts = ['survMusLevel', 'survSongLevel', 'survDuckLevel', 'survDuckIn', 'survSongIn', 'survDuckOut', 'survDuckBack'];
const mod = new Function(`${consts.map(cst).join('\n')}\n${fn('survMusicDuckBang')}\n${fn('survSongFadeInBang')}\n` +
  `return { duck: survMusicDuckBang, fadeIn: survSongFadeInBang, C: { ${consts.join(', ')} } };`)();
const { C } = mod;

// a fake AudioParam: events sorted by time; value(t) per the Web Audio automation rules this code uses
class Param {
  constructor(v) { this.v0 = v; this.ev = []; }
  get value() { return this.at(this.now ?? 0); }
  setValueAtTime(v, t) { this.ev.push({ k: 'set', v, t }); this.ev.sort((a, b) => a.t - b.t); }
  linearRampToValueAtTime(v, t) { this.ev.push({ k: 'ramp', v, t }); this.ev.sort((a, b) => a.t - b.t); }
  cancelScheduledValues(t) { this.ev = this.ev.filter((e) => e.t < t); }
  at(t) {
    let v = this.v0, pt = 0;
    for (const e of this.ev) {
      if (e.t > t) { if (e.k === 'ramp') return v + (e.v - v) * (t - pt) / (e.t - pt); return v; }
      v = e.v; pt = e.t;
    }
    return v;
  }
}
const near = (a, b) => Math.abs(a - b) < 1e-6;

// one 8 s song at t = 10
const music = new Param(C.survMusLevel), song = new Param(0);
music.now = 10; mod.duck(music, 10, 8); mod.fadeIn(song, 10);
ok(near(music.at(10), C.survMusLevel), 'the music is at full level as the song starts');
ok(music.at(10.25) < C.survMusLevel && music.at(10.25) > C.survDuckLevel, 'it slides down, not cut (a crossfade in)');
ok(near(music.at(10 + C.survDuckIn), C.survDuckLevel), `it is down to ${C.survDuckLevel} after ${C.survDuckIn} s`);
ok(near(song.at(10), 0) && near(song.at(10 + C.survSongIn), C.survSongLevel) && song.at(10.1) > 0, 'the song fades in from silence over the same moment');
ok(near(music.at(15), C.survDuckLevel) && near(music.at(16.4), C.survDuckLevel), 'it stays down under the melody');
const back = 10 + 8 - C.survDuckOut;
ok(music.at(back + C.survDuckBack / 2) > C.survDuckLevel && music.at(back + C.survDuckBack / 2) < C.survMusLevel, 'it rises back under the tail (a crossfade out)');
ok(near(music.at(back + C.survDuckBack), C.survMusLevel) && near(music.at(30), C.survMusLevel), 'and is at full level again after it');

// a second song cuts in halfway up the return: it ducks again from wherever the music is, with no jump
const t2 = back + C.survDuckBack / 2, mid = music.at(t2);
music.now = t2; mod.duck(music, t2, 5);
ok(near(music.at(t2), mid), `a newer song starts its duck from the music's level then (${mid.toFixed(3)}), no jump`);
ok(near(music.at(t2 + C.survDuckIn), C.survDuckLevel), 'and takes it down again');
ok(near(music.at(t2 + 5 + C.survDuckBack + 1), C.survMusLevel), 'the old return is cancelled; the new one brings it back');

// a very short song still gets the whole duck before the return
const m3 = new Param(C.survMusLevel); m3.now = 0; mod.duck(m3, 0, 0.6);
ok(near(m3.at(C.survDuckIn), C.survDuckLevel) && near(m3.at(C.survDuckIn + C.survDuckBack), C.survMusLevel), 'a short song: down, then back, in order');

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
