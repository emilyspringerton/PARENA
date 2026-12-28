-- tests/reflux_wow/wowbaby_test.lua -- Wow Baby, the auction house scanner, from the packaged client, under real Lua 5.1.
-- usage: lua5.1 wowbaby_test.lua <client dir (wow-package-collection.sh output)> [folder to leave a WTF folder and what it should come to in]
-- Its rules by themselves; then the add-on at a made-up auction house: the whole house, the list of items, silence, a slow server, a closed window, a fight.
-- What it keeps is checked against sums done here another way. Any call that bids, buys or posts fails the test.
assert(_VERSION == "Lua 5.1", "must run under Lua 5.1, got " .. tostring(_VERSION))
local client, leave = assert(arg[1]), arg[2]
local passed, failed = 0, 0
local function ok(c, what) if c then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. what) end end
local function eq(got, want, what) ok(got == want, what .. " (got " .. tostring(got) .. ", want " .. tostring(want) .. ")") end

local seed = 7
local function rnd(n) seed = (seed * 16807) % 2147483647; return seed % n end
-- the house: auctions of { id, suffix, count, buyout for the lot, known }
local function house(n)
    local h = {}
    for i = 1, n do
        local id = 2000 + rnd(400)
        local suffix = id % 7 == 0 and 1100 + rnd(3) or 0
        local count = id % 3 == 0 and ({ 1, 5, 20, 200 })[rnd(4) + 1] or 1
        h[i] = { id = id, suffix = suffix, count = count, buyout = rnd(12) == 0 and 0 or count * (id * 3 + rnd(id)), known = rnd(10) > 0 }
    end
    return h
