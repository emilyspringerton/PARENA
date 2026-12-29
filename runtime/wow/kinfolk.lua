-- runtime/wow/kinfolk.lua -- Kinfolk, everybody on the account with one last name, a card each, to see which one is which: host glue. What to believe and who
-- stands where is PARENA (stdlib/collection/kinfolk.prn).
--
-- /kin   the family of whoever you are playing (again: close)     /kin <last name>   another family; near enough is good enough     the arrows: all of them
--
-- A card: the class, in its colour; the name; level, class and race; where it was last and when; its money; what it holds and carries most of. Pointing at it
-- shows the rest. It writes down whoever you play, and reads (never writes) what three other add-ons already know, so nobody has to be logged in again:
--   CharacterLedgerDB   name, class, level        by GUID, with the whole name
--   FafnirsBedDB        money, clothes, bags      by the whole name (its older records, "Name-Realm", have no last name and are left alone)
--   CharacterBoardDB    race, zone, time played   by first name only: used where one character alone has that name and the class agrees
--
-- WoW Forever gives the last name as UnitName's second value. Every client call is looked for before use.

local ADDON, VAR = "@ADDON@", "@VAR@"
local _, ns = ...
local K = RefluxCore and RefluxCore.modules and RefluxCore.modules["collection/kinfolk"]
local function L(key)
    local c, loc = ns.catalogue, GetLocale and GetLocale() or "enUS"
    return c and ((c[loc] and c[loc][key]) or c.enUS[key]) or key
end
local function F(key, ...) return string.format(L(key), ...) end
if not K then print("|cffff5555" .. F("MISSING", ADDON) .. "|r"); return end

local HEARTHSTONE, ICONS = 6948, 6
local db, ui, family = nil, nil, nil

-- ---------------------------------------------------------------------------------------------------------------
-- who there is

local function split(name)
    local first, last = (name or ""):match("^(%S+)%s+(.+)$")
    return first or name, last
end
local function me()
    local name, last = nil, nil
    if UnitName then name, last = UnitName("player") end
    if not name or name == "" then return nil end
    if not last or last == "" then name, last = split(name) end
    return last and name .. " " .. last or name, name, last
end
local function write_down(with_money)
    local full, first, last = me()
    if not (db and full) then return end
    local who = db.chars[full] or {}
    db.chars[full] = who
    who.first, who.last = first, last
    local news = { seen = time(), level = UnitLevel and UnitLevel("player") or nil, sex = UnitSex and UnitSex("player") or nil }
    if UnitClass then news.class = select(2, UnitClass("player")) end
    if UnitRace then news.race = select(2, UnitRace("player")) end
    local zone = GetZoneText and GetZoneText()
    if zone and zone ~= "" then news.zone = zone end
    if with_money and GetMoney then news.gold = GetMoney() end      -- (at login and logout the client may say 0)
    K.kinKnow_(who, news)
end

local function table_of(name) local t = _G[name]; return type(t) == "table" and type(t.chars) == "table" and t.chars or {} end
local function people()
    local all = {}
    local function person(full)
        if not all[full] then
            local first, last = split(full)
            all[full] = { full = full, first = first, last = last }
        end
        return all[full]
    end
    for full, c in pairs(db.chars) do
        local at = c.at or {}
        for _, key in ipairs({ "class", "race", "sex", "zone", "gold", "played" }) do K.kinKnow_(person(full), { [key] = c[key], seen = at[key] }) end
        K.kinKnow_(person(full), { level = c.level, seen = c.seen })
    end
    for _, c in pairs(table_of("CharacterLedgerDB")) do
        if type(c) == "table" and type(c.name) == "string" then K.kinKnow_(person(c.name), { class = c.class, level = c.level, seen = c.seen }) end
    end
    for key, c in pairs(table_of("FafnirsBedDB")) do
        if type(c) == "table" and type(key) == "string" and key:find(" ", 1, true) and not key:find("-", 1, true) then
            local p = person(key)
            K.kinKnow_(p, { gold = c.gold, seen = c.seen })
            p.slots, p.bags = c.slots, type(c.loc) == "table" and c.loc.bags or nil
        end
    end
    local only = {}
    for _, p in pairs(all) do only[p.first] = only[p.first] == nil and p or false end
    for key, c in pairs(table_of("CharacterBoardDB")) do
        local p = type(c) == "table" and only[key]
        if p and (not p.class or p.class == c.class) then
            local function said(v) if v ~= "" and v ~= 0 then return v end end
            K.kinKnow_(p, { class = said(c.class), race = said(c.race), level = c.level, zone = said(c.zone), played = said(c.played), seen = c.t })
        end
    end
    return all
