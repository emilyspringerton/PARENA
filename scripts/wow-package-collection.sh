#!/usr/bin/env bash
# scripts/wow-package-collection.sh -- build the Collection of Value client: every addon that is built so far,
# plus the outside-the-game reader, as one folder (and optionally one zip).
#
#   AddOns/RefluxCore         the shared REFLUX log every other addon depends on
#   AddOns/CollectionJournal  REFLUX -> per-character SavedVariables journal (Step 6)
#   AddOns/FafnirsBed         Fafnir's Bed, the inventory manager: bags, bank, mail, gold across every
#                             character, net inventory, "who has this?" (spec addon 2)  -- /fafnir, /hoard
#   AddOns/Hrungnir           Hrungnir, the pet rock in a tiny frame that levels as you play (spec addon 70)  -- /rock
#   AddOns/RatatoskrRoll      Ratatoskr Roll, the critter census and Critter of the Week (spec addon 65)  -- /census
#   AddOns/Volva              Völva, a fortune at every login, sometimes from your own stats (spec addon 72)  -- /fortune
#   AddOns/SagaOfFools        Saga of Fools, joke achievements (spec addon 73)  -- /saga
#   AddOns/Dagr               Dagr, a UTC clock on the screen, to the second  -- /utc
#   AddOns/Ursa               Ursa, the leveling guide that works its route out as you go (reads QuestieDB if it is there)  -- /ursa
#   AddOns/WowBaby            Wow Baby, the auction house scanner: one Sync button that scans, then saves  -- /wowbaby
#   AddOns/UrsaMinor          Ursa Minor, a plug-in for Ursa: the way to the Cozy Sleeping Bag  -- /ursa bag, /sleepingbag
#   AddOns/Nidhogg            Nidhogg, one button that drops junk (grey, never a weapon)  -- /junk
#   AddOns/Kinfolk            Kinfolk, everybody with one last name on a page of cards  -- /kin
#   reader/                   read-journal.sh: journal files -> eventstore NDJSON, after logout
#
# Every .lua module is `parena build` output; the only hand-written Lua is host glue in runtime/wow/.
#
# Environment (all overridable; see MONOREPO/scripts/collection-env.sh):
#   WOW_INTERFACE                    REQUIRED, never defaulted (an unconfirmed fact): the client's TOC number
#   COLLECTION_CLIENT_OUT            output folder                         (default build/wow/client)
#   COLLECTION_VERSION               version stamp                         (default: git short SHA, else dev)
#   COLLECTION_JOURNAL_ADDON / _VAR  journal addon folder / its global      (CollectionJournal / CollectionJournalDB)
#   COLLECTION_JOURNAL_KEEP          journal size cap in rows              (20000)
#   COLLECTION_JOURNAL_POLL_SECONDS  REFLUX poll interval while playing    (5)
#   FAFNIR_ADDON / FAFNIR_VAR        inventory addon folder / its global   (FafnirsBed / FafnirsBedDB)
#   HRUNGNIR_ADDON / HRUNGNIR_VAR    pet rock folder / its global           (Hrungnir / HrungnirDB)
#   RATATOSKR_ADDON / RATATOSKR_VAR  critter census folder / its global     (RatatoskrRoll / RatatoskrRollDB)
#   VOLVA_ADDON / VOLVA_VAR          fortune folder / its global            (Volva / VolvaDB)
#   SAGA_ADDON / SAGA_VAR            joke achievements folder / its global  (SagaOfFools / SagaOfFoolsDB)
#   MACROSYNC_LIMIT / _CLASS_LIMITS  macros per set (0 = all) / per class  (0 / none; e.g. SHAMAN=12,MAGE=6)
#   DAGR_ADDON / DAGR_VAR            UTC clock folder / its global          (Dagr / DagrDB)
#   WOWBABY_ADDON / WOWBABY_VAR      auction scanner folder / its global    (WowBaby / WowBabyDB)
#   WOWBABY_KEEP                     auction scans kept in the game's file  (30)
#   COLLECTION_HUB_ADDON / _VAR      settings and status window / its global (CollectionHub / CollectionHubDB)
#   PARENA_BIN                       compiler driver                       (./.parena-bootstrap)
#   WOW_ADDONS_DIR                   install target for --install
#
# usage: scripts/wow-package-collection.sh [--zip] [--install]
set -euo pipefail

