-- Offline test of what the modules give Edit Mode. Run from the AddOns folder:
-- lua Tools/Diagnostics/MoverTest.lua
-- No game files or SavedVariables are read.
local now, editing, sounds = 100, false, 0
local frames, movers = {}, {}

---------------------------------------------------------------- Widgets

local methods = {}
local function widget(kind, parent)
    return setmetatable({ kind = kind, parent = parent, shown = true, alpha = 1, width = 0, height = 0, events = {}, scripts = {} }, {
        __index = function(_, key)
            if methods[key] then return methods[key] end
            -- Any other method does nothing. Fields are lower case and stay nil.
            if type(key) == "string" and key:match("^%u") then return function() end end
        end,
    })
end
function methods:CreateTexture() return widget("Texture", self) end
function methods:CreateFontString() return widget("FontString", self) end
function methods:CreateAnimationGroup() return widget("AnimationGroup", self) end
function methods:CreateAnimation() return widget("Animation", self) end
function methods:SetSize(width, height) self.width, self.height = width, height end
function methods:SetWidth(width) self.width = width end
function methods:SetHeight(height) self.height = height end
function methods:GetWidth() return self.width end
function methods:GetHeight() return self.height end
function methods:GetStringWidth() return 100 end
function methods:GetFrameLevel() return 0 end
function methods:GetEffectiveScale() return 1 end
function methods:SetText(text) self.text = text end
function methods:SetFont() return true end
function methods:SetPoint(...) self.point = { ... } end
function methods:ClearAllPoints() self.point = nil end
function methods:SetAlpha(alpha) self.alpha = alpha end
function methods:Show() self.shown = true end
function methods:Hide() self.shown = false end
function methods:SetShown(shown) self.shown = shown and true or false end
function methods:IsShown() return self.shown end
function methods:SetScript(name, fn) self.scripts[name] = fn end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:RegisterUnitEvent(event) self.events[event] = true end

