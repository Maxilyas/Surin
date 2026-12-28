-- Every page of "My HUD", for several builds and both languages: no error, cards
-- that fill their lines, and no page to scroll.
TESTDIR = arg[1]
local ADDONDIR, kind = arg[2], arg[3]
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
M.locale = arg[4]
local function know(ids) for _, id in ipairs(ids) do M.player.known[id] = true end end
local COMMON = { 11294, 31016, 6774, 11275, 11290, 1833, 8643, 1769, 11286, 11305, 5277, 1857, 1787, 2094, 25302, 11198, 11269, 11297, 1725, 25300 }
local BUILDS = {
    combat = { { 1329549, 13877, 13750, 14251, 438040, 14177, 20572 }, { [1329328] = 1, [13877] = 1, [13750] = 1, [14177] = 1, [14251] = 1, [1329284] = 5 } },
    subtlety = { { 1329549, 14278, 16511, 14183, 14185, 1325758, 1259718, 20600, 20594 }, { [1316709] = 1, [16511] = 1, [14278] = 1, [14183] = 1, [14185] = 1 } },
    mutilate = { { 1329549, 399956, 14177, 20554 }, { [399956] = 1, [1329328] = 1, [14177] = 1 } },
    new = { {}, {} },
}
if kind == "new" then M.player.level = 1 know({ 1752, 2098 }) else know(COMMON) know(BUILDS[kind][1]) M.player.talents = BUILDS[kind][2] end
M.items = { [13446] = { name = "Major Healing Potion", spell = 17534 }, [7676] = { name = "Thistle Tea", spell = 9512 }, [250943] = { name = "Major Frenzy Potion", spell = 1251940 } }
M.bags = { [13446] = 5, [7676] = 5, [250943] = 2, [8928] = 3, [20844] = 3, [12404] = 4 }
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
SurinCharDB = { welcomed = true }
M.fire("PLAYER_LOGIN") M.advance(1)
SlashCmdList["SURIN"]("") M.advance(0.1)
local function visible(f) while f and f ~= UIParent do if not f.__shown then return false end f = f.__parent end return true end
local function opener(key)
    for _, f in ipairs(M.frames) do
        if visible(f) and (rawget(f, "opens") == key or rawget(f, "key") == key and rawget(f, "mark")) then return f end
    end
end
-- The scrolling area of the settings: its size, and the height of what it holds.
local function area()
    for _, f in ipairs(M.frames) do
        if f.__kind == "ScrollFrame" and rawget(f, "child") and visible(f) then return f:GetWidth() - 6, f:GetHeight(), f.child:GetHeight() end
    end
end
local highest, which = 0, nil
-- The page behind each "+": as high as it gets, with a full spellbook.
M.book = { { 921, "Pick Pocket" }, { 1804, "Pick Lock" }, { 1842, "Disarm Trap" }, { 2764, "Throw" }, { 3018, "Shoot" },
    { 7919, "Shoot Crossbow" }, { 2480, "Shoot Bow" }, { 10846, "First Aid" } }
local function lookBehind(what)
    for _, at in ipairs({ { "main", "main" }, { "util", "util" }, { "util", "opener" }, { "items", "items" } }) do
        M.click(opener("energy")) M.advance(0.1)
        M.click(opener(at[1])) M.advance(0.1)
        local plus
        for _, f in ipairs(M.frames) do if rawget(f, "adds") == at[2] and visible(f) then plus = f end end
        check("+ of " .. at[2] .. what .. ": there", plus ~= nil)
        if plus then
            M.click(plus) M.advance(0.1)
            local _, room, height = area()
            check("+ of " .. at[2] .. what .. ": nothing to scroll", height <= room, math.ceil(height) .. " for " .. room)
            if height > highest then highest, which = height, "+ of " .. at[2] .. what end
        end
    end
end
local function look(what)
    for _, key in ipairs({ "castbar", "pvp", "buffs", "tiles", "combo", "energy", "swing", "main", "util", "items", "poisons", "trinket" }) do
        local button = opener(key)
        check(key .. what .. ": can be opened", button ~= nil)
        if button then
            M.click(button) M.advance(0.1)
            local width, room, height = area()
            local lines, wrong = {}, nil          -- [block, height of the line] = width used
            for _, f in ipairs(M.frames) do
                if rawget(f, "spec") and visible(f) then
                    local at = tostring(f.__parent) .. f.__points[1][5]
                    lines[at] = (lines[at] or -8) + f:GetWidth() + 8
                    if (f.name.__text or "") == "" then wrong = "a card without a name" end
                    -- The name of a card that stands is on one line.
                    if f.name.__justify == "CENTER" and #f.name.__text * 5.6 > f:GetWidth() then wrong = "too long: " .. f.name.__text end
                    M.click(f, "OnEnter") M.click(f, "OnLeave")
                end
            end
            for _, used in pairs(lines) do if math.abs(used - width) > 0.1 then wrong = used end end
            check(key .. what .. ": its cards", wrong == nil, wrong)
            check(key .. what .. ": nothing to scroll", height <= room, math.ceil(height) .. " for " .. room)
            if height > highest then highest, which = height, key .. what end
        end
    end
end
look("")
lookBehind("")
-- As someone who changed everything: rows apart, every icon shown.
for i, key in ipairs({ "main", "util", "items", "poisons", "castbar", "pvp" }) do
    local layout = ns.RowLayout(key)
    layout.mode, layout.x, layout.y = "column", 150, 420 - i * 110
end
for key in pairs(ns.SPELLS) do ns.BuildDB().spells[key] = true end
ns.db.modules.pvp = true
ns.RequestRebuild() M.advance(0.2)
look(", all apart")
for key in pairs(ns.SPELLS) do ns.BuildDB().spells[key] = false end
ns.RequestRebuild() M.advance(0.2)
lookBehind(", all off")
for _, f in ipairs(M.frames) do if rawget(f, "value") == "look" and visible(f) then M.click(f) break end end
M.advance(0.1)
do
    local _, room, height = area()
    check("the Appearance page: nothing to scroll", height <= room, math.ceil(height) .. " for " .. room)
end
print("       highest page: " .. tostring(which) .. ", " .. math.ceil(highest))
for tag, err in pairs(ns.errors) do fails = fails + 1 print("  ERROR " .. tag .. ": " .. err) end
for _, msg in ipairs(M.swallowed) do fails = fails + 1 print("  SWALLOWED " .. msg) end
print(fails == 0 and "pages: all checks passed" or "pages: FAILED " .. fails)
os.exit(fails == 0 and 0 or 1)
