-- tests/reflux_wow/client_test.lua -- the packaged Collection client, end to end, under real Lua 5.1.
-- usage: lua5.1 client_test.lua <client dir (wow-package-collection.sh output)> <workdir>
--
-- Loads AddOns/RefluxCore, CollectionJournal and FafnirsBed exactly as the client does -- each .toc's files in
-- order, each file given (addonName, addonTable) -- into a fresh stubbed WoW per login session, fires the
-- events a session sees, checks the inventory, the slash commands and the journal, then writes the
-- SavedVariables as the client would and runs the reader from the package's reader/ folder over them.
assert(_VERSION == "Lua 5.1", "must run under Lua 5.1, got " .. tostring(_VERSION))
local client, work = assert(arg[1]), assert(arg[2])

local passed, failed = 0, 0
local function eq(got, want, what)
    if got == want then passed = passed + 1
    else failed = failed + 1; print("FAIL: " .. what .. " (got " .. tostring(got) .. ", want " .. tostring(want) .. ")") end
end
local function has(s, sub, what) eq(type(s) == "string" and s:find(sub, 1, true) ~= nil, true, what .. " [" .. tostring(s) .. "]") end

local function toc_files(dir, name)
    local files, interface = {}, nil
    for line in io.lines(dir .. "/" .. name .. ".toc") do
        local iface = line:match("^## Interface: (%d+)")
        if iface then interface = iface end
        if line ~= "" and not line:match("^#") then files[#files + 1] = line end
    end
    return files, interface
end

-- One login session: a fresh global environment with the WoW API stubbed from `world`.
local function session(world, saved)
    local env = { print = function(...)
        local t = {}
        for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end
        world.out[#world.out + 1] = table.concat(t, " ")
    end }
    for _, k in ipairs({ "pairs", "ipairs", "type", "tostring", "tonumber", "select", "string", "table", "math",
                         "next", "error", "assert", "pcall", "unpack", "setmetatable", "getmetatable", "rawget", "rawset" }) do
        env[k] = _G[k]
    end
    env._G = env
    env.time = function() return world.now end
    env.UnitName = function(u) return world.name, world.surname end      -- WoW Forever: the surname is the second value
    if world.timers then env.C_Timer = { After = function(_, fn) world.timers[#world.timers + 1] = fn end } end
    env.GetRealmName = function() return world.realm end
    env.GetMoney = function() return world.money end
    env.NUM_BAG_SLOTS = world.no_bag_globals and nil or 4
    env.BANK_CONTAINER = -1
    env.NUM_BANKBAGSLOTS = 7
    env.ATTACHMENTS_MAX_RECEIVE = 16
    local function slots(bag) local b = world.bags[bag]; return b and #b or 0 end
    local function cell(bag, slot) local b = world.bags[bag]; return b and b[slot] end
    if world.api == "c_container" then
        env.C_Container = {
            GetContainerNumSlots = slots,
            GetContainerItemInfo = function(bag, slot)
                local c = cell(bag, slot)
                if not c or not c.id then return nil end
                return { itemID = c.id, stackCount = c.n, hyperlink = "|Hitem:" .. c.id .. "|h[" .. c.name .. "]|h" }
            end,
        }
    elseif world.api == "legacy" then
        env.GetContainerNumSlots = slots
        env.GetContainerItemInfo = function(bag, slot)
            local c = cell(bag, slot)
            if not c or not c.id then return nil end
            return "tex", c.n, false, 1, false, false, "|Hitem:" .. c.id .. "|h[" .. c.name .. "]|h", false, false, c.id
        end
    end
    -- equipped gear: slot range from the client's globals, items by id and by link
    env.INVSLOT_FIRST_EQUIPPED = 1
    env.INVSLOT_LAST_EQUIPPED = 19
    env.GetInventoryItemID = function(unit, slot) local g = world.gear and world.gear[slot]; return g and g.id end
    env.GetInventoryItemLink = function(unit, slot)
        local g = world.gear and world.gear[slot]
        return g and ("|Hitem:" .. g.id .. "|h[" .. g.name .. "]|h") or nil
    end
    env.GetInboxNumItems = function() return #world.mail end
    env.GetInboxItem = function(i, j) local m = world.mail[i] and world.mail[i][j]; if m then return m.name, m.id, "tex", m.n end end
    -- the send side of the mailbox (mail in flight)
    env.ATTACHMENTS_MAX_SEND = 12
    env.GetSendMailItem = function(i) local m = world.outbox and world.outbox[i]; if m then return m.name, m.id, "tex", m.n end end
    env.GetSendMailMoney = function() return world.outbox_money or 0 end
    env.SendMail = function() end
    env.hooksecurefunc = function(name, f)
        local orig = env[name]
        env[name] = function(...) local r = { orig(...) }; f(...); return unpack(r) end
    end
    if world.c_map then
        env.C_Map = {
            GetBestMapForUnit = function() return 1415 end,
            GetPlayerMapPosition = function() return { GetXY = function() return 0.25, 0.75 end } end,
        }
    end
    local frames = {}
    env.CreateFrame = function()
        local f = { events = {}, scripts = {} }
        function f:RegisterEvent(e) self.events[e] = true end
        function f:SetScript(k, fn) self.scripts[k] = fn end
        function f:GetScript(k) return self.scripts[k] end
        frames[#frames + 1] = f
        return f
    end
    env.SlashCmdList = {}
    for k, v in pairs(saved) do env[k] = v end          -- SavedVariables are set before the addon's files run

    local s = { env = env }
    function s.fire(event, ...)
        for _, f in ipairs(frames) do
            if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
        end
    end
    function s.tick(dt) for _, f in ipairs(frames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f, dt) end end end
    function s.slash(key, msg) world.out = {}; env.SlashCmdList[key](msg or ""); return table.concat(world.out, "\n") end
    function s.load(addon)
        local dir = client .. "/AddOns/" .. addon
        local files, iface = toc_files(dir, addon)
        local ns = {}
        for _, file in ipairs(files) do
            local chunk = assert(loadfile(dir .. "/" .. file))
            setfenv(chunk, env)
            chunk(addon, ns)
        end
        return iface
    end
    return s
end

local function item(id, name, n) return { id = id, name = name, n = n } end
local world = {
    out = {}, now = 1763000000, name = "Emily", realm = "Forever", money = 1234567, api = "c_container", c_map = true,
    bags = { [0] = { item(2770, "Copper Ore", 20), item(2770, "Copper Ore", 5), {}, item(6948, "Hearthstone", 1) },
             [1] = { item(2589, "Linen Cloth", 12) } },
    mail = {},
    gear = { [1] = item(4373, "Shadowskin Gloves", 1), [11] = item(5009, "Mindbender Loop", 1),
             [12] = item(5009, "Mindbender Loop", 1), [16] = item(2207, "Jambiya", 1) },
}
local saved = {}

-- session 1 -----------------------------------------------------------------------------------------------
local s = session(world, saved)
for _, a in ipairs({ "RefluxCore", "CollectionJournal", "FafnirsBed" }) do eq(s.load(a) ~= nil, true, a .. " .toc declares an interface") end
eq(type(s.env.RefluxCore.modules["reflux/reflux"]), "table", "RefluxCore registered its module")
eq(type(s.env.RefluxCore.modules["collection/inventory"]), "table", "Fafnir's Bed registered its module")
eq(type(s.env.RefluxCore.modules["collection/journal"]), "table", "the journal registered its module")
s.fire("ADDON_LOADED", "RefluxCore")
s.fire("ADDON_LOADED", "CollectionJournal")
s.fire("ADDON_LOADED", "FafnirsBed")
s.fire("PLAYER_LOGIN")
local inv = s.env.FafnirsBedDB
eq(inv.chars["Emily-Forever"].loc.bags[2770], 25, "two ore stacks counted as 25")
eq(inv.chars["Emily-Forever"].gold, 1234567, "gold read")
eq(inv.names[2770], "Copper Ore", "item names learned from links")

-- equipped gear: counted as a location, and the slot map kept
local emily = inv.chars["Emily-Forever"]
eq(emily.loc.equipped and emily.loc.equipped[5009], 2, "two of the same ring count as 2 equipped")
eq(emily.slots and emily.slots[16], 2207, "the main-hand slot holds the dagger")
eq(inv.names[2207], "Jambiya", "equipped item names learned from links")
local saved_gear = world.gear
world.gear = {}
s.fire("PLAYER_LOGIN")
eq(emily.slots[16], 2207, "an all-empty read at login is not trusted (gear not loaded yet)")
world.gear = { [1] = saved_gear[1], [11] = saved_gear[11], [12] = saved_gear[12] }
s.fire("PLAYER_EQUIPMENT_CHANGED", 16, true)
eq(emily.slots[16], nil, "taking off the dagger empties the slot")
eq(emily.loc.equipped[2207], nil, "and drops it from the equipped counts")
world.gear = {}

-- loot 10 ore, sell the linen, earn money
world.bags[0][3] = item(2770, "Copper Ore", 10)
world.bags[1][1] = {}
world.money = 1300000
world.now = world.now + 60
s.fire("BAG_UPDATE_DELAYED")
s.fire("PLAYER_MONEY")
eq(inv.chars["Emily-Forever"].loc.bags[2770], 35, "loot raises the count")
eq(inv.chars["Emily-Forever"].loc.bags[2589], nil, "a sold item leaves the bags")

-- open the bank: 40 ore and a bag of 3 more there
world.bags[-1] = { item(2770, "Copper Ore", 40) }
world.bags[5] = { item(2770, "Copper Ore", 3) }
s.fire("BANKFRAME_OPENED")
eq(inv.chars["Emily-Forever"].loc.bank[2770], 43, "bank and bank bags read while open")
s.fire("BANKFRAME_CLOSED")
world.bags[-1] = {}                                  -- unreadable once closed: must not be re-read as empty
s.fire("BAG_UPDATE_DELAYED")
eq(inv.chars["Emily-Forever"].loc.bank[2770], 43, "a closed bank keeps its last read")

-- mail: 2 attachments
world.mail = { { item(2589, "Linen Cloth", 20), item(2770, "Copper Ore", 2) } }
s.fire("MAIL_INBOX_UPDATE")
eq(inv.chars["Emily-Forever"].loc.mail[2589], 20, "mail attachments read")

-- mail in flight: a parcel to an alt is remembered once the client confirms it, and cleared when the alt reads it
world.outbox = { item(2589, "Linen Cloth", 5) }
world.outbox_money = 250
s.env.SendMail("astrid", "cloth", "")
eq(inv.post, nil, "nothing is in flight until the client confirms the send")
s.fire("MAIL_SEND_SUCCESS")
local parcel = inv.post and inv.post["Astrid-Forever"] and inv.post["Astrid-Forever"][1]
eq(parcel and parcel.items[2589], 5, "the parcel's items are in flight to Astrid-Forever (name capitalised, realm added)")
eq(parcel and parcel.copper, 250, "and its money")
eq(parcel and parcel.from, "Emily-Forever", "from the sender")
world.outbox = { item(2770, "Copper Ore", 3) }; world.outbox_money = 0
s.env.SendMail("Astrid-Forever", "", "")
s.fire("MAIL_FAILED")
eq(inv.post["Astrid-Forever"][2], nil, "a failed send is not remembered")
world.outbox = nil
s.env.SendMail("Astrid", "empty", "")
s.fire("MAIL_SEND_SUCCESS")
eq(inv.post["Astrid-Forever"][2], nil, "a letter with nothing attached is not a parcel")
local me = world.name
world.name = "Astrid"
s.fire("MAIL_INBOX_UPDATE")
eq(next(inv.post["Astrid-Forever"]), nil, "Astrid opening her mailbox clears what was in flight to her")
world.name = me
inv.chars["Astrid-Forever"] = nil   -- the rest of this test is about one character

local out = s.slash("FAFNIRSBED", "")
has(out, "net inventory -- 1 characters", "/fafnir shows the net totals")
has(out, "130g 0s 0c", "/fafnir shows account gold")
out = s.slash("FAFNIRSBED", "copper")
has(out, "Copper Ore -- net 80", "search by name: 35 bags + 43 bank + 2 mail")
has(out, "Emily-Forever 80", "who has it")
out = s.slash("FAFNIRSBED", "|Hitem:2589|h[Linen Cloth]|h")
has(out, "Linen Cloth -- net 20", "an item link works as the query")
out = s.slash("FAFNIRSBED", "mithril")
has(out, "nothing seen named like", "an unknown name says so")

-- the journal saw Fafnir's Bed's REFLUX events
s.tick(10)
local jdb = s.env.CollectionJournalDB
local types = {}
for seq = jdb.firstSeq, jdb.nextSeq - 1 do local t = jdb.rows[seq].type; types[t] = (types[t] or 0) + 1 end
eq((types[2010] or 0) > 0, true, "item deltas (2010) reached the journal through REFLUX")
eq((types[2011] or 0), 2, "two gold changes (2011): login, then the sale")
eq((types[2012] or 0) > 0, true, "location reads (2012) journalled")
eq(jdb.rows[jdb.firstSeq].zone, 1415, "journal rows carry the zone")
out = s.slash("COLLECTIONJOURNAL")
has(out, "rows held", "/cov reports the journal")
-- the real client tears the bags down before PLAYER_LOGOUT (0 slots); the snapshot must survive it
-- (the founder's first live account came back with every character's bags empty)
local kept_bags = world.bags
world.bags = {}
s.fire("BAG_UPDATE_DELAYED")
s.fire("PLAYER_LOGOUT")
world.bags = kept_bags
eq(s.env.FafnirsBedDB.chars["Emily-Forever"].loc.bags[2770], 35, "torn-down bags at logout do not wipe the snapshot")
saved.FafnirsBedDB = s.env.FafnirsBedDB             -- account-wide: carried to the next session
local journal_emily = s.env.CollectionJournalDB      -- per character: stays with Emily

-- session 2: an alt, on the OLDER container API, no C_Map ---------------------------------------------------
world.name, world.api, world.c_map, world.money = "Brokkr", "legacy", false, 50000
world.bags = { [0] = { item(2770, "Copper Ore", 7) } }
world.mail = {}
world.now = world.now + 3600
s = session(world, { FafnirsBedDB = saved.FafnirsBedDB })
for _, a in ipairs({ "RefluxCore", "CollectionJournal", "FafnirsBed" }) do s.load(a) end
s.fire("ADDON_LOADED", "CollectionJournal")
s.fire("ADDON_LOADED", "FafnirsBed")
s.fire("PLAYER_LOGIN")
out = s.slash("FAFNIRSBED", "2770")
has(out, "net 87", "net ore across both characters (80 + 7)")
has(out, "Brokkr-Forever 7", "the alt is listed")
has(out, "Emily-Forever 80", "and the main, from the saved table")
out = s.slash("FAFNIRSBED", "")
has(out, "2 characters", "two characters tracked")
has(out, "135g 0s 0c", "account gold sums both")
s.tick(10)
eq(s.env.CollectionJournalDB.rows[1].zone, nil, "no C_Map: zone is nil, not guessed")
s.fire("PLAYER_LOGOUT")
local journal_brokkr = s.env.CollectionJournalDB

-- session 3: a client with no container API at all says so instead of recording empty bags
world.api = "none"
s = session(world, { FafnirsBedDB = saved.FafnirsBedDB })
for _, a in ipairs({ "RefluxCore", "CollectionJournal", "FafnirsBed" }) do s.load(a) end
s.fire("ADDON_LOADED", "FafnirsBed")
s.fire("PLAYER_LOGIN")
out = s.slash("FAFNIRSBED", "")
has(out, "bags not read on this client", "a missing bag API is reported")
eq(saved.FafnirsBedDB.chars["Brokkr-Forever"].loc.bags[2770], 7, "and the last real read is kept")

-- full names: characters who share a first name are different characters ---------------------------------------
local function forever(first, surname, saved_db, ledger, ore)
    world.name, world.surname, world.realm, world.api = first, surname, "", "c_container"
    world.bags = { [0] = { item(2770, "Copper Ore", ore) } }
    world.money, world.now, world.mail, world.gear = ore, world.now + 100, {}, {}
    local f = session(world, { FafnirsBedDB = saved_db, CharacterLedgerDB = ledger })
    f.load("RefluxCore"); f.load("FafnirsBed")
    f.fire("ADDON_LOADED", "FafnirsBed")
    return f
end
local function keys(db) local t = {}; for k in pairs(db.chars) do t[#t + 1] = k end; table.sort(t); return table.concat(t, ", ") end
local function old(ore, seen) return { gold = ore, seen = seen, loc = { bags = { [2770] = ore }, mail = {} } } end

local db = {}
for i, surname in ipairs({ "Ost", "Vig", "Ask" }) do local f = forever("Ymir", surname, db, nil, i); f.fire("PLAYER_LOGIN"); db = f.env.FafnirsBedDB end
eq(keys(db), "Ymir Ask, Ymir Ost, Ymir Vig", "three characters called Ymir are three records")
eq(db.chars["Ymir Ost"].loc.bags[2770], 1, "and the first one's bags are still his")
s = forever("Ymir", "Ask", db, nil, 3); s.fire("PLAYER_LOGIN")
has(s.slash("FAFNIRSBED", "2770"), "net 6  (Ymir Ask 3, Ymir Ost 1, Ymir Vig 2)", "/fafnir names each of them")

-- a parcel to one of them, typed carelessly, is cleared when HE opens his mailbox, not when another Ymir does
world.outbox, world.outbox_money = { item(2589, "Linen Cloth", 5) }, 0
s.env.SendMail(" ymir  ost ", "", ""); s.fire("MAIL_SEND_SUCCESS"); world.outbox = nil
eq(db.post["Ymir Ost"] and db.post["Ymir Ost"][1].from, "Ymir Ask", "in flight to Ymir Ost, from Ymir Ask")
s.fire("MAIL_INBOX_UPDATE")
eq(next(db.post["Ymir Ost"]) ~= nil, true, "Ymir Ask opening his mailbox leaves it in flight")
s = forever("Ymir", "Ost", db, nil, 1); s.fire("PLAYER_LOGIN"); s.fire("MAIL_INBOX_UPDATE")
eq(next(db.post["Ymir Ost"]), nil, "Ymir Ost opening his clears it")

-- records from before full names, with Character Ledger there: each goes to the one of that name seen last
local ledger = { chars = { a = { name = "Ymir Ost", seen = 500 }, b = { name = "Ymir Vig", seen = 400 }, c = { name = "Tyr Handless", seen = 90 } } }
db = { chars = { Ymir = old(40, 501), Tyr = old(7, 91), Baldr = old(9, 80), ["Ymir-Old Realm"] = old(5, 10) }, names = {}, v = 1 }
s = forever("Ymir", "Vig", db, ledger, 3)
eq(keys(db), "Baldr, Tyr Handless, Ymir Ost, Ymir-Old Realm", "the shared record is Ymir Ost's, though Ymir Vig is the one logging in")
s.fire("PLAYER_LOGIN")
eq(keys(db), "Baldr, Tyr Handless, Ymir Ost, Ymir Vig, Ymir-Old Realm", "Ymir Vig gets a record of his own")
eq(db.chars["Ymir Ost"].loc.bags[2770], 40, "and Ymir Ost keeps what was his")
s = forever("Baldr", "Breidablik", db, ledger, 4); s.fire("PLAYER_LOGIN")
eq(keys(db), "Baldr Breidablik, Tyr Handless, Ymir Ost, Ymir Vig, Ymir-Old Realm", "one the ledger never saw is claimed at the next login")
eq(db.chars["Baldr Breidablik"].loc.bags[2770], 4, "and holds what he has now")

-- a character may have no surname: his record stays his when another of that first name logs in
db = {}
s = forever("Loki", nil, db, nil, 1); s.fire("PLAYER_LOGIN"); db = s.env.FafnirsBedDB
s = forever("Loki", "Laufey", db, { chars = { a = { name = "Loki Laufey", seen = 5 } } }, 2); s.fire("PLAYER_LOGIN")
eq(keys(db), "Loki, Loki Laufey", "Loki without a surname and Loki Laufey are two")

-- a surname that comes late must not leave a record under the first name
world.timers = {}
s = forever("Ymir", nil, {}, nil, 2); s.fire("PLAYER_LOGIN"); s.fire("BAG_UPDATE_DELAYED")
eq(keys(s.env.FafnirsBedDB), "", "nobody is recorded while the surname may still come")
world.surname = "Urd"; world.timers[1]()
eq(keys(s.env.FafnirsBedDB), "Ymir Urd", "then the full name is")
world.surname = nil; s.fire("BAG_UPDATE_DELAYED")
eq(keys(s.env.FafnirsBedDB), "Ymir Urd", "and it is kept for the session, should the client stop giving it")
world.timers = {}
s = forever("Loki", nil, {}, nil, 2); s.fire("PLAYER_LOGIN"); world.timers[1]()
eq(keys(s.env.FafnirsBedDB), "Loki", "with no surname after that, the first name is the name")
world.timers = nil

-- the record seen last wins if both names have one (an older copy of the add-on ran in between)
db = { chars = { Ymir = old(8, 900), ["Ymir Ost"] = old(3, 700), Dagr = old(8, 100), ["Dagr Delling"] = old(3, 700) }, names = {}, v = 1 }
db.chars["Ymir Ost"].full, db.chars["Dagr Delling"].full = 1, 1
s = forever("Embla", "Ash", db, { chars = { a = { name = "Ymir Ost", seen = 800 }, b = { name = "Dagr Delling", seen = 800 } } }, 1)
eq(keys(db) .. " " .. db.chars["Ymir Ost"].gold .. " " .. db.chars["Dagr Delling"].gold, "Dagr Delling, Ymir Ost 8 3", "the newer of the two stays")

-- with a realm the key is "First Last-Realm", and only this realm's records move
world.name, world.surname, world.realm = "Ymir", "Ost", "Forever"
s = session(world, { FafnirsBedDB = { chars = { ["Ymir-Forever"] = old(8, 90), ["Ymir-Elsewhere"] = old(3, 95) }, names = {}, v = 1 },
                     CharacterLedgerDB = { chars = { a = { name = "Ymir Ost", seen = 90 } } } })
s.load("RefluxCore"); s.load("FafnirsBed"); s.fire("ADDON_LOADED", "FafnirsBed"); s.fire("PLAYER_LOGIN")
eq(keys(s.env.FafnirsBedDB), "Ymir Ost-Forever, Ymir-Elsewhere", "another realm's record is left alone")
world.surname = nil

-- the reader, from the package, over the files the client would have written -------------------------------
local function ser(v, ind)
    local t = type(v)
    if t == "string" then return string.format("%q", v) end
    if t == "number" then return v == math.floor(v) and string.format("%d", v) or string.format("%.17g", v) end
    if t == "boolean" then return tostring(v) end
    if t ~= "table" then return "nil" end
    local out = { "{\n" }
    for k, x in pairs(v) do
        local key = type(k) == "number" and ("[" .. k .. "]") or ("[" .. string.format("%q", k) .. "]")
        out[#out + 1] = string.rep("\t", ind + 1) .. key .. " = " .. ser(x, ind + 1) .. ",\n"
    end
    out[#out + 1] = string.rep("\t", ind) .. "}"
    return table.concat(out)
end
local function write_sv(path, var, db) local f = assert(io.open(path, "wb")); f:write(var .. " = " .. ser(db, 0) .. "\n"); f:close() end
write_sv(work .. "/emily.lua", "CollectionJournalDB", journal_emily)
write_sv(work .. "/brokkr.lua", "CollectionJournalDB", journal_brokkr)
local R = dofile(client .. "/reader/journal_reader.lua")
local I = dofile(client .. "/reader/ids.lua")
local events = work .. "/events.ndjson"
os.remove(events)
local r1 = assert(R.read_file({ sv_path = work .. "/emily.lua", var = "CollectionJournalDB", events_path = events, classify = I.collectionAddonOf }))
local r2 = assert(R.read_file({ sv_path = work .. "/brokkr.lua", var = "CollectionJournalDB", events_path = events, classify = I.collectionAddonOf }))
eq(r1.appended > 0 and r2.appended > 0, true, "both characters' journals become events")
-- Since the tips API (stdlib/collection/tips.prn) each character's journal also holds one "tips published" row (3060,
-- Fafnir's Bed publishing its tips): RefluxCore's own type, outside the Collection's 2000-2999 block by design
-- (BOARD.md extra ranges), so the reader leaves it as plain "reflux" rather than guessing an addon.
local n, src, tips = 0, 0, 0
for line in io.lines(events) do
    n = n + 1
    if line:find('"source":"collection/addon-2"', 1, true) then src = src + 1
    elseif line:find('"type":"reflux.3060"', 1, true) and line:find('"source":"reflux"', 1, true) then tips = tips + 1 end
end
eq(n, r1.appended + r2.appended, "one line per journal row")
eq(tips, 2, "each character's journal has one tips-published row (3060), left unattributed")
eq(src, n - tips, "every other event is attributed to addon 2 (Fafnir's Bed)")

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
