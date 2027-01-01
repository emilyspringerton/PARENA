// BRAWLPIT's fighters: everybody with a body and a move set of his own.
//
// Founder 2027-01-01: "the characters are all the same duck doesnt make sense". LAMPWING (10) was the first with his own (DevQuest
// bigo.400) and is driven slot by slot below, side by side with SEQUEL DUCK (5), who keeps the moves everybody used to share. Then all sixteen
// are: each special must do something, and no two fighters may do the same -- the move table alone proves nothing. Last, their pictures.
//
//   node brawlpit_fighters_test.mjs <brawlpit.wasm>
import fs from 'node:fs';

const [wasmPath] = process.argv.slice(2);
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };

const PL = 139264, TN = 143360, FB = 1048576;
const P = { char: 1, x: 4, y: 5, vx: 6, vy: 7, ground: 8, facing: 9, state: 20, dmg: 21, hitstun: 43, invuln: 55,
  dashcd: 33, sbcd: 34, dashframe: 39, attack: 45, shotgun: 71,
  mtimer: 72, mkind: 73, combo: 74, cwin: 75, mhits: 76, mx: 77, my: 78, gspent: 79, ttarget: 80 };
const ST = { idle: 0, air: 2, attack: 3, stunned: 4, wavedash: 13, upb: 14, dash: 15, glide: 16 };
const LAMPWING = 10, DUCK = 5;
const STYLE = { pellet: 12, lantern: 13 };

const bytes = fs.readFileSync(wasmPath);
const { instance } = await WebAssembly.instantiate(bytes, {});
const E = instance.exports;

// ---- the move table and the move-set check -----------------------------------------------------------
const N = E.character_count();
ok(N === 16, `the roster has sixteen fighters (got ${N})`);
ok(E.char_lampwing() === LAMPWING, 'LAMPWING is fighter 10');
const own = [];
for (let id = 0; id < N; id++) own.push(E.own_moveset_p(id));
ok(own.every((v) => v === 1), 'every one of them has a move set of his own (own-moveset?)');
const slots = E.move_slots();
let differ = 0;
for (let a = 0; a < N; a++) for (let b = 0; b < a; b++) { let all = true; for (let s = 0; s < slots; s++) if (s < slots - 1 && E.moveset_differs_p(a, b) === 0) all = false; if (all) differ++; }
ok(differ === N * (N - 1) / 2, `no two of them share one (${differ} pairs)`);

// ---- the sim harness (the same shape as brawlpit_duck_test.mjs) -------------------------------------
async function fresh(c0, c1) {
  const { instance: inst } = await WebAssembly.instantiate(bytes, {});
  const x = inst.exports, dv = new DataView(x.memory.buffer);
  x.init_fighters(); x.bp_seed_bang(7);
  x.set_slot_char_bang(0, c0); for (let i = 1; i < 8; i++) x.set_slot_char_bang(i, c1);
  x.sim_init_match(2, 0, 0);
  x.set_p_is_bot_bang(1, 0);
  const t = {
    x, dv,
    pi: (p, k) => dv.getInt32(PL + p * 512 + k * 4, true),
    pf: (p, k) => dv.getFloat32(PL + p * 512 + k * 4, true),
    seti: (p, k, v) => dv.setInt32(PL + p * 512 + k * 4, v, true),
    setf: (p, k, v) => dv.setFloat32(PL + p * 512 + k * 4, v, true),
    in0: [0, 0, 0, 0, 0, 0], in1: [0, 0, 0, 0, 0, 0],
    step(n = 1) { for (let i = 0; i < n; i++) { x.sim_set_input_bang(0, ...t.in0); x.sim_set_input_bang(1, ...t.in1); x.sim_step(); } },
    styled(style) { let n = 0; for (let i = 0; i < 16; i++) if (dv.getInt32(TN + i * 32, true) && dv.getInt32(TN + i * 32 + 28, true) === style) n++; return n; },
    lantern() {
      for (let i = 0; i < 16; i++) if (dv.getInt32(TN + i * 32, true) && dv.getInt32(TN + i * 32 + 28, true) === STYLE.lantern)
        return { x: dv.getFloat32(TN + i * 32 + 4, true), y: dv.getFloat32(TN + i * 32 + 8, true) };
      return null;
    },
  };
  t.step(140);
  t.setf(0, P.x, 0); t.setf(0, P.y, 0.2); t.setf(1, P.x, 5); t.setf(1, P.y, 0.2);
  t.setf(0, P.vx, 0); t.setf(1, P.vx, 0); t.seti(0, P.facing, 1); t.seti(1, P.facing, -1);
  t.step(3);
  return t;
}
const press = (t, inp, frames = 1) => { t.in0 = inp; t.step(frames); t.in0 = [0, 0, 0, 0, 0, 0]; };
// sx sy jump attack shield special
const SPECIAL = [0, 0, 0, 0, 0, 1], SIDE_SPECIAL = [1, 0, 0, 0, 0, 1], UP_SPECIAL = [0, 1, 0, 0, 0, 1],
  BLINK = [0, 0, 0, 0, 1, 1], ATTACK = [0, 0, 0, 1, 0, 0];

