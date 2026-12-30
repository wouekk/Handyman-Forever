-------------------------------------------------------------------------------
--  Handyman / Votes.lua
--  A thumb up or down for the other side of a finished job. No comments.
--    * One vote a day from the same player for the same person and side, and only
--      for a day on which the two traded. It can be changed or taken back; the
--      newest word on a day counts. Votes of different days add up.
--    * A vote is only believed when it comes from the player who gave it, so
--      nobody can vote in another name. Each client keeps what it heard and
--      sends its own votes again now and then.
--    * Votes are for Handyman users.
--  side: "s" the player did the service, "b" the player was the customer.
--
--  Up to 0.27.0 these were one to five stars, one per person. The message is the
--  same: a thumb up travels as 5 and a thumb down as 1, so older versions show it
--  as stars, and their 4 and 5 count as up, 1 and 2 as down, 3 as nothing. The time
--  in it is the start of the day the vote is for, plus one for every change.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E
local N = E.Net

local R = {}
E.Votes = R

R.KEEP = 180 * 86400
R.MAX = 6000            -- votes kept, all players together
R.BY = 100              -- votes kept from one player
R.AHEAD = 600           -- a vote can't be from later than this
R.PEOPLE = 3000         -- players remembered as users
R.PER = 6               -- votes in one message
local DAY, UP, DOWN = 86400, 5, 1
local turn = 0

local function id(key, side) return side .. ":" .. key end
local function dayOf(at) return math.floor(at / DAY) end
local function thumb(stars) return stars >= 4 and 1 or (stars == 1 or stars == 2) and -1 or 0 end

-- The server's clock is the same for everybody, the computer's is not
local function now() return E.Num(E.Call(GetServerTime)) or time() end

-- Do they use Handyman? Known once their client has sent mine a message.
function R.User(key) return key == E.MyKey() or E.db.users[key] ~= nil end

-- My vote for them on the day of at: 1, -1, or 0 for none
function R.Mine(key, side, at)
    local days = E.char.given[id(key, side)]
    local v = days and days[dayOf(at)]
    return v and thumb(v[1]) or 0
end

-- May I vote for that day: they use Handyman, and we completed a trade on it, or I already did
function R.May(key, side, at)
    if not key or not R.User(key) then return false end
    if R.Mine(key, side, at) ~= 0 then return true end
    for _, h in ipairs(E.db.history) do
        -- gold in an entry from before 0.8.0 also came from a trade
        if h.key == key and (h.side == "hire" and "s" or "b") == side and (h.by == nil or h.by == E.MyKey())
            and dayOf(h.at) == dayOf(at) and (h.traded or (h.paid or 0) > 0) then return true end
    end
    return false
end

-- E.db.ratings[id][rater][day] = { stars, at }, and
-- by[rater] = { n, list = { ["id/day"] = { id, day } } }: whose votes I hold
local by, held = {}, 0
local function note(rater, k, day)
    local b, t = by[rater], k .. "/" .. day
    if not b then b = { n = 0, list = {} }; by[rater] = b end
    if not b.list[t] then b.list[t] = { k, day }; b.n = b.n + 1; held = held + 1 end
end
local function remove(rater, k, day)
    local list, b, t = E.db.ratings[k], by[rater], k .. "/" .. day
    if list and list[rater] then
        list[rater][day] = nil
        if not next(list[rater]) then list[rater] = nil end
        if not next(list) then E.db.ratings[k] = nil end
    end
    if b and b.list[t] then
        b.list[t] = nil
        b.n, held = b.n - 1, held - 1
        if b.n == 0 then by[rater] = nil end
    end
end

-- Their oldest vote goes, those about my own characters last: my badge counts them
local function oldest(rater)
    local at, pick
    for _, v in pairs(by[rater].list) do
        local when = v[2] + (E.db.chars[v[1]:sub(3)] and 1e6 or 0)
        if not at or when < at then at, pick = when, v end
    end
    remove(rater, pick[1], pick[2])
end

-- One player can't fill the list: they lose their own oldest vote first, and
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

local function learn(rater, key, side, stars, at)
    if rater == key then return end
    local all, k, day = E.db.ratings, id(key, side), dayOf(at)
    local days = all[k] and all[k][rater]
    if days and days[day] and days[day][2] >= at then return end
    all[k] = all[k] or {}
    all[k][rater] = all[k][rater] or {}
    all[k][rater][day] = { stars, at }         -- 0 is a vote taken back
    note(rater, k, day)
    trim(rater)
    E.Fire("VOTES")
