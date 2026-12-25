-------------------------------------------------------------------------------
--  Handyman / Theme.lua
--  The look, and the widgets every window is built from.
--    * warm near-black surfaces with a thin bronze line, like EllesmereUI's
--      Forever look and Polestar's Halo skin;
--    * gold means money or the one thing to press next;
--    * the accent (EllesmereUI's own, live) means chosen or switched on;
--    * red means a problem. Everything else is cream on dark, in three tones.
--  All art is Handyman's own (Media). EllesmereUI is only read, through its
--  public functions; none of its frames or settings are touched.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E

local T = {}
E.Theme = T

local type, ipairs, pairs, pcall, floor, max, min = type, ipairs, pairs, pcall, math.floor, math.max, math.min

local MEDIA = "Interface\\AddOns\\Handyman\\Media\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"
T.MEDIA = MEDIA

-------------------------------------------------------------------------------
--  Tokens
-------------------------------------------------------------------------------
local function hex(h)
    return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255 }
end

T.C = {
    top     = hex("1D1813"),  -- the window, from top
    bottom  = hex("110E0B"),  -- to bottom
    side    = hex("0C0A08"),  -- the side column
    card    = hex("261F18"),
    raised  = hex("342B21"),  -- plain buttons, a switch that is off
    well    = hex("0B0907"),  -- text fields
    bronze  = hex("B08A55"),  -- lines and edges
    text    = hex("F4EFE6"),
    dim     = hex("B9AE9E"),
    faint   = hex("8E8474"),
    ink     = hex("1C1408"),  -- words on gold
    gold    = hex("F0C869"),
    red     = hex("F27A6E"),
    accent  = hex("5CC8B4"),  -- only without EllesmereUI
}

-- name = { size, weight }
local STYLE = {
    hero = { 34, "SemiBold" }, title = { 22, "SemiBold" }, head = { 15, "SemiBold" },
    body = { 13, "Medium" }, strong = { 13, "SemiBold" }, sub = { 12, "Regular" }, cap = { 11, "Regular" },
}

local ICON = {}
for i, n in ipairs({ "work", "shop", "coins", "gear", "close", "check", "addplayer", "choose",
    "shout", "clock", "deal", "tag", "inbox", "swap", "whisper", "wait", "hammer", "wrench", "key", "scroll",
    "bids", "star", "back", "plus", "bug", "pencil", "down", "up", "refresh" }) do
    ICON[n] = { ((i - 1) % 8) / 8, floor((i - 1) / 8) / 8 }
end

T.PAD = 24
local CORNER = 8               -- the piece of a rounded shape that never stretches

local strings, accentHooks, shells, fitted = {}, {}, {}, {}

-------------------------------------------------------------------------------
--  EllesmereUI: accent and font
-------------------------------------------------------------------------------
function T.HasEUI()
    return type(EllesmereUI) == "table" and not EUI_CLIENT_BLOCKED
end

function T.GetAccent()
    if T.HasEUI() and EllesmereUI.GetAccentColor then
        local ok, r, g, b = pcall(EllesmereUI.GetAccentColor)
        if ok and type(r) == "number" then return r, g, b end
    end
    if T.skin and T.skin.GetAccentColor then
        local ok, r, g, b = pcall(T.skin.GetAccentColor)
        if ok and type(r) == "number" then return r, g, b end
    end
    local a = T.C.accent
    return a[1], a[2], a[3]
end

function T.OnAccent(fn)
    accentHooks[#accentHooks + 1] = fn
    fn(T.GetAccent())
end

-- Inter has no Chinese or Korean letters; those clients keep the game's font
local LOCALE = E.Call(GetLocale) or "enUS"
local GAMEFONT = LOCALE == "koKR" or LOCALE == "zhCN" or LOCALE == "zhTW"

local function fontFor(weight)
    if E.P and E.P.euiFont and T.HasEUI() and EllesmereUI.GetFontPath then
        local ok, path = pcall(EllesmereUI.GetFontPath)
        if ok and type(path) == "string" and path ~= "" then return path end
    end
    if GAMEFONT then return nil end
    return MEDIA .. "Fonts\\Inter-" .. weight .. ".ttf"
end

-- SetFont can answer false for an addon's font that does load, so the game's
-- own font goes on first and the answer is not trusted.
local function applyFont(fs)
    local size, path = fs._hmSize, fontFor(fs._hmWeight)
    fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "")
    if path then pcall(fs.SetFont, fs, path, size, "") end
end

