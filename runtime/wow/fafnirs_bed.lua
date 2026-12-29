-- runtime/wow/fafnirs_bed.lua -- Fafnir's Bed's host glue (spec addon 2, Unified Inventory).
--
-- The inventory model is PARENA (stdlib/collection/inventory.prn, RefluxCore.modules["collection/inventory"]).
-- This file reads the client into plain {[itemID] = count} tables, hands them over on the events that mean
-- "this location may have changed", and gives the searchable view as a slash command.
--
-- Which client calls, and how far each is trusted (docs/COLLECTION_OF_VALUE_STEP1_AND_DISPUTES.md section 1):
--   CreateFrame/RegisterEvent/SetScript, SlashCmdList, UnitName, GetRealmName, GetMoney, time, print -- every client
--   Bags: C_Container.GetContainerNumSlots/GetContainerItemInfo (retail 10.0+) OR the older globals
--     GetContainerNumSlots/GetContainerItemInfo. Feature-tested on every read; whichever exists is used.
--   Bag/bank ids: NUM_BAG_SLOTS, NUM_REAGENTBAG_SLOTS, BANK_CONTAINER, NUM_BANKBAGSLOTS, REAGENTBANK_CONTAINER --
--     read from the client's own globals, never hard-coded. A location whose globals are missing is not read
--     (and /fafnir says so) rather than read with guessed ids.
--   Equipped: GetInventoryItemID/GetInventoryItemLink over INVSLOT_FIRST_EQUIPPED..INVSLOT_LAST_EQUIPPED.
--   Mail: GetInboxNumItems/GetInboxItem, ATTACHMENTS_MAX_RECEIVE -- only while the mailbox is open.
--   Full names: UnitName("player") gives the surname as its SECOND value on WoW Forever (seen there: 45 of the founder's
--     characters, through Character Ledger). A client without surnames gives nil, and the first name is the name.
-- None of the bag/bank/mail forms above is confirmed on WoW Forever yet; that is what the in-game probe and
-- the first real run settle.

local ADDON = "@ADDON@"
local VAR = "@VAR@"

local I = RefluxCore and RefluxCore.modules and RefluxCore.modules["collection/inventory"]
if not I then
    print("|cffff5555" .. ADDON .. ": RefluxCore's collection/inventory module is missing; inventory disabled.|r")
    return
end

local db = nil
local unreadable = {}          -- location -> why it could not be read on this client

local function realm_part()
    local realm = GetRealmName and GetRealmName()
    return realm and realm ~= "" and ("-" .. realm) or ""
end

-- The key everything is kept under: the FULL name. Characters who share a first name are different characters (the
-- founder has five who share one; under the first name alone four of them were missing). A surname that is only late must
-- not file this character under the first name, so without one nobody is named until `settled` (a few seconds in),
-- and once seen it is kept: a session is one character.
local full_name, settled = nil, false
local function character()
    local first, surname = nil, nil
    if UnitName then first, surname = UnitName("player") end
    if not first or first == "" then return nil end
    if surname and surname ~= "" then full_name = first .. " " .. surname end
    if not full_name and not settled then return nil end
    return (full_name or first) .. realm_part(), first .. realm_part()
end

-- Records from before full names. Character Ledger, if it is installed, knows every full name and when it was last
-- seen, so each record goes to whoever wrote it last; one nobody knows goes to the next of that first name to log in.
local function adopt_old_records()
    local known = {}
    local ledger = type(CharacterLedgerDB) == "table" and CharacterLedgerDB.chars
    for _, c in pairs(type(ledger) == "table" and ledger or {}) do
        if type(c) == "table" and type(c.name) == "string" and type(c.seen) == "number" then
            known[c.name] = math.max(known[c.name] or 0, c.seen)
        end
    end
    I.invAdopt(db, known, realm_part())
end

local function num_slots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    if GetContainerNumSlots then return GetContainerNumSlots(bag) or 0 end
    return nil