end
-- what it should come to, the slow way: every single piece in a list, sorted
local function truth(h)
    local t = {}
    for _, a in ipairs(h) do if a.buyout > 0 then
        local k = a.suffix ~= 0 and a.id .. ":" .. a.suffix or tostring(a.id)
        local e = t[k] or { all = {}, lots = 0 }; t[k] = e
        local one = math.max(1, math.floor((a.buyout + math.floor(a.count / 2)) / a.count))
        for _ = 1, a.count do e.all[#e.all + 1] = one end
        e.lots = e.lots + 1
    end end
    for _, e in pairs(t) do table.sort(e.all); e.low, e.units, e.mid = e.all[1], #e.all, e.all[math.ceil(#e.all / 2)] end
    return t
end
local function kept(s)
    local t, n = {}, 0
    for _, d in ipairs(s.d) do for k, low, mid, units, lots in d:gmatch("([^=;]+)=(%d+),(%d*),(%d+),(%d*)") do ok(not t[k], "one line an item"); n = n + 1; t[k] = { low = tonumber(low), mid = tonumber(mid), units = tonumber(units), lots = tonumber(lots) } end end
    return t, n
end

local W, out, frames, env, saved
local function widget(kind)
    local m = { RegisterEvent = function(s, e) if not e:match("^AUCTION_HOUSE") and not e:match("^REPLICATE") and not e:match("^ADDON") and not e:match("^PLAYER") then error("unknown event " .. e) end s.events[e] = true end,
        SetScript = function(s, k, f) s.scripts[k] = f end, Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end, SetText = function(s, t) s.text = t end,
        SetPoint = function(s, a, _, b, x, y) s.point = { a, nil, b, x, y } end, GetPoint = function(s) return unpack(s.point, 1, 5) end }
    return setmetatable({ kind = kind, events = {}, scripts = {}, shown = true }, { __index = function(_, k) return m[k] or function() end end })
end
local function fire(e, ...) for _, f in ipairs(frames) do if f.events[e] then f.scripts.OnEvent(f, e, ...) end end end
local function browse_rows(h)
    local t, rows = truth(h), {}
    for k, e in pairs(t) do rows[#rows + 1] = { itemKey = { itemID = tonumber(k:match("^%d+")), itemSuffix = tonumber(k:match(":(%d+)")) or 0, itemLevel = 0 }, minPrice = e.low, totalQuantity = e.units } end
    table.sort(rows, function(a, b) return a.itemKey.itemID * 1e4 + a.itemKey.itemSuffix < b.itemKey.itemID * 1e4 + b.itemKey.itemSuffix end)
    return rows
end
local function boot()
    out, frames = {}, {}
    local function never(name) return function() ok(false, "called " .. name) end end
    local function later(secs, f) W.soon[#W.soon + 1] = { W.now + secs, f } end
    local AH = setmetatable({
        ReplicateItems = function() W.asked = W.asked + 1; if W.silent then return end W.list = nil
            later(2, function() W.list = W.house; W.n = math.floor(#W.house / 2); fire("REPLICATE_ITEM_LIST_UPDATE") end); later(2.5, function() W.n = #W.house; fire("REPLICATE_ITEM_LIST_UPDATE") end) end,
        GetNumReplicateItems = function() return W.list and W.n or 0 end,
        GetReplicateItemInfo = function(i) W.work = W.work + 0.02; local a = W.list[i + 1]; if not a then return end
            local known = a.known or W.met[a.id]
            return known and "Item " .. a.id or "", 1, a.count, 1, true, 5, "", 1, 0, a.buyout, 0, nil, nil, nil, nil, 0, a.id, known and true or false end,
        GetReplicateItemLink = function(i) local a = W.list[i + 1]; if a.known or W.met[a.id] then return ("|cffffffff|Hitem:%d::::::%s:1234:12:::|h[Item]|h|r"):format(a.id, a.suffix ~= 0 and a.suffix or "") end end,
        IsThrottledMessageSystemReady = function() return W.now >= W.ready end,
        SendBrowseQuery = function(q) eq(q.searchString, "", "the list is asked for with nothing in it"); eq(#q.sorts, 1, "in an order"); ok(W.now >= W.ready, "never asks while it is told to wait")
            W.ready = W.now + 0.5; W.pages = 0; if not W.mute then later(0.3, function() W.pages = 1; fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end) end end,
        RequestMoreBrowseResults = function() ok(W.now >= W.ready, "nor for more"); W.ready = W.now + 0.5; if W.pages == W.stuck then return end later(0.3, function() W.pages = W.pages + 1; fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", {}) end) end,
        HasFullBrowseResults = function() return W.pages * 50 >= #browse_rows(W.house) end,
        GetBrowseResults = function() local r, t = browse_rows(W.house), {}; for i = 1, math.min(#r, W.pages * 50) do t[i] = r[i] end return t end,
    }, { __index = function(_, k) if k:match("Bid") or k:match("Post") or k:match("Purchase") or k:match("Cancel") then return never(k) end end })
    env = setmetatable({ print = function(s) out[#out + 1] = s end, time = function() return math.floor(W.now) end, date = os.date, UIParent = {}, SlashCmdList = {}, WowBabyDB = saved, C_AuctionHouse = not W.no_api and AH or nil,
        C_Item = { GetItemNameByID = function(id) return W.met[id] and "Item " .. id or nil end, RequestLoadItemDataByID = function(id) later(1, function() if id % 5 ~= 0 then W.met[id] = true end end) end },
        C_UI = { Reload = function() W.reloads = W.reloads + 1 end }, InCombatLockdown = function() return W.fight end, GetRealmName = function() return "Den, the = one" end, UnitFactionGroup = function() return "Horde" end,
        debugprofilestop = function() return W.work end, PlaceAuctionBid = never("PlaceAuctionBid"), GetLocale = function() return "enUS" end }, { __index = _G })
    env._G = env
    env.CreateFrame = function(kind) local f = widget(kind); frames[#frames + 1] = f; return f end
    local ns
    for _, addon in ipairs({ "RefluxCore", "WowBaby" }) do
        ns = {}
        for line in io.lines(client .. "/AddOns/" .. addon .. "/" .. addon .. ".toc") do
            if line ~= "" and not line:match("^#") then local f = assert(loadfile(client .. "/AddOns/" .. addon .. "/" .. line)); setfenv(f, env); f(addon, ns) end
        end
        for _, f in ipairs(frames) do if f.events.ADDON_LOADED then f.scripts.OnEvent(f, "ADDON_LOADED", addon) end end
    end
    fire("PLAYER_LOGIN")
    return ns
end
local worst = 0
local function pass(secs) for _ = 1, math.ceil(secs * 20) do W.now = W.now + 0.05
    local due = W.soon; W.soon = {}
    for _, s in ipairs(due) do if s[1] <= W.now then s[2]() else W.soon[#W.soon + 1] = s end end
    for _, f in ipairs(frames) do if f.scripts.OnUpdate then local w = W.work; f.scripts.OnUpdate(f, 0.05); worst = math.max(worst, W.work - w) end end end end
local function said(p) for _, s in ipairs(out) do if s:find(p) then return true end end return false end
local function button() for _, f in ipairs(frames) do if f.kind == "Button" then return f end end end
local function click() out = {}; button().scripts.OnClick(button(), "LeftButton") end
local function settle(ns, most) for _ = 1, (most or 120) do if not ns.peek().busy then return end pass(1) end end
local function world(h) W = { now = 1798414600, work = 0, soon = {}, met = {}, house = h, asked = 0, ready = 0, reloads = 0, pages = 0, n = 0 } end

-- ---- the rules --------------------------------------------------------------------------------------------------------------------------------------------------
world({}); saved = nil; local ns = boot()
local G = env.RefluxCore.modules["collection/wowbaby"]
eq(G.wbUnit(1000, 20), 50, "the price of one"); eq(G.wbUnit(3, 20), 1, "never nothing"); eq(G.wbUnit(0, 5), 0, "bid only"); eq(G.wbUnit(nil, 5), 0, "nobody knows"); eq(G.wbUnit(9000000000, 1), 9000000000, "past 32 bits")
eq(G.wbItem(2589, 0), "2589", "an item"); eq(G.wbItem(9775, 1180), "9775:1180", "and one of the Bear"); eq(G.wbItem(9775, -12), "9775:-12", "suffixes may be less than nothing")
eq(G.wbPress(1, 0, 0), 1, "at the auction house it scans"); eq(G.wbPress(1, 0, 1), 2, "then it saves"); eq(G.wbPress(0, 0, 0), 2, "elsewhere it saves"); eq(G.wbPress(1, 1, 0), 3, "while it looks, wait")
eq(G.wbWay(5000, 0), 1, "the whole house at first"); eq(G.wbWay(5000, 4500), 2, "not twice in fifteen minutes"); eq(G.wbWay(5000, 4100), 1, "but after them"); eq(G.wbWay(5000, 99999), 1, "a clock put back does not lock it"); eq(G.wbWait(5000, 4500), 400, "and how long")

-- ---- the whole house ------------------------------------------------------------------------------------------------------------------------------------------------
local first = house(6000); world(first); saved = nil; ns = boot()
eq(#out, 0, "says nothing at login"); eq(button().text, "Sync: save", "away from the auction house the button saves")
out = {}; env.SlashCmdList.WOWBABY("status"); ok(said("no scans yet"), "status with nothing in it")
fire("AUCTION_HOUSE_SHOW"); eq(button().text, "Sync: scan", "there it scans")
worst = 0; click(); pass(0.1); ok(said("scanning the auction house"), "says that it began"); click(); ok(said("still scanning"), "and that it is not done when pressed again")
pass(6); ok((button().text or ""):find("Scanning"), "the button says so too"); settle(ns)
ok(worst <= 6, "never more than its share of a picture (" .. worst .. " ms)")
local db = env.WowBabyDB; local s = db.scans[1]
ok(said("scan done") and said("Press Sync again"), "and that it is done"); eq(#db.scans, 1, "one scan kept"); eq(s.way, 1, "of everything"); eq(s.side, "Horde", "whose"); eq(s.t, 1798414600, "when it began")
local want, got, n = truth(first), kept(s)
-- items the client never came to know are kept without their suffix: add those up as the add-on must
local blind = {}; for _, a in ipairs(first) do blind[#blind + 1] = { id = a.id, suffix = (a.known or a.id % 5 ~= 0) and a.suffix or 0, count = a.count, buyout = a.buyout } end
want = truth(blind); local m, lots = 0, 0
for k, e in pairs(want) do m = m + 1; lots = lots + e.lots; local g = got[k]; ok(g and g.low == e.low and g.mid == e.mid and g.units == e.units and g.lots == e.lots, "item " .. k .. " as counted by hand") end
eq(n, m, "every item and no other"); eq(s.items, m, "and says how many"); eq(s.lots, lots, "and in how many auctions")
eq(db.names["2001"], "Item 2001", "it learns names")
for _, d in ipairs(s.d) do ok(#d < 20000, "no line too long") end
eq(button().text, "Sync: save", "now the button saves"); W.fight = true; click(); eq(W.reloads, 0, "not in a fight"); ok(said("in combat"), "and says why"); W.fight = false
click(); eq(W.reloads, 1, "a press reloads"); ok(said("saving"), "and says so")

-- the reload: the file is written, and read again
local function dump(v, ind)
    if type(v) == "string" then return string.format("%q", v):gsub("\\\n", "\\n") elseif type(v) ~= "table" then return tostring(v) end
    local t = { "{\n" }
    for i, x in ipairs(v) do t[#t + 1] = dump(x) .. ", -- [" .. i .. "]\n" end
    for k, x in pairs(v) do if not (type(k) == "number" and k >= 1 and k <= #v) then t[#t + 1] = "[" .. (type(k) == "string" and string.format("%q", k) or k) .. "] = " .. dump(x) .. ",\n" end end
    return table.concat(t) .. "}"
end
local function reload() local text = "\nWowBabyDB = " .. dump(env.WowBabyDB) .. "\n"; local e = {}; setfenv(assert(loadstring(text)), e)(); saved = e.WowBabyDB; W.list = nil; return boot(), text end
ns = reload(); ok(said("saved") and said("1 scans"), "after the reload it says that it is saved"); ok(not env.WowBabyDB.saving, "once")

-- ---- the list of items ------------------------------------------------------------------------------------------------------------------------------------------------
fire("AUCTION_HOUSE_SHOW"); W.now = W.now + 300; W.house = house(3000); W.asked = 0; click(); pass(0.1); ok(said("allowed again in"), "too soon for everything: the list"); settle(ns)
s = env.WowBabyDB.scans[2]; eq(W.asked, 0, "it did not ask for everything"); eq(s.way, 2, "from the list")
want, got, n = truth(W.house), nil, 0; got, n = kept(s); m = 0
for k, e in pairs(want) do m = m + 1; ok(got[k] and got[k].low == e.low and got[k].units == e.units and got[k].mid == nil and got[k].lots == nil, "item " .. k .. " in the list") end
eq(n, m, "every page of it")
local two_text; click(); ns, two_text = reload()

-- ---- when it does not go well ---------------------------------------------------------------------------------------------------------------------------------------------
fire("AUCTION_HOUSE_SHOW"); W.now = W.now + 2000; W.silent = true; click(); settle(ns); ok(said("Reading the list of items instead"), "silence: the list instead"); eq(#env.WowBabyDB.scans, 3, "and it is kept"); eq(env.WowBabyDB.scans[3].way, 2, "as what it is")
ns = reload(); fire("AUCTION_HOUSE_SHOW"); W.now = W.now + 60; W.stuck = 2; click(); settle(ns); ok(said("stopped answering partway") and #env.WowBabyDB.scans == 3, "half a market is not kept"); W.stuck = nil
W.mute = true; click(); settle(ns); ok(said("did not answer") and #env.WowBabyDB.scans == 3, "nor nothing at all"); W.mute = nil
click(); pass(1); fire("AUCTION_HOUSE_CLOSED"); ok(said("closed before") and not ns.peek().busy and #env.WowBabyDB.scans == 3, "the window closed: nothing is kept"); pass(5); eq(#env.WowBabyDB.scans, 3, "later either")
W.house = {}; fire("AUCTION_HOUSE_SHOW"); click(); settle(ns); ok(said("nothing for sale"), "an empty house"); W.house = house(50)
click(); settle(ns); eq(#env.WowBabyDB.scans, 4, "and after all that it still works")
W.reloads = 0; fire("AUCTION_HOUSE_CLOSED"); env.SlashCmdList.WOWBABY(" SYNC "); eq(W.reloads, 1, "the command does what the button does")
out = {}; env.SlashCmdList.WOWBABY("hide"); ok(not button().shown and said("hidden"), "hidden"); ns = reload(); ok(not button().shown, "and stays so"); env.SlashCmdList.WOWBABY(""); ok(button().shown and said("Slash wowbaby sync"), "and back, with help")
button():SetPoint("CENTER", nil, "CENTER", 12, 34); button().scripts.OnDragStop(button()); ns = reload(); eq(button().point[4], 12, "it stays where it is put")
for i = 1, 40 do fire("AUCTION_HOUSE_SHOW"); W.now = W.now + 60; click(); settle(ns); if i < 40 then out = {} end ns = i < 40 and reload() or ns end
eq(#env.WowBabyDB.scans, 30, "it keeps the last thirty"); ok(said("old one is gone"), "and says when one goes"); eq(env.WowBabyDB.dropped, 14, "and how many")
W.no_api = true; ns = reload(); fire("AUCTION_HOUSE_SHOW"); click(); ok(said("no auction house"), "a game without one")

-- ---- for the outside: a WTF folder with the two scans, and what the database should then say --------------------------------------------------------------------------------
if leave then
    os.execute("mkdir -p '" .. leave .. "/WTF/Account/1#1/SavedVariables'")
    local f = assert(io.open(leave .. "/WTF/Account/1#1/SavedVariables/WowBaby.lua", "wb")); f:write(two_text); f:close()
    local e = {}; setfenv(assert(loadstring(two_text)), e)()
    f = assert(io.open(leave .. "/want.txt", "wb"))
    local points, low = 0, 0
    for _, x in ipairs(e.WowBabyDB.scans) do for _, g in pairs((kept(x))) do points = points + 2 + (g.mid and 1 or 0); low = low + g.low end end
    f:write(points, " ", string.format("%.0f", low), " ", (function() local c = 0; for _ in pairs(e.WowBabyDB.names) do c = c + 1 end return c end)(), "\n"); f:close()
end
print(("wowbaby: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
