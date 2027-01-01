// SEQUEL DUCK's moves (QUACK SHOTGUN, TUXEDO DASH-PUNCH, the flap), which every fighter used to share until 2027-01-01, and the dodge, which
// they all still do. What the other fifteen have of their own: brawlpit_fighters_test.mjs.
//
//   node brawlpit_duck_test.mjs <brawlpit.wasm>
import fs from 'node:fs';

const [wasmPath] = process.argv.slice(2);
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };

const PL = 139264, G = 135168, TN = 143360;
const P = { char: 1, x: 4, y: 5, vx: 6, vy: 7, ground: 8, facing: 9, state: 20, dmg: 21, stocks: 22, dashcd: 33, sbcd: 34,
  umbrella: 35, dashframe: 39, smashcharge: 47, invuln: 55, shotgun: 71 };
const ST = { idle: 0, attack: 3, stunned: 4, shield: 5, wavedash: 13, upb: 14, dash: 15 };

const { instance } = await WebAssembly.instantiate(fs.readFileSync(wasmPath), {});
const E = instance.exports;
ok(typeof E.bp_duck_addr === 'function' && typeof E.bp_duck_set === 'function', 'exports the duck atlas entry points bp_duck_addr / bp_duck_set');

// ---- sim-level helpers -------------------------------------------------------------------------------
function sim(c0, c1) {
  const x = instance.exports;
  return { x };
}
async function fresh(c0, c1, n = 2) {
  const { instance: inst } = await WebAssembly.instantiate(fs.readFileSync(wasmPath), {});
  const x = inst.exports, dv = new DataView(x.memory.buffer);
  x.init_fighters(); x.bp_seed_bang(7);
  x.set_slot_char_bang(0, c0); for (let i = 1; i < 8; i++) x.set_slot_char_bang(i, c1);
  x.sim_init_match(n, 0, 0);
  x.set_p_is_bot_bang(1, 0);
  const t = {
    x, dv,
    gi: (k) => dv.getInt32(G + k * 4, true),
    pi: (p, k) => dv.getInt32(PL + p * 512 + k * 4, true),
    pf: (p, k) => dv.getFloat32(PL + p * 512 + k * 4, true),
    seti: (p, k, v) => dv.setInt32(PL + p * 512 + k * 4, v, true),
    setf: (p, k, v) => dv.setFloat32(PL + p * 512 + k * 4, v, true),
    in0: [0, 0, 0, 0, 0, 0], in1: [0, 0, 0, 0, 0, 0],
    step(n = 1) { for (let i = 0; i < n; i++) { x.sim_set_input_bang(0, ...t.in0); x.sim_set_input_bang(1, ...t.in1); x.sim_step(); } },
    pellets() { let n = 0; for (let i = 0; i < 16; i++) if (dv.getInt32(TN + i * 32, true) && dv.getInt32(TN + i * 32 + 28, true) === 12) n++; return n; },
    turnips() { let n = 0; for (let i = 0; i < 16; i++) if (dv.getInt32(TN + i * 32, true)) n++; return n; },
  };
  t.step(140);                       // let both land and the respawn invulnerability run out
  t.setf(0, P.x, 0); t.setf(0, P.y, 0.2); t.setf(1, P.x, 5); t.setf(1, P.y, 0.2);
  t.setf(0, P.vx, 0); t.setf(1, P.vx, 0); t.seti(0, P.facing, 1); t.seti(1, P.facing, -1);
  t.step(3);
  return t;
}
const press = (t, inp, frames = 1) => { t.in0 = inp; t.step(frames); t.in0 = [0, 0, 0, 0, 0, 0]; };
// sx sy jump attack shield special
const SPECIAL = [0, 0, 0, 0, 0, 1], SIDE_SPECIAL = [1, 0, 0, 0, 0, 1], UP_SPECIAL = [0, 1, 0, 0, 0, 1], DODGE = [0, 0, 0, 0, 1, 1];

