-- A button on the bag window that casts Comprehend Scroll on the next scroll you can read.
-- One scroll per click, nothing automatic. Scrolls are items whose tooltip says
-- "Requires Comprehension (n)". Those above your rank are left alone: the rank is compared
-- when the skill list shows it, and otherwise the game's red line is checked.
--
-- Opening the bags never scans. Shortly after a bag changes, open or closed, only that bag is
-- read again, and a scroll's tooltip is read once per item. A click first checks the one slot it
-- aims at, and reads everything again only if the scroll isn't there.
if OlsenForever.Diagnostics then OlsenForever.Diagnostics.Load(...) end -- startup timing begins here
local _, ns = ...
local D = OlsenForever.Diagnostics

local COMPREHEND = 1296017
local SKILL = "Comprehension"
local MODULE = "Mage"
local LAST = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 -- the carried bags, 0 to LAST

-- Known scrolls, from EllesmereUI's list. Others are found by name ("Scroll: ...", English
-- client) and then by their tooltip.
local KNOWN = {
    [211780] = true, [211784] = true, [211785] = true, [211786] = true, [211787] = true,
    [211853] = true, [211854] = true, [211855] = true, [213543] = true, [213544] = true,
    [213545] = true, [213546] = true, [213547] = true, [281015] = true, [281016] = true,
    [281017] = true, [281018] = true,
}

-- ITEM_MIN_SKILL ("Requires %s (%d)") as a pattern
local REQUIRES
do
    local f = (ITEM_MIN_SKILL or "Requires %s (%d)"):gsub("%%%d%$", "%%")
    f = f:gsub("[%(%)%.%-%+%[%]%^%$%*%?]", "%%%0")
    f = f:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
    REQUIRES = "^" .. f .. "$"
end

local function Secret(v) return issecretvalue and issecretvalue(v) end

local function IsRed(c)
    return c and c.r and c.r > 0.9 and c.g < 0.2 and c.b < 0.2
end

local function Known()
    if C_SpellBook and C_SpellBook.IsSpellKnown then return C_SpellBook.IsSpellKnown(COMPREHEND) end
    return IsPlayerSpell and IsPlayerSpell(COMPREHEND)
end

-- Your Comprehension rank, or nil if the skill list doesn't show it.
local function Rank()
    if not (GetNumSkillLines and GetSkillLineInfo) then return end
    for i = 1, GetNumSkillLines() do
        local name, header, _, rank = GetSkillLineInfo(i)
        if not header and name == SKILL then return rank end
    end
end

---------------------------------------------------------------- What each item is, once

-- need[id]: the Comprehension rank a scroll asks for, true if its number couldn't be read,
-- false for anything that isn't a scroll. red[id]: its line was red when read.
local need, red = {}, {}
local pending = {} -- item ID: the bags to read again once its data arrives
local rank = nil

local function Readable(id)
    local n = need[id]
    if rank and type(n) == "number" then return rank >= n end
    return not red[id]
end

-- True for a scroll, false for anything else, nil while its data is loading.
local function Classify(bag, slot, id)
    if need[id] ~= nil then
        D.Count(MODULE, "NeedCacheHits")
        return need[id] ~= false
    end
    local loading = C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(id)
    local lines
    if not loading then
        D.Count(MODULE, "TooltipReads")
        local tip = C_TooltipInfo.GetBagItem(bag, slot)
        lines = tip and tip.lines
        loading = not (lines and lines[1]) or lines[1].leftText == RETRIEVING_ITEM_INFO
    end
    if loading then
        pending[id] = pending[id] or {}
        pending[id][bag] = true
        D.Count(MODULE, "ItemLoadRequests")
        if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
        return nil
    end
    for _, line in ipairs(lines) do
        local text = line.leftText
        local skill, n
        if type(text) == "string" and not Secret(text) then skill, n = text:match(REQUIRES) end
        if skill == SKILL then
            need[id] = tonumber(n) or true
            red[id] = IsRed(line.leftColor) and true or nil
            return true
        end
    end
    need[id] = false -- a fully loaded tooltip without the line
    return false
end

---------------------------------------------------------------- The bags, one at a time

-- bags[bag] = { size, list = { { slot, id, count, locked }, ... } }: the scrolls, in slot order.
local bags, dirty = {}, {}
local snapshot = { total = 0 } -- { first = { bag, slot, id }, total }
local allDirty = true -- at login, and whenever a bag is swapped

