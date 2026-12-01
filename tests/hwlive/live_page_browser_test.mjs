// live_page_browser_test.mjs -- Hammer World Live end to end, on this machine: the stream page (SHANKPIT apps/netkit index.html#live) in
// headless Chromium, the relay (stdlib/hwlive/relay.prn) and a fake MUD that logs a guest in as GoblinFoxDragon does (main.go: "Enter your
// character name: ", then "Welcome, ..."). A small web server stands in for the box's nginx: the page's files with the Android shell's CSP,
// and /relay passed through to the relay's WebSocket port.
//
// Checks: the page opens the hero's session through the relay by itself and answers the name prompt with the relay's hero; chat lines reach
// the MUD as commands, unvoted and in order; "!" lines do not (ZZZVVIBOT's); a line that arrives before the hero is in the world is dropped
// (it would become the hero's name); when the relay goes away and comes back, the page reconnects by itself.
//
//   NODE_PATH=<dir with playwright> node tests/hwlive/live_page_browser_test.mjs <relay.mjs> [<netkit page dir>]
import http from "node:http";
import net from "node:net";
import fs from "node:fs";
import path from "node:path";
import { spawn } from "node:child_process";
import { fileURLToPath } from "node:url";
import { createRequire } from "node:module";

const { chromium } = createRequire(import.meta.url)("playwright");
const HERE = path.dirname(fileURLToPath(import.meta.url));
const relayJs = process.argv[2];
if (!relayJs) { console.error("usage: live_page_browser_test.mjs <relay.mjs> [<netkit page dir>]"); process.exit(2); }
const DIR = path.resolve(process.argv[3] || path.join(HERE, "../../../SHANKPIT/apps/netkit"));
// keep in step with SHANKPIT/android-netkit/.../MainActivity.java
const CSP = "default-src 'none'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; " +
  "connect-src 'self' wss://wotan.okemily.com; frame-src https://mixforge.okemily.com; base-uri 'none'; form-action 'none'";
const MIME = { ".html": "text/html", ".js": "text/javascript", ".css": "text/css", ".wasm": "application/wasm", ".png": "image/png", ".bin": "application/octet-stream" };

let passed = 0, failed = 0;
const check = (n, ok, d = "") => { if (ok) { passed++; console.log(`PASS: ${n}`); } else { failed++; console.log(`FAIL: ${n} ${d}`); } };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const until = async (f, ms = 8000) => { const t = Date.now(); while (Date.now() - t < ms) { if (await f()) return true; await sleep(50); } return false; };
const freePort = () => new Promise((r) => { const s = net.createServer(); s.listen(0, "127.0.0.1", () => { const p = s.address().port; s.close(() => r(p)); }); });

// ---- the fake MUD: a guest login; the welcome waits until the test lets it through ----
const sessions = [];
let welcomeOpen = false;
const mud = net.createServer((c) => {
  const s = { c, lines: [], name: null, welcomed: false, closed: false };
  sessions.push(s);
  let buf = "";
  c.on("data", (d) => {
    buf += d.toString("latin1");
    let i;
    while ((i = buf.indexOf("\n")) >= 0) {
      const line = buf.slice(0, i).replace(/\r$/, ""); buf = buf.slice(i + 1);
      if (s.name === null) s.name = line; else s.lines.push(line);
    }
  });
  c.on("close", () => { s.closed = true; });
  c.write("Welcome to DragonsNShit MUD.\r\nThis is a GUEST connection: no login, no persistence.\r\nEnter your character name: ");
});
await new Promise((r) => mud.listen(0, "127.0.0.1", r));
const welcome = (s) => { if (s.name !== null && !s.welcomed && !s.closed) { s.welcomed = true; s.c.write(`Welcome, ${s.name}!\r\nTown Square\r\nExits: north south\r\n`); } };
setInterval(() => { if (welcomeOpen) sessions.forEach(welcome); }, 50);

