-- Surin: what is missing on the weapons, out of combat only (where it can be
-- read): a poison, and a stone when the player carries one that fits. One
-- small marker each, left of the energy bar.
local _, ns = ...

local UI = ns.UI
local L = ns.L
local Call, Num, Bool, IsSecret = ns.Call, ns.Num, ns.Bool, ns.IsSecret

local reminders = { key = "poisons" }
ns.modules.poisons = reminders

local MIN_LEVEL = 20
local LOW_MS = 5 * 60 * 1000
local SIZE, LABEL = 20, 12
local HANDS = { 16, 17 }
local KINDS = { "poison", "stone" }
local POISON_PICTURE = 25349                    -- Deadly Poison, when no poison is carried

---------------------------------------------------------------------------
-- What is on a weapon
---------------------------------------------------------------------------
local SLOTS = (Enum and Enum.WeaponSlot) or {}
local WEAPON_SLOT = { [16] = SLOTS.MainHand or 0, [17] = SLOTS.OffHand or 1 }
local TYPES = (Enum and Enum.ItemEnchantType) or {}
local PERMANENT, TEMPORARY, IMBUE = TYPES.Permanent or 1, TYPES.Temporary or 2, TYPES.Imbue or 3

-- Seen in game (1.60.1): a stone is a temporary enchantment, a poison is an
-- imbue. The type is enough for the ones that ns.COATINGS does not know.
-- "poison", "stone", "both" when it cannot be told apart (then nothing is
-- claimed to be missing), or nil for what is not a coating.
local function kindOf(enchantID, enchantType)
    if enchantID and ns.COATINGS[enchantID] then return ns.COATINGS[enchantID] end
    if enchantType == PERMANENT then return nil end
    if enchantType == IMBUE then return "poison" end
    if enchantType == TEMPORARY then return "stone" end
    return "both"
end

