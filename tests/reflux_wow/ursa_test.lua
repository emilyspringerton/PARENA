-- tests/reflux_wow/ursa_test.lua -- Ursa, the leveling guide, from the packaged client, under real Lua 5.1.
-- usage: lua5.1 ursa_test.lua <client dir (wow-package-collection.sh output)>
-- Its rules by themselves; then the add-on in a stubbed client with a small made-up quest database, where a character does whatever Ursa says,
-- walking there, until there is nothing left: he must finish every quest that is for him, take none that is not, and not wander.
assert(_VERSION == "Lua 5.1", "must run under Lua 5.1, got " .. tostring(_VERSION))
local client = assert(arg[1])
local passed, failed = 0, 0
local function ok(c, what) if c then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. what) end end
local function eq(got, want, what) ok(got == want, what .. " (got " .. tostring(got) .. ", want " .. tostring(want) .. ")") end

-- ---- a country: 1000 x 1000 yards, map 77 (area 7), and an island across the sea, map 78 (area 8) -------------------------------------------------
-- quests: { name, min, level, giver, objective, taker, xp, more }
local PEOPLE = { [1] = { "Ada", 50, 50 }, [2] = { "Bo", 52, 50 }, [3] = { "Cato", 20, 80 }, [4] = { "Una of the Other Side", 50, 52, "A" }, [5] = { "Isla", 50, 50, "H", 8 } }
local BEASTS = { [11] = { "Marsh Boar", 1, 0, { { 60, 50 }, { 61, 50 }, { 62, 51 }, { 95, 95 } } }, [12] = { "Reed Wolf", 2, 0, { { 60, 52 }, { 61, 53 } } }, [13] = { "Old Grim", 5, 1, { { 70, 50 } } },
                 [14] = { "Mud Crab", 3, 0, { { 20, 85 }, { 22, 86 } } } }
