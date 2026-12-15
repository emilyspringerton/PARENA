// tests/shankpit_survival_actors_test.mjs -- the rest of the server's actor view (sv_actors.prn): live in a GFD zone,
// the actors SVMOBS does not already stand in are drawn here -- the dead, the burrowed, the mob past the nearest-nine
// snapshot, and the townspeople -- while an actor a puppet already owns is left to the puppet path. Read-only: no collision, no targeting.
// Plays the page host's side of the table by hand, the way nk_host_survival.prn writes it from SVACTORS.
//   node tests/shankpit_survival_actors_test.mjs <survival.wasm>
import fs from 'node:fs';
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };
const { instance } = await WebAssembly.instantiate(fs.readFileSync(process.argv[2]), {});
const x = instance.exports; x.sp_init();
let now = 1000;
const dv = () => new DataView(x.memory.buffer);
const frame = (n = 1) => { for (let i = 0; i < n; i++) { now += 16; x.sp_frame(now); } };
const SV = 524288, MB = SV + 12288, A = x.sp_sva_tab(), M = SV + 16384;
ok(A === SV + 98304, `the actors table sits at sv-base + 98304 (${A})`);
ok(x.sp_sva_max() === 128, `it holds 128 actors (${x.sp_sva_max()})`);

let seq = 0;
// [kind, state, x, z, hp, hpmax, key, name, mobkind, flags] -- x/z are already SURVIVAL units; flags 1 = gives quests
function actors(list) {
  const d = dv();
  list.forEach(([kind, state, px, pz, hp, hm, key, nm, mk, flags = 0], i) => {
    const e = A + 64 + i * 96;
    d.setInt32(e, kind, true); d.setInt32(e + 4, state, true);
    d.setFloat32(e + 8, px, true); d.setFloat32(e + 12, 0, true); d.setFloat32(e + 16, pz, true);
    d.setInt32(e + 20, hp, true); d.setInt32(e + 24, hm, true); d.setInt32(e + 28, key, true);
    for (let k = 0; k < 32; k++) d.setUint8(e + 32 + k, k < nm.length ? nm.charCodeAt(k) : 0);
    for (let k = 0; k < 16; k++) d.setUint8(e + 64 + k, k < mk.length ? mk.charCodeAt(k) : 0);
    d.setInt32(e + 80, flags, true);
  });
  d.setInt32(A + 4, list.length, true);
  d.setInt32(A + 8, 111, true);
  d.setInt32(A, ++seq, true);
}

// the SVMOBS snapshot the puppet path owns: keys at entry +20, its live word at table +8
function mobs(keys) {
  const d = dv();
  keys.forEach((k, i) => d.setInt32(M + 64 + i * 96 + 20, k, true));
  d.setInt32(M + 4, keys.length, true);
  d.setInt32(M + 8, keys.length ? 1 : 0, true);
  d.setInt32(M, ++seq, true);
}

const drawn = () => x.sp_sva_drawn();

// a GFD meadow, in a run, but no GFD connection yet: nothing drawn even if the table says so
x.sp_zone(111, 0, 1);
frame(3); x.sp_pointer(320, 204); x.sp_button(0, 1); x.sp_button(0, 0); x.sp_lock(1); frame(240);   // past the countdown
actors([[2, 0, 50, 50, 10, 10, 0x1111, 'Worm', 'worm']]);
frame(5);
ok(drawn() === 0, 'offline: no actors are drawn');

// the GFD connection comes up, but this zone's SVMOBS snapshot has not landed: still nothing (no way to know
// which bodies SVMOBS already stands in)
dv().setInt32(MB + 64, 1, true); frame(5);
ok(drawn() === 0, 'live, but before the zone\'s SVMOBS snapshot: nothing drawn yet');

// the snapshot lands with one puppet; the actor view also lists that mob, a corpse, a burrow, a far-away mob,
// and another hero. Only the ones the puppet path does not own are drawn here.
mobs([0x1111]);
actors([
  [2, 0, 50, 50, 10, 10, 0x1111, 'Worm', 'worm'],        // the puppet's own mob: left to SVMOBS
  [2, 2, -70, 20, 0, 12, 0x2222, 'Rotting Rat', 'rat'], // dead: SVMOBS does not list it
  [2, 3, 90, -40, 8, 8, 0x3333, 'Elder Worm', 'worm'],   // burrowed: only the mound
  [2, 1, 300, 300, 30, 40, 0x4444, 'Far Zombie', 'zombie'], // past the nearest nine
  [1, 0, 10, 10, 100, 100, 0x5555, 'Zzzvvi', ''],        // a hero: SVPEERS owns heroes
]);
frame(2);
ok(x.sp_sva_n() === 5, `all five actors are in the table (${x.sp_sva_n()})`);
ok(x.sp_sva_covered_p(0x1111) !== 0, 'the puppet\'s key is covered');
ok(x.sp_sva_covered_p(0x2222) === 0, 'a corpse\'s key is not covered');
ok(x.sp_sva_drawn() === 3, `only the corpse, the burrow and the far mob are drawn here (${x.sp_sva_drawn()})`);
ok(x.sp_sva_state(1) === 2 && x.sp_sva_state(2) === 3, 'the states survive the table (dead = 2, burrowed = 3)');
ok(x.sp_sva_x(1) === -70 && x.sp_sva_z(1) === 20, 'positions are untouched SURVIVAL units');
ok(x.sp_sva_kind(3) === 2 && x.sp_sva_kind(4) === 1, 'kind survives too (mob = 2, hero = 1)');

