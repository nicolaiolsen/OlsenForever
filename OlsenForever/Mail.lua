-- The items the modules buy, and how many of them wait in the mailbox. Shared, so that a
-- purchase is remembered whichever module made it.
local _, ns = ...

local ARRIVAL = 120 -- seconds a purchase may take to show up in the mailbox

local Mail = {}
OlsenForever.Mail = Mail

local names = {} -- item = name
ns.itemNames = names

local isOpen, bags = false, {}
local allShown = false -- the mailbox shows its first mails only when it is very full

-- Names the items a module buys: item = name. Call it while loading.
function OlsenForever.TrackItems(items)
    for item, name in pairs(items) do names[item] = name end
end

local function Saved()
    OlsenForeverCharDB = OlsenForeverCharDB or {}
    local db = OlsenForeverCharDB
    db.mail = db.mail or {} -- item = amount
    db.mailAt = db.mailAt or {} -- item = when it was last bought
    return db
end

local function Count(item)
    return C_Item.GetItemCount(item) or 0
end

function Mail.Amount(item)
    return Saved().mail[item] or 0
end

function Mail.Add(item, amount)
    local db = Saved()
    db.mail[item] = math.max(Mail.Amount(item) + amount, 0)
    db.mailAt[item] = GetServerTime()
end

-- Takes over what a module remembered itself before this was shared.
function Mail.Import(mail, mailAt)
    local db = Saved()
    for item, amount in pairs(mail) do
        if not db.mail[item] then
            db.mail[item], db.mailAt[item] = amount, mailAt and mailAt[item]
        end
    end
end

function Mail.IsOpen()
    return isOpen
end

-- Can the mailbox be trusted for this item, or could a purchase still be on its way?
local function IsSettled(item)
    return allShown and GetServerTime() - (Saved().mailAt[item] or 0) >= ARRIVAL
end

function ns.SetMailOpen(open)
    isOpen, allShown = open, false
    for item in pairs(names) do bags[item] = Count(item) end
end

function ns.ScanMail()
    if not isOpen then return end
    local shown, total = GetInboxNumItems()
    allShown = (total or shown) <= shown
    local found = {}
    for i = 1, shown do
        local _, _, _, _, _, toPay = GetInboxHeaderInfo(i)
        if (toPay or 0) == 0 then
            for slot = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
                local _, item, _, amount = GetInboxItem(i, slot)
                if item and names[item] then found[item] = (found[item] or 0) + (amount or 0) end
            end
        end
    end
    local mail = Saved().mail
    for item in pairs(names) do
        local amount = found[item] or 0
        if IsSettled(item) or amount > Mail.Amount(item) then mail[item] = amount end
    end
end

-- While the mailbox is open, what lands in the bags came out of it.
function ns.MailToBags()
    if not isOpen then return end
    local mail = Saved().mail
    for item in pairs(names) do
        local now = Count(item)
        local taken = now - (bags[item] or now)
        if taken > 0 and not IsSettled(item) then
            mail[item] = math.max(Mail.Amount(item) - taken, 0)
        end
        bags[item] = now
    end
end