end

local function pack(list)
    local out = {}
    for _, g in ipairs(list) do out[#out + 1] = ("%s=%d=%d"):format(g.id, g[1], g[2]) end
    return N.Pack("R", table.concat(out, "^"))
end

-- The next few of my votes, in turn, that fit one message
function R.Message()
    local list = {}
    for k, days in pairs(E.char.given) do
        for _, v in pairs(R.User(k:sub(3)) and days or {}) do
            if v[2] > now() - R.KEEP then list[#list + 1] = { id = k, v[1], v[2] } end
        end
    end
    if #list == 0 then return nil end
    table.sort(list, function(a, b) if a.id ~= b.id then return a.id < b.id end return a[2] < b[2] end)
    local out = {}
    for _ = 1, math.min(R.PER, #list) do
        turn = turn % #list + 1
        out[#out + 1] = list[turn]
        if #pack(out) > N.MAX then out[#out] = nil; turn = turn - 1; break end
    end
    return pack(out)
end

-- v: 1 up, -1 down, 0 takes it back. at: when we traded
local pending = {}
function R.Give(key, side, v, at)
    if not R.May(key, side, at) then return end
    local k, day = id(key, side), math.min(dayOf(at), dayOf(now()))
    local days = E.char.given[k] or {}
    E.char.given[k] = days
    local old = days[day]
    local when = math.min(old and old[2] + 1 or day * DAY, day * DAY + DAY - 1)
    local stars = v > 0 and UP or v < 0 and DOWN or 0
    days[day] = { stars, when }
    learn(E.MyKey(), key, side, stars, when)
    -- a few seconds to put a misclick right before anybody hears of it
    local p = k .. "/" .. day
    pending[p] = (pending[p] or 0) + 1
    local n = pending[p]
    E.After(4, function()
        if pending[p] ~= n then return end
        pending[p] = nil
        local g = days[day]
        if g then N.Send(pack({ { id = k, g[1], g[2] } }), nil, "R" .. p) end
    end)
end

-- Thumbs up and thumbs down that I know of. most(rater): how many of theirs count
function R.Of(key, side, most)
    local up, down = 0, 0
    for rater, days in pairs(R.User(key) and E.db.ratings[id(key, side)] or {}) do
        local all, room = {}, most and most(rater) or math.huge
        for day, v in pairs(days) do if thumb(v[1]) ~= 0 then all[#all + 1] = day end end
        table.sort(all, function(a, b) return a > b end)
        for i = 1, math.min(#all, room) do
            if thumb(days[all[i]][1]) > 0 then up = up + 1 else down = down + 1 end
        end
    end
    return up, down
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

-- The good ones of a saved list of days, or nil. Up to 0.27.0 it was one rating,
-- { stars, at }, and somebody can go back to that version and return.
local function sound(days, old)
    if type(days) ~= "table" then return nil end
    if type(days[2]) == "number" then days = { [dayOf(days[2])] = days } end
    for day, v in pairs(days) do
        if type(day) ~= "number" or type(v) ~= "table" or type(v[1]) ~= "number" or type(v[2]) ~= "number" or v[2] < old then days[day] = nil end
    end
    return next(days) and days or nil
end

-- Old votes go, and the oldest of the busiest when there are too many
E.On("LOGIN", function()
    local old = time() - R.KEEP
    -- from before 0.8.1: who I hired on the market, and who gave stars, had Handyman
    local users = E.db.users
    for _, h in ipairs(E.db.history) do
        if h.side == "hire" and h.key and not users[h.key] then users[h.key] = h.at end
    end
    by, held = {}, 0
    for k, list in pairs(E.db.ratings) do
        for rater, days in pairs(type(list) == "table" and list or {}) do
            days = sound(days, old)
            list[rater] = days
            for day, v in pairs(days or {}) do
                if not users[rater] then users[rater] = v[2] end
                note(rater, k, day)
            end
        end
        if type(list) ~= "table" or not next(list) then E.db.ratings[k] = nil end
    end
    fresh(users, old)
    for _, c in pairs(E.db.chars) do
        for k, days in pairs(type(c.given) == "table" and c.given or {}) do c.given[k] = sound(days, old) end
    end
    local all = {}
    for rater in pairs(by) do all[#all + 1] = rater end
    for _, rater in ipairs(all) do trim(rater) end
end)
