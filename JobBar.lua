-------------------------------------------------------------------------------
--  Handyman / JobBar.lua
--  Three small windows:
--   * the popup: a new customer, a posted job, a lower bid;
--   * the vote after a job;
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
local popup, hideAt, now          -- now: what the popup shows
local queue, last, rang = {}, {}, nil
local WIDE = 372
local STAY = 60
local ONCE = 60           -- one popup per player in this time; what must be seen is outside it
local OLD, FEW = 600, 5   -- news that waited longer is no news, and more than this is a pile
local SAFE = 0.7          -- a click meant for the game, just as a popup appears under it, does nothing
local function early(f) return GetTime() - (f.born or 0) < SAFE end
local function buildPopup()
    popup = T.Window({ name = "Handyman_Popup", width = WIDE, height = 118, store = E.P.popup, defPoint = "TOP", defY = -190, strata = "FULLSCREEN_DIALOG", corner = 22 })
    popup.icon = T.Icon(popup.body, 40)
    popup.icon:SetPoint("TOPLEFT", 16, -16)
    popup.head = T.Text(popup.body, "head")
    popup.head:SetPoint("TOPLEFT", 68, -15)
    popup.head:SetWidth(WIDE - 68 - 42)          -- one anchor and a width: held at both sides it can stay blank
    popup.line = T.Wrap(T.Text(popup.body, "sub", "dim"), 286, 2)
    popup.line:SetPoint("TOPLEFT", 68, -36)
    popup.close = T.IconButton(popup.body, "close", 24, function() B.Close() end)
    popup.close:SetPoint("TOPRIGHT", -10, -10)
    popup.yes = T.Button(popup.body, "", nil, 30, function() if now and not early(popup) then B.Close(now.onYes) end end, "gold", "whisper")
    popup.yes:SetPoint("BOTTOMLEFT", 68, 14)
    popup.no = T.Button(popup.body, "", nil, 30, function() if now and not early(popup) then B.Close(now.onNo) end end, "quiet")
    popup.no:SetPoint("LEFT", popup.yes, "RIGHT", 6, 0)
    -- a third one, for a click that leaves the popup open. o.extra: { label, after, glyph, click() },
    -- and click() says whether it is used up now
    popup.more = T.Button(popup.body, "", nil, 30, function(self)
        local x = now and now.extra
        if not x or early(popup) or not x.click() then return end
        x.used = true
        self:SetLabel(x.after)
        self:SetEnabled(false)
    end, "plain", "whisper")
    popup.more:SetPoint("LEFT", popup.no, "RIGHT", 6, 0)
    popup.ignore = T.Button(popup.body, "Ignore", nil, 30, function() if now and not early(popup) then B.Close(now.onIgnore) end end, "quiet")
    T.Tip(popup.ignore, function(_, t)
        T.TipLine(t, "Not a customer? This message, and ones much like it, won't show up again, whoever writes them. No player name is saved. Settings brings it back.", "text", true)
    end)
    -- the time left
    popup.time = T.Fill(popup.body, "ARTWORK", "accent", 1)
    popup.time:SetHeight(2)
    popup.time:SetPoint("BOTTOMLEFT", 0, 0)
    T.OnAccent(function(r, g, b) popup.time:SetVertexColor(r, g, b, 0.9) end)
    popup:SetScript("OnUpdate", function(self)
        local left = (hideAt or 0) - GetTime()
        if left <= 0 then B.Close() return end
        self.time:SetWidth(max(1, self:GetWidth() * left / STAY))
    end)
end

local function showing() return now ~= nil and popup:IsShown() end
local function valid(o) return (not o.valid or o.valid()) and GetTime() - o.at < OLD end

local function show(o, update)
    if not popup then buildPopup() end
    local same = update and now.yes == o.yes       -- the button does what it did: no new wait
    now = o
    popup.head:SetText(o.head)
    popup.line:SetText(o.line or "")
    popup.icon:SetTexture(o.icon)
    popup.yes:SetLabel(o.yes)
    popup.yes.glyph:SetGlyph(o.glyph or "whisper")
    popup.no:SetLabel(o.no or "")
    popup.no:SetShown(o.no ~= nil)
    popup.more:SetShown(o.extra ~= nil)
    if o.extra then
        popup.more.glyph:SetGlyph(o.extra.glyph or "whisper")
        popup.more:SetLabel(o.extra.used and o.extra.after or o.extra.label)
        popup.more:SetEnabled(not o.extra.used)
    end
    popup.ignore:SetShown(o.onIgnore ~= nil)
    popup.ignore:SetPoint("LEFT", o.extra and popup.more or popup.no, "RIGHT", 6, 0)
    -- four buttons in a wide font: the row starts further left, under the picture
    local wide = -6
    for _, b in ipairs({ popup.yes, popup.no, popup.more, popup.ignore }) do
        if b:IsShown() then wide = wide + b:GetWidth() + 6 end
    end
    popup.yes:SetPoint("BOTTOMLEFT", max(14, math.min(68, WIDE - 7 - wide)), 14)
    if not same then popup.born = GetTime() end
    hideAt = GetTime() + STAY
    if update then return end
    popup:Show()
    popup:Raise()
    T.Move(popup, 0.2, function(p) popup:SetAlpha(p) end)
    if not rang or GetTime() - rang >= 5 then rang = GetTime(); E.Sound() end
