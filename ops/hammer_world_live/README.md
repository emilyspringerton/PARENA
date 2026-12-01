# Hammer World Live

The Hammer World Twitch Plays stream, run entirely on a rented cloud box. Twitch chat drives one shared hero in pure anarchy mode
(every command runs, no voting), MIXFORGE plays the DJ set, and Emily DJs from her iPad through the SHANKPHONE (ShankPit NetKit
app). Hammer World is Hamr World: the GoblinFoxDragon MUD with SURVIVAL (`stdlib/shankpit_survival/`, `survival.wasm`) as its GUI.

This directory holds the box's side: the installer and units. The Parena components (the chat bridge, the audio engine on the
server, NetKit control, the RTMP sender) come in their own steps below.

## Steps

| # | step | status |
|---|------|--------|
| 1 | **Render.** The GUI in Chrome on a virtual display, no GPU | **done** 2026-12-01: `hwlive-shot` shows the game |
| 2 | **Stream.** FFmpeg captures the display at 720p 24 fps, keyframe every 48 frames, and pushes to Twitch with silent audio | **built, waiting on the stream key**; a 60 s test encode on the box holds 24 fps (below) |
| 3 | **Iduna controls.** Stream on, stream off, and the stream key in the back office (IFC-003) | **built**: IDUNA `/admin/hwlive` → SSH → `hwlive-ctl` (below) |
| 4 | **Chat.** The Parena chat bridge into the hero's MUD session; `!` lines go to ZZZVVIBOT | **built and tested, not yet on the box** (the relay, below); on the box (`#zzzvvi`); ZZZVVIBOT posts the MUD's output to chat (the firehose); its `!` commands not started |
| 5 | **Audio.** MIXFORGE on the server feeds the stream's audio | **game audio live** (`hwlive-audio`, below); MIXFORGE not started |
| 6 | **DJ from iPad.** NetKit control of MIXFORGE, with cue audio back to the iPad (IFC-001) | not started |
| 7 | **Parena transport.** The Parena RTMP sender replaces FFmpeg's push; FFmpeg stays the encoder | not started |
| 8 | **Iduna extras.** Health panel, restart buttons, chat pause, audio kill switch | not started |

## The box

The game box (play.okemily.com): Ubuntu 24.04, **4 cores, 8 GB, no GPU**, shared with the live game servers (GFD, SHANKPIT,
REDGARDEN, D2, MIXFORGE's room). Nothing here listens outside the box.

| piece | what |
|---|---|
| `hwlive` user | runs Xvfb, Chrome and FFmpeg, never root |
| `/srv/hwlive/shankpit` | a sparse clone of SHANKPIT holding only `apps/netkit` (the SHANKPHONE page); `install.sh` pulls it |
| nginx `127.0.0.1:8095` | serves that page to the box's own Chrome (`nginx-hwlive.conf`) |
| `hwlive-display` | Xvfb `:99`, 1280×720×24 |
| `hwlive-gui` | Chrome in kiosk mode on `:99` at `index.html#live` |
| `hwlive-relay` | the relay (`/opt/hwlive/relay.mjs`, node 22.3+): the hero's MUD session for the page (nginx `/relay` → `127.0.0.1:8096`) and Twitch chat (`/etc/hwlive/relay.env`) |
| `hwlive-audio` | PulseAudio for the hwlive user: one null sink (`hwlive`), socket `/run/hwlive-audio/pulse.sock`. Chrome plays the game's sound into it; `hwlive-stream` records `hwlive.monitor` (silence if it is not up, or `HWLIVE_AUDIO=silent`). Stream mode wakes the page's audio itself, since nobody taps it |
| `hwlive-stream` | FFmpeg, `:99` → Twitch. **Not started at boot**: going live is a decision |
| `/usr/local/bin/hwlive-shot` | one PNG of the display |

```bash
# first, anywhere with the PARENA checkout and node 22+: build the relay into this directory
scripts/build_hwlive_relay.sh ops/hammer_world_live/relay.mjs
# on the box, as root, from a copy of this directory (re-run to update the page and restart the GUI)
bash install.sh
# chat (step 4): the channel to read; the relay restarts with it
printf 'HWLIVE_TWITCH_CHANNEL=%s\n' '<channel>' > /etc/hwlive/relay.env; systemctl restart hwlive-relay
curl -s http://127.0.0.1:8096/          # page connected?, MUD open?, sessions, chat lines, Twitch joined?
printf 'emily\tlook\n' | nc -q1 127.0.0.1 8097   # a chat line by hand
hwlive-shot /tmp/hwlive.png
# going live (step 2): the key file, then the service
printf 'TWITCH_STREAM_KEY=%s\n' '<key>' > /etc/hwlive/twitch.env; chown root:hwlive /etc/hwlive/twitch.env; chmod 640 /etc/hwlive/twitch.env
systemctl start hwlive-stream          # systemctl stop hwlive-stream to end it
# a test encode that goes nowhere near Twitch
sudo -u hwlive env HWLIVE_OUT=/tmp/t.flv HWLIVE_LOGLEVEL=info timeout -s INT 60 hwlive-stream
```

**Stream mode** is the page's own: `index.html#live` (`stdlib/netkit/host/nk_host_ui.prn` `live-mode?`, SHANKPIT `netkit.css`
`body.hwlive`) opens straight into SURVIVAL with only the game's picture, which fills the window. In 1280×720 that is the 640×360
framebuffer at exactly 2×. It presses Play by itself. Until chat drives the hero (step 4) the hero plays offline, so it dies about
every 25 s; stream mode then starts a new run after 6 s on YOU DIED.