cd "$(dirname "$0")/.."
PARENA_BIN="${PARENA_BIN:-./.parena-bootstrap}"
OUT="${COLLECTION_CLIENT_OUT:-build/wow/client}"
VERSION="${COLLECTION_VERSION:-$(git -c safe.directory='*' rev-parse --short HEAD 2>/dev/null || echo dev)}"
J_ADDON="${COLLECTION_JOURNAL_ADDON:-CollectionJournal}"
J_VAR="${COLLECTION_JOURNAL_VAR:-CollectionJournalDB}"
J_KEEP="${COLLECTION_JOURNAL_KEEP:-20000}"
J_POLL="${COLLECTION_JOURNAL_POLL_SECONDS:-5}"
F_ADDON="${FAFNIR_ADDON:-FafnirsBed}"
F_VAR="${FAFNIR_VAR:-FafnirsBedDB}"
H_ADDON="${HRUNGNIR_ADDON:-Hrungnir}"
H_VAR="${HRUNGNIR_VAR:-HrungnirDB}"
R_ADDON="${RATATOSKR_ADDON:-RatatoskrRoll}"
R_VAR="${RATATOSKR_VAR:-RatatoskrRollDB}"
V_ADDON="${VOLVA_ADDON:-Volva}"
V_VAR="${VOLVA_VAR:-VolvaDB}"
S_ADDON="${SAGA_ADDON:-SagaOfFools}"
S_VAR="${SAGA_VAR:-SagaOfFoolsDB}"
D_ADDON="${DAGR_ADDON:-Dagr}"
D_VAR="${DAGR_VAR:-DagrDB}"
HUB_ADDON="${COLLECTION_HUB_ADDON:-CollectionHub}"
HUB_VAR="${COLLECTION_HUB_VAR:-CollectionHubDB}"

die() { echo "wow-package-collection: $*" >&2; exit 2; }
if [ -z "${WOW_INTERFACE:-}" ]; then
  echo "wow-package-collection: WOW_INTERFACE is not set." >&2
  echo "  Run in game:  /run print(select(4, GetBuildInfo()))  and export the number it prints." >&2
  exit 2
fi
case "$WOW_INTERFACE" in *[!0-9]*) die "WOW_INTERFACE must be digits, got '$WOW_INTERFACE'" ;; esac
for v in "$J_KEEP" "$J_POLL"; do case "$v" in ''|*[!0-9]*|0) die "journal KEEP/POLL must be positive integers" ;; esac; done
for n in "$J_ADDON" "$J_VAR" "$F_ADDON" "$F_VAR" "$H_ADDON" "$H_VAR" "$R_ADDON" "$R_VAR" "$V_ADDON" "$V_VAR" "$S_ADDON" "$S_VAR" \
         "$D_ADDON" "$D_VAR" "$HUB_ADDON" "$HUB_VAR"; do
  case "$n" in [A-Za-z_]*) ;; *) die "'$n' is not a Lua/addon name" ;; esac
  case "$n" in *[!A-Za-z0-9_]*) die "'$n' is not a Lua/addon name" ;; esac
done
[ -x "$PARENA_BIN" ] || die "no compiler at $PARENA_BIN (make .parena-bootstrap)"

rm -rf "$OUT"
mkdir -p "$OUT/AddOns" "$OUT/reader"

# RefluxCore, by its own packager (same refusal rules).
REFLUXCORE_OUT="$OUT/AddOns" PARENA_BIN="$PARENA_BIN" bash scripts/wow-package-refluxcore.sh >/dev/null

# wrap NAME OUT SRC.prn... -- compile the sources as ONE module and register it in RefluxCore.modules[NAME].
wrap() {
  local name="$1" out="$2" tmp
  shift 2
  tmp="$(mktemp -d)"
  "$PARENA_BIN" build "$@" -o "$tmp/m.lua" >/dev/null
  {
    echo "-- $name, built by parena from: $*. Do not edit; edit the .prn."
    echo "RefluxCore = RefluxCore or { modules = {} }"
    echo "RefluxCore.modules[\"$name\"] = (function(...)"
    cat "$tmp/m.lua"
    echo "end)(...)"
  } > "$out"
  rm -rf "$tmp"
}

# glue SRC OUT -- host glue with its @...@ values filled from the environment.
glue() {
  sed -e "s/@ADDON@/${3:-}/g" -e "s/@VAR@/${4:-}/g" -e "s/@KEEP@/$J_KEEP/g" -e "s/@POLL@/$J_POLL/g" \
      -e "s/@FAFNIR_VAR@/$F_VAR/g" -e "s/@HRUNGNIR_VAR@/$H_VAR/g" -e "s/@RATATOSKR_VAR@/$R_VAR/g" \
      -e "s/@VOLVA_VAR@/$V_VAR/g" -e "s/@MACROSYNC_LIMIT@/${MACROSYNC_LIMIT:-0}/g" \
      -e "s/@MACROSYNC_CLASS_LIMITS@/${MACROSYNC_CLASS_LIMITS:-}/g" -e "s/@JOURNAL_VAR@/$J_VAR/g" -e "s/@WOWBABY_KEEP@/${WOWBABY_KEEP:-30}/g" "$1" > "$2"
  if grep -q '@[A-Z_]*@' "$2"; then die "unfilled placeholder left in $2"; fi
}

# fun ADDON VAR MODULE PRN GLUE LOCALE TITLE NOTES -- one of the fun addons: its PARENA module, its catalogue,
# its host glue, and a per-character or account .toc (SVKIND in $FUN_SV).
fun() {
  local addon="$1" var="$2" module="$3" prn="$4" gluesrc="$5" locale="$6" title="$7" notes="$8" kind="$9"
  local d="$OUT/AddOns/$addon"
  mkdir -p "$d"
  wrap "collection/$module" "$d/${module}_rules.lua" stdlib/reflux/reflux.prn stdlib/collection/ids.prn "stdlib/collection/$prn"
  cp "runtime/wow/locales/$locale" "$d/locale.lua"
  glue "runtime/wow/$gluesrc" "$d/$gluesrc" "$addon" "$var"
  toc "$d/$addon.toc" "$title" "$notes" "$kind" "$var" "${module}_rules.lua" locale.lua "$gluesrc"
}

