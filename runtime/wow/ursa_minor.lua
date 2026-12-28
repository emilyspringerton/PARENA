-- runtime/wow/ursa_minor.lua -- Ursa Minor: the sleeping bag. A plug-in for Ursa (/ursa bag): six quests from things lying about on both continents, which
-- no one gives you and nothing points at, for the Cozy Sleeping Bag. It hands Ursa the stops (Ursa.trail); Ursa draws the arrow. Which stop is next is
-- PARENA (stdlib/collection/ursa_minor.prn). What is here is the places.
--
-- Where they come from: the six quests, their numbers and the things to click are in the game's own data as QuestieDB has it for Forever, and four published
-- guides agree with them. The way between is chosen here, from where creatures stand in that data: through Westfall it passes 10 that would attack within 30
-- yards, where the straight line has 21 to 29. The shape of the land is NOT in that data. A point can lie on the wrong side of a hill; the words say to use your eyes.
--
-- /ursa bag, /sleepingbag   start or stop      /sleepingbag again   what it last said      /sleepingbag steps   the six, and which this character has done

local ADDON = "@ADDON@"
local _, ns = ...
local M = RefluxCore and RefluxCore.modules and RefluxCore.modules["collection/ursa-minor"]
local function L(key)
    local c, loc = ns.catalogue, GetLocale and GetLocale() or "enUS"
    return c and ((c[loc] and c[loc][key]) or c.enUS[key]) or key
end
local function F(key, ...) return string.format(L(key), ...) end
if not M then print("|cffff5555" .. F("MISSING", ADDON) .. "|r"); return end
if not (Ursa and Ursa.trail) then print("|cffff5555" .. F("NO_URSA", ADDON) .. "|r"); return end

local MIN = 14
local DUROTAR, BARRENS, TIRISFAL, HILLSBRAD, ARATHI, LOCH, STRANGLE, WESTFALL, WETLANDS, STONETALON = 1411, 1413, 1420, 1424, 1417, 1432, 1434, 1436, 1437, 1442

-- { word (T_, S_ and SAY_ in the catalogue), map, x, y, more }
local TOWER, WRECK, PLANK = { "TOWER", BARRENS, 46.36, 73.90 }, { "WRECK", WESTFALL, 37.41, 50.70 }, { "PLANK", WESTFALL, 37.36, 50.77 }
local PLANK_B = { "PLANK", BARRENS, 46.39, 73.82 }
local LITTER, MOUND, FIGURE = { "LITTER", STONETALON, 40.75, 52.57 }, { "MOUND", STONETALON, 39.62, 49.82 }, { "FIGURE", LOCH, 49.45, 12.86 }
local BAG, SATCHEL = { "BAG", ARATHI, 22.48, 24.14 }, { "SATCHEL", ARATHI, 22.48, 24.15 }
local CART = { "CART", HILLSBRAD, 87.3, 49.6, { r = 6, gate = 60 } }
local FOOT = { "FOOT", STONETALON, 50.9, 52.3, { r = 25, gate = 200 } }
local TO_KALIMDOR = { { "ZEP_ORG", STRANGLE, 31.43, 29.91 }, { "ZEP_ORG", TIRISFAL, 60.74, 58.87 } }
local TO_UNDERCITY, TO_GROMGOL = { { "ZEP_UC", DUROTAR, 50.82, 13.54 } }, { { "ZEP_STV", DUROTAR, 50.69, 12.89 } }

-- for each quest: [2i - 1] take it, [2i] hand it in: legs, and what leaves for there from the other continent
local HORDE = { quests = { 79007, 79192, 79980, 79974, 79975, 79976 },
    { legs = { { "TAURAJO", BARRENS, 44.45, 59.15 }, TOWER }, rides = TO_KALIMDOR },
    { legs = { { "ZEP_STV", TIRISFAL, 61.78, 59.18, { ride = 1 } }, { "SEA", STRANGLE, 17, 24, { r = 120 } }, { "SEA2", STRANGLE, 17, 8, { r = 120 } }, { "SHORE", WESTFALL, 33, 87, { r = 70 } },
               { "QUIET", WESTFALL, 32.3, 79 }, { "QUIET", WESTFALL, 35, 70 }, { "QUIET", WESTFALL, 42, 61.5 }, { "QUIET", WESTFALL, 42.4, 53 }, { "QUIET", WESTFALL, 41, 47.6 }, WRECK }, rides = TO_GROMGOL },
    { legs = { PLANK }, rides = TO_GROMGOL },
    { legs = { { "MALAKA", STONETALON, 71.25, 95.02, { r = 60 } }, FOOT, LITTER }, rides = TO_KALIMDOR },
    { legs = { FOOT, LITTER }, rides = TO_KALIMDOR },
    { legs = { FOOT, MOUND }, rides = TO_KALIMDOR },
    { legs = { FOOT, MOUND }, rides = TO_KALIMDOR },
    { legs = { { "TARREN", HILLSBRAD, 60.14, 18.62 }, { "GAP", HILLSBRAD, 87.3, 49.6, { r = 60 } }, { "SPAN", ARATHI, 45.4, 91.9 }, { "WET", WETLANDS, 51, 8 }, { "ALGAZ", WETLANDS, 53.5, 69.5, { r = 50 } },
               { "PASS", LOCH, 25.5, 11, { r = 50, by = 300 } }, FIGURE }, rides = TO_UNDERCITY },
    { legs = { FIGURE }, rides = TO_UNDERCITY },
    { legs = { { "SPAN2", WETLANDS, 51, 8 }, { "WALL", ARATHI, 45.4, 91.9 }, CART, BAG }, rides = TO_UNDERCITY },
    { legs = { CART, BAG }, rides = TO_UNDERCITY },
    { legs = { CART, SATCHEL }, rides = TO_UNDERCITY },
}
-- the other side walks among friends: only where to go
local ALLIANCE = { quests = { 79008, 79192, 79980, 79974, 79975, 79976 },
    { legs = { WRECK } }, { legs = { TOWER } }, { legs = { PLANK_B } }, { legs = { FOOT, LITTER } }, { legs = { FOOT, LITTER } }, { legs = { FOOT, MOUND } }, { legs = { FOOT, MOUND } },
    { legs = { FIGURE } }, { legs = { FIGURE } }, { legs = { CART, BAG } }, { legs = { CART, BAG } }, { legs = { CART, SATCHEL } } }

