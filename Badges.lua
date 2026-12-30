-------------------------------------------------------------------------------
--  Handyman / Badges.lua
--  The Certified Handyman badges: four tiers for players who do services, from
--  their trades, their customers and the votes they got. The rules stand here and
--  nowhere else.
--    * Every client counts its own trades and votes and sends the four numbers with
--      its offers (Market.lua, message O): trades,customers,up,down. Nobody sends a
--      tier; whoever hears the numbers works it out.
--    * The numbers come from the player they are about. Handyman has no server that
--      could check them, only whether they can be true at all (B.Read).
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E

local B = {}
E.Badges = B

B.TIERS = {
    { name = "Verified", file = "badge_t1_verified", colour = "D48748", trades = 5, buyers = 4, votes = 3, approval = 0.80 },
    { name = "Trusted", file = "badge_t2_trusted", colour = "C2CCD6", trades = 20, buyers = 12, votes = 10, approval = 0.90 },
    { name = "Certified", file = "badge_t3_certified", colour = "F0C35E", trades = 50, buyers = 30, votes = 25, approval = 0.94 },
    { name = "Master Artisan", file = "badge_t4_master", colour = "B57BFF", trades = 150, buyers = 75, votes = 60, approval = 0.96 },
}
local MOST = 99999            -- the highest number that travels
local BUYERS = 3000           -- customers remembered by name

-- The highest tier these numbers reach, or nil
function B.Tier(r)
    if not r then return nil end
    local total = r.up + r.down
    local approval = total > 0 and r.up / total or 0
    for i = #B.TIERS, 1, -1 do
        local t = B.TIERS[i]
        if r.trades >= t.trades and r.buyers >= t.buyers and total >= t.votes and approval >= t.approval then return i end
    end
end

-------------------------------------------------------------------------------
--  My own numbers. E.char.record = { trades, n = customers, buyers = { [key] = trades } },
--  as the history only keeps 300 entries.
-------------------------------------------------------------------------------
-- A finished job with a completed trade
function B.Count(key)
    local c = E.char.record
    c.trades = c.trades + 1
    if not key then return end
    if not c.buyers[key] then
        if c.n >= BUYERS then return end
        c.n = c.n + 1
    end
    c.buyers[key] = (c.buyers[key] or 0) + 1
end

-- A vote counts for me when I traded with who gave it, and as often as we did
function B.Mine()
    local c = E.char.record
    local up, down = E.Votes.Of(E.MyKey(), "s", function(rater) return c.buyers[rater] or 0 end)
    return { trades = c.trades, buyers = c.n, up = up, down = down }
end

E.On("LOGIN", function()
    local c = E.char.record
    if type(c) == "table" and type(c.trades) == "number" and type(c.n) == "number" and type(c.buyers) == "table" then return end
    E.char.record = { trades = 0, n = 0, buyers = {} }
    for _, h in ipairs(E.db.history) do
        if h.side ~= "hire" and h.by == E.MyKey() and (h.traded or (h.paid or 0) > 0) then B.Count(h.key) end
    end
end)

-------------------------------------------------------------------------------
--  On the way, and what others have
-------------------------------------------------------------------------------
-- "24,15,12,1", or nil while there is nothing to tell
function B.Pack()
    local r = B.Mine()
    if r.trades == 0 then return nil end
    local function n(v) return math.min(v, MOST) end
    return ("%d,%d,%d,%d"):format(n(r.trades), n(r.buyers), n(r.up), n(r.down))
end

-- nil for anything that can't be: more customers or more votes than trades
function B.Read(text)
    local t, b, u, d = (text or ""):match("^(%d+),(%d+),(%d+),(%d+)$")
    if not t or #t > 5 or #b > 5 or #u > 5 or #d > 5 then return nil end
    local r = { trades = tonumber(t), buyers = tonumber(b), up = tonumber(u), down = tonumber(d) }
    if r.buyers > r.trades or r.up + r.down > r.trades then return nil end
    return r
end

-- Tier and numbers of a player, either may be nil
function B.Of(key)
    local d = E.Market.offers[key]
    local r
    if key == E.MyKey() then r = B.Mine() else r = d and d.record end
    return B.Tier(r), r
end

-------------------------------------------------------------------------------
--  In words
-------------------------------------------------------------------------------
local function many(n, one, more) return n .. " " .. (n == 1 and one or more) end

-- "92% thumbs up from 12 votes", or nil without votes
function B.Votes(up, down)
    local n = up + down
    if n == 0 then return nil end
    return ("%d%% thumbs up from %s"):format(math.floor(100 * up / n), many(n, "vote", "votes"))
end

-- What a tooltip says about somebody who does services
function B.Tip(tip, key)
    local tier, r = B.Of(key)
    local t = tier and B.TIERS[tier]
    E.Theme.TipLine(tip, t and "|cff" .. t.colour .. t.name .. "|r, based on player votes" or "No badge yet", "dim")
    if r and r.trades > 0 then
        E.Theme.TipLine(tip, many(r.trades, "trade", "trades") .. " with " .. many(r.buyers, "customer", "customers") .. ", "
            .. (B.Votes(r.up, r.down) or "no votes yet"), "dim", true)
    end
    local up = key == E.MyKey() and B.TIERS[(tier or 0) + 1]
    if up then
        E.Theme.TipLine(tip, ("Next is %s: %d trades with %d customers, and %d votes with %d%% thumbs up."):format(up.name, up.trades, up.buyers,
            up.votes, up.approval * 100 + 0.5), "faint", true)
    end
end
