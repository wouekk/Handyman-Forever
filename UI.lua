-------------------------------------------------------------------------------
--  Handyman / UI.lua
--  The main window. A side column (pages, open or closed, today's gold) and
--  five pages: Market (MarketPage.lua), Post offer, My services, History, Settings. One question per page.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E
local T, S, O, J, R, L = E.Theme, E.Services, E.Offer, E.Jobs, E.Reader, E.Places

local UI = {}
E.UI = UI

local W, H, SIDE, HEAD, PAD = 760, 560, 184, 78, T.PAD
local INNER = W - SIDE - PAD * 2
UI.INNER = INNER

local win, side, current = nil, {}, "market"
local pages = {}

-------------------------------------------------------------------------------
--  Post offer: the next thing to do, and my customers
-------------------------------------------------------------------------------
local work = {}

-- Jobs first, then whispers, then public chat, newest first
function UI.Rows()
    local rows = {}
    for i, j in ipairs(J.List()) do rows[#rows + 1] = { job = j, sort = 3, at = -i, id = "job/" .. j.key .. "/" .. j.code } end
    for _, c in pairs(R.wanted) do
        if c.market or S.Offers(c.code) and not J.Find(c.key, c.code) then rows[#rows + 1] = { lead = c, sort = (c.whisper or c.market) and 2 or 1, at = c.at, id = c.id } end
    end
    table.sort(rows, function(a, b)
        if a.sort ~= b.sort then return a.sort > b.sort end
        if a.at ~= b.at then return a.at > b.at end
        return a.id < b.id
    end)
    return rows
end

local WORDS = 254           -- room for the name beside five small buttons
local function customerRow(parent)
    local r = CreateFrame("Button", nil, parent)
    r.inset = 60
    r:RegisterForClicks("RightButtonUp")
    -- a job I took on: the accent, fading to the right
    r.wash = T.Fill(r, "BACKGROUND", "accent", 1, 0)
    r.wash:SetPoint("TOPLEFT", 3, -2); r.wash:SetPoint("BOTTOMRIGHT", -3, 2)
    r.mark = T.Fill(r, "ARTWORK", "accent", 1)
    r.mark:SetPoint("TOPLEFT", 3, -2); r.mark:SetPoint("BOTTOMLEFT", 3, 2)
    r.mark:SetWidth(2)
    T.OnAccent(function(cr, cg, cb)
        T.Gradient(r.wash, "HORIZONTAL", { cr, cg, cb }, 0.16, { cr, cg, cb }, 0)
        r.mark:SetVertexColor(cr, cg, cb, 1)
    end)
    r.icon = T.Icon(r, 34)
    r.icon:SetPoint("LEFT", 14, 0)
    r.name = T.Text(r, "strong")
    r.name:SetPoint("TOPLEFT", 60, -10)
    r.patron = T.Patron(r)
    r.patron:SetPoint("LEFT", r.name, "RIGHT", 5, 0)
    r.shine = T.Shine(r, { { 150, 19, 8 }, { 262, -18, 7 }, { 306, 16, 8 } })
    r.sub = T.Text(r, "sub", "dim")
    r.sub:SetPoint("TOPLEFT", 60, -29)
    r.sub:SetWidth(WORDS)
    r.no = T.IconButton(r, "close", 28, function()
        local lead = r.item.lead
        if lead and IsShiftKeyDown() and R.CanIgnore(lead) then R.Ignore(lead) elseif r.f2 then r.f2() end
    end, nil, "red")
    r.no:SetPoint("RIGHT", -10, 0)
    r.yes = T.Button(r, "", 72, 28, function() if r.f1 then r.f1() end end)
    r.yes:SetPoint("RIGHT", r.no, "LEFT", -4, 0)
    r.show = T.IconButton(r, "hammer", 28, function() E.Bar.ShowAgain(r.item.job) end, "Show the job on screen.")
    r.show:SetPoint("RIGHT", r.yes, "LEFT", -4, 0)
    r.talk = T.IconButton(r, "whisper", 28, function()
        local d = r.item.job or r.item.lead
        E.Talk.Open(d, not d.unclear and J.What(d) or nil)
    end, "Open the whisper window.")
    r.invite = T.IconButton(r, "addplayer", 28, function() J.Invite(r.item.job or r.item.lead) end, "Invite them to your group.")
    r.invite:SetPoint("RIGHT", r.talk, "LEFT", -2, 0)
    T.On(r, "OnClick", function(self)
        if self.item.lead then R.Hide(self.item.lead) end
    end)
    T.Hover(r, r.no, r.yes, r.show, r.talk, r.invite)
    T.Tip(r.no, function(_, t)
        T.TipLine(t, r.item.job and "Drop this job" or "Skip this player")
        if r.item.lead and R.CanIgnore(r.item.lead) then T.TipLine(t, "Shift-click: ignore this message from now on.", "faint") end
    end)
    T.Tip(r.yes, function(_, t)
        T.TipLine(t, r.item.job and "Finished: moves the job and its gold to History." or "Opens a whisper to them. You write it.", "text", true)
    end)
    T.Tip(r, function(self, t)
        local d = self.item.job or self.item.lead
        t:AddLine(d.name)
        if d.text ~= "" then T.TipLine(t, d.text, "text", true) end
        local votes = E.Badges.Votes(E.Votes.Of(d.key, "b"))
        if votes then T.TipLine(t, "As a customer: " .. votes, "dim") end
        if self.item.lead then
            T.TipLine(t, "Right-click: never show this player again.", "faint")
        end
    end)
    return r
end

local function fillCustomer(r, it)
    r.item = it
    local d, job = it.job or it.lead, it.job
    r.wash:SetShown(job and true or false)
    r.mark:SetShown(job and true or false)
    r.show:SetShown(job and true or false)
    r.talk:SetShown(not d.demo)
    r.invite:SetShown(not d.demo and not E.InGroupWith(d.key))
    r.talk:SetPoint("RIGHT", job and r.show or r.yes, "LEFT", -2, 0)
    r.icon:SetTexture(J.Icon(d))
    r.name:SetText(("|cff%s%s|r  %s"):format(E.ClassHex(d.class), d.name, J.What(d)))
    local rank = r.patron:Set(d.key)
    r.shine:Set(rank)
    T.Within(r.name, rank > 0 and WORDS - 23 or WORDS)
    if job then
        r.sub:SetText(d.paid > 0 and ("|cfff0c869Paid " .. E.Money(d.paid) .. "|r") or d.come and J.Where(d) or ("Taken, " .. (d.unclear and "no price yet" or d.price > 0 and E.Money(d.price) or "for a tip")))
        r.yes:SetLabel("Done")
        r.f1, r.f2 = function() J.Done(d) end, function() J.Drop(d) end
    else
        r.sub:SetText((T.Code("faint") .. "%s %s|r  %s"):format(d.won and "Won, " .. E.Money(d.price) or d.market and "Market" or d.whisper and "Whisper" or "Chat", E.Ago(d.at), d.text))
        r.yes:SetLabel("Reply")
        r.f1, r.f2 = function() J.Reply(d) end, function() R.Drop(d) end
    end
end

-- Where I meet customers: with me, or at a place I pick
local function spotMenu()
    local spot, out = L.Spot(), {}
    out[1] = { label = "Where I am", note = "moves with you", on = spot == nil, tip = E.P.onMap and "Players see where you are while you are open for work."
        or "You are not shown on the map (Settings). Players only see your zone.", click = function() L.SetSpot(nil) end }
    if spot then out[2] = { label = L.Name(spot) or "Your meeting point", on = true, click = function() end } end
    local _, x = L.Here()
    out[#out + 1] = { label = "This spot", note = L.HereName(), on = false, dead = not x, tip = "Customers meet you at the spot where you stand now.", click = L.SetHere }
    local pin = L.MapPin()
    out[#out + 1] = { label = "My map pin", note = pin and L.ZoneName(pin.map) or "none", on = false, dead = not pin,
        tip = pin and "Customers meet you at the pin you put on the world map." or "Put a pin on the world map first.",
        click = function() local at = L.MapPin(); if at then L.SetSpot(at) end end }
    return out
end

local function buildWork(page)
    -- the card that always says what to do next
    local hero = T.Card(page)
    hero:SetPoint("TOPLEFT"); hero:SetPoint("TOPRIGHT")
    hero:SetHeight(150)
    local wash = T.Fill(hero, "BORDER", "gold", 1, -3)
    wash:SetPoint("TOPLEFT", 2, -2); wash:SetPoint("BOTTOMRIGHT", -2, 2)
    T.Gradient(wash, "HORIZONTAL", T.C.gold, 0.13, T.C.gold, 0)
    local clip = CreateFrame("Frame", nil, hero)
    clip:SetPoint("TOPLEFT", 1, -1); clip:SetPoint("BOTTOMRIGHT", -1, 1)
    clip:SetClipsChildren(true)
    local mark = T.Color(T.Art(clip, "watermark", 210, 210), "mark", 0.10)
    mark:SetPoint("CENTER", clip, "RIGHT", -92, 0)
    local body = CreateFrame("Frame", nil, hero)
    body:SetAllPoints()
    body:SetFrameLevel(clip:GetFrameLevel() + 1)
    work.title = T.Text(body, "title")
    work.title:SetPoint("TOPLEFT", 18, -16)
    work.line = T.Wrap(T.Text(body, "sub", "dim"), 312, 3)
    work.line:SetPoint("TOPLEFT", 18, -46)
    work.main = T.Button(body, "", 172, 42, function() if work.go then work.go() end end, "gold", "shout")
    work.main:SetPoint("TOPRIGHT", -18, -18)
    work.quiet = T.Button(body, "", 172, 24, function()
        if E.char.open then O.ShowBar(true) else O.SetOpen(true) end
    end, "quiet")
    work.quiet:SetPoint("TOP", work.main, "BOTTOM", 0, -4)
    work.subject = T.Drop(body, 26, O.ServiceMenu)
    work.subject:SetPoint("BOTTOMLEFT", 18, 14)
    T.Tip(work.subject, function(_, t) T.TipLine(t, "What your offer names.", "text", true) end)
    work.place = T.Drop(body, 26, O.PlaceMenu)
    work.place:SetPoint("LEFT", work.subject, "RIGHT", 6, 0)
    T.Tip(work.place, function(_, t) T.TipLine(t, "Where your offer goes. With more than one, each click posts in the next.", "text", true) end)
    work.edit = T.Button(body, "Edit text", nil, 26, function() E.AdvertEdit.Open() end, "plain", "pencil")
    work.edit:SetPoint("LEFT", work.place, "RIGHT", 6, 0)
    T.Tip(work.edit, function(_, t)
        T.TipLine(t, O.Stale((O.Place())) and "What you offer changed after you wrote this text." or "Change your offer before you post it.", "text", true)
    end)
    work.time = T.Fill(body, "ARTWORK", "accent", 1)
    work.time:SetHeight(2)
    work.time:SetPoint("BOTTOMLEFT", 6, 1)
    T.OnAccent(function(r, g, b) work.time:SetVertexColor(r, g, b, 0.9) end)

    local meet = T.Card(page)
    meet:SetPoint("TOPLEFT", 0, -160); meet:SetPoint("TOPRIGHT", 0, -160)
    meet:SetHeight(50)
    T.Glyph(meet, "pin", 18, "dim"):SetPoint("LEFT", 18, 0)
    local ml = T.Text(meet, "strong")
    ml:SetPoint("LEFT", 44, 0)
    ml:SetText("Meet at")
    work.spot = T.Drop(meet, 28, spotMenu)
    work.spot:SetPoint("LEFT", ml, "RIGHT", 10, 0)
    T.Tip(work.spot, function(_, t) T.TipLine(t, "Where customers find you. It shows in your offer on the market and on the map.", "text", true) end)
    work.fee = T.Field(meet, 76, 28, "free")
    work.fee:SetPoint("RIGHT", -14, 0)
    work.fee:SetJustifyH("RIGHT")
    work.fee.hint:SetJustifyH("RIGHT")
    work.fee:SetMaxLetters(14)
    T.Color(work.fee, "gold")
    work.fee:OnDone(function(text)
        if text == work.fee.was then return end
        local v = E.ParseMoney(text)
        if v then L.SetFee(v) else E.Print("Write a price like 1g 50s or 50s, or leave it empty.") end
        UI.Refresh()
    end)
    T.Tip(work.fee, function(_, t) T.TipLine(t, "What you ask for the way, on top of the service.", "text", true) end)
    work.come = T.Switch(meet, function() return L.Fee() ~= nil end, function(v) L.SetCome(v); UI.Refresh() end)
    work.come:SetPoint("RIGHT", -100, 0)
    T.Tip(work.come, function(_, t) T.TipLine(t, "On: customers can also ask you to come to them. They have to wait in an inn or a city.", "text", true) end)
    work.comeText = T.Text(meet, "strong", "text", "RIGHT")
    work.comeText:SetPoint("RIGHT", work.come, "LEFT", -10, 0)
    work.comeText:SetText("I come to you")

    local h = T.Text(page, "head")
    h:SetPoint("TOPLEFT", 2, -230)
    h:SetText("Customers")
    work.count = T.Text(page, "sub", "faint")
    work.count:SetPoint("LEFT", h, "RIGHT", 8, 0)
    local tgt = T.Button(page, "Add my target", nil, 26, J.TakeTarget, "quiet", "addplayer")
    tgt:SetPoint("TOPRIGHT", 0, -225)
    T.Tip(tgt, function(_, t) T.TipLine(t, "Start a job for the player you have targeted.", "text", true) end)

    work.list = T.List(page, 54, customerRow, fillCustomer, function(it) return it.id, it.job and "job" or it.lead.won end)
    work.list.settled = UI.Refresh
    work.list:SetPoint("TOPLEFT", 0, -257)
    work.list:SetPoint("BOTTOMRIGHT", 0, 0)
    work.empty = CreateFrame("Frame", nil, work.list)
    work.empty:SetSize(360, 120)
    work.empty:SetPoint("CENTER", 0, 4)
    local g = T.Glyph(work.empty, "inbox", 32, "line")
    g:SetPoint("TOP")
    work.empty.head = T.Text(work.empty, "head", "text", "CENTER")
    work.empty.head:SetPoint("TOP", 0, -44)
    work.empty.line = T.Wrap(T.Text(work.empty, "sub", "dim", "CENTER"), 340, 3)
    work.empty.line:SetPoint("TOP", 0, -66)
end

local function refreshHero()
    local open, wait, offered = E.char.open, O.Wait(), #S.Offered()
    local place, places = O.Place()
    local text = O.Text(false, place)
    text = O.Shown(text) or text
    local ready = wait == 0
    -- closed: open quietly. Open with the small bar closed: bring it back.
    work.quiet:SetShown(open and not E.P.offerBar or place and offered > 0 and not open and ready)
    work.quiet:SetLabel(open and "Show the small bar" or "Open without posting")
    work.subject:SetShown(offered > 0)
    work.place:SetShown(offered > 0)
    work.edit:SetShown(offered > 0)
    work.edit:SetLabel(O.Stale(place) and "Check text" or "Edit text")
    work.time:SetShown(open and not ready)
    if offered == 0 then
        work.title:SetText("Nothing on offer yet")
        work.line:SetText("Switch on the recipes and services you sell and set a price. Then come back here to post your offer.")
        work.main:SetLabel("Choose services")
        work.go = function() UI.Show("services") end
    elseif not place then
        work.title:SetText(open and "No posting here" or "You are closed")
        work.line:SetText((O.Nowhere()))
        work.main:SetLabel(open and "Post offer" or "Open for work")
        work.go = open and O.Advertise or function() O.SetOpen(true) end
    elseif not open then
        work.title:SetText("You are closed")
        work.line:SetText(text)
        work.main:SetLabel(ready and "Open and post" or "Open for work")
        work.go = ready and O.Advertise or function() O.SetOpen(true) end
    else
        work.title:SetText(ready and (O.Posted() and places > 1 and place.name .. " is next" or "Ready to post") or ("Next post in " .. O.Clock()))
        work.line:SetText(text)
        work.main:SetLabel(ready and O.Label() or "Posted")
        work.go = O.Advertise
        work.time:SetWidth(math.max(1, (INNER - 12) * (1 - wait / O.GAP)))
    end
    local on = not (open and (not ready or offered > 0 and not place))
    if work.main.on ~= on then work.main.on = on; work.main:SetEnabled(on) end
    work.subject:SetLabel(O.Subject())
    work.place:SetLabel(O.PlaceNames())
end

local function refreshMeet()
    local spot, fee = L.Spot(), L.Fee()
    work.spot:SetLabel(spot and (L.Name(spot) or "Your meeting point") or "Where I am")
    T.Within(work.spot.text, 124)
    work.spot:SetWidth(math.min(170, math.ceil(work.spot.text:GetStringWidth()) + 46))
    work.come:Refresh()
    work.fee:SetShown(fee ~= nil)
    work.come:SetPoint("RIGHT", fee and -100 or -14, 0)
    if fee and not work.fee:HasFocus() then
        work.fee.was = fee > 0 and E.Money(fee) or ""
        work.fee:SetText(work.fee.was)
    end
end

local function refreshWork()
    refreshHero()
    refreshMeet()
    local rows = UI.Rows()
    work.list:SetItems(rows, UI.live)
    work.count:SetText(#rows > 0 and #rows or "")
    work.empty:SetShown(#rows == 0 and #work.list.items == 0)
    work.empty.head:SetText(E.char.open and "Waiting for customers" or "No customers yet")
    work.empty.line:SetText(E.char.open and "Players who whisper you show up here, and so does anyone in chat who asks for something you offer."
        or "Open for work, and players who whisper you or ask in chat show up here.")
end

-------------------------------------------------------------------------------
--  History
-------------------------------------------------------------------------------
local log = { bars = {} }
local BAR_H = 74

local function buildLog(page)
    local top = T.Card(page)
    top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT")
    top:SetHeight(138)
    log.today = T.Text(top, "hero", "gold")
    log.today:SetPoint("TOPLEFT", 18, -20)
    log.jobs = T.Text(top, "sub", "dim")
    log.jobs:SetPoint("TOPLEFT", 19, -64)
    log.all = T.Text(top, "sub", "faint")
    log.all:SetPoint("BOTTOMLEFT", 19, 18)
    -- my badge, or a pale one to work for
    log.badge = CreateFrame("Frame", nil, top)
    log.badge:SetSize(52, 52)
    log.badge:SetPoint("TOPRIGHT", -276, -16)
    log.badge.art = log.badge:CreateTexture(nil, "ARTWORK")
    log.badge.art:SetAllPoints()
    log.badge.name = T.Text(log.badge, "cap", "dim", "CENTER")
    log.badge.name:SetPoint("TOP", 0, -56)
    for i = 1, 7 do
        local b = CreateFrame("Frame", nil, top)
        b:SetSize(28, BAR_H + 34)
        b:SetPoint("BOTTOMRIGHT", -18 - (7 - i) * 34, 12)
        b.day = T.Text(b, "cap", "faint", "CENTER")
        b.day:SetPoint("BOTTOM")
        b.rail = T.Fill(b, "BACKGROUND", "raised", 0.45, 1)
        b.rail:SetSize(20, BAR_H)
        b.rail:SetPoint("BOTTOM", 0, 20)
        b.fill = T.Fill(b, "ARTWORK", "accent", 1)
        b.fill:SetWidth(20)
        b.fill:SetPoint("BOTTOM", 0, 20)
        T.OnAccent(function(r, g, bb) b.fill:SetVertexColor(r, g, bb, i == 7 and 1 or 0.55) end)
        b:EnableMouse(true)
        T.Tip(b, function(self, t) t:AddLine(self.name); T.TipLine(t, E.Money(self.paid)) end)
        log.bars[i] = b
    end
    local h = T.Text(page, "head")
    h:SetPoint("TOPLEFT", 2, -158)
    h:SetText("Finished jobs")
    local hint = T.Text(page, "sub", "faint", "RIGHT")
    hint:SetPoint("TOPRIGHT", -2, -160)
    hint:SetText("One vote a day for each Handyman user you traded with")
    log.list = T.List(page, 46, function(parent)
        local r = CreateFrame("Frame", nil, parent)
        r.inset = 52
        r.icon = T.Icon(r, 28)
        r.icon:SetPoint("LEFT", 14, 0)
        r.what = T.Text(r, "strong")
        r.what:SetPoint("TOPLEFT", 52, -7)
        r.what:SetWidth(240)
        r.who = T.Text(r, "cap", "faint")
        r.who:SetPoint("TOPLEFT", 52, -25)
        r.who:SetWidth(240)
        r.vote = T.Vote(r, 26, function() return r.key and E.Votes.Mine(r.key, r.side, r.at) or 0 end, function(v)
            E.Votes.Give(r.key, r.side, v, r.at)
        end)
        r.paid = T.Text(r, "strong", "gold", "RIGHT")
        r.paid:SetPoint("RIGHT", -16, 0)
        r:EnableMouse(true)
        T.Tip(r, function(self, t)
            t:AddLine(self.what:GetText())
            T.TipLine(t, self.full)
            if self.on then T.TipLine(t, "Done on your character " .. self.on .. ".", "dim") end
        end)
        return r
    end, function(r, h2)
        r.icon:SetTexture(S.byCode[h2.code] and S.byCode[h2.code].icon)
        r.what:SetText(h2.what)
        local hired = h2.side == "hire"
        -- a job of another character of mine says so
        local other = h2.by and h2.by ~= E.MyKey() and E.NameOf(h2.by) or nil
        r.who:SetText((hired and "By " or "For ") .. h2.who .. (other and ", on " .. other:match("^%S+") or "") .. ", " .. date("%d %b %H:%M", h2.at))
        r.full, r.on = r.who:GetText(), other
        r.paid:SetText(h2.paid <= 0 and T.Code("faint") .. "no gold|r" or hired and (T.Code("dim") .. "-" .. E.Money(h2.paid) .. "|r") or E.Money(h2.paid))
        -- a long sum moves the thumbs, and the words end before them
        local right = math.max(112, 28 + r.paid:GetStringWidth())
        r.vote:SetPoint("RIGHT", -right, 0)
        r.what:SetWidth(math.min(240, INNER - 2 - 52 - right - 72)); r.who:SetWidth(r.what:GetWidth())
        r.key, r.side, r.at = h2.key, hired and "s" or "b", h2.at
        r.vote:SetShown((h2.by == nil or h2.by == E.MyKey()) and E.Votes.May(r.key, r.side, r.at))
        r.vote:Refresh()
    end, function(h2) return h2 end)
    log.list:SetPoint("TOPLEFT", 0, -186)
    log.list:SetPoint("BOTTOMRIGHT", 0, 0)
    log.none = T.Text(log.list, "sub", "dim", "CENTER")
    log.none:SetPoint("CENTER")
    log.none:SetText("Jobs you finish and services you buy are kept here.")
end

local function jobs(n) return n == 1 and "1 job" or (n .. " jobs") end

local function refreshLog()
    local t, rows, week, best = J.Totals(), {}, J.Week(), 1
    for i = #E.db.history, 1, -1 do rows[#rows + 1] = E.db.history[i] end
    log.today:SetText(t.today > 0 and E.Money(t.today) or "0g")
    log.jobs:SetText("Today, from " .. jobs(t.todayJobs))
    log.all:SetText(("All time %s from %s"):format(E.Money(t.all), jobs(t.jobs)))
    local tier = E.Badges.Of(E.MyKey())
    T.SetBadge(log.badge.art, tier or 1)
    log.badge.art:SetDesaturated(tier == nil)
    log.badge.art:SetAlpha(tier and 1 or 0.35)
    log.badge.name:SetText(tier and E.Badges.TIERS[tier].name or "No badge yet")
    for _, d in ipairs(week) do best = math.max(best, d.paid) end
    for i, b in ipairs(log.bars) do
        local d = week[i]
        b.name, b.paid = i == 7 and "Today" or d.day, d.paid
        b.day:SetText(d.day)
        T.Color(b.day, i == 7 and "text" or "faint")
        b.fill:SetShown(d.paid > 0)
        b.fill:SetHeight(math.max(2, BAR_H * d.paid / best))
    end
    log.list:SetItems(rows, UI.live)
    log.none:SetShown(#rows == 0)
end

-------------------------------------------------------------------------------
--  Settings
-------------------------------------------------------------------------------
local set = {}

-- Everybody I hid, the newest first. A click shows one of them again.
local MOST = 12
local shownAt = 0
local function hiddenMenu()
    local keys, out = {}, {}
    for k in pairs(E.db.hidden) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b)
        local x, y = E.db.hidden[a], E.db.hidden[b]
        if x ~= y then return x > y end
        return a < b
    end)
    for i = 1, math.min(MOST, #keys) do
        local key = keys[i]
        out[i] = { label = E.NameOf(key), note = E.Ago(E.db.hidden[key]), on = true, tip = "Click to show this player again.",
            click = function()
                if GetTime() - shownAt < 0.4 then return end       -- the list moved up: a double click is for one player
                shownAt = GetTime()
                E.db.hidden[key] = nil
                UI.Refresh()
            end }
    end
    if #keys > 1 then
        out[#out + 1] = { label = "Show all " .. #keys .. " again", on = false, click = function() wipe(E.db.hidden); UI.Refresh() end }
    elseif #keys == 0 then
        out[1] = { label = "Nobody is hidden", dead = true, on = false }
    end
    return out
end

-- The messages I ignore, the last seen first. A click lets one of them through again.
local function ignoredMenu()
    local list, out = {}, {}
    for i, e in ipairs(E.db.ignored) do list[i] = e end
    table.sort(list, function(a, b)
        if a.at ~= b.at then return a.at > b.at end
        return a.text < b.text
    end)
    for i = 1, math.min(MOST, #list) do
        local e = list[i]
        out[i] = { label = E.Clean(e.text, 34) .. (#e.text > 34 and "..." or ""), note = E.Ago(e.at), on = true,
            tip = e.text .. "\n\nClick to stop ignoring this message.",
            click = function()
                if GetTime() - shownAt < 0.4 then return end
                shownAt = GetTime()
                for k, other in ipairs(E.db.ignored) do if other == e then table.remove(E.db.ignored, k) break end end
                UI.Refresh()
            end }
    end
    if #list > 1 then
        out[#out + 1] = { label = "Stop ignoring all " .. #list, on = false, click = function() wipe(E.db.ignored); UI.Refresh() end }
    elseif #list == 0 then
        out[1] = { label = "Nothing is ignored", dead = true, on = false }
    end
    return out
end

local function buildSettings(page)
    local sf = T.Scroll(page)
    sf:SetPoint("TOPLEFT"); sf:SetPoint("BOTTOMRIGHT")
    set.scroll = sf
    local y, card, cy = 0, nil, 0

    local function finish()
        if not card then return end
        card.last:Hide()
        card:SetHeight(cy + 2)
        y = y + cy + 2 + 22
    end
    local function group(title)
        finish()
        local h = T.Text(sf.body, "head")
        h:SetPoint("TOPLEFT", 2, -y)
        h:SetText(title)
        y = y + 26
        card = T.Card(sf.body)
        card:SetPoint("TOPLEFT", 0, -y)
        card:SetWidth(INNER)
        cy = 1
    end
    local function row(label, help, tall)
        local r = CreateFrame("Frame", nil, card)
        local h = tall or (help and 54 or 44)
        r:SetPoint("TOPLEFT", 1, -cy)
        r:SetSize(INNER - 2, h)
        local l = T.Text(r, "strong")
        l:SetText(label)
        if help or tall then l:SetPoint("TOPLEFT", 16, -10) else l:SetPoint("LEFT", 16, 0) end
        if help then
            local t = T.Text(r, "cap", "faint")
            t:SetPoint("TOPLEFT", 16, -29)
            t:SetWidth(440)
            t:SetText(help)
        end
        card.last = T.Line(r, 0.16)
        card.last:SetPoint("BOTTOMLEFT", 16, 0); card.last:SetPoint("BOTTOMRIGHT", -14, 0)
        cy = cy + h
        return r
    end
    local function switch(label, help, key, after)
        local r = row(label, help)
        local c = T.Switch(r, function() return E.P[key] end, function(v)
            E.P[key] = v
            if after then after(v) end
            UI.Refresh()
        end)
        c:SetPoint("RIGHT", -16, 0)
        set[#set + 1] = c
    end

    group("Live market")
    switch("Join the live market", "Shares your name, class, zone, place, offers, requests, bids, badges, trades and votes.", "market", function(v) E.Fire("SWITCH_MARKET", v) end)
    switch("Pop up new requests and lower bids", "Requests you can do, and players who bid under you.", "jobPopups")
    switch("Show my zone", nil, "zone", function() E.Fire("PLACE") end)
    switch("Show me on the map", "Where you are, or your meeting point, only while you are open for work.", "onMap", function() E.Fire("PLACE") end)
    switch("Whisper window", "Comes back by itself when a customer writes to you again.", "talk")
    switch("Job in the whisper window", "While that window is open, it has the customer's job and its buttons.", "dock", E.Talk.Refit)

    group("Map pins")
    switch("Show customers in your party", "On the world map and the minimap, wherever they go. They don't need Handyman.", "partyPins", function() E.Fire("PINS") end)
    switch("Show others on the world map", "Players on the live market who offer something. A click opens their offers.", "mapPins", function() E.Fire("OPTIONS_CHANGED") end)
    switch("Show others on the minimap", nil, "miniPins", function() E.Fire("OPTIONS_CHANGED") end)
    local pins = row("Pin size", "For all pins on both maps.")
    local ps = T.Slider(pins, 176, 0.5, 2.5, 0.05, function() return E.P.pinScale end, function(v)
        E.P.pinScale = v
        E.Fire("PINS")
    end, function(v) return math.floor(v * 100 + 0.5) .. "%" end)
    ps:SetPoint("RIGHT", -16, 0)
    set[#set + 1] = ps

    group("Finding customers")
    switch("Read public chat", "Lists players who ask for something you offer.", "readChat")
    switch("Read whispers while open", "Whispers that name your service, and any first whisper soon after you post.", "readWhispers")
    switch("Pop up new customers", nil, "popups")
    switch("Play a sound", nil, "sound")
    switch("Invite new customers by itself", "While open, once per request. Not in combat, in an instance or while you are away.", "autoInvite")
    local hidden = row("Hidden players", "Right-click a customer to hide them for good.")
    set.hidden = T.Drop(hidden, 28, hiddenMenu, true)
    set.hidden:SetPoint("RIGHT", -16, 0)

    local quiet = row("Ignored messages", "Chat messages you ignored in a popup. Saved without the player's name.")
    set.ignored = T.Drop(quiet, 28, ignoredMenu, true)
    set.ignored:SetPoint("RIGHT", -16, 0)

    group("Your offer")
    switch("Link my recipes", "Players click it to see all you make. Open the profession once per login.", "link", O.Changed)
    switch("Small bar on screen", "Shows while you are open, with the Post offer button.", "offerBar", O.RefreshBar)
    switch("Stay open after I log in again", nil, "stayOpen")
    local advert = row("Offer text", "Handyman writes it from your services and prices. You can change it.")
    T.Button(advert, "Edit", 104, 28, function() E.AdvertEdit.Open() end):SetPoint("RIGHT", -16, 0)

    group("Look")
    switch("Show Patron sparkles", "The gold shimmer around Patrons, players who tip well. Off leaves just the badge.", "patronSparkles", function() E.Fire("PATRON") end)
    local size = row("Window size")
    local ch = T.Choice(size, { { 0.85, "Small" }, { 1, "Normal" }, { 1.15, "Large" } }, 72, function() return E.P.scale end, function(v)
        E.P.scale = v
        T.Rescale()
    end)
    ch:SetPoint("RIGHT", -16, 0)
    local theme = row("Theme", T.HasEUI() and "EllesmereUI's Custom Color goes first." or "The colour of the windows.")
    local th = T.Choice(theme, T.THEMES, 60, function() return E.P.theme end, function(v)
        E.P.theme = v
        T.RefreshLooks()
    end)
    th:SetPoint("RIGHT", -16, 0)
    local see = row("Window background")
    local sl = T.Slider(see, 176, 0.4, 1, 0.01, function() return E.P.windowAlpha end, function(v)
        E.P.windowAlpha = v
        T.RefreshLooks()
    end, function(v) return math.floor(v * 100 + 0.5) .. "%" end)
    sl:SetPoint("RIGHT", -16, 0)
    set.back = sl
    see:EnableMouse(true)
    T.Tip(see, function(_, t)
        T.TipLine(t, T.IsCustom() and "EllesmereUI's Custom Color paints the background now, so this does nothing." or "How strong the background of the windows is.", "text", true)
    end)
    if T.HasEUI() then
        switch("Use EllesmereUI's font", "The accent colour always follows EllesmereUI.", "euiFont", T.RefreshFonts)
    end
    local mm = row("Minimap button")
    local c = T.Switch(mm, function() return E.P.minimap.show end, function(v)
        E.P.minimap.show = v
        E.Fire("OPTIONS_CHANGED")
    end)
    c:SetPoint("RIGHT", -16, 0)
    set[#set + 1] = c

    group("Help")
    local bug = row("Report a problem", "Something broken or odd? Write it down and Handyman adds the details.")
    T.Button(bug, "Report", 104, 28, function() E.Report.Open() end):SetPoint("RIGHT", -16, 0)
    finish()
    set.tall = y - 20
end

local function refreshSettings()
    set.scroll:SetTall(set.tall)
    for _, c in ipairs(set) do c:Refresh() end
    local n = 0
    for _ in pairs(E.db.hidden) do n = n + 1 end
    set.hidden:SetLabel(n > 0 and n .. " hidden" or "None")
    local m = #E.db.ignored
    set.ignored:SetLabel(m > 0 and m .. " ignored" or "None")
    set.ignored:SetEnabled(m > 0)
    set.back:SetOn(not T.IsCustom())
    set.hidden:SetEnabled(n > 0)
end

-------------------------------------------------------------------------------
--  Window
-------------------------------------------------------------------------------
local DEF = {
    { "market", "Market", "bids", "", E.MarketPage.Build, E.MarketPage.Refresh },
    { "offer", "Post offer", "work", "Tell chat what you offer, and see your customers below.", buildWork, refreshWork },
    { "services", "My services", "shop", "Switch on what you offer. No price means tips.", E.ServicesPage.Build, E.ServicesPage.Refresh },
    { "log", "History", "coins", "Your gold, your badge, and your finished jobs.", buildLog, refreshLog },
    { "settings", "Settings", "gear", "Changes are saved right away.", buildSettings, refreshSettings },
}

local function navButton(parent, d, y)
    local b = CreateFrame("Button", nil, parent)
    b:SetPoint("TOPLEFT", 1, y); b:SetPoint("TOPRIGHT", -1, y)
    b:SetHeight(40)
    b.wash = T.Fill(b, "BACKGROUND", "accent", 1, 1)
    b.wash:SetAllPoints()
    b.bar = T.Fill(b, "ARTWORK", "accent", 1)
    b.bar:SetPoint("TOPLEFT"); b.bar:SetPoint("BOTTOMLEFT")
    b.bar:SetWidth(3)
    b.glyph = T.Glyph(b, d[3], 18, "dim")
    b.glyph:SetPoint("LEFT", 22, 0)
    b.text = T.Text(b, "body", "dim")
    b.text:SetPoint("LEFT", 52, 0)
    b.text:SetText(d[2])
    T.Hover(b)
    function b:Paint()
        local on = current == d[1]
        self.wash:SetShown(on); self.bar:SetShown(on)
        T.Color(self.text, on and "text" or "dim")
        if on then self.glyph:SetVertexColor(T.GetAccent()) else T.Color(self.glyph, "dim") end
    end
    T.OnAccent(function(r, g, bb)
        T.Gradient(b.wash, "HORIZONTAL", { r, g, bb }, 0.20, { r, g, bb }, 0)
        b.bar:SetVertexColor(r, g, bb, 1)
        b:Paint()
    end)
    T.On(b, "OnClick", function() UI.Show(d[1]) end)
    return b
end

local function buildSide()
    local f = CreateFrame("Frame", nil, win.body)
    f:SetPoint("TOPLEFT"); f:SetPoint("BOTTOMLEFT")
    f:SetWidth(SIDE)
    T.Fill(f, "BACKGROUND", "side", 0.62, -2):SetAllPoints()
    local line = T.Fill(f, "BORDER", "line", 0.28)
    line:SetWidth(1)
    line:SetPoint("TOPRIGHT"); line:SetPoint("BOTTOMRIGHT")
    local logo = T.Color(T.Art(f, "emblem", 34, 34), "gold")
    logo:SetPoint("TOPLEFT", 16, -23)
    local word = T.Color(T.Art(f, "wordmark", 128, 16), "gold")
    word:SetPoint("LEFT", logo, "RIGHT", 9, 0)
    side.nav = {}
    for i, d in ipairs(DEF) do side.nav[d[1]] = navButton(f, d, -HEAD - 14 - (i - 1) * 42) end
    side.badge = T.Text(side.nav.offer, "strong", "text", "RIGHT")
    side.badge:SetPoint("RIGHT", -18, 0)

    local rule = T.Line(f, 0.22)
    rule:SetPoint("BOTTOMLEFT", 16, 92); rule:SetPoint("BOTTOMRIGHT", -16, 92)
    side.state = T.Text(f, "strong")
    side.state:SetPoint("BOTTOMLEFT", 20, 62)
    side.switch = T.Switch(f, function() return E.char.open end, function(v)
        if not O.SetOpen(v) then UI.Show("services") end
    end)
    side.switch:SetPoint("BOTTOMRIGHT", -18, 59)
    local l = T.Text(f, "sub", "faint")
    l:SetPoint("BOTTOMLEFT", 20, 28)
    l:SetText("Today")
    side.today = T.Text(f, "strong", "gold", "RIGHT")
    side.today:SetPoint("BOTTOMRIGHT", -18, 28)
end

local function refreshMe()
    local me, key = win.me, E.MyKey()
    local rank, tier = me.patron:Set(key), E.Badges.Of(key)
    me:SetShown(rank > 0)
    if rank == 0 then return end
    me.shine:Set(rank)
    me.tier:SetShown(tier ~= nil)
    if tier then T.SetBadge(me.tier, tier) end
    me.name:SetPoint("RIGHT", me.patron, "LEFT", tier and -29 or -5, 0)
    local _, class = E.Call(UnitClass, "player")
    me.name:SetText(("|cff%s%s|r"):format(E.ClassHex(E.Str(class)), E.UnitFullName("player") or ""))
    T.Within(me.name, tier and 155 or 178)
end

-- A new Patron badge: a banner over the page for a few seconds. With the window closed
-- it waits until that opens.
local toast
local function buildToast()
    toast = CreateFrame("Frame", nil, win.body)
    toast:SetSize(330, 54)
    toast:SetPoint("TOP", SIDE / 2, -HEAD - 10)
    toast:SetFrameLevel(win.body:GetFrameLevel() + 40)
    T.Slice(toast, "round", 8, 0.25, "BACKGROUND", -4):SetColor({ 0, 0, 0 }, 1)
    local c = T.Card(toast, "raised")
    c:SetAllPoints()
    c.edge:SetColor("gold", 0.8)
    toast.shine = T.Shine(c, { { 120, 19, 9 }, { 215, -18, 8 }, { 300, 14, 9 } })
    toast.patron = T.Patron(c, 34)
    toast.patron:SetPoint("LEFT", 14, 0)
    toast.head = T.Text(c, "head", "gold")
    toast.head:SetPoint("TOPLEFT", 60, -10)
    toast.line = T.Text(c, "sub", "dim")
    toast.line:SetPoint("TOPLEFT", 60, -30)
    toast.line:SetText("Thank you for tipping the artisans of Azeroth.")
    local g = toast:CreateAnimationGroup()
    g:SetToFinalAlpha(true)
    local up, down = g:CreateAnimation("Alpha"), g:CreateAnimation("Alpha")
    up:SetOrder(1); up:SetDuration(0.2); up:SetFromAlpha(0); up:SetToAlpha(1)
    down:SetOrder(2); down:SetStartDelay(5); down:SetDuration(0.4); down:SetFromAlpha(1); down:SetToAlpha(0)
    T.On(g, "OnFinished", function() toast:Hide() end)
    toast.group = g
end
local function dressToast()
    if toast then toast.shine:Set(toast.patron:Set(E.MyKey())) end
end
E.On("PATRON", dressToast)
local function welcome()
    if not UI.IsShown() then return end
    local rank = E.Patron.Of(E.MyKey())
    E.db.patron.unseen = nil
    if rank == 0 then return end          -- it ran out before the window opened
    if not toast then buildToast() end
    toast.head:SetText("You are now a " .. E.Patron.RANKS[rank].name)
    dressToast()
    toast.group:Stop()
    toast:Show()
    toast.group:Play()
end
E.On("PATRON_UP", welcome)

local function refreshSide()
    refreshMe()
    local n = #UI.Rows()
    side.badge:SetText(n > 0 and n or "")
    side.state:SetText(E.char.open and "Open for work" or "Closed")
    T.Color(side.state, E.char.open and "text" or "dim")
    side.switch:Refresh()
    local today = J.Totals().today
    side.today:SetText(today > 0 and E.Money(today) or "0g")
end

local function build()
    win = T.Window({ name = "Handyman_Window", width = W, height = H, store = E.P.window, escape = true })
    win:HookScript("OnHide", function() UI.Stretch(0); win:SetFrameStrata("MEDIUM") end)
    buildSide()
    local head = CreateFrame("Frame", nil, win.body)
    head:SetPoint("TOPLEFT", SIDE, 0); head:SetPoint("TOPRIGHT")
    head:SetHeight(HEAD)
    win.title = T.Text(head, "title")
    win.title:SetPoint("TOPLEFT", PAD, -17)
    win.sub = T.Text(head, "sub", "dim")
    win.sub:SetPoint("TOPLEFT", PAD, -46)
    local line = T.Line(head, 0.34)
    line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT")
    T.Glow(head, line, 300, 120)
    win.close = T.IconButton(head, "close", 30, function() win:Hide() end, nil, "red")
    win.close:SetPoint("TOPRIGHT", -16, -20)
    win.report = T.IconButton(head, "bug", 30, function() E.Report.Open() end, "Report a problem")
    win.report:SetPoint("RIGHT", win.close, "LEFT", -2, 0)
    -- a Patron sees their own name and badges up here
    local me = CreateFrame("Frame", nil, head)
    me:SetSize(210, 28)
    me:SetPoint("RIGHT", win.report, "LEFT", -8, 0)
    me.shine = T.Shine(me, { { 138, 11, 8 }, { 112, -11, 7 }, { 92, 10, 8 } }, true)
    me.patron = T.Patron(me)
    me.patron:SetPoint("RIGHT", -4, 0)
    me.tier = me:CreateTexture(nil, "ARTWORK")
    me.tier:SetSize(22, 22)
    me.tier:SetPoint("RIGHT", me.patron, "LEFT", -2, 0)
    me.name = T.Text(me, "strong", "text", "RIGHT")
    win.me = me
    for _, d in ipairs(DEF) do
        local page = CreateFrame("Frame", nil, win.body)
        page:SetPoint("TOPLEFT", SIDE + PAD, -HEAD - 20)
        page:SetPoint("BOTTOMRIGHT", -PAD, PAD)
        page:Hide()
        d[5](page, INNER)
        pages[d[1]] = page
    end
end

-- The Market list can make the window taller, down to the edge of the screen.
-- Its top stays where it is; back at its own height it returns to its place.
local taller, placed = 0, nil
local function room() return math.max(0, math.floor(UIParent:GetHeight() / win:GetScale()) - 16 - H) end
function UI.Stretched() return taller end
function UI.CanStretch() return taller < room() end
function UI.Stretch(by)
    by = math.max(0, math.min(math.floor(by + 0.5), room()))
    if by == taller then return end
    local store, left, top = E.P.window, win:GetLeft(), win:GetTop()
    if taller == 0 then placed = store.pos end
    taller = by
    if by == 0 and store.pos == placed then
        win:SetHeight(H)
        T.ApplyPosition(win, store)
        return
    end
    if left and top then
        win:ClearAllPoints()
        win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    end
    win:SetHeight(H + by)
    if by == 0 then T.SavePosition(win, store) end          -- moved while it was tall
end

-- In front of the world map, until it closes
function UI.Raise()
    if not win then return end
    win:SetFrameStrata("DIALOG")
    win:Raise()
end

function UI.SetSub(text) win.sub:SetText(text) end

-- The page on screen, nil while the window is closed
function UI.Page() return UI.IsShown() and current or nil end

function UI.IsShown() return win ~= nil and win:IsShown() end

-- UI.live: this refresh brings news from others, so lists under the mouse keep calm
local last, cost = 0, 0            -- when it was drawn, and how many milliseconds it took
local function refresh(live)
    if not UI.IsShown() then return end
    local start = debugprofilestop and debugprofilestop() or 0
    last, UI.live = GetTime(), live
    E.Run("page", refreshSide)
    for _, d in ipairs(DEF) do if d[1] == current then E.Run(current, d[6]) end end
    UI.live = nil
    cost = (debugprofilestop and debugprofilestop() or 0) - start
end

local queued
function UI.Refresh()
    if queued then return end
    queued = true
    E.After(0.05, function()
        queued = nil
        refresh()
    end)
end

-- News, also from the network: once a second at most, and less often when a page has so
-- much on it that drawing takes long. What I just did myself shows at once.
local heard
function UI.Heard()
    if T.Acted() then UI.Refresh() return end
    if queued or heard then return end
    heard = true
    E.After(math.max(0.05, last + math.max(1, math.min(6, cost / 8)) - GetTime()), function()
        heard = nil
        refresh(true)
    end)
end

function UI.Show(name)
    local moved = current ~= name
    current = name
    if name ~= "market" then UI.Stretch(0) end
    for _, d in ipairs(DEF) do
        local p = pages[d[1]]
        p:SetShown(d[1] == name)
        side.nav[d[1]]:Paint()
        if d[1] == name then
            win.title:SetText(d[2])
            win.sub:SetText(d[4])
            if moved then T.Move("page", 0.16, function(a) p:SetAlpha(a) end) else p:SetAlpha(1) end
        end
    end
    refresh()
end

function UI.Open(name)
    if not win then build() end
    win:Show()
    UI.Show(name or current)
    if E.db.patron.unseen then welcome() end
end

function UI.Toggle()
    if UI.IsShown() then win:Hide() else UI.Open() end
end

-- Once a second: the advert's countdown, and channels joined or left
function UI.Tick()
    if not UI.IsShown() then return end
    if current == "offer" then refreshHero() elseif current == "market" then E.MarketPage.Tick() end
end

for _, msg in ipairs({ "JOBS", "LEAD", "OPEN", "SERVICES", "MARKET", "VOTES", "PATRON" }) do
    E.On(msg, UI.Heard)
end
E.On("LOOKS_CHANGED", UI.Refresh)
