-- Offline test: Buff Back is off in a raid. Run from the AddOns folder: lua Tools/Diagnostics/BuffBackTest.lua
-- No game files or SavedVariables are read.
local now, inRaid, inCombat = 100, false, false
local events, seenEvents, hidden, toasts, auras = nil, {}, {}, {}, {}
local counts = {}

function GetTime() return now end
function IsInRaid() return inRaid end
function InCombatLockdown() return inCombat end
function wipe(t) for key in pairs(t) do t[key] = nil end return t end
function CreateFrame()
    local frame = { events = {} }
    function frame:SetScript(_, fn) self.handler = fn end
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:RegisterUnitEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    events = frame
    return frame
end
C_UnitAuras = { GetAuraDataByIndex = function(_, i) return auras[i] end }
function UnitName() return "Mira", "Vale" end
function UnitGUID(unit) return unit == "player" and "Player-1-ME" or "Player-1-OTHER" end
function UnitClass() return "Priest", "PRIEST" end
function UnitLevel() return 60 end
function IsGUIDInGroup() return false end
function GetPlayerInfoByGUID() return "Priest", "PRIEST" end
ERR_TRADE_COMPLETE = "Trade complete."

OlsenForever = { Diagnostics = {
    Event = function(level, module, name)
        assert(module == "BuffBack")
        seenEvents[#seenEvents + 1] = level .. ":" .. name
    end,
    Count = function(_, name, amount) counts[name] = (counts[name] or 0) + (amount or 1) end,
    Begin = function() end,
    Finish = function() end,
} }

local ns = {
    db = { group = true, trades = true },
    Plain = function(value) return value end,
    ShowToast = function(info) toasts[#toasts + 1] = info end,
    HideToasts = function(why) hidden[#hidden + 1] = why end,
    BuffOfSpell = function() end,
    OnCastSucceeded = function() end,
    OnCastRefused = function() end,
    RefreshToasts = function() end,
}
assert(loadfile("OlsenForeverBuffBack/Detect.lua"))("OlsenForeverBuffBack", ns)

-- Like the game, an event only arrives while it is registered.
local function Fire(event, ...)
    if events.events[event] then events.handler(events, event, ...) end
end

local WATCHED = { "UNIT_AURA", "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED" }
local TRADE = { "TRADE_SHOW", "UI_INFO_MESSAGE", "UI_ERROR_MESSAGE" }
local function Registered(list, on)
    for _, event in ipairs(list) do
        assert((events.events[event] == true) == on, event .. (on and " is missing" or " is still on"))
    end
end

local function Buff(id)
    auras = { { auraInstanceID = id, duration = 3600, expirationTime = now + 3600, name = "Fortitude",
        sourceUnit = "target", icon = 1 } }
end

local function Trade()
    Fire("TRADE_SHOW")
    Fire("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
end

local function Roster(times)
    for _ = 1, times do Fire("GROUP_ROSTER_UPDATE") end
end

ns.StartDetecting()
Fire("PLAYER_ENTERING_WORLD")
Registered(WATCHED, true)
Registered(TRADE, true)
assert(not ns.IsSuspended())
Roster(3) -- a party changing is nothing to Buff Back
assert(#seenEvents == 0)

now = 101
Buff(1)
Fire("UNIT_AURA")
assert(#toasts == 1, "a buff outside a raid shows a toast")

-- Joining: everything stops, once.
Fire("TRADE_SHOW")
inRaid = true
Roster(3)
assert(ns.IsSuspended())
Registered(WATCHED, false)
Registered(TRADE, false)
assert(#hidden == 1 and hidden[1] == "Raid", "toasts are hidden once")
local reads = counts.AuraReads
now = 102
Buff(2)
Fire("UNIT_AURA")
Trade()
assert(#toasts == 1 and counts.AuraReads == reads, "nothing is read or shown in a raid")

-- Combat and loading screens don't start it again.
inCombat = true
Fire("PLAYER_REGEN_DISABLED")
inCombat = false
Fire("PLAYER_REGEN_ENABLED")
Fire("PLAYER_ENTERING_WORLD")
Registered(WATCHED, false)
Registered(TRADE, false)

-- Leaving: one quiet restart. What was cast during the raid stays unannounced.
now = 103
inRaid = false
Roster(1)
assert(not ns.IsSuspended())
Registered(WATCHED, true)
Registered(TRADE, true)
Fire("UNIT_AURA")
assert(#toasts == 1, "an older buff is not announced")
Fire("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
assert(#toasts == 1, "a trade from before the raid is forgotten")

now = 104
Buff(3)
Fire("UNIT_AURA")
assert(#toasts == 2)
now = 104.5
Roster(3) -- later roster changes don't restart it, which would hide this buff
now = 105
Buff(4)
auras[1].expirationTime = 104.2 + 3600
Fire("UNIT_AURA")
assert(#toasts == 3, "roster changes don't restart watching")
Trade()
assert(#toasts == 4 and toasts[4].buff == "Trade complete")

-- Leaving a raid in combat: watching starts when combat ends.
inRaid = true
Roster(1)
inCombat = true
Fire("PLAYER_REGEN_DISABLED")
inRaid = false
Roster(2)
Registered(WATCHED, false)
Registered(TRADE, true)
inCombat = false
Fire("PLAYER_REGEN_ENABLED")
Registered(WATCHED, true)

-- Logging in while in a raid.
inRaid = true
Fire("PLAYER_ENTERING_WORLD")
Registered(WATCHED, false)
Registered(TRADE, false)

local got = table.concat(seenEvents, ",")
local expected = table.concat({
    "info:RaidSuspended", "info:RaidResumed", "debug:TradeCompleted",
    "info:RaidSuspended", "info:RaidResumed", "info:RaidSuspended",
}, ",")
assert(got == expected, got)
return "BuffBackTest passed"