toc() {  # toc FILE TITLE NOTES SVKIND SVVAR FILES...
  local file="$1" title="$2" notes="$3" kind="$4" var="$5"
  shift 5
  {
    echo "## Interface: $WOW_INTERFACE"
    echo "## Title: $title"
    echo "## Notes: $notes"
    echo "## Version: $VERSION"
    echo "## Dependencies: RefluxCore"
    echo "## $kind: $var"
    echo "## X-Built-By: PARENA"
    echo
    for f in "$@"; do echo "$f"; done
  } > "$file"
}

j="$OUT/AddOns/$J_ADDON"
mkdir -p "$j"
wrap collection/journal "$j/journal.lua" stdlib/reflux/reflux.prn stdlib/reflux/cursor.prn stdlib/collection/journal.prn
glue runtime/wow/collection_journal.lua "$j/collection_journal.lua" "$J_ADDON" "$J_VAR"
toc "$j/$J_ADDON.toc" "Collection Journal" "Writes every REFLUX event to a per-character journal the outside reader collects." \
  SavedVariablesPerCharacter "$J_VAR" journal.lua collection_journal.lua

f="$OUT/AddOns/$F_ADDON"
mkdir -p "$f"
wrap collection/inventory "$f/inventory.lua" stdlib/reflux/reflux.prn stdlib/collection/ids.prn stdlib/collection/inventory.prn
glue runtime/wow/fafnirs_bed.lua "$f/fafnirs_bed.lua" "$F_ADDON" "$F_VAR"
toc "$f/$F_ADDON.toc" "Fafnir's Bed" "Every bag, bank and mailbox on the account in one hoard: net inventory and who has what. /fafnir" \
  SavedVariables "$F_VAR" inventory.lua fafnirs_bed.lua

# Self Found: every transaction, and whether each character is still self-found (founder, 2026-11-17). Account-wide
# so /sf shows every character. The doctrine is stdlib/collection/selffound.prn.
SF_ADDON="${SELFFOUND_ADDON:-SelfFound}"
SF_VAR="${SELFFOUND_VAR:-SelfFoundDB}"
for n in "$SF_ADDON" "$SF_VAR"; do
  case "$n" in [A-Za-z_]*) ;; *) die "'$n' is not a Lua/addon name" ;; esac
  case "$n" in *[!A-Za-z0-9_]*) die "'$n' is not a Lua/addon name" ;; esac
done
sf="$OUT/AddOns/$SF_ADDON"
mkdir -p "$sf"
wrap collection/selffound "$sf/selffound.lua" stdlib/reflux/reflux.prn stdlib/collection/selffound.prn
glue runtime/wow/self_found.lua "$sf/self_found.lua" "$SF_ADDON" "$SF_VAR"
toc "$sf/$SF_ADDON.toc" "Self Found" "Every transaction on every character, and who is still self-found: no AH buying or selling, no trades, no player mail, no guild bank. /sf" \
  SavedVariables "$SF_VAR" selffound.lua self_found.lua

# GuildHerald: every guild's Message of the Day and info text as a log, with the Discord invites in them (founder,
# 2026-11-17). Account-wide. The rules are stdlib/collection/guildherald.prn; SHANKPIT's /ascend reads its feed.
GH_ADDON="${GUILDHERALD_ADDON:-GuildHerald}"
GH_VAR="${GUILDHERALD_VAR:-GuildHeraldDB}"
for n in "$GH_ADDON" "$GH_VAR"; do
  case "$n" in [A-Za-z_]*) ;; *) die "'$n' is not a Lua/addon name" ;; esac
  case "$n" in *[!A-Za-z0-9_]*) die "'$n' is not a Lua/addon name" ;; esac
done
gh="$OUT/AddOns/$GH_ADDON"
mkdir -p "$gh"
wrap collection/guildherald "$gh/guildherald.lua" stdlib/reflux/reflux.prn stdlib/collection/guildherald.prn
glue runtime/wow/guild_herald.lua "$gh/guild_herald.lua" "$GH_ADDON" "$GH_VAR"
toc "$gh/$GH_ADDON.toc" "Guild Herald" "Every guild's Message of the Day and info, kept as a log, with the Discord invites in them. /herald" \
  SavedVariables "$GH_VAR" guildherald.lua guild_herald.lua

fun "$H_ADDON" "$H_VAR" hrungnir hrungnir.prn hrungnir.lua hrungnir.lua "Hrungnir" \
  "A pet rock in a tiny frame. It levels up as you play and has opinions. /rock" SavedVariablesPerCharacter
fun "$R_ADDON" "$R_VAR" ratatoskr ratatoskr.prn ratatoskr_roll.lua ratatoskr.lua "Ratatoskr Roll" \
  "The critter census: every critter you /love, /pet or /wave at, and a Critter of the Week. /census" SavedVariables
