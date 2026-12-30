-------------------------------------------------------------------------------
--  Handyman / Patron.lua
--  Patron and Gilded Patron: badges for players who tip well. For looks only,
--  and without a tooltip (Marcin):
--  nothing here may ever change an order, a price or what somebody can do.
--    * HandymanDB.patron = { tips = { { amount, ts } }, rank, expiresAt, unseen }.
--      A tip is what I paid on top of the price, in a completed trade with somebody
--      who did a service for me (Jobs.lua tells). Tips count for 24 hours.
--    * Message: T~rank~expires, to everybody with my other repeats and to whom I ask
--      for a service. Older versions don't know it and ignore it. Without a rank
--      nothing is sent; a rank of 0 takes back what was said.
--    * The word comes from the player it is about. Handyman can't check the tips,
--      only that no time is longer than a week.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E
local N = E.Net

local P = {}
E.Patron = P

local DAY, WEEK, MAX = 86400, 604800, 500
P.RANKS = {
    { name = "Patron", file = "badge_patron", tips = 50000, lasts = DAY },
    { name = "Gilded Patron", file = "badge_gilded_patron", tips = 100000, lasts = WEEK },
}

local heard = {}          -- [key] = { rank, till }
local preview             -- { rank, till }: /handy test patron, only on my own screen

-- The server's clock is the same for everybody
local function now() return E.Num(E.Call(GetServerTime)) or time() end

-------------------------------------------------------------------------------
--  My tips
-------------------------------------------------------------------------------
-- What I really earned: rank and until when
local function earned()
    local d, t = E.db.patron, now()
    if d.rank > 0 and t >= d.expiresAt then d.rank, d.expiresAt = 0, 0 end
    return d.rank, math.min(d.expiresAt, t + WEEK)
end

-- Tips of the last 24 hours, older ones go
local function sum()
    local tips, t, n = E.db.patron.tips, now(), 0
    for i = #tips, 1, -1 do
        if t - tips[i].ts > DAY then table.remove(tips, i) else n = n + tips[i].amount end
    end
    return n
end
P.Sum = sum

-- amount: copper, or below zero when they gave some of a tip back
local function add(amount)
    local d, t = E.db.patron, now()
    local total = sum()
    if amount < 0 then          -- off the newest ones
        while amount < 0 and d.tips[1] do
            local last = d.tips[#d.tips]
            local cut = math.min(last.amount, -amount)
            last.amount, amount = last.amount - cut, amount + cut
            if last.amount == 0 then table.remove(d.tips) end
        end
        return
    end
    if amount == 0 then return end
    d.tips[#d.tips + 1] = { amount = amount, ts = t }
    total = total + amount
    local was = earned()
    local new = total >= P.RANKS[2].tips and 2 or total >= P.RANKS[1].tips and 1 or 0
    if new == 0 or new < was then return end
    d.rank, d.expiresAt = new, t + P.RANKS[new].lasts
    P.Tell()
    if new > was then
        d.unseen = true
        E.Fire("PATRON_UP")
    end
    E.Fire("PATRON")
end

-- Gold for a service I had asked for: its price, and what was paid before and after this trade
function P.Paid(price, before, after)
    if not price then return end
    add(math.max(0, after - price) - math.max(0, before - price))
end

-- Gold for a player I had no order with. It counts when they sell something, and the
-- dearest thing on their list that it covers is taken for what I bought.
function P.Loose(key, gold)
    if gold <= 0 then return end
    local d = E.Market.offers[key]
    if d then
        local best, tips = 0, false
        for _, o in pairs(d.list) do
            for id, p in pairs(o.items) do
                p = o.packs and o.packs[id] and o.packs[id][2] or p
                if p == 0 then tips = true elseif p <= gold and p > best then best = p end
            end
        end
        if best > 0 or tips then add(gold - best) end
        return
    end
    -- seen selling in chat: the price is not known, unless they said that they work for tips
    for _, c in pairs(E.Market.chat) do
        local text = c.key == key and c.text:lower()
        if text and text:find("%f[%a]tips?%f[%A]") and not text:find("%d%s*[gsc]%f[%A]") then add(gold) return end
    end
end

-------------------------------------------------------------------------------
--  Who has which rank
-------------------------------------------------------------------------------
-- Rank and until when, or 0
function P.Of(key)
    if not key then return 0, 0 end
    local t = now()
    if key == E.MyKey() then
        if preview and preview.till > t then return preview.rank, preview.till end
        return earned()
    end
    local h = heard[key]
    if not h or h.till <= t then return 0, 0 end
    return h.rank, math.min(h.till, t + WEEK)
end

function P.Tell(to)
    local rank, till = earned()
    if rank > 0 then N.Send(N.Pack("T", rank, till), to, "T") end
end

local function put(key, rank, till)
    local h, t = heard[key], now()
    if rank == 0 or till <= t then
        heard[key] = nil
        if h then E.Fire("PATRON") end
        return
    end
    if not h then
        local n = 0
        for _ in pairs(heard) do n = n + 1 end
        if n >= MAX then return end
    end
    heard[key] = { rank = rank, till = math.min(till, t + WEEK) }
    if not h or h.rank ~= rank then E.Fire("PATRON") end
end

N.On("T", function(from, f)
    local rank, till = N.Int(f[2], 0, #P.RANKS), N.Int(f[3], 0, math.huge)
    if rank and till then put(from.key, rank, till) end
end)

-- Off the market, or the end of the made-up players
function P.Forget(demo)
    for k in pairs(heard) do if (k:find("^demo ") ~= nil) == (demo or false) then heard[k] = nil end end
    E.Fire("PATRON")
end
E.On("HIDE", function(key) if key then heard[key] = nil end end)

-- For /handy test. A made-up player with so many seconds left
function P.Demo(key, rank, left) put(key, rank, now() + left) end
-- Me, only on my screen; nil ends it
function P.Preview(rank)
    preview = rank and { rank = rank, till = now() + P.RANKS[rank].lasts } or nil
    if rank then E.Fire("PATRON_UP") end
    E.Fire("PATRON")
end

E.On("LOGIN", function()
    local d = E.db.patron
    for i = #d.tips, 1, -1 do
        local v = d.tips[i]
        if type(v) ~= "table" or type(v.amount) ~= "number" or type(v.ts) ~= "number" then table.remove(d.tips, i) end
    end
    if not P.RANKS[d.rank] then d.rank, d.expiresAt = 0, 0 end
    -- ranks that ran out leave the screen
    E.Every(60, function()
        local t, gone = now(), false
        local was = d.rank
        if earned() ~= was then gone = true end
        for k, h in pairs(heard) do if h.till <= t then heard[k] = nil; gone = true end end
        if preview and preview.till <= t then preview = nil; gone = true end
        if gone then E.Fire("PATRON") end
    end)
end)
