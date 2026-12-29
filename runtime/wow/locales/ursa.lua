-- runtime/wow/locales/ursa.lua -- Ursa's catalogue. Data, not code; enUS fallback.
local _, ns = ...
local enUS = {
    HELP = "/ursa -- show or hide it   /ursa skip -- not this quest   /ursa undo -- yes, that quest after all   /ursa list -- the next stops in chat   "
        .. "/ursa levels -- how long each level took, on every character   /ursa size 1-6, or drag the corner   "
        .. "Click a stop for its quest in Questie, and to turn the arrow to it; right-click for the map.",
    MISSING = "%s: RefluxCore's collection/ursa module is missing; no guide.",
    NO_DB = "%s: I can guide you through what is in your quest log, but to find new quests I read QuestieDB (it comes with Questie). It is not loaded: %s",
    READING = "looking at the sky...", NOTHING = "Nothing left that I know of here", NOTHING_HINT = "kill what is your level, or move on",
    NO_POS = "I cannot see where you are (inside an instance?)",
    TAKE = "Take: %s", KILL = "Kill: %s", GET = "Get: %s", USE = "Find: %s", GO = "Go: %s", HAND = "Hand in: %s",
    FROM = "from %s", TO = "to %s", FORQ = "for %s", THEN = "then  %s",
    YARDS = "%d yd", HERE = "right here", AREA = "you are in the right place", FAR = "over the sea: boat or zeppelin",
    SIDE_0 = "ahead", SIDE_1 = "ahead, left", SIDE_2 = "left", SIDE_3 = "behind, left", SIDE_4 = "behind", SIDE_5 = "behind, right", SIDE_6 = "right", SIDE_7 = "ahead, right",
    COMPASS_0 = "north", COMPASS_1 = "north-west", COMPASS_2 = "west", COMPASS_3 = "south-west", COMPASS_4 = "south", COMPASS_5 = "south-east", COMPASS_6 = "east", COMPASS_7 = "north-east",
    PICKED = "your pick", PICK = "%s: %s -- %s. The arrow points there; click it again to let go.", UNPICK = "%s: back to my own order.", NOWHERE = "I do not know where",
    PLACE = "%s %.1f, %.1f", TIP_LEVEL = "Quest level %d", TIP_XP = "about %d xp, with the kills on the way", TIP_WHERE = "Next: %s", TIP_GET = "You get:", TIP_CHOOSE = "Choose one:", TIP_CHOICE = "one of %d things", TIP_REWARDS = "Rewards:", TIP_READING = "still looking up the rewards...", TIP_GIVER = "Pick it up from %s",
    TIP_CLICK = "Click: details in Questie, and the arrow", TIP_LETGO = "Click: let go of it", TIP_MAP = "Right-click: show it on the map", TIP_SIZE = "Drag to make it bigger or smaller", TIP_CLASS = "%s quest: always in the list",
    MAP_COMBAT = "%s: the map cannot be opened in a fight.", MAP_NONE = "%s: I cannot find that on a map.",
    LEVEL = "level %d, %d%%", PACE = "%d xp an hour", ETA = "%s to go", RESTED = "rested %d%%", TRAINER = "new skills at your trainer", LOST = "%d in your log I cannot place",
    SKIPPED = "%s: not %s, then. /ursa undo if you change your mind.", UNDONE = "%s: %s is back.", NO_SKIP = "%s: nothing to undo.", TRAIL_SKIP = "%s: this is an errand, not a quest to weigh up. /ursa %s stops it.", NONE_NOW = "%s: there is no stop to skip.",
    LIST_HEAD = "%s: from here:", LIST_ROW = "  %d. %s  (%s)",
    LEVELS_HEAD = "%s: time to each level, as long as I was watching:", LEVELS_ROW = "  %s, level %d: %s in all", LEVELS_NONE = "%s: nobody has levelled while I was watching yet.",
    DING = "%s: level %d. That one took %s.", HOURS = "%d h %02d min", MINUTES = "%d min",
}
ns.catalogue = { enUS = enUS }
