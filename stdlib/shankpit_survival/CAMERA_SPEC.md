# Hamr World: WoW camera and position persistence — engineering spec

Status: written 2026-12-03 from the founder's camera spec (their note: "the ACs may not be correct"). Step 1 is done; the rest is
not built yet. Code lives in `sv_camera.prn` (camera, the wasm) and `stdlib/netkit/host/nk_host_survival.prn` (mouse and buttons, the
page). Tests go in `tests/shankpit_survival_camera_test.mjs`.

## 0. Where things stand (PARENA 080fc80, WOTAN 76ec91c)

| Piece | State |
|---|---|
| A / D turn the hero; the camera eases in behind and finishes the swing after the key is let go | done (91e9a06's lock reverted) |
| Left drag: camera only (`sp_cam_hold`) | done |
| Right drag: camera and hero facing in lockstep (`sp_cam_steer`, `svc-steer-cmd!`) | done |
| Both buttons: steer and run forward (`sp_cam_run`) | done |
| Pitch -85..+40; the arm shortens to stay 0.5 above the hero's feet | done (817406a) |
| Wheel: arm 10..90 units in the top-down view; first person only in the regular view | done |
| Follow styles WHILE MOVING / ALWAYS / NEVER (SYSTEM > Camera follow, `g-svc-follow` 743) | done, three of the four modes |
| Release grace delay, return speed setting, pitch return, mode 4, frame-rate-independent easing, wall collision | **not built**: sections 2–5 |
| Respawn where you were on reload | **not built**: section 6 |

Facts the next step needs:
- The camera runs once per sim tick (60 Hz, `tick-ms` 16.67), not per rendered frame. `svc-td-follow!` eases yaw by a fixed share
  each tick (`svc-td-follow` 0.12). That is already frame-rate independent for rendering, because the sim tick is fixed. The `exp(-λ·dt)`
  form below is still the target, so tuning is in seconds.
- Engine yaw is in degrees, the camera's `g-cam-yaw` (48) and the hero's `g-svc-hyaw` (657). `svc-dyaw` gives the shortest signed
  difference, so AC-12 already holds for yaw.
- `svc-held?` is true while any drag holds the camera, and every follow path checks it.
- G words up to 770 are taken by the survival mod; 771+ are free (the G block ends at word 1023).

## 1. State to add (sv_camera.prn)

| G word | Name | Meaning |
|---|---|---|
| 771 | `g-svc-release-t` | `g-ticker` (ms) when the last drag ended; 0 = never |
| 772 | `g-svc-delay-ms` | align delay, ms (setting; default 500) |
| 773 | `g-svc-return` | return speed: 0 instant, 1 fast (λ 8), 2 normal (λ 4), 3 slow (λ 2); default 2 |
| 774 | `g-svc-rest-pitch` | F32 resting pitch for ALWAYS (default -35 regular, -55 top-down) |
| 775 | `g-svc-dcur` | F32 the arm actually rendered (after collision), units |

Exports for the page: `sp_cam_delay(ms)`, `sp_cam_return(k)`, the getters, and `sp_cam_hold(0)` must stamp `g-svc-release-t`.

## 2. Follow modes (`g-svc-follow`, extended to 4 values)

| Value | Mode | Yaw | Pitch |
|---|---|---|---|
| 2 | Never | never auto-adjusted | never |
| 0 | Horizontal when moving (default) | eases behind the hero while moving or turning | never |
| 1 | Always | eases behind, moving or not | eases to `g-svc-rest-pitch` |
| 3 | Horizontal always (new) | eases behind, moving or not | never |

The SYSTEM page's row cycles 0 → 1 → 3 → 2 → 0 and saves to the store the way the current three do (nk_host_svui.prn).

Gate, in `svc-td-follow!` and the regular view's follow:
```
following = not held
        and (now - release_t) >= delay_ms          ; the grace period (AC-7)
        and mode-condition                         ; table above
```
A keyboard turn (`g-svc-turned`) skips the grace period: the camera is not being held, so it has nothing to wait for.

## 3. Easing

Per tick: `a = 1 - exp(-λ · dt)`, dt = tick seconds, λ from `g-svc-return` (instant = a 1). `yaw += a · dyaw(yaw, hyaw)` and, in
Always, `pitch += a · (rest - pitch)`. PARENA has no `exp`, so precompute `a` per λ at dt = 1/60 as constants (λ 8 → 0.1248,
4 → 0.0645, 2 → 0.0328). Because the tick is fixed this is exact. AC-11 is then a sim-tick property; the test drives `sp_frame` at
33 / 16 / 7 ms steps and checks that the 90° turn takes the same number of ms.

## 4. Mouse rules (step 1 is done; the remaining edges)

- Left drag: camera only, hold on, no steer. Release stamps `release_t`.
- Right drag: hold on, steer on (the hero faces the camera's yaw every tick). On release the hero keeps that facing.
- Both buttons: steer and run (`sp_cam_run`). Releasing one button falls back to the other's drag.
  Todo: pressing the second button must not cancel the first button's drag. The page only sees the second button as a `pointermove`;
  set `sp_cam_steer 1` there when `buttons & 2`.
- A press that barely moves (under 8 px) is still a click: left = move/attack, right = the RTS order. Keep this.
- Wheel: below the minimum arm, step into first person (regular view only: the top-down view never goes first person, by design).
  AC-10 (hide the hero's body in first person) is already how first person draws.

## 5. Collision (spring arm)

Today only the floor is handled: the arm shortens so the eye stays 0.5 over the hero's feet. Add:
- **Hard-in:** march the ray from the focus (hero + 2.6 up) back along the view for `D_target` in 0.5-unit steps against the city's
  boxes and tree trunks (`sv-trees`, the map AABBs in `sp_map`) and the terrain height. At the first hit, `D_curr = max(1.2, hit - 0.3)`
  on the same tick (AC-8).
- **Ease-out:** when clear, `D_curr += a_zoom · (D_target - D_curr)`, λ_zoom 8 (AC-9).
- Draw from `D_curr`; the wheel still edits `D_target` (`g-svc-target`).

## 6. Respawn where you were (reload, reconnect)

Founder: "it always respawns me in meadow it should track where i am and on reload i should still be in the same place".

What happens now: on load the wasm starts in the Meadow (`sp_zone`). After the GFD session connects, the server's position comes
through the mob table (`svm-tab` +40 sequence, +44 x, +48 z: "the server moved the hero"). The zone comes from SVZONE /
`surv-zone-sync!`. The likely gap: the server has no saved zone and position for a SURVIVAL session, or sends them only on travel.
**Check the server first** (GoblinFoxDragon `apps2/mud/svmobs.go`, `svkit.go`).

Plan:
1. **Server (source of truth):** persist the hero's survival zone id and x/z with the character (the same save as HP/XP), at most
   every 5 s and on disconnect. On sign-in, send `SVZONE <id>` then `SVPOS <x> <z>` before the first SVMOBS.
2. **Page fallback (offline, or a server that does not send it yet):** every 5 s and on `pagehide`, store `{zone, x, z}` under
   `hamr_pos` in localStorage (from `sp_zone_name_addr`, `sp_hero_x`, `sp_hero_z`). On load, enter that zone at that spot
   (`sp_zone(seed, …)`, then place the hero) instead of the Meadow. The server's position wins when it arrives.
3. **AC-P1:** reload in zone N at (x, z): you come back in zone N within 2 units of (x, z), online and offline.
   **AC-P2:** after a reconnect (auto-reconnect, 817406a) the same holds.
   **AC-P3:** dying still sends you to the zone's respawn point; the saved spot is not a respawn point.

## 7. Acceptance criteria, adjusted to this game

The founder's AC-1..12 stand, with these changes:
- AC-1 (Never): A/D turn the hero; the camera's world yaw stays fixed. Holds today.
- AC-2 (Horizontal when moving): the 90° return happens within ~1 s at return speed "normal" (λ 4: 95% in 0.75 s). Stopping halts it.
  Exception: after an A/D turn the camera finishes its swing (the founder's "totally working" feel).
- AC-3, AC-4: as written, with the rest pitch per view (top-down -55).
- AC-5, AC-6: hold today (Node tests in `fx/steer.mjs`, to move into the repo test).
- AC-7: 500 ms default, set by `g-svc-delay-ms`; "instant" return speed still waits out the delay.
- AC-8, AC-9: against city boxes, tree trunks and terrain; the hero's own body is not an obstacle.
- AC-10: regular view only (the top-down view has no first person).
- AC-11: measured in sim ticks, as in section 3.
- AC-12: holds (`svc-dyaw`).

## 8. Build order

1. Grace delay plus return-speed setting (SYSTEM page rows) — the founder's direct ask.
2. Mode 4 and the ALWAYS pitch return.
3. Position persistence (section 6), server first.
4. Collision (section 5).
5. Move the Node checks into `tests/shankpit_survival_camera_test.mjs`, one per AC.
