#!/usr/bin/env bash
# scripts/test_cab_sound.sh -- the cabinets' synthesizer (stdlib/arcade/cab_sound.prn), measured: the pitch of a note, how it fades, which
# side it is on, what a filter leaves, that too much at once stays inside the ceiling. Needs LLVM 18 (as build_level_wasm.sh) and node.
set -euo pipefail
cd "$(dirname "$0")/.."
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
scripts/build_level_wasm.sh stdlib/arcade/cab_sound_test.manifest "$W/t.wasm" >/dev/null
node - "$W/t.wasm" <<'JS'
const fs = require('fs'), x = new WebAssembly.Instance(new WebAssembly.Module(fs.readFileSync(process.argv[2])), {}).exports, R = 22050;
let bad = 0, n = 0; const ok = (c, what) => { n++; if (!c) { bad++; console.log('FAIL', what); } };
const play = (w, sec, fresh = true) => { if (fresh) x.test_start(); x.test_play(w); const L = [], Q = []; for (let k = 0; k < sec * R; k += 512) { const s = new Int16Array(x.memory.buffer, x.level_audio(512), 1024); for (let i = 0; i < 512; i++) { L.push(s[2 * i] / 32000); Q.push(s[2 * i + 1] / 32000); } } return [L, Q]; };
const rms = (a, from, to) => { let s = 0; const i0 = from * R | 0, i1 = to * R | 0; for (let i = i0; i < i1; i++) s += a[i] * a[i]; return Math.sqrt(s / (i1 - i0)); };
const hz = (a, from, to) => { let c = 0; for (let i = from * R | 0; i < (to * R | 0); i++) if (a[i - 1] < 0 && a[i] >= 0) c++; return c / (to - from); };
const at = (a, f, from, to) => { let c = 0, s = 0; const i0 = from * R | 0, i1 = to * R | 0; for (let i = i0; i < i1; i++) { c += a[i] * Math.cos(2 * Math.PI * f * i / R); s += a[i] * Math.sin(2 * Math.PI * f * i / R); } return 2 * Math.hypot(c, s) / (i1 - i0); };
const over = (a, f0, f1) => { let s = 0, k = 0; for (let f = f0; f < f1; f += 37) { s += at(a, f, 0, 0.3) ** 2; k++; } return Math.sqrt(s / k); };
let [L, Q] = play(1, 1.1);
ok(Math.abs(hz(L, 0.01, 0.5) - 440) < 4, 'a 440 is a 440: ' + hz(L, 0.01, 0.5));
ok(Math.abs(rms(L, 0, 0.01) - rms(Q, 0, 0.01)) < 1e-3 && Math.abs(Math.max(...L) - 0.354) < 0.02, 'in the middle both sides have 0.707 of it: ' + Math.max(...L));
ok(Math.abs(at(L, 880, 0, 0.2) / at(L, 440, 0, 0.2)) < 0.03 && at(L, 1320, 0, 0.2) / at(L, 440, 0, 0.2) < 0.03, 'a sine has nothing over it');
const fade = rms(L, 0.5, 0.52) / rms(L, 0, 0.02); ok(Math.abs(Math.log(fade) - 0.5 * Math.log(0.0002)) < 0.3, 'half way there half of the fall: ' + fade);
ok(rms(L, 1.03, 1.1) === 0, 'and then it is over');
[L, Q] = play(2, 0.4); ok(rms(Q, 0, 0.3) === 0 && rms(L, 0, 0.1) > 0.05, 'all of it on the left');
{ const f = at(L, 440, 0, 0.1), h = at(L, 1320, 0, 0.1); ok(Math.abs(h / f - 1 / 3) < 0.04, 'a saw has a third of its third: ' + h / f); }
[L, Q] = play(3, 1); ok(Math.abs(hz(Q, 0.45, 0.55) - 400) < 25 && hz(Q, 0.8, 0.9) > 560, 'it glides up, by the same ratio all the way: ' + hz(Q, 0.45, 0.55)); ok(rms(L, 0, 0.3) === 0, 'all of it on the right');
[L] = play(4, 0.4); ok(over(L, 60, 400) > 12 * over(L, 4000, 8000), 'low: ' + over(L, 60, 400) / over(L, 4000, 8000));
[L] = play(5, 0.4); ok(over(L, 7000, 10000) > 12 * over(L, 100, 1000), 'high: ' + over(L, 7000, 10000) / over(L, 100, 1000));
[L] = play(6, 0.4); ok(over(L, 1700, 2300) > 2.5 * over(L, 100, 500) && over(L, 1700, 2300) > 2 * over(L, 7000, 10000), 'band');
[L] = play(7, 1); ok(rms(L, 0, 0.49) === 0 && rms(L, 0.51, 0.55) > 0.05 && rms(L, 0.78, 0.95) === 0, 'it waits for its moment');
[L, Q] = play(8, 0.5); ok(Math.max(...L.map(Math.abs)) <= 1.0 && rms(L, 0, 0.1) > 0.3, 'far too much stays inside: ' + Math.max(...L.map(Math.abs)));
[L] = play(9, 1); ok(rms(L, 0.4, 0.5) > 3 * rms(L, 0.0, 0.1), 'it swells');
[L] = play(10, 1); ok(Math.abs(rms(L, 0.5, 1) - 0.15) < 0.01 && Math.abs(hz(L, 0.3, 0.9) - 300) < 3, 'what goes on goes on: ' + rms(L, 0.5, 1)); [L] = play(11, 1, false); ok(rms(L, 0.8, 1) < 1e-3, 'until it is told not to');
play(2, 0.1); [L] = play(12, 0.2, false); ok(rms(L, 0.01, 0.2) === 0, 'hush');
{ const a = play(4, 0.2)[0], b = play(4, 0.2)[0]; ok(a.every((v, i) => v === b[i]), 'the same again from the same seed'); }
console.log(`cab_sound: ${n} checks, ${bad} failures`); process.exit(bad ? 1 : 0);
JS
