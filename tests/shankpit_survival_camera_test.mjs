// tests/shankpit_survival_camera_test.mjs -- SURVIVAL's wheel zoom, third-person camera and click to move (sv_camera.prn).
//   node tests/shankpit_survival_camera_test.mjs <survival.wasm>
import fs from 'node:fs';
const wasmPath = process.argv[2];
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };
const { instance } = await WebAssembly.instantiate(fs.readFileSync(wasmPath), {});
const x = instance.exports; x.sp_init();
let now = 1000;
const dv = () => new DataView(x.memory.buffer);
const frame = (n = 1) => { for (let i = 0; i < n; i++) { now += 16; x.sp_frame(now); } };
const gi = (k) => dv().getInt32(135168 + k * 4, true), gf = (k) => dv().getFloat32(135168 + k * 4, true);
const poke = (k, v) => x.sp_t_poke(k, v);
const G = { view: 663, camX: 54, camY: 55, camZ: 56, sy: 57, cy: 58, sp: 59, cp: 60, scale: 61, pitch: 49, yaw: 48, want: 245, arm: 650, target: 651, fp: 652, dest: 653, dx: 654, dz: 655, hyaw: 657 };
const hero = () => [x.sp_player_addr(0)].map((a) => [dv().getFloat32(a + 16, true), dv().getFloat32(a + 24, true)])[0];
const place = (px, pz) => x.sp_t_place(0, px, 6, pz, 0, 0);
const tap = (code) => { x.sp_key(code, 1); frame(1); x.sp_key(code, 0); frame(1); };
// world ground point -> framebuffer pixel, with the engine's own camera numbers (sp_3d project-point)
const pixelOf = (wx, wz, wy = 0) => {
  const dx = wx - gf(G.camX), dy = wy - gf(G.camY), dz = wz - gf(G.camZ), sy = gf(G.sy), cy = gf(G.cy), sp = gf(G.sp), cp = gf(G.cp);
  const cx = dx * cy + dz * sy, cyy = -dx * sy * sp + dy * cp + dz * cy * sp, cz = dx * sy * cp + dy * sp - dz * cy * cp;
  return [Math.round(320 + (cx / cz) * gf(G.scale)), Math.round(180 - (cyy / cz) * gf(G.scale)), cz];
};

frame(3); x.sp_pointer(320, 204); x.sp_button(0, 1); x.sp_button(0, 0); x.sp_lock(1); frame(140);   // PLAY + the countdown
// ---- the default is the top-down view (its controls are checked at the end, on a fresh instance) ----
ok(gi(G.view) === 0 && gi(G.fp) === 0, 'it starts in the top-down view (third person, not first)');
tap(86); frame(60);

// ---- the regular scheme (V), as before ----
ok(gi(G.fp) === 1, 'the regular scheme is first person');
place(0, 0); frame(2);

// click in first person: ignored
x.sp_click(320, 300); frame(1);
ok(gi(G.dest) === 0, 'first person: a click sets no destination (the mouse is aiming)');

// the wheel: zoom out leaves first person; the camera moves behind and above the hero
x.sp_zoom(-1); frame(60);
ok(gi(G.fp) === 0 && gi(G.arm) > 1500, `one wheel notch out: third person (arm ${gi(G.arm)} milli)`);
ok(gf(G.pitch) <= -10, `it looks down at the hero (pitch ${gf(G.pitch).toFixed(0)})`);
for (let i = 0; i < 6; i++) { x.sp_zoom(-1); frame(2); }
frame(120);
const farArm = gi(G.arm);
ok(farArm > 20000 && farArm <= 40000, `more notches zoom further out, capped (${(farArm / 1000).toFixed(1)} units)`);
const [hx0, hz0] = hero();
ok(Math.hypot(gf(G.camX) - hx0, gf(G.camZ) - hz0) > 8 && gf(G.camY) > 8, 'the camera sits well behind and above the hero');
x.sp_zoom(1); frame(120);
ok(gi(G.arm) < farArm, 'the wheel the other way zooms back in');

// click to move: a ground point in the plaza
frame(30);
const target = [30, -25];
const [px, py, cz] = pixelOf(...target);
ok(cz > 0 && px > 0 && px < 640 && py > 0 && py < 360, `the target is on screen (${px}, ${py})`);
x.sp_click(px, py); frame(1);
ok(gi(G.dest) === 1 && Math.hypot(gf(G.dx) - target[0], gf(G.dz) - target[1]) < 2.5, `a left click on the ground sets the destination (${gf(G.dx).toFixed(1)}, ${gf(G.dz).toFixed(1)})`);
const d0 = Math.hypot(target[0] - hero()[0], target[1] - hero()[1]);
frame(120);
const d1 = Math.hypot(target[0] - hero()[0], target[1] - hero()[1]);
ok(d1 < d0 * 0.5, `the hero walks there (${d0.toFixed(1)} -> ${d1.toFixed(1)} units away)`);
frame(300);
console.log('info: hero', hero().map((v) => v.toFixed(1)).join(','), 'dest', gi(G.dest));
ok(Math.hypot(target[0] - hero()[0], target[1] - hero()[1]) < 1.5 && gi(G.dest) === 0, 'it arrives and the destination clears');

