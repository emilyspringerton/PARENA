-- runtime/wow/locales/kinfolk.lua -- Kinfolk's catalogue. Data, not code; enUS fallback.
local _, ns = ...
local enUS = {
    MISSING = "%s: RefluxCore's collection/kinfolk module is missing; no family page.",
    TITLE = "%s  (%d)", NO_LAST = "no last name", NOBODY = "%s: I do not know anybody yet. Log a character in once with me switched on.",
    NO_MATCH = "%s: nobody with a last name like \"%s\". I know: %s", HELP = "%s: /kin -- your family   /kin <last name> -- another one   the arrows go through all of them",
    LEVEL_CLASS = "Level %d %s", CLASS_ONLY = "%s", NO_CLASS = "not logged in since I came", RACE_ZONE = "%s", ZONE = "in %s",
    AGO_0 = "just now", AGO_1 = "%d min ago", AGO_2 = "%d h ago", AGO_3 = "%d days ago", NOW = "you are playing this one",
    WEARS = "Wearing:", CARRIES = "Carries most of:", PLAYED = "%d hours played", NEXT = "next family", PREV = "family before",
    -- the client names races by a token, and some of the tokens are not what people say
    RACE_Scourge = "Undead", RACE_NightElf = "Night Elf", RACE_BloodElf = "Blood Elf", RACE_Tauren = "Tauren",
}
ns.catalogue = { enUS = enUS }