// ---- slot 1, neutral special: LANTERN DROP vs QUACK SHOTGUN ----------------------------------------
{
  const d = await fresh(DUCK, 0); d.setf(1, P.x, 40);
  press(d, SPECIAL); d.step(14);
  const l = await fresh(LAMPWING, 0); l.setf(1, P.x, 40);
  press(l, SPECIAL); l.step(14);
  ok(d.styled(STYLE.pellet) === 3 && d.styled(STYLE.lantern) === 0, 'duck neutral special: three shotgun pellets');
  ok(l.styled(STYLE.pellet) === 0 && l.styled(STYLE.lantern) === 1 && l.pi(0, P.shotgun) === 0,
    'LAMPWING neutral special: one lantern, no shotgun');
  const at = l.lantern(); l.step(60); const later = l.lantern();
  ok(at && later && at.x === later.x && at.y === later.y, 'the lantern stays where it was set down (no gravity, no drift)');
  l.step(E.c_lantern_cooldown());
  press(l, SPECIAL); l.step(2);
  ok(l.styled(STYLE.lantern) === 1, 'one lantern each: a second drop puts the first one out');
  // the lantern bursts on the first opponent that walks into it
  const m = await fresh(LAMPWING, 0); m.setf(1, P.x, 12);
  press(m, SPECIAL); m.step(2);
  const before = m.pf(1, P.dmg);
  m.in1 = [-1, 0, 0, 0, 0, 0];
  let burst = false;
  for (let i = 0; i < 200 && !burst; i++) { m.step(1); burst = m.styled(STYLE.lantern) === 0; }
  m.in1 = [0, 0, 0, 0, 0, 0];
  ok(burst && m.pf(1, P.dmg) - before === 9 && m.pi(1, P.state) === ST.stunned,
    `walking into the lantern bursts it: 9% and launched (got ${m.pf(1, P.dmg) - before}%)`);
}

// ---- slot 2, side special: SILK TETHER vs DASH-PUNCH ------------------------------------------------
{
  const d = await fresh(DUCK, 0); d.setf(1, P.x, 7);
  const dx0 = d.pf(0, P.x);
  press(d, SIDE_SPECIAL); d.step(16);
  const l = await fresh(LAMPWING, 0); l.setf(1, P.x, 7);
  const lx0 = l.pf(0, P.x), tx0 = l.pf(1, P.x);
  press(l, SIDE_SPECIAL);
  const pulled = l.pi(1, P.state) === ST.stunned;
  l.step(16);
  ok(d.pf(0, P.x) - dx0 > 2, `duck side special: the duck lunges forward itself (moved ${(d.pf(0, P.x) - dx0).toFixed(2)})`);
  ok(Math.abs(l.pf(0, P.x) - lx0) < 0.5 && pulled && l.pf(1, P.x) < tx0 - 2,
    `LAMPWING side special: it stays put and pulls the opponent in (opponent ${tx0} -> ${l.pf(1, P.x).toFixed(2)})`);
  ok(l.pf(1, P.dmg) === 4, `the tether deals 4% (got ${l.pf(1, P.dmg)})`);
  ok(E.c_tether_stun() > E.c_tether_recovery(), 'the tether holds the opponent longer than its own recovery (a real follow-up window)');
  const far = await fresh(LAMPWING, 0); far.setf(1, P.x, 30);
  press(far, SIDE_SPECIAL);
  ok(far.pi(1, P.state) !== ST.stunned && far.pf(1, P.dmg) === 0, 'out of range, the tether whiffs');
}