fun "$V_ADDON" "$V_VAR" volva volva.prn volva.lua volva.lua "Völva" \
  "A fortune every time you log in, sometimes read from your own stats. /fortune" SavedVariablesPerCharacter
fun "$S_ADDON" "$S_VAR" saga saga.prn saga_of_fools.lua saga.lua "Saga of Fools" \
  "Joke achievements nobody asked for. /saga" SavedVariablesPerCharacter
fun "$D_ADDON" "$D_VAR" dagr dagr.prn dagr.lua dagr.lua "Dagr, the UTC clock" \
  "The time in UTC on your screen, to the second. /utc" SavedVariables

# The Total Character Board (spec addon 1): the progression record the CSV export reads. /board
B_ADDON="${BOARD_ADDON:-CharacterBoard}"
B_VAR="${BOARD_VAR:-CharacterBoardDB}"
for n in "$B_ADDON" "$B_VAR"; do
  case "$n" in [A-Za-z_]*) ;; *) die "'$n' is not a Lua/addon name" ;; esac
  case "$n" in *[!A-Za-z0-9_]*) die "'$n' is not a Lua/addon name" ;; esac
done
bd="$OUT/AddOns/$B_ADDON"
mkdir -p "$bd"
wrap collection/board "$bd/board_rules.lua" stdlib/reflux/reflux.prn stdlib/collection/ids.prn stdlib/collection/games.prn \
  stdlib/collection/board.prn
cp runtime/wow/locales/board.lua "$bd/locale.lua"
glue runtime/wow/character_board.lua "$bd/character_board.lua" "$B_ADDON" "$B_VAR"
toc "$bd/$B_ADDON.toc" "Character Board" "Every character's level, xp, rested, gold, zone and professions, kept as a progression record for the CSV export. /board" \
  SavedVariables "$B_VAR" board_rules.lua locale.lua character_board.lua

# MacroSync (the spec's own addon): the sync rules and the class macro sets, two PARENA modules. /ascend
M_ADDON="${MACROSYNC_ADDON:-MacroSync}"
M_VAR="${MACROSYNC_VAR:-MacroSyncDB}"
# MACROSYNC_LIMIT: only the first N macros of a set (0 = all); MACROSYNC_CLASS_LIMITS: per class, "SHAMAN=12,MAGE=6".
case "${MACROSYNC_LIMIT:-0}" in *[!0-9]*) die "MACROSYNC_LIMIT must be digits" ;; esac
case "${MACROSYNC_CLASS_LIMITS:-}" in *[!A-Z0-9=,]*) die "MACROSYNC_CLASS_LIMITS looks like SHAMAN=12,MAGE=6" ;; esac
for n in "$M_ADDON" "$M_VAR"; do
  case "$n" in [A-Za-z_]*) ;; *) die "'$n' is not a Lua/addon name" ;; esac
  case "$n" in *[!A-Za-z0-9_]*) die "'$n' is not a Lua/addon name" ;; esac
done
ms="$OUT/AddOns/$M_ADDON"
mkdir -p "$ms"
wrap collection/macrosync "$ms/macrosync_rules.lua" stdlib/reflux/reflux.prn stdlib/collection/macrosync.prn
wrap collection/macros "$ms/macros.lua" stdlib/collection/macros.prn
cp runtime/wow/locales/macrosync.lua "$ms/locale.lua"
glue runtime/wow/macrosync.lua "$ms/macrosync.lua" "$M_ADDON" "$M_VAR"
toc "$ms/$M_ADDON.toc" "MacroSync" "Your class's macros, loaded with /ascend; the ones you have are kept. Speaks in haiku." \
  SavedVariablesPerCharacter "$M_VAR" macrosync_rules.lua macros.lua locale.lua macrosync.lua
GAMES_BUILT=" $M_ADDON"

# The party games (spec 54-71). Each is built with collection/games and carries the shared kit (fun_kit.lua) and
# its catalogue. Folder and SavedVariables names are env-driven: GAME_<KEY>_ADDON / GAME_<KEY>_VAR.
# game KEY ADDON VAR MODULE GLUE TITLE NOTES SVKIND

game() {
  local key="$1" addon_default="$2" var_default="$3" module="$4" gluesrc="$5" title="$6" notes="$7" kind="$8"
  local av="GAME_${key}_ADDON" vv="GAME_${key}_VAR"
  local addon="${!av:-$addon_default}" var="${!vv:-$var_default}"
  for n in "$addon" "$var"; do
    case "$n" in [A-Za-z_]*) ;; *) die "'$n' is not a Lua/addon name" ;; esac
    case "$n" in *[!A-Za-z0-9_]*) die "'$n' is not a Lua/addon name" ;; esac
  done
  local d="$OUT/AddOns/$addon"
  mkdir -p "$d"
  wrap "collection/$module" "$d/${module}_rules.lua" stdlib/reflux/reflux.prn stdlib/collection/ids.prn \
    stdlib/collection/games.prn "stdlib/collection/$module.prn"
  cp runtime/wow/locales/fun_kit.lua "$d/kit_locale.lua"
  cp "runtime/wow/locales/$module.lua" "$d/locale.lua"
  cp runtime/wow/fun_kit.lua "$d/kit.lua"
  glue "runtime/wow/$gluesrc" "$d/$gluesrc" "$addon" "$var"
  toc "$d/$addon.toc" "$title" "$notes" "$kind" "$var" "${module}_rules.lua" kit_locale.lua locale.lua kit.lua "$gluesrc"
  GAMES_BUILT="$GAMES_BUILT $addon"
}
game HULDUFOLK HuldufolkHunt HuldufolkHuntDB huldufolk huldufolk_hunt.lua "Huldufólk Hunt" \
  "Hide and seek with hot-or-cold hints and a score board. /hunt" SavedVariables