end

local function slot_item(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if info then return info.itemID, info.stackCount, info.hyperlink end
        return nil
    end
    if GetContainerItemInfo then
        local _, count, _, _, _, _, link, _, _, id = GetContainerItemInfo(bag, slot)
        return id, count, link
    end
    return nil
end

local function name_of(link)
    return type(link) == "string" and link:match("%[(.-)%]") or nil
end

-- Read the given bag ids into one {[itemID] = count}; nil when the client has no bag API at all.
local function read_bags(ids)
    local snap = {}
    for _, bag in ipairs(ids) do
        local n = num_slots(bag)
        if n == nil then return nil end
        -- The backpack is never 0 slots: 0 means the client has not loaded the bags yet (early login) or has
        -- already torn them down (logout). Saving that would wipe the real snapshot -- the founder's first
        -- live account came back with every character empty -- so it is "not ready", not "empty".
        if bag == 0 and n == 0 then return nil, "not ready" end
        for slot = 1, n do
            local id, count, link = slot_item(bag, slot)
            if id and count then
                snap[id] = (snap[id] or 0) + count
                I.invRememberName(db, id, name_of(link))
            end
        end
    end
    return snap
end

local function bag_ids()
    if type(NUM_BAG_SLOTS) ~= "number" then return nil end
    local ids = {}
    for b = 0, NUM_BAG_SLOTS do ids[#ids + 1] = b end
    if type(NUM_REAGENTBAG_SLOTS) == "number" then
        for b = NUM_BAG_SLOTS + 1, NUM_BAG_SLOTS + NUM_REAGENTBAG_SLOTS do ids[#ids + 1] = b end
    end
    return ids
end

local function bank_ids()
    if type(BANK_CONTAINER) ~= "number" or type(NUM_BAG_SLOTS) ~= "number" or type(NUM_BANKBAGSLOTS) ~= "number" then
        return nil
    end
    local first = NUM_BAG_SLOTS + (type(NUM_REAGENTBAG_SLOTS) == "number" and NUM_REAGENTBAG_SLOTS or 0) + 1
    local ids = { BANK_CONTAINER }
    for b = first, first + NUM_BANKBAGSLOTS - 1 do ids[#ids + 1] = b end
    if type(REAGENTBANK_CONTAINER) == "number" then ids[#ids + 1] = REAGENTBANK_CONTAINER end
    return ids
end

local function apply(loc, snap)
    local who = character()
    if not (db and who) then return end
    if not snap then return end
    unreadable[loc] = nil
    I.invApplySnapshot(db, who, loc, snap, time())
end

local function scan_bags()
    local ids = bag_ids()
    if not ids then unreadable.bags = "NUM_BAG_SLOTS is missing"; return end
    local snap, why = read_bags(ids)
    if why == "not ready" then return end
    if not snap then unreadable.bags = "no container API (C_Container or GetContainerItemInfo)"; return end
    apply("bags", snap)
end

local function scan_bank()
    local ids = bank_ids()
    if not ids then unreadable.bank = "BANK_CONTAINER / NUM_BANKBAGSLOTS are missing"; return end
    local snap, why = read_bags(ids)
    if why == "not ready" then return end
    if not snap then unreadable.bank = "no container API"; return end
    apply("bank", snap)
end

local function scan_mail()
    if not (GetInboxNumItems and GetInboxItem) then unreadable.mail = "no inbox API"; return end
    local per = type(ATTACHMENTS_MAX_RECEIVE) == "number" and ATTACHMENTS_MAX_RECEIVE or nil
    if not per then unreadable.mail = "ATTACHMENTS_MAX_RECEIVE is missing"; return end
    local snap = {}
    for i = 1, (GetInboxNumItems() or 0) do
        for j = 1, per do
            local name, id, _, count = GetInboxItem(i, j)
            if id and count then
                snap[id] = (snap[id] or 0) + count
                I.invRememberName(db, id, name)
            end
        end
    end
    apply("mail", snap)
    local who = character()
    if db and who then I.invPostArrived(db, who) end
end

-- Mail in flight. SendMail only queues a send, so the parcel is read when SendMail is called and remembered
-- only when the client confirms it (MAIL_SEND_SUCCESS); MAIL_FAILED drops it. Every call is feature-tested:
-- none of the send API is confirmed on WoW Forever yet, and without it nothing is recorded.
local parcel = nil

local function recipient_key(to)
    to = (to or ""):match("^%s*(.-)%s*$")
    if to == "" then return nil end
    local name, realm = to:match("^([^-]+)(%-.+)$")
    name = (name or to):gsub("%s+", " "):gsub("^%l", string.upper):gsub(" %l", string.upper)   -- names are capitalised
    return name .. (realm or realm_part())
end

local function read_parcel(to)
    local per = type(ATTACHMENTS_MAX_SEND) == "number" and ATTACHMENTS_MAX_SEND or nil
    if not (per and GetSendMailItem) then unreadable.post = "ATTACHMENTS_MAX_SEND / GetSendMailItem are missing"; return nil end
    local items, any = {}, false
    for i = 1, per do
        local name, id, _, count = GetSendMailItem(i)
        if type(id) ~= "number" and name and GetSendMailItemLink then
            local link = GetSendMailItemLink(i)
            id = link and tonumber(link:match("item:(%d+)"))
        end
        if type(id) == "number" and count and count > 0 then
            items[id] = (items[id] or 0) + count
            any = true
            if name then I.invRememberName(db, id, name) end
        end
    end
    local copper = GetSendMailMoney and GetSendMailMoney() or 0
    if not any and copper <= 0 then return nil end
    return { to = recipient_key(to), items = items, copper = copper }
end

if hooksecurefunc and SendMail then
    hooksecurefunc("SendMail", function(to) parcel = read_parcel(to) end)
end

-- What the character wears. Slot range from the client's own INVSLOT_FIRST_EQUIPPED / INVSLOT_LAST_EQUIPPED
-- (never hard-coded); the item from GetInventoryItemID, else parsed out of GetInventoryItemLink. Counts go in as
-- the "equipped" location, the slot map as chars[who].slots. Right after login the client can report every slot
-- empty before it has loaded the gear, so an all-empty read only counts when `trust_empty` (an equipment change).
local function scan_equipped(trust_empty)
    local first, last = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED
    if type(first) ~= "number" or type(last) ~= "number" then
        unreadable.equipped = "INVSLOT_FIRST_EQUIPPED / INVSLOT_LAST_EQUIPPED are missing"; return
    end
    if not (GetInventoryItemID or GetInventoryItemLink) then
        unreadable.equipped = "no GetInventoryItemID / GetInventoryItemLink"; return
    end
    local snap, slots, any = {}, {}, false
    for slot = first, last do
        local id = GetInventoryItemID and GetInventoryItemID("player", slot)
        local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
        if type(id) ~= "number" and type(link) == "string" then id = tonumber(link:match("item:(%d+)")) end
        if type(id) == "number" then
            snap[id] = (snap[id] or 0) + 1
            slots[slot] = id
            any = true
            I.invRememberName(db, id, name_of(link))
        end
    end
    if not any and not trust_empty then return end
    local who = character()
    apply("equipped", snap)
    if db and who then I.invSetSlots(db, who, slots, time()) end
end

local function scan_gold()
    local who = character()
    if db and who and GetMoney then I.invSetGold(db, who, GetMoney(), time()) end
end

local function login_scan()
    local who, first = character()
    if db and who then I.invRename(db, first, who) end
    scan_bags(); scan_gold(); scan_equipped(false)
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("BAG_UPDATE_DELAYED")
frame:RegisterEvent("PLAYER_MONEY")
frame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
frame:RegisterEvent("BANKFRAME_OPENED")
frame:RegisterEvent("BANKFRAME_CLOSED")          -- the bank is only readable while it is open
frame:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
frame:RegisterEvent("MAIL_INBOX_UPDATE")
frame:RegisterEvent("MAIL_SEND_SUCCESS")
frame:RegisterEvent("MAIL_FAILED")
frame:RegisterEvent("PLAYER_LOGOUT")
local bank_open = false
frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON then
            _G[VAR] = I.invInit(_G[VAR] or {})
            db = _G[VAR]
            adopt_old_records()          -- here, before Character Ledger marks today's character as the last one seen
        end
    elseif event == "PLAYER_LOGIN" then
        local later = C_Timer and C_Timer.After
        settled = not later
        login_scan()
        -- the bags are often not loaded at login yet; look again once the world is up
        if later then later(3, function() settled = true; login_scan() end) end
    elseif event == "BAG_UPDATE_DELAYED" then
        scan_bags(); if bank_open then scan_bank() end
    elseif event == "PLAYER_MONEY" then
        scan_gold()
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        scan_equipped(true)
    elseif event == "BANKFRAME_OPENED" then
        bank_open = true; scan_bank()
    elseif event == "BANKFRAME_CLOSED" then
        bank_open = false
    elseif event == "PLAYERBANKSLOTS_CHANGED" then
        if bank_open then scan_bank() end
    elseif event == "MAIL_INBOX_UPDATE" then
        scan_mail()
    elseif event == "MAIL_SEND_SUCCESS" then
        local who = character()
        if parcel and parcel.to and db and who then
            I.invPost(db, who, parcel.to, parcel.items, parcel.copper, time())
        end
        parcel = nil
    elseif event == "MAIL_FAILED" then
        parcel = nil
    end
    -- No scan at PLAYER_LOGOUT: by then the client reports empty bags and 0 gold, and the last
    -- BAG_UPDATE_DELAYED / PLAYER_MONEY scan is already current.
end)

local function money(copper)
    copper = copper or 0
    return string.format("%dg %ds %dc", math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

local function report_item(id)
    local who = I.invWho(db, id)
    local parts = {}
    for name, n in pairs(who) do parts[#parts + 1] = name .. " " .. n end
    table.sort(parts)
    print(string.format("%s: %s -- net %d  (%s)", ADDON, db.names[id] or ("item " .. id), I.invNet(db, id),
        #parts > 0 and table.concat(parts, ", ") or "nobody"))
end

SLASH_FAFNIRSBED1 = "/fafnir"
SLASH_FAFNIRSBED2 = "/hoard"
SlashCmdList["FAFNIRSBED"] = function(msg)
    if not db then print(ADDON .. ": not loaded yet."); return end
    msg = (msg or ""):match("^%s*(.-)%s*$")
    if msg == "" then
        scan_bags(); scan_gold(); scan_equipped(false)
        local t = I.invTotals(db)
        print(string.format("%s: net inventory -- %d characters, %d distinct items, %d items, %s across the account.",
            ADDON, t[1], t[2], t[3], money(t[4])))
        for loc, why in pairs(unreadable) do print(string.format("  %s not read on this client: %s", loc, why)) end
        print("  /fafnir <name or item id> -- who has it, and the net count")
        return
    end
    local id = tonumber(msg) or tonumber((msg:match("item:(%d+)")))
    if id then report_item(id); return end
    local hits = I.invFind(db, msg)
    if #hits == 0 then print(ADDON .. ": nothing seen named like '" .. msg .. "'."); return end
    for k = 1, math.min(#hits, 10) do report_item(hits[k]) end
    if #hits > 10 then print(string.format("  ...and %d more", #hits - 10)) end
end

FafnirsBed = { scan_bags = scan_bags, scan_equipped = scan_equipped, scan_bank = scan_bank, scan_mail = scan_mail, scan_gold = scan_gold }
