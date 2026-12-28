-- Surin: energy bar and combo points.
--
-- Energy is secret in combat: the raw value goes straight to the status bar
-- and to the text (both accept secrets), and the "about to cap" glow gets
-- its opacity from the game through a step curve, never from a comparison
-- made here. Combo points are readable and drive the pips directly.
local _, ns = ...

local UI = ns.UI
local Call, Num, IsSecret = ns.Call, ns.Num, ns.IsSecret
local ENERGY = (Enum and Enum.PowerType and Enum.PowerType.Energy) or 3

---------------------------------------------------------------------------
-- Energy
---------------------------------------------------------------------------
local energy = { key = "energy" }
ns.modules.energy = energy

local capCurve, capCurveAt
local function getCapCurve(threshold)
    if capCurve and capCurveAt == threshold then return capCurve end
    capCurve, capCurveAt = nil, threshold
    if not (C_CurveUtil and C_CurveUtil.CreateCurve and UnitPowerPercent) then return nil end
    local ok, curve = pcall(C_CurveUtil.CreateCurve)
    if not ok or not curve then return nil end
    local built = pcall(function()
        if Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step ~= nil then
            curve:SetType(Enum.LuaCurveType.Step)
        end
        curve:AddPoint(0, 0)
        curve:AddPoint(threshold, 1)
        curve:AddPoint(1, 1)
    end)
    if built then capCurve = curve end
    return capCurve
end

-- 1 when the energy is almost empty, else 0: the comparison is the game's, and
-- the answer may be a hidden value. nil when it cannot be told.
local LOW_SHARE = 0.16           -- 15 energy out of 100, 16 out of 110
local lowCurve
function ns.EnergyLowAlpha()
    if ns.demo then return ns.demo.energy / ns.demo.most < LOW_SHARE and 1 or 0 end
    if lowCurve == nil then
        lowCurve = false
        if C_CurveUtil and C_CurveUtil.CreateCurve and UnitPowerPercent then
            local ok, curve = pcall(C_CurveUtil.CreateCurve)
            if ok and curve and pcall(function()
                if Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step ~= nil then curve:SetType(Enum.LuaCurveType.Step) end
                curve:AddPoint(0, 1)
                curve:AddPoint(LOW_SHARE, 0)
                curve:AddPoint(1, 0)
            end) then lowCurve = curve end
        end
    end
    if lowCurve then
        local ok, alpha = pcall(UnitPowerPercent, "player", ENERGY, false, lowCurve)
        if ok and ns.Present(alpha) then return alpha end
    end
    local current, most = Num(UnitPower("player", ENERGY)), Num(UnitPowerMax("player", ENERGY))
    if current and most and most > 0 then return current / most < LOW_SHARE and 1 or 0 end
    return nil
end

-- Opacity of the light at the tip of the bar: none when the bar is empty or
-- full, where it would stay stuck on the edge. Energy is secret in combat, so
-- the game does the comparison here too.
local tipCurve
local function getTipCurve()
    if tipCurve ~= nil then return tipCurve or nil end
    tipCurve = false
    if not (C_CurveUtil and C_CurveUtil.CreateCurve and UnitPowerPercent) then return nil end
    local ok, curve = pcall(C_CurveUtil.CreateCurve)
    if not ok or not curve then return nil end
    local built = pcall(function()
        if Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step ~= nil then
            curve:SetType(Enum.LuaCurveType.Step)
        end
        curve:AddPoint(0, 0)
        curve:AddPoint(0.01, 1)
        curve:AddPoint(0.99, 1)
        curve:AddPoint(1, 0)
    end)
    if built then tipCurve = curve end
    return tipCurve or nil
end

local function updateTip(f, current, maxPower)
    local mount = f.spark.mount
    local curve = getTipCurve()
    if curve then
        local ok, alpha = pcall(UnitPowerPercent, "player", ENERGY, false, curve)
        if ok and ns.Present(alpha) and pcall(mount.SetAlpha, mount, alpha) then return end
    end
    local c, m = Num(current), Num(maxPower)
    mount:SetAlpha((c and m and c > 0 and c < m) and 1 or 0)
