-------------------------------------------------------------------------------
--  Handyman / TestMode.lua
--  /handy test fills the market and the customer list with made-up players, so
--  everything can be tried alone. They bid, undercut and answer. Nothing is sent
--  for them, and until they are cleared your own offers and job stay private.
--  /handy test clear removes them. /handy test patron 1 (or 2) shows the Patron badge
--  on me, on my own screen only.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E
local X = {}
E.Test = X

local function person(name, class, map)
    return { key = E.Key(name), addr = name, name = name, class = class, map = map, demo = true }
end

-- E.char.testOpen: was I open before the test? Saved, so that a /reload in the middle
-- doesn't leave me open. Closed during the test stays closed.
local function reopen()
    if E.char.testOpen == false then E.char.open = false end
    E.char.testOpen = nil
end

-- Everything saved under a made-up name
local function forget()
    local db, c = E.db, E.char
    for _, list in ipairs({ db.ratings, c.given }) do
        for k in pairs(list) do if k:find("^[sb]:demo ") then list[k] = nil end end
    end
    for _, list in ipairs({ db.users, db.hidden, c.bids }) do
        for k in pairs(list) do if k:find("^demo ") then list[k] = nil end end
    end
    for k, row in pairs(c.leads or {}) do if type(row) == "table" and row.demo then c.leads[k] = nil end end
end

local function clear()
    local M = E.Market
    reopen()
    X.on = nil
    for k, v in pairs(E.Reader.wanted) do if v.demo then E.Reader.wanted[k] = nil end end
    for _, list in ipairs({ E.char.jobs, E.char.orders }) do
        for i = #list, 1, -1 do if list[i].demo then table.remove(list, i) end end
    end
    for k, d in pairs(M.offers) do if d.demo then M.offers[k] = nil end end
    for k, j in pairs(M.jobs) do if j.demo then M.jobs[k] = nil end end
    forget()
    E.Patron.Forget(true)
    if E.char.job and E.char.job.demo then E.char.job = nil end
    E.Fire("LEAD"); E.Fire("JOBS"); E.Fire("OPEN"); E.Fire("PLACES")
end

-- Made-up votes, only on made-up customers
local function votes(key, up, down)
    local list, day = {}, math.floor(time() / 86400)
    for i = 1, up + down do list["demo " .. i] = { [day] = { i <= up and 5 or 1, time() } } end
    E.db.ratings["b:" .. key] = list
    E.db.users[key] = time()
end

local function market(code, recipe)
    local M = E.Market
    local function offer(name, class, place, list, record)
        local d = person(name, class, place.map)
        d.place = place
        d.list, d.till, d.several = list, GetTime() + 3600, true
        M.offers[d.key] = d
        d.record = E.Badges.Read(record)
    end
    offer("Demo Alden", "PRIEST", { map = 1453, x = 0.49, y = 0.86, label = "Mage Quarter", fee = 5000 }, { en = { price = 12000, rank = 300, items = { [20034] = 22000, [23804] = 18000, [20025] = 15000, [1248661] = 12000 } } }, "172,81,63,2")
    offer("Demo Brisa", "MAGE", { map = 1453, x = 0.62, y = 0.71, label = "Trade District", point = true }, { en = { price = 14500, rank = 295, items = { [20034] = 24500, [20025] = 14500, [20023] = 9000 } }, po = { price = 5000, rank = 0, items = { [11416] = 5000, [11419] = 6000 } } }, "26,17,12,1")
    offer("Demo Corvin", "ROGUE", { map = 1455, x = 0.25, y = 0.72, label = "The Commons" }, { lo = { price = 1500, rank = 300, items = { [0] = 1500 } } }, "61,38,29,1")
    offer("Demo Gwen", "MAGE", { map = 1453, x = 0.51, y = 0.75, label = "Valley of Heroes", point = true, fee = 2500 },
        { fw = { price = 3500, rank = 0, items = { [10140] = 3500, [28612] = 3334 }, packs = { [10140] = { 2, 7000 }, [28612] = { 3, 10000 } } } }, "8,6,4,0")
    offer("Demo Dagna", "WARRIOR", { map = 1455, x = 0.5, y = 0.45, label = "The Great Forge" }, { bs = { price = 20000, rank = 300, items = { [0] = 20000 } } })
    local function job(name, class, c, id, text, price, ...)
        local j = person(name, class, 1453)
        j.id, j.recipe, j.code, j.text, j.price, j.at, j.till, j.seen, j.bids = 1, id, c, text, price, time() - 120, time() + 1500, GetTime(), {}
        for i, b in ipairs({ ... }) do
            local p = person(b[1], b[2])
            p.price, p.rank, p.at = b[3], 300, time() - 60 + i
            j.bids[p.key] = p
        end
        M.jobs[j.key] = j
        votes(j.key, 5, 1)
    end
    job("Demo Elric", "PALADIN", code, recipe, "I have the mats", 25000, { "Demo Alden", "PRIEST", 22000 }, { "Demo Brisa", "MAGE", 19500 })
    job("Demo Fenna", "HUNTER", "lo", 0, "Three lockboxes", 0)
    for name, p in pairs({ ["demo alden"] = { 2, 6 * 86400 }, ["demo brisa"] = { 1, 18 * 3600 }, ["demo elric"] = { 2, 6 * 86400 },
        ["demo fenna"] = { 1, 18 * 3600 }, ["demo customer"] = { 1, 18 * 3600 } }) do
        E.Patron.Demo(name, p[1], p[2] + 59)
    end
    E.Fire("MARKET"); E.Fire("PLACES")
