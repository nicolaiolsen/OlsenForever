-- What a piece of gear gives, and which pieces you have: worn, in your bags, in the mail or bought.
--
-- A piece is { key, item, name, base, kind, slot, level, stats, link }. Its key is the item number,
-- with ":<suffix>" after it for the greens that come in versions.
local _, ns = ...
local D = OlsenForever.Diagnostics

local WORN = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 15 } -- the character's own slot numbers
local SLOT_OF = { -- the slot numbers used here
    INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_CHEST = 5, INVTYPE_ROBE = 5, INVTYPE_WAIST = 6,
    INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_WRIST = 9, INVTYPE_HAND = 10, INVTYPE_FINGER = 11, INVTYPE_CLOAK = 16,
}
local ARMOR = { "C", "L", "M", "P" } -- the game's armor types
local SIZE = { [1] = "big", [5] = "big", [7] = "big", [3] = "middle", [6] = "middle", [8] = "middle", [10] = "middle" }
local STATS = {
    ITEM_MOD_STRENGTH_SHORT = "str", ITEM_MOD_AGILITY_SHORT = "agi", ITEM_MOD_STAMINA_SHORT = "sta",
    ITEM_MOD_INTELLECT_SHORT = "int", ITEM_MOD_SPIRIT_SHORT = "spi", ITEM_MOD_ATTACK_POWER_SHORT = "ap",
    ITEM_MOD_SPELL_POWER_SHORT = "sp", ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "sp", ITEM_MOD_SPELL_HEALING_DONE_SHORT = "heal",
    ITEM_MOD_MANA_REGENERATION_SHORT = "mp5", ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT = "ar", ITEM_MOD_FIRE_DAMAGE_DONE_SHORT = "fi",
    ITEM_MOD_FROST_DAMAGE_DONE_SHORT = "fr", ITEM_MOD_HOLY_DAMAGE_DONE_SHORT = "ho", ITEM_MOD_NATURE_DAMAGE_DONE_SHORT = "na",
    ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT = "sh",
}
local KEEP = 30 * 86400 -- seconds a purchase waits in the mail at most

---------------------------------------------------------------- Pieces

local function ReadStats(text)
    local stats = {}
    for word in text:gmatch("%S+") do
        local stat, amount = word:match("^(mp5)([%d.]+)$")
        if not stat then stat, amount = word:match("^(%a+)([%d.]+)$") end
        stats[stat] = tonumber(amount)
    end
    return stats
end

local function Slot(kind)
    return tonumber(kind:match("%d+"))
end

-- What a suffix gives on a green of this item level, nil if it is too low for it.
local function SuffixStats(suffix, slot, itemLevel)
    local found
    for level, stats in suffix[SIZE[slot] or "small"]:gmatch("(%d+):([^,]+)") do
        if tonumber(level) > itemLevel then break end
        found = stats
    end
    return found and ReadStats(found)
end

local bonuses -- [suffix] = the game's number for it, from Auctionator
local suffixes -- the other way round

local function LoadBonuses()
    bonuses, suffixes = {}, Auctionator.Utilities.SuffixBonusIDs
    for bonus, suffix in pairs(suffixes) do bonuses[suffix] = bonus end
end

local function Build(item, suffix)
    local base = ns.ITEMS[item] or ns.FREE[item]
    if base then
        local name, kind, level, stats, source = strsplit("|", base)
        return { key = tostring(item), item = item, name = name, base = name, kind = kind, slot = Slot(kind),
            level = tonumber(level), stats = ReadStats(stats), source = source, link = "item:" .. item }
    end
    local green, version = ns.GREENS[item], ns.SUFFIXES[suffix]
    if not green or not version then return end
    local name, kind, level, itemLevel = strsplit("|", green)
    local stats = SuffixStats(version, Slot(kind), tonumber(itemLevel))
    if not stats then return end
    if not bonuses then LoadBonuses() end
    if not bonuses[suffix] then return end
    return { key = item .. ":" .. suffix, item = item, name = name .. " " .. version[1], base = name, kind = kind,
        slot = Slot(kind), level = tonumber(level), stats = stats,
        link = "item:" .. item .. (":"):rep(12) .. "1:" .. bonuses[suffix] }
end

local pieces = {}

-- The piece with this item number and suffix, nil if the lists don't have it.
function ns.Piece(item, suffix)
    local key = suffix and item .. ":" .. suffix or item
    if pieces[key] == nil then pieces[key] = Build(item, suffix) or false end
    return pieces[key] or nil
end

local function PieceOfKey(key)
    local item, suffix = strsplit(":", key)
    return ns.Piece(tonumber(item), tonumber(suffix))
end

---------------------------------------------------------------- Links

local function SuffixOf(link)
    if not suffixes then LoadBonuses() end
    local fields = {}
    for field in (link:match("item:([%-%d:]+)") .. ":"):gmatch("([^:]*):") do tinsert(fields, field) end
    for i = 14, 13 + (tonumber(fields[13]) or 0) do
        local suffix = suffixes[tonumber(fields[i])]
        if suffix then return suffix end
    end
end

-- Tallies for diagnostics, counted once after each pass over your things.
local pieceReads, infoCalls, statsCalls = 0, 0, 0

local function CountReads()
    D.Count("Gear", "PieceReads", pieceReads)
    D.Count("Gear", "ItemInfoCalls", infoCalls)
    D.Count("Gear", "ItemStatsCalls", statsCalls)
    pieceReads, infoCalls, statsCalls = 0, 0, 0
