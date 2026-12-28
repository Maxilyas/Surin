-- Surin: spell icon rows (rotation / burst, utility, openers).
--
-- What the game lets an addon read in combat about a cooldown: the flags
-- isEnabled, isActive and isOnGCD (never secret) and a duration object that
-- a Cooldown frame can draw. The start time and length themselves are
-- hidden. Each icon combines those flags with our own record of the
-- player's casts; the sweep comes from the duration object.
local _, ns = ...

local UI = ns.UI
local Call, Num, Bool, Present = ns.Call, ns.Num, ns.Bool, ns.Present
local GetTime = GetTime

local GCD_MAX = 1.6
local castAt = {}            -- spell key -> GetTime() of the last cast
local groupUse = {}          -- item cooldown group -> { at = GetTime(), itemID } of the last use
local rows = {}

---------------------------------------------------------------------------
-- Reading a cooldown
---------------------------------------------------------------------------
local function index(t, k) return t[k] end
local function field(t, k)
    local ok, v = pcall(index, t, k)
    if ok then return v end
    return nil
end

local function modelLength(def)
    if not def or not def.cd then return nil end
    local length = def.cd
    if def.cdMod then length = def.cdMod(length, ns.talents) end
    return length
end

-- Returns "ready" | "cooling" | "hold", plus readable start / duration.
local function cooldownState(key, id, def)
    local now = GetTime()
    if ns.demo then                                      -- a fight that does not exist: Demo.lua
        local at, length = ns.demo.used[key], modelLength(def)
        if at and length and now < at + length then return "cooling", at, length end
        return "ready"
    end
    local cast = castAt[key]
    local length = modelLength(def)
    local justCast = cast and length and (now - cast) < 0.4

    local info = C_Spell and C_Spell.GetSpellCooldown and Call(C_Spell.GetSpellCooldown, id)
    if Present(info) then
        local rawEnabled = field(info, "isEnabled")
        local active = Bool(field(info, "isActive"))
        local rawActive = field(info, "isActive")
        local onGCD = Bool(field(info, "isOnGCD"))
        local start, duration = Num(field(info, "startTime")), Num(field(info, "duration"))
        if not ns.IsSecret(rawEnabled) and rawEnabled == false then
            return "hold"
        end
        if start and duration then
            if duration > GCD_MAX and start + duration > now then
                return "cooling", start, duration
            end
            if justCast then return "cooling", cast, length end
            return "ready"
        end
        if Present(rawActive) and active ~= nil then
            if active == false then
                if justCast then return "cooling", cast, length end
                return "ready"
            end
            if onGCD == true and not justCast then return "ready" end
            if cast and length then return "cooling", cast, length end
            return "cooling"
        end
    end
    -- Nothing readable: our own record.
    if cast and length and now < cast + length then
        return "cooling", cast, length
    end
    return "ready"
end

-- Items (trinkets, consumables). The item's cooldown is read when the
-- game shows it (out of combat at least); when it is hidden, our own record
-- of the last use in the item's cooldown group is used (every potion shares
-- the potion cooldown), with the length learned from an earlier reading
-- (kept per item, account-wide).
local function learnedLengths()
    if type(SurinDB) ~= "table" then return {} end
    if type(SurinDB.itemCooldowns) ~= "table" then SurinDB.itemCooldowns = {} end
    return SurinDB.itemCooldowns
end

-- Returns start, duration, held (nil when hidden). held: used, but the
-- cooldown only starts later (a potion drunk in a fight, on some clients).
local function readItemCooldown(item)
    local start, duration, enabled
    if C_Item and C_Item.GetItemCooldown then
        start, duration, enabled = Call(C_Item.GetItemCooldown, item.itemID)
    elseif item.slot and GetInventoryItemCooldown then
        start, duration, enabled = Call(GetInventoryItemCooldown, "player", item.slot)
    end
    local held = not ns.IsSecret(enabled) and (enabled == false or enabled == 0)
    return Num(start), Num(duration), held
end
ns.ReadItemCooldown = readItemCooldown

-- A kind of item that blocks others for a while (def.locks): the last use of
-- one of them, whichever.
local lockedBy

