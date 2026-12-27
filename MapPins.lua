-------------------------------------------------------------------------------
--  Handyman / MapPins.lua
--  Providers on the world map and the minimap: a pin with the picture of their
--  service, a card under the mouse, and a click that opens their offers.
--  Works on the game's own map and on the stitched one of OpenMap (its public
--  API). Pins are Handyman's own frames on the map's canvas; nothing of the map
--  is changed or hooked.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E
local T, S, M, L = E.Theme, E.Services, E.Market, E.Places

local MP = {}
E.MapPins = MP

local floor, max, min, sin, cos, abs, sqrt = math.floor, math.max, math.min, math.sin, math.cos, math.abs, math.sqrt

-- The cells of Media/pins (make_art.py has the same order)
local CELL = {}
for i, c in ipairs({ "en", "ta", "lo", "bs", "lw", "al", "eg", "sm", "ck", "fa", "po", "tp", "su", "fw", "many", "halo" }) do
    CELL[c] = { (i - 1) % 4 / 4, floor((i - 1) / 4) / 4 }
end

local BIG, SMALL = 40, 22          -- on screen, on the world map and on the minimap
local NEAR = 0.62                  -- pins closer than this part of their size become one

-------------------------------------------------------------------------------
--  Who has a place
--  { key, code, place, who = an offer, job = a customer who waits for me, me, hot }
-------------------------------------------------------------------------------
local function firstService(d)
    local code, n
    for _, s in ipairs(S.list) do
        if d.list[s.code] then code, n = code or s.code, (n or 0) + 1 end
    end
    return code, n
end

local function mine()
    local spot = L.Spot()
    if not spot or not E.char.open or not E.P.onMap then return nil end
    local on = S.Offered()[1]
    return on and { key = E.MyKey(), code = on.code, place = spot, me = true } or nil
end

