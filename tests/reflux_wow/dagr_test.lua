-- tests/reflux_wow/dagr_test.lua -- Dagr, the UTC clock, from the packaged client, under real Lua 5.1.
-- usage: lua5.1 dagr_test.lua <client dir (wow-package-collection.sh output)>
-- The names of moments are checked against the C library's os.date("!...") from 1970 to 2038; then the addon is
-- loaded in .toc order into a stubbed client, and its clock is read off its frame.
assert(_VERSION == "Lua 5.1", "must run under Lua 5.1, got " .. tostring(_VERSION))
local client = assert(arg[1])
local passed, failed = 0, 0
local function eq(got, want, what)
    if got == want then passed = passed + 1
    else failed = failed + 1; print("FAIL: " .. what .. " (got " .. tostring(got) .. ", want " .. tostring(want) .. ")") end
end

local function session(saved)
    local out, frames, now = {}, {}, 1798390720
    local env = setmetatable({ print = function(s) out[#out + 1] = s end, time = function() return now end,
                               GetLocale = function() return "deDE" end, UIParent = {}, SlashCmdList = {}, DagrDB = saved },
                             { __index = _G })
    env._G = env
    env.CreateFrame = function(_, name)
        local f = { events = {}, scripts = {}, shown = true, fonts = {} }
        function f:RegisterEvent(e) self.events[e] = true end
        function f:SetScript(k, fn) self.scripts[k] = fn end
        function f:SetScale(s) self.scale = s end
        function f:Show() self.shown = true end
        function f:Hide() self.shown = false end
        for _, k in ipairs({ "SetSize", "SetPoint", "SetMovable", "EnableMouse", "RegisterForDrag", "StartMoving",
                             "StopMovingOrSizing", "SetClampedToScreen" }) do f[k] = function() end end
        function f:CreateFontString()
            local t = { sets = 0 }
            function t:SetPoint() end
            function t:SetText(s) self.text = s; self.sets = self.sets + 1 end
            self.fonts[#self.fonts + 1] = t
            return t
        end
        frames[#frames + 1] = f
        if name then env[name] = f end
        return f
    end
    local s = { env = env }
    function s.fire(e, a) for _, f in ipairs(frames) do if f.events[e] then f.scripts.OnEvent(f, e, a) end end end
    function s.pass(secs, dt) now = now + secs; for _, f in ipairs(frames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f, dt or 0.2) end end end
    function s.cmd(m) out = {}; env.SlashCmdList.DAGR(m); return out[1] end
    for _, addon in ipairs({ "RefluxCore", "Dagr" }) do
        local ns, dir = {}, client .. "/AddOns/" .. addon .. "/"
        for line in io.lines(dir .. addon .. ".toc") do
            if line ~= "" and not line:match("^#") then
                local chunk = assert(loadfile(dir .. line)); setfenv(chunk, env); chunk(addon, ns)
            end
        end
    end
    s.fire("ADDON_LOADED", "Dagr")
    s.fire("PLAYER_LOGIN")
    return s
end

local s = session(nil)
local D = s.env.RefluxCore.modules["collection/dagr"]

-- every 7 h 13 min 11 s from 1970 to the end of I32 seconds, and each side of the awkward midnights
local wrong, n = 0, 0
local function check(t)
    n = n + 1
    if D.dagrStamp(t) ~= os.date("!%Y-%m-%d %H:%M:%S UTC", t) then
        wrong = wrong + 1
        if wrong < 4 then print("  " .. t .. ": " .. D.dagrStamp(t) .. ", not " .. os.date("!%Y-%m-%d %H:%M:%S UTC", t)) end
    end
end
for t = 0, 2147483647, 25991 do check(t) end
for y = 1971, 2037 do
    for _, md in ipairs({ { 1, 1 }, { 2, 28 }, { 2, 29 }, { 3, 1 }, { 12, 31 } }) do
        local t = os.time({ year = y, month = md[1], day = md[2], hour = 0 })
        for d = -1, 1 do check(t + d) end
    end
end
check(2147483647)
eq(wrong, 0, n .. " moments are named as the C library names them")
eq(D.dagrStamp(1798390720), "2026-12-27 16:58:40 UTC", "the 7-second box clip starts at 16:58:40 UTC")

local f = s.env.DagrFrame
eq(f.fonts[1].text, "16:58:40 UTC", "the clock shows at login")
eq(f.fonts[2].text, "2026-12-27", "with the date under it")
eq(f.scale, 1.5, "middle size to begin with")
local sets = f.fonts[1].sets
for _ = 1, 9 do s.pass(0) end
eq(f.fonts[1].sets, sets, "it is not written again inside the same second")
s.pass(1)
eq(f.fonts[1].text, "16:58:41 UTC", "and ticks with the next")
eq(s.cmd(""), "2026-12-27 16:58:41 UTC", "/utc says it in chat")
s.cmd("size 3"); eq(f.scale, 2.25, "/utc size 3 is the big one")
s.cmd("hide"); eq(f.shown, false, "/utc hide")
eq((s.cmd("size 9") or ""):find("/utc", 1, true) ~= nil, true, "anything else is answered with the help")
s.pass(7)
s.cmd("show"); eq(f.shown and f.fonts[1].text, "16:58:48 UTC", "/utc show brings back the time it is now")
s.cmd("hide")
local again = session(s.env.DagrDB)
eq(again.env.DagrFrame.shown, false, "hidden stays hidden at the next login")
eq(again.env.DagrFrame.scale, 2.25, "and the size is kept")
print(string.format("dagr: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
