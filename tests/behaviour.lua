-- Behaviour checks: what the HUD shows in specific situations.
TESTDIR = arg[1]
local ADDONDIR = arg[2]
local mode = arg[3] or "native"
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
M.alpha255 = mode == "model"      -- each run covers one of the two opacity scales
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
check("path " .. mode, ns.auraPath == mode, ns.auraPath)
check("build combatVenom", ns.build.key == "combatVenom", ns.build.key)

-- Idle visibility
M.advance(1)
check("idle alpha", math.abs(SurinHUD:GetAlpha() - ns.db.alphaIdle) < 0.01, SurinHUD:GetAlpha())
M.target = { hostile = true, guid = "Creature-A" }
M.fire("PLAYER_TARGET_CHANGED")
M.advance(1)
check("alpha with hostile target", math.abs(SurinHUD:GetAlpha() - ns.db.alphaCombat) < 0.01, SurinHUD:GetAlpha())

M.setCombat(true)
M.advance(0.3)

-- Shank: ready in combat -> glow; cast -> cooling; back to ready after its cooldown
local shank = icon("main", "shank")
check("shank glows when ready in combat", shank.glowOn == true)
M.outOfRange = true
M.advance(0.2)
check("no shank highlight out of range", shank.glowOn == false and shank.look == "range", shank.look)
M.outOfRange, M.noPower = false, true
M.advance(0.2)
check("no shank highlight without the energy", shank.glowOn == false and shank.look == "nopower", shank.look)
M.noPower = false
M.advance(0.2)
check("shank highlight back once usable", shank.glowOn == true)
local h = shank.highlight
check("highlight built: frame shown, breathing, one wave", h ~= nil and h.frame:IsShown() and h.pulse:IsPlaying() and h.ping:IsShown() and h.pingAnim ~= nil and h.pingAnim:IsPlaying())
check("highlight colour is gold by default", h and h.r == 1 and h.g == 0.78 and h.b == 0.05, h and (h.r .. "," .. h.g .. "," .. h.b))
do
    -- The eight pieces make one even ring: same reach on each side, no gap.
    local g, reach = h.halo.glow, h.halo.spread
    local function near(a, b) return math.abs(a - b) < 0.01 end
    check("glow reaches as far on every side", near(g[1]:GetLeft(), shank:GetLeft() - reach) and near(g[4]:GetRight(), shank:GetRight() + reach)
        and near(g[5]:GetTop(), shank:GetTop() + reach) and near(g[6]:GetBottom(), shank:GetBottom() - reach))
    check("corners and sides meet exactly", near(g[1]:GetRight(), g[5]:GetLeft()) and near(g[5]:GetRight(), g[2]:GetLeft())
        and near(g[1]:GetBottom(), g[7]:GetTop()) and near(g[7]:GetBottom(), g[3]:GetTop())
        and near(g[2]:GetBottom(), g[8]:GetTop()) and near(g[8]:GetBottom(), g[4]:GetTop()) and near(g[3]:GetRight(), g[6]:GetLeft()))
    check("the picture stays clear", g[7]:GetRight() < shank:GetLeft() + 5 and g[5]:GetBottom() > shank:GetTop() - 5)
    local e = h.halo.edges
    check("border edges meet without overlapping", near(e[1]:GetBottom(), e[3]:GetTop()) and near(e[2]:GetTop(), e[3]:GetBottom()))
end
M.cast(1329549, 7.5)
M.advance(0.3)
check("shank cooling after cast", shank.cdState == "cooling" and shank.look == "cooling", tostring(shank.cdState) .. "/" .. tostring(shank.look))
check("shank glow off while cooling", shank.glowOn == false and not shank.highlight.frame:IsShown() and not shank.highlight.ping:IsShown())
check("shank sweep fed by a duration object", type(shank.cd.__cd) == "table" and shank.cd.__cd.__duration == true)
if mode == "model" then
    local venom = tile("venom")
    check("venom tile lit by shank (model)", venom.look == "ready" and venom.timeText:IsShown(), venom.look)
