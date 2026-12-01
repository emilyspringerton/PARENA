// tests/shankpit_survival_srvmob_test.mjs -- SURVIVAL's server mobs (sv_srvmob.prn): live in a GFD zone, every zombie is a puppet of
// a GoblinFoxDragon mob. Plays the page host's side of the table by hand, the way nk_host_survival.prn writes it from SVMOBS.
//   node tests/shankpit_survival_srvmob_test.mjs <survival.wasm>
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const here = path.dirname(fileURLToPath(import.meta.url));
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };
const fields = {};
for (const m of fs.readFileSync(path.join(here, '../stdlib/shankpit460/sp_fields.prn'), 'utf8').matchAll(/\(defn k-([a-z0-9-]+) \[\] : I32 (\d+)\)/g)) fields[m[1]] = +m[2];

const { instance } = await WebAssembly.instantiate(fs.readFileSync(process.argv[2]), {});
const x = instance.exports; x.sp_init();
let now = 1000;
const dv = () => new DataView(x.memory.buffer);
const frame = (n = 1) => { for (let i = 0; i < n; i++) { now += 16; x.sp_frame(now); } };
const pf = (p, k) => dv().getFloat32(x.sp_player_addr(p) + fields[k] * 4, true);
const pi = (p, k) => dv().getInt32(x.sp_player_addr(p) + fields[k] * 4, true);
const setI = (p, k, v) => dv().setInt32(x.sp_player_addr(p) + fields[k] * 4, v, true);
const SV = 524288, MB = SV + 12288, T = x.sp_svm_tab();
const name = (p) => { const b = new Uint8Array(x.memory.buffer, 172032 + p * 32, 32); let s = ''; for (const c of b) { if (!c) break; s += String.fromCharCode(c); } return s; };
const alive = () => { const z = []; for (let p = 1; p <= 9; p++) if (pi(p, 'active') && pi(p, 'state') === 0) z.push(p); return z; };
const slotNamed = (n) => alive().find((p) => name(p) === n);

let seq = 0;
// the host's half: one SVMOBS snapshot into the table (entries: [key, x, z, hp, hpmax, state, name])
function snapshot(ents, live = 1) {
  const d = dv();
  ents.forEach(([key, ex, ez, hp, hpmax, st, nm], i) => {
    const e = T + 64 + i * 96;
    d.setFloat32(e, ex, true); d.setFloat32(e + 4, ez, true); d.setInt32(e + 8, hp, true); d.setInt32(e + 12, hpmax, true);
    d.setInt32(e + 16, st, true); d.setInt32(e + 20, key, true);
    for (let k = 0; k < 32; k++) d.setUint8(e + 32 + k, k < nm.length ? nm.charCodeAt(k) : 0);
  });
  d.setInt32(T + 4, ents.length, true); d.setInt32(T + 8, live, true);
  d.setInt32(T, ++seq, true);
}
const vitals = (hp, hpmax) => { dv().setInt32(T + 12, hp, true); dv().setInt32(T + 16, hpmax, true); };

x.sp_zone(111, 0, 1);                                     // a GFD meadow
dv().setInt32(MB + 64, 1, true);                          // the host: a live GoblinFoxDragon connection
frame(3); x.sp_pointer(320, 204); x.sp_button(0, 1); x.sp_button(0, 0); x.sp_lock(1);
frame(60 * 20);                                           // 20 s: offline this would be two waves of client zombies
ok(alive().length === 0, `live in a GFD zone with no snapshot yet: no client waves (${alive().length} zombies)`);

