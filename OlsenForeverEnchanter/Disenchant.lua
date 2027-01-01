-- Disenchant mode on atrocityEssentials' bag window. A button in group 1 turns it on and off.
-- While on, every slot that can't be disenchanted dims, on top of the window's own search and
-- lock dimming, and a click on a bright item disenchants it: one cast per click, nothing
-- automatic. It ends on a second click, as combat starts, when the bags close, or if you lose
-- the spell. Only hooks into atrocityEssentials; if a part it needs is missing, no button.
--
-- Bright: uncommon, rare or epic weapons and armour, not cosmetic, not in an equipment set,
-- not "Cannot be disenchanted", and not dimmed by the window itself. Shift, Ctrl or Alt held
-- gives the slot back its own clicks.
if OlsenForever.Diagnostics then OlsenForever.Diagnostics.Load(...) end -- startup timing begins here
local _, ns = ...
local D = OlsenForever.Diagnostics

local DISENCHANT = 13262
local MODULE = "Enchanter"
local WEAPON = Enum and Enum.ItemClass and Enum.ItemClass.Weapon or 2
local ARMOR = Enum and Enum.ItemClass and Enum.ItemClass.Armor or 4
local COSMETIC = Enum and Enum.ItemArmorSubclass and Enum.ItemArmorSubclass.Cosmetic or 5
local GOLD = { 1, 0.82, 0 }
local DIM = 0.25

local function Secret(v) return issecretvalue and issecretvalue(v) end

local function Known()
    if C_SpellBook and C_SpellBook.IsSpellKnown then return C_SpellBook.IsSpellKnown(DISENCHANT) end
    return IsPlayerSpell and IsPlayerSpell(DISENCHANT)
end

local active = false
local button -- the toggle on the bag window
local bags -- atrocityEssentials' Bags module, once hooked
local installed, failed

---------------------------------------------------------------- Which items

local de = {} -- item ID: true if it can be disenchanted, false if not. Only sure answers.
local pending = {} -- item ID: its data is loading and was asked for

local function Load(id)
    if pending[id] then return end
    pending[id] = true
    D.Count(MODULE, "ItemLoadRequests")
    if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
end

-- True or false once known, nil while the item is loading.
local function ItemOK(bag, slot, id)
    local v = de[id]
    if v ~= nil then
        D.Count(MODULE, "CacheHits")
        return v
    end
    D.Count(MODULE, "Classifications")
    local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(id)
    if class == nil or Secret(class) or Secret(sub) then
        Load(id)
        return nil
    end
    if class ~= WEAPON and class ~= ARMOR or (class == ARMOR and sub == COSMETIC) then
        de[id] = false
        return false
    end
    if C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(id) then
        Load(id)
        return nil
    end
    D.Count(MODULE, "TooltipReads")
    local tip = C_TooltipInfo.GetBagItem(bag, slot)
    local lines = tip and tip.lines
    local first = lines and lines[1] and lines[1].leftText
    if not first or Secret(first) or first == RETRIEVING_ITEM_INFO then
        Load(id)
        return nil
    end
    v = true
    local never = ITEM_DISENCHANT_NOT_DISENCHANTABLE
    if never then
        for _, line in ipairs(lines) do
            local text = line.leftText
            if Secret(text) then return nil end -- not sure: dim, don't remember
            if text == never then v = false break end
        end
    end
    de[id] = v
    return v
end

-- Equipment sets are per slot and can change, so read each time.
local function InSet(bag, slot)
    local sets = C_Container.GetContainerItemEquipmentSetInfo
    if not sets then return false end
    D.Count(MODULE, "SetChecks")
    local inSet = sets(bag, slot)
    return Secret(inSet) or inSet and true or false
end

-- r is atrocityEssentials' record for the slot. Nil or false: dim it.
local function Bright(r)
    local id, quality = r.itemID, r.quality
    if not id or Secret(id) or Secret(quality) or not quality or quality < 2 or quality > 4 then return false end
    if not ItemOK(r.bag, r.slot, id) then return false end
    return not InSet(r.bag, r.slot)
end

---------------------------------------------------------------- The cast button over a slot

local caster, owner -- the secure button, and the slot record it sits on
local hovered -- the slot button under the mouse, for when it changes without the mouse moving
local cast -- the last press: { id, span } until the game answers
local recOf = setmetatable({}, { __mode = "k" }) -- slot button: its record

local function EndCast(outcome)
    if not cast then return end
    D.Finish(cast.span, outcome)
    cast = nil
end

local function HideCaster()
    if not caster or InCombatLockdown() then return end
    if GameTooltip:IsOwned(caster) then GameTooltip:Hide() end
    caster:Hide()
    caster:ClearAllPoints()
    caster:SetAttribute("type", nil)
    owner = nil
end

local function Record(rec)
    local r = rec and rec.si and bags.slots[rec.si]
    if r and r.bag == rec.bag and r.slot == rec.slot then return r end
end