end
M.advance(7.6)
check("shank ready again", shank.cdState == "ready" and shank.glowOn == true, shank.cdState)

-- Combo points and Slice and Dice
M.player.cp = 2
M.fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
M.advance(0.1)
local pips = ns.modules.combo.frame.pips
check("two pips lit", pips[1].fill:IsShown() and pips[2].fill:IsShown() and not pips[3].fill:IsShown())
local snd = tile("snd")
check("snd missing alert in combat: red look, alert layer pulsing", snd.alertOn == true and snd.look == "alert" and snd.alert:IsShown() and snd.alertPulse:IsPlaying(), snd.look)
M.cast(6774)
M.player.cp = 0
M.fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
M.advance(0.5)
local left = ns.TimerLeft("snd")
check("snd model = (6+3*2)*1.45 = 17.4s", math.abs(left - 17.4 + 0.5) < 0.2, left)
if mode == "model" then
    check("snd tile lit, alert off (model)", snd.look == "ready" and snd.alertOn == false, snd.look)
else
    check("snd placeholder keeps its alert look under the native button", snd.look == "alert", snd.look)
end
M.player.cp = 5
M.fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
M.advance(0.1)
check("five pips, glowing and white-hot at the finisher threshold", pips[5].fill:IsShown() and pips[5].glow:IsShown() and pips[5].hot:IsShown() and pips[5].hotPulse:IsPlaying())

-- Big cooldowns forgotten in a fight (off unless asked for)
ns.db.glow.forgotten = true
M.setCombat(false) M.advance(0.2) M.setCombat(true) M.advance(5)
local flurry = icon("main", "bladeFlurry")
local function reminded() return flurry.reminder ~= nil and flurry.reminder:IsShown() end
check("no reminder early in the fight", flurry ~= nil and not reminded())
M.advance(4)
check("a cooldown ready for 8 seconds: soft halo", reminded() and M.visibleAlpha(flurry.reminder.halo.parts[1]) < 0.7)
check("quieter than the other alerts: no pulse", flurry.glowOn ~= true)
M.cast(13877, 120) M.advance(0.3)
check("gone once it is used", not reminded())
M.cooldowns[13877] = nil
M.fire("SPELL_UPDATE_COOLDOWN") M.advance(3)
check("ready again: the wait starts over", not reminded())
ns.ClearTimer("bladeFlurry")
M.advance(7)
check("then it comes back", reminded())
ns.db.glow.forgotten = false
M.advance(0.3)
check("and can be switched off", not reminded())

-- Interrupt alert
local kick = icon("util", "kick")
M.target.cast = true
M.fire("UNIT_SPELLCAST_START", "target")
M.advance(0.2)
check("cast bar visible", ns.modules.castbar.frame:GetAlpha() == 1)
local function lit(parts)
    local n = 0
    for _, part in ipairs(parts or {}) do if M.visibleAlpha(part) > 0.9 then n = n + 1 end end
    return n
