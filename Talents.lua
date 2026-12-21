-- Surin: what the character knows. Talent ranks (trait nodes on Forever),
-- known spell ranks, the detected build and the per-build settings.
local _, ns = ...

local Call, Num, Bool = ns.Call, ns.Num, ns.Bool

ns.talents = {}          -- key -> rank (0 when absent)
ns.treePoints = { assassination = 0, combat = 0, subtlety = 0 }
ns.known = {}            -- spell key -> highest known rank id
ns.talentsExact = false  -- true when ranks came from the trait API

---------------------------------------------------------------------------
-- Talent ranks. Forever keeps talents as trait nodes (C_Traits); the classic
-- GetTalentInfo functions are not on this client.
---------------------------------------------------------------------------
local function activeConfigID()
    if C_ClassTalents and C_ClassTalents.GetActiveConfigID then
        local id = Num(Call(C_ClassTalents.GetActiveConfigID))
        if id then return id end
    end
    local SI = C_SpecializationInfo
    if SI and SI.GetCombatConfigIDForSpecGroup then
        local group = (SI.GetActiveSpecGroup and Num(Call(SI.GetActiveSpecGroup))) or 1
        local id = Num(Call(SI.GetCombatConfigIDForSpecGroup, group))
        if id then return id end
    end
    return nil
end

local function readTraitRanks()
    local T = C_Traits
    if not (T and T.GetConfigInfo and T.GetTreeNodes and T.GetNodeInfo and T.GetEntryInfo and T.GetDefinitionInfo) then
        return nil
    end
    local configID = activeConfigID()
    if not configID then return nil end
    local config = Call(T.GetConfigInfo, configID)
    if type(config) ~= "table" or type(config.treeIDs) ~= "table" then return nil end

    local bySpell, count = {}, 0
    for _, treeID in ipairs(config.treeIDs) do
        local nodes = Call(T.GetTreeNodes, treeID)
        if type(nodes) == "table" then
            for _, nodeID in ipairs(nodes) do
                local node = Call(T.GetNodeInfo, configID, nodeID)
                if type(node) == "table" then
                    local rank = Num(node.activeRank) or Num(node.currentRank) or 0
                    local entryID
                    if type(node.activeEntry) == "table" then entryID = Num(node.activeEntry.entryID) end
                    if not entryID and type(node.entryIDs) == "table" then entryID = Num(node.entryIDs[1]) end
                    if entryID then
                        local entry = Call(T.GetEntryInfo, configID, entryID)
                        local definitionID = type(entry) == "table" and Num(entry.definitionID)
                        local definition = definitionID and Call(T.GetDefinitionInfo, definitionID)
                        local spellID = type(definition) == "table" and Num(definition.spellID)
                        if spellID then
                            bySpell[spellID] = rank
                            count = count + 1
                        end
                    end
                end
            end
        end
    end
    if count == 0 then return nil end
    return bySpell
end

local function knowsID(id)
    if C_SpellBook and C_SpellBook.IsSpellKnown and Bool(Call(C_SpellBook.IsSpellKnown, id)) then return true end
    if IsPlayerSpell and Bool(Call(IsPlayerSpell, id)) then return true end
    if IsSpellKnown and Bool(Call(IsSpellKnown, id)) then return true end
    return false
end
ns.KnowsSpellID = knowsID

local function refreshTalents()
    local ranks = ns.talents
    for k in pairs(ranks) do ranks[k] = nil end
    local points = ns.treePoints
    points.assassination, points.combat, points.subtlety = 0, 0, 0

    local bySpell = readTraitRanks()
    ns.talentsExact = bySpell ~= nil
    for key, spellID in pairs(ns.TALENTS) do
        local rank
        if bySpell then
            rank = bySpell[spellID] or 0
        else
            -- No trait data: a known talent spell counts as one point.
            rank = knowsID(spellID) and 1 or 0
        end
        ranks[key] = rank
        local tree = ns.TALENT_TREE[key]
        if tree then points[tree] = points[tree] + rank end
    end
end

---------------------------------------------------------------------------
-- Known spells: the highest known rank of each tracked spell.
---------------------------------------------------------------------------
local function refreshKnown()
    local known = ns.known
    for k in pairs(known) do known[k] = nil end
    for key, def in pairs(ns.SPELLS) do
        for i = #def.ids, 1, -1 do
            if knowsID(def.ids[i]) then
                known[key] = def.ids[i]
                break
            end
        end
    end
