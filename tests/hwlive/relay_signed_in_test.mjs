// relay_signed_in_test.mjs -- the relay's signed-in MUD mode (--mud-ws): it signs in to IDUNA as the hero's agent, opens the MUD's
// browser door and sends {"token":...} first, then moves bytes as in guest mode. A fake IDUNA and a fake door (a minimal RFC 6455
// server) stand in for the real ones. node 22+.
//   node tests/hwlive/relay_signed_in_test.mjs <relay.mjs>
import net from "node:net";
import http from "node:http";
import crypto from "node:crypto";
import { spawn } from "node:child_process";

const relayJs = process.argv[2];
if (!relayJs) { console.error("usage: relay_signed_in_test.mjs <relay.mjs>"); process.exit(2); }
let passed = 0, failed = 0;
const check = (n, ok, d = "") => { if (ok) { passed++; console.log(`PASS: ${n}`); } else { failed++; console.log(`FAIL: ${n} ${d}`); } };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const until = async (f, ms = 4000) => { const t = Date.now(); while (Date.now() - t < ms) { if (await f()) return true; await sleep(20); } return false; };
const freePort = () => new Promise((r) => { const s = net.createServer(); s.listen(0, "127.0.0.1", () => { const p = s.address().port; s.close(() => r(p)); }); });

// ---- fake IDUNA: POST /api/v1/auth/agent ----
const signIns = [];
let idunaRefuses = false;
const iduna = http.createServer((req, res) => {
  let body = "";
  req.on("data", (d) => { body += d; });
  req.on("end", () => {
    signIns.push({ path: req.url, method: req.method, body });
    if (idunaRefuses) { res.writeHead(401, { "content-type": "application/json" }); res.end('{"code":"AGENT_AUTH_FAILED"}'); return; }
    res.writeHead(200, { "content-type": "application/json" });
    res.end(JSON.stringify({ access_token: `tok-${signIns.length}`, token_type: "Bearer" }));
  });
});
await new Promise((r) => iduna.listen(0, "127.0.0.1", r));