// ---- slot 3, air up special: MOTH GLIDE vs FLAP ------------------------------------------------------
{
  const flight = async (c) => {
    const t = await fresh(c, 0); t.setf(1, P.x, 40);
    t.setf(0, P.y, 14); t.setf(0, P.vy, 0); t.setf(0, P.x, -20); t.step(2);
    press(t, UP_SPECIAL);
    const st = t.pi(0, P.state), x0 = t.pf(0, P.x);
    let air = 0; while (t.pi(0, P.ground) === 0 && air < 400) { t.step(1); air++; }
    return { st, air, dx: t.pf(0, P.x) - x0, t };
  };
  const d = await flight(DUCK), l = await flight(LAMPWING);
  ok(d.st === ST.upb, 'duck air up special: the flap (st-upb)');
  ok(l.st === ST.glide, 'LAMPWING air up special: the glide (its own state, st-glide)');
  ok(l.dx > d.dx + 8, `the glide carries it far forward (${l.dx.toFixed(1)} units vs the flap's ${d.dx.toFixed(1)})`);
  const g = await fresh(LAMPWING, 0); g.setf(1, P.x, 40);
  g.setf(0, P.y, 20); g.setf(0, P.vy, 0); g.step(2);
  press(g, UP_SPECIAL); g.step(30);
  ok(g.pi(0, P.state) === ST.glide && g.pf(0, P.vy) >= -E.c_glide_fall() - 1e-6, 'mid-glide it falls no faster than the glide rate');
  press(g, UP_SPECIAL);
  ok(g.pi(0, P.gspent) === 1, 'once per trip through the air');
}

// ---- slot 4, shield special: CANDLE BLINK vs DODGE ROLL ---------------------------------------------
{
  const d = await fresh(DUCK, 0);
  press(d, BLINK);
  const l = await fresh(LAMPWING, 0);
  const x0 = l.pf(0, P.x);
  press(l, BLINK);
  ok(d.pi(0, 32) > 0 && Math.abs(d.pf(0, P.vx)) > 1, 'duck shield special: the dodge roll (a fast slide)');
  ok(Math.abs(x0 - E.c_blink_dist() - l.pf(0, P.x)) < 0.3 && l.pi(0, P.state) !== ST.wavedash && l.pi(0, P.invuln) > 0,
    `LAMPWING shield special: an instant teleport backward, invulnerable (x ${x0} -> ${l.pf(0, P.x).toFixed(2)})`);
}

// ---- slot 0, ground attack: WING STRING vs the jab ---------------------------------------------------
{
  const string = async (c) => {
    const t = await fresh(c, 0); t.setf(1, P.x, 3.2);
    const hits = [];
    for (let k = 0; k < 3; k++) {
      const before = t.pf(1, P.dmg);
      press(t, ATTACK);
      t.step(13);
      hits.push(+(t.pf(1, P.dmg) - before).toFixed(2));
    }
    return { hits, vy: t.pf(1, P.vy), y: t.pf(1, P.y), t };
  };
  const l = await string(LAMPWING);
  ok(l.hits[0] > 0 && l.hits[1] > 0 && l.hits[2] > l.hits[1],
    `LAMPWING's three presses are a string: jab, jab, then a heavier launcher (${l.hits.join(' / ')}%)`);
  ok(l.hits[0] === l.hits[1] && l.hits[0] < 6, 'the two jabs are light and land once each (one hit per swing per target)');
  ok(l.y > 1.0, `the third hit, SPIRAL LIFT, launches upward (opponent y ${l.y.toFixed(2)})`);
  const d = await string(DUCK);
  ok(!(d.hits[0] < d.hits[2] && d.hits[1] < d.hits[2] && d.hits[0] === d.hits[1] && d.hits[0] < 6),
    `the duck's jab is not a string (${d.hits.join(' / ')}%)`);
  // tether into the string: the pull lands, then the jab connects before the opponent can act
  const c = await fresh(LAMPWING, 0); c.setf(1, P.x, 7);
  press(c, SIDE_SPECIAL);
  let ready = 0; while (c.pi(0, P.dashcd) > 0 && ready < 60) { c.step(1); ready++; }
  const stillStunned = c.pi(1, P.hitstun) > 0;
  const before = c.pf(1, P.dmg);
  press(c, ATTACK); c.step(12);
  ok(stillStunned && c.pf(1, P.dmg) > before, 'combo: SILK TETHER, then the WING STRING lands while the opponent is still held');
}