end
local bar = ns.modules.castbar.frame
check("kick lit in red while the target casts", kick.interruptOn and lit(kick.interruptHalo.halo.parts) == 12, lit(kick.interruptHalo and kick.interruptHalo.halo.parts))
check("cast that can be interrupted: no grey bar over the red one", M.visibleAlpha(bar.dull) == 0 and M.visibleAlpha(bar.bar) == 1)
M.target.cast = "protected"
M.fire("UNIT_SPELLCAST_START", "target")
M.advance(0.3)
check("protected cast: Kick not lit", lit(kick.interruptHalo.halo.parts) == 0 and kick.glowOn ~= true, lit(kick.interruptHalo.halo.parts))
check("protected cast: grey bar", M.visibleAlpha(bar.dull) > 0.9, M.visibleAlpha(bar.dull))
M.target.cast = true
M.fire("UNIT_SPELLCAST_START", "target")
M.advance(0.3)
check("next cast can be interrupted: lit again", lit(kick.interruptHalo.halo.parts) == 12 and M.visibleAlpha(bar.dull) == 0)
M.target.cast = "protected"
M.fire("UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "target")
M.advance(0.2)
check("protected in the middle of the cast: Kick goes out", lit(kick.interruptHalo.halo.parts) == 0 and M.visibleAlpha(bar.dull) > 0.9)
M.target.cast = true
M.fire("UNIT_SPELLCAST_INTERRUPTIBLE", "target")
M.advance(0.2)
check("open again: Kick lights up again", lit(kick.interruptHalo.halo.parts) == 12 and M.visibleAlpha(bar.dull) == 0)
ns.db.glow.interrupt = false
M.advance(0.2)
check("the alert can be switched off", lit(kick.interruptHalo.halo.parts) == 0)
ns.db.glow.interrupt = true
M.advance(0.2)
M.cast(1769, 10)
M.target.cast = nil
M.fire("UNIT_SPELLCAST_INTERRUPTED", "target")
M.advance(0.3)
check("cast bar hidden, kick cooling", ns.modules.castbar.frame:GetAlpha() == 0 and kick.cdState == "cooling" and lit(kick.interruptHalo.halo.parts) == 0)

-- Ghostly Strike window: Garrote and Ambush come up without stealth, after the utilities
M.cast(14278, 20)
M.advance(0.3)
check("garrote joins the utilities during ghostly window", ns.modules.util.activeSet == "window", ns.modules.util.activeSet)
do
    local set, at = ns.modules.util.sets.window, {}
    for i, one in ipairs(set) do at[one.key] = i end
    check("Kick stays at hand, first as usual", at.kick == 1 and at.garrote and at.garrote > at.kick, at.kick)
    check("not the openers that still need stealth", at.cheapShot == nil and at.sap == nil and at.premeditation == nil)
    M.target.cast = true
    M.fire("UNIT_SPELLCAST_START", "target") M.advance(0.3)
    M.cooldowns[1769] = nil M.fire("SPELL_UPDATE_COOLDOWN") M.advance(0.2)
    check("and lights up for a cast", icon("util", "kick").interruptOn == true)
    M.target.cast = nil
    M.fire("UNIT_SPELLCAST_STOP", "target") M.advance(0.3)
end
local garrote = icon("util", "garrote")
check("garrote glows in the window", garrote and garrote.glowOn == true)
M.cast(11290)
M.advance(0.3)
check("window closed by garrote", ns.modules.util.activeSet == "normal", ns.modules.util.activeSet)

-- Finisher miss: Rupture cast but the points stay
M.player.cp = 0
M.fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
M.advance(1.0)
M.player.cp = 4
M.fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
M.advance(0.1)
M.cast(11275)
M.advance(0.6)
check("missed rupture leaves no timer", ns.TimerLeft("rupture") == 0, ns.TimerLeft("rupture"))
M.cast(11275)
M.player.cp = 0
M.fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
M.advance(0.6)
check("landed rupture: 6+2*4 = 14s", math.abs(ns.TimerLeft("rupture") - 13.4) < 0.2, ns.TimerLeft("rupture"))
M.target = { hostile = true, guid = "Creature-B" }
M.fire("PLAYER_TARGET_CHANGED")
M.advance(0.2)
check("rupture timer not shown on another target", ns.TimerLeft("rupture") == 0)
M.target = { hostile = true, guid = "Creature-A" }
M.fire("PLAYER_TARGET_CHANGED")
M.advance(0.2)
check("rupture timer back on the first target", ns.TimerLeft("rupture") > 10, ns.TimerLeft("rupture"))

-- Swing bars
M.fire("PLAYER_SWING", 2.0, 0)
M.advance(1.0)
local swingBar
for _, f in ipairs(M.frames) do
    if f.__kind == "StatusBar" and f.__max == 2.0 then swingBar = f end
end
check("main-hand swing bar half way", swingBar and math.abs(swingBar.__value - 1.0) < 0.06, swingBar and swingBar.__value)
local swingTip = swingBar and swingBar:GetParent().spark
check("light at the tip of a swing bar that fills", swingTip and swingTip:IsShown())
M.advance(1.2)
check("no light once the swing is due", swingTip and not swingTip:IsShown())
M.advance(2)
check("no light on a swing bar at rest", swingTip and swingBar.__value == 0 and not swingTip:IsShown())

-- Energy: secret value reaches the bar and the text, cap glow from the curve
M.player.energy = 95
M.fire("UNIT_POWER_FREQUENT", "player", "ENERGY")
M.advance(0.1)
local e = ns.modules.energy.frame
check("energy bar got the secret value", issecretvalue(e.bar.__value))
check("energy text", e.text.__text == "95", e.text.__text)
local function tipAt(value)
    M.player.energy = value
    M.fire("UNIT_POWER_FREQUENT", "player", "ENERGY")
    M.advance(0.1)
    return M.visibleAlpha(e.spark)
end
check("light at the tip of the energy bar", tipAt(50) > 0)
check("no light on a full energy bar", tipAt(M.player.maxEnergy) == 0)
check("no light on an empty energy bar", tipAt(0) == 0)
check("light back below full energy", tipAt(95) > 0)
check("cap glow opacity handed over by the game", issecretvalue(e.capFrame.__alpha))
check("cap glow frame shown in combat", e.capFrame:IsShown())
local function haloParts()      -- how many of the halo's 12 parts are on screen
    local seen = 0
    for _, part in ipairs(e.capHalo.parts) do if M.visibleAlpha(part) > 0 then seen = seen + 1 end end
    return seen
end
check("whole halo on screen at 95 energy", haloParts() == 12, haloParts())
M.player.energy = 26
M.advance(0.1)
check("nothing red around the bar at 26 energy", haloParts() == 0, haloParts() .. " parts visible")
M.player.energy = 89
M.advance(0.1)
check("still nothing just under the threshold", haloParts() == 0, haloParts() .. " parts visible")
M.player.energy = 90
M.advance(0.1)
check("halo back at the threshold (90%)", haloParts() == 12, haloParts())
M.setCombat(false)
M.player.energy = 100
M.advance(0.5)
check("no cap glow at rest, even at full energy", (not e.capFrame:IsShown()) and e.capFrame.__alpha == 0, tostring(e.capFrame.__alpha))

-- Attacked while riding: energy is full but cannot be spent, so no glow
-- until the player dismounts.
local function shownAlpha(v) return issecretvalue(v) and "secret" or tostring(v) end
M.player.mounted = true
M.advance(0.6)
M.setCombat(true)
M.advance(0.5)
check("no cap glow on a mount in combat", (not e.capFrame:IsShown()) and e.capFrame.__alpha == 0, shownAlpha(e.capFrame.__alpha))
M.player.mounted = false
M.advance(0.6)
check("cap glow back once dismounted", e.capFrame:IsShown() and issecretvalue(e.capFrame.__alpha))
M.player.mounted = true
M.advance(0.6)
check("cap glow off again when mounting in combat", (not e.capFrame:IsShown()) and e.capFrame.__alpha == 0, shownAlpha(e.capFrame.__alpha))
M.player.mounted = false
M.setCombat(false)
M.advance(0.6)

-- Poison reminder out of combat
M.player.poisons = { false, true }
M.advance(2.5)
local marksShown = 0
for _, f in ipairs(M.frames) do
    if f.__parent == ns.modules.poisons.frame and f.__kind == "Frame" and f:IsShown() then marksShown = marksShown + 1 end
end
check("two markers: main hand missing, off hand about to expire", marksShown == 2, marksShown)

-- Slice and Dice about to run out: warned while it can still be refreshed.
local function setPoints(n)
    M.player.cp = n
    M.fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
    M.advance(0.2)
end
M.target = { hostile = true, guid = "Creature-0-9" }
M.fire("PLAYER_TARGET_CHANGED")
M.setCombat(true)
setPoints(2)
M.cast(6774)
setPoints(1)
local sndTile = tile("snd")
check("snd just cast: no warning", sndTile.glowOn ~= true and ns.TimerLeft("snd") > 15, ns.TimerLeft("snd"))
M.advance(ns.TimerLeft("snd") - 3.4)
check("snd with 3.4 s left: not yet", sndTile.glowOn ~= true, ns.TimerLeft("snd"))
M.advance(0.8)
check("snd in its last 3 seconds: highlighted", sndTile.glowOn == true, ns.TimerLeft("snd"))
check("highlight above the game's own button", sndTile.highlight.frame:GetFrameLevel() > SurinHUD:GetFrameLevel() + 25)
setPoints(0)
check("no warning without a combo point", sndTile.glowOn == false)
setPoints(1)
check("warning back with a point", sndTile.glowOn == true)
ns.db.glow.expiring = false
M.advance(0.2)
check("warning can be switched off", sndTile.glowOn == false)
ns.db.glow.expiring = true
M.cast(6774)
M.advance(0.2)
check("refreshed: warning gone", sndTile.glowOn == false and ns.TimerLeft("snd") > 10, ns.TimerLeft("snd"))
M.advance(ns.TimerLeft("snd") + 0.3)
check("run out: red missing alert, no warning", sndTile.glowOn == false and sndTile.alertOn == true)
setPoints(0)
M.setCombat(false)
M.advance(0.5)

-- Poison tile: pointless with Instant Poison only.
check("poison tile kept while the tooltips say nothing", ns.TileShown("poison"))
M.tooltips = { [16] = { "Sword", "Sharpened (+8 Damage) (29 min)" }, [17] = { "Mace" } }
M.fire("UNIT_INVENTORY_CHANGED", "player")
M.advance(1)
check("no poison at all: tile hidden", not ns.TileShown("poison") and tile("poison") == nil)
M.tooltips = { [16] = { "Sword", "Spell8679 VI (25 min) (250 charges)" }, [17] = { "Mace", "Spell8679 VI (25 min)" } }
M.fire("UNIT_INVENTORY_CHANGED", "player")
M.advance(1)
check("instant poison on both weapons: tile hidden", not ns.TileShown("poison") and tile("poison") == nil)
M.setCombat(true)
M.fire("BAG_UPDATE_DELAYED")
M.advance(1)
check("hidden tooltips in a fight change nothing", not ns.TileShown("poison"))
M.setCombat(false)
M.tooltips[17] = { "Mace", "Spell2818 V (30 min)" }
M.fire("UNIT_INVENTORY_CHANGED", "player")
M.advance(1)
check("deadly poison on one weapon: tile back", ns.TileShown("poison"))
M.tooltips[17] = { "Mace" }
M.advance(7)
check("poison worn off without an event: noticed", not ns.TileShown("poison") and tile("poison") == nil)
M.tooltips = { [16] = { "Sword", "Spell8679 VI" }, [17] = {} }
M.fire("UNIT_INVENTORY_CHANGED", "player")
M.advance(1)
ns.BuildDB().tiles.poison = true
check("ticked by hand: always shown", ns.TileShown("poison"))
ns.BuildDB().tiles.poison = nil

-- Ambush needs a dagger.
check("no dagger: Ambush hidden", ns.KnownSpell("ambush") ~= nil and not ns.SpellShown("ambush"))
M.player.mainHandDagger = true
M.fire("PLAYER_EQUIPMENT_CHANGED", 16)
M.advance(1)
check("dagger in the main hand: Ambush shown", ns.SpellShown("ambush"))
M.player.mainHandDagger = false
M.fire("PLAYER_EQUIPMENT_CHANGED", 16)
M.advance(1)

-- Visibility modes
M.target = nil
M.fire("PLAYER_TARGET_CHANGED")
ns.db.visibility = "combat"
ns.Fire("VISIBILITY")
M.advance(1)
check("hidden out of combat in combat-only mode", SurinHUD:GetAlpha() == 0, SurinHUD:GetAlpha())

local n = 0
for tag, err in pairs(ns.errors) do n = n + 1 print("  ERROR " .. tag .. ": " .. err) end
for _, msg in ipairs(M.swallowed) do print("  SWALLOWED " .. msg) n = n + 1 end
print(mode .. ": " .. ((fails + n) == 0 and "all behaviour checks passed" or ("FAILED " .. (fails + n))))
os.exit((fails + n) == 0 and 0 or 1)
