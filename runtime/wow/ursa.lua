-- runtime/wow/ursa.lua -- Ursa, the guide that works out what to do next: host glue. What is worth doing is PARENA (stdlib/collection/ursa.prn); where
-- things are is ursa_sky.lua, out of QuestieDB when it is there. This file reads the client and draws one small panel: an arrow and the stop you are on,
-- the four after it, and how fast you are going.
--
-- /ursa   show or hide      /ursa skip, undo   leave a quest out, take it back      /ursa list   the next stops in chat
-- /ursa levels   how long each level took, on every character that Ursa watched     /ursa size 1-6, or drag the corner at the bottom right
--
-- Every stop in the panel can be clicked. Pointing at one shows its quest as Questie tells it, what it is worth and where it is; a click keeps that open and turns
-- the arrow to it (your pick, until you took or did it, or click it again); a right-click opens the map there, with Questie's icons for it pulsing. What Questie
-- would not offer you (hidden by you or by it, or already done) Ursa does not send you to. Without Questie the same clicks work with what QuestieDB knows.
--
-- Quests for your class alone are in your class's colour, and the two nearest are always in the list, below what the rules chose: they are worth a spell or a
-- totem and not experience, so by the rules alone they fall off it.
--
-- Rewards: which things comes from QuestieDB (its items know their quests); how many, the money, and what is certain rather than a choice, from the client, which
-- may have to ask the server first: then the tooltip is drawn again when the answer comes (QUEST_DATA_LOAD_RESULT).
--
-- /ursa <trail>   a plug-in's errand takes the arrow until it is done (Ursa.trail, below; Ursa Minor brings `bag`)
--
-- It works the answer out again when something happened (a quest taken, done or handed in, a level) and every ten seconds, a few thousandths of a second
-- to a picture (a coroutine), never all at once. The arrow turns ten times a second.
--
-- Client calls, each tested for before use: C_Map.GetBestMapForUnit, GetPlayerMapPosition, GetWorldPosFromMapPos + CreateVector2D (yards, north and west);
-- GetPlayerFacing; the quest log as C_QuestLog.GetInfo or GetQuestLogTitle, its objectives as C_QuestLog.GetQuestObjectives or GetQuestLogLeaderBoard;
-- what is done as C_QuestLog.GetAllCompletedQuestIDs or GetQuestsCompleted; UnitXP, UnitXPMax, GetXPExhaustion; IsMounted. Unlike Dagr and MacroSync this
-- one has not been seen running on Forever.

local ADDON, VAR = "@ADDON@", "@VAR@"
local _, ns = ...
local G = RefluxCore and RefluxCore.modules and RefluxCore.modules["collection/ursa"]
local function L(key)
    local c, loc = ns.catalogue, GetLocale and GetLocale() or "enUS"
    return c and ((c[loc] and c[loc][key]) or c.enUS[key]) or key
end
local function F(key, ...) return string.format(L(key), ...) end
if not G then print("|cffff5555" .. F("MISSING", ADDON) .. "|r"); return end

local SHOWN, AGAIN, SCALES = 5, 10, { 0.85, 1, 1.25, 1.5, 1.75, 2 }
local db, char, sky, why = nil, nil, nil, nil
local me = { level = 1, done = {}, log = {}, room = 0, mounted = 0 }
local now_plan, job, stale, since, lost, keep = {}, nil, true, 0, 0, 0
local ready = false
local ui = nil
local trails = {}
local pin = nil      -- the stop you clicked, as in now_plan
local yours, YOURS = {}, 2      -- the class quests that must be in the list, as in now_plan; and how many at most
local session = { xp = 0, last = nil, max = nil, at = 0 }

-- ---------------------------------------------------------------------------------------------------------------
-- the client

local function clock() return GetTime and GetTime() or time() end
local frames = {}
local function corner(map, x, y)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local c, p = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x, y))
    if not (c and p and p.GetXY) then return nil end
    local n, w = p:GetXY()
    return c, n, w
end
local function world(map, x, y)
    local f = frames[map]
    if f == nil then
        local c, n0, w0 = corner(map, 0, 0)
        local _, n1, w1 = corner(map, 1, 0)
        local _, n2, w2 = corner(map, 0, 1)
        f = c and n1 and n2 and { c, n0, w0, n1 - n0, w1 - w0, n2 - n0, w2 - w0 } or false
        frames[map] = f
    end
    if not f then return nil end
    return f[1], f[2] + x * f[4] + y * f[6], f[3] + x * f[5] + y * f[7]
end
local function here()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
    local map = C_Map.GetBestMapForUnit("player")
    local p = map and C_Map.GetPlayerMapPosition(map, "player")
    if not (p and p.GetXY) then return nil end
    local x, y = p:GetXY()
    if not x or (x == 0 and y == 0) then return nil end
    local c, n, w = world(map, x, y)
    if not c then return nil end
    return c, math.floor(n + 0.5), math.floor(w + 0.5), map, x, y