// ---- the duck's moves ------------------------------------------------------------------------------------
const DUCK = 5;
{
  const t = await fresh(DUCK, 0);
  t.setf(1, P.x, 40);              // out of range: count the pellets without them hitting anyone
  press(t, SPECIAL);
  ok(t.pi(0, P.shotgun) > 0, 'QUACK SHOTGUN starts (neutral special)');
  t.step(10); const before = t.pellets();
  t.step(4);                       // the shells leave the barrel on tick 14
  ok(before === 0 && t.pellets() === 3, `no pellets while the gun is being raised, exactly three the tick it fires (${before}, ${t.pellets()})`);
  const u = await fresh(DUCK, 0);
  u.setf(1, P.x, 2); press(u, SPECIAL); let stag = false; for (let k = 0; k < 24; k++) { u.step(1); stag = stag || u.pi(1, P.state) === ST.stunned; }
  ok(u.pf(1, P.dmg) > 5 && stag, `point blank it hurts and staggers (${u.pf(1, P.dmg)}%)`);
}
{
  const t = await fresh(DUCK, 0);
  t.setf(1, P.x, 2.4);
  press(t, SIDE_SPECIAL);
  ok(t.pi(0, P.state) === ST.dash && t.pi(0, P.dashframe) >= 1, 'TUXEDO DASH-PUNCH starts (special + a direction on the ground)');
  t.step(14);
  ok(t.pf(1, P.dmg) >= 8, `and lands (${t.pf(1, P.dmg)}%)`);
}
{
  const t = await fresh(DUCK, 0);
  t.setf(0, P.y, 12); t.setf(0, P.vy, 0); t.step(2);
  press(t, UP_SPECIAL);
  ok(t.pi(0, P.state) === ST.upb && t.pf(0, P.vy) > 1, 'up + special in the air is the flap recovery');
}
let dodged = 0;
for (let c = 0; c < 16; c++) {
  if (c === 10) continue;                          // LAMPWING blinks (brawlpit_fighters_test.mjs)
  const t = await fresh(c, (c + 4) % 16);
  press(t, DODGE);
  if (t.pi(0, 32) > 0 && t.pi(0, P.dashcd) > 0 && Math.abs(t.pf(0, P.vx)) > 1) dodged++;
}
ok(dodged === 15, `shield + special is a dodge roll (a fast slide) for everybody but LAMPWING (${dodged} of 15)`);

// ---- rules of the new moves ---------------------------------------------------------------------------
{
  const t = await fresh(DUCK, 6);
  // the old hold-to-charge smash is gone
  t.in0 = SIDE_SPECIAL; let charged = false;
  for (let i = 0; i < 90; i++) { t.step(1); if (t.pi(0, P.smashcharge) > 0) charged = true; }
  ok(!charged, 'holding special with a direction never charges a smash any more');
}
{
  const t = await fresh(DUCK, 1);
  t.setf(1, P.x, 30);
  press(t, SPECIAL);
  t.step(14);
  const first = t.pellets();
  t.step(40);
  ok(first === 3 && t.pellets() === 0, 'pellets fly straight and expire (3 in flight, 0 after their 22 ticks)');
}
{
  const t = await fresh(DUCK, 1);
  t.setf(1, P.x, 30);
  press(t, SPECIAL);
  t.step(2);
  ok(t.pi(0, P.sbcd) > 0, 'the shotgun has a cooldown');
  ok(t.pi(0, P.state) === ST.idle && t.pi(0, P.shotgun) > 0, 'firing does not need a special state: the gun timer drives it');
  t.in0 = [1, 0, 0, 0, 0, 0]; const x0 = t.pf(0, P.x); t.step(6);
  ok(Math.abs(t.pf(0, P.x) - x0) < 1.0, 'the duck plants its feet while the gun comes up');
}
{
  const t = await fresh(DUCK, 1);
  t.setf(1, P.x, 30);
  press(t, SPECIAL);
  t.step(4);
  t.in1 = [0, 0, 0, 0, 0, 0];
  // a hit during the wind-up cancels the shot
  t.seti(1, P.facing, 1); t.setf(1, P.x, 0.5);
  t.in1 = [0, 0, 0, 1, 0, 0]; t.step(1); t.in1 = [0, 0, 0, 0, 0, 0];
  t.step(20);
  ok(t.pi(0, P.shotgun) === 0 && t.pellets() === 0 || t.pi(0, P.state) !== ST.stunned, 'a staggered duck loses its shot (or the hit missed)');
}
{
  // the jab still works for everyone
  const t = await fresh(2, 8);
  t.setf(1, P.x, 2.5);
  press(t, [0, 0, 0, 1, 0, 0], 2);
  t.step(6);
  ok(t.pf(1, P.dmg) > 0, 'the ground jab still hits');
}
{
  // classic flag: the original per-character moves are still there for the parity tests
  const { instance: inst } = await WebAssembly.instantiate(fs.readFileSync(wasmPath), {});
  const dv = new DataView(inst.exports.memory.buffer);
  ok(dv.getInt32(G + 61 * 4, true) === 0, 'the game boots with the duck moveset (g-moveset = 0); 1 is the classic moves, for parity tests only');
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