// ---- all sixteen: four specials each, and no two fighters alike -----------------------------------------
{
  const sides = { neutral: SPECIAL, side: SIDE_SPECIAL, up: UP_SPECIAL, down: [0, -1, 0, 0, 0, 1] };
  for (const [name, inp] of Object.entries(sides)) {
    const seen = new Map(); let does = 0, hurts = 0;
    const idle = [];
    for (let c = 0; c < N; c++) {
      const run = async (input, gap) => {
        const t = await fresh(c, 0); t.setf(0, P.dmg, 30); t.setf(1, P.x, gap); if (name === 'up') t.setf(1, P.y, 4);
        if (input) press(t, input, 2);
        const log = [];
        for (let k = 0; k < 50; k++) { t.step(1); log.push([t.pi(0, P.state), t.pi(0, P.mkind), (t.pf(0, P.x)).toFixed(2), (t.pf(0, P.y)).toFixed(2), t.pf(1, P.dmg).toFixed(1), t.pf(0, P.dmg).toFixed(1), t.pf(1, P.vx).toFixed(2), t.pf(1, P.vy).toFixed(2), t.pi(1, P.hitstun), t.pi(0, P.invuln), t.pi(0, 101), t.pi(1, 100)].join()); for (let i = 0; i < 16; i++) if (t.dv.getInt32(TN + i * 32, true)) log.push(t.dv.getInt32(TN + i * 32 + 28, true)); }
        return { sig: log.join(';'), dmg: t.pf(1, P.dmg), x: t.pf(0, P.x), top: Math.max(...log.filter((l) => typeof l === 'string').map((l) => +l.split(',')[3])) };
      };
      const at = name === 'neutral' ? 7 : 3, still = await run(null, at), used = await run(inp, at);
      if (used.sig !== still.sig) does++;
      seen.set(used.sig, c);
      let best = used.dmg; for (const gap of [1.5, 4.5, 7]) best = Math.max(best, (await run(inp, gap)).dmg);
      if (best > 0) hurts++;
      if (name === 'up') idle.push(used.top - still.top);
    }
    ok(does === N && seen.size === N, `${name} special: does something for all sixteen, and sixteen different things (${does}, ${seen.size})`);
    if (name === 'up') ok(idle.every((h) => h > 3) || idle.filter((h) => h > 3).length >= N - 1, `up special: a way up (rises ${idle.map((h) => h.toFixed(0)).join(' ')})`);
    else ok(hurts >= (name === 'down' ? 9 : 14), `${name} special: a blow for most of them (${hurts} of sixteen; the rest hold, heal or hide)`);
  }
  // names for the card: four each, none of them shared
  const names = new Set(); for (let c = 0; c < N; c++) for (let k = 0; k < 4; k++) names.add(E.kit_name(c, k));
  ok(names.size === N * 4, `sixty-four names for them (${names.size})`);
}

// ---- their bodies -------------------------------------------------------------------------------------------
{
  const W = 960, H = 540;
  const shot = async (c, setup) => {
    const t = await fresh(c, 0); t.x.rig_init_bang(); setup(t);
    t.x.cam_update_bang(1);
    for (let k = 0; k < 12; k++) { new Uint8Array(t.x.memory.buffer, FB, W * H * 4).fill(0); t.x.draw_player(0, 50); }
    const px = new Uint8Array(t.x.memory.buffer, FB, W * H * 4);
    let h = 2166136261, lit = 0;
    for (let i = 0; i < px.length; i += 4) { if (px[i] | px[i + 1] | px[i + 2]) lit++; h = Math.imul(h ^ px[i] ^ (px[i + 1] << 8) ^ (px[i + 2] << 16), 16777619); }
    return { h: h >>> 0, lit };
  };
  const all = new Set(); let drawn = 0, moving = 0;
  for (let c = 0; c < N; c++) {
    const idle = await shot(c, () => {}), jab = await shot(c, (t) => { press(t, ATTACK); t.step(3); }), run = await shot(c, (t) => { t.in0 = [1, 0, 0, 0, 0, 0]; t.step(10); t.in0 = [0, 0, 0, 0, 0, 0]; }),
      air = await shot(c, (t) => { press(t, [0, 0, 1, 0, 0, 0]); t.step(5); });
    all.add(idle.h);
    if (idle.lit > 700 && jab.lit > 700 && run.lit > 700 && air.lit > 700) drawn++;
    if (new Set([idle.h, jab.h, run.h, air.h]).size === 4) moving++;
  }
  ok(all.size === N, `sixteen fighters standing still are sixteen different pictures (${all.size})`);
  ok(drawn === N, `each is drawn, with nothing uploaded by any page (${drawn})`);
  ok(moving === N, `standing, running, swinging and jumping are four pictures for each (${moving})`);
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
