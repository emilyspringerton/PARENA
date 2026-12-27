-- runtime/wow/dagr.lua -- Dagr's host glue: a UTC clock on the screen, to the second.
--
-- What the time is called is PARENA (stdlib/collection/dagr.prn, RefluxCore.modules["collection/dagr"]); this file
-- draws it and answers /utc. The clock is time(), the computer's own, which is also the clock that OBS and the
-- Collection's journal stamp with, so a time read off the screen lines up with both.
--
-- Client calls used: CreateFrame (+ CreateFontString, SetPoint, SetSize, SetScale, Show/Hide and the drag calls when
-- the frame has them), RegisterEvent/SetScript, SlashCmdList, GetLocale, time, print. None probed on Forever yet
-- beyond what the Collection client already uses.

local ADDON = "@ADDON@"
local VAR = "@VAR@"
local _, ns = ...

local D = RefluxCore and RefluxCore.modules and RefluxCore.modules["collection/dagr"]
if not D then
    print("|cffff5555" .. ADDON .. ": RefluxCore's collection/dagr module is missing; no clock.|r")
    return
end

local function L(key)
    local c = ns and ns.catalogue
    if not c then return key end
    local t = c[GetLocale and GetLocale() or "enUS"]
    return (t and t[key]) or (c.enUS and c.enUS[key]) or key
end

local SCALES = { 1, 1.5, 2.25 }
local db, box, clock, day = nil, nil, nil, nil
local shown = nil

local function draw()
    if not (db and clock) then return end
    local now = time()
    if now == shown then return end
    shown = now
    clock:SetText(string.format(L("CLOCK"), D.dagrClock(now)))
    day:SetText(D.dagrDate(now))
end

local function resize()
    if box and box.SetScale then box:SetScale(SCALES[db.size] or SCALES[2]) end
end

local function build()
    if box or not CreateFrame then return end
    box = CreateFrame("Frame", ADDON .. "Frame", UIParent)
    if box.SetSize then box:SetSize(110, 30) end
    if box.SetPoint then box:SetPoint("TOP", UIParent, "TOP", 0, -8) end
    if box.SetClampedToScreen then box:SetClampedToScreen(true) end
    if box.SetMovable then
        box:SetMovable(true)
        box:EnableMouse(true)
        box:RegisterForDrag("LeftButton")
        box:SetScript("OnDragStart", box.StartMoving)
        box:SetScript("OnDragStop", box.StopMovingOrSizing)
    end
    clock = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    clock:SetPoint("TOP", box, "TOP", 0, 0)
    day = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    day:SetPoint("TOP", clock, "BOTTOM", 0, -1)
    resize()
    if db.hidden and box.Hide then box:Hide() end
    draw()
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        _G[VAR] = D.dagrInit(_G[VAR] or {})
        db = _G[VAR]
    elseif event == "PLAYER_LOGIN" and db then
        build()
    end
end)

-- looked at ten times a second, written when the second changes
local acc = 0
events:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc < 0.1 then return end
    acc = 0
    if db and not db.hidden then draw() end
end)

SLASH_DAGR1 = "/utc"
SLASH_DAGR2 = "/dagr"
SlashCmdList["DAGR"] = function(msg)
    if not db then print(ADDON .. ": not loaded yet."); return end
    msg = (msg or ""):match("^%s*(.-)%s*$"):lower()
    local size = tonumber(msg:match("^size%s+([123])$"))
    if msg == "hide" then
        db.hidden = true
        if box and box.Hide then box:Hide() end
        print(L("HIDDEN"))
    elseif msg == "show" then
        db.hidden = nil
        build()
        if box and box.Show then box:Show() end
        draw()
    elseif size then
        db.size = size
        resize()
    elseif msg == "" then
        print(D.dagrStamp(time()))
    else
        print(L("HELP"))
    end
end