end

function ns.KnownSpell(key)
    return ns.known[key]
end

---------------------------------------------------------------------------
-- Weapons: a dagger in the main hand decides Backstab builds.
---------------------------------------------------------------------------
local function mainHandIsDagger()
    local itemID = Num(Call(GetInventoryItemID, "player", 16))
    if not itemID then return false end
    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not getInstant then return false end
    local _, _, _, _, _, classID, subclassID = Call(getInstant, itemID)
    return Num(classID) == 2 and Num(subclassID) == 15
end

---------------------------------------------------------------------------
-- Trinkets: the on-use trinkets worn right now.
-- ns.trinkets[key] = { slot, key, order, itemID, spellID } (key: "trinket13")
-- A trinket without a "Use:" spell (passive) is left out.
---------------------------------------------------------------------------
ns.trinkets = {}
ns.trinketBySpell = {}        -- use spell id -> trinket key (casts)
ns.trinketsPending = false    -- an item whose data was not loaded yet

local function itemSpell(itemID)
    local getSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    if not getSpell then return nil end
    local _, spellID = Call(getSpell, itemID)
    return Num(spellID)
end

local function refreshTrinkets()
    local list, bySpell = ns.trinkets, ns.trinketBySpell
    for k in pairs(list) do list[k] = nil end
    for k in pairs(bySpell) do bySpell[k] = nil end
    ns.trinketsPending = false
    for _, slot in ipairs(ns.TRINKET_SLOTS) do
        local itemID = Num(Call(GetInventoryItemID, "player", slot.slot))
        if itemID then
            local spellID = itemSpell(itemID)
            if spellID then
                list[slot.key] = { slot = slot.slot, key = slot.key, order = slot.order, itemID = itemID, spellID = spellID }
                bySpell[spellID] = slot.key
            elseif C_Item and C_Item.IsItemDataCachedByID and Bool(Call(C_Item.IsItemDataCachedByID, itemID)) == false then
                -- Not loaded yet: its spell is read again once the data arrives.
                ns.trinketsPending = true
                if C_Item.RequestLoadItemDataByID then Call(C_Item.RequestLoadItemDataByID, itemID) end
            end
        end
    end
end