vitals(90, 90);
snapshot([[11, 120, 0, 40, 50, 0, 'worm'], [22, 0, 240, 90, 90, 0, 'Goblin the Bold']]);
frame(2);
const w = slotNamed('worm'), gb = slotNamed('Goblin the Bold');
ok(alive().length === 2 && w && gb, `the snapshot's two mobs stand on the street (${alive().map(name).join(', ')})`);
ok(w && pi(w, 'color') === 2 && gb && pi(gb, 'color') === 2, 'both are the green zombie (the placeholder model for every kind)');
ok(w && pi(w, 'health') === 80, `the worm's nameplate bar is the server HP 40/50 = 80% (${w && pi(w, 'health')})`);
frame(90);
ok(w && Math.hypot(pf(w, 'x') - 120, pf(w, 'z')) < 3, `a puppet stands where the server says (${w && pf(w, 'x').toFixed(1)}, ${w && pf(w, 'z').toFixed(1)})`);

// the server moves the worm (chasing): the puppet glides there, it does not teleport
snapshot([[11, 60, 0, 40, 50, 1, 'worm'], [22, 0, 240, 90, 90, 0, 'Goblin the Bold']]);
frame(1);
const mid = pf(w, 'x');
ok(mid < 120 && mid > 80, `a new server position is approached smoothly (${mid.toFixed(1)} after one frame)`);
frame(90);
ok(Math.abs(pf(w, 'x') - 60) < 3, `and reached within the 1 Hz snapshot gap (${pf(w, 'x').toFixed(1)})`);
ok(slotNamed('worm') === w, 'the same mob keeps the same puppet across snapshots');

// puppets do not claw: the server deals damage
dv().setFloat32(x.sp_player_addr(0) + fields.x * 4, 60, true); dv().setFloat32(x.sp_player_addr(0) + fields.z * 4, 2, true);
frame(180);
ok(pi(0, 'health') === 100, `a puppet next to the hero for 3 s does no client damage (hero ${pi(0, 'health')})`);
vitals(45, 90); frame(2);
ok(pi(0, 'health') === 50, `the hero's health is the server's HP: 45/90 -> ${pi(0, 'health')}`);

// a client hit never kills a puppet; it asks the server to attack that mob
const a0 = dv().getInt32(T + 32, true);
ok(a0 === 0, `standing among puppets for 5 s without hitting anything posts no attack request (${a0} posted)`);
x.sp_t_poke && 0;
setI(w, 'last-damager', 0);                                // the hero (slot 0) landed it
dv().setInt32(x.sp_player_addr(w) + fields.shield * 4, 5, true); // what a knife / bullet does to its shield
frame(2);
ok(dv().getInt32(T + 32, true) === a0 + 1 && dv().getInt32(T + 36, true) === 11, 'hitting the worm posts an attack request for its key');
ok(pi(w, 'state') === 0 && pi(w, 'health') === 80, 'and the client hit does not hurt it: HP is the server\'s');

// no chaining: only the hero's own hit on the mob it is fighting asks the server for a new fight
const G = (k) => 135168 + k * 4;
frame(40);                                                  // past the 0.5 s same-key guard
let a1 = dv().getInt32(T + 32, true);
setI(gb, 'last-damager', w); setI(gb, 'shield', 5); frame(2);
ok(dv().getInt32(T + 32, true) === a1, 'a puppet knocking into another puppet posts no attack');
dv().setInt32(G(662), w + 1, true);                         // the hero is fighting the worm (a tapped target)
setI(gb, 'last-damager', 0); setI(gb, 'shield', 5); frame(2);
ok(dv().getInt32(T + 32, true) === a1, 'a stray hero hit on another mob while fighting the worm does not switch the server\'s target');
setI(w, 'last-damager', 0); setI(w, 'shield', 5); frame(2);
ok(dv().getInt32(T + 32, true) === a1 + 1 && dv().getInt32(T + 36, true) === 11, 'a hero hit on the worm itself still asks for the worm');
dv().setInt32(G(662), 0, true);

