-- A small Dev mode window with the recording controls. It stays where it was dragged,
-- comes back after a reload and folds to its title bar. Not instrumented itself.
local _, ns = ...
local D = OlsenForever.Diagnostics

local PAD, HEADER = 10, 30
local WINDOW = { 8 / 255, 8 / 255, 10 / 255, 0.95 }
local window, page, status, bar, fold, ticker

local function Settings()
    D.options.panel = D.options.panel or {}
    return D.options.panel
end

local function Count(n)
    return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
end

-- History fill colours: green with room to spare, yellow from 60%, dark orange-red from 80%.
local GREEN, YELLOW, RED = { 0.30, 0.72, 0.36 }, { 0.92, 0.78, 0.22 }, { 0.80, 0.30, 0.14 }
local AMBER = "|cffffcc55"

-- The table above the bar: a label and a value on each line.
local ROWS, LINE = 5, 16
local function Fill(lines)
    for i, cells in ipairs(status.rows) do
        local line = lines[i]
        cells[1]:SetText(line and line[1] or "")
        cells[2]:SetText(line and line[2] or "")
    end
end

-- This session, profiling, then saved runs and sessions against their limits.
-- Amber when the next reload would drop the oldest run or session.
local function Status()
    if D.failed then return { { "Diagnostics", "Stopped after a recorder error" } } end
    local s = D.Summary()
    if not s then return { { "Diagnostics", "Unavailable" } } end
    local events = Count(s.size)
    if s.dropped > 0 then events = events .. (" (%s overwritten)"):format(Count(s.dropped)) end
    local runs = ("%d of %d"):format(math.min(s.runs, s.maxRuns), s.maxRuns)
    local sessions = ("%d of %d"):format(s.sessions, s.maxSessions)
    if s.lostRuns > 0 then runs = AMBER .. runs .. "|r" end
    if s.lostSessions > 0 then sessions = AMBER .. sessions .. "|r" end
    return {
        { "This session", tostring(s.session) },
        { "Events this session", events },
        { "Profiling", s.profiled and ("%d:%02d"):format(math.floor(s.profiled / 60), math.floor(s.profiled % 60)) or "Off" },
        { "Profiling runs", runs },
        { "Recorded sessions", sessions },
    }, s
end

-- Draw diagonal lines across the grey segment. Each runs a few pixels past the bar and is
-- cut by the clipping frame, so the pattern seems to continue outside the box. Reuse them
-- as it grows.
local HEIGHT, OVERHANG = 21, 4
local function Stripes(width)
    if bar.lossWidth == width then return end
    bar.lossWidth = width
    bar.loss:SetShown(width > 0)
    bar.clip:SetShown(width > 0)
    if width > 0 then
        bar.loss:SetWidth(width)
        bar.clip:SetWidth(width)
    end
    local count = 0
    if width > 0 and bar.lines.CreateLine then
        for x = -HEIGHT - OVERHANG - 2, width + OVERHANG, 7 do
            count = count + 1
            local line = bar.stripes[count]
            if not line then
                line = bar.lines:CreateLine(nil, "ARTWORK")
                line:SetThickness(2)
                line:SetColorTexture(0.76, 0.77, 0.80, 0.85)
                bar.stripes[count] = line
            end
            line:SetStartPoint("BOTTOMLEFT", bar.lines, x - OVERHANG, -OVERHANG)
            line:SetEndPoint("BOTTOMLEFT", bar.lines, x + HEIGHT + OVERHANG, HEIGHT + OVERHANG)
            line:Show()
        end
    end
    for i = count + 1, #bar.stripes do bar.stripes[i]:Hide() end
end

local function Update()
    local lines, s = Status()
    Fill(lines)
    bar:SetShown(s ~= nil)
    if not s then return end
    local share = s.retained / s.maxEvents
    local color = share >= 0.8 and RED or share >= 0.6 and YELLOW or GREEN
    -- Show losses first. If the combined history exceeds capacity, overlay
    -- the oldest fill, leaving a visible sliver for each retained segment.
    local width = ns.PAGE_WIDTH
    local scale = width / s.maxEvents
    local old = s.retained - s.incoming
    local pixel = math.max(1, ns.Pixel())
    local minOld = old > 0 and pixel or 0
    local minNew = s.incoming > 0 and pixel or 0
    local loss = s.lost > 0 and math.min(width - minOld - minNew, math.max(4 * pixel, s.lost * scale)) or 0
    local incomingWidth = math.min(width - loss - minOld, math.max(minNew, s.incoming * scale))
    local oldWidth = math.min(width - loss - incomingWidth, math.max(minOld, old * scale))
    Stripes(loss)
    bar.saved:SetShown(old > 0)
    if old > 0 then
        bar.saved:SetPoint("TOPLEFT", loss, 0)
        bar.saved:SetWidth(oldWidth)
        bar.saved:SetColorTexture(color[1], color[2], color[3], 0.52)
    end
    bar.current:SetShown(s.incoming > 0)
    if s.incoming > 0 then
        bar.current:SetPoint("TOPLEFT", loss + oldWidth, 0)
        bar.current:SetWidth(incomingWidth)
        bar.current:SetColorTexture(color[1], color[2], color[3], 1)
    end
    local lost = s.lost > 0 and AMBER .. "   " .. Count(s.lost) .. " drop|r" or ""
    bar.text:SetText(("After reload  %s / %s  (%d%%)%s"):format(Count(s.retained),
        Count(s.maxEvents), math.floor(s.retained * 100 / s.maxEvents), lost))
