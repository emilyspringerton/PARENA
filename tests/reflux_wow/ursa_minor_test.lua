-- tests/reflux_wow/ursa_minor_test.lua -- Ursa Minor (/ursa bag), the way to the sleeping bag, from the packaged client, under real Lua 5.1.
-- usage: lua5.1 ursa_minor_test.lua <client dir (wow-package-collection.sh output)>
-- Its rules by themselves; then a character on maps of the real size who walks wherever Ursa's arrow points, boards what it says, and clicks what it names, until the bag
-- is his: from Orgrimmar, by hearthstone, over Kargath, dying on the way, a level too young, and from the other side.
assert(_VERSION == "Lua 5.1", "must run under Lua 5.1, got " .. tostring(_VERSION))
local client = assert(arg[1])
local passed, failed = 0, 0
local function ok(c, what) if c then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. what) end end
local function eq(got, want, what) ok(got == want, what .. " (got " .. tostring(got) .. ", want " .. tostring(want) .. ")") end

-- map -> continent, west edge, east edge, north edge, south edge, in yards (the client's own numbers for these zones)
local MAPS = { [1411] = { 1, -1962.5, -7250, 1808.33, -1716.67 }, [1413] = { 1, 2622.92, -7510.42, 1612.5, -5143.75 }, [1442] = { 1, 3245.83, -1637.5, 2916.67, -339.58 },
    [1420] = { 0, 3033.33, -1485.42, 3837.5, 825 }, [1424] = { 0, 1066.67, -2133.33, 400, -1733.33 }, [1417] = { 0, -866.67, -4466.67, -133.33, -2533.33 },
    [1432] = { 0, -1993.75, -4752.08, -4487.5, -6327.08 }, [1434] = { 0, 2220.83, -4160.42, -11168.75, -15422.92 }, [1436] = { 0, 3016.67, -483.33, -9400, -11733.33 },
    [1437] = { 0, -389.58, -4525, -2147.92, -4904.17 }, [1418] = { 0, -2079.17, -4566.67, -5889.58, -7547.92 } }
local function yards(map, x, y) local m = MAPS[map]; return m[1], m[4] + (y / 100) * (m[5] - m[4]), m[2] + (x / 100) * (m[3] - m[2]) end

local W, out, frames, env, ns_minor, ns_ursa, saved = nil, {}, {}, nil, nil, nil, nil
local function widget()
    local f = { events = {}, scripts = {}, shown = true }
    local m = { RegisterEvent = function(s, e) s.events[e] = true end, SetScript = function(s, k, fn) s.scripts[k] = fn end, Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end, SetText = function(s, t) s.text = t end }
    m.CreateFontString = widget; m.CreateTexture = widget
    return setmetatable(f, { __index = function(_, k) return m[k] or function() end end })
end
local function vec(x, y) return { GetXY = function() return x, y end } end
local function boot(minor, side)
    frames, out = {}, {}
    env = setmetatable({ print = function(s) out[#out + 1] = s end, time = function() return math.floor(W.now) end, GetTime = function() return W.now end, UIParent = {}, SlashCmdList = {}, UrsaDB = saved,
        GetLocale = function() return "deDE" end, UnitName = function() return "Izz" end, GetRealmName = function() return "" end, UnitClass = function() return "Rogue", "ROGUE", 4 end, UnitRace = function() return "Orc", "Orc", 2 end,
        UnitFactionGroup = function() return side or "Horde" end, UnitLevel = function() return W.level end, UnitXP = function() return 0 end, UnitXPMax = function() return 10000 end, GetPlayerFacing = function() return 0 end,
        CreateVector2D = function(x, y) return { x = x, y = y } end,
        -- the player is asked for on one map a continent, as large as the sea: 60,000 yards each way
        C_Map = { GetBestMapForUnit = function() return W.c == 1 and 1 or 2 end, GetPlayerMapPosition = function() return vec((30000 - W.w) / 60000, (30000 - W.n) / 60000) end,
            GetWorldPosFromMapPos = function(m, p) if m <= 2 then return m == 1 and 1 or 0, vec(30000 - 60000 * p.y, 30000 - 60000 * p.x) end
                if not MAPS[m] then return nil end local c, n, w = yards(m, p.x * 100, p.y * 100); return c, vec(n, w) end },
        C_QuestLog = { GetNumQuestLogEntries = function() local n = 0; for _ in pairs(W.log) do n = n + 1 end return n end, GetMaxNumQuestsCanAccept = function() return 20 end,
            GetInfo = function(i) local k = 0; for id in pairs(W.log) do k = k + 1; if k == i then return { title = "q" .. id, questID = id } end end end, IsComplete = function() return true end,
            GetQuestObjectives = function() return {} end, GetAllCompletedQuestIDs = function() local t = {}; for id in pairs(W.done) do t[#t + 1] = id end return t end } }, { __index = _G })
    env._G = env
    env.CreateFrame = function() local f = widget(); frames[#frames + 1] = f; return f end
    for _, addon in ipairs(minor == false and { "RefluxCore", "Ursa" } or minor == "alone" and { "RefluxCore", "UrsaMinor" } or { "RefluxCore", "Ursa", "UrsaMinor" }) do
        local ns = {}
        if addon == "Ursa" then ns_ursa = ns elseif addon == "UrsaMinor" then ns_minor = ns end
        for line in io.lines(client .. "/AddOns/" .. addon .. "/" .. addon .. ".toc") do
            if line ~= "" and not line:match("^#") then local f = assert(loadfile(client .. "/AddOns/" .. addon .. "/" .. line)); setfenv(f, env); f(addon, ns) end
        end
        for _, f in ipairs(frames) do if f.events.ADDON_LOADED then f.scripts.OnEvent(f, "ADDON_LOADED", addon) end end
    end
    for _, f in ipairs(frames) do if f.events.PLAYER_LOGIN then f.scripts.OnEvent(f, "PLAYER_LOGIN") end end
end
local function fire(e, ...) for _, f in ipairs(frames) do if f.events[e] then f.scripts.OnEvent(f, e, ...) end end end
local function pass(secs) for _ = 1, math.ceil(secs / 0.5) do W.now = W.now + 0.5; for _, f in ipairs(frames) do if f.scripts.OnUpdate and f.shown then f.scripts.OnUpdate(f, 0.5) end end end end
local function look() fire("QUEST_LOG_UPDATE"); pass(2); return ns_ursa.peek().plan end
local function cmd(s) env.SlashCmdList.URSA(s) end
local function at(map, x, y) W.c, W.n, W.w = yards(map, x, y) end
local function new(level, map, x, y) W = { level = level, log = {}, done = {}, now = 1000 }; at(map, x, y) end

-- ---- the rules -------------------------------------------------------------------------------------------------------------------------------------------
new(14, 1411, 50, 14); boot()
local M = env.RefluxCore.modules["collection/ursa-minor"]
local qs = { 7, 8, 9 }
eq(M.minorStage(qs, {}, {}, 13, 14), -1, "too young"); eq(M.minorStage(qs, {}, {}, 14, 14), 1, "take the first"); eq(M.minorStage(qs, {}, { [7] = true }, 14, 14), 2, "hand in the first")
eq(M.minorStage(qs, { [7] = true }, {}, 14, 14), 3, "take the second"); eq(M.minorStage(qs, { [7] = true, [8] = true }, { [9] = true }, 14, 14), 6, "hand in the last"); eq(M.minorStage(qs, { [9] = true }, {}, 14, 14), 0, "all done")
eq(M.minorStage(qs, {}, { [7] = true }, 13, 14), 2, "already under way: no matter how young")
local function leg(n, c, r, gate, ride) return { n = n, w = 0, c = c or 0, r = r or 30, gate = gate or 0, ride = ride or 0 } end
local ls = { leg(0), leg(1000), leg(2000) }
eq(M.minorLeg(ls, -500, 0, 0, 0), 1, "before the first"); eq(M.minorLeg(ls, 10, 0, 0, 0), 2, "been there: the next"); eq(M.minorLeg(ls, 600, 0, 0, 0), 2, "between: ahead, not back")
eq(M.minorLeg(ls, 1700, 0, 0, 1), 3, "past them all: the last"); eq(M.minorLeg(ls, 2000, 0, 0, 3), 3, "at the last: still the last"); eq(M.minorLeg(ls, 0, 0, 1, 2), 0, "on the wrong continent: none")
eq(M.minorLeg({ leg(0, 0, 25, 100), leg(300) }, 280, 200, 0, 0), 1, "a gate: near the end as the crow flies is not near"); eq(M.minorLeg({ leg(0, 0, 25, 100), leg(300) }, 290, 10, 0, 0), 2, "close by the end: you got up there")
eq(M.minorLeg({ leg(0, 0, 30, 0, 1), leg(5000) }, 0, 0, 0, 0), 1, "at the tower: wait for the ship"); eq(M.minorLeg({ leg(0, 0, 30, 0, 1), leg(5000) }, 4000, 0, 0, 1), 2, "put down on the other side")

-- ---- do as she says ------------------------------------------------------------------------------------------------------------------------------------------
local H = { 79007, 79192, 79980, 79974, 79975, 79976 }
local TAKE = { ["Click: Burned-Out Remains"] = true }
local ARRIVE = { ["Zeppelin to Grom'gol"] = { 1434, 31, 29 }, ["Zeppelin to Orgrimmar"] = { 1411, 50.8, 14 }, ["Zeppelin to Undercity"] = { 1420, 61, 59 } }
-- follows the arrow to the end. more(stop, W) may interfere; -> the stops it was sent to, and yards walked
local function follow(quests, more)
    local seen, walked, clicks = {}, 0, 0
    for turn = 1, 6000 do
        local plan = look()
        local p = plan[1]
        if W.done[quests[6]] then return seen, walked, clicks end
        if not (p and p.a) then return seen, walked, clicks, "no way on" end
        if seen[#seen] ~= p.a .. " | " .. p.b then seen[#seen + 1] = p.a .. " | " .. p.b end
        if not (more and more(p, turn)) then
            local s = p.stop
            if s.c ~= W.c then return seen, walked, clicks, "sent over the sea with nothing to board: " .. p.a end
            local d = math.sqrt((s.n - W.n) ^ 2 + (s.w - W.w) ^ 2)
            if d > 6 then local k = math.min(1, 70 / d); W.n, W.w = W.n + (s.n - W.n) * k, W.w + (s.w - W.w) * k; walked = walked + math.min(d, 70)
            elseif ARRIVE[p.a] then at(unpack(ARRIVE[p.a]))
            elseif p.a:match("^Click") then
                clicks = clicks + 1
                local did = false
                for i, id in ipairs(quests) do if W.log[id] and not did then W.log[id] = nil; W.done[id] = true; fire("QUEST_TURNED_IN", id, 100); did = true end end
                if not did then for i, id in ipairs(quests) do if not did and not W.done[id] then W.log[id] = true; fire("QUEST_ACCEPTED", id); did = true end end end
            else return seen, walked, clicks, "stuck at: " .. p.a end
        end
    end
    return seen, walked, clicks, "never got there"
end
local function told(s) for _, l in ipairs(out) do if l:find(s, 1, true) then return true end end return false end

ok(not (look()[1] or {}).a, "says nothing until asked"); out = {}
cmd("bag"); ok(told("to the sleeping bag"), "/ursa bag starts it")
local seen, walked, clicks, why = follow(H)
eq(why, nil, "from Orgrimmar to the bag"); eq(clicks, 12, "twelve clicks: six taken, six handed in")
local at_ = {} for i, s in ipairs(seen) do at_[s:match("^(.-) |")] = at_[s:match("^(.-) |")] or i end
ok(at_["Zeppelin to Grom'gol"] < at_["Swim: out to sea"] and at_["Swim: out to sea"] < at_["Walk: the quiet way"] and at_["Walk: the quiet way"] < at_["Zeppelin to Orgrimmar"] and at_["Zeppelin to Orgrimmar"] < at_["Find: the path up"]
   and at_["Click: Pocket Litter"] < at_["Click: Mound of Dirt"] and at_["Zeppelin to Undercity"] < at_["Go: Tarren Mill"] and at_["Go: the pass of Dun Algaz"] < at_["Click: Carved Figurine"] and at_["Click: Carved Figurine"] < at_["Climb: the broken cart"]
   and at_["Climb: the broken cart"] < at_["Click: Messenger Bag"] and at_["Click: Messenger Bag"] < at_["Click: Rolled-Up Satchel"], "in the right order: " .. table.concat(seen, "; "))
look(); ok(told("The Cozy Sleeping Bag is yours"), "says when it is done"); eq(env.UrsaDB.chars["Izz-"].trail, nil, "and gives the arrow back")
ok(told("level 55"), "warns of the guards"); ok(told("Set your hearthstone"), "says to set the hearthstone before leaving")
local lines = {} for _, l in ipairs(out) do lines[l] = (lines[l] or 0) + 1 end
local quiet = 0 for l, k in pairs(lines) do if l:find("Moonbrook", 1, true) then quiet = k end end
ok(#out < 45, "a word at every stop, not a flood: " .. #out .. " lines"); ok(quiet >= 1, "says why it does not go straight")

new(14, 1413, 50, 30); saved = nil; boot(); cmd("bag")
local hearth = 0
seen, _, _, why = follow(H, function(p) if p.a == "Zeppelin to Undercity" or p.a == "Zeppelin to Orgrimmar" then hearth = hearth + 1; if p.a:find("Undercity") then at(1420, 61.8, 65) else at(1411, 45, 5) end return true end end)
eq(why, nil, "with a hearthstone each way"); ok(hearth >= 2, "used it")

new(20, 1418, 5, 45); saved = nil; W.done = { [79007] = true, [79192] = true, [79980] = true }; W.log = { [79974] = true }; boot(); cmd("bag")
eq(look()[1].a, "Click: Carved Figurine", "from Kargath: straight to the dam, not round by Tarren Mill")

new(14, 1424, 40, 40); saved = nil; W.done = { [79007] = true, [79192] = true, [79980] = true }; W.log = { [79974] = true }; boot(); cmd("bag")
local deaths = 0
seen, _, _, why = follow(H, function(p) if p.a:find("Dun Algaz") and deaths < 6 then local _, n, w = yards(1437, 53.5, 69.5); if math.abs(W.n - n) < 200 then deaths = deaths + 1; at(1437, 49, 41); return true end end end)
eq(why, nil, "dying six times at the pass"); eq(deaths, 6, "did die")

new(14, 1442, 45, 60); saved = nil; W.done = { [79007] = true }; W.log = { [79192] = true }; boot(); cmd("bag")
eq(look()[1].a, "Find: the path up", "from Sun Rock Retreat, below the camp: round by the path, not up the cliff")
at(1442, 40.75, 52.57); W.log = {}; W.done[79192] = true; fire("QUEST_TURNED_IN", 79192, 1); eq(look()[1].a, "Click: Pocket Litter", "the next one is on the same thing")
W.log = { [79980] = true }; fire("QUEST_ACCEPTED", 79980); eq(look()[1].a, "Click: Mound of Dirt", "from the camp to the mound without going down again")

new(12, 1411, 50, 14); saved = nil; boot(); out = {}; cmd("bag"); look()
ok(told("needs level 14, 2 to go"), "too young: says so"); ok(not (look()[1] or {}).a, "and Ursa goes on as always"); local n0 = #out; look(); eq(#out, n0, "says it once")
W.level = 14; fire("PLAYER_LEVEL_UP", 14); eq(look()[1].a, "Go: Camp Taurajo", "takes over by itself at 14")
cmd("skip"); ok(told("/ursa bag stops it"), "skip does not skip an errand"); fire("PLAYER_LOGOUT"); saved = env.UrsaDB; boot(); eq(look()[1].a, "Go: Camp Taurajo", "still on after logging in again")
cmd("bag"); ok(told("arrow back"), "/ursa bag again stops it"); ok(not (look()[1] or {}).a, "and it is Ursa's again")
out = {}; env.SlashCmdList.URSAMINOR("steps"); eq(#out, 7, "/sleepingbag steps: a head and six"); env.SlashCmdList.URSAMINOR(""); look(); out = {}; env.SlashCmdList.URSAMINOR("again"); ok(told("Camp Taurajo"), "/sleepingbag again repeats it")

local A = { 79008, 79192, 79980, 79974, 79975, 79976 }
new(14, 1436, 50, 50); saved = nil; boot(true, "Alliance"); cmd("bag")
seen, _, _, why = follow(A, function(p) if p.stop.c ~= W.c then W.c, W.n, W.w = p.stop.c, p.stop.n + 300, p.stop.w; return true end end)
eq(why, nil, "the other side gets there too"); ok(seen[1]:find("wrecked cart"), "and begins in Westfall")

-- words: one for everything it can say, and short enough for the panel
local words = ns_minor.catalogue.enUS
for _, side in pairs(ns_minor.data) do for i = 1, 12 do for _, list in ipairs({ side[i].legs, side[i].rides or {} }) do for _, l in ipairs(list) do
    for _, k in ipairs({ "T_", "S_", "SAY_" }) do if not words[k .. l[1]] then ok(false, "no word " .. k .. l[1]) end end
    if #words["T_" .. l[1]] > 34 or #words["S_" .. l[1]] > 60 then ok(false, "too long for the panel: " .. l[1]) end
end end end end
saved = nil; new(14, 1411, 50, 14); boot(false); cmd("bag"); ok(told("/ursa"), "Ursa without the plug-in: help, no error")
boot("alone"); ok(told("I need Ursa"), "the plug-in without Ursa says what it needs")
print(string.format("ursa_minor_test: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
