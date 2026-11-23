-------------------------------------------------------------------------------
-- Sigil - Lua texts
--
-- Each text is compiled once with loadstring and runs with its own
-- environment: the helpers below first, then the game's globals.
-- Forever hides some values (health, power...) as secret: they can be
-- shown (SetText, format, ..) but not compared or used in math. The helpers
-- return them as they come, so the user code only has to show them.
-------------------------------------------------------------------------------

local _, ns = ...
local L = ns.L
local S, R = ns.S, ns.R

-------------------------------------------------------------------------------
-- Test data (test mode). Player, target, target of target, target of target
-- of target and pet are at 80 % health and power, so the empty part (bar
-- background) can be seen and tuned.
-------------------------------------------------------------------------------
local FAKE = {
    player = {
        level = 20, classification = "normal", player = true,
        hp = 800, maxhp = 1000, power = 800, maxpower = 1000, powerToken = "MANA", reaction = 5,
    },
    target = {
        name = "Test target", level = 21, classification = "elite", class = "Humanoid",
        hp = 3600, maxhp = 4500, power = 1200, maxpower = 1500, powerToken = "MANA", reaction = 2,
    },
    targettarget = {
        name = "Test unit", level = 20, classification = "normal", class = "Warrior", classToken = "WARRIOR",
        hp = 800, maxhp = 1000, power = 80, maxpower = 100, powerToken = "RAGE", reaction = 5, player = true,
    },
    targettargettarget = {
        name = "Test unit", level = 21, classification = "normal", class = "Priest", classToken = "PRIEST",
        hp = 480, maxhp = 600, power = 720, maxpower = 900, powerToken = "MANA", reaction = 5, player = true,
    },
    focus = {
        name = "Test focus", level = 22, classification = "rare", class = "Undead",
        hp = 2600, maxhp = 3800, power = 900, maxpower = 900, powerToken = "MANA", reaction = 2,
    },
    pet = {
        name = "Test pet", level = 20, classification = "normal", class = "Beast",
        hp = 560, maxhp = 700, power = 80, maxpower = 100, powerToken = "FOCUS", reaction = 5,
    },
    party1 = {
        name = "Party member", level = 20, classification = "normal", class = "Priest", classToken = "PRIEST",
        hp = 540, maxhp = 600, power = 700, maxpower = 900, powerToken = "MANA", reaction = 5, player = true,
    },
    party2 = {
        name = "Party member", level = 21, classification = "normal", class = "Warrior", classToken = "WARRIOR",
        hp = 950, maxhp = 1300, power = 30, maxpower = 100, powerToken = "RAGE", reaction = 5, player = true,
    },
    party3 = {
        name = "Party member", level = 19, classification = "normal", class = "Rogue", classToken = "ROGUE",
        hp = 300, maxhp = 700, power = 80, maxpower = 100, powerToken = "ENERGY", reaction = 5, player = true,
    },
    party4 = {
        name = "Party member", level = 20, classification = "normal", class = "Mage", classToken = "MAGE",
        hp = 520, maxhp = 560, power = 400, maxpower = 1000, powerToken = "MANA", reaction = 5, player = true,
    },
}

-- Test data of a frame in test mode (every frame, even when the unit exists)
function ns.Fake(unit)
    if not ns.testMode then return nil end
    local f = FAKE[unit]
    -- your own name, class and level on your frame
    if unit == "player" and f and not f.name then
        f.name = UnitName("player")
        f.class = (UnitClass("player"))
        f.classToken = select(2, UnitClass("player"))
        f.level = UnitLevel("player")
    end
    return f
end

-------------------------------------------------------------------------------
-- Helpers available to the texts
-------------------------------------------------------------------------------
local H = {}
ns.textHelpers = H

local CLASSIFICATION = { elite = "+", rare = "R", rareelite = "R+", worldboss = "B" }

function H.Name(u)
    local f = ns.Fake(u)
    if f then return L[f.name] end
    return (UnitName(u))
end

-- Name with surname (Forever characters have one)
function H.FullName(u)
    local f = ns.Fake(u)
    if f then return L[f.name] end
    if NameUtil and NameUtil.FormatUnitNameForDisplay then
        local ok, n = pcall(NameUtil.FormatUnitNameForDisplay, u)
        if ok and n then return n end
    end
    return (UnitName(u))
end