end
-- { { name, list } ... }, the biggest first
local function families()
    local by, out = {}, {}
    for _, p in pairs(people()) do
        local last = p.last or ""
        if not by[last] then by[last] = { name = last, list = {} }; out[#out + 1] = by[last] end
        table.insert(by[last].list, p)
    end
    for _, f in ipairs(out) do table.sort(f.list, K.kinBefore) end
    table.sort(out, function(a, b)
        if (a.name == "") ~= (b.name == "") then return b.name == "" end
        if #a.list ~= #b.list then return #a.list > #b.list end
        return a.name < b.name
    end)
    return out
end
-- the family somebody means: the beginning of its name, any part of it, or at least the same first three letters
local function find(all, word)
    word = word:lower()
    for i, f in ipairs(all) do if f.name:lower():sub(1, #word) == word then return i end end
    for i, f in ipairs(all) do if f.name:lower():find(word, 1, true) then return i end end
    local best, most = nil, 2
    for i, f in ipairs(all) do
        local n = 0
        while n < #word and n < #f.name and f.name:lower():byte(n + 1) == word:byte(n + 1) do n = n + 1 end
        if n > most then best, most = i, n end
    end
    return best
end

-- ---------------------------------------------------------------------------------------------------------------
-- words

local function class_name(token) return LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[token] or (token:sub(1, 1) .. token:sub(2):lower()) end
local function race_name(token) local s = L("RACE_" .. token); return s ~= "RACE_" .. token and s or token end
local function colour(token)
    local c = token and RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
    if c then return c.r, c.g, c.b end
    return 0.6, 0.6, 0.6
end
local function ago(t)
    local a = K.kinAgo(math.max(0, time() - t))
    return F("AGO_" .. a[2], a[1])
end
local function money(copper)
    local coins = C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString or GetCoinTextureString
    if coins then return coins(copper) end
    return ("%dg %ds %dc"):format(math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end
local function item_icon(id)
    if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
    local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    return instant and select(5, instant(id)) or nil
end
local function item_name(id)
    local info = C_Item and C_Item.GetItemInfo or GetItemInfo
    local name = info and info(id)
    local names = type(FafnirsBedDB) == "table" and FafnirsBedDB.names
    return name or (type(names) == "table" and names[id]) or ("item " .. id)
end
-- the biggest stacks first, without the hearthstone that everybody has
local function stacks(p)
    local out = {}
    for id, n in pairs(p.bags or {}) do if id ~= HEARTHSTONE and type(n) == "number" then out[#out + 1] = { id = id, n = n } end end
    table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.id < b.id end)
    return out
end
-- what tells it from the others at a glance: what is in its hands, its chest, then what it has most of
local function picture(p)
    local out = {}
    for _, slot in ipairs({ 16, 17, 18, 5 }) do if p.slots and p.slots[slot] then out[#out + 1] = { id = p.slots[slot] } end end
    for _, s in ipairs(stacks(p)) do if #out < ICONS then out[#out + 1] = s end end
    return out
end

-- ---------------------------------------------------------------------------------------------------------------
-- the page

local CARD_W, CARD_H, GAP, HEAD = 208, 138, 8, 44
local function text(f, template, w, justify)
    local t = f:CreateFontString(nil, "OVERLAY", template)
    if w then t:SetWidth(w) end
    t:SetJustifyH(justify or "LEFT")
    if t.SetWordWrap then t:SetWordWrap(false) end
    return t
end
local function paint(tex, r, g, b, a) if tex.SetColorTexture then tex:SetColorTexture(r, g, b, a) else tex:SetTexture(r, g, b, a) end end
local function class_icon(tex, token)
    if not token then tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark"); tex:SetTexCoord(0, 1, 0, 1); return end
    local atlas = "classicon-" .. token:lower()
    if tex.SetAtlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then tex:SetAtlas(atlas); return end
    local at = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[token]
    if not at then return class_icon(tex, nil) end
    tex:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
    tex:SetTexCoord(unpack(at))
end
local function tip(card)
    local p = card.who
    if not (p and GameTooltip) then return end
    local t = GameTooltip
    t:SetOwner(card, "ANCHOR_RIGHT")
    t:ClearLines()
    t:AddLine(p.full, colour(p.class))
    if p.played then t:AddLine(F("PLAYED", math.floor(p.played / 3600)), 1, 1, 1) end
    if p.slots and next(p.slots) then
        t:AddLine(L("WEARS"), 1, 0.82, 0)
        for slot = 1, 19 do if p.slots[slot] then t:AddLine("  " .. item_name(p.slots[slot]), 1, 1, 1) end end
    end
    local most = stacks(p)
    if most[1] then
        t:AddLine(L("CARRIES"), 1, 0.82, 0)
        for i = 1, math.min(8, #most) do t:AddLine(("  %d  %s"):format(most[i].n, item_name(most[i].id)), 1, 1, 1) end
    end
    t:Show()
end
local function make_card(i)
    local c = CreateFrame("Frame", nil, ui.frame)
    c:SetSize(CARD_W, CARD_H)
    c:EnableMouse(true)
    c.back = c:CreateTexture(nil, "BACKGROUND"); c.back:SetAllPoints(c)
    c.strip = c:CreateTexture(nil, "BORDER"); c.strip:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0); c.strip:SetSize(CARD_W, 4)
    c.icon = c:CreateTexture(nil, "ARTWORK"); c.icon:SetSize(44, 44); c.icon:SetPoint("TOPLEFT", c, "TOPLEFT", 8, -12)
    c.name = text(c, "GameFontNormalLarge", CARD_W - 104); c.name:SetPoint("TOPLEFT", c, "TOPLEFT", 60, -14)
    c.level = text(c, "GameFontNormalHuge", 40, "RIGHT"); c.level:SetPoint("TOPRIGHT", c, "TOPRIGHT", -8, -11)
    c.kind = text(c, "GameFontHighlight", CARD_W - 68); c.kind:SetPoint("TOPLEFT", c, "TOPLEFT", 60, -38)
    c.zone = text(c, "GameFontHighlightSmall", CARD_W - 16); c.zone:SetPoint("TOPLEFT", c, "TOPLEFT", 8, -64)
    c.money = text(c, "GameFontHighlightSmall", CARD_W - 16); c.money:SetPoint("TOPLEFT", c, "TOPLEFT", 8, -80)
    c.icons, c.counts = {}, {}
    for k = 1, ICONS do
        c.icons[k] = c:CreateTexture(nil, "ARTWORK"); c.icons[k]:SetSize(28, 28); c.icons[k]:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 8 + 32 * (k - 1), 8)
        c.counts[k] = text(c, "NumberFontNormalSmall", 28, "RIGHT"); c.counts[k]:SetPoint("BOTTOMRIGHT", c.icons[k], "BOTTOMRIGHT", 0, 1)
    end
    c:SetScript("OnEnter", tip)
    c:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    ui.cards[i] = c
    return c
end
local function fill(c, p, playing)
    local r, g, b = colour(p.class)
    c.who = p
    paint(c.back, r * 0.3, g * 0.3, b * 0.3, 0.92); paint(c.strip, r, g, b, 1)
    class_icon(c.icon, p.class)
    c.name:SetText(p.first); c.name:SetTextColor(r, g, b)
    c.level:SetText(p.level and tostring(p.level) or "?"); c.level:SetTextColor(r, g, b)
    c.kind:SetText(p.class and class_name(p.class) .. (p.race and ", " .. race_name(p.race) or "") or L("NO_CLASS"))
    local bits = {}
    if p.zone then bits[1] = p.zone end
    bits[#bits + 1] = playing and "|cff4cf259" .. L("NOW") .. "|r" or p.seen and ago(p.seen) or nil
    c.zone:SetText(table.concat(bits, "  ·  "))
    c.money:SetText(p.gold and money(p.gold) or "")
    local things = picture(p)
    for k = 1, ICONS do
        local s = things[k]
        local icon = s and item_icon(s.id)
        if icon then c.icons[k]:SetTexture(icon); c.icons[k]:Show() else c.icons[k]:Hide() end
        c.counts[k]:SetText(icon and s.n and s.n > 1 and tostring(s.n) or "")
    end
    c:Show()
end
local draw
local function step(by)
    local all = families()
    local at = 1
    for i, f in ipairs(all) do if f.name == family then at = i end end
    family = all[(at - 1 + by) % #all + 1].name
    draw(all)
end
local function make_ui()
    if ui or not (CreateFrame and UIParent) then return end
    local f = CreateFrame("Frame", ADDON .. "Frame", UIParent)
    ui = { frame = f, cards = {} }
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    if f.SetFrameStrata then f:SetFrameStrata("HIGH") end
    f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
    if f.SetClampedToScreen then f:SetClampedToScreen(true) end
    f:SetScript("OnDragStart", function(s) s:StartMoving() end)
    f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)
    local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(f); paint(bg, 0.02, 0.03, 0.08, 0.9)
    ui.title = text(f, "GameFontNormalHuge", 380, "CENTER"); ui.title:SetPoint("TOP", f, "TOP", 0, -12)
    local function arrow(way, x, by, words)
        local b = CreateFrame("Button", nil, f)
        b:SetSize(32, 32); b:SetPoint("TOPLEFT", f, "TOPLEFT", x, -6)
        b:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. way .. "Page-Up"); b:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. way .. "Page-Down")
        b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        b:SetScript("OnClick", function() step(by) end)
        b:SetScript("OnEnter", function(s) if GameTooltip then GameTooltip:SetOwner(s, "ANCHOR_TOP"); GameTooltip:ClearLines(); GameTooltip:AddLine(L(words)); GameTooltip:Show() end end)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        return b
    end
    ui.prev, ui.next = arrow("Prev", 6, -1, "PREV"), arrow("Next", 40, 1, "NEXT")
    ui.close = CreateFrame("Button", nil, f, "UIPanelCloseButton"); ui.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    ui.close:SetScript("OnClick", function() f:Hide() end)
    if UISpecialFrames then table.insert(UISpecialFrames, ADDON .. "Frame") end      -- Escape closes it
    f:Hide()
end
function draw(all)
    local f = nil
    for _, x in ipairs(all) do if x.name == family then f = x end end
    if not f then return end
    local n, playing = #f.list, me()
    local cols = K.kinCols(n)
    local rows = math.ceil(n / cols)
    local w, h = math.max(2, cols) * (CARD_W + GAP) + GAP, HEAD + rows * (CARD_H + GAP) + GAP
    ui.frame:SetSize(w, h)
    -- as big as is easy to read, and never bigger than the screen
    local sw, sh = UIParent.GetWidth and UIParent:GetWidth() or 0, UIParent.GetHeight and UIParent:GetHeight() or 0
    if sw > 0 and sh > 0 and ui.frame.SetScale then ui.frame:SetScale(math.min(1.3, 0.92 * sw / w, 0.85 * sh / h)) end
    ui.title:SetText(F("TITLE", f.name ~= "" and f.name or L("NO_LAST"), n))
    for i, p in ipairs(f.list) do
        local c = ui.cards[i] or make_card(i)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", ui.frame, "TOPLEFT", GAP + ((i - 1) % cols) * (CARD_W + GAP), -HEAD - math.floor((i - 1) / cols) * (CARD_H + GAP))
        fill(c, p, p.full == playing)
    end
    for i = n + 1, #ui.cards do ui.cards[i].who = nil; ui.cards[i]:Hide() end
    ui.frame:Show()
end

-- ---------------------------------------------------------------------------------------------------------------
-- what happens

local wait = nil
local on = {}
function on.ADDON_LOADED(name) if name == ADDON then _G[VAR] = K.kinInit(type(_G[VAR]) == "table" and _G[VAR] or {}); db = _G[VAR] end end
function on.PLAYER_LOGIN() write_down(false); wait = 5 end
function on.PLAYER_LEVEL_UP() wait = 1 end      -- (UnitLevel catches up a moment later)
function on.ZONE_CHANGED_NEW_AREA() write_down(false) end
function on.PLAYER_MONEY() write_down(true) end
local ev = CreateFrame("Frame")
for e in pairs(on) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, ...) if db or e == "ADDON_LOADED" then on[e](...) end end)
ev:SetScript("OnUpdate", function(_, dt)
    if not wait then return end
    wait = wait - (dt or 0)
    if wait <= 0 then wait = nil; write_down(true) end
end)