-- Everything a click needs, read live. Only then does the button get its spell.
local function Armed(self)
    if not (active and owner and Known()) or IsModifierKeyDown() or GetCursorInfo() then return false end
    local r = Record(owner)
    if not (r and r.bag == self.bag and r.slot == self.slot and r.itemID == self.item) then return false end
    if not (owner.holder:IsVisible() and owner.holder:GetAlpha() > 0.5) then return false end
    local info = C_Container.GetContainerItemInfo(self.bag, self.slot)
    local id, locked = info and info.itemID, info and info.isLocked
    if not id or Secret(id) or Secret(locked) or id ~= self.item or locked then return false end
    return ItemOK(self.bag, self.slot, id) == true and not InSet(self.bag, self.slot)
end

local function BuildCaster()
    caster = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    caster:SetFrameStrata("DIALOG") -- over the window, which raises itself on its own strata
    caster:RegisterForClicks("LeftButtonUp") -- other buttons do nothing here
    caster:SetAttribute("useOnKeyDown", false)
    local shine = caster:CreateTexture(nil, "HIGHLIGHT")
    shine:SetAllPoints()
    shine:SetColorTexture(1, 1, 1, 0.15)
    caster:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetBagItem(self.bag, self.slot)
        GameTooltip:AddLine("Left-click: Disenchant", GOLD[1], GOLD[2], GOLD[3])
        GameTooltip:Show()
    end)
    caster:SetScript("OnLeave", function()
        GameTooltip:Hide()
        HideCaster()
    end)
    -- The spell is cleared first and set again only if the click is safe; never another item.
    caster:SetScript("PreClick", function(self)
        if InCombatLockdown() then return end
        self:SetAttribute("type", nil)
        D.Count(MODULE, "TargetChecks")
        if not Armed(self) then
            D.Count(MODULE, "TargetMisses")
            return
        end
        D.Count(MODULE, "TargetHits")
        self:SetAttribute("type", "spell")
        EndCast("Replaced") -- a press before the last one was answered
        local this = { id = self.item, span = D.Begin(MODULE, "Cast", nil, true) }
        cast = this
        D.Event("info", MODULE, "CastPressed", this.span, self.item)
        -- A press the game never answers must not be credited to a later cast.
        C_Timer.After(10, function() if cast == this then EndCast("NoAnswer") end end)
    end)
    caster:SetScript("PostClick", function(self)
        if self:GetAttribute("type") == nil then HideCaster() end
    end)
    caster:SetAttribute("spell", DISENCHANT)
    caster:Hide()
end

local function PlaceCaster(rec, r)
    if InCombatLockdown() then return end
    if not caster then BuildCaster() end
    caster:ClearAllPoints()
    caster:SetAllPoints(rec.btn)
    caster:SetAttribute("type", "spell")
    caster:SetAttribute("target-bag", r.bag)
    caster:SetAttribute("target-slot", r.slot)
    caster.bag, caster.slot, caster.item = r.bag, r.slot, r.itemID
    owner = rec
    caster:Show()
    D.Count(MODULE, "OverlayShows")
end

local function SlotEnter(btn)
    hovered = btn
    if not active or InCombatLockdown() or IsModifierKeyDown() then return end
    local rec = recOf[btn]
    local r = Record(rec)
    -- The window's own dimming (search, locked) counts too: only bright slots get the button.
    if r and not r.isLocked and rec.holder:GetAlpha() > 0.5 and Bright(r) then PlaceCaster(rec, r) end
end

local function SlotLeave(btn)
    if hovered == btn and not (caster and caster:IsShown() and caster:IsMouseOver()) then hovered = nil end
end

local function Hook(rec)
    local btn = rec and rec.btn
    if not btn or recOf[btn] then return end
    recOf[btn] = rec
    btn:HookScript("OnEnter", SlotEnter)
    btn:HookScript("OnLeave", SlotLeave)
    D.Count(MODULE, "SlotsHooked")
end

---------------------------------------------------------------- Dimming

-- After atrocityEssentials paints a slot: dim what can't be disenchanted. Never brighten, so its
-- search and lock dimming still show.
local function Post(view, rec)
    if view ~= bags or not rec then return end
    Hook(rec)
    if not active then return end
    D.Count(MODULE, "PaintHooks")
    local r = Record(rec)
    local bright = r and Bright(r)
    if not bright then
        rec.holder:SetAlpha(DIM)
        D.Count(MODULE, "SlotsDimmed")
    end
    if InCombatLockdown() then return end
    -- The window reuses slot buttons for other items. The cast button must follow what is
    -- shown now, or go: it must never keep aiming at where an item used to be.
    if owner == rec and not (r and bright and not r.isLocked and caster.bag == r.bag
        and caster.slot == r.slot and caster.item == r.itemID and rec.holder:GetAlpha() > 0.5) then
        HideCaster()
    end
    -- An item moved under a mouse that stayed still gets no OnEnter; place the button now.
    if rec.btn == hovered and not owner and rec.btn:IsMouseOver() then SlotEnter(rec.btn) end
