-- tests/reflux_wow/kinfolk_test.lua -- Kinfolk (/kin), from the packaged client, under real Lua 5.1.
-- usage: lua5.1 kinfolk_test.lua <client dir (wow-package-collection.sh output)>
-- A made-up account whose characters three other add-ons know in part, two of them by first name only; then what the page says of each.
assert(_VERSION == "Lua 5.1", "must run under Lua 5.1, got " .. tostring(_VERSION))
local client = assert(arg[1])
local passed, failed = 0, 0
local function ok(c, what) if c then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. what) end end
local function eq(got, want, what) ok(got == want, what .. " (got " .. tostring(got) .. ", want " .. tostring(want) .. ")") end

local NOW = 1000000
local out, frames, env, ns, who
local function widget(kind, parent)
    local m = { RegisterEvent = function(s, e) s.events[e] = true end, SetScript = function(s, k, f) s.scripts[k] = f end, Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end, IsShown = function(s) return s.shown end,
        SetText = function(s, t) s.text = t end, SetTexture = function(s, t) s.texture = t end, SetSize = function(s, w, h) s.w, s.h = w, h end, SetScale = function(s, v) s.scale = v end,
        SetPoint = function(s, ...) s.point = { ... } end, SetTextColor = function(s, r, g, b) s.colour = { r, g, b } end }
    m.CreateFontString = function(s) return widget("text", s) end
    m.CreateTexture = function(s) return widget("texture", s) end
    return setmetatable({ kind = kind, parent = parent, events = {}, scripts = {}, shown = true }, { __index = function(_, k) return m[k] or (k:match("^%u") and function() end or nil) end })