local THINGS = { [21] = { "Lost Barrel", { { 58, 47 }, { 59, 48 } } } }
local QUESTS = {
    [101] = { "Too Many Boars", 1, 1, 1, { 1, 11 }, 1, 300 }, [102] = { "Wolf Teeth", 1, 2, 2, { 3, 31 }, 2, 300 }, [103] = { "Barrels", 1, 2, 2, { 2, 21 }, 1, 200 },
    [104] = { "Tell Cato", 1, 2, 1, nil, 3, 150, { single = { 101 } } }, [105] = { "Crabs", 2, 3, 3, { 1, 14 }, 3, 400, { single = { 104 } } },
    [106] = { "Grim's End", 1, 3, 2, { 1, 13 }, 2, 900 },                                     -- an elite: not by yourself
    [107] = { "Not Yours", 1, 1, 4, { 1, 11 }, 4, 900 },                                       -- the other side's
    [108] = { "Priests Only", 1, 1, 1, { 1, 11 }, 1, 900, { classes = 16 } }, [109] = { "Every Day", 1, 1, 1, { 1, 11 }, 1, 900, { special = 1 } },
    [110] = { "One or the Other", 1, 2, 1, { 1, 12 }, 1, 250, { excl = { 111 } } }, [111] = { "The Other", 1, 2, 2, { 1, 12 }, 2, 200, { excl = { 110 } } },
    [112] = { "When You Are Older", 30, 30, 1, { 1, 11 }, 1, 5000 }, [113] = { "Winter Gifts", 1, 1, 1, nil, 2, 900, { sort = -22 } },
    [114] = { "Across the Water", 1, 2, 5, { 1, 11 }, 5, 100 }, [115] = { "Smith's Eye", 1, 1, 1, nil, 2, 900, { skill = { 164, 1 } } },
}
local function database()
    local function field(t, f) return function(id) local v = t[id]; if v == nil then return nil end return f(v, id) end end
    local function spawns(list, area) local o = {}; for i, p in ipairs(list) do o[i] = { p[1], p[2] } end return { [area or 7] = o } end
    local Q = { GetAllIds = function() local o = {}; for id in pairs(QUESTS) do o[#o + 1] = id end table.sort(o); return o end, Exists = function(id) return QUESTS[id] ~= nil end }
    setmetatable(Q, { __index = function() return function() return nil end end })
    Q.name, Q.requiredLevel, Q.questLevel = field(QUESTS, function(q) return q[1] end), field(QUESTS, function(q) return q[2] end), field(QUESTS, function(q) return q[3] end)
    Q.startedBy, Q.finishedBy = field(QUESTS, function(q) return { { q[4] } } end), field(QUESTS, function(q) return { { q[6] } } end)
    Q.objectives = field(QUESTS, function(q) return q[5] and { [q[5][1]] = { { q[5][2], nil, 0 } } } or {} end)
    local function more(k, d) return field(QUESTS, function(q) local v = q[8] and q[8][k]; if v == nil then return d end return v end) end
    Q.preQuestSingle, Q.exclusiveTo, Q.requiredClasses, Q.specialFlags, Q.zoneOrSort, Q.requiredSkill = more("single"), more("excl"), more("classes", 0), more("special", 0), more("sort", 7), more("skill")
    Q.requiredSpell, Q.nextQuestInChain, Q.breadcrumbForQuestId = more("x", 0), more("x", 0), more("crumb", 0)
    local function creature(id, f, g) if PEOPLE[id] then return f(PEOPLE[id]) elseif BEASTS[id] then return g(BEASTS[id]) end end
    local N = { name = function(id) return creature(id, function(p) return p[1] end, function(b) return b[1] end) end,
        spawns = function(id) return creature(id, function(p) return spawns({ { p[2], p[3] } }, p[5]) end, function(b) return spawns(b[4]) end) end,
        friendlyToFaction = function(id) return creature(id, function(p) return p[4] or "H" end, function() return "AH" end) end,
        npcFlags = function(id) return PEOPLE[id] and 2 or 0 end, rank = function(id) return creature(id, function() return 0 end, function(b) return b[3] end) end,
        minLevel = function(id) return creature(id, function() return 10 end, function(b) return b[2] end) end }
    N.maxLevel = N.minLevel
    local db = {}
    for id, q in pairs(QUESTS) do db[id] = { q[3], q[7] } end
    return { Quest = Q, Npc = N, Object = { name = function(id) return THINGS[id][1] end, spawns = function(id) return spawns(THINGS[id][2]) end },
        -- things that pay: a cape and boots to choose from, and a purse that comes with it, for every quest but 102
        Item = { GetAllIds = function() return { 31, 41, 42, 43 } end, GetRaw = function(id, k) if k ~= "questRewards" or id < 41 then return nil end local o = {}; for q in pairs(QUESTS) do if q ~= 102 then o[#o + 1] = q end end return o end,
                 name = function(id) return ({ [41] = "Fen Cape", [42] = "Fen Boots", [43] = "Fen Purse" })[id] or "Wolf Tooth" end, npcDrops = function(id) return id == 31 and { 12 } or nil end, objectDrops = function() end, vendors = function() end },
        Enum = { raceMaskById = { [2] = 2 } },
        Support = { Get = function(k) if k == "QuestXP" then return { db = db } end
            return { private = { areaIdToUiMapId = "return { [7] = 77, [8] = 78 }", areaIdToUiMapIdOverride = "return {}" } } end } }
end

-- ---- the client ---------------------------------------------------------------------------------------------------------------------------------------
local W = { x = 0.5, y = 0.51, map = 77, level = 1, xp = 0, log = {}, done = {}, now = 1000, facing = 0 }
local out, frames, saved = {}, {}, nil
local env
local function widget(kind)
    local f = { kind = kind, events = {}, scripts = {}, shown = true, kids = {} }
    local m = { RegisterEvent = function(s, e) s.events[e] = true end, SetScript = function(s, k, fn) s.scripts[k] = fn end, Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end,
        SetText = function(s, t) s.text = t end, SetRotation = function(s, r) s.rotation = r end, SetHeight = function(s, h) s.height = h end, SetScale = function(s, v) s.scale = v end }
    m.CreateFontString = function(s) local t = widget("text"); s.kids[#s.kids + 1] = t; return t end
    m.CreateTexture = function(s) local t = widget("texture"); s.kids[#s.kids + 1] = t; return t end
    return setmetatable(f, { __index = function(_, k) return m[k] or function() end end })
end
local function vec(x, y) return { GetXY = function() return x, y end } end
local function boot(with_db)
    frames, out = {}, {}
    env = setmetatable({ print = function(s) out[#out + 1] = s end, time = function() return math.floor(W.now) end, GetTime = function() return W.now end, UIParent = {}, SlashCmdList = {}, UrsaDB = saved,
        GetLocale = function() return "frFR" end, UnitName = function(u) return u == "player" and "Izz" or W.target end, GetRealmName = function() return "Den" end,
        UnitClass = function() return "Hunter", "HUNTER", 3 end, UnitRace = function() return "Orc", "Orc", 2 end, UnitFactionGroup = function() return "Horde" end,
        UnitLevel = function() return W.level end, UnitXP = function() return W.xp end, UnitXPMax = function() return 1000 * W.level end, GetXPExhaustion = function() return 500 end,
        GetPlayerFacing = function() return W.facing end, CreateVector2D = function(x, y) return { x = x, y = y } end, IsMounted = function() return false end,
        C_Map = { GetBestMapForUnit = function() return W.map end, GetPlayerMapPosition = function() return W.map and vec(W.x, W.y) end,
            GetWorldPosFromMapPos = function(m, p) if m == 77 then return 1, vec(5000 - 1000 * p.y, 3000 - 1000 * p.x) elseif m == 78 then return 0, vec(-1000 * p.y, -1000 * p.x) end end },
        C_QuestLog = { GetNumQuestLogEntries = function() return #W.log + 1 end, GetMaxNumQuestsCanAccept = function() return W.max or 20 end,
            GetInfo = function(i) if i == 1 then return { title = "The Fen", isHeader = true } end local q = W.log[i - 1]; return q and { title = q.title, questID = q.id } end,
            IsComplete = function(id) for _, q in ipairs(W.log) do if q.id == id then return q.complete end end end,
            GetQuestObjectives = function(id) for _, q in ipairs(W.log) do if q.id == id then return q.obj end end end,
            GetAllCompletedQuestIDs = function() local t = {}; for id in pairs(W.done) do t[#t + 1] = id end return t end } }, { __index = _G })
    env._G = env
    env.CreateFrame = function(_, name) local f = widget("frame"); frames[#frames + 1] = f; if name then env[name] = f end return f end
    if with_db then env.GetLibQuestieDB = function(contract, who) eq(contract, 7, "asks for the contract it was written against"); eq(who, "Ursa", "and says who it is"); return database() end end
    local ns
    for _, addon in ipairs({ "RefluxCore", "Ursa" }) do
        ns = {}
        for line in io.lines(client .. "/AddOns/" .. addon .. "/" .. addon .. ".toc") do
            if line ~= "" and not line:match("^#") then
                local f = assert(loadfile(client .. "/AddOns/" .. addon .. "/" .. line)); setfenv(f, env); f(addon, ns)
            end
        end
        for _, f in ipairs(frames) do if f.events.ADDON_LOADED then f.scripts.OnEvent(f, "ADDON_LOADED", addon) end end
    end
    return ns
end
local function fire(e, ...) for _, f in ipairs(frames) do if f.events[e] then f.scripts.OnEvent(f, e, ...) end end end
local function pass(secs, dt) dt = dt or 0.05; for _ = 1, math.ceil(secs / dt) do W.now = W.now + dt; for _, f in ipairs(frames) do if f.scripts.OnUpdate and f.shown then f.scripts.OnUpdate(f, dt) end end end end
local function cmd(s) out = {}; env.SlashCmdList.URSA(s); return table.concat(out, "\n") end
local function settle(ns) pass(0.2); for _ = 1, 400 do if not ns.peek().busy then break end pass(0.05) end end

-- ---- the rules ------------------------------------------------------------------------------------------------------------------------------------------
local ns = boot(true)
local G = env.RefluxCore.modules["collection/ursa"]
eq(G.ursaXp(10, 5, 1000), 1000, "five levels over a quest it still pays in full"); eq(G.ursaXp(12, 5, 1000), 600, "seven over, six tenths"); eq(G.ursaXp(40, 5, 1000), 100, "never less than a tenth")
eq(G.ursaKillXp(10, 10), 95, "a creature of your level"); eq(G.ursaKillXp(10, 12), 104, "two over"); eq(G.ursaKillXp(20, 9), 0, "a grey one")
eq(G.ursaHard(5, 10), 0, "five levels over you: leave it"); ok(G.ursaHard(5, 8) > G.ursaHard(5, 6), "the higher, the longer")
eq(G.ursaBearing(0, 0, 10, 0), 0, "north"); eq(G.ursaBearing(0, 0, 0, 10), 90, "west is a quarter turn to the left"); eq(G.ursaBearing(0, 0, -10, 0), 180, "south"); eq(G.ursaBearing(0, 0, 0, -10), 270, "east")
eq(G.ursaSide(0), 0, "ahead"); eq(G.ursaSide(350), 0, "still ahead"); eq(G.ursaSide(90), 2, "left"); eq(G.ursaSide(270), 6, "right")
eq(G.ursaNeed(1), 400, "level 1 asks for 400"); eq(G.ursaNeed(10), 7600, "level 10 for 7,600"); eq(G.ursaNeed(59), 209800, "level 59 for 209,800")
local s = G.ursaSpot({ { 0, 0, 1 }, { 10, 0, 1 }, { 20, 0, 1 }, { 900, 0, 1 } }, -50, 0, 1); ok(s[1] == 10 and s[4] == 3, "where they are thick, not the one at the edge")
ok(not G.ursaBit(8589934770, 1) and G.ursaBit(8589934770, 2) and G.ursaBit(8589934770, 8589934592) and G.ursaBit(0, 1), "races past 32 bits")
do  -- something on the way goes first, and something behind you waits
    local function q(id, xp, ...) return { id = id, xp = xp, at = 1, steps = { ... } } end
    local function st(n, w, k) return { kind = k or 2, n = n, w = w, c = 1, work = 20 } end
    local meh = { level = 5, n = 0, w = 0, c = 1, room = 5 }
    local p = G.ursaPlan({ q(1, 1000, st(400, 0)), q(2, 400, st(200, 20)), q(3, 300, st(-600, 0)) }, meh, 0, 3)
    ok(p[1].q == 2 and p[2].q == 1 and p[3].q == 3, "what lies on the way goes first, what is behind you last")
    p = G.ursaPlan({ q(1, 1000, st(10, 0, 1)), q(2, 100, st(300, 0)) }, { level = 5, n = 0, w = 0, c = 1, room = 0 }, 0, 3); ok(#p == 1 and p[1].q == 2, "with a full log it takes nothing")
    eq(#G.ursaPlan({}, meh, 0, 5), 0, "nothing to do is no plan")
end

-- ---- a life ----------------------------------------------------------------------------------------------------------------------------------------------
local KIND = { [1] = "monster", [2] = "object", [3] = "item" }
local function dist(x, y) return 1000 * math.sqrt((W.x - x) ^ 2 + (W.y - y) ^ 2) end
local function go(x, y) W.now = W.now + dist(x, y) * 1.3 / 7; W.walked = (W.walked or 0) + dist(x, y); W.x, W.y = x, y end
local function xp(n) local need = 1000 * W.level; W.xp = W.xp + n; fire("PLAYER_XP_UPDATE"); if W.xp >= need then W.xp = W.xp - need; W.level = W.level + 1; fire("PLAYER_LEVEL_UP", W.level); fire("PLAYER_XP_UPDATE") end end
local function accept(id) local o = QUESTS[id][5]; local e = { id = id, title = QUESTS[id][1], complete = not o, obj = {} }
    if o then local name = o[1] == 1 and BEASTS[o[2]][1] or o[1] == 2 and THINGS[o[2]][1] or "Wolf Tooth"; e.obj[1] = { text = name .. ": 0/4", type = KIND[o[1]], numFulfilled = 0, numRequired = 4, finished = false } end
    W.log[#W.log + 1] = e; fire("QUEST_ACCEPTED", #W.log, id) end
local function act(id, kind)
    for i, q in ipairs(W.log) do if q.id == id then
        if kind == 2 then W.now = W.now + 60; q.obj[1].finished, q.obj[1].numFulfilled, q.complete = true, 4, true; fire("QUEST_LOG_UPDATE"); xp(120)
        else table.remove(W.log, i); W.done[id] = true; W.target = PEOPLE[QUESTS[id][6]][1]; fire("QUEST_TURNED_IN", id, QUESTS[id][7], 0); xp(QUESTS[id][7]) end
        return end end
    accept(id)
end
local function at(p) return (3000 - p.stop.w) / 1000, (5000 - p.stop.n) / 1000 end

fire("PLAYER_LOGIN"); eq(#out, 0, "says nothing when all is well")
settle(ns)
local first = ns.peek()
ok(first.plan[1] and #first.plan == 5, "a plan of five stops"); ok(first.plan[1].stop.kind == 1, "it starts with somebody to talk to")
ok(first.ui.main.text:find("^Take: ") and first.ui.sub.text:find("^from "), "and says so: " .. tostring(first.ui.main.text) .. " / " .. tostring(first.ui.sub.text))
ok(first.ui.rows[1].text:find("^then  "), "with what comes after it"); ok(first.ui.foot.text:find("level 1, 0%%"), "and how you are doing: " .. first.ui.foot.text:gsub("\n", " | "))
local pool = {}; for _, p in ipairs(first.sky.pool) do pool[p.id] = true end
ok(not pool[108] and not pool[109] and not pool[113], "other classes', daily and holiday quests are not even considered")
local steps, orders = 0, {}
W.walked = 0
while steps < 80 do
    settle(ns); local p = ns.peek().plan[1]
    if not p or p.stop.c ~= 1 then break end
    steps = steps + 1; orders[#orders + 1] = p.quest.id .. ":" .. p.stop.kind
    go(at(p)); pass(0.3)
    if steps == 1 then ok(ns.peek().ui.where.text:find("right here", 1, true), "there it says so") end
    act(p.quest.id, p.stop.kind); pass(0.2)
end
local ursa_walked = W.walked
local function did(id) return W.done[id] end
ok(did(101) and did(102) and did(103) and did(104) and did(105), "everything that was for him is done: " .. table.concat(orders, " "))
ok((did(110) and not did(111)) or (did(111) and not did(110)), "one or the other, not both"); ok(not (did(106) or did(107) or did(108) or did(109) or did(112) or did(113) or did(115)), "and nothing that was not")
ok(ns.peek().plan[1] and ns.peek().plan[1].quest.id == 114, "what is left is over the sea"); pass(0.2); ok(ns.peek().ui.where.text:find("over the sea", 1, true) ~= nil, "and it says boat")
ok(W.level >= 2 and env.UrsaDB.chars["Izz-Den"].levels[2] ~= nil, "it wrote down when he became level 2")
ok(cmd("levels"):find("Izz%-Den, level " .. W.level), "and can tell: " .. cmd("levels"))
ok(ns.peek().ui.foot.text:find("new skills at your trainer", 1, true) ~= nil, "a trainer has something at level 2"); fire("TRAINER_SHOW"); pass(2.1); ok(not ns.peek().ui.foot.text:find("trainer", 1, true), "until you have been")
ok(env.UrsaDB.places[101].who == "Ada" and env.UrsaDB.places[101].map == 77, "it remembers who took them")

-- somebody who does the nearest thing first, in the same country
do
    local x, y, yards, log, done = 0.5, 0.51, 0, {}, {}
    local ids = did(110) and { 101, 102, 103, 104, 105, 110 } or { 101, 102, 103, 104, 105, 111 }
    local function where(id) local q = QUESTS[id]; if done[id] then return end
        if not log[id] then local pre = q[8] and q[8].single; if pre and not done[pre[1]] then return end return PEOPLE[q[4]][2], PEOPLE[q[4]][3], 1 end
        if log[id] == 1 and q[5] then local s = q[5][1] == 1 and BEASTS[q[5][2]][4][1] or q[5][1] == 2 and THINGS[q[5][2]][2][1] or BEASTS[12][4][1]; return s[1], s[2], 2 end
        return PEOPLE[q[6]][2], PEOPLE[q[6]][3], 3 end
    for _ = 1, 60 do
        local b, bd, bk, bx, by
        for _, id in ipairs(ids) do local px, py, k = where(id); if px then local d = 1000 * math.sqrt((x - px / 100) ^ 2 + (y - py / 100) ^ 2); if not bd or d < bd then b, bd, bk, bx, by = id, d, k, px / 100, py / 100 end end end
        if not b then break end
        yards = yards + bd; x, y = bx, by
        if bk == 1 then log[b] = 1 elseif bk == 2 then log[b] = 2 else done[b] = true end
    end
    -- in so small a country the nearest thing is nearly always right; Ursa must not be a tenth worse there
    ok(ursa_walked < 1.1 * yards, ("he walked no more than by doing the nearest thing: %d yards against %d (%s)"):format(ursa_walked, yards, table.concat(orders, " ")))
end

-- ---- your own mind ------------------------------------------------------------------------------------------------------------------------------------------
local was = ns.peek().plan[1].quest.id; ok(cmd("skip"):find("Across the Water", 1, true), "skip names it"); settle(ns); ok(not ns.peek().plan[1], "and it is gone"); ok(ns.peek().ui.main.text:find("Nothing left", 1, true), "nothing left, it says")
cmd("undo"); settle(ns); eq(ns.peek().plan[1] and ns.peek().plan[1].quest.id, was, "undo brings it back")
ok(cmd("nonsense"):find("/ursa skip", 1, true), "help"); cmd("size 3"); eq(env.UrsaFrame.scale, 1.25, "size"); cmd("size 6"); eq(env.UrsaFrame.scale, 2, "up to twice as big"); cmd("size 2"); cmd(""); eq(env.UrsaFrame.shown, false, "hidden"); cmd(""); eq(env.UrsaFrame.shown, true, "and back")
do  -- two names, one inside the other
    local e = { id = 116, title = "Fen Cleaning", objectives = { { text = "Marsh Boar slain: 8/8", type = "monster", finished = true, done = 8, need = 8 }, { text = "Marsh Boar Elder slain: 2/6", type = "monster", done = 2, need = 6 } } }
    BEASTS[15] = { "Marsh Boar Elder", 1, 0, { { 60, 50 } } }; QUESTS[116] = { "Fen Cleaning", 1, 1, 1, { 1, 11 }, 1, 100 }
    local real = QUESTS[116]; local lib = database(); lib.Quest.objectives = function() return { { { 11, nil, 0 }, { 15, nil, 0 } } } end
    local S = ns.sky({ lib = lib, rules = G, world = function(_, x, y) return 1, 5000 - 1000 * y, 3000 - 1000 * x end, race = 2, class = 4, faction = "H" })
    local q = S.logged(e, { level = 1, n = 4500, w = 2500, c = 1 }); ok(real and #q.steps == 2 and q.steps[1].name == "Marsh Boar Elder" and q.steps[1].left == 4, "a name inside another name is not mistaken for it")
    QUESTS[116] = nil
end
do  -- drag the corner
    local f, g, x, y, spot = env.UrsaFrame, ns.peek().ui.grip, 500, 500, nil
    f.GetLeft, f.GetTop, f.GetHeight = function() return 400 / f.scale end, function() return 700 / f.scale end, function() return 145 end
    f.SetPoint = function(_, ...) spot = { ... } end
    env.GetCursorPosition = function() return x, y end; env.UIParent.GetEffectiveScale = function() return 0.5 end
    g.scripts.OnMouseDown(g); x, y = 500 + 145, 500 - 72.5; pass(0.1); eq(f.scale, 2, "drag the corner out by its own size: twice as big")
    ok(spot[1] == "TOPLEFT" and spot[4] == 200 and spot[5] == 350, "and the top left corner stays where it was")
    x, y = 5000, -5000; pass(0.1); eq(f.scale, 3, "not without end"); x, y = 0, 5000; pass(0.1); eq(f.scale, 0.6, "nor to nothing")
    x, y = 500 + 72.5, 500 - 36.25; pass(0.1); eq(f.scale, 1.5, "and to anything in between"); g.scripts.OnMouseUp(g); x, y = 900, 100; pass(0.1); eq(f.scale, 1.5, "until you let go")
    ok(env.UrsaDB.scale == 1.5 and env.UrsaDB.left == 400 and env.UrsaDB.top == 700, "it is kept for the next time")
end
-- the arrow: something due west of him, him looking north, then west
accept(114); W.log[1].complete = true; W.log[1].obj = {}; W.map, W.x, W.y = 78, 0.6, 0.5; W.facing = 0; fire("QUEST_LOG_UPDATE"); settle(ns); pass(0.3)
local u = ns.peek().ui; eq(ns.peek().plan[1] and ns.peek().plan[1].stop.kind, 3, "hand it in"); ok(u.where.text == "100 yd  ·  left", "to the left: " .. tostring(u.where.text)); ok(math.abs(u.arrow.rotation - math.pi / 2) < 0.02, "and the arrow a quarter turn")
W.facing = math.pi / 2; pass(0.2); ok(u.where.text:find("ahead", 1, true) and u.arrow.rotation == 0, "turn, and it is ahead")
W.map = nil; pass(0.3); ok(u.where.text:find("cannot see", 1, true), "inside, it says that it cannot see you"); W.map = 78

-- ---- the next character, and no database -------------------------------------------------------------------------------------------------------------------------
fire("PLAYER_LOGOUT"); saved = env.UrsaDB; W.done, W.log, W.level, W.xp, W.map, W.x, W.y = {}, {}, 1, 0, 77, 0.5, 0.3, 0.5
ns = boot(false); fire("PLAYER_LOGIN"); eq(env.UrsaFrame.scale, 1.5, "and is as big the next time"); ok(out[1] and out[1]:find("QuestieDB", 1, true), "without QuestieDB it says what it cannot do"); settle(ns); eq(#ns.peek().plan, 0, "and has no plan of its own")
accept(101); W.log[1].obj[1].finished, W.log[1].complete = true, true; fire("QUEST_LOG_UPDATE"); settle(ns)
local p = ns.peek().plan[1]; ok(p and p.stop.kind == 3 and p.stop.name == "Ada", "but where another character handed a quest in, it still knows")
accept(102); fire("QUEST_LOG_UPDATE"); settle(ns); ok(ns.peek().ui.foot.text:find("1 in your log I cannot place", 1, true), "and it owns up to the others")
ok(ns.failed == nil, "nothing went wrong underneath: " .. tostring(ns.failed))

-- ---- clicking on a stop: Questie's word on it, the arrow, the map --------------------------------------------------------------------------------------------
do
    local function tooltip() local t = widget("tooltip"); t.lines, t.shown = {}, false
        t.ClearLines = function(s) s.lines = {} end; t.AddLine = function(s, x) s.lines[#s.lines + 1] = x end; t.NumLines = function(s) return #s.lines end; t.IsShown = function(s) return s.shown end; return t end
    local asked, loaded = {}, true
    local opened, pulsed, pinned, hidden, errors, fighting, drawn = nil, nil, nil, { [103] = true }, {}, false, true
    local function start(with_questie)
        W.done, W.log, W.level, W.xp, W.map, W.x, W.y, W.facing, saved = {}, {}, 1, 0, 77, 0.5, 0.51, 0, nil
        local n = boot(true)
        env.GameTooltip, env.ItemRefTooltip = tooltip(), tooltip()
        env.InCombatLockdown = function() return fighting end
        env.geterrorhandler = function() return function(e) errors[#errors + 1] = e end end
        env.C_Map.GetMapInfo = function(m) return { name = m == 77 and "The Fen" or "The Isle" } end
        env.C_Map.OpenWorldMap = function(m) opened = m end
        env.C_Map.SetUserWaypoint = function(p) pinned = p end
        env.UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { m, x, y } end }
        asked = {}
        env.C_QuestLog.RequestLoadQuestByID = function(q) asked[#asked + 1] = q end
        env.GetNumQuestLogRewards = function() return loaded and 1 or 0 end; env.GetNumQuestLogChoices = function() return loaded and 2 or 0 end
        env.GetQuestLogRewardInfo = function() return "Fen Purse", 134, 3, 1, true, 43 end
        env.GetQuestLogRewardMoney = function() return loaded and 150 or 0 end; env.GetCoinTextureString = function(m) return m .. " copper" end
        env.GetItemInfoInstant = function(x) return x, "Armor", "Cloth", x == 41 and "INVTYPE_CLOAK" or "INVTYPE_NON_EQUIP_IGNORE", 900 + x end; env.INVTYPE_CLOAK = "Back"
        env.GetItemInfo = function(x) if x == 41 then return "Fen Cape", "link", 2 end end; env.ITEM_QUALITY_COLORS = { [2] = { hex = "|cff1eff00" } }
        if with_questie then
            local last = nil
            local M = { QuestieDB = { IsDoable = function(id) return not hidden[id] end },
                QuestieLink = { CreateQuestTooltip = function(_, link, t) t:AddLine("Questie on " .. link:match("^questie:(%d+):")) end },
                HandleSetHyperlink = { TryShowQuestTooltip = function(link)      -- as Questie does it: the same quest twice closes it
                    local id = tonumber(link:match("^questie:(%d+):")); if not env.ItemRefTooltip.shown then last = nil end
                    env.ItemRefTooltip:ClearLines(); env.ItemRefTooltip.shown = last ~= id; last = last ~= id and id or nil; env.ItemRefTooltip.quest = id; return true end },
                QuestieCompat = { OpenWorldMap = function(m) opened = "questie " .. m; return true end },
                QuestieMap = { GetFramesForQuest = function(_, id) return drawn and { icon = id } or {} end }, MapIconFlash = { Pulse = function(f) pulsed = f.icon end } }
            env.Questie = { started = true }
            env.QuestieLoader = { ImportModule = function(_, name) return M[name] or {} end }
        end
        fire("PLAYER_LOGIN"); settle(n); return n
    end
    local function click(n, i, button) out = {}; n.peek().ui.hits[i].scripts.OnClick(n.peek().ui.hits[i], button or "LeftButton"); return table.concat(out, "\n") end
    local function hover(n, i) local h = n.peek().ui.hits[i]; h.scripts.OnEnter(h); return table.concat(env.GameTooltip.lines, "\n") end
    local function offered(n, id) for _, q in ipairs(n.peek().sky.fresh(n.peek().me)) do if q.id == id then return true end end return false end

    local n = start(true)
    ok(not offered(n, 103), "a quest that Questie hides is not offered"); hidden[103] = nil; ok(offered(n, 103), "and is once it is shown again")
    -- somebody to take a quest from, further down the list
    local i, p
    for k, x in ipairs(n.peek().shown) do if k > 1 and x.stop.kind == 1 then i, p = k, x; break end end
    ok(p, "there is a quest to pick up further down"); local id = p.quest.id
    local giver = PEOPLE[QUESTS[id][4]]
    local t = hover(n, i)
    ok(t:find("Questie on " .. id, 1, true), "pointing at it shows Questie's page: " .. t); ok(t:find("Quest level %d") and t:find("xp", 1, true), "and what it is worth")
    ok(t:find(("The Fen %.1f, %.1f"):format(giver[2], giver[3]), 1, true) and t:find(" yd", 1, true), "and where its giver stands: " .. t)
    -- what it pays
    pass(1); t = hover(n, i)
    ok(t:find("You get:\n  150 copper\n  |T943:14|t Fen Purse x3", 1, true), "the money, and what comes with it: " .. t)
    ok(t:find("Choose one:\n  |T941:14|t |cff1eff00Fen Cape|r  (Back, Cloth)\n  |T942:14|t Fen Boots", 1, true), "and what there is to choose, with where it is worn"); eq(select(2, t:gsub("Fen Purse", "")), 1, "nothing twice")
    eq(asked[1], id, "it asked the client for it"); local times = #asked; hover(n, i); eq(#asked, times, "once")
    loaded = false; t = hover(n, i); ok(t:find("Rewards:", 1, true) and not t:find("Choose one", 1, true), "before the client knows, it does not say that you may choose")
    loaded = true; env.GameTooltip.lines = {}; fire("QUEST_DATA_LOAD_RESULT", id + 1000, true); eq(#env.GameTooltip.lines, 0, "an answer about another quest changes nothing")
    fire("QUEST_DATA_LOAD_RESULT", id, true); ok(table.concat(env.GameTooltip.lines, "\n"):find("Choose one:", 1, true), "the answer draws it again")
    n.peek().ui.hits[i].scripts.OnLeave(); env.GameTooltip.lines = {}; fire("QUEST_DATA_LOAD_RESULT", id, true); eq(#env.GameTooltip.lines, 0, "not once you point elsewhere")
    eq(env.GameTooltip.shown, false, "until you point elsewhere")
    local said = click(n, i)
    ok(env.ItemRefTooltip.shown and env.ItemRefTooltip.quest == id, "a click keeps Questie's page open"); ok(table.concat(env.ItemRefTooltip.lines, "\n"):find("Fen Cape", 1, true), "with the rewards on it"); ok(said:find("The Fen", 1, true), "and says where: " .. said)
    eq(n.peek().shown[1].quest.id, id, "it is on top now"); ok(n.peek().ui.main.text:find(QUESTS[id][1], 1, true) and n.peek().ui.where.text:find("your pick", 1, true) or n.peek().ui.where.text:find("here", 1, true), "with the arrow on it: " .. n.peek().ui.where.text)
    local seen = 0; for _, x in ipairs(n.peek().shown) do if x.quest.id == id and x.stop.kind == 1 then seen = seen + 1 end end; eq(seen, 1, "and not a second time below"); ok(#n.peek().shown <= 5, "and the list no longer than it was")
    pass(25); settle(n); eq(n.peek().shown[1].quest.id, id, "it stays, however often the plan is worked out again")
    click(n, 1); ok(not n.peek().pin and not env.ItemRefTooltip.shown, "a second click lets go and closes the page")
    -- the page was closed by hand, or open already
    click(n, i); env.ItemRefTooltip.shown = false; click(n, 1); ok(not n.peek().pin and not env.ItemRefTooltip.shown, "closed by hand, letting go does not open it again")
    env.QuestieLoader:ImportModule("HandleSetHyperlink").TryShowQuestTooltip("questie:" .. id .. ":0"); click(n, i); ok(env.ItemRefTooltip.shown, "open on this quest already, it stays open")
    -- the map
    click(n, 1, "RightButton"); eq(opened, "questie 77", "a right-click opens the map through Questie"); eq(pulsed, id, "with its icons pulsing"); eq(pinned, nil, "and no pin of ours")
    drawn = false; click(n, 1, "RightButton"); ok(pinned and pinned[1] == 77 and math.abs(pinned[2] - giver[2] / 100) < 0.002 and math.abs(pinned[3] - giver[3] / 100) < 0.002, "Questie draws nothing there: the game's pin is on the giver")
    fighting, opened = true, nil; ok(click(n, 1, "RightButton"):find("fight", 1, true) and opened == nil, "not in a fight"); fighting = false
    -- taking it ends the pick; one in the log follows the quest
    accept(id); fire("QUEST_LOG_UPDATE"); settle(n); ok(not n.peek().pin, "taken: Ursa goes back to its own order")
    W.max = 1; fire("QUEST_LOG_UPDATE"); settle(n)      -- (a full log: only what is in it is left to do)
    local k; for j, x in ipairs(n.peek().shown) do if x.quest.id == id then k = j; break end end
    ok(k, "it is in the list as something to do")
    if k then
        click(n, k); local s = n.peek().pin.stop.kind; act(id, 2); settle(n)
        ok(s == 2 and n.peek().pin and n.peek().pin.stop.kind == 3, "a pick from the log goes on to handing it in")
        act(id, 3); settle(n); ok(not n.peek().pin, "and ends with the quest")
    end
    W.max = nil; fire("QUEST_LOG_UPDATE"); settle(n)
    click(n, 1); local gone = n.peek().shown[1].quest.id; cmd("skip"); settle(n); ok(not n.peek().pin and n.peek().shown[1].quest.id ~= gone, "skip works on your pick")
    -- a Questie that trips costs one thing, not the panel
    env.QuestieLoader:ImportModule("QuestieLink").CreateQuestTooltip = function() error("boom") end
    t = hover(n, 1); ok(#errors == 1 and t:find(n.peek().shown[1].quest.title, 1, true), "an error in Questie is reported, and our own words stand in")
    env.Questie.started = false; ok(offered(n, 101) or offered(n, 102), "while Questie loads nothing is held back")
    ok(n.failed == nil, "nothing went wrong underneath: " .. tostring(n.failed))

    -- class quests: in their own colour and always in the list, but not put first
    do
        local function find(n, q) for k, x in ipairs(n.peek().shown) do if x.quest.id == q then return k, x end end end
        local function text_of(n, k) return k == 1 and n.peek().ui.main.text or n.peek().ui.rows[k - 1].text end
        n = start(true); local before = {}; for k, x in ipairs(n.peek().shown) do before[k] = x.quest.id .. ":" .. x.stop.kind end
        ok(not text_of(n, 1):find("|c", 1, true) and not text_of(n, 2):find("|c", 1, true), "an ordinary quest has no colour of its own")
        local mine = { classes = 4, sort = -261 }
        QUESTS[120] = { "Tame Old Grim", 1, 3, 3, { 1, 13 }, 3, 10, mine }                          -- an elite, far off, worth nothing: never by the rules
        QUESTS[121] = { "Tame Old Grim", 1, 1, 5, nil, 5, 900, mine }                               -- the same from another giver, over the sea
        QUESTS[122] = { "Go and See Cato", 1, 1, 5, nil, 3, 900, { classes = 4, sort = -261, x = 0, crumb = 120 } }      -- only sends you to it
        QUESTS[123] = { "The Far Hunt", 1, 9, 5, { 1, 11 }, 5, 0, mine }                            -- far over his level, and no experience known
        QUESTS[124] = { "Hunters of Old", 30, 30, 1, nil, 1, 900, mine }                            -- not yet
        QUESTS[125] = { "A Hunter Again", 1, 1, 1, nil, 1, 0, { classes = 4, sort = -261, special = 1 } }      -- again and again
        QUESTS[126] = { "Everybody but Priests", 1, 1, 3, { 1, 13 }, 3, 10, { classes = 1495 } }    -- eight classes: not a class quest
        n = start(true); env.RAID_CLASS_COLORS = { HUNTER = { r = 0.67, g = 0.83, b = 0.45 } }; fire("QUEST_LOG_UPDATE"); settle(n)
        local k, x = find(n, 120); local far = find(n, 123)
        ok(k and far and #n.peek().shown == 5, "the class quests are in the list, and it is no longer for it"); ok(k and k > 1, "but not first")
        ok(before[1] == n.peek().shown[1].quest.id .. ":" .. n.peek().shown[1].stop.kind and before[3] == n.peek().shown[3].quest.id .. ":" .. n.peek().shown[3].stop.kind, "what the rules chose stays above them")
        ok(not find(n, 121) and not find(n, 122) and not find(n, 124) and not find(n, 125) and not find(n, 126), "not the same one twice, nor one that sends you there, nor what is not yet or not his")
        if k then
            eq(text_of(n, k), "|cffc4e19dthen  Take: Tame Old Grim|r", "in the hunter's colour"); ok(hover(n, k):find("Hunter quest", 1, true), "and pointing at it says so: " .. hover(n, k))
            ok(cmd("list"):find("|cffc4e19dTake: Tame Old Grim|r", 1, true), "in chat too")
            click(n, k); ok(n.peek().shown[1].quest.id == 120 and n.peek().ui.main.text:find("^|cffc4e19d") and find(n, 123), "it can be picked, and the other stays"); click(n, 1)
            for j, y in ipairs(n.peek().shown) do if not y.quest.class then click(n, j); break end end
            ok(n.peek().pin and find(n, 120) and find(n, 123), "with something else picked they are still there"); click(n, 1)
            accept(120); fire("QUEST_LOG_UPDATE"); settle(n); k, x = find(n, 120); ok(k and x.stop.kind == 2 and text_of(n, k):find("|cff", 1, true), "and once it is taken"); W.log = {}
            W.max = 0; fire("QUEST_LOG_UPDATE"); settle(n); eq(n.peek().shown[1] and n.peek().shown[1].quest.id, 120, "with a full log and nothing else to do it is all there is"); ok(n.peek().ui.where.text and n.peek().ui.where.text:find(" yd", 1, true), "and the arrow knows it")
            cmd("skip"); settle(n); ok(not find(n, 120), "skip leaves it out"); W.max = nil
        end
        for q = 120, 126 do QUESTS[q] = nil end
        ok(n.failed == nil, "nothing went wrong underneath: " .. tostring(n.failed))
    end

    -- QuestieDB alone
    pinned, opened = nil, nil; n = start(false); t = hover(n, 1)
    ok(t:find(n.peek().shown[1].quest.title, 1, true) and t:find("Pick it up from", 1, true), "without Questie it says what it knows: " .. t)
    click(n, 1); ok(n.peek().pin, "and can be picked"); click(n, 1, "RightButton"); ok(opened == 77 and pinned, "and shown on the map with the game's pin")
end

print(("ursa: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