game MJOLNIR MjolnirPass MjolnirPassDB mjolnir mjolnir_pass.lua "Mjölnir Pass" \
  "Tag for a party: touch someone to pass the hammer; who held it longest? /tag" SavedVariables
game RUNERIDDLE RuneRiddle RuneRiddleDB runeriddle rune_riddle.lua "Rune Riddle" \
  "Scavenger hunts: riddles point to real spots, arriving checks them off. /riddle" SavedVariables
game ODINN OdinnSays OdinnSaysDB odinn odinn_says.lua "Óðinn Says" \
  "Emote Simon Says: copy only when Óðinn says. /odinn" SavedVariables
game ANDVARI AndvarisMap AndvarisMapDB andvari andvaris_map.lua "Andvari's Map" \
  "Bury an X, draw a treasure map, mail the clue to a friend. /treasure" SavedVariables
game MIMIR MimirsRiddle MimirsRiddleDB mimir mimirs_riddle.lua "Mímir's Riddle" \
  "Trivia night in group or guild chat, scores kept over time. /mimir" SavedVariables
game SLEIPNIR SleipnirSprint SleipnirSprintDB sleipnir sleipnir_sprint.lua "Sleipnir Sprint" \
  "Foot and mount races with laps, times and a leaderboard. /sprint" SavedVariables
game FREYA FreyasRunway FreyasRunwayDB freya freyas_runway.lua "Freya's Runway" \
  "A fashion show: a runway queue and a judging panel. /runway" SavedVariables
game AEGIR AegirsCatch AegirsCatchDB aegir aegirs_catch.lua "Ægir's Catch" \
  "Fishing derbies: the biggest and the weirdest catch win. /derby" SavedVariables
game BRAGI BragisVerse BragisVerseDB bragi bragis_verse.lua "Bragi's Verse" \
  "Haiku duels with a syllable checker. /verse" SavedVariables
game ALFAR AlfarRevel AlfarRevelDB alfar alfar_revel.lua "Álfar Revel" \
  "Dance parties on the beat, with streak scores. /revel" SavedVariables
game NORNS NornsDraw NornsDrawDB norns norns_draw.lua "Norns' Draw" \
  "Bingo cards of in-world events. /bingo" SavedVariablesPerCharacter
game HOLMGANG Holmgang HolmgangDB holmgang holmgang.lua "Holmgang" \
  "Friendly duel tournaments: brackets, seeding and a champion. /holmgang" SavedVariables
game LOKI LokisLies LokisLiesDB loki lokis_lies.lua "Loki's Lies" \
  "Silly made-up news from your own adventures. /rumour" SavedVariablesPerCharacter
game TAPESTRY HallTapestry HallTapestryDB tapestry hall_tapestry.lua "Hall Tapestry" \
  "Group photo poses with a countdown and callouts. /tapestry" SavedVariables
# EcoWar is TABLED (founder, 2026-11-13: "skip ecowar for now its busted table it"). Its code and its test stay;
# it is only packaged when COLLECTION_WITH_TABLED=1 (the test build sets it), never in a release or an install.
if [ "${COLLECTION_WITH_TABLED:-0}" = 1 ]; then
game ECOWAR EcoWar EcoWarDB ecowar ecowar.lua "EcoWar" \
  "Team cozy-farming wars: critters and loot, four team modes, a league and ratings. /ecowar" SavedVariables
fi
game NAGLFAR NaglfarCrew NaglfarCrewDB naglfar naglfar_crew.lua "Naglfar Crew" \
  "Sardines: find the hider and squeeze in; last one out loses. /sardines" SavedVariables

# Huginn: quest arrows for orienteering (several at once) with a mini quest log. Account-wide: its waypoints and
# toggles are by quest id and map, the same for every character.
HG_ADDON="${HUGINN_ADDON:-Huginn}"
HG_VAR="${HUGINN_VAR:-HuginnDB}"
for n in "$HG_ADDON" "$HG_VAR"; do
  case "$n" in [A-Za-z_]*) ;; *) die "'$n' is not a Lua/addon name" ;; esac
  case "$n" in *[!A-Za-z0-9_]*) die "'$n' is not a Lua/addon name" ;; esac
done
hg="$OUT/AddOns/$HG_ADDON"
mkdir -p "$hg"
wrap collection/huginn "$hg/huginn_rules.lua" stdlib/reflux/reflux.prn stdlib/collection/huginn.prn
cp runtime/wow/locales/huginn.lua "$hg/locale.lua"
glue runtime/wow/huginn.lua "$hg/huginn.lua" "$HG_ADDON" "$HG_VAR"
toc "$hg/$HG_ADDON.toc" "Huginn" "Quest arrows for orienteering: turn arrows on and off from a mini quest log, several at once, plus waypoints. /huginn" \
  SavedVariables "$HG_VAR" huginn_rules.lua locale.lua huginn.lua