## Iduna controls (step 3, IFC-003)

IDUNA's Back Office page **Hammer World Live** (`/admin/hwlive`) shows live/offline, the GUI/display/relay units and the key's last
four characters, and has Stream on, Stream off, Save/Replace key and Remove key. It reaches the box over SSH with its own key, which
root's `authorized_keys` binds to one forced command:

```
restrict,command="/usr/local/sbin/hwlive-ctl" ssh-ed25519 AAAA... iduna-hwlive
```

`hwlive-ctl` (`hwlive-ctl.sh`, installed by `install.sh`) takes exactly `status`, `start`, `stop`, `set-key` (key on stdin) and
`clear-key`, and answers one JSON line. The stream key lives only in `/etc/hwlive/twitch.env` (root:hwlive 0640): IDUNA sends it and
keeps no copy, and nothing ever prints more than its last four characters. A key replaced while live takes effect on the next start.
IDUNA side: `internal/hwlive`, `HWLIVE_SSH_TARGET` / `HWLIVE_SSH_KEY_FILE` / `HWLIVE_SSH_HOST_KEY` (unset = the page says not
configured). By hand on the box: `SSH_ORIGINAL_COMMAND=status hwlive-ctl`.

## Chat: the relay (step 4)

`stdlib/hwlive/relay.prn`, compiled by PARENA to JavaScript (`scripts/build_hwlive_relay.sh`), run by node on the box.

- **Why a relay:** the stream page cannot open a raw TCP socket, and the MUD's browser door (`/GFD/ws`) takes IDUNA tokens only.
  The relay opens the hero's **guest** session on the MUD (`127.0.0.1:2323`) and carries its bytes to the page over a WebSocket.
  nginx serves it at `/relay` beside the page, so it is the page's own origin.
- **The page** (`index.html#live`, `nk_host_gfd.prn` `gfd-live-connect!`) connects by itself and answers the MUD's name prompt
  with the relay's hero (`--hero`, default `Hamr`; `Hammer` is a claimed permanent name). If the relay or the MUD session closes, it tries again every 5 s.
- **Chat, read anonymously:** with `HWLIVE_TWITCH_CHANNEL` set, the relay logs in to Twitch IRC (TLS, `irc.chat.twitch.tv:6697`) as
  `justinfan<n>`. That needs **no Twitch app, bot account or token**, so the "Wotan's app or a new one" question only matters for
  ZZZVVIBOT, which has to post. It answers PING and reconnects on drops. Checked against real Twitch on 2026-12-01: it joined
  `#twitchdev` in under a second.
- **Routing:** each chat line goes to the page in arrival order. The page sends it to the MUD as a command, unvoted (INV-001),
  except `!` lines, which are ZZZVVIBOT's and are not sent. A line that arrives before the hero is in the world is dropped, because
  at the name prompt it would become the hero's name. Chat with no page connected is dropped and logged, not queued.
