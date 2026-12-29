# World of Warcraft: Forever, where things stand

As of 2026-12-28, 02:35 Eastern. Rules are PARENA (`stdlib/collection/*.prn`), the game side is Lua (`runtime/wow/*.lua`), words are in `runtime/wow/locales/`.
Build all of it: `WOW_INTERFACE=16001 COLLECTION_CLIENT_OUT=<dir> bash scripts/wow-package-collection.sh`. Test: `make test-reflux-wow`. A new add-on folder needs a full restart of the game, not `/reload`.

| Add-on | What it does | State |
|---|---|---|
| Ursa (`/ursa`) | works out a leveling route as you go; an arrow to the next stop | installed, used in the game, mostly right. See bug 1 |
| Ursa Minor (`/ursa bag`) | the way to the Cozy Sleeping Bag, for Ursa | installed; stops checked against quest data, not walked |
| Wow Baby (`/wowbaby`) | auction house scanner, one Sync button | works in the real game: two full scans saved 2026-12-28 (07:29 and 07:57 UTC, Horde, about 7,400 items and 290,000 lots each), read into URD with no line refused. See bug 3 |
| Nidhogg (`/junk`) | a press drops one grey stack, never a weapon; sells them all at a vendor | installed 2026-12-27; no report from the real game yet |
| MacroSync (`/ascend`), Dagr (`/utc`) | macros by class, with a healer set, a level 1 attack macro first for casters; a UTC clock | installed; the healer set's spell names are not checked in the game |
| Fafnir's Bed, Andvari's Map, Character Ledger and Board | bags and gear across characters, a map, the character list | in use. Fafnir's Bed keeps full names since 2026-12-28, and in the game: three characters who share a first name have a record each, worn gear with it. See bugs 2 and 4 |

## Known bugs
1. **Ursa sends you on errands for a quest that is far away.** Seen in Ratchet, level 13: the first stop was "Coarse Thread, for The Chill of Death", 108 yards off, though that quest belongs to Tirisfal, near Undercity.
   The thread is for sale nearby, so the step is possible, only not worth doing there. The panel also said "1 in your log I cannot place". Likely cause, not confirmed: buying for a quest is scored by how near the shop is, not by how
   far the quest's end is. Where to look: `stdlib/collection/ursa.prn`, where stops are scored. Until then: `/ursa skip`.
2. **Fafnir's Bed counts some things twice.** A fix was offered and is waiting for a yes. In the founder's save 49 records from November, when the client still gave a realm
   name, stand beside the same characters' records of today.
3. **Wow Baby saves the realm as "unknown".** Both real scans have it: the game's `GetRealmName()` gave nothing, maybe because WoW Forever has no realms in the old sense (not checked). Prices are right, but two realms would be mixed together. Also about 800 of 7,460 items have no name saved yet, only a number.
4. **Character Board keys a character by the first name**, as Fafnir's Bed did, so `/board` shows one line for everyone who shares one. WoW Forever gives the surname as
   the second value of `UnitName("player")`. The journal, Self Found, Guild Herald, Ursa and the game kit take the first value alone as well.

## Limits that are not bugs
- The game allows one destroyed item for each press, so dropping all junk takes several presses.
- A full auction scan is allowed about once in 15 minutes. An add-on's data reaches the disk only on a reload or logout.
- Ursa follows quest data; it does not know which quests a character likes, or has no level for yet.

## Next, in no order
- Wow Baby: find out whether there is a realm to save (bug 3), then a scan now and then, so that prices can be compared over days.
- Money-aware routes in Ursa, once there are prices.
- A button that fills in who to mail something to (asked about, not decided).
- An hourly price page on GitHub Pages: later, there is no computer to leave the game open on.
