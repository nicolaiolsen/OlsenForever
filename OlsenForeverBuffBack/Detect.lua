-- Notices when another player buffs you or trades with you, and remembers what you
-- already did for them.
-- Only works out of combat, and not at all in a raid.
local _, ns = ...
local Plain = ns.Plain
local D = OlsenForever.Diagnostics

local MIN_DURATION = 299 -- five minutes: skips heals over time, procs, auras and shouts
local FRESH_TIME = 5 -- a buff cast longer ago than this is old news
local REMEMBER_TIME = 120 -- how long buffing, thanking or dismissing someone counts
local TRADE_ICON = "Interface\\Icons\\INV_Misc_Coin_02"

local watchingSince
local seen = {} -- when each buff we already handled was cast, by aura instance

---------------------------------------------------------------- Who cast it

-- A name comes in two halves on this client: first name and surname.
local function JoinName(first, second)
    first, second = Plain(first), Plain(second)
    if not first or first == "" or first == UNKNOWNOBJECT then return nil end
    local name = first
    if second and second ~= "" then name = first .. " " .. second end
    if name:find("[%[%];|\n]") then return nil end -- would break the macro
    return name
end

function ns.UnitFullName(unit)
    return JoinName(UnitName(unit))
end

-- The caster's GUID and name, or nil if it isn't a player or the game won't say.
local function Caster(aura)
    local unit = Plain(aura.sourceUnit)
    if unit then
        return Plain(UnitGUID(unit)), ns.UnitFullName(unit)
    end
    -- A stranger without a nameplate has no unit, but the buff still knows its caster.
    if not (C_UnitAuras.GetAuraCasterGUID and UnitNameFromGUID) then return nil end
    D.Count("BuffBack", "CasterGUIDLookups")
    local ok, guid = pcall(C_UnitAuras.GetAuraCasterGUID, "player", aura.auraInstanceID)
    guid = ok and Plain(guid)
    if not guid then return nil end
    D.Count("BuffBack", "NameFromGUID")
    return guid, JoinName(UnitNameFromGUID(guid))
end

local function LevelOf(aura, guid)
    local unit = Plain(aura.sourceUnit)
    if not unit and UnitTokenFromGUID then
        D.Count("BuffBack", "UnitTokenLookups")
        unit = Plain(UnitTokenFromGUID(guid))
    end
    return unit and Plain(UnitLevel(unit)) or nil
end

---------------------------------------------------------------- Reading buffs

local function CheckAura(aura)
    local id, duration, expiry = Plain(aura.auraInstanceID), Plain(aura.duration), Plain(aura.expirationTime)
    if not id or not duration or not expiry or duration < MIN_DURATION then return end

    -- Both a new buff and a refresh have a new start time.
    local start = expiry - duration
    if start < watchingSince or GetTime() - start > FRESH_TIME then return end
    if seen[id] and start < seen[id] + 1 then return end

    local buff = Plain(aura.name)
    local resolve = D.Begin("BuffBack", "ResolveCaster")
    local guid, name = Caster(aura)
    D.Finish(resolve, "Done")
    if not guid or not name then D.Event("debug", "BuffBack", "CasterUnknown") end
    if not buff or not guid or not name then return end -- tried again at the next change
    seen[id] = start

    if not guid:find("^Player%-") or guid == UnitGUID("player") then return end
    if not ns.db.group and IsGUIDInGroup(guid) then
        D.Event("debug", "BuffBack", "SuppressedGroup")
        return
    end

    local _, class = GetPlayerInfoByGUID(guid)
    ns.ShowToast({
        guid = guid,
        name = name,
        class = Plain(class),
        level = LevelOf(aura, guid),
        buff = buff,
        icon = Plain(aura.icon),
    })
end

local function CheckBuffs()
    if InCombatLockdown() or not watchingSince then return end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then return end
    local scan = D.Begin("BuffBack", "AuraScan")
    local reads = 0
    for i = 1, 255 do
        reads = reads + 1
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if not ok or Plain(aura) == nil then break end
        CheckAura(aura)
    end
    D.Count("BuffBack", "AuraReads", reads)
    D.Finish(scan, "Done")
end

---------------------------------------------------------------- What you did for them

-- When you last did each thing for each player, by name. Each buff you gave counts too, under the
-- number of its first rank.
local memory = { buffed = {}, thanked = {}, dismissed = {} }
local sentTo = {} -- who each cast on its way is aimed at, by cast

function ns.Remember(name, what)
    if what == "thanked" then
        D.Event("debug", "BuffBack", "Thanked")
    elseif what == "dismissed" then
        D.Event("debug", "BuffBack", "Dismissed")
    end
    memory[what] = memory[what] or {}
    local times, now = memory[what], GetTime()
    for other, time in pairs(times) do
        if now - time >= REMEMBER_TIME then times[other] = nil end
    end
    times[name] = now
end

function ns.Forget(name, what)
    if memory[what] then memory[what][name] = nil end
end

-- You gave someone this buff.
function ns.RememberBuff(name, ranks)
    if ns.OneBuffEach() then
        for _, other in ipairs(ns.KnownBuffs()) do ns.Forget(name, other[1]) end
    end
    ns.Remember(name, ranks[1])
    ns.Remember(name, "buffed")