end

-- A piece that is not in the lists, from what the game says about it. Nil until the game knows it.
local function ReadLink(link, item, slot, armor)
    infoCalls = infoCalls + 1
    local name, _, _, _, level = C_Item.GetItemInfo(link)
    if not name then return end
    local stats = {}
    statsCalls = statsCalls + 1
    for label, amount in pairs(C_Item.GetItemStats(link) or {}) do
        local stat = STATS[label]
        if stat then stats[stat] = math.max(stats[stat] or 0, amount) end -- some are named twice
    end
    return { key = tostring(item), item = item, name = name, kind = armor .. slot, slot = slot, level = level or 0,
        stats = stats, link = link }
end

local read = {} -- [link] = its piece, false for what is no armor

local function PieceOfLink(link)
    if read[link] ~= nil then return read[link] or nil end
    pieceReads, infoCalls = pieceReads + 1, infoCalls + 1
    local item, _, _, place, _, class, subclass = C_Item.GetItemInfoInstant(link)
    local slot = SLOT_OF[place]
    if not item then return end -- still loading, retry on the next scan
    if not slot or class ~= 4 then
        read[link] = false
        return
    end
    local piece = ns.Piece(item, ns.GREENS[item] and SuffixOf(link))
        or ReadLink(link, item, slot, slot == 16 and "K" or slot == 2 and "N" or slot == 11 and "R" or ARMOR[subclass] or "C")
    if piece then read[link] = piece end
    return piece
end

---------------------------------------------------------------- What you have

-- Everything you have, as { piece, where }. Forgets the purchases that have arrived.
function ns.Collect()
    local span = D.Begin("Gear", "Collect")
    local owned, count = {}, {}
    local function Add(link, where)
        local piece = link and PieceOfLink(link)
        if not piece then return end
        tinsert(owned, { piece = piece, where = where })
        count[piece.key] = (count[piece.key] or 0) + 1
    end
    for _, slot in ipairs(WORN) do Add(GetInventoryItemLink("player", slot)) end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do Add(C_Container.GetContainerItemLink(bag, slot), "bags") end
    end
    for key, bought in pairs(ns.char.bought) do
        if (count[key] or 0) > bought.had or GetServerTime() - bought.at > KEEP then ns.char.bought[key] = nil end
    end
    for _, link in ipairs(ns.char.mail) do Add(link, "mail") end
    for key in pairs(ns.char.bought) do
        local piece = PieceOfKey(key)
        if piece then tinsert(owned, { piece = piece, where = "mail" }) end
    end
    D.Count("Gear", "Collections")
    CountReads()
    D.Finish(span, "Done")
    return owned, count
end

-- Remembers a purchase until it shows up.
function ns.OnBought(_, key)
    if type(key) ~= "string" then return end -- an armor kit, which the mail count keeps
    local _, count = ns.Collect()
    ns.char.bought[key] = { had = count[key] or 0, at = GetServerTime(), confirmed = true }
    D.Event("info", "Gear", "PurchaseRemembered", nil, tonumber(key:match("^%d+")))
end

-- Partial scans can prove presence but never absence. Match copies by piece key
-- so a changed link or a repeated update cannot count the same ring twice.
local function KeepUnseen(found)
    local seen = {}
    for _, link in ipairs(found) do
        local key = PieceOfLink(link).key
        seen[key] = (seen[key] or 0) + 1
    end
    for _, link in ipairs(ns.char.mail) do
        local piece = PieceOfLink(link)
        if piece and (seen[piece.key] or 0) > 0 then
            seen[piece.key] = seen[piece.key] - 1
        else
            tinsert(found, link)
        end
    end
end

function ns.ScanMail()
    if not OlsenForever.Mail.IsOpen() then return end
    local span = D.Begin("Gear", "ScanMail")
    local shown, total = GetInboxNumItems()
    local complete = shown ~= nil and (total or shown) <= shown
    local found, attachments = {}, 0
    for i = 1, shown or 0 do
        local _, _, _, _, _, toPay, _, expected = GetInboxHeaderInfo(i)
        if toPay == nil then complete = false end
        local before = attachments
        for slot = 1, toPay == 0 and (ATTACHMENTS_MAX_RECEIVE or 16) or 0 do
            local link = GetInboxItemLink(i, slot)
            if link then attachments = attachments + 1 end
            if not link then
                local name, item = GetInboxItem(i, slot)
                if name or item then complete = false end
            end
            local piece = link and PieceOfLink(link)
            if piece then
                tinsert(found, link)
                ns.char.bought[piece.key] = nil
            elseif link and read[link] == nil then
                complete = false -- item data not cached yet
            end
        end
        if toPay == 0 and attachments - before < (tonumber(expected) or (expected and 1 or 0)) then
            complete = false
        end
    end
    -- Older versions also saved timed-out bids. Reconcile only after allowing for delivery.
    if complete then
        for key, bought in pairs(ns.char.bought) do
            if not bought.confirmed and GetServerTime() - bought.at >= 120 then ns.char.bought[key] = nil end
        end
    else
        KeepUnseen(found)
        D.Event("debug", "Gear", "MailIncomplete")
    end
    ns.char.mail = found
    D.Count("Gear", "MailAttachments", attachments)
    CountReads()
    D.Finish(span, complete and "Done" or "Partial")
end
