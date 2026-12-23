-- Surin: rogue data for WoW Forever (1.60.x).
-- Spell ids (every rank), talents (trait definitions), auras and builds.
-- Sources: the client's spell tables as published by the wowsims/forever
-- project and Wowhead's Forever tooltips; rotations from Method's guides.
local _, ns = ...

---------------------------------------------------------------------------
-- Talents: key -> the talent's spell id (trait definition spell).
---------------------------------------------------------------------------
ns.TALENTS = {
    -- Assassination
    improvedGouge = 13741, remorselessAttacks = 14144, malice = 14138, ruthlessness = 14156,
    improvedExposeArmor = 14168, improvedSliceAndDice = 14165, vigor = 14983, bloodSplatter = 1329256,
    lethality = 14128, vilePoisons = 16513, coldBlood = 14177, improvedPoisons = 14113,
    relentlessStrikes = 14179, venom = 1329328, improvedKidneyShot = 14174, sealFate = 14186,
    mutilate = 399956,
    -- Combat
    coupDeGrace = 14162, efficientStrikes = 13732, lightningReflexes = 13712, puncturingWounds = 1224716,
    deflection = 13713, precision = 13705, improvedSprint = 13743, endurance = 13742, riposte = 14251,
    composure = 1329265, improvedKick = 13754, flawlessExecution = 1310711, weaponExpertise = 30919,
    aggression = 18427, dualWieldSpecialization = 13715, bladeFlurry = 13877, hackAndSlash = 13960,
    flashOfSteel = 1329284, adrenalineRush = 13750,
    -- Subtlety
    setup = 13983, masterOfDeception = 13958, opportunity = 14057, dirtyDeeds = 14082, camouflage = 13975,
    improvedAmbush = 14079, dirtyTricks = 1224782, initiative = 13976, premeditation = 14183,
    serratedBlades = 14171, elusiveness = 13981, ghostlyStrike = 14278, quickGetaway = 1310728,
    heightenedSenses = 30894, preparation = 14185, hemorrhage = 16511, bootKnife = 1329286,
    deathMark = 1316709,
}

-- Which tree a talent belongs to (for the points-per-tree estimate).
ns.TALENT_TREE = {}
do
    local trees = {
        assassination = { "improvedGouge", "remorselessAttacks", "malice", "ruthlessness", "improvedExposeArmor",
            "improvedSliceAndDice", "vigor", "bloodSplatter", "lethality", "vilePoisons", "coldBlood",
            "improvedPoisons", "relentlessStrikes", "venom", "improvedKidneyShot", "sealFate", "mutilate" },
        combat = { "coupDeGrace", "efficientStrikes", "lightningReflexes", "puncturingWounds", "deflection",
            "precision", "improvedSprint", "endurance", "riposte", "composure", "improvedKick",
            "flawlessExecution", "weaponExpertise", "aggression", "dualWieldSpecialization", "bladeFlurry",
            "hackAndSlash", "flashOfSteel", "adrenalineRush" },
        subtlety = { "setup", "masterOfDeception", "opportunity", "dirtyDeeds", "camouflage", "improvedAmbush",
            "dirtyTricks", "initiative", "premeditation", "serratedBlades", "elusiveness", "ghostlyStrike",
            "quickGetaway", "heightenedSenses", "preparation", "hemorrhage", "bootKnife", "deathMark" },
    }
    for tree, list in pairs(trees) do
        for _, key in ipairs(list) do ns.TALENT_TREE[key] = tree end
    end
end

---------------------------------------------------------------------------
-- Spells. ids: every rank, lowest first. cd: base cooldown in seconds, used
-- only when the game hides the real one and gives no duration object.
-- row / order: where the icon goes. show: default visibility rule
--   "known"  shown as soon as the spell is known
--   "off"    hidden unless the player ticks it
--   function(T, build) -> boolean
---------------------------------------------------------------------------
local S = {}
ns.SPELLS = S
local function spell(key, def)
    def.key = key
    S[key] = def
end

-- Rotation / burst row
spell("shank", { ids = { 1329283, 1329549 }, cd = 10, row = "main", order = 1, show = "known", range = true,
    cdMod = function(cd, T) return cd - 0.4 * (T.flashOfSteel or 0) end })