// sky: like WoW, it still walks that way (founder 2026-12-03: "you can click on a wall or the sky it still works")
x.sp_click(320, 4); frame(1);
ok(gi(G.dest) === 1, 'a click on the sky walks that way');

// WASD cancels
{ const [a, b] = hero(); x.sp_click(...pixelOf(a - 8, b + 6).slice(0, 2)); frame(1); }
ok(gi(G.dest) === 1, 'a new destination');
tap(87); frame(1);
ok(gi(G.dest) === 0, 'W cancels click to move');

// the sniper has a right click: click to move is off
poke(G.want, 4); frame(2);
{ const [a, b] = hero(); x.sp_click(...pixelOf(a + 7, b + 5).slice(0, 2)); frame(1); }
ok(gi(G.dest) === 0, 'with the sniper wanted, click to move is disabled (its right mouse is the scope)');
poke(G.want, 0); frame(2);
{ const [a, b] = hero(); x.sp_click(...pixelOf(a + 7, b + 5).slice(0, 2)); frame(1); }
ok(gi(G.dest) === 1, 'with the knife again it works');

// click a zombie: it becomes the attack target; the hero closes in, faces it and fights
{
  x.sp_t_poke(G.want, 0);
  const [a, b] = hero();
  const zp = [a + 14, b + 2];
  const sa = x.sp_player_addr(1);
  const setI = (off, v) => dv().setInt32(sa + off, v, true), setF = (off, v) => dv().setFloat32(sa + off, v, true);
  x.sp_t_spawn(1, zp[0], 6, zp[1]);
  dv().setInt32(sa + 4, 1, true);     // active
  frame(2);
  const [zx, zy] = (() => { const zy0 = dv().getFloat32(sa + 20, true); const k = pixelOf(dv().getFloat32(sa + 16, true), dv().getFloat32(sa + 24, true), zy0 + 2.0); return [k[0], k[1]]; })();
  x.sp_click(zx, zy); frame(1);
  ok(gi(662) === 2, `a click on a zombie targets it (atk ${gi(662)})`);
  ok(gi(G.dest) === 0, 'and drops any ground destination');
  const d0 = Math.hypot(dv().getFloat32(sa + 16, true) - hero()[0], dv().getFloat32(sa + 24, true) - hero()[1]);
  frame(40);
  ok(Math.hypot(dv().getFloat32(sa + 16, true) - hero()[0], dv().getFloat32(sa + 24, true) - hero()[1]) < d0, 'the hero closes on it');
  tap(87); frame(1);
  ok(gi(662) === 0, 'W drops the attack target');
  dv().setInt32(sa + 4, 0, true);
}

// all the way in: first person, destination dropped
for (let i = 0; i < 12; i++) { x.sp_zoom(1); frame(2); }
frame(150);
ok(gi(G.fp) === 1 && gi(G.dest) === 0, 'zooming all the way in is first person and drops the destination');

