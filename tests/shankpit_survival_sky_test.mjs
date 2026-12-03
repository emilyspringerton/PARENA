// tests/shankpit_survival_sky_test.mjs -- Hamr World's atmosphere (stdlib/shankpit_survival/sv_sky.prn): the server's weather
// and the page's clock reach the sky through the mailbox at 0xA0500, the decisions are stdlib/shankpit/sky_rules.prn's, and a
// weather change is published on REFLUX for listeners. Founder 2026-12-03: "GoblinFoxDragon is the server it will own the
// weather events ... just to pass the data to the weather guy from the server".
//   node tests/shankpit_survival_sky_test.mjs <survival.wasm>
import fs from 'node:fs';
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };
const { instance } = await WebAssembly.instantiate(fs.readFileSync(process.argv[2]), {});
const x = instance.exports; x.sp_init();
let now = 1000;
const dv = () => new DataView(x.memory.buffer);
const frame = (n = 1) => { for (let i = 0; i < n; i++) { now += 16; x.sp_frame(now); } };

// the state words (stdlib/shankpit460/sp_mem.prn: G at 0x021000) and the mailbox (stdlib/shankpit_survival/sv_sky.prn)
const G = 135168, AB = 656640;
const g = (k) => dv().getInt32(G + k * 4, true);
const atmo = (o, v) => dv().setInt32(AB + o, v, true);
const SUN = 641, COVER = 642, RAIN = 643, STORM = 644, VIS = 646, PHASE = 640;
// REFLUX's self-hosted ring (stdlib/reflux/reflux_local.prn): +0 total, entries from +64, 64 x 16 bytes
const RX = 655360, RXMAX = 64;
const rxTotal = () => dv().getInt32(RX, true);
const rxEnt = (i) => { const e = RX + 64 + ((i % RXMAX) * 16); const d = dv(); return [d.getInt32(e, true), d.getInt32(e + 4, true), d.getInt32(e + 8, true), d.getInt32(e + 12, true)]; };
// a wall clock whose minute of day is m (sv_sky.prn svk-minute: unix seconds % 1440, one game minute per second)
const clockAt = (m) => (Math.floor(Date.now() / 1000 / 1440) * 1440) + m;

frame(2);

// ---- the clock: day and night are sky_rules' own trapezoid ------------------------------------------------
atmo(16, clockAt(720)); frame(1);   // noon
ok(g(SUN) === 1000, `noon is full daylight (sun ${g(SUN)})`);
atmo(16, clockAt(1320)); frame(1);  // 22:00
ok(g(SUN) === 0, `22:00 has no sun (sun ${g(SUN)})`);
atmo(16, clockAt(420)); frame(1);   // 07:00, on the dawn ramp
ok(g(SUN) === 666, `07:00 is two thirds up the dawn ramp (sun ${g(SUN)}, sky_parity.txt 420 0 21 = 666)`);

// ---- the server's weather: the mailbox is the MUD's four phases -------------------------------------------
atmo(16, clockAt(720));
atmo(4, 2); atmo(0, 1); frame(2);   // GoblinFoxDragon: Rain
ok(g(PHASE) === 2, `the server's Rain is the sky's phase (${g(PHASE)})`);
ok(g(COVER) === 900, `rain covers 900 (${g(COVER)})`);
ok(g(RAIN) === 800, `rain falls at 800 (${g(RAIN)})`);
ok(g(STORM) === 0, `rain is not a storm (${g(STORM)})`);

// ---- a change is published on REFLUX, with the old and new phase -----------------------------------------
atmo(4, 3); atmo(0, 2); frame(2);   // Storm
let changed = null;
for (let i = Math.max(0, rxTotal() - 16); i < rxTotal(); i++) { const [t, a, b] = rxEnt(i); if (t === 102 && b === 3) changed = a; }
ok(changed === 2, `WEATHER_CHANGED(102) carries rain -> storm (${changed})`);
ok(g(STORM) === 900, `a storm's deck is 900 (${g(STORM)})`);

// ---- flat fog: visibility is a distance, and a clear sky draws none -------------------------------------
atmo(4, 4); atmo(0, 3); atmo(16, clockAt(720)); frame(2);   // FOG
ok(g(VIS) === 300, `fog at noon is 300 world units (${g(VIS)}, sky_parity.txt 720 4 53)`);
ok(x.sp_gf(157) === 300 && x.sp_gf(156) === 50, `the distance fog closes to it (${x.sp_gf(156)}..${x.sp_gf(157)})`);
atmo(0, 4); frame(2);                                       // Clear (seq 4)
ok(g(VIS) === 0, `a clear sky has no fog to draw (${g(VIS)})`);
ok(x.sp_gf(157) === 560 && x.sp_gf(156) === 90, `and the engine's own fog comes back (${x.sp_gf(156)}..${x.sp_gf(157)})`);

// ---- night closes the fog in: same weather, no light through it ------------------------------------------
atmo(4, 4); atmo(0, 5); atmo(16, clockAt(0)); frame(2);     // FOG at midnight
ok(g(VIS) === 120, `fog at midnight is 120 units (${g(VIS)}, sky_parity.txt 0 4 4)`);

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
