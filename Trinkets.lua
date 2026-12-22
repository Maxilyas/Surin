-- Surin: which trinket to change between two fights. A trinket that was used
-- and has a long wait ahead makes room for another one; once it is ready
-- again, it is offered back. Only the choice is made here: the markers are in
-- Reminders.lua.
--
-- No list to fill in. The one offered is the trinket the player last put in
-- its place (which may be a passive one), else the best on-use trinket that
-- is ready in the bags.
local ADDON, ns = ...

local Call, Num, Bool = ns.Call, ns.Num, ns.Bool

local trinkets = {}
ns.trinkets = trinkets

local SLOTS = { 13, 14 }
local SPENT = 60              -- worth changing: more seconds than this before it can be used again
local READY = 30              -- counts as ready: putting a trinket on locks it for 30 s anyway (Classic)
local PAUSE = 120             -- a trinket the game refused to put on is left aside for that long
local ANSWER = 1.5            -- time given to the game to put one on
local LAST_BAG = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
local BIND_NONE = 0
local RIDING = { [11122] = true }       -- Carrot on a Stick: not worn for the fights

---------------------------------------------------------------------------
-- Memory of this character: ns.db.trinketMemory (not a setting)
--   main[slot]   the trinket to put back once it is ready
--   after[item]  the trinket last put in its place
--   skip[item]   never offered (right click)
---------------------------------------------------------------------------
local function memory()
    local m = ns.db.trinketMemory
    if type(m) ~= "table" then m = {} ns.db.trinketMemory = m end
    for _, part in ipairs({ "main", "after", "skip" }) do
        if type(m[part]) ~= "table" then m[part] = {} end
    end
    return m
end

---------------------------------------------------------------------------
-- What is worn, what is carried
---------------------------------------------------------------------------
local function wornIn(slot)
    return Num(Call(GetInventoryItemID, "player", slot))
end
local function isWorn(itemID)
    return wornIn(13) == itemID or wornIn(14) == itemID
end

-- Seconds before it can be used: 0 when ready, nil when the game hides it.
local function wait(itemID)
    local start, duration, held = ns.ReadItemCooldown({ itemID = itemID })
    if held then return math.huge end
    if not (start and duration) then return nil end
    if start <= 0 or duration <= 0 then return 0 end
    return math.max(0, start + duration - GetTime())
end

local carried, stale = {}, true         -- [item] = { use, level, minLevel }
local kinds = {}                        -- [item] = is it a trinket?

local function isTrinket(itemID)
    if kinds[itemID] == nil then
        local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        local _, _, _, equip = Call(getInstant, itemID)
        equip = ns.Plain(equip)
        if type(equip) ~= "string" then return false end
        kinds[itemID] = equip == "INVTYPE_TRINKET"
    end
    return kinds[itemID]
end

local function scan()
    carried, stale = {}, false
    local bags = C_Container
    if not (bags and bags.GetContainerNumSlots and bags.GetContainerItemID) then return end
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    for bag = 0, LAST_BAG do
        for slot = 1, Num(Call(bags.GetContainerNumSlots, bag)) or 0 do
            local itemID = Num(Call(bags.GetContainerItemID, bag, slot))
            if itemID and isTrinket(itemID) then
                local name, _, _, level, minLevel, _, _, _, _, _, _, _, _, bind = Call(getInfo, itemID)
                if not ns.Present(name) then
                    -- Not loaded yet: asked for, and looked at again.
                    stale = true
                    Call(C_Item and C_Item.RequestLoadItemDataByID, itemID)
                else
                    -- One that would become soulbound is left to the player.
                    local info = Call(bags.GetContainerItemInfo, bag, slot)
                    local bound = type(info) == "table" and Bool(info.isBound)
                    if not (type(info) == "table" and bound == false and Num(bind) ~= BIND_NONE) then
                        carried[itemID] = { use = ns.ItemSpell(itemID) ~= nil, level = Num(level) or 0, minLevel = Num(minLevel) or 0 }
                    end
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Learning from what the player puts on
---------------------------------------------------------------------------
local worn = {}

local function look()
    local m = memory()
    for _, slot in ipairs(SLOTS) do
        local before, now = worn[slot], wornIn(slot)
        if now and now ~= before then
            worn[slot] = now
            if now == m.main[slot] then
                m.main[slot] = nil                          -- it is back
            elseif before and not isWorn(before) then       -- else the two slots traded places
                local left = 0                              -- a passive one never waits
                if ns.ItemSpell(before) then left = wait(before) end
                if not left then
                    -- hidden: nothing to learn
                elseif left > SPENT then
                    if not RIDING[now] then m.after[before] = now end
                    if not m.main[slot] then m.main[slot] = before end
                else
                    m.main[slot] = nil                      -- the player chose something else
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- What to offer
---------------------------------------------------------------------------
local paused = {}             -- [item] = until when
local asked                   -- { item, slot, at }: the click waiting for the game
trinkets.forbidden = false    -- the game does not let an addon do it

local function itemName(itemID)
    local name = C_Item and C_Item.GetItemNameByID and ns.Plain(Call(C_Item.GetItemNameByID, itemID))
    return type(name) == "string" and name or ("#" .. tostring(itemID))
end
trinkets.Name = itemName

