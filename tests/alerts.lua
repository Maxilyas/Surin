-- The alerts that a player has to ask for, the attack potion, and the items
-- that share a cooldown.
TESTDIR = arg[1]
local ADDONDIR = arg[2]
local mode = arg[3] or "native"
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
local function know(ids) for _, id in ipairs(ids) do M.player.known[id] = true end end
know({ 11294, 25300, 31016, 6774, 11275, 11290, 1833, 8643, 1769, 11286, 11305, 5277, 1857, 1787, 2094, 25302, 11198, 11269, 11297, 1725, 1329549, 438040, 13877, 14177, 14278, 16511, 1325758 })
M.player.talents = { [1329328] = 1, [13877] = 1, [14165] = 3, [14177] = 1, [1329284] = 5, [14278] = 1 }
if mode == "model" then M.noAuraContainer = true AuraContainerSortMethod = nil end

know({ 1966, 6768, 8637, 11303 })
M.items = { [7676] = { name = "Thistle Tea", spell = 9512 }, [19013] = { name = "Major Healthstone", spell = 23477 },
    [250943] = { name = "Major Frenzy Potion", spell = 1251940 }, [13446] = { name = "Major Healing Potion", spell = 17534 } }
M.bags = { [7676] = 5, [19013] = 1, [250943] = 3, [13446] = 2 }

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
local glow = ns.db.glow
local function tick() M.fire("UNIT_POWER_UPDATE", "player", "ENERGY") M.advance(0.3) end
local function points(n) M.player.cp = n M.fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS") M.advance(0.3) end
M.target = { hostile = true, guid = "Creature-A" }
M.fire("PLAYER_TARGET_CHANGED")
M.setCombat(true) M.advance(1)

check("all off by default", not (ns.defaults.glow.tea or ns.defaults.glow.coldBlood or ns.defaults.glow.feint or ns.defaults.poisonCharges))
points(5)
M.grouped, M.threat = true, { 3, 100 }
M.player.energy = 5 tick()
local tea, cold, feint = icon("items", "thistleTea"), icon("main", "coldBlood"), icon("util", "feint")
check("nothing lights up then", cold and feint and tea and not cold.glowOn and not feint.glowOn and tea.teaHalo == nil)

-- Cold Blood with enough points
glow.coldBlood = true
M.player.energy = 60
points(3)
check("Cold Blood: not with 3 points", not cold.glowOn)
points(5)
check("lit with enough to finish", cold.glowOn == true)
M.cast(14177, 180) M.advance(0.3)
check("not once it is used", not cold.glowOn)

-- Thistle Tea: the energy is hidden, the game decides
glow.tea = true
local function teaLit() return tea.teaHalo ~= nil and tea.teaHalo:IsShown() and M.visibleAlpha(tea.teaHalo) > 0 end
M.player.energy = 40 tick()
check("Thistle Tea: off with 40 energy", not teaLit())
M.player.energy = 12 tick()
check("lit with 12", teaLit())
check("the opacity is the game's own hidden value", issecretvalue(tea.teaHalo.__alpha))
M.player.energy = 100 tick()
check("off when full", not teaLit())

-- Feint in a group
glow.feint = true
M.threat = { 0, 60 } M.advance(0.3)
check("Feint: off while the tank is well ahead", not feint.glowOn)
M.threat = { 0, 95 } M.advance(0.3)
check("lit just before pulling", feint.glowOn == true)
M.threat = { 1, 105 } M.hideThreat = true M.advance(0.3)
check("the percentage hidden: lit once ahead", feint.glowOn == true)
M.hideThreat = "all" M.advance(0.3)
check("everything hidden: off, no error", not feint.glowOn)
M.hideThreat, M.grouped = nil, false
M.advance(0.3)
check("alone: never", not feint.glowOn)
M.grouped, M.target.player = true, true M.advance(0.3)
check("against a player: never", not feint.glowOn)
M.target.player = nil

