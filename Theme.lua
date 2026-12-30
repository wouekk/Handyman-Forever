-------------------------------------------------------------------------------
--  Handyman / Theme.lua
--  The look, and the widgets every window is built from.
--    * dark surfaces, thin lines and small corners, in one of four themes (THEMES);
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

-- The four themes a player can pick from in the settings. Only surfaces, lines
-- and plain text differ; gold, red and the accent are the same in all of them.
local THEMES = {
    gray  = { top = "1F1F20", bottom = "161617", side = "0E0E0F", card = "28282A", raised = "37373A", well = "0B0B0C",
              line = "96969C", corner = "B4B4BA", text = "F3F3F4", dim = "B6B6BA", faint = "919196" },
    black = { top = "0E0E0F", bottom = "080809", side = "030303", card = "171718", raised = "262628", well = "000000",
              line = "85858B", corner = "A2A2A8", text = "F3F3F4", dim = "B0B0B4", faint = "87878C" },
    brown = { top = "1D1813", bottom = "110E0B", side = "0C0A08", card = "261F18", raised = "342B21", well = "0B0907",
              line = "B08A55", corner = "F0C869", text = "F4EFE6", dim = "B9AE9E", faint = "8E8474" },
    blue  = { top = "1A2133", bottom = "121826", side = "0B101B", card = "212A40", raised = "303B57", well = "080C15",
              line = "8491B0", corner = "AEBAD6", text = "F1F4FB", dim = "B3BCD1", faint = "8D98B2" },
}
T.THEMES = { { "brown", "Brown" }, { "gray", "Gray" }, { "black", "Black" }, { "blue", "Blue" } }

-- top, bottom: the window. side: the side column. raised: plain buttons, a switch
-- that is off. well: text fields. line: lines and edges. corner: window corners.
T.C = {
    ink     = hex("1C1408"),  -- words on gold
    gold    = hex("F0C869"),
    red     = hex("F27A6E"),
    accent  = hex("5CC8B4"),  -- only without EllesmereUI
    mark    = hex("B08A55"),  -- the watermark, part of Handyman's own art
}
for name, h in pairs(THEMES.brown) do T.C[name] = hex(h) end

-- name = { size, weight }
local STYLE = {
    hero = { 34, "SemiBold" }, title = { 22, "SemiBold" }, head = { 15, "SemiBold" },
    body = { 13, "Medium" }, strong = { 13, "SemiBold" }, sub = { 12, "Regular" }, cap = { 11, "Regular" },
}

local ICON = {}
for i, n in ipairs({ "work", "shop", "coins", "gear", "close", "check", "addplayer", "choose",
    "shout", "clock", "deal", "tag", "inbox", "swap", "whisper", "wait", "hammer", "wrench", "key", "scroll",
    "bids", "star", "back", "plus", "bug", "pencil", "down", "up", "refresh", "pin", "thumbup", "thumbdown" }) do
    ICON[n] = { ((i - 1) % 8) / 8, floor((i - 1) / 8) / 8 }
end

-- On a Custom Color background: { colour, strength there, strength on our own }
local WHITE_TONE, BLACK_TONE = { 1, 1, 1 }, { 0, 0, 0 }
local TONES = {
    side = { BLACK_TONE, 0.25, 0.62 }, card = { WHITE_TONE, 0.04, 0.92 }, raised = { WHITE_TONE, 0.10, 1 },
    well = { BLACK_TONE, 0.40, 0.85 }, line = { WHITE_TONE, 0.10, 0.34 },
}
-- Signs in one of those colours (a big sign on an empty page) are
-- no surface: they stay strong enough to see
local SIGN = { raised = { WHITE_TONE, 0.22, 1 }, line = { WHITE_TONE, 0.45, 1 } }

T.PAD = 24
local CORNER = 8               -- the piece of a rounded shape that never stretches

local strings, accentHooks, shells, fitted = {}, {}, {}, {}
local painted = {}             -- [texture, text or shape] = { colour, strength }: what a theme or Custom Color changes
local custom = false           -- EllesmereUI's Custom Color background is on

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

-- A text takes a font FAMILY: the game looks at the letters in it and picks the
-- member font for that alphabet, so a Korean, Chinese or Russian name shows on every
-- client. The same way as in EasyPvP and Dropsy. Two rules of this engine: a plain
-- SetFont on a text pins its font for good, so texts only ever get SetFontObject; and
-- a shadow only draws when the font object carries it.
local ALPHABETS = { "roman", "russian", "korean", "simplifiedchinese", "traditionalchinese" }
local GAME_FILES = {
    russian = "Fonts\\FRIZQT___CYR.TTF", korean = "Fonts\\2002.TTF",
    simplifiedchinese = "Fonts\\ARKai_T.ttf", traditionalchinese = "Fonts\\blei00d.TTF",
}
-- the alphabet this client's own language is written in
local OWN = ({ ruRU = "russian", koKR = "korean", zhCN = "simplifiedchinese", zhTW = "traditionalchinese" })[LOCALE]
local families, familyCount = {}, 0

-- Our file over the game's. SetFont can answer false for a file the game has not
-- read yet (fresh start), so T.RefreshFonts asks again until it says yes.
local function dress(f)
    if not f.path or f.loaded then return end
    f.loaded = true
    for _, member in ipairs(f.ours) do
        local ok, answer = pcall(member.SetFont, member, f.path, f.size, "")
        if not ok or answer == false then f.loaded = false end
    end