end

-- What the game says a spell costs right now. Temporary discounts are
-- included: Poised (-10 on the next ability at full energy out of combat,
-- which is exactly when the HUD is laid out) and Boot Knife (-10 on the next
-- finisher).
local function readCost(key)
    local id = ns.KnownSpell(key)
    if not id then return nil end
    local getCost = C_Spell and C_Spell.GetSpellPowerCost
    if not getCost then return nil end
    local costs = Call(getCost, id)
    if type(costs) ~= "table" then return nil end
    for _, entry in ipairs(costs) do
        if type(entry) == "table" then
            local kind, cost = Num(entry.type), Num(entry.cost)
            if cost and cost > 0 and (kind == nil or kind == ENERGY) then return cost end
        end
    end
    return nil
end

-- Real costs (rank-independent on Forever), before talents.
local BASE_COST = {
    sinisterStrike = 45, backstab = 60, hemorrhage = 35, mutilate = 60,
    eviscerate = 35, deathMark = 25, sliceAndDice = 25, rupture = 25, exposeArmor = 25,
}

local function talentShare(talent, maxRanks, total)
    local rank = ns.talents[talent] or 0
    if rank <= 0 then return 0 end
    return math.floor(total * math.min(rank, maxRanks) / maxRanks + 0.5)
end

local function tableCost(key)
    local cost = BASE_COST[key]
    if not cost then return nil end
    if key == "sinisterStrike" or key == "hemorrhage" then
        cost = cost - talentShare("efficientStrikes", 2, 5)
    elseif key == "eviscerate" then
        if (ns.talents.flawlessExecution or 0) > 0 then cost = cost - 15 end
    elseif key == "exposeArmor" then
        cost = cost - talentShare("improvedExposeArmor", 2, 10)
    end
    return cost
end

-- The cost shown on the bar is the one paid in the middle of a fight: the
-- table value, raised by anything higher the game has reported since the
-- last layout (a discount can only lower a reading, never raise it).
local observed = {}
local function spellCost(key)
    if not key then return nil end
    local live = readCost(key)
    if live and live > (observed[key] or 0) then observed[key] = live end
    local fromTable, seen = tableCost(key), observed[key]
    if fromTable and seen then return math.max(fromTable, seen) end
    return fromTable or seen
end

local function placeTick(tick, cost, maxPower, innerWidth)
    if not cost or not maxPower or maxPower <= 0 or cost >= maxPower then
        tick:Hide()
        return
    end
    tick:ClearAllPoints()
    tick:SetPoint("TOP", energy.frame, "TOPLEFT", 1 + innerWidth * cost / maxPower, -1)
    tick:SetPoint("BOTTOM", energy.frame, "BOTTOMLEFT", 1 + innerWidth * cost / maxPower, 1)
    tick:Show()
end

-- Opacity (maybe a secret from the game) of the whole halo. Two things seen
-- in game decide how it is built:
--   - it is set on the frame that holds the halo, because a gradient texture
--     ignores its own SetAlpha (the strips stayed red at any energy);
--   - nothing is animated above that frame: an animation playing on a parent
--     wipes a hidden alpha on its next frame (the halo flickered instead of
--     pulsing). So the halo is steady.
local function setCapAlpha(f, alpha)
    return (pcall(f.capFrame.SetAlpha, f.capFrame, alpha))
end

-- The "about to cap" glow is only shown in combat, with an enemy to spend it
-- on, and on foot. Between two enemies nothing can be done about it; at rest the
-- bar is always full, and on a mount energy fills while riding and cannot
-- be spent: the glow would warn for nothing.
local function capGlowWanted(inCombat)
    if inCombat == nil then inCombat = ns.state.combat end
    return (energy.enabled and energy.capGlow and inCombat and ns.state.hostile and not ns.state.mounted) and true or false