end
local function fire(e, ...) for _, f in ipairs(frames) do if f.events[e] then f.scripts.OnEvent(f, e, ...) end end end
local function pass(secs) for _, f in ipairs(frames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f, secs) end end end
local function cmd(s) out = {}; env.SlashCmdList.KINFOLK(s); return table.concat(out, "\n") end
local function boot(saved, others)
    out, frames = {}, {}
    env = setmetatable({ print = function(s) out[#out + 1] = s end, UIParent = { GetWidth = function() return 1365 end, GetHeight = function() return 768 end }, SlashCmdList = {}, UISpecialFrames = {}, KinfolkDB = saved,
        GetLocale = function() return "frFR" end, time = function() return NOW end, UnitName = function() return who.first, who.last end, UnitClass = function() return "x", who.class end, UnitRace = function() return "x", who.race end,
        UnitLevel = function() return who.level end, UnitSex = function() return 2 end, GetZoneText = function() return who.zone end, GetMoney = function() return who.money end,
        RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 }, WARRIOR = { r = 0.78, g = 0.61, b = 0.43 }, PALADIN = { r = 0.96, g = 0.55, b = 0.73 } }, CLASS_ICON_TCOORDS = { MAGE = { 0.25, 0.5, 0, 0.25 }, WARRIOR = { 0, 0.25, 0, 0.25 } },
        GetItemInfoInstant = function(id) return id, "", "", "", 9000 + id end, GetItemInfo = function() return nil end, GetCoinTextureString = function(c) return c .. " copper" end }, { __index = _G })
    env._G = env
    for k, v in pairs(others or {}) do env[k] = v end
    local tip = widget("tooltip"); tip.lines = {}; tip.ClearLines = function(s) s.lines = {} end; tip.AddLine = function(s, x) s.lines[#s.lines + 1] = x end; env.GameTooltip = tip
    env.CreateFrame = function(_, name) local f = widget("frame"); frames[#frames + 1] = f; if name then env[name] = f end return f end
    for _, addon in ipairs({ "RefluxCore", "Kinfolk" }) do
        ns = {}
        for line in io.lines(client .. "/AddOns/" .. addon .. "/" .. addon .. ".toc") do
            line = line:gsub("\r$", "")
            if line ~= "" and not line:match("^#") then local f = assert(loadfile(client .. "/AddOns/" .. addon .. "/" .. line)); setfenv(f, env); f(addon, ns) end
        end
        for _, f in ipairs(frames) do if f.events.ADDON_LOADED then f.scripts.OnEvent(f, "ADDON_LOADED", addon) end end
    end
    fire("PLAYER_LOGIN"); pass(6)
end
local function cards() local o = {}; for _, c in ipairs(ns.peek().ui.cards) do if c.shown then o[#o + 1] = c end end return o end
local function names() local o = {}; for i, c in ipairs(cards()) do o[i] = c.name.text end return table.concat(o, " ") end
local function others()
    return {
        CharacterLedgerDB = { chars = { ["P-1"] = { name = "Ada Fenwick", class = "MAGE", level = 9, seen = NOW - 7200 }, ["P-2"] = { name = "Adda Fenwick", class = "MAGE", level = 9, seen = NOW - 90000 },
            ["P-3"] = { name = "Bo Fenwick", class = "PALADIN", level = 14, seen = NOW - 300 }, ["P-4"] = { name = "Bo Marsh", class = "WARRIOR", level = 3, seen = NOW - 400000 }, ["P-5"] = { name = "Una", class = "MAGE", level = 2, seen = 5 } } },
        CharacterBoardDB = { chars = { Ada = { class = "MAGE", race = "Scourge", level = 8, zone = "The Fen", played = 7200, gold = 0, t = NOW - 8000 }, ["Ada-Old Realm"] = { class = "MAGE", race = "Orc", level = 60, zone = "Nowhere", t = NOW },
            Adda = { class = "WARRIOR", race = "Orc", level = 30, zone = "Elsewhere", t = NOW }, Bo = { class = "PALADIN", race = "Human", level = 13, zone = "Not for sure", t = NOW } } },
        FafnirsBedDB = { names = { [41] = "Fen Staff" }, chars = { ["Ada Fenwick"] = { gold = 77, seen = NOW - 7200, slots = { [16] = 41, [1] = 40 }, loc = { bags = { [6948] = 1, [50] = 3, [51] = 20 } } },
            ["Ada-Old Realm"] = { gold = 9999, seen = NOW, loc = { bags = { [99] = 5 } } }, ["Cy Fenwick"] = { gold = 5, seen = NOW - 20, loc = { bags = {} } } } } }
end

-- ---- the rules ------------------------------------------------------------------------------------------------------------------------------------------
who = { first = "Dot", last = "Fenwick", class = "WARRIOR", race = "NightElf", level = 7, zone = "The Fen", money = 150 }
boot(nil, others())
local K = env.RefluxCore.modules["collection/kinfolk"]
local p = K.kinKnow_({}, { class = "MAGE", level = 5, zone = "A", seen = 100 }); K.kinKnow_(p, { level = 4, zone = "B", seen = 50 })
ok(p.zone == "A" and p.level == 5 and p.seen == 100, "older news changes nothing"); K.kinKnow_(p, { level = 4, zone = "C", seen = 200 }); ok(p.zone == "C" and p.level == 5 and p.class == "MAGE", "newer news does, but a level never goes down and silence is not news")
for n, cols in pairs({ [1] = 1, [2] = 2, [3] = 3, [4] = 2, [6] = 3, [7] = 4, [8] = 4, [13] = 5 }) do eq(K.kinCols(n), cols, n .. " cards to a page") end
local a = K.kinAgo(30); ok(a[2] == 0, "just now"); a = K.kinAgo(300); ok(a[1] == 5 and a[2] == 1, "minutes"); a = K.kinAgo(7200); ok(a[1] == 2 and a[2] == 2, "hours"); a = K.kinAgo(400000); ok(a[1] == 4 and a[2] == 3, "days")

-- ---- the page --------------------------------------------------------------------------------------------------------------------------------------------
eq(#out, 0, "it says nothing at login"); cmd("")
local u = ns.peek().ui
ok(u.frame.shown and u.title.text == "Fenwick  (5)", "/kin is your own family: " .. tostring(u.title.text))
eq(names(), "Bo Ada Adda Dot Cy", "the highest first, a class together, and somebody of no known level last")
local c = cards(); local bo, ada, adda, dot, cy = unpack(c)
ok(bo.level.text == "14" and bo.kind.text == "Paladin", "a first name that two characters share is not taken from the Board: " .. bo.kind.text)
ok(ada.kind.text == "Mage, Undead" and ada.zone.text == "The Fen  ·  2 h ago" and ada.level.text == "9" and ada.money.text == "77 copper", "the three sources together: " .. ada.kind.text .. " / " .. ada.zone.text)
ok(ada.icons[1].texture == 9041 and ada.icons[2].texture == 9051 and ada.counts[2].text == "20" and ada.icons[3].texture == 9050 and not ada.icons[4].shown, "what it holds, then what it has most of, and no hearthstone")
ok(ada.name.colour[1] == 0.25 and ada.strip and ada.icon.texture:find("CLASSES", 1, true), "in the class's colour, with its picture")
ok(adda.kind.text == "Mage" and adda.level.text == "9", "a Board record of another class is somebody else: " .. adda.kind.text)
ok(dot.kind.text == "Warrior, Night Elf" and dot.zone.text:find("you are playing this one", 1, true) and dot.money.text == "150 copper", "yourself, as you are now: " .. dot.zone.text)
ok(cy.level.text == "?" and cy.icon.texture:find("QuestionMark", 1, true), "what is not known is not made up")
ok(u.frame.w == 3 * 216 + 8 and u.frame.scale <= 1.3 and u.frame.scale * u.frame.w <= 1365, "it fits on the screen")
ada.scripts.OnEnter(ada); local t = table.concat(env.GameTooltip.lines, "\n"); ok(t:find("Ada Fenwick", 1, true) and t:find("2 hours played", 1, true) and t:find("Fen Staff", 1, true) and t:find("20  item 51", 1, true), "pointing at it tells the rest: " .. t)
eq(env.UISpecialFrames[1], "KinfolkFrame", "Escape closes it")
cmd(""); ok(not u.frame.shown, "/kin again closes it")

-- ---- the other families ----------------------------------------------------------------------------------------------------------------------------------
cmd("MARSH"); eq(names(), "Bo", "another family by name"); cmd("fenvick"); eq(u.title.text, "Fenwick  (5)", "nearly right is good enough"); cmd("wick"); eq(u.title.text, "Fenwick  (5)", "or a part of it")
ok(cmd("zzz"):find("Fenwick, Marsh", 1, true), "or it says which there are"); u.next.scripts.OnClick(); eq(u.title.text, "Marsh  (1)", "the arrow goes to the next"); eq(#cards(), 1, "with no card left over")
u.next.scripts.OnClick(); eq(u.title.text, "no last name  (1)", "then those without one"); u.next.scripts.OnClick(); eq(u.title.text, "Fenwick  (5)", "and round again"); u.prev.scripts.OnClick(); eq(u.title.text, "no last name  (1)", "and back")

-- ---- by itself, and later --------------------------------------------------------------------------------------------------------------------------------
local saved = env.KinfolkDB; who = { first = "Eve", last = "Fenwick", class = "MAGE", race = "Troll", level = 1, zone = "The Isle", money = 0 }
boot(saved); cmd(""); eq(names(), "Dot Eve", "without the other add-ons it knows whom it has seen"); c = cards(); ok(c[1].zone.text == "The Fen  ·  just now" and c[1].money.text == "150 copper" and c[1].kind.text == "Warrior, Night Elf", "and what it saw: " .. c[1].zone.text)
who.level = 2; fire("PLAYER_LEVEL_UP", 2); pass(2); who.zone = "The Fen"; fire("ZONE_CHANGED_NEW_AREA"); who.money = 30; fire("PLAYER_MONEY"); local e = env.KinfolkDB.chars["Eve Fenwick"]; ok(e.level == 2 and e.zone == "The Fen" and e.gold == 30, "it keeps up")
who = { first = "Solo", class = "MAGE", race = "Orc", level = 1, zone = "", money = 0 }; boot(env.KinfolkDB); cmd(""); eq(ns.peek().family, "Fenwick", "alone in your family, you get the one you looked at last")
boot(nil, { FafnirsBedDB = 7, CharacterLedgerDB = { chars = { x = 3, y = {} } }, CharacterBoardDB = { chars = { Solo = 9 } } }); cmd(""); ok(ns.peek().ui.frame.shown, "nonsense in another add-on's file does no harm")
ok(cmd("help"):find("/kin", 1, true), "help")

print(("kinfolk: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
