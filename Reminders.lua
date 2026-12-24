-- Surin: the reminders between fights (where everything can be read), left of
-- the energy bar or wherever the player moved them, one small marker each: a
-- weapon without poison, without a stone when the player carries one that
-- fits, and a trinket to change (chosen in Trinkets.lua). A click puts it on.
local _, ns = ...

local UI = ns.UI
local L = ns.L
local Call, Num, Bool, IsSecret = ns.Call, ns.Num, ns.Bool, ns.IsSecret

local reminders = { key = "poisons" }
ns.modules.poisons = reminders

local MIN_LEVEL = 20
local LOW_MS = 5 * 60 * 1000
local GAP, LABEL = 4, 12
local HANDS = { 16, 17 }
local KINDS = { "poison", "stone", "trinket" }
local SLOTS_OF = { poison = HANDS, stone = HANDS, trinket = { 13, 14 } }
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
    if enchantType == PERMANENT or enchantType == (TYPES.None or 0) then return nil end
    if enchantType == IMBUE then return "poison" end
    if enchantType == TEMPORARY then return "stone" end
    return "both"
end

-- List of { kind, id, type, left (ms), charges }, and where it comes from;
-- nil when the game hides it.
local function coatings(slot)
    if ns.Restriction() then return nil end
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
    -- Neither has anything to say: a bare weapon.
    if not GetWeaponEnchantInfo then return get and {} or nil, "each" end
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

-- Charges left on the poison, when they are few: it wears off with them, long
-- before its time. Only for who asked.
local LOW_CHARGES = 20
local function fewCharges(list)
    if not ns.db.poisonCharges then return nil end
    for _, entry in ipairs(list) do
        if (entry.kind == "poison" or entry.kind == "both") and entry.charges and entry.charges > 0 and entry.charges <= LOW_CHARGES then
            return entry.charges
        end
    end
    return nil
end

---------------------------------------------------------------------------
-- What could go on it. ns.db.coatingMemory[hand] = { poison = kind, stone =
-- enchantment }: what the player last put there or chose, offered again.
---------------------------------------------------------------------------
local function memoryOf(hand)
    local all = ns.db.coatingMemory
    if type(all) ~= "table" then all = {} ns.db.coatingMemory = all end
    if type(all[hand]) ~= "table" then all[hand] = {} end
    return all[hand]
end
-- Only what has just been put on is learned: the player may have chosen
-- another one (right click) while the old one is still there.
local seen = { [16] = {}, [17] = {} }           -- [hand][kind] = enchantment; false: none; nil: not looked at yet
local function learn(hand, list)
    local memory, there = memoryOf(hand), {}
    for _, entry in ipairs(list) do
        if entry.kind then there[entry.kind] = true end
        local kind = entry.id and (entry.kind == "poison" or entry.kind == "stone") and entry.kind
        if kind and seen[hand][kind] ~= entry.id then
            local first = seen[hand][kind] == nil
            seen[hand][kind] = entry.id
            local value = entry.id
            if kind == "poison" then value = ns.POISON_OF[entry.id] end
            if value and not (first and memory[kind]) then memory[kind] = value end
        end
    end
    -- Worn off: the same one put on again counts as a choice.
    if not there.poison then seen[hand].poison = false end
    if not there.stone then seen[hand].stone = false end
end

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
local function levelOK(itemID)
    local _, _, _, _, minLevel = Call((C_Item and C_Item.GetItemInfo) or GetItemInfo, itemID)
    return (Num(minLevel) or 0) <= (Num(Call(UnitLevel, "player")) or 0)
end

