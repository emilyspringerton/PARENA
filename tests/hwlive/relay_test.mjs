// relay_test.mjs -- Hammer World Live's relay (stdlib/hwlive/relay.prn) against a fake MUD, real WebSocket clients (node's own) and
// a raw socket for the frames a browser would never send. node 22+.
//   node tests/hwlive/relay_test.mjs <relay.mjs>        (scripts/build_hwlive_relay.sh builds it)
import net from "node:net";
import http from "node:http";
import { spawn } from "node:child_process";
import crypto from "node:crypto";

const relayJs = process.argv[2];
if (!relayJs) { console.error("usage: relay_test.mjs <relay.mjs>"); process.exit(2); }
let passed = 0, failed = 0;
const check = (n, ok, d = "") => { if (ok) { passed++; console.log(`PASS: ${n}`); } else { failed++; console.log(`FAIL: ${n} ${d}`); } };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const until = async (f, ms = 3000) => { const t = Date.now(); while (Date.now() - t < ms) { if (await f()) return true; await sleep(20); } return false; };
const freePort = () => new Promise((r) => { const s = net.createServer(); s.listen(0, "127.0.0.1", () => { const p = s.address().port; s.close(() => r(p)); }); });

// ---- the fake MUD: records every connection and the bytes it got; says a banner first ----
const muds = [];
const mudSrv = net.createServer((c) => {
  const m = { c, got: Buffer.alloc(0), closed: false };
  muds.push(m);
  c.on("data", (d) => { m.got = Buffer.concat([m.got, d]); });
  c.on("close", () => { m.closed = true; });
  c.write("Welcome to the fake MUD.\r\nEnter your character name: ");
});
await new Promise((r) => mudSrv.listen(0, "127.0.0.1", r));
const mudPort = mudSrv.address().port;
// ---- a fake Twitch IRC server (plain TCP): records what the relay says, answers JOIN as Twitch does ----
const ircs = [];
const ircSrv = net.createServer((c) => {
  const s = { c, got: "" };
  ircs.push(s);
  c.on("data", (d) => {
    s.got += d;
    const j = /JOIN (#\S+)\r\n/.exec(s.got), n = /NICK (\S+)\r\n/.exec(s.got);
    if (j && n && !s.welcomed) { s.welcomed = true; c.write(`:tmi.twitch.tv 001 ${n[1]} :Welcome, GLHF!\r\n:${n[1]}!${n[1]}@${n[1]}.tmi.twitch.tv JOIN ${j[1]}\r\n`); }
  });
  c.on("error", () => {});
});
await new Promise((r) => ircSrv.listen(0, "127.0.0.1", r));
const wsPort = await freePort(), chatPort = await freePort();
const relay = spawn(process.execPath, [relayJs, "--ws-port", String(wsPort), "--chat-port", String(chatPort), "--mud-host", "127.0.0.1", "--mud-port", String(mudPort), "--hero", "Hammer",
  "--twitch-channel", "#HammerWorldLive", "--irc-host", "127.0.0.1", "--irc-port", String(ircSrv.address().port), "--irc-tls", "0"], { stdio: ["ignore", "pipe", "pipe"] });
let relayLog = "";
relay.stdout.on("data", (d) => { relayLog += d; });
relay.stderr.on("data", (d) => { relayLog += d; });
check("the relay starts and says where it listens", await until(() => /hwlive relay: page ws 127\.0\.0\.1:/.test(relayLog)), relayLog);

// a page: node's WebSocket, recording binary (MUD bytes) and text (JSON events) separately
function openPage() {
  const p = { ws: new WebSocket(`ws://127.0.0.1:${wsPort}/`), bin: Buffer.alloc(0), events: [], closed: null };
  p.ws.binaryType = "arraybuffer";
  p.ws.onmessage = (e) => { if (typeof e.data === "string") p.events.push(JSON.parse(e.data)); else p.bin = Buffer.concat([p.bin, Buffer.from(e.data)]); };
  p.ws.onclose = (e) => { p.closed = e.code; };
  return p;
}
const chatSay = (text) => new Promise((r) => { const c = net.connect(chatPort, "127.0.0.1", () => { c.end(text, r); }); });

// ---- one page, one MUD session ----
const a = openPage();
check("a page connects and the relay opens a MUD session for it", await until(() => muds.length === 1 && a.ws.readyState === 1));
check("the page is told the MUD session is open, and the hero's name", await until(() => a.events.some((e) => e.t === "relay" && e.m === "mud-open" && e.hero === "Hammer")), JSON.stringify(a.events));
check("the MUD's bytes reach the page untouched, as binary", await until(() => a.bin.toString() === "Welcome to the fake MUD.\r\nEnter your character name: "), JSON.stringify(a.bin.toString()));
a.ws.send(new TextEncoder().encode("TwitchChat\r\n"));
a.ws.send("look\r\n");
check("binary and text frames from the page reach the MUD as bytes, in order", await until(() => muds[0].got.toString() === "TwitchChat\r\nlook\r\n"), JSON.stringify(muds[0].got.toString()));
const big1 = Buffer.alloc(3000, 0x61), big2 = crypto.randomBytes(70000);
a.ws.send(big1); a.ws.send(big2);
check("frames with 16-bit and 64-bit lengths (3000 and 70000 bytes) arrive intact", await until(() => muds[0].got.length === 18 + 3000 + 70000) &&
  muds[0].got.subarray(18, 3018).equals(big1) && muds[0].got.subarray(3018).equals(big2), `got ${muds[0].got.length}`);
const down = crypto.randomBytes(200000);
a.bin = Buffer.alloc(0);
muds[0].c.write(down);
check("200 KB from the MUD reaches the page byte for byte", await until(() => a.bin.length === 200000) && a.bin.equals(down), `got ${a.bin.length}`);

// ---- chat ----
await chatSay("emily\tn\r\nviewer_2\tattack worm\n\n   \njust text\n!discord\n");
await until(() => a.events.filter((e) => e.t === "chat").length >= 4);
const chats = a.events.filter((e) => e.t === "chat");
check("chat lines reach the page in order, with their user ('chat' when none)", JSON.stringify(chats.map((e) => [e.u, e.m])) ===
  JSON.stringify([["emily", "n"], ["viewer_2", "attack worm"], ["chat", "just text"], ["chat", "!discord"]]), JSON.stringify(chats));
check("blank chat lines are dropped", chats.length === 4);
const long = "x".repeat(1000);
await chatSay(`someone_with_a_very_long_name_indeed\t${long}\n`);
check("a chat line is cut to 300 characters and a user to 25", await until(() => a.events.some((e) => e.t === "chat" && e.m.length === 300 && e.u.length === 25)));
check("chat never reaches the MUD directly (the page sends it)", !muds[0].got.toString().includes("attack worm"));

// ---- replacing the page ----
const b = openPage();
check("a second page replaces the first: the first is closed with 1001", await until(() => a.closed === 1001), String(a.closed));
check("the first page's MUD session is closed", await until(() => muds[0].closed));
check("the second page gets its own MUD session", await until(() => muds.length === 2 && b.ws.readyState === 1));
await sleep(400);
b.ws.send("score\r\n");
check("the second session survives the first one's late close events and carries bytes", await until(() => muds[1].got.toString() === "score\r\n") && !muds[1].closed && b.ws.readyState === 1);

// ---- the status page ----
const status = await new Promise((r) => http.get(`http://127.0.0.1:${wsPort}/`, (res) => { let s = ""; res.on("data", (d) => { s += d; }); res.on("end", () => r(s)); }));
check("the status page says a page is connected and counts sessions and chat lines", /page connected, MUD open, 2 sessions, 5 chat lines/.test(status), status);

// ---- the MUD ends the session ----
muds[1].c.end("Farewell, adventurer.\r\n");
check("when the MUD closes, the page gets the last bytes and then a close", await until(() => b.closed === 1000) && b.bin.toString().endsWith("Farewell, adventurer.\r\n"), String(b.closed));
await chatSay("late\tlook\n");
await sleep(200);
check("chat with no page is dropped and logged, not queued", /chat dropped \(no page\): late: look/.test(relayLog));

// ---- the page ends the session ----
const c = openPage();
await until(() => muds.length === 3 && c.ws.readyState === 1);
c.ws.close(1000);
check("when the page closes, its MUD session is closed", await until(() => muds[2].closed));

// ---- a frame a browser never sends: unmasked ----
await sleep(100);
const raw = net.connect(wsPort, "127.0.0.1");
await new Promise((r) => raw.on("connect", r));
let rawGot = Buffer.alloc(0), rawClosed = false;
raw.on("data", (d) => { rawGot = Buffer.concat([rawGot, d]); });
raw.on("close", () => { rawClosed = true; });
raw.write("GET / HTTP/1.1\r\nHost: x\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n");
check("the handshake answers RFC 6455's own example key correctly", await until(() => rawGot.toString().includes("Sec-WebSocket-Accept: s3pPLMBiTxaQ9kYGzzhZRbK+xOo=")));
rawGot = Buffer.alloc(0);
raw.write(Buffer.from([0x82, 0x03, 0x61, 0x62, 0x63]));
check("an unmasked frame is refused with close code 1002 and the socket ends", await until(() => rawClosed && rawGot.length >= 4 && rawGot[0] === 0x88 && rawGot.readUInt16BE(2) === 1002), rawGot.toString("hex"));
check("the unmasked bytes never reached the MUD", !muds[muds.length - 1].got.toString().includes("abc"));

// ---- Twitch chat, read anonymously ----
check("the relay logs in to Twitch IRC anonymously and joins the channel (lowercased, one '#')",
  await until(() => ircs.length >= 1 && /NICK justinfan\d+\r\n/.test(ircs[0].got) && /JOIN #hammerworldlive\r\n/.test(ircs[0].got)), ircs[0]?.got);
check("it sends no password or token", !/PASS|oauth/i.test(ircs[0].got));
check("it says it joined", await until(() => /Twitch IRC: joined #hammerworldlive/.test(relayLog)), relayLog.slice(-400));
const d = openPage();
await until(() => d.ws.readyState === 1 && d.events.some((e) => e.m === "mud-open"));
ircs[0].c.write("PING :tmi.twitch.tv\r\n");
check("PING is answered with PONG", await until(() => /PONG :tmi\.twitch\.tv\r\n/.test(ircs[0].got)));
const before = d.events.filter((e) => e.t === "chat").length;
ircs[0].c.write(":viewer_a!viewer_a@viewer_a.tmi.twitch.tv PRIVMSG #hammerworldlive :go north\r\n:viewer_b!viewer_b@viewer_b.tmi.twitch.tv PRIVMSG #hammerworldlive :attack: rat\r");
await sleep(100);
ircs[0].c.write("\n:viewer_c!viewer_c@viewer_c.tmi.twitch.tv PRIVMSG #hammerworldlive :!discord\r\n:tmi.twitch.tv NOTICE * :something else\r\n");
check("Twitch PRIVMSGs reach the page as chat, in order, with the viewer's name (a line split across reads too)",
  await until(() => d.events.filter((e) => e.t === "chat").length >= before + 3) &&
  JSON.stringify(d.events.filter((e) => e.t === "chat").slice(before).map((e) => [e.u, e.m])) ===
  JSON.stringify([["viewer_a", "go north"], ["viewer_b", "attack: rat"], ["viewer_c", "!discord"]]), JSON.stringify(d.events.slice(-4)));
ircs[0].c.destroy();
check("when Twitch drops the connection, the relay reconnects and joins again", await until(() => ircs.length === 2 && /JOIN #hammerworldlive/.test(ircs[1].got), 9000));

check("the relay is still running", relay.exitCode === null);
relay.kill(); mudSrv.close(); ircSrv.close();
console.log(`\n${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
