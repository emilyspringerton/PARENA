// survival_music_browser_test.mjs -- Kikoryu's zone music on the SHANKPHONE page (nk_host_survival.prn surv-music-sync!, the music itself
// stdlib/shankpit_survival/sv_music.prn) in headless Chromium, with the Android shell's Content-Security-Policy.
//
// Opens SURVIVAL, taps the game (the AudioContext starts on the player's input, as WebViews require) and watches WebAudio: the music arrives
// as 4096-frame blocks at 22050 Hz scheduled back to back on the context's clock (no gaps, no overlaps), kept ahead of the playhead, not
// silent; leaving the view stops it. Not covered: what it sounds like (tests/shankpit_survival_music_test.mjs checks the notes and levels).
//
//   NODE_PATH=<dir with playwright> node tests/netkit/survival_music_browser_test.mjs [<netkit page dir>]
import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { createRequire } from "node:module";

const { chromium } = createRequire(import.meta.url)("playwright");
const HERE = path.dirname(fileURLToPath(import.meta.url));
const DIR = path.resolve(process.argv[2] || path.join(HERE, "../../../SHANKPIT/apps/netkit"));
// keep in step with SHANKPIT/android-netkit/.../MainActivity.java
const CSP = "default-src 'none'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; " +
  "connect-src 'self' wss://wotan.okemily.com; frame-src https://mixforge.okemily.com; base-uri 'none'; form-action 'none'";
const MIME = { ".html": "text/html", ".js": "text/javascript", ".css": "text/css", ".wasm": "application/wasm", ".png": "image/png", ".bin": "application/octet-stream" };
const site = http.createServer((req, res) => {
  const u = decodeURIComponent(new URL(req.url, "http://x").pathname);
  const f = path.join(DIR, u === "/" ? "index.html" : u);
  if (!f.startsWith(DIR) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) { res.writeHead(404); res.end(); return; }
  res.writeHead(200, { "content-type": MIME[path.extname(f)] || "application/octet-stream", "content-security-policy": CSP, "cache-control": "no-store" });
  fs.createReadStream(f).pipe(res);
});
await new Promise((r) => site.listen(0, "127.0.0.1", r));
const BASE = `http://127.0.0.1:${site.address().port}`;

let passed = 0, failed = 0;
const check = (n, ok, d = "") => { if (ok) { passed++; console.log(`  ok   ${n}`); } else { failed++; console.error(`  FAIL ${n} ${d}`); } };

const browser = await chromium.launch({ args: ["--autoplay-policy=no-user-gesture-required"] });
const ctx = await browser.newContext();
// record every buffer the page starts: its length, rate, start time, loudness, and the context's clock at that moment
await ctx.addInitScript(() => {
  window.__starts = [];
  const start = AudioBufferSourceNode.prototype.start;
  AudioBufferSourceNode.prototype.start = function (when = 0, ...rest) {
    const b = this.buffer, c = b ? b.getChannelData(0) : null;
    let ss = 0; if (c) for (let i = 0; i < c.length; i++) ss += c[i] * c[i];
    window.__starts.push({ when, frames: b ? b.length : 0, rate: b ? b.sampleRate : 0, rms: c ? Math.sqrt(ss / c.length) : 0, now: this.context.currentTime });
    return start.call(this, when, ...rest);
  };
});
const page = await ctx.newPage();
const csp = [], errs = [];
page.on("console", (m) => { if (/Content.Security.Policy|Refused to/i.test(m.text())) csp.push(m.text()); });
page.on("pageerror", (e) => errs.push(String(e)));
await page.goto(BASE + "/index.html");
await page.click("#tab-survival");
await page.waitForFunction(() => document.querySelector("#sv-canvas") && document.querySelector("#sv-canvas").width > 0, null, { timeout: 20000 });
await page.waitForTimeout(1500);
await page.click("#sv-canvas", { position: { x: 50, y: 50 } });
await page.waitForTimeout(4000);

const music = (await page.evaluate(() => window.__starts)).filter((s) => s.frames === 4096);
check("the music streams in 4096-frame blocks at 22050 Hz", music.length >= 15 && music.every((s) => s.rate === 22050), `${music.length} blocks`);
const gaps = music.slice(1).map((s, i) => s.when - (music[i].when + 4096 / 22050));
check("each block starts exactly where the one before ends (gapless)", gaps.length > 0 && gaps.every((g) => Math.abs(g) < 1e-6), JSON.stringify(gaps.filter((g) => Math.abs(g) >= 1e-6).slice(0, 5)));
check("every block is scheduled ahead of the playhead", music.every((s) => s.when >= s.now), JSON.stringify(music.find((s) => s.when < s.now)));
const ahead = music[music.length - 1].when + 4096 / 22050 - music[music.length - 1].now;
check("about half a second is kept queued", ahead > 0.3 && ahead < 1.0, ahead.toFixed(3));
check("the title's music is not silence", music.slice(-10).some((s) => s.rms > 0.005), music.slice(-10).map((s) => s.rms.toFixed(3)).join(" "));

await page.click("#tab-garage");
await page.waitForTimeout(300);
const n0 = (await page.evaluate(() => window.__starts.length));
await page.waitForTimeout(1500);
check("leaving SURVIVAL stops the music", (await page.evaluate(() => window.__starts.length)) === n0);

check("no CSP violations", csp.length === 0, csp.join(" | "));
check("no page errors", errs.length === 0, errs.join(" | "));
await browser.close(); site.close();
console.log(`\nsurvival_music_browser_test: ${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
