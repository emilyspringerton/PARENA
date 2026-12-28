-- runtime/wow/nidhogg.lua -- Nidhogg: one button that drops junk. Which things are junk is PARENA (stdlib/collection/nidhogg.prn): grey, and not a weapon.
--
-- In the wild a press destroys one stack, the cheapest first. One, because the client allows one for each press of a key or a button (DeleteCursorItem). At a
-- vendor a press sells them all instead. What a vendor bought can be bought back; what was destroyed is gone. So before anything is destroyed what is on the
-- cursor is looked at once more, and it is put back unless it is the very thing that was meant.
--
-- /junk   the button, and what it would drop      /junk hide, show      A key can be set to it under Key Bindings, or a macro: /click NidhoggButton
--
-- Client calls: C_Container (GetContainerNumSlots, GetContainerItemInfo, GetContainerItemQuestInfo, PickupContainerItem, UseContainerItem), C_Item
-- (GetItemInfoInstant, GetItemInfo), GetCursorInfo, ClearCursor, DeleteCursorItem. Not seen running on Forever yet.

local ADDON, VAR = "@ADDON@", "@VAR@"
local _, ns = ...
local G = RefluxCore and RefluxCore.modules and RefluxCore.modules["collection/nidhogg"]
local function L(key)
    local c, loc = ns.catalogue, GetLocale and GetLocale() or "enUS"
    return c and ((c[loc] and c[loc][key]) or c.enUS[key]) or key
end
local function F(key, ...) return string.format(L(key), ...) end
local function say(key, ...) print(F(key, "Nidhogg", ...)) end
if not G then print(F("MISSING", ADDON)); return end

local db, button, selling = nil, nil, nil
local vendor, eaten = false, {}                    -- eaten: [bag * 100 + slot] = until when a slot just emptied is not looked at (the server has yet to say so)
local going, stale = {}, false                      -- going: destroyed, and not yet seen to be gone
local clock = 0

local function price_of(id)
    local f = C_Item and C_Item.GetItemInfo or GetItemInfo
    return f and (select(11, f(id))) or nil
end
local function class_of(id)
    local f = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    return f and (select(6, f(id))) or nil
end
local function thing(bag, slot)
    local C = C_Container
    local i = C.GetContainerItemInfo(bag, slot)
    if not i then return nil end
    local q = C.GetContainerItemQuestInfo and C.GetContainerItemQuestInfo(bag, slot)
    local quest = q and (q.isQuestItem or q.questID) and 1 or 0
    return { bag = bag, slot = slot, id = i.itemID, quality = i.quality, class = i.itemID and class_of(i.itemID), locked = i.isLocked and 1 or 0, quest = quest, loot = i.hasLoot and 1 or 0,
             price = i.itemID and price_of(i.itemID), count = i.stackCount or 1, name = i.itemName or (i.hyperlink and i.hyperlink:match("%[(.-)%]")) or "?" }