local function ReadBag(bag)
    local size = C_Container.GetContainerNumSlots(bag) or 0
    local list = {}
    for slot = 1, size do
        local info = C_Container.GetContainerItemInfo(bag, slot)
        local id = info and info.itemID
        if id and not Secret(id) then
            local name = info.itemName
            -- Quick check first: a known scroll, one seen before, a scroll's name, or a name loading.
            if KNOWN[id] or need[id] or not name or Secret(name) or name:find("^Scroll: ") then
                if Classify(bag, slot, id) then
                    local count, locked = info.stackCount, info.isLocked
                    list[#list + 1] = {
                        slot = slot, id = id,
                        count = (not Secret(count) and count) or 1,
                        locked = Secret(locked) or locked and true or false,
                    }
                end
            end
        end
    end
    bags[bag] = { size = size, list = list }
    return size
end

-- Also counts the scrolls above your rank, and the highest rank they ask for, for the tooltip.
local function Summarize()
    local first, total, high, highest = nil, 0, 0, nil
    for bag = 0, LAST do
        local record = bags[bag]
        for _, s in ipairs(record and record.list or {}) do
            if Readable(s.id) then
                total = total + s.count
                if not first and not s.locked then first = { bag, s.slot, s.id } end
            else
                high = high + s.count
                local n = need[s.id]
                if type(n) == "number" and (not highest or n > highest) then highest = n end
            end
        end
    end
    snapshot = { first = first, total = total, high = high, highest = highest }
end

local button
local retries = 0

-- Reads the bags marked changed, and every bag after a swap or at login.
local function Process(why)
    local step = D.Begin(MODULE, "Scan")
    local read, kept, seen = 0, 0, 0
    for bag = 0, LAST do
        local size = C_Container.GetContainerNumSlots(bag) or 0
        local record = bags[bag]
        if allDirty or dirty[bag] or not record or record.size ~= size then
            seen = seen + ReadBag(bag)
            read = read + 1
        else
            seen = seen + size
            kept = kept + 1
        end
    end
    dirty = {}
    -- At login the bags can look empty before they load. Look again shortly.
    allDirty = seen == 0
    if allDirty and retries < 5 then
        retries = retries + 1
        C_Timer.After(1, function() Process("Retry") end)
    end
    D.Count(MODULE, "BagsRescanned", read)
    D.Count(MODULE, "BagsReused", kept)
    if why == "Fallback" then D.Count(MODULE, "FallbackScans") end
    Summarize()
    D.Finish(step, "Done")
    if button then button:Refresh() end
end

---------------------------------------------------------------- The button

-- One call: is the scroll still where the button aims?
local function TargetHolds()
    local t = snapshot.first
    if not t then return false end
    D.Count(MODULE, "TargetChecks")
    local info = C_Container.GetContainerItemInfo(t[1], t[2])
    local id, locked = info and info.itemID, info and info.isLocked
    if id and not Secret(id) and not Secret(locked) and id == t[3] and not locked then
        D.Count(MODULE, "TargetHits")
        return true
    end
    D.Count(MODULE, "TargetMisses")
    return false
end

local function Update(b, reason)
    if not Known() then
        if reason == "click" then D.Event("debug", MODULE, "SpellUnknown") end
        b:SetShown(false)
        b:SetAttributes(nil)
        b.target = nil
        return
    end
    -- A click on a scroll that moved without telling us: read everything again, once.
    if reason == "click" and snapshot.first and not TargetHolds() then
        allDirty = true
        Process("Fallback")
    end
    local found = snapshot
    b:SetShown(true) -- always there once the spell is known; grey with nothing to read
    b:SetCount(found.total)
    b:SetIcon(C_Spell.GetSpellTexture(COMPREHEND))
    b:SetEnabled(found.first ~= nil)
    if found.first then
        b:SetAttributes({
            type = "spell", spell = COMPREHEND,
            ["target-bag"] = found.first[1], ["target-slot"] = found.first[2],
        })
        if reason == "click" then
            D.Event("info", MODULE, "CastPressed", nil, found.first[3])
            ns.pressed = found.first[3] -- for the cast result below
        end
    else
        b:SetAttributes(nil)
        if reason == "click" then D.Event("debug", MODULE, "NoScroll") end
    end
    b.target = found.first
end