-- List of { kind, id, type, left (ms), charges }, and where it comes from;
-- nil when the game hides it.
local function coatings(slot)
    local get = C_Item and C_Item.GetWeaponEnchantInfo
    local list = get and Call(get, WEAPON_SLOT[slot])
    if IsSecret(list) then return nil end
    if type(list) == "table" then
        -- One entry per enchantment; some are empty.
        local out = {}
        for _, entry in ipairs(list) do
            local has = Bool(entry.hasEnchant)
            if has == nil then return nil end
            if has then
                local id, kind = Num(entry.enchantID), Num(entry.enchantType)
                out[#out + 1] = { kind = kindOf(id, kind), id = id, type = kind, left = Num(entry.timeLeft), charges = Num(entry.charges) }
            end
        end
        return out, "each"
    end
    -- Older function: only tells about one enchantment per weapon. There may
    -- be another one: with one there, nothing is claimed to be missing.
    if not GetWeaponEnchantInfo then return nil end
    local r = { Call(GetWeaponEnchantInfo) }
    local base = slot == 16 and 1 or 5
    if IsSecret(r[base]) then return nil end
    if not r[base] then return {}, "first" end
    local id = Num(r[base + 3])
    return { { kind = "both", id = id, left = Num(r[base + 1]), charges = Num(r[base + 2]) } }, "first"
end

-- Longest time left for a kind of coating: a number, true when it is there
-- without a readable time, nil when it is not there.
local function timeLeft(list, wanted)
    local best
    for _, entry in ipairs(list) do
        if entry.kind == wanted or entry.kind == "both" then
            if not entry.left then return true end
            best = math.max(best or 0, entry.left)
        end
    end
    return best
end

---------------------------------------------------------------------------
-- What could go on it
---------------------------------------------------------------------------
local function weaponType(slot)
    local itemID = Num(Call(GetInventoryItemID, "player", slot))
    if not itemID then return nil end
    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local _, _, _, _, _, classID, subclassID = Call(getInstant, itemID)
    if Num(classID) ~= 2 then return nil end          -- not a weapon
    return Num(subclassID)
end

local function carried(itemID)
    local getCount = (C_Item and C_Item.GetItemCount) or GetItemCount
    return (Num(Call(getCount, itemID)) or 0) > 0
end

local function stoneFor(subclass)
    for _, stone in ipairs(ns.STONES) do
        if stone.fits[subclass] and carried(stone.item) then return stone.item end
    end
    return nil
end

local function stonesWanted()
    local when = ns.db.stones
    if when == "never" then return false end
    if when == "instance" then
        local _, kind = Call(IsInInstance)
        kind = ns.Plain(kind)
        return kind == "party" or kind == "raid"
    end
    return true
end

local function itemPicture(itemID)
    return C_Item and C_Item.GetItemIconByID and ns.Plain(Call(C_Item.GetItemIconByID, itemID)) or nil
end
-- Pictures, also for the drawing in the options window.
function ns.PoisonPicture()
    for _, itemID in ipairs(ns.POISON_ITEMS) do
        if carried(itemID) then return itemPicture(itemID) end
    end
    return C_Spell and C_Spell.GetSpellTexture and ns.Plain(Call(C_Spell.GetSpellTexture, POISON_PICTURE)) or nil
end
function ns.StonePicture()
    local subclass = weaponType(16)
    return itemPicture((subclass and stoneFor(subclass)) or 12404)
end

---------------------------------------------------------------------------
-- Markers
---------------------------------------------------------------------------
local marks = { [16] = {}, [17] = {} }          -- [hand][kind]

local function showMark(mark, picture, hand, low, x, y)
    if not (picture and pcall(mark.icon.SetTexture, mark.icon, picture)) then
        mark.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    end
    mark.label:SetText(hand == 16 and L.MH or L.OH)
    if low then
        mark:SetBorderColor(1, 0.75, 0.2, 1)
        mark.icon:SetVertexColor(1, 0.9, 0.6)
    else
        mark:SetBorderColor(1, 0.2, 0.18, 1)
        mark.icon:SetVertexColor(1, 0.72, 0.70)
    end
    mark:ClearAllPoints()
    mark:SetPoint("RIGHT", reminders.frame, "RIGHT", x, y)
    mark:Show()
end

local function update()
    if not reminders.frame then return end
    local wanted = { poison = {}, stone = {} }           -- [kind][hand] = { picture, low }
    if reminders.enabled and not ns.state.combat then
        local level = Num(Call(UnitLevel, "player")) or 0
        local stones = stonesWanted()
        for _, hand in ipairs(HANDS) do
            local subclass = weaponType(hand)
            local list = subclass and coatings(hand)
            if list then
                local poison, stone = timeLeft(list, "poison"), timeLeft(list, "stone")
                if level >= MIN_LEVEL and (not poison or (poison ~= true and poison < LOW_MS)) then
                    wanted.poison[hand] = { ns.PoisonPicture(), poison ~= nil }
                end
                if stones and (not stone or (stone ~= true and stone < LOW_MS)) then
                    local item = stoneFor(subclass)
                    if item then wanted.stone[hand] = { itemPicture(item), stone ~= nil } end
                end
            end
        end
    end
    -- One line per kind, the main hand next to the bar.
    local line = 0
    for _, kind in ipairs(KINDS) do
        local column = 0
        for _, hand in ipairs(HANDS) do
            local mark, want = marks[hand][kind], wanted[kind][hand]
            if want then
                showMark(mark, want[1], hand, want[2], -column * (SIZE + 4), -line * (SIZE + LABEL))
                column = column + 1
            else
                mark:Hide()
            end
        end
        if column > 0 then line = line + 1 end
    end
    reminders.wanted = wanted
end

ns.Listen("INIT", function()
    local f = CreateFrame("Frame", nil, ns.root)
    reminders.frame = f
    f:SetSize(1, 1)
    for _, hand in ipairs(HANDS) do
        for _, kind in ipairs(KINDS) do
            local mark = UI.Icon(f, SIZE)
            ns.Method(mark.cd, "Hide")
            mark.label:ClearAllPoints()
            mark.label:SetPoint("TOP", mark, "BOTTOM", 0, -1)
            mark:Hide()
            marks[hand][kind] = mark
        end
    end
    reminders.marks = marks
    ns.OnUnit("UNIT_INVENTORY_CHANGED", "player", update)
    ns.On("WEAPON_ENCHANT_CHANGED", update)
    ns.On("BAG_UPDATE_DELAYED", update)
    ns.Listen("COMBAT", update)
    ns.Every(2, "poisons", update)
end)

-- Floats to the left of the HUD, level with the energy bar.
function reminders:Place(_, anchor)
    self.enabled = ns.db.modules.poisons
    local f = self.frame
    f:ClearAllPoints()
    f:SetPoint("RIGHT", anchor or ns.root, "LEFT", -8, 0)
    for _, hand in ipairs(HANDS) do
        for _, kind in ipairs(KINDS) do marks[hand][kind]:SetIconSize(SIZE) end
    end
    update()
    return 0
end

-- /surin diag: what the game says of each weapon, as it says it.
ns.Listen("DIAG", function()
    for _, hand in ipairs(HANDS) do
        local list, source = coatings(hand)
        local parts = {}
        for _, entry in ipairs(list or {}) do
            parts[#parts + 1] = string.format("%s(type %s, id %s, %s min, %s charges)", tostring(entry.kind), tostring(entry.type),
                tostring(entry.id), entry.left and math.floor(entry.left / 60000) or "?", tostring(entry.charges))
        end
        ns.Print((hand == 16 and "Main hand" or "Off hand") .. ": weapon type " .. tostring(weaponType(hand)) .. ", "
            .. (list and (#parts > 0 and table.concat(parts, " + ") or "nothing on it") or "hidden")
            .. (source == "first" and "  (old function)" or ""))
    end
end)
