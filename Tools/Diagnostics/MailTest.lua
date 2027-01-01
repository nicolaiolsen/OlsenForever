-- Run from AddOns with Lua 5.1. No game files, saved data or network calls.
-- The shared mailbox: a purchase waiting in the mail, a scan, taking it, a partly shown inbox.
-- Checks the diagnostics records, that mails without items are skipped, and that only items
-- waiting in the mail are counted.
local out = {}
local function say(s) out[#out + 1] = s end
local function check(cond, msg) if not cond then error("FAIL: " .. msg, 2) end say("ok  " .. msg) end

local t, frames, printed, ticks = 100, {}, {}, {}
function GetTimePreciseSec() return t end
function GetTime() return math.floor(t * 10) / 10 end
function GetServerTime() return 1767000000 end
function wipe(a) for k in pairs(a) do a[k] = nil end return a end
function tContains(a, x) for _, v in ipairs(a) do if v == x then return true end end end
function print(m) printed[#printed + 1] = m end
StaticPopupDialogs, CANCEL = {}, "Cancel"
function StaticPopup_Show() end
function StaticPopup_Hide() end
function CreateFrame()
    local f = { events = {} }
    function f:RegisterEvent(e) self.events[e] = true end
    function f:UnregisterEvent(e) self.events[e] = nil end
    function f:SetScript(_, h) self.handler = h end
    frames[#frames + 1] = f
    return f
end
local function fire(event, ...)
    for _, f in ipairs(frames) do if f.events[event] and f.handler then f.handler(f, event, ...) end end
end
C_Timer = { NewTicker = function(_, fn)
    local tk = { fn = fn }
    function tk:Cancel() self.cancelled = true end
    ticks[#ticks + 1] = tk
    return tk
end }
local function tick()
    for _, tk in ipairs(ticks) do if not tk.cancelled then tk.fn() end end
end

local addons = { "OlsenForever", "OlsenForeverConsumables", "OlsenForeverEnchants", "EllesmereUI", "Questie", "Bad Name" }
local loaded = { OlsenForever = true, OlsenForeverConsumables = true, EllesmereUI = true, Questie = true, ["Bad Name"] = true }
C_AddOns = {
    GetAddOnMetadata = function() return "1.14.0" end,
    GetNumAddOns = function() return #addons end,
    GetAddOnInfo = function(i) return addons[i] end,
    IsAddOnLoaded = function(n) return loaded[n] == true end,
}
Enum = { AddOnProfilerMetric = { SessionAverageTime = 0, RecentAverageTime = 1, EncounterAverageTime = 2,
    LastTime = 3, PeakTime = 4, CountTimeOver1Ms = 5, CountTimeOver5Ms = 6, CountTimeOver10Ms = 7,
    CountTimeOver50Ms = 8, CountTimeOver100Ms = 9, CountTimeOver500Ms = 10, CountTimeOver1000Ms = 11 } }

-- Mocked figures: recent average per addon, a peak, and slow-frame counts that grow.
local recent = { OlsenForever = 0.02, OlsenForeverConsumables = 0.5, EllesmereUI = 1.2, Questie = 0.3, ["Bad Name"] = 9 }
local peak = { OlsenForeverConsumables = 4 }
local slow = { OlsenForeverConsumables = 10 }
local topMode = "tables"
local function value(name, metric)
    if metric == 1 then return recent[name] or 0 end
    if metric == 4 then return peak[name] or 1 end
    if metric == 6 then return slow[name] or 0 end
    return 0
end
local enabled = true
C_AddOnProfiler = {
    IsEnabled = function() return enabled end,
    GetAddOnMetric = function(name, metric) return value(name, metric) end,
    GetOverallMetric = function(metric) return metric == 1 and 2.0 or 0 end,
    GetApplicationMetric = function(metric) return metric == 1 and 9.5 or 0 end,
    GetTopKAddOnsForMetric = function(metric, k)
        if topMode == "error" then error("bad args") end
        local list = {}
        for _, n in ipairs({ "EllesmereUI", "OlsenForeverConsumables", "Questie", "Bad Name" }) do
            list[#list + 1] = topMode == "names" and n or { addOnName = n, value = recent[n] }
        end
        return list
    end,
}

local function boot()
    frames, printed, ticks, OlsenForever = {}, {}, {}, nil
    local ns = {}
    for _, f in ipairs({ "Storage", "Core", "WoWProfiler", "Commands" }) do
        assert(loadfile("OlsenForever/Diagnostics/" .. f .. ".lua"))("OlsenForever", ns)
    end
    fire("PLAYER_LOGIN")
    fire("PLAYER_ENTERING_WORLD", false, true)
    OlsenForeverDB.devMode = true
    return OlsenForever.Diagnostics, ns
end
local function rowsOf(prefix)
    local s = OlsenForeverDiagnosticsDB.sessions[#OlsenForeverDiagnosticsDB.sessions]
    local run = s.runs[#s.runs]
    local found = {}
    for _, r in ipairs(run) do if r:find("^OF1|" .. prefix .. "|") then found[#found + 1] = r end end
    return found
end

OlsenForeverDB, OlsenForeverDiagnosticsDB = {}, nil
local D, ns = boot()
local function split(r) local f = {} for x in (r .. "|"):gmatch("([^|]*)|") do f[#f + 1] = x end return f end
OlsenForeverDB.devMode = true
OlsenForeverDB.logLevel, D.options.module = "trace", "Mail"
D.Configure()
D.Start()
local inbox, bag = { { item = 2589, amount = 20 }, false }, 0
local shown, total = 2, 2
function GetInboxNumItems() return shown, total end
function GetInboxHeaderInfo(i) return nil, nil, nil, nil, nil, 0, nil, inbox[i] and 1 or nil end
function GetInboxItem(i, slot) local m = inbox[i] if m and slot == 1 then return "x", m.item, nil, m.amount end end
C_Item = { GetItemCount = function() return bag end }
local mns = {}
assert(loadfile("OlsenForever/Mail.lua"))("OlsenForever", mns)
local counted = {}
C_Item.GetItemCount = function(id) counted[id] = (counted[id] or 0) + 1 return id == 2589 and bag or 0 end
OlsenForever.TrackItems({ [2589] = "Linen Cloth", [2592] = "Wool Cloth", [4306] = "Silk Cloth" })
OlsenForever.Mail.Add(2589, 40)        -- bought 40, only 20 arrived yet
mns.SetMailOpen(true)
mns.ScanMail()
bag = 20; mns.MailToBags()             -- took the 20
shown, total = 2, 4; mns.ScanMail()    -- a very full mailbox
mns.SetMailOpen(false)
D.Stop()
fire("PLAYER_LOGOUT")
local s = OlsenForeverDiagnosticsDB.sessions[#OlsenForeverDiagnosticsDB.sessions]
local seen = {}
for _, r in ipairs(s.events) do
    local f = split(r)
    if f[7] == "Mail" or f[7] == "MailWait" then seen[#seen + 1] = f[8] .. ":" .. (f[14] ~= "" and f[14] or "event") .. (f[13] ~= "" and "=" .. f[13] or "") end
end
local joined = table.concat(seen, ",")
check(joined == "PurchaseExpected:event=2589,Opened:event,Scan:Start,StillArriving:event=2589,Scan:Done,ToBags:Start,Taken:event=2589,ToBags:Done,Scan:Start,InboxPartial:event=2,Scan:Partial,Closed:event", "mail flow: " .. joined)
check(OlsenForever.Mail.Amount(2589) == 20, "counts unchanged by diagnostics: " .. OlsenForever.Mail.Amount(2589))
local c = {}
for _, r in ipairs(rowsOf("C")) do local f = split(r) c[f[6]] = tonumber(f[7]) end
check(c.MailsRead == 4 and c.MailsSkipped == 2 and c.AttachmentReads == 32, "mails without items are skipped: " .. tostring(c.MailsSkipped) .. " " .. tostring(c.AttachmentReads))
check(not counted[2592] and not counted[4306], "items not waiting in the mail are never counted")
return table.concat(out, "\n")