end

function ns.DidRecently(name, what)
    local time = memory[what] and memory[what][name]
    return time ~= nil and GetTime() - time < REMEMBER_TIME
end

-- The full name behind the one a cast reports, in case that is only a first name.
local function CastTarget(target)
    target = Plain(target)
    if not target or target == "" then return nil end
    target = target:gsub("%-", " ")
    for _, unit in ipairs({ "target", "mouseover" }) do
        if Plain(UnitName(unit)) == target then return ns.UnitFullName(unit) end
    end
    return target
end

local function OnCastSent(target, cast, spellID)
    cast, spellID = Plain(cast), Plain(spellID)
    if cast and spellID and ns.BuffOfSpell(spellID) then
        sentTo[cast] = CastTarget(target)
    end
end

local function OnCastSucceeded(cast, spellID)
    cast, spellID = Plain(cast), Plain(spellID)
    local ranks = spellID and ns.BuffOfSpell(spellID)
    if not ranks then return end
    -- A click on a toast knows its player for certain.
    local name = ns.OnCastSucceeded(ranks) or (cast and sentTo[cast])
    wipe(sentTo)
    if name then
        ns.RememberBuff(name, ranks)
        ns.RefreshToasts()
    end
end

---------------------------------------------------------------- Trades

local partner -- who the latest trade window was with

local function OnTradeOpened()
    local guid, name = Plain(UnitGUID("NPC")), ns.UnitFullName("NPC") -- the game's unit for them
    partner = nil
    if not guid or not name then return end
    local _, class = UnitClass("NPC")
    partner = {
        guid = guid,
        name = name,
        class = Plain(class),
        level = Plain(UnitLevel("NPC")),
        buff = "Trade complete",
        icon = TRADE_ICON,
    }
end

local function OnTradeCompleted()
    local info = partner
    partner = nil
    if not info or not ns.db.trades then return end
    D.Event("debug", "BuffBack", "TradeCompleted")
    if not ns.db.group and IsGUIDInGroup(info.guid) then
        D.Event("debug", "BuffBack", "SuppressedGroup")
        return
    end
    ns.Forget(info.name, "thanked") -- a trade is something new to thank for
    ns.Forget(info.name, "dismissed")
    ns.ShowToast(info)
end

---------------------------------------------------------------- Listening

local events = CreateFrame("Frame")
local TRADE_EVENTS = { "TRADE_SHOW", "UI_INFO_MESSAGE", "UI_ERROR_MESSAGE" } -- only listened to outside raids
local suspended = false -- in a raid, Buff Back is off altogether

function ns.IsSuspended()
    return suspended
end

-- Anything cast before this moment is ignored.
local function StartWatching()
    if suspended or InCombatLockdown() then return end
    watchingSince = GetTime()
    wipe(seen)
    events:RegisterUnitEvent("UNIT_AURA", "player")
    events:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
    events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
end

local function StopWatching()
    watchingSince = nil
    events:UnregisterEvent("UNIT_AURA")
    events:UnregisterEvent("UNIT_SPELLCAST_SENT")
    events:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    wipe(sentTo)
end

-- Only joining or leaving a raid does anything, however often the roster changes.
-- Returns true when the raid was just left.
local function CheckRaid()
    local inRaid = IsInRaid() and true or false
    if inRaid == suspended then return false end
    suspended = inRaid
    if inRaid then
        D.Event("info", "BuffBack", "RaidSuspended")
        StopWatching()
        for _, name in ipairs(TRADE_EVENTS) do events:UnregisterEvent(name) end
        partner = nil
        ns.HideToasts("Raid") -- none can be up in combat, when they couldn't be hidden
    else
        D.Event("info", "BuffBack", "RaidResumed")
        for _, name in ipairs(TRADE_EVENTS) do events:RegisterEvent(name) end
    end
    return not inRaid
end

events:SetScript("OnEvent", function(_, event, ...)
    if event == "UNIT_AURA" then
        CheckBuffs()
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local _, cast, spellID = ...
        OnCastSucceeded(cast, spellID)
    elseif event == "UNIT_SPELLCAST_SENT" then
        local _, target, cast, spellID = ...
        OnCastSent(target, cast, spellID)
    elseif event == "TRADE_SHOW" then
        OnTradeOpened()
    elseif event == "UI_INFO_MESSAGE" then
        local _, message = ...
        if Plain(message) == ERR_TRADE_COMPLETE then OnTradeCompleted() end
    elseif event == "UI_ERROR_MESSAGE" then
        local _, message = ...
        message = Plain(message)
        if message and message == SPELL_FAILED_AURA_BOUNCED then ns.OnCastRefused() end
    elseif event == "PLAYER_REGEN_DISABLED" then -- the last moment toasts can still be hidden
        StopWatching()
        ns.HideToasts("Combat")
    elseif event == "GROUP_ROSTER_UPDATE" then
        if CheckRaid() then StartWatching() end
    else -- entering the world, or combat ended
        if event == "PLAYER_ENTERING_WORLD" then CheckRaid() end
        StartWatching()
    end
end)

function ns.StartDetecting()
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("GROUP_ROSTER_UPDATE")
    for _, name in ipairs(TRADE_EVENTS) do events:RegisterEvent(name) end
end