end

-- How the made-up players answer
function X.Asked(who)
    E.After(3, function()
        local o
        for _, v in ipairs(E.char.orders) do if v.key == who.key and v.demo and v.state == "asked" then o = v end end
        if not o then return end
        o.state = "taken"
        local job = E.char.job
        if job and job.demo and job.picked == who.key then E.char.job = nil end        -- they come, so the request closes
        E.Bar.Note(o.name .. " takes your request", "They whisper you now. Pay them in the trade window.", o.code)
        E.Fire("MARKET")
    end)
end

local function bidOn(job, name, class, price)
    local p = person(name, class)
    p.price, p.rank, p.at = price, 300, time()
    job.bids[p.key] = p
    E.Fire("MARKET")
    return p
end

function X.Bid(job, mine)
    if job.fought then return end
    job.fought = true
    E.After(5, function()
        local under = E.Market.Under(mine.price, E.Market.Floor(job))
        if not under or not E.Market.jobs[job.key] or job.bids[mine.key] ~= mine then return end
        E.Fire("OUTBID", job, bidOn(job, "Demo Alden", "PRIEST", under))
    end)
end

function X.Posted(job)
    local start = job.price > 0 and job.price or 20000
    for i, b in ipairs({ { "Demo Brisa", "MAGE", 1 }, { "Demo Alden", "PRIEST", 0.9 }, { "Demo Brisa", "MAGE", 0.8 } }) do
        E.After(i * 3, function()
            if E.char.job == job then E.Fire("BID", job, bidOn(job, b[1], b[2], math.max(1, math.floor(start * b[3])))) end
        end)
    end
end

function X.Run(off)
    clear()
    if off then E.Patron.Preview(nil) E.Print("Demo players removed.") return end
    X.on, E.char.testOpen = true, E.char.open == true
    local offered = E.Services.Offered()
    local code = offered[1] and offered[1].code or "en"
    local first = offered[1] and E.Services.OnList(code)[1]
    market(code, first and first.id or code == "en" and 20034 or 0)
    if #offered > 0 then
        if not E.char.open then E.Offer.SetOpen(true) end
        local function lead(name, class, s, text, whisper)
            local row = person(name, class)
            row.id, row.code, row.text, row.at, row.whisper = row.key .. "/" .. s.code, s.code, text, time(), whisper
            E.Reader.wanted[row.id] = row
            E.Fire("LEAD", row, true)
        end
        lead("Demo Customer", "PALADIN", offered[#offered], "LF " .. offered[#offered].name:lower() .. ", will tip")
        lead("Demo Whisperer", "HUNTER", offered[1], "hey, can you do " .. offered[1].name:lower() .. "?", true)
    end
    E.UI.Open("market")
    E.Print("Demo players added. /handy test clear removes them.")
end

-- The badge and its sparkles on my own name. Nobody else sees it, and it saves nothing.
function X.Patron(rank)
    local r = E.Patron.RANKS[rank]
    if not r then E.Print("Type /handy test patron 1 for Patron, or /handy test patron 2 for Gilded Patron.") return end
    E.UI.Open()
    E.Patron.Preview(rank)
    E.UI.Refresh()
    E.Print("This is how %s looks on you. Only you see it, /handy test clear ends it.", r.name)
end

E.On("LOGIN", function()
    reopen()
    forget()
end)
-- "Never show this player again" is only for real players
E.On("HIDE", function(key) if key:find("^demo ") then E.db.hidden[key] = nil end end)
