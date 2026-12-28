-- tests/reflux_wow/nidhogg_test.lua -- Nidhogg (/junk), from the packaged client, under real Lua 5.1.
-- usage: lua5.1 nidhogg_test.lua <client dir (wow-package-collection.sh output)>
-- Bags of made-up things and a client that destroys one thing a press, says so late, and sometimes not at all. Whatever goes that is not grey, or is a weapon, fails the test.
assert(_VERSION == "Lua 5.1", "must run under Lua 5.1, got " .. tostring(_VERSION))
local client = assert(arg[1])
local passed, failed = 0, 0
local function ok(c, what) if c then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. what) end end
local function eq(got, want, what) ok(got == want, what .. " (got " .. tostring(got) .. ", want " .. tostring(want) .. ")") end

-- id -> name, quality, class, price of one
local ITEMS = { [1] = { "Broken Boar Tusk", 0, 15, 14 }, [2] = { "Slimy Bone", 0, 15, 3 }, [3] = { "Bent Sword", 0, 2, 1 }, [4] = { "Light Leather", 1, 7, 15 }, [5] = { "Zombie Skin Boots", 2, 4, 200 },
    [6] = { "Grey Quest Skull", 0, 15, 0 }, [7] = { "Unknown Grey Thing", 0, nil, 5 }, [8] = { "Ragged Cloak", 0, 4, 9 }, [9] = { "Nothing Worth Mentioning", 0, 15, 0 }, [10] = { "Grey Clam", 0, 15, 2 }, [11] = { "Hearthstone", 1, 15, 0 } }
local W, out, frames, env, saved, ns
local function widget()
    local m = { RegisterEvent = function(s, e) s.events[e] = true end, SetScript = function(s, k, f) s.scripts[k] = f end, Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end, SetText = function(s, t) s.text = t end,
        SetPoint = function(s, a, _, b, x, y) s.point = { a, nil, b, x, y } end, GetPoint = function(s) return unpack(s.point, 1, 5) end }
    return setmetatable({ events = {}, scripts = {}, shown = true }, { __index = function(_, k) return m[k] or function() end end })
end
local function fire(e, ...) for _, f in ipairs(frames) do if f.events[e] then f.scripts.OnEvent(f, e, ...) end end end
local function pass(secs) for _ = 1, math.ceil(secs / 0.1) do
    W.now = W.now + 0.1
    for i = #W.soon, 1, -1 do if W.soon[i][1] <= W.now then table.remove(W.soon, i)[2]() end end
    for _, f in ipairs(frames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f, 0.1) end end end end
