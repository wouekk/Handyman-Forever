-------------------------------------------------------------------------------
--  Handyman / MinimapButton.lua
--  Minimap button and addon compartment entry. A plain Button parented to
--  Minimap, so button collectors (EllesmereUI's bar) can pick it up. Once a
--  collector has moved it, it is never pulled back.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E

local MB = {}
E.MinimapButton = MB

local abs, max, sqrt, cos, sin, rad, deg, atan2, floor =
    math.abs, math.max, math.sqrt, math.cos, math.sin, math.rad, math.deg, math.atan2, math.floor

MB.ICON = "Interface\\AddOns\\Handyman\\Media\\Minimap"
MB.ICON_SQUARE = "Interface\\AddOns\\Handyman\\Media\\Icon"
local EDGE = 5

local button, spot

local function Cfg() return E.P.minimap end

-- The button hangs on `spot`, a bare frame that rides the minimap's edge; only
-- the spot is ever moved. A collector that takes the button hangs it on
-- something else, and from then on the spot has no say over it.
local function OnSpot()
    local _, anchor = button:GetPoint(1)
    return button:GetParent() == Minimap and (anchor == nil or anchor == spot)
end

-- Is the map round in this direction? Other addons tell its shape, and the name
-- says where the round corners are: CORNER-TOPLEFT has that one, SIDE-LEFT both on
-- the left, TRICORNER-TOPLEFT all but the one across from it. Unknown is round.
local function Round(dx, dy)
    local shape = GetMinimapShape and E.Str(E.Call(GetMinimapShape)) or "ROUND"
    if shape == "SQUARE" then return false end
    local kind, where = shape:match("^(%u+)%-(%u+)$")
    local tall, wide = dy > 0 and "TOP" or "BOTTOM", dx < 0 and "LEFT" or "RIGHT"
    if kind == "CORNER" then return where == tall .. wide end
    if kind == "SIDE" then return where == tall or where == wide end
    if kind == "TRICORNER" then return where:find(tall) ~= nil or where:find(wide) ~= nil end
    return true
end
MB.Round = Round

-- Sends the spot to the edge in the direction (dx, dy) from the centre. How far
-- that is depends on the shape: a square's edge is where the longer side runs out.
local function Aim(dx, dy)
    local reach = not Round(dx, dy) and max(abs(dx), abs(dy)) or sqrt(dx * dx + dy * dy)
    if reach == 0 then return end
    spot:SetPoint("CENTER", Minimap, "CENTER",
        dx / reach * (Minimap:GetWidth() / 2 + EDGE), dy / reach * (Minimap:GetHeight() / 2 + EDGE))
end

local function AimSaved()
    local a = rad(Cfg().angle or 160)
    Aim(cos(a), sin(a))
end

-- From the minimap's centre to the mouse
local function ToMouse()
    local x, y = GetCursorPosition()
    local zoom, midX, midY = Minimap:GetEffectiveScale(), Minimap:GetCenter()
    return x / zoom - midX, y / zoom - midY
end

-------------------------------------------------------------------------------
--  Actions (shared with the addon compartment)
-------------------------------------------------------------------------------
function MB.Click(which)
    if which == "RightButton" then E.UI.Open("settings") else E.UI.Toggle() end
end

function MB.Tooltip(owner, withDrag)
    local T = E.Theme
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:AddLine("|cfff0c869Handy|rman")
    T.TipLine(GameTooltip, E.char.open and "Open for work" or "Closed", "dim")
    T.TipLine(GameTooltip, "Click: open or close the window")
    T.TipLine(GameTooltip, "Right-click: settings")
    if withDrag then T.TipLine(GameTooltip, "Drag: move it around the minimap", "faint") end
    GameTooltip:Show()
end

-------------------------------------------------------------------------------
--  The button
-------------------------------------------------------------------------------
local function Create()
    if button or not Minimap then return end
    button = CreateFrame("Button", "Handyman_MinimapButton", Minimap)
    button:SetSize(31, 31)
    spot = CreateFrame("Frame", nil, Minimap)
    spot:SetSize(1, 1)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("CENTER")
    button.Background = bg

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(MB.ICON)
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER")
    button.Icon = icon

    local ring = button:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    ring:SetSize(53, 53)
    ring:SetPoint("TOPLEFT")
    button.Border = ring

    button:SetScript("OnClick", function(_, which) E.Run("minimap", MB.Click, which) end)
    button:SetScript("OnEnter", function(self) MB.Tooltip(self, OnSpot()) end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnDragStart", function(self)
        if OnSpot() then self:SetScript("OnUpdate", function() Aim(ToMouse()) end) end
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        if not OnSpot() then return end
        local dx, dy = ToMouse()
        Cfg().angle = floor(deg(atan2(dy, dx)) + 0.5) % 360
        AimSaved()
    end)
    Minimap:HookScript("OnSizeChanged", AimSaved)
end

function MB.Refresh()
    if not E.P then return end
    if Cfg().show then
        Create()
        if not button then return end
        button:Show()
        AimSaved()
        if OnSpot() then button:SetPoint("CENTER", spot, "CENTER") end
    elseif button then
        button:Hide()
    end
end

-------------------------------------------------------------------------------
--  Addon compartment (registered at runtime: no extra globals)
-------------------------------------------------------------------------------
local function RegisterCompartment()
    local acf = _G.AddonCompartmentFrame
    if type(acf) ~= "table" or type(acf.RegisterAddon) ~= "function" then return end
    pcall(acf.RegisterAddon, acf, {
        text = "Handyman",
        icon = MB.ICON_SQUARE,
        notCheckable = true,
        registerForAnyClick = true,
        func = function(_, inputData, menu)
            local which = type(inputData) == "table" and inputData.buttonName or inputData
            MB.Click(which == "RightButton" and "RightButton" or "LeftButton")
            if menu and menu.Close then pcall(menu.Close, menu) end
        end,
        funcOnEnter = function(owner) if owner then MB.Tooltip(owner, false) end end,
        funcOnLeave = function() GameTooltip:Hide() end,
    })
end

E.On("LOGIN", function()
    MB.Refresh()
    RegisterCompartment()
end)
E.On("OPTIONS_CHANGED", MB.Refresh)