SLASH_KINFOLK1, SLASH_KINFOLK2 = "/kin", "/kinfolk"
SlashCmdList["KINFOLK"] = function(msg)
    if not db then return end
    msg = (msg or ""):match("^%s*(.-)%s*$")
    if msg == "help" then print(F("HELP", ADDON)); return end
    make_ui()
    if not ui then return end
    if msg == "" and ui.frame:IsShown() then ui.frame:Hide(); return end
    write_down(true)
    local all = families()
    if not all[1] then print(F("NOBODY", ADDON)); return end
    if msg ~= "" then
        local at = find(all, msg)
        if not at then
            local names = {}
            for _, f in ipairs(all) do if f.name ~= "" then names[#names + 1] = f.name end end
            print(F("NO_MATCH", ADDON, msg, table.concat(names, ", "))); return
        end
        family = all[at].name
    else
        -- your own, if there is more than one of you; else the last one you looked at; else the biggest
        local _, _, last = me()
        local mine = nil
        for _, f in ipairs(all) do if f.name == last and #f.list > 1 then mine = f.name end end
        family = mine or family or db.family or all[1].name
        if not find(all, family) then family = all[1].name end
    end
    db.family = family
    draw(all)
end
ns.peek = function() return { ui = ui, family = family, families = db and families() or {} } end      -- for tests