local function lose(bag, slot, how)
    local t = W.bags[bag][slot]
    local i = ITEMS[t.id]
    ok(i[2] == 0, how .. " something that is not grey: " .. i[1]); ok(i[3] ~= 2, how .. " a weapon: " .. i[1]); ok(not t.quest and not t.loot and i[3], how .. " what it should have left: " .. i[1])
    W.lost[#W.lost + 1] = i[1]
    t.locked = true
    W.soon[#W.soon + 1] = { W.now + W.lag, function() if W.bags[bag][slot] == t then W.bags[bag][slot] = nil end fire("BAG_UPDATE_DELAYED") end }
end
local function boot(contents)
    out, frames = {}, {}
    W = { bags = contents, now = 0, soon = {}, lost = {}, lag = 0.3, presses = 0, cursor = nil, mayDelete = 0 }
    env = setmetatable({ print = function(s) out[#out + 1] = s end, UIParent = {}, SlashCmdList = {}, NidhoggDB = saved, GetLocale = function() return "enUS" end, NUM_BAG_SLOTS = 4,
        C_Container = { GetContainerNumSlots = function(b) return b <= 1 and 16 or 0 end,
            GetContainerItemInfo = function(b, s) local t = W.bags[b] and W.bags[b][s]; if not t then return nil end local i = ITEMS[t.id]; return { itemID = t.id, quality = i[2], stackCount = t.n or 1, isLocked = t.locked, hasLoot = t.loot, itemName = i[1] } end,
            GetContainerItemQuestInfo = function(b, s) local t = W.bags[b] and W.bags[b][s]; return { isQuestItem = t and t.quest or false } end,
            PickupContainerItem = function(b, s) if W.swap then local x = W.swap; W.swap = nil; x() end local t = W.bags[b][s]; W.cursor = t and { b, s, t.id } or nil end,
            UseContainerItem = function(b, s) ok(W.vendor, "used a thing with no vendor there"); lose(b, s, "sold") end },
        C_Item = { GetItemInfoInstant = function(id) local i = ITEMS[id]; if i[3] == nil then return nil end return id, "", "", "", 0, i[3], 0 end, GetItemInfo = function(id) local i = ITEMS[id]; return i[1], nil, i[2], 1, 1, "", "", 1, "", 0, i[4] end },
        GetCursorInfo = function() if W.cursor then return "item", W.cursor[3] end if W.holding then return "spell", 1 end end, ClearCursor = function() W.cursor = nil end,
        DeleteCursorItem = function() if W.mayDelete < 1 then return end W.mayDelete = W.mayDelete - 1; local c = W.cursor; W.cursor = nil; lose(c[1], c[2], "destroyed") end }, { __index = _G })
    env._G = env
    env.CreateFrame = function(_, name) local f = widget(); frames[#frames + 1] = f; if name then env[name] = f end return f end
    for _, addon in ipairs({ "RefluxCore", "Nidhogg" }) do
        ns = {}
        for line in io.lines(client .. "/AddOns/" .. addon .. "/" .. addon .. ".toc") do if line ~= "" and not line:match("^#") then local f = assert(loadfile(client .. "/AddOns/" .. addon .. "/" .. line)); setfenv(f, env); f(addon, ns) end end
        for _, f in ipairs(frames) do if f.events.ADDON_LOADED then f.scripts.OnEvent(f, "ADDON_LOADED", addon) end end
    end
    fire("PLAYER_LOGIN"); pass(1)
end
local function press() W.mayDelete = 1; env.NidhoggButton.scripts.OnClick(env.NidhoggButton); W.mayDelete = 0 end
local function label() return env.NidhoggButton.text end
local function told(s) return table.concat(out, "\n"):find(s, 1, true) ~= nil end
local function mixed() return { [0] = { { id = 11 }, { id = 1, n = 3 }, { id = 3 }, { id = 4, n = 10 }, { id = 5 }, { id = 2, n = 2 }, { id = 6, quest = true }, { id = 7 } }, [1] = { [2] = { id = 8 }, [5] = { id = 9, n = 4 }, [6] = { id = 10, loot = true }, [9] = { id = 1, locked = true } } } end

boot(mixed()); eq(label(), "Drop junk: 4", "counts what may go: not the weapon, the quest thing, the clam, the unknown or the locked")
press(); eq(#W.lost, 1, "one press, one stack"); eq(W.lost[1], "Nothing Worth Mentioning", "the cheapest first"); eq(label(), "Drop junk: 3", "and counts down at once, before the server says so"); ok(not told("dropped"), "but says it is gone only when it is"); 
press(); press(); pass(0.5); ok(told("dropped Nothing Worth Mentioning"), "then it says so"); eq(table.concat(W.lost, ", "), "Nothing Worth Mentioning, Slimy Bone, Ragged Cloak", "quick presses take the next, not the same again")
pass(3); press(); eq(W.lost[4], "Broken Boar Tusk", "then the dearest"); pass(3); ok(told("No junk left"), "says when none are left")
 W.bags[1][9].locked = nil; pass(1); fire("BAG_UPDATE_DELAYED"); pass(1); press(); pass(1); eq(#W.lost, 5, "what was locked goes once it is free"); eq(label(), "No junk", "none left")
press(); eq(#W.lost, 5, "nothing more goes"); ok(told("no junk in your bags"), "and it says so")
eq(W.bags[0][3].id, 3, "the grey sword is still there"); eq(W.bags[0][4].id, 4, "and the leather"); eq(W.bags[0][5].id, 5, "and the boots")

boot(mixed()); W.swap = function() W.bags[1][5] = { id = 5 } end; press(); eq(#W.lost, 0, "the bags moved under it: puts it back"); ok(told("put it back"), "and says so"); eq(W.cursor, nil, "nothing left on the cursor")
boot(mixed()); W.mayDelete = 0; env.NidhoggButton.scripts.OnClick(env.NidhoggButton); eq(#W.lost, 0, "the client refuses: nothing goes"); ok(not told("dropped"), "and it does not say it went"); pass(3); eq(W.cursor, nil, "and it is put back"); ok(told("would not let me"), "and it says so"); eq(label(), "Drop junk: 4", "still counted")
boot(mixed()); W.holding = true; press(); eq(#W.lost, 0, "with something in hand it does nothing")

boot(mixed()); W.vendor = true; fire("MERCHANT_SHOW"); eq(label(), "Sell junk: 4", "at a vendor it sells"); press(); press(); pass(3)
table.sort(W.lost); eq(table.concat(W.lost, ", "), "Broken Boar Tusk, Ragged Cloak, Slimy Bone", "sells all that brings something, once each"); ok(told("sold 3 for 57 copper"), "and says for how much")
boot(mixed()); W.vendor = true; fire("MERCHANT_SHOW"); press(); pass(0.1); W.vendor = false; fire("MERCHANT_CLOSED"); pass(3); ok(#W.lost <= 1, "he closed his window: it stops")

boot(mixed()); out = {}; env.SlashCmdList.NIDHOGG(""); ok(told("4 stacks of junk, worth 57 copper"), "/junk says what there is"); ok(told("Grey weapons kept: 1"), "and what it keeps")
env.SlashCmdList.NIDHOGG("hide"); eq(env.NidhoggButton.shown, false, "hide"); saved = env.NidhoggDB; boot(mixed()); eq(env.NidhoggButton.shown, false, "still hidden after a reload"); env.SlashCmdList.NIDHOGG("show"); eq(env.NidhoggButton.shown, true, "show")
saved = nil
-- anything at all in the bags, pressed until it is quiet
local seed = 11 local function rnd(n) seed = (seed * 16807) % 2147483647; return seed % n end
for _ = 1, 200 do
    local c, want = { [0] = {}, {} }, 0
    for b = 0, 1 do for s = 1, 16 do if rnd(4) > 0 then
        local t = { id = rnd(11) + 1, n = rnd(20) + 1, quest = rnd(8) == 0, loot = rnd(8) == 0 }
        c[b][s] = t; local i = ITEMS[t.id]; if i[2] == 0 and i[3] and i[3] ~= 2 and not t.quest and not t.loot then want = want + 1 end
    end end end
    boot(c); W.lag = rnd(20) / 10
    for _ = 1, 40 do press(); pass(rnd(4) / 10) end
    pass(4); if #W.lost ~= want then ok(false, "random bags: " .. #W.lost .. " went, wanted " .. want) end
end
print(string.format("nidhogg_test: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
