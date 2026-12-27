-- runtime/wow/locales/dagr.lua -- Dagr's catalogue. Data, not code; a missing key falls back to enUS.
local _, ns = ...
local enUS = {
    CLOCK = "%s UTC",
    HIDDEN = "The UTC clock is hidden. /utc show brings it back.",
    HELP = "/utc -- the date and time in chat   /utc hide, /utc show -- the clock   /utc size 1, 2 or 3 -- how big   Drag it to move it.",
}
local enGB = {}
for k, v in pairs(enUS) do enGB[k] = v end
ns.catalogue = { enUS = enUS, enGB = enGB }
