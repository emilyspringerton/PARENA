-- runtime/wow/ursa_sky.lua -- the map Ursa steers by: host glue between a quest database and Ursa's rules (stdlib/collection/ursa.prn).
--
-- The database is QuestieDB, the library add-on that Questie brings with it, read while you play through its own front door
-- (GetLibQuestieDB, written down in its src/api.lua). Nothing of it is in this folder: no QuestieDB, no picking up new quests, and Ursa says so.
-- What it knows and we do not is where a quest starts, what it asks for, and where those things live. What to do about it is Ursa's.
--
-- ns.sky(opts) -> S, or nil and why.   opts: lib, rules, world(map, x, y) -> continent, north, west (yards), race, class (masks), faction "H"/"A",
--                                      breathe() called often, so that the caller can spread the work over pictures
--                                      allowed(id) -> false when Questie itself would not offer that quest now (optional)
--   S.index(quests per call) -> done?    goes through the whole database once, a piece at a time, and keeps what this character could ever take
--   S.fresh(me, limit) -> quests, yours  what you could take now, as the rules want them; and all of them that are for your class alone (q.class), also those
--                                        that the rules are not asked about (q.only): an elite in it, far over your level, no experience, a place we do not know
--   S.nearest(quests, me, most) -> quests   the nearest of them, one of each: not the same errand from another giver, nor the one that only sends you to it
--   S.logged(entry, me) -> quest or nil  one quest of your log: { id, title, level, complete, objectives = { { text, type, done, need, finished } } }
--   S.xp(id) -> level, experience        S.name(id)
--   S.index_rewards(items per call) -> done?   who is paid with what; for S.rewards(id) -> item ids or nil      S.item(id) -> name
--   S.place(stop) -> map, x, y           where a stop is on its zone's map (0 to 1), or nil

local _, ns = ...
ns = ns or {}

-- the headings that the quest log keeps for a class, and whose: a warlock's, a warrior's, a shaman's, a paladin's, a mage's, a rogue's, a hunter's, a priest's, a druid's
local CLASS_SORT = { [-61] = 256, [-81] = 1, [-82] = 64, [-141] = 2, [-161] = 128, [-162] = 8, [-261] = 4, [-262] = 16, [-263] = 1024 }
local GUESS = { 8, 6, 5, 1 }          -- how many, when only the quest log would know: kills, drops, things lying about, places
local MOST_POINTS, MOST_SOURCES = 60, 40

