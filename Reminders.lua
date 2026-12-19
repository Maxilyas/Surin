-- Surin: missing poison reminder (out of combat only, where the weapon
-- enchant state is readable). One small marker per weapon without poison.
local _, ns = ...

local UI = ns.UI
local Call, Num, Bool, IsSecret = ns.Call, ns.Num, ns.Bool, ns.IsSecret

local reminders = { key = "poisons" }
ns.modules.poisons = reminders

local MIN_LEVEL = 20
local LOW_MS = 5 * 60 * 1000
local marks = {}

local function weaponState()
    if not GetWeaponEnchantInfo then return nil end
    local hasMain, mainLeft, _, _, hasOff, offLeft = Call(GetWeaponEnchantInfo)
    if IsSecret(hasMain) or IsSecret(hasOff) then return nil end
    return {
        { slot = 16, has = hasMain and true or false, left = Num(mainLeft) },
        { slot = 17, has = hasOff and true or false, left = Num(offLeft) },
    }
end

local function update()
    local f = reminders.frame
    if not f then return end
    local show = reminders.enabled and not ns.state.combat
    local level = Num(Call(UnitLevel, "player")) or 0
    local list = show and level >= MIN_LEVEL and weaponState() or nil
    local used = 0
    if list then
        for _, entry in ipairs(list) do
            local itemID = Num(Call(GetInventoryItemID, "player", entry.slot))
            local low = entry.has and entry.left and entry.left < LOW_MS
            if itemID and (not entry.has or low) then
                used = used + 1
                local mark = marks[used]
                local texture = Call(GetInventoryItemTexture, "player", entry.slot)
                if ns.Present(texture) then pcall(mark.icon.SetTexture, mark.icon, texture) end
                mark.label:SetText(entry.slot == 16 and ns.L.MH or ns.L.OH)
                if low then
                    mark:SetBorderColor(1, 0.75, 0.2, 1)
                    mark.icon:SetVertexColor(1, 0.9, 0.6)
                else
                    mark:SetBorderColor(1, 0.2, 0.18, 1)
                    mark.icon:SetVertexColor(1, 0.45, 0.42)
                end
                mark:Show()
            end
        end
    end
    for i = used + 1, #marks do
        marks[i]:Hide()
    end
end

ns.Listen("INIT", function()
    local f = CreateFrame("Frame", nil, ns.root)
    reminders.frame = f
    f:SetSize(1, 1)
    for i = 1, 2 do
        local mark = UI.Icon(f, 20)
        ns.Method(mark.cd, "Hide")
        mark.icon:SetDesaturated(true)
        mark.label:ClearAllPoints()
        mark.label:SetPoint("TOP", mark, "BOTTOM", 0, -1)
        mark:Hide()
        marks[i] = mark
    end
    ns.OnUnit("UNIT_INVENTORY_CHANGED", "player", update)
    ns.Listen("COMBAT", update)
    ns.Every(2, "poisons", update)
end)

-- Floats to the left of the HUD, level with the energy bar.
function reminders:Place(_, anchor)
    self.enabled = ns.db.modules.poisons
    local f = self.frame
    f:ClearAllPoints()
    f:SetPoint("RIGHT", anchor or ns.root, "LEFT", -8, 0)
    local size = 20
    for i, mark in ipairs(marks) do
        mark:ClearAllPoints()
        mark:SetIconSize(size)
        mark:SetPoint("RIGHT", f, "RIGHT", -(i - 1) * (size + 4), 0)
    end
    update()
    return 0
end
