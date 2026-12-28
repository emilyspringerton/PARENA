-- runtime/wow/wowbaby.lua -- Wow Baby, the auction house scanner: host glue. What is kept and how is PARENA (stdlib/collection/wowbaby.prn); this file asks
-- the auction house, reads the answer a few thousandths of a second to a picture, and draws one button.
--
-- The button says Sync. At the auction house it scans; when that is done, and anywhere else, it saves: an add-on's data only reaches the disk when the
-- interface reloads or you log out, so saving is a reload, and a reload needs a real press.
-- /wowbaby   the button and what is kept      /wowbaby sync   as if you pressed it      /wowbaby status, hide, show
--
-- It only reads. No bid, no purchase and no posting call is in this file.
--
-- Two ways to look. C_AuctionHouse.ReplicateItems sends every auction there is, allowed about once in fifteen minutes, and on Forever it is said to stay
-- silent sometimes. When it is too soon or nothing comes, SendBrowseQuery with nothing in it and RequestMoreBrowseResults page through the list of items,
-- which has the lowest price of each and how many there are. A look that stops partway is thrown away: half a market looks like a cheap one.
--
-- Client calls, each tested for before use: C_AuctionHouse (ReplicateItems, GetNumReplicateItems, GetReplicateItemInfo, GetReplicateItemLink,
-- SendBrowseQuery, RequestMoreBrowseResults, HasFullBrowseResults, GetBrowseResults, IsThrottledMessageSystemReady), C_Item.GetItemNameByID and
-- RequestLoadItemDataByID, C_UI.Reload or ReloadUI, InCombatLockdown, debugprofilestop. Not seen running on Forever yet.

local ADDON, VAR, KEEP = "@ADDON@", "@VAR@", @WOWBABY_KEEP@
local _, ns = ...
local G = RefluxCore and RefluxCore.modules and RefluxCore.modules["collection/wowbaby"]
local function L(key)
    local c, loc = ns.catalogue, GetLocale and GetLocale() or "enUS"
    return c and ((c[loc] and c[loc][key]) or c.enUS[key]) or key
end
local function F(key, ...) return string.format(L(key), ...) end
local function say(key, ...) print(F(key, "Wow Baby", ...)) end
if not G then print(F("MISSING", ADDON)); return end

local BUDGET, PATIENCE = 5, 20            -- milliseconds of reading to a picture; seconds without a word before it gives up
local db, button, job = nil, nil, nil
local open, fresh, part = false, false, nil
local heard = { all = 0, list = 0, failed = false }
local clock, began = 0, 0

-- ---------------------------------------------------------------------------------------------------------------
-- a job that rests: everything below runs in one coroutine, resumed at every picture

local rows = 0
local function breathe()                  -- after a little work: stop here if this picture has had its share
    rows = rows + 1
    if rows % 25 ~= 0 then return end
    if debugprofilestop then
        if debugprofilestop() - began >= BUDGET then coroutine.yield() end
    elseif rows % 200 == 0 then coroutine.yield() end
end
local function rest(secs, enough)         -- until enough() says so (true), or for secs at most (false)
    local till = clock + secs
    while clock < till do
        if enough and enough() then return true end
        coroutine.yield()
    end
    return enough ~= nil and enough() and true or false
end
local function stop(key) error({ key = key }, 0) end

-- ---------------------------------------------------------------------------------------------------------------
-- the auction house

local AH = function() return C_AuctionHouse end
local function there() return open or (AuctionHouseFrame and AuctionHouseFrame.IsShown and AuctionHouseFrame:IsShown()) and true or false end
local function clear_to_ask() return not AH().IsThrottledMessageSystemReady or AH().IsThrottledMessageSystemReady() end
local function remember(item, id, name)
    if db.names[item] then return end
    if not name or name == "" then name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id) end
    if name and name ~= "" then db.names[item] = name end
end
local function suffix_of(link) return link and tonumber((link:match("item:%d+:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:(%-?%d+)"))) or nil end