function ns.sky(o)
    local lib, G, world = o.lib, o.rules, o.world
    if not (lib and lib.Quest and lib.Npc and lib.Object and lib.Item) then return nil, "NO_DB" end
    local Q, N, O, I = lib.Quest, lib.Npc, lib.Object, lib.Item
    local S = { pool = {}, at = 0, statics = {}, cache = {}, unplaced = {} }

    -- ---- maps ---------------------------------------------------------------------------------------------------
    local zones = lib.Support and lib.Support.Get("ZoneDB")
    zones = zones and zones.private or {}
    local function data(v)
        if type(v) == "string" then local f = loadstring(v); v = f and f() end
        return type(v) == "table" and v or {}
    end
    local maps, over = data(zones.areaIdToUiMapId), data(zones.areaIdToUiMapIdOverride)
    local frames = {}
    local function frame(area)
        local f = frames[area]
        if f == nil then
            f = false
            local map = over[area] or maps[area]
            if map and map ~= 0 then
                local c, n0, w0 = world(map, 0, 0)
                local _, n1, w1 = world(map, 1, 0)
                local _, n2, w2 = world(map, 0, 1)
                if c and n1 and n2 then f = { map = map, c = c, n = n0, w = w0, xn = n1 - n0, xw = w1 - w0, yn = n2 - n0, yw = w2 - w0 } end
            end
            frames[area] = f
        end
        return f or nil
    end
    local floor, breathe = math.floor, o.breathe or function() end
    local function add(out, spawns)
        for area, list in pairs(spawns or {}) do
            local f = frame(area)
            if f then
                local stride = math.max(1, floor(#list / MOST_POINTS))
                for i = 1, #list, stride do
                    local x, y = list[i][1] / 100, list[i][2] / 100
                    if x > 0 and y > 0 then
                        out[#out + 1] = { floor(f.n + x * f.xn + y * f.yn + 0.5), floor(f.w + x * f.xw + y * f.yw + 0.5), f.c, area }
                    end
                end
            end
        end
        return out
    end
    -- the zone of the point nearest to (n, w): a stop at a thick place is the middle of some points, and has none of its own
    local function area_of(pts, n, w, c)
        local area, bd = nil, nil
        for _, p in ipairs(pts) do
            if p[3] == c then local d = (p[1] - n) ^ 2 + (p[2] - w) ^ 2; if not bd or d < bd then area, bd = p[4], d end end
        end
        return area
    end
    function S.place(stop)
        local f = stop.area and frame(stop.area)
        if not f then return nil end
        local n, w, det = stop.n - f.n, stop.w - f.w, f.xn * f.yw - f.yn * f.xw
        if det == 0 then return nil end
        return f.map, (n * f.yw - f.yn * w) / det, (f.xn * w - n * f.xw) / det
    end
    local function mine(npc)
        local f = N.friendlyToFaction(npc)
        return f and f:find(o.faction, 1, true) and true or false
    end

    -- who gives or takes it: the points, and the name of whoever stands at the first
    local function people(who)
        local pts, name = {}, nil
        for _, id in ipairs(who and who[1] or {}) do
            local f = N.friendlyToFaction(id)
            if not f or mine(id) then add(pts, N.spawns(id)); name = name or (#pts > 0 and N.name(id)) or nil end
        end
        for _, id in ipairs(who and who[2] or {}) do add(pts, O.spawns(id)); name = name or (#pts > 0 and O.name(id)) or nil end
        return pts, name
    end

    -- ---- what a quest asks for ------------------------------------------------------------------------------------
    -- { { what = 1 kill 2 drops 3 lies about 4 go and see, name, pts, level, elite } ... }
    local function targets(id, level)
        local out = {}
        local obj = Q.objectives(id) or {}
        local given = Q.sourceItemId(id)
        local function creature(ids, name)
            local t = { what = 1, name = name, pts = {}, level = 0 }
            for _, n in ipairs(ids) do
                -- a boar is on nobody's side and so on everybody's: somebody to talk to is on ours alone, or has a job
                if mine(n) and (N.friendlyToFaction(n) == o.faction or (N.npcFlags(n) or 0) > 0) then t.what = 4 end
                local r = N.rank(n) or 0
                if r == 1 or r == 2 or r == 3 then t.elite = true end
                t.level = math.max(t.level, N.maxLevel(n) or 0)
                add(t.pts, N.spawns(n))
                t.name = t.name or N.name(n)
            end
            out[#out + 1] = t
        end
        for _, e in ipairs(obj[1] or {}) do creature({ e[1] }, e[2]) end
        for _, e in ipairs(obj[5] or {}) do creature(e[1] or {}, e[3]) end
        for _, e in ipairs(obj[2] or {}) do out[#out + 1] = { what = 3, name = e[2] or O.name(e[1]), pts = add({}, O.spawns(e[1])), level = 0 } end
        for _, e in ipairs(obj[3] or {}) do
            if e[1] ~= given then
                local t = { what = 2, name = I.name(e[1]) or e[2], pts = {}, level = 0, item = true }
                local lies = I.objectDrops(e[1]) or {}
                for i = 1, math.min(#lies, MOST_SOURCES) do add(t.pts, O.spawns(lies[i])) end
                if #t.pts > 0 then t.what = 3 end
                local from, easy, n = I.npcDrops(e[1]) or {}, nil, 0
                for _, npc in ipairs(from) do
                    if n >= MOST_SOURCES then break end
                    local lo, r = N.minLevel(npc) or 0, N.rank(npc) or 0
                    local tough = r == 1 or r == 2 or r == 3
                    if lo <= level + 4 and #t.pts < 400 then
                        local before = #t.pts
                        add(t.pts, N.spawns(npc)); n = n + 1
                        if #t.pts > before then
                            if not tough then easy = true elseif easy == nil then easy = false end
                            t.level = math.max(t.level, lo)
                        end
                    end
                end
                if easy == false and t.what == 2 then t.elite = true end
                if #t.pts == 0 then
                    for _, npc in ipairs(I.vendors(e[1]) or {}) do if mine(npc) then add(t.pts, N.spawns(npc)); t.what = 4 end end
                end
                out[#out + 1] = t
            end
        end
        local trig = Q.triggerEnd(id)
        if trig then out[#out + 1] = { what = 4, name = trig[1], pts = add({}, trig[2]), level = 0 } end
        return out
    end

    function S.xp(id)
        local db = lib.Support and lib.Support.Get("QuestXP")
        local e = db and db.db and db.db[id]
        return Q.questLevel(id) or (e and e[1]) or 0, e and e[2] or 0
    end
    function S.name(id) return Q.name(id) end

    -- ---- the index ---------------------------------------------------------------------------------------------------
    local ids = nil
    -- under your class's heading, or for nobody else ("Vile Familiars" is for eight classes: that is not a class quest)
    function S.class_quest(id)
        local own = o.class ~= nil and (CLASS_SORT[Q.zoneOrSort(id) or 0] == o.class or Q.requiredClasses(id) == o.class)
        return own or nil
    end
    function S.index(n)
        ids = ids or Q.GetAllIds()
        local last = math.min(#ids, S.at + (n or 100))
        for i = S.at + 1, last do
            local id = ids[i]
            local sort = Q.zoneOrSort(id) or 0
            if (sort > 0 or CLASS_SORT[sort]) and G.ursaBit(Q.requiredRaces(id), o.race) and G.ursaBit(Q.requiredClasses(id), o.class) then
                local _, xp = S.xp(id)
                local class = S.class_quest(id)
                if (xp > 0 or class) and (Q.specialFlags(id) or 0) % 2 == 0 then
                    S.pool[#S.pool + 1] = { id = id, min = Q.requiredLevel(id) or 0, level = Q.questLevel(id) or 0, xp = xp, class = class }
                end
            end
        end
        S.at = last
        return last >= #ids
    end

    -- The database knows of an item which quests pay with it, not the other way round: go through the items once. GetRaw keeps nothing of what it reads
    -- (24,000 items: 11 KB against 7 MB through I.questRewards, measured on QuestieDB 1.1.17).
    local items, item_at, pays = nil, 0, {}
    local read = I.GetRaw and function(id) return I.GetRaw(id, "questRewards") end or I.questRewards
    function S.index_rewards(n)
        items = items or (I.GetAllIds and read and I.GetAllIds()) or {}
        local last = math.min(#items, item_at + (n or 100))
        for i = item_at + 1, last do
            for _, q in ipairs(read(items[i]) or {}) do pays[q] = pays[q] or {}; table.insert(pays[q], items[i]) end
        end
        item_at = last
        S.paid = last >= #items
        return S.paid
    end
    function S.rewards(id) return pays[id] end
    function S.item(id) return I.name(id) end

    local function some(v) if v == 0 or (type(v) == "table" and next(v) == nil) then return nil end return v end
    local function facts(id)
        local f = S.statics[id]
        if not f then
            f = { id = id, min = Q.requiredLevel(id), max = Q.requiredMaxLevel(id), races = Q.requiredRaces(id), classes = Q.requiredClasses(id),
                  single = Q.preQuestSingle(id), group = Q.preQuestGroup(id), excl = Q.exclusiveTo(id), next = Q.nextQuestInChain(id),
                  parent = Q.parentQuest(id), crumb = Q.breadcrumbForQuestId(id), till = Q.availableUntilCompleted(id), from = Q.availableStartingWith(id),
                  by = Q.disabledByQuest(id), skill = some(Q.requiredSkill(id)) or some(Q.requiredRanks(id)) or some(Q.requiredSpell(id)) or some(Q.requiredSpecialization(id)),
                  rep = some(Q.requiredMinRep(id)) or some(Q.requiredMaxRep(id)), again = (Q.specialFlags(id) or 0) % 2 == 1 }
            S.statics[id] = f
        end
        return f
    end

    -- put objectives in the order you would walk them, from (n, w, c); each at its thickest place near there. nil: one of them is nowhere we know
    local function string_of(list, n, w, c, steps, id, me, hard)
        local rest = {}
        for _, t in ipairs(list) do if #t.pts == 0 then return nil end rest[#rest + 1] = t end
        while #rest > 0 do
            local bi, bs, bd = nil, nil, nil
            for i, t in ipairs(rest) do
                local s = G.ursaSpot(t.pts, n, w, c)
                local d = G.ursaWay(n, w, c, s[1], s[2], s[3], 0)
                if not bd or d < bd then bi, bs, bd = i, s, d end
            end
            local t = table.remove(rest, bi)
            local work = G.ursaWork(t.what, t.left or GUESS[t.what], hard) * (t.elite and 5 or 1)
            steps[#steps + 1] = { kind = 2, n = bs[1], w = bs[2], c = bs[3], area = area_of(t.pts, bs[1], bs[2], bs[3]), work = work, what = t.what, name = t.name, left = t.left, need = t.need, done = t.done, text = t.text }
            n, w, c = bs[1], bs[2], bs[3]
        end
        return n, w, c
    end
    local function hand_in(id, n, w, c, steps)
        local pts, name = people(Q.finishedBy(id))
        local s = G.ursaSpot(pts, n, w, c)
        if not s then return false end
        -- a person is a place, not a crowd: the nearest of the points, not the middle of them
        local best, bd = nil, nil
        for _, p in ipairs(pts) do local d = G.ursaWay(n, w, c, p[1], p[2], p[3], 0); if not bd or d < bd then best, bd = p, d end end
        steps[#steps + 1] = { kind = 3, n = best[1], w = best[2], c = best[3], area = best[4], work = 8, name = name }
        return true
    end
    local function kills_xp(list, me)
        local xp = 0
        for _, t in ipairs(list) do if t.what <= 2 and t.level > 0 then xp = xp + (t.left or GUESS[t.what]) * G.ursaKillXp(me.level, math.min(t.level, me.level + 2)) end end
        return xp
    end

    -- ---- what you could take -----------------------------------------------------------------------------------------------
    function S.fresh(me, limit)
        if S.cache.level ~= me.level then S.cache = { level = me.level } end
        local out, yours = {}, {}
        for i, p in ipairs(S.pool) do
            if i % 50 == 0 then breathe() end
            if p.min <= me.level then
                local hard = G.ursaHard(me.level, p.level)
                if (hard > 0 or p.class) and G.ursaOpen(facts(p.id), me) == 0 and not (me.skip and me.skip[p.id]) and (not o.allowed or o.allowed(p.id)) then
                    local e = S.cache[p.id]
                    if e == nil then
                        breathe()
                        e = false
                        local pts, name = people(Q.startedBy(p.id))
                        local at = pts[1]
                        if at then
                            local steps = { { kind = 1, n = at[1], w = at[2], c = at[3], area = at[4], work = 8, name = name } }
                            local list, elite = targets(p.id, me.level), false
                            for _, t in ipairs(list) do elite = elite or t.elite end
                            local n, w, c = at[1], at[2], at[3]
                            local whole = not elite and hard > 0 and p.xp > 0
                            if whole then n, w, c = string_of(list, n, w, c, steps, p.id, me, hard) end
                            whole = whole and n and hand_in(p.id, n, w, c, steps)
                            if whole or p.class then
                                local level, base = S.xp(p.id)
                                e = { id = p.id, title = Q.name(p.id), level = level, xp = G.ursaXp(me.level, level, base) + kills_xp(list, me), at = 1, steps = steps,
                                      class = p.class, only = not whole or nil }
                            end
                        end
                        S.cache[p.id] = e
                    end
                    if e and not e.only then out[#out + 1] = e end
                    if e and e.class then yours[#yours + 1] = e end
                end
            end
        end
        -- the rules look at every pair, so only what is worth looking at: the best by themselves, from here
        if limit and #out > limit then
            local worth = {}
            for _, q in ipairs(out) do
                local s = q.steps[1]
                worth[q] = q.xp * 3600 / (G.ursaWay(me.n, me.w, me.c, s.n, s.w, s.c, me.mounted or 0) + G.ursaLeft(q, 1, me.mounted or 0))
            end
            table.sort(out, function(a, b) if worth[a] ~= worth[b] then return worth[a] > worth[b] end return a.id < b.id end)
            for i = #out, limit + 1, -1 do out[i] = nil end
        end
        return out, yours
    end
    function S.nearest(list, me, most)
        local way, sorted, out = {}, {}, {}
        for i, q in ipairs(list) do local s = q.steps[q.at]; way[q] = G.ursaWay(me.n, me.w, me.c, s.n, s.w, s.c, me.mounted or 0); sorted[i] = q end
        table.sort(sorted, function(a, b)
            if (a.xp > 0) ~= (b.xp > 0) then return a.xp > 0 end
            if way[a] ~= way[b] then return way[a] < way[b] end
            return a.id < b.id
        end)
        for _, q in ipairs(sorted) do
            local again = #out >= most
            for _, k in ipairs(out) do again = again or k.title == q.title or facts(q.id).crumb == k.id or facts(k.id).crumb == q.id end
            if not again then out[#out + 1] = q end
        end
        return out
    end

    -- ---- what is in your log --------------------------------------------------------------------------------------------------
    local function pair_up(list, objectives)
        local taken, order = {}, {}
        for i, t in ipairs(list) do order[i] = t; t.at = i end
        -- the longest name chooses first: "Murloc" is also in "Murloc Streamrunner"
        table.sort(order, function(a, b) local x, y = #(a.name or ""), #(b.name or ""); if x ~= y then return x > y end return a.at < b.at end)
        for _, t in ipairs(order) do
            local hit = nil
            for i, o2 in ipairs(objectives) do
                if not taken[i] and t.name and o2.text and o2.text:lower():find(t.name:lower(), 1, true) then hit = i; break end
            end
            if not hit then
                for i, o2 in ipairs(objectives) do
                    if not taken[i] and ((o2.type == "monster" and t.what == 1) or (o2.type == "item" and t.item) or (o2.type == "object" and t.what == 3 and not t.item)
                                         or ((o2.type == "event" or o2.type == "log") and t.what == 4)) then hit = i; break end
                end
            end
            if hit then taken[hit] = true; t.log = objectives[hit] end
        end
    end
    function S.logged(e, me)
        if not Q.Exists(e.id) then return nil end
        local level, base = S.xp(e.id)
        local q = { id = e.id, title = e.title or Q.name(e.id), level = level, xp = G.ursaXp(me.level, level, base), at = 1, steps = {}, logged = true, class = S.class_quest(e.id) }
        local n, w, c = me.n, me.w, me.c
        if not e.complete then
            local list, todo = targets(e.id, me.level), {}
            pair_up(list, e.objectives or {})
            for _, t in ipairs(list) do
                local l = t.log
                if not (l and l.finished) then
                    if l then t.done, t.need, t.left, t.text = l.done, l.need, l.need and math.max(1, l.need - (l.done or 0)) or nil, l.text end
                    if #t.pts > 0 then todo[#todo + 1] = t end      -- (what we cannot place is yours to find; the rest still counts)
                end
            end
            if #todo == 0 and #list > 0 then return nil end
            local hard = G.ursaHard(me.level, level)
            n, w, c = string_of(todo, n, w, c, q.steps, e.id, me, hard == 0 and 400 or hard)
            q.xp = q.xp + kills_xp(todo, me)
        end
        if not hand_in(e.id, n, w, c, q.steps) and #q.steps == 0 then return nil end
        return q
    end
    return S
end
return ns
