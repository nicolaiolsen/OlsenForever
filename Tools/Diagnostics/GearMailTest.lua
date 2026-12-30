-- Run from AddOns with Lua 5.1. No game files or saved data are written.
local open, hidden, links, expected, cod, loading = false, 0, {}, 0, 0, false
local noop = function() end
OlsenForever = {
    Mail = { IsOpen = function() return open end },
    Diagnostics = { Begin = noop, Count = noop, Event = noop, Finish = noop },
}
tinsert = table.insert
function GetServerTime() return 500 end
function GetInboxNumItems()
    assert(open, "closed mailbox was read")
    return 1, 1 + hidden
end
function GetInboxHeaderInfo() return nil, nil, nil, nil, nil, cod, nil, expected end
function GetInboxItemLink(_, slot) return links[slot] end
GetInboxItem = noop
C_Item = { GetItemInfoInstant = function(link)
    if not loading then return tonumber(link:match("%d+")), nil, nil, "INVTYPE_FINGER", nil, 4 end
end }
local ns = { char = { mail = { "item:1" }, bought = { ["2"] = {}, old = { at = 0 } } }, GREENS = {} }
assert(loadfile("OlsenForeverGear/Owned.lua"))("OlsenForeverGear", ns)
function ns.Piece(id) return { key = tostring(id) } end
local function check(want)
    ns.ScanMail()
    local got = table.concat(ns.char.mail, ",")
    assert(got == want, "expected " .. want .. ", got " .. got)
end
check("item:1")
open, hidden, links, expected = true, 1, { "item:2" }, 1
check("item:2,item:1")
assert(ns.char.bought.old and not ns.char.bought["2"])
links = { "item:2:changed" }
check("item:2:changed,item:1")
links, expected = { "item:2", "item:2" }, 2
check("item:2,item:2,item:1")
check("item:2,item:2,item:1")
hidden, links, expected = 0, {}, 1
check("item:2,item:2,item:1")
links, loading = { "item:3" }, true
check("item:2,item:2,item:1")
loading = false
check("item:3")
assert(not ns.char.bought.old)
cod = nil
check("item:3")
cod = 100
check("")
return "Gear mail checks passed"