function H.Level(u)
    local f = ns.Fake(u)
    local l = f and f.level or UnitEffectiveLevel(u)
    if S(l) then return l end
    if not l or l <= 0 then return "??" end
    return l
end

function H.Classification(u)
    local f = ns.Fake(u)
    local c = f and f.classification or R(UnitClassification(u))
    return c and CLASSIFICATION[c] or ""
end

-- Class for players, creature type for the rest
function H.Class(u)
    local f = ns.Fake(u)
    if f then return L[f.class] end
    if R(UnitIsPlayer(u)) then return (UnitClass(u)) or "" end
    return UnitCreatureType(u) or ""
end

function H.ClassColor(u)
    local f = ns.Fake(u)
    local token = f and f.classToken or R(select(2, UnitClass(u)))
    local c = token and RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

-- Class color for players, reaction color (hostile, neutral, friendly) for
-- the rest: the same colors as the health bar's Class / reaction
function H.UnitColor(u)
    local f = ns.Fake(u)
    if f then
        if f.player then
            local r, g, b = ns.ClassRGB(f.classToken)
            if r then return r, g, b end
        end
        return ns.ReactionRGB(f.reaction)
    end
    if R(UnitIsPlayer(u)) then
        local r, g, b = ns.ClassRGB(R(select(2, UnitClass(u))))
        if r then return r, g, b end
    end
    return ns.ReactionRGB(R(UnitReaction(u, "player")))
end

-- Color of the level by difficulty for the player, with the same rule and
-- colors as the nameplate level: level difference against the quest trivial
-- range for attackable units, the non-attackable color for the rest
local function LevelDiffColor(diff)
    if diff < -C_QuestLog.GetTrivialRange() then return TRIVIAL_DIFFICULTY_COLOR end
    if diff <= -3 then return EASY_DIFFICULTY_COLOR end
    if diff <= 2 then return FAIR_DIFFICULTY_COLOR end
    if diff <= 4 then return DIFFICULT_DIFFICULTY_COLOR end
    return IMPOSSIBLE_DIFFICULTY_COLOR
end

function H.DifficultyColor(u)
    local f = ns.Fake(u)
    local l = f and f.level or UnitEffectiveLevel(u)
    local fp = f and ns.Fake("player")
    local p = fp and fp.level or UnitEffectiveLevel("player")
    if S(l) or S(p) or not l or l <= 0 then return IMPOSSIBLE_DIFFICULTY_COLOR:GetRGB() end
    local attackable
    if f then attackable = f.reaction ~= nil and f.reaction <= 4 and not f.player
    else attackable = R(UnitCanAttack("player", u)) end
    if not attackable then return UNIT_LEVEL_NON_ATTACKABLE:GetRGB() end
    return LevelDiffColor(l - p):GetRGB()
end

function H.HP(u)
    local f = ns.Fake(u)
    if f then return f.hp end
    return UnitHealth(u)
end

function H.MaxHP(u)
    local f = ns.Fake(u)
    if f then return f.maxhp end
    return UnitHealthMax(u)
end

-- Missing health
function H.Missing(u)
    local f = ns.Fake(u)
    if f then return f.maxhp - f.hp end
    if UnitHealthMissing then return UnitHealthMissing(u) end
    return 0
end

-- Health percentage 0-100 (computed by the game, works with secret values)
function H.HPPercent(u)
    local f = ns.Fake(u)
    if f then return math.floor(f.hp / f.maxhp * 100) end
    if UnitHealthPercent and CurveConstants and CurveConstants.ScaleTo100 then
        -- usePredicted false stays stale until the next health event
        return UnitHealthPercent(u, true, CurveConstants.ScaleTo100)
    end
    return 0
end

function H.Power(u)
    local f = ns.Fake(u)
    if f then return f.power end
    return UnitPower(u)
end

function H.MaxPower(u)
    local f = ns.Fake(u)
    if f then return f.maxpower end
    return UnitPowerMax(u)
end

-- Short number: 12.3K, 1.2M (works with secret values)
function H.Short(n)
    if AbbreviateNumbers then return AbbreviateNumbers(n) end
    return tostring(n)
end

-- Dead, Ghost, Offline, AFK or nil
function H.Status(u)
    if ns.Fake(u) then return nil end
    if R(UnitIsConnected(u)) == false then return L["Offline"] end
    if ns.IsGhost(u) then return L["Ghost"] end
    if ns.IsDead(u) then return L["Dead"] end
    if R(UnitIsAFK(u)) then return L["AFK"] end
    return nil