-- every auction: entries by item, the items in order, how many auctions; or nil when it said nothing
local function whole_house()
    local A = AH()
    if not (A.ReplicateItems and A.GetNumReplicateItems and A.GetReplicateItemInfo) then return nil end
    local before, word = A.GetNumReplicateItems() or 0, heard.all
    db.asked = time()
    if not pcall(A.ReplicateItems) then return nil end
    local function here_it_is() local n = A.GetNumReplicateItems() or 0; return n > 0 and (heard.all > word or n ~= before) end
    if not rest(PATIENCE, here_it_is) then return nil end
    local n = -1
    while n ~= A.GetNumReplicateItems() do n = A.GetNumReplicateItems(); rest(1) end       -- it has stopped growing
    local all, order, lots, late = {}, {}, 0, {}
    local function take(i, sure)
        local name, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, id, known = A.GetReplicateItemInfo(i)
        if not (id and id > 0) then return end
        local link = A.GetReplicateItemLink and A.GetReplicateItemLink(i)
        if not link and not known and not sure then                                         -- the client has not met this item: ask, and come back to it
            if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
            late[#late + 1] = i
            return
        end
        local item = G.wbItem(id, suffix_of(link))
        if G.wbAdd_(all, order, item, G.wbUnit(buyout, count), count or 0) == 1 then lots = lots + 1; remember(item, id, name) end
    end
    for i = 0, n - 1 do take(i); part = math.floor(100 * i / n); breathe() end
    for round = 1, 4 do
        if #late == 0 then break end
        rest(2)
        local again = late
        late = {}
        for _, i in ipairs(again) do take(i, round == 4); breathe() end
    end
    return all, order, lots
end

-- the list of items: a line for each
local function item_list()
    local A = AH()
    if not (A.SendBrowseQuery and A.GetBrowseResults) then stop("NO_API") end
    heard.failed = false
    local function ask(f, ...)
        if not rest(PATIENCE, clear_to_ask) then return false end
        local word = heard.list
        if not pcall(f, ...) then return false end
        return rest(PATIENCE, function() return heard.failed or heard.list > word end) and not heard.failed
    end
    local order = Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Name or 1
    if not ask(A.SendBrowseQuery, { searchString = "", sorts = { { sortOrder = order, reverseSort = false } }, filters = {}, itemClassFilters = {} }) then stop("NO_ANSWER") end
    while A.HasFullBrowseResults and A.RequestMoreBrowseResults and not A.HasFullBrowseResults() do
        if not ask(A.RequestMoreBrowseResults) then stop("PARTWAY") end
    end
    local lines, seen = {}, {}
    for _, r in ipairs(A.GetBrowseResults() or {}) do
        local key = r.itemKey
        if key and key.itemID then
            local item = G.wbItem(key.itemID, key.itemSuffix)
            local line = G.wbLine(item, r.minPrice or 0, r.totalQuantity or 0)
            if line ~= "" and not seen[item] then seen[item] = true; lines[#lines + 1] = line; remember(item, key.itemID) end
        end
        breathe()
    end
    return lines
end

local function look()
    local t, way, lines, lots = time(), G.wbWay(time(), db.asked), {}, 0
    if way == 1 then
        say("ASKING")
        local all, order, n = whole_house()
        if all then
            part, lots = nil, n
            for _, item in ipairs(order) do lines[#lines + 1] = G.wbSettle(item, all[item]); breathe() end
        else way = 2; say("LIST_INSTEAD") end
    else say("ASKING_LIST", math.ceil(G.wbWait(t, db.asked) / 60)) end
    if way == 2 then part = nil; lines = item_list() end
    if #lines == 0 then stop("EMPTY") end
    local d = {}                                                                          -- 200 items to a string, so no line of the file is a monster
    for i = 1, #lines, 200 do d[#d + 1] = table.concat(lines, ";", i, math.min(i + 199, #lines)) end
    local realm = GetRealmName and GetRealmName()
    local gone = G.wbKeep_(db, { t = t, realm = realm and realm ~= "" and realm or "unknown", side = UnitFactionGroup and UnitFactionGroup("player") or "unknown",
        way = way, items = #lines, lots = way == 1 and lots or nil, d = d }, KEEP)
    fresh = true
    if way == 1 then say("DONE", #lines, lots) else say("DONE_LIST", #lines) end
    if gone > 0 then say("DROPPED", KEEP, gone) end
end

-- ---------------------------------------------------------------------------------------------------------------
-- the button

local function what_now() return G.wbPress(there() and 1 or 0, job and 1 or 0, fresh and 1 or 0) end
local shown = nil
local function draw()
    if not button then return end
    local k = what_now()
    local label = k == 3 and (part and F("BUTTON_PART", part) or L("BUTTON_BUSY")) or L(k == 1 and "BUTTON_SCAN" or "BUTTON_SAVE")
    if label ~= shown then shown = label; button:SetText(label) end
end
local function save()
    if InCombatLockdown and InCombatLockdown() then say("COMBAT"); return end
    db.saving = true
    say("SAVING")
    local reload = C_UI and C_UI.Reload or ReloadUI
    reload()
end
local function press()
    if not db then return end
    local k = what_now()
    if k == 3 then say("WAIT") elseif k == 2 then save()
    elseif not AH() then say("NO_API")
    else job = coroutine.create(look) end
    draw()
end
local function make_button()
    if button or not (CreateFrame and UIParent) then return end
    local b = CreateFrame("Button", ADDON .. "Sync", UIParent, "UIPanelButtonTemplate")
    b:SetSize(150, 36)
    if db.at then b:SetPoint(db.at[1], UIParent, db.at[2], db.at[3], db.at[4]) else b:SetPoint("RIGHT", UIParent, "RIGHT", -30, 140) end
    if b.SetFrameStrata then b:SetFrameStrata("HIGH") end
    if b.SetClampedToScreen then b:SetClampedToScreen(true) end
    b:SetMovable(true); b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function(s) s:StartMoving() end)
    b:SetScript("OnDragStop", function(s)
        s:StopMovingOrSizing()
        local p, _, q, x, y = s:GetPoint(1)
        if p then db.at = { p, q, x, y } end
    end)
    b:SetScript("OnClick", press)
    b:SetScript("OnEnter", function(s)
        if not GameTooltip then return end
        GameTooltip:SetOwner(s, "ANCHOR_LEFT"); GameTooltip:SetText(L("TIP"), 1, 1, 1, 1, true); GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    if db.hidden then b:Hide() end
    button = b
    draw()
end

-- ---------------------------------------------------------------------------------------------------------------
-- what happens

local function when(t) return date and date("%B %d, %H:%M", t) or tostring(t) end
local function newest() return db.scans[G.wbHeld(db)] end
local on = {}
function on.ADDON_LOADED(name)
    if name ~= ADDON then return end
    _G[VAR] = G.wbInit(type(_G[VAR]) == "table" and _G[VAR] or {})
    db = _G[VAR]
end
function on.PLAYER_LOGIN()
    if not db then return end
    make_button()
    if db.saving then
        db.saving = nil
        local s = newest()
        if s then say("SAVED", G.wbHeld(db), when(s.t)) else say("SAVED_NONE") end
    end
end
function on.AUCTION_HOUSE_SHOW() open = true; draw() end
function on.AUCTION_HOUSE_CLOSED()
    open = false
    if job then job, part = nil, nil; say("CLOSED") end
    draw()
end
function on.REPLICATE_ITEM_LIST_UPDATE() heard.all = heard.all + 1 end
function on.AUCTION_HOUSE_BROWSE_RESULTS_UPDATED() heard.list = heard.list + 1 end
function on.AUCTION_HOUSE_BROWSE_RESULTS_ADDED() heard.list = heard.list + 1 end
function on.AUCTION_HOUSE_BROWSE_FAILURE() heard.failed = true end

local ev = CreateFrame("Frame")
for e in pairs(on) do pcall(ev.RegisterEvent, ev, e) end                                  -- an event this client does not know is an error there
ev:SetScript("OnEvent", function(_, e, ...) if e == "ADDON_LOADED" or db then on[e](...) end end)
local acc = 0
ev:SetScript("OnUpdate", function(_, dt)
    clock = clock + (dt or 0); acc = acc + (dt or 0)
    if job then
        began = debugprofilestop and debugprofilestop() or 0
        local good, err = coroutine.resume(job)
        if job and coroutine.status(job) == "dead" then
            job, part = nil, nil
            if not good then if type(err) == "table" then say(err.key) else say("BROKE", tostring(err)) end end
        end
    end
    if acc >= 0.2 then acc = 0; draw() end
end)

-- ---------------------------------------------------------------------------------------------------------------
-- commands

local cmds = {}
function cmds.status()
    local s = newest()
    if s then say("STATUS", G.wbHeld(db), when(s.t), s.items) else say("STATUS_NONE") end
    if fresh then print(L("STATUS_FRESH")) end
    local left = G.wbWait(time(), db.asked)
    print(left == 0 and L("STATUS_FULL") or F("STATUS_WAIT", math.ceil(left / 60)))
end
cmds.sync = press
function cmds.hide() db.hidden = true; if button then button:Hide() end say("HIDDEN") end
function cmds.show() db.hidden = nil; if button then button:Show() end cmds.status() end
cmds[""] = function() cmds.show(); print(L("HELP")) end
SLASH_WOWBABY1 = "/wowbaby"
SLASH_WOWBABY2 = "/wb"
SlashCmdList["WOWBABY"] = function(msg)
    if not db then return end
    msg = (msg or ""):match("^%s*(.-)%s*$"):lower();
    (cmds[msg] or function() print(L("HELP")) end)()
end
ns.peek = function() return { busy = job ~= nil, fresh = fresh, button = button, part = part } end      -- for tests