end

-- Bursts of item data arriving are drawn once.
local queued
local function Repaint()
    queued = nil
    if bags and bags.win and bags.win:IsShown() then
        D.Count(MODULE, "Repaints")
        bags:PaintAll()
    end
end
local function QueueRepaint()
    if queued then return end
    queued = true
    C_Timer.After(0.1, Repaint)
end

-- reason: 1 click, 2 combat, 3 bags closed, 4 spell lost, 5 window or a part of it missing
local events = CreateFrame("Frame")
local function SetActive(on, reason)
    on = on and true or false
    if on == active then return end
    local step = D.Begin(MODULE, "Toggle")
    active = on
    if on then
        events:RegisterEvent("MODIFIER_STATE_CHANGED")
        D.Event("info", MODULE, "ModeOn", step)
    else
        events:UnregisterEvent("MODIFIER_STATE_CHANGED")
        HideCaster()
        hovered = nil -- a cast under way still gets its answer recorded
        D.Event("info", MODULE, "ModeOff", step, reason)
    end
    if button then button:SetLit(on) end
    Repaint()
    D.Finish(step, "Done")
end

-- Hook atrocityEssentials' painting once its window is found.
local function Install()
    if installed then return true end
    if failed then return false end
    local kind, found = OlsenForever.BagButtons.Host()
    if kind ~= 1 then return false end -- not found yet, or EllesmereUI's bags, which have their own
    if not (type(found.PaintSlot) == "function" and type(found.PaintAll) == "function"
        and type(found.pool) == "table" and type(found.slots) == "table" and found.win) then
        failed = true
        D.Event("warning", MODULE, "HookPointMissing")
        return false
    end
    bags = found
    hooksecurefunc(bags, "PaintSlot", Post)
    for _, rec in ipairs(bags.pool) do Hook(rec) end
    installed = true
    return true
end

---------------------------------------------------------------- The toggle

local function Update(b)
    local known, ok = Known(), Install()
    b:SetShown(known and ok)
    b:SetIcon(C_Spell.GetSpellTexture(DISENCHANT))
    b:SetLit(active)
    if active and not (known and ok) then SetActive(false, known and 5 or 4) end
end

local function Tooltip(tip)
    tip:AddLine("Disenchant mode", 1, 1, 1)
    tip:AddLine(active and "Click: leave disenchant mode" or "Click: highlight what you can disenchant",
        0.7, 0.7, 0.7)
end

-- The answer to a press: only Disenchant casts that followed a press of ours.
local RESULTS = {
    UNIT_SPELLCAST_SUCCEEDED = "CastSucceeded",
    UNIT_SPELLCAST_FAILED = "CastFailed",
    UNIT_SPELLCAST_FAILED_QUIET = "CastFailed",
    UNIT_SPELLCAST_INTERRUPTED = "CastInterrupted",
}
local casts = CreateFrame("Frame")
for event in pairs(RESULTS) do pcall(casts.RegisterUnitEvent, casts, event, "player") end -- one may not exist here
casts:SetScript("OnEvent", function(_, event, _, _, spell)
    if not cast or Secret(spell) or spell ~= DISENCHANT then return end
    local name = RESULTS[event]
    D.Event("info", MODULE, name, cast.span, cast.id)
    EndCast(name:sub(5)) -- Succeeded, Failed or Interrupted
end)

events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, a)
    if event == "PLAYER_LOGIN" then
        local started = D.Startup(MODULE)
        button = OlsenForever.BagButtons.Register({
            id = "EnchanterDisenchant", module = MODULE, group = 1, order = 20, combatLocked = true,
            update = Update, tooltip = Tooltip,
            onClick = function(_, mouse) if mouse == "LeftButton" then SetActive(not active, 1) end end,
            onHide = function() SetActive(false, 3) end,
        })
        for _, name in ipairs({ "PLAYER_REGEN_DISABLED", "SPELLS_CHANGED", "GET_ITEM_INFO_RECEIVED",
            "ITEM_DATA_LOAD_RESULT" }) do
            pcall(self.RegisterEvent, self, name)
        end
        D.Ready(MODULE, started)
    elseif event == "PLAYER_REGEN_DISABLED" then
        SetActive(false, 2) -- just before the lockdown, while the cast button can still hide
    elseif event == "SPELLS_CHANGED" then
        if active and not Known() then SetActive(false, 4) end
        button:Refresh()
    elseif event == "MODIFIER_STATE_CHANGED" then
        if InCombatLockdown() then return end
        if IsModifierKeyDown() then
            if caster and caster:IsShown() then
                D.Count(MODULE, "ModifierHides")
                HideCaster()
            end
        elseif hovered and hovered:IsMouseOver() then
            SlotEnter(hovered)
        end
    elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
        if type(a) == "number" and pending[a] then
            pending[a] = nil -- a failed load is asked for again at the next paint
            if active then QueueRepaint() end
        end
    end
end)
