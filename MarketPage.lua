-------------------------------------------------------------------------------
--  Handyman / MarketPage.lua
--  The Market page of the main window: who offers what, one row per player
--  that unfolds, the requests, one request with its bids, and the form that makes one.
--  In the code a request is a "job".
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E
local T, S, N, M = E.Theme, E.Services, E.Net, E.Market

local P = {}
E.MarketPage = P

local view, board, filter = "list", "offers", ""      -- view: list, job, post
local openKey                                          -- whose job is open
local unfolded = {}                                    -- [player key] = true: all they offer is listed
local fit                                              -- the next refresh gives back room no row needs
local ui = {}

-- Nobody is on the market without choosing it
local SHARED = "Join to see what other Handyman users offer and need. They see your name, class, zone, offers, requests, bids and stars. Leave any time in Settings."
local function off() return not E.P.market and not E.Test.on end

local function goLive()
    E.P.market = true
    E.Fire("SWITCH_MARKET", true)
end

local function show(v)
    view = v
    E.UI.Refresh()
end

function P.OpenJob(job)
    board = "jobs"
    if not (job.key == E.MyKey() and M.MyJob() or M.jobs[job.key]) then        -- closed since its button came up
        E.Print("That request is over.")
        return show("list")
    end
    openKey = job.key
    show("job")
end

local function openJob()
    if openKey == E.MyKey() then return M.MyJob() end
    return M.jobs[openKey or ""]
end

local function named(d) return ("|cff%s%s|r"):format(E.ClassHex(d.class), d.name) end