local place = setmetatable({}, { __mode = "k" })
local function points(list, world)
    local out = {}
    for i, l in ipairs(list or {}) do
        local p = place[l]
        if not p then
            local c, n, w = world(l[2], l[3] / 100, l[4] / 100)
            if not c then return nil end
            local more = l[5] or {}
            p = { n = math.floor(n + 0.5), w = math.floor(w + 0.5), c = c, r = more.r or 35, ride = more.ride or 0, gate = more.gate or 0, by = more.by or 0, word = l[1] }
            place[l] = p
        end
        out[i] = p
    end
    return out
end

local last, tip, waiting = nil, nil, nil
local function row(p) return { a = L("T_" .. p.word), b = L("S_" .. p.word), n = p.n, w = p.w, c = p.c } end
local function say(key, word)
    if key == tip then return end
    tip = key
    ns.said = word
    print(F("SAY", ADDON, word))
end

-- me: { level, done, log, n, w, c, faction, world, state }. -> rows for Ursa's list; or nil and "wait" (Ursa goes on as always), or nil and "done"
local function plan(me)
    local side, st = me.faction == "Alliance" and ALLIANCE or HORDE, me.state
    local stage = M.minorStage(side.quests, me.done, me.log, me.level, MIN)
    if stage == 0 then return nil, "done" end
    if stage < 0 then
        if waiting ~= me.level then waiting = me.level; print(F("YOUNG", ADDON, MIN, MIN - me.level)) end
        return nil, "wait"
    end
    local s = side[stage]
    local legs, rides = points(s.legs, me.world), points(s.rides, me.world)
    if not legs then return nil, "wait" end
    -- a hearthstone, a flight, a ship: where you were says nothing about where to go on
    if st.stage ~= stage or not last or last.c ~= me.c or M.minorYards(last.n, last.w, me.n, me.w) > 800 then st.at = 0 end
    last = { n = me.n, w = me.w, c = me.c }
    st.stage = stage
    st.at = M.minorLeg(legs, me.n, me.w, me.c, st.at or 0)
    local rows, first = {}, nil
    if st.at > 0 then
        for i = st.at, #legs do rows[#rows + 1] = row(legs[i]) end
        first = legs[st.at]
    else
        local i = rides and M.minorNearest(rides, me.n, me.w, me.c) or 0
        if i > 0 then first = rides[i]; rows[1] = row(first) end
        for _, p in ipairs(legs) do if p.ride == 0 and p.c ~= me.c then rows[#rows + 1] = row(p) end end
    end
    for k = stage + 1, #side do if k % 2 == 0 then local l = points(side[k].legs, me.world); rows[#rows + 1] = l and row(l[#l]) or nil end end
    if first then
        local words = L("SAY_" .. first.word)
        if stage % 2 == 1 and first == legs[#legs] and stage > 1 then words = L("SAY_TAKE") end
        say(stage .. ":" .. first.word .. ":" .. (st.at or 0), words)
    end
    return rows
end

local function steps(me)
    local side = me.faction == "Alliance" and ALLIANCE or HORDE
    print(F("STEPS", ADDON))
    for i, id in ipairs(side.quests) do print("  " .. i .. ". " .. L("Q" .. i) .. ": " .. L(me.done[id] and "DONE" or me.log[id] and "LOGGED" or "OPEN")) end
end

Ursa.trail({ key = "bag", plan = plan,
    start = function(me) tip, last, waiting = nil, nil, nil; me.state.stage = nil; print(F("START", ADDON)) end,
    stop = function() print(F("STOP", ADDON)) end,
    done = function() print(F("FINISHED", ADDON)) end })

SLASH_URSAMINOR1 = "/sleepingbag"
SlashCmdList["URSAMINOR"] = function(msg)
    msg = (msg or ""):match("^%s*(.-)%s*$"):lower()
    if msg == "again" then print(F("SAY", ADDON, ns.said or L("NOTHING_YET")))
    elseif msg == "steps" then local me = Ursa.me(); if me then steps(me) end
    elseif msg == "" then Ursa.toggle("bag")
    else print(L("HELP")) end
end
ns.data = { HORDE = HORDE, ALLIANCE = ALLIANCE }      -- for tests
