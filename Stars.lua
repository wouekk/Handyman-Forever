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
R.BY = 100              -- ratings kept from one player
R.AHEAD = 600           -- a rating can't be from later than this
R.PEOPLE = 3000         -- players remembered as users, and as wanting no stars
R.PER = 6               -- ratings in one message
local turn = 0

local function id(key, side) return side .. ":" .. key end

-- The server's clock is the same for everybody, the computer's is not
local function now() return E.Num(E.Call(GetServerTime)) or time() end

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

-- by[rater] = { n, list = { [id] = true } }: whose ratings I hold
local by, held = {}, 0
local function note(rater, k)
    local b = by[rater]
    if not b then b = { n = 0, list = {} }; by[rater] = b end
    if not b.list[k] then b.list[k] = true; b.n = b.n + 1; held = held + 1 end
end
local function remove(rater, k)
    local list, b = E.db.ratings[k], by[rater]
    if list then
        list[rater] = nil
        if not next(list) then E.db.ratings[k] = nil end
    end
    if b and b.list[k] then
        b.list[k] = nil
        b.n, held = b.n - 1, held - 1
        if b.n == 0 then by[rater] = nil end
    end
end

local function oldest(rater)
    local at, k
    for id2 in pairs(by[rater].list) do
        local r = E.db.ratings[id2] and E.db.ratings[id2][rater]
        if not at or not r or r[2] < at then at, k = r and r[2] or 0, id2 end
    end
    remove(rater, k)
end

-- One player can't fill the list: they lose their own oldest rating first, and
-- when the whole list is full, whoever gave most of it does. Mine always stay.
local function trim(rater)
    local mine = E.db.chars
    while rater and not mine[rater] and by[rater] and by[rater].n > R.BY do oldest(rater) end
    while held > R.MAX do
        local most
        for who, b in pairs(by) do if not mine[who] and (not most or b.n > by[most].n) then most = who end end
        if not most then return end
        oldest(most)
    end
end

-- Their stars, and what any character of mine gave them
local function forget(key)
    for _, side in ipairs({ "s", "b" }) do
        local k = id(key, side)
        for rater in pairs(E.db.ratings[k] or {}) do remove(rater, k) end
        for _, c in pairs(E.db.chars) do if type(c.given) == "table" then c.given[k] = nil end end
    end
end

local function learn(rater, key, side, stars, at)
    if rater == key or not R.Allowed(key) then return end
    local all, k = E.db.ratings, id(key, side)
    local old = all[k] and all[k][rater]
    if old and old[2] >= at then return end
    all[k] = all[k] or {}
    all[k][rater] = { stars, at }         -- 0 is a rating taken back
    note(rater, k)
    trim(rater)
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
    for k, g in pairs(E.char.given) do
        local key = k:sub(3)
        if R.User(key) and R.Allowed(key) and g[2] > now() - R.KEEP then list[#list + 1] = { id = k, g[1], g[2] } end
    end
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
    local at = math.max(now(), old and old[2] + 1 or 0)
    E.char.given[k] = { stars, at }
    learn(E.MyKey(), key, side, stars, at)
    -- a few seconds to put a misclick right before anybody hears of it
    pending[k] = (pending[k] or 0) + 1
    local n = pending[k]
    E.After(4, function()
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
        if key and #key <= 60 and at and at < now() + R.AHEAD and at > now() - R.KEEP then
            learn(from.key, E.Clean(key, E.NAME), side, tonumber(stars), at)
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
        E.db.noStars[from.key] = time()
        forget(from.key)
    elseif f[2] == "0" then
        E.db.noStars[from.key] = nil
    end
    E.Fire("STARS")
end)

-- Only the newest so many of a list of [key] = when, and none from before old
local function fresh(list, old)
    local all = {}
    for k, at in pairs(list) do
        if type(at) ~= "number" or at < old then list[k] = nil else all[#all + 1] = k end
    end
    if #all <= R.PEOPLE then return end
    table.sort(all, function(a, b) return list[a] > list[b] end)
    for i = R.PEOPLE + 1, #all do list[all[i]] = nil end
end

-- Old ratings go, and the oldest of the busiest when there are too many
E.On("LOGIN", function()
    local old = time() - R.KEEP
    -- from before 0.8.1: who I hired on the market, and who gave stars, had Handyman
    local users = E.db.users
    for _, h in ipairs(E.db.history) do
        if h.side == "hire" and h.key and not users[h.key] then users[h.key] = h.at end
    end
    by, held = {}, 0
    for k, list in pairs(E.db.ratings) do
        for rater, r in pairs(type(list) == "table" and list or {}) do
            if type(r) ~= "table" or type(r[1]) ~= "number" or type(r[2]) ~= "number" or r[2] < old then
                list[rater] = nil
            else
                if not users[rater] then users[rater] = r[2] end
                note(rater, k)
            end
        end
        if type(list) ~= "table" or not next(list) then E.db.ratings[k] = nil end
    end
    fresh(users, old)
    -- who wants no stars says it again whenever we meet, so an old no can go
    fresh(E.db.noStars, old)
    for _, c in pairs(E.db.chars) do
        for k, g in pairs(type(c.given) == "table" and c.given or {}) do
            if type(g) ~= "table" or (g[2] or 0) < old or E.db.noStars[k:sub(3)] then c.given[k] = nil end
        end
    end
    local all = {}
    for rater in pairs(by) do all[#all + 1] = rater end
    for _, rater in ipairs(all) do trim(rater) end
end)
