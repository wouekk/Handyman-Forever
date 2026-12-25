-------------------------------------------------------------------------------
--  Handyman / Jobs.lua
--  The customers I took on, the gold they paid in the trade window, and the
--  history.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E
local S = E.Services

local J = {}
E.Jobs = J

J.KEEP = 3600          -- jobs survive a /reload for this long

local function changed() E.Fire("JOBS") end

-- "Enchant Weapon - Crusader" / "Enchanting"
function J.Title(job) return job.what or S.byCode[job.code].name end

function J.List() return E.char.jobs end
function J.Current() return E.char.jobs[1] end

function J.Find(key)
    for i, j in ipairs(E.char.jobs) do if j.key == key then return j, i end end
end

-- Goes over finished jobs of mine, not over services I paid for
function J.Earned()
    local i, list = 0, E.db.history
    return function()
        repeat i = i + 1 until not list[i] or list[i].side ~= "hire"
        if list[i] then return i, list[i] end
    end
end

function J.Remember(h)
    local list = E.db.history
    h.at, h.by = time(), E.MyKey()
    list[#list + 1] = h
    while #list > 300 do table.remove(list, 1) end
    changed()
end

function J.Totals()
    local d = date("*t")
    local midnight = time() - d.hour * 3600 - d.min * 60 - d.sec
    local t = { today = 0, todayJobs = 0, all = 0, jobs = 0 }
    for _, h in J.Earned() do
        t.all, t.jobs = t.all + h.paid, t.jobs + 1
        if h.at >= midnight then t.today, t.todayJobs = t.today + h.paid, t.todayJobs + 1 end
    end
    return t
end

-- The last seven days, oldest first: { day = "Mon", paid = copper }
function J.Week()
    local d, out = date("*t"), {}
    local midnight = time() - d.hour * 3600 - d.min * 60 - d.sec
    for i = 1, 7 do out[i] = { day = date("%a", midnight - (7 - i) * 86400 + 43200), paid = 0 } end
    for _, h in J.Earned() do
        local i = 7 - math.ceil((midnight - h.at) / 86400)
        if i > 7 then i = 7 end
        if out[i] then out[i].paid = out[i].paid + h.paid end
    end
    return out
end

-- "Portal with pickup": job.dest is the portal they want, job.there says I reached them
function J.HearPlace(job, text, quiet)
    if job.code ~= "tp" then return end
    local _, id = S.Guess("po", text)
    if not id or id == job.dest then return end
    job.dest = id
    if not quiet then changed() end
end

local function add(o)
    local job = {
        key = o.key, addr = o.addr, name = o.name, class = o.class, code = o.code, what = o.guess, recipe = o.recipe, recipes = o.recipes, text = o.text or "",
        price = o.price or S.Price(o.code, o.recipe), market = o.market, at = time(), paid = 0, demo = o.demo,
    }
    table.insert(E.char.jobs, job)
    J.HearPlace(job, job.text, true)
    changed()
    return job
end

-- What the Reply button whispers. {what} and {price} are filled in.
function J.ReplyText(row)
    local price = row.price or S.Price(row.code, row.recipe)
    local priceText = price > 0 and E.Money(price) or "tips welcome"
    local what = row.guess or S.byCode[row.code].name:lower()
    local text = E.char.reply ~= "" and E.char.reply or "Hi! I can do {what} for you, {price}. Sending an invite."
    if E.char.reply == "" and not E.P.inviteOnAccept then text = "Hi! I can do {what} for you, {price}." end
    if E.char.reply == "" and row.code == "tp" then
        text = "Hi! I come to you and open your portal, {price}. Please wait in an inn or city, I need you in my group."
        if not select(2, S.Guess("po", row.text or "")) then text = text .. " Where do you want to go?" end
    end
    local fill = { what = what, price = priceText }
    return (text:gsub("{(%a+)}", fill))
end

-- A lead becomes a job: one whisper and one invite, from my click
function J.Take(row)
    if J.Find(row.key) then return end
    if not row.demo then
        E.Whisper(row.addr, J.ReplyText(row))
        E.Talk.Open(row, row.guess or S.byCode[row.code].name)
        if E.P.inviteOnAccept and not E.InGroupWith(row.key) then E.Invite(row.addr) end
    end
    local job = add(row)
    if row.market and not row.demo then E.Net.Send(E.Net.Pack("Y", job.price), row.addr) end
    E.Reader.Drop(row, true)
end

-- From the invite buttons
function J.Invite(d)
    if d.demo then return end
    if E.InGroupWith(d.key) then E.Print("%s is already in your group.", d.name) else E.Invite(d.addr) end
end

-- Somebody standing next to me
function J.TakeTarget()
    local first = S.Offered()[1]
    local name = E.Plain(E.Call(UnitIsPlayer, "target")) and E.UnitFullName("target")
    local key = E.Key(name)
    if not first then E.Print("Switch on at least one service first.") return end
    if not key or key == E.MyKey() then E.Print("Target the customer first.") return end
    if J.Find(key) then return end
    local _, class = E.Call(UnitClass, "target")
    add({ key = key, addr = name, name = name, class = E.Str(class), code = first.code })
end

-- The next service of mine, when the guess was wrong
function J.NextService(job)
    if job.code == "tp" then            -- first through my portals, then on to the next service
        local ids, i = S.Order("po", (function(t) for id in pairs(E.char.recipes.po or {}) do t[#t + 1] = id end return t end)({})), 0
        for n, id in ipairs(ids) do if id == job.dest then i = n end end
        if ids[i + 1] then job.dest = ids[i + 1] changed() return end
    end
    local list, at = S.Offered(), 0
    if #list == 0 then return end
    for i, s in ipairs(list) do if s.code == job.code then at = i end end
    job.code = list[at % #list + 1].code
    job.what, job.recipe = S.Guess(job.code, job.text)
    job.recipes, job.step = nil, nil
    job.price = S.Price(job.code, job.recipe)
    job.dest, job.there = nil, nil
    J.HearPlace(job, job.text, true)
    changed()
end

local function remove(job)
    for i, j in ipairs(E.char.jobs) do if j == job then table.remove(E.char.jobs, i) return true end end
end

function J.Drop(job)
    remove(job)
    if job.market and not job.demo then E.Net.Send("N", job.addr) end
    changed()
end

function J.Done(job)
    if remove(job) and not job.demo then
        if job.market then E.Net.Send("F", job.addr) end
        J.Remember({ side = "work", code = job.code, what = J.Title(job), who = job.name, key = job.key, paid = job.paid or 0, traded = job.traded })
        E.Bar.Rate(job, "b")
    end
    changed()
end

-------------------------------------------------------------------------------
--  The trade window: whose it is and what gold changed hands. Read only.
-------------------------------------------------------------------------------
local trade

-- Done was pressed first and the trade came after: it still counts
local function late(t)
    for i = #E.db.history, 1, -1 do
        local h = E.db.history[i]
        if time() - h.at > 1800 then return end
        if h.key == t.key and h.by == E.MyKey() and not h.traded then
            local hire = h.side == "hire"
            h.traded = true
            h.paid = math.max(0, h.paid + (hire and t.gave - t.got or t.got - t.gave))
            changed()
            E.Bar.Rate({ key = h.key, name = h.who }, hire and "s" or "b")
            return
        end
    end
end

E.RegisterEvent("TRADE_SHOW", function()
    local name = E.UnitFullName("NPC")
    trade = { key = E.Key(name), got = 0, gave = 0 }
    if trade.key then
        -- the address the game itself gave me, where I have one
        local known = J.Find(trade.key) or E.Market.Order(trade.key) or E.Market.offers[trade.key]
        E.Fire("TRADING", known and known.addr or name)
    end
end)
for _, ev in ipairs({ "TRADE_MONEY_CHANGED", "PLAYER_TRADE_MONEY", "TRADE_ACCEPT_UPDATE" }) do
    E.RegisterEvent(ev, function()
        if not trade then return end
        trade.got = E.Num(E.Call(GetTargetTradeMoney)) or trade.got
        trade.gave = E.Num(E.Call(GetPlayerTradeMoney)) or trade.gave
    end)
end
E.RegisterEvent("TRADE_CLOSED", function()
    -- "Trade complete" can come just after the window closes
    local t = trade
    C_Timer.After(2, function() if trade == t then trade = nil end end)
end)
E.RegisterEvent("UI_INFO_MESSAGE", function(_, msg)
    if not trade or not ERR_TRADE_COMPLETE or E.Str(msg) ~= ERR_TRADE_COMPLETE then return end
    local t = trade
    trade = nil
    local job = t.key and J.Find(t.key)
    if job then
        job.traded = true
        job.paid = math.max(0, (job.paid or 0) + t.got - t.gave)
        changed()
    end
    local order = t.key and E.Market.Order(t.key)        -- or somebody I hired
    if order then
        order.traded = true
        order.paid = math.max(0, (order.paid or 0) + t.gave - t.got)
        E.Fire("MARKET")
    end
    if t.key and not job and not order then late(t) end
end)

E.On("LOGIN", function()
    local list = E.char.jobs
    for i = #list, 1, -1 do
        if list[i].demo or time() - (list[i].at or 0) > J.KEEP then table.remove(list, i) end
    end
end)