end

-- A part of a frame by name: the bars, the portrait or any placed piece
-- (castbar, combo, xp, gcd, altMana, threatBar, totems, combatText, aura1...)
-- A part is its box when it has one (a detached bar: the bar and the border
-- around it), else the region itself.
local PARTS = { "health", "power", "portrait" }
local function Part(f, part)
    local e = f.pieces and f.pieces[part]
    if e and e.region and e.region:IsVisible() then return e.region end
    return f[part]
end

-- Every part name of a frame: the bars, the portrait, the placed pieces
local function PartNames(f)
    local list = {}
    for _, key in ipairs(PARTS) do list[#list + 1] = key end
    for key in pairs(f.pieces or {}) do
        if not tContains(PARTS, key) then list[#list + 1] = key end
    end
    return list
end

-- The parts under the mouse, as a set. A border wraps parts: the mouse on a
-- border (or a gap between bars) counts as the closest part it wraps.
function ns.HoverParts(f)
    local set, nearest, best = {}, nil, math.huge
    local inFrame = ns.MouseOver(f)
    for _, key in ipairs(PartNames(f)) do
        local region = Part(f, key)
        local d = ns.CursorDistance(region)
        if d == 0 then
            set[key] = true
        elseif d and inFrame and d < best and ns.RectInside(region, f) then
            nearest, best = key, d
        end
    end
    if inFrame and not next(set) and nearest then set[nearest] = true end
    return set
end

-- The parts under the mouse as one string (when it changes: refresh)
function ns.HoverState(f)
    local keys = {}
    for key in pairs(ns.HoverParts(f)) do keys[#keys + 1] = key end
    table.sort(keys)
    return table.concat(keys, "|")
end

-- Mouse over the frame: any of its parts, even one placed away from it.
-- Used by Hover() and the Mouseover show options.
function ns.FrameHover(f)
    return next(ns.HoverParts(f)) ~= nil
end

-- Mouse over this frame (Hover()) or over one of its parts (Hover("power")).
-- Texts that use it are refreshed whenever the mouse moves between parts.
local current -- the frame whose text is running now (set by ns.RunText)
function H.Hover(part)
    local f = current
    if not f then return false end
    if part == nil or part == "frame" then return ns.FrameHover(f) end
    return ns.HoverParts(f)[part] == true
end

-- Text in a color: Colorize("hello", 1, 0, 0)
function H.Colorize(text, r, g, b)
    if not S(text) and text == nil then text = "" end -- no unit: no name
    return ("|cff%02x%02x%02x"):format(r * 255, g * 255, b * 255) .. text .. "|r"
end

-------------------------------------------------------------------------------
-- HPPercentBelowMax: "Name | 42%" while health is not full, just "Name" when
-- full. Usage: return text, HPPercentBelowMax(unit)
-- Health is secret (it cannot be compared), so both versions are drawn and
-- the game picks one through their alpha with a step curve. The name is
-- shortened so the percentage stays inside the bar.
-------------------------------------------------------------------------------
local BELOW_MAX = {} -- marker returned by the helper, read by Draw
local FULL, NOT_FULL -- health (0-1) -> alpha

local function Step(below, full)
    local c = C_CurveUtil.CreateCurve()
    c:SetType(Enum.LuaCurveType.Step)
    c:AddPoint(0, below)
    c:AddPoint(1, full)
    return c
end

-- Holder of both versions, made once per fontstring: full (the text) and
-- low (the text and the percentage)
local function Box(fs)
    local b = fs.hpBox
    if b then return b end
    b = CreateFrame("Frame", nil, fs:GetParent())
    b:SetAllPoints()
    b.full = b:CreateFontString(nil, "OVERLAY")
    b.low = CreateFrame("Frame", nil, b)
    b.name = b.low:CreateFontString(nil, "OVERLAY")
    b.pct = b.low:CreateFontString(nil, "OVERLAY")
    for _, s in ipairs({ b.full, b.name, b.pct }) do s:SetWordWrap(false) end
    b.name:SetPoint("LEFT")
    b.name:SetJustifyH("LEFT")
    b.pct:SetPoint("LEFT", b.name, "RIGHT")
    b.pct:SetJustifyH("LEFT")
    fs.hpBox = b
    return b
end

local function DrawBelowMax(t, text, u)
    FULL = FULL or Step(0, 1)
    NOT_FULL = NOT_FULL or Step(1, 0)
    local fs = t.fs
    local b = Box(fs)
    -- style and place again only after the texts are rebuilt
    if b.t ~= t then
        b.t = t
        for _, s in ipairs({ b.full, b.name, b.pct }) do ns.StyleText(s, t.cfg, 11) end
        b.full:SetJustifyH(t.cfg.justify or "LEFT")
        -- same place as the text (see ns.BuildTexts)
        local cfg, region = t.cfg, t.region
        local point, x, y = cfg.point or "LEFT", cfg.x or 0, cfg.y or 0
        b.full:ClearAllPoints()
        b.full:SetPoint(point, region, point, x, y)
        b.low:ClearAllPoints()
        b.low:SetPoint(point, region, point, x, y)
        b.room = math.max(10, (R(region:GetWidth()) or 100) - 2 * math.abs(x) - 4)
        b.pct:SetText(" | 100%")
        b.pctW = math.ceil(b.pct:GetUnboundedStringWidth())
        b.pct:SetWidth(b.pctW)
    end
    -- the name's own width (+1 so rounding does not cut it), at most the room
    b.full:SetText(text)
    local w = R(b.full:GetUnboundedStringWidth()) -- nil when secret
    w = w and math.ceil(w) + 1 or b.room
    local nameW = math.max(1, math.min(w, b.room - b.pctW))
    b.full:SetWidth(math.min(w, b.room))
    b.name:SetText(text)
    b.name:SetWidth(nameW)
    b.pct:SetFormattedText(" | %d%%", H.HPPercent(u))
    b.low:SetSize(nameW + b.pctW, R(b.name:GetStringHeight()) or t.cfg.size)

    local fake = ns.Fake(u)
    if fake then
        local low = fake.hp < fake.maxhp
        b.full:SetAlpha(low and 0 or 1)
        b.low:SetAlpha(low and 1 or 0)
    else
        b.full:SetAlpha(UnitHealthPercent(u, true, FULL))
        b.low:SetAlpha(UnitHealthPercent(u, true, NOT_FULL))
    end
    fs:SetText("")
    b:SetAlpha(fs:GetAlpha()) -- follows the text's show option
    b:Show()
end

function H.HPPercentBelowMax(u)
    BELOW_MAX.unit = u
    return BELOW_MAX
end

-------------------------------------------------------------------------------
-- Compile and run
-------------------------------------------------------------------------------
local HELPERS_ENV = setmetatable({}, {
    __index = function(_, k)
        local v = H[k]
        if v ~= nil then return v end
        return _G[k]
    end,
})

-- Returns the function to run, or nil and the error
function ns.CompileText(code)
    local chunk, err = loadstring(code or "", "Sigil text")
    if not chunk then return nil, err end
    -- own environment: variables of one text do not leak to the others
    setfenv(chunk, setmetatable({}, { __index = HELPERS_ENV }))
    return chunk
end

local function Show(fs, first, ...)
    if select("#", ...) > 0 then
        fs:SetFormattedText(first, ...)
    else
        fs:SetText(first or "")
    end
end

local function Draw(t, first, ...)
    local extra = ...
    if select("#", ...) == 1 and not S(extra) and extra == BELOW_MAX then
        DrawBelowMax(t, first, BELOW_MAX.unit)
        return
    end
    if t.fs.hpBox then t.fs.hpBox:Hide() end
    Show(t.fs, first, ...)
end

local function Run(t)
    Draw(t, t.fn())
end

-- Runs a compiled text once for the first frame of a settings key, to find
-- errors that only show when it runs (a missing unit, a nil value...).
-- Returns true, or false and the error.
function ns.TryText(key, fn)
    local f = ns.frames[ns.UnitsOf(key)[1] or key]
    if not f then return true end
    getfenv(fn).unit = f.unit
    current = f
    local ok, err = pcall(fn)
    return ok, err
end

-- t: { fs, fn, cfg, err }
function ns.RunText(f, t)
    if not t.fn then return end
    getfenv(t.fn).unit = f.unit
    current = f
    local ok, err = pcall(Run, t)
    if not ok then
        if t.fs.hpBox then t.fs.hpBox:Hide() end
        t.fs:SetText("|cffff3333" .. L["error"] .. "|r")
    end
end
