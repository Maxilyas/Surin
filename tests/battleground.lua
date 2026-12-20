-- A battleground keeps the "PvPMatch" restriction active for the whole
-- match: values are hidden out of combat too, and the game's aura buttons
-- (with everything inside them) are closed to addon code.
TESTDIR = arg[1]
local ADDONDIR = arg[2]
local case = arg[3] or "enter"
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
for _, id in ipairs({ 11294, 25300, 31016, 6774, 11275, 11290, 1833, 8643, 1769, 11286, 11305, 5277, 1857, 1787, 2094, 25302,
    11198, 11269, 11297, 1725, 1329549, 438040, 16511, 14278, 14183, 14185, 1325758 }) do M.player.known[id] = true end
M.player.talents = { [1316709] = 1, [16511] = 1, [14278] = 1, [14183] = 1, [14185] = 1 }
if case == "reload" then M.restricted = true end      -- the interface loads inside the match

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
local function errors()
    local n = 0
    for tag, err in pairs(ns.errors) do n = n + 1 print("     ERROR " .. tag .. ": " .. err:sub(1, 150)) end
    for k in pairs(ns.errors) do ns.errors[k] = nil end
    return n
end
local ROWS = { "buffs", "tiles", "combo", "energy", "swing", "main", "util" }
local function laidOut()
    local missing = {}
    for _, key in ipairs(ROWS) do
        local f = ns.modules[key].frame
        if not f or f:GetNumPoints() == 0 or f:GetWidth() <= 0 then missing[#missing + 1] = key end
    end
    return #missing == 0, table.concat(missing, " ")
end
local function count(key)
    local row = ns.modules[key]
    return row.sets and #(row.sets[row.activeSet] or {}) or 0
end
local function leaveMatch()
    M.restricted = false
    M.fire("ADDON_RESTRICTION_STATE_CHANGED", 3, 0)
    M.fire("PLAYER_ENTERING_WORLD", false, false)
    M.advance(3)
end

M.fire("PLAYER_LOGIN")
M.advance(1)

if case == "enter" then
    check("built in the world, native auras", ns.auraPath == "native" and errors() == 0)
    M.restricted = true
    M.fire("ADDON_RESTRICTION_STATE_CHANGED", 3, 2)
    M.fire("PLAYER_ENTERING_WORLD", false, false)
    M.fire("SPELLS_CHANGED")
    M.advance(2)
    check("entering the match raises no error", errors() == 0)
    local ok, missing = laidOut()
    check("every row still laid out", ok, missing)
    check("content kept", #ns.modules.tiles.shown == 5 and count("main") == 6 and count("util") == 8)
    check("restriction seen", ns.Restriction() == "PvPMatch", ns.Restriction())
    -- changing a setting during the match must not break the layout either
    SlashCmdList["SURIN"]("scale 1.2") M.advance(0.5)
    ns.db.sizes.tiles = 40 ns.RequestRebuild() M.advance(0.5)
    check("settings change in the match: no error, applied", errors() == 0 and math.abs(SurinHUD:GetScale() - 1.2) < 0.001 and laidOut())
    -- a fight in the match
    M.target = { hostile = true, guid = "Player-1" } M.fire("PLAYER_TARGET_CHANGED")
    M.setCombat(true) M.advance(1) M.cast(1329549, 10) M.advance(1) M.setCombat(false) M.advance(3)
    check("a fight in the match raises no error", errors() == 0)
    check("still the game's aura display (no false fallback)", ns.auraPath == "native", ns.auraPath)
    leaveMatch()
    check("after the match: no error, native auras", errors() == 0 and ns.auraPath == "native" and laidOut())
else
    -- interface loaded inside the match (/reload or login in a battleground)
    check("no error while building inside the match", errors() == 0)
    local ok, missing = laidOut()
    check("every row laid out", ok, missing)
    check("content there", #ns.modules.tiles.shown >= 4 and count("main") == 6 and count("util") == 8, #ns.modules.tiles.shown)
    check("estimated timers during the match (aura buttons cannot be set up)", ns.auraPath == "model", ns.auraPath)
    check("no aura button was touched while closed", (M.forbiddenHits or 0) == 0, M.forbiddenHits)
    M.setCombat(true) M.advance(1) M.cast(1329549, 10) M.advance(1) M.setCombat(false) M.advance(2)
    check("a fight raises no error", errors() == 0)
    leaveMatch()
    check("after the match the game's aura display is attached", ns.auraPath == "native" and errors() == 0 and laidOut(), ns.auraPath)
    check("still no aura button touched while closed", (M.forbiddenHits or 0) == 0, M.forbiddenHits)
end
local n = errors()
for _, msg in ipairs(M.swallowed) do print("  SWALLOWED " .. msg) n = n + 1 end
print((fails + n) == 0 and ("battleground " .. case .. ": all checks passed") or ("battleground " .. case .. ": FAILED " .. (fails + n)))
os.exit((fails + n) == 0 and 0 or 1)
