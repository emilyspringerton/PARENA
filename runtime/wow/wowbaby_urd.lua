-- runtime/wow/wowbaby_urd.lua -- Wow Baby's scans, outside the game, as lines for URD (stdlib/tsdb): one line an item and scan, times in seconds.
--   price,item=2589,realm=Whitemane,side=Horde value=1250,median=1300,quantity=40 1798414600
-- so `price` is the lowest price of one in copper, `price.median` the middle one (not from a list scan, which does not say) and `price.quantity` how many.
-- With --lots, `price.lots` too. The same scan gives the same lines every time, and URD keeps one point for one series and moment, so a file may be read again
-- and again. Item names are not in the lines, because a name can become known later and would make a second series of the same item: --names FILE writes them.
--
-- usage: lua5.1 wowbaby_urd.lua <journal_reader.lua> <variable> [--lots] [--names FILE] <WowBaby.lua>...      lines on standard output
local reader, var = arg[1], arg[2]
assert(reader and var, "usage: wowbaby_urd.lua <journal_reader.lua> <variable> [--lots] [--names FILE] <WowBaby.lua>...")
local R = dofile(reader)
local files, lots, names_to = {}, false, nil
do local i = 3
    while arg[i] do
        if arg[i] == "--lots" then lots = true elseif arg[i] == "--names" then i = i + 1; names_to = arg[i] else files[#files + 1] = arg[i] end
        i = i + 1
    end
end
local function esc(s) return (tostring(s):gsub("%c", " "):gsub("[\\, =]", "\\%0")) end
local bad, scans, lines, series, count, names = 0, 0, 0, {}, 0, {}
for _, path in ipairs(files) do
    local f = io.open(path, "rb")
    local text = f and f:read("*a")
    if f then f:close() end
    local db, err = R.load_saved_variables(text, var, "=" .. path)
    if not db then bad = bad + 1; io.stderr:write("wowbaby: skipped " .. path .. ": " .. tostring(err) .. "\n")
    else
        for k, v in pairs(type(db.names) == "table" and db.names or {}) do names[k] = v end
        for _, s in ipairs(type(db.scans) == "table" and db.scans or {}) do
            local t = tonumber(s.t)
            if t and type(s.d) == "table" then
                scans = scans + 1
                local where = ",realm=" .. esc(s.realm or "unknown") .. ",side=" .. esc(s.side or "unknown")
                for _, d in ipairs(s.d) do
                    for item, low, mid, units, n in tostring(d):gmatch("([%d:%-]+)=(%d+),(%d*),(%d+),(%d*)") do
                        local tags = "price,item=" .. item .. where
                        io.write(tags, " value=", low, mid ~= "" and ",median=" .. mid or "", ",quantity=", units, lots and n ~= "" and ",lots=" .. n or "", " ", string.format("%d", t), "\n")
                        lines = lines + 1
                        if not series[tags] then series[tags] = true; count = count + (lots and 4 or 3) end
                    end
                end
            end
        end
    end
end
if names_to then
    local ids = {}
    for k in pairs(names) do ids[#ids + 1] = k end
    table.sort(ids, function(a, b) local x, y = tonumber(a:match("^%d+")) or 0, tonumber(b:match("^%d+")) or 0; if x ~= y then return x < y end return a < b end)
    local f = assert(io.open(names_to, "wb"))
    for _, k in ipairs(ids) do f:write(k, "\t", (tostring(names[k]):gsub("[%c]", " ")), "\n") end
    f:close()
end
io.stderr:write(string.format("wowbaby: %d scans, %d prices\n", scans, lines))
if count > 60000 then io.stderr:write("wowbaby: that is up to " .. count .. " series, and one URD database holds 65,536; give each side or realm a database of its own\n") end
os.exit(bad > 0 and 1 or 0)
