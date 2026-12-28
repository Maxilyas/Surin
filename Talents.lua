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
-- Racial abilities sit in another tab of the spellbook, which the functions
-- above may leave out.
local function inBook(id)
    return C_SpellBook and C_SpellBook.IsSpellInSpellBook and Bool(Call(C_SpellBook.IsSpellInSpellBook, id)) == true
end

local function refreshKnown()
    local known = ns.known
    for k in pairs(known) do known[k] = nil end
    for key, def in pairs(ns.SPELLS) do
        for i = #def.ids, 1, -1 do
            if knowsID(def.ids[i]) or (def.racial and inBook(def.ids[i])) then
                known[key] = def.ids[i]
                break
            end
        end
    end
end

-- What the player can cast and Surin does not follow by itself: the rest of the
-- spellbook, one entry for each name (its last rank). { id, name, texture }, in
-- its order.
local AUTO_ATTACK = 6603
function ns.OtherSpells()
    local book, out, had = C_SpellBook, {}, {}
    if not (book and book.GetNumSpellBookSkillLines and book.GetSpellBookSkillLineInfo and book.GetSpellBookItemInfo) then return out end
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
    local spellType = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell or 1
    for line = 1, Num(Call(book.GetNumSpellBookSkillLines)) or 0 do
        local info = Call(book.GetSpellBookSkillLineInfo, line)
        local first, count = info and Num(info.itemIndexOffset), info and Num(info.numSpellBookItems)
        if first and count and not info.shouldHide and not info.offSpecID then
            for slot = first + 1, first + count do
                local spell = Call(book.GetSpellBookItemInfo, slot, bank)
                local id = spell and Num(spell.spellID)
                local name = spell and ns.Plain(spell.name)
                if id and name and spell.itemType == spellType and not spell.isPassive and not spell.isOffSpec and id ~= AUTO_ATTACK
                    and not ns.SPELL_BY_ID[id] then
                    if not had[name] then
                        had[name] = { name = name, texture = ns.Plain(spell.iconID) }
                        out[#out + 1] = had[name]
                    end
                    had[name].id = id
                end
            end
        end
    end
    return out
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
-- Weapon poisons: do they leave a debuff on the target? Read from the
-- weapons' tooltips, by the poisons' names in the client's language.
-- ns.poisonLasts: false with Instant Poison only, or no poison at all;
-- unchanged when the tooltips cannot be read (hidden values).
---------------------------------------------------------------------------
ns.poisonLasts = true
local LASTING_POISONS = { 2818, 13218, 3409, 5760 }      -- Deadly, Wound, Crippling, Mind-numbing

local function weaponText(slot)
    local get = C_TooltipInfo and C_TooltipInfo.GetInventoryItem
    if not get then return "" end
    local parts = {}
    pcall(function()
        for _, line in ipairs(Call(get, "player", slot).lines) do
            local text = ns.Plain(line.leftText)
            if type(text) == "string" then parts[#parts + 1] = text end
        end
    end)
    return table.concat(parts, "\n")
end

-- Does the text name one of these spells? nil when no name is known.
local function namesOne(text, ids)
    local found
    for _, id in ipairs(ids) do
        local name = C_Spell and C_Spell.GetSpellName and ns.Plain(Call(C_Spell.GetSpellName, id))
        if type(name) == "string" and name ~= "" then
            if text:find(name, 1, true) then return true end
            found = false
        end
    end
    return found
end

local function refreshPoisons()
    if ns.Restriction() then return end
    local text = weaponText(16) .. "\n" .. weaponText(17)
    if not text:find("%S") then return end
    local lasts = namesOne(text, LASTING_POISONS)
    if lasts ~= nil then ns.poisonLasts = lasts end
end

---------------------------------------------------------------------------
-- Items: the on-use trinkets worn, the consumables carried and the extra
-- items the player listed. ns.items[key] = { key, kind, order, group,
-- itemID, spellID, slot, def } with kind "trinket" | "consumable" |
-- "custom". Keys: "trinket13" / "trinket14" (slot), the consumable kind
-- ("healingPotion"...), "item" .. id for an extra item.
---------------------------------------------------------------------------
ns.items = {}
ns.itemBySpell = {}           -- use spell id -> item key (casts)
ns.itemKeyByID = {}           -- item id -> item key (key labels, any rank)
ns.itemsPending = false       -- an item whose data was not loaded yet
ns.itemsHidden = false        -- the game hid the bag counts at the last look

local function itemSpell(itemID)
    local getSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    if not getSpell then return nil end
    local _, spellID = Call(getSpell, itemID)
    return Num(spellID)
end
ns.ItemSpell = itemSpell

-- An item whose data is not loaded yet is read again once it arrives.
local function waitFor(itemID)
    if C_Item and C_Item.IsItemDataCachedByID and Bool(Call(C_Item.IsItemDataCachedByID, itemID)) == false then
        ns.itemsPending = true
        if C_Item.RequestLoadItemDataByID then Call(C_Item.RequestLoadItemDataByID, itemID) end
    end
end

-- How many are in the bags: a number, or false when the game hides it.
local function bagCount(itemID)
    local getCount = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not getCount then return 0 end
    local n = Num(Call(getCount, itemID))
    if n == nil then
        ns.itemsHidden = true
        return false
    end
    return n
end

local function parseIDs(text)
    local list = {}
    for token in tostring(text or ""):gmatch("%d+") do
        local id = tonumber(token)
        if id and id > 0 then list[#list + 1] = id end
    end
    return list
end

local function refreshItems()
    local previous, list = ns.items, {}
    local bySpell, byID = ns.itemBySpell, ns.itemKeyByID
    for k in pairs(bySpell) do bySpell[k] = nil end
    for k in pairs(byID) do byID[k] = nil end
    ns.itemsPending, ns.itemsHidden = false, false
    local function add(item)
        list[item.key] = item
        bySpell[item.spellID] = item.key
        byID[item.itemID] = byID[item.itemID] or item.key
    end
    for _, slot in ipairs(ns.TRINKET_SLOTS) do
        local itemID = Num(Call(GetInventoryItemID, "player", slot.slot))
        if itemID then
            local spellID = itemSpell(itemID)
            if spellID then
                add({ key = slot.key, kind = "trinket", order = slot.order, group = slot.key, slot = slot.slot,
                    itemID = itemID, spellID = spellID })
            else
                waitFor(itemID)
            end
        end
    end
    for _, def in ipairs(ns.CONSUMABLES) do
        for _, id in ipairs(def.ids) do byID[id] = def.key end
        local chosen
        for _, id in ipairs(def.ids) do
            local count = bagCount(id)
            if count == false then
                -- Counts hidden right now: keep what was shown.
                chosen = previous[def.key] and previous[def.key].itemID
                break
            end
            if count > 0 then chosen = id break end
        end
        if chosen then
            local spellID = itemSpell(chosen)
            if spellID then
                add({ key = def.key, kind = "consumable", order = def.order, group = def.group, itemID = chosen,
                    spellID = spellID, def = def })
            else
                waitFor(chosen)
            end
        end
    end
    for index, id in ipairs(parseIDs(ns.db and ns.db.customItems)) do
        local key = "item" .. id
        local count = bagCount(id)
        local have = (count == false and previous[key] ~= nil) or (count and count > 0)
            or (C_Item and C_Item.IsEquippedItem and Bool(Call(C_Item.IsEquippedItem, id)) == true)
        if have and not list[key] then
            local spellID = itemSpell(id)
            if spellID then
                add({ key = key, kind = "custom", order = 100 + index, group = key, itemID = id, spellID = spellID })
            else
                waitFor(id)
            end
        end
    end
    ns.items = list
end

-- Is this item's icon shown? Unticked in the options = never; some kinds only
-- once ticked.
function ns.ItemShown(key)
    local item = ns.items[key]
    if not item then return false end
    local choice = ns.BuildDB().spells[key]
    if choice == nil then return not (item.def and item.def.show == "off") end
    return choice ~= false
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
-- "reminder:" .. kind for a reminder: the same place for every build.
local function placesOf(itemID)
    local kind = itemID:match("^reminder:(%a+)$")
    if not kind then return ns.BuildDB().place, itemID end
    if type(ns.db.reminderPlaces) ~= "table" then ns.db.reminderPlaces = {} end
    return ns.db.reminderPlaces, kind
end
function ns.GetPlace(itemID)
    local places, key = placesOf(itemID)
    return places[key]
end
function ns.SetPlace(itemID, place)
    local places, key = placesOf(itemID)
    places[key] = place
end
function ns.ResetPlaces()
    local b = ns.BuildDB()
    b.place = {}
    ns.db.reminderPlaces = {}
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
    parts[#parts + 1] = ns.StartingOut() and "S" or "s"
    parts[#parts + 1] = ns.poisonLasts and "P" or "p"
    local items = {}
    for key, item in pairs(ns.items) do items[#items + 1] = key .. "=" .. item.itemID .. ":" .. item.spellID end
    table.sort(items)
    parts[#parts + 1] = table.concat(items, ";")
    return table.concat(parts, ",")
end

local lastSignature, lastBuildKey

local function refreshAll()
    refreshTalents()
    refreshKnown()
    ns.daggers = mainHandIsDagger()
    refreshPoisons()
    refreshItems()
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
-- A poison applied to a weapon. Not in combat: every charge used says so too.
ns.Listen("INIT", function()
    ns.OnUnit("UNIT_INVENTORY_CHANGED", "player", function()
        if not ns.InCombat() then queueCheck() end
    end)
end)
-- A poison that wears off, or a tooltip that was not ready at login.
ns.Every(5, "poisons", function()
    if ns.InCombat() then return end
    local before = ns.poisonLasts
    refreshPoisons()
    if ns.poisonLasts ~= before then queueCheck() end
end)
-- An item's data arrived after it was first read.
ns.On("GET_ITEM_INFO_RECEIVED", function()
    if ns.itemsPending then queueCheck() end
end)
-- Consumables used up, looted or bought.
ns.On("BAG_UPDATE_DELAYED", queueCheck)
-- Bag counts hidden during a fight or a match: look again afterwards.
local function lookAgain()
    if ns.itemsHidden and not ns.Restriction() then queueCheck() end
end
ns.Listen("COMBAT", function(inCombat) if not inCombat then lookAgain() end end)
ns.Listen("RESTRICTION", lookAgain)
