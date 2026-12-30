-------------------------------------------------------------------------------
--  Handyman / Talk.lua
--  Whispers with customers and providers in a window of their own, one tab for
--  each player. The game's own chat still shows them too. Handyman never
--  writes a whisper: the box opens empty, and only Enter in it sends. The one
--  exception is the Thank you button: its click sends K.THANKS.
--  The game's whisper tabs are not opened from here: when an addon does that,
--  the chat window breaks as soon as it meets a protected message.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E
local T = E.Theme

local K = {}
E.Talk = K

local LINES, PEOPLE, TABS = 60, 30, 3
K.THANKS = "Thank you for using my services, good luck, have fun!"
local THANKED = 600       -- seconds their answer to a thank you is no new customer
local TOP, JOB, TALL, SHORT = 41, 134, 420, 300          -- where the job sits, how high it is, and the window with and without it
K.JOB = JOB
local INVITED = 10        -- seconds the button says so after a click
-- [key] = { key, addr, name, class, about, lines = { { mine, text, at } }, at, new, open (has a tab or waits
-- for one), draft, onSent, trying = { text, at }: sent, and the game hasn't said yet that it arrived }
local people = {}
local tabs, parked, current = {}, {}, nil          -- parked: talks with something unfinished and no room for a tab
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
    if l.note then return T.Code("faint") .. l.text .. "|r" end
    local r, g, b = T.GetAccent()
    local who = l.mine and ("|cff%02x%02x%02xYou|r"):format(r * 255, g * 255, b * 255) or ("|cff%s%s|r"):format(E.ClassHex(l.p.class), l.p.name)
    return (T.Code("faint") .. "%s|r %s: %s"):format(date("%H:%M", l.at), who, l.text)
end

local refresh, bring, select
-- I wrote to them, and the game sent it
local function sent(p)
    local fn = p.onSent
    -- the tab is closed and the game never said what became of my whisper: too late now
    if not p.open and not (p.trying and GetTime() - p.trying.at < 10) then fn = nil end
    p.onSent, p.trying = nil, nil
    if fn then fn() end
    refresh()
end

-- note: words of Handyman's own, only in this window
local function add(p, mine, text, note)
    local l = { mine = mine, text = text, at = time(), p = p, note = note }
    p.at = GetTime()
    p.lines[#p.lines + 1] = l
    if #p.lines > LINES then table.remove(p.lines, 1) end
    if not win or not p.open then return end
    if current == p.key and win:IsShown() then win.log:AddMessage(line(l)) elseif not mine and not note then p.new = true end
    refresh()
end

-- Item and spell links stay clickable, so the text is kept as the game sent it
local function heard(mine)
    return function(text, who, _, _, _, _, _, _, _, _, _, guid)
        text, who = E.Str(text), E.Str(who)
        local key = E.char and text and E.Key(who)
        if not key or not mine and E.db.hidden[key] then return end
        local p = person(key, who, E.FullName(who))
        guid = E.Str(guid)
        if guid and not mine then
            local _, c = E.Call(GetPlayerInfoByGUID, guid)
            p.class = E.Str(c) or p.class
        end
        add(p, mine, text)
        if mine then sent(p) end          -- also from the game's own chat
        -- somebody I'm already talking to brings the window back
        if mine or not p.open then return end
        bring(p)
        if E.P.talk and not win:IsShown() then win:Show(); select(key) end
    end
end
E.RegisterEvent("CHAT_MSG_WHISPER", heard(false))
E.RegisterEvent("CHAT_MSG_WHISPER_INFORM", heard(true))

-- "No player named X is currently playing", just after I whispered to X: they didn't
-- get it, so nothing starts, and my words come back if I haven't written others
local gone
E.RegisterEvent("CHAT_MSG_SYSTEM", function(text)
    text = E.Str(text)
    if not text or not ERR_CHAT_PLAYER_NOT_FOUND_S then return end
    gone = gone or "^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%s", "(.+)", 1) .. "$"
    local key = E.Key(text:match(gone))
    local p = key and people[key]
    local try = p and p.trying
    if not try or GetTime() - try.at > 10 then return end
    p.trying, try.lost = nil, true                      -- p.onSent waits for the next try
    if not p.open then p.onSent = nil end
    add(p, false, "Not delivered: " .. p.name .. " is not online.", true)
    if try.thanks then p.thanked = nil refresh() return end          -- those were no words of mine to bring back
    if current == key then
        if win.box:GetText() == "" then win.box:SetText(try.text) end
    elseif p.open and (p.draft or "") == "" then p.draft = try.text end
end)

-------------------------------------------------------------------------------
--  The window
-------------------------------------------------------------------------------
-- What is in the box belongs to the tab it was written in
local function stash()
    local p = people[current or ""]
    if p then p.draft = win.box:GetText() end
end

function select(key)
    stash()
    current = key
    local p = people[key]
    win.box:SetText(p.draft or "")
    p.new = nil
    win.log:Clear()
    for _, l in ipairs(p.lines) do win.log:AddMessage(line(l)) end
    refresh()
end

local function take(list, key)
    for i, k in ipairs(list) do if k == key then return table.remove(list, i) end end
end

-- Nothing written, nothing on its way, nothing unread, and no work or order with them
local function idle(p)
    return not (p.draft or ""):find("%S") and not p.onSent and not p.trying and not p.new
        and not E.Jobs.Find(p.key) and not E.Market.Order(p.key)
end

-- A tab for them. With all taken, an idle talk closes; without an idle one the
-- first of the others waits unseen, with its draft, until there is room or they write.
function bring(p)
    for _, k in ipairs(tabs) do if k == p.key then return end end
    take(parked, p.key)
    if #tabs >= TABS then
        stash()
        local out
        for _, k in ipairs(tabs) do if k ~= current and idle(people[k]) then out = k break end end
        if not out and current and idle(people[current]) and not win:IsShown() then out = current end
        local closes = out ~= nil
        for _, k in ipairs(tabs) do if not out and k ~= current then out = k end end
        take(tabs, out)
        if out == current then current = nil end
        if closes then people[out].open, people[out].draft = nil, nil else parked[#parked + 1] = out end
    end
    tabs[#tabs + 1] = p.key
    p.open = true
    refresh()
end

local function closeTab(key)
    if take(tabs, key) then
        local p = people[key]
        p.open, p.draft = nil, nil
        if not p.trying then p.onSent = nil end          -- one is on its way: the job still starts
    end
    if parked[1] and #tabs < TABS then tabs[#tabs + 1] = table.remove(parked, 1) end
    if current ~= key then refresh() return end
    current = nil
    win.box:SetText("")
    if #tabs == 0 then win:Hide() else select(tabs[1]) end
end

E.On("HIDE", function(key)
    if not people[key] then return end
    take(parked, key)
    if win then closeTab(key) end
    people[key] = nil
end)

-- Everybody I talked to, for Report.lua to leave out
function K.Names()
    local out = {}
    for _, p in pairs(people) do out[#out + 1] = p.name end
    return out
end

local WHY = {
    locked = "The game allows no whispers right now. Your words are still in the box.",
    long = "Too long for one whisper. Shorten it a little.",
}

-- Sends a whisper to them. true, or false: then their tab says why.
local function send(p, text, thanks)
    E.Net.Manual(p.key)
    p.trying = { text = text, at = GetTime(), thanks = thanks }          -- first: the answer can come at once
    local try, ok, why = p.trying, E.Whisper(p.addr, text)
    if ok then return true, try end
    p.trying = nil
    why = thanks and why == "locked" and "The game allows no whispers right now. Try again later." or WHY[why] or "The game did not take it. Try again."
    local was = p.lines[#p.lines]
    if not (was and was.note and was.text == why) then add(p, false, why, true) end
    return false, why
end

-- The Thank you buttons, here and on the popup after a trade: one click, one whisper
function K.Thank(d)
    if d.demo then return false end
    local p = person(d.key, d.addr, d.name)
    if K.Thanked(p.key, INVITED) then return true end          -- a second click
    p.class = d.class or p.class
    p.thanked = GetTime()
    local ok, why = send(p, K.THANKS, true)
    if not ok then
        p.thanked = nil
        if not (win and win:IsShown() and current == p.key) then E.Print("%s", why) end
    end
    refresh()
    E.After(INVITED + 0.1, refresh)
    return ok
end

-- The Invite buttons, here and with the job: what it says, and can it be clicked?
function K.InviteState(key)
    local p = people[key]
    local grouped = E.InGroupWith(key)
    local waits = p and p.invited and GetTime() - p.invited < INVITED
    return grouped and "In group" or waits and "Invited" or "Invite", not grouped and not waits
end
function K.Invite()
    local p = people[current or ""]
    if not p then return end
    p.invited = GetTime()
    E.Jobs.Invite(p)
    refresh()
    E.After(INVITED + 0.1, refresh)
end

-- Where the job card can sit: this window while it is open, and whose tab is on top
function K.Host()
    if win and win:IsShown() and current and E.P.dock then return win, current, -TOP end
end

-- The job card came or went. Without it: their name, and the way to the next customer.
local function layout()
    local docked = E.Bar.Docked()
    win.about:SetShown(not docked)
    win.invite:SetShown(not docked)
    local job = K.Host() and not docked and E.Jobs.Find(current)
    local nextUp = K.Host() and not docked and not job and E.Jobs.Current()
    if nextUp and nextUp.demo then nextUp = nil end
    win.wait:SetShown(job and InCombatLockdown() or false)
    win.next:SetShown(nextUp and true or false)
    if nextUp then win.next:SetLabel("Next customer: " .. nextUp.name) end
    win.log:SetPoint("TOPLEFT", 18, docked and -(TOP + JOB + 8) or (win.wait:IsShown() or nextUp) and -114 or -80)
end
function K.Layout() if win then layout() end end

-- The switch in Settings
function K.Refit()
    if win then win:SetHeight(E.P.dock and TALL or SHORT) end
    E.Bar.Refresh()
end

-- Did I thank them just now?
function K.Thanked(key, sec)
    local p = people[key]
    return p ~= nil and p.thanked ~= nil and GetTime() - p.thanked < (sec or THANKED)
end

local function build()
    win = T.Window({ name = "Handyman_Talk", width = 420, height = E.P.dock and TALL or SHORT, store = E.P.talkWindow, defPoint = "CENTER", defX = 330, defY = -120,
        strata = "HIGH", corner = 22, escape = true })
    win.tabs = {}
    for i = 1, TABS do
        local b = CreateFrame("Button", nil, win.body)
        b:SetSize(90, 30)
        b:SetPoint("TOPLEFT", 12 + (i - 1) * 92, -8)
        b.text = T.Text(b, "strong", "dim")
        b.text:SetPoint("LEFT", 10, 0)
        b.text:SetWidth(72)          -- one anchor and a width: held at both sides it can stay blank
        b.bar = T.Fill(b, "ARTWORK", "accent", 1)
        b.bar:SetHeight(2)
        b.bar:SetPoint("BOTTOMLEFT", 6, 0); b.bar:SetPoint("BOTTOMRIGHT", -6, 0)
        T.OnAccent(function(r, g, bb) b.bar:SetVertexColor(r, g, bb, 1) end)
        b:RegisterForClicks("LeftButtonUp", "MiddleButtonUp")
        b:SetScript("OnClick", function(_, which)
            if which == "MiddleButton" then closeTab(b.key) else select(b.key) end
        end)
        T.Tip(b, function(_, t)
            t:AddLine(people[b.key].name)
            T.TipLine(t, "Middle-click closes this tab.", "faint")
        end)
        b.patron = T.Patron(b)
        b.patron:SetPoint("LEFT", b.text, "RIGHT", 4, 0)
        T.Hover(b)
        win.tabs[i] = b
    end
    win.close = T.IconButton(win.body, "close", 24, function() closeTab(current) end, "Close this talk")
    win.close:SetPoint("TOPRIGHT", -10, -10)
    local l = T.Line(win.body, 0.34)
    l:SetPoint("TOPLEFT", 0, -40); l:SetPoint("TOPRIGHT", 0, -40)
    win.about = T.Text(win.body, "sub", "faint")
    win.about:SetPoint("TOPLEFT", 18, -52)
    win.about:SetWidth(262)
    win.invite = T.Button(win.body, "Invite", 104, 26, K.Invite, "plain", "addplayer")
    win.invite:SetPoint("TOPRIGHT", -14, -46)
    T.Tip(win.invite, function(_, t) T.TipLine(t, "Invite them to your group.", "text", true) end)
    win.wait = T.Text(win.body, "cap", "faint")
    win.wait:SetPoint("TOPLEFT", 18, -86)
    win.wait:SetWidth(384)
    win.wait:SetText("The job and its buttons come back after the fight.")
    win.next = T.Button(win.body, "", nil, 26, function()
        local j = E.Jobs.Current()
        if j then E.Bar.ShowAgain(j) end
    end, "plain")
    win.next:SetPoint("TOPLEFT", 18, -80)
    win:HookScript("OnShow", function() E.Bar.Refresh() end)
    win:HookScript("OnHide", function() E.Bar.Refresh() end)
    win.log = CreateFrame("ScrollingMessageFrame", nil, win.body)
    win.log:SetPoint("TOPLEFT", 18, -80)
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
    win.thanks = T.Button(win.body, "Thank you", 92, 32, function()
        local p = people[current or ""]
        if p then K.Thank(p) end
    end, "plain")
    win.thanks:SetPoint("BOTTOMRIGHT", -18, 14)
    T.Tip(win.thanks, function(_, t)
        t:AddLine("Sends them:")
        T.TipLine(t, K.THANKS, "text", true)
    end)
    win.box = T.Field(win.body, 284, 32, "Write a whisper, Enter sends it")
    win.box:SetPoint("BOTTOMLEFT", 18, 14)
    win.box:SetMaxBytes(256)          -- the game counts bytes, and one more than fits: a whisper takes 255
    -- a whisper leaves from here, and from the Thank you buttons
    win.box:SetScript("OnEnterPressed", function(self)
        local text, p = self:GetText(), people[current or ""]
        if not p or not text:find("%S") then self:ClearFocus() return end
        local ok, try = send(p, text)
        if ok and not try.lost then self:SetText("") end        -- lost: they are not online, and the words stay
    end)
end

function refresh()
    if not win or not win:IsShown() then return end
    local x = 12
    for i, b in ipairs(win.tabs) do
        local p = people[tabs[i] or ""]
        b.key = p and p.key
        b:SetShown(p ~= nil)
        if p then
            b.text:SetText(p.name:match("^%S+"))
            T.Within(b.text, 72)
            T.Color(b.text, (p.key == current or p.new) and "text" or "dim")
            b.bar:SetShown(p.key == current or p.new == true)
            b.bar:SetAlpha(p.key == current and 1 or 0.45)
            -- the tab of a Patron is wider, for the badge
            b:SetWidth(b.patron:Set(p.key) > 0 and 112 or 90)
            b:SetPoint("TOPLEFT", x, -8)
            x = x + b:GetWidth() + 2
        end
    end
    local p = people[current or ""]
    if p then
        local label, on = K.InviteState(p.key)
        win.invite:SetLabel(label)
        win.invite:SetEnabled(on)
        -- not while my first whisper to them is still to be written: that one starts the job
        local thanked = K.Thanked(p.key, INVITED)
        win.thanks:SetLabel(thanked and "Sent" or "Thank you")
        win.thanks:SetEnabled(not thanked and not p.onSent)
        local job = E.Jobs.Find(p.key)
        if job and not job.unclear then p.about = E.Jobs.What(job) end
    end
    win.about:SetText(p and ("|cff%s%s|r%s"):format(E.ClassHex(p.class), p.name, p.about and ", " .. p.about or "") or "")
    E.Bar.Refresh()
end

E.On("JOBS", function() refresh() end)
E.On("PATRON", function() refresh() end)
E.RegisterEvent("GROUP_ROSTER_UPDATE", function() refresh() end)

-- When we last wrote to each other
function K.Last(key)
    local p = people[key]
    for i = p and #p.lines or 0, 1, -1 do if not p.lines[i].note then return p.lines[i].at end end
    return 0
end

-- The last whispers with those I have a job or an order with are still there after a
-- /reload. They are saved with this character, and gone with the job.
local SAVED = 12
E.RegisterEvent("PLAYER_LOGOUT", function()
    if not E.char then return end
    local out = {}
    for key, p in pairs(people) do
        if #p.lines > 0 and (E.Jobs.Find(key) or E.Market.Order(key)) then
            local lines = {}
            for i = #p.lines, 1, -1 do
                local l = p.lines[i]
                if not l.note then table.insert(lines, 1, { mine = l.mine, text = l.text, at = l.at }) end
                if #lines == SAVED then break end
            end
            out[key] = { addr = p.addr, name = p.name, class = p.class, about = p.about, lines = lines }
        end
    end
    E.char.talks = next(out) and out or nil
end)

local function restore()
    local saved = E.char.talks
    E.char.talks = nil
    for key, s in pairs(type(saved) == "table" and saved or {}) do
        if type(s) == "table" and type(s.name) == "string" and type(s.lines) == "table" and (E.Jobs.Find(key) or E.Market.Order(key)) then
            local p = person(key, s.addr, s.name)
            p.class, p.about, p.at = s.class, s.about, GetTime()
            for _, l in ipairs(s.lines) do
                if type(l) == "table" and type(l.text) == "string" and type(l.at) == "number" then
                    p.lines[#p.lines + 1] = { mine = l.mine, text = l.text, at = l.at, p = p }
                end
            end
        end
    end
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
    bring(p)
    win:Show()
    win:Raise()
    p.onSent = onSent or p.onSent
    select(p.key)
    if onSent then win.box:SetFocus() end
end
E.On("LOGIN", restore)
E.On("LOGIN", function() T.OnAccent(function() if current and win:IsShown() then select(current) end end) end)