local function checkAnswer()
    if not asked or GetTime() < asked.at + ANSWER then return end
    if not isWorn(asked.item) and not trinkets.forbidden then
        paused[asked.item] = GetTime() + PAUSE
        ns.Print(string.format(ns.L.TRINKET_REFUSED, itemName(asked.item)))
    end
    asked = nil
end

-- Returns { [13] = { item, out, back }, [14] = ... }: item to put on instead
-- of out; back when it is the usual one that is ready again.
function trinkets.Wanted()
    local offers = {}
    if ns.InCombat() or Bool(Call(UnitIsDeadOrGhost, "player")) then return offers end
    checkAnswer()
    if stale then scan() end
    local m, level, taken = memory(), Num(Call(UnitLevel, "player")) or 0, {}

    local function allowed(itemID)
        local item = carried[itemID]
        if not item or taken[itemID] or m.skip[itemID] or item.minLevel > level or isWorn(itemID) then return false end
        if paused[itemID] and GetTime() < paused[itemID] then return false end
        if not item.use then return true end
        local left = wait(itemID)
        return left ~= nil and left <= READY
    end
    local function best()
        local found
        for itemID, item in pairs(carried) do
            if item.use and allowed(itemID) then
                local other = found and carried[found]
                if not other or item.level > other.level or (item.level == other.level and itemID < found) then found = itemID end
            end
        end
        return found
    end
    local function offer(slot, itemID, back)
        taken[itemID] = true
        offers[slot] = { item = itemID, out = wornIn(slot), back = back }
    end

    for _, slot in ipairs(SLOTS) do
        local main = m.main[slot]
        if main and allowed(main) then offer(slot, main, true) end
    end
    for _, slot in ipairs(SLOTS) do
        local now = wornIn(slot)
        if now and not offers[slot] and ns.ItemSpell(now) and (wait(now) or 0) > SPENT then
            local learned = m.after[now]
            local pick = learned and allowed(learned) and learned or best()
            if pick then offer(slot, pick, false) end
        end
    end
    return offers
end

---------------------------------------------------------------------------
-- What the player answers
---------------------------------------------------------------------------
function trinkets.Equip(slot, itemID)
    if ns.InCombat() or trinkets.forbidden then return end
    asked = { item = itemID, slot = slot, at = GetTime() }
    Call((C_Item and C_Item.EquipItemByName) or EquipItemByName, itemID, slot)
    if C_Timer and C_Timer.After then
        C_Timer.After(ANSWER + 0.1, ns.Guard("trinketAnswer", ns.modules.poisons.Update))
    end
end

function trinkets.Skip(itemID)
    memory().skip[itemID] = true
    ns.Print(string.format(ns.L.TRINKET_SKIPPED, itemName(itemID)))
end
function trinkets.AnySkipped() return next(memory().skip) ~= nil end
function trinkets.ForgetSkipped() memory().skip = {} end

-- One on-use trinket, carried or else worn, for the drawing in the options
-- window and while the HUD is being moved.
function trinkets.Sample()
    if stale and not ns.InCombat() then scan() end
    local found
    for itemID, item in pairs(carried) do
        if item.use and (not found or item.level > carried[found].level) then found = itemID end
    end
    for _, slot in ipairs(SLOTS) do
        local now = not found and wornIn(slot)
        if now and ns.ItemSpell(now) then found = now end
    end
    return found
end

-- The game says so when an addon calls something it may not.
local function refused(addon)
    if ns.Plain(addon) ~= ADDON or not asked or trinkets.forbidden then return end
    trinkets.forbidden, asked = true, nil
    ns.Print(ns.L.TRINKET_FORBIDDEN)
end

ns.Listen("INIT", function()
    look()
    ns.On("PLAYER_EQUIPMENT_CHANGED", function() stale = true look() end)
    ns.On("BAG_UPDATE_DELAYED", function() stale = true end)
    ns.On("ADDON_ACTION_FORBIDDEN", refused)
    ns.On("ADDON_ACTION_BLOCKED", refused)
end)

-- /surin diag: each trinket as the game gives it, and what Surin makes of it.
ns.Listen("DIAG", function()
    local m = memory()
    local function describe(itemID)
        local left = wait(itemID)
        return string.format("%s (%d, %s, %s)", itemName(itemID), itemID, ns.ItemSpell(itemID) and "on use" or "passive",
            left == nil and "wait hidden" or left == 0 and "ready" or math.floor(math.min(left, 99999)) .. " s")
    end
    local offers = trinkets.Wanted()
    for _, slot in ipairs(SLOTS) do
        local now, offer = wornIn(slot), offers[slot]
        ns.Print("Trinket " .. slot - 12 .. ": " .. (now and describe(now) or "none")
            .. (offer and ", offered: " .. describe(offer.item) or "")
            .. (m.main[slot] and ", to put back: " .. itemName(m.main[slot]) or ""))
    end
    local list = {}
    for itemID in pairs(carried) do list[#list + 1] = describe(itemID) .. (m.skip[itemID] and " never offered" or "") end
    table.sort(list)
    ns.Print("Trinkets in the bags: " .. (#list > 0 and table.concat(list, "; ") or "none")
        .. (trinkets.forbidden and "  (the game forbids the click)" or ""))
end)