end

local function gateCapGlow(inCombat)
    local f = energy.frame
    if not f then return end
    local on = capGlowWanted(inCombat)
    if on then
        f.capFrame:Show()
    else
        f.capFrame:Hide()
        setCapAlpha(f, 0)
    end
end

-- The energy of a fight that does not exist (Demo.lua): plain numbers.
local function drawDemo(f, demo)
    local share = demo.energy / demo.most
    f.bar:SetMinMaxValues(0, demo.most)
    f.bar:SetValue(demo.energy)
    if energy.showText then f.text:SetFormattedText("%d", math.floor(demo.energy)) end
    f.spark.mount:SetAlpha(share > 0 and share < 1 and 1 or 0)
    setCapAlpha(f, capGlowWanted() and share >= (ns.db.capThreshold or 0.9) and 1 or 0)
end

local function updateEnergy()
    local f = energy.frame
    if not f or not energy.enabled then return end
    if ns.demo then return drawDemo(f, ns.demo) end
    local current = UnitPower("player", ENERGY)
    local maxPower = UnitPowerMax("player", ENERGY)
    -- Both calls accept secrets; no arithmetic is done on them here.
    pcall(f.bar.SetMinMaxValues, f.bar, 0, maxPower)
    pcall(f.bar.SetValue, f.bar, current)
    if energy.showText then
        pcall(f.text.SetFormattedText, f.text, "%d", current)
    end
    updateTip(f, current, maxPower)
    if capGlowWanted() then
        local curve = getCapCurve(ns.db.capThreshold or 0.9)
        local done = false
        if curve then
            local ok, alpha = pcall(UnitPowerPercent, "player", ENERGY, false, curve)
            if ok and ns.Present(alpha) then
                done = setCapAlpha(f, alpha)
            end
        end
        if not done then
            local c, m = Num(current), Num(maxPower)
            if c and m and m > 0 then
                setCapAlpha(f, (c / m >= (ns.db.capThreshold or 0.9)) and 1 or 0)
            else
                setCapAlpha(f, 0)
            end
        end
    end
end

ns.Listen("INIT", function()
    local f = UI.Bar(ns.root)
    energy.frame = f

    f.spark = UI.Spark(f, 26)

    local text = UI.Text(f.over, 12)
    text:SetPoint("CENTER", f, "CENTER", 0, 0)
    f.text = text

    -- Cost marks
    f.builderTick = f.over:CreateTexture(nil, "OVERLAY", nil, 3)
    f.builderTick:SetColorTexture(1, 1, 1, 0.55)
    f.builderTick:SetWidth(1)
    f.finisherTick = f.over:CreateTexture(nil, "OVERLAY", nil, 3)
    f.finisherTick:SetColorTexture(1, 0.82, 0.25, 0.85)
    f.finisherTick:SetWidth(1)

    -- "About to cap" halo: a frame above the neighbouring rows, whose opacity
    -- the game sets from the energy percentage, with the hollow halo in it
    -- (the bar itself stays readable). Not animated: see setCapAlpha.
    local cap = CreateFrame("Frame", nil, f)
    cap:SetAllPoints(f)
    cap:SetFrameLevel(f:GetFrameLevel() + 6)
    cap:SetAlpha(0)
    f.capHalo = UI.Halo(cap, f)
    f.capHalo:Paint(1, 0.20, 0.14)
    f.capFrame = cap
    cap:Hide()
    ns.Listen("COMBAT", gateCapGlow)
    -- Mounting or dismounting fires VISIBILITY.
    ns.Listen("VISIBILITY", function() gateCapGlow() end)
    ns.Listen("TARGET_STATE", function() gateCapGlow() end)

    ns.Listen("POWER", updateEnergy)
    ns.Listen("MAXPOWER", function() ns.QueueLoadoutCheck() updateEnergy() end)
    local elapsedSince = 0
    ns.EachFrame("energy", function(elapsed)
        elapsedSince = elapsedSince + elapsed
        if elapsedSince >= 0.05 then
            elapsedSince = 0
            updateEnergy()
        end
    end)
end)

