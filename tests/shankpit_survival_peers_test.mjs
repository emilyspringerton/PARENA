// tests/shankpit_survival_peers_test.mjs -- the other heroes (sv_peers.prn): live in a GFD zone, every hero the server lists in SVPEERS
// is drawn, walks smoothly toward its reports, keeps its slot, leaves when it is no longer listed; offline none are drawn. Plays the page
// host's side of the table by hand, the way nk_host_survival.prn writes it.
//   node tests/shankpit_survival_peers_test.mjs <survival.wasm>
import fs from 'node:fs';
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };
const { instance } = await WebAssembly.instantiate(fs.readFileSync(process.argv[2]), {});
const x = instance.exports; x.sp_init();
let now = 1000;
const dv = () => new DataView(x.memory.buffer);
const frame = (n = 1) => { for (let i = 0; i < n; i++) { now += 16; x.sp_frame(now); } };
const SV = 524288, MB = SV + 12288, P = x.sp_svp_tab();
ok(P === SV + 65536, `the peers table sits at sv-base + 65536 (${P})`);

let seq = 0;
// [key, x, z, level, hp%, flags, targetKey, job, name]
function peers(list) {
  const d = dv();
  list.forEach(([key, px, pz, lv, hp, fl, tk, job, nm], i) => {
    const e = P + 64 + i * 64;
    d.setFloat32(e, px, true); d.setFloat32(e + 4, pz, true); d.setInt32(e + 8, lv, true); d.setInt32(e + 12, hp, true);
    d.setInt32(e + 16, fl, true); d.setInt32(e + 20, key, true); d.setInt32(e + 24, tk, true);
    for (let k = 0; k < 4; k++) d.setUint8(e + 28 + k, k < job.length ? job.charCodeAt(k) : 0);
    for (let k = 0; k < 32; k++) d.setUint8(e + 32 + k, k < nm.length ? nm.charCodeAt(k) : 0);
  });
  d.setInt32(P + 4, list.length, true);
  d.setInt32(P, ++seq, true);
}
const slotOf = (key) => { for (let s = 0; s < 12; s++) if (x.sp_svp_key(s) === key) return s; return -1; };

// a GFD meadow, in a run, but no GFD connection yet: nothing drawn even if the table says so
x.sp_zone(111, 0, 1);
frame(3); x.sp_pointer(320, 204); x.sp_button(0, 1); x.sp_button(0, 0); x.sp_lock(1); frame(240);   // past the countdown
peers([[101, 50, 50, 4, 100, 4, 0, 'RDM', 'Zzzvvi']]);
frame(5);
ok(x.sp_svp_drawn() === 0, 'offline: no peers are drawn');

// the GFD connection comes up
dv().setInt32(MB + 64, 1, true); frame(5);
peers([[101, 50, 50, 4, 100, 4, 0, 'RDM', 'Zzzvvi'], [202, -80, 20, 12, 60, 0, 0, 'WAR', 'Textbound']]);
frame(2);
ok(x.sp_svp_drawn() === 2, `live: both listed heroes are drawn (${x.sp_svp_drawn()})`);
const a = slotOf(101), b = slotOf(202);
ok(a >= 0 && b >= 0 && a !== b, 'each has its own slot');
ok(Math.hypot(x.sp_svp_x(a) - 50, x.sp_svp_z(a) - 50) < 0.5, `a new hero stands where it was reported (${x.sp_svp_x(a).toFixed(1)}, ${x.sp_svp_z(a).toFixed(1)})`);

// it moves: approached smoothly, reached before the next report (15 frames at 4 Hz)
peers([[101, 70, 50, 4, 100, 4, 0, 'RDM', 'Zzzvvi'], [202, -80, 20, 12, 60, 0, 0, 'WAR', 'Textbound']]);
frame(1);
const mid = x.sp_svp_x(a);
ok(mid > 50.5 && mid < 69, `a move is walked, not jumped (${mid.toFixed(1)} after one frame)`);
frame(15);
ok(Math.abs(x.sp_svp_x(a) - 70) < 1, `and reached by the next report (${x.sp_svp_x(a).toFixed(1)})`);
ok(slotOf(101) === a, 'the same hero keeps the same slot across reports');

// a far jump (a teleport, a text player changing rooms) snaps
peers([[101, 70, 50, 4, 100, 4, 0, 'RDM', 'Zzzvvi'], [202, 200, 200, 12, 60, 0, 0, 'WAR', 'Textbound']]);
frame(1);
ok(Math.hypot(x.sp_svp_x(b) - 200, x.sp_svp_z(b) - 200) < 0.5, 'a jump of over 60 units snaps there at once');

// one leaves: its slot is freed; the other stays
peers([[101, 70, 50, 4, 100, 4, 0, 'RDM', 'Zzzvvi']]);
frame(2);
ok(x.sp_svp_drawn() === 1 && slotOf(202) < 0 && slotOf(101) === a, 'a hero no longer listed leaves; the rest stay put');

// casting and KO draw without trouble; an empty list clears
peers([[101, 70, 50, 4, 0, 3, 0, 'RDM', 'Zzzvvi']]); frame(30);
ok(x.sp_svp_drawn() === 1, 'a KO\'d, casting hero is still drawn');
peers([]); frame(2);
ok(x.sp_svp_drawn() === 0, 'an empty SVPEERS: nobody');

// twelve at once, the table's size
peers([...Array(12).keys()].map((i) => [1000 + i, i * 10, 0, 1, 100, 4, 0, 'BLM', `Hero${i}`])); frame(2);
ok(x.sp_svp_drawn() === 12, `twelve heroes, the table's size (${x.sp_svp_drawn()})`);

// leaving the live zone: peers go
dv().setInt32(MB + 64, 0, true); frame(3);
ok(x.sp_svp_drawn() === 0, 'the GFD connection gone: the peers go');

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
