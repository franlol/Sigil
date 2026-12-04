-------------------------------------------------------------------------------
-- Sigil - Totem timers (shamans, player frame): one place per totem slot,
-- in the game's slot order (fire, earth, water, air).
--
-- PLAYER_TOTEM_UPDATE fires when a totem comes or goes. Out of combat a slot
-- reads in full; an empty one says "taken" with no time, so the time decides.
-- In combat everything a slot says is secret: the timers run from the slot's
-- duration object, the icon and the name go to the game as they are, and
-- whether the slot's time is zero sets the place's alpha.
-- The places never move: in combat nobody can tell which ones are empty.
-------------------------------------------------------------------------------

local _, ns = ...
local L = ns.L
local S = ns.S

local PLACES = 4
-- each slot's sample totem: test mode and the empty places
local SAMPLE_SPELL = { 3599, 8071, 5675, 8512 }        -- Searing, Stoneskin, Mana Spring, Windfury
local SAMPLE_ICON = { 135825, 136098, 136053, 136114 }
local SAMPLE_FILL = { 0.8, 0.55, 0.35, 0.15 }           -- test mode: how full each bar is
local SAMPLE_TOTAL = { 30, 300, 300, 300 }

local function IsShaman()
    local _, class = UnitClass("player")
    return class == "SHAMAN"
end

local function SampleIcon(slot)
    return ns.GetSpellIcon(SAMPLE_SPELL[slot]) or SAMPLE_ICON[slot]
end

-- The totem in this slot: its duration object, whether its time is zero,
-- its name and its icon (nil: no totem). Out of combat these are plain; in
-- combat they come back secret, as they are.
local function TotemIn(slot)
    local _, name, _, duration, icon = GetTotemInfo(slot)
    if not S(duration) and (type(duration) ~= "number" or duration <= 0) then return nil end
    local ok, dur = pcall(GetTotemDuration, slot)
    if not ok or not dur then return nil end
    local zok, zero = pcall(dur.IsZero, dur)
    if not zok then zero = nil end
    if not S(zero) and zero then return nil end
    return dur, zero, name, icon
end

-------------------------------------------------------------------------------
-- Drawing
-------------------------------------------------------------------------------
local function BuildPlace(h, slot)
    local e = CreateFrame("Frame", nil, h)
    e.slot = slot
    -- everything drawn, in one frame: a totem with no time fades it out
    e.body = CreateFrame("Frame", nil, e)
    e.body:SetAllPoints()
    e.box = CreateFrame("Frame", nil, e.body, "BackdropTemplate")
    e.bar = CreateFrame("StatusBar", nil, e.box)
    e.bar.bg = e.bar:CreateTexture(nil, "BACKGROUND")
    e.bar.bg:SetAllPoints()
    e.iconBox = CreateFrame("Frame", nil, e.body, "BackdropTemplate")
    e.icon = e.iconBox:CreateTexture(nil, "ARTWORK")
    e.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    e.icon:SetTexture(SampleIcon(slot))
    e.cd = CreateFrame("Cooldown", nil, e.iconBox, "CooldownFrameTemplate")
    e.cd:SetAllPoints(e.icon)
    e.cd:SetDrawEdge(false)
    e.cd:SetHideCountdownNumbers(true)
    -- the texts, above the bar and the icon
    e.over = CreateFrame("Frame", nil, e.body)
    e.over:SetAllPoints()
    e.name = e.over:CreateFontString(nil, "OVERLAY")
    e.name:SetWordWrap(false)
    e.time = e.over:CreateFontString(nil, "OVERLAY")
    if C_DurationUtil and C_DurationUtil.CreateDurationTextBinding then
        local ok, b = pcall(C_DurationUtil.CreateDurationTextBinding)
        if ok and b and pcall(b.SetFontString, b, e.time) then e.binding = b end
    end
    return e
end

-- An empty place: the slot's sample icon, no timers
local function Stop(e)
    e.on, e.zero = nil, nil
    e.bar:SetMinMaxValues(0, 1)
    e.bar:SetValue(0)
    e.cd:Clear()
    if e.binding then e.binding:Disable() end
    e.time:SetText("")
    e.name:SetText("")
    e.icon:SetTexture(SampleIcon(e.slot))
end

