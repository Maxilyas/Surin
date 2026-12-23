-- Kick during the target's cast: at any distance by default, within reach as an option.
TESTDIR = arg[1]
local ADDONDIR = arg[2]
local mode = arg[3] or "native"
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
local function know(ids) for _, id in ipairs(ids) do M.player.known[id] = true end end
know({ 11294, 25300, 31016, 6774, 11275, 11290, 1833, 8643, 1769, 11286, 11305, 5277, 1857, 1787, 2094, 25302, 11198, 11269, 11297, 1725, 1329549, 438040, 13877, 14177, 14278, 16511, 1325758 })
M.player.talents = { [1329328] = 1, [13877] = 1, [14165] = 3, [14177] = 1, [1329284] = 5, [14278] = 1 }
if mode == "model" then M.noAuraContainer = true AuraContainerSortMethod = nil end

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
local function icon(rowName, key)
    local row = ns.modules[rowName]
    for _, i in ipairs(row.sets[row.activeSet]) do if i.key == key then return i end end
end
local function tile(key)
    for _, t in ipairs(ns.modules.tiles.shown) do if t.key == key then return t end end
end

M.fire("PLAYER_LOGIN")
M.advance(1)
local red, sounds = nil, 0
local bar = ns.modules.castbar.frame
local paint = bar.SetBarColor
bar.SetBarColor = function(self, r, g, b) red = r > 0.9 and g < 0.4 paint(self, r, g, b) end
PlaySound = function() sounds = sounds + 1 end
ns.db.sound.interrupt = true
local function lit()
    M.advance(0.3)
    local halo = icon("util", "kick").interruptHalo
    return halo ~= nil and halo:IsShown() and M.visibleAlpha(halo) > 0
end
local function casts()
    M.target.cast = nil
    M.fire("UNIT_SPELLCAST_STOP", "target") M.advance(0.3)
    M.target.cast, sounds = true, 0
    M.fire("UNIT_SPELLCAST_START", "target")
end
M.target = { hostile = true, guid = "Creature-A" }
M.fire("PLAYER_TARGET_CHANGED")
M.setCombat(true) M.advance(1)

check("off by default", ns.defaults.glow.interruptNear == false)
M.outOfRange = true
casts()
check("by default, as before: lit at any distance, red bar, sound", lit() and red and sounds == 1, tostring(red) .. " " .. sounds)
ns.db.glow.interruptNear = true
check("with the option: off when too far, grey bar", not lit() and red == false)
M.outOfRange = false
check("lit once close enough", lit() and red)
casts()
check("a cast within reach: with the sound", lit() and sounds == 1, sounds)
M.outOfRange = true
casts()
check("a cast too far away: no sound", not lit() and sounds == 0, sounds)
M.outOfRange = false
ns.db.glow.interrupt = false
check("the whole alert off: nothing", not lit())
ns.db.glow.interrupt = true
M.setCombat(false)
local text = ns.ExportSettings()
ns.db.glow.interruptNear = false
ns.ImportSettings(text)
check("kept in the settings to share", ns.db.glow.interruptNear == true)
for tag, err in pairs(ns.errors) do fails = fails + 1 print("  ERROR " .. tag .. ": " .. err) end
for _, msg in ipairs(M.swallowed) do fails = fails + 1 print("  SWALLOWED " .. msg) end
print(fails == 0 and "kick: all checks passed" or "kick: FAILED " .. fails)
os.exit(fails == 0 and 0 or 1)