// ---- the top-down view, on a fresh instance (founder 2026-12-01: Hammer World Live) ----
{
const { instance: i2 } = await WebAssembly.instantiate(fs.readFileSync(wasmPath), {});
const x = i2.exports; x.sp_init();
const dv = () => new DataView(x.memory.buffer);
const frame = (n = 1) => { for (let i = 0; i < n; i++) { now += 16; x.sp_frame(now); } };
const gi = (k) => dv().getInt32(135168 + k * 4, true), gf = (k) => dv().getFloat32(135168 + k * 4, true);
const hero = () => [x.sp_player_addr(0)].map((a) => [dv().getFloat32(a + 16, true), dv().getFloat32(a + 24, true)])[0];
const place = (px, pz) => x.sp_t_place(0, px, 6, pz, 0, 0);
const tap = (code) => { x.sp_key(code, 1); frame(1); x.sp_key(code, 0); frame(1); };
frame(3); x.sp_pointer(320, 204); x.sp_button(0, 1); x.sp_button(0, 0); x.sp_lock(1); frame(140);
// ---- the top-down view (the default, founder 2026-12-01: Hammer World Live) ----
place(0, 0); frame(30);
ok(Math.abs(gi(G.arm) - 24000) < 1500, `the camera is high and behind (arm ${(gi(G.arm) / 1000).toFixed(1)} units)`);
ok(Math.abs(gf(G.pitch) + 55) < 1, `looking down at the hero (pitch ${gf(G.pitch).toFixed(0)})`);
const hold = (code, n) => { x.sp_key(code, 1); frame(n); x.sp_key(code, 0); frame(1); };
const angd = (a, b) => { const d = ((b - a) % 360 + 540) % 360 - 180; return d; };
{
  const y0 = gf(G.hyaw), [hx, hz] = hero();
  hold(68, 30);   // D (turns right: World of Warcraft's keys)
  const y1 = gf(G.hyaw), [hx1, hz1] = hero();
  ok(angd(y0, y1) < -40, `D turns the hero right (${angd(y0, y1).toFixed(0)} degrees in 0.5 s)`);
  ok(Math.hypot(hx1 - hx, hz1 - hz) < 0.5, 'and does not strafe (the hero stays put)');
  frame(60);
  ok(Math.abs(angd(gf(G.yaw), gf(G.hyaw))) < 3, `the camera follows the turn (camera ${gf(G.yaw).toFixed(0)}, hero ${gf(G.hyaw).toFixed(0)})`);
  hold(65, 30);   // A
  ok(angd(y1, gf(G.hyaw)) > 40, 'A turns the hero left');
}
{
  frame(60);
  const yaw = gf(G.hyaw), r = (-yaw) * Math.PI / 180, fwd = [Math.sin(r), -Math.cos(r)];
  place(0, 0); frame(5);
  hold(87, 40);   // W
  const [a1, b1] = hero();
  ok(a1 * fwd[0] + b1 * fwd[1] > 10, `W walks along the hero's facing (${(a1 * fwd[0] + b1 * fwd[1]).toFixed(1)} units ahead)`);
  place(0, 0); frame(5);
  hold(69, 40);   // E (strafes)
  const [a2, b2] = hero(), side = a2 * fwd[1] - b2 * fwd[0], ahead = a2 * fwd[0] + b2 * fwd[1];
  ok(Math.abs(side) > 8 && Math.abs(ahead) < 2, `E strafes sideways (${side.toFixed(1)} across, ${ahead.toFixed(1)} ahead)`);
  ok(Math.abs(angd(yaw, gf(G.hyaw))) < 1, 'without turning');
  place(0, 0); frame(5);
  hold(81, 40);   // Q
  const [a3, b3] = hero(), side3 = a3 * fwd[1] - b3 * fwd[0];
  ok(Math.sign(side3) === -Math.sign(side) && Math.abs(side3) > 8, `Q strafes the other way (${side3.toFixed(1)})`);
  place(0, 0); frame(5); x.sp_cam_steer(1);
  const y4 = gf(G.hyaw); hold(68, 40); x.sp_cam_steer(0);
  const [a4, b4] = hero(), side4 = a4 * fwd[1] - b4 * fwd[0];
  ok(Math.sign(side4) === Math.sign(side) && Math.abs(side4) > 8 && Math.abs(angd(y4, gf(G.hyaw))) < 1, `while the right button steers, D strafes (${side4.toFixed(1)})`);
}
{ // Num Lock and the arrow keys (founder 2026-12-25)
  const goes = (n = 30) => { const a = hero(); frame(n); const b = hero(); return Math.hypot(b[0] - a[0], b[1] - a[1]); };
  place(0, 0); frame(60); tap(144); const on = goes(); tap(144); frame(20); const off = goes(); ok(on > 8 && off < 0.5, `Num Lock: he goes on by himself (${on.toFixed(1)}), and again: he stops`);
  tap(144); goes(10); tap(83); frame(30); ok(goes() < 0.5, 'S ends it as well');
  place(0, 0); frame(60); let h = gf(G.hyaw), c = gf(G.yaw); hold(39, 30); ok(angd(c, gf(G.yaw)) < -60 && Math.abs(angd(h, gf(G.hyaw))) < 1, `the right arrow turns the camera alone (${angd(c, gf(G.yaw)).toFixed(0)})`);
  const q = gf(G.pitch); hold(38, 10); ok(gf(G.pitch) > q + 8, 'the up arrow tilts it'); hold(40, 10);
  h = gf(G.hyaw); x.sp_key(87, 1); hold(37, 60); ok(Math.abs(angd(h, gf(G.hyaw))) < 1 && Math.abs(angd(gf(G.yaw), h)) > 60, 'he runs straight on while you look round'); frame(120); ok(Math.abs(angd(gf(G.yaw), gf(G.hyaw))) < 3, 'and it comes back behind him'); x.sp_key(87, 0); frame(5);
}
for (let i = 0; i < 12; i++) { x.sp_zoom(1); frame(2); }
frame(120);
ok(gi(G.fp) === 1, `the wheel zooms all the way in to first person, like WoW (arm ${(gi(G.arm) / 1000).toFixed(1)})`);
tap(86); frame(60);
ok(gi(G.view) === 1 && gi(G.fp) === 1, 'V switches to the regular scheme: first person');
tap(86); frame(30);
ok(gi(G.view) === 0 && gi(G.fp) === 0 && Math.abs(gf(G.pitch) + 55) < 1, 'V again: back to the top-down view');
tap(86); frame(60);

}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
