-------------------------------------------------------------------------------
--  Handyman / Talk.lua
--  Whispers with customers and providers in a window of their own, one tab for
--  each player. The game's own chat still shows them too. Handyman never
--  writes a whisper: the box opens empty, and only Enter in it sends.
--  The game's whisper tabs are not opened from here: when an addon does that,
--  the chat window breaks as soon as it meets a protected message.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E
local T = E.Theme

local K = {}
E.Talk = K

local LINES, PEOPLE, TABS = 60, 30, 3
local people = {}          -- [key] = { key, addr, name, class, about, lines = { { mine, text, at } }, at, new }
local tabs, current = {}, nil
local win

local function person(key, addr, name)
    local p = people[key]
    if not p then
        local n, oldest = 0, nil
        for k, v in pairs(people) do
            n = n + 1
            if not v.open and (not oldest or v.at < people[oldest].at) then oldest = k end
        end
        if n >= PEOPLE and oldest then people[oldest] = nil end
        p = { key = key, name = name, lines = {}, at = 0 }
        people[key] = p
    end
    p.addr = addr or p.addr
    return p
end

local function line(l)
    local r, g, b = T.GetAccent()
    local who = l.mine and ("|cff%02x%02x%02xYou|r"):format(r * 255, g * 255, b * 255) or ("|cff%s%s|r"):format(E.ClassHex(l.p.class), l.p.name)
    return ("|cff8e8474%s|r %s: %s"):format(date("%H:%M", l.at), who, l.text)
end

local refresh
-- I wrote to them
local function sent(p)
    local fn = p.onSent
    p.onSent = nil
    if fn then fn() end
end