// ---- fake MUD browser door: records each session's messages (first one should be the token) ----
const doors = [];
const serverFrame = (op, payload) => {
  const n = payload.length;
  const h = n < 126 ? Buffer.from([0x80 | op, n]) : Buffer.from([0x80 | op, 126, n >> 8, n & 255]);
  return Buffer.concat([h, payload]);
};
const door = http.createServer();
door.on("upgrade", (req, sock) => {
  const d = { sock, msgs: [], closed: false, path: req.url, origin: req.headers.origin, buf: Buffer.alloc(0) };
  doors.push(d);
  const accept = crypto.createHash("sha1").update(req.headers["sec-websocket-key"] + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").digest("base64");
  sock.write(`HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ${accept}\r\n\r\n`);
  sock.on("data", (c) => {
    d.buf = Buffer.concat([d.buf, c]);
    for (;;) {
      const b = d.buf;
      if (b.length < 2) break;
      let len = b[1] & 127, off = 2;
      if (len === 126) { if (b.length < 4) break; len = b.readUInt16BE(2); off = 4; }
      if (b.length < off + 4 + len) break;
      const mask = b.subarray(off, off + 4), p = Buffer.from(b.subarray(off + 4, off + 4 + len));
      for (let i = 0; i < len; i++) p[i] ^= mask[i & 3];
      d.buf = b.subarray(off + 4 + len);
      if ((b[0] & 15) === 8) { d.closed = true; sock.end(); return; }
      d.msgs.push(p.toString());
    }
  });
  sock.on("close", () => { d.closed = true; });
  sock.on("error", () => {});
});
door.send = (d, s) => d.sock.write(serverFrame(1, Buffer.from(s)));
door.closeWith = (d, code) => { const b = Buffer.alloc(2); b.writeUInt16BE(code); d.sock.write(serverFrame(8, b)); d.sock.end(); };
await new Promise((r) => door.listen(0, "127.0.0.1", r));

const wsPort = await freePort(), chatPort = await freePort();
const SECRET = "s3cr3t-hero-agent-value";
const relay = spawn(process.execPath, [relayJs, "--ws-port", String(wsPort), "--chat-port", String(chatPort), "--hero", "Hamr",
  "--mud-ws", `ws://127.0.0.1:${door.address().port}/ws`, "--iduna", `http://127.0.0.1:${iduna.address().port}`],
  { stdio: ["ignore", "pipe", "pipe"], env: { ...process.env, HWLIVE_AGENT_NAME: "HWLIVE-HERO", HWLIVE_AGENT_SECRET: SECRET } });
let relayLog = "";
relay.stdout.on("data", (d) => { relayLog += d; });
relay.stderr.on("data", (d) => { relayLog += d; });
check("the relay starts in signed-in mode and names the agent", await until(() => /signed in as HWLIVE-HERO/.test(relayLog)), relayLog);

function openPage() {
  const p = { ws: new WebSocket(`ws://127.0.0.1:${wsPort}/`), bin: Buffer.alloc(0), events: [], closed: null };
  p.ws.binaryType = "arraybuffer";
  p.ws.onmessage = (e) => { if (typeof e.data === "string") p.events.push(JSON.parse(e.data)); else p.bin = Buffer.concat([p.bin, Buffer.from(e.data)]); };
  p.ws.onclose = (e) => { p.closed = e.code; };
  return p;
}

// ---- a page: sign in, open the door, token first ----
const a = openPage();
check("a page makes the relay sign in to IDUNA as the hero's agent", await until(() => signIns.length === 1));
const si = JSON.parse(signIns[0].body || "{}");
check("the sign-in is POST /api/v1/auth/agent with the agent's name and secret from the environment",
  signIns[0].method === "POST" && signIns[0].path === "/api/v1/auth/agent" && si.agent_name === "HWLIVE-HERO" && si.agent_secret === SECRET, JSON.stringify(signIns[0]));
check("then it opens the MUD door at its path", await until(() => doors.length === 1 && doors[0].path === "/ws"));
check("the door's first message is exactly {\"token\":...} with IDUNA's token", await until(() => doors[0].msgs[0] === '{"token":"tok-1"}'), JSON.stringify(doors[0]?.msgs));
check("the page is told the session is open, with the hero", await until(() => a.events.some((e) => e.m === "mud-open" && e.hero === "Hamr")));
door.send(doors[0], "Choose a permanent character name.\r\nName: ");
check("the door's text reaches the page as binary bytes", await until(() => a.bin.toString() === "Choose a permanent character name.\r\nName: "), JSON.stringify(a.bin.toString()));
a.ws.send("Hamr\r\n");
a.ws.send(new TextEncoder().encode("look\r\n"));
check("the page's bytes reach the door after the token, in order", await until(() => doors[0].msgs.slice(1).join("") === "Hamr\r\nlook\r\n"), JSON.stringify(doors[0].msgs));
check("the secret never appears in the relay's log", !relayLog.includes(SECRET));
check("the token never appears in the relay's log", !relayLog.includes("tok-1"));

// ---- a new page gets a fresh token, and the old door session is closed ----
const b = openPage();
check("a replacing page signs in again", await until(() => signIns.length === 2));
check("the old door session is closed", await until(() => doors[0].closed));
check("the new door session gets the fresh token", await until(() => doors.length === 2 && doors[1].msgs[0] === '{"token":"tok-2"}'), JSON.stringify(doors[1]?.msgs));

// ---- the door refuses the token (4401): the page is closed so it retries ----
door.closeWith(doors[1], 4401);
check("a 4401 from the door closes the page and is logged as a refused token", await until(() => b.closed === 1000 && /IDUNA token was refused/.test(relayLog)), `${b.closed} ${relayLog.slice(-300)}`);

// ---- IDUNA refuses the sign-in: no door, the page is closed 1011 ----
idunaRefuses = true;
const before = doors.length;
const c = openPage();
check("a refused sign-in closes the page with 1011 and opens no door", await until(() => c.closed === 1011) && doors.length === before, `${c.closed} doors=${doors.length}`);
check("the refusal is logged with its HTTP status", /refused the hero's sign-in: HTTP 401/.test(relayLog), relayLog.slice(-300));

// ---- the page goes away mid-sign-in: no door is opened for it ----
idunaRefuses = false;
const slowBefore = doors.length;
const e = openPage();
await until(() => e.ws.readyState === 1);
e.ws.close();
await sleep(500);
check("a page that leaves never leaves a door session behind", doors.slice(slowBefore).every((d) => d.closed), JSON.stringify(doors.slice(slowBefore).map((d) => d.closed)));

check("the relay is still running", relay.exitCode === null);
relay.kill(); iduna.close(); door.close();
console.log(`\n${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