// ---- the relay ----
const wsPort = await freePort(), chatPort = await freePort();
let relay, relayLog = "";
const startRelay = () => {
  relay = spawn(process.execPath, [relayJs, "--ws-port", String(wsPort), "--chat-port", String(chatPort), "--mud-host", "127.0.0.1",
    "--mud-port", String(mud.address().port), "--hero", "Hammer"], { stdio: ["ignore", "pipe", "pipe"] });
  relay.stdout.on("data", (d) => { relayLog += d; });
  relay.stderr.on("data", (d) => { relayLog += d; });
};
startRelay();
await until(() => /hwlive relay: page ws/.test(relayLog));
const chatSay = (text) => new Promise((r) => { const c = net.connect(chatPort, "127.0.0.1", () => { c.end(text, r); }); c.on("error", r); });

// ---- the box's nginx, in small: the page's files, and /relay to the relay ----
const site = http.createServer((req, res) => {
  const u = decodeURIComponent(new URL(req.url, "http://x").pathname);
  const f = path.join(DIR, u === "/" ? "index.html" : u);
  if (!f.startsWith(DIR) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) { res.writeHead(404); res.end(); return; }
  res.writeHead(200, { "content-type": MIME[path.extname(f)] || "application/octet-stream", "content-security-policy": CSP, "cache-control": "no-store" });
  fs.createReadStream(f).pipe(res);
});
site.on("upgrade", (req, sock, head) => {
  if (req.url !== "/relay") { sock.destroy(); return; }
  const up = net.connect(wsPort, "127.0.0.1", () => {
    up.write(`GET / HTTP/1.1\r\n${Object.entries(req.headers).map(([k, v]) => `${k}: ${v}`).join("\r\n")}\r\n\r\n`);
    if (head.length) up.write(head);
    sock.pipe(up); up.pipe(sock);
  });
  up.on("error", () => sock.destroy()); sock.on("error", () => up.destroy());
});
await new Promise((r) => site.listen(0, "127.0.0.1", r));

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
const errs = [], csp = [];
page.on("pageerror", (e) => errs.push(String(e)));
page.on("console", (m) => { if (/Content.Security.Policy|Refused to/i.test(m.text())) csp.push(m.text()); });
await page.goto(`http://127.0.0.1:${site.address().port}/index.html#live`);

check("the stream page opens the hero's session through the relay by itself", await until(() => sessions.length === 1, 20000), relayLog);
check("it answers the MUD's name prompt with the relay's hero", await until(() => sessions[0].name === "Hammer"), String(sessions[0]?.name));
await chatSay("early_bird\tnorth\n");
await sleep(800);
welcomeOpen = true;
await until(() => sessions[0].welcomed);
await sleep(800);
check("a chat line from before the hero is in the world is dropped, not sent", !sessions[0].lines.includes("north"), JSON.stringify(sessions[0].lines));

const cmds = (s) => s.lines.filter((l) => !/^sv/i.test(l));   // the page's own wire commands (svroster on, svpos ...) are not chat
await chatSay("emily\tn\nviewer_2\tattack worm\nzzz\t!discord\nviewer_3\t/cast cure\n  \nemily\tlook\n");
check("chat lines reach the MUD as commands, in order; '!' lines stay with ZZZVVIBOT", await until(() => cmds(sessions[0]).length >= 4) &&
  JSON.stringify(cmds(sessions[0])) === JSON.stringify(["n", "attack worm", "cast cure", "look"]), JSON.stringify(cmds(sessions[0])));

// the relay goes away (a restart): the page notices and comes back by itself
relay.kill();
await until(() => sessions[0].closed);
check("the relay going away ends the hero's MUD session", sessions[0].closed);
relayLog = ""; startRelay();
check("the page reconnects through the restarted relay and names the hero again", await until(() => sessions.length === 2 && sessions[1].name === "Hammer", 15000),
  `${sessions.length} sessions`);
await until(() => sessions[1].welcomed);
await sleep(500);
await chatSay("emily\tsouth\n");
check("chat drives the new session", await until(() => cmds(sessions[1]).includes("south")), JSON.stringify(cmds(sessions[1])));

check("no page errors", errs.length === 0, errs.join(" | "));
check("no CSP violations (the relay is same-origin: 'self')", csp.length === 0, csp.join(" | "));
await browser.close(); relay.kill(); mud.close(); site.close();
console.log(`\n${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