end

-- own: a number for a text field, which gets a family of its own
local function family(path, size, flat, own)
    if not CreateFontFamily then return nil end
    local key = table.concat({ path or "", size, flat and 1 or 0, own or "" }, "|")
    local f = families[key]
    if f then dress(f) end
    if f ~= nil then return f end
    families[key] = false
    local inter = path and path:find(MEDIA, 1, true) == 1       -- Inter has Cyrillic letters too
    local members, takes = {}, {}
    for i, a in ipairs(ALPHABETS) do
        takes[a] = a == "roman" or a == OWN or a == "russian" and inter
        members[i] = { alphabet = a, height = size, flags = "",
            file = (a == "roman" or a == OWN) and (STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF") or GAME_FILES[a] }
    end
    familyCount = familyCount + 1
    local ok, object = pcall(CreateFontFamily, "Handyman_Font" .. familyCount, members)
    if not (ok and object) then return false end
    f = { object = object, path = path, size = size, ours = {} }
    local function shade(o)
        o:SetShadowOffset(1, -1)
        o:SetShadowColor(0, 0, 0, flat and 0 or 0.5)
    end
    shade(object)
    for _, a in ipairs(ALPHABETS) do
        local member = object:GetFontObjectForAlphabet(a)
        if member then
            shade(member)
            if takes[a] then f.ours[#f.ours + 1] = member end
        end
    end
    dress(f)
    families[key] = f
    return f
end

-- A font object brings its own colour, sides and spacing: what a text had stays
local KEEP = { "TextColor", "JustifyH", "JustifyV", "Spacing" }
local function applyFont(fs)
    local size, path = fs._hmSize, fontFor(fs._hmWeight)
    local f = family(path, size, fs._hmFlat, fs._hmField)
    if not f then                                -- no families: one font for everything
        fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "")
        if path then pcall(fs.SetFont, fs, path, size, "") end
        return
    end
    if fs._hmFont == f then return end
    local had = {}
    for i, k in ipairs(fs._hmFont and KEEP or {}) do
        if fs["Get" .. k] then had[i] = { pcall(fs["Get" .. k], fs) } end
    end
    fs:SetFontObject(f.object)
    fs._hmFont = f
    for i, k in ipairs(KEEP) do
        if had[i] and had[i][1] and had[i][2] ~= nil then pcall(fs["Set" .. k], fs, unpack(had[i], 2)) end
    end
end

-- Dark words on gold carry no shadow
local function flat(fs, on)
    on = on or nil
    if fs._hmFlat == on then return end
    fs._hmFlat = on
    applyFont(fs)
    if not fs._hmFont then fs:SetShadowColor(0, 0, 0, on and 0 or 0.5) end
end

local function track(fs, style)
    local s = STYLE[style] or STYLE.body
    fs._hmSize, fs._hmWeight = s[1], s[2]
    applyFont(fs)
    strings[#strings + 1] = fs
end

function T.Font(obj, style) track(obj, style) end

-- The colour and strength of a surface, on our background or a Custom Color one
local function tone(obj, name, alpha)
    local t = custom and (obj.SetGlyph and SIGN or TONES)[name]
    if t then return t[1], min(1, alpha / t[3] * t[2]) end
    return T.C[name], alpha
end

local function remember(obj, name, alpha)
    if THEMES.brown[name] then
        local p = painted[obj] or {}
        p[1], p[2] = name, alpha
        painted[obj] = p
    else
        painted[obj] = nil
    end
end

-- A theme colour inside a text: T.Code("dim") .. "words|r"
function T.Code(name)
    local c = T.C[name]
    return ("|cff%02x%02x%02x"):format(c[1] * 255 + 0.5, c[2] * 255 + 0.5, c[3] * 255 + 0.5)
end

function T.Color(region, name, alpha)
    alpha = alpha or 1
    remember(region, name, alpha)
    if region:GetObjectType() == "Texture" then
        local c, a = tone(region, name, alpha)
        region:SetVertexColor(c[1], c[2], c[3], a)
    else
        local c = T.C[name]
        region:SetTextColor(c[1], c[2], c[3], alpha)
    end
    return region
end

-- A line of a tooltip, in a theme colour
function T.TipLine(tip, text, name, wrap)
    local c = T.C[name or "text"]
    tip:AddLine(text, c[1], c[2], c[3], wrap)
end

-- Cuts a text with dots where the room ends; a shorter one stays as wide as its
-- words, so what stands behind it follows
function T.Within(fs, room)
    fs:SetWidth(0)
    if fs:GetStringWidth() > room then fs:SetWidth(max(1, floor(room))) end
end

-------------------------------------------------------------------------------
--  Scripts. All of them run through E.Run, so an error reaches the bug report.
-------------------------------------------------------------------------------
local JUST = 0.4               -- a row that changed this short ago takes no click: it was meant for the one before
local ACTS = { OnClick = true, OnEnterPressed = true, OnEditFocusLost = true }
local acted

-- Did the player's own click or typing cause what runs now? Same frame, same cause.
function T.Acted() return acted == GetTime() end

-- Is this in a row of a list that has just become another one, or is gone?
local function justMoved(f)
    for _ = 1, 3 do
        if not f then return false end
        if f._hmGone or f._hmAt and GetTime() - f._hmAt < JUST then return true end
        f = f:GetParent()
    end
    return false
end

function T.On(frame, script, fn)
    frame:SetScript(script, function(self, ...)
        if script == "OnClick" and justMoved(self) then
            if self.Refresh then self:Refresh() end        -- a switch has already turned itself
            return
        end
        if ACTS[script] then acted = GetTime() end
        E.Run(script, fn, self, ...)
    end)
end
local wire = T.On

function T.Hook(frame, script, fn)
    frame:HookScript(script, function(...) E.Run(script, fn, ...) end)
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
        E.Run("move", m.fn, 1 - (1 - p) ^ 3)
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
    remember(t)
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
    local c, a = name, alpha or 1
    if type(name) == "table" then remember(self) else remember(self, name, a); c, a = tone(self, name, a) end
    for _, t in ipairs(self) do t:SetVertexColor(c[1], c[2], c[3], a) end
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

-- A game icon in a thin frame
function T.Icon(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    T.Fill(f, "BACKGROUND", "line", 0.75):SetAllPoints()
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
    if not fs._hmFont then
        fs:SetShadowOffset(1, -1)
        fs:SetShadowColor(0, 0, 0, 0.5)
    end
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
    local t = T.Fill(parent, layer or "BORDER", "line", alpha or 0.18)
    t:SetHeight(1)
    return t
end

function T.Card(parent, colour)
    local f = CreateFrame("Frame", nil, parent)
    f.fill = round(f, colour or "card", 0.92, -2)
    f.edge = edge(f, "line", 0.24, 0)
    return f
end

function T.Tip(frame, fn)
    T.Hook(frame, "OnEnter", function(self)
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
    b.edge = edge(b, "line", 0.3, 0)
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
        self.edge:SetColor("line", dead and k.line * 0.5 or k.line)
        T.Color(self.text, dead and "faint" or k.words)
        if self.glyph then T.Color(self.glyph, dead and "faint" or k.words) end
        flat(self.text, self.kind == "gold" and not dead)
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
    wire(b, "OnClick", function(self, ...) click(); if onClick then onClick(self, ...) end end)
    b:SetScript("OnEnable", function(self) self:SetDead(false) end)
    b:SetScript("OnDisable", function(self) self:SetDead(true) end)
    return b
end

-- The ground of a menu
function T.Panel(f)
    T.Slice(f, "shadow", 26, 0.47, "BACKGROUND", -8, 14):SetColor({ 0, 0, 0 }, 0.7)
    round(f, "bottom", 1, -2)
    round(f, "card", 1, -1)
    edge(f, "line", 0.6, 0)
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
    menu:SetScript("OnHide", function() menu:Hide() end)
    menu.panel = CreateFrame("Frame", nil, menu)
    menu.panel:EnableMouse(true)
    menu.panel:SetClampedToScreen(true)
    T.Panel(menu.panel)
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
    edge(r.box, "line", 0.5, 2)
    r.tick = T.Glyph(r.box, "check", 14, "ink", "OVERLAY")
    r.tick:SetPoint("CENTER")
    r.name = T.Text(r, "body")
    r.name:SetPoint("LEFT", 36, 0)
    r.note = T.Text(r, "cap", "faint", "RIGHT")
    r.note:SetPoint("RIGHT", -10, 0)
    T.Hover(r)
    wire(r, "OnClick", function(self)
        if self.item.dead then return end
        click()
        self.item.click()
        menu:Fill()
    end)
    r:HookScript("OnEnter", function(self)
        if not self.item.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        T.TipLine(GameTooltip, self.item.tip, "text", true)
        GameTooltip:Show()
    end)
    r:HookScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end

-- right: the menu lines up with the right edge of the button
function T.Drop(parent, height, rows, right)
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
        -- on the window itself: it closes with it, has its scale, and no scrolling page cuts it off
        local root = b
        while root:GetParent() and root:GetParent() ~= UIParent do root = root:GetParent() end
        menu:SetParent(root)
        menu.owner = b
        menu:SetFrameStrata("FULLSCREEN")
        menu.panel:ClearAllPoints()
        menu.panel:SetPoint(right and "TOPRIGHT" or "TOPLEFT", b, right and "BOTTOMRIGHT" or "BOTTOMLEFT", 0, -4)
        menu:Fill()
        menu:Show()
    end, "plain", "choose")
    b:HookScript("OnHide", function() if menu and menu.owner == b then menu:Hide() end end)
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
    wire(b, "OnClick", function(self, ...) click(); onClick(self, ...) end)
    if tip then T.Tip(b, function(_, t) T.TipLine(t, type(tip) == "function" and tip() or tip, "text", true) end) end
    return b
end

-- The knob of a switch that is on: dark on a very light accent, or it disappears
local function knobColour()
    local r, g, b = T.GetAccent()
    return 0.2126 * r ^ 2.2 + 0.7152 * g ^ 2.2 + 0.0722 * b ^ 2.2 > 0.6 and "well" or "text"
end

function T.Switch(parent, getter, setter)
    local c = CreateFrame("CheckButton", nil, parent)
    c:SetSize(38, 20)
    c.off = pill(c, 20, "raised", "BACKGROUND", 0)
    c.on = pill(c, 20, "raised", "BACKGROUND", 1)
    T.OnAccent(function(r, g, b) c.on:SetColor({ r, g, b }, 0.9) end)
    c.knob = T.Art(c, "circle", 14, 14, "ARTWORK", 1)
    local function paint()
        local a, z, p = T.C.faint, T.C[knobColour()], c._hmP
        c.knob:SetVertexColor(a[1] + (z[1] - a[1]) * p, a[2] + (z[2] - a[2]) * p, a[3] + (z[3] - a[3]) * p, 1)
    end
    local function place(p)
        c._hmP = p
        c.on:SetAlpha(p)
        c.knob:ClearAllPoints()
        c.knob:SetPoint("LEFT", 3 + 18 * p, 0)
        paint()
    end
    function c:Refresh()
        local v = getter() and true or false
        self:SetChecked(v)
        local to, from = v and 1 or 0, self._hmP
        if from == nil or not self:IsVisible() then place(to)
        elseif from ~= to and self._hmTo ~= to then T.Move(self, 0.16, function(p) place(from + (to - from) * p) end) end
        self._hmTo = to
    end
    wire(c, "OnClick", function(self)
        click()
        E.Run("switch", setter, self:GetChecked() and true or false)
        self:Refresh()
    end)
    c:Refresh()
    T.OnAccent(paint)          -- also runs after a change of theme
    return c
end

-- One of a few: values = { { value, label }, ... }
function T.Choice(parent, values, cell, getter, setter)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(cell * #values + 4, 28)
    round(f, "well", 0.9, -1)
    edge(f, "line", 0.24, 0)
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
        wire(b, "OnClick", function() click(); E.Run("choice", setter, v[1]); f:Refresh() end)
        f.cells[i] = b
    end
    function f:Refresh()
        for i, v in ipairs(values) do
            local on = getter() == v[1]
            self.cells[i].back:SetShown(on)
            T.Color(self.cells[i].text, on and "ink" or "dim")
            flat(self.cells[i].text, on)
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
    wire(s, "OnValueChanged", function(self, v)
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
    -- off: it stands there faint and takes no clicks
    function s:SetOn(on)
        self:EnableMouse(on)
        self:SetAlpha(on and 1 or 0.35)
    end
    s:Refresh()
    return s
end

-- A text field. bare: its box only shows under the mouse or while typing.
-- Its font is its own: a box without one would share the chat's
local fieldFont = 0
local function ownFont(eb)
    fieldFont = fieldFont + 1
    eb._hmField = fieldFont
    if not CreateFontFamily then eb:SetFontObject(CreateFont and CreateFont("Handyman_FieldFont" .. fieldFont) or ChatFontNormal) end
end
function T.Field(parent, width, height, hint, bare)
    local eb = CreateFrame("EditBox", nil, parent)
    eb:SetSize(width, height)
    eb:SetAutoFocus(false)
    ownFont(eb)
    track(eb, bare and "sub" or "body")
    T.Color(eb, bare and "dim" or "text")
    eb:SetTextInsets(bare and 6 or 10, bare and 6 or 10, 0, 0)
    eb.back = round(eb, "well", 0.85, -1)
    eb.edge = edge(eb, "line", 0.30, 0)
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
    -- One anchor and a width: words held at both sides stay blank when they are
    -- written while the window is hidden
    local inset = bare and 6 or 10
    local function room(w) eb.hint:SetWidth(max(1, w - inset * 2)) end
    eb.hint:SetPoint("LEFT", inset, 0)
    room(width)
    local setWidth = eb.SetWidth
    function eb:SetWidth(w) setWidth(self, w); room(w) end
    wire(eb, "OnSizeChanged", function(_, w) room(w) end)
    eb.hint:SetText(hint or "")
    local function empty(self) self.hint:SetShown(self:GetText() == "" and not self:HasFocus()) end
    eb:SetScript("OnEnter", function(self) box(self, true) end)
    eb:SetScript("OnLeave", function(self) box(self) end)
    eb:SetScript("OnEditFocusGained", function(self) fade(self.lit, 1); box(self); empty(self) end)
    eb:SetScript("OnTextChanged", empty)
    wire(eb, "OnEscapePressed", function(self) self:ClearFocus() end)
    wire(eb, "OnEnterPressed", function(self) self:ClearFocus() end)
    wire(eb, "OnHide", function(self) self:ClearFocus() end)      -- what was typed counts when the page closes
    -- save(text) runs when the writing is done
    function eb:OnDone(save)
        wire(self, "OnEditFocusLost", function(s) E.Run("field", save, s:GetText()); fade(s.lit, 0); box(s); empty(s) end)
    end
    eb:OnDone(function() end)
    empty(eb)
    return eb
end

-- A field with a button that empties it, there while something is in it.
-- changed(text) runs on every letter typed and when it is emptied.
function T.Search(parent, width, height, hint, changed)
    local eb = T.Field(parent, width, height, hint)
    eb:SetTextInsets(10, 30, 0, 0)
    eb.clear = T.IconButton(eb, "close", 22, function()
        eb:SetText("")
        E.Run("search", changed, "")
    end, "Clear the search.")
    eb.clear:SetPoint("RIGHT", -4, 0)
    eb.clear:Hide()
    wire(eb, "OnTextChanged", function(self)
        local text = self:GetText()
        self.hint:SetShown(text == "" and not self:HasFocus())
        self.clear:SetShown(text ~= "")
        if self:HasFocus() then changed(text) end
    end)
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
    T.Color(t, "line", 0.55)
    return sb
end

-- Rows in one card. rowHeight: a number, or a function of the item.
-- make(parent) -> row; fill(row, item)
-- idOf(item) -> which item it is, and what of it a click depends on, like its price.
-- With idOf the list keeps calm while the mouse is on it. News from other players
-- then only changes what the rows say, comes in at the bottom, and greys out what
-- is gone; the right order follows when the mouse leaves, or after CALM seconds.
local CALM = 5
function T.List(parent, rowHeight, make, fill, idOf)
    local list = T.Card(parent)
    local waiter = CreateFrame("Frame", nil, list)
    waiter:Hide()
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
            local gone = self.gone and self.gone[item] or nil
            row._hmGone = gone
            row:SetAlpha(gone and 0.4 or 1)
            if idOf then
                local id, detail = idOf(item)
                if self.news and (row._hmId ~= id or row._hmDetail ~= detail) then row._hmAt = GetTime() end
                row._hmId, row._hmDetail = id, detail
            end
            E.Run("row", fill, row, item)
        end
        for n = i, #self.rows do
            local row = self.rows[n]
            row:Hide()
            row._hmId, row._hmDetail = nil, nil
        end
    end

    -- The rows as they stand, with what is new in them; and is that another order?
    local function calm(new)
        local fresh, placed, out, gone = {}, {}, {}, {}
        for _, item in ipairs(new) do fresh[(idOf(item))] = item end
        for _, item in ipairs(list.items) do
            local id = idOf(item)
            if not placed[id] then
                placed[id] = true
                out[#out + 1] = fresh[id] or item
                if not fresh[id] then gone[item] = true end
            end
        end
        for _, item in ipairs(new) do
            -- a .child belongs under its player, so it waits for the right order
            if not placed[idOf(item)] and not item.child then out[#out + 1] = item end
        end
        local moved = #out ~= #new
        for i, item in ipairs(out) do moved = moved or item ~= new[i] end
        return moved, out, gone
    end

    local function pressed() return IsMouseButtonDown ~= nil and IsMouseButtonDown() and list:IsMouseOver() end

    -- live: this is news, not something I just did myself
    function list:SetItems(items, live)
        self.waiting, self.held, self.gone = nil, nil, nil
        waiter:Hide()
        local over, now = self:IsVisible() and self:IsMouseOver(), GetTime()
        if over and pressed() then           -- a click under way hits what it was aimed at
            self.waiting, self.live = items, live
            waiter:Show()
            return
        end
        local moved, rows, gone
        if live and idOf and over and now - (self.since or now) < CALM then moved, rows, gone = calm(items) end
        if moved then
            self.waiting, self.held, self.since = items, true, self.since or now
            items, self.gone = rows, gone
            waiter:Show()
        else
            self.since = nil
        end
        self.items, self.news = items, live or over
        self:Refresh()
        self.news = nil
    end
    waiter:SetScript("OnUpdate", function()
        if pressed() or list.held and list:IsMouseOver() and GetTime() - list.since < CALM then return end
        local items, live = list.waiting, list.live and not list.held
        list.held = nil
        list:SetItems(items, live)
        if list.settled then E.Run("list", list.settled) end
    end)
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

-- A thumb up and a thumb down. Pressing the one that is set takes the vote back.
-- getter() is 1, -1 or 0
function T.Vote(parent, size, getter, setter)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size * 2 + 6, size)
    f.thumbs = {}
    for i, v in ipairs({ 1, -1 }) do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(size, size)
        b:SetPoint("LEFT", (i - 1) * (size + 6), 0)
        b.back = round(b, "raised", 1, 0)
        b.glyph = T.Glyph(b, v > 0 and "thumbup" or "thumbdown", floor(size * 0.62), "faint")
        b.glyph:SetPoint("CENTER")
        wire(b, "OnClick", function() click(); setter(getter() == v and 0 or v); f:Refresh() end)
        b:SetScript("OnEnter", function() if getter() ~= v then T.Color(b.glyph, "text") end end)
        b:SetScript("OnLeave", function() f:Refresh() end)
        T.Tip(b, function(_, t)
            T.TipLine(t, getter() == v and "Take this vote back" or v > 0 and "Thumbs up" or "Thumbs down")
        end)
        f.thumbs[i] = b
    end
    function f:Refresh()
        local now = getter()
        for i, v in ipairs({ 1, -1 }) do
            local b = f.thumbs[i]
            b.back:SetAlpha(now == v and 1 or 0)
            if now ~= v then T.Color(b.glyph, "faint")
            elseif v < 0 then T.Color(b.glyph, "red")
            else
                local r, g, bb = T.GetAccent()
                b.glyph:SetVertexColor(r, g, bb, 1)
            end
        end
    end
    T.OnAccent(function() f:Refresh() end)
    return f
end

-- The picture of a badge, in its own colours (Badges.lua)
function T.SetBadge(texture, tier)
    texture:SetTexture(MEDIA .. "Badges\\" .. E.Badges.TIERS[tier].file)
end

-------------------------------------------------------------------------------
--  Patron badges (Patron.lua) and their sparkles. Only the game's own animations,
--  no OnUpdate. Always gold, whatever the theme. Settings can switch the sparkles off.
-------------------------------------------------------------------------------
local FADE_IN, FADE_OUT = 0.7, 0.9
local GOLD = { { 1, 0.80, 0.36 }, { 1, 0.90, 0.55 } }          -- by rank

local function step(group, kind, order, sec)
    local a = group:CreateAnimation(kind)
    a:SetOrder(order)
    a:SetDuration(sec)
    a:SetSmoothing("IN_OUT")
    return a
end

-- A star that lights up, turns a little and goes out again. wait: seconds before that
-- in every round of cycle seconds, so that several don't light up together
local function twinkle(frame, size, layer)
    local t = frame:CreateTexture(nil, layer or "OVERLAY", nil, 3)
    t:SetTexture(MEDIA .. "sparkle")
    t:SetBlendMode("ADD")
    t:SetSize(size, size)
    t:SetAlpha(0)
    local g = t:CreateAnimationGroup()
    g:SetLooping("REPEAT")
    local first, last = {}, {}
    for i, kind in ipairs({ "Alpha", "Scale", "Rotation" }) do
        first[i], last[i] = step(g, kind, 1, FADE_IN), step(g, kind, 2, FADE_OUT)
    end
    first[1]:SetFromAlpha(0); last[1]:SetToAlpha(0)
    first[2]:SetScaleFrom(0.4, 0.4); first[2]:SetScaleTo(1, 1)
    last[2]:SetScaleFrom(1, 1); last[2]:SetScaleTo(0.5, 0.5)
    first[3]:SetDegrees(20); last[3]:SetDegrees(20)
    t.group = g
    function t:Tune(rank, wait, cycle, peak)
        self:SetVertexColor(GOLD[rank][1], GOLD[rank][2], GOLD[rank][3], 1)
        self:SetAlpha(0)          -- a new colour also resets the alpha
        first[1]:SetToAlpha(peak); last[1]:SetFromAlpha(peak)
        for i = 1, 3 do
            first[i]:SetStartDelay(wait)
            last[i]:SetEndDelay(cycle - wait - FADE_IN - FADE_OUT)
        end
    end
    return t
end

-- Runs the stars of f for a rank: f.stars[i] = { star, wait }. extra: a texture with a
-- .group for Gilded Patrons only. They start again whenever f comes back on screen.
local CYCLE, PEAK = { 5, 3.6 }, { 0.75, 1 }
local function sparkle(f, few, extra)
    local on = 0
    local function run()
        for i, s in ipairs(f.stars) do
            s[1].group:Stop()
            if on == 2 or on == 1 and i <= few then s[1].group:Play() end
        end
        if extra then
            extra.group:Stop()
            if on == 2 then extra.group:Play() end
        end
    end
    f:HookScript("OnShow", function() if on > 0 then run() end end)
    return function(rank)
        rank = E.P.patronSparkles and rank or 0
        if rank == on then return end
        on = rank
        for _, s in ipairs(f.stars) do
            s[1]:SetShown(on > 0)
            if on > 0 then s[1]:Tune(on, s[2] * CYCLE[on], CYCLE[on], PEAK[on]) end
        end
        if extra then extra:SetShown(on == 2) end
        run()
    end
end

function T.SetPatron(texture, rank)
    -- a big picture shown small: "TRILINEAR" keeps it smooth
    texture:SetTexture(MEDIA .. "Badges\\" .. E.Patron.RANKS[rank].file, nil, nil, "TRILINEAR")
end

-- The badge of a Patron, 18 wide unless size says so. :Set(key) shows theirs or hides
-- it and gives the rank
function T.Patron(parent, size)
    size = size or 18
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f.art = f:CreateTexture(nil, "ARTWORK")
    f.art:SetAllPoints()
    -- the light around the edge of a gilded one
    local halo = f:CreateTexture(nil, "BACKGROUND")
    halo:SetTexture(MEDIA .. "halo")
    halo:SetBlendMode("ADD")
    halo:SetPoint("CENTER")
    halo:SetSize(size * 1.7, size * 1.7)
    halo:SetVertexColor(1, 0.80, 0.35, 1)
    halo:SetAlpha(0.3)
    halo.group = halo:CreateAnimationGroup()
    halo.group:SetLooping("REPEAT")
    for i, a in ipairs({ { 0.3, 0.9 }, { 0.9, 0.3 } }) do
        local s = step(halo.group, "Alpha", i, 1.3)
        s:SetFromAlpha(a[1]); s:SetToAlpha(a[2])
    end
    halo:Hide()
    f.stars = {}
    for i, s in ipairs({ { 0.34, 0.30, 0.62, 0 }, { -0.36, -0.24, 0.5, 0.5 }, { -0.30, 0.36, 0.44, 0.27 }, { 0.32, -0.34, 0.5, 0.55 } }) do
        local star = twinkle(f, size * s[3])
        star:SetPoint("CENTER", size * s[1], size * s[2])
        f.stars[i] = { star, s[4] }
    end
    local play = sparkle(f, 2, halo)
    function f:Set(key)
        local rank = E.Patron.Of(key)
        if rank > 0 then T.SetPatron(self.art, rank) end
        play(rank)
        self:SetShown(rank > 0)
        return rank
    end
    f:Hide()
    return f
end

-- A breath of gold on the row or header of a Patron, with a few stars along it.
-- at: { x, y, size } of each star, from the left edge. bare: only the stars.
-- :Set(rank), 0 for none
function T.Shine(parent, at, bare)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints()
    f:SetFrameLevel(parent:GetFrameLevel())
    local wash = T.Fill(f, "BACKGROUND", "gold", 1, 1)
    wash:SetPoint("TOPLEFT", 3, -2); wash:SetPoint("BOTTOMRIGHT", -3, 2)
    wash:SetShown(not bare)
    f.stars = {}
    for i, s in ipairs(at) do
        local star = twinkle(f, s[3], "BACKGROUND")
        star:SetPoint("CENTER", f, "LEFT", s[1], s[2])
        f.stars[i] = { star, ((i - 1) * 0.29 + 0.12) % 0.6 }
    end
    local play = sparkle(f, 2)
    function f:Set(rank)
        if rank > 0 then gradient(wash, "HORIZONTAL", T.C.gold, rank == 2 and 0.10 or 0.05, T.C.gold, 0) end
        play(rank)
        self:SetShown(rank > 0 and E.P.patronSparkles)
    end
    f:Hide()
    return f
end

-- Right of a piece of text: the badge of somebody who does services, or for a
-- customer a thumb with "92% (12)" behind it
function T.Score(parent, after)
    local s = { art = parent:CreateTexture(nil, "ARTWORK"), glyph = T.Glyph(parent, "thumbup", 12, "dim"), text = T.Text(parent, "cap", "dim") }
    s.art:SetSize(22, 22)
    s.art:SetPoint("LEFT", after, "RIGHT", 5, 0)
    s.glyph:SetPoint("LEFT", after, "RIGHT", 7, 0)
    s.text:SetPoint("LEFT", s.glyph, "RIGHT", 3, 0)
    s.patron = T.Patron(parent)
    -- right of the badge, or of the name; the thumb comes after it
    local function patron(key)
        local rank = s.patron:Set(key)
        s.patron:SetPoint("LEFT", s.art:IsShown() and s.art or after, "RIGHT", s.art:IsShown() and 2 or 5, 0)
        s.glyph:SetPoint("LEFT", after, "RIGHT", rank > 0 and 28 or 7, 0)
    end
    -- key: whose it is, for the Patron badge beside it
    function s:Set(tier, key)
        if tier then T.SetBadge(self.art, tier) end
        self.art:SetShown(tier ~= nil)
        self.glyph:Hide()
        self.text:SetText("")
        patron(key)
    end
    function s:Votes(up, down, key)
        self.art:Hide()
        self.glyph:SetShown(up + down > 0)
        self.text:SetText(up + down > 0 and ("%d%% (%d)"):format(floor(100 * up / (up + down)), up + down) or "")
        patron(key)
    end
    function s:Width()
        local gold = self.patron:IsShown()
        if self.art:IsShown() then return gold and 47 or 27 end
        return (gold and 23 or 0) + (self.glyph:IsShown() and 22 + self.text:GetStringWidth() or 0)
    end
    s:Set(nil)
    return s
end

-- The light behind a row under the mouse; also counts its buttons
function T.Hover(row, ...)
    row.light = T.Fill(row, "BACKGROUND", "text", 1, 1)
    row.light:SetAllPoints()
    row.light:SetAlpha(0)
    row.light._hmA = 0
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
    edge(f, "line", 0.30, 0)
    local lit = edge(f, "accent", 1, 1)
    lit:SetAlpha(0)
    T.OnAccent(function(r, g, b) lit:SetColor({ r, g, b }, 0.9) end)
    local sf = scrolls and T.Scroll(f)
    if sf then sf:SetPoint("TOPLEFT", 10, -8); sf:SetPoint("BOTTOMRIGHT", -18, 8) end
    local eb = CreateFrame("EditBox", nil, sf or f)
    eb.frame = f
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    ownFont(eb)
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
    store.pos = { point = point, relPoint = relPoint, x = floor(x + 0.5), y = floor(y + 0.5), scale = frame:GetScale() }
end

function T.ApplyPosition(frame, store, defPoint, defX, defY)
    frame:ClearAllPoints()
    local p = store.pos
    if p and p.point then
        -- the game counts a distance in the window's own size, so another size needs other numbers
        local f = (p.scale or frame:GetScale()) / frame:GetScale()
        frame:SetPoint(p.point, UIParent, p.relPoint or p.point, (p.x or 0) * f, (p.y or 0) * f)
    else
        frame:SetPoint(defPoint or "CENTER", UIParent, defPoint or "CENTER", defX or 0, defY or 0)
    end
end

local function unlockMode()
    if not (T.HasEUI() and EllesmereUI.IsUnlockModeActive) then return false end
    local ok, active = pcall(EllesmereUI.IsUnlockModeActive, EllesmereUI)
    return ok and active
end

local function paintWindow(w)
    if custom and not w.shelled then
        w.shelled = pcall(T.skin.Shell, w.shell, { noTopBar = true, noBorder = true })
    end
    local theirs = custom and w.shelled or false
    w.shell:SetShown(theirs and not w.bare)
    w.metal:SetShown(not theirs and not w.bare)
    gradient(w.back, "VERTICAL", T.C.top, E.P.windowAlpha, T.C.bottom, E.P.windowAlpha)
end

-- opts: name, width, height, store (.pos), strata, defPoint/defX/defY, corner
-- (size of the corner pieces), escape, secure (holds a secure button).
-- Everything in the window goes on its .body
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

    -- From the bottom up, each on a level of its own so nothing covers the words:
    -- the shadow; EllesmereUI's background (an empty frame, because its shell
    -- fades whatever sits on the frame it gets) or our own metal; the content.
    local shadow = T.Slice(w, "shadow", 26, 0.47, "BACKGROUND", -8, 18):SetColor({ 0, 0, 0 }, 0.7)
    local function layer(above)
        local f = CreateFrame("Frame", nil, w)
        f:SetAllPoints()
        f:SetFrameLevel(w:GetFrameLevel() + above)
        return f
    end
    w.shell, w.metal, w.body = layer(1), layer(1), layer(2)
    w.shell:Hide()
    w.back = T.Fill(w.metal, "BACKGROUND", "bottom", 1, -7)
    w.back:SetAllPoints()
    w.grain = w.metal:CreateTexture(nil, "BACKGROUND", nil, -6)
    w.grain:SetTexture(MEDIA .. "grain", "REPEAT", "REPEAT")
    w.grain:SetHorizTile(true); w.grain:SetVertTile(true)
    w.grain:SetAllPoints()
    T.Color(w.grain, "line", 0.045)

    -- a dark line, a light line, and the corners
    local top = CreateFrame("Frame", nil, w)
    top:SetAllPoints()
    top:SetFrameLevel(w:GetFrameLevel() + 8)
    for _, l in ipairs({ { 1, "well", 1 }, { 0, "line", 0.55 } }) do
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
        T.Color(t, "corner", 0.8)
    end

    -- Without its own ground and edge, for a window that sits in another one (w.host):
    -- dragging it then moves that one
    function w.SetBare(on)
        w.bare = on or nil
        shadow:SetShown(not on)
        top:SetShown(not on)
        paintWindow(w)
    end

    w:SetMovable(true)
    function w.Drop()
        if not w.moving then return end
        w.moving = nil
        w:StopMovingOrSizing()
        T.SavePosition(w, opts.store)
    end
    function w.Drag(handle)
        handle:EnableMouse(true)
        handle:RegisterForDrag("LeftButton")
        wire(handle, "OnDragStart", function()
            if unlockMode() or (opts.secure and InCombatLockdown()) then return end
            local m = w.host or w
            m.moving = true
            m:StartMoving()
        end)
        wire(handle, "OnDragStop", function() (w.host or w).Drop() end)
    end
    w.Drag(w)
    T.ApplyPosition(w, opts.store, opts.defPoint, opts.defX, opts.defY)

    if opts.escape then
        if not (T.HasEUI() and EllesmereUI.RegisterEscapeClose and pcall(EllesmereUI.RegisterEscapeClose, w)) then
            tinsert(UISpecialFrames, opts.name)
        end
    end
    shells[#shells + 1] = w
    paintWindow(w)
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

-- Does EllesmereUI paint our windows? Only with a Custom Color background.
local function customColour()
    local S = T.skin
    if not (S and T.HasEUI() and S.Shell and S.GetStyle) then return false end
    local ok, on = pcall(S.IsEnabled)
    local ok2, style = pcall(S.GetStyle)
    return ok and on and ok2 and style == "modern" or false
end

-- Paints again what was painted by colour name. What is faded in or out stays so.
local function repaint(only)
    for obj, p in pairs(painted) do
        if not only or only[p[1]] then
            if obj.SetColor then obj:SetColor(p[1], p[2])
            else
                T.Color(obj, p[1], p[2])
                if obj._hmA then obj:SetAlpha(obj._hmA) end    -- a new colour also resets the alpha
            end
        end
    end
end

-- Another theme: new values in the same tables, then everything painted with one
-- of them is painted again.
local themed = "brown"
local function useTheme()
    local name = THEMES[E.P.theme] and E.P.theme or "brown"
    if name == themed then return false end
    themed = name
    for key, h in pairs(THEMES[name]) do
        local c, new = T.C[key], hex(h)
        c[1], c[2], c[3] = new[1], new[2], new[3]
    end
    repaint()
    return true
end

-- EllesmereUI's Custom Color paints our windows
function T.IsCustom() return custom end

function T.RefreshLooks()
    if not E.P then return end
    local was = custom
    custom = customColour()
    if custom ~= was then repaint(TONES) end
    local other = useTheme()
    local r, g, b = T.GetAccent()
    for _, fn in ipairs(accentHooks) do E.Run("looks", fn, r, g, b) end
    for _, w in ipairs(shells) do paintWindow(w) end
    if other or custom ~= was then E.Fire("LOOKS_CHANGED") end         -- texts with a colour inside are written again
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
    E.Fire("LOOKS_CHANGED")                            -- other letters need other room
end

-- Another size: every window stays where it is
local function rescale()
    local to = E.P.scale or 1
    for _, w in ipairs(shells) do
        local from, point, rel, relPoint, x, y = w:GetScale(), w:GetPoint(1)
        w:SetScale(to)
        if point and not w.host then w:SetPoint(point, rel, relPoint, x * from / to, y * from / to) end
    end
end
function T.Rescale() E.RunOutOfCombat(rescale) end

-- A window with a secure button can't be let go once the fight has begun. This
-- event comes just before that.
E.RegisterEvent("PLAYER_REGEN_DISABLED", function()
    for _, w in ipairs(shells) do if w.secure then w.Drop() end end
end)

E.On("LOGIN", function()
    for _, store in pairs(E.P) do                      -- places saved until 0.15.1 don't say at which size
        if type(store) == "table" and type(store.pos) == "table" then store.pos.scale = store.pos.scale or E.P.scale end
    end
    T.RefreshLooks()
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
        E.After(s, function() T.RefreshLooks(); T.RefreshFonts() end)
    end
end)
