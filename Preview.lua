-- Surin: the drawing of the HUD shown in the options window. It is made
-- from the saved settings and from what each row really holds, with the same
-- placement functions as the HUD itself (UI.CenterRow, UI.Grid): what it
-- shows is what the player gets. Nothing here comes from the fight, so no
-- hidden value is ever read.
--
-- Each part of the HUD is a button: clicking it opens its settings. While
-- ordering, the icons themselves are buttons too.
local _, ns = ...

local UI = ns.UI
local L = ns.L
local C = ns.Controls

local Preview = {}
ns.Preview = Preview

local GAP_ICON, GAP_TILE = 3, 4
local ORANGE = { 1.00, 0.52, 0.10 }
local RED = { 1.00, 0.20, 0.14 }
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local CAST_SPELL = 133                        -- Fireball, for the cast bar
local SAMPLE_TIMES = { 9, 5, 14, 18, 7, 4, 22, 8 }

---------------------------------------------------------------------------
-- What the parts hold
---------------------------------------------------------------------------
function Preview.SpellTexture(id)
    local get = C_Spell and C_Spell.GetSpellTexture
    return get and id and ns.Plain(ns.Call(get, id)) or nil
end
function Preview.SpellName(id)
    local get = C_Spell and C_Spell.GetSpellName
    return get and id and ns.Plain(ns.Call(get, id)) or nil
end