-- Without an enemy, nothing calls: there is nothing to do about it
do
    local cap, was = ns.modules.energy.frame.capFrame, M.target
    M.player.energy = 100 tick()
    check("full energy in front of an enemy: the bar glows", cap:IsShown())
    check("Slice and Dice missing: its tile calls", tile("snd").alertOn == true)
    M.target = nil M.fire("PLAYER_TARGET_CHANGED")
    check("still in combat, no enemy: neither does, from the same frame", not cap:IsShown() and tile("snd").alertOn == false)
    M.advance(0.3)
    check("and later", not cap:IsShown() and tile("snd").alertOn == false)
    M.target = was M.fire("PLAYER_TARGET_CHANGED")
    check("the next enemy: not before its own effects are there", tile("snd").alertOn == false)
    M.advance(0.3)
    check("then both again", cap:IsShown() and tile("snd").alertOn == true)
    was.dead = true M.fire("UNIT_AURA", "target", {})
    check("it dies, still targeted: off in the same frame", not cap:IsShown() and tile("snd").alertOn == false)
    was.dead = nil M.advance(0.3)
end

-- Items: the attack potion only once ticked
check("the attack potion is not shown by itself", ns.items.attackPotion ~= nil and icon("items", "attackPotion") == nil)
M.setCombat(false) M.advance(0.5)
ns.BuildDB().spells.attackPotion = true
ns.RequestRebuild() M.advance(0.3)
check("shown once ticked, with the potions' cooldown", icon("items", "attackPotion") ~= nil and ns.items.attackPotion.group == ns.items.healingPotion.group)

-- Thistle Tea and healthstones block each other for two minutes, also where cooldowns are hidden
local hidden = C_Item.GetItemCooldown
C_Item.GetItemCooldown = function() return nil end
M.setCombat(true) M.advance(0.3)
local stone = icon("items", "healthstone")
tea = icon("items", "thistleTea")
check("both ready", stone.cdState == "ready" and tea.cdState == "ready", tostring(stone.cdState) .. " " .. tostring(tea.cdState))
M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 23477) M.advance(0.3)
check("a healthstone used: Thistle Tea waits too", tea.cdState == "cooling", tea.cdState)
M.advance(100)
check("still after 100 seconds", tea.cdState == "cooling")
M.advance(25)
check("ready after two minutes", tea.cdState == "ready", tea.cdState)
check("the attack potion is not concerned", icon("items", "attackPotion").cdState == "ready")
C_Item.GetItemCooldown = hidden
M.setCombat(false) M.advance(0.5)

-- Durations of the talents, from the client's tables by rank
check("Flash of Steel: 0.4 second per rank", math.abs(ns.SPELLS.shank.cdMod(10, { flashOfSteel = 5 }) - 8) < 0.001)
check("Blood Splatter: 6 and 9 seconds", ns.AURAS.rupture.dur(5, { bloodSplatter = 1 }) == 22 and ns.AURAS.garrote.dur(nil, { bloodSplatter = 1 }) == 27)

-- Charges of a poison
M.bags[8928], M.bags[20844] = 3, 3
M.items[8928], M.items[20844] = { name = "Instant Poison VI", spell = 11340 }, { name = "Deadly Poison V", spell = 25351 }
M.player.coatings = { [0] = { { 3, 625, 20 * 60000, 12 } }, [1] = { { 3, 2630, 20 * 60000, 150 } } }
local function reminded(hand) M.fire("WEAPON_ENCHANT_CHANGED") M.advance(2.1) return ns.modules.poisons.wanted.poison[hand] end
check("12 charges, 20 minutes: nothing said by default", reminded(16) == nil)
ns.db.poisonCharges = true
local want = reminded(16)
check("reminded once asked for, as about to end", want ~= nil and want.low == true and want.charges == 12)
check("with the number", ns.modules.poisons.marks[16].poison.label.__text:find("12", 1, true) ~= nil, ns.modules.poisons.marks[16].poison.label.__text)
check("not the hand that has plenty", reminded(17) == nil)

for tag, err in pairs(ns.errors) do fails = fails + 1 print("  ERROR " .. tag .. ": " .. err) end
for _, msg in ipairs(M.swallowed) do fails = fails + 1 print("  SWALLOWED " .. msg) end
print(fails == 0 and "alerts: all checks passed" or "alerts: FAILED " .. fails)
os.exit(fails == 0 and 0 or 1)