// auto-attack, RTS / FPS style (founder 2026-11-29: "right clicking on mobs has the player run up and start auto attacking ... when in
// range it stops ... via the GFD server"): SVTGT gives the target, reach and kind; the hero runs in and stops; SVSWING is one server swing
for (let i = 0; i < 12; i++) x.sp_zoom(-1);
frame(120);
ok(dv().getInt32(G(652), true) === 0, 'the wheel zooms out to third person');
const sp = (k, v, f = false) => f ? dv().setFloat32(T + k, v, true) : dv().setInt32(T + k, v, true);
const svtgt = (key, reach, kind) => { sp(964, key); sp(968, reach, true); sp(972, kind); sp(960, dv().getInt32(T + 960, true) + 1); };
dv().setFloat32(x.sp_player_addr(0) + fields.x * 4, 60, true); dv().setFloat32(x.sp_player_addr(0) + fields.z * 4, 70, true);
snapshot([[11, 60, 0, 40, 50, 0, 'worm'], [22, 0, 240, 90, 90, 0, 'Goblin the Bold']]);
frame(2);
svtgt(11, 30, 0); frame(2);
ok(dv().getInt32(G(677), true) === 11 && dv().getInt32(G(662), true) === w + 1, 'SVTGT: the worm is the server\'s target and the hero chases it');
ok(dv().getInt32(G(245), true) === 0 && x.mod_unarmed_p(0) !== 0, 'an empty main hand (kind 0) holds the knife slot, drawn as fists');
frame(60 * 4);
const dW = () => Math.hypot(pf(0, 'x') - pf(w, 'x'), pf(0, 'z') - pf(w, 'z'));
ok(dW() <= 8.0 && dW() >= 6.0, `the hero ran up and stopped short of the worm, not on top of it (${dW().toFixed(1)} away, from 70)`);
// personal space (founder 2026-11-30: "we dont want the mob and the player to be standing on top of eachother"): the server says the
// worm is right where the hero stands (it only knew where the hero was) -- the puppet glides up to 6 away and no closer
{
  const hx0 = pf(0, 'x'), hz0 = pf(0, 'z');
  snapshot([[11, hx0 + 0.5, hz0, 40, 50, 0, 'worm'], [22, 0, 240, 90, 90, 0, 'Goblin the Bold']]);
  let closest = 1e9; for (let i = 0; i < 120; i++) { frame(1); closest = Math.min(closest, dW()); }
  ok(closest >= 5.9 && dW() < 6.3, `a mob reported on top of the hero keeps its distance (closest ${closest.toFixed(2)}, now ${dW().toFixed(2)})`);
  snapshot([[11, hx0, hz0, 40, 50, 0, 'worm'], [22, 0, 240, 90, 90, 0, 'Goblin the Bold']]);
  closest = 1e9; for (let i = 0; i < 60; i++) { frame(1); closest = Math.min(closest, dW()); }
  ok(closest >= 5.9, `even dead centre on the hero (closest ${closest.toFixed(2)})`);
  snapshot([[11, 60, 0, 40, 50, 0, 'worm'], [22, 0, 240, 90, 90, 0, 'Goblin the Bold']]);
}
const stopAt = [pf(0, 'x'), pf(0, 'z')]; frame(60);
ok(Math.hypot(pf(0, 'x') - stopAt[0], pf(0, 'z') - stopAt[1]) < 0.5, 'and stays stopped there (the server swings, the hero does not hold fire)');
const a2 = dv().getInt32(T + 32, true);
sp(980, 11); sp(984, 7); sp(988, 1); sp(976, dv().getInt32(T + 976, true) + 1); frame(2);
ok(dv().getInt32(G(681), true) > 50 && dv().getInt32(G(683), true) === 7 && dv().getInt32(G(684), true) === 1, 'SVSWING: the server\'s 7 (a crit) floats over the worm');
ok(pi(0, 'is-shooting') > 0 || pi(0, 'attack-cooldown') > 0, 'and the hero swings once for it');
frame(40);
ok(dv().getInt32(T + 32, true) === a2, 'the hero\'s own swing at the server\'s target posts no new attack (no chat spam)');
sp(980, 11); sp(984, -1); sp(988, 0); sp(976, dv().getInt32(T + 976, true) + 1); frame(2);
ok(dv().getInt32(G(683), true) === -1, 'a server miss shows MISS');
svtgt(11, 250, 2); frame(2);
ok(dv().getInt32(G(245), true) === 4 && x.mod_unarmed_p(0) === 0, 'a ranged main hand (kind 2) takes up the sniper');
svtgt(11, 30, 1); frame(2);
ok(dv().getInt32(G(245), true) === 0 && x.mod_unarmed_p(0) === 0, 'a blade (kind 1) is the knife, not fists');
x.sp_rclick(320, 350); frame(2);
ok(dv().getInt32(T + 32, true) === a2 + 1 && dv().getInt32(T + 36, true) === 0 && dv().getInt32(G(677), true) === 0,
   'a right click on the ground is a move order: the host is asked to stop');