spell("ghostlyStrike", { ids = { 14278 }, cd = 20, row = "main", order = 2, show = "known", range = true })
spell("deathMark", { ids = { 1316709, 1325756, 1325757, 1325758 }, cd = 10, row = "main", order = 3, show = "known" })
spell("riposte", { ids = { 14251 }, cd = 6, row = "main", order = 4, show = "known", range = true })
spell("coldBlood", { ids = { 14177 }, cd = 180, row = "main", order = 5, show = "known" })
spell("bladeFlurry", { ids = { 13877 }, cd = 120, row = "main", order = 6, show = "known" })
spell("adrenalineRush", { ids = { 13750 }, cd = 300, row = "main", order = 7, show = "known" })
spell("premeditation", { ids = { 14183 }, cd = 120, row = "main", order = 8, show = "known" })
spell("preparation", { ids = { 14185 }, cd = 600, row = "main", order = 9, show = "known" })
spell("vanish", { ids = { 1856, 1857 }, cd = 300, row = "main", order = 10, show = "known",
    cdMod = function(cd, T) return cd - 45 * (T.elusiveness or 0) end })

-- Builders and finishers: no cooldown, hidden by default (the energy bar's
-- cost marks cover them); can be ticked to see their usable / range state.
-- While levelling the row would stay empty: until the first ability of
-- ROTATION_CORE is learnt, the builder in use and Eviscerate fill it.
ns.ROTATION_CORE = { "shank", "ghostlyStrike", "deathMark", "riposte" }
local MAX_LEVEL = 60
function ns.StartingOut()
    local level = ns.Num(ns.Call(UnitLevel, "player"))
    if not level or level >= MAX_LEVEL then return false end
    for _, key in ipairs(ns.ROTATION_CORE) do
        if ns.known[key] then return false end
    end
    return true
end
local function starterBuilder(key)
    return function() return ns.builderKey == key and ns.StartingOut() end
end
spell("sinisterStrike", { ids = { 1752, 1757, 1758, 1759, 1760, 8621, 11293, 11294 }, row = "main", order = 20, show = starterBuilder("sinisterStrike"), range = true })
spell("backstab", { ids = { 53, 2589, 2590, 2591, 8721, 11279, 11280, 11281, 25300 }, row = "main", order = 21, show = starterBuilder("backstab"), range = true })
spell("hemorrhage", { ids = { 16511 }, row = "main", order = 22, show = starterBuilder("hemorrhage"), range = true })
spell("mutilate", { ids = { 399956, 1241582, 1241584 }, row = "main", order = 23, show = starterBuilder("mutilate"), range = true })
spell("eviscerate", { ids = { 2098, 6760, 6761, 6762, 8623, 8624, 11299, 11300, 31016 }, row = "main", order = 24, show = ns.StartingOut, range = true })
spell("sliceAndDice", { ids = { 5171, 6774 }, row = "main", order = 25, show = "off" })
spell("rupture", { ids = { 1943, 8639, 8640, 11273, 11274, 11275 }, row = "main", order = 26, show = "off", range = true })
spell("exposeArmor", { ids = { 8647, 8649, 8650, 11197, 11198 }, row = "main", order = 27, show = "off", range = true })

-- Utility row
spell("kick", { ids = { 1766, 1767, 1768, 1769 }, cd = 10, row = "util", order = 1, show = "known", range = true })
spell("gouge", { ids = { 1776, 1777, 8629, 11285, 11286 }, cd = 10, row = "util", order = 2, show = "known", range = true })
spell("kidneyShot", { ids = { 408, 8643 }, cd = 20, row = "util", order = 3, show = "known", range = true })
spell("blind", { ids = { 2094 }, cd = 300, row = "util", order = 4, show = "known",
    cdMod = function(cd, T) return cd - 45 * (T.elusiveness or 0) end })
spell("evasion", { ids = { 5277 }, cd = 300, row = "util", order = 5, show = "known",
    cdMod = function(cd, T) return cd * (1 - 0.3 * (T.endurance or 0)) end })
