// relay_bot_test.mjs -- ZZZVVIBOT: with --bot-token-file the relay posts the MUD's output to Twitch chat as the bot account. A fake
// Twitch (IRC over plain TCP, and the id.twitch.tv validate/token endpoints), a fake MUD and a page stand in. node 22+.
//   node tests/hwlive/relay_bot_test.mjs <relay.mjs>
import net from "node:net";
import http from "node:http";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawn } from "node:child_process";

const relayJs = process.argv[2];
if (!relayJs) { console.error("usage: relay_bot_test.mjs <relay.mjs>"); process.exit(2); }
let passed = 0, failed = 0;
const check = (n, ok, d = "") => { if (ok) { passed++; console.log(`PASS: ${n}`); } else { failed++; console.log(`FAIL: ${n} ${d}`); } };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const until = async (f, ms = 5000) => { const t = Date.now(); while (Date.now() - t < ms) { if (await f()) return true; await sleep(20); } return false; };
const freePort = () => new Promise((r) => { const s = net.createServer(); s.listen(0, "127.0.0.1", () => { const p = s.address().port; s.close(() => r(p)); }); });

// ---- the token file ----
const dir = fs.mkdtempSync(path.join(os.tmpdir(), "hwbot-"));
const tokFile = path.join(dir, "twitch-bot.json");
fs.writeFileSync(tokFile, JSON.stringify({ access_token: "old-access-tok", refresh_token: "refresh-tok-1", scope: ["chat:edit", "chat:read"] }));

// ---- fake id.twitch.tv: the old token is expired (401); the refresh hands out a new one ----
const authCalls = [];
let liveToken = "new-access-tok";
const auth = http.createServer((req, res) => {
  let body = "";
  req.on("data", (d) => { body += d; });
  req.on("end", () => {
    authCalls.push({ path: req.url, method: req.method, authz: req.headers.authorization || "", body });
    if (req.url === "/oauth2/validate") {
      if (req.headers.authorization === `OAuth ${liveToken}`) { res.writeHead(200); res.end(JSON.stringify({ login: "ZzzVvi_Bot", expires_in: 14000 })); }
      else { res.writeHead(401); res.end('{"status":401,"message":"invalid access token"}'); }
    } else if (req.url === "/oauth2/token" && req.method === "POST") {
      res.writeHead(200); res.end(JSON.stringify({ access_token: liveToken, refresh_token: "refresh-tok-2", expires_in: 14000 }));
    } else { res.writeHead(404); res.end(); }
  });
});
await new Promise((r) => auth.listen(0, "127.0.0.1", r));

// ---- fake Twitch IRC: the anonymous reader and the bot each connect ----
const ircs = [];
const ircSrv = net.createServer((c) => {
  const s = { c, got: "" };
  ircs.push(s);
  c.setEncoding("utf8");
  c.on("data", (d) => {
    s.got += d;
    if (/NICK (\S+)\r\n/.test(s.got) && /JOIN #(\S+)\r\n/.test(s.got) && !s.joined) {
      s.joined = true;
      const nick = /NICK (\S+)\r\n/.exec(s.got)[1];
      c.write(`:${nick}!${nick}@${nick}.tmi.twitch.tv JOIN #zzzvvi\r\n`);
    }
  });
  c.on("error", () => {});
});
await new Promise((r) => ircSrv.listen(0, "127.0.0.1", r));
const reader = () => ircs.find((s) => /NICK justinfan/.test(s.got));
const bot = () => ircs.find((s) => /PASS oauth:/.test(s.got));

// ---- fake MUD (guest door) ----
let mudSock = null; let mudGot = "";
const mudSrv = net.createServer((c) => { mudSock = c; c.setEncoding("utf8"); c.on("data", (d) => { mudGot += d; }); c.on("error", () => {}); });
await new Promise((r) => mudSrv.listen(0, "127.0.0.1", r));