-- "a", "", nil, "b" -> "a, b"
local function join(...)
    local out = {}
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if v and v ~= "" then out[#out + 1] = v end
    end
    return table.concat(out, ", ")
end

local function minutes(till) return math.max(1, math.ceil((till - time()) / 60)) .. " min left" end
local function bidsText(n) return n == 0 and "No bids yet" or n == 1 and "1 bid" or n .. " bids" end
local function starsLine(key, side)
    local avg, n = E.Stars.Of(key, side)
    return avg and ("%.1f stars from %d player%s"):format(avg, n, n == 1 and "" or "s") or "No stars yet"
end
local function price(p) return E.PriceText(p) end
local function tokens() return S.SearchTokens(ui.search:GetText()) end

-- A row of service icons. pick(code) on a click; all = with an "All" button first
local function strip(parent, all, getter, pick)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(528, 32)
    f.cells = {}
    local x = 0
    if all then
        f.all = T.Button(f, "All", 44, 30, function() pick("") end)
        f.all:SetPoint("LEFT")
        x = 52
    end
    for i, s in ipairs(S.list) do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(30, 30)
        b:SetPoint("LEFT", x + (i - 1) * 34, 0)
        b.on = T.Fill(b, "BACKGROUND", "accent", 1, -1)
        b.on:SetPoint("TOPLEFT", -2, 2); b.on:SetPoint("BOTTOMRIGHT", 2, -2)
        T.OnAccent(function(r, g, bb) b.on:SetVertexColor(r, g, bb, 1) end)
        b.icon = T.Icon(b, 30)
        b.icon:SetPoint("CENTER")
        b.icon:SetTexture(s.icon)
        T.On(b, "OnClick", function() pick(s.code) end)
        T.Tip(b, function(_, t) T.TipLine(t, s.name) end)
        f.cells[s.code] = b
    end
    function f:Refresh()
        local now = getter()
        for code, b in pairs(self.cells) do
            b.on:SetShown(code == now)
            b.icon:SetAlpha((now == "" or code == now) and 1 or 0.45)
        end
        if self.all then self.all:SetKind(now == "" and "plain" or "quiet") end
    end
    return f
end

-------------------------------------------------------------------------------
--  Rows of the two boards
-------------------------------------------------------------------------------
local function makeRow(parent)
    local r = CreateFrame("Button", nil, parent)
    r.inset = 60
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.mark = T.Fill(r, "ARTWORK", "accent", 1)            -- mine
    r.mark:SetPoint("TOPLEFT", 3, -2); r.mark:SetPoint("BOTTOMLEFT", 3, 2)
    r.mark:SetWidth(2)
    T.OnAccent(function(cr, cg, cb) r.mark:SetVertexColor(cr, cg, cb, 1) end)
    r.icon = T.Icon(r, 34)
    r.icon:SetPoint("LEFT", 14, 0)
    r.name = T.Text(r, "strong")
    r.name:SetPoint("TOPLEFT", 60, -10)
    r.score = T.Score(r, r.name)
    r.sub = T.Text(r, "sub", "dim")
    r.sub:SetPoint("TOPLEFT", 60, -29)
    r.sub:SetWidth(262)
    r.no = T.IconButton(r, "close", 24, function() r.f2() end)
    r.no:SetPoint("RIGHT", -6, 0)
    r.yes = T.Button(r, "", 82, 28, function() if r.f1 then r.f1() end end)
    r.yes:SetPoint("RIGHT", -12, 0)
    r.price = T.Text(r, "strong", "gold", "RIGHT")
    r.cap = T.Text(r, "cap", "faint", "RIGHT")
    r.small = T.Icon(r, 20)                               -- one thing of an unfolded player
    r.small:SetPoint("LEFT", 62, 0)
    r.fold = T.Glyph(r, "down", 16, "dim")
    r.fold:SetPoint("RIGHT", -45, 0)
    T.Hover(r, r.yes, r.no)
    T.On(r, "OnClick", function(self, which)
        local it = self.item
        if which == "RightButton" then
            local d = it.group and it.group.who or it.offer and it.offer.who or it.job
            if d and not d.me and not d.demo then M.Hide(d.key) end
        elseif it.job then
            P.OpenJob(it.job)
        elseif it.group and it.folds then
            local key = it.group.who.key
            unfolded[key], fit = not unfolded[key] or nil, true
            E.UI.Refresh()
        end
    end)
    T.Tip(r, function(self, t)
        local it = self.item
        if it.child then
            local o = it.offer
            if o.recipe > 0 then E.Call(t.SetSpellByID, t, o.recipe) else T.TipLine(t, S.byCode[o.code].name) end
            if o.rival then T.TipLine(t, "Go lower sets your price to " .. E.Money(M.Under(o.rival) or 1) .. ".", "gold", true) end
            return
        end
        if it.group and not it.offer then
            local g = it.group
            t:AddLine(g.who.name)
            for _, p in ipairs(g.parts) do
                local now = g.who.list[p.code]          -- they may have dropped it since the last redraw
                local rank = now and now.rank or 0
                T.TipLine(t, S.byCode[p.code].name .. (rank > 0 and " " .. rank or ""))
            end
            if M.Zone(g.who.map) then T.TipLine(t, M.Zone(g.who.map), "dim") end
            T.TipLine(t, starsLine(g.who.key, "s"), "dim")
        elseif it.offer then
            local o = it.offer
            t:AddLine(o.who.name)
            T.TipLine(t, join(S.byCode[o.code].name .. (o.rank > 0 and " " .. o.rank or ""), M.Zone(o.who.map)))
            if o.chat then T.TipLine(t, o.text, "text", true) end
            if o.recipe and o.recipe > 0 then T.TipLine(t, S.Label(o.code, o.recipe), "gold") end
            T.TipLine(t, starsLine(o.who.key, "s"), "dim")
            if o.chat then T.TipLine(t, "Seen in public chat. No Handyman there, so you whisper them yourself.", "dim", true) end
            if o.rival then T.TipLine(t, "Go lower sets your price to " .. E.Money(M.Under(o.rival) or 1) .. ".", "gold", true) end
        elseif it.job then
            t:AddLine(it.job.name)
            for _, id in ipairs(M.Wants(it.job)) do T.TipLine(t, S.Label(it.job.code, id), "gold") end
            if M.Words(it.job) ~= "" then T.TipLine(t, M.Words(it.job), "text", true) end
            T.TipLine(t, "As a customer: " .. starsLine(it.job.key, "b"), "dim")
        else
            t:AddLine(it.order.name)
            T.TipLine(t, "Done moves it to History, where you can give stars.", "text", true)
        end
        if it.folds then T.TipLine(t, unfolded[it.group.who.key] and "Click to fold." or ("Click to see all %d."):format(it.group.all), "gold") end
        if not it.order and not (it.job or it.group and it.group.who or it.offer.who).me then T.TipLine(t, "Right-click: never show this player again.", "faint") end
    end)
    return r
end

local function button(r, label, fn, kind)
    r.yes:SetShown(label ~= nil)
    if label then
        r.yes:SetLabel(label)
        r.yes:SetKind(kind or "plain")
        r.yes:SetEnabled(fn ~= nil)
    end
    r.f1 = fn
end

-- Which row it is, and what of it a click counts on (T.List)
local function rowId(it)
    if it.order then return "order/" .. it.order.key .. "/" .. it.order.code, it.order.state end
    if it.job then return "job/" .. it.job.key .. "/" .. it.job.id end
    local o = it.offer
    if it.child then return "thing/" .. o.who.key .. "/" .. o.code .. o.recipe, o.price end
    if it.group then return "who/" .. it.group.who.key, o and o.code .. o.recipe .. "/" .. o.price end
    return "chat/" .. o.who.key, o.code
end

-- The words of a row end where the price, the line under it or the button begins.
-- right: where the price ends, counted from the right edge
local function makeRoom(r, right, narrow, order)
    local w = E.UI.INNER - 2
    local sum, note = r.price:GetStringWidth(), r.cap:GetStringWidth()
    if narrow then                                        -- one line: the note stands before the price
        r.cap:SetPoint("RIGHT", -math.max(190, right + sum + 12), 0)
        if note > 0 then right = math.max(190, right + sum + 12) + note else right = right + sum end
        T.Within(r.name, w - 94 - right - 12)
        return
    end
    T.Within(r.name, w - 60 - right - sum - 12 - r.score:Width())
    r.sub:SetWidth(math.min(order and w or 262, w - 60 - right - note - 10))
end

local TALL, LOW = 54, 38
local function rowHeight(it) return it.child and LOW or TALL end

-- One thing with its price: Ask, or Go lower on my own
local function thingButton(r, o)
    if o.me then
        button(r, o.rival and M.Under(o.rival) and "Go lower" or nil, function() M.GoLower(o) end)
    else
        local asked = M.Order(o.who.key, o.code)
        button(r, asked and "Asked" or "Ask", not asked and function() M.Ask(o) end or nil)
    end
end

-- The rows of one player: folded, or with what they offer below
local function putPlayer(rows, g, search)
    if g.chat then rows[#rows + 1] = { offer = g.chat } return end
    local one, open = #g.hits == 1, unfolded[g.who.key]
    rows[#rows + 1] = { group = g, offer = one and g.hits[1] or nil, folds = g.all > 1 }
    -- a search shows what it found without a click
    if not one and (open or search) then
        for _, t in ipairs(g.hits) do rows[#rows + 1] = { offer = t, child = true } end
    end
    if open then
        for _, t in ipairs(M.Rest(g)) do rows[#rows + 1] = { offer = t, child = true } end
    end
end

local function fillGroup(r, g)
    local names, code, n = {}, #g.parts == 1 and g.parts[1].code, #g.hits
    r.icon:SetTexture(S.byCode[code or g.parts[1].code].icon)
    if not code and g.who.class then r.icon:SetTexture("Interface\\Icons\\ClassIcon_" .. g.who.class) end
    r.name:SetText((g.me and "You" or named(g.who)) .. T.Code("dim") .. ": " .. (code and S.byCode[code].name or #g.parts .. " services") .. "|r")
    if code then
        for i = 1, math.min(3, n) do names[i] = S.Label(code, g.hits[i].recipe) end
    else
        for i, p in ipairs(g.parts) do names[i] = S.byCode[p.code].name .. (p.n > 1 and " (" .. p.n .. ")" or "") end
    end
    r.sub:SetText(table.concat(names, ", ") .. (code and n > 3 and "  " .. T.Code("faint") .. "+" .. n - 3 .. " more|r" or ""))
    r.price:SetText((g.mixed and "from " or "") .. price(g.price))
    r.cap:SetText(g.under > 0 and g.under .. " undercut" or M.Zone(g.who.map) or "")
    button(r)
end

local function fillRow(r, it)
    r.item = it
    local child = it.child or false
    if r.child ~= child then
        r.child = child
        r.icon:SetShown(not child); r.small:SetShown(child); r.sub:SetShown(not child)
        r.name:ClearAllPoints(); r.price:ClearAllPoints(); r.cap:ClearAllPoints()
        if child then
            r.name:SetPoint("LEFT", 94, 0)
            r.price:SetPoint("RIGHT", -106, 0)
            r.cap:SetPoint("RIGHT", -190, 0)
        else
            r.name:SetPoint("TOPLEFT", 60, -10)
            r.price:SetPoint("TOPRIGHT", -106, -10)
            r.cap:SetPoint("TOPRIGHT", -106, -29)
        end
    end
    r.no:SetShown(it.order ~= nil)
    r.fold:SetShown(it.folds and not it.offer or false)
    if it.child then
        local o = it.offer
        r.mark:SetShown(o.me or false)
        r.small:SetTexture(S.byCode[o.code].icon)
        r.name:SetText(S.Label(o.code, o.recipe))
        r.score:Set(nil)
        r.price:SetText(price(o.price))
        r.cap:SetText(o.rival == o.price and "tied for lowest" or o.best and "lowest" or o.rival and "lowest is " .. E.Money(o.rival) or "")
        thingButton(r, o)
        makeRoom(r, 106, true)
        return
    end
    r.yes:SetPoint("RIGHT", it.order and -34 or -12, 0)
    if it.order then
        local o = it.order
        r.mark:SetShown(true)
        r.icon:SetTexture(S.byCode[o.code].icon)
        r.name:SetText(named(o))
        r.score:Set(nil)
        local taken = o.state == "taken"
        r.sub:SetText(taken and "Does " .. (o.what or S.byCode[o.code].name) .. " for you. Pay in the trade window." or "Asked, waiting for an answer")
        r.price:SetText(price(o.price)); r.cap:SetText("")
        button(r, taken and "Done" or nil, taken and function() M.Finish(o) end or nil)
        r.f2 = function() M.DropOrder(o) end
    elseif it.group and not it.offer then
        local g = it.group
        r.mark:SetShown(g.me or false)
        r.score:Set(g.stars, g.votes)
        r.fold:SetGlyph(unfolded[g.who.key] and "up" or "down")
        fillGroup(r, g)
    elseif it.offer then
        local o, g = it.offer, it.group
        r.mark:SetShown(o.me or false)
        r.icon:SetTexture(S.byCode[o.code].icon)
        r.name:SetText(o.me and "You" or named(o.who))
        r.score:Set((g or o).stars, (g or o).votes)
        if o.chat then
            r.sub:SetText((T.Code("faint") .. "Chat %s|r  %s"):format(E.Ago(o.chat), o.text))
            r.price:SetText(""); r.cap:SetText("")
            button(r, o.who.asked and "Whispered" or "Whisper", not o.who.asked and function() M.Ask(o) end or nil)
        else
            r.sub:SetText(join(o.recipe > 0 and S.Label(o.code, o.recipe) or S.byCode[o.code].name .. (o.rank > 0 and " " .. o.rank or ""), M.Zone(o.who.map))
                .. (it.folds and "  " .. T.Code("faint") .. "+" .. g.all - 1 .. " more|r" or ""))
            r.price:SetText(price(o.price))
            r.cap:SetText(o.rival == o.price and "tied for lowest" or o.best and "lowest" or "")
            thingButton(r, o)
        end
    else
        local j, bids = it.job, M.Bids(it.job)
        local low, mine = bids[1], j.bids[E.MyKey()]
        r.mark:SetShown(j.me or mine ~= nil)
        r.icon:SetTexture(S.byCode[j.code].icon)
        r.name:SetText(j.me and "Your request" or named(j))
        r.score:Set(E.Stars.Of(j.key, "b"))
        r.sub:SetText(j.picked and "Waiting for " .. (j.pickedName or "them") .. " to answer" or join(M.Title(j), M.Note(j), M.Zone(j.map)))
        r.price:SetText(low and price(low.price) or j.price > 0 and E.Money(j.price) or "open")
        r.cap:SetText(low and (#bids == 1 and "1 bid" or "lowest of " .. #bids) or j.price > 0 and "pays up to" or "no bids yet")
        local label = j.me and "See offers" or not M.CanDo(j) and "View" or not mine and "Bid" or low == mine and "You lead" or "Go lower"
        button(r, label, function() P.OpenJob(j) end)
    end
    -- an order has two buttons, or only the small one
    local right = not it.order and 106 or r.yes:IsShown() and 128 or 42
    r.price:SetPoint("TOPRIGHT", -right, -10)
    makeRoom(r, right, false, it.order)
end

-------------------------------------------------------------------------------
--  Building
-------------------------------------------------------------------------------
local function buildList(page)
    local f = CreateFrame("Frame", nil, page)
    f:SetAllPoints()
    -- the two things to do here, always in sight
    ui.request = T.Button(f, "", 259, 34, function()
        if M.MyJob() then P.OpenJob(M.MyJob()) return end
        if filter ~= "" and filter ~= ui.code then P.Service(filter) end
        show("post")
    end, "plain", "bids")
    ui.request:SetPoint("TOPLEFT")
    T.Tip(ui.request, function(_, t) T.TipLine(t, "Say what you need done. Players who can do it send you their price, and you pick one.", "text", true) end)
    ui.offer = T.Button(f, "Offer a service", 259, 34, function() E.UI.Show("services") end, "plain", "shop")
    ui.offer:SetPoint("TOPRIGHT")
    T.Tip(ui.offer, function(_, t) T.TipLine(t, "Switch on what you do for others and set your prices. You can offer as many things as you like.", "text", true) end)
    ui.boards = T.Choice(f, { { "offers", "Offers" }, { "jobs", "Requests" } }, 92, function() return board end, function(v)
        board, ui.list.offset = v, 0
        E.UI.Refresh()
    end)
    ui.boards:SetPoint("TOPLEFT", 0, -46)
    ui.search = T.Search(f, 330, 28, "Search a recipe", function() ui.list.offset = 0; E.UI.Refresh() end)
    ui.search:SetPoint("LEFT", ui.boards, "RIGHT", 10, 0)
    ui.join = T.Button(f, "Join", 84, 28, function() goLive(); E.UI.Refresh() end, "gold")
    ui.join:SetPoint("TOPRIGHT", 0, -46)
    T.Tip(ui.join, function(_, t) T.TipLine(t, SHARED, "text", true) end)
    ui.strip = strip(f, true, function() return filter end, function(c)
        filter, ui.list.offset = filter == c and "" or c, 0
        E.UI.Refresh()
    end)
    ui.strip:SetPoint("TOPLEFT", 0, -84)
    ui.list = T.List(f, rowHeight, makeRow, fillRow, rowId)
    ui.list:SetPoint("TOPLEFT", 0, -126)
    ui.list:SetPoint("BOTTOMRIGHT", 0, 0)
    ui.more = T.Button(f, "", 130, 26, function()
        if ui.more.less then E.UI.Stretch(0) else E.UI.Stretch(E.UI.Stretched() + ui.list:Need() - ui.list:GetHeight()) end
        E.UI.Refresh()
    end, "quiet")
    ui.more:SetPoint("BOTTOM")
    ui.empty = CreateFrame("Frame", nil, ui.list)
    ui.empty:SetSize(360, 120)
    ui.empty:SetPoint("CENTER", 0, 4)
    T.Glyph(ui.empty, "bids", 32, "line"):SetPoint("TOP")
    ui.empty.head = T.Text(ui.empty, "head", "text", "CENTER")
    ui.empty.head:SetPoint("TOP", 0, -44)
    ui.empty.line = T.Wrap(T.Text(ui.empty, "sub", "dim", "CENTER"), 340, 3)
    ui.empty.line:SetPoint("TOP", 0, -66)
    return f
end

local function backButton(f, title)
    local b = T.IconButton(f, "back", 28, function() show("list") end, "Back to the market")
    b:SetPoint("TOPLEFT")
    local h = T.Text(f, "head")
    h:SetPoint("LEFT", b, "RIGHT", 8, 0)
    h:SetText(title)
    return h
end

local function makeBid(parent)
    local r = CreateFrame("Frame", nil, parent)
    r.name = T.Text(r, "strong")
    r.name:SetPoint("LEFT", 16, 0)
    r.score = T.Score(r, r.name)
    r.yes = T.Button(r, "", 82, 28, function() r.f1() end)
    r.yes:SetPoint("RIGHT", -12, 0)
    r.price = T.Text(r, "strong", "gold", "RIGHT")
    r.price:SetPoint("RIGHT", -106, 0)
    r.rank = T.Text(r, "sub", "faint", "RIGHT")
    return r
end

local function fillBid(r, b)
    local job = openJob()
    local low = job and M.Lowest(job)
    r.name:SetText(b.me and "You" or named(b))
    r.score:Set(E.Stars.Of(b.key, "s"))
    r.rank:SetText(b.listed and "List price" or b.rank > 0 and "Skill " .. b.rank or "")
    r.price:SetText(price(b.price))
    local right = math.max(190, 118 + r.price:GetStringWidth())
    r.rank:SetPoint("RIGHT", -right, 0)
    T.Within(r.name, E.UI.INNER - 2 - 16 - right - r.rank:GetStringWidth() - 12 - r.score:Width())
    r.yes:SetShown(job ~= nil and (job.me or b.me) or false)
    if job and job.me then
        -- one bidder at a time: until this one answers, no other can be picked
        r.yes:SetLabel(job.picked == b.key and "Picked" or "Pick")
        r.yes:SetKind(low and b.key == low.key and "gold" or "plain")
        r.yes:SetEnabled(not job.picked)
        r.f1 = function() M.Accept(b); show("list") end
    else
        r.yes:SetLabel("Take back")
        r.yes:SetKind("quiet")
        r.yes:SetEnabled(true)
        r.f1 = function() if job then M.TakeBack(job) end end
    end
end

-- The price in the field changed by itself a moment ago: a click was for the one before
local function sendBid()
    if ui.bidNew and GetTime() - ui.bidNew < 0.4 then return end
    local j, v = openJob(), E.ParseMoney(ui.bid:GetText())
    if not j or not M.CanDo(j) then return end
    if not v or v == 0 then E.Print("Write your price like 1g 50s or 50s.") return end
    ui.bid:ClearFocus()
    ui.bidFor = nil
    M.Bid(j, v)
end

local function buildJob(page)
    local f = CreateFrame("Frame", nil, page)
    f:SetAllPoints()
    ui.jobHead = backButton(f, "")
    ui.jobClose = T.Button(f, "Close this request", nil, 28, function() M.CloseJob(); show("list") end, "quiet")
    ui.jobClose:SetPoint("TOPRIGHT")
    local c = T.Card(f)
    c:SetPoint("TOPLEFT", 0, -40); c:SetPoint("TOPRIGHT", 0, -40)
    c:SetHeight(108)
    ui.jobIcon = T.Icon(c, 44)
    ui.jobIcon:SetPoint("TOPLEFT", 16, -16)
    ui.jobText = T.Wrap(T.Text(c, "strong"), 310, 3)
    ui.jobText:SetPoint("TOPLEFT", 76, -15)
    ui.jobWho = T.Text(c, "sub", "dim")
    ui.jobWho:SetPoint("BOTTOMLEFT", 76, 15)
    ui.jobWho:SetWidth(330)
    ui.jobPrice = T.Text(c, "title", "gold", "RIGHT")
    ui.jobPrice:SetPoint("TOPRIGHT", -16, -14)
    ui.jobCap = T.Text(c, "cap", "faint", "RIGHT")
    ui.jobCap:SetPoint("TOPRIGHT", -16, -42)
    ui.bidsHead = T.Text(f, "head")
    ui.bidsHead:SetPoint("TOPLEFT", 2, -166)
    ui.bids = T.List(f, 44, makeBid, fillBid, function(b) return b.key, b.price end)
    ui.bids:SetPoint("TOPLEFT", 0, -192)
    ui.bids:SetPoint("BOTTOMRIGHT", 0, 46)
    ui.noBids = T.Text(ui.bids, "sub", "dim", "CENTER")
    ui.noBids:SetPoint("CENTER")
    ui.foot = T.Text(f, "sub", "faint")
    ui.foot:SetPoint("BOTTOMLEFT", 2, 9)
    ui.send = T.Button(f, "Bid", 110, 32, sendBid, "gold", "bids")
    ui.send:SetPoint("BOTTOMRIGHT")
    ui.bid = T.Field(f, 110, 32, "Your price")
    ui.bid:SetPoint("RIGHT", ui.send, "LEFT", -8, 0)
    ui.bid:SetMaxLetters(14)
    T.Color(ui.bid, "gold")
    T.On(ui.bid, "OnEnterPressed", sendBid)
    for _, x in ipairs({ ui.bid, ui.send }) do
        T.Hook(x, "OnLeave", function() if ui.bidHeld then ui.bidHeld = nil; E.UI.Refresh() end end)
    end
    return f
end

-- Where a thing is among those chosen, or nil
local function picked(id)
    for i, v in ipairs(ui.picked) do if v == id then return i end end
end

-- The form asks for another service: what was chosen and written was for the last one
function P.Service(code)
    if ui.code ~= code then
        ui.code, ui.picked = code, {}
        ui.text:ClearFocus(); ui.text:SetText("")
    end
    ui.need:ClearFocus(); ui.need:SetText("")
    ui.found.offset = 0
end

local function buildPost(page)
    local f = CreateFrame("Frame", nil, page)
    f:SetAllPoints()
    backButton(f, "Request a service")
    ui.pick = strip(f, false, function() return ui.code end, function(code)
        P.Service(code)
        P.Refresh()
    end)
    ui.pick:SetPoint("TOPLEFT", 2, -42)
    ui.need = T.Search(f, 528, 32, "Search", function() ui.found.offset = 0; P.Refresh() end)
    ui.need:SetPoint("TOPLEFT", 0, -84)
    ui.need:SetMaxLetters(60)
    ui.found = T.List(f, 32, function(parent)
        local r = CreateFrame("Button", nil, parent)
        r.name = T.Text(r, "body")
        r.name:SetPoint("LEFT", 16, 0)
        r.name:SetWidth(330)
        r.sell = T.Text(r, "cap", "faint", "RIGHT")
        r.sell:SetPoint("RIGHT", -40, 0)
        r.tick = T.Glyph(r, "check", 16, "accent")
        r.tick:SetPoint("RIGHT", -14, 0)
        T.OnAccent(function(cr, cg, cb) r.tick:SetVertexColor(cr, cg, cb, 1) end)
        T.Hover(r)
        T.On(r, "OnClick", function(self)
            if not self.id then return end
            local at = picked(self.id)
            if at then table.remove(ui.picked, at)
            elseif #ui.picked < M.MAX_WANTS then ui.picked[#ui.picked + 1] = self.id
            else E.Print("A request can have %d things at most.", M.MAX_WANTS) end
            ui.need:ClearFocus()
            P.Refresh()
        end)
        T.Hook(r, "OnEnter", function(self)
            if not self.id then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            E.Call(GameTooltip.SetSpellByID, GameTooltip, self.id)
            GameTooltip:Show()
        end)
        r:HookScript("OnLeave", function() GameTooltip:Hide() end)
        return r
    end, function(r, it)
        r.id = it.id
        if not it.id then                                 -- the last row of a list that was cut
            r.name:SetText("More, search to find them")
            T.Within(r.name, 330)
            T.Color(r.name, "faint")
            r.tick:Hide()
            r.sell:SetText("")
            return
        end
        r.name:SetText(S.Label(ui.code, it.id))
        T.Color(r.name, picked(it.id) and "text" or "dim")
        r.tick:SetShown(picked(it.id) ~= nil)
        r.sell:SetText(it.n == 0 and "" or it.n .. " seller" .. (it.n == 1 and "" or "s") .. (it.low and ", from " .. E.Money(it.low) or ""))
        T.Within(r.name, math.min(330, E.UI.INNER - 2 - 16 - 40 - r.sell:GetStringWidth() - 12))
    end, function(it) return it.id or "more" end)
    ui.found:SetPoint("TOPLEFT", 0, -124); ui.found:SetPoint("BOTTOMRIGHT", 0, 106)
    ui.nothing = T.Wrap(T.Text(ui.found, "sub", "dim", "CENTER"), 400, 3)
    ui.nothing:SetPoint("CENTER", 0, 4)
    ui.text = T.Field(f, 528, 32, "Anything else they should know")
    ui.text:SetPoint("BOTTOMLEFT", 0, 62)
    ui.text:SetMaxLetters(80)
    ui.mats = T.Switch(f, function() return E.P.haveMats end, function(v) E.P.haveMats = v end)
    ui.mats:SetPoint("BOTTOMRIGHT", -2, 68)
    T.Tip(ui.mats, function(_, t) T.TipLine(t, "On: you bring the materials. Everybody who sees your request reads it.", "text", true) end)
    ui.matsText = T.Text(f, "strong", "text", "RIGHT")
    ui.matsText:SetPoint("RIGHT", ui.mats, "LEFT", -10, 0)
    ui.matsText:SetText(M.MATS)
    ui.most = T.Field(f, 190, 34, "The most you pay")
    ui.most:SetPoint("BOTTOMLEFT", 0, 12)
    ui.most:SetMaxLetters(14)
    T.Color(ui.most, "gold")
    ui.go = T.Button(f, "Get offers", 168, 38, function()
        local v = E.ParseMoney(ui.most:GetText())
        if not v then E.Print("Write a price like 1g 50s or 50s, or leave it empty.") return end
        if off() then goLive() end
        local words = #ui.picked == 0 and not S.Single(ui.code) and ui.need:GetText() or ""
        local note = ui.text:GetText()
        if M.Post(ui.code, ui.picked, words .. (words ~= "" and note ~= "" and ", " or "") .. note, v, E.P.haveMats) == false then return end
        for _, x in ipairs({ ui.need, ui.text, ui.most }) do x:ClearFocus(); x:SetText("") end
        ui.picked = {}
        P.OpenJob(M.MyJob())
    end, "gold", "bids")
    ui.go:SetPoint("BOTTOMRIGHT", 0, 10)
    ui.chosen = T.Text(f, "sub", "faint", "RIGHT")
    ui.chosen:SetPoint("RIGHT", ui.go, "LEFT", -12, 0)
    ui.chosen:SetWidth(150)
    local tip = CreateFrame("Frame", nil, f)
    tip:SetAllPoints(ui.chosen)
    T.Tip(tip, function(_, t)
        t:AddLine(S.byCode[ui.code].name)
        for _, id in ipairs(ui.picked) do T.TipLine(t, S.Label(ui.code, id)) end
        if #ui.picked > 1 then T.TipLine(t, "Players bid one price for all of it.", "dim", true) end
    end)
    return f
end

function P.Build(page)
    ui.code, ui.picked = "en", {}
    ui.views = { list = buildList(page), job = buildJob(page), post = buildPost(page) }
    for _, l in ipairs({ ui.list, ui.bids, ui.found }) do l.settled = E.UI.Refresh end
end

-------------------------------------------------------------------------------
--  Filling
-------------------------------------------------------------------------------
local function status()
    if not E.P.market then return "You are not on the live market. Sellers seen in chat still show here." end
    if N.state == "joining" or N.state == "off" then return "Connecting to the live market." end
    if N.state == "full" then return "Not connected: all your chat channels are in use. Leave one to join." end
    if N.state == "refused" then return "Not connected: the game doesn't let this account send. Chat sellers still show." end
    local n = M.Players()
    return n == 0 and "Live. Nobody else is offering right now." or n == 1 and "Live, 1 other player offers." or "Live, " .. n .. " other players offer."
end

-- More rows than the window has room for: "Show more" makes it taller, as far as
-- the screen goes, and from there the list scrolls.
local MORE = 34
local function stretch()
    local now = E.UI.Stretched()
    local room, need = ui.views.list:GetHeight() - 126, ui.list:Need()
    if now > 0 and fit and need + MORE < room then
        E.UI.Stretch(now - (room - need - MORE))
        now, room = E.UI.Stretched(), ui.views.list:GetHeight() - 126
    end
    fit = nil
    local over = need > room - (now > 0 and MORE or 0)
    local grow = over and E.UI.CanStretch()
    ui.more:SetShown(grow or now > 0)
    ui.more.less = not grow
    ui.more:SetLabel(grow and "Show more" or "Show less")
    ui.list:SetPoint("BOTTOMRIGHT", 0, (grow or now > 0) and MORE or 0)
    ui.list:Refresh()
end

local function refreshList()
    ui.boards:Refresh()
    ui.strip:Refresh()
    ui.request:SetLabel(M.MyJob() and "Your request" or "Request a service")
    ui.join:SetShown(off())
    ui.search:SetWidth(off() and 236 or 330)
    local rows = {}
    for _, o in ipairs(E.char.orders) do rows[#rows + 1] = { order = o } end
    if board == "offers" then
        for _, g in ipairs(M.ByPlayer(filter, tokens())) do putPlayer(rows, g, #tokens() > 0) end
    else
        for _, j in ipairs(M.Jobs(filter, tokens())) do rows[#rows + 1] = { job = j } end
    end
    ui.list:SetItems(rows, E.UI.live)
    stretch()
    ui.empty:SetShown(#rows == 0 and #ui.list.items == 0)
    if off() then
        ui.empty.head:SetText("You are not on the live market")
        ui.empty.line:SetText(SHARED)
        return
    end
    if #tokens() > 0 and board == "jobs" then
        ui.empty.head:SetText("No request has those words")
        ui.empty.line:SetText("Try another word, or empty the search to see every request.")
        return
    end
    if #tokens() > 0 then
        ui.empty.head:SetText("Nobody has that right now")
        ui.empty.line:SetText("Request it, and players who can make it send you their price.")
        return
    end
    ui.empty.head:SetText(board == "offers" and "No offers right now" or "No requests right now")
    ui.empty.line:SetText(board == "offers" and "Players with Handyman who open for work show up here with their prices, and so does anyone who sells a service in chat."
        or "Players who need something show up here the moment they ask.")
end

-- Why I can't bid: "You have 1 of the 2, and this asks for both."
local function canSome(j)
    local wants, n = M.Wants(j), 0
    for _, id in ipairs(wants) do if S.Knows(j.code, id) then n = n + 1 end end
    if #wants < 2 then return "You don't have this recipe." end
    return ("You can do %d of %d, and one bid is for all."):format(n, #wants)
end

local function refreshJob()
    local j = openJob()
    if not j then view = "list" return P.Refresh() end
    local bids = M.Bids(j)
    local low, mine = bids[1], j.bids[E.MyKey()]
    ui.jobHead:SetText(j.me and "Your request" or S.byCode[j.code].name)
    ui.jobClose:SetShown(j.me or false)
    ui.jobIcon:SetTexture(S.byCode[j.code].icon)
    ui.jobText:SetText(M.Title(j) .. (M.Note(j) ~= "" and "\n" .. T.Code("dim") .. M.Note(j) .. "|r" or ""))
    local avg, n = E.Stars.Of(j.key, "b")
    ui.jobWho:SetText(join(j.me and "You" or named(j), avg and ("%.1f stars (%d)"):format(avg, n), M.Zone(j.map), minutes(j.till)))
    ui.jobPrice:SetText(low and price(low.price) or j.price > 0 and E.Money(j.price) or "Open")
    ui.jobCap:SetText(low and (low.listed and "lowest offer" or "lowest bid") .. (j.price > 0 and ", pays up to " .. E.Money(j.price) or "") or j.price > 0 and "pays up to" or "to any bid")
    ui.bidsHead:SetText(j.me and (#bids == 1 and "1 offer" or #bids .. " offers") or bidsText(#bids))
    -- the words end before the price and the line under it
    ui.jobText:SetWidth(math.min(310, E.UI.INNER - 76 - 16 - 12 - math.ceil(math.max(ui.jobPrice:GetStringWidth(), ui.jobCap:GetStringWidth()))))
    ui.bids:SetItems(bids, E.UI.live)
    ui.noBids:SetShown(#bids == 0 and #ui.bids.items == 0)
    ui.noBids:SetText(j.me and "Offers show up here the moment they come in." or "Be the first.")
    local can = M.CanDo(j)
    ui.bid:SetShown(can); ui.send:SetShown(can)
    ui.foot:SetText(j.picked and "Waiting for " .. (j.pickedName or "them") .. " to answer." or j.me and "They whisper you once you pick one." or not can and (S.mine[j.code] and canSome(j) or "You don't have this service.")
        or mine and low == mine and "You have the lowest bid." or mine and "Somebody is under your bid." or "")
    if can and not ui.bid:HasFocus() then
        -- a fresh suggestion whenever the lowest bid moves
        local want = j.key .. j.id .. "/" .. (low and low.price or 0) .. (low == mine and "me" or "")
        -- not while the mouse is on it: what is there now is what the click would send
        local at = E.UI.live and (ui.bid:IsMouseOver() or ui.send:IsMouseOver())
        if ui.bidFor ~= want and at then
            ui.bidHeld = true
        elseif ui.bidFor ~= want then
            ui.bidFor, ui.bidHeld, ui.bidNew = want, nil, E.UI.live and GetTime() or nil
            local p
            if low then p = low ~= mine and M.Under(low.price) or low.price
            else p = M.MyPrice(j)
                if j.price > 0 and (p == 0 or p > j.price) then p = j.price end end
            ui.bid:SetText(p > 0 and E.Money(p) or "")
        end
    end
    ui.send:SetLabel(mine and "Change" or "Bid")
end

local MOST = 80              -- things to choose from at once
function P.Refresh()
    for k, f in pairs(ui.views) do f:SetShown(k == view) end
    E.UI.SetSub(status())
    if view ~= "list" then E.UI.Stretch(0) end
    if view == "list" then refreshList()
    elseif view == "job" then refreshJob()
    else
        ui.pick:Refresh()
        local rows, listed = {}, {}
        local found = S.Single(ui.code) and {} or S.Catalogue(ui.code, S.SearchTokens(ui.need:GetText()), MOST + 1)
        local more = #found > MOST and table.remove(found) ~= nil
        for _, id in ipairs(found) do listed[id] = true end
        local function put(id)
            local n, low = M.Sellers(ui.code, id)
            rows[#rows + 1] = { id = id, n = n, low = low }
        end
        for _, id in ipairs(ui.picked) do if not listed[id] then put(id) end end      -- chosen before this search
        for _, id in ipairs(found) do put(id) end
        if more then rows[#rows + 1] = {} end
        ui.found:SetItems(rows, E.UI.live)
        ui.nothing:SetShown(#rows == 0)
        local name = S.byCode[ui.code].name
        ui.nothing:SetText(S.byCode[ui.code].ask or S.Single(ui.code) and name .. ". Write below what they should know." or
            "No recipe with that name yet. Request it anyway, and whoever does " .. name:lower() .. " sees your words.")
        ui.need.hint:SetText("Pick one or more. Search " .. name:lower())
        ui.need:SetShown(not S.Single(ui.code))
        local mats = S.TakesMats(ui.code)
        ui.mats:SetShown(mats); ui.matsText:SetShown(mats)
        ui.mats:Refresh()
        ui.text:SetWidth(mats and 528 - 38 - 28 - math.ceil(ui.matsText:GetStringWidth()) or 528)
        ui.chosen:SetText(#ui.picked > 1 and #ui.picked .. " chosen, one price" or ui.picked[1] and S.Label(ui.code, ui.picked[1]) or name)
        ui.go:SetLabel(off() and "Join, get offers" or "Get offers")
    end
end

-- Once in a while, for the minutes that are left
local last = 0
function P.Tick()
    if GetTime() - last < 20 then return end
    last = GetTime()
    E.UI.Refresh()
end
