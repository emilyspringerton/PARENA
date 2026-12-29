# World of Warcraft: Forever, where things stand

As of 2026-12-28, 02:35 Eastern. Rules are PARENA (`stdlib/collection/*.prn`), the game side is Lua (`runtime/wow/*.lua`), words are in `runtime/wow/locales/`.
Build all of it: `WOW_INTERFACE=16001 COLLECTION_CLIENT_OUT=<dir> bash scripts/wow-package-collection.sh`. Test: `make test-reflux-wow`. A new add-on folder needs a full restart of the game, not `/reload`.

| Add-on | What it does | State |
|---|---|---|
| Ursa (`/ursa`) | works out a leveling route as you go; an arrow to the next stop | installed, used in the game, mostly right. See bug 1. Clicking a stop (Questie's page, the arrow, right-click for the map) works in the game; what a quest pays, in the same tooltip, is new and not seen there yet, nor is the class quest that is always in the list, in your class's colour. New quests of Forever's that QuestieDB has no items for show only what the client says |
| Ursa Minor (`/ursa bag`) | the way to the Cozy Sleeping Bag, for Ursa | installed; stops checked against quest data, not walked |
| Wow Baby (`/wowbaby`) | auction house scanner, one Sync button | works in the real game: two full scans saved 2026-12-28 (07:29 and 07:57 UTC, Horde, about 7,400 items and 290,000 lots each), read into URD with no line refused. See bug 3 |
| Nidhogg (`/junk`) | a press drops one grey stack, never a weapon; sells them all at a vendor | installed 2026-12-27; no report from the real game yet |
| MacroSync (`/ascend`), Dagr (`/utc`) | every macro of the class you have the spells for, the healer ones too, a level 1 attack macro first for casters, and three cast rotations for shamans; nothing is ever deleted, `/ascend add` only adds; a UTC clock | installed; the healer set's spell names, the rotations and `/ascend add` are not checked in the game |
| Kinfolk (`/kin`, `/kin <last name>`) | everybody with one last name on a page of cards: class, level, race, place, money, gear | installed 2026-12-28, not seen in the game yet; right on a copy of the real saved files. Race and place come from the Character Board, which knows first names only: where two characters share one, they stay blank until each is played once |
| Fafnir's Bed, Andvari's Map, Character Ledger and Board | bags and gear across characters, a map, the character list | in use. See bug 2 |

## Known bugs
1. **Ursa sends you on errands for a quest that is far away.** Seen in Ratchet, level 13: the first stop was "Coarse Thread, for The Chill of Death", 108 yards off, though that quest belongs to Tirisfal, near Undercity.
   The thread is for sale nearby, so the step is possible, only not worth doing there. The panel also said "1 in your log I cannot place". Likely cause, not confirmed: buying for a quest is scored by how near the shop is, not by how
   far the quest's end is. Where to look: `stdlib/collection/ursa.prn`, where stops are scored. Until then: `/ursa skip`.
2. **Fafnir's Bed counts some things twice.** A fix was offered and is waiting for a yes.
3. **Wow Baby saves the realm as "unknown".** Both real scans have it: the game's `GetRealmName()` gave nothing, maybe because WoW Forever has no realms in the old sense (not checked). Prices are right, but two realms would be mixed together. Also about 800 of 7,460 items have no name saved yet, only a number.

## Limits that are not bugs
- The game allows one destroyed item for each press, so dropping all junk takes several presses.
- A full auction scan is allowed about once in 15 minutes. An add-on's data reaches the disk only on a reload or logout.
- Ursa follows quest data; it does not know which quests a character likes, or has no level for yet.

## Next, in no order
- Wow Baby: find out whether there is a realm to save (bug 3), then a scan now and then, so that prices can be compared over days.
- Money-aware routes in Ursa, once there are prices.
- A button that fills in who to mail something to (asked about, not decided).
- An hourly price page on GitHub Pages: later, there is no computer to leave the game open on.