# Ursa: the leveling guide with no written route. Account-wide: how long each level took, and where quests were handed in, on every character.
U_ADDON="${URSA_ADDON:-Ursa}"
U_VAR="${URSA_VAR:-UrsaDB}"
for n in "$U_ADDON" "$U_VAR"; do
  case "$n" in [A-Za-z_]*) ;; *) die "'$n' is not a Lua/addon name" ;; esac
  case "$n" in *[!A-Za-z0-9_]*) die "'$n' is not a Lua/addon name" ;; esac
done
ur="$OUT/AddOns/$U_ADDON"
mkdir -p "$ur"
wrap collection/ursa "$ur/ursa_rules.lua" stdlib/reflux/reflux.prn stdlib/collection/ursa.prn
cp runtime/wow/locales/ursa.lua "$ur/locale.lua"
cp runtime/wow/ursa_sky.lua "$ur/ursa_sky.lua"
glue runtime/wow/ursa.lua "$ur/ursa.lua" "$U_ADDON" "$U_VAR"
toc "$ur/$U_ADDON.toc" "Ursa" "A leveling guide that works out your route as you go: an arrow to the next stop and the four after it. /ursa" \
  SavedVariables "$U_VAR" ursa_rules.lua locale.lua ursa_sky.lua ursa.lua
sed -i 's/^## Dependencies: RefluxCore$/&\n## OptionalDeps: QuestieDB, Questie/' "$ur/$U_ADDON.toc"

# Wow Baby: the auction house scanner. Account-wide: prices are the same whoever looks.
W_ADDON="${WOWBABY_ADDON:-WowBaby}"
W_VAR="${WOWBABY_VAR:-WowBabyDB}"
case "${WOWBABY_KEEP:-30}" in ''|*[!0-9]*|0) die "WOWBABY_KEEP must be a positive integer" ;; esac
for n in "$W_ADDON" "$W_VAR"; do
  case "$n" in [A-Za-z_]*) ;; *) die "'$n' is not a Lua/addon name" ;; esac
  case "$n" in *[!A-Za-z0-9_]*) die "'$n' is not a Lua/addon name" ;; esac
done
wb="$OUT/AddOns/$W_ADDON"
mkdir -p "$wb"
wrap collection/wowbaby "$wb/wowbaby_rules.lua" stdlib/collection/wowbaby.prn
cp runtime/wow/locales/wowbaby.lua "$wb/locale.lua"
glue runtime/wow/wowbaby.lua "$wb/wowbaby.lua" "$W_ADDON" "$W_VAR"
toc "$wb/$W_ADDON.toc" "Wow Baby" "The auction house scanner: press Sync to scan the prices, press it again to save them. It never bids, buys or posts. /wowbaby" \
  SavedVariables "$W_VAR" wowbaby_rules.lua locale.lua wowbaby.lua

# Ursa Minor: a plug-in for Ursa, the sleeping bag's six quests. It keeps nothing of its own (Ursa keeps it for it).
UM_ADDON="${URSAMINOR_ADDON:-UrsaMinor}"
case "$UM_ADDON" in [A-Za-z_]*) ;; *) die "'$UM_ADDON' is not an addon name" ;; esac
case "$UM_ADDON" in *[!A-Za-z0-9_]*) die "'$UM_ADDON' is not an addon name" ;; esac
um="$OUT/AddOns/$UM_ADDON"
mkdir -p "$um"
wrap collection/ursa-minor "$um/ursa_minor_rules.lua" stdlib/collection/ursa_minor.prn
cp runtime/wow/locales/ursa_minor.lua "$um/locale.lua"
glue runtime/wow/ursa_minor.lua "$um/ursa_minor.lua" "$UM_ADDON"
toc "$um/$UM_ADDON.toc" "Ursa Minor" "Ursa's errand to the Cozy Sleeping Bag: six hidden quests on two continents, with an arrow and a word at every stop. /ursa bag" \
  SavedVariables none ursa_minor_rules.lua locale.lua ursa_minor.lua
sed -i -e "s/^## Dependencies: RefluxCore\$/## Dependencies: RefluxCore, $U_ADDON/" -e '/^## SavedVariables: none$/d' "$um/$UM_ADDON.toc"

# Nidhogg: one button that drops junk, and never a weapon.
N_ADDON="${NIDHOGG_ADDON:-Nidhogg}"
N_VAR="${NIDHOGG_VAR:-NidhoggDB}"
for n in "$N_ADDON" "$N_VAR"; do
  case "$n" in [A-Za-z_]*) ;; *) die "'$n' is not a Lua/addon name" ;; esac
  case "$n" in *[!A-Za-z0-9_]*) die "'$n' is not a Lua/addon name" ;; esac