local function Tooltip(tip, b)
    tip:AddLine(C_Spell.GetSpellName(COMPREHEND) or "Comprehend Scroll", 1, 1, 1)
    if b.target then
        tip:AddLine("Click: decipher the next scroll you can read", 0.7, 0.7, 0.7)
        local link = C_Container.GetContainerItemLink(b.target[1], b.target[2])
        if link then tip:AddLine(link) end
    elseif snapshot.total > 0 then
        tip:AddLine("Your scrolls are in use; wait a moment", 0.7, 0.7, 0.7) -- locked, e.g. mid-cast
    else
        tip:AddLine("No scrolls you can read", 0.7, 0.7, 0.7)
    end
    local high = snapshot.high or 0
    if high > 0 then
        local text = high == 1 and "1 scroll needs a higher Comprehension rank"
            or high .. " scrolls need a higher Comprehension rank"
        if snapshot.highest then
            text = text .. " (up to " .. snapshot.highest .. (rank and ", you have " .. rank or "") .. ")"
        end
        tip:AddLine(text, 1, 0.5, 0.25)
    end
end

-- The result of a Comprehend Scroll cast, with the item ID of the scroll last pressed.
local RESULTS = {
    UNIT_SPELLCAST_SUCCEEDED = "CastSucceeded",
    UNIT_SPELLCAST_FAILED = "CastFailed",
    UNIT_SPELLCAST_FAILED_QUIET = "CastFailed",
    UNIT_SPELLCAST_INTERRUPTED = "CastInterrupted",
}
local casts = CreateFrame("Frame")
for event in pairs(RESULTS) do pcall(casts.RegisterUnitEvent, casts, event, "player") end -- one may not exist here
casts:SetScript("OnEvent", function(_, event, _, _, spell)
    if Secret(spell) or spell ~= COMPREHEND then return end
    D.Event("info", MODULE, RESULTS[event], nil, ns.pressed)
    if event ~= "UNIT_SPELLCAST_FAILED_QUIET" then ns.pressed = nil end
end)

---------------------------------------------------------------- Events

-- A lock changes no contents: update that one scroll's record, no reading.
local function Lock(bag, slot)
    local record = type(bag) == "number" and bags[bag]
    if not (record and slot) then return end
    for _, s in ipairs(record.list) do
        if s.slot == slot then
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local locked = info and info.isLocked
            s.locked = Secret(locked) or locked and true or false
            Summarize()
            if button then button:Refresh() end
            return
        end
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, a, b)
    if event == "PLAYER_LOGIN" then
        local started = D.Startup(MODULE)
        if select(2, UnitClass("player")) == "MAGE" then
            rank = Rank()
            button = OlsenForever.BagButtons.Register({
                id = "MageComprehend", module = MODULE, group = 1, order = 10, secure = true,
                update = Update, tooltip = Tooltip,
            })
            for _, name in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE", "BAG_UPDATE_DELAYED",
                "BAG_CONTAINER_UPDATE", "ITEM_LOCK_CHANGED", "SPELLS_CHANGED", "SKILL_LINES_CHANGED",
                "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT" }) do
                pcall(self.RegisterEvent, self, name)
            end
        end
        D.Ready(MODULE, started)
    elseif event == "BAG_UPDATE" then
        -- Only the carried bags; not the bank, keyring or others.
        if type(a) == "number" and not Secret(a) and a >= 0 and a <= LAST then dirty[a] = true end
    elseif event == "BAG_UPDATE_DELAYED" then
        if allDirty or next(dirty) then Process("Bags") end
    elseif event == "PLAYER_ENTERING_WORLD" or event == "BAG_CONTAINER_UPDATE" then
        -- At login or a reload; a loading screen alone changes no bags.
        if event == "PLAYER_ENTERING_WORLD" and not (a or b) then return end
        allDirty = true
        retries = 0
        Process("All")
    elseif event == "ITEM_LOCK_CHANGED" then
        Lock(a, b)
    elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
        local waits = type(a) == "number" and pending[a]
        if waits then
            pending[a] = nil
            for bag in pairs(waits) do dirty[bag] = true end
            Process("Loaded")
        end
    elseif event == "SKILL_LINES_CHANGED" then
        local now = Rank()
        if now == rank then return end
        rank = now
        if not rank then
            -- Only the red line tells now, and it may have changed: read the scrolls again.
            for id, n in pairs(need) do if n then need[id], red[id] = nil, nil end end
            allDirty = true
            Process("Rank")
        else
            Summarize() -- the rank decides, no reading
            button:Refresh()
        end
    elseif event == "SPELLS_CHANGED" then
        button:Refresh()
    end
end)
