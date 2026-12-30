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
function J.Title(job) return J.What(job) end

function J.List() return E.char.jobs end
-- The job on screen: the one I chose, else the oldest
function J.Current()
    for _, j in ipairs(E.char.jobs) do if j.front then return j end end
    return E.char.jobs[1]
end
function J.Choose(job)
    for _, j in ipairs(E.char.jobs) do j.front = j == job or nil end
    changed()
end
-- The one after it in the list, and round again. Second: where the one on screen stands
function J.Next()
    local list, now = E.char.jobs, J.Current()
    for i, j in ipairs(list) do if j == now then return list[i % #list + 1], i end end
end

-- When something last happened with this job: taken, paid, a whisper, or "Keep it"
function J.Last(job)
    return math.max(job.at or 0, job.paidAt or 0, job.keptAt or 0, E.Talk.Last(job.key))
end

-- The service their market messages name: what they asked for, whatever I switched to since
local function deal(job) return job.wish and job.wish.code or job.code end

-- One job per player and service. Without a service: the one not traded yet, else the first.
function J.Find(key, code)
    local job, at
    for i, j in ipairs(E.char.jobs) do
        if j.key == key and (not code or j.code == code or deal(j) == code) then
            if code and j.code == code or not code and not j.traded then return j, i end
            if not job then job, at = j, i end
        end
    end
    return job, at
end

-- Goes over finished jobs of mine, not over services I paid for
function J.Earned()
    local i, list = 0, E.db.history
    return function()
        repeat i = i + 1 until not list[i] or list[i].side ~= "hire"
        if list[i] then return i, list[i] end
    end
end

-- What I earned in all. The history keeps 300 entries, these two go on.
local function earned()
    local t = E.db.earned
    if type(t) ~= "table" or type(t.paid) ~= "number" or type(t.jobs) ~= "number" then
        t = { paid = 0, jobs = 0 }
        for _, h in J.Earned() do t.paid, t.jobs = t.paid + (h.paid or 0), t.jobs + 1 end
        E.db.earned = t
    end
    return t
end

-- h.at: when it happened, if not just now. The list stays in order of time.
function J.Remember(h, quiet)
    local list, sum = E.db.history, earned()
    h.at, h.by = h.at or time(), E.MyKey()
    local i = #list
    while i > 0 and list[i].at > h.at do i = i - 1 end
    table.insert(list, i + 1, h)
    if h.side ~= "hire" then
        sum.paid, sum.jobs = sum.paid + (h.paid or 0), sum.jobs + 1
        if h.traded then E.Badges.Count(h.key) end
    end
    while #list > 300 do table.remove(list, 1) end
    if not quiet then changed() end
end

function J.Totals()
    local midnight, sum = E.Midnight(time()), earned()
    local t = { today = 0, todayJobs = 0, all = sum.paid, jobs = sum.jobs }
    for _, h in J.Earned() do
        if h.at >= midnight then t.today, t.todayJobs = t.today + h.paid, t.todayJobs + 1 end
    end
    return t
end

-- The last seven days, oldest first: { day = "Mon", paid = copper }
function J.Week()
    local out, from = {}, {}
    local noon = E.Midnight(time()) + 43200          -- a day can have 23 or 25 hours, its noon is safe to count from
    for i = 1, 7 do
        local t = noon - (7 - i) * 86400
        out[i], from[i] = { day = date("%a", t), paid = 0 }, E.Midnight(t)
    end
    for _, h in J.Earned() do
        for i = 7, 1, -1 do
            if h.at >= from[i] then out[i].paid = out[i].paid + h.paid break end
        end
    end
    return out
end

-- "Portal with pickup": job.dest is the portal they want, job.there says I reached them
function J.HearPlace(job, text, quiet)
    if job.code ~= "tp" then return end
    local _, id = S.Guess("po", text)
    if not id or id == job.dest then return end
    job.dest = id
    if job.wish and job.wish.code == "tp" then job.wish.dest = id end
    if not quiet then changed() end
end

local function add(o)
    local job = {
        key = o.key, addr = o.addr, name = o.name, class = o.class, code = o.code, what = o.guess, recipe = o.recipe, recipes = o.recipes, text = o.text or "",
        come = o.come, price = o.price or S.Price(o.code, o.recipe), market = o.market, at = time(), paid = 0, demo = o.demo, unclear = o.unclear,
    }
    table.insert(E.char.jobs, job)
    J.HearPlace(job, job.text, true)
    changed()
    return job
end

-- Where they wait for me, when I said that I come to them
function J.Where(d)
    if not d.come then return nil end
    return "Go to them: " .. (E.Places.Name(d.come) or "ask them where they are") .. "."
end

-- What they want, in words, and its picture
function J.What(d) return d.unclear and "Not clear yet" or d.what or d.guess or S.byCode[d.code].name end
function J.Icon(d) return d.unclear and "Interface\\Icons\\INV_Misc_QuestionMark" or S.byCode[d.code].icon end

-- They want something else of the same service, or say what they want at last
local function merge(job, row)
    if job.market and not row.market then return end          -- what we agreed on the market stands
    job.wish, job.step, job.dest, job.there, job.opened, job.unclear = nil, nil, nil, nil, nil, row.unclear
    job.code, job.what, job.recipe, job.recipes, job.text = row.code, row.guess, row.recipe, row.recipes, row.text or ""
    job.price, job.market = row.price or S.Price(row.code, row.recipe), row.market
    job.come = row.come
    job.addr, job.class = row.addr or job.addr, row.class or job.class
    J.HearPlace(job, job.text, true)
    changed()
end

-- A lead becomes a job, or goes into the one I have with them for that service
function J.Take(row)
    local job = J.Find(row.key, row.code)
    if not job then
        for _, j in ipairs(E.char.jobs) do if j.key == row.key and j.unclear then job = j end end
    end
    if job then merge(job, row) else job = add(row) end
    if row.market and not row.demo then E.Net.Send(E.Net.Pack("Y", job.price, row.code), row.addr) end
    E.Reader.Drop(row, true)
end

-- The Reply button. It says nothing for me: an empty whisper opens, and the job
-- starts once I wrote to them.
function J.Reply(row)
    if row.demo then J.Take(row) return end
    E.Talk.Open(row, not row.unclear and J.What(row) or nil, function()
        local now = E.Reader.wanted[row.id]
        -- too old for the list, but I did write to them; "gone" was skipped or called off
        if now or not row.gone then J.Take(now or row) end
    end)
end

-- From the invite buttons
function J.Invite(d)
    if d.demo then return end
    if E.InGroupWith(d.key) then E.Print("%s is already in your group.", d.name) else E.Invite(d.addr) end
end

-- The Invite button on a new customer's popup: they are my customer now, their tab
-- opens, and the invite goes out. Nothing is whispered.
function J.InviteLead(row)
    row = E.Reader.wanted[row.id] or row
    J.Take(row)
    if row.demo then return end
    E.Talk.Open(row, not row.unclear and J.What(row) or nil)
    E.Talk.Invite()
end

-------------------------------------------------------------------------------
--  Inviting by itself (Settings, off at first): the moment a customer is found
-------------------------------------------------------------------------------
J.AGAIN = 600          -- seconds before the same player can be invited by itself again
local ANSWER = 60      -- how long an invite keeps a place in my group
local invited = {}     -- [key] = when
local calling

-- Only alone or as the leader of a party with room: never into a raid, an instance or
-- a fight, and never while I'm away from the keyboard
local function canInvite()
    if InCombatLockdown() or E.Plain(E.Call(UnitIsAFK, "player")) or E.Plain(E.Call(IsInInstance)) or E.Call(IsInRaid) then return false end
    if E.Call(IsInGroup) and not E.Call(UnitIsGroupLeader, "player") then return false end
    local taken, t = math.max(E.Num(E.Call(GetNumGroupMembers)) or 0, 1), GetTime()
    for key, at in pairs(invited) do
        if t - at >= J.AGAIN then invited[key] = nil
        elseif t - at < ANSWER and not E.InGroupWith(key) then taken = taken + 1 end
    end
    return taken < 5
end

-- Once per request, however often they repeat it. An unclear one is no request yet.
function J.AutoInvite(row)
    if not E.P.autoInvite or row.demo or row.unclear or row.invited or not (E.char.open or row.market) then return end
    if E.InGroupWith(row.key) or not canInvite() or invited[row.key] then return end
    row.invited, invited[row.key], calling = true, GetTime(), row
    if not E.Invite(row.addr) then row.invited, invited[row.key] = nil, nil end
    calling = nil
end

-- Should the game ever refuse addons this call, it says so here: then the switch goes off
local function refused(addon, what)
    if addon ~= E.ADDON or not (calling or (E.Str(what) or ""):find("Invite")) or not E.P.autoInvite then return end
    if calling then calling.invited, invited[calling.key] = nil, nil end
    E.P.autoInvite = false
    E.Print("The game doesn't let addons invite without a click, so that switch is off again. The Invite buttons are still there.")
    E.Fire("OPTIONS_CHANGED")
    E.UI.Refresh()
end
E.RegisterEvent("ADDON_ACTION_FORBIDDEN", refused)
E.RegisterEvent("ADDON_ACTION_BLOCKED", refused)

-- They came: now they are my customer, so that what they pay counts. On the market my
-- yes also settles the price, so that stays a click.
E.RegisterEvent("GROUP_ROSTER_UPDATE", function()
    if not E.char then return end
    local came = {}
    for _, row in pairs(E.Reader.wanted) do
        if row.invited and not row.market and E.InGroupWith(row.key) then came[#came + 1] = row end
    end
    for _, row in ipairs(came) do J.Take(row) end
end)

-- I opened a portal for them. The job takes the city's name where they had named none.
function J.Opened(job, id)
    job.opened = job.opened or {}
    job.opened[id] = true
    if job.code == "tp" then job.dest = job.dest or id
    elseif (job.recipe or 0) == 0 and not job.recipes then
        job.recipe, job.what = id, S.Label("po", id)
        if not job.market and (job.paid or 0) == 0 then job.price = S.Price("po", id) end
    end
    changed()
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

-- An unclear wish, now that I know the service
function J.Clear(job, code, text)
    job.unclear, job.code, job.text = nil, code, text or job.text
    job.what, job.recipe = S.Guess(code, job.text)
    if not job.market then job.price = S.Price(code, job.recipe) end      -- the old price was a guess too
    J.HearPlace(job, job.text, true)
    changed()
end

-- The next service of mine, when the guess was wrong. What they asked for is kept
-- with its price and comes back when its turn comes round.
local WISH = { "code", "what", "recipe", "recipes", "price", "step", "dest", "there" }
function J.NextService(job)
    if job.unclear then J.Clear(job, job.code) return end
    if not job.wish then
        job.wish = {}
        for _, k in ipairs(WISH) do job.wish[k] = job[k] end
    end
    local wish = job.wish
    if job.code == "tp" then            -- first through my portals, then on to the next service
        local ids, i = S.Order("po", (function(t) for id in pairs(E.char.recipes.po or {}) do t[#t + 1] = id end return t end)({})), 0
        local first = wish.code == "tp" and wish.dest or nil
        for n, id in ipairs(ids) do if id == job.dest then i = n end end
        local to = ids[i + 1] or first and ids[1]
        if to and to ~= first and to ~= job.dest then job.dest = to changed() return end
    end
    local codes, at, has = {}, 0, false
    for i, s in ipairs(S.Offered()) do codes[i] = s.code; has = has or s.code == wish.code end
    if not has then codes[#codes + 1] = wish.code end
    for i, c in ipairs(codes) do if c == job.code then at = i end end
    local code = codes[at % #codes + 1]
    if code == wish.code then
        for _, k in ipairs(WISH) do job[k] = wish[k] end
    else
        job.code, job.recipes, job.step, job.dest, job.there = code, nil, nil, nil, nil
        job.what, job.recipe = S.Guess(code, job.text)
        job.price = S.Price(code, job.recipe)
        J.HearPlace(job, job.text, true)
    end
    changed()
end

local function remove(job)
    for i, j in ipairs(E.char.jobs) do if j == job then table.remove(E.char.jobs, i) return true end end
end

-- Is it still mine to do?
function J.Has(job)
    for _, j in ipairs(E.char.jobs) do if j == job then return true end end
    return false
end

local function log(job, at, quiet)
    J.Remember({ side = "work", code = job.code, what = job.unclear and "Other service" or J.Title(job), who = job.name, key = job.key,
        paid = job.paid or 0, traded = job.traded, at = at }, quiet)
end

local function finish(job, told)
    if remove(job) and not job.demo then
        if job.market and not told then E.Net.Send(E.Net.Pack("F", deal(job)), job.addr) end
        log(job)
        E.Bar.Rate(job, "b")
    end
    changed()
end
function J.Done(job) finish(job) end

function J.Drop(job)
    if (job.paid or 0) > 0 then finish(job) return end       -- their gold is not forgotten
    if remove(job) and job.market and not job.demo then E.Net.Send(E.Net.Pack("N", deal(job)), job.addr) end
    changed()
end

-- An old one that I let go: work with gold or a trade behind it is history, the rest just goes
function J.Close(job)
    if job.traded or (job.paid or 0) > 0 then finish(job) else J.Drop(job) end
end

-- The customer called it off on the market. After a trade it was a job all the same.
function J.Cancelled(key, code)
    for _, job in ipairs(E.char.jobs) do
        if job.key == key and job.market and (not code or deal(job) == code) then
            if job.traded or (job.paid or 0) > 0 then finish(job, true) return end
            remove(job)
            changed()
            E.Bar.Note(job.name .. " cancelled", "The job is off your list.", job.code)
            return
        end
    end
end

-------------------------------------------------------------------------------
--  The trade window: whose it is and what gold changed hands. Read only.
-------------------------------------------------------------------------------
local trade

-- Gold for a job or an order, and gold that came back. More than was paid is no change:
-- that gold was for something else.
local function pay(d, gold, back)
    d.traded = true
    local n = gold - back
    if (d.paid or 0) + n >= 0 then d.paid = (d.paid or 0) + n end
end

-- They paid so much that this can be the change
local function over(d, back) return (d.price or 0) > 0 and d.paid - back >= d.price end

-- Work and an order with one player at the same time: gold I get is for my work,
-- gold I give is for theirs
local function settle(work, hire, t)
    if work and hire then
        if t.gave > 0 and over(work, t.gave) and hire.price ~= t.gave then pay(work, t.got, t.gave)
        elseif t.got > 0 and over(hire, t.got) and work.price ~= t.got then pay(hire, t.gave, t.got)
        else
            if t.got > 0 or t.gave == 0 then pay(work, t.got, 0) end
            if t.gave > 0 or t.got == 0 then pay(hire, t.gave, 0) end
        end
    elseif work then pay(work, t.got, t.gave)
    elseif hire then pay(hire, t.gave, t.got) end
end

-- Finished in the last half hour: gold can still come after Done
local function late(key, side)
    local last
    for i = #E.db.history, 1, -1 do
        local h = E.db.history[i]
        if time() - h.at > 1800 then break end
        if h.key == key and h.by == E.MyKey() and (h.side == "hire") == (side == "hire") then
            if not h.traded then return h end
            last = last or h
        end
    end
    return last
end

-- Which of a player's running jobs or orders a trade is for. n: gold for it, or
-- below zero what came back. show: the one on the job bar.
local function running(list, key, n, show)
    local best, score
    for _, d in ipairs(list) do
        if d.key == key then
            local p = n < 0 and (d.paid or 0) >= -n and 32 or 0                -- change comes from what was paid
            if n >= 0 and not d.traded then p = 16 + (n > 0 and d.price == n and 8 or 0) end
            p = p + (d == show and 4 or 0) + (d.state == "taken" and 2 or 0)
            if not best or p > score then best, score = d, p end
        end
    end
    return best
end

local function traded(t)
    local net = t.got - t.gave
    local job, order = running(E.char.jobs, t.key, net, E.Bar.Job()), running(E.char.orders, t.key, -net)
    -- with both at once each side's gold counts for itself
    if job and order then
        job, order = running(E.char.jobs, t.key, t.got, E.Bar.Job()), running(E.char.orders, t.key, t.gave)
    end
    local work, hire = job or late(t.key, "work"), order or late(t.key, "hire")
    -- next to a running one, a finished one only takes gold it still waits for
    if job and not order and hire and (hire.traded or t.gave == 0) then hire = nil end
    if order and not job and work and (work.traded or t.got == 0) then work = nil end
    -- both finished: the gold says which
    if not job and not order and work and hire then
        if net > 0 then hire = nil elseif net < 0 then work = nil end
    end
    local before, workNew, hireNew = work and work.paid or 0, work and not work.traded, hire and not hire.traded
    local sum = earned()
    local spent = hire and hire.paid or 0
    settle(work, hire, t)
    -- a tip is for who did something for me; what a customer of mine gets is change
    if hire then E.Patron.Paid(hire.price, spent, hire.paid or 0) elseif not work then E.Patron.Loose(t.key, -net) end
    if job then
        if job.traded then job.paidAt = time() E.Fire("TRADED", job) end
    elseif work then
        sum.paid = sum.paid + work.paid - before
        if workNew and work.traded then
            E.Badges.Count(work.key)
            E.Bar.Rate({ key = work.key, name = work.who }, "b", work.at)
        end
    end
    if hire and not order and hireNew and hire.traded then E.Bar.Rate({ key = hire.key, name = hire.who }, "s", hire.at) end
    if work or hire then changed() end
    if order then E.Fire("MARKET") end
end

-- Whose window it is. The game may know the name only a moment after it opens.
local function partner(t)
    local name = not t.key and E.UnitFullName("NPC") or nil
    t.key = t.key or E.Key(name)
end

E.RegisterEvent("TRADE_SHOW", function()
    trade = { got = 0, gave = 0 }
    partner(trade)
end)
for _, ev in ipairs({ "TRADE_MONEY_CHANGED", "PLAYER_TRADE_MONEY", "TRADE_ACCEPT_UPDATE" }) do
    E.RegisterEvent(ev, function()
        if not trade or trade.closed then return end       -- the game may empty the window before it says "Trade complete"
        partner(trade)
        trade.got = E.Num(E.Call(GetTargetTradeMoney)) or trade.got
        trade.gave = E.Num(E.Call(GetPlayerTradeMoney)) or trade.gave
    end)
end
E.RegisterEvent("TRADE_CLOSED", function()
    -- "Trade complete" can come just after the window closes
    local t = trade
    if not t then return end
    t.closed = true
    E.After(2, function() if trade == t then trade = nil end end)
end)
-- The message has a number and a text, and either one will do
local function complete(id, msg)
    id, msg = E.Num(id), E.Str(msg)
    return id ~= nil and id == LE_GAME_ERR_TRADE_COMPLETE or msg ~= nil and msg == ERR_TRADE_COMPLETE
end
E.RegisterEvent("UI_INFO_MESSAGE", function(id, msg)
    if not trade or not complete(id, msg) then return end
    local t = trade
    trade = nil
    if t.key then traded(t) end
end)

-- What was paid goes to the history, the rest is too old to matter
E.On("LOGIN", function()
    local list = E.char.jobs
    for i = #list, 1, -1 do
        local job = list[i]
        local at = math.max(job.at or 0, job.paidAt or 0)
        if job.demo or time() - J.Last(job) > J.KEEP then
            table.remove(list, i)
            if not job.demo and (job.traded or (job.paid or 0) > 0) then log(job, at, true) end
        end
    end
    -- during a session nothing goes by itself: I am asked, once an hour
    E.Every(60, function()
        if InCombatLockdown() then return end
        for _, job in ipairs(E.char.jobs) do
            if not job.demo and time() - J.Last(job) > J.KEEP and time() - (job.askedAt or 0) > J.KEEP then
                job.askedAt = time()
                E.Fire("JOB_OLD", job)
                return
            end
        end
    end)
end)
