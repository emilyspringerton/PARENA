// dj_tab_browser_test.mjs -- the SHANKPHONE's DJ tab (stdlib/netkit/host/nk_host_dj.prn) in headless Chromium, against the LIVE booth.
//
// Serves the vendored page (SHANKPIT/apps/netkit) with the exact Content-Security-Policy the Android shell sets (MainActivity), then:
// the frame is empty until the tab opens; tapping DJ loads https://mixforge.okemily.com/multiplayer.html into it; the booth's own
// scripts run and its room WebSocket connects (the page shows the room); leaving the tab hides the frame but keeps it loaded (a set on
// air keeps playing); no CSP violations. Not covered: NetkitNative.keepScreenOn (the browser path has no shell). Needs the network.
//
//   NODE_PATH=<dir with playwright> node tests/netkit/dj_tab_browser_test.mjs [<netkit page dir>]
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
const page = await (await browser.newContext()).newPage();
const csp = [], errs = [];
page.on("console", (m) => { if (/Content.Security.Policy|Refused to/i.test(m.text())) csp.push(m.text()); });
page.on("pageerror", (e) => errs.push(String(e)));
await page.goto(BASE + "/index.html");
await page.waitForSelector("#tab-dj");
check("the DJ tab is in the tab bar", await page.isVisible("#tab-dj"));
check("the frame is empty before the tab opens", (await page.getAttribute("#dj-frame", "src")) === null);

await page.click("#tab-dj");
check("the DJ view is shown", await page.isVisible("#view-dj"));
check("the frame points at the live booth", (await page.getAttribute("#dj-frame", "src")) === "https://mixforge.okemily.com/multiplayer.html");
let fr = null;
for (let i = 0; i < 60 && !fr; i++) { fr = page.frames().find((f) => f.url().startsWith("https://mixforge.okemily.com/")); if (!fr) await page.waitForTimeout(250); }
check("the booth loads in the frame", !!fr);
if (fr) {
  await fr.waitForLoadState("load");
  const title = await fr.title();
  check("it is MIXFORGE", /mixforge/i.test(title), title);
  // the room page connects its WebSocket on load; wait for it to say so in its own status text
  let txt = "";
  for (let i = 0; i < 40; i++) { txt = await fr.evaluate(() => document.body.innerText); if (/seat|room|connected|on air/i.test(txt)) break; await page.waitForTimeout(250); }
  check("the booth's room is up (its own UI rendered)", /seat|room/i.test(txt), txt.slice(0, 200));
  const box = await page.locator("#dj-frame").boundingBox();
  check("the frame fills most of the view", box && box.height > 300 && box.width > 600, JSON.stringify(box));
}
await page.screenshot({ path: path.join(process.env.SHOTS || "/tmp", "dj_tab.png") });

await page.click("#tab-garage");
check("leaving hides the DJ view", !(await page.isVisible("#view-dj")));
check("the booth stays loaded behind it", page.frames().some((f) => f.url().startsWith("https://mixforge.okemily.com/")));
await page.click("#tab-dj");
check("coming back doesn't reload it", (await page.getAttribute("#dj-frame", "src")) === "https://mixforge.okemily.com/multiplayer.html");

check("no CSP violations", csp.length === 0, csp.join(" | "));
check("no page errors", errs.length === 0, errs.join(" | "));
await browser.close(); site.close();
console.log(`\ndj_tab_browser_test: ${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
