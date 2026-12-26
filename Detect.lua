-- Notices when another player buffs you. Only listens out of combat.
local _, ns = ...
local Plain = ns.Plain

local MIN_DURATION = 299 -- five minutes: skips heals over time, procs, auras and shouts
local FRESH_TIME = 5 -- a buff cast longer ago than this is old news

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
    local ok, guid = pcall(C_UnitAuras.GetAuraCasterGUID, "player", aura.auraInstanceID)
    guid = ok and Plain(guid)
    if not guid then return nil end
    return guid, JoinName(UnitNameFromGUID(guid))
end

local function LevelOf(aura, guid)
    local unit = Plain(aura.sourceUnit)
    if not unit and UnitTokenFromGUID then unit = Plain(UnitTokenFromGUID(guid)) end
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
    local guid, name = Caster(aura)
    if not buff or not guid or not name then return end -- tried again at the next change
    seen[id] = start

    if not guid:find("^Player%-") or guid == UnitGUID("player") then return end
    if not ns.db.group and IsGUIDInGroup(guid) then return end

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
    for i = 1, 255 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if not ok or Plain(aura) == nil then return end
        CheckAura(aura)
    end
end

---------------------------------------------------------------- Listening

local events = CreateFrame("Frame")

-- Anything cast before this moment is ignored.
local function StartWatching()
    if InCombatLockdown() then return end
    watchingSince = GetTime()
    wipe(seen)
    events:RegisterUnitEvent("UNIT_AURA", "player")
    events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
end

local function StopWatching()
    watchingSince = nil
    events:UnregisterEvent("UNIT_AURA")
    events:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
end

events:SetScript("OnEvent", function(_, event, _, _, spellID)
    if event == "UNIT_AURA" then
        CheckBuffs()
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        spellID = Plain(spellID)
        if spellID then ns.OnCastSucceeded(C_Spell.GetSpellName(spellID)) end
    elseif event == "PLAYER_REGEN_DISABLED" then -- the last moment toasts can still be hidden
        StopWatching()
        ns.HideToasts()
        ns.StopMoving()
    else
        StartWatching()
    end
end)

function ns.StartDetecting()
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
end
