-- The items the modules buy, and how many of them wait in the mailbox. Shared, so that a
-- purchase is remembered whichever module made it.
local _, ns = ...
local D = OlsenForever.Diagnostics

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
    D.Count("Mail", "ItemCounts")
    return C_Item.GetItemCount(item) or 0
end

function Mail.Amount(item)
    return Saved().mail[item] or 0
end

function Mail.Add(item, amount)
    local db = Saved()
    db.mail[item] = math.max(Mail.Amount(item) + amount, 0)
    db.mailAt[item] = GetServerTime()
    D.Event("debug", "Mail", "PurchaseExpected", nil, item)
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
-- `now` is the server time, read once by the caller.
local function IsSettled(item, mailAt, now)
    return allShown and now - (mailAt[item] or 0) >= ARRIVAL
end

-- Only items remembered in the mail can be taken out of it, so only they are counted.
local function Watch(item)
    if bags[item] == nil then bags[item] = Count(item) end
end

function ns.SetMailOpen(open)
    if open ~= isOpen then D.Event("info", "Mail", open and "Opened" or "Closed") end
    isOpen, allShown = open, false
    wipe(bags)
    if not open then return end -- nothing is counted until the mailbox opens again
    for item, amount in pairs(Saved().mail) do
        if amount > 0 and names[item] then Watch(item) end
    end
end

function ns.ScanMail()
    if not isOpen then return end
    if not next(names) then return end -- no module tracks anything
    local span = D.Begin("Mail", "Scan")
    local shown, total = GetInboxNumItems()
    allShown = (total or shown) <= shown
    D.Count("Mail", "MailsRead", shown)
    -- A very full mailbox hides its first mails, so counts stay as remembered.
    if not allShown then D.Event("debug", "Mail", "InboxPartial", span, (total or shown) - shown) end
    local found = {}
    for i = 1, shown do
        local _, _, _, _, _, toPay, _, attached = GetInboxHeaderInfo(i)
        -- The eighth value is how many items the mail holds (a true counts as some, as in Gear);
        -- mails without any are skipped.
        if (toPay or 0) == 0 and (tonumber(attached) or (attached and 1 or 0)) > 0 then
            for slot = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
                local _, item, _, amount = GetInboxItem(i, slot)
                D.Count("Mail", "AttachmentReads")
                if item and names[item] then found[item] = (found[item] or 0) + (amount or 0) end
            end
        else
            D.Count("Mail", "MailsSkipped")
        end
    end
    -- Only items found now or remembered from before can change.
    local db = Saved()
    local mail, mailAt, now = db.mail, db.mailAt, GetServerTime()
    local check = {}
    for item in pairs(found) do check[item] = true end
    for item, amount in pairs(mail) do
        if amount > 0 and names[item] then check[item] = true end
    end
    for item in pairs(check) do
        local amount, had = found[item] or 0, mail[item] or 0
        if IsSettled(item, mailAt, now) or amount > had then
            mail[item] = amount
        elseif amount < had then
            -- Fewer than remembered, but a purchase may still be on its way.
            D.Event("debug", "Mail", "StillArriving", span, item)
        end
        if (mail[item] or 0) > 0 then Watch(item) end
    end
    D.Finish(span, allShown and "Done" or "Partial")
end

-- While the mailbox is open, what lands in the bags came out of it.
function ns.MailToBags()
    if not isOpen or not next(bags) then return end
    local span = D.Begin("Mail", "ToBags")
    local db = Saved()
    local mail, mailAt, now = db.mail, db.mailAt, GetServerTime()
    for item, before in pairs(bags) do
        local count = Count(item)
        local taken = count - before
        if taken > 0 and not IsSettled(item, mailAt, now) then
            mail[item] = math.max((mail[item] or 0) - taken, 0)
            D.Event("info", "Mail", "Taken", span, item)
        end
        bags[item] = count
    end
    D.Finish(span)
end