-- Is the icon of this trinket slot shown? Unticked in the Spells tab = never.
function ns.TrinketShown(key)
    if not ns.trinkets[key] then return false end
    return ns.BuildDB().spells[key] ~= false
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------
local function detectBuild()
    local T = ns.talents
    local daggers = ns.daggers
    for _, build in ipairs(ns.BUILDS) do
        if build.match(T, daggers) then return build end
    end
    return ns.BUILDS[#ns.BUILDS]
end

-- Per-build overrides table (created on demand).
function ns.BuildDB()
    local key = ns.build and ns.build.key or "generic"
    local builds = ns.db.builds
    local b = builds[key]
    if type(b) ~= "table" then b = {} builds[key] = b end
    if type(b.spells) ~= "table" then b.spells = {} end
    if type(b.tiles) ~= "table" then b.tiles = {} end
    if type(b.place) ~= "table" then b.place = {} end
    return b
end

-- Where the player put an item (edit mode). itemID: a spell key, "opener:"
-- .. key for the copies shown with the openers, "custom" .. id, or "tile:"
-- .. aura key. A place is { row, order, x, y, size }; nil = automatic.
function ns.GetPlace(itemID)
    return ns.BuildDB().place[itemID]
end
function ns.SetPlace(itemID, place)
    ns.BuildDB().place[itemID] = place
end
function ns.ResetPlaces()
    local b = ns.BuildDB()
    b.place = {}
end

function ns.FinisherAt()
    local forced = ns.db and ns.db.finisherAt or 0
    if forced >= 1 and forced <= 5 then return forced end
    local build = ns.build
    if not build then return 5 end
    -- Backstab with Puncturing Wounds often gives two points: finish at 4
    -- so none is wasted (Death Mark still wants 5).
    if ns.builderKey == "backstab" and (ns.talents.puncturingWounds or 0) > 0 and build.finisher ~= "deathMark" then
        return math.min(4, build.finisherAt)
    end
    return build.finisherAt
end

function ns.Theme()
    local key = ns.db.theme
    if key == "auto" or not ns.THEMES[key] then
        key = ns.build and ns.build.theme or "classic"
    end
    return ns.THEMES[key] or ns.THEMES.classic
end

-- Is this spell's icon shown? Player override first, else the default rule.
function ns.SpellShown(key)
    local def = ns.SPELLS[key]
    if not def or not ns.known[key] then return false end
    local override = ns.BuildDB().spells[key]
    if override ~= nil then return override and true or false end
    local rule = def.show
    if rule == "known" then return true end
    if type(rule) == "function" then return rule(ns.talents, ns.build) and true or false end
    return false
end

-- Is this maintenance tile shown?
function ns.TileShown(key)
    local def = ns.AURAS[key]
    if not def then return false end
    if def.talent and (ns.talents[def.talent] or 0) <= 0 then return false end
    if def.cast and not ns.known[def.cast] then return false end
    local override = ns.BuildDB().tiles[key]
    if override ~= nil then return override and true or false end
    local rule = ns.build and ns.build.tiles[key]
    if rule == true then return true end
    if type(rule) == "string" and ns.TILE_RULES[rule] then return ns.TILE_RULES[rule](ns.talents) and true or false end
    return false
end

---------------------------------------------------------------------------
-- Refresh on REBUILD (first listener: everything else reads the result),
-- and watch for changes that need a rebuild.
---------------------------------------------------------------------------
local function signature()
    local parts = {}
    for key in pairs(ns.SPELLS) do parts[#parts + 1] = key .. "=" .. tostring(ns.known[key] or 0) end
    for key in pairs(ns.TALENTS) do parts[#parts + 1] = key .. ":" .. tostring(ns.talents[key] or 0) end
    table.sort(parts)
    parts[#parts + 1] = ns.daggers and "D" or "d"
    for _, slot in ipairs(ns.TRINKET_SLOTS) do
        local t = ns.trinkets[slot.key]
        parts[#parts + 1] = slot.key .. "=" .. (t and (t.itemID .. ":" .. t.spellID) or "-")
    end
    return table.concat(parts, ",")
end

local lastSignature, lastBuildKey

local function refreshAll()
    refreshTalents()
    refreshKnown()
    ns.daggers = mainHandIsDagger()
    refreshTrinkets()
    ns.build = detectBuild()
    ns.builderKey = ns.build.builder(ns.talents, ns.daggers)
    lastSignature = signature()
end

ns.Listen("REBUILD", function()
    refreshAll()
    ns.ApplyLanguage()
    if ns.build.key ~= lastBuildKey then
        if lastBuildKey ~= nil or not ns.announced then
            ns.announced = true
            ns.Print(ns.L.BUILD_CHANGED .. " |cffffd060" .. ns.build.label .. "|r")
        end
        lastBuildKey = ns.build.key
    end
end)

-- Debounced check: rebuild only when the loadout really changed.
local checkQueued = false
local function checkLoadout()
    checkQueued = false
    if not ns.ready then return end
    local before = lastSignature
    refreshAll()
    if lastSignature ~= before then
        ns.RequestRebuild()
    end
end
local function queueCheck()
    if checkQueued then return end
    checkQueued = true
    if C_Timer and C_Timer.After then
        C_Timer.After(0.6, ns.Guard("loadout", checkLoadout))
    else
        checkLoadout()
    end
end
ns.QueueLoadoutCheck = queueCheck

for _, event in ipairs({
    "SPELLS_CHANGED", "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED", "TRAIT_CONFIG_LIST_UPDATED",
    "ACTIVE_TALENT_GROUP_CHANGED", "ACTIVE_COMBAT_CONFIG_CHANGED", "PLAYER_LEVEL_UP",
    "PLAYER_SPECIALIZATION_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE",
}) do
    ns.On(event, queueCheck)
end
ns.On("PLAYER_EQUIPMENT_CHANGED", function(slot)
    slot = Num(slot)
    if slot == nil or slot == 16 or slot == 17 or slot == 13 or slot == 14 then queueCheck() end
end)
-- A trinket's data arrived after it was first read.
ns.On("GET_ITEM_INFO_RECEIVED", function()
    if ns.trinketsPending then queueCheck() end
end)