spell("sprint", { ids = { 2983, 8696, 11305 }, cd = 300, row = "util", order = 6, show = "known",
    cdMod = function(cd, T) return cd * (1 - 0.3 * (T.endurance or 0)) end })
spell("feint", { ids = { 1966, 6768, 8637, 11303, 25302 }, cd = 10, row = "util", order = 7, show = "known" })
spell("redirect", { ids = { 438040 }, cd = 10, row = "util", order = 8, show = "known" })
spell("distract", { ids = { 1725 }, cd = 30, row = "util", order = 9, show = "off" })
spell("stealth", { ids = { 1784, 1785, 1786, 1787 }, cd = 10, row = "util", order = 10, show = "off",
    cdMod = function(cd, T) return cd - 2 * (T.camouflage or 0) end })

-- Racial abilities (ids, cooldowns and durations from the client's tables,
-- 1.60.1): the ones to attack with the rotation, the others with the
-- utilities. Shadowmeld waits 2 minutes when used in a fight, else 10 seconds.
spell("bloodFury", { ids = { 20572 }, cd = 120, row = "main", order = 11, show = "known", racial = true })
spell("berserking", { ids = { 20554 }, cd = 180, row = "main", order = 12, show = "known", racial = true })
spell("elunesLight", { ids = { 1259799 }, cd = 180, row = "main", order = 13, show = "known", racial = true })
spell("eureka", { ids = { 1259812 }, cd = 120, row = "main", order = 14, show = "known", racial = true })
spell("willToSurvive", { ids = { 1259718 }, cd = 180, row = "util", order = 20, show = "known", racial = true })
spell("stoneform", { ids = { 20594 }, cd = 180, row = "util", order = 21, show = "known", racial = true })
spell("willOfTheForsaken", { ids = { 7744 }, cd = 120, row = "util", order = 22, show = "known", racial = true })
spell("escapeArtist", { ids = { 20589 }, cd = 120, row = "util", order = 23, show = "known", racial = true })
spell("shatterCurse", { ids = { 1299026 }, cd = 180, row = "util", order = 24, show = "known", racial = true })
spell("shadowmeld", { ids = { 20580 }, cd = 10, row = "util", order = 25, show = "known", racial = true })
spell("perception", { ids = { 20600 }, cd = 180, row = "util", order = 26, show = "off", racial = true })
spell("rapidRegeneration", { ids = { 1260270 }, cd = 180, row = "util", order = 27, show = "off", racial = true })
spell("skysight", { ids = { 1259686 }, cd = 120, row = "util", order = 28, show = "off", racial = true })

-- Openers: the utility row shows these instead while stealthed.
spell("garrote", { ids = { 703, 8631, 8632, 8633, 11289, 11290 }, row = "opener", order = 2, show = "known", range = true })
spell("ambush", { ids = { 8676, 8724, 8725, 11267, 11268, 11269 }, row = "opener", order = 3, range = true,
    show = function() return ns.daggers and true or false end })      -- needs a dagger in the main hand
spell("cheapShot", { ids = { 1833 }, row = "opener", order = 4, show = "known", range = true })
spell("sap", { ids = { 6770, 2070, 11297 }, row = "opener", order = 5, show = "known", range = true })

-- Big cooldowns worth a reminder when they stay unused in a fight.
ns.BIG_COOLDOWNS = { bladeFlurry = true, adrenalineRush = true, coldBlood = true }

-- Spells that also appear in the opener set (key -> order there).
ns.OPENER_EXTRA = { premeditation = 1, distract = 6, sprint = 7 }
-- The openers that Ghostly Strike allows without stealth: shown after the
-- utilities during its window.
ns.WINDOW_OPENERS = { garrote = true, ambush = true }

-- On-use trinkets: one icon per trinket slot, shown while the item worn
-- there has a "Use:" effect, whatever the item. Keyed by slot ("trinket13",
-- "trinket14") so a place chosen for it survives a trinket swap. They open
-- the items row.
ns.TRINKET_SLOTS = {
    { slot = 13, key = "trinket13", order = 1 },
    { slot = 14, key = "trinket14", order = 2 },
}