-- A totem in its place, from the slot's duration object, name and icon
local function Run(h, e, dur, zero, name, icon)
    local c = h.cfg
    e.on, e.zero = true, zero
    if S(icon) or icon then
        if not pcall(e.icon.SetTexture, e.icon, icon) then e.icon:SetTexture(SampleIcon(e.slot)) end
    else
        e.icon:SetTexture(SampleIcon(e.slot))
    end
    if S(name) or type(name) == "string" then
        if not pcall(e.name.SetText, e.name, name) then e.name:SetText("") end
    else
        e.name:SetText("")
    end
    if h.showBar then
        local dir = c.fillUp and Enum.StatusBarTimerDirection.ElapsedTime or Enum.StatusBarTimerDirection.RemainingTime
        if not pcall(e.bar.SetTimerDuration, e.bar, dur, Enum.StatusBarInterpolation.Immediate, dir) then
            e.bar:SetMinMaxValues(0, 1)
            e.bar:SetValue(1)
        end
    end
    e.cd:Clear()
    if h.showIcon and c.swipe then pcall(e.cd.SetCooldownFromDurationObject, e.cd, dur) end
    if e.binding then
        if c.text and pcall(e.binding.SetDuration, e.binding, dur) then
            e.binding:Enable()
        else
            e.binding:Disable()
        end
    end
end

-- Test mode: a sample totem in every place (plain values, set here)
local function Sample(h, e)
    local c, i = h.cfg, e.slot
    e.on, e.zero = nil, nil
    if e.binding then e.binding:Disable() end
    e.icon:SetTexture(SampleIcon(i))
    e.name:SetText(ns.GetSpellName(SAMPLE_SPELL[i]) or "")
    e.bar:SetMinMaxValues(0, 1)
    e.bar:SetValue(c.fillUp and 1 - SAMPLE_FILL[i] or SAMPLE_FILL[i])
    e.cd:Clear()
    local total = SAMPLE_TOTAL[i]
    local left = total * SAMPLE_FILL[i]
    if h.showIcon and c.swipe then e.cd:SetCooldown(GetTime() - (total - left), total) end
    e.time:SetText(c.text and ns.FormatTime(h.timeRules, left) or "")
end

-- Shows each place: a totem, an empty place (if asked) or nothing. In combat
-- a totem gone is known only to the game: its secret "zero" sets the alpha,
-- so the place looks empty (or hides) until combat ends.
local function Show(h)
    local c = h.cfg
    local off = c.showEmpty and c.emptyAlpha or 0
    for _, e in ipairs(h.places) do
        local busy = e.on or ns.testMode
        e:SetShown(busy or c.showEmpty)
        e:SetAlpha(busy and 1 or c.emptyAlpha)
        if not (busy and S(e.zero) and pcall(e.body.SetAlphaFromBoolean, e.body, e.zero, off, 1)) then
            e.body:SetAlpha(1)
        end
    end
end

local function ReadSlot(h, e)
    local dur, zero, name, icon = TotemIn(e.slot)
    if dur then Run(h, e, dur, zero, name, icon) else Stop(e) end
end

-- slot: the one that changed (the event says it); nil: every slot (load,
-- end of combat, new settings, leaving test mode)
local function Refresh(f, slot)
    local h = f.totemTimers
    if not (h and f.totemTimersOn) or ns.testMode then return end
    local e = type(slot) == "number" and not S(slot) and h.places[slot]
    if e then
        ReadSlot(h, e)
    else
        for _, p in ipairs(h.places) do ReadSlot(h, p) end
    end
    Show(h)
end

-- One place: the bar with the icon on a side, or the icon alone
local function LayoutPlace(h, e, w, ht)
    local c, st = h.cfg, h.cfg.style
    e:SetSize(w, ht)
    e.box:SetShown(h.showBar)
    e.iconBox:SetShown(h.showIcon)
    local holder = e.iconBox
    if h.showBar then
        local side = c.barIcon
        local iw = side ~= "none" and ht or 0
        e.iconBox:ClearAllPoints()
        e.box:ClearAllPoints()
        if side == "RIGHT" then
            e.box:SetPoint("TOPLEFT")
            e.box:SetPoint("BOTTOMRIGHT", -iw, 0)
            e.iconBox:SetPoint("TOPRIGHT")
        else
            e.box:SetPoint("TOPLEFT", iw, 0)
            e.box:SetPoint("BOTTOMRIGHT")
            e.iconBox:SetPoint("TOPLEFT")
        end
        e.iconBox:SetSize(ht, ht)
        ns.StyleBox(e.box, st, e.bar)
        ns.StyleBar(e.bar, st)
        local col = c.colors[e.slot] or c.colors[1]
        ns.PaintBar(e.bar, st, col.r, col.g, col.b)
        holder = e.box
    else
        e.iconBox:ClearAllPoints()
        e.iconBox:SetAllPoints()
    end
    if h.showIcon then ns.StyleBox(e.iconBox, st, e.icon) end
    e.cd:SetShown(c.swipe and true or false)

    -- the name, on the bar only
    local np = c.namePos
    ns.StyleText(e.name, c.nameStyle, ns.AutoSize("long", ht))
    e.name:ClearAllPoints()
    e.name:SetPoint(np.point, e.box, np.relPoint, np.x, np.y)
    e.name:SetShown(h.showBar and c.name and true or false)

    -- the time text, on the bar or on the icon
    local tp = c.textPos[c.shows] or c.textPos.bars
    local size = h.showBar and ns.AutoSize("short", ht) or ns.AutoSize("icon", ht)
    ns.StyleText(e.time, c.textStyle, size)
    e.time:ClearAllPoints()
    e.time:SetPoint(tp.point, holder, tp.relPoint, tp.x, tp.y)
    e.time:SetShown(c.text and true or false)
    e.over:SetFrameLevel(math.max(e.box:GetFrameLevel(), e.cd:GetFrameLevel()) + 2)
    if e.binding and h.formatter then pcall(e.binding.SetFormatter, e.binding, h.formatter) end
