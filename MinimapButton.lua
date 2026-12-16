-------------------------------------------------------------------------------
-- Sigil - Minimap button (LibFlatyUI's, on LibDBIcon): click opens the
-- options, right click test mode, drag moves it around the minimap (saved
-- for the whole account)
-------------------------------------------------------------------------------

local ADDON, ns = ...
local L = ns.L

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    ns.db.minimap = ns.db.minimap or { minimapPos = 200, hide = false }
    ns.minimapButton = ns.UI.MinimapButton({
        name = ADDON, version = ns.version,
        icon = "Interface\\AddOns\\Sigil\\Media\\IconRound",
        db = ns.db.minimap,
        onClick = ns.ToggleOptions,
        rightClick = { L["Test mode"], function() ns.SetTestMode(not ns.testMode) end },
        info = function() return { { L["Profile"], ns.profileName } } end,
    })
end)
