-------------------------------------------------------------------------------
--  Handyman / Stars.lua
--  One to five stars for the other side of a finished job. No comments.
--    * Everybody has one rating per person and side, and can change or take it
--      back at any time; the newest one counts.
--    * A rating is only believed when it comes from the player who gave it, so
--      nobody can hand out stars in another name. Each client keeps what it
--      heard and sends its own ratings again now and then.
--    * Only a Handyman user I completed a trade with can be rated. Others have no
--      say in it, so they get no stars, and none are shown or passed on.
--    * Who doesn't want stars says so (Z), and every client that hears it
--      forgets theirs and takes no new ones.
--  side: "s" the player did the service, "b" the player was the customer.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E
local N = E.Net

local R = {}
E.Stars = R

R.KEEP = 180 * 86400
R.MAX = 6000            -- ratings kept, all players together
R.PER = 6               -- ratings in one message
local turn = 0

local function id(key, side) return side .. ":" .. key end

-- Does this player take stars at all?
function R.Allowed(key)
    if key == E.MyKey() then return E.P.rated end
    return not E.db.noStars[key]
end

-- Do they use Handyman? Known once their client has sent mine a message.
function R.User(key) return key == E.MyKey() or E.db.users[key] ~= nil end

-- May I rate them: they use Handyman, and a completed trade is in my history, or I already did
function R.May(key, side)
    if not key or not R.User(key) or not R.Allowed(key) then return false end
    if R.Mine(key, side) > 0 then return true end
    for _, h in ipairs(E.db.history) do
        -- gold in an entry from before 0.8.0 also came from a trade
        if h.key == key and (h.side == "hire" and "s" or "b") == side and (h.by == nil or h.by == E.MyKey())
            and (h.traded or (h.paid or 0) > 0) then return true end
    end
    return false
end

local function forget(key)
    for _, side in ipairs({ "s", "b" }) do
        E.db.ratings[id(key, side)] = nil
        E.char.given[id(key, side)] = nil
    end
end

local function learn(rater, key, side, stars, at)
    if rater == key or not R.Allowed(key) then return end
    local all = E.db.ratings
    local list = all[id(key, side)]
    if not list then list = {}; all[id(key, side)] = list end
    local old = list[rater]
    if old and old[2] >= at then return end
    list[rater] = { stars, at }         -- 0 is a rating taken back
    E.Fire("STARS")
end

-- What I gave: 0 when nothing
function R.Mine(key, side)
    local g = E.char.given[id(key, side)]
    return g and g[1] or 0
end

local function pack(list)
    local out = {}
    for _, g in ipairs(list) do out[#out + 1] = ("%s=%d=%d"):format(g.id, g[1], g[2]) end
    return N.Pack("R", table.concat(out, "^"))
end

-- The next few of my ratings, in turn, that fit one message
function R.Message()
    local list = {}
    for k, g in pairs(E.char.given) do if R.User(k:sub(3)) then list[#list + 1] = { id = k, g[1], g[2] } end end
    if #list == 0 then return nil end
    table.sort(list, function(a, b) return a.id < b.id end)
    local out = {}
    for _ = 1, math.min(R.PER, #list) do
        turn = turn % #list + 1
        out[#out + 1] = list[turn]
        if #pack(out) > N.MAX then out[#out] = nil; turn = turn - 1; break end
    end
    return pack(out)
end

local pending = {}
function R.Give(key, side, stars)
    if not R.May(key, side) then return end
    local k = id(key, side)
    local old = E.char.given[k]
    local at = math.max(time(), old and old[2] + 1 or 0)
    E.char.given[k] = { stars, at }
    learn(E.MyKey(), key, side, stars, at)
    -- a few seconds to put a misclick right before anybody hears of it
    pending[k] = (pending[k] or 0) + 1
    local n = pending[k]
    C_Timer.After(4, function()
        if pending[k] ~= n then return end
        pending[k] = nil
        local g = E.char.given[k]
        if not g then return end          -- they opted out meanwhile
        N.Send(pack({ { id = k, g[1], g[2] } }), nil, "R" .. k)
    end)
end

-- average, how many
function R.Of(key, side)
    if not R.User(key) then return nil, 0 end
    local sum, n = 0, 0
    for _, r in pairs(E.db.ratings[id(key, side)] or {}) do
        if r[1] > 0 then sum, n = sum + r[1], n + 1 end
    end
    if n == 0 then return nil, 0 end
    return sum / n, n
end

N.On("R", function(from, f)
    for i, v in ipairs(N.Split(f[2] or "", "^")) do
        if i > R.PER then return end
        local side, key, stars, at = v:match("^([sb]):([^=]+)=([0-5])=(%d+)$")
        at = tonumber(at)
        if key and #key <= 60 and at and at < time() + 86400 and at > time() - R.KEEP then
            learn(from.key, E.Clean(key, 60), side, tonumber(stars), at)
        end
    end
end)

-------------------------------------------------------------------------------
--  Opting out. It goes out on the market when I'm on it, and by a hidden
--  whisper to everybody I trade with, so it also works without the market.
-------------------------------------------------------------------------------
-- What newcomers must know: nothing, unless I am out or ever was
function R.Choice()
    if not E.P.rated then E.char.wasOut = true end
    return E.char.wasOut and N.Pack("Z", E.P.rated and 0 or 1) or nil
end

E.On("SWITCH_RATED", function()
    if not E.P.rated then forget(E.MyKey()) end
    local z = R.Choice()
    if z then N.Send(z, nil, "Z") end
    E.Fire("STARS")
end)

E.On("TRADING", function(addr)
    if not E.P.rated then N.Send(R.Choice(), addr, "Z") end
end)

N.On("Z", function(from, f)
    if f[2] == "1" then
        E.db.noStars[from.key] = true
        forget(from.key)
    elseif f[2] == "0" then
        E.db.noStars[from.key] = nil
    end
    E.Fire("STARS")
end)

-- Old ratings go, and the oldest when there are too many
E.On("LOGIN", function()
    local all, old = {}, time() - R.KEEP
    -- from before 0.8.1: who I hired on the market, and who gave stars, had Handyman
    local users = E.db.users
    for _, h in ipairs(E.db.history) do
        if h.side == "hire" and h.key and not users[h.key] then users[h.key] = h.at end
    end
    for _, list in pairs(E.db.ratings) do
        for rater, r in pairs(list) do if not users[rater] then users[rater] = r[2] end end
    end
    for k, at in pairs(users) do if at < old then users[k] = nil end end
    for k, list in pairs(E.db.ratings) do
        for rater, r in pairs(list) do
            if r[2] < old then list[rater] = nil else all[#all + 1] = { list, rater, r[2] } end
        end
        if not next(list) then E.db.ratings[k] = nil end
    end
    if #all > R.MAX then
        table.sort(all, function(a, b) return a[3] > b[3] end)
        for i = R.MAX + 1, #all do all[i][1][all[i][2]] = nil end
    end
end)
