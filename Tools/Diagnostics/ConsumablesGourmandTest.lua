-- Run from AddOns with Lua 5.1. No game files, saved data or network calls.
-- The food estimate by the rank of the Gourmand perk, with the real planner.
local function noop() end
local events, counts = {}, {}
local now = 0
function GetTime() return now end

tinsert, tremove = table.insert, table.remove
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function UnitClass() return "Warrior", "WARRIOR" end
function UnitLevel() return 22 end
function UnitXP() return 0 end
function UnitXPMax() return 100 end
GetInventoryItemID = noop
C_SpellBook = { IsSpellKnown = function() return false end }
C_Item = {
    GetItemMaxStackSizeByID = function() return 20 end,
    GetItemCount = function() return 0 end,
}
OlsenForever = {
    Diagnostics = {
        Load = noop, Begin = noop, Finish = noop,
        Event = function(level, module, name, _, value)
            assert(level == "info" and module == "Consumables")
            tinsert(events, name .. ":" .. tostring(value))
        end,
        Count = function(_, name) counts[name] = (counts[name] or 0) + 1 end,
    },
    TrackItems = noop,
    Mail = { Amount = function() return 0 end },
    Auction = { ScanPrice = function() return 10 end },
}

local ns = { char = { lists = {}, picks = {}, hours = 3 } }
local function load(path) assert(loadfile(path .. ".lua"))("Test", ns) end
load("OlsenForeverConsumables/Items")
load("OlsenForeverConsumables/Plan")

-- How many of Longjaw Mud Snapper, the food at this level, and of the healing potion.
local function Need()
    local need = {}
    for _, row in ipairs((ns.Lists("coming", {})).items) do need[row.item] = row.need end
    return need[4592], need[1710]
end

local food, potions = Need()
assert(food == 3 and potions and #events == 0, "without the API the estimate stays")

-- The node is in the third tree.
local found, info, config, reads = false, nil, 7, 0
C_Traits = {
    GetTreeNodes = function(tree) if tree == 1189 and found then return { 1, 110313 } end return { 1 } end,
    GetConfigIDByTreeID = function(tree) assert(tree == 1189) return config end,
    GetNodeInfo = function(id, node)
        assert(id == 7 and node == 110313)
        reads = reads + 1
        return info
    end,
}
info = { maxRanks = 3, activeRank = 0 }
assert(Need() == 3 and reads == 0, "a node in no tree is not read")

found = true
assert(Need() == 3 and counts.GourmandTreeScans == 1, "wait before retrying a missing tree")
now = 5
wipe(counts)
for rank, amount in pairs({ [0] = 6, [1] = 5, [2] = 4, [3] = 3 }) do
    info = { maxRanks = 3, activeRank = rank }
    local need, other = Need()
    assert(need == amount and other == potions, "rank " .. rank)
    assert(events[#events] == "GourmandDetected:" .. rank)
    local recorded = #events
    Need()
    assert(#events == recorded, "an unchanged rank is recorded once")
end
assert(#events == 4 and counts.GourmandTreeScans == 1 and counts.GourmandTreeReuses == 7)

-- Anything unexpected keeps the estimate and records nothing.
for _, bad in ipairs({ { maxRanks = 1, activeRank = 0 }, { maxRanks = 3, activeRank = 4 },
    { maxRanks = 3, activeRank = 1.5 }, { maxRanks = 3 }, {} }) do
    info = bad
    assert(Need() == 3)
end
info = nil
assert(Need() == 3)
info, config = { maxRanks = 3, activeRank = 0 }, nil
assert(Need() == 3)
config = 7
C_Traits.GetNodeInfo = function() error("refused") end
assert(Need() == 3 and #events == 4)
return "Consumables Gourmand checks passed"
