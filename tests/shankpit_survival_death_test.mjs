// tests/shankpit_survival_death_test.mjs -- SURVIVAL's end screen (sv_mod.prn mod-end!): a death in a live GoblinFoxDragon zone is the
// MUD's knock-out and shows the server's facts (name, zone, job, level, experience) with a RETURN button; a death in the offline
// zombie city keeps its YOU DIED panel and its run stats. SHANKPIT/docs/2026-12-09/HAMR_DEATH_SCREEN_REPORT.md.
//   node tests/shankpit_survival_death_test.mjs <survival.wasm>
import fs from 'node:fs';
let pass = 0, fail = 0;
const ok = (c, m) => { c ? pass++ : fail++; console.log((c ? 'PASS: ' : 'FAIL: ') + m); };
const wasm = fs.readFileSync(process.argv[2]);
const SV = 524288, MB = SV + 12288;

async function boot() {
  const { instance } = await WebAssembly.instantiate(wasm, {});
  const x = instance.exports; x.sp_init();
  let now = 1000;
  const dv = () => new DataView(x.memory.buffer);
  const h = {
    x, dv,
    frame: (n = 1) => { for (let i = 0; i < n; i++) { now += 16; x.sp_frame(now); } },
    G: (k) => dv().getInt32(135168 + k * 4, true),
    cstr: (a, s, cap) => { const d = dv(); for (let k = 0; k < cap; k++) d.setUint8(a + k, k < s.length ? s.charCodeAt(k) : 0); },
    px: (sx, sy) => { const a = x.sp_fb_addr() + (sy * 640 + sx) * 4, d = dv(); return [d.getUint8(a), d.getUint8(a + 1), d.getUint8(a + 2)]; },
  };
  // count pixels of one colour (within a few levels) inside a rectangle of the framebuffer
  h.count = (x0, y0, x1, y1, [r, g, b]) => {
    let n = 0;
    for (let y = y0; y < y1; y++) for (let xx = x0; xx < x1; xx++) {
      const [pr, pg, pb] = h.px(xx, y);
      if (Math.abs(pr - r) < 6 && Math.abs(pg - g) < 6 && Math.abs(pb - b) < 6) n++;
    }
    return n;
  };
  h.play = () => { h.frame(3); x.sp_pointer(320, 204); x.sp_button(0, 1); x.sp_button(0, 0); x.sp_lock(1); h.frame(160); };
  return h;
}
const CORAL = [226, 120, 100], AMBER = [232, 190, 112], LILAC = [178, 140, 236];
// "KNOCKED OUT" (11 glyphs at scale 2) reaches x 232..408 around the centre 320; "YOU DIED" (8) only 256..384. Its outer columns are the tell.
const titleWings = (h) => h.count(232, 50, 254, 68, CORAL) + h.count(386, 50, 408, 68, CORAL);

// ---- a knock-out in a live GFD zone ------------------------------------------------------------------------------------------------------
{
  const h = await boot(), { x, dv } = h, U = x.sp_svu_tab(), T = x.sp_svm_tab();
  x.sp_zone(111, 0, 1);
  dv().setInt32(MB + 64, 1, true);           // the host has a live GFD link
  h.play();
  h.cstr(SV + 67584, 'Swampville', 64);       // SVZONE's room title (sv_zone.prn svz-name)
  // SVSTAT: hp, hpmax, mp, mpmax, tp, combat, level; job, sub, name; xp 750 / 3000
  [0, 100, 20, 40, 0, 0, 12].forEach((v, i) => dv().setInt32(U + 28 + i * 4, v, true));
  h.cstr(U + 56, 'WAR', 8); h.cstr(U + 64, 'RDM', 8); h.cstr(U + 72, 'Hero', 24);
  dv().setInt32(U + 256, 750, true); dv().setInt32(U + 260, 3000, true);
  dv().setInt32(U + 24, dv().getInt32(U + 24, true) + 1, true);
  dv().setInt32(T + 12, 0, true); dv().setInt32(T + 16, 100, true);   // the server says HP 0
  let t = 0; while (h.G(16) === 1 && t < 400) { h.frame(1); t++; }
  ok(h.G(16) === 2, `the server's HP 0 ends the run in a GFD zone (phase ${h.G(16)} after ${t} frames)`);
  h.frame(30);
  if (process.env.DEATH_PPM) fs.writeFileSync(process.env.DEATH_PPM, Buffer.concat([Buffer.from('P6 640 360 255\n'), Buffer.from([...new Uint8Array(x.memory.buffer, x.sp_fb_addr(), 640 * 360 * 4)].filter((_, i) => i % 4 !== 3))]));
  ok(titleWings(h) > 20, `the title is KNOCKED OUT, not YOU DIED (${titleWings(h)} coral px in its outer columns)`);
  ok(h.count(214, 74, 426, 84, AMBER) > 20, 'the hero\'s name is drawn under the title');
  ok(h.count(380, 88, 428, 106, AMBER) === 0, 'no big amber wave counter where the zombie panel has one');
  ok(h.count(380, 108, 428, 126, AMBER) > 20, 'the level is drawn large, in amber, on the job row');
  const xpBar = h.count(214, 152, 426, 155, LILAC);
  ok(xpBar > 100 && xpBar < 250, `the experience bar is a quarter full: 750 / 3000 (${xpBar} lilac px of ${212 * 3})`);
  // the button still does what AGAIN did: restart the local run, which is what tells the host to send `home`
  const runs = h.G(614);
  x.sp_pointer(320, 260); x.sp_button(0, 1); x.sp_button(0, 0); h.frame(2);
  ok(h.G(16) === 1 && h.G(614) === runs + 1, `RETURN restarts the run and bumps g-sv-runs for the host's \`home\` (${runs} -> ${h.G(614)})`);
}

// ---- a death in the offline zombie city keeps its panel ------------------------------------------------------------------------------
{
  const h = await boot(), { x } = h;
  h.play();
  x.sp_t_place(0, 0, 0, 0, 0, 0);
  let t = 0; while (h.G(16) === 1 && t < 20000) { h.frame(10); t += 10; }
  ok(h.G(16) === 2, 'standing still in the zombie city still ends the run');
  h.frame(30);
  ok(titleWings(h) === 0, `the title is YOU DIED (${titleWings(h)} coral px outside its 8 glyphs)`);
  ok(h.count(380, 88, 428, 106, AMBER) > 20, 'the wave counter is drawn large in amber on the first row, as before');
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