end

-- The game's word on the totem slots: one slot that changed, or all of them
-- after a load and at the end of combat. Listened to only while the timers
-- are on.
local watcher = CreateFrame("Frame")
watcher:SetScript("OnEvent", function(_, event, slot)
    local f = ns.frames and ns.frames.player
    if f then Refresh(f, event == "PLAYER_TOTEM_UPDATE" and slot or nil) end
end)

local function Listen(on)
    if on then
        watcher:RegisterEvent("PLAYER_TOTEM_UPDATE")
        watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
        watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        watcher:UnregisterAllEvents()
    end
end

-- The places in a row or a column, each after the last in the grow direction
local STEP = { DOWN = { 0, -1 }, UP = { 0, 1 }, RIGHT = { 1, 0 }, LEFT = { -1, 0 } }

function ns.LayoutTotemTimers(f)
    if f.unit ~= "player" then return end
    local c = f.cfg.totemTimers
    f.totemTimersOn = (c and c.enabled and IsShaman()) and true or false
    Listen(f.totemTimersOn)
    if not f.totemTimersOn then
        if f.totemTimers then
            for _, e in ipairs(f.totemTimers.places) do Stop(e) end
            f.totemTimers:Hide()
        end
        return
    end
    local h = f.totemTimers
    if not h then
        h = CreateFrame("Frame", nil, f)
        h.places = {}
        for i = 1, PLACES do h.places[i] = BuildPlace(h, i) end
        f.totemTimers = h
    end
    h.cfg = c
    h.showBar = c.shows == "bars"
    h.showIcon = c.shows == "icons" or c.barIcon ~= "none"
    h.timeRules = ns.TimeRules(c.timeFmt)
    h.formatter = ns.NativeTimeFormatter(c.timeFmt)

    local step = STEP[c.grow] or STEP.RIGHT
    local gap = c.gap or 0
    local w, ht
    if h.showBar then
        w, ht = c.width, c.height
        if not w or w <= 0 then
            -- fit the frame: the whole row, or each bar of a column
            w = ns.FrameWidth(f)
            if step[1] ~= 0 then w = math.max(10, (w - gap * (PLACES - 1)) / PLACES) end
        end
    else
        w, ht = c.iconSize, c.iconSize
    end
    local sx, sy = step[1] * (w + gap), step[2] * (ht + gap)
    -- the piece covers every place, wherever they go
    h:SetSize(w + math.abs(sx) * (PLACES - 1), ht + math.abs(sy) * (PLACES - 1))
    local ox, oy = sx < 0 and -sx * (PLACES - 1) or 0, sy > 0 and -sy * (PLACES - 1) or 0
    for i, e in ipairs(h.places) do
        LayoutPlace(h, e, w, ht)
        e:ClearAllPoints()
        e:SetPoint("TOPLEFT", h, "TOPLEFT", ox + sx * (i - 1), oy + sy * (i - 1))
    end
    ns.PlacePiece(f, "totemTimers", L["Totem timers"], h, c)
    h:Show()
    -- new settings: the samples or the totems out drawn again
    h.test = nil
    if ns.testMode then
        ns.UpdateTotemTimers(f)
    else
        Refresh(f)
    end
end

-- Test mode shows a sample totem in every place; leaving it reads the totems
-- out again. Otherwise nothing: the totems follow the game's events.
function ns.UpdateTotemTimers(f)
    local h = f.totemTimers
    if f.unit ~= "player" or not h or not f.totemTimersOn then return end
    if ns.testMode then
        if h.test then return end
        h.test = true
        for _, e in ipairs(h.places) do Sample(h, e) end
        Show(h)
    elseif h.test then
        h.test = nil
        Refresh(f)
    end
end

-- Whether the game's totem bar is hidden (Sigil's timers show the totems)
function ns.TotemTimersHideBlizzard(f)
    local c = f.cfg.totemTimers
    return c and c.enabled and c.hideBlizzard and IsShaman() or false
end