const wsPort = await freePort(), chatPort = await freePort();
const relay = spawn(process.execPath, [relayJs, "--ws-port", String(wsPort), "--chat-port", String(chatPort),
  "--mud-host", "127.0.0.1", "--mud-port", String(mudSrv.address().port), "--hero", "Zzzvvi",
  "--twitch-channel", "zzzvvi", "--irc-host", "127.0.0.1", "--irc-port", String(ircSrv.address().port), "--irc-tls", "0",
  "--bot-token-file", tokFile, "--twitch-auth", `http://127.0.0.1:${auth.address().port}`, "--bot-interval", "150"],
  { stdio: ["ignore", "pipe", "pipe"], env: { ...process.env, HWLIVE_TWITCH_CLIENT_ID: "cid-123", HWLIVE_TWITCH_CLIENT_SECRET: "csecret-456" } });
let relayLog = "";
relay.stdout.on("data", (d) => { relayLog += d; });
relay.stderr.on("data", (d) => { relayLog += d; });

// ---- the token: validated, found expired, refreshed with the app's credentials, saved ----
check("the relay checks the saved token with /oauth2/validate", await until(() => authCalls.some((a) => a.path === "/oauth2/validate" && a.authz === "OAuth old-access-tok")), JSON.stringify(authCalls));
const ref = await until(() => authCalls.some((a) => a.path === "/oauth2/token")) && authCalls.find((a) => a.path === "/oauth2/token");
const form = new URLSearchParams(ref ? ref.body : "");
check("an expired token is refreshed with the refresh token and the app's client id and secret",
  ref && form.get("grant_type") === "refresh_token" && form.get("refresh_token") === "refresh-tok-1" && form.get("client_id") === "cid-123" && form.get("client_secret") === "csecret-456", ref && ref.body);
check("the new tokens are saved to the token file", await until(() => { try { const j = JSON.parse(fs.readFileSync(tokFile, "utf8")); return j.access_token === "new-access-tok" && j.refresh_token === "refresh-tok-2"; } catch { return false; } }));
check("the token file stays private (0600)", (fs.statSync(tokFile).mode & 0o777) === 0o600, (fs.statSync(tokFile).mode & 0o777).toString(8));

