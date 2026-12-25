-------------------------------------------------------------------------------
--  Handyman / JobBar.lua
--  Three small windows:
--   * the popup: a new customer, a posted job, a lower bid;
--   * the stars after a job;
--   * the job bar: the job you took on, with one button that casts the spell
--     it needs. That button is a secure one, so the bar is only shown, moved
--     or changed out of combat. Every cast is your own click.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E
local T, S, J = E.Theme, E.Services, E.Jobs

local max = math.max

local B = {}
E.Bar = B

-------------------------------------------------------------------------------
--  Popup
-------------------------------------------------------------------------------
local popup, hideAt
local STAY = 60
local SAFE = 0.7          -- a click meant for the game, just as a popup appears under it, does nothing
local function early(f) return GetTime() - (f.born or 0) < SAFE end
local function buildPopup()
    popup = T.Window({ name = "Handyman_Popup", width = 372, height = 118, store = E.P.popup, defPoint = "TOP", defY = -190, strata = "FULLSCREEN_DIALOG", corner = 22 })
    popup.icon = T.Icon(popup, 40)
    popup.icon:SetPoint("TOPLEFT", 16, -16)
    popup.head = T.Text(popup, "head")
    popup.head:SetPoint("TOPLEFT", 68, -15)
    popup.head:SetPoint("RIGHT", -42, 0)
    popup.line = T.Wrap(T.Text(popup, "sub", "dim"), 286, 2)
    popup.line:SetPoint("TOPLEFT", 68, -36)
    popup.close = T.IconButton(popup, "close", 24, function() popup:Hide() end)
    popup.close:SetPoint("TOPRIGHT", -10, -10)
    popup.yes = T.Button(popup, "", nil, 30, function() if early(popup) then return end local f = popup.onYes; popup:Hide(); if f then f() end end, "gold", "whisper")
    popup.yes:SetPoint("BOTTOMLEFT", 68, 14)
    popup.no = T.Button(popup, "", nil, 30, function() if early(popup) then return end local f = popup.onNo; popup:Hide(); if f then f() end end, "quiet")
    popup.no:SetPoint("LEFT", popup.yes, "RIGHT", 6, 0)
    -- the time left
    popup.time = T.Fill(popup, "ARTWORK", "accent", 1)
    popup.time:SetHeight(2)
    popup.time:SetPoint("BOTTOMLEFT", 0, 0)
    T.OnAccent(function(r, g, b) popup.time:SetVertexColor(r, g, b, 0.9) end)
    popup:SetScript("OnUpdate", function(self)
        local left = (hideAt or 0) - GetTime()
        if left <= 0 then self:Hide() return end
        self.time:SetWidth(max(1, self:GetWidth() * left / STAY))
    end)
end

-- Popups sit above every other window.
-- o: head, line, icon, yes, onYes, no, onNo, row
function B.Popup(o)
    if InCombatLockdown() then return end
    -- a waiting customer is never covered by anything but the next customer
    if not o.row and popup and popup:IsShown() and popup.row then return end
    if not popup then buildPopup() end
    popup.head:SetText(o.head)
    popup.line:SetText(o.line or "")
    popup.icon:SetTexture(o.icon)
    popup.yes:SetLabel(o.yes)
    popup.no:SetLabel(o.no or "")
    popup.no:SetShown(o.no ~= nil)
    popup.onYes, popup.onNo, popup.row = o.onYes, o.onNo, o.row
    popup.born = GetTime()
    hideAt = popup.born + STAY
    popup:Show()
    popup:Raise()
    T.Move(popup, 0.2, function(p) popup:SetAlpha(p) end)
    E.Sound()
end

-- A new customer in chat or by whisper
E.On("LEAD", function(row, new)
    if not (row and new and (E.char.open or row.market) and E.P.popups) then return end
    B.Popup({
        head = row.won and ("You won: " .. row.name .. " picked your bid")
            or row.whisper and (row.name .. " whispered you") or ("%s wants %s"):format(row.name, row.guess or S.byCode[row.code].name:lower()),
        line = (row.won and E.Money(row.price) .. ". " or "") .. (row.text ~= "" and row.text or row.market and "Asked on the live market." or ""),
        icon = J.Icon(row), row = row,
        yes = "Reply", onYes = function() J.Reply(row) end,
        no = "Skip", onNo = function() E.Reader.Drop(row) end,
    })
end)