local function itemState(item)
    local now = GetTime()
    if ns.demo then
        local at = ns.demo.used[item.key]
        if at then return "cooling", at, 120 end
        return "ready"
    end
    local use = groupUse[item.group]
    local cast = use and use.at
    -- A trinket's use only counts for the trinket worn then (not after a swap).
    if use and item.kind == "trinket" and use.itemID ~= item.itemID then cast = nil end
    local lengths = learnedLengths()
    local start, duration, held = readItemCooldown(item)
    if held then return "cooling" end
    if start and duration then
        if duration > GCD_MAX and start > 0 and start + duration > now then
            -- Learned only from a use in the item's own group, read right
            -- then (another trinket's use may lock one for a shorter while).
            if cast and math.abs(start - cast) < 1.5 then lengths[item.itemID] = duration end
            return "cooling", start, duration
        end
        return "ready"
    end
    local length = lengths[item.itemID] or (use and lengths[use.itemID])
    if cast and length and now < cast + length then return "cooling", cast, length end
    local locks = item.def and item.def.locks
    if locks and lockedBy and lockedBy.key ~= item.key and now < lockedBy.at + locks then return "cooling", lockedBy.at, locks end
    if cast and not length and ns.state.combat then
        -- Used in this fight, length still unknown: cooling until the game
        -- shows the real value again.
        return "cooling"
    end
    return "ready"
end

local function itemTexture(item)
    local texture = C_Item and C_Item.GetItemIconByID and Call(C_Item.GetItemIconByID, item.itemID)
    if not Present(texture) and item.slot and GetInventoryItemTexture then
        texture = Call(GetInventoryItemTexture, "player", item.slot)
    end
    if Present(texture) then return texture end
    return nil
end

local function setItemTexture(icon, item)
    icon.iconTexture = nil
    local texture = itemTexture(item)
    if texture and pcall(icon.icon.SetTexture, icon.icon, texture) then icon.iconTexture = texture end
end

-- Thistle Tea when the energy is almost empty. The energy is hidden in combat:
-- the game compares it itself and gives the opacity of the halo, which is why
-- it is steady and not the usual pulsing highlight.
local function updateTea(icon, cdState, look)
    local state, halo = ns.state, icon.teaHalo
    local alpha = nil
    if ns.db.glow.tea and cdState == "ready" and look == "ready" and state.combat and state.hostile then alpha = ns.EnergyLowAlpha() end
    if alpha == nil then
        if halo then halo:Hide() end
        return
    end
    if not halo then
        halo = CreateFrame("Frame", nil, icon.over)
        halo:SetAllPoints(icon)
        halo:SetFrameLevel(icon.over:GetFrameLevel() + 2)
        halo.halo = UI.Halo(halo, icon)
        icon.teaHalo = halo
    end
    halo.halo:Layout(UI.HaloSize(icon.iconSize or 32))
    halo.halo:Paint(UI.HighlightColor())
    if not pcall(halo.SetAlpha, halo, alpha) then halo:SetAlpha(0) end
    halo:Show()
end

local function updateItem(icon, force)
    -- A consumable used up in a fight: the next one carried takes over.
    local current = ns.items[icon.key]
    if current and current ~= icon.item and current.kind == "consumable" and icon.item.kind == "consumable" then
        icon.item = current
        icon.spellID = current.spellID
        setItemTexture(icon, current)
        force = true
    end
    local item = icon.item
    local cdState, start, duration = itemState(item)
    if cdState ~= icon.cdState or force then
        icon.cdState = cdState
        if cdState == "cooling" and start and duration then
            icon:SetCooldownNumbers(start, duration)
        else
            ns.Method(icon.cd, "Clear")
        end
    end
    local usable
    if C_Item and C_Item.IsUsableItem then usable = Bool(Call(C_Item.IsUsableItem, item.itemID)) end
    local count
    if item.kind ~= "trinket" then
        -- How many are left, in the corner (the game may hide the number:
        -- the text takes it as it is).
        local getCount = (C_Item and C_Item.GetItemCount) or GetItemCount
        local raw = getCount and Call(getCount, item.itemID)
        if Present(raw) then pcall(icon.label.SetFormattedText, icon.label, "%d", raw) end
        count = Num(raw)
    end
    local look = "ready"
    if cdState == "cooling" then
        look = "cooling"
    elseif usable == false or count == 0 then
        look = "unusable"
    end
    icon:SetLook(look)
    local r, g, b = UI.ThemeAccent()
    if look == "ready" then
        icon:SetBorderColor(r * 0.55, g * 0.55, b * 0.55, 1)
    else
        icon:SetBorderColor(0, 0, 0, 1)
    end
    icon:SetGlow(false)
    if icon.key == "thistleTea" then updateTea(icon, cdState, look) end
end

-- Is this spell off cooldown right now? (used by the alerts)
function ns.SpellReady(key)
    local id = ns.KnownSpell(key)
    if not id then return false end
    return cooldownState(key, id, ns.SPELLS[key]) == "ready"
end

-- Is Kick worth lighting up for the target's cast: ready, and close enough if
-- the player asked for that. A range that the game hides counts as close.
function ns.CanInterrupt()
    if not ns.SpellReady("kick") then return false end
    if ns.demo or not ns.db.glow.interruptNear or not (C_Spell and C_Spell.IsSpellInRange) then return true end
    local reach = Call(C_Spell.IsSpellInRange, ns.KnownSpell("kick"), "target")
    return ns.IsSecret(reach) or reach ~= false
end

local function feedSweep(icon, id, state, start, duration)
    local cd = icon.cd
    if state ~= "cooling" then
        ns.Method(cd, "Clear")
        return
    end
    if not ns.demo and C_Spell and C_Spell.GetSpellCooldownDuration and cd.SetCooldownFromDurationObject then
        local object = Call(C_Spell.GetSpellCooldownDuration, id, true)
        if Present(object) and pcall(cd.SetCooldownFromDurationObject, cd, object) then return end
    end
    if start and duration then
        pcall(cd.SetCooldown, cd, start, duration)
    end
end

---------------------------------------------------------------------------
-- One icon's state
---------------------------------------------------------------------------
-- look: the icon's state ("ready", "nopower", "range"...).
-- In a group, is the player about to take the target from whoever holds it (or
-- has just taken it)? The percentage may be hidden, on a boss for instance:
-- then only once ahead. False when the game tells nothing.
local PULL_SOON = 90
local GARROTE_SOON = 4           -- seconds: time for Ghostly Strike, then Garrote
local function pullingSoon()
    if Bool(Call(UnitExists, "party1")) ~= true and not (IsInRaid and Bool(Call(IsInRaid)) == true) then return false end
    if Bool(Call(UnitIsPlayer, "target")) == true then return false end
    local _, status, percent = Call(UnitDetailedThreatSituation, "player", "target")
    if status == nil and percent == nil then status = Call(UnitThreatSituation, "player", "target") end
    status, percent = Num(status), Num(percent)
    return (status ~= nil and status >= 1) or (percent ~= nil and percent >= PULL_SOON)
end

local function glowFor(key, cdState, usable, look)
    local db, state = ns.db, ns.state
    local glow = db.glow
    if cdState ~= "ready" then return false end
    if key == "shank" then
        -- Only when it can be pressed: in range, with the energy for it.
        return glow.shank and look == "ready" and state.combat and state.hostile and not state.stealth
    elseif key == "riposte" then
        return glow.riposte and usable == true and state.hostile, 1, 0.16, 0.12
    elseif key == "coldBlood" then
        return glow.coldBlood and state.combat and state.hostile and not state.stealth and ns.TimerLeft("coldBlood") <= 0
            and state.cpReadable and state.cp >= ns.FinisherAt()
    elseif key == "ghostlyStrike" then
        return glow.garroteSoon and look == "ready" and state.combat and state.hostile and not state.stealth
            and ns.KnownSpell("garrote") ~= nil and ns.TimerLeft("ghostly") <= 0 and ns.TimerLeft("garrote") <= GARROTE_SOON
    elseif key == "feint" then
        return glow.feint and look == "ready" and state.combat and state.hostile and pullingSoon(), 1, 0.24, 0.18
    elseif key == "deathMark" then
        return glow.finisher and look == "ready" and state.hostile and state.cpReadable and state.cp >= ns.FinisherAt()
    elseif key == "garrote" or key == "ambush" then
        return glow.garroteWindow and not state.stealth and ns.TimerLeft("ghostly") > 0 and usable ~= false
    end
    return false
end

-- A big cooldown that has been ready for a while in this fight: a soft and
-- steady halo in the theme's colour, quieter than every other alert.
local FORGOTTEN_AFTER = 8         -- seconds
local fightStart
local function updateForgotten(icon, key, cdState)
    if cdState ~= "ready" then
        icon.readySince = nil
    elseif not icon.readySince then
        icon.readySince = GetTime()
    end
    local state = ns.state
    local on = ns.db.glow.forgotten and icon.readySince and fightStart and state.combat and state.hostile
        and not state.stealth and ns.TimerLeft(key) <= 0
        and GetTime() - math.max(icon.readySince, fightStart) >= FORGOTTEN_AFTER
    local halo = icon.reminder
    if not on then
        if halo then halo:Hide() end
        return
    end
    if not halo then
        halo = CreateFrame("Frame", nil, icon.over)
        halo:SetAllPoints(icon)
        halo:SetFrameLevel(icon.over:GetFrameLevel() + 1)
        halo:SetAlpha(0.6)
        halo.halo = UI.Halo(halo, icon)
        icon.reminder = halo
    end
    local spread = UI.HaloSize(icon.iconSize or 32)
    halo.halo:Layout(math.max(3, math.floor(spread * 0.7 + 0.5)), 1)
    halo.halo:Paint(UI.ThemeAccent())
    halo:Show()
end

-- Kick while the target casts: a red halo, always red whatever the highlight
-- colour. Whether the cast can be interrupted at all is hidden in combat, so
-- the game decides if the halo shows; that is why it is steady and not the
-- usual pulsing highlight. When nothing can be told, it shows.
local function updateInterrupt(icon, on)
    local halo = icon.interruptHalo
    if not on then
        icon.interruptOn = false
        if halo then halo:Hide() end
        return
    end
    if not halo then
        halo = CreateFrame("Frame", nil, icon.over)
        halo:SetAllPoints(icon)
        halo:SetFrameLevel(icon.over:GetFrameLevel() + 2)
        halo.halo = UI.Halo(halo, icon)
        halo.halo:Paint(1, 0.20, 0.14)
        icon.interruptHalo = halo
    end
    halo.halo:Layout(UI.HaloSize(icon.iconSize or 32))
    icon.interruptOn = true
    if not UI.ShowFromBoolean(halo, ns.state.castProtected, false, true) then halo:SetAlpha(1) end
    halo:Show()
end

-- How long the next one would last on this player, in the corner (Pvp.lua). Not
-- over the time left before it can be used at all.
local function updateShorter(icon, key, cdState)
    local text, r, g, b, fading = nil, nil, nil, nil, nil
    if cdState ~= "cooling" or not ns.db.countdownNumbers then text, r, g, b, fading = ns.ShorterNext(key) end
    local mark = icon.shorterText
    if not text then
        if mark then mark:Hide() end
        return
    end
    if not mark then
        mark = UI.Text(icon.over, 10)
        mark:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT", 2, 2)
        icon.shorterText = mark
    end
    UI.SetFont(mark, math.max(8, math.floor((icon.iconSize or 32) * 0.40)))
    mark:SetText(text)
    mark:SetTextColor(r, g, b)
    mark:SetAlpha(fading and 0.45 or 1)
    mark:Show()
end

local function updateIcon(icon, force)
    if icon.item then return updateItem(icon, force) end
    local key, id, def = icon.key, icon.spellID, icon.def
    local cdState, start, duration = cooldownState(key, id, def)

    if cdState ~= icon.cdState or force then
        icon.cdState = cdState
        feedSweep(icon, id, cdState, start, duration)
    end

    local usable, noPower
    if ns.demo then
        usable = key ~= "riposte" or ns.demo.parried == true
    elseif C_Spell and C_Spell.IsSpellUsable then
        local u, n = Call(C_Spell.IsSpellUsable, id)
        usable, noPower = Bool(u), Bool(n)
    end

    local look = "ready"
    if cdState == "cooling" then
        look = "cooling"
    elseif cdState == "hold" then
        look = "ready"
    elseif usable == false and noPower == true then
        look = "nopower"
    elseif usable == false then
        look = "unusable"
    elseif def and def.range and ns.state.hostile and not ns.demo and C_Spell and C_Spell.IsSpellInRange then
        local inRange = Call(C_Spell.IsSpellInRange, id, "target")
        if not ns.IsSecret(inRange) and inRange == false then look = "range" end
    end
    icon:SetLook(look)

    local r, g, b = UI.ThemeAccent()
    if cdState == "hold" then
        icon:SetBorderColor(r, g, b, 1)
    elseif look == "ready" then
        icon:SetBorderColor(r * 0.55, g * 0.55, b * 0.55, 1)
    else
        icon:SetBorderColor(0, 0, 0, 1)
    end

    if key == "kick" then
        local state = ns.state
        updateInterrupt(icon, ns.db.glow.interrupt and state.targetCasting and state.hostile and ns.CanInterrupt())
    end
    if ns.BIG_COOLDOWNS[key] then updateForgotten(icon, key, cdState) end
    if ns.CONTROLS[key] then updateShorter(icon, key, cdState) end
    local on, gr, gg, gb = glowFor(key, cdState, usable, look)
    if on then
        icon:SetGlow(true, gr, gg, gb)
    else
        icon:SetGlow(false)
    end
end

local function updateAll(force)
    for _, row in pairs(rows) do
        if row.enabled then
            local set = row.sets[row.activeSet]
            if set then
                for i = 1, #set do updateIcon(set[i], force) end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------
local function parseIDs(text)
    local list = {}
    for token in tostring(text or ""):gmatch("%d+") do
        local id = tonumber(token)
        if id and id > 0 then list[#list + 1] = id end
    end
    return list
end
ns.ParseIDs = parseIDs

local function acquire(row, poolKey, entry)
    local icon = row.pool[poolKey]
    if not icon then
        icon = UI.Icon(row.frame, 32)
        row.pool[poolKey] = icon
        if ns.Edit then ns.Edit.Register(icon, "spell") end
    end
    icon.key, icon.def = entry.key, entry.def
    icon.itemID, icon.place, icon.extra = entry.itemID, entry.place, entry.extra
    icon.item = entry.item
    icon.rowName = row.key
    icon:SetSpell(entry.id)
    icon.label:SetText("")
    icon.iconTexture = nil
    if entry.item then setItemTexture(icon, entry.item) end
    icon.cdState = nil
    icon.look = nil
    return icon
end

-- Home row of an item: where the player put it (edit mode), else its default.
local function homeRow(itemID, default)
    local place = ns.GetPlace(itemID)
    return (place and place.row) or default, place
end

local function buildSet(row, rowName, setName)
    local entries = {}
    local overrides = ns.BuildDB().spells
    for key, def in pairs(ns.SPELLS) do
        local home, place = homeRow(key, def.row)
        if home == rowName and ns.SpellShown(key) then
            entries[#entries + 1] = { itemID = key, key = key, id = ns.KnownSpell(key), def = def, place = place,
                order = (place and place.order) or def.order }
        elseif setName == "window" and home == "opener" and ns.WINDOW_OPENERS[key] and ns.SpellShown(key) then
            entries[#entries + 1] = { itemID = key, key = key, id = ns.KnownSpell(key), def = def, place = place, order = 1000 + def.order }
        elseif setName == "opener" and ns.OPENER_EXTRA[key] and home ~= "opener" and ns.KnownSpell(key)
            and overrides[key] ~= false then
            -- A copy shown with the openers; it can only be reordered there.
            local itemID = "opener:" .. key
            local extraPlace = ns.GetPlace(itemID)
            entries[#entries + 1] = { itemID = itemID, key = key, id = ns.KnownSpell(key), def = def, place = extraPlace,
                extra = true, order = (extraPlace and extraPlace.order) or ns.OPENER_EXTRA[key] }
        end
    end
    for key, item in pairs(ns.items) do
        local home, place = homeRow(key, "items")
        if home == rowName and setName ~= "opener" and ns.ItemShown(key) then
            entries[#entries + 1] = { itemID = key, key = key, id = item.spellID, def = nil, place = place,
                item = item, order = (place and place.order) or item.order }
        end
    end
    for index, id in ipairs(parseIDs(ns.db.customSpells)) do
        if ns.SPELL_BY_ID[id] == nil then
            local itemID = "custom" .. id
            local home, place = homeRow(itemID, "util")
            if home == rowName and overrides[itemID] ~= false then
                entries[#entries + 1] = { itemID = itemID, key = itemID, id = id, def = nil, place = place,
                    order = (place and place.order) or (100 + index) }
            end
        end
    end
    table.sort(entries, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.itemID < b.itemID
    end)
    local set = {}
    for _, entry in ipairs(entries) do
        set[#set + 1] = acquire(row, setName .. ":" .. entry.itemID, entry)
    end
    return set
end

local function keyTextFor(icon)
    if not ns.db.showKeybinds then return nil end
    return ns.KeybindFor(icon.key)
end

-- Where a spell row goes: { mode = "stack" | "row" | "column", x, y,
-- perLine } (perLine: icons per line, or per column; 0 / nil = automatic).
-- The saved table itself: callers may change it.
function ns.RowLayout(name)
    local all = ns.db.rowLayout
    if type(all) ~= "table" then all = {} ns.db.rowLayout = all end
    local layout = all[name]
    if type(layout) ~= "table" then layout = { mode = "stack" } all[name] = layout end
    return layout
end

-- Which way a row standing on its own goes on when icons are added: "right",
-- "left" (its right edge then stays in place, and x is that edge) or nil, not
-- chosen: to the right, with a last line that is centred. Changing it does
-- not move the row.
function ns.GrowsLeft(name)
    local layout = ns.RowLayout(name)
    return layout.mode ~= "stack" and layout.grow == "left"
end
function ns.SetGrowth(name, side)
    local layout = ns.RowLayout(name)
    local before, after = layout.grow == "left", side == "left"
    layout.grow = (side == "left" or side == "right") and side or nil
    if before == after then return end
    local module = ns.modules[name]
    local width = module and module.frame and module.frame:GetWidth()
    if type(layout.x) == "number" and width then
        layout.x = math.floor(layout.x + (after and width or -width) + 0.5)
    end
end

local function showSet(row, setName)
    if not row.sets[setName] or #row.sets[setName] == 0 then setName = "normal" end
    row.activeSet = setName
    for _, icon in pairs(row.pool) do icon:Hide() end
    local set = row.sets[setName]
    local height = 0
    if row.free then
        -- Free icons: each one where the player dropped it, relative to the HUD.
        for i = 1, #set do
            local icon = set[i]
            local place = icon.place or {}
            icon:ClearAllPoints()
            icon:SetPoint("CENTER", ns.root, "TOP", place.x or 0, place.y or 0)
        end
    elseif row.detached then
        -- Detached: a grid exactly as big as its icons. perLine icons per
        -- line (row) or per column; automatic = all on one line / column.
        local perLine = (row.perLine or 0) > 0 and row.perLine or #set
        local width
        width, height = UI.Grid(row.frame, set, row.size, row.gap, perLine, row.vertical, row.grow)
        row.frame:SetSize(math.max(1, width), math.max(1, height))
    else
        -- In the HUD: lines as wide as the HUD, or of perLine icons.
        local width = row.width
        if (row.perLine or 0) > 0 then width = row.perLine * row.size + (row.perLine - 1) * row.gap end
        height = UI.CenterRow(row.frame, set, row.size, row.gap, width)
    end
    for i = 1, #set do
        local icon = set[i]
        local size = row.size
        if row.free and icon.place and icon.place.size then size = icon.place.size end
        icon:SetIconSize(size)
        ns.Method(icon.cd, "SetHideCountdownNumbers", not ns.db.countdownNumbers)
        icon:SetKeyText(keyTextFor(icon))
        icon:Show()
        updateIcon(icon, true)
    end
    return height
end

local function makeRow(name, spellRow, free)
    local row = { key = name, pool = {}, sets = {}, activeSet = "normal", gap = 3, free = free }
    rows[name] = row
    ns.modules[name] = row

    -- stackY: how far down the stack this row comes.
    function row:Place(width, stackY)
        local db = ns.db
        self.enabled = free or db.modules[name]
        if not self.frame then return 0 end
        -- Also built while the row is off: the options window draws it.
        self.sets.normal = buildSet(self, spellRow, "normal")
        self.sets.opener = (name == "util") and buildSet(self, "opener", "opener") or nil
        self.sets.window = (name == "util") and buildSet(self, "util", "window") or nil
        if not self.enabled then
            self.frame:Hide()
            return 0
        end
        self.size = free and db.sizes.main or db.sizes[name]
        self.width = width
        local layout = (not free) and ns.RowLayout(name) or nil
        self.detached = layout ~= nil and (layout.mode == "row" or layout.mode == "column")
        self.vertical = self.detached and layout.mode == "column"
        self.grow = self.detached and layout.grow or nil
        self.toLeft = self.grow == "left"
        self.perLine = layout and tonumber(layout.perLine) or 0
        if not self.detached then self.frame:SetSize(free and 1 or width, free and 1 or self.size) end
        self.frame:Show()
        local height = showSet(self, "normal")
        if name == "util" then self:PickSet() end
        if self.detached then
            -- Placed on its own: it takes no room in the HUD's stack.
            self:AnchorDetached(layout, stackY or 0)
            return 0
        end
        if not free then self.frame:SetHeight(math.max(1, height)) end
        return height
    end

    -- Top corner (the one that stays) at the saved place, from the HUD's top centre. Never
    -- moved yet: around the HUD, each row on its own side (utility on the
    -- right, rotation on the left, items underneath).
    function row:AnchorDetached(layout, stackY)
        local x, y = layout.x, layout.y
        if type(x) ~= "number" or type(y) ~= "number" then
            local half = ns.db.width / 2 + 16
            local own = self.frame:GetWidth() or self.size
            y = 0
            if name == "main" then
                x = -half - own
            elseif name == "items" then
                x, y = -own / 2, -stackY - 16
            else
                x = half
            end
            if self.toLeft then x = x + own end
            x, y = math.floor(x + 0.5), math.floor(y + 0.5)
        end
        self.frame:ClearAllPoints()
        self.frame:SetPoint(self.toLeft and "TOPRIGHT" or "TOPLEFT", ns.root, "TOP", x, y)
    end

    -- The utility row shows the openers while stealthed. While Ghostly Strike's
    -- "next Garrote / Ambush needs no stealth" window is open, these two come
    -- after the utilities: Kick and the others stay at hand.
    function row:PickSet()
        if not self.enabled or not self.sets.opener then return end
        local want = "normal"
        if ns.state.stealth then want = "opener" elseif ns.TimerLeft("ghostly") > 0 then want = "window" end
        if #(self.sets[want] or {}) == 0 then want = "normal" end
        if want ~= self.activeSet then showSet(self, want) end
    end
    return row
end

makeRow("main", "main")
makeRow("util", "util")
makeRow("items", "items")
makeRow("free", "free", true)

ns.Listen("INIT", function()
    for _, row in pairs(rows) do
        row.frame = CreateFrame("Frame", nil, ns.root)
    end

    ns.Listen("CAST", function(key)
        castAt[key] = GetTime()
        if key == "preparation" then
            -- Preparation finishes the other cooldowns.
            for other in pairs(castAt) do
                if other ~= "preparation" then castAt[other] = nil end
            end
        end
        updateAll(true)
    end)
    ns.Listen("CAST_ANY", function(id)
        local itemKey = ns.itemBySpell[id]
        local item = itemKey and ns.items[itemKey]
        if item then
            groupUse[item.group] = { at = GetTime(), itemID = item.itemID }
            if item.def and item.def.locks then lockedBy = { at = GetTime(), key = item.key } end
            updateAll(true)
        elseif not ns.SPELL_BY_ID[id] then
            castAt["custom" .. id] = GetTime()
        end
    end)
    ns.Listen("STEALTH", function() rows.util:PickSet() end)
    ns.Listen("BINDS", function()
        for _, row in pairs(rows) do
            local set = row.enabled and row.sets[row.activeSet]
            if set then
                for i = 1, #set do set[i]:SetKeyText(keyTextFor(set[i])) end
            end
        end
    end)
    ns.Listen("TIMER", function(key)
        if key == "ghostly" then rows.util:PickSet() end
    end)
    ns.Listen("TARGET_CAST", function() updateAll(false) end)
    ns.Listen("COMBAT", function(inCombat)
        fightStart = inCombat and GetTime() or nil
        updateAll(true)
    end)
    ns.Listen("TARGET", function() updateAll(false) end)

    local refresh = function() updateAll(true) end
    ns.On("SPELL_UPDATE_COOLDOWN", refresh)
    -- Item cooldowns (trinkets, potions...) change without a spell cooldown event.
    ns.On("BAG_UPDATE_COOLDOWN", refresh)
    ns.On("SPELL_UPDATE_USABLE", function() updateAll(false) end)

    ns.Every(0.1, "icons", function()
        rows.util:PickSet()
        updateAll(false)
    end)

    ns.Listen("TEST", function()
        rows.util:PickSet()
        updateAll(true)
    end)
end)

ns.IconRows = rows
