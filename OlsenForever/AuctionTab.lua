-- One "Olsen Forever" tab in the auction house for all modules, so the row of tabs doesn't fill
-- up. The modules' pages are chosen with buttons in the empty strip under the window's title.
local _, ns = ...
local D = OlsenForever.Diagnostics

local WIDTH, HEIGHT, GAP = 150, 30, 8 -- of the page buttons

local pages = {} -- { name, build, button, frame } in the order they were added
local host

local function Select(page)
    OlsenForeverDB.auctionPage = page.name
    for _, other in ipairs(pages) do
        if other ~= page and other.frame then other.frame:Hide() end
        ns.SetLit(other.button, other == page)
    end
    if not page.frame then
        page.frame = CreateFrame("Frame", nil, host)
        page.frame:Hide() -- so that its OnShow runs below
        page.frame:SetAllPoints()
        page.build(page.frame)
    end
    page.frame:Show()
end

-- Auctionator calls this once, when it makes the tab.
function OlsenForever_OnAuctionTabLoad(frame)
    host = frame
    ns.UseAccent()
    local last = pages[1]
    for i, page in ipairs(pages) do
        page.button = ns.CreateButton(host, WIDTH, page.name, function() Select(page) end)
        page.button:SetHeight(HEIGHT)
        page.button:SetPoint("BOTTOMLEFT", host, "TOPLEFT", 16 + (i - 1) * (WIDTH + GAP), 12)
        if page.name == OlsenForeverDB.auctionPage then last = page end
    end
    Select(last)
end

-- Adds a page to the tab. build(frame) fills it the first time it is opened; the frame's OnShow
-- and OnHide run as the page comes and goes. Call it while loading. Needs Auctionator.
function OlsenForever.AddAuctionPage(name, build)
    if #pages == 0 then
        if not (Auctionator and Auctionator.Tabs and Auctionator.Tabs.Register) then
            D.Event("debug", "Auction", "AuctionatorTabsMissing")
            return
        end
        Auctionator.Tabs.Register({
            name = "OlsenForever",
            textLabel = "Olsen Forever",
            tabTemplate = "OlsenForeverAuctionTabTemplate",
            tabHeader = "Olsen Forever",
            tabFrameName = "OlsenForeverAuctionFrame",
            tabOrder = 5, -- after Auctionator's own
        })
    end
    tinsert(pages, { name = name, build = build })
end