// the far mob walks into the snapshot: the puppet path takes it over and this layer lets go
mobs([0x1111, 0x4444]);
frame(2);
ok(x.sp_sva_covered_p(0x4444) !== 0 && x.sp_sva_drawn() === 2, `a mob now in SVMOBS is not drawn twice (${x.sp_sva_drawn()})`);

// the corpse stays: the server still lists it, SVMOBS never will
frame(30);
ok(x.sp_sva_drawn() === 2, 'a corpse and a burrow are still drawn as time passes');

// an empty actor view (the server says nothing is here): nobody extra
actors([]);
frame(2);
ok(x.sp_sva_n() === 0 && x.sp_sva_drawn() === 0, 'an empty SVACTORS: nobody extra');

// the table's size: 128 actors, more than SVMOBS' nine and SVPEERS' twelve together. One puppet snapshot keeps
// the layer live (the zone is a live GFD zone); none of these keys are in it.
mobs([0x9999]);
actors([...Array(140).keys()].map((i) => [2, 0, i * 4, 0, 10, 10, 9000 + i, `Mob${i}`, 'zombie']));
frame(2);
ok(x.sp_sva_n() === 128, `the table clamps to its 128 entries (${x.sp_sva_n()})`);
ok(x.sp_sva_drawn() === 128, `all 128 are drawn (${x.sp_sva_drawn()})`);

// townspeople (kind 3, GoblinFoxDragon npc_actor.go): nothing else stands in for them, so they are always drawn here,
// even with a key SVMOBS happens to hold, and the frame survives drawing them up close (gold plate, no HP bar)
mobs([0x7777]);
actors([
  [3, 0, 12, 8, 0, 0, 0x7777, 'Shipwright Garrow', ''],   // an npc: drawn even though the key is in SVMOBS
  [3, 0, -14, 6, 0, 0, 0x7778, 'Dockwarden Ysolde', ''],
  [2, 2, 30, 30, 0, 10, 0x7779, 'Harbour Crab', 'crab'],   // a corpse beside them, still drawn as before
  [1, 0, 0, 0, 100, 100, 0x777a, 'Zzzvvi', ''],           // a hero: still SVPEERS'
]);
frame(4);
ok(x.sp_sva_kind(0) === 3, `an npc keeps kind 3 (${x.sp_sva_kind(0)})`);
ok(x.sp_sva_drawn() === 3, `both npcs and the corpse are drawn, the hero is not (${x.sp_sva_drawn()})`);
frame(30);
ok(x.sp_sva_drawn() === 3, 'the npcs stay as time passes (they never move or die)');

// townspeople read as people (founder 2026-12-15): a quest giver is flagged (its gold "!"), each one faces the middle of the zone
// until the hero walks up and then turns to the hero, and they are on the minimap
const yawTo = (dx, dz) => { let v = -(Math.atan2(dx, -dz) * 180 / Math.PI); while (v < 0) v += 360; while (v >= 360) v -= 360; return v; };
const yawGap = (a, b) => { let d = Math.abs(a - b) % 360; return d > 180 ? 360 - d : d; };
x.sp_zone_pos(300, 300);
actors([
  [3, 0, 120, 80, 0, 0, 0x7781, 'Rust-Link', '', 1],   // gives quests
  [3, 0, -140, 60, 0, 0, 0x7782, 'Cupcake', '', 0],    // does not
]);
frame(40);
ok(x.sp_sva_quests(0) === 1 && x.sp_sva_quests(1) === 0, `the quest flag survives the table (${x.sp_sva_quests(0)}, ${x.sp_sva_quests(1)})`);
ok(yawGap(x.sp_sva_yaw(0), yawTo(-120, -80)) < 2, `with the hero far off, Rust-Link faces the middle of the zone (${x.sp_sva_yaw(0).toFixed(1)} vs ${yawTo(-120, -80).toFixed(1)})`);
x.sp_zone_pos(120, 110);   // the hero walks up: 30 units in front of Rust-Link
frame(2);
const mid = x.sp_sva_yaw(0);
ok(yawGap(mid, yawTo(-120, -80)) > 2 && yawGap(mid, yawTo(0, 30)) > 2, `Rust-Link eases round rather than snapping (${mid.toFixed(1)})`);
frame(40);
ok(yawGap(x.sp_sva_yaw(0), yawTo(0, 30)) < 2, `then faces the hero (${x.sp_sva_yaw(0).toFixed(1)} vs ${yawTo(0, 30).toFixed(1)})`);
ok(yawGap(x.sp_sva_yaw(1), yawTo(140, -60)) < 2, 'Cupcake, far from the hero, still faces the middle');
// the minimap (sv_minimap.prn: 80 px square at 410,4, the zone's half width 420 -> 37 px): a gold dot at each npc
{
  const fb = new Uint8Array(x.memory.buffer, x.sp_fb_addr(), x.sp_fb_w() * x.sp_fb_h() * 4), W = x.sp_fb_w();
  const isGold = (i) => fb[i] > 230 && fb[i + 1] > 180 && fb[i + 1] < 225 && fb[i + 2] < 110;
  // anywhere in the dot's 5x5 box: the hero's own dot and facing line can overdraw its middle
  const gold = (mx, mz) => { const px = 450 + Math.trunc(mx / 420 * 37), py = 44 - Math.trunc(mz / 420 * 37);
    for (let dy = -2; dy <= 2; dy++) for (let dx = -2; dx <= 2; dx++) if (isGold(((py + dy) * W + px + dx) * 4)) return true;
    return false; };
  ok(gold(120, 80) && gold(-140, 60), 'both townspeople are gold dots on the minimap');
}

// leaving the live zone: they go
dv().setInt32(MB + 64, 0, true); frame(3);
ok(x.sp_sva_drawn() === 0, 'the GFD connection gone: the extra actors go');

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