done
nh="$OUT/AddOns/$N_ADDON"
mkdir -p "$nh"
wrap collection/nidhogg "$nh/nidhogg_rules.lua" stdlib/collection/nidhogg.prn
cp runtime/wow/locales/nidhogg.lua "$nh/locale.lua"
glue runtime/wow/nidhogg.lua "$nh/nidhogg.lua" "$N_ADDON" "$N_VAR"
printf '<Bindings>\n  <Binding name="CLICK %sButton:LeftButton" category="ADDONS"/>\n</Bindings>\n' "$N_ADDON" > "$nh/Bindings.xml"
toc "$nh/$N_ADDON.toc" "Nidhogg" "One button that drops the junk in your bags, the cheapest first, and sells it at a vendor. Never a weapon. /junk" \
  SavedVariables "$N_VAR" nidhogg_rules.lua locale.lua nidhogg.lua

# Kinfolk: everybody with one last name, a card each. It reads three other addons' tables if they are there.
K_ADDON="${KINFOLK_ADDON:-Kinfolk}"
K_VAR="${KINFOLK_VAR:-KinfolkDB}"
for n in "$K_ADDON" "$K_VAR"; do
  case "$n" in [A-Za-z_]*) ;; *) die "'$n' is not a Lua/addon name" ;; esac
  case "$n" in *[!A-Za-z0-9_]*) die "'$n' is not a Lua/addon name" ;; esac
done
kf="$OUT/AddOns/$K_ADDON"
mkdir -p "$kf"
wrap collection/kinfolk "$kf/kinfolk_rules.lua" stdlib/collection/kinfolk.prn
cp runtime/wow/locales/kinfolk.lua "$kf/locale.lua"
glue runtime/wow/kinfolk.lua "$kf/kinfolk.lua" "$K_ADDON" "$K_VAR"
toc "$kf/$K_ADDON.toc" "Kinfolk" "Every character with the same last name on one page of cards, to see which one is which. /kin" \
  SavedVariables "$K_VAR" kinfolk_rules.lua locale.lua kinfolk.lua
sed -i -e "s/^## Dependencies: RefluxCore\$/&\n## OptionalDeps: CharacterLedger, $B_ADDON, $F_ADDON/" "$kf/$K_ADDON.toc"

# CollectionHub, built LAST: its registry is read back from every addon this package just built -- each one's
# .toc (title, notes, where it saves) and code (its SLASH_ commands) -- so the window never drifts from the build.
luastr() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }
hub="$OUT/AddOns/$HUB_ADDON"
mkdir -p "$hub"
wrap collection/hub "$hub/hub_rules.lua" stdlib/reflux/reflux.prn stdlib/collection/hub.prn
cp runtime/wow/locales/collection_hub.lua "$hub/locale.lua"
glue runtime/wow/collection_hub.lua "$hub/collection_hub.lua" "$HUB_ADDON" "$HUB_VAR"
{
  echo "-- registry.lua -- every addon in this package, read back from its own .toc and code by"
  echo "-- scripts/wow-package-collection.sh. Generated; do not edit."
  echo "local _, ns = ..."
  echo "ns.build = { version = \"$(luastr "$VERSION")\", interface = $WOW_INTERFACE, keep = $J_KEEP, poll = $J_POLL, journal = \"$J_ADDON\" }"
  echo "ns.addons = {"
  for t in "$OUT"/AddOns/*/*.toc; do
    d="$(dirname "$t")"; folder="$(basename "$d")"
    [ "$folder" = "$HUB_ADDON" ] && continue
    title="$(sed -n 's/^## Title: //p' "$t" | head -1)"
    notes="$(sed -n 's/^## Notes: //p' "$t" | head -1)"
    svkind="$(sed -n 's/^## \(SavedVariables[A-Za-z]*\): .*/\1/p' "$t" | head -1)"
    sv="$(sed -n 's/^## SavedVariables[A-Za-z]*: *\([A-Za-z0-9_]*\).*/\1/p' "$t" | head -1)"
    slashes="$(cat "$d"/*.lua | sed -n 's/^SLASH_\([A-Z0-9_]*[A-Z_]\)[0-9][0-9]* *= *"\(\/[^"]*\)".*/\1 \2/p')"
    key="$(printf '%s\n' "$slashes" | awk 'NF{print $1; exit}')"
    cmds="$(printf '%s\n' "$slashes" | awk 'NF{printf "%s\"%s\"", (n++ ? ", " : ""), $2}')"
    echo "  { folder = \"$(luastr "$folder")\", title = \"$(luastr "${title:-$folder}")\", notes = \"$(luastr "$notes")\","
    echo "    svkind = \"$(luastr "$svkind")\", sv = \"$(luastr "$sv")\", key = \"$(luastr "$key")\", cmds = { $cmds } },"
  done
  echo "}"
} > "$hub/registry.lua"
toc "$hub/$HUB_ADDON.toc" "Collection" "The settings and status of every Collection addon in one window. /collection" \
  SavedVariables "$HUB_VAR" registry.lua hub_rules.lua locale.lua collection_hub.lua

# Re-stamp RefluxCore's version with the release's, so all three agree.
sed -i "s/^## Version: .*/## Version: $VERSION/" "$OUT/AddOns/RefluxCore/RefluxCore.toc"

"$PARENA_BIN" build stdlib/collection/ids.prn -o "$OUT/reader/ids.lua" >/dev/null
cp runtime/wow/journal_reader.lua runtime/wow/journal_read_cli.lua runtime/wow/csv_export.lua runtime/wow/wowbaby_urd.lua "$OUT/reader/"
cp scripts/wowbaby-urd.sh "$OUT/reader/import-prices.sh"
chmod +x "$OUT/reader/import-prices.sh"
cp scripts/collection-csv.sh "$OUT/reader/export-csv.sh"
chmod +x "$OUT/reader/export-csv.sh"
cp scripts/collection-journal-read.sh "$OUT/reader/read-journal.sh"
chmod +x "$OUT/reader/read-journal.sh"

cat > "$OUT/README.txt" <<EOF
Collection of Value -- client $VERSION (WoW interface $WOW_INTERFACE), built by PARENA.

INSTALL
  Copy every folder in AddOns/ into your client's Interface/AddOns folder
  (WoW Forever: <WoW>/_forever_/Interface/AddOns), then restart the client or /reload.

IN GAME
  /collection        every addon's settings and status in one window (also in the game's options, "Collection")
  /huginn            quest arrows: click quests in its mini log to turn arrows on and off; /huginn way <x> <y>
  /fafnir           net inventory: characters, distinct items, item count, gold across the account
  /fafnir <name|id>  who has it, and the net count (shift-click an item link in works too)
  /cov               the journal's state (rows held, trimmed, lost)
  /rock              Hrungnir, your pet rock (/rock pat, /rock hide, /rock show; right-click the rock to pat it)
  /census            Ratatoskr Roll: this week's most loved critters (target one, then /love, /pet or /wave)
  /fortune          Völva: today's fortune again (a new one opens at every login)
  /saga              Saga of Fools: joke achievements, earned and still to come
  /utc               Dagr: the date and time in UTC, in chat; /utc hide, /utc show, /utc size 1-3 for the clock on screen
  /ursa              Ursa: what to do next for the fastest level, with an arrow; /ursa skip, undo, list, levels, size 1-6 (or drag the corner)
  /junk              Nidhogg: the button that drops junk, one stack a press; at a vendor it sells it. Never a weapon
  /kin               Kinfolk: everybody with your last name, a card each; /kin <last name> for another family
  /wowbaby           Wow Baby: the auction house scanner and its Sync button; /wowbaby sync, status, hide, show
  /ursa bag          Ursa Minor: the six hidden quests for the Cozy Sleeping Bag, from level 14; /sleepingbag again, steps
  /ascend            MacroSync: every macro you have the spells for; /ascend healer for mouseover heals; /ascend add only adds; /ascend preview changes nothing
  Each character is learned the first time you log it in; the bank is learned each time you open it,
  mail each time you open the mailbox.