local function everybody()
    local out = {}
    for _, d in pairs(M.offers) do
        local p = L.Of(d)
        if p and p.x then
            -- the one I asked is the one to look for
            local o = M.Order(d.key)
            local code = o and d.list[o.code] and o.code or firstService(d)
            if code then out[#out + 1] = { key = d.key, code = code, place = p, who = d, hot = o ~= nil } end
        end
    end
    for _, j in ipairs(E.char.jobs or {}) do
        if j.come and j.come.x then out[#out + 1] = { key = j.key, code = j.code, place = j.come, job = j, hot = true } end
    end
    out[#out + 1] = mine()
    table.sort(out, function(a, b)
        if (a.hot or false) ~= (b.hot or false) then return a.hot or false end
        return a.key < b.key
    end)
    return out
end

-- Continent and yards of a place, worked out once
local function world(p)
    if p.world == nil then
        local c, n, w = L.World(p.map, p.x, p.y)
        p.world = c and { c, n, w } or false
    end
    if p.world then return p.world[1], p.world[2], p.world[3] end
end

-------------------------------------------------------------------------------
--  The card under the mouse
-------------------------------------------------------------------------------
local card
local WIDE, ROWS = 284, 6
local function buildCard()
    card = CreateFrame("Frame", nil, UIParent)
    card:SetFrameStrata("TOOLTIP")
    card:SetClampedToScreen(true)
    card:SetWidth(WIDE)
    card:Hide()
    T.Slice(card, "shadow", 26, 0.47, "BACKGROUND", -8, 14):SetColor({ 0, 0, 0 }, 0.7)
    T.Slice(card, "round", 8, 0.25, "BACKGROUND", -3):SetColor("bottom", 1)
    T.Slice(card, "edge", 8, 0.25, "BORDER", 0):SetColor("line", 0.6)
    card.name = T.Text(card, "head")
    card.name:SetPoint("TOPLEFT", 14, -12)
    card.score = T.Score(card, card.name)
    card.where = T.Text(card, "sub", "dim")
    card.where:SetPoint("TOPLEFT", 14, -32)
    card.where:SetWidth(WIDE - 28)
    card.rule = T.Line(card, 0.3)
    card.rule:SetPoint("TOPLEFT", 14, -54); card.rule:SetPoint("TOPRIGHT", -14, -54)
    card.rows = {}
    for i = 1, ROWS do
        local r = { what = T.Text(card, "body"), price = T.Text(card, "strong", "gold", "RIGHT") }
        r.what:SetPoint("TOPLEFT", 14, -62 - (i - 1) * 20)
        r.price:SetPoint("TOPRIGHT", -14, -62 - (i - 1) * 20)
        card.rows[i] = r
    end
    card.come = T.Text(card, "sub", "dim")
    card.come:SetWidth(WIDE - 28)
    card.act = T.Text(card, "strong")
    card.act:SetWidth(WIDE - 28)
    T.OnAccent(function(r, g, b) card.act:SetTextColor(r, g, b) end)
end

local function named(d) return ("|cff%s%s|r"):format(E.ClassHex(d.class), d.name) end

-- What a player offers with the lowest price of each service: { name, price }
local function services(d)
    local out = {}
    for _, s in ipairs(S.list) do
        local o = d.list[s.code]
        if o then
            local low, n, same, pack = nil, 0, true, nil
            for id, p in pairs(o.items) do
                n = n + 1
                if low and p ~= low then same = false end
                if not low or p < low then low, pack = p, o.packs and o.packs[id] end
            end
            low = low or o.price or 0
            out[#out + 1] = { s.name .. ((o.rank or 0) > 0 and T.Code("dim") .. " " .. o.rank .. "|r" or ""), (n > 1 and not same and low > 0 and not pack and "from " or "") .. (pack and S.Stacks(pack[1]) .. " for " .. E.PriceText(pack[2]) or E.PriceText(low)) }
        end
    end
    return out
end

local function fillCard(g)
    local one, rows, come = #g == 1 and g[1], {}, nil
    card.score:Set(nil)
    if not one then
        card.name:SetText(#g .. " players here")
        for _, pin in ipairs(g) do
            local d = pin.who or pin.job
            local _, n = pin.who and firstService(pin.who)
            rows[#rows + 1] = { d and named(d) or "You", T.Code("faint") .. (n and n > 1 and n .. " services" or S.byCode[pin.code].name) .. "|r" }
        end
    elseif one.me then
        card.name:SetText("You meet customers here")
    elseif one.job then
        card.name:SetText(named(one.job))
        rows[1] = { E.Jobs.What(one.job), E.PriceText(one.job.price) }
        come = "Waits for you here"
    else
        local d, p = one.who, one.place
        card.name:SetText(named(d))
        card.score:Set(E.Stars.Of(d.key, "s"))
        rows = services(d)
        come = p.fee and (p.fee > 0 and "Can come to you for " .. E.Money(p.fee) or "Can come to you for free") or nil
    end
    T.Within(card.name, WIDE - 28 - card.score:Width())
    local p = g[1].place
    card.where:SetText((one and one.who and (p.point and "Meet at " or "Now in ") or "") .. (L.Name(p) or "an unknown place"))
    if #rows > ROWS then
        local more = #rows - ROWS + 1
        rows[ROWS] = { T.Code("dim") .. "and " .. more .. " more|r", "" }
    end
    for i, r in ipairs(card.rows) do
        local v = rows[i]
        r.what:SetText(v and v[1] or ""); r.price:SetText(v and v[2] or "")
        T.Within(r.what, WIDE - 28 - r.price:GetStringWidth() - 10)
    end
    local y = 62 + min(#rows, ROWS) * 20
    card.rule:SetShown(#rows > 0)
    if #rows == 0 then y = 54 end
    card.come:SetText(come or "")
    card.come:SetPoint("TOPLEFT", 14, -y - 2)
    if come then y = y + 20 end
    card.act:SetText(not one and "Click to see them" or one.me and "Click to change it" or one.job and "Click to see the job"
        or M.Order(one.key) and "Click to see your order" or "Click to ask")
    card.act:SetPoint("TOPLEFT", 14, -y - 6)
    card:SetHeight(y + 32)
end

-------------------------------------------------------------------------------
--  A pin
-------------------------------------------------------------------------------
local function cut(t, code)
    local c = CELL[code] or CELL.many
    t:SetTexCoord(c[1], c[1] + 0.25, c[2], c[2] + 0.25)
end

local function click(g)
    card:Hide()
    local one = #g == 1 and g[1]
    if one and not one.who then
        E.UI.Open("offer")
        if one.job then E.Bar.ShowAgain(one.job) end
    else
        local keys = {}
        for _, pin in ipairs(g) do if pin.who then keys[pin.key] = true end end
        E.MarketPage.Only(keys)
    end
    E.UI.Raise()               -- the map is in front of most windows
end

local function newPin(parent, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b:RegisterForClicks("LeftButtonUp")
    b.halo = T.Art(b, "pins", size * 1.5, size * 1.5, "BACKGROUND")
    b.halo:SetPoint("CENTER")
    cut(b.halo, "halo")
    T.OnAccent(function(r, g, bb) b.halo:SetVertexColor(r, g, bb, 1) end)
    b.tex = T.Art(b, "pins", size, size, "ARTWORK")
    b.tex:SetPoint("CENTER")
    b.count = T.Text(b, "strong", "text", "CENTER")
    b.count:SetPoint("BOTTOMRIGHT", 2, -2)
    -- a diamond, so its corners take no clicks
    b:SetHitRectInsets(size * 0.12, size * 0.12, size * 0.12, size * 0.12)
    T.On(b, "OnClick", function(self) click(self.group) end)
    T.Hook(b, "OnEnter", function(self)
        self.over = true
        self:Glow()
        if not card then buildCard() end
        fillCard(self.group)
        card.owner = self
        card:ClearAllPoints()
        card:SetPoint("BOTTOM", self, "TOP", 0, 6)
        card:Show()
    end)
    local function leave(self)
        self.over = nil
        self:Glow()
        if card and card.owner == self then card.owner = nil; card:Hide() end
    end
    T.Hook(b, "OnLeave", leave)
    T.Hook(b, "OnHide", leave)
    -- lit: under the mouse, or mine. hot: somebody I have to do with, it breathes (pulse)
    function b:Glow(a)
        local one = self.group and self.group[1]
        self.halo:SetAlpha(self.over and 1 or a or one and (one.hot and 0.8 or one.me and 0.55) or 0)
        self.tex:SetSize(self.over and size * 1.12 or size, self.over and size * 1.12 or size)
    end
    function b:Set(g)
        self.group = g
        cut(self.tex, #g > 1 and "many" or g[1].code)
        self.count:SetText(#g > 1 and #g or "")
        self:Glow()
        if card and card.owner == self then fillCard(g) end
    end
    return b
end

-- Pins that would lie on each other become one. list: { pin, x, y } in pixels.
local function group(list, near)
    local out = {}
    for _, it in ipairs(list) do
        local into
        for _, g in ipairs(out) do
            if (g.x - it[2]) ^ 2 + (g.y - it[3]) ^ 2 < near * near then into = g break end
        end
        if into then into[#into + 1] = it[1] else out[#out + 1] = { it[1], x = it[2], y = it[3] } end
    end
    return out
end

local function pulse(pins)
    local a = 0.55 + 0.4 * sin(GetTime() * 4)
    for _, b in ipairs(pins) do
        if not b:IsShown() then return end
        if b.group[1].hot then b:Glow(a) end
    end
end

-------------------------------------------------------------------------------
--  World map
-------------------------------------------------------------------------------
local holder
local big = {}
local dirty = true

local function openMap()
    local om = OpenMapAPI
    return type(om) == "table" and om.major == 1 and om or nil
end
local function stitched()
    local om = openMap()
    return om and om.CanvasFromWorldPos and E.Call(om.IsStitched) and om or nil
end

-- Where a place is on the map that is open, 0 to 1
local function onMap(p, shown, om)
    if om then
        local c, n, w = world(p)
        if not c then return nil end
        local x, y = E.Call(om.CanvasFromWorldPos, c, n, w)
        return E.Num(x), E.Num(y)
    end
    if p.map == shown then return p.x, p.y end
    local c, n, w = world(p)
    if not c or not shown then return nil end
    local _, pos = E.Call(C_Map.GetMapPosFromWorldPos, c, CreateVector2D(n, w), shown)
    if type(pos) ~= "table" then return nil end
    local x, y = pos:GetXY()
    x, y = E.Num(x), E.Num(y)
    if not x or not y or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    return x, y
end

local drawn = {}
local function drawMap()
    local om, shown = stitched(), E.Num(E.Call(WorldMapFrame.GetMapID, WorldMapFrame))
    local zoom = E.Num(E.Call(WorldMapFrame.GetCanvasScale, WorldMapFrame)) or 1
    local wide, tall = holder:GetWidth(), holder:GetHeight()
    local level = max(2600, om and om.ArtTopLevel and E.Num(E.Call(om.ArtTopLevel)) or 0) + 50
    if not dirty and drawn.om == om and drawn.shown == shown and drawn.zoom == zoom and drawn.wide == wide and drawn.level == level then return end
    dirty = false
    drawn.om, drawn.shown, drawn.zoom, drawn.wide, drawn.level = om, shown, zoom, wide, level
    if zoom <= 0 then return end
    local list = {}
    if E.P.mapPins then
        for _, pin in ipairs(everybody()) do
            local x, y = onMap(pin.place, shown, om)
            if x and y then list[#list + 1] = { pin, x * wide * zoom, -y * tall * zoom } end
        end
    end
    local groups = group(list, BIG * NEAR)
    for i, g in ipairs(groups) do
        local b = big[i]
        if not b then b = newPin(holder, BIG); big[i] = b end
        b:SetScale(1 / zoom)
        b:SetFrameLevel(min(9900, level + (g[1].hot and 5 or 0)))
        b:ClearAllPoints()
        b:SetPoint("CENTER", holder, "TOPLEFT", g.x, g.y)
        b:Set(g)
        b:Show()
    end
    for i = #groups + 1, #big do big[i]:Hide() end
end

local function hookMap()
    if holder or not (WorldMapFrame and WorldMapFrame.GetCanvas) then return end
    local canvas = E.Call(WorldMapFrame.GetCanvas, WorldMapFrame)
    if type(canvas) ~= "table" then return end
    holder = CreateFrame("Frame", nil, canvas)
    holder:SetAllPoints(canvas)
    holder:SetScript("OnShow", function() dirty = true end)
    holder:SetScript("OnUpdate", function() E.Run("map", drawMap); pulse(big) end)      -- only while the map is open
end

-------------------------------------------------------------------------------
--  Minimap
-------------------------------------------------------------------------------
local mini
local small, near = {}, {}
local listed
local stood = {}              -- where I stood when they were last drawn

local function hideMini()
    stood.close = nil
    for _, b in ipairs(small) do b:Hide() end
end

-- True when somebody is on it or close to it, so that it has to follow my steps
local function drawMini()
    if not E.P.miniPins or not E.P.market and not E.Test.on or E.Plain(E.Call(IsInInstance)) then hideMini() return false end
    local map, x, y = L.Here()
    local c, n, w
    if x then c, n, w = L.World(map, x, y) end
    local radius = E.Num(E.Call(C_Minimap and C_Minimap.GetViewRadius))
    if not c or not radius or radius <= 0 then hideMini() return false end
    local size, shape, turn = Minimap:GetWidth(), GetMinimapShape and E.Str(E.Call(GetMinimapShape)), nil
    if E.Plain(E.Call(GetCVar, "rotateMinimap")) == "1" then turn = E.Num(E.Call(GetPlayerFacing)) end
    -- standing still, and nothing new: they are all where they belong
    if listed and stood.close ~= nil and stood.c == c and stood.n == n and stood.w == w and stood.radius == radius
        and stood.size == size and stood.turn == turn and stood.shape == shape then return stood.close end
    if not listed then
        near, listed = {}, true
        for _, pin in ipairs(everybody()) do near[#near + 1] = pin end
    end
    local px, close = size / 2 / radius, false
    local list, reach = {}, Minimap:GetWidth() / 2 - 6
    for _, pin in ipairs(near) do
        local pc, pn, pw = world(pin.place)
        if pc == c then
            local up, right = pn - n, w - pw
            local far = up * up + right * right
            if far < (radius * 2) ^ 2 then
                close = true
                if turn then up, right = up * cos(turn) - right * sin(turn), right * cos(turn) + up * sin(turn) end
                local dx, dy = right * px, up * px
                local out = E.MinimapButton.Round(dx, dy) and sqrt(dx * dx + dy * dy) or max(abs(dx), abs(dy))
                if out <= reach then list[#list + 1] = { pin, dx, dy } end
            end
        end
    end
    local groups = group(list, SMALL * NEAR)
    for i, g in ipairs(groups) do
        local b = small[i]
        if not b then
            b = newPin(mini, SMALL)
            small[i] = b
        end
        b:SetPoint("CENTER", Minimap, "CENTER", g.x, g.y)
        b:Set(g)
        b:Show()
    end
    for i = #groups + 1, #small do small[i]:Hide() end
    stood.c, stood.n, stood.w, stood.radius, stood.size, stood.turn, stood.shape, stood.close = c, n, w, radius, size, turn, shape, close
    return close
end

local function buildMini()
    if mini or not Minimap then return end
    mini = CreateFrame("Frame", nil, Minimap)
    mini:SetAllPoints(Minimap)
    mini:SetFrameLevel(Minimap:GetFrameLevel() + 6)
    local wait = 0
    mini:SetScript("OnUpdate", function(_, dt)
        wait = wait - dt
        if wait > 0 then return end
        local close = false
        E.Run("minimap", function() close = drawMini() end)
        pulse(small)
        wait = close and 0.05 or 1
    end)
end

-------------------------------------------------------------------------------
--  What changes them
-------------------------------------------------------------------------------
local function again() dirty, listed = true, nil end
for _, msg in ipairs({ "PLACES", "PLACE", "MARKET", "OPEN", "SERVICES", "JOBS", "HIDE", "OPTIONS_CHANGED", "LOOKS_CHANGED" }) do E.On(msg, again) end

E.On("LOGIN", function()
    hookMap()
    buildMini()
    -- the map can be loaded later than Handyman
    if not holder then E.RegisterEvent("ADDON_LOADED", hookMap) end
    -- OpenMap: a switch in its menu
    local om = openMap()
    if om and om.RegisterMenuToggle then
        pcall(om.RegisterMenuToggle, "Handyman", {
            id = "providers", label = "Handyman: players for hire", icon = E.MinimapButton.ICON_SQUARE,
            get = function() return E.P.mapPins end,
            set = function(on) E.P.mapPins = on and true or false; E.Fire("OPTIONS_CHANGED"); E.UI.Refresh() end,
            onRightClick = function() E.UI.Open("settings"); E.UI.Raise() end, rightClickTip = "Handyman's settings",
        })
    end
end)
E.On("OPTIONS_CHANGED", function()
    local om = openMap()
    if om and om.RefreshMenuToggles then pcall(om.RefreshMenuToggles) end
end)