-- Called by the layout (out of combat). Returns the height taken.
function energy:Place(width)
    local db = ns.db
    local f = self.frame
    self.enabled = db.modules.energy
    if not self.enabled then
        f:Hide()
        return 0
    end
    local height = db.sizes.energy
    f:SetSize(width, height)
    f:Show()

    local theme = ns.Theme()
    f:SetBarColor(theme.energy[1], theme.energy[2], theme.energy[3])
    f.spark:SetHeight(height * 1.7)

    self.showText = db.energyText
    f.text:SetShown(self.showText)
    UI.SetFont(f.text, math.max(9, math.floor(height * 0.72)))

    self.capGlow = db.energyCapGlow
    f.capHalo:Layout(math.max(4, math.floor(9 * (db.glowSize or 1) + 0.5)), 1)
    gateCapGlow(ns.state.combat)

    self.innerWidth = width - 2
    for key in pairs(observed) do observed[key] = nil end
    self.shownCosts = nil
    self:RefreshTicks()
    updateEnergy()
    return height
end

-- Places the two cost marks; called at layout and whenever a higher cost is
-- read (cheap: the marks are plain textures of the bar).
function energy:RefreshTicks()
    local f = self.frame
    if not f or not self.enabled then return end
    local maxPower = Num(UnitPowerMax("player", ENERGY))
    if not ns.db.energyTicks or not maxPower then
        f.builderTick:Hide()
        f.finisherTick:Hide()
        return
    end
    local build = ns.build
    local builder = spellCost(ns.builderKey)
    local finisher = spellCost(build and build.finisher or "eviscerate")
    local signature = tostring(builder) .. "/" .. tostring(finisher) .. "/" .. tostring(maxPower)
    if signature == self.shownCosts then return end
    self.shownCosts = signature
    self.builderCost, self.finisherCost = builder, finisher
    placeTick(f.builderTick, builder, maxPower, self.innerWidth or 1)
    placeTick(f.finisherTick, finisher, maxPower, self.innerWidth or 1)
end
ns.Every(1, "costs", function() energy:RefreshTicks() end)

---------------------------------------------------------------------------
-- Combo points
---------------------------------------------------------------------------
local combo = { key = "combo" }
ns.modules.combo = combo
local MAX_POINTS = 5

local function pipColor(index, points, threshold)
    local c = UI.COLORS
    if points >= threshold then
        if index >= 5 then return c.danger[1], c.danger[2], c.danger[3] end
        return 1.0, 0.80, 0.28
    end
    return UI.ThemeAccent()
end

local lastPoints = 0
local function updateCombo()
    local f = combo.frame
    if not f or not combo.enabled then return end
    local state = ns.state
    if not state.cpReadable then
        -- Unreadable: let a status bar draw the count instead of the pips.
        for i = 1, MAX_POINTS do f.pips[i]:Hide() end
        f.fallback:Show()
        pcall(f.fallback.bar.SetValue, f.fallback.bar, state.cpRaw)
        return
    end
    f.fallback:Hide()
    local points = state.cp
    local threshold = ns.FinisherAt()
    local hot = points >= threshold and points > 0
    for i = 1, MAX_POINTS do
        local pip = f.pips[i]
        pip:Show()
        if i <= points then
            local r, g, b = pipColor(i, points, threshold)
            pip.fill:SetVertexColor(r, g, b)
            pip.fill:Show()
            pip.glow:SetVertexColor(r, g, b)
            local glowing = hot and ns.db.glow.finisher
            pip.glow:SetShown(glowing)
            pip.hot:SetShown(glowing)
            if glowing then
                if not pip.pulse:IsPlaying() then pip.pulse:Play() end
                if not pip.hotPulse:IsPlaying() then pip.hotPulse:Play() end
            else
                pip.pulse:Stop()
                pip.hotPulse:Stop()
            end
            if i > lastPoints then pip.pop:Stop() pip.pop:Play() end
        else
            pip.fill:Hide()
            pip.glow:Hide()
            pip.hot:Hide()
            pip.pulse:Stop()
            pip.hotPulse:Stop()
        end
    end
    if hot and lastPoints < threshold and ns.db.sound.finisher and ns.state.combat then
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) or 856, "SFX")
    end
    lastPoints = points