end
local function facing()
    local f = GetPlayerFacing and GetPlayerFacing()
    return f and math.floor(math.deg(f) + 0.5) % 360 or nil
end

local function objectives(id, index)
    local out = {}
    if C_QuestLog and C_QuestLog.GetQuestObjectives then
        for _, o in ipairs(C_QuestLog.GetQuestObjectives(id) or {}) do
            out[#out + 1] = { text = o.text, type = o.type, finished = o.finished and true or false, done = o.numFulfilled, need = o.numRequired }
        end
    elseif GetNumQuestLeaderBoards and GetQuestLogLeaderBoard then
        for j = 1, GetNumQuestLeaderBoards(index) or 0 do
            local text, kind, finished = GetQuestLogLeaderBoard(j, index)
            local a, b = (text or ""):match("(%d+)%s*/%s*(%d+)")
            out[#out + 1] = { text = text, type = kind, finished = finished and true or false, done = tonumber(a), need = tonumber(b) }
        end
    end
    return out
end
local function read_log()
    local list = {}
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
        for i = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
            local q = C_QuestLog.GetInfo(i)
            if q and not q.isHeader and not q.isHidden and q.questID then
                local ok = C_QuestLog.IsComplete and C_QuestLog.IsComplete(q.questID)
                list[#list + 1] = { id = q.questID, title = q.title, index = i, complete = ok and true or false }
            end
        end
    elseif GetNumQuestLogEntries and GetQuestLogTitle then
        for i = 1, GetNumQuestLogEntries() or 0 do
            local title, _, _, header, _, complete, _, id = GetQuestLogTitle(i)
            if title and not header and id then list[#list + 1] = { id = id, title = title, index = i, complete = complete == 1 or complete == true } end
        end
    end
    for _, q in ipairs(list) do
        q.objectives = objectives(q.id, q.index)
        if not q.complete and #q.objectives > 0 then
            q.complete = true
            for _, o in ipairs(q.objectives) do if not o.finished then q.complete = false end end
        end
    end
    return list
end
local function read_done()
    local done = {}
    if C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs then
        for _, id in ipairs(C_QuestLog.GetAllCompletedQuestIDs() or {}) do done[id] = true end
    elseif GetQuestsCompleted then
        for id, yes in pairs(GetQuestsCompleted() or {}) do if yes then done[id] = true end end
    end
    return done
end
local function log_size()
    if C_QuestLog and C_QuestLog.GetMaxNumQuestsCanAccept then return C_QuestLog.GetMaxNumQuestsCanAccept() end
    return MAX_QUESTLOG_QUESTS or 20
end

-- ---------------------------------------------------------------------------------------------------------------
-- Questie, if it is there and has finished loading. Its modules are its own business: every function is looked for before use, and an error in one is
-- reported and costs you that one thing, not the panel.

local function questie(module, name)
    if not (Questie and Questie.started and QuestieLoader and QuestieLoader.ImportModule) then return nil end
    local m = QuestieLoader:ImportModule(module)
    return m and m[name] and m or nil
end
local function try(f, ...)
    local ok, r = pcall(f, ...)
    if ok then return r end
    if geterrorhandler then geterrorhandler()(r) end
    return nil
end
local function allowed(id)
    local m = questie("QuestieDB", "IsDoable")
    if not m then return true end
    local ok, yes = pcall(m.IsDoable, id)
    return not ok or yes ~= false
end

local asked, tipped = {}, nil
local function count_of(f, id) if not f then return 0 end local ok, n = pcall(f, id); return ok and tonumber(n) or 0 end
local function ask(id)
    if asked[id] then return end
    asked[id] = true
    if C_QuestLog and C_QuestLog.RequestLoadQuestByID then pcall(C_QuestLog.RequestLoadQuestByID, id) end
    if HaveQuestRewardData and C_TaskQuest and C_TaskQuest.RequestPreloadRewardData and not HaveQuestRewardData(id) then pcall(C_TaskQuest.RequestPreloadRewardData, id) end
end
-- "[icon] Boar Hunter's Cape x2  (Back, Cloth)"
local function item_line(id, name, count)
    local info, instant = C_Item and C_Item.GetItemInfo or GetItemInfo, C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    local real, quality, kind, slot, icon, _ = nil, nil, nil, nil, nil, nil
    if info then real, _, quality = info(id) end
    if instant then _, _, kind, slot, icon = instant(id) end
    name = real or name or (sky and sky.item(id)) or "?"
    local colour = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if colour and colour.hex then name = colour.hex .. name .. "|r" end
    if count and count > 1 then name = name .. " x" .. count end
    slot = slot and slot ~= "" and _G[slot] or nil
    if slot and slot ~= "" then name = name .. "  (" .. slot .. (kind and kind ~= "" and ", " .. kind or "") .. ")" end
    return "  " .. (icon and "|T" .. icon .. ":14|t " or "") .. name
end
local function add_rewards(t, id)
    ask(id)
    local sure, choice, has = {}, {}, {}
    for i = 1, math.min(10, count_of(GetNumQuestLogRewards, id)) do
        local ok, name, _, n, _, _, item = pcall(GetQuestLogRewardInfo, i, id)
        if ok and item then has[item] = true; sure[#sure + 1] = item_line(item, name, n) end
    end
    for _, item in ipairs(sky and sky.rewards(id) or {}) do if not has[item] then choice[#choice + 1] = item_line(item) end end
    local options, money = count_of(GetNumQuestLogChoices, id), count_of(GetQuestLogRewardMoney, id)
    local coins = C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString or GetCoinTextureString
    if money > 0 and coins then table.insert(sure, 1, "  " .. coins(money)) end
    local function part(head, lines)
        if not lines[1] then return end
        t:AddLine(L(head), 1, 0.82, 0)
        for _, l in ipairs(lines) do t:AddLine(l, 1, 1, 1) end
    end
    part("TIP_GET", sure)
    -- the client has not said how many you may choose from: then we do not say that you may
    if choice[1] then part(options > 1 and "TIP_CHOOSE" or "TIP_REWARDS", choice)
    elseif sky and not sky.paid then t:AddLine(L("TIP_READING"), 0.6, 0.6, 0.6)
    elseif options > 0 then part("TIP_REWARDS", { "  " .. F("TIP_CHOICE", options) }) end
end

local popup = nil      -- the quest whose details we opened
local function show_details(id)
    local m = questie("HandleSetHyperlink", "TryShowQuestTooltip")
    if not (m and ItemRefTooltip) then return end
    local link = "questie:" .. id .. ":0"
    if not try(m.TryShowQuestTooltip, link) then return end
    if not ItemRefTooltip:IsShown() then try(m.TryShowQuestTooltip, link) end      -- it was open on this very quest, and a second time closes it
    if ItemRefTooltip:IsShown() then ItemRefTooltip:AddLine(" "); add_rewards(ItemRefTooltip, id); ItemRefTooltip:Show() end
    if ItemRefTooltip.SetPadding then ItemRefTooltip:SetPadding(16, 0) end
    popup = id
end
local function hide_details(id)
    if popup == id and ItemRefTooltip and ItemRefTooltip:IsShown() then ItemRefTooltip:Hide() end
    popup = nil
end

-- ---------------------------------------------------------------------------------------------------------------
-- working it out: a coroutine, so that no picture waits for it

local function breathe() if coroutine.running() then coroutine.yield() end end

-- a quest the database does not have, but somebody on this account handed in before: we know where
local function remembered(e)
    local p = db.places[e.id]
    if not (p and e.complete) then return nil end
    local c, n, w = world(p.map, p.x, p.y)
    if not c then return nil end
    return { id = e.id, title = e.title, level = me.level, xp = p.xp or 100, at = 1, logged = true,
             steps = { { kind = 3, n = math.floor(n), w = math.floor(w), c = c, work = 8, name = p.who, map = p.map, x = p.x, y = p.y } } }
end

-- A trail is an errand that a plug-in knows the way of: { key, plan(who) -> rows {a, b, n, w, c} or nil and "wait" or "done", start, stop, done }.
-- While it has rows they are the list; when it says "wait" Ursa goes on as always. char.trail is which one is on, char.trails[key] what it keeps.
local function trail_me(key)
    char.trails = char.trails or {}
    char.trails[key] = char.trails[key] or {}
    return { level = me.level, done = me.done, log = me.log, n = me.n, w = me.w, c = me.c, world = world, faction = UnitFactionGroup and UnitFactionGroup("player"), state = char.trails[key] }
end
local function trail_plan()
    local t = char.trail and trails[char.trail]
    if not t then return nil end
    local rows, why_not = t.plan(trail_me(t.key))
    if rows and rows[1] then
        local plan = {}
        for i = 1, math.min(#rows, SHOWN) do local r = rows[i]; plan[i] = { a = r.a, b = r.b, quest = { id = 0, title = r.a }, stop = { kind = 4, n = r.n, w = r.w, c = r.c } } end
        return plan
    end
    if why_not == "done" then char.trail = nil; if t.done then t.done() end end
    return nil
end

-- your pick stays until you took it; one in your log moves on with the quest, and goes when the quest does
local function same(a, b) return a and b and a.quest.id == b.quest.id and a.stop.kind == b.stop.kind and a.stop.name == b.stop.name end
local function hold(qs)
    if not pin then return end
    local id = pin.quest.id
    if pin.stop.kind == 1 then
        if me.log[id] or me.done[id] then pin = nil end
        return
    end
    if not qs then if not me.log[id] then pin = nil end return end      -- (an errand is on: the log was not worked through)
    for _, q in ipairs(qs) do if q.id == id and q.logged then pin = { quest = q, stop = q.steps[q.at] }; return end end
    pin = nil
end
-- what the panel shows: your pick first, then the plan without it
local function shown()
    local list = { pin }
    for _, p in ipairs(now_plan) do if #list < SHOWN and not same(p, pin) then list[#list + 1] = p end end
    -- a class quest that is not in it takes the place of the last thing that is not one
    for _, y in ipairs(yours) do
        local there = false
        for _, p in ipairs(list) do there = there or p.quest.id == y.quest.id end
        if not there then
            if #list >= SHOWN then
                for i = #list, 2, -1 do if not list[i].quest.class then table.remove(list, i); break end end
            end
            if #list < SHOWN then list[#list + 1] = y end
        end
    end
    return list
end

local function work_out()
    if sky and not sky.ready then
        while not sky.index(40) do breathe() end
        sky.ready = true
    end
    local c, n, w = here()
    if not c then ready = true; now_plan, yours = {}, {}; return end
    me.c, me.n, me.w = c, n, w
    me.level = UnitLevel and UnitLevel("player") or 1
    me.mounted = IsMounted and IsMounted() and 1 or 0
    me.skip = char.skip
    local entries, qs, unknown = read_log(), {}, 0
    me.log = {}
    for _, e in ipairs(entries) do me.log[e.id] = true end
    me.room = log_size() - #entries
    local errand = trail_plan()
    if errand then hold(nil); now_plan, yours, lost, ready, keep = errand, {}, 0, true, 0; return end
    for _, e in ipairs(entries) do
        if not char.skip[e.id] then
            local q = sky and sky.logged(e, me) or remembered(e)
            if q then qs[#qs + 1] = q else unknown = unknown + 1 end
        end
        breathe()
    end
    local class = {}
    for _, q in ipairs(qs) do if q.class then class[#class + 1] = q end end
    if sky then
        local fresh, own = sky.fresh(me, 30)
        for _, q in ipairs(fresh) do qs[#qs + 1] = q end
        for _, q in ipairs(own) do class[#class + 1] = q end
        class = sky.nearest(class, me, YOURS)
    end
    for i, q in ipairs(class) do class[i] = { quest = q, stop = q.steps[q.at] } end
    breathe()
    local ats, out, at_me = G.ursaStart_(qs, {}, 1), {}, me
    for k = 1, SHOWN do
        local left, st = G.ursaLefts_(qs, ats, {}, 1, me.mounted), { at = 1, best = 0, rate = 0 }
        while st.at <= #qs do G.ursaLook_(qs, ats, left, at_me, st, k == 1 and keep or 0, st.at + 5); breathe() end
        at_me = G.ursaSettle_(qs, ats, left, at_me, st.best, out)
        if not at_me then break end
        breathe()
    end
    local plan = {}
    for i, p in ipairs(out) do plan[i] = { quest = qs[p.q], stop = qs[p.q].steps[p.at] } end
    hold(qs)
    now_plan, yours, lost, ready = plan, class, unknown, true
    keep = plan[1] and plan[1].quest.id or 0
end

local function run_job()
    if not job then
        if not (stale or since >= AGAIN) then return end
        stale, since = false, 0
        job = coroutine.create(work_out)
    end
    local t0 = debugprofilestop and debugprofilestop()
    repeat
        local ok, err = coroutine.resume(job)
        if not ok then job = nil; ns.failed = err; if geterrorhandler then geterrorhandler()(err) end; return true end
        if coroutine.status(job) == "dead" then job = nil; return true end
    until not t0 or debugprofilestop() - t0 > 3
end

-- ---------------------------------------------------------------------------------------------------------------
-- words

local function what(p)
    local s, q = p.stop, p.quest
    if p.a then return p.a, p.b or "" end
    if s.kind == 1 then return F("TAKE", q.title or "?"), s.name and F("FROM", s.name) or "" end
    if s.kind == 3 then return F("HAND", q.title or "?"), s.name and F("TO", s.name) or "" end
    local key = s.what == 1 and "KILL" or s.what == 2 and "GET" or s.what == 3 and "USE" or "GO"
    local name = s.name or s.text or q.title or "?"
    if s.need and s.need > 1 then name = name .. "  " .. (s.done or 0) .. "/" .. s.need end
    return F(key, name), F("FORQ", q.title or "?")
end
-- a class quest in the class's colour, a little lighter: a shaman's blue is hard to read on the dark
local function tint(p, words)
    if not p.quest.class then return words end
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[me.token or ""] or { r = 0.4, g = 0.7, b = 1 }
    local function part(v) return math.floor((v * 0.7 + 0.3) * 255 + 0.5) end
    return string.format("|cff%02x%02x%02x%s|r", part(c.r), part(c.g), part(c.b), words)
end
local function duration(secs)
    local m = math.floor(secs / 60)
    if m >= 60 then return F("HOURS", math.floor(m / 60), m % 60) end
    return F("MINUTES", m)
end
local function footer()
    local xp, max = UnitXP and UnitXP("player") or 0, UnitXPMax and UnitXPMax("player") or 0
    local bits = { F("LEVEL", me.level, max > 0 and math.floor(100 * xp / max) or 0) }
    local pace = G.ursaPace(session.xp, math.floor(clock() - session.at))
    if pace > 0 then
        bits[#bits + 1] = F("PACE", pace)
        local eta = G.ursaEta(max - xp, pace)
        if eta >= 0 then bits[#bits + 1] = F("ETA", duration(eta * 60)) end
    end
    local rest = GetXPExhaustion and GetXPExhaustion()
    if rest and max > 0 then bits[#bits + 1] = F("RESTED", math.floor(100 * rest / max)) end
    local line = table.concat(bits, "  ·  ")
    if char.trainer then line = line .. "\n" .. L("TRAINER") end
    if lost > 0 then line = line .. "\n" .. F("LOST", lost) end
    return line
end

-- where a stop is, for the map and for people
local function place(s)
    if s.map then return s.map, s.x, s.y end
    if sky then return sky.place(s) end
end
local function place_name(s)
    local map, x, y = place(s)
    if not map then return nil end
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    return F("PLACE", info and info.name or "", x * 100, y * 100):match("^%s*(.*)$")
end
local function distance(s)
    local c, n, w = here()
    if not c then return nil end
    if s.c ~= c then return L("FAR") end
    return F("YARDS", G.ursaYards(n, w, s.n, s.w)) .. "  ·  " .. L("COMPASS_" .. G.ursaSide(G.ursaBearing(n, w, s.n, s.w)))
end

-- ---------------------------------------------------------------------------------------------------------------
-- the panel

local WIDTH = 290
local COLOURS = { [0] = { 0.3, 0.95, 0.35 }, { 1, 0.85, 0.2 }, { 1, 0.6, 0.2 }, { 1, 0.3, 0.25 }, { 1, 0.3, 0.25 }, { 1, 0.3, 0.25 }, { 1, 0.6, 0.2 }, { 1, 0.85, 0.2 } }
local function text(f, template, w)
    local t = f:CreateFontString(nil, "OVERLAY", template)
    if t.SetWidth then t:SetWidth(w) end
    if t.SetJustifyH then t:SetJustifyH("LEFT") end
    return t
end
local draw_list, draw_arrow
local function pick(p)
    if not p or p.a then return end      -- an errand is not a quest
    if same(p, pin) then
        pin = nil
        hide_details(p.quest.id)
        print(F("UNPICK", ADDON))
    else
        pin = p
        show_details(p.quest.id)
        print(F("PICK", ADDON, (what(p)), place_name(p.stop) or L("NOWHERE")))
    end
    draw_list(); draw_arrow()
end
local function open_map(p)
    if not p then return end
    local map, x, y = place(p.stop)
    if not map then print(F("MAP_NONE", ADDON)); return end
    if InCombatLockdown and InCombatLockdown() then print(F("MAP_COMBAT", ADDON)); return end
    -- Questie knows how to open the map on this client without spoiling it for the game's own code
    local compat = questie("QuestieCompat", "OpenWorldMap")
    if compat then try(compat.OpenWorldMap, map) elseif C_Map.OpenWorldMap then C_Map.OpenWorldMap(map) else print(F("MAP_NONE", ADDON)); return end
    local icons, flash = questie("QuestieMap", "GetFramesForQuest"), questie("MapIconFlash", "Pulse")
    local frames_ = icons and flash and try(icons.GetFramesForQuest, icons, p.quest.id)
    if frames_ and next(frames_) then try(flash.Pulse, frames_)
    -- Questie draws nothing for it (its filters): the game's own map pin, then
    elseif C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates and (not C_Map.CanSetUserWaypointOnMap or C_Map.CanSetUserWaypointOnMap(map)) then
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x, y))
    end
end
local function tip(owner, p)
    if not (p and GameTooltip) or p.a then return end
    local t, q, s = GameTooltip, p.quest, p.stop
    tipped = { owner = owner, p = p }
    t:SetOwner(owner, "ANCHOR_RIGHT")
    t:ClearLines()
    local m = questie("QuestieLink", "CreateQuestTooltip")
    if m then try(m.CreateQuestTooltip, m, "questie:" .. q.id .. ":0", t) end
    if (t:NumLines() or 0) == 0 then
        t:AddLine(q.title or "?")
        if s.kind == 1 and s.name then t:AddLine(F("TIP_GIVER", s.name), 1, 1, 1) end
    end
    t:AddLine(" ")
    local worth = q.xp and q.xp > 0 and F("TIP_XP", q.xp) or nil
    if q.level and q.level > 0 then worth = F("TIP_LEVEL", q.level) .. (worth and "  ·  " .. worth or "") end
    if worth then t:AddLine(worth, 0.55, 0.85, 1) end
    if q.class then t:AddLine(tint(p, F("TIP_CLASS", me.class_name or "?"))) end
    add_rewards(t, q.id)
    local bits = { place_name(s) or L("NOWHERE") }
    bits[2] = distance(s)
    t:AddLine(F("TIP_WHERE", table.concat(bits, "  ·  ")), 0.55, 0.85, 1)
    t:AddLine(L(same(p, pin) and "TIP_LETGO" or "TIP_CLICK"), 0.6, 0.6, 0.6)
    t:AddLine(L("TIP_MAP"), 0.6, 0.6, 0.6)
    t:Show()
end
-- how big it is (db.scale) and where: its top left corner in UIParent's units (db.left, db.top), so that it grows down and to the right and not about
local SMALLEST, BIGGEST = 0.6, 3
local function scale_now() return db.scale or SCALES[db.size] or 1 end
local function remember_place()
    local left, top = ui.frame:GetLeft(), ui.frame:GetTop()
    if left and top then db.left, db.top = left * scale_now(), top * scale_now() end
end
local function apply_size()
    local f, s = ui.frame, scale_now()
    if f.SetScale then f:SetScale(s) end
    if db.left and db.top then f:ClearAllPoints(); f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", db.left / s, db.top / s) end
end
local function resize(s)
    db.scale = math.floor(math.max(SMALLEST, math.min(BIGGEST, s)) * 100 + 0.5) / 100
    apply_size()
end
local function make_grip(f)
    local g = CreateFrame("Button", nil, f)
    g:SetSize(16, 16)
    g:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    g:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    g:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    g:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    local function stop() g:SetScript("OnUpdate", nil) end
    g:SetScript("OnMouseDown", function()
        if not GetCursorPosition then return end
        remember_place()
        local unit = UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
        local x0, y0 = GetCursorPosition()
        local s0 = scale_now()
        local w, h = WIDTH * s0, (f:GetHeight() or 130) * s0
        g:SetScript("OnUpdate", function()
            local x, y = GetCursorPosition()
            -- how far along the panel's own diagonal the mouse has gone
            local s = s0 * (w * (w + (x - x0) / unit) + h * (h - (y - y0) / unit)) / (w * w + h * h)
            if math.abs(s - scale_now()) >= 0.01 then resize(s) end
        end)
    end)
    g:SetScript("OnMouseUp", stop)
    g:SetScript("OnHide", stop)
    g:SetScript("OnEnter", function(s) if GameTooltip then GameTooltip:SetOwner(s, "ANCHOR_RIGHT"); GameTooltip:ClearLines(); GameTooltip:AddLine(L("TIP_SIZE")); GameTooltip:Show() end end)
    g:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return g
end
-- a button over stop i of the list; the panel can still be dragged by it
local function hit(f, i, top, height)
    local b = CreateFrame("Button", nil, f)
    b:SetSize(WIDTH - 8, height)
    b:SetPoint("TOPLEFT", f, "TOPLEFT", 4, top)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    if b.SetHighlightTexture then b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD") end
    b:SetScript("OnDragStart", function() f:StartMoving() end)
    b:SetScript("OnDragStop", function() f:StopMovingOrSizing(); remember_place() end)
    b:SetScript("OnEnter", function(s) tip(s, shown()[i]) end)
    b:SetScript("OnLeave", function() tipped = nil; if GameTooltip then GameTooltip:Hide() end end)
    b:SetScript("OnClick", function(_, button)
        tipped = nil
        if GameTooltip then GameTooltip:Hide() end      -- the list moves under the mouse
        if button == "RightButton" then open_map(shown()[i]) else pick(shown()[i]) end
    end)
    return b
end
local function make_ui()
    if ui or not (CreateFrame and UIParent) then return end
    local f = CreateFrame("Frame", ADDON .. "Frame", UIParent)
    f:SetSize(WIDTH, 130)
    f:SetPoint("TOP", UIParent, "TOP", 0, -120)
    f:EnableMouse(true); f:SetMovable(true)
    if f.SetClampedToScreen then f:SetClampedToScreen(true) end
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(s) s:StartMoving() end)
    f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); remember_place() end)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(f)
    if bg.SetColorTexture then bg:SetColorTexture(0.02, 0.03, 0.08, 0.62) else bg:SetTexture(0.02, 0.03, 0.08, 0.62) end
    ui = { frame = f, rows = {}, hits = {}, acc = 0 }
    ui.arrow = f:CreateTexture(nil, "ARTWORK")
    ui.arrow:SetSize(36, 36); ui.arrow:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -8)
    ui.arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
    ui.main = text(f, "GameFontNormal", WIDTH - 56); ui.main:SetPoint("TOPLEFT", f, "TOPLEFT", 48, -8)
    ui.sub = text(f, "GameFontHighlightSmall", WIDTH - 56); ui.sub:SetPoint("TOPLEFT", ui.main, "BOTTOMLEFT", 0, -2)
    ui.where = text(f, "GameFontHighlightSmall", WIDTH - 56); ui.where:SetPoint("TOPLEFT", ui.sub, "BOTTOMLEFT", 0, -2)
    for i = 1, SHOWN - 1 do
        ui.rows[i] = text(f, "GameFontDisableSmall", WIDTH - 16)
        if ui.rows[i].SetWordWrap then ui.rows[i]:SetWordWrap(false) end
        ui.rows[i]:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -54 - 13 * (i - 1))
    end
    ui.hits[1] = hit(f, 1, -4, 48)
    for i = 2, SHOWN do ui.hits[i] = hit(f, i, -54 - 13 * (i - 2), 13) end
    ui.foot = text(f, "GameFontDisableSmall", WIDTH - 16); ui.foot:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -60 - 13 * (SHOWN - 1))
    ui.grip = make_grip(f)
    apply_size()
    if db.hidden then f:Hide() end
end
function draw_list()
    if not ui then return end
    local list = shown()
    local p = list[1]
    if p then
        local a, b = what(p)
        ui.main:SetText(tint(p, a)); ui.sub:SetText(b)
    else
        ui.arrow:Hide()
        ui.main:SetText(ready and (here() and L("NOTHING") or L("NO_POS")) or L("READING")); ui.sub:SetText(ready and here() and L("NOTHING_HINT") or ""); ui.where:SetText("")
    end
    for i, b in ipairs(ui.hits) do local n = list[i]; if n and not n.a then b:Show() else b:Hide() end end
    for i, r in ipairs(ui.rows) do local n = list[i + 1]; r:SetText(n and tint(n, F("THEN", (what(n)))) or "") end
    local foot = footer()
    ui.foot:SetText(foot)
    local _, lines = foot:gsub("\n", "")
    ui.frame:SetHeight(60 + 13 * (SHOWN - 1) + 14 * (lines + 1) + 4)
end
function draw_arrow()
    local p = shown()[1]
    if not (ui and p) then return end
    local c, n, w = here()
    if not c then ui.arrow:Hide(); ui.where:SetText(L("NO_POS")); return end
    local s, mark = p.stop, pin and "  ·  " .. L("PICKED") or ""
    if s.c ~= c then ui.arrow:Hide(); ui.where:SetText(L("FAR") .. mark); return end
    local yards = G.ursaYards(n, w, s.n, s.w)
    if yards <= (s.kind == 2 and 45 or 8) then ui.arrow:Hide(); ui.where:SetText("|cff4cf259" .. L(s.kind == 2 and "AREA" or "HERE") .. "|r" .. mark); return end
    local bearing, face = G.ursaBearing(n, w, s.n, s.w), facing()
    local turn = face and (bearing - face) % 360
    if turn and ui.arrow.SetRotation then
        local side = G.ursaSide(turn)
        ui.arrow:Show(); ui.arrow:SetRotation(math.rad(turn))
        if ui.arrow.SetVertexColor then ui.arrow:SetVertexColor(unpack(COLOURS[side])) end
        ui.where:SetText(F("YARDS", yards) .. "  ·  " .. L("SIDE_" .. side) .. mark)
    else
        ui.arrow:Hide()
        ui.where:SetText(F("YARDS", yards) .. "  ·  " .. L(turn and "SIDE_" .. G.ursaSide(turn) or "COMPASS_" .. G.ursaSide(bearing)) .. mark)
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- what happens

local function gained()
    if not (UnitXP and UnitXPMax) then return end
    local xp, max = UnitXP("player") or 0, UnitXPMax("player") or 0
    if session.last then
        local d = xp - session.last
        if d < 0 then d = d + (session.max or 0) end
        if d > 0 then session.xp = session.xp + d end
    end
    session.last, session.max = xp, max
end
local function watched() return math.floor((char.secs or 0) + clock() - session.at) end
local function done_step(id, kind) G.ursaStep_(char, id, kind, time()) end

local on = {}
function on.ADDON_LOADED(name)
    if name ~= ADDON then return end
    _G[VAR] = G.ursaInit(type(_G[VAR]) == "table" and _G[VAR] or {})
    db = _G[VAR]
end
function on.PLAYER_LOGIN()
    if not db then return end
    local who = (UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "?")
    db.chars[who] = db.chars[who] or {}
    char = db.chars[who]
    char.skip = char.skip or {}
    session.at = clock()
    gained()
    me.done = read_done()
    local lib, msg = nil, nil
    if GetLibQuestieDB then lib, msg = GetLibQuestieDB(7, ADDON) end
    if lib then
        local class
        me.class_name, me.token, class = UnitClass("player")
        local _, _, race = UnitRace("player")
        local side = UnitFactionGroup("player")
        me.class = 2 ^ ((class or 1) - 1)
        me.race = lib.Enum and lib.Enum.raceMaskById and lib.Enum.raceMaskById[race or 0] or (side == "Horde" and 2 or 1)
        sky, why = ns.sky({ lib = lib, rules = G, world = world, allowed = allowed, race = me.race, class = me.class, faction = side == "Horde" and "H" or "A", breathe = breathe })
    end
    if not sky then print(F("NO_DB", ADDON, msg or why or "Questie")) end
    make_ui()
    draw_list()
end
function on.PLAYER_LOGOUT() if char then char.secs = watched() end end
function on.QUEST_ACCEPTED(a, b) done_step(b or a, 1); stale = true end
function on.QUEST_TURNED_IN(id, xp)
    if not id then return end
    me.done[id] = true
    done_step(id, 3)
    local _, _, _, map, x, y = here()
    if map then db.places[id] = { map = map, x = x, y = y, xp = xp, who = UnitName("npc") or UnitName("target") } end
    stale = true
end
function on.PLAYER_LEVEL_UP(level)
    gained()
    local secs = watched()
    local took = G.ursaLevel_(char, level, secs, G.ursaPace(session.xp, math.floor(clock() - session.at)))
    if took > 0 then print(F("DING", ADDON, level, duration(took))) end
    if level % 2 == 0 then char.trainer = true end
    stale = true
end
function on.TRAINER_SHOW() if char then char.trainer = nil end end
on.PLAYER_XP_UPDATE = gained
function on.QUEST_DATA_LOAD_RESULT(id) if tipped and tipped.p.quest.id == id then tip(tipped.owner, tipped.p) end end
local function again() stale = true end
for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_REMOVED", "ZONE_CHANGED_NEW_AREA" }) do on[e] = again end

local ev = CreateFrame("Frame")
for e in pairs(on) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, ...) if e == "ADDON_LOADED" or e == "PLAYER_LOGIN" or char then on[e](...) end end)
local acc, slow = 0, 0
ev:SetScript("OnUpdate", function(_, dt)
    if not (char and ui) or db.hidden then return end
    dt = dt or 0
    since = since + dt; acc = acc + dt; slow = slow + dt
    if run_job() then draw_list() end
    if not job and sky and sky.ready and not sky.paid then      -- the rewards, two thousandths of a second to a picture, when there is nothing better to do
        local t0 = debugprofilestop and debugprofilestop()
        repeat local done = sky.index_rewards(5) until done or not t0 or debugprofilestop() - t0 > 2
    end
    if acc >= 0.1 then acc = 0; draw_arrow() end
    if slow >= 2 then slow = 0; ui.foot:SetText(footer()) end
end)

-- ---------------------------------------------------------------------------------------------------------------
-- commands

local cmds = {}
cmds[""] = function()
    db.hidden = not db.hidden and true or nil
    if ui then if db.hidden then ui.frame:Hide() else ui.frame:Show(); stale = true end end
end
function cmds.skip()
    local p = shown()[1]
    if not p then print(F("NONE_NOW", ADDON)); return end
    if p.a then print(F("TRAIL_SKIP", ADDON, char.trail or "?")); return end
    char.skip[p.quest.id] = true
    if pin then hide_details(p.quest.id); pin = nil end
    char.skipped = char.skipped or {}
    table.insert(char.skipped, { id = p.quest.id, title = p.quest.title })
    stale, keep = true, 0
    print(F("SKIPPED", ADDON, p.quest.title or "?"))
end
function cmds.undo()
    local s = char.skipped and table.remove(char.skipped)
    if not s then print(F("NO_SKIP", ADDON)); return end
    char.skip[s.id] = nil
    stale = true
    print(F("UNDONE", ADDON, s.title or "?"))
end
function cmds.list()
    print(F("LIST_HEAD", ADDON))
    for i, p in ipairs(shown()) do local a, b = what(p); print(F("LIST_ROW", i, tint(p, a), b)) end
end
function cmds.levels()
    local names, any = {}, false
    for who in pairs(db.chars) do names[#names + 1] = who end
    table.sort(names)
    print(F("LEVELS_HEAD", ADDON))
    for _, who in ipairs(names) do
        local top = 0
        for l in pairs(db.chars[who].levels or {}) do if l > top then top = l end end
        if top > 0 then any = true; print(F("LEVELS_ROW", who, top, duration(db.chars[who].levels[top]))) end
    end
    if not any then print(F("LEVELS_NONE", ADDON)) end
end
local function toggle(key)
    local t = char and trails[key]
    if not t then return end
    if char.trail == key then char.trail = nil; if t.stop then t.stop() end
    else char.trail = key; if t.start then t.start(trail_me(key)) end; if db.hidden then cmds[""]() end end
    stale, keep, pin = true, 0, nil
end
Ursa = { trail = function(t) trails[t.key] = t end, toggle = toggle, me = function() return char and trail_me("") or nil end }
SLASH_URSA1 = "/ursa"
SlashCmdList["URSA"] = function(msg)
    if not char then return end
    msg = (msg or ""):match("^%s*(.-)%s*$"):lower()
    local size = tonumber(msg:match("^size%s+([1-6])$"))
    if trails[msg] then toggle(msg); return end
    if size then if ui then remember_place(); resize(SCALES[size]) end return end
    (cmds[msg] or function() print(L("HELP")) end)()
end
ns.peek = function() return { plan = now_plan, shown = shown(), pin = pin, me = me, sky = sky, lost = lost, ui = ui, busy = job ~= nil } end      -- for tests
