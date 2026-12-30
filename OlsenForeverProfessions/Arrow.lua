-- The arrow to where the guide sends you: turns as you move and shows the distance. It points
-- in a straight line, so walls and ramps are yours to find.
local _, ns = ...
local UI, Usable = OlsenForever.UI, ns.Usable
local D = OlsenForever.Diagnostics

-- RestedXP's arrow, read from its own folder: its art is not ours to ship. Without RestedXP it
-- is the game's own arrow. Both point up.
local RESTED_XP = "Interface\\AddOns\\RXPGuides\\Textures\\rxp_navigation_arrow-1"
local ATLAS = "Navigation-Tracked-Arrow"
local HEIGHT = 32
local HERE = 8 -- yards
local LOOK = 0.05 -- seconds between looks at your position

local arrow
local target -- { place, continent, spots = { { north, west } } }
local dismissed -- the place whose arrow was closed

local function SavePosition(self)
    self:StopMovingOrSizing()
    self:SetUserPlaced(false) -- the position is saved here, not by the game per character
    ns.db.arrowX, ns.db.arrowY = self:GetLeft(), self:GetTop()
end

local function PaintArrow(self)
    D.Count("Professions", "ArrowPaints")
    local place = target.place
    local north, west, _, continent = UnitPosition("player")
    north, west, continent = Usable(north), Usable(west), Usable(continent)
    local facing = Usable(GetPlayerFacing())
    self.icon:Hide()
    if not (north and west and continent and target.spots[1]) then
        self.text:SetText(place.name .. "\n" .. place.city)
        return
    end
    if continent ~= target.continent then
        self.text:SetText(place.name .. "\n" .. place.city .. ", on another continent")
        return
    end
    local distance, toNorth, toWest = math.huge, 0, 0
    for _, spot in ipairs(target.spots) do
        local n, w = spot[1] - north, spot[2] - west
        local away = math.sqrt(n ^ 2 + w ^ 2)
        if away < distance then distance, toNorth, toWest = away, n, w end
    end
    if distance <= HERE then
        self.text:SetText(place.name .. "\nis right here")
        return
    end
    self.text:SetText(("%s\n%d yards"):format(place.name, math.floor(distance + 0.5)))
    if facing then
        -- Both angles run counterclockwise from north, as does the texture's.
        self.icon:SetRotation(math.atan2(toWest, toNorth) - facing)
        self.icon:Show()
    end
end

local function DressIcon(icon)
    if C_AddOns.DoesAddOnExist("RXPGuides") then
        icon:SetTexture(RESTED_XP)
        icon:SetSize(HEIGHT, HEIGHT)
    else
        icon:SetAtlas(ATLAS)
        local info = C_Texture.GetAtlasInfo(ATLAS)
        icon:SetSize(info and HEIGHT * info.width / info.height or HEIGHT, HEIGHT)
    end
    icon:SetDesaturated(true)
    icon:SetVertexColor(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3])
end

local function Create()
    UI.UseAccent()
    arrow = CreateFrame("Frame", "OlsenForeverProfessionsArrow", UIParent)
    arrow:Hide()
    arrow:SetSize(160, HEIGHT + 34)
    if ns.db.arrowX then
        arrow:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", ns.db.arrowX, ns.db.arrowY)
    else
        arrow:SetPoint("TOP", 0, -160)
    end
    arrow:SetFrameStrata("HIGH")
    arrow:SetClampedToScreen(true)
    arrow:SetMovable(true)
    arrow:EnableMouse(true)
    arrow:RegisterForDrag("LeftButton")
    arrow:SetScript("OnDragStart", arrow.StartMoving)
    arrow:SetScript("OnDragStop", SavePosition)
    arrow:SetScript("OnMouseUp", function(_, button)
        if button ~= "RightButton" then return end
        dismissed = target and target.place
        ns.PointArrow(dismissed)
    end)
    arrow:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Profession Guide")
        GameTooltip:AddLine("Drag to move. Right-click to close.", 1, 1, 1)
        GameTooltip:Show()
    end)
    arrow:SetScript("OnLeave", function() GameTooltip:Hide() end)

    arrow.icon = arrow:CreateTexture(nil, "ARTWORK")
    DressIcon(arrow.icon)
    arrow.icon:SetPoint("TOP")
    arrow.text = UI.Text(arrow, 12, UI.TEXT)
    arrow.text:SetPoint("TOP", 0, -HEIGHT - 4)

    arrow:SetScript("OnUpdate", function(self, elapsed)
        self.wait = (self.wait or 0) + elapsed
        if self.wait < LOOK then return end
        self.wait = 0
        PaintArrow(self)
    end)
end

-- Points at a place from Guide.lua, or hides for nil. Called whenever the window refreshes. A
-- closed arrow stays closed until the guide sends you somewhere else, or `again` is set.
function ns.PointArrow(place, again)
    if again or (place and place ~= dismissed) then dismissed = nil end
    if not (place and ns.db.arrow) or place == dismissed then
        target = nil
        if arrow then arrow:Hide() end
        return
    end
    if target and target.place == place then return end
    if not arrow then Create() end
    target = { place = place, spots = {} }
    for _, spot in ipairs(place.spots) do
        local continent, position = C_Map.GetWorldPosFromMapPos(place.map, CreateVector2D(spot[1] / 100, spot[2] / 100))
        if position then
            target.continent = continent
            tinsert(target.spots, { position:GetXY() })
        end
    end
    PaintArrow(arrow)
    arrow:Show()
end