end

ns.Listen("INIT", function()
    local f = CreateFrame("Frame", nil, ns.root)
    combo.frame = f
    f.pips = {}
    for i = 1, MAX_POINTS do
        local pip = CreateFrame("Frame", nil, f)
        local back = pip:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        back:SetTexture(UI.TEX.pip)
        back:SetVertexColor(0.05, 0.055, 0.07, 0.9)
        pip.back = back
        local fill = pip:CreateTexture(nil, "ARTWORK")
        fill:SetPoint("TOPLEFT", 1, -1)
        fill:SetPoint("BOTTOMRIGHT", -1, 1)
        fill:SetTexture(UI.TEX.pip)
        pip.fill = fill
        -- Halo in solid colour (plain blending shows on bright ground).
        local glow = pip:CreateTexture(nil, "BACKGROUND", nil, -2)
        glow:SetTexture(UI.TEX.pipGlow)
        glow:SetPoint("TOPLEFT", pip, "TOPLEFT", -10, 10)
        glow:SetPoint("BOTTOMRIGHT", pip, "BOTTOMRIGHT", 10, -10)
        glow:Hide()
        pip.glow = glow
        pip.pulse = UI.Pulse(glow, 0.55, 1, 0.75)
        -- White heat over the fill at the finisher threshold.
        local hot = pip:CreateTexture(nil, "OVERLAY", nil, 1)
        hot:SetPoint("TOPLEFT", 1, -1)
        hot:SetPoint("BOTTOMRIGHT", -1, 1)
        hot:SetTexture(UI.TEX.pip)
        hot:SetBlendMode("ADD")
        hot:SetAlpha(0)
        hot:Hide()
        pip.hot = hot
        pip.hotPulse = UI.Pulse(hot, 0, 0.30, 0.75)
        -- White flash when the point is gained.
        local flash = pip:CreateTexture(nil, "OVERLAY", nil, 2)
        flash:SetAllPoints(fill)
        flash:SetTexture(UI.TEX.pip)
        flash:SetBlendMode("ADD")
        flash:SetAlpha(0)
        local pop = flash:CreateAnimationGroup()
        local a = pop:CreateAnimation("Alpha")
        a:SetFromAlpha(0.9)
        a:SetToAlpha(0)
        a:SetDuration(0.28)
        pip.pop = pop
        f.pips[i] = pip
    end

    -- Fallback when the count is hidden: a 5-step status bar.
    local fallback = UI.Bar(f)
    fallback:SetAllPoints()
    fallback.bar:SetMinMaxValues(0, MAX_POINTS)
    fallback:Hide()
    f.fallback = fallback

    ns.Listen("COMBO", updateCombo)
end)

function combo:Place(width)
    local db = ns.db
    local f = self.frame
    self.enabled = db.modules.combo
    if not self.enabled then
        f:Hide()
        return 0
    end
    local height = db.sizes.combo
    f:SetSize(width, height)
    f:Show()
    local gap = 3
    local pipWidth = (width - gap * (MAX_POINTS - 1)) / MAX_POINTS
    for i = 1, MAX_POINTS do
        local pip = f.pips[i]
        pip:ClearAllPoints()
        pip:SetSize(pipWidth, height)
        pip:SetPoint("TOPLEFT", f, "TOPLEFT", (i - 1) * (pipWidth + gap), 0)
    end
    local r, g, b = UI.ThemeAccent()
    f.fallback:SetBarColor(r, g, b)
    lastPoints = ns.state.cp
    updateCombo()
    return height
end

