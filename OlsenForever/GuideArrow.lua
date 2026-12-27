-- A fourth button on atrocityEssentials' RestedXP window, left of the lock: shows or hides
-- RestedXP's waypoint arrow, and right-click the words under it. It only hooks into both addons, so their updates don't remove it.
-- Without them, or if an update renames what it needs, there is simply no button.

local WINDOW = "atrocityEssentials_RXLWindow"
local ARROW = "Interface\\AddOns\\OlsenForever\\Media\\arrow.tga"
local GAP, INSET = 3, 2 -- the same as the window's own buttons

local button

local function Profile()
    local rxp = _G.RXP
    return type(rxp) == "table" and type(rxp.settings) == "table" and rxp.settings.profile or nil
end

local function IsOn()
    local profile = Profile()
    return profile ~= nil and not profile.disableArrow
end

-- On: the color of the arrow itself. Off: the gray of the window's other buttons.
local function Paint()
    local r, g, b
    if IsOn() then
        r, g, b = _G.RXPG_ARROW.texture:GetVertexColor()
    elseif button:IsMouseMotionFocus() then
        r, g, b = 1, 1, 1
    else
        r, g, b = button.window.groupLine:GetTextColor()
    end
    button.art:SetVertexColor(r, g, b, 1)
end

-- atrocityEssentials' own settings for the window and arrow, and whether the arrow shows the
-- objective's words. Nil if an update moved them; then right-click does nothing.
local function Words()
    local ns = _G.atrocityEssentials.NS
    local core = ns and ns.RXL and ns.RXL.Core
    local saved = ns and ns.db and ns.db.profile.RestedXPLook
    if not (core and core.Get and saved) then return end
    return saved, core.Get("ArrowWords") == true
end

local function ShowTip()
    GameTooltip:SetOwner(button, "ANCHOR_TOP")
    local r, g, b = _G.RXPG_ARROW.texture:GetVertexColor()
    GameTooltip:AddLine(IsOn() and "Waypoint arrow shown" or "Waypoint arrow hidden", r, g, b)
    GameTooltip:AddDoubleLine("Click", IsOn() and "Hide the arrow" or "Show the arrow", 1, 1, 1, 0.6, 0.6, 0.6)
    local saved, words = Words()
    if saved then
        GameTooltip:AddDoubleLine("Right-click", words and "Hide the objective's words" or "Show the objective's words",
            1, 1, 1, 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end

-- The same as "Hide waypoint arrow" in RestedXP's own settings.
local function Flip()
    local profile = Profile()
    if not profile then return end
    profile.disableArrow = not profile.disableArrow
    _G.RXP.UpdateArrowData()
    Paint()
    ShowTip()
end

-- The same as "Show the Objective's Words" on atrocityEssentials' RestedXP page.
local function FlipWords()
    local saved, words = Words()
    if not saved then return end
    saved.ArrowWords = not words
    _G.atrocityEssentials:GetModule("RestedXPLook"):ApplySettings()
    -- Its settings window keeps drawn pages; have it draw the checkbox again.
    local gui = _G.atrocityEssentials.NS.GUIFrame
    if gui and gui.InvalidateContentCache then
        if gui:IsShown() then gui:RefreshContent() else gui:InvalidateContentCache() end
    end
    ShowTip()
end

local function Attach()
    local window = _G[WINDOW]
    if button or not (window and window.lock and window.groupLine) then return end
    button = CreateFrame("Button", nil, window)
    button.window = window
    button:SetPoint("TOPRIGHT", window.lock, "TOPLEFT", -GAP, 0)
    button.art = button:CreateTexture(nil, "ARTWORK")
    button.art:SetPoint("TOPLEFT", INSET, -INSET)
    button.art:SetPoint("BOTTOMRIGHT", -INSET, INSET)
    button.art:SetTexture(ARROW)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(_, which)
        if which == "RightButton" then FlipWords() else Flip() end
    end)
    button:SetScript("OnEnter", function() Paint() ShowTip() end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() Paint() end)

    -- The window gives the guide's group name all the room left of the lock each time it
    -- draws. Its height is also the size of the buttons.
    local function Fit(line, width, height)
        button:SetSize(height, height)
        line:SetWidth(math.max(1, width - height - GAP))
        Paint()
    end
    hooksecurefunc(window.groupLine, "SetSize", Fit)
    local width, height = window.groupLine:GetSize()
    if height > 0 then Fit(window.groupLine, width, height) end
end

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function()
    local rxp = _G.RXP
    if not (_G.atrocityEssentials and _G.RXPG_ARROW and _G.RXPG_ARROW.texture) then return end
    if type(rxp) ~= "table" or type(rxp.UpdateArrowData) ~= "function" then return end
    -- Runs at every new waypoint and when RestedXP's own setting changes, so the button also
    -- appears when the window is turned on later.
    hooksecurefunc(rxp, "UpdateArrowData", function()
        Attach()
        if button then Paint() end
    end)
    C_Timer.After(1, Attach) -- the window is made at login too, maybe after this
end)