local function track(fs, style)
    local s = STYLE[style] or STYLE.body
    fs._hmSize, fs._hmWeight = s[1], s[2]
    applyFont(fs)
    strings[#strings + 1] = fs
end

function T.Font(obj, style) track(obj, style) end

function T.Color(region, name, alpha)
    local c = T.C[name]
    if region:GetObjectType() == "Texture" then region:SetVertexColor(c[1], c[2], c[3], alpha or 1)
    else region:SetTextColor(c[1], c[2], c[3], alpha or 1) end
    return region
end

-------------------------------------------------------------------------------
--  Small movements: one driver, asleep when nothing moves
-------------------------------------------------------------------------------
local moves, driver = {}, CreateFrame("Frame")
driver:Hide()
driver:SetScript("OnUpdate", function(self, dt)
    local busy
    for key, m in pairs(moves) do
        m.t = m.t + dt
        local p = min(1, m.t / m.dur)
        if p >= 1 then moves[key] = nil else busy = true end
        m.fn(1 - (1 - p) ^ 3)
    end
    if not busy and not next(moves) then self:Hide() end
end)
function T.Move(key, dur, fn)
    moves[key] = { t = 0, dur = dur, fn = fn }
    driver:Show()
end

-- Fades a texture (or slice) to an alpha
local function fade(obj, to, dur)
    local from = obj._hmA or 0
    if from == to then return end
    T.Move(obj, dur or 0.12, function(p)
        obj._hmA = from + (to - from) * p
        obj:SetAlpha(obj._hmA)
    end)
end

-------------------------------------------------------------------------------
--  Shapes
-------------------------------------------------------------------------------
function T.Fill(parent, layer, name, alpha, sub)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    t:SetTexture(WHITE)
    return T.Color(t, name or "well", alpha)
end

function T.Art(parent, file, w, h, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    t:SetTexture(MEDIA .. file)
    if w then t:SetSize(w, h) end
    return t
end

-- c1 is left or top
local function gradient(t, dir, c1, a1, c2, a2)
    if t.SetGradient and CreateColor then
        local from, to = CreateColor(c1[1], c1[2], c1[3], a1), CreateColor(c2[1], c2[2], c2[3], a2)
        if dir == "VERTICAL" then from, to = to, from end
        if pcall(t.SetGradient, t, dir, from, to) then return end
    end
    t:SetVertexColor(c1[1], c1[2], c1[3], (a1 + a2) / 2)
end
T.Gradient = gradient

local Slice = {}
Slice.__index = Slice
function Slice:SetColor(name, alpha)
    local c = type(name) == "table" and name or T.C[name]
    for _, t in ipairs(self) do t:SetVertexColor(c[1], c[2], c[3], alpha or 1) end
    if self._hmA then self:SetAlpha(self._hmA) end      -- a new colour also resets the alpha
    return self
end
function Slice:SetAlpha(a)
    self._hmA = a
    for _, t in ipairs(self) do t:SetAlpha(a) end
end
function Slice:SetShown(v) for _, t in ipairs(self) do t:SetShown(v) end end

-- Nine pieces of a square picture, so its corners keep their size.
-- cut: the corner in the picture (0 to 0.5), px: on screen, out: beyond the frame
function T.Slice(frame, file, px, cut, layer, sub, out)
    local s, o = setmetatable({}, Slice), out or 0
    local at = { 0, cut, 1 - cut, 1 }
    local grid = {}
    for row = 1, 3 do
        for col = 1, 3 do
            local t = T.Art(frame, file, nil, nil, layer or "BACKGROUND", sub)
            t:SetTexCoord(at[col], at[col + 1], at[row], at[row + 1])
            s[#s + 1], grid[row * 10 + col] = t, t
        end
    end
    local function corner(id, point, x, y)
        grid[id]:SetSize(px, px)
        grid[id]:SetPoint(point, frame, point, x, y)
    end
    corner(11, "TOPLEFT", -o, o); corner(13, "TOPRIGHT", o, o)
    corner(31, "BOTTOMLEFT", -o, -o); corner(33, "BOTTOMRIGHT", o, -o)
    local function between(id, a, pa, b, pb)
        grid[id]:SetPoint("TOPLEFT", grid[a], pa)
        grid[id]:SetPoint("BOTTOMRIGHT", grid[b], pb)
    end
    between(12, 11, "TOPRIGHT", 13, "BOTTOMLEFT")
    between(32, 31, "TOPRIGHT", 33, "BOTTOMLEFT")
    between(21, 11, "BOTTOMLEFT", 31, "TOPRIGHT")
    between(23, 13, "BOTTOMLEFT", 33, "TOPRIGHT")
    between(22, 11, "BOTTOMRIGHT", 33, "TOPLEFT")
    return s
end

local function round(frame, name, alpha, sub, layer)
    return T.Slice(frame, "round", CORNER, 0.25, layer, sub):SetColor(name, alpha)
end
local function edge(frame, name, alpha, sub, layer)
    return T.Slice(frame, "edge", CORNER, 0.25, layer or "BORDER", sub):SetColor(name, alpha)
end

-- A capsule for things up to 24 high
local function pill(frame, h, name, layer, sub)
    local s = setmetatable({}, Slice)
    local l, m, r = T.Art(frame, "pill", h / 2, h, layer, sub), T.Art(frame, "pill", nil, nil, layer, sub), T.Art(frame, "pill", h / 2, h, layer, sub)
    l:SetTexCoord(0, 0.25, 0, 1); m:SetTexCoord(0.25, 0.75, 0, 1); r:SetTexCoord(0.75, 1, 0, 1)
    l:SetPoint("LEFT"); r:SetPoint("RIGHT")
    m:SetPoint("TOPLEFT", l, "TOPRIGHT"); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
    s[1], s[2], s[3] = l, m, r
    return s:SetColor(name)
end

function T.Glyph(parent, name, size, colour, layer)
    local t = T.Art(parent, "icons", size, size, layer or "ARTWORK", 2)
    function t:SetGlyph(n)
        local c = ICON[n]
        self:SetTexCoord(c[1], c[1] + 0.125, c[2], c[2] + 0.125)
    end
    t:SetGlyph(name)
    return T.Color(t, colour or "dim")
end

-- A game icon in a thin bronze frame
function T.Icon(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    T.Fill(f, "BACKGROUND", "bronze", 0.75):SetAllPoints()
    local dark = T.Fill(f, "BORDER", "well", 1)
    dark:SetPoint("TOPLEFT", 1, -1); dark:SetPoint("BOTTOMRIGHT", -1, 1)
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetPoint("TOPLEFT", 2, -2); f.tex:SetPoint("BOTTOMRIGHT", -2, 2)
    f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    function f:SetTexture(p) self.tex:SetTexture(p) end
    return f
end

function T.Text(parent, style, colour, justify, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    track(fs, style)
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.5)
    return T.Color(fs, colour or "text")
end

-- Several lines at most, then the game cuts it
function T.Wrap(fs, width, lines)
    fs:SetWidth(width)
    fs:SetWordWrap(true)
    fs:SetJustifyV("TOP")
    fs:SetSpacing(3)
    if fs.SetMaxLines then fs:SetMaxLines(lines) end
    return fs
end

function T.Line(parent, alpha, layer)
    local t = T.Fill(parent, layer or "BORDER", "bronze", alpha or 0.18)
    t:SetHeight(1)
    return t
end

function T.Card(parent, colour)
    local f = CreateFrame("Frame", nil, parent)
    f.fill = round(f, colour or "card", 0.92, -2)
    f.edge = edge(f, "bronze", 0.24, 0)
    return f
end

function T.Tip(frame, fn)
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        fn(self, GameTooltip)
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function click()
    if SOUNDKIT then E.Call(PlaySound, SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856) end
end

-------------------------------------------------------------------------------
--  Buttons
--  gold: the one thing to do next. plain: the rest. quiet: no box until hover.
-------------------------------------------------------------------------------
local LOOK = {
    gold  = { fill = "gold", a = 1, words = "ink", line = 0, hover = 0.22 },
    plain = { fill = "raised", a = 1, words = "text", line = 0.30, hover = 0.08 },
    quiet = { fill = "raised", a = 0, words = "dim", line = 0, hover = 0.08 },
}

-- Dresses any button frame, also the secure one
function T.Dress(b, text, kind, glyph)
    b.fill = round(b, "raised", 1, 0)
    b.edge = edge(b, "bronze", 0.3, 0)
    b.glow = round(b, "text", 1, 1, "ARTWORK")
    b.glow:SetAlpha(0)
    b.down = round(b, "well", 1, 2, "ARTWORK")
    b.down:SetAlpha(0)
    b.text = T.Text(b, "strong", "text", "CENTER")
    if glyph then
        b.glyph = T.Glyph(b, glyph, 16, "text", "OVERLAY")
        b.glyph:SetPoint("RIGHT", b.text, "LEFT", -6, 0)
    end
    b.text:SetPoint("CENTER", glyph and 11 or 0, 0)
    b.text:SetText(text or "")
    function b:Paint()
        local k = LOOK[self.kind]
        local dead = self.dead
        self.fill:SetColor(dead and "raised" or k.fill, dead and k.a * 0.45 or k.a)
        self.edge:SetColor("bronze", dead and k.line * 0.5 or k.line)
        T.Color(self.text, dead and "faint" or k.words)
        if self.glyph then T.Color(self.glyph, dead and "faint" or k.words) end
        self.text:SetShadowColor(0, 0, 0, (self.kind == "gold" and not dead) and 0 or 0.5)
    end
    function b:SetKind(v) if self.kind ~= v then self.kind = v; self:Paint() end end
    function b:SetDead(v) self.dead = v and true or nil; self:Paint() end
    b.kind = kind or "plain"
    b:Paint()
    b:HookScript("OnEnter", function(self) if not self.dead then fade(self.glow, LOOK[self.kind].hover) end end)
    b:HookScript("OnLeave", function(self) fade(self.glow, 0); self.down:SetAlpha(0) end)
    b:HookScript("OnMouseDown", function(self) if not self.dead then self.down:SetAlpha(0.25) end end)
    b:HookScript("OnMouseUp", function(self) self.down:SetAlpha(0) end)
    return b
end

-- width nil: as wide as its words
function T.Button(parent, text, width, height, onClick, kind, glyph)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 60, height or 28)
    T.Dress(b, text, kind, glyph)
    local function fit(self)
        if not width then self:SetWidth(floor(self.text:GetStringWidth() + 0.5) + (glyph and 46 or 26)) end
    end
    function b:SetLabel(s) if self.text:GetText() ~= s then self.text:SetText(s); fit(self) end end
    b.Fit = fit
    fit(b)
    if not width then fitted[#fitted + 1] = b end
    b:SetScript("OnClick", function(self, ...) click(); if onClick then E.Run("click", onClick, self, ...) end end)
    b:SetScript("OnEnable", function(self) self:SetDead(false) end)
    b:SetScript("OnDisable", function(self) self:SetDead(true) end)
    return b
end

-- A button that opens a menu with ticks. rows() gives { label, note, tip, on, dead, click }.
-- One menu is open at a time; a click anywhere else closes it.
local menu
local ROW_H = 30
local function buildMenu()
    menu = CreateFrame("Button", nil, UIParent)
    menu:SetAllPoints(UIParent)
    menu:SetFrameStrata("FULLSCREEN")
    menu:RegisterForClicks("AnyDown")
    menu:SetScript("OnClick", function() menu:Hide() end)
    menu:SetScript("OnHide", function() menu:Hide(); menu.owner = nil end)
    menu.panel = CreateFrame("Frame", nil, menu)
    menu.panel:EnableMouse(true)
    T.Slice(menu.panel, "shadow", 26, 0.47, "BACKGROUND", -8, 14):SetColor({ 0, 0, 0 }, 0.7)
    round(menu.panel, "bottom", 1, -2)
    round(menu.panel, "card", 1, -1)
    edge(menu.panel, "bronze", 0.6, 0)
    menu.rows = {}
end

local function menuRow(i)
    local r = CreateFrame("Button", nil, menu.panel)
    r:SetHeight(ROW_H)
    r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW_H); r:SetPoint("TOPRIGHT", -4, -4 - (i - 1) * ROW_H)
    r.box = CreateFrame("Frame", nil, r)
    r.box:SetSize(16, 16)
    r.box:SetPoint("LEFT", 10, 0)
    round(r.box, "well", 1, 0)
    r.box.on = round(r.box, "accent", 1, 1)
    T.OnAccent(function(cr, cg, cb) r.box.on:SetColor({ cr, cg, cb }, 1) end)
    edge(r.box, "bronze", 0.5, 2)
    r.tick = T.Glyph(r.box, "check", 14, "ink", "OVERLAY")
    r.tick:SetPoint("CENTER")
    r.name = T.Text(r, "body")
    r.name:SetPoint("LEFT", 36, 0)
    r.note = T.Text(r, "cap", "faint", "RIGHT")
    r.note:SetPoint("RIGHT", -10, 0)
    T.Hover(r)
    r:SetScript("OnClick", function(self)
        if self.item.dead then return end
        click()
        self.item.click()
        menu:Fill()
    end)
    r:HookScript("OnEnter", function(self)
        if not self.item.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.item.tip, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    r:HookScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end

function T.Drop(parent, height, rows)
    local b
    b = T.Button(parent, "", nil, height, function()
        if not menu then buildMenu() end
        function menu:Fill()
            local list, wide = rows(), 150
            for i = 1, max(#list, #self.rows) do
                local it = list[i]
                self.rows[i] = self.rows[i] or menuRow(i)
                local r = self.rows[i]
                r:SetShown(it ~= nil)
                if it then
                    r.item = it
                    r.name:SetText(it.label)
                    r.note:SetText(it.note or "")
                    T.Color(r.name, it.dead and "faint" or "text")
                    r.box:SetAlpha(it.dead and 0.35 or 1)
                    r.box.on:SetShown(it.on)
                    r.tick:SetShown(it.on)
                    wide = max(wide, r.name:GetStringWidth() + r.note:GetStringWidth() + 80)
                end
            end
            self.panel:SetSize(wide, max(1, #list) * ROW_H + 8)
        end
        menu:SetParent(b)          -- closes with its window, and has its scale
        menu:SetFrameStrata("FULLSCREEN")
        menu.panel:ClearAllPoints()
        menu.panel:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -4)
        menu.owner = b
        menu:Fill()
        menu:Show()
    end, "plain", "choose")
    return b
end

function T.IconButton(parent, glyph, size, onClick, tip, hot)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.back = round(b, "text", 1, 0)
    b.back:SetAlpha(0)
    b.glyph = T.Glyph(b, glyph, 16, "dim")
    b.glyph:SetPoint("CENTER")
    b:SetScript("OnEnter", function(self) fade(self.back, 0.09); T.Color(self.glyph, hot or "text") end)
    b:SetScript("OnLeave", function(self) fade(self.back, 0); T.Color(self.glyph, "dim") end)
    b:SetScript("OnClick", function(self, ...) click(); E.Run("click", onClick, self, ...) end)
    if tip then T.Tip(b, function(_, t) t:AddLine(type(tip) == "function" and tip() or tip, 1, 1, 1, true) end) end
    return b
end

function T.Switch(parent, getter, setter)
    local c = CreateFrame("CheckButton", nil, parent)
    c:SetSize(38, 20)
    c.off = pill(c, 20, "raised", "BACKGROUND", 0)
    c.on = pill(c, 20, "raised", "BACKGROUND", 1)
    T.OnAccent(function(r, g, b) c.on:SetColor({ r, g, b }, 0.9) end)
    c.knob = T.Art(c, "circle", 14, 14, "ARTWORK", 1)
    local function place(p)
        c._hmP = p
        c.on:SetAlpha(p)
        c.knob:ClearAllPoints()
        c.knob:SetPoint("LEFT", 3 + 18 * p, 0)
        local a, z = T.C.faint, T.C.text
        c.knob:SetVertexColor(a[1] + (z[1] - a[1]) * p, a[2] + (z[2] - a[2]) * p, a[3] + (z[3] - a[3]) * p, 1)
    end
    function c:Refresh()
        local v = getter() and true or false
        self:SetChecked(v)
        local to, from = v and 1 or 0, self._hmP
        if from == nil or not self:IsVisible() then place(to)
        elseif from ~= to and self._hmTo ~= to then T.Move(self, 0.16, function(p) place(from + (to - from) * p) end) end
        self._hmTo = to
    end
    c:SetScript("OnClick", function(self)
        click()
        setter(self:GetChecked() and true or false)
        self:Refresh()
    end)
    c:Refresh()
    return c
end

-- One of a few: values = { { value, label }, ... }
function T.Choice(parent, values, cell, getter, setter)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(cell * #values + 4, 28)
    round(f, "well", 0.9, -1)
    edge(f, "bronze", 0.24, 0)
    f.cells = {}
    for i, v in ipairs(values) do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(cell, 24)
        b:SetPoint("LEFT", 2 + (i - 1) * cell, 0)
        b.back = round(b, "accent", 1, 0)
        T.OnAccent(function(r, g, bb) b.back:SetColor({ r, g, bb }, 0.9) end)
        b.text = T.Text(b, "body", "dim", "CENTER")
        b.text:SetPoint("CENTER")
        b.text:SetText(v[2])
        b:SetScript("OnClick", function() click(); setter(v[1]); f:Refresh() end)
        f.cells[i] = b
    end
    function f:Refresh()
        for i, v in ipairs(values) do
            local on = getter() == v[1]
            self.cells[i].back:SetShown(on)
            T.Color(self.cells[i].text, on and "ink" or "dim")
        end
    end
    f:Refresh()
    return f
end

function T.Slider(parent, width, minV, maxV, step, getter, setter, fmt)
    local s = CreateFrame("Slider", nil, parent)
    s:SetSize(width, 20)
    s:SetOrientation("HORIZONTAL")
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    pill(s, 6, "raised", "BACKGROUND", 0)
    s:SetThumbTexture(MEDIA .. "circle")
    local thumb = s:GetThumbTexture()
    thumb:SetSize(16, 16)
    T.Color(thumb, "text")
    local fill = T.Fill(s, "BORDER", "accent", 1)
    fill:SetHeight(4)
    fill:SetPoint("LEFT", 2, 0); fill:SetPoint("RIGHT", thumb, "CENTER")
    T.OnAccent(function(r, g, b) fill:SetVertexColor(r, g, b, 0.9) end)
    s.value = T.Text(s, "strong", "text", "RIGHT")
    s.value:SetPoint("RIGHT", s, "LEFT", -12, 0)
    s:SetScript("OnValueChanged", function(self, v)
        v = floor(v * 100 + 0.5) / 100
        self.value:SetText(fmt(v))
        if self.ready then setter(v) end
    end)
    function s:Refresh()
        self.ready = nil
        self:SetValue(getter())
        self.value:SetText(fmt(getter()))
        self.ready = true
    end
    s:Refresh()
    return s
end

-- A text field. bare: its box only shows under the mouse or while typing.
local fieldFont = 0
function T.Field(parent, width, height, hint, bare)
    local eb = CreateFrame("EditBox", nil, parent)
    eb:SetSize(width, height)
    eb:SetAutoFocus(false)
    if CreateFont then           -- a box without its own font object would share the chat's
        fieldFont = fieldFont + 1
        eb:SetFontObject(CreateFont("Handyman_FieldFont" .. fieldFont))
    else
        eb:SetFontObject(ChatFontNormal)
    end
    track(eb, bare and "sub" or "body")
    T.Color(eb, bare and "dim" or "text")
    eb:SetTextInsets(bare and 6 or 10, bare and 6 or 10, 0, 0)
    eb.back = round(eb, "well", 0.85, -1)
    eb.edge = edge(eb, "bronze", 0.30, 0)
    eb.lit = edge(eb, "accent", 1, 1)
    eb.lit:SetAlpha(0)
    T.OnAccent(function(r, g, b) eb.lit:SetColor({ r, g, b }, 0.9) end)
    if bare then eb.back:SetShown(false); eb.edge:SetShown(false) end
    local function box(self, over)
        if not bare then return end
        local on = over or self:HasFocus() or false
        self.back:SetShown(on); self.edge:SetShown(on)
    end
    eb.hint = T.Text(eb, bare and "sub" or "body", "faint")
    eb.hint:SetPoint("LEFT", bare and 6 or 10, 0)
    eb.hint:SetPoint("RIGHT", bare and -6 or -10, 0)
    eb.hint:SetText(hint or "")
    local function empty(self) self.hint:SetShown(self:GetText() == "" and not self:HasFocus()) end
    eb:SetScript("OnEnter", function(self) box(self, true) end)
    eb:SetScript("OnLeave", function(self) box(self) end)
    eb:SetScript("OnEditFocusGained", function(self) fade(self.lit, 1); box(self); empty(self) end)
    eb:SetScript("OnTextChanged", empty)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    -- save(text) runs when the writing is done
    function eb:OnDone(save)
        self:SetScript("OnEditFocusLost", function(s) save(s:GetText()); fade(s.lit, 0); box(s); empty(s) end)
    end
    eb:OnDone(function() end)
    empty(eb)
    return eb
end

-------------------------------------------------------------------------------
--  Lists and pages that scroll
-------------------------------------------------------------------------------
local function scrollBar(parent)
    local sb = CreateFrame("Slider", nil, parent)
    sb:SetOrientation("VERTICAL")
    sb:SetWidth(8)
    sb:SetMinMaxValues(0, 0)
    sb:SetValue(0)
    sb:SetThumbTexture(WHITE)
    local t = sb:GetThumbTexture()
    t:SetSize(3, 36)
    T.Color(t, "bronze", 0.55)
    return sb
end

-- Rows in one card. rowHeight: a number, or a function of the item.
-- make(parent) -> row; fill(row, item)
function T.List(parent, rowHeight, make, fill)
    local list = T.Card(parent)
    list.rows, list.items, list.offset = {}, {}, 0
    local sb = scrollBar(list)
    sb:SetValueStep(1)
    if sb.SetObeyStepOnDrag then sb:SetObeyStepOnDrag(true) end
    sb:SetPoint("TOPRIGHT", -2, -8)
    sb:SetPoint("BOTTOMRIGHT", -2, 8)

    local function tall(item) return type(rowHeight) == "function" and rowHeight(item) or rowHeight end

    -- how much room all rows need
    function list:Need()
        local h = 4
        for _, item in ipairs(self.items) do h = h + tall(item) end
        return h
    end

    function list:Refresh()
        local room, items = self:GetHeight() - 4, self.items
        -- the last row that can be the first one on screen
        local last, h = #items, 0
        while last > 0 and (last == #items or h + tall(items[last]) <= room) do
            h, last = h + tall(items[last]), last - 1
        end
        self.offset = min(self.offset, last)
        sb.busy = true
        sb:SetMinMaxValues(0, last)
        sb:SetValue(self.offset)
        sb.busy = nil
        sb:SetShown(last > 0)
        local y, i = 0, 1
        while true do
            local item = items[i + self.offset]
            local rh = item and tall(item)
            if not item or i > 1 and y + rh > room then break end
            local row = self.rows[i]
            if not row then
                row = make(self)
                row.rule = T.Line(row, 0.16)
                row.rule:SetPoint("BOTTOMLEFT", row.inset or 14, 0)
                row.rule:SetPoint("BOTTOMRIGHT", -14, 0)
                row:SetPoint("RIGHT", self, "RIGHT", -1, 0)
                self.rows[i] = row
            end
            row:SetHeight(rh)
            row:SetPoint("TOPLEFT", 1, -2 - y)
            row:Show()
            local under = items[i + self.offset + 1]
            y, i = y + rh, i + 1
            row.rule:SetShown(under ~= nil and y + tall(under) <= room)
            fill(row, item)
        end
        for n = i, #self.rows do self.rows[n]:Hide() end
    end
    function list:SetItems(items) self.items = items; self:Refresh() end
    sb:SetScript("OnValueChanged", function(_, v)
        if sb.busy then return end
        list.offset = floor(v + 0.5)
        list:Refresh()
    end)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(self, d) self.offset = max(0, self.offset - d); self:Refresh() end)
    list:SetScript("OnSizeChanged", function(self) self:Refresh() end)
    return list
end

-- Five stars to press. Pressing the one that is set takes the rating back.
function T.Stars(parent, size, getter, setter)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size * 5 + 8, size)
    f.stars = {}
    local function paint(n, sure)
        for i, b in ipairs(f.stars) do
            if i <= n then
                local r, g, bb = T.GetAccent()
                b.glyph:SetVertexColor(r, g, bb, sure and 1 or 0.7)
            else
                T.Color(b.glyph, "raised")
            end
        end
    end
    for i = 1, 5 do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(size + 2, size)
        b:SetPoint("LEFT", (i - 1) * (size + 2), 0)
        b.glyph = T.Glyph(b, "star", size - 2, "raised")
        b.glyph:SetPoint("CENTER")
        b:SetScript("OnClick", function() click(); setter(getter() == i and 0 or i); f:Refresh() end)
        b:SetScript("OnEnter", function() paint(i) end)
        b:SetScript("OnLeave", function() f:Refresh() end)
        T.Tip(b, function(_, t)
            t:AddLine(getter() == i and "Take this rating back" or i == 1 and "1 star" or i .. " stars", 1, 1, 1)
        end)
        f.stars[i] = b
    end
    function f:Refresh() paint(getter(), true) end
    T.OnAccent(function() f:Refresh() end)
    return f
end

-- One star with "4.8 (12)" behind it, right of a piece of text
function T.Score(parent, after)
    local s = { glyph = T.Glyph(parent, "star", 12, "dim"), text = T.Text(parent, "cap", "dim") }
    s.glyph:SetPoint("LEFT", after, "RIGHT", 7, 0)
    s.text:SetPoint("LEFT", s.glyph, "RIGHT", 3, 0)
    T.OnAccent(function(r, g, b) s.glyph:SetVertexColor(r, g, b, 1) end)
    function s:Set(avg, n)
        self.glyph:SetShown(avg ~= nil)
        self.text:SetText(avg and ("%.1f (%d)"):format(avg, n) or "")
    end
    return s
end

-- The light behind a row under the mouse; also counts its buttons
function T.Hover(row, ...)
    row.light = T.Fill(row, "BACKGROUND", "text", 1, 1)
    row.light:SetAllPoints()
    row.light:SetAlpha(0)
    for _, f in ipairs({ row, ... }) do
        f:HookScript("OnEnter", function() fade(row.light, 0.045) end)
        f:HookScript("OnLeave", function() fade(row.light, 0) end)
    end
end

-- A page taller than its window. Build in .body, then call SetTall(height)
function T.Scroll(parent)
    local sf = CreateFrame("ScrollFrame", nil, parent)
    sf.body = CreateFrame("Frame", nil, sf)
    sf.body:SetSize(100, 100)
    sf:SetScrollChild(sf.body)
    local sb = scrollBar(parent)
    sb:SetPoint("TOPLEFT", sf, "TOPRIGHT", 6, 0)
    sb:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", 6, 0)
    sb:SetScript("OnValueChanged", function(_, v) sf:SetVerticalScroll(v) end)
    function sf:SetTall(h)
        self.body:SetSize(self:GetWidth(), h)
        if self.UpdateScrollChildRect then self:UpdateScrollChildRect() end
        self:SetOver(h - self:GetHeight())
    end
    function sf:SetOver(over)              -- how much of it is out of sight
        over = max(0, over)
        sb:SetMinMaxValues(0, over)
        sb:SetShown(over > 0)
        self.over = over
    end
    function sf:To(v) sb:SetValue(max(0, min(self.over or 0, v))) end
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(_, d)
        local from = sb:GetValue()
        local to = max(0, min(sf.over or 0, (sf.to or from) - d * 60))
        sf.to = to
        T.Move(sf, 0.18, function(p) sb:SetValue(from + (to - from) * p); if p >= 1 then sf.to = nil end end)
    end)
    return sf
end

-- A text field of several lines. Place it by its .frame. scrolls: for texts
-- longer than the box. The edit box is then the scroll child itself: inside
-- another frame that scrolls, the game shows no text in it and gives it no clicks.
function T.Area(parent, width, height, hint, scrolls)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, height)
    round(f, "well", 0.85, -1)
    edge(f, "bronze", 0.30, 0)
    local lit = edge(f, "accent", 1, 1)
    lit:SetAlpha(0)
    T.OnAccent(function(r, g, b) lit:SetColor({ r, g, b }, 0.9) end)
    local sf = scrolls and T.Scroll(f)
    if sf then sf:SetPoint("TOPLEFT", 10, -8); sf:SetPoint("BOTTOMRIGHT", -18, 8) end
    local eb = CreateFrame("EditBox", nil, sf or f)
    eb.frame = f
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    if CreateFont then
        fieldFont = fieldFont + 1
        eb:SetFontObject(CreateFont("Handyman_FieldFont" .. fieldFont))
    else
        eb:SetFontObject(ChatFontNormal)
    end
    track(eb, "body")
    T.Color(eb, "text")
    if sf then
        sf.body:Hide()
        sf.body = eb
        eb:SetWidth(width - 28)            -- its height follows the text
        sf:SetScrollChild(eb)
        sf:SetOver(0)
    else
        eb:SetPoint("TOPLEFT", 10, -8); eb:SetPoint("BOTTOMRIGHT", -10, 8)
        eb:SetJustifyV("TOP")
    end
    eb.hint = T.Text(f, "body", "faint")
    eb.hint:SetPoint("TOPLEFT", 10, -8)
    eb.hint:SetText(hint or "")
    eb:SetScript("OnTextChanged", function(self) self.hint:SetShown(self:GetText() == "") end)
    if sf then
        sf:SetScript("OnScrollRangeChanged", function(self, _, y) self:SetOver(y or 0) end)
        eb:SetScript("OnCursorChanged", function(_, _, y, _, h)      -- keeps the line being written in view
            local top, tall, at = -y, sf:GetHeight(), sf:GetVerticalScroll()
            if top < at then sf:To(top) elseif top + h > at + tall then sf:To(top + h - tall) end
        end)
        sf:EnableMouse(true)
        sf:SetScript("OnMouseDown", function() eb:SetFocus() end)
    end
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb:HookScript("OnEditFocusGained", function() fade(lit, 1) end)
    eb:HookScript("OnEditFocusLost", function() fade(lit, 0) end)
    f:EnableMouse(true)
    f:SetScript("OnMouseDown", function() eb:SetFocus() end)
    return eb
end

-------------------------------------------------------------------------------
--  Windows
-------------------------------------------------------------------------------
function T.SavePosition(frame, store)
    local point, _, relPoint, x, y = frame:GetPoint(1)
    if not point then return end
    store.pos = { point = point, relPoint = relPoint, x = floor(x + 0.5), y = floor(y + 0.5) }
end

function T.ApplyPosition(frame, store, defPoint, defX, defY)
    frame:ClearAllPoints()
    local p = store.pos
    if p and p.point then
        frame:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or 0)
    else
        frame:SetPoint(defPoint or "CENTER", UIParent, defPoint or "CENTER", defX or 0, defY or 0)
    end
end

local function unlockMode()
    if not (T.HasEUI() and EllesmereUI.IsUnlockModeActive) then return false end
    local ok, active = pcall(EllesmereUI.IsUnlockModeActive, EllesmereUI)
    return ok and active
end

-- opts: name, width, height, store (.pos), strata, defPoint/defX/defY, corner
-- (size of the corner pieces), escape, secure (holds a secure button)
function T.Window(opts)
    local w = CreateFrame("Frame", opts.name, UIParent)
    w:SetSize(opts.width, opts.height)
    w:SetFrameStrata(opts.strata or "MEDIUM")
    w:SetToplevel(not opts.secure)
    w:SetClampedToScreen(true)
    w:EnableMouse(true)
    w:SetScale(E.P.scale or 1)
    w:Hide()
    w.secure = opts.secure

    T.Slice(w, "shadow", 26, 0.47, "BACKGROUND", -8, 18):SetColor({ 0, 0, 0 }, 0.7)
    w.back = T.Fill(w, "BACKGROUND", "bottom", 1, -7)
    w.back:SetAllPoints()
    w.grain = w:CreateTexture(nil, "BACKGROUND", nil, -6)
    w.grain:SetTexture(MEDIA .. "grain", "REPEAT", "REPEAT")
    w.grain:SetHorizTile(true); w.grain:SetVertTile(true)
    w.grain:SetAllPoints()
    w.grain:SetVertexColor(T.C.bronze[1], T.C.bronze[2], T.C.bronze[3], 0.045)

    -- a dark line, a bronze line, and gold corners
    local top = CreateFrame("Frame", nil, w)
    top:SetAllPoints()
    top:SetFrameLevel(w:GetFrameLevel() + 6)
    for _, l in ipairs({ { 1, "well", 1 }, { 0, "bronze", 0.55 } }) do
        local o = l[1]
        local function side(a, b, vertical)
            local t = T.Fill(top, "BORDER", l[2], l[3], o)
            local function pin(p)
                t:SetPoint(p, w, p, p:find("LEFT") and -o or o, p:find("TOP") and o or -o)
            end
            pin(a); pin(b)
            if vertical then t:SetWidth(1) else t:SetHeight(1) end
        end
        side("TOPLEFT", "TOPRIGHT"); side("BOTTOMLEFT", "BOTTOMRIGHT")
        side("TOPLEFT", "BOTTOMLEFT", true); side("TOPRIGHT", "BOTTOMRIGHT", true)
    end
    local cs = opts.corner or 28
    for p, c in pairs({ TOPLEFT = { 0, 1, 0, 1 }, TOPRIGHT = { 1, 0, 0, 1 }, BOTTOMLEFT = { 0, 1, 1, 0 }, BOTTOMRIGHT = { 1, 0, 1, 0 } }) do
        local t = T.Art(top, "corner", cs, cs, "ARTWORK", 1)
        t:SetTexCoord(c[1], c[2], c[3], c[4])
        t:SetPoint(p)
        T.Color(t, "gold", 0.8)
    end

    w:SetMovable(true)
    function w.Drag(handle)
        handle:EnableMouse(true)
        handle:RegisterForDrag("LeftButton")
        handle:SetScript("OnDragStart", function()
            if unlockMode() or (opts.secure and InCombatLockdown()) then return end
            w.moving = true
            w:StartMoving()
        end)
        handle:SetScript("OnDragStop", function()
            if not w.moving then return end
            w.moving = nil
            w:StopMovingOrSizing()
            T.SavePosition(w, opts.store)
        end)
    end
    w.Drag(w)
    T.ApplyPosition(w, opts.store, opts.defPoint, opts.defX, opts.defY)

    if opts.escape then
        if not (T.HasEUI() and EllesmereUI.RegisterEscapeClose and pcall(EllesmereUI.RegisterEscapeClose, w)) then
            tinsert(UISpecialFrames, opts.name)
        end
    end
    shells[#shells + 1] = w
    gradient(w.back, "VERTICAL", T.C.top, E.P.windowAlpha, T.C.bottom, E.P.windowAlpha)
    return w
end

-- The accent's light lying on a line
function T.Glow(parent, line, width, x)
    local g = T.Art(parent, "glow", width, 34, "BACKGROUND", 3)
    g:SetPoint("BOTTOM", line, "TOPLEFT", x, 0)
    local bright = T.Art(parent, "glow", width, 2, "ARTWORK", 3)
    bright:SetPoint("CENTER", line, "LEFT", x, 0)
    T.OnAccent(function(r, gg, b)
        g:SetVertexColor(r, gg, b, 0.20)
        bright:SetVertexColor(r, gg, b, 0.95)
    end)
end

function T.RefreshLooks()
    local r, g, b = T.GetAccent()
    for _, fn in ipairs(accentHooks) do pcall(fn, r, g, b) end
    for _, w in ipairs(shells) do gradient(w.back, "VERTICAL", T.C.top, E.P.windowAlpha, T.C.bottom, E.P.windowAlpha) end
end

-- Fonts load a little after login, and until then text can stay blank or be
-- measured wrong: set them again, words included.
function T.RefreshFonts()
    for _, fs in ipairs(strings) do
        applyFont(fs)
        if fs.GetText and not fs.HasFocus then
            local t = fs:GetText()
            if t and t ~= "" then fs:SetText(""); fs:SetText(t) end
        end
    end
    for _, b in ipairs(fitted) do b:Fit() end
end

function T.Rescale()
    E.RunOutOfCombat(function()
        for _, w in ipairs(shells) do w:SetScale(E.P.scale or 1) end
    end)
end

E.On("LOGIN", function()
    if T.HasEUI() then
        if EllesmereUI.RegisterSkin then
            pcall(EllesmereUI.RegisterSkin, "Handyman", function(S)
                T.skin = S
                if S.OnLooksChanged then pcall(S.OnLooksChanged, T.RefreshLooks) end
                T.RefreshLooks()
            end)
        end
        if EllesmereUI.RegAccent then
            pcall(EllesmereUI.RegAccent, { type = "callback", fn = function() T.RefreshLooks() end })
        end
        -- the accent and font can change in its options window
        if EllesmereUI.RegisterOnHide then
            pcall(EllesmereUI.RegisterOnHide, EllesmereUI, function() T.RefreshLooks(); T.RefreshFonts() end)
        end
    end
    for _, s in ipairs({ 1, 4, 12 }) do
        C_Timer.After(s, function() T.RefreshLooks(); T.RefreshFonts() end)
    end
end)
