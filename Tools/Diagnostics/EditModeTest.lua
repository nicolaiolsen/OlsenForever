-- Run from AddOns with Lua 5.1. No game files, saved data or network calls.
-- Edit Mode: opening and closing, dragging, snapping, clamping, resets, Save, Cancel,
-- Escape, combat mid-drag, and what it records. Loads the real settings window too.
local out = {}
local function say(s) out[#out + 1] = s end
local function check(cond, msg) if not cond then error("FAIL: " .. msg, 2) end say("ok  " .. msg) end

local t, frames, printed, errors, combat = 100, {}, {}, {}, false
local cursorX, cursorY = 0, 0
function GetTimePreciseSec() return t end
function GetTime() return math.floor(t * 10) / 10 end
function GetServerTime() return 1767000000 end
function wipe(a) for k in pairs(a) do a[k] = nil end return a end
function tContains(a, x) for _, v in ipairs(a) do if v == x then return true end end end
tinsert = table.insert
function print(m) printed[#printed + 1] = m end
function geterrorhandler() return function(e) errors[#errors + 1] = tostring(e) end end
function InCombatLockdown() return combat end
function GetCursorPosition() return cursorX, cursorY end
function GetPhysicalScreenSize() return 1024, 768 end
function Mixin(object, ...)
    for _, from in ipairs({ ... }) do for k, v in pairs(from) do object[k] = v end end
    return object
end
StaticPopupDialogs, CANCEL, SlashCmdList, UISpecialFrames = {}, "Cancel", {}, {}
function StaticPopup_Show() end
function StaticPopup_Hide() end
C_Timer = { After = function() end, NewTicker = function() return { Cancel = function() end } end }
C_AddOns = {
    GetAddOnMetadata = function() return "1.21.0" end,
    GetNumAddOns = function() return 0 end,
    GetAddOnInfo = function() end,
    IsAddOnLoaded = function() return false end,
}

---------------------------------------------------------------- Frames

local Widget = {}
local function nothing() end
local function New(kind, parent)
    local f = { kind = kind, parent = parent, scripts = {}, events = {}, strings = {},
        shown = true, width = 0, height = 0, level = parent and parent.level + 1 or 0 }
    return setmetatable(f, { __index = function(_, k)
        if Widget[k] then return Widget[k] end
        if type(k) == "string" and k:match("^%u") then return nothing end
    end })
end
function Widget:RegisterEvent(e) self.events[e] = true end
function Widget:UnregisterEvent(e) self.events[e] = nil end
function Widget:SetScript(name, fn) self.scripts[name] = fn end
function Widget:GetScript(name) return self.scripts[name] end
function Widget:HookScript(name, fn)
    local old = self.scripts[name]
    self.scripts[name] = function(...) if old then old(...) end fn(...) end
end
function Widget:Show()
    if self.shown then return end
    self.shown = true
    if self.scripts.OnShow then self.scripts.OnShow(self) end
end
function Widget:Hide()
    if not self.shown then return end
    self.shown = false
    if self.scripts.OnHide then self.scripts.OnHide(self) end
end
function Widget:SetShown(on) if on then self:Show() else self:Hide() end end
function Widget:IsShown() return self.shown end
function Widget:SetSize(w, h) self.width, self.height = w, h end
function Widget:SetWidth(w) self.width = w end
function Widget:SetHeight(h) self.height = h end
function Widget:GetWidth() return self.width end
function Widget:GetHeight() return self.height end
function Widget:GetSize() return self.width, self.height end
function Widget:SetPoint(...) self.point = { ... } end
function Widget:ClearAllPoints() self.point = nil end
-- Only anchors against UIParent have a place, which is all a stand-in may use.
local function Place(self)
    local p = self.point
    if not p or p[2] ~= UIParent then return end
    local point, to, x, y = p[1], p[3], p[4] or 0, p[5] or 0
    local ax = (to:find("LEFT") and 0 or to:find("RIGHT") and UIParent.width or UIParent.width / 2) + x
    local ay = (to:find("TOP") and UIParent.height or to:find("BOTTOM") and 0 or UIParent.height / 2) + y
    local left = point:find("LEFT") and ax or point:find("RIGHT") and ax - self.width or ax - self.width / 2
    local top = point:find("TOP") and ay or point:find("BOTTOM") and ay + self.height or ay + self.height / 2
    return left, top
end
function Widget:GetLeft() return (Place(self)) end
function Widget:GetTop() return select(2, Place(self)) end
function Widget:SetFrameLevel(level) self.level = level end
function Widget:GetFrameLevel() return self.level end
function Widget:GetEffectiveScale() return 1 end
function Widget:SetPropagateKeyboardInput(on) self.propagate = on end
function Widget:CreateTexture() return New("Texture", self) end
function Widget:CreateFontString()
    local text = New("FontString", self)
    self.strings[#self.strings + 1] = text
    return text
end
function Widget:SetFont() return true end
function Widget:SetText(text) self.text = text end
function Widget:GetText() return self.text end
function Widget:GetStringWidth() return #(self.text or "") * 6 end

function CreateFrame(kind, name, parent)
    local f = New(kind, parent)
    frames[#frames + 1] = f
    if name then _G[name] = f end
    return f
end
UIParent = New("Frame")
UIParent:SetSize(1024, 768)

local function fire(event, ...)
    for _, f in ipairs(frames) do
        if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end
local function Button(label)
    for _, f in ipairs(frames) do if f.label and f.label.text == label then return f end end
    error("no button " .. label, 2)
end
local function Click(label)
    local button = Button(label)
    button.scripts.OnClick(button)
end
local function Child(parent)
    for _, f in ipairs(frames) do if f.parent == parent and f.scripts.OnDragStart then return f end end
    error("no handle", 2)
end

---------------------------------------------------------------- Load

OlsenForeverDB, OlsenForeverDiagnosticsDB = {}, nil
local ns = {}
for _, f in ipairs({ "Storage", "Core", "WoWProfiler", "Commands" }) do
    assert(loadfile("OlsenForever/Diagnostics/" .. f .. ".lua"))("OlsenForever", ns)
end
fire("PLAYER_LOGIN")
fire("PLAYER_ENTERING_WORLD", false, true)
local D = OlsenForever.Diagnostics
OlsenForeverDB.devMode = true
OlsenForeverDB.logLevel = "trace"
D.Configure()
D.Start()
for _, f in ipairs({ "Widgets", "EditMode", "Window" }) do
    assert(loadfile("OlsenForever/" .. f .. ".lua"))("OlsenForever", ns)
end
ns.BuildDiagnostics = function() end -- the General page's own controls are not under test

local function Mover(id, label, width, height, x, y, defaultX, defaultY)
    local m = { x = x, y = y, saves = {}, active = {}, previews = 0 }
    OlsenForever.RegisterMover({
        id = id, label = label,
        layout = function(frame, defaults)
            m.frame = frame
            frame:SetSize(width, height)
            if defaults or not m.x then
                frame:SetPoint("TOPLEFT", UIParent, "CENTER", defaultX, defaultY)
            else
                frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", m.x, m.y)
            end
        end,
        preview = function() m.previews = m.previews + 1 end,
        save = function(left, top, reset)
            m.saves[#m.saves + 1] = { left, top, reset }
            if reset then m.x, m.y = nil, nil else m.x, m.y = left, top end
        end,
        active = function(on, saved)
            m.accepted = saved
            m.active[#m.active + 1] = on
        end,
    })
    return m
end
local snack = Mover("SnackBar", "Snack Bar", 70, 36, 100, 200, -35, -82) -- default 477, 302
local buffs = Mover("BuffBack", "Buff toasts", 240, 100, 300, 600, 100, 100) -- default 612, 484

local function At(m, left, top) return m.frame:GetLeft() == left and m.frame:GetTop() == top end
local function Layer() return snack.frame.parent end

-- Presses on the frame at one cursor position and drags it to another.
local function Grab(m, x, y)
    local handle = Child(m.frame)
    cursorX, cursorY = x, y
    handle.scripts.OnMouseDown(handle, "LeftButton")
    handle.scripts.OnDragStart(handle)
    return handle
end
local function Drag(m, byX, byY, during)
    local handle = Grab(m, 500, 500)
    cursorX, cursorY = 500 + byX, 500 + byY
    Layer().scripts.OnUpdate(Layer())
    if during then during(handle) end
    handle.scripts.OnDragStop(handle)
end

---------------------------------------------------------------- Scenario

combat = true
SlashCmdList.OLSENFOREVER("edit")
check(not OlsenForever.IsEditing() and #snack.active == 0, "refused in combat")
combat = false

SlashCmdList.OLSENFOREVER("")
local window = OlsenForeverWindow
check(window:IsShown(), "settings open")
Click("Edit Mode")
check(OlsenForever.IsEditing() and not window:IsShown() and Layer():IsShown(), "the header button hides settings and opens")
check(snack.active[1] == true and buffs.active[1] == true, "modules told it opened")
check(At(snack, 100, 200) and At(buffs, 300, 600), "stand-ins at the saved places")
check(snack.previews == 1 and buffs.previews == 1, "samples drawn")
check(Layer().scripts.OnUpdate == nil, "nothing runs while idle")
local handle = Child(snack.frame)
local tag = Child(handle)
check(tag.strings[1].text == "Snack Bar" and tag.width >= 60, "a tiny frame's name has its own room")
SlashCmdList.OLSENFOREVER("")
SlashCmdList.OLSENFOREVER("edit")
check(not window:IsShown() and #snack.active == 1, "settings and a second open are ignored while editing")

Drag(snack, 53, 33, function()
    check(At(snack, 154, 228), "snaps the nearer edge to the grid: " .. snack.frame:GetLeft() .. " " .. snack.frame:GetTop())
    check(tag.strings[1].text == "Snack Bar   X 154  Y 228", "shows X and Y while dragging: " .. tag.strings[1].text)
end)
check(Layer().scripts.OnUpdate == nil and tag.strings[1].text == "Snack Bar", "the drag ends cleanly")

Layer().scripts.OnKeyDown(Layer(), "W")
check(Layer().propagate == true and OlsenForever.IsEditing(), "other keys pass through")
Layer().scripts.OnKeyDown(Layer(), "ESCAPE")
check(Layer().propagate == false and not OlsenForever.IsEditing() and not Layer():IsShown(), "Escape cancels")
check(window:IsShown() and #snack.saves == 0 and snack.active[2] == false, "settings return and nothing is saved")

SlashCmdList.OLSENFOREVER("edit")
check(At(snack, 100, 200) and snack.previews == 1, "cancelled moves are gone, samples kept")
Drag(snack, -5000, 5000)
check(At(snack, 0, 768), "stays on screen: " .. snack.frame:GetLeft() .. " " .. snack.frame:GetTop())
Drag(snack, 480, -363) -- to 480, 405: the middle of the frame is near the middle of the screen
check(At(snack, 477, 402), "snaps to the centre: " .. snack.frame:GetLeft() .. " " .. snack.frame:GetTop())
local other = Child(buffs.frame)
other.scripts.OnMouseUp(other, "RightButton")
check(At(buffs, 612, 484), "right-click resets one")
Click("Save")
check(#snack.saves == 1 and snack.saves[1][1] == 477 and snack.saves[1][2] == 402 and snack.saves[1][3] == false, "saves the moved frame")
check(#buffs.saves == 1 and buffs.saves[1][1] == 612 and buffs.saves[1][2] == 484 and buffs.saves[1][3] == true, "saves the reset frame")
check(window:IsShown(), "settings return after Save")

window:Hide()
SlashCmdList.OLSENFOREVER("edit")
Click("Save")
check(snack.accepted and #snack.saves == 1 and #buffs.saves == 1 and not window:IsShown(), "unchanged frames are not saved; closed settings stay closed")

SlashCmdList.OLSENFOREVER("edit")
Click("Reset all")
Click("Reset all")
check(At(snack, 477, 302) and At(buffs, 612, 484), "Reset all")
Click("Cancel")
check(not snack.accepted and #snack.saves == 1 and #buffs.saves == 1, "Cancel discards a reset")

window:Show()
SlashCmdList.OLSENFOREVER("edit")
Click("Snap on")
check(Button("Snap off") ~= nil, "snapping can be switched off")
local held = Grab(buffs, 500, 500)
cursorX, cursorY = 503, 505
Layer().scripts.OnUpdate(Layer())
check(At(buffs, 615, 489), "moves freely without snapping")
printed = {}
fire("PLAYER_REGEN_DISABLED")
combat = true
check(not OlsenForever.IsEditing() and not Layer():IsShown() and Layer().scripts.OnUpdate == nil, "combat ends it mid-drag")
check(#buffs.saves == 1 and buffs.active[#buffs.active] == false and #printed == 1, "unsaved changes are discarded")
check(not window:IsShown(), "settings stay closed in combat")
held.scripts.OnDragStop(held) -- the button is let go afterwards
check(#buffs.saves == 1, "a late release does nothing")
combat = false

---------------------------------------------------------------- Records

D.Stop()
fire("PLAYER_LOGOUT")
local s = OlsenForeverDiagnosticsDB.sessions[#OlsenForeverDiagnosticsDB.sessions]
local seen = {}
for _, r in ipairs(s.events) do
    local f = {}
    for x in (r .. "|"):gmatch("([^|]*)|") do f[#f + 1] = x end
    if f[7] == "EditMode" or f[7] == "SnackBar" or f[7] == "BuffBack" then
        seen[#seen + 1] = f[7] .. "." .. f[8] .. ":" .. (f[14] ~= "" and f[14] or "event") .. (f[13] ~= "" and "=" .. f[13] or "")
    end
end
local function Span(name, ...)
    local list = { "EditMode." .. name .. ":Start" }
    for _, inner in ipairs({ ... }) do list[#list + 1] = inner end
    list[#list + 1] = "EditMode." .. name .. ":Done"
    return table.concat(list, ",")
end
local open = Span("EditModeOpen", "EditMode.EditModeOpened:event=2")
local function Closed(name, result, count) return Span(name, "EditMode." .. result .. ":event=" .. count) end
local expected = table.concat({
    "EditMode.EditModeRefused:event",
    open,
    "SnackBar.MoverChanged:event=0",
    Closed("EditModeCancel", "EditModeCancelled", 1),
    open,
    "SnackBar.MoverChanged:event=0",
    "SnackBar.MoverChanged:event=0",
    Span("EditModeReset", "BuffBack.MoverChanged:event=1"),
    Closed("EditModeSave", "EditModeSaved", 2),
    open,
    Closed("EditModeSave", "EditModeSaved", 0),
    open,
    Span("EditModeReset", "SnackBar.MoverChanged:event=1"),
    Span("EditModeReset"),
    Closed("EditModeCancel", "EditModeCancelled", 1),
    open,
    Closed("EditModeCombat", "EditModeCombatExit", 1),
}, ",")
local joined = table.concat(seen, ",")
check(joined == expected, "records: " .. joined)

---------------------------------------------------------------- Edges

SlashCmdList.OLSENFOREVER("edit")
Click("Reset all")
Click("Save")
check(#snack.saves == 2 and #buffs.saves == 1, "only the non-default frame is reset")
SlashCmdList.OLSENFOREVER("edit")
Click("Reset all")
Click("Save")
check(#snack.saves == 2 and #buffs.saves == 1, "resetting defaults saves nothing")

check(#errors == 0, "no errors: " .. table.concat(errors, "; "))
OlsenForever.RegisterMover({ id = "Enchants", label = "Broken", layout = function() error("boom") end, save = function() end })
local saves = #buffs.saves
SlashCmdList.OLSENFOREVER("edit")
check(OlsenForever.IsEditing() and #errors == 1 and At(buffs, 612, 484), "a failing module does not stop the others")
UIParent:SetSize(1280, 768)
Layer().scripts.OnSizeChanged(Layer())
check(At(buffs, 740, 484), "a default place follows the new screen size")
Click("Save")
check(#buffs.saves == saves, "a new screen size alone saves nothing")

return table.concat(out, "\n")