-- Consumables, in the items row after the trinkets: one icon per kind,
-- shown while one is in the bags, for the first of its list found there
-- (best first; battleground-only versions last). group: kinds that share
-- one cooldown (every potion shares the potion cooldown). label: text key
-- of the kinds that the options window always lists, carried or not; the
-- others show there with the item's own name while they are carried. show
-- "off": only once the player ticks it. locks: seconds during which using
-- one blocks the other kinds that have it (client tables: item category 1153).
ns.CONSUMABLES = {
    { key = "healingPotion", order = 3, group = "potion", label = "HEALING_POTION",
        ids = { 13446, 3928, 1710, 929, 858, 118, 18839, 17348, 17349 } },
    { key = "healthstone", order = 4, group = "healthstone", label = "HEALTHSTONE", locks = 120,
        ids = { 19013, 19012, 9421, 19011, 19010, 5510, 19009, 19008, 5509, 19007, 19006, 5511, 19005, 19004, 5512 } },
    { key = "bandage", order = 5, group = "bandage", label = "BANDAGE",
        ids = { 14530, 14529, 8545, 8544, 6451, 6450, 3531, 3530, 2581, 1251, 19307, 19066, 19067, 19068 } },
    { key = "thistleTea", order = 6, group = "thistleTea", label = "THISTLE_TEA", ids = { 7676 }, locks = 120 },
    { key = "attackPotion", order = 11, group = "potion", label = "ATTACK_POTION", show = "off",
        ids = { 250943, 250942, 250941, 250940, 250939, 250938 } },          -- Frenzy, Major to Minor
    { key = "freeAction", order = 7, group = "potion", ids = { 5634 } },
    { key = "invulnerability", order = 8, group = "potion", ids = { 3387 } },
    { key = "swiftness", order = 9, group = "potion", ids = { 2459 } },
    { key = "restorative", order = 10, group = "potion", ids = { 9030 } },
}