end

-- Waits for its turn. The same thing, or an older one of this player, makes room.
local function wait(o)
    for i = #queue, 1, -1 do
        local q = queue[i]
        if q.id == o.id or not q.must and q.key and q.key == o.key then table.remove(queue, i) end
    end
    queue[#queue + 1] = o
    local n = 0
    for i = #queue, 1, -1 do
        if not queue[i].must then
            n = n + 1
            if n > FEW then table.remove(queue, i) end
        end
    end
end

-- The next one that waits: what must be seen, then customers, then other news
local function nextUp()
    if InCombatLockdown() or showing() then return end
    local best, score
    for i = #queue, 1, -1 do
        local o = queue[i]
        if not valid(o) then table.remove(queue, i)
        else
            local p = (o.first and 4 or 0) + (o.must and 2 or 0) + (o.row and 1 or 0)
            if not best or p >= score then best, score = o, p end
        end
    end
    if not best then return end
    for i, o in ipairs(queue) do if o == best then table.remove(queue, i) break end end
    show(best)
end

-- Closes the popup, does what was clicked, then shows the next one
function B.Close(fn)
    popup:Hide()
    now = nil
    if fn then E.Run("click", fn) end
    nextUp()
end

-- Popups sit above every other window. In combat they wait for the end of the fight.
-- o: head, line, icon, yes, onYes, no, onNo, row (a waiting customer), key (the player),
-- id (a newer one with the same id takes its place), valid() (does it still stand?),
-- must (never dropped, and not counted for the once a minute), first (goes before a customer)
function B.Popup(o)
    local t = GetTime()
    o.at, o.id = t, o.id or o.head
    if showing() and now.id == o.id then
        o.must = o.must or now.must
        show(o, true)
        return
    end
    for k, at in pairs(last) do if t - at >= ONCE then last[k] = nil end end
    if o.key and not o.must and last[o.key] then
        -- too soon for another one, but one that still waits is brought up to date
        for i, q in ipairs(queue) do if q.id == o.id then queue[i] = o end end
        return
    end
    if o.key and not o.must then last[o.key] = t end
    if InCombatLockdown() then wait(o) return end
    if showing() then
        -- a waiting customer is never covered by anything but the next customer, or a trade
        -- that just went through: that one is quick, and then the customer comes back
        if now.first then wait(o) return end
        if not o.first and (now.row and (not o.row or now.must) or now.must and not o.row) then wait(o) return end
        if o.first or not (now.row and o.row) then wait(now) end          -- news comes back later, a customer is on the list
    end
    show(o)
end

-- Requests close and bids are taken back while a popup about them stands or waits
local function check()
    if showing() and now.valid and not now.valid() then B.Close() end
end
E.On("MARKET", check)
E.On("LEAD", check)
E.On("JOBS", check)
E.On("HIDE", function(key)
    for i = #queue, 1, -1 do if queue[i].key == key then table.remove(queue, i) end end
    if showing() and now.key == key then B.Close() end
end)
E.RegisterEvent("PLAYER_REGEN_ENABLED", nextUp)

-- Services whose popup has Invite too: portals and summons only work for somebody in my
-- group, and for food and water it is the quickest way to find each other
local GROUP = { po = true, tp = true, su = true, fw = true }
local function inviteLead(row)
    if row.unclear or row.invited or not GROUP[row.code] or E.InGroupWith(row.key) then return nil end
    return { label = "Invite", glyph = "addplayer", click = function() J.InviteLead(row) end }
end

-- A new customer in chat or by whisper
E.On("LEAD", function(row, new)
    if row then J.AutoInvite(row) end          -- first: the popup says so
    if not (row and new and (E.char.open or row.market) and E.P.popups) then return end
    B.Popup({
        head = row.won and ("You won: " .. row.name .. " picked your bid")
            or row.whisper and (row.name .. " whispered you") or ("%s wants %s"):format(row.name, row.guess or S.byCode[row.code].name:lower()),
        line = (row.invited and "Invited to your group. " or "") .. (row.won and E.Money(row.price) .. ". " or "") .. (J.Where(row) and J.Where(row) .. " " or "") .. (row.text ~= "" and row.text or row.market and "Asked on the live market." or ""),
        icon = J.Icon(row), row = row, key = row.key, id = (row.won and "won " or "lead ") .. row.id, must = row.won,
        valid = function() return E.Reader.wanted[row.id] ~= nil end,
        yes = "Reply", onYes = function() J.Reply(E.Reader.wanted[row.id] or row) end,
        extra = inviteLead(row),
        onIgnore = E.Reader.CanIgnore(row) and function() E.Reader.Ignore(row) end or nil,
        no = "Skip", onNo = function() E.Reader.Drop(E.Reader.wanted[row.id] or row) end,
    })
end)

-- News that needs no answer: how my own requests and jobs go, so it is never dropped
function B.Note(head, line, code)
    B.Popup({ head = head, line = line, icon = S.byCode[code].icon, yes = "OK", must = true })
end

-- The request as it stands now: every repeat of it is a new table
local function request(job)
    local j = E.Market.jobs[job.key]
    return j and j.id == job.id and j or nil
end

-- Somebody went under my bid
E.On("OUTBID", function(job, bid)
    if not E.P.jobPopups then return end
    local mine = E.Market.Under(bid.price, E.Market.Floor(job))
    if not mine then return end
    B.Popup({
        head = bid.name .. " bid lower: " .. E.Money(bid.price), key = bid.key, id = "outbid " .. job.key,
        line = E.Market.Title(job), icon = S.byCode[job.code].icon,
        valid = function()
            local j = request(job)
            return j and j.bids[E.MyKey()] and j.bids[bid.key] and not E.Market.Lowest(j).me
        end,
        yes = "Bid " .. E.Money(mine), onYes = function()
            local j = request(job)
            if j then E.Market.Bid(j, mine) end
        end,
        no = "Let it go",
    })
end)

-- A new request I can do
E.On("JOB_POSTED", function(job)
    B.Popup({
        head = ("%s needs %s"):format(job.name, #E.Market.Wants(job) > 0 and E.Market.Title(job) or S.byCode[job.code].name:lower()),
        line = (E.Market.Words(job) ~= "" and E.Market.Words(job) .. ". " or "") .. (job.price > 0 and "Pays up to " .. E.Money(job.price) .. "." or "Open to bids."),
        key = job.key, id = "request " .. job.key .. job.id, valid = function() return request(job) ~= nil end,
        icon = S.byCode[job.code].icon, yes = "See the request", no = "Skip", onYes = function()
            local j = request(job)
            if j then E.UI.Open("market"); E.MarketPage.OpenJob(j) end
        end,
    })
end)

-- A bid on my own request, when I'm not looking at it
E.On("BID", function(job, bid)
    if not E.P.popups or E.UI.IsShown() then return end
    local function open()
        local j = E.char.job
        return j and j.id == job.id and not j.picked and j or nil
    end
    B.Popup({
        head = ("%s bids %s"):format(bid.name, E.Money(bid.price)), line = "On your request. The lowest bid is " .. E.Money(E.Market.Lowest(job).price) .. ".",
        key = bid.key, id = "bid " .. job.id, valid = function() return open() and job.bids[bid.key] ~= nil end,
        icon = S.byCode[job.code].icon, yes = "See the bids", no = "Later", onYes = function()
            if open() then E.UI.Open("market"); E.MarketPage.OpenJob(open()) end
        end,
    })
end)

-- A request I had a bid on is over, and I am not the one they picked
E.On("BID_OVER", function(job, bid)
    if not E.P.jobPopups then return end
    B.Popup({
        head = "A request is over", line = job.name .. " closed it, or somebody else got it. Your bid of " .. E.Money(bid.price) .. " is off.",
        icon = S.byCode[job.code].icon, key = job.key, id = "over " .. job.key, yes = "OK", must = true,
    })
end)

-- A trade with a customer went through. The job may need more than the trade (gold first,
-- then the portal), so it ends with a click and not by itself.
E.On("TRADED", function(job)
    if job.demo then return end
    if B.Docked() and B.Job() == job and not InCombatLockdown() then E.Sound() return end        -- the whisper window says it
    if not E.P.popups then B.ShowAgain(job) return end
    B.Popup({
        head = "Trade done with " .. job.name,
        line = J.What(job) .. ", " .. ((job.paid or 0) > 0 and "paid " .. E.Money(job.paid) or "no gold") .. ". Is the job finished?",
        icon = J.Icon(job), key = job.key, id = "traded " .. job.key .. "/" .. job.code, must = true, first = true,
        valid = function() return J.Has(job) and not (B.Docked() and B.Job() == job) end,
        yes = "Done", glyph = "check", onYes = function() if J.Has(job) then J.Done(job) end end,
        extra = { label = "Thank you", after = "Sent", used = E.Talk.Thanked(job.key, 10), click = function() return E.Talk.Thank(job) end },
        no = "Not yet", onNo = function() if J.Has(job) then B.ShowAgain(job) end end,
    })
end)

-- Nothing happened with a job for an hour
E.On("JOB_OLD", function(job)
    if not E.P.popups then return end
    B.Popup({
        head = "Still working on this?", line = job.name .. ", " .. J.What(job) .. ". Quiet for over an hour.",
        icon = J.Icon(job), key = job.key, id = "old " .. job.key .. "/" .. job.code, must = true,
        valid = function() return J.Has(job) and time() - J.Last(job) > J.KEEP end,
        yes = "Close the job", onYes = function() if J.Has(job) then J.Close(job) end end,
        no = "Keep it", onNo = function() job.keptAt = time() end,
    })
end)

-------------------------------------------------------------------------------
--  A thumb up or down after a job. at: when it was, if not just now
-------------------------------------------------------------------------------
local rate
function B.Rate(who, side, at)
    at = at or time()
    -- one vote a day for the same person: who has it is not asked again
    if not E.P.popups or who.demo or not E.Votes.May(who.key, side, at) or E.Votes.Mine(who.key, side, at) ~= 0 then return end
    local key, name = who.key, who.name
    if not rate then
        rate = T.Window({ name = "Handyman_Rate", width = 300, height = 112, store = E.P.rate, defPoint = "TOP", defY = -320, strata = "FULLSCREEN_DIALOG", corner = 22 })
        rate.head = T.Text(rate.body, "head", "text", "CENTER")
        rate.head:SetPoint("TOP", 0, -15)
        rate.head:SetWidth(236)
        rate.vote = T.Vote(rate.body, 30, function() return rate.key and E.Votes.Mine(rate.key, rate.side, rate.at) or 0 end, function(v)
            if early(rate) then return end
            E.Votes.Give(rate.key, rate.side, v, rate.at)
        end)
        rate.vote:SetPoint("TOP", 0, -40)
        rate.line = T.Text(rate.body, "cap", "faint", "CENTER")
        rate.line:SetPoint("BOTTOM", 0, 14)
        rate.line:SetText("You can change it any time in History.")
        rate.close = T.IconButton(rate.body, "close", 24, function() rate:Hide() end)
        rate.close:SetPoint("TOPRIGHT", -8, -8)
    end
    rate.key, rate.side, rate.at, rate.born = key, side, at, GetTime()
    rate.head:SetText("How was " .. name .. "?")
    rate.vote:Refresh()
    rate:Show()
    rate:Raise()
    rate.turn = (rate.turn or 0) + 1
    local mine = rate.turn
    E.After(30, function() if rate.turn == mine then rate:Hide() end end)
end

-------------------------------------------------------------------------------
--  Job bar
-------------------------------------------------------------------------------
-- The spell this job needs, by name in this client's language
function B.CastFor(job)
    local s = S.byCode[job.code]
    if job.unclear then return nil, "Which service?" end
    if job.code == "tp" then
        local name = job.dest and (E.char.recipes.po or {})[job.dest]
        return name, name and "Open portal" or "Which portal?"
    end
    if job.code == "po" then return nil, "Cast portal" end       -- the city is picked in the menu under it
    if job.code == "st" then return nil, "Place it" end          -- an item, see station
    if s.cast then
        return S.SpellName(s.cast), job.code == "lo" and "Pick Lock" or job.code == "su" and "Summon" or ("Open " .. s.name)
    end
    local known = E.char.recipes[job.code] or {}
    if job.recipes then          -- one after the other
        local step = job.step or 1
        local name = known[job.recipes[step]]
        return name, ("Cast %d of %d"):format(step, #job.recipes)
    end
    -- what they asked for by name; their words can hold another one ("I'm in Stormwind")
    if job.recipe and known[job.recipe] then return known[job.recipe], "Cast" end
    local hits = not (job.recipe and job.market) and S.Find(job.code, job.text, 1) or {}
    if hits[1] then return hits[1].name, "Cast" end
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
    po = "Once they are next to you, cast the portal and pick the city.",
    fw = "Conjure, then trade it over.",
    su = "They must be in your group. Two others click the portal with you.",
    st = "Place it at a campfire. Everybody near the fire can use it. One camp item an hour.",
}

-- The camp station of a job, or nil and what is still missing
local function station(job)
    local id = job.recipes and job.recipes[1] or (job.recipe or 0) > 0 and job.recipe or select(2, S.Guess("st", job.text))
    local c = id and E.Stations.byId[id]
    if not c then return nil, "Ask which camp station they need." end
    if (E.Num(E.Call(C_Item and C_Item.GetItemCount, c.item)) or 0) == 0 then
        return nil, ("You have no %s in your bags. Make or buy one first."):format(S.Label("st", id))
    end
    return c
end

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

-------------------------------------------------------------------------------
--  The portal menu under the cast button: my faction's cities, each a secure
--  button of its own that casts its portal. Like the bar it only changes out of
--  combat, and a fight closes it.
-------------------------------------------------------------------------------
local bar
local menu
local MENU, CITY = 236, 36
local ART = { [10059] = "StormWind", [11416] = "IronForge", [11419] = "Darnassus", [11417] = "Orgrimmar", [11418] = "UnderCity", [11420] = "ThunderBluff" }
-- only where the game has no name for a portal I haven't learned
local NAME = { [10059] = "Stormwind", [11416] = "Ironforge", [11419] = "Darnassus", [11417] = "Orgrimmar", [11418] = "Undercity", [11420] = "Thunder Bluff" }

local function city(id)
    if not S.SpellName(id) and not S.Knows("po", id) then return NAME[id] end
    return (S.Label("po", id):gsub("^[^:]+: ", ""))
end

-- What the menu shows for a job, or nil when its button casts by itself
local function portals(job)
    if job.unclear or not (job.code == "po" or job.code == "tp" and job.there) then return nil end
    local known, wants, out, any = E.char.recipes.po or {}, {}, {}, false
    if job.code == "tp" then
        if job.dest then wants[job.dest] = true end
    else
        for _, id in ipairs(job.recipes or { job.recipe }) do wants[id] = id ~= 0 or nil end
        if not next(wants) then
            local _, id = S.Guess("po", job.text)
            if id then wants[id] = true end
        end
    end
    for i, id in ipairs(S.Portals()) do
        out[i] = { id = id, name = city(id), spell = known[id], wanted = wants[id], opened = job.opened and job.opened[id] }
        any = any or known[id] ~= nil
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return any and out or nil
end

local function fold()
    if menu and menu:IsShown() and not InCombatLockdown() then menu:Hide() end
end

local function cityRow(i)
    local r = CreateFrame("Button", "Handyman_Portal" .. i, menu, "SecureActionButtonTemplate")
    r:SetSize(MENU - 8, CITY)
    r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * CITY)
    r:RegisterForClicks("AnyUp", "AnyDown")
    r.icon = T.Icon(r, 26)
    r.icon:SetPoint("LEFT", 6, 0)
    r.name = T.Text(r, "strong")
    r.name:SetPoint("LEFT", 42, 0)
    r.name:SetWidth(100)
    r.note = T.Text(r, "cap", "faint", "RIGHT")
    r.note:SetPoint("RIGHT", -10, 0)
    r.bar = T.Fill(r, "ARTWORK", "accent", 1)
    r.bar:SetWidth(3)
    r.bar:SetPoint("TOPLEFT", 0, -4); r.bar:SetPoint("BOTTOMLEFT", 0, 4)
    T.OnAccent(function(cr, cg, cb) r.bar:SetVertexColor(cr, cg, cb, 1) end)
    T.Hover(r)
    -- after the cast, on the way up: the game casts on one of the two, as the player set it
    r:SetScript("PostClick", function(self, _, down) if not down and self.spell then fold() end end)
    return r
end

local function buildMenu()
    menu = CreateFrame("Frame", "Handyman_PortalMenu", bar.body)
    menu:SetFrameLevel(bar:GetFrameLevel() + 20)
    menu:EnableMouse(true)
    menu:SetClampedToScreen(true)
    menu:Hide()
    menu.rows = {}
    T.Panel(menu)
end

local function fillMenu(list)
    for i = 1, max(#list, #menu.rows) do
        local r, it = menu.rows[i] or cityRow(i), list[i]
        menu.rows[i] = r
        r:SetShown(it ~= nil)
        if it then
            r.spell = it.spell
            r:SetAttribute("type", it.spell and "spell" or nil)
            r:SetAttribute("spell", it.spell)
            r.icon:SetTexture("Interface\\Icons\\Spell_Arcane_Portal" .. ART[it.id])
            r.icon:SetAlpha(it.spell and 1 or 0.4)
            r.name:SetText(it.name)
            T.Color(r.name, it.spell and "text" or "faint")
            r.note:SetText(not it.spell and "Not learned" or it.opened and "Opened" or it.wanted and "Asked for" or "")
            r.bar:SetShown(it.wanted == true)
        end
    end
    menu:SetSize(MENU, #list * CITY + 8)
end

-- The cast button folds it out and in. Where the screen ends below, it opens upwards.
local function unfold()
    if InCombatLockdown() or early(bar) or not bar.job or not J.Has(bar.job) then return end
    local list = portals(bar.job)
    if not list then return end
    if not menu then buildMenu() end
    if menu:IsShown() then fold() return end
    fillMenu(list)
    menu:ClearAllPoints()
    if (bar:GetBottom() or 0) > menu:GetHeight() + 8 then menu:SetPoint("TOPLEFT", bar.cast, "BOTTOMLEFT", 0, -4)
    else menu:SetPoint("BOTTOMLEFT", bar.cast, "TOPLEFT", 0, 4) end
    menu:Show()
end

-- A click anywhere else closes it
E.RegisterEvent("GLOBAL_MOUSE_DOWN", function()
    if menu and menu:IsShown() and not menu:IsMouseOver() and not bar.cast:IsMouseOver() then fold() end
end)

local BAR = 372
-- The job on display. In combat the bar can't change, so it can be one that is done already.
function B.Job() return bar and bar:IsShown() and bar.job or nil end

-- A button acts on the job the bar shows, and not on one that just came up under the mouse
local function act(fn, calm)
    return function()
        local j = B.Job()
        if not j or early(bar) or not J.Has(j) or calm and InCombatLockdown() then return end
        fn(j)
    end
end

local function build()
    bar = T.Window({ name = "Handyman_JobBar", width = BAR, height = 152, store = E.P.bar, defPoint = "CENTER", defY = -210, corner = 22, secure = true, strata = "HIGH" })
    bar.icon = T.Icon(bar.body, 40)
    bar.icon:SetPoint("TOPLEFT", 16, -16)
    bar.head = T.Text(bar.body, "head")
    bar.head:SetPoint("TOPLEFT", 68, -15)
    bar.head:SetWidth(BAR - 68 - 96)
    bar.line = T.Text(bar.body, "sub", "dim")
    bar.line:SetPoint("TOPLEFT", 68, -37)
    bar.line:SetWidth(BAR - 68 - 16)
    bar.tip = T.Wrap(T.Text(bar.body, "cap", "faint"), 340, 2)
    bar.tip:SetPoint("TOPLEFT", 16, -64)
    local function tip(text)
        return function() return InCombatLockdown() and "Not in combat." or type(text) == "function" and text() or text end
    end
    bar.close = T.IconButton(bar.body, "close", 24, function()
        if InCombatLockdown() then return end
        B.closed = {}
        for _, j in ipairs(J.List()) do B.closed[j] = true end
        bar:Hide()
    end, tip("Hide this. The job stays in your list."))
    bar.close:SetPoint("TOPRIGHT", -10, -10)
    -- not in combat: the cast button could not follow to the other service
    bar.swap = T.IconButton(bar.body, "swap", 24, act(J.NextService, true), tip(function()
        return bar.job and bar.job.code == "tp" and "Choose another portal, or another service." or "Wrong service? Switch to the next one you offer."
    end))
    bar.swap:SetPoint("RIGHT", bar.close, "LEFT", -2, 0)

    bar.guide = T.IconButton(bar.body, "pin", 24, act(function(j) if j.come then E.Places.Guide(j.come) end end), "Mark on your map where they wait.")
    bar.invite = T.IconButton(bar.body, "addplayer", 24, act(J.Invite), "Invite them to your group.")
    bar.invite:SetPoint("RIGHT", bar.swap, "LEFT", -2, 0)
    -- in the whisper window: with a word on it, in place of the small one
    bar.ask = T.Button(bar.body, "Invite", 104, 26, function() if not early(bar) then E.Talk.Invite() end end, "plain", "addplayer")
    bar.ask:SetPoint("TOPRIGHT", -14, -10)
    T.Tip(bar.ask, function(_, t) T.TipLine(t, "Invite them to your group.", "text", true) end)
    bar.rule = T.Line(bar.body, 0.34)
    bar.rule:SetPoint("BOTTOMLEFT", 0, 0); bar.rule:SetPoint("BOTTOMRIGHT", 0, 0)
    -- which customer comes first is my choice
    bar.turn = T.IconButton(bar.body, "choose", 24, function()
        if InCombatLockdown() then return end
        local j = J.Next()
        if j then B.ShowAgain(j) end
    end, tip(function()
        local j, at = J.Next()
        return j and ("Customer %d of %d. Click for %s."):format(at, #J.List(), j.name) or ""
    end))

    local cast = CreateFrame("Button", "Handyman_CastButton", bar.body, "SecureActionButtonTemplate")
    cast:SetSize(136, 30)
    cast:SetPoint("BOTTOMLEFT", 16, 14)
    cast:RegisterForClicks("AnyUp", "AnyDown")
    T.Dress(cast, "", "gold")
    cast.fold = T.Glyph(cast, "down", 14, "ink", "OVERLAY")
    cast.fold:SetPoint("RIGHT", -8, 0)
    cast:SetScript("PostClick", function(self, _, down) if not down and self.menu then unfold() end end)
    bar.cast = cast
    bar:HookScript("OnHide", fold)

    bar.trade = T.Button(bar.body, "Trade", 64, 30, act(function(j)
        local unit = E.UnitFor(j.key)
        if unit then E.Call(InitiateTrade, unit) else E.Print("Target %s or get them in your group first.", j.name) end
    end))
    bar.trade:SetPoint("LEFT", cast, "RIGHT", 6, 0)
    bar.done = T.Button(bar.body, "Done", 64, 30, act(J.Done))
    bar.done:SetPoint("LEFT", bar.trade, "RIGHT", 6, 0)
    T.Tip(bar.done, function(_, t) t:AddLine("Finished: moves the job and its gold to History.", 1, 1, 1, true) end)
    bar.drop = T.Button(bar.body, "Drop", 58, 30, act(J.Drop), "quiet")
    bar.drop:SetPoint("LEFT", bar.done, "RIGHT", 6, 0)
end

-- Who and how much. gone: the job left the list during a fight.
local function who(job, gone)
    local paid = (job.paid or 0) > 0 and ("paid " .. E.Money(job.paid)) or job.unclear and "no price yet"
        or (job.price or 0) > 0 and E.Money(job.price) or "for a tip"
    return ("|cff%s%s|r, "):format(E.ClassHex(job.class), job.name) .. (gone and "off your list" or "|cfff0c869" .. paid .. "|r")
end

-- What may change in a fight: words and shades. The cast button still casts the spell
-- on it, so the title, the picture and its own label stay too.
local function inFight(on)
    if not bar or not bar.job then return end
    local gone = not J.Has(bar.job)
    if on then
        bar.line:SetText(who(bar.job, gone))
        if gone then bar.tip:SetText("The bar follows after the fight. Until then the button still casts this spell.") end
    end
    bar.swap:SetAlpha(on and 0.35 or 1)
    bar.close:SetAlpha(on and 0.35 or 1)
    bar.turn:SetAlpha(on and 0.35 or 1)
    bar.invite:SetAlpha(on and gone and 0.35 or 1)
    for _, b in ipairs({ bar.trade, bar.done, bar.drop }) do b:SetDead(on and gone) end
end

-- Faint while I fight, and clear again under the mouse. Only its shade: it can't be
-- hidden or moved in combat, as it holds a secure button.
local FAINT = 0.35
local function dim(on)
    if not bar then return end
    bar:SetAlpha(on and not bar:IsMouseOver() and FAINT or 1)
    bar:SetScript("OnUpdate", on and function(self) self:SetAlpha(self:IsMouseOver() and 1 or FAINT) end or nil)
end

-------------------------------------------------------------------------------
--  In the whisper window. While that is open, the bar sits in it as the job of the
--  customer whose tab is on top. It hangs on the window only out of combat: a window
--  that a secure button hangs on can't be shown, hidden or moved in a fight, and a
--  whisper must always be able to open it. So a fight takes the bar out and hides it.
-------------------------------------------------------------------------------
function B.Docked() return bar ~= nil and bar.host ~= nil and bar:IsShown() end

local function place(host, y)
    if bar.host == host then return end
    (bar.host or bar).Drop()          -- in the middle of a drag: that ends here
    bar.host = host
    local x = host and 18 or 16
    bar.SetBare(host ~= nil)
    bar:SetClampedToScreen(host == nil)
    bar:SetFrameStrata(host and "DIALOG" or "HIGH")          -- a click raises the window, never above its own buttons
    bar:SetSize(host and host:GetWidth() or BAR, host and E.Talk.JOB or 152)
    if host then
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", host, "TOPLEFT", 0, y)
    else T.ApplyPosition(bar, E.P.bar, "CENTER", 0, -210) end
    bar.icon:SetPoint("TOPLEFT", x, host and -11 or -16)
    bar.head:SetPoint("TOPLEFT", x + 52, host and -11 or -15)
    bar.line:SetPoint("TOPLEFT", x + 52, host and -33 or -37)
    bar.tip:SetPoint("TOPLEFT", x, host and -60 or -64)
    bar.cast:SetPoint("BOTTOMLEFT", x, host and 11 or 14)
    bar.line:SetWidth(host and 220 or BAR - 68 - 16)
    bar.close:SetShown(host == nil)
    bar.ask:SetShown(host ~= nil)
    bar.rule:SetShown(host ~= nil)
end

-- The job for the tab on top. Two for one player: the one I chose.
local function jobOf(key)
    local now = J.Current()
    local job = now and now.key == key and now or J.Find(key)
    if job and job ~= now then for _, j in ipairs(J.List()) do j.front = j == job or nil end end
    return job
end

-- Paid, and nothing of mine left to cast: Done is the button to press
local function wrapUp(job)
    local after = job.code == "po" or job.code == "tp" or job.code == "su"
    return job.traded and not job.unclear and (not after or job.opened ~= nil)
end

local function draw()
    local job = E.char and J.Current()
    local host, key, y
    if job and not job.demo then host, key, y = E.Talk.Host() end
    if host then
        job = jobOf(key)
    elseif job and B.closed and B.closed[job] then
        -- closed with the jobs of that time: one that came later is shown all the same
        job = nil
        for _, j in ipairs(J.List()) do if not B.closed[j] then job = j break end end
        for _, j in ipairs(job and J.List() or {}) do j.front = j == job or nil end
    end
    if not job then
        if bar then bar:Hide(); bar.job = nil end
        return
    end
    if not host then B.closed = nil end
    if not bar then build() end
    place(host, y)
    if bar.job ~= job then bar.job, bar.born = job, GetTime(); fold() end
    inFight(false)
    bar.icon:SetTexture(J.Icon(job))
    bar.head:SetText(J.Title(job))
    bar.line:SetText(who(job))
    bar.tip:SetText(job.unclear and "Ask what they need, then pick the service with the arrows above." or TIPS[job.code] or "Craft it with their materials, then trade it over.")
    local spell, label = B.CastFor(job)
    bar.invite:SetShown(not host and not job.demo and not E.InGroupWith(job.key))
    if host then
        local text, on = E.Talk.InviteState(job.key)
        bar.ask:SetLabel(text)
        bar.ask:SetEnabled(on)
    end
    if job.traded and not job.unclear then
        bar.tip:SetText(((job.paid or 0) > 0 and "Trade done, paid " .. E.Money(job.paid) or "Trade done, no gold") .. ". Click Done when the job is finished.")
    end
    bar.guide:SetShown(job.come ~= nil and job.come.x ~= nil)
    if job.come and not job.unclear then bar.tip:SetText(J.Where(job) .. " They wait there in an inn or city.") end
    bar.swap:SetShown(job.unclear or #S.Offered() > 1 or job.code == "tp")
    -- the row of small buttons closes up, and the title takes the room that is left
    local left, room = host and bar.ask or bar.close, host and host:GetWidth() - 70 - 122 or BAR - 68 - 40
    for _, b in ipairs({ bar.swap, bar.invite, bar.guide, bar.turn }) do
        if b == bar.turn then b:SetShown(#J.List() > 1) end
        if b:IsShown() then
            b:ClearAllPoints()
            b:SetPoint("RIGHT", left, "LEFT", -2, 0)
            left, room = b, room - 26
        end
    end
    bar.head:SetWidth(room)
    local unit, missing
    if job.code == "tp" and not job.unclear then
        local place = job.dest and S.Label("po", job.dest):gsub("^[^:]+: ", "")
        if place then bar.line:SetText(bar.line:GetText() .. ", to " .. place) end
        if job.there then
            bar.tip:SetText(spell and "You are with them. Open the portal, they click it." or "You are with them. Open a portal and pick their city.")
        else
            unit, missing = travel(job)
            bar.tip:SetText(missing or "Takes you to them. They must be resting in an inn or city too.")
            spell, label = nil, "Go to them"
        end
    end
    local camp
    if job.code == "st" and not job.unclear then
        camp, missing = station(job)
        if missing and not job.traded then bar.tip:SetText(missing) end
    end
    local list = portals(job)
    if list then spell, label = nil, job.code == "tp" and "Open portal" or "Cast portal" end
    bar.cast.menu = list ~= nil
    bar.cast.fold:SetShown(list ~= nil)
    bar.cast.text:SetPoint("CENTER", list and -8 or 0, 0)
    if menu and menu:IsShown() then if list then fillMenu(list) else fold() end end
    local ready = spell or unit or list or camp
    bar.cast:SetAttribute("type", (unit or camp) and "item" or spell and "spell" or nil)
    bar.cast:SetAttribute("item", unit and "item:" .. S.byCode.tp.item or camp and "item:" .. camp.item or nil)
    bar.cast:SetAttribute("unit", unit)
    bar.cast:SetAttribute("spell", spell)
    bar.cast.text:SetText(label)
    bar.cast:SetDead(not ready)
    local wrap = wrapUp(job)          -- one gold button: the one to press next
    bar.cast:SetKind(wrap and "plain" or "gold")
    bar.done:SetKind(wrap and "gold" or "plain")
    T.Color(bar.cast.fold, wrap and "text" or "ink")
    bar:Show()
end
local function refresh()
    if InCombatLockdown() then return end       -- run again after the fight
    draw()
    E.Talk.Layout()
    check()          -- a popup about what the window says now is not needed any more
end
B.Refresh = function()
    if InCombatLockdown() then inFight(true) end
    E.RunOutOfCombat(refresh)
end
E.RegisterEvent("PLAYER_REGEN_DISABLED", function()
    fold()
    if bar and bar.host then bar:Hide(); place(nil) end          -- still allowed in this event, not after it
    inFight(true)
    dim(true)
    E.After(0, E.Talk.Layout)
end)
E.RegisterEvent("PLAYER_REGEN_ENABLED", function() dim(false); refresh() end)

-- "Portal with pickup" moves on by itself: party, rest and scrolls change what the
-- button can do, and once the scroll is read the next click opens the portal
local function active() return B.Job() or E.char and J.Current() or nil end
local function visiting() local j = active(); return j and j.code == "tp" and j or nil end
for _, ev in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_UPDATE_RESTING", "BAG_UPDATE_DELAYED" }) do
    E.RegisterEvent(ev, function()
        local j = active()
        if visiting() or ev == "GROUP_ROSTER_UPDATE" or ev == "BAG_UPDATE_DELAYED" and j and j.code == "st" then B.Refresh() end
    end)
end
E.RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
    local j = visiting()
    if j and E.Str(unit) == "player" and E.Num(spell) == S.byCode.tp.itemSpell then
        j.there = true
        B.Refresh()
    end
end)

-- A portal of mine is up: the job on the bar knows it
E.RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
    local j, id = active(), E.Num(spell)
    if j and id and ART[id] and E.Str(unit) == "player" and portals(j) then J.Opened(j, id) end
end)

-- Several things in one job: each one cast brings up the next
E.RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
    local j = active()
    if not j or not j.recipes or j.code == "po" or S.byCode[j.code].cast or E.Str(unit) ~= "player" then return end
    local step = j.step or 1
    if E.Num(spell) == j.recipes[step] then
        j.step = step % #j.recipes + 1
        B.Refresh()
    end
end)

E.On("JOBS", B.Refresh)
E.On("OPEN", B.Refresh)
E.On("LOGIN", function() E.After(3, B.Refresh) end)
-- job: the one to show from now on
function B.ShowAgain(job)
    B.closed = nil
    if not (job and J.Has(job)) then B.Refresh() return end
    J.Choose(job)
    if E.Talk.Host() and not job.demo then E.Talk.Open(job, not job.unclear and J.What(job) or nil) end          -- their tab
end