end

local function Paint()
    if not window then return end
    local folded = Settings().folded == true
    page:SetShown(not folded)
    status:SetShown(not folded)
    bar:SetShown(not folded)
    fold.label:SetText(folded and "+" or "-")
    window:SetHeight(folded and HEADER or HEADER + page.height + ROWS * LINE + 50)
    if not folded then Update() end
end

ns.RefreshDiagnosticsPanel = Paint

local function Place()
    local at = Settings()
    window:ClearAllPoints()
    if at.point then
        window:SetPoint(at.point, UIParent, at.relative or at.point, at.x or 0, at.y or 0)
    else
        window:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -200)
    end
end

local function Create()
    ns.UseAccent()
    window = CreateFrame("Frame", "OlsenForeverDiagnosticsPanel", UIParent)
    window:Hide()
    window:SetWidth(ns.PAGE_WIDTH + PAD * 2)
    window:SetFrameStrata("HIGH")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint()
        local at = Settings()
        at.point, at.relative, at.x, at.y = point, relative, x, y
    end)
    ns.Box(window, WINDOW)

    local title = ns.Text(window, 13, ns.ACCENT)
    title:SetPoint("TOPLEFT", PAD, -9)
    title:SetText("Olsen Forever diagnostics")

    fold = ns.CreateButton(window, 24, "-", function()
        local at = Settings()
        at.folded = not at.folded or nil
        Paint()
    end)
    fold:SetPoint("TOPRIGHT", -4, -3)

    page = ns.CreatePage(window)
    page:SetPoint("TOPLEFT", PAD, -HEADER)
    ns.AddDiagnosticControls(page)
    page:AddButtons({ "Save & reload", function() ReloadUI() end }, { "Clear history", ns.ClearDiagnostics })
    page:SetSize(ns.PAGE_WIDTH, page.height)

    status = CreateFrame("Frame", nil, window)
    status:SetPoint("BOTTOMLEFT", PAD, 36)
    status:SetPoint("BOTTOMRIGHT", -PAD, 36)
    status:SetHeight(ROWS * LINE)
    status.rows = {}
    for i = 1, ROWS do
        local label = ns.Text(status, 11, ns.SOFT)
        label:SetPoint("TOPLEFT", 0, -(i - 1) * LINE)
        label:SetJustifyH("LEFT")
        local value = ns.Text(status, 11, ns.TEXT)
        value:SetPoint("TOPRIGHT", 0, -(i - 1) * LINE)
        value:SetJustifyH("RIGHT")
        status.rows[i] = { label, value }
    end

    bar = CreateFrame("Frame", nil, window)
    bar:SetPoint("BOTTOMLEFT", PAD, 6)
    bar:SetSize(ns.PAGE_WIDTH, HEIGHT)
    bar.stripes = {}
    local back = bar:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(19 / 255, 19 / 255, 21 / 255, 1)
    bar.loss = bar:CreateTexture(nil, "ARTWORK")
    bar.loss:SetPoint("TOPLEFT")
    bar.loss:SetHeight(HEIGHT)
    bar.loss:SetColorTexture(0.32, 0.33, 0.36, 1)
    bar.saved = bar:CreateTexture(nil, "ARTWORK")
    bar.saved:SetHeight(HEIGHT)
    bar.current = bar:CreateTexture(nil, "ARTWORK")
    bar.current:SetHeight(HEIGHT)
    -- The stripes sit in a frame the size of the grey segment that clips what it draws.
    bar.clip = CreateFrame("Frame", nil, bar)
    bar.clip:SetPoint("TOPLEFT")
    bar.clip:SetHeight(HEIGHT)
    bar.clip:SetClipsChildren(true)
    bar.clip:Hide()
    bar.lines = CreateFrame("Frame", nil, bar.clip)
    bar.lines:SetPoint("TOPLEFT", bar)
    bar.lines:SetSize(ns.PAGE_WIDTH, HEIGHT)
    -- The label stays above the stripes.
    local label = CreateFrame("Frame", nil, bar)
    label:SetAllPoints()
    label:SetFrameLevel(bar.lines:GetFrameLevel() + 1)
    bar.text = ns.Text(label, 11, ns.TEXT)
    bar.text:SetPoint("CENTER")
    bar.text:SetShadowColor(0, 0, 0, 1)
    bar.text:SetShadowOffset(1, -1)

    -- The counts and profiling clock, once a second while it is open.
    window:SetScript("OnShow", function()
        if not ticker then ticker = C_Timer.NewTicker(1, function() if status:IsVisible() then Update() end end) end
    end)
    window:SetScript("OnHide", function()
        if ticker then ticker:Cancel() ticker = nil end
    end)
    Place()
end

-- Shown whenever Dev mode is on, hidden as soon as it is off.
function ns.ShowDiagnosticsPanel()
    local wanted = OlsenForeverDB and OlsenForeverDB.devMode == true and D.options ~= nil
    if wanted and not window then Create() end
    if not window then return end
    window:SetShown(wanted)
    if wanted then
        page:Show()
        Paint()
        ns.RefreshDiagnostics()
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(self, event)
    self:UnregisterEvent(event)
    ns.ShowDiagnosticsPanel()
end)