AFTER PLAYING (log out first: the client writes SavedVariables on logout and /reload)
  WOW_WTF_DIR="<WoW>/_forever_/WTF" COLLECTION_EVENTS=<somewhere>/events.ndjson reader/read-journal.sh
  Needs a Lua 5.1 interpreter (LUA51=lua5.1). Appends new events only; exit 3 means rows were trimmed in
  game before a read reached them -- the report names them.
  WOW_WTF_DIR="<WoW>/_forever_/WTF" COLLECTION_CSV_DIR=<somewhere>/csv reader/export-csv.sh
  writes characters.csv (every snapshot: your progression), bags.csv, bags_history.csv (appended each run)
  and inventory_net.csv.
  WOW_WTF_DIR="<WoW>/_forever_/WTF" WOWBABY_DB=<somewhere>/prices URD_BIN=<urd> reader/import-prices.sh
  puts Wow Baby's auction scans into an URD database (stdlib/tsdb); running it twice adds nothing twice. /board in game shows the characters; /board snap takes a snapshot now.
EOF
echo "$VERSION" > "$OUT/VERSION"

echo "wow-package-collection: built $OUT ($VERSION, interface $WOW_INTERFACE): RefluxCore, $J_ADDON, $F_ADDON, $H_ADDON, $R_ADDON, $V_ADDON, $S_ADDON, $D_ADDON,$GAMES_BUILT, $U_ADDON, $W_ADDON, reader"

for a in "$@"; do
  case "$a" in
    --zip)
      command -v zip >/dev/null 2>&1 || die "--zip needs zip"
      zipname="CollectionOfValue-$VERSION.zip"
      (cd "$OUT" && rm -f "../$zipname" && zip -qr "../$zipname" AddOns reader README.txt VERSION)
      echo "wow-package-collection: $(dirname "$OUT")/$zipname" ;;
    --install)
      [ -n "${WOW_ADDONS_DIR:-}" ] || die "--install needs WOW_ADDONS_DIR"
      for d in "$OUT"/AddOns/*/; do
        n="$(basename "$d")"
        rm -rf "${WOW_ADDONS_DIR:?}/$n"
        cp -r "$d" "$WOW_ADDONS_DIR/$n"
      done
      echo "wow-package-collection: installed to $WOW_ADDONS_DIR" ;;
    *) die "unknown option $a" ;;
  esac
done