- **Signed in (live 2026-12-01):** the hero is a real, persistent GFD character, **Zzzvvi**. With `HWLIVE_MUD_WS` set
  (`ws://127.0.0.1:8480/ws`, the MUD's browser door) the relay signs in to IDUNA as the agent `HWLIVE-HERO`
  (`HWLIVE_AGENT_NAME`/`HWLIVE_AGENT_SECRET` in `relay.env`, root:hwlive 0640; its only permission, `hwlive.hero`, grants nothing in
  IDUNA) and sends that token as the door's first message, as the SHANKPHONE does. The door bound the agent's account to Zzzvvi on
  the first session (the page answered the MUD's name claim with `--hero`) and resumes it every time after. A fresh token per
  session. Without `HWLIVE_MUD_WS` the relay uses the guest door, which cannot work for long: the MUD saves every guest login as a
  character, and the guest name check then refuses that name forever (a GoblinFoxDragon bug, not fixed here).
- **The MUD in chat (ZZZVVIBOT, 2026-12-01):** founder: "have it give the full firehose of mud responses into the chat". With
  `HWLIVE_BOT_TOKEN_FILE=/etc/hwlive/twitch-bot.json` (the bot account `zzzvvi_bot`'s user token, scopes `chat:read chat:edit`,
  hwlive 0600) the relay logs in to Twitch IRC as the bot and posts every line the MUD sends the hero: colours, telnet bytes and the
  SURVIVAL wire lines (`SVPOS`, `SVMOBS` ...) stripped, blank lines dropped, lines joined with ` | ` into messages of at most 450
  characters, one every `HWLIVE_BOT_INTERVAL` ms (1600 by default, under Twitch's 20 per 30 s; 350 is safe once the bot is a
  moderator). Over 60 waiting lines, the oldest are dropped and the next message says how many. The token is checked at start and
  refreshed before it runs out or when IRC refuses it (`HWLIVE_TWITCH_CLIENT_ID`/`_SECRET` in `relay.env`), and the file is
  rewritten 0600. The reader ignores the bot's own lines, so posts never come back as commands. No token is ever logged.
- **On the stream page:** the game's chat pane is shown on the left of the picture, read-only: chat's commands and the MUD's
  answers scroll by in it (SHANKPIT `netkit.css`, `body.hwlive #sv-chat`).
- **Limits:** a signed-in hero is a full character (it keeps its level and gear, and can use say/tell). ZZZVVIBOT's `!` commands and
  promotion rotation are not started.
- **Tests:** `tests/hwlive/relay_bot_test.mjs` (21; fake Twitch IRC and id.twitch.tv and a fake MUD: validate, refresh, save 0600, the
  bot's login, cleaning, batching, the flood cap, no feedback loop, a refused login, no secrets in the log), `tests/hwlive/relay_signed_in_test.mjs` (18; fake IDUNA and a fake browser door: sign-in, token first, a fresh token
  per page, 4401 and a refused sign-in) and `tests/hwlive/relay_test.mjs` (29; fake MUD and fake Twitch IRC; in `scripts/test_netkit.sh`) and
  `tests/hwlive/live_page_browser_test.mjs` (9; the real page in headless Chromium through an nginx stand-in; needs node playwright,
  so not in CI).

## Measured (2026-12-01, on the box)

- **Rendering:** Chrome's software compositor (`--disable-gpu`) uses about **0.45 core**. The doc named SwiftShader, and that
  was tried first: ANGLE's CPU GL took about **2.5 cores** for the same picture, because the game draws a 2D canvas and needs no GL.
  The goal is still "no GPU"; this is the cheaper way to reach it.
- **Encoding:** a 60 s test encode (to a file, with the stream's exact settings) used about **0.35 core** for FFmpeg. It produced
  1438 frames in 60.0 s (24 fps), ran at speed 0.999×, gave a keyframe every 2.000 s, and averaged 2.45 Mb/s. The box stayed about
  76% idle.
- **MET-001** (720p24 with no dropped frames) holds for the encode. It still needs checking against Twitch's ingest once the key
  is in.

## Decisions and open questions

- **Decided:** messages starting with `!` go to ZZZVVIBOT, and everything else goes to the MUD. Chat is pure anarchy: unvoted
  and in order (INV-001).
- **Rule:** no malloc in Parena code; everything goes through arenas (INV-002).
- **Answered:** the box's OS and cores (above).
- **Open:**
  - ~~the Twitch channel name and ZZZVVIBOT's app~~: `#zzzvvi`, posted to as `zzzvvi_bot` (2026-12-01);
  - ZZZVVIBOT's commands and its promotion rotation;
  - the cue audio's path and latency budget;
  - per-viewer characters through a Twitch Extension;
  - the DJ-side controls;
  - IFC-001 (NetKit → server).
