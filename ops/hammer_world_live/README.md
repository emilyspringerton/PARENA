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
| 3 | **Iduna controls.** Stream on, stream off, and the stream key in the back office (IFC-003) | not started |
| 4 | **Chat.** A Twitch app (reuse Wotan's or a new one), then the Parena chat bridge into the hero's MUD session; `!` lines go to ZZZVVIBOT | not started |
| 5 | **Audio.** MIXFORGE on the server feeds the stream's audio | not started |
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
| `hwlive-stream` | FFmpeg, `:99` → Twitch. **Not started at boot**: going live is a decision |
| `/usr/local/bin/hwlive-shot` | one PNG of the display |

```bash
# on the box, as root, from a copy of this directory (re-run to update the page and restart the GUI)
bash install.sh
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
  - which Twitch app (Wotan's or a new one);
  - ZZZVVIBOT's commands and its promotion rotation;
  - the cue audio's path and latency budget;
  - per-viewer characters through a Twitch Extension;
  - the DJ-side controls;
  - IFC-001 (NetKit → server) and IFC-003 (Iduna → stream).