-- Everything carried that could go there: { value (as remembered), item },
-- the best rank of each poison, and each stone that fits the weapon.
local function choices(kind, subclass)
    local list, had = {}, {}
    if kind == "poison" then
        for _, poison in ipairs(ns.POISONS) do
            for _, itemID in ipairs(poison.items) do
                if carried(itemID) and levelOK(itemID) then
                    list[#list + 1] = { value = poison.key, item = itemID }
                    break
                end
            end
        end
    else
        for _, stone in ipairs(ns.STONES) do
            if stone.fits[subclass] and not had[stone.enchant] and carried(stone.item) then
                had[stone.enchant] = true
                list[#list + 1] = { value = stone.enchant, item = stone.item }
            end
        end
    end
    return list
end

-- The one to offer on that hand: the usual one, else the first carried. Then
-- the next one, when there is a choice, and everything there is. lasting: only
-- the poisons that leave something on the target.
local function pick(kind, hand, subclass, lasting)
    local list, usual = choices(kind, subclass), memoryOf(hand)[kind]
    if lasting then
        for i = #list, 1, -1 do if ns.FLEETING_POISONS[list[i].value] then table.remove(list, i) end end
    end
    local at = 1
    -- Nothing learnt yet: Instant on the main hand, Deadly on the other one.
    if kind == "poison" and hand == 17 and usual == nil then usual = "deadly" end
    for i, choice in ipairs(list) do if choice.value == usual then at = i end end
    return list[at] and list[at].item, #list > 1 and list[at % #list + 1] or nil, list
end

-- when: "always" | "instance" (dungeon and raid) | "never"
local function wantedHere(when)
    if when == "never" then return false end
    if when == "instance" then
        local _, kind = Call(IsInInstance)
        kind = ns.Plain(kind)
        return kind == "party" or kind == "raid"
    end
    return true
end

local function itemPicture(itemID)
    return itemID and C_Item and C_Item.GetItemIconByID and ns.Plain(Call(C_Item.GetItemIconByID, itemID)) or nil
end
-- Pictures, also for the drawing in the options window.
function ns.PoisonPicture(hand)
    return itemPicture((pick("poison", hand or 16)))
        or C_Spell and C_Spell.GetSpellTexture and ns.Plain(Call(C_Spell.GetSpellTexture, POISON_PICTURE)) or nil
end
function ns.StonePicture()
    local subclass = weaponType(16)
    return itemPicture((subclass and pick("stone", 16, subclass)) or 12404)
end
ns.TRINKET_ICON = "Interface\\Icons\\INV_Jewelry_Talisman_07"      -- when there is none to show
function ns.TrinketPicture()
    return itemPicture(ns.trinkets.Sample())
end

---------------------------------------------------------------------------
-- Markers
---------------------------------------------------------------------------
local marks = { [13] = {}, [14] = {}, [16] = {}, [17] = {} }          -- [slot][kind]
local update

local function paintEdge(mark)
    if mark.hovered then
        mark:SetBorderColor(1, 1, 1, 1)
    elseif mark.kind == "trinket" then
        mark:SetBorderColor(UI.ThemeAccent())
    elseif mark.low then
        mark:SetBorderColor(1, 0.75, 0.2, 1)
    else
        mark:SetBorderColor(1, 0.2, 0.18, 1)
    end
end

local function paint(mark, want)
    if not (want.picture and pcall(mark.icon.SetTexture, mark.icon, want.picture)) then
        mark.icon:SetTexture(mark.kind == "trinket" and ns.TRINKET_ICON or "Interface\\Icons\\INV_Misc_QuestionMark")
    end
    mark.item, mark.offer, mark.low, mark.next, mark.choices = want.item, want.offer, want.low, want.next, want.choices
    if mark.kind == "trinket" then
        mark.label:SetText(L.TRINKET_MARK)
        mark.icon:SetVertexColor(1, 1, 1)
    else
        mark.label:SetText((mark.slot == 16 and L.MH or L.OH) .. (want.charges and " " .. want.charges or ""))
        if want.low then mark.icon:SetVertexColor(1, 0.9, 0.6) else mark.icon:SetVertexColor(1, 0.72, 0.70) end
    end
    paintEdge(mark)
end

-- Where the player put this kind on its own (edit mode), or nil.
local function ownPlace(kind)
    local place = ns.GetPlace("reminder:" .. kind)
    if type(place) == "table" and place.row == "free" and type(place.x) == "number" and type(place.y) == "number" then return place end
    return nil
end
function ns.ReminderPlace(kind) return ownPlace(kind) end

-- The kinds in the order of the block.
function ns.ReminderOrder()
    local out, rank = {}, {}
    for i, kind in ipairs(KINDS) do
        local place = ns.GetPlace("reminder:" .. kind)
        out[i], rank[kind] = kind, { type(place) == "table" and tonumber(place.order) or i, i }
    end
    table.sort(out, function(a, b)
        if rank[a][1] ~= rank[b][1] then return rank[a][1] < rank[b][1] end
        return rank[a][2] < rank[b][2]
    end)
    return out
end
-- Puts a kind in the block, in front of another one (nil = at the end).
function ns.PutReminder(kind, before)
    local list = {}
    for _, other in ipairs(ns.ReminderOrder()) do
        if other == before then list[#list + 1] = kind end
        if other ~= kind then list[#list + 1] = other end
    end
    if not before then list[#list + 1] = kind end
    for i, one in ipairs(list) do
        local place = ns.GetPlace("reminder:" .. one) or {}
        place.order = i
        if one == kind then place.row = nil end
        ns.SetPlace("reminder:" .. one, place)
    end
end
-- Takes a kind out of the block: where it last was on its own, else on the
-- other side of the HUD, level with the energy bar.
function ns.TakeReminderOut(kind)
    local place = ns.GetPlace("reminder:" .. kind) or {}
    if not (type(place.x) == "number" and type(place.y) == "number") then
        local energy = ns.modules.energy
        local _, y = Call(ns.root.GetCenter, ns.root)
        if energy and energy.enabled and energy.frame then _, y = Call(energy.frame.GetCenter, energy.frame) end
        local top = Num(Call(ns.root.GetTop, ns.root))
        place.x = math.floor(ns.db.width / 2 + 8 + ns.db.sizes.poisons / 2 + 0.5)
        place.y = Num(y) and top and math.floor(y - top + 0.5) or -60
    end
    place.row = "free"
    ns.SetPlace("reminder:" .. kind, place)
end

-- Places the markers shown, and gives the frame the size of the block. In
-- the HUD: a line per kind, from the bar outwards. On its own: the same block
-- (column), all in a line (row), or as many per line as the player wants.
-- A kind taken out of the block stands where it was dropped.
local function arrange(shown)
    local size, layout = ns.db.sizes.poisons, ns.RowLayout("poisons")
    local stepX, stepY = size + GAP, size + LABEL
    local perLine = reminders.detached and tonumber(layout.perLine) or 0
    local toRight = reminders.detached and not ns.GrowsLeft("poisons")
    local corner, side = toRight and "TOPLEFT" or "TOPRIGHT", toRight and 1 or -1
    local columns, lines, kind, line, column = 0, 0, nil, -1, 0
    local rank, seen = 0, {}
    for _, mark in ipairs(shown) do
        local place = ownPlace(mark.kind)
        local nth = seen[mark.kind] or 0                 -- 0 for the first of its kind, 1 for the second
        seen[mark.kind] = nth + 1
        mark.place = place
        mark.size = place and tonumber(place.size) or size
        mark.placeShift = nth * (mark.size + GAP)
        mark:SetIconSize(mark.size)
        mark:ClearAllPoints()
        if place then
            mark:SetPoint("CENTER", ns.root, "TOP", place.x + mark.placeShift, place.y)
        else
            if perLine > 0 then
                local along, across = rank % perLine, math.floor(rank / perLine)
                if layout.mode == "column" then line, column = along, across else line, column = across, along end
            elseif reminders.detached and layout.mode == "row" then
                line, column = 0, rank
            elseif mark.kind ~= kind then
                kind, line, column = mark.kind, line + 1, 0
            else
                column = column + 1
            end
            rank = rank + 1
            columns, lines = math.max(columns, column + 1), math.max(lines, line + 1)
            mark:SetPoint(corner, reminders.frame, corner, side * column * stepX, -line * stepY)
        end
        mark:Show()
    end
    reminders.inBlock = rank                             -- how many are left in it
    columns, lines = math.max(1, columns), math.max(1, lines)
    reminders.frame:SetSize(columns * stepX - GAP, lines * stepY)
end

-- A kind dropped at cx, cy: back in the block when it is on it or right next
-- to it, in front of the first one it was dropped before. False elsewhere.
function reminders:Drop(kind, cx, cy)
    local f, size, layout = self.frame, ns.db.sizes.poisons, ns.RowLayout("poisons")
    local left, right, top, bottom = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
    if not (left and right and top and bottom) then return false end
    if cx < left - size / 2 or cx > right + size / 2 or cy < bottom - size / 2 or cy > top + size then return false end
    local perLine = self.detached and tonumber(layout.perLine) or 0
    local inRow, toLeft = self.detached and layout.mode == "row", self.detached and ns.GrowsLeft("poisons")
    local before
    for _, other in ipairs(ns.ReminderOrder()) do
        if other ~= kind and not ownPlace(other) and not before then
            for _, slot in ipairs(SLOTS_OF[other]) do
                local mark = marks[slot][other]
                if mark:IsShown() then
                    local x, y = mark:GetCenter()
                    local half, first = size / 2 + 2, nil
                    local past = toLeft and x - cx or cx - x            -- how far along the line
                    if inRow then
                        first = cy > y + size + LABEL or (cy >= y - half and past < 0)
                    elseif perLine > 0 then
                        first = past < -half or (past <= half and cy > y)
                    else
                        first = cy > y
                    end
                    if first then before = other end
                    break
                end
            end
        end
    end
    ns.PutReminder(kind, before)
    return true
end

local function tooltip(owner, mark)
    if not (GameTooltip and mark.item) then return end
    GameTooltip:SetOwner(owner, mark.tipAnchor or "ANCHOR_TOP")
    if not pcall(GameTooltip.SetItemByID, GameTooltip, mark.item) then GameTooltip:SetText(ns.trinkets.Name(mark.item)) end
    if mark.kind == "trinket" then
        local out = mark.offer and mark.offer.out
        if not ns.trinkets.forbidden then
            GameTooltip:AddLine(out and string.format(L.TRINKET_TIP, ns.trinkets.Name(out)) or L.TRINKET_TIP_EMPTY, 0.6, 1, 0.75, true)
        end
        GameTooltip:AddLine(L.TRINKET_TIP_SKIP, 0.7, 0.7, 0.7, true)
    else
        GameTooltip:AddLine(mark.slot == 16 and L.COATING_TIP_MH or L.COATING_TIP_OH, 0.6, 1, 0.75, true)
        if mark.next then
            GameTooltip:AddLine(string.format(L.COATING_TIP_NEXT, ns.trinkets.Name(mark.next.item)), 0.7, 0.7, 0.7, true)
        end
    end
    GameTooltip:Show()
end
-- open: what else to do first (the list of poisons or stones).
local function hover(owner, mark, open)
    owner:HookScript("OnEnter", function()
        if not ns.db.locked then return end             -- being moved: Edit.lua
        mark.hovered = true
        paintEdge(mark)
        if open then open(mark) end
        tooltip(owner, mark)
    end)
    owner:HookScript("OnLeave", function()
        mark.hovered = nil
        paintEdge(mark)
        if GameTooltip then GameTooltip:Hide() end
    end)
end

-- A trinket: left click puts it on, right click never offers it again.
local function onTrinket(mark, button)
    local offer = mark.offer
    if not offer or not ns.db.locked or ns.InCombat() then return end
    if button == "RightButton" then
        ns.trinkets.Skip(offer.item)
        if GameTooltip then GameTooltip:Hide() end
        update()
        ns.Fire("OPTIONS_REFRESH")
    elseif button == "LeftButton" then
        ns.trinkets.Equip(mark.slot, offer.item)
    end
end

---------------------------------------------------------------------------
-- Poisons and stones: only a click on one of the game's secure buttons may
-- use an item. These are see-through and lie over the markers. The game
-- locks, in combat, such a button, its parents and whatever it is anchored
-- to: they are kept apart from the HUD, placed by plain coordinates on the
-- screen, and the game itself hides them during a fight.
---------------------------------------------------------------------------
local holder
local buttons = { [16] = {}, [17] = {} }
reminders.buttons = buttons

local function mayTouch()
    return ns.CanLayout(holder)
end

local function secureButton(parent)
    local ok, button = pcall(CreateFrame, "Button", nil, parent, "SecureActionButtonTemplate")
    if not ok or not button then return nil end
    button:Hide()
    -- Both: which one counts is the game's own setting, unless told here.
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetAttribute("useOnKeyDown", false)
    button:SetAttribute("type1", "item")
    return button
end
local function setItem(button, itemID, slot)
    if button.item ~= itemID then
        button.item = itemID
        button:SetAttribute("item", "item:" .. itemID)
    end
    if button.slot ~= slot then
        button.slot = slot
        button:SetAttribute("target-slot", slot)
    end
end

---------------------------------------------------------------------------
-- The list under the mouse: every poison, or every stone, that could go on
-- that weapon. It opens on the side where it hides the least, and closes a
-- moment after the mouse has left both the marker and the list.
---------------------------------------------------------------------------
local LINGER = 0.3
local list                                              -- the frame; list.mark: the marker it belongs to
local function mouseOn(frame)
    return frame and Bool(Call(frame.IsMouseOver, frame)) or false
end

local function closeList()
    if not list or not list.mark or not mayTouch() then return end
    list.mark.tipAnchor = nil
    list.mark = nil
    list:Hide()
end

-- left, bottom, right, top of a frame in the holder's units.
local function boxOf(frame)
    local scale, own = Num(Call(frame.GetEffectiveScale, frame)), Num(Call(holder.GetEffectiveScale, holder))
    local left, bottom = Num(Call(frame.GetLeft, frame)), Num(Call(frame.GetBottom, frame))
    local right, top = Num(Call(frame.GetRight, frame)), Num(Call(frame.GetTop, frame))
    if not (scale and own and own > 0 and left and bottom and right and top) then return nil end
    local k = scale / own
    return { left * k, bottom * k, right * k, top * k }, k
end
local function overlap(a, b)
    return a[1] < b[3] and b[1] < a[3] and a[2] < b[4] and b[2] < a[4]
end

local SIDES = { "up", "down", "left", "right" }
local TIP_OF = { up = "ANCHOR_BOTTOM", down = "ANCHOR_TOP", left = "ANCHOR_RIGHT", right = "ANCHOR_LEFT" }
local function sideFor(mark, count)
    local at, k = boxOf(mark)
    if not at then return nil end
    local size, gap = mark.size * k, GAP * k
    local length, x, y = count * size + (count - 1) * gap, (at[1] + at[3]) / 2, (at[2] + at[4]) / 2
    local boxes = {
        up = { x - size / 2, at[4] + gap, x + size / 2, at[4] + gap + length },
        down = { x - size / 2, at[2] - LABEL * k - gap - length, x + size / 2, at[2] - LABEL * k - gap },
        left = { at[1] - gap - length, y - size / 2, at[1] - gap, y + size / 2 },
        right = { at[3] + gap, y - size / 2, at[3] + gap + length, y + size / 2 },
    }
    local width, height = Num(Call(UIParent.GetWidth, UIParent)) or 0, Num(Call(UIParent.GetHeight, UIParent)) or 0
    local hud = boxOf(ns.root)
    local best, bestCost
    for _, side in ipairs(SIDES) do
        local box, cost = boxes[side], 0
        if box[1] < 0 or box[2] < 0 or box[3] > width or box[4] > height then cost = 10 end
        if hud and overlap(box, hud) then cost = cost + 4 end
        for _, kinds in pairs(marks) do
            for _, other in pairs(kinds) do
                local there = other ~= mark and other:IsShown() and boxOf(other)
                if there and overlap(box, there) then cost = cost + 1 end
            end
        end
        if not best or cost < bestCost then best, bestCost = side, cost end
    end
    return best, boxes[best], size, gap
end

local function choiceButton(i)
    local button = list.buttons[i]
    if button ~= nil then return button end
    button = secureButton(list)
    if not button then return nil end
    button:SetFrameLevel(list:GetFrameLevel() + 2)
    button.art = UI.Icon(button, 20)
    button.art:SetPoint("CENTER", button, "CENTER", 0, 0)
    ns.Method(button.art.cd, "Hide")
    button:HookScript("OnEnter", function(self)
        self.art:SetBorderColor(1, 1, 1, 1)
        local mark = list.mark
        if not (mark and GameTooltip) then return end
        GameTooltip:SetOwner(self, (list.side == "up" or list.side == "down") and "ANCHOR_RIGHT" or "ANCHOR_TOP")
        if not pcall(GameTooltip.SetItemByID, GameTooltip, self.item) then GameTooltip:SetText(ns.trinkets.Name(self.item)) end
        GameTooltip:AddLine(mark.slot == 16 and L.COATING_TIP_MH or L.COATING_TIP_OH, 0.6, 1, 0.75, true)
        GameTooltip:AddLine(L.COATING_TIP_KEEP, 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    button:HookScript("OnLeave", function(self)
        self.paint()
        if GameTooltip then GameTooltip:Hide() end
    end)
    -- Either click makes it the usual one; the left one has also put it on.
    button:HookScript("OnClick", function(self, which, down)
        local mark = list.mark
        if down or not mark or not mayTouch() then return end
        memoryOf(mark.slot)[mark.kind] = self.value
        if which == "LeftButton" then
            if GameTooltip then GameTooltip:Hide() end
            closeList()
        end
        update()
    end)
    list.buttons[i] = button
    return button
end

local function openList(mark)
    if not mayTouch() then return end
    if not mark.choices or #mark.choices < 2 or not mark:IsShown() then return closeList() end      -- no choice to make
    if not list then
        list = CreateFrame("Frame", nil, holder)
        list:Hide()
        list:SetFrameLevel(holder:GetFrameLevel() + 40)
        list.buttons = {}
        local back = list:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        back:SetColorTexture(0.05, 0.06, 0.08, 0.92)
        UI.Border(list, 0, 0, 0, 1)
        list:EnableMouse(true)
        list:SetScript("OnUpdate", function(self, elapsed)
            if not self.mark then return end
            if mouseOn(self) or mouseOn(buttons[self.mark.slot][self.mark.kind]) then self.away = 0 return end
            self.away = self.away + elapsed
            if self.away >= LINGER then closeList() end
        end)
        reminders.list = list
    end
    local side, box, size, gap = sideFor(mark, #mark.choices)
    if not side then return end
    if list.mark and list.mark ~= mark then list.mark.tipAnchor = nil end
    list.mark, list.side, list.away = mark, side, 0
    mark.tipAnchor = TIP_OF[side]
    local pad = gap / 2
    list:ClearAllPoints()
    list:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", box[1] - pad, box[2] - pad)
    list:SetSize(box[3] - box[1] + 2 * pad, box[4] - box[2] + 2 * pad)
    for i, choice in ipairs(mark.choices) do
        local button = choiceButton(i)
        if not button then break end
        setItem(button, choice.item, mark.slot)
        button.value = choice.value
        -- The first one is the closest to the marker.
        local along = (i - 0.5) * size + (i - 1) * gap
        button:SetSize(size, size)
        button:ClearAllPoints()
        if side == "up" then button:SetPoint("CENTER", list, "BOTTOM", 0, pad + along)
        elseif side == "down" then button:SetPoint("CENTER", list, "TOP", 0, -pad - along)
        elseif side == "left" then button:SetPoint("CENTER", list, "RIGHT", -pad - along, 0)
        else button:SetPoint("CENTER", list, "LEFT", pad + along, 0) end
        local art = button.art
        art:SetIconSize(size)
        local picture = itemPicture(choice.item)
        if not (picture and pcall(art.icon.SetTexture, art.icon, picture)) then
            art.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        end
        local count = Num(Call((C_Item and C_Item.GetItemCount) or GetItemCount, choice.item))
        art.label:SetText(count and count > 1 and tostring(count) or "")
        button.paint = function()
            if choice.item == mark.item then art:SetBorderColor(UI.ThemeAccent()) else art:SetBorderColor(0, 0, 0, 1) end
        end
        if not mouseOn(button) then button.paint() end
        button:Show()
    end
    for i = #mark.choices + 1, #list.buttons do list.buttons[i]:Hide() end
    list:Show()
end

local function buttonFor(mark)
    local button = buttons[mark.slot][mark.kind]
    if button ~= nil then return button end
    if not holder then
        holder = CreateFrame("Frame", nil, UIParent)
        holder:SetSize(1, 1)
        holder:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
        ns.Method(holder, "SetFrameStrata", ns.Method(ns.root, "GetFrameStrata"))
        reminders.holder = holder
    end
    button = secureButton(holder)
    if not button then
        buttons[mark.slot][mark.kind] = false           -- a reminder without the click
        return false
    end
    button:SetFrameLevel((Num(ns.Method(mark, "GetFrameLevel")) or 1) + 20)
    hover(button, mark, openList)
    -- Right click: another poison, or another stone, from now on.
    button:HookScript("OnClick", function(_, which, down)
        if which ~= "RightButton" or down or not mark.next or not mayTouch() then return end
        memoryOf(mark.slot)[mark.kind] = mark.next.value
        update()
        if mark.hovered then tooltip(button, mark) end
    end)
    buttons[mark.slot][mark.kind] = button
    if not reminders.driven and RegisterStateDriver then
        reminders.driven = pcall(RegisterStateDriver, holder, "visibility", "[combat] hide; show")
    end
    return button
end

-- on: this marker can be clicked right now.
local function cover(mark, on)
    local button = buttons[mark.slot] and buttons[mark.slot][mark.kind]
    if not on then
        if button and button:IsShown() then button:Hide() end
        return
    end
    button = buttonFor(mark)
    if not button then return end
    local x, y = Call(mark.GetCenter, mark)
    local scale, own = Num(Call(mark.GetEffectiveScale, mark)), Num(Call(holder.GetEffectiveScale, holder))
    x, y = Num(x), Num(y)
    if not (x and y and scale and own and own > 0) then
        button:Hide()
        return
    end
    local k, size = scale / own, mark.size
    button:SetSize((size + 2) * k, (size + LABEL) * k)
    button:ClearAllPoints()
    button:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x * k, (y - LABEL / 2) * k)
    setItem(button, mark.item, mark.slot)
    button:Show()
end

local function coverAll()
    if not mayTouch() then return end                   -- the game hides them in a fight; done again afterwards
    local open = ns.db.locked and not ns.state.combat and ns.HudAlpha() > 0
    for _, hand in ipairs(HANDS) do
        for _, kind in ipairs({ "poison", "stone" }) do
            local mark = marks[hand][kind]
            cover(mark, open and mark:IsShown() and mark.item ~= nil)
        end
    end
    if list and list.mark then
        if open and list.mark:IsShown() then openList(list.mark) else closeList() end
    end
end

---------------------------------------------------------------------------
-- What to show
---------------------------------------------------------------------------
local function missing()
    -- [kind][slot] = { picture, item (to put on), low (about to run out), offer (trinkets) }
    local wanted = { poison = {}, stone = {}, trinket = {} }
    if ns.state.combat then return wanted end
    local level = Num(Call(UnitLevel, "player")) or 0
    local stones = wantedHere(ns.db.stones)
    local fleeting, last = ns.WatchPoison(), nil           -- nothing lasting on any weapon, as far as is known
    for _, hand in ipairs(ns.db.modules.poisons and HANDS or {}) do
        local subclass = weaponType(hand)
        local list = subclass and coatings(hand)
        if list then
            learn(hand, list)
            local poison, stone = timeLeft(list, "poison"), timeLeft(list, "stone")
            for _, entry in ipairs(list) do
                if entry.kind ~= "stone" and not (entry.id and ns.FLEETING_POISONS[ns.POISON_OF[entry.id] or ""]) then fleeting = false end
            end
            last = hand
            local charges = fewCharges(list)
            if level >= MIN_LEVEL and (not poison or (poison ~= true and poison < LOW_MS) or charges) then
                local item, following, list = pick("poison", hand)
                wanted.poison[hand] = { picture = ns.PoisonPicture(hand), item = item, next = following, choices = list,
                    low = poison ~= nil, charges = charges }
            end
            if stones and (not stone or (stone ~= true and stone < LOW_MS)) then
                local item, following, all = pick("stone", hand, subclass)
                if item then
                    wanted.stone[hand] = { picture = itemPicture(item), item = item, next = following, choices = all, low = stone ~= nil }
                end
            end
        end
    end
    -- Mutilate wants a lasting poison on the target: on the off hand, if there
    -- is one to put.
    if fleeting and last and level >= MIN_LEVEL then
        local item, following, all = pick("poison", last, nil, true)
        if item then
            wanted.poison[last] = { picture = itemPicture(item), item = item, next = following, choices = all }
        end
    end
    -- Never where the HUD cannot be seen: this one takes the mouse.
    if ns.db.modules.trinket and wantedHere(ns.db.trinkets) and ns.HudAlpha() > 0 then
        for slot, offer in pairs(ns.trinkets.Wanted()) do
            wanted.trinket[slot] = { picture = itemPicture(offer.item), item = offer.item, offer = offer }
        end
    end
    return wanted
end

-- While the HUD is being moved: everything that could be there.
local function examples()
    local wanted = { poison = {}, stone = {}, trinket = {} }
    for _, hand in ipairs(ns.db.modules.poisons and HANDS or {}) do
        wanted.poison[hand] = { picture = ns.PoisonPicture(hand) }
        if ns.db.stones ~= "never" then wanted.stone[hand] = { picture = ns.StonePicture() } end
    end
    if ns.db.modules.trinket then wanted.trinket[13] = { picture = ns.TrinketPicture() } end
    return wanted
end

function update()
    if not reminders.frame then return end
    local moving = not ns.db.locked and not ns.InCombat() and not ns.state.combat
    if moving and ns.Edit.IsDragging() then return end
    local wanted
    if ns.demo then
        wanted = ns.demo.phase == "rest" and examples() or { poison = {}, stone = {}, trinket = {} }
    else
        wanted = moving and examples() or missing()
    end
    local shown = {}
    for _, kind in ipairs(ns.ReminderOrder()) do
        for _, slot in ipairs(SLOTS_OF[kind]) do
            local mark, want = marks[slot][kind], wanted[kind][slot]
            if want then
                paint(mark, want)
                shown[#shown + 1] = mark
            else
                mark:Hide()
                mark.item, mark.offer, mark.next, mark.choices, mark.hovered = nil, nil, nil, nil, nil
            end
        end
    end
    arrange(shown)
    coverAll()
    reminders.wanted = wanted
end
reminders.Update = function() update() end

ns.Listen("INIT", function()
    local f = CreateFrame("Frame", nil, ns.root)
    reminders.frame = f
    f:SetSize(1, 1)
    for _, kind in ipairs(KINDS) do
        for _, slot in ipairs(SLOTS_OF[kind]) do
            local mark = UI.Icon(f, ns.db.sizes.poisons)
            ns.Method(mark.cd, "Hide")
            mark.label:ClearAllPoints()
            mark.label:SetPoint("TOP", mark, "BOTTOM", 0, -1)
            mark:Hide()
            mark.slot, mark.kind, mark.itemID = slot, kind, "reminder:" .. kind
            mark.editTitle = "REMINDER_" .. kind
            marks[slot][kind] = mark
            ns.Edit.Register(mark, "reminder")
            if kind == "trinket" then
                mark.clickable = true                   -- outside the edit mode too
                mark:EnableMouse(true)
                ns.Method(mark, "SetHitRectInsets", -2, -2, -2, -LABEL)      -- the word under it too
                mark:HookScript("OnMouseUp", onTrinket)
                hover(mark, mark)
            end
        end
    end
    reminders.marks = marks
    ns.OnUnit("UNIT_INVENTORY_CHANGED", "player", update)
    ns.On("WEAPON_ENCHANT_CHANGED", update)
    ns.On("BAG_UPDATE_DELAYED", update)
    ns.On("PLAYER_EQUIPMENT_CHANGED", update)
    ns.Listen("COMBAT", update)
    ns.Listen("VISIBILITY", update)
    ns.Every(2, "poisons", update)
end)
-- Before Edit.lua, which puts its handle on top of the block.
ns.Listen("LOCK", reminders.Update)
ns.Listen("TEST", reminders.Update)

-- At the saved place; never moved: left of the HUD, level with the energy bar.
function reminders:Place(_, anchor)
    self.enabled = ns.db.modules.poisons or ns.db.modules.trinket
    local layout, size = ns.RowLayout("poisons"), ns.db.sizes.poisons
    self.detached = layout.mode == "row" or layout.mode == "column"
    local f = self.frame
    f:ClearAllPoints()
    if self.detached and type(layout.x) == "number" and type(layout.y) == "number" then
        f:SetPoint(ns.GrowsLeft("poisons") and "TOPRIGHT" or "TOPLEFT", ns.root, "TOP", layout.x, layout.y)
    else
        f:SetPoint("TOPRIGHT", anchor or ns.root, "LEFT", -8, size / 2)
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
    local function click(kind)
        local out = {}
        for _, hand in ipairs(HANDS) do
            local button, mark = buttons[hand][kind], marks[hand][kind]
            out[#out + 1] = button == false and "refused" or button and button:IsShown() and "item " .. tostring(mark.item) or "no"
        end
        return kind .. " " .. table.concat(out, "/")
    end
    local layout = ns.RowLayout("poisons")
    ns.Print("Reminders: " .. tostring(layout.mode) .. (reminders.detached and " at " .. tostring(layout.x or "auto") .. "," .. tostring(layout.y or "auto") or "")
        .. "  click: " .. click("poison") .. "  " .. click("stone") .. "  hidden by the game in combat=" .. tostring(reminders.driven or false))
end)