function CreateFrame(kind, name, parent, template)
    local frame = widget(kind, parent)
    frame.name, frame.template = name, template
    frames[#frames + 1] = frame
    return frame
end

UIParent = widget("Frame")
UIParent.width, UIParent.height = 1000, 800
function UIParent:GetCenter() return 500, 400 end
GameTooltip = widget("GameTooltip")
STANDARD_TEXT_FONT = "font"
SlashCmdList = {}
RAID_CLASS_COLORS = {}
C_Timer = { After = function() end }
C_ChatInfo = {}
C_Map = { GetBestMapForUnit = function() end }
C_Item = { GetItemIconByID = function(id) return id end, GetItemCount = function() return 5 end, GetItemCooldown = function() return 0, 0 end }
C_Spell = { GetSpellTexture = function(id) return id end, GetSpellName = function(id) return "Spell " .. id end }
C_UnitAuras = { GetPlayerAuraBySpellID = function() end, GetAuraDataBySpellName = function() return { expirationTime = now + 900, duration = 900 } end }
function GetTime() return now end
function GetPhysicalScreenSize() return 1365, 768 end -- one screen pixel is one UI unit
function GetChannelName() return 0 end
function InCombatLockdown() return false end
function UnitClass() return "Warrior", "WARRIOR" end
function LibStub() end
function hooksecurefunc() end

local noop = function() end
local UI = {
    ACCENT = { 1, 1, 1 }, TEXT = { 1, 1, 1 }, SOFT = { 1, 1, 1 },
    UseAccent = noop, Box = noop, HoverWash = noop,
    Text = function(parent) return widget("FontString", parent) end,
    Coins = function(copper) return tostring(copper) end,
    CreateButton = function(parent)
        local button = CreateFrame("Button", nil, parent)
        button.label = widget("FontString", button)
        return button
    end,
}
OlsenForever = {
    UI = UI,
    Diagnostics = { Load = noop, Startup = noop, Ready = noop, Begin = noop, Finish = noop, Event = noop, Count = noop },
    RegisterModule = function() return noop end,
    RegisterMover = function(spec) movers[spec.id] = spec end,
    IsEditing = function() return editing end,
    OnTrade = noop,
    PlaySound = function() sounds = sounds + 1 end,
}

---------------------------------------------------------------- Helpers

local function At(frame, ...)
    local want, got = { ... }, frame.point or {}
    for i = 1, #want do
        assert(got[i] == want[i], "point " .. i .. ": " .. tostring(got[i]) .. " is not " .. tostring(want[i]))
    end
end

local function Sized(frame, width, height)
    assert(frame.width == width and frame.height == height, "size " .. frame.width .. " x " .. frame.height)
end

-- Draws the sample, checking that it is only drawn: nothing to click, and no sound.
local function Preview(spec, proxy)
    local first, played = #frames + 1, sounds
    spec.preview(proxy)
    spec.layout(proxy, false) -- as the next time Edit Mode opens
    for i = first, #frames do
        assert(frames[i].kind == "Frame" and not frames[i].template, "a preview made something to click")
        assert(not next(frames[i].scripts) and not next(frames[i].events), "a preview does something")
    end
    assert(sounds == played)
end

local function Named(name)
    for _, frame in ipairs(frames) do
        if frame.name == name then return frame end
    end
end

local function LoginFrame(first)
    for i = first, #frames do
        if frames[i].events.PLAYER_LOGIN then return frames[i] end
    end
end

---------------------------------------------------------------- Buff Back

do
    local ns = {
        db = { x = 120, y = -10, timerBar = true },
        OfferedBuffs = function() return { { 1243 }, { 14752 } } end,
        IsSuspended = function() return false end,
    }
    assert(loadfile("OlsenForeverBuffBack/Toast.lua"))("OlsenForeverBuffBack", ns)
    local spec, proxy = assert(movers.BuffBack), widget("Frame")
    spec.layout(proxy, false)
    Sized(proxy, 330, 114)
    At(proxy, "TOPLEFT", UIParent, "CENTER", 120, -10)
    spec.layout(proxy, true)
    At(proxy, "TOPLEFT", UIParent, "CENTER", 200, -40)
    assert(ns.db.x == 120, "looking at the default saves nothing")
    Preview(spec, proxy)
    assert(#proxy.sample.toasts == 3)
    spec.save(700, 300, false)
    assert(ns.db.x == 200 and ns.db.y == -100)
    spec.save(0, 0, true)
    assert(ns.db.x == 200 and ns.db.y == -40)
    editing = true
    spec.active(true)
    local before = #frames
    ns.ShowToast({ name = "Mira", guid = "Player-1", buff = "Fortitude" })
    assert(#frames == before, "no real toast while editing")
    editing = false
    spec.active(false)
end

---------------------------------------------------------------- World Buffs

do
    local first = #frames + 1
    assert(loadfile("OlsenForeverWorldBuffs/WorldBuffs.lua"))("OlsenForeverWorldBuffs")
    local login = LoginFrame(first)
    local food
    login.scripts.OnEvent(login, "PLAYER_LOGIN")
    for i = first, #frames do
        if frames[i].events.UNIT_AURA then food = frames[i] end
    end
    local db = OlsenForeverWorldBuffsDB
    local spec, proxy = assert(movers.WorldBuffs), widget("Frame")
    spec.layout(proxy, false)
    Sized(proxy, 300, 80)
    At(proxy, "TOP", UIParent, "CENTER", 0, 250)
    Preview(spec, proxy)
    local examples = 0
    for _, frame in ipairs(frames) do
        if frame.parent == proxy.sample and frame.shown then examples = examples + 1 end
    end
    assert(examples == 3)
    spec.save(400, 700, false)
    assert(db.x == 50 and db.y == 300)
    spec.layout(proxy, true)
    At(proxy, "TOP", UIParent, "CENTER", 0, 250)
    spec.save(0, 0, true)
    assert(db.x == 0 and db.y == 250)

    editing = true
    spec.active(true)
    local before, played = #frames, sounds
    food.scripts.OnEvent(food, "UNIT_AURA")
    assert(sounds == played + 1 and #frames == before, "the sound plays, the toast is skipped")
    editing = false
    spec.active(false)
    now = now + 10
    food.scripts.OnEvent(food, "UNIT_AURA")
    assert(#frames > before, "toasts are back")
end

---------------------------------------------------------------- Enchants

do
    local enchant = { key = "crusader", spell = 20034, label = "Crusader", mats = {
        { item = 14344, need = 4, name = "Large Brilliant Shard" },
        { item = 12811, need = 2, name = "Righteous Orb" },
    } }
    local pinned
    local ns = {
        STEPS = { "Buy", "Hand over", "Enchant" },
        CATEGORIES = { { enchants = {} }, { enchants = { enchant } } },
        char = { tracker = true },
        Pinned = function() return pinned end,
        Tip = function() end,
        Step = function() assert(pinned, "the example must not start any progress") return 2 end,
        SetStep = noop, Unpin = noop, CheckBags = noop,
        StillToGive = function(_, mat) return mat.need end,
        Have = function() return 1, 0 end,
    }
    assert(loadfile("OlsenForeverEnchants/Tracker.lua"))("OlsenForeverEnchants", ns)
    local spec, proxy = assert(movers.Enchants), widget("Frame")
    spec.layout(proxy, false)
    Sized(proxy, 240, 206)
    At(proxy, "TOPRIGHT", UIParent, "RIGHT", -40, 200)
    Preview(spec, proxy)
    assert(#proxy.sample.steps == 3 and #proxy.sample.rows == 2)
    assert(not Named("OlsenForeverEnchantsTracker"), "nothing is tracked, so there is no real window")
    spec.save(100, 600, false)
    spec.layout(proxy, false)
    At(proxy, "TOPLEFT", UIParent, "BOTTOMLEFT", 100, 600)
    spec.layout(proxy, true)
    At(proxy, "TOPRIGHT", UIParent, "RIGHT", -40, 200)
    spec.save(0, 0, true)
    assert(ns.char.point == nil)

    pinned = enchant
    editing = true
    spec.active(true)
    ns.UpdateTracker() -- a bag change while editing
    local window = assert(Named("OlsenForeverEnchantsTracker"))
    assert(window.alpha == 0, "a window made while editing stays out of sight")
    assert(not window.scripts.OnDragStart, "the window itself can't be dragged")
    editing = false
    spec.active(false)
    assert(window.alpha == 1)
end

---------------------------------------------------------------- Snack Bar

do
    local ns = {
        FindItems = function() return {}, {}, false end,
        PickItem = function() end,
        RefreshList = noop, HideList = noop, ToggleList = noop,
    }
    local first = #frames + 1
    assert(loadfile("OlsenForeverSnackBar/Core.lua"))("OlsenForeverSnackBar", ns)
    local login = LoginFrame(first)
    login.scripts.OnEvent(login, "PLAYER_LOGIN")
    local db, bar = OlsenForeverSnackBarDB, Named("OlsenForeverSnackBarFrame")
    assert(ns.mover.shown and not db.locked, "unlocked until first placed")

    local spec, proxy = assert(movers.SnackBar), widget("Frame")
    spec.layout(proxy, false)
    Sized(proxy, 116, 36)
    At(proxy, "TOPLEFT", UIParent, "BOTTOMLEFT", 500, 280)
    Preview(spec, proxy)
    assert(#proxy.sample.slots == 3)
    for _, slot in ipairs(proxy.sample.slots) do assert(slot.count.text == "") end
    spec.active(true)
    spec.active(false, false)
    assert(not db.locked and ns.mover.shown)
    spec.active(true)
    spec.active(false, true)
    assert(db.locked and not ns.mover.shown and not db.x and not db.y)
    db.vertical = true
    spec.layout(proxy, false)
    Sized(proxy, 36, 116)

    editing = true
    spec.active(true)
    assert(bar.alpha == 0)
    spec.save(120, 300, false)
    assert(db.x == 120 and db.y == 300 and db.locked and not ns.mover.shown)
    spec.save(0, 0, true)
    assert(db.x == nil and db.y == nil and db.locked)
    At(bar, "TOPLEFT", UIParent, "BOTTOMLEFT", 500, 280)
    editing = false
    spec.active(false)
    assert(bar.alpha == 1)
end

return "MoverTest passed"