-- News that needs no answer
function B.Note(head, line, code)
    B.Popup({ head = head, line = line, icon = S.byCode[code].icon, yes = "OK" })
end

-- Somebody went under my bid
E.On("OUTBID", function(job, bid)
    if not E.P.jobPopups then return end
    local mine = E.Market.Under(bid.price)
    if not mine then return end
    B.Popup({
        head = bid.name .. " bid lower: " .. E.Money(bid.price),
        line = E.Market.Title(job), icon = S.byCode[job.code].icon,
        yes = "Bid " .. E.Money(mine), onYes = function()
            if E.Market.jobs[job.key] and E.Market.jobs[job.key].id == job.id then E.Market.Bid(E.Market.jobs[job.key], mine) end
        end,
        no = "Let it go",
    })
end)

-- A new request I can do
E.On("JOB_POSTED", function(job)
    B.Popup({
        head = ("%s needs %s"):format(job.name, #E.Market.Wants(job) > 0 and E.Market.Title(job) or S.byCode[job.code].name:lower()),
        line = (E.Market.Words(job) ~= "" and E.Market.Words(job) .. ". " or "") .. (job.price > 0 and "Pays up to " .. E.Money(job.price) .. "." or "Open to bids."),
        icon = S.byCode[job.code].icon, yes = "See the request", onYes = function() E.UI.Open("market"); E.MarketPage.OpenJob(job) end, no = "Skip",
    })
end)

-- A bid on my own request, when I'm not looking at it
E.On("BID", function(job, bid)
    if not E.P.popups or E.UI.IsShown() then return end
    B.Popup({
        head = ("%s bids %s"):format(bid.name, E.Money(bid.price)), line = "On your request. The lowest bid is " .. E.Money(E.Market.Lowest(job).price) .. ".",
        icon = S.byCode[job.code].icon, yes = "See the bids", onYes = function() E.UI.Open("market"); E.MarketPage.OpenJob(job) end, no = "Later",
    })
end)

-------------------------------------------------------------------------------
--  Stars after a job
-------------------------------------------------------------------------------
local rate
function B.Rate(who, side)
    if not E.P.popups or who.demo or not E.Stars.May(who.key, side) then return end
    local key, name = who.key, who.name
    if not rate then
        rate = T.Window({ name = "Handyman_Rate", width = 300, height = 112, store = E.P.rate, defPoint = "TOP", defY = -320, strata = "FULLSCREEN_DIALOG", corner = 22 })
        rate.head = T.Text(rate, "head", "text", "CENTER")
        rate.head:SetPoint("TOP", 0, -15)
        rate.head:SetWidth(236)
        rate.stars = T.Stars(rate, 26, function() return rate.key and E.Stars.Mine(rate.key, rate.side) or 0 end, function(n)
            if early(rate) then return end
            E.Stars.Give(rate.key, rate.side, n)
        end)
        rate.stars:SetPoint("TOP", 0, -41)
        rate.line = T.Text(rate, "cap", "faint", "CENTER")
        rate.line:SetPoint("BOTTOM", 0, 14)
        rate.line:SetText("You can change it any time in History.")
        rate.close = T.IconButton(rate, "close", 24, function() rate:Hide() end)
        rate.close:SetPoint("TOPRIGHT", -8, -8)
    end
    rate.key, rate.side, rate.born = key, side, GetTime()
    rate.head:SetText("Rate " .. name)
    rate.stars:Refresh()
    rate:Show()
    rate:Raise()
    rate.turn = (rate.turn or 0) + 1
    local mine = rate.turn
    C_Timer.After(30, function() if rate.turn == mine then rate:Hide() end end)
end

-------------------------------------------------------------------------------
--  Job bar
-------------------------------------------------------------------------------
local bar

-- The spell this job needs, by name in this client's language
function B.CastFor(job)
    local s = S.byCode[job.code]
    if job.unclear then return nil, "Which service?" end
    if job.code == "tp" then
        local name = job.dest and (E.char.recipes.po or {})[job.dest]
        return name, name and "Open portal" or "Which portal?"
    end
    if s.cast then
        return S.SpellName(s.cast), job.code == "lo" and "Pick Lock" or job.code == "su" and "Summon" or ("Open " .. s.name)
    end
    local known = E.char.recipes[job.code] or {}
    if job.recipes then          -- one after the other
        local step = job.step or 1
        local name = known[job.recipes[step]]
        return name, ("Cast %d of %d"):format(step, #job.recipes)
    end
    local hits = S.Find(job.code, job.text, 1)
    if hits[1] then return hits[1].name, "Cast" end
    if job.recipe and known[job.recipe] then return known[job.recipe], "Cast" end
    if job.code == "fw" then     -- the highest rank known, water first
        for _, i in ipairs({ 7, 6, 5, 4, 3, 2, 1 }) do
            local id = s.spells[i]
            if known[id] then return known[id], "Conjure" end
        end
    end
    return nil, "Cast"
end

local TIPS = {
    en = "They put the item in the bottom trade slot. Pick the enchant, then click that slot.",
    lo = "They put the box in the bottom trade slot. Click Pick Lock, then that slot.",
    po = "Cast the portal once they are next to you.",
    fw = "Conjure, then trade it over.",
    su = "They must be in your group. Two others click the portal with you.",
}

-- The way to the customer, for "Portal with pickup": the party unit the scroll
-- goes to, or nil and what is still missing
local function travel(job)
    local unit
    for i = 1, 4 do
        if E.Key(E.UnitFullName("party" .. i)) == job.key then unit = "party" .. i end
    end
    if S.Stock("tp") == 0 then return nil, "You have no Scroll of Liminal Passage in your bags. The auction house sells them." end
    if not unit then return nil, "They must join your party first. Ask them to wait in an inn or city." end
    if not E.Plain(E.Call(IsResting)) then return nil, "Go to an inn or city yourself first. The scroll only works while you rest." end
    return unit
end

local function build()
    bar = T.Window({ name = "Handyman_JobBar", width = 372, height = 152, store = E.P.bar, defPoint = "CENTER", defY = -210, corner = 22, secure = true, strata = "HIGH" })
    local function job(fn) return function() local j = J.Current(); if j then fn(j) end end end
    bar.icon = T.Icon(bar, 40)
    bar.icon:SetPoint("TOPLEFT", 16, -16)
    bar.head = T.Text(bar, "head")
    bar.head:SetPoint("TOPLEFT", 68, -15)
    bar.head:SetPoint("RIGHT", -96, 0)
    bar.line = T.Text(bar, "sub", "dim")
    bar.line:SetPoint("TOPLEFT", 68, -37)
    bar.line:SetPoint("RIGHT", -16, 0)
    bar.tip = T.Wrap(T.Text(bar, "cap", "faint"), 340, 2)
    bar.tip:SetPoint("TOPLEFT", 16, -64)
    bar.close = T.IconButton(bar, "close", 24, function()
        if InCombatLockdown() then return end
        B.closed = J.Current()
        bar:Hide()
    end, "Hide this. The job stays in your list.")
    bar.close:SetPoint("TOPRIGHT", -10, -10)
    bar.swap = T.IconButton(bar, "swap", 24, job(J.NextService), function() local j = J.Current(); return j and j.code == "tp" and "Choose another portal, or another service." or "Wrong service? Switch to the next one you offer." end)
    bar.swap:SetPoint("RIGHT", bar.close, "LEFT", -2, 0)

    bar.invite = T.IconButton(bar, "addplayer", 24, job(J.Invite), "Invite them to your group.")
    bar.invite:SetPoint("RIGHT", bar.swap, "LEFT", -2, 0)

    local cast = CreateFrame("Button", "Handyman_CastButton", bar, "SecureActionButtonTemplate")
    cast:SetSize(136, 30)
    cast:SetPoint("BOTTOMLEFT", 16, 14)
    cast:RegisterForClicks("AnyUp", "AnyDown")
    T.Dress(cast, "", "gold")
    bar.cast = cast

    bar.trade = T.Button(bar, "Trade", 64, 30, job(function(j)
        local unit = E.UnitFor(j.key)
        if unit then E.Call(InitiateTrade, unit) else E.Print("Target %s or get them in your group first.", j.name) end
    end))
    bar.trade:SetPoint("LEFT", cast, "RIGHT", 6, 0)
    bar.done = T.Button(bar, "Done", 64, 30, job(J.Done))
    bar.done:SetPoint("LEFT", bar.trade, "RIGHT", 6, 0)
    T.Tip(bar.done, function(_, t) t:AddLine("Finished: moves the job and its gold to History.", 1, 1, 1, true) end)
    bar.drop = T.Button(bar, "Drop", 58, 30, job(J.Drop), "quiet")
    bar.drop:SetPoint("LEFT", bar.done, "RIGHT", 6, 0)
end

local function refresh()
    if InCombatLockdown() then return end       -- run again after the fight
    local job = E.char and J.Current()
    if not job or B.closed == job then
        if bar then bar:Hide() end
        return
    end
    B.closed = nil
    if not bar then build() end
    bar.icon:SetTexture(J.Icon(job))
    bar.head:SetText(J.Title(job))
    local paid = (job.paid or 0) > 0 and ("paid " .. E.Money(job.paid)) or (job.price or 0) > 0 and E.Money(job.price) or "for a tip"
    bar.line:SetText(("|cff%s%s|r, |cfff0c869%s|r"):format(E.ClassHex(job.class), job.name, paid))
    bar.tip:SetText(job.unclear and "Ask what they need, then pick the service with the arrows above." or TIPS[job.code] or "Craft it with their materials, then trade it over.")
    local spell, label = B.CastFor(job)
    bar.invite:SetShown(not job.demo and not E.InGroupWith(job.key))
    bar.swap:SetShown(job.unclear or #S.Offered() > 1 or job.code == "tp")
    local unit, missing
    if job.code == "tp" and not job.unclear then
        local place = job.dest and S.Label("po", job.dest):gsub("^[^:]+: ", "")
        if place then bar.line:SetText(bar.line:GetText() .. ", to " .. place) end
        if job.there then
            bar.tip:SetText(spell and "You are with them. Open the portal, they click it." or "You are with them. Pick their portal with the arrows above.")
        else
            unit, missing = travel(job)
            bar.tip:SetText(missing or "Takes you to them. They must be resting in an inn or city too.")
            spell, label = nil, "Go to them"
        end
    end
    local ready = spell or unit
    bar.cast:SetAttribute("type", unit and "item" or spell and "spell" or nil)
    bar.cast:SetAttribute("item", unit and "item:" .. S.byCode.tp.item or nil)
    bar.cast:SetAttribute("unit", unit)
    bar.cast:SetAttribute("spell", spell)
    bar.cast.text:SetText(label)
    bar.cast:SetDead(not ready)
    bar:Show()
end
B.Refresh = function() E.RunOutOfCombat(refresh) end

-- "Portal with pickup" moves on by itself: party, rest and scrolls change what the
-- button can do, and once the scroll is read the next click opens the portal
local function visiting() local j = E.char and J.Current(); return j and j.code == "tp" and j or nil end
for _, ev in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_UPDATE_RESTING", "BAG_UPDATE_DELAYED" }) do
    E.RegisterEvent(ev, function() if visiting() or ev == "GROUP_ROSTER_UPDATE" then B.Refresh() end end)
end
E.RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
    local j = visiting()
    if j and E.Str(unit) == "player" and E.Num(spell) == S.byCode.tp.itemSpell then
        j.there = true
        B.Refresh()
    end
end)

-- Several portals in one job: each one cast brings up the next
E.RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
    local j = E.char and J.Current()
    if not j or not j.recipes or S.byCode[j.code].cast or E.Str(unit) ~= "player" then return end
    local step = j.step or 1
    if E.Num(spell) == j.recipes[step] then
        j.step = step % #j.recipes + 1
        B.Refresh()
    end
end)

local function closePopup()
    if popup and popup:IsShown() and popup.row and not E.Reader.wanted[popup.row.id] then popup:Hide() end
end
E.On("LEAD", closePopup)
E.On("JOBS", B.Refresh)
E.On("OPEN", B.Refresh)
E.On("LOGIN", function() C_Timer.After(3, B.Refresh) end)
function B.ShowAgain() B.closed = nil; B.Refresh() end
