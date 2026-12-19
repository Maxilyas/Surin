-- Layout tab of the options: two clicks to move an icon.
TESTDIR = arg[1]
local ADDONDIR = arg[2]
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
for _, id in ipairs({ 11294, 25300, 31016, 6774, 11275, 11290, 1833, 8643, 1769, 11286, 11305, 5277, 1857, 1787, 2094, 25302,
    11198, 11269, 11297, 1725, 1329549, 438040, 16511, 14278, 14183, 14185, 1325758 }) do M.player.known[id] = true end
M.player.talents = { [1316709] = 1, [16511] = 1, [14278] = 1, [14183] = 1, [14185] = 1 }
local ns = {}
for line in io.lines(ADDONDIR .. "/Surin.toc") do
    line = line:gsub("\r", "")
    if line:match("%.lua$") and not line:match("^#") then assert(loadfile(ADDONDIR .. "/" .. line))("Surin", ns) end
end
local fails = 0
local function check(label, cond, detail)
    print((cond and "  ok   " or "  FAIL ") .. label .. ((not cond and detail ~= nil) and ("  -> " .. tostring(detail)) or ""))
    if not cond then fails = fails + 1 end
end
local function keys(rowName)
    local out = {}
    for _, i in ipairs(ns.Edit.RowItems(rowName)) do out[#out + 1] = i.key end
    return table.concat(out, " ")
end
M.fire("PLAYER_LOGIN")
M.advance(1)
SlashCmdList["SURIN"]("")
-- open the Layout tab
local function textOf(frame)
    for _, f in ipairs(M.frames) do
        if f.__parent == frame and f.__kind == "FontString" and f.__text and f.__text ~= "" then return f.__text end
    end
end
local tab
for _, f in ipairs(M.frames) do
    if f.__kind == "Button" and f.__parent == SurinOptions and textOf(f) == ns.L.TAB_ARRANGE then tab = f end
end
check("layout tab exists", tab ~= nil)
M.click(tab)
-- strip buttons: rawget fields set by the options code
local function strip(rowName, itemID)
    for _, f in ipairs(M.frames) do
        if f.__kind == "Button" and rawget(f, "rowName") == rowName and f:IsShown() then
            local item = rawget(f, "item")
            if itemID == "+" and item == nil then return f end
            if item and item.itemID == itemID then return f end
        end
    end
end
local function count(rowName)
    local n = 0
    for _, f in ipairs(M.frames) do
        if f.__kind == "Button" and rawget(f, "rowName") == rowName and f:IsShown() and rawget(f, "item") then n = n + 1 end
    end
    return n
end
print("main: " .. keys("main") .. " | util: " .. keys("util") .. " | tiles: " .. keys("tiles"))
check("strips mirror the HUD rows", count("main") == 6 and count("util") == 8 and count("tiles") == 5, count("main") .. "/" .. count("util") .. "/" .. count("tiles"))
check("no free strip when nothing is free", count("free") == 0)

-- Kick in front of Ghostly Strike (other row): 2 clicks
M.click(strip("util", "kick"))
M.click(strip("main", "ghostlyStrike"))
M.advance(0.2)
check("kick placed before ghostly strike", keys("main"):match("^shank kick ghostlyStrike") ~= nil, keys("main"))
check("strip redrawn with 7 icons", count("main") == 7 and count("util") == 7)

-- Vanish to the very first place
M.click(strip("main", "vanish"))
M.click(strip("main", "shank"))
M.advance(0.2)
check("vanish first", keys("main"):match("^vanish shank kick") ~= nil, keys("main"))

-- Preparation to the end of the utility row with "+"
M.click(strip("main", "preparation"))
M.click(strip("util", "+"))
M.advance(0.2)
check("preparation at the end of utility", keys("util"):match("preparation$") ~= nil, keys("util"))

-- Exact order wanted for the main row: deathMark shank ghostlyStrike kick premeditation vanish
local wanted = { "deathMark", "shank", "ghostlyStrike", "kick", "premeditation", "vanish" }
for i = #wanted, 1, -1 do
    -- place each one in front of the next of the wanted list (last one: at the end)
    M.click(strip("main", wanted[i]))
    if i == #wanted then M.click(strip("main", "+")) else M.click(strip("main", wanted[i + 1])) end
    M.advance(0.1)
end
check("an exact order can be built", keys("main") == table.concat(wanted, " "), keys("main"))

-- Tiles: Death Mark first
M.click(strip("tiles", "tile:deathMark"))
M.click(strip("tiles", "tile:snd"))
M.advance(0.2)
check("death mark tile first", keys("tiles"):match("^deathMark snd") ~= nil, keys("tiles"))

-- A tile cannot go into a spell row: refused, selection kept
M.click(strip("tiles", "tile:rupture"))
M.click(strip("main", "shank"))
M.advance(0.2)
check("tile refused in a spell row", not keys("main"):find("rupture") and keys("tiles"):find("rupture") ~= nil)
M.click(strip("tiles", "tile:rupture"))      -- unselect

-- Click the same icon twice: nothing moves
local before = keys("util")
M.click(strip("util", "gouge")) M.click(strip("util", "gouge")) M.advance(0.1)
check("double click on the same icon changes nothing", keys("util") == before)

-- A free icon shows in its own strip and can be put back with two clicks
ns.SetPlace("blind", { row = "free", x = 200, y = -40 })
ns.RequestRebuild() M.advance(0.1)
check("free strip appears", count("free") == 1 and not keys("util"):find("blind"))
M.click(strip("free", "blind"))
M.click(strip("util", "kidneyShot"))
M.advance(0.2)
check("free icon put back in front of kidney shot", keys("util"):find("blind kidneyShot") ~= nil and count("free") == 0, keys("util"))

-- Survives relog (saved table) and the reset button
check("places saved per build", type(SurinCharDB.builds.subDeathMark.place) == "table" and SurinCharDB.builds.subDeathMark.place.kick.row == "main")
ns.ResetPlaces() ns.RequestRebuild() M.advance(0.1)
check("reset gives the default order back", keys("main"):match("^shank ghostlyStrike deathMark") ~= nil and keys("util"):match("^kick gouge") ~= nil, keys("main"))

local n = 0
for tag, err in pairs(ns.errors) do n = n + 1 print("  ERROR " .. tag .. ": " .. err) end
for _, msg in ipairs(M.swallowed) do print("  SWALLOWED " .. msg) n = n + 1 end
local um = {}
for name in pairs(M.unknownMethods) do um[#um + 1] = name end
if #um > 0 then print("  methods absent from the client API: " .. table.concat(um, ", ")) end
print((fails + n) == 0 and "arrange: all checks passed" or ("arrange: FAILED " .. (fails + n)))
os.exit((fails + n) == 0 and 0 or 1)