local function add(p, mine, text)
    local l = { mine = mine, text = text, at = time(), p = p }
    p.at = GetTime()
    p.lines[#p.lines + 1] = l
    if #p.lines > LINES then table.remove(p.lines, 1) end
    if not win or not p.open then return end
    if current == p.key and win:IsShown() then win.log:AddMessage(line(l)) else p.new = not mine end
    refresh()
end

-- Item and spell links stay clickable, so the text is kept as the game sent it
local function heard(mine)
    return function(text, who, _, _, _, _, _, _, _, _, _, guid)
        text, who = E.Str(text), E.Str(who)
        local key = E.char and text and E.Key(who)
        if not key or E.db.hidden[key] then return end
        local p = person(key, who, E.FullName(who))
        guid = E.Str(guid)
        if guid and not mine then
            local _, c = E.Call(GetPlayerInfoByGUID, guid)
            p.class = E.Str(c) or p.class
        end
        add(p, mine, text)
        if mine then sent(p) end          -- also from the game's own chat
        -- somebody I'm already talking to brings the window back
        if not mine and p.open and E.P.talk and win and not win:IsShown() then win:Show(); refresh() end
    end
end
E.RegisterEvent("CHAT_MSG_WHISPER", heard(false))
E.RegisterEvent("CHAT_MSG_WHISPER_INFORM", heard(true))

-------------------------------------------------------------------------------
--  The window
-------------------------------------------------------------------------------
-- What is in the box belongs to the tab it was written in
local function stash()
    local p = people[current or ""]
    if p then p.draft = win.box:GetText() end
end

local function select(key)
    stash()
    current = key
    local p = people[key]
    win.box:SetText(p.draft or "")
    p.new = nil
    win.log:Clear()
    for _, l in ipairs(p.lines) do win.log:AddMessage(line(l)) end
    refresh()
end

local function closeTab(key)
    for i, k in ipairs(tabs) do
        if k == key then
            table.remove(tabs, i)
            local p = people[k]
            p.open, p.draft, p.onSent = nil, nil, nil
            break
        end
    end
    if current ~= key then refresh() return end
    current = nil
    win.box:SetText("")
    if #tabs == 0 then win:Hide() else select(tabs[1]) end
end

local function build()
    win = T.Window({ name = "Handyman_Talk", width = 420, height = 300, store = E.P.talkWindow, defPoint = "CENTER", defX = 330, defY = -120,
        strata = "HIGH", corner = 22, escape = true })
    win.tabs = {}
    for i = 1, TABS do
        local b = CreateFrame("Button", nil, win)
        b:SetSize(90, 30)
        b:SetPoint("TOPLEFT", 12 + (i - 1) * 92, -8)
        b.text = T.Text(b, "strong", "dim")
        b.text:SetPoint("LEFT", 10, 0); b.text:SetPoint("RIGHT", -8, 0)
        b.bar = T.Fill(b, "ARTWORK", "accent", 1)
        b.bar:SetHeight(2)
        b.bar:SetPoint("BOTTOMLEFT", 6, 0); b.bar:SetPoint("BOTTOMRIGHT", -6, 0)
        T.OnAccent(function(r, g, bb) b.bar:SetVertexColor(r, g, bb, 1) end)
        b:RegisterForClicks("LeftButtonUp", "MiddleButtonUp")
        b:SetScript("OnClick", function(_, which)
            if which == "MiddleButton" then closeTab(b.key) else select(b.key) end
        end)
        T.Hover(b)
        T.Tip(b, function(_, t)
            t:AddLine(people[b.key].name)
            t:AddLine("Middle-click closes this tab.", 0.6, 0.56, 0.5)
        end)
        win.tabs[i] = b
    end
    win.close = T.IconButton(win, "close", 24, function() closeTab(current) end, "Close this talk")
    win.close:SetPoint("TOPRIGHT", -10, -10)
    win.invite = T.IconButton(win, "addplayer", 24, function() E.Jobs.Invite(people[current]) end, "Invite them to your group.")
    win.invite:SetPoint("RIGHT", win.close, "LEFT", -2, 0)
    local l = T.Line(win, 0.34)
    l:SetPoint("TOPLEFT", 0, -40); l:SetPoint("TOPRIGHT", 0, -40)
    win.about = T.Text(win, "sub", "faint")
    win.about:SetPoint("TOPLEFT", 18, -50)
    win.about:SetWidth(380)
    win.log = CreateFrame("ScrollingMessageFrame", nil, win)
    win.log:SetPoint("TOPLEFT", 18, -72)
    win.log:SetPoint("BOTTOMRIGHT", -18, 56)
    T.Font(win.log, "body")
    win.log:SetJustifyH("LEFT")
    win.log:SetFading(false)
    win.log:SetMaxLines(LINES)
    win.log:SetIndentedWordWrap(false)
    win.log:SetHyperlinksEnabled(true)
    win.log:SetScript("OnHyperlinkClick", function(_, link, text, button) E.Call(SetItemRef, link, text, button) end)
    win.log:EnableMouseWheel(true)
    win.log:SetScript("OnMouseWheel", function(self, d) if d > 0 then self:ScrollUp() else self:ScrollDown() end end)
    win.box = T.Field(win, 384, 32, "Write a whisper, Enter sends it")
    win.box:SetPoint("BOTTOMLEFT", 18, 14)
    win.box:SetMaxLetters(240)
    -- the only place a whisper leaves from
    win.box:SetScript("OnEnterPressed", function(self)
        local text, p = self:GetText(), people[current or ""]
        if not p or not text:find("%S") then self:ClearFocus() return end
        E.Whisper(p.addr, text)
        self:SetText("")
        sent(p)
    end)
end

function refresh()
    if not win or not win:IsShown() then return end
    for i, b in ipairs(win.tabs) do
        local p = people[tabs[i] or ""]
        b.key = p and p.key
        b:SetShown(p ~= nil)
        if p then
            b.text:SetText(p.name:match("^%S+"))
            T.Color(b.text, (p.key == current or p.new) and "text" or "dim")
            b.bar:SetShown(p.key == current or p.new == true)
            b.bar:SetAlpha(p.key == current and 1 or 0.45)
        end
    end
    local p = people[current or ""]
    win.about:SetText(p and ("|cff%s%s|r%s"):format(E.ClassHex(p.class), p.name, p.about and ", " .. p.about or "") or "")
end

-- d: a customer, job, order or bid. about: what it is about. onSent: the box is
-- ready for me to write, and this runs once I sent them something.
function K.Open(d, about, onSent)
    if d.demo then return end
    if not win then build() end
    local p = person(d.key, d.addr, d.name)
    p.class, p.about = d.class or p.class, about or p.about
    -- a customer whose line came before this window knew them
    if #p.lines == 0 and d.whisper and d.text then p.lines[1] = { text = d.text, at = d.at or time(), p = p } end
    if not p.open then
        if #tabs >= TABS then closeTab(tabs[1]) end
        tabs[#tabs + 1] = p.key
        p.open = true
    end
    win:Show()
    win:Raise()
    p.onSent = onSent or p.onSent
    select(p.key)
    if onSent then win.box:SetFocus() end
end
E.On("LOGIN", function() T.OnAccent(function() if current and win:IsShown() then select(current) end end) end)