---------------------------------------------------------------------------
-- What goes on a weapon. On Forever a poison and a stone hold together on
-- the same weapon (Blizzard's Rogue deep dive); in Classic one replaced the
-- other. Ids collected by other Forever addons (OmnyForever, 1.60.1).
---------------------------------------------------------------------------
-- Poisons, best rank first. The first kind carried is offered until the
-- player has put another one on that weapon.
ns.POISONS = {
    { key = "instant", items = { 8928, 8927, 8926, 6950, 6949, 6947 }, enchants = { 323, 324, 325, 623, 624, 625 } },
    { key = "deadly", items = { 20844, 8985, 8984, 2893, 2892 }, enchants = { 7, 8, 626, 627, 2630 } },
    { key = "wound", items = { 10922, 10921, 10920, 10918 }, enchants = { 703, 704, 705, 706 } },
    { key = "crippling", items = { 3776, 3775 }, enchants = { 22, 603 } },
    { key = "mindNumbing", items = { 9186, 6951, 5237 }, enchants = { 35, 23, 643 } },
    { key = "sebacious", items = { 217345 }, enchants = { 7254 } },
    { key = "numbing", items = { 217346 }, enchants = { 7255 } },
    { key = "atrophic", items = { 217347 }, enchants = { 7256 } },
    { key = "occult", items = { 234444, 226374 }, enchants = { 7542, 7651 } },
}
-- Enchantment id on the weapon -> what it is, and which poison.
ns.COATINGS, ns.POISON_OF = {}, {}
for _, poison in ipairs(ns.POISONS) do
    for _, id in ipairs(poison.enchants) do ns.COATINGS[id], ns.POISON_OF[id] = "poison", poison.key end
end
for _, id in ipairs({ 40, 13, 14, 483, 1643, 2506, 2684, 7098,            -- sharpening stones
    19, 20, 21, 484, 1703,                                                -- weightstones
    25, 26, 2623, 2624, 2625, 2626, 2627, 2628, 2629, 2685 }) do          -- oils: same place as a stone
    ns.COATINGS[id] = "stone"
end

-- Weapon types (item subclass) a stone goes on.
local EDGED = { [0] = true, [1] = true, [6] = true, [7] = true, [8] = true, [15] = true }      -- axes, polearms, swords, daggers
local BLUNT = { [4] = true, [5] = true, [10] = true, [13] = true }                             -- maces, staves, fist weapons
local MELEE = {}
for _, types in ipairs({ EDGED, BLUNT }) do for id in pairs(types) do MELEE[id] = true end end
-- Best first: the first one carried that fits is the one shown. Consecrated
-- Sharpening Stone is left out: it only helps against the undead.
ns.STONES = {
    { item = 18262, enchant = 2506, fits = MELEE }, { item = 287980, enchant = 2506, fits = MELEE },     -- Elemental
    { item = 211845, enchant = 7098, fits = MELEE },                                                     -- Blackfathom
    { item = 12404, enchant = 1643, fits = EDGED }, { item = 7964, enchant = 483, fits = EDGED },        -- Dense, Solid
    { item = 2871, enchant = 14, fits = EDGED }, { item = 2863, enchant = 13, fits = EDGED },            -- Heavy, Coarse
    { item = 2862, enchant = 40, fits = EDGED }, { item = 287978, enchant = 40, fits = EDGED },          -- Rough
    { item = 12643, enchant = 1703, fits = BLUNT }, { item = 7965, enchant = 484, fits = BLUNT },        -- the same weightstones
    { item = 3241, enchant = 21, fits = BLUNT }, { item = 3240, enchant = 20, fits = BLUNT },
    { item = 3239, enchant = 19, fits = BLUNT },
}

-- Reverse map: any rank id -> spell key.
ns.SPELL_BY_ID = {}
for key, def in pairs(S) do
    for _, id in ipairs(def.ids) do ns.SPELL_BY_ID[id] = key end
end

---------------------------------------------------------------------------
-- Auras.
--   unit     "player" (helpful) or "target" (harmful, mine only)
--   ids      aura spell ids
--   cast     spell key whose successful cast applies it (timer model)
--   dur      seconds, or function(cp, T) for the timer model
--   finisher true when the cast consumes combo points
--   icon     spell id used for the placeholder icon (defaults to ids[#ids])
---------------------------------------------------------------------------
local A = {}
ns.AURAS = A
local function aura(key, def)
    def.key = key
    A[key] = def
end

-- Maintenance tiles (fixed slots, in this order)
aura("snd", { unit = "player", ids = { 5171, 6774 }, cast = "sliceAndDice", finisher = true, tile = 1,
    dur = function(cp, T) return (6 + 3 * cp) * (1 + 0.15 * (T.improvedSliceAndDice or 0)) end })
aura("venom", { unit = "player", ids = { 1310703 }, cast = "shank", tile = 2, dur = 6, icon = 1329328, talent = "venom" })
aura("rupture", { unit = "target", ids = { 1943, 8639, 8640, 11273, 11274, 11275 }, cast = "rupture", finisher = true, tile = 3,
    dur = function(cp, T) return 6 + 2 * cp + 6 * (T.bloodSplatter or 0) end })
aura("garrote", { unit = "target", ids = { 703, 8631, 8632, 8633, 11289, 11290 }, cast = "garrote", tile = 4,
    dur = function(_, T) return 18 + 9 * (T.bloodSplatter or 0) end })
aura("hemorrhage", { unit = "target", ids = { 16511 }, cast = "hemorrhage", tile = 5, dur = 15 })
aura("deathMark", { unit = "target", ids = { 1316709, 1325756, 1325757, 1325758 }, cast = "deathMark", finisher = true, tile = 6, dur = 6 })
aura("exposeArmor", { unit = "target", ids = { 8647, 8649, 8650, 11197, 11198 }, cast = "exposeArmor", finisher = true, tile = 7, dur = 30 })
aura("poison", { unit = "target", tile = 8, icon = 25349, stacks = true,
    ids = { 2818, 2819, 11353, 11354, 25349,       -- Deadly Poison
            13218, 13222, 13223, 13224,            -- Wound Poison
            3409, 11201,                           -- Crippling Poison
            5760, 8692, 11398 } })                 -- Mind-numbing Poison

-- Active buffs (flow row, shown only while up)
aura("bladeFlurry", { unit = "player", ids = { 13877 }, cast = "bladeFlurry", dur = 15, flow = "buffs" })
aura("adrenalineRush", { unit = "player", ids = { 13750 }, cast = "adrenalineRush", dur = 15, flow = "buffs" })
aura("coldBlood", { unit = "player", ids = { 14177 }, cast = "coldBlood", dur = 60, flow = "buffs" })
aura("evasion", { unit = "player", ids = { 5277 }, cast = "evasion", dur = 15, flow = "buffs" })
aura("sprint", { unit = "player", ids = { 2983, 8696, 11305 }, cast = "sprint", dur = 15, flow = "buffs" })
aura("ghostly", { unit = "player", ids = { 14278, 1329326 }, cast = "ghostlyStrike", dur = 7, flow = "buffs" })
aura("bootKnife", { unit = "player", ids = { 1329285 }, flow = "buffs", talent = "bootKnife" })
aura("remorseless", { unit = "player", ids = { 14143 }, flow = "buffs", talent = "remorselessAttacks" })

aura("bloodFury", { unit = "player", ids = { 20572 }, cast = "bloodFury", dur = 15, flow = "buffs" })
aura("berserking", { unit = "player", ids = { 20554 }, cast = "berserking", dur = 15, flow = "buffs" })
aura("elunesLight", { unit = "player", ids = { 1259799 }, cast = "elunesLight", dur = 15, flow = "buffs" })
aura("eureka", { unit = "player", ids = { 1259812 }, cast = "eureka", dur = 8, flow = "buffs" })
aura("stoneform", { unit = "player", ids = { 20594 }, cast = "stoneform", dur = 8, flow = "buffs" })

-- Crowd control on the target (flow row)
aura("kidneyShot", { unit = "target", ids = { 408, 8643 }, cast = "kidneyShot", finisher = true, flow = "cc",
    dur = function(cp) return 1 + cp end })
aura("cheapShot", { unit = "target", ids = { 1833 }, cast = "cheapShot", dur = 4, flow = "cc" })
aura("gouge", { unit = "target", ids = { 1776, 1777, 8629, 11285, 11286 }, cast = "gouge", flow = "cc",
    dur = function(_, T) return 4 + 0.5 * (T.improvedGouge or 0) end })
aura("blind", { unit = "target", ids = { 2094 }, cast = "blind", dur = 10, flow = "cc" })
local SAP = { [6770] = 25, [2070] = 35, [11297] = 45 }
aura("sap", { unit = "target", ids = { 6770, 2070, 11297 }, cast = "sap", flow = "cc", dur = function(_, _, id) return SAP[id] or 45 end })
aura("kickSilence", { unit = "target", ids = { 18425 }, flow = "cc" })
aura("riposteDisarm", { unit = "target", ids = { 14251 }, cast = "riposte", dur = 6, flow = "cc" })

ns.TILE_ORDER = { "snd", "venom", "rupture", "garrote", "hemorrhage", "deathMark", "exposeArmor", "poison" }

---------------------------------------------------------------------------
-- Themes (accent colours)
---------------------------------------------------------------------------
ns.THEMES = {
    venom        = { label = "Venom",        accent = { 0.62, 0.92, 0.26 }, energy = { 0.98, 0.86, 0.22 } },
    assassination = { label = "Assassination", accent = { 0.36, 0.86, 0.42 }, energy = { 0.98, 0.86, 0.22 } },
    combat       = { label = "Combat",       accent = { 1.00, 0.66, 0.18 }, energy = { 0.99, 0.84, 0.20 } },
    subtlety     = { label = "Subtlety",     accent = { 0.68, 0.50, 1.00 }, energy = { 0.98, 0.86, 0.26 } },
    classic      = { label = "Classic",      accent = { 1.00, 0.96, 0.41 }, energy = { 1.00, 0.90, 0.20 } },
    blood        = { label = "Blood",        accent = { 0.95, 0.27, 0.24 }, energy = { 0.98, 0.80, 0.22 } },
}
ns.THEME_ORDER = { "venom", "assassination", "combat", "subtlety", "classic", "blood" }

---------------------------------------------------------------------------
-- Builds. Detected from talents; each one says which tiles are maintained,
-- the builder shown on the energy bar and the combo points to finish at.
-- T: talent ranks (0 when absent). points: per-tree estimate.
---------------------------------------------------------------------------
local function has(T, key) return (T[key] or 0) > 0 end

ns.BUILDS = {
    {   key = "subDeathMark", label = "Subtlety - Death Mark", theme = "subtlety",
        match = function(T) return has(T, "deathMark") end,
        builder = function(T) return has(T, "hemorrhage") and "hemorrhage" or "backstab" end,
        finisher = "deathMark", finisherAt = 5,
        tiles = { snd = true, rupture = true, garrote = true, hemorrhage = true, deathMark = true },
        note = "Death Mark 5 pts, Rupture 3 pts, Garrote via Ghostly Strike" },
    {   key = "asnMutilate", label = "Assassination - Mutilate", theme = "assassination",
        match = function(T) return has(T, "mutilate") end,
        builder = function() return "mutilate" end,
        finisher = "eviscerate", finisherAt = 5,
        tiles = { snd = true, venom = true, garrote = true, poison = "poison", rupture = "bleed" } },
    {   key = "combatVenom", label = "Combat - Venom", theme = "venom",
        match = function(T) return has(T, "venom") and (has(T, "bladeFlurry") or has(T, "hackAndSlash") or has(T, "flawlessExecution")) end,
        builder = function(T, daggers) return (daggers and has(T, "puncturingWounds")) and "backstab" or "sinisterStrike" end,
        finisher = "eviscerate", finisherAt = 5,
        tiles = { snd = true, venom = true, garrote = true, poison = "poison" } },
    {   key = "hemoSealFate", label = "Subtlety - Hemorrhage / Seal Fate", theme = "subtlety",
        match = function(T) return has(T, "hemorrhage") end,
        builder = function() return "hemorrhage" end,
        finisher = "eviscerate", finisherAt = 5,
        tiles = { snd = true, rupture = true, garrote = true, hemorrhage = true, venom = "venom" } },
    {   key = "combatDaggers", label = "Combat - Backstab", theme = "combat",
        match = function(T, daggers) return daggers and has(T, "puncturingWounds") and (has(T, "bladeFlurry") or has(T, "adrenalineRush")) end,
        builder = function() return "backstab" end,
        finisher = "eviscerate", finisherAt = 4,     -- Puncturing Wounds: extra points, finish at 4
        tiles = { snd = true, garrote = true, venom = "venom" } },
    {   key = "combatSwords", label = "Combat - Sinister Strike", theme = "combat",
        match = function(T) return has(T, "bladeFlurry") or has(T, "adrenalineRush") or has(T, "hackAndSlash") end,
        builder = function() return "sinisterStrike" end,
        finisher = "eviscerate", finisherAt = 5,
        tiles = { snd = true, garrote = true, venom = "venom" } },
    {   key = "generic", label = "Rogue", theme = "classic",
        match = function() return true end,
        builder = function(T, daggers) return (daggers and has(T, "puncturingWounds")) and "backstab" or "sinisterStrike" end,
        finisher = "eviscerate", finisherAt = 5,
        tiles = { snd = true, garrote = true, venom = "venom", rupture = "bleed", hemorrhage = "hemo" } },
}

-- Mutilate hits half as hard again on a poisoned target: asked for, the poison
-- on the target is watched like an effect to maintain.
function ns.WatchPoison()
    return ns.db.glow.mutilatePoison and ns.KnownSpell("mutilate") ~= nil
end
-- Poisons that leave nothing on the target.
ns.FLEETING_POISONS = { instant = true }

-- Conditional tile rules used above.
ns.TILE_RULES = {
    venom = function(T) return has(T, "venom") end,
    hemo = function(T) return has(T, "hemorrhage") end,
    -- Only with a poison that leaves something on the target.
    poison = function() return ns.poisonLasts ~= false or ns.WatchPoison() end,
    -- Rupture is worth maintaining with Blood Splatter or Serrated Blades,
    -- unless Flawless Execution makes Eviscerate the better spender.
    bleed = function(T) return (has(T, "bloodSplatter") or has(T, "serratedBlades")) and not has(T, "flawlessExecution") end,
}

-- Tiles that pulse when missing in combat (the others only dim).
ns.TILE_MAINTAIN = { snd = true, rupture = true, hemorrhage = true }
