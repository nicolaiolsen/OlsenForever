-- A macro for your action bar that crafts what the guide wants next. It clicks two hidden
-- buttons: one crafts, the other says Yes when the game asks whether to replace the enchant
-- that was just asked for. So an enchant takes one press. It never buys anything.
local _, ns = ...
local D = OlsenForever.Diagnostics

local NAME = "Professions"
local TEXT = "/click OlsenForeverProfessionsPress\n/click OlsenForeverProfessionsYes"
local ICON = "INV_Misc_Note_01"
local ASKED = 10 -- seconds the question can still belong to our enchant
local QUESTIONS = { REPLACE_TRADESKILL_ENCHANT = true, REPLACE_ENCHANT = true }

---------------------------------------------------------------- The two buttons

-- Without a size they are out of the way, but a macro can still click them.
local press = CreateFrame("Button", "OlsenForeverProfessionsPress", UIParent)
press:SetScript("OnClick", function()
    local guide = ns.Selected()
    local label, craft = ns.CraftState(guide)
    if craft then
        ns.Press(guide)
    elseif not ns.Crafting() then
        D.Event("info", "Professions", "CraftBlocked")
        UIErrorsFrame:AddMessage(label, 1, 0.8, 0.35)
    end
    ns.Refresh()
end)

-- The Yes button of the question, if it is about our enchant.
local function FindYes()
    if not ns.askedAt or GetTime() - ns.askedAt > ASKED then return end
    for i = 1, STATICPOPUP_NUMDIALOGS or 4 do
        local popup = _G["StaticPopup" .. i]
        if popup and popup:IsShown() and QUESTIONS[popup.which] then
            return popup.GetButton1 and popup:GetButton1() or popup.button1 or _G["StaticPopup" .. i .. "Button1"]
        end
    end
end

-- Only a secure button may click the game's own.
local yes = CreateFrame("Button", "OlsenForeverProfessionsYes", UIParent, "SecureActionButtonTemplate")
yes:RegisterForClicks("AnyUp")
yes:SetAttribute("useOnKeyDown", false) -- a macro's click counts as letting go
yes:SetAttribute("type", "click")
yes:SetScript("PreClick", function(self)
    if not InCombatLockdown() then self:SetAttribute("clickbutton", FindYes()) end
end)
yes:SetScript("PostClick", function(self)
    if not InCombatLockdown() then self:SetAttribute("clickbutton", nil) end
end)

---------------------------------------------------------------- The macro

-- Makes the macro if needed and puts it on the cursor, to drop on an action bar.
function ns.PickUpMacro()
    if InCombatLockdown() then
        print("Professions: leave combat first.")
        return
    end
    if GetMacroIndexByName(NAME) == 0 then
        if GetNumMacros() >= Constants.MacroConsts.MAX_ACCOUNT_MACROS then
            print("Professions: all your general macro slots are in use. Delete one first.")
            return
        end
        CreateMacro(NAME, ICON, TEXT)
    end
    -- Looked up again: other addons can reorder the list while a macro is made.
    local index = GetMacroIndexByName(NAME)
    if index == 0 then return end
    EditMacro(index, nil, nil, TEXT)
    ns.UpdateMacro()
    PickupMacro(GetMacroIndexByName(NAME))
    print("Professions: drop the macro on an action bar. Each press crafts what the guide wants next.")
end

-- Gives the macro the icon of the next craft. A macro you deleted stays deleted, and nothing
-- is written while you have the macro window open.
local function WriteMacro()
    if InCombatLockdown() or MacroFrame and MacroFrame:IsShown() then return end
    local index = GetMacroIndexByName(NAME)
    if index == 0 then return end
    local guide = ns.Selected()
    local craft = ns.CanLevel(guide) and ns.NextCraft(guide, ns.PlanRank(guide), ns.Count)
    if not craft then return end
    local icon = ns.CraftIcon(craft.recipe)
    local _, current = GetMacroInfo(index)
    if icon and icon ~= current then EditMacro(index, nil, icon) end
end

function ns.UpdateMacro()
    local span = D.Begin("Professions", "Macro")
    WriteMacro()
    D.Finish(span, "Done")
end