-- Picture of a maintenance tile (same rule as Auras.lua).
function Preview.TileSpell(key)
    local def = ns.AURAS[key]
    if def.icon then return def.icon end
    return (def.cast and ns.KnownSpell(def.cast)) or def.ids[#def.ids]
end

-- The tiles in their order; also right while the row is switched off.
local function tileItems()
    local tiles = ns.modules.tiles
    if tiles and tiles.enabled and tiles.inRow then return tiles.inRow end
    local list = {}
    for index, key in ipairs(ns.TILE_ORDER) do
        local place = ns.GetPlace("tile:" .. key)
        if ns.TileShown(key) and not (place and place.row == "free") then
            list[#list + 1] = { itemID = "tile:" .. key, key = key, spellID = Preview.TileSpell(key),
                order = (place and place.order) or index }
        end
    end
    table.sort(list, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.key < b.key
    end)
    return list
end

-- A few of the buffs and controls the player knows, as samples.
local function flowItems(flow, count)
    local keys = {}
    for key, def in pairs(ns.AURAS) do
        if def.flow == flow and def.cast and ns.KnownSpell(def.cast) then keys[#keys + 1] = key end
    end
    table.sort(keys)
    local list = {}
    for i = 1, math.min(count, #keys) do
        list[i] = { itemID = "active:" .. keys[i], key = keys[i], spellID = ns.KnownSpell(ns.AURAS[keys[i]].cast) }
    end
    return list
end

-- Spells drawn in the models of the welcome page for a row that the player
-- cannot fill yet: a rogue who starts out knows almost none.
local SAMPLE_SPELLS = {
    main = { "ghostlyStrike", "coldBlood", "bladeFlurry", "adrenalineRush", "vanish" },
    util = { "kick", "gouge", "kidneyShot", "blind", "evasion", "sprint" },
    buffs = { "bladeFlurry", "evasion", "sprint" },
    cc = { "cheapShot", "kidneyShot" },
}
local SAMPLE_TILES = { "snd", "rupture", "garrote" }
local SAMPLE_ITEMS = { "healingPotion", "healthstone", "bandage" }
local function samples(key)
    local list = {}
    if key == "tiles" then
        for i, tile in ipairs(SAMPLE_TILES) do
            list[i] = { itemID = "sample:" .. tile, key = tile, spellID = Preview.TileSpell(tile) }
        end
    elseif key == "items" then
        for _, def in ipairs(ns.CONSUMABLES) do
            for _, wanted in ipairs(SAMPLE_ITEMS) do
                if def.key == wanted then
                    local icon = C_Item and C_Item.GetItemIconByID
                    list[#list + 1] = { itemID = "sample:" .. wanted, key = wanted, texture = icon and ns.Plain(ns.Call(icon, def.ids[1])) }
                end
            end
        end
    else
        for i, spell in ipairs(SAMPLE_SPELLS[key]) do
            local ids = ns.SPELLS[spell].ids
            list[i] = { itemID = "sample:" .. spell, key = spell, spellID = ids[#ids] }
        end
    end
    return list
end

local function rowItems(key, state)
    if key == "tiles" then return tileItems() end
    if key == "util" and state == "stealth" then
        local openers = ns.Edit.RowItems("opener")
        if #openers > 0 then return openers end
    end
    return ns.Edit.RowItems(key)
end

---------------------------------------------------------------------------
-- Icons
---------------------------------------------------------------------------
local function newIcon(owner, part)
    local b = CreateFrame("Button", nil, part)
    local back = b:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0, 0, 0, 0.9)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.icon = icon
    b.border = UI.Border(b, 0, 0, 0, 1)
    b.time = UI.Text(b, 12)
    b.time:SetPoint("CENTER", b, "CENTER", 0, 0)
    b:EnableMouse(false)
    b:SetScript("OnClick", function(self)
        if part.key == "poisons" then
            if owner.onPart then owner.onPart(part.key) end
        elseif owner.onIcon and self.item then
            owner.onIcon(part.key, self.item)
        end
    end)
    b:SetScript("OnEnter", function(self) Preview.ItemTip(self, self.item, L.TIP_ORDER) end)
    b:SetScript("OnLeave", C.HideTip)
    return b
end

-- Tooltip of a spell or an item of the HUD, with one line of help.
function Preview.ItemTip(frame, item, line)
    if not GameTooltip or not item then return end
    GameTooltip:SetOwner(frame, "ANCHOR_TOP")
    local shown
    if item.item and item.item.slot then
        shown = pcall(GameTooltip.SetInventoryItem, GameTooltip, "player", item.item.slot)
    elseif item.item then
        shown = pcall(GameTooltip.SetItemByID, GameTooltip, item.item.itemID)
    elseif item.spellID then
        shown = pcall(GameTooltip.SetSpellByID, GameTooltip, item.spellID)
    end
    if not shown then GameTooltip:SetText(item.name or "Surin") end
    if line then GameTooltip:AddLine(line, 0.6, 1, 0.75, true) end
    GameTooltip:Show()
    C.BackTip(line)
end

function Preview.ItemTexture(item)
    return item.iconTexture or item.texture or Preview.SpellTexture(item.spellID)
end

local function setHalo(b, size, r, g, bl)
    if not r then
        if b.haloFrame then b.haloFrame:Hide() end
        return
    end
    if not b.haloFrame then
        b.haloFrame = CreateFrame("Frame", nil, b)
        b.haloFrame:SetAllPoints()
        b.haloFrame:SetFrameLevel(b:GetFrameLevel() + 3)
        b.halo = UI.Halo(b.haloFrame, b)
    end
    b.halo:Layout(UI.HaloSize(size))
    b.halo:Paint(r, g, bl)
    b.haloFrame:Show()
end

-- look: { dim = shade 0-1, gray, text, halo = { r, g, b }, soft = quiet halo,
-- edge = { r, g, b } }
local function paintIcon(b, item, size, look)
    b.item = item
    b:SetSize(size, size)
    local texture = Preview.ItemTexture(item)
    if not (texture and pcall(b.icon.SetTexture, b.icon, texture)) then b.icon:SetTexture(QUESTION) end
    local shade = look.dim or 1
    b.icon:SetVertexColor(shade, shade, shade)
    ns.Method(b.icon, "SetDesaturated", look.gray and true or false)
    UI.SetFont(b.time, math.max(8, math.floor(size * 0.42)))
    b.time:SetText(look.text or "")
    local edge = look.edge
    b.border:SetColor(edge and edge[1] or 0, edge and edge[2] or 0, edge and edge[3] or 0, 1)
    local halo = look.halo
    setHalo(b, size, halo and halo[1], halo and halo[2], halo and halo[3])
    if b.haloFrame then b.haloFrame:SetAlpha(look.soft and 0.6 or 1) end
    b:Show()
end

---------------------------------------------------------------------------
-- Parts
---------------------------------------------------------------------------
local PreviewMixin = {}

function PreviewMixin:Part(key)
    local p = self.parts[key]
    if p then return p end
    p = CreateFrame("Button", nil, self.hud)
    p.key = key
    p.icons, p.used = {}, 0
    local tint = p:CreateTexture(nil, "BACKGROUND", nil, -6)
    tint:SetPoint("TOPLEFT", p, "TOPLEFT", -4, 3)
    tint:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 4, -3)
    tint:SetColorTexture(1, 1, 1, 0.13)
    tint:Hide()
    p.tint = tint
    -- Outline of the part whose settings are open.
    local mark = CreateFrame("Frame", nil, p)
    mark:SetPoint("TOPLEFT", p, "TOPLEFT", -4, 3)
    mark:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 4, -3)
    mark:SetFrameLevel(p:GetFrameLevel() + 8)
    ns.Method(mark, "SetIgnoreParentAlpha", true)       -- clear on a faded part too
    mark.border = UI.Border(mark, 1, 1, 1, 1)
    mark.border[1]:SetHeight(1.5)
    mark.border[2]:SetHeight(1.5)
    mark.border[3]:SetWidth(1.5)
    mark.border[4]:SetWidth(1.5)
    mark:Hide()
    p.mark = mark
    if self.onPart then
        p:SetScript("OnEnter", function() tint:Show() if self.onHover then self.onHover(key) end end)
        p:SetScript("OnLeave", function() tint:Hide() if self.onHover then self.onHover(nil) end end)
        p:SetScript("OnClick", function() self.onPart(key) end)
    else
        p:EnableMouse(false)
    end
    self.parts[key] = p
    return p
end

local function nextIcon(self, part)
    part.used = part.used + 1
    local b = part.icons[part.used]
    if not b then
        b = newIcon(self, part)
        part.icons[part.used] = b
    end
    b:EnableMouse(self.view.arrange and self.onIcon ~= nil or false)
    return b
end

-- Places a part and remembers the room it takes. x, y: its top-left corner
-- from the HUD's top centre.
function PreviewMixin:Put(part, x, y, w, h)
    part:SetSize(math.max(1, w), math.max(1, h))
    part:ClearAllPoints()
    part:SetPoint("TOPLEFT", self.hud, "TOP", x, y)
    -- Thin bars are easier to click than they look.
    local pad = h < 12 and -3 or 0
    part:SetHitRectInsets(0, 0, pad, pad)
    self:Grow(x, y, w, h, part.key)
    part:Show()
end
-- key: the part it belongs to; the zoom looks at the middle of a part.
function PreviewMixin:Grow(x, y, w, h, key)
    if key then
        local at = self.places[key]
        if at then
            at.left, at.right = math.min(at.left, x), math.max(at.right, x + w)
            at.top, at.bottom = math.max(at.top, y), math.min(at.bottom, y - h)
        else
            self.places[key] = { left = x, right = x + w, top = y, bottom = y - h }
        end
    end
    local box = self.box
    box.left, box.right = math.min(box.left, x), math.max(box.right, x + w)
    box.top, box.bottom = math.max(box.top, y), math.min(box.bottom, y - h)
end

-- Largest scale at which a box fits in the drawing, with the HUD in the
-- middle: as much room on the right as on the left.
local MARGIN = 8
function PreviewMixin:Fit(box, zoom)
    local margin = MARGIN
    return math.min(zoom, self.width / (2 * math.max(-box.left, box.right) + margin * 2), self.height / (box.top - box.bottom + margin * 2))
end

-- A part with nothing in it still has to be found and clicked.
local function placeholder(part, text, size)
    if not part.empty then
        part.empty = part:CreateTexture(nil, "BACKGROUND", nil, -5)
        part.empty:SetAllPoints()
        part.empty:SetColorTexture(1, 1, 1, 0.08)
        part.emptyText = C.Label(part, 9, C.COLORS.soft)
        part.emptyText:SetPoint("CENTER", part, "CENTER", 0, 0)
        part.emptyText:SetWordWrap(false)
    end
    part.empty:SetShown(text ~= nil)
    part.emptyText:SetShown(text ~= nil)
    if text then
        part.emptyText:SetText(text)
        UI.SetFont(part.emptyText, math.max(8, math.min(11, math.floor((size or 12) * 0.8))), "")
    end
end

-- In combat, only the part whose settings are open shows its alerts and
-- timers: all of them at once would hide what is being set. Kick lights up
-- for its own row and for the target's cast. Nothing chosen: all of them.
function PreviewMixin:Lit(partKey, key)
    local selected = self.view.selected
    return selected == nil or selected == partKey or (selected == "castbar" and key == "kick")
end

-- How an icon looks in the state being shown.
function PreviewMixin:Look(partKey, item, index, count)
    local view, glow = self.view, ns.db.glow
    local look = {}
    local key = item.key
    if view.arrange then
        -- Ordering: plain pictures, the chosen one framed in gold.
        if view.picked then
            if view.picked == item.itemID then look.edge = { 1, 0.82, 0.25 } look.halo = { 1, 0.78, 0.05 } else look.dim = 0.65 end
        end
        return look
    end
    if view.calm then return look end
    local combat, stealth = view.state == "combat", view.state == "stealth"
    if view.state ~= "rest" and not (stealth and (partKey == "tiles" or partKey == "buffs")) and not self:Lit(partKey, key) then
        return look
    end
    if partKey == "tiles" then
        if not combat then
            look.dim, look.gray = 0.45, true
        elseif key == "snd" then
            look.text = "3"
            if glow.expiring then look.halo = ORANGE end
        elseif index == count and count > 2 then
            look.dim, look.gray = 0.6, true
            if glow.missing then look.edge, look.halo = RED, RED end
        else
            look.text = tostring(SAMPLE_TIMES[index] or 9)
        end
    elseif partKey == "buffs" then
        if combat then look.text = tostring(SAMPLE_TIMES[index] or 9) else look.dim, look.gray = 0.4, true end
    elseif combat then
        if key == "shank" and glow.shank or key == "riposte" and glow.riposte then
            look.halo = { UI.HighlightColor() }
        elseif key == "kick" and glow.interrupt or key == "feint" and glow.feint then
            look.halo = RED
        elseif key == "coldBlood" and glow.coldBlood or key == "thistleTea" and glow.tea then
            look.halo = { UI.HighlightColor() }
        elseif ns.BIG_COOLDOWNS[key] and glow.forgotten and self:Lit(partKey) then
            look.halo, look.soft = { UI.ThemeAccent() }, true
        elseif index % 3 == 2 and self:Lit(partKey) then
            look.dim, look.text = 0.35, tostring(SAMPLE_TIMES[index] or 9)
        end
    elseif stealth and glow.garroteWindow and (key == "garrote" or key == "ambush") then
        look.halo = { UI.HighlightColor() }
    end
    if not ns.db.countdownNumbers and partKey ~= "tiles" then look.text = nil end
    return look
end

function PreviewMixin:Icons(part, items, size)
    local list = {}
    for i, item in ipairs(items) do
        local b = nextIcon(self, part)
        paintIcon(b, item, size, self:Look(part.key, item, i, #items))
        list[i] = b
    end
    return list
end

---------------------------------------------------------------------------
-- Bars
---------------------------------------------------------------------------
local function barTexture(part, field, file, layer, sub)
    if not part[field] then
        part[field] = part:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
        part[field]:SetTexture(file)
    end
    return part[field]
end

-- Dark track with a coloured fill. from: "LEFT" or "RIGHT".
local function drawBar(part, field, x, width, height, share, r, g, b, from)
    local back = barTexture(part, field .. "Back", UI.WHITE, "BACKGROUND", 0)
    back:SetVertexColor(0.035, 0.04, 0.055, 0.92)
    back:ClearAllPoints()
    back:SetPoint("TOPLEFT", part, "TOPLEFT", x, 0)
    back:SetSize(width, height)
    local fill = barTexture(part, field .. "Fill", UI.TEX.bar)
    fill:SetVertexColor(r, g, b)
    fill:ClearAllPoints()
    fill:SetSize(math.max(1, (width - 2) * share), math.max(1, height - 2))
    if from == "RIGHT" then
        fill:SetPoint("TOPRIGHT", part, "TOPLEFT", x + width - 1, -1)
    else
        fill:SetPoint("TOPLEFT", part, "TOPLEFT", x + 1, -1)
    end
    fill:SetShown(share > 0)
end

function PreviewMixin:DrawCombo(part, width, height)
    local view = self.view
    local r, g, b = UI.ThemeAccent()
    local gap, slots = 3, 5
    local each = (width - gap * (slots - 1)) / slots
    local threshold = ns.FinisherAt()
    local points = view.calm and 3 or (view.state == "combat" and threshold or 0)
    local hot = points >= threshold and not view.calm
    part.pips = part.pips or {}
    for i = 1, slots do
        local pip = part.pips[i]
        if not pip then
            pip = {
                glow = part:CreateTexture(nil, "BACKGROUND", nil, -3),
                back = part:CreateTexture(nil, "BACKGROUND", nil, 1),
                fill = part:CreateTexture(nil, "ARTWORK"),
            }
            pip.glow:SetTexture(UI.TEX.pipGlow)
            pip.back:SetTexture(UI.TEX.pip)
            pip.back:SetVertexColor(0.05, 0.055, 0.07, 0.95)
            pip.fill:SetTexture(UI.TEX.pip)
            part.pips[i] = pip
        end
        local x = (i - 1) * (each + gap)
        for name, pad in pairs({ back = 0, fill = -1, glow = 10 }) do
            pip[name]:ClearAllPoints()
            pip[name]:SetPoint("TOPLEFT", part, "TOPLEFT", x - pad, pad)
            pip[name]:SetSize(each + 2 * pad, height + 2 * pad)
        end
        local cr, cg, cb = r, g, b
        if hot then
            cr, cg, cb = 1, 0.80, 0.28
            if i >= 5 then cr, cg, cb = 1, 0.25, 0.22 end
        end
        pip.fill:SetVertexColor(cr, cg, cb)
        pip.fill:SetShown(i <= points)
        pip.glow:SetVertexColor(cr, cg, cb, 0.7)
        pip.glow:SetShown(hot and i <= points and ns.db.glow.finisher and self:Lit("combo"))
    end
end

function PreviewMixin:DrawEnergy(part, width, height)
    local db, view = ns.db, self.view
    local theme = ns.Theme()
    local maxPower = ns.Num(ns.Call(UnitPowerMax, "player", 3)) or 100
    if maxPower <= 0 then maxPower = 100 end
    local share = view.calm and 0.64 or (view.state == "combat" and 0.95 or 1)
    drawBar(part, "energy", 0, width, height, share, theme.energy[1], theme.energy[2], theme.energy[3])
    if not part.text then
        part.text = UI.Text(part, 12)
        part.text:SetPoint("CENTER", part, "CENTER", 0, 0)
    end
    UI.SetFont(part.text, math.max(9, math.floor(height * 0.72)))
    part.text:SetText(tostring(math.floor(maxPower * share + 0.5)))
    part.text:SetShown(db.energyText)
    local module = ns.modules.energy
    for field, cost in pairs({ builderMark = module.builderCost or 45, finisherMark = module.finisherCost or 35 }) do
        local mark = barTexture(part, field, UI.WHITE, "OVERLAY", 1)
        if field == "builderMark" then mark:SetVertexColor(1, 1, 1, 0.65) else mark:SetVertexColor(1, 0.82, 0.25, 0.95) end
        mark:ClearAllPoints()
        mark:SetSize(1, math.max(1, height - 2))
        mark:SetPoint("TOPLEFT", part, "TOPLEFT", 1 + (width - 2) * cost / maxPower, -1)
        mark:SetShown(db.energyTicks and cost < maxPower)
    end
    if not part.capFrame then
        part.capFrame = CreateFrame("Frame", nil, part)
        part.capFrame:SetAllPoints()
        part.halo = UI.Halo(part.capFrame, part)
        part.halo:Paint(RED[1], RED[2], RED[3])
    end
    part.halo:Layout(math.max(4, math.floor(9 * (db.glowSize or 1) + 0.5)), 1)
    part.capFrame:SetShown(view.state == "combat" and not view.calm and db.energyCapGlow and self:Lit("energy") and true or false)
end

function PreviewMixin:DrawSwing(part, width, height)
    local view = self.view
    local moving = view.calm or view.state == "combat"
    local r, g, b = UI.ThemeAccent()
    local both = ns.db.swingOffhand
    local half = both and (width - 3) / 2 or width
    drawBar(part, "main", 0, half, height, moving and 0.6 or 0, 0.92, 0.94, 1.0)
    drawBar(part, "off", half + 3, math.max(3, half), height, moving and 0.35 or 0, r, g, b, "RIGHT")
    part.offBack:SetShown(both)
    if not both then part.offFill:Hide() end
end

function PreviewMixin:DrawCast(part, width, height)
    local view = self.view
    local on = view.calm or view.state == "combat"
    local icon = barTexture(part, "castIcon", QUESTION)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetTexture(Preview.SpellTexture(CAST_SPELL) or QUESTION)
    icon:ClearAllPoints()
    icon:SetPoint("TOPLEFT", part, "TOPLEFT", 0, 0)
    icon:SetSize(height, height)
    icon:SetVertexColor(on and 1 or 0.4, on and 1 or 0.4, on and 1 or 0.4)
    drawBar(part, "cast", height + 2, width - height - 2, height, on and 0.62 or 0, 0.92, 0.22, 0.18)
    if not part.text then
        part.text = UI.Text(part, 10)
        part.text:SetPoint("CENTER", part, "CENTER", height / 2, 0)
        part.text:SetWordWrap(false)
    end
    UI.SetFont(part.text, math.max(8, math.floor(height * 0.8)))
    part.text:SetText(on and (Preview.SpellName(CAST_SPELL) or L.PART_castbar) or L.PART_castbar)
    part.text:SetTextColor(on and 1 or 0.62, on and 1 or 0.62, on and 1 or 0.62)
end

-- The PvP block: the focus at the bottom, two controls over it. Returns its
-- height.
local PVP_LINES = { { "sap", 0.8, "36" }, { "blind", 0.6, "6" } }
function PreviewMixin:DrawPvp(part, width, size)
    local db, view = ns.db, self.view
    local r, g, b = UI.ThemeAccent()
    local rows = {}
    if db.pvpFocus then
        rows[1] = { spell = CAST_SPELL, name = L.PVP_FOCUS_NAME, share = view.state == "combat" and 0.62 or 0, color = { 0.92, 0.22, 0.18 } }
    end
    for _, one in ipairs(db.pvpTimers and PVP_LINES or {}) do
        local ids = ns.SPELLS[one[1]].ids
        rows[#rows + 1] = { spell = ids[#ids], name = L.PVP_EXAMPLE, share = one[2], time = one[3], color = { r, g, b } }
    end
    if #rows == 0 then rows[1] = { spell = 2094, name = L.PART_pvp, share = 0, color = { r, g, b } } end
    local height = #rows * (size + 2) - 2
    part.rows = part.rows or {}
    for i, row in ipairs(rows) do
        local line = part.rows[i]
        if not line then
            line = CreateFrame("Frame", nil, part)
            line.text, line.time = UI.Text(line, 10), UI.Text(line, 10)
            line.text:SetWordWrap(false)
            part.rows[i] = line
        end
        line:SetSize(width, size)
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", part, "TOPLEFT", 0, -(#rows - i) * (size + 2))
        local icon = barTexture(line, "icon", QUESTION)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        icon:SetTexture(Preview.SpellTexture(row.spell) or QUESTION)
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", line, "TOPLEFT", 0, 0)
        icon:SetSize(size, size)
        drawBar(line, "bar", size + 2, width - size - 2, size, row.share, row.color[1], row.color[2], row.color[3])
        for _, text in ipairs({ line.text, line.time }) do UI.SetFont(text, math.max(8, math.floor(size * 0.68))) end
        line.text:ClearAllPoints()
        line.text:SetPoint("CENTER", line, "CENTER", size / 2, 0)
        line.text:SetText(row.name)
        line.time:ClearAllPoints()
        line.time:SetPoint("RIGHT", line, "RIGHT", -4, 0)
        line.time:SetText(row.time or "")
        line:Show()
    end
    for i = #rows + 1, #part.rows do part.rows[i]:Hide() end
    return height
end

---------------------------------------------------------------------------
-- Zoom. The point of the HUD under the cursor is kept for the next drawing;
-- Center() forgets it: the zoom is then on the selected part.
---------------------------------------------------------------------------
function PreviewMixin:AimAtCursor()
    local seen, frame = self.seen, self.frame
    local px, py = GetCursorPosition()
    local scale = frame:GetEffectiveScale()
    local cx, cy = frame:GetCenter()
    if not (seen and px and cx and scale and scale > 0) then return end
    local dx, dy = px / scale - cx, py / scale - cy
    self.under = { x = seen.x + dx / seen.scale, y = seen.y + dy / seen.scale, dx = dx, dy = dy }
end
function PreviewMixin:Center()
    self.under, self.look = nil, nil
end

---------------------------------------------------------------------------
-- What stands away from the HUD. Drawn at its real place as long as the
-- whole stays readable. Further away, the empty space is shortened: each
-- piece keeps its side of the HUD and its order, and none covers another.
-- When that is not enough, what is above or below the HUD slides over it,
-- up to the HUD's own edge (negative shares).
---------------------------------------------------------------------------
local READABLE, EXACT = 1.05, 0.94        -- scale wanted; scale accepted to keep the real places
local SHORTER = { 1, 0.8, 0.6, 0.45, 0.3, 0.2, 0.1, 0, -0.2, -0.4, -0.6, -0.8, -1 }
local SPACE = 8                           -- least space between two pieces
local ALIGN = 24                          -- closer than this, edges are lined up

-- Empty space between two stretches of an axis; negative when they overlap.
local function between(a1, a2, b1, b2)
    return math.max(b1 - a2, a1 - b2)
end

local function shorten(low, high, from, to, share)
    share = math.max(0, share)
    if high <= from then return from - (from - high) * share - (high - low) end
    if low >= to then return to + (low - to) * share end
    return low
end

-- Returns true when distances had to be shortened.
function PreviewMixin:Spread(apart, zoom)
    if #apart == 0 then return false end
    local hud = self.box
    local alone = self:Fit(hud, zoom)
    -- Nearest to the HUD first: the others make room for them.
    for _, p in ipairs(apart) do
        p.far = math.max(0, between(p.x, p.x + p.w, hud.left, hud.right)) + math.max(0, between(p.y - p.h, p.y, hud.bottom, hud.top))
    end
    table.sort(apart, function(a, b)
        if a.far ~= b.far then return a.far < b.far end
        if a.x ~= b.x then return a.x < b.x end
        return a.y > b.y
    end)
    local best, bestScale, bestShare
    for _, share in ipairs(SHORTER) do
        local box = { left = hud.left, right = hud.right, top = hud.top, bottom = hud.bottom }
        local spots = {}
        for i, p in ipairs(apart) do
            local x = shorten(p.x, p.x + p.w, hud.left - SPACE, hud.right + SPACE, share)
            local bottom = shorten(p.y - p.h, p.y, hud.bottom - SPACE, hud.top + SPACE, share)
            if share < 0 and between(p.y - p.h, p.y, hud.bottom, hud.top) >= 0 then
                if x < hud.left then
                    x = x - share * (hud.left - x)
                elseif x + p.w > hud.right then
                    x = x + share * (x + p.w - hud.right)
                end
            end
            if share < 1 then
                for _ = 1, #apart do
                    local moved = false
                    for j = 1, i - 1 do
                        local q, spot = apart[j], spots[j]
                        local gapX = between(x, x + p.w, spot.x, spot.x + q.w)
                        local gapY = between(bottom, bottom + p.h, spot.y - q.h, spot.y)
                        if gapX < 0 and gapY < 0 then
                            -- Apart in reality: apart here, on the same side.
                            local realX = between(p.x, p.x + p.w, q.x, q.x + q.w)
                            local realY = between(p.y - p.h, p.y, q.y - q.h, q.y)
                            if realX >= 0 or realY >= 0 then
                                if realX >= realY then
                                    x = p.x < q.x and spot.x - SPACE - p.w or spot.x + q.w + SPACE
                                else
                                    bottom = p.y > q.y and spot.y + SPACE or spot.y - q.h - SPACE - p.h
                                end
                                moved = true
                            end
                        end
                    end
                    if not moved then break end
                end
            end
            -- One above the other on the same side: same outer edge.
            for j = 1, share < 1 and i - 1 or 0 do
                local q, spot = apart[j], spots[j]
                if between(bottom, bottom + p.h, spot.y - q.h, spot.y) >= 0 then
                    local lined = x
                    if p.x + p.w / 2 < 0 and q.x + q.w / 2 < 0 then
                        lined = spot.x
                    elseif p.x + p.w / 2 > 0 and q.x + q.w / 2 > 0 then
                        lined = spot.x + q.w - p.w
                    end
                    -- Only if the way is free.
                    local free = math.abs(lined - x) < ALIGN and (between(lined, lined + p.w, hud.left, hud.right) >= 0
                        or between(bottom, bottom + p.h, hud.bottom, hud.top) >= 0)
                    for k = 1, i - 1 do
                        local other = spots[k]
                        if between(lined, lined + p.w, other.x, other.x + apart[k].w) < 0
                            and between(bottom, bottom + p.h, other.y - apart[k].h, other.y) < 0 then free = false end
                    end
                    if free then x = lined end
                end
            end
            spots[i] = { x = x, y = bottom + p.h }
            box.left, box.right = math.min(box.left, x), math.max(box.right, x + p.w)
            box.top, box.bottom = math.max(box.top, bottom + p.h), math.min(box.bottom, bottom)
        end
        local scale = self:Fit(box, zoom)
        if not best or scale > bestScale then best, bestScale, bestShare = spots, scale, share end
        if scale >= math.min(alone, share == 1 and EXACT or READABLE) then break end
    end
    for i, p in ipairs(apart) do p.place(best[i].x, best[i].y) end
    return bestShare < 1
end

---------------------------------------------------------------------------
-- Drawing
--   view.state     "rest" | "combat" | "stealth"
--   view.calm      no alert and no timer (the models of the welcome page)
--   view.modules   parts switched on (default: the player's)
--   view.all       parts switched off are drawn too, faded
--   view.selected  part whose settings are open
--   view.arrange   ordering icons; view.picked: the icon chosen
--   view.opacity   opacity of the whole
--   view.zoom      largest scale, instead of the drawing's own
--   view.magnify   1 = everything fits; more: closer, on the selected part
--                  or where the wheel was turned
---------------------------------------------------------------------------
local OFF = 0.28          -- opacity of a part that is switched off

local function perLineOf(layout)
    return math.max(0, tonumber(layout.perLine) or 0)
end

function PreviewMixin:Draw(view)
    self.view = view
    if view.arrange then view.calm = true end
    self.sampled = false            -- true when a model shows spells not learnt yet
    local db = ns.db
    local modules = view.modules or db.modules
    local sizes, width = db.sizes, db.width
    self.box = { left = -width / 2, right = width / 2, top = 0, bottom = 0 }
    self.places = {}
    for _, p in pairs(self.parts) do
        p:Hide()
        p.used = 0
        for _, icon in ipairs(p.icons) do icon:Hide() end
    end
    local function wanted(key)
        return modules[key] or view.all
    end
    local function finish(part)
        part:SetAlpha(modules[part.key] and 1 or OFF)
        part.mark:SetShown(view.selected == part.key)
        part.mark.border:SetColor(C.Accent())
    end

    -- The target's cast and the PvP block are for fights, the reminders for the
    -- time between them: a player may well put them at the same place. Where they
    -- would cover each other, only the ones of the state drawn are, or those whose
    -- settings are open.
    local fights = view.state == "combat" or view.calm
    if view.selected == "pvp" or view.selected == "castbar" then fights = true
    elseif view.selected == "poisons" or view.selected == "trinket" then fights = false end
    local reminders = {}                    -- { x, y, w, h } of those moved out of their usual place
    if not view.modules then
        local size, layout, count = sizes.poisons, ns.RowLayout("poisons"), 0
        for _, kind in ipairs(ns.ReminderOrder()) do
            local there = wanted(kind == "trinket" and "trinket" or "poisons") and (kind ~= "stone" or ns.db.stones ~= "never")
            local place = there and ns.ReminderPlace(kind)
            local own = place and (place.size or size)
            if place then
                reminders[#reminders + 1] = { place.x - own / 2, place.y + own / 2, own, own }
            elseif there then
                count = count + 1
            end
        end
        if count > 0 and layout.mode ~= "stack" and type(layout.x) == "number" and type(layout.y) == "number" then
            local along = perLineOf(layout) > 0 and math.min(count, perLineOf(layout)) or count
            local w, h = along * (size + 4) - 4, math.ceil(count / along) * (size + 4) - 4
            if layout.mode ~= "row" then w, h = h, w end
            reminders[#reminders + 1] = { layout.x - (layout.grow == "left" and w or 0), layout.y, w, h }
        end
    end
    local taken = {}                        -- rectangles of the fight, once drawn
    local function covers(x, y, w, h, list)
        for _, r in ipairs(list) do
            if x < r[1] + r[3] and r[1] < x + w and y > r[2] - r[4] and r[2] > y - h then return true end
        end
        return false
    end
    -- May a block of the fight be drawn there?
    local function fighting(x, y, w, h)
        if not fights and covers(x, y, w, h, reminders) then return false end
        taken[#taken + 1] = { x, y, w, h }
        return true
    end

    -- Above the HUD, or on its own: the target's cast.
    local moved = {}
    if wanted("castbar") then
        local part, height = self:Part("castbar"), sizes.castbar
        local x, y = nil, nil
        if not view.modules then x, y = ns.BlockPlace("castbar") end
        if x then x = x - height - 2 end                                     -- its picture is on the left
        if fighting(x or -width / 2, y or height + 5, width, height) then
            self:DrawCast(part, width, height)
            if x then
                moved[#moved + 1] = { x = x, y = y, w = width, h = height, place = function(px, py)
                    self:Put(part, px, py, width, height)
                    finish(part)
                end }
            else
                self:Put(part, -width / 2, height + 5, width, height)
                finish(part)
            end
        end
    end

    -- Over it, or where it was moved: the PvP block.
    -- Switched off, it only appears while its page is open: it would make the
    -- whole drawing smaller for those who do not use it.
    if modules.pvp or view.all and view.selected == "pvp" then
        local part, size = self:Part("pvp"), sizes.pvp
        local height = self:DrawPvp(part, width, size)
        local x, y = ns.BlockPlace("pvp")
        if x then y = y - ns.modules.pvp:Height() + height end               -- its lines stand at the bottom of the room it takes
        local over = wanted("castbar") and not ns.BlockPlace("castbar") and sizes.castbar + 9 or 5
        if fighting(x or -width / 2, y or over + height, width, height) then
            if x then
                moved[#moved + 1] = { x = x, y = y, w = width, h = height, place = function(px, py)
                    self:Put(part, px, py, width, height)
                    finish(part)
                end }
            else
                self:Put(part, -width / 2, over + height, width, height)
                finish(part)
            end
        end
    end

    -- The stack, as in Layout.lua.
    local y, energyY = 0, nil
    local detached = {}
    for _, key in ipairs(ns.STACK) do
        if wanted(key) then
            local part, size, height = self:Part(key), sizes[key], 0
            if key == "combo" or key == "energy" or key == "swing" then
                height = size
                if key == "combo" then self:DrawCombo(part, width, height)
                elseif key == "energy" then self:DrawEnergy(part, width, height) energyY = y
                else self:DrawSwing(part, width, height) end
                self:Put(part, -width / 2, -y, width, height)
            elseif key == "buffs" then
                -- Own buffs from the left, controls from the middle.
                local half = width / 2
                local each = math.max(1, math.min(3, math.floor((half - 6) / (size + GAP_ICON))))
                local left, right = flowItems("buffs", each), flowItems("cc", each)
                if view.modules and #left + #right == 0 then
                    left, right = samples("buffs"), samples("cc")
                    self.sampled = true
                end
                local both = {}
                for _, item in ipairs(left) do both[#both + 1] = item end
                for _, item in ipairs(right) do both[#both + 1] = item end
                for i, b in ipairs(self:Icons(part, both, size)) do
                    b:ClearAllPoints()
                    if i <= #left then
                        b:SetPoint("TOPLEFT", part, "TOPLEFT", (i - 1) * (size + GAP_ICON), 0)
                    else
                        b:SetPoint("TOPLEFT", part, "TOP", 6 + (i - #left - 1) * (size + GAP_ICON), 0)
                    end
                end
                placeholder(part, #both == 0 and L.PART_buffs or nil, size)
                height = size
                self:Put(part, -width / 2, -y, width, height)
            else
                local items = rowItems(key, view.state)
                if view.modules and #items == 0 then
                    items = samples(key)
                    self.sampled = true
                end
                local layout = key ~= "tiles" and ns.RowLayout(key) or {}
                local gap = key == "tiles" and GAP_TILE or GAP_ICON
                local count = #items
                if layout.mode == "row" or layout.mode == "column" then
                    if count > 0 or view.all then
                        detached[#detached + 1] = { key = key, part = part, layout = layout, y = y, items = items, size = size }
                    end
                elseif count == 0 then
                    if view.all then
                        placeholder(part, L["PART_" .. key], size)
                        height = math.min(size, 18)
                        self:Put(part, -width / 2, -y, width, height)
                    end
                else
                    placeholder(part, nil)
                    local perLine = perLineOf(layout)
                    if perLine == 0 then perLine = math.max(1, math.floor((width + gap) / (size + gap))) end
                    perLine = math.min(perLine, count)
                    local rowWidth = perLine * size + (perLine - 1) * gap
                    height = UI.CenterRow(part, self:Icons(part, items, size), size, gap, rowWidth)
                    self:Put(part, -rowWidth / 2, -y, rowWidth, height)
                end
            end
            finish(part)
            if height > 0 then y = y + height + ns.STACK_GAP[key] end
        end
    end

    -- Left of the energy bar, or where they were moved: the reminders
    -- between fights. The trinket is a part of its own.
    local apart = moved
    do
        local size, layout = sizes.poisons, ns.RowLayout("poisons")
        local resting = view.state ~= "combat" or view.calm
        local block = {}                    -- { icon, part }, in order
        local function draw(kind, key, texture)
            local part = self:Part(key)
            local place = not view.modules and ns.ReminderPlace(kind) or nil
            local own = place and place.size or size
            if place and fights and covers(place.x - own / 2, place.y + own / 2, own, own, taken) then return end
            local edge = kind == "trinket" and { UI.ThemeAccent() } or RED
            if place and key == "poisons" and view.selected == key then edge = { C.Accent() } end
            local b = nextIcon(self, part)
            paintIcon(b, { itemID = "reminder:" .. kind, texture = texture }, own,
                { gray = not resting, dim = resting and 1 or 0.45, edge = resting and edge or nil })
            b:EnableMouse(false)
            if not place then
                block[#block + 1] = { icon = b, part = part }
                return
            end
            apart[#apart + 1] = { x = place.x - own / 2, y = place.y + own / 2, w = own, h = own, place = function(px, py)
                b:ClearAllPoints()
                if key == "trinket" then
                    b:SetPoint("TOPLEFT", part, "TOPLEFT", 0, 0)
                    self:Put(part, px, py, own, own)
                    finish(part)
                else
                    -- The part stays with the block: this one is clicked itself.
                    b:EnableMouse(self.onPart ~= nil)
                    b:SetPoint("TOPLEFT", self.hud, "TOP", px, py)
                    self:Grow(px, py, own, own, key)
                end
            end }
        end
        for _, kind in ipairs(ns.ReminderOrder()) do
            if kind == "trinket" then
                local texture = ns.TrinketPicture() or (not view.modules and ns.TRINKET_ICON)
                if wanted("trinket") and texture then draw(kind, "trinket", texture) end
            elseif wanted("poisons") and (kind == "poison" or ns.db.stones ~= "never") then
                draw(kind, "poisons", (kind == "poison" and ns.PoisonPicture() or kind == "stone" and ns.StonePicture()) or QUESTION)
            end
        end
        if wanted("poisons") then
            -- Shown even with nothing left in the block: its icons are its children.
            local part = self:Part("poisons")
            part:SetSize(1, 1)
            part:ClearAllPoints()
            part:SetPoint("TOPLEFT", self.hud, "TOP", 0, 0)
            part:Show()
            finish(part)
            part.mark:Hide()
        end
        local step = size + 4
        local perLine = layout.mode ~= "stack" and perLineOf(layout) or 0
        if perLine == 0 then perLine = math.max(1, #block) end
        local columns, lines = 0, 0
        for i, one in ipairs(block) do
            local along, across = (i - 1) % perLine, math.floor((i - 1) / perLine)
            if layout.mode == "row" then one.column, one.line = along, across else one.column, one.line = across, along end
            columns, lines = math.max(columns, one.column + 1), math.max(lines, one.line + 1)
        end
        local w, h = columns * step - 4, lines * step - 4
        local toLeft = layout.mode ~= "stack" and layout.grow == "left"
        if toLeft then for _, one in ipairs(block) do one.column = columns - 1 - one.column end end
        local function putBlock(px, py)
            for _, key in ipairs({ "poisons", "trinket" }) do
                local part, left, right, top, bottom = self:Part(key), nil, nil, nil, nil
                for _, one in ipairs(block) do
                    if one.part == part then
                        left, right = math.min(left or one.column, one.column), math.max(right or one.column, one.column)
                        top, bottom = math.min(top or one.line, one.line), math.max(bottom or one.line, one.line)
                    end
                end
                if left then
                    for _, one in ipairs(block) do
                        if one.part == part then
                            one.icon:ClearAllPoints()
                            one.icon:SetPoint("TOPLEFT", part, "TOPLEFT", (one.column - left) * step, -(one.line - top) * step)
                        end
                    end
                    self:Put(part, px + left * step, py - top * step, (right - left + 1) * step - 4, (bottom - top + 1) * step - 4)
                    finish(part)
                end
            end
        end
        if #block > 0 then
            -- The trinket may stand between the poison and the stone.
            self:Part("trinket"):SetFrameLevel(self:Part("poisons"):GetFrameLevel() + 6)
            if layout.mode ~= "stack" and type(layout.x) == "number" and type(layout.y) == "number" then
                if fights and covers(layout.x - (toLeft and w or 0), layout.y, w, h, taken) then
                    for _, one in ipairs(block) do one.icon:Hide() end
                    block = {}
                end
                if #block > 0 then apart[#apart + 1] = { x = layout.x - (toLeft and w or 0), y = layout.y, w = w, h = h, place = putBlock } end
            else
                putBlock(-width / 2 - 8 - w, -(energyY or 0) - sizes.energy / 2 + size / 2)
            end
        end
    end

    -- What stands on its own: detached rows, and icons dropped anywhere.
    -- entry: x, y (top-left corner from the HUD's top centre), w, h, place.
    for _, d in ipairs(detached) do
        local size, part = d.size, d.part
        local w, h = size, size
        placeholder(part, #d.items == 0 and "..." or nil, size)
        if #d.items > 0 then
            local perLine = perLineOf(d.layout)
            w, h = UI.Grid(part, self:Icons(part, d.items, size), size, GAP_ICON, perLine > 0 and perLine or #d.items,
                d.layout.mode == "column", d.layout.grow)
        end
        local x, top = d.layout.x, d.layout.y
        if type(x) == "number" and d.layout.grow == "left" then x = x - w end       -- its right edge is the one saved
        if type(x) ~= "number" or type(top) ~= "number" then
            -- Never moved: beside the HUD, as in Icons.lua.
            local half = width / 2 + 16
            top = 0
            if d.key == "main" then x = -half - w elseif d.key == "items" then x, top = -w / 2, -d.y - 16 else x = half end
        end
        apart[#apart + 1] = { x = x, y = top, w = w, h = h, place = function(px, py)
            self:Put(part, px, py, w, h)
            finish(part)
        end }
    end
    local free = ns.Edit.RowItems("free")
    if #free > 0 and not view.modules then
        local part = self:Part("free")
        part:SetSize(1, 1)
        part:ClearAllPoints()
        part:SetPoint("TOPLEFT", self.hud, "TOP", 0, 0)
        part:SetAlpha(1)
        part.mark:Hide()
        part:Show()
        for i, item in ipairs(free) do
            local place = item.place or {}
            local size = place.size or (string.sub(item.itemID, 1, 5) == "tile:" and sizes.tiles or sizes.main)
            local b = nextIcon(self, part)
            if self.onPart then b:EnableMouse(true) end
            paintIcon(b, item, size, self:Look("free", item, i, #free))
            if view.selected == "free" and not view.arrange then
                local r, g, bl = C.Accent()
                b.border:SetColor(r, g, bl, 1)
            end
            apart[#apart + 1] = { x = (place.x or 0) - size / 2, y = (place.y or 0) + size / 2, w = size, h = size,
                place = function(px, py)
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", self.hud, "TOP", px, py)
                    self:Grow(px, py, size, size, "free")
                end }
        end
    end
    local zoom = view.zoom or self.zoom
    self.shortened = self:Spread(apart, zoom)

    -- Scale: everything drawn fits, and never larger than the zoom.
    local scale = self:Fit(self.box, zoom)
    local box, hud = self.box, self.hud
    box.right = math.max(-box.left, box.right)
    box.left = -box.right
    local x, y = 0, (box.top + box.bottom) / 2
    if (view.magnify or 1) > 1 then
        local at, under, look = view.selected and self.places[view.selected], self.under, self.look
        local close = scale * view.magnify
        local wantX, wantY = x, y
        if under then
            -- The wheel: what is under the cursor stays under it.
            wantX, wantY = under.x - under.dx / close, under.y - under.dy / close
        elseif look then
            wantX, wantY = look.x, look.y
        elseif at then
            wantX, wantY = (at.left + at.right) / 2, (at.top + at.bottom) / 2
        end
        -- Never past what is seen without zoom.
        local function within(middle, want, room)
            local reach = room / 2 * (1 / scale - 1 / close)
            return math.max(middle - reach, math.min(middle + reach, want))
        end
        x, y = within(x, wantX, self.width), within(y, wantY, self.height)
        if under or look then self.look = { x = x, y = y } end
        scale = close
    else
        self.look = nil
    end
    self.under = nil
    self.seen = { x = x, y = y, scale = scale }
    hud:SetScale(scale)
    hud:ClearAllPoints()
    hud:SetPoint("TOP", self.canvas, "CENTER", -x, -y)
    hud:SetAlpha(view.opacity or 1)
end

-- options: zoom (largest scale), onPart(key), onHover(key or nil),
-- onIcon(key, item), onWheel(delta).
function Preview.New(parent, width, height, options)
    local self = { parts = {}, width = width, height = height, zoom = 1.3 }
    for k, v in pairs(PreviewMixin) do self[k] = v end
    for k, v in pairs(options or {}) do self[k] = v end
    -- A scroll frame: what goes past its edges is neither drawn nor clickable.
    local frame = CreateFrame("ScrollFrame", nil, parent)
    frame:SetSize(width, height)
    self.frame = frame
    local canvas = CreateFrame("Frame", nil, frame)
    canvas:SetSize(width, height)
    frame:SetScrollChild(canvas)
    self.canvas = canvas
    if self.onWheel then
        frame:EnableMouseWheel(true)
        frame:SetScript("OnMouseWheel", function(_, delta)
            self:AimAtCursor()
            self.onWheel(delta)
        end)
    end
    local hud = CreateFrame("Frame", nil, canvas)
    hud:SetSize(1, 1)
    self.hud = hud
    return self
end