svtgt(11, 30, 1); frame(2);
svtgt(0, 30, 1); frame(2);
ok(dv().getInt32(G(662), true) === 0 && dv().getInt32(G(677), true) === 0, 'SVTGT - (killed, gone, stop): the chase drops');
ok(x.mod_weapon_ok_p(0, 3) === 0 && x.mod_weapon_ok_p(0, 1) === 0 && x.mod_weapon_ok_p(0, 0) !== 0 && x.mod_weapon_ok_p(0, 4) !== 0,
   'in a GFD zone no guns (founder 2026-12-01): only the knife (melee) and the sniper (ranged auto-attack)');

// the server moved the hero (SVPOS)
dv().setFloat32(T + 44, -50, true); dv().setFloat32(T + 48, 30, true); dv().setInt32(T + 40, 1, true);
frame(1);
ok(Math.abs(pf(0, 'x') + 50) < 2 && Math.abs(pf(0, 'z') - 30) < 2, `SVPOS puts the hero where the server says (${pf(0, 'x').toFixed(1)}, ${pf(0, 'z').toFixed(1)})`);

// the worm dies on the server: it leaves the snapshot and falls over here
snapshot([[22, 0, 240, 90, 90, 0, 'Goblin the Bold']]);
frame(2);
ok(pi(w, 'state') !== 0 && alive().length === 1, `a mob gone from the snapshot dies on the street (${alive().map(name).join(', ')})`);

// a zone change: the old zone's puppets go; the new zone's mobs come with their nameplates as soon as its snapshot lands
x.sp_zone(222, 3, 3); dv().setInt32(T + 8, 0, true);
frame(4);
ok(alive().length === 0, 'switching zones clears the old zone\'s mobs');
frame(60 * 10);
ok(alive().length === 0, 'and no client wave appears while the new snapshot is on its way');
snapshot([[33, -100, 50, 20, 20, 0, 'rabbit'], [44, 100, -50, 20, 20, 0, 'rabbit'], [55, 30, 30, 60, 60, 0, 'Hill Beetle']]);
frame(2);
ok(alive().length === 3 && slotNamed('Hill Beetle'), `the new zone's three mobs appear with their names (${alive().map(name).join(', ')})`);

// the server says the hero is down: the run is over (roguelike)
vitals(0, 90); frame(2);
ok(pi(0, 'state') !== 0, 'server HP 0 = the hero dies');

// offline again: back to the client's own waves
const y = (await WebAssembly.instantiate(fs.readFileSync(process.argv[2]), {})).instance.exports;
y.sp_init(); y.sp_zone(111, 0, 1);
let n2 = 1000; const fr2 = (n) => { for (let i = 0; i < n; i++) { n2 += 16; y.sp_frame(n2); } };
fr2(3); y.sp_pointer(320, 204); y.sp_button(0, 1); y.sp_button(0, 0); y.sp_lock(1); fr2(60 * 20);
const dv2 = new DataView(y.memory.buffer); let z2 = 0;
for (let p = 1; p <= 9; p++) if (dv2.getInt32(y.sp_player_addr(p) + fields.active * 4, true) && dv2.getInt32(y.sp_player_addr(p) + fields.state * 4, true) === 0) z2++;
ok(z2 > 0, `offline (no server) the meadow keeps the client's own zombie waves (${z2})`);

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