end
local function bags()
    local out = {}
    if not (C_Container and C_Container.GetContainerItemInfo and C_Container.GetContainerNumSlots) then return out end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            if (eaten[bag * 100 + slot] or 0) <= clock then out[#out + 1] = thing(bag, slot) end
        end
    end
    return out
end
local function coins(c)
    local g, s = math.floor(c / 10000), math.floor(c / 100) % 100
    local bits = {}
    if g > 0 then bits[#bits + 1] = F("GOLD", g) end
    if s > 0 then bits[#bits + 1] = F("SILVER", s) end
    if c % 100 > 0 or #bits == 0 then bits[#bits + 1] = F("COPPER", c % 100) end
    return table.concat(bits, " ")
end

local shown = nil
local function draw()
    if not button then return end
    local n = G.nidTally(bags())[1]
    local label = n == 0 and L("BUTTON_NONE") or F(vendor and "BUTTON_SELL" or "BUTTON_DROP", n)
    if label ~= shown then shown = label; button:SetText(label) end
end

local function drop()
    if GetCursorInfo and GetCursorInfo() then say("HANDS_FULL"); return end
    local all = bags()
    local i = G.nidNext(all)
    if i == 0 then say("NONE"); return end
    local t = all[i]
    C_Container.PickupContainerItem(t.bag, t.slot)
    local what, id = GetCursorInfo()
    if what ~= "item" or id ~= t.id or G.nidVerdict(t) ~= 1 then ClearCursor(); say("NOT_THAT", t.name); return end
    DeleteCursorItem()
    ClearCursor()                                    -- if the client refused, this puts it back
    eaten[t.bag * 100 + t.slot] = clock + 2
    going[#going + 1] = { t = t, till = clock + 2 }
end
-- it is gone when the slot is empty, not when the client was asked: said then, and said too when it is still there
local function look_after()
    for i = #going, 1, -1 do
        local g = going[i]
        local now = thing(g.t.bag, g.t.slot)
        if not now or now.id ~= g.t.id then
            table.remove(going, i)
            local left = G.nidTally(bags())[1]
            if left == 0 then say("DROPPED_LAST", g.t.name) else say("DROPPED", g.t.name, left) end
        elseif clock >= g.till then table.remove(going, i); say("REFUSED", g.t.name); stale = true end
    end
end

-- a vendor takes a few a second: one at a time, each looked at again before it goes, and only while his window is open (otherwise it would be used, not sold)
local function sell()
    if selling then return end
    local q = {}
    for _, t in ipairs(bags()) do if G.nidVerdict(t) == 1 and G.nidWorth(t) > 0 then q[#q + 1] = t end end
    if #q == 0 then say("NONE_SELL"); return end
    selling = { q = q, at = 1, next = clock, n = 0, copper = 0 }
end
local function sell_on()
    local s = selling
    if not vendor then selling = nil; if s.n > 0 then say("SOLD", s.n, coins(s.copper)) end draw(); return end
    if clock < s.next then return end
    local t = s.q[s.at]
    if not t then selling = nil; say("SOLD", s.n, coins(s.copper)); draw(); return end
    s.at, s.next = s.at + 1, clock + 0.2
    local now = thing(t.bag, t.slot)
    if now and now.id == t.id and G.nidVerdict(now) == 1 then
        C_Container.UseContainerItem(t.bag, t.slot)
        s.n, s.copper = s.n + 1, s.copper + G.nidWorth(now)
        eaten[t.bag * 100 + t.slot] = clock + 1.5
    end
end
local function press() if not db then return end if vendor then sell() else drop() end draw() end

local function tip(s)
    if not GameTooltip then return end
    local all = bags()
    local n, i = G.nidTally(all), G.nidNext(all)
    GameTooltip:SetOwner(s, "ANCHOR_LEFT"); GameTooltip:SetText(L("TIP_HEAD"))
    if i == 0 then GameTooltip:AddLine(L("BUTTON_NONE"), 1, 1, 1)
    else
        if not vendor then GameTooltip:AddLine(F("TIP_NEXT", all[i].name, all[i].count), 1, 1, 1) end
        GameTooltip:AddLine(F(vendor and "TIP_WORTH" or "TIP_LOSE", coins(n[2])), 1, 1, 1)
    end
    if n[3] > 0 then GameTooltip:AddLine(F("TIP_KEPT", n[3]), 1, 1, 1) end
    GameTooltip:AddLine(L("TIP_MOVE"), 0.7, 0.7, 0.7); GameTooltip:Show()
end
local function make_button()
    if button or not (CreateFrame and UIParent) then return end
    local b = CreateFrame("Button", ADDON .. "Button", UIParent, "UIPanelButtonTemplate")
    b:SetSize(150, 36)
    if db.at then b:SetPoint(db.at[1], UIParent, db.at[2], db.at[3], db.at[4]) else b:SetPoint("RIGHT", UIParent, "RIGHT", -30, 96) end
    if b.SetFrameStrata then b:SetFrameStrata("HIGH") end
    if b.SetClampedToScreen then b:SetClampedToScreen(true) end
    b:SetMovable(true); b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function(s) s:StartMoving() end)
    b:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); local p, _, q, x, y = s:GetPoint(1); if p then db.at = { p, q, x, y } end end)
    b:SetScript("OnClick", function(s) press(); if s.IsMouseOver and s:IsMouseOver() then tip(s) end end)
    b:SetScript("OnEnter", tip)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    if db.hidden then b:Hide() end
    button = b
    draw()
end

local on = {}
function on.ADDON_LOADED(name) if name == ADDON then _G[VAR] = type(_G[VAR]) == "table" and _G[VAR] or {}; db = _G[VAR] end end
function on.PLAYER_LOGIN() make_button() end
function on.MERCHANT_SHOW() vendor = true; draw() end
function on.MERCHANT_CLOSED() vendor = false; draw() end
function on.BAG_UPDATE_DELAYED() eaten = {}; stale = true end
function on.GET_ITEM_INFO_RECEIVED() stale = true end
local ev = CreateFrame("Frame")
for e in pairs(on) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, ...) if e == "ADDON_LOADED" or db then on[e](...) end end)
local acc = 0
ev:SetScript("OnUpdate", function(_, dt)
    clock = clock + (dt or 0); acc = acc + (dt or 0)
    if selling then sell_on() end
    if #going > 0 then look_after() end
    if acc >= 0.5 then acc = 0; if stale then stale = false; draw() end end
end)

SLASH_NIDHOGG1 = "/junk"
SlashCmdList["NIDHOGG"] = function(msg)
    if not db then return end
    msg = (msg or ""):match("^%s*(.-)%s*$"):lower()
    if msg == "hide" then db.hidden = true; if button then button:Hide() end say("HIDDEN"); return end
    if msg == "show" or msg == "" then
        db.hidden = nil; if button then button:Show() end
        local n = G.nidTally(bags())
        if n[1] == 0 then say("NONE") else say("STATUS", n[1], coins(n[2])) end
        if n[3] > 0 then print(F("TIP_KEPT", n[3])) end
        return
    end
    print(L("HELP"))
end
_G["BINDING_NAME_CLICK " .. ADDON .. "Button:LeftButton"] = L("BINDING")
ns.peek = function() return { button = button, selling = selling ~= nil } end      -- for tests
