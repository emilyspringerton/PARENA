-- tests/reflux_wow/macrosync_test.lua -- MacroSync in the packaged client, under real Lua 5.1, against a stubbed
-- macro list and spellbook. usage: lua5.1 macrosync_test.lua <client dir>
assert(_VERSION == "Lua 5.1", "must run under Lua 5.1")
local client = assert(arg[1])

local passed, failed = 0, 0
local function eq(got, want, what)
    if got == want then passed = passed + 1
    else failed = failed + 1; print("FAIL: " .. what .. " (got " .. tostring(got) .. ", want " .. tostring(want) .. ")") end
end
local function has(s, sub, what) eq(type(s) == "string" and s:find(sub, 1, true) ~= nil, true, what .. " [" .. tostring(s) .. "]") end

local function toc_files(dir, name)
    local files = {}
    for line in io.lines(dir .. "/" .. name .. ".toc") do
        if line ~= "" and not line:match("^#") then files[#files + 1] = line end
    end
    return files
end

-- the world: a macro list (account macros first, then character macros, like the client) and a spellbook
local function world(class, spells)
    local w = { out = {}, class = class, known = {}, combat = false, char = {}, account = {}, max = 18, cut = 255,
                saved = {}, now = 1763000000 }
    for _, s in ipairs(spells) do w.known[s] = true end
    return w
end

local function session(w)
    local env = { print = function(...)
        local t = {}
        for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end
        w.out[#w.out + 1] = table.concat(t, " ")
    end }
    for _, k in ipairs({ "pairs", "ipairs", "type", "tostring", "tonumber", "select", "string", "table", "math",
                         "next", "error", "assert", "pcall", "unpack", "setmetatable", "getmetatable" }) do env[k] = _G[k] end
    env._G = env
    env.time = function() return w.now end
    env.GetLocale = function() return "enUS" end
    env.UnitName = function() return "Emily" end
    env.GetRealmName = function() return "Forever" end
    env.UnitClass = function() return w.class:sub(1, 1) .. w.class:sub(2):lower(), w.class end
    env.InCombatLockdown = function() return w.combat end
    env.MAX_CHARACTER_MACROS = not w.unnamed_limit and w.max or nil
    env.C_Spell = { GetSpellInfo = function(name) if w.known[name] or w.all then return { name = name } end end }
    local function all() local t = {}; for _, m in ipairs(w.account) do t[#t + 1] = m end; for _, m in ipairs(w.char) do t[#t + 1] = m end; return t end
    env.GetNumMacros = function() return #w.account, #w.char end
    env.GetMacroIndexByName = function(name) for i, m in ipairs(all()) do if m.name == name then return i end end return 0 end
    env.GetMacroBody = function(i) local m = all()[i]; return m and m.body end
    env.CreateMacro = function(name, icon, body, per)
        assert(per, "MacroSync makes character macros")
        assert(#w.char < w.max, "CreateMacro past the slot limit")
        w.char[#w.char + 1] = { name = name, icon = icon, body = body:sub(1, w.cut) }
        return #w.account + #w.char
    end
    env.EditMacro = function(i, name, icon, body) local m = all()[i]; m.name, m.icon, m.body = name, icon, body:sub(1, w.cut); return i end
    env.DeleteMacro = function(i)
        if i <= #w.account then table.remove(w.account, i) else table.remove(w.char, i - #w.account) end
    end
    local frames = {}
    env.CreateFrame = function()
        local f = { events = {}, scripts = {} }
        function f:RegisterEvent(e) self.events[e] = true end
        function f:SetScript(k, fn) self.scripts[k] = fn end
        frames[#frames + 1] = f
        return f
    end
    env.SlashCmdList = {}
    for k, v in pairs(w.saved) do env[k] = v end
    local s = { env = env }
    function s.load(addon)
        local dir = client .. "/AddOns/" .. addon
        local ns = {}
        for _, file in ipairs(toc_files(dir, addon)) do
            local chunk = assert(loadfile(dir .. "/" .. file)); setfenv(chunk, env); chunk(addon, ns)
        end
    end
    function s.fire(event, ...) for _, f in ipairs(frames) do if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end end end
    function s.tick(dt) for _, f in ipairs(frames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f, dt) end end end
    function s.ascend(msg) w.out = {}; env.SlashCmdList.MACROSYNC(msg or ""); return table.concat(w.out, "\n") end
    for _, a in ipairs({ "RefluxCore", "CollectionJournal", "MacroSync" }) do s.load(a) end
    for _, a in ipairs({ "RefluxCore", "CollectionJournal", "MacroSync" }) do s.fire("ADDON_LOADED", a) end
    return s
end

local function names(list) local t = {}; for _, m in ipairs(list) do t[#t + 1] = m.name end; return table.concat(t, ",") end
local function find(list, name) for _, m in ipairs(list) do if m.name == name then return m end end end

-- ===== a level-1 paladin: every macro there is a spell for, of the levelling and the healer set ==============
local w = world("PALADIN", { "Holy Light", "Seal of Righteousness", "Devotion Aura", "Judgement" })
w.account = { { name = "MyMount", body = "/cast Swift Brown Steed" } }
w.char = { { name = "PalStun", body = "/say my own stun macro" } }
local s = session(w)
local out = s.ascend("preview")
has(out, "would write 6 and remove none", "preview counts what /ascend would do")
eq(#w.char, 1, "and changes nothing")
out = s.ascend()
eq(names(w.char), "PalStun,PalJudge,PalSeal,PalHeal,PalBigHeal,PalAura,PalSelf", "what a level 1 paladin can use, beside the player's own macro")
eq(find(w.char, "PalJudge").body, "#showtooltip\n/startattack\n/cast Judgement", "the known spelling is chosen")
eq(find(w.char, "PalHeal").body:find("Holy Light", 1, true) ~= nil, true, "Flash of Light unknown, Holy Light known: Holy Light")
eq(find(w.char, "PalSeal").body, "#showtooltip\n/cast [mod:shift] Seal of the Crusader; Seal of Righteousness",
   "one choice unlearned, the other known: both resolve")
eq(find(w.char, "PalStun").body, "/say my own stun macro", "the player's own macro is untouched")
eq(names(w.account), "MyMount", "account macros are untouched")
has(out, "6 written; you have 7 now. None was removed", "summary line")
has(out, "come with their spells (type /ascend again once you have learned them): PalBubble, ", "the ones without a spell are listed")
has(out, "part of it waits for a spell: PalSeal (Seal of the Crusader)", "and a part that waits, by macro and spell")
local lines = 0
for _, l in ipairs(w.out) do if l:find("|cff8c6b27", 1, true) then lines = lines + 1 end end
eq(lines >= 6, true, "the ascend and the not-learned haiku print, three lines each")
eq(s.env.MacroSyncDB.managed.PalJudge, 1, "MacroSync remembers what it manages")
eq(s.env.MacroSyncDB.managed.PalStun, nil, "but not the player's own")
eq(s.env.MacroSyncDB.managed.PalLoH, nil, "nor one it has not made yet")

-- ===== later: spells learned -- their macros come and the choices upgrade; a macro in no set any more is kept =
w.saved.MacroSyncDB = s.env.MacroSyncDB
for _, sp in ipairs({ "Hammer of Justice", "Seal of the Crusader", "Retribution Aura", "Flash of Light", "Lay on Hands" }) do w.known[sp] = true end
w.char[#w.char + 1] = { name = "PalOldOne", body = "/cast Old Spell" }
w.saved.MacroSyncDB.managed.PalOldOne = 1          -- a macro an older set had
s = session(w)
out = s.ascend()
eq(find(w.char, "PalLoH").body, "#showtooltip\n/cast [@mouseover,help,nodead][help,nodead][@player] Lay on Hands", "a spell learned brings its macro")
eq(find(w.char, "PalOldOne").body, "/cast Old Spell", "a managed macro in no set any more stays as it is")
has(out, "kept (older, not in the set any more): PalOldOne", "and is named")
eq(find(w.char, "PalHeal").body:find("Flash of Light", 1, true) ~= nil, true, "PalHeal upgraded to Flash of Light")
eq(find(w.char, "PalStun").body, "/say my own stun macro", "a name collision leaves the player's macro alone")
has(out, "left alone (your own macro has the name): PalStun", "and says so")
local before = names(w.char)
out = s.ascend()
has(out, ": 0 written;", "a second /ascend has nothing to do")
eq(names(w.char), before, "and changes nothing")
-- ===== a retail-named client chooses the other spelling ==================================================
local r = world("PALADIN", { "Judgment", "Holy Light" })
s = session(r)
s.ascend()
eq(find(r.char, "PalJudge").body, "#showtooltip\n/startattack\n/cast Judgment", "the retail spelling was chosen")

-- ===== combat, full slots, a short body limit, another class ===========================================
local c = world("PALADIN", { "Judgement", "Holy Light" })
c.combat = true
s = session(c)
out = s.ascend()
eq(#c.char, 0, "nothing changes in combat")
eq(out:find("no macro may change in war", 1, true) ~= nil or out:find("will not move in fights", 1, true) ~= nil, true, "and a combat haiku says so")

local f = world("PALADIN", { "Judgement", "Holy Light", "Devotion Aura" })
f.all = true
for i = 1, 17 do f.char[i] = { name = "Mine" .. i, body = "/wave" } end
s = session(f)
out = s.ascend()
eq(#f.char, 18, "only the one free slot is used")
has(out, "no slot free for: ", "the rest are reported, never forced")

local t = world("PALADIN", { "Judgement" })
t.cut = 20
s = session(t)
out = s.ascend()
has(out, "the client shortened: PalJudge", "a body the client cut is caught by reading it back")

local k = world("MONK", { "Jab" })
s = session(k)
out = s.ascend()
has(out, "the Flame holds no words for you", "a class with no set yet is told so")
eq(#k.char, 0, "and nothing is written")

-- ===== a level-1 priest ===============================================================================
local pr = world("PRIEST", { "Smite", "Lesser Heal", "Power Word: Fortitude", "Shoot" })
s = session(pr)
out = s.ascend()
for _, n in ipairs({ "PriSmite", "PriHeal", "PriBigHeal", "PriFort", "PriWand", "PriSelf" }) do eq(find(pr.char, n) ~= nil, true, "a level-1 priest has " .. n) end
for _, n in ipairs({ "PriShield", "PriSWP", "PriFlay", "PriRez" }) do eq(find(pr.char, n), nil, "and not yet " .. n) end
eq(find(pr.char, "PriHeal").body:find("Lesser Heal", 1, true) ~= nil, true, "the quick heal falls back to Lesser Heal")
eq(find(pr.char, "PriBigHeal").body:find("Lesser Heal", 1, true) ~= nil, true, "so does the big heal, until a bigger one is known")
eq(find(pr.char, "PriWand").body, "#showtooltip\n/cast !Shoot", "the wand keeps its no-toggle !")
local had = #pr.char
pr.known["Greater Heal"], pr.known["Power Word: Shield"] = true, true
pr.saved.MacroSyncDB = s.env.MacroSyncDB
s = session(pr)
s.ascend()
eq(find(pr.char, "PriBigHeal").body:find("Greater Heal", 1, true) ~= nil, true, "learning Greater Heal upgrades the big heal")
eq(find(pr.char, "PriShield").body:find("Power Word: Shield", 1, true) ~= nil, true, "and Shield brings its macro")
eq(#pr.char, had + 1, "and nothing is duplicated")

-- ===== mage, shaman, druid ...: what a fresh character gets, and choices pick the best known; with every spell, every macro ======
for _, case in ipairs({
    { "MAGE", { "Fireball", "Frost Armor" }, "MagArmor", "Frost Armor", 16 },
    { "SHAMAN", { "Lightning Bolt", "Rockbiter Weapon", "Healing Wave" }, "ShaWeapon", "Rockbiter Weapon", 25 },
    { "DRUID", { "Wrath", "Healing Touch", "Mark of the Wild" }, "DruMark", "Mark of the Wild", 28 },
    { "WARRIOR", { "Heroic Strike", "Battle Stance", "Battle Shout", "Charge" }, "WarStrike", "Heroic Strike", 16 },
    { "ROGUE", { "Sinister Strike", "Stealth", "Eviscerate" }, "RogSinister", "Sinister Strike", 16 },
    { "WARLOCK", { "Shadow Bolt", "Demon Skin", "Summon Imp" }, "LokArmor", "Demon Skin", 16 },
    { "HUNTER", { "Auto Shot", "Raptor Strike", "Aspect of the Monkey", "Track Beasts" }, "HunAspect", "Aspect of the Monkey", 16 },
}) do
    local cw = world(case[1], case[2])
    s = session(cw)
    out = s.ascend()
    eq(find(cw.char, case[3]).body:find(case[4], 1, true) ~= nil, true, case[1] .. ": " .. case[3] .. " uses the known " .. case[4])
    eq(#cw.char < 14, true, case[1] .. ": a fresh character gets few macros, " .. #cw.char)
    for _, m in ipairs(cw.char) do eq(m.body:find("/castsequence", 1, true), nil, case[1] .. ": no rotation before its spells: " .. m.name) end
    local aw = world(case[1], {})
    aw.all, aw.max = true, 40
    s = session(aw)
    s.ascend()
    eq(#aw.char, case[5], case[1] .. ": with every spell, every macro of both sets")
    local named = true
    for _, m in ipairs(aw.char) do if #m.name > 16 then named = false end end
    eq(named, true, case[1] .. ": every name fits the macro frame's 16 characters")
end
local dr = world("DRUID", {})
s = session(dr)
s.ascend("healer")
eq(find(dr.char, "DruCaster").body, "/cancelform", "a macro with no spell choice is written as is")

do  -- the founder's shaman: level 14, Searing Totem not learned yet
    local sw = world("SHAMAN", { "Lightning Bolt", "Earth Shock", "Flame Shock", "Healing Wave", "Rockbiter Weapon", "Flametongue Weapon", "Stoneskin Totem",
                                 "Earthbind Totem", "Lightning Shield", "Purge", "Ancestral Spirit" })
    s = session(sw)
    out = s.ascend()
    eq(names(sw.char), "ShaBolt,ShaShock,ShaKick,ShaPurge,ShaHeal,ShaWeapon,ShaShield,ShaEarth,ShaRotShock,ShaRotShield,ShaRotLong,ShaQuickHeal,ShaSelf,ShaRez,ShaEarthTotem",
       "a level 14 shaman: all she can use, with the rotations and the heals, by one /ascend")
    eq(out:find("no slot free", 1, true), nil, "and they fit")
end
-- ===== a caster's level 1 macro: swing and cast at the mouse's enemy, else the target, else a friend's target; first in the set
local HIT = "#showtooltip\n/cleartarget [dead]\n/startattack [@mouseover,harm,nodead][]\n"
local CHAIN = "[@mouseover,harm,nodead][harm,nodead][@targettarget,harm,nodead][] "
for _, case in ipairs({ { "DRUID", "DruWrath", "Wrath", true }, { "PRIEST", "PriSmite", "Smite", true }, { "MAGE", "MagFireball", "Fireball" },
                        { "SHAMAN", "ShaBolt", "Lightning Bolt", true }, { "WARLOCK", "LokBolt", "Shadow Bolt" } }) do
    local cw = world(case[1], { case[3] })
    s = session(cw); s.ascend()
    eq(cw.char[1].name, case[2], case[1] .. ": the level 1 macro gets the first slot")
    local body = cw.char[1].body
    eq(body:sub(1, #HIT), HIT, case[2] .. ": starts attacking what the mouse is on, else the target")
    has(body, CHAIN .. case[3], case[2] .. ": and casts " .. case[3] .. " at the same one")
    if case[4] then
        s.ascend("healer")
        eq(find(cw.char, case[2]).body, HIT .. "/cast " .. CHAIN .. case[3], case[2] .. ": the healer set's does too")
    end
end

do  -- the shaman's shock is treated like the bolt, in both sets
    local sw = world("SHAMAN", { "Lightning Bolt", "Earth Shock" })
    s = session(sw); s.ascend()
    local body = find(sw.char, "ShaShock").body
    eq(body:sub(1, #HIT), HIT, "ShaShock: starts attacking")
    has(body, "[@mouseover,harm,nodead][harm,nodead][@targettarget,harm,nodead][]Earth Shock", "ShaShock: mouse, target, a friend's target")
    eq(#body <= 255, true, "ShaShock: fits")
    s.ascend("healer")
    eq(find(sw.char, "ShaShock").body, HIT .. "/cast " .. CHAIN .. "Earth Shock", "ShaShock: the healer set's does too")
end

do  -- the shaman's three rotations: the auto attack first, then the spells in their order
    local sw = world("SHAMAN", { "Lightning Bolt", "Earth Shock", "Lightning Shield" })
    s = session(sw); s.ascend()
    local SEQ = "/castsequence " .. CHAIN .. "reset=target/combat "
    for _, c in ipairs({ { "ShaRotShock", "Lightning Bolt, Earth Shock, Lightning Bolt, Lightning Bolt" },
                         { "ShaRotShield", "Lightning Bolt, Lightning Shield, Earth Shock, Lightning Bolt, Lightning Bolt" } }) do
        eq(find(sw.char, c[1]).body, HIT .. SEQ .. c[2], c[1] .. ": auto attack, then the rotation")
    end
    local long = find(sw.char, "ShaRotLong").body
    eq(long, "#showtooltip\n/cleartarget [dead]\n/startattack [@mouseover,harm][]\n/castsequence [@mouseover,harm,nodead][harm][@targettarget,harm][]reset=target/combat "
        .. "Lightning Bolt,Lightning Bolt,Lightning Shield,Lightning Bolt,Earth Shock,Lightning Bolt,Lightning Bolt", "ShaRotLong: auto attack, then the seven")
    eq(#long, 255, "ShaRotLong: just fits")
end

do  -- /ascend add: what is there stays as it is, also what a sync would bring up to date
    local sw = world("SHAMAN", { "Lightning Bolt", "Earth Shock", "Lightning Shield" })
    sw.char = { { name = "ShaBolt", body = "old bolt" }, { name = "ShaChain", body = "old chain" }, { name = "Mine", body = "/wave" }, { name = "ShaKick", body = "my own kick" } }
    sw.saved.MacroSyncDB = { managed = { ShaBolt = 1, ShaChain = 1 }, ascends = 1, role = 0, v = 1 }
    s = session(sw)
    local function old() return find(sw.char, "ShaBolt").body .. "," .. find(sw.char, "ShaChain").body .. "," .. find(sw.char, "Mine").body .. "," .. find(sw.char, "ShaKick").body end
    local was = old()
    out = s.ascend("add rot preview")
    has(out, "would add 3: ShaRotShock, ShaRotShield, ShaRotLong", "add preview says what it would add")
    eq(#sw.char, 4, "and adds nothing")
    out = s.ascend("add ROT")
    eq(names(sw.char), "ShaBolt,ShaChain,Mine,ShaKick,ShaRotShock,ShaRotShield,ShaRotLong", "add with a word adds only the macros with it in their name")
    eq(old(), was, "and leaves every other macro as it was")
    has(out, "added 3: ShaRotShock, ShaRotShield, ShaRotLong. 0 you already had", "and says so")
    eq(s.env.MacroSyncDB.managed.ShaRotShock, 1, "an added macro is managed like the others")
    out = s.ascend("add rot")
    has(out, "added 0. 3 you already had", "adding again does nothing")
    eq(#sw.char, 7, "and makes no second copy")
    out = s.ascend("add")
    eq(names(sw.char), "ShaBolt,ShaChain,Mine,ShaKick,ShaRotShock,ShaRotShield,ShaRotLong,ShaShock,ShaShield", "add without a word adds the rest that is usable")
    eq(old(), was, "and still leaves the others as they were")
    has(out, "left alone (your own macro has the name): ShaKick", "a name of the player's own is reported")
    out = s.ascend("add %w")
    has(out, "Nothing changed", "a word no macro has is told, and is not a pattern")
    sw.combat = true; sw.char[9] = nil; s.ascend("add"); eq(#sw.char, 8, "nothing is added in combat"); sw.combat = false
    s.ascend()
    eq(find(sw.char, "ShaChain").body, "old chain", "a plain /ascend keeps a macro the set no longer has")
    eq(find(sw.char, "ShaBolt").body ~= "old bolt", true, "and brings the set's own up to date")
    s.ascend("healer")
    eq(find(sw.char, "ShaChain").body, "old chain", "a change of role keeps it too")
    eq(find(sw.char, "Mine").body, "/wave", "and the player's own")
    eq(find(sw.char, "ShaRotShock") ~= nil, true, "and the levelling macros")
    sw.known["Lightning Shield"] = nil
    out = s.ascend("add"); has(out, "come with their spells", "add tells what waits")    local hw = world("PRIEST", { "Smite" })
    s = session(hw); s.ascend("healer"); s.ascend("add")
    eq(s.env.MacroSyncDB.role, 1, "add keeps the role")
end

-- a friendly spell with a mouseover goes on to the friendly target and then to yourself, on every modifier (raising the dead aside)
for _, class in ipairs({ "PRIEST", "MAGE", "SHAMAN", "DRUID", "WARLOCK" }) do
    for role = 0, 1 do
        for _, m in ipairs(s.env.RefluxCore.modules["collection/macros"].macroSetFor(class, role)) do
            for line in (m[2] .. "\n"):gmatch("/cast ([^\n]*)") do
                for part in (line .. ";"):gmatch("([^;]*);") do
                    if part:find("@mouseover,help", 1, true) and not part:find("help,dead", 1, true) then
                        eq(part:find("%[[^%]]*@mouseover,help.-%]%[[^@%]]*help[^@%]]*%]%[[^%]]*@player%]") ~= nil, true, m[1] .. ": mouse, target, yourself in " .. part)
                    end
                end
            end
        end
    end
end

-- ===== warrior, rogue, hunter: the class-specific conditionals survive resolution ==========================
local wa = world("WARRIOR", { "Bloodthirst", "Heroic Strike", "Charge", "Battle Stance" })
s = session(wa); s.ascend()
eq(find(wa.char, "WarStrike").body, "#showtooltip\n/startattack\n/cast Bloodthirst", "a fury warrior's strike is Bloodthirst, not Heroic Strike")
eq(find(wa.char, "WarCharge").body, "#showtooltip\n/startattack\n/cast [stance:3] Intercept; Charge", "Charge, Intercept in Berserker stance")
local ro = world("ROGUE", { "Sinister Strike", "Stealth" })
s = session(ro); s.ascend()
eq(find(ro.char, "RogStealth").body, "#showtooltip\n/cast [nostealth] Stealth", "Stealth never toggles you out")
eq(find(ro.char, "RogOpener").body, "#showtooltip\n/cast [stealth,mod:shift] Ambush; [stealth] Cheap Shot; Sinister Strike", "the stealth openers")
local hu = world("HUNTER", { "Auto Shot", "Call Pet" })
s = session(hu); s.ascend()
eq(find(hu.char, "HunAuto").body, "#showtooltip\n/cast !Auto Shot", "Auto Shot keeps its no-toggle !")
eq(find(hu.char, "HunPet").body, "#showtooltip\n/cast [@pet,dead] Revive Pet; [nopet] Call Pet; Mend Pet", "one pet button: revive, call, mend")
eq(find(hu.char, "HunPetAttack").body, "/petattack [@mouseover,harm,nodead][]", "pet attack has no spell choice")

-- ===== every class's set is built in, and fits the client ==================================================
local SETS = s.env.RefluxCore.modules["collection/macros"]
local classes = SETS.macroClasses()
eq(table.concat(classes, ","), "PALADIN,PRIEST,MAGE,SHAMAN,DRUID,WARRIOR,ROGUE,HUNTER,WARLOCK", "nine classes have a set")
for _, class in ipairs(classes) do
    local set, names_ok, tag_ok, len_ok, uniq = SETS.macroSet(class), true, true, true, {}
    local tag = set[1] and set[1][1]:sub(1, 3)
    for _, m in ipairs(set) do
        if #m[1] > 16 or uniq[m[1]] then names_ok = false end
        uniq[m[1]] = true
        if m[1]:sub(1, 3) ~= tag then tag_ok = false end
        -- the longest body this template can resolve to: every choice its longest alternative
        local longest = m[2]:gsub("{([^}]*)}", function(alts)
            local best = ""
            for alt in alts:gmatch("[^|]+") do if #alt > #best then best = alt end end
            return best
        end)
        if #longest > 255 then len_ok = false end
    end
    eq(#set, ({ SHAMAN = 15, DRUID = 20 })[class] or 16, class .. ": the set has every macro it should")
    eq(names_ok, true, class .. ": names unique and at most 16 characters")
    eq(tag_ok, true, class .. ": every name carries the class tag " .. tostring(tag))
    eq(len_ok, true, class .. ": every body fits 255 characters")
end

-- ===== the healer set: /ascend healer makes its version count where both sets have a name; nothing goes away ====
local hp = world("PRIEST", {})
hp.all, hp.max = true, 40
hp.char = { { name = "MyWave", body = "/wave" } }
s = session(hp); s.ascend()
local both = names(hp.char)
eq(find(hp.char, "PriSWP") ~= nil and find(hp.char, "PriSelf") ~= nil, true, "a plain /ascend loads the levelling and the healer macros")
local usual = find(hp.char, "PriRenew").body
out = s.ascend("healer preview")
eq(names(hp.char), both, "healer preview changes nothing")
s.ascend("preview")
has(table.concat(hp.out, "\n"), "would write 0 and remove none", "and does not switch the role either")
out = s.ascend("healer")
eq(names(hp.char), both, "/ascend healer removes nothing and adds nothing: they were all there")
eq(find(hp.char, "MyWave").body, "/wave", "and the player's own is untouched")
eq(find(hp.char, "PriHeal").body, "#showtooltip\n/cast [@mouseover,help,nodead][help,nodead][@player] Flash Heal", "mouseover, friendly target, yourself")
eq(find(hp.char, "PriSelf").body, "#showtooltip\n/cast [@player] Flash Heal", "the self heal ignores the mouse")
eq(find(hp.char, "PriRez").body, "#showtooltip\n/cast [@mouseover,help,dead][help,dead] Resurrection", "the resurrection wants a dead friend")
hp.saved.MacroSyncDB = s.env.MacroSyncDB
s = session(hp)
out = s.ascend()
has(out, ": 0 written;", "a plain /ascend next session keeps the healer's versions")
s.ascend("leveling")
eq(names(hp.char), both, "/ascend leveling goes back, with nothing lost")
eq(find(hp.char, "PriRenew").body, usual, "to the usual versions")
hp.combat = true; s.ascend("healer"); hp.combat = false
eq(s.env.MacroSyncDB.role, 0, "a switch refused in combat is not remembered")
local hw = world("WARRIOR", { "Heroic Strike" })
s = session(hw); s.ascend()
local wn = names(hw.char)
out = s.ascend("healer")
has(out, "Nothing changed", "a warrior is told there is no healer set")
eq(names(hw.char), wn, "and keeps every macro")eq(s.env.MacroSyncDB.role, 0, "and the levelling role")
out = s.ascend("nonsense")
has(out, "/ascend healer", "an unknown word prints the help")
local HS = s.env.RefluxCore.modules["collection/macros"]
for _, case in ipairs({ { "PRIEST", "Pri" }, { "PALADIN", "Pal" }, { "SHAMAN", "Sha" }, { "DRUID", "Dru" } }) do
    local set, uniq, good, mouse = HS.macroHealSet(case[1]), {}, true, 0
    for _, m in ipairs(set) do
        local longest = m[2]:gsub("{([^}]*)}", function(alts) local best = ""; for a in alts:gmatch("[^|]+") do if #a > #best then best = a end end; return best end)
        if uniq[m[1]] or #m[1] > 16 or m[1]:sub(1, 3) ~= case[2] or #longest > 255 then good = false end
        uniq[m[1]] = true
        if m[2]:find("[@mouseover,help", 1, true) then mouse = mouse + 1 end
    end
    eq(#set, 16, case[1] .. " healer: sixteen macros")
    eq(good, true, case[1] .. " healer: names unique, tagged, short enough; bodies fit")
    eq(mouse >= 7, true, case[1] .. " healer: at least seven work on a friend under the mouse")
end

-- ===== a client that names no slot limit (WoW Forever has no MAX_CHARACTER_MACROS): it is asked, not guessed ====
local nl = world("DRUID", { "Wrath" })
nl.unnamed_limit, nl.all = true, true
s = session(nl)
out = s.ascend()
eq(#nl.char, 18, "macros are written until the client refuses")
has(out, "no slot free for: DruGrowl, DruFaerie", "and the refused ones are reported")
eq(s.env.MacroSyncDB.managed.DruGrowl, nil, "and not remembered as written")

-- ===== REFLUX: ascends reach the journal ================================================================
local j = world("PALADIN", { "Judgement" })
s = session(j)
s.ascend()
s.tick(10)
local jdb = s.env.CollectionJournalDB
local seen = 0
for seq = jdb.firstSeq, jdb.nextSeq - 1 do if jdb.rows[seq].type == 3000 then seen = seen + 1 end end
eq(seen, 1, "one 3000 ascended row in the journal")

-- ===== every haiku is 5-7-5, by Bragi's Verse's own syllable counter ===================================
local benv = { string = string, table = table, math = math, next = next, tostring = tostring, tonumber = tonumber,
               type = type, pairs = pairs, ipairs = ipairs, RefluxCore = { modules = {} } }
local chunk = assert(loadfile(client .. "/AddOns/BragisVerse/bragi_rules.lua")); setfenv(chunk, benv); chunk()
local B = benv.RefluxCore.modules["collection/bragi"]
local ns = {}; assert(loadfile(client .. "/AddOns/MacroSync/locale.lua"))("MacroSync", ns)
local count = 0
for key, text in pairs(ns.catalogue.enUS) do
    if key:match("^H_") then
        local c = {}
        for line in (text .. "/"):gmatch("%s*([^/]-)%s*/") do c[#c + 1] = B.bragiSyllables(line) end
        eq(table.concat(c, "-"), "5-7-5", key .. " is a haiku")
        count = count + 1
    end
end
eq(count, 12, "twelve haiku")

print(string.format("macrosync: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