// ---- the bot logs in to IRC with the new token, under the name Twitch gave ----
check("the bot logs in to Twitch IRC with the new token and the validated (lower-cased) login",
  await until(() => bot() && /PASS oauth:new-access-tok\r\nNICK zzzvvi_bot\r\nJOIN #zzzvvi\r\n/.test(bot().got)), bot() && bot().got);
check("the anonymous reader still reads chat separately, with no token", await until(() => reader() && !/PASS/.test(reader().got)));
check("the relay says it is posting", await until(() => /posting the MUD to #zzzvvi as zzzvvi_bot/.test(relayLog)), relayLog);

// ---- a page: the MUD session opens; the MUD's output is posted, cleaned ----
const page = new WebSocket(`ws://127.0.0.1:${wsPort}/`);
page.binaryType = "arraybuffer";
let pageBytes = "";
page.onmessage = (e) => { if (typeof e.data !== "string") pageBytes += Buffer.from(e.data).toString(); };
check("the MUD session opens for the page", await until(() => mudSock !== null));
const posts = () => (bot() ? bot().got.split("\r\n").filter((l) => l.startsWith("PRIVMSG #zzzvvi :")).map((l) => l.slice("PRIVMSG #zzzvvi :".length)) : []);
mudSock.write(Buffer.concat([Buffer.from("\x1b[1;32mA wide grassy meadow.\x1b[0m\r\n\r\nSVPOS 1 2 3\r\nSVMOBS 0 x\r\nExits: north south\r\n"),
  Buffer.from([0xff, 0xfb, 0x01]), Buffer.from("You hit the worm for 12.\r\n>\r\nsvpos 243.2 -250.0 0\r\n> svtgt worm-1\r\npartial ")]));   // a raw telnet IAC WILL ECHO
check("the page still gets the MUD's bytes untouched", await until(() => pageBytes.includes("SVPOS 1 2 3") && pageBytes.includes("\x1b[1;32m")));
check("the MUD's lines are posted to chat, joined with ' | ', colours and wire lines stripped",
  await until(() => posts().join(" | ").includes("A wide grassy meadow. | Exits: north south | You hit the worm for 12.")), JSON.stringify(posts()));
check("no SV wire line (nor the door's echo of the page's svpos), ANSI escape or blank line reaches chat", posts().every((m) => !/SVPOS|SVMOBS|svpos|svtgt|\x1b|\| \|/.test(m)), JSON.stringify(posts()));
check("a partial line waits for its end", !posts().join(" ").includes("partial"));
mudSock.write("line\r\n");
check("... and goes out once it ends", await until(() => posts().some((m) => m.includes("partial line"))), JSON.stringify(posts()));

// ---- batching and the rate: a burst is packed into few messages of at most 450 characters ----
const before = posts().length;
let burst = "";
for (let i = 0; i < 40; i++) burst += `The worm burrows underground and resurfaces nearby, line ${i}.\r\n`;
mudSock.write(burst);
await until(() => posts().join(" ").includes("line 39."), 8000);
const sent = posts().slice(before);
check("a 40-line burst is packed into a handful of messages", sent.length >= 4 && sent.length <= 8, `${sent.length}`);
check("every message is at most 450 characters", sent.every((m) => m.length <= 450), sent.map((m) => m.length).join(","));
check("no line is lost or reordered", sent.join(" | ").split(" | ").map((l) => /line (\d+)\./.exec(l)?.[1]).join(",") === [...Array(40).keys()].join(","));

// ---- a flood: over 60 waiting lines drops the oldest and says how many ----
const b2 = posts().length;
let flood = "";
for (let i = 0; i < 200; i++) flood += `flood ${i}\r\n`;
mudSock.write(flood);
await until(() => posts().join(" ").includes("flood 199"), 8000);
const f = posts().slice(b2).join(" | ");
check("a flood keeps the newest lines and says how many were skipped", /\(\d+ lines skipped\)/.test(f) && f.includes("flood 199") && !f.includes("flood 0 "), f.slice(0, 200));

// ---- the bot's own lines are never read back as MUD commands; viewers' lines still are ----
mudGot = "";
reader().c.write(":zzzvvi_bot!zzzvvi_bot@zzzvvi_bot.tmi.twitch.tv PRIVMSG #zzzvvi :Exits: north south\r\n");
reader().c.write(":viewer!viewer@viewer.tmi.twitch.tv PRIVMSG #zzzvvi :look\r\n");
await sleep(400);
check("the bot's own posts are ignored by the reader (no feedback loop)", !relayLog.includes("chat dropped (no page): zzzvvi_bot") && !mudGot.includes("Exits"));

// ---- Twitch refuses the token on IRC: refresh, reconnect ----
liveToken = "third-access-tok";
const nBots = ircs.filter((s) => /PASS oauth:/.test(s.got)).length;
bot().c.write(":tmi.twitch.tv NOTICE * :Login authentication failed\r\n");
check("a refused IRC login refreshes the token and logs in again with the new one",
  await until(() => ircs.filter((s) => /PASS oauth:/.test(s.got)).length > nBots && /PASS oauth:third-access-tok/.test(ircs.filter((s) => /PASS oauth:/.test(s.got)).at(-1).got), 8000), relayLog.slice(-400));

// ---- secrets stay out of the log ----
check("no token or client secret appears in the relay's log", !/access-tok|refresh-tok|csecret-456/.test(relayLog), relayLog);
check("the relay is still running", relay.exitCode === null);

relay.kill(); auth.close(); ircSrv.close(); mudSrv.close(); page.close();
fs.rmSync(dir, { recursive: true, force: true });
console.log(`\n${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
