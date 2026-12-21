-- Surin: main-hand and off-hand swing timers.
-- Forever has a dedicated event (the combat log is not available to addons):
-- PLAYER_SWING(swingDuration, swingType) fires when a swing starts and gives
-- the time until the next one. Plain numbers, so the bars are driven here.
local _, ns = ...

local UI = ns.UI
local Num = ns.Num
local GetTime = GetTime

local swing = { key = "swing" }
ns.modules.swing = swing

local MAIN, OFF = 0, 1
if Enum and Enum.PlayerSwingType then
    MAIN = Enum.PlayerSwingType.MainHand or 0
    OFF = Enum.PlayerSwingType.OffHand or 1
end

local bars = {}          -- [swingType] = holder
local lastSwing = 0

-- The light at the tip of the bar is only there while the bar is filling.
local function showSpark(holder, shown)
    if holder.sparkShown == shown then return end
    holder.sparkShown = shown
    holder.spark:SetShown(shown)
end

local function startSwing(kind, duration)
    local holder = bars[kind]
    if not holder or not duration or duration <= 0 then return end
    holder.start = GetTime()
    holder.duration = duration
    holder.active = true
    holder.bar:SetMinMaxValues(0, duration)
    holder.label:SetFormattedText("%.1f", duration)
    lastSwing = holder.start
end

local function onUpdate()
    if not swing.enabled then return end
    local now = GetTime()
    for _, holder in pairs(bars) do
        if holder.active then
            local elapsed = now - holder.start
            if elapsed >= holder.duration then
                -- Swing due: hold the bar full until the next swing starts.
                holder.bar:SetValue(holder.duration)
                showSpark(holder, false)
                if elapsed > holder.duration + 1.5 then
                    holder.active = false
                    holder.bar:SetValue(0)
                end
            else
                holder.bar:SetValue(elapsed)
                showSpark(holder, true)
            end
        end
    end
    -- Fade the row when nothing has swung for a while.
    local idle = now - lastSwing
    local alpha = idle < 4 and 1 or (idle < 5 and (5 - idle) or 0)
    if not ns.state.combat and alpha < 0.25 then alpha = 0.25 end
    if swing.alpha ~= alpha then
        swing.alpha = alpha
        swing.frame:SetAlpha(alpha)
    end
end

ns.Listen("INIT", function()
    local f = CreateFrame("Frame", nil, ns.root)
    swing.frame = f
    for _, kind in ipairs({ MAIN, OFF }) do
        local holder = UI.Bar(f)
        holder.spark = UI.Spark(holder, 12)
        showSpark(holder, false)
        local label = UI.Text(holder.over, 8)
        label:SetPoint(kind == MAIN and "LEFT" or "RIGHT", holder, kind == MAIN and "LEFT" or "RIGHT", kind == MAIN and 2 or -2, 0)
        label:SetAlpha(0)
        holder.label = label
        bars[kind] = holder
    end

    ns.On("PLAYER_SWING", function(duration, kind)
        duration, kind = Num(duration), Num(kind)
        if duration and kind and bars[kind] then startSwing(kind, duration) end
    end)
    ns.EachFrame("swing", onUpdate)

    ns.Listen("TEST_SWING", function(kind, duration) startSwing(kind == "off" and OFF or MAIN, duration) end)
end)

function swing:Place(width)
    local db = ns.db
    local f = self.frame
    self.enabled = db.modules.swing
    if not self.enabled then
        f:Hide()
        return 0
    end
    local height = db.sizes.swing
    f:SetSize(width, height)
    f:Show()
    local gap = 3
    local main, off = bars[MAIN], bars[OFF]
    local r, g, b = UI.ThemeAccent()
    main:ClearAllPoints()
    off:ClearAllPoints()
    if db.swingOffhand then
        local half = (width - gap) / 2
        -- Mirrored: both bars fill towards the centre.
        main:SetSize(half, height)
        main:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        off:SetSize(half, height)
        off:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
        off:Show()
        ns.Method(off.bar, "SetReverseFill", true)
        if off.spark then
            off.spark:ClearAllPoints()
            local fill = off.bar:GetStatusBarTexture()
            if fill then off.spark:SetPoint("CENTER", fill, "LEFT", 0, 0) end
        end
    else
        main:SetSize(width, height)
        main:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        off:Hide()
    end
    main:SetBarColor(0.92, 0.94, 1.0)
    off:SetBarColor(r, g, b)
    main.spark:SetHeight(height * 2.6)
    off.spark:SetHeight(height * 2.6)
    return height
end
