-------------------------------------------------------------------------------
--  Handyman / Market.lua
--  The live market. Two boards:
--    * offers: who does what right now, and for how much;
--    * jobs: what customers want done. Providers bid, everybody sees the
--      lowest bid, and the customer picks.
--  Players without Handyman who sell in public chat are on the offers board
--  too, marked as seen in chat.
--
--  Everybody:  ? who is there   O my offers   C closed   Q my job   X job over
--              B my bid (0 = taken back)      R votes (Votes.lua)
--              P where I am (Places.lua)   T my Patron badge (Patron.lua, 0.29.0)
--  Whispered:  A I want your service   W you won my job   Y on my way
--              N sorry, no   F finished   K the customer cancelled (0.16.0)
--  Since 0.16.0 Y, N, F and K end with the service, as one player can do two
--  things for me at once, and O ends with how many parts there are. Older
--  versions don't read these fields, and without them the only order counts.
--  Since 0.18.0 also P, where a provider is (Places.lua), and conjured food and
--  water go by the stack: A ends with the stacks and, for somebody who comes to me,
--  with where I wait; Q ends with the stacks. The stacks also stand in front of the
--  note, for older versions. Nothing under the lowest price of a stack is shown,
--  bid or asked (S.Low, S.High). Since 0.19.0 O ends with how it is sold, as
--  id-stacks-price: 3 stacks for 1g. The price in the list stays the one of a stack.
--  Since 0.28.0 the first part of an O ends with my trades and votes (Badges.lua).
--  L: the owner only logs out and comes back with the same request, so bids stay.
--  Older versions don't know it and keep the request until they miss its repeats.
--
--  A request can name several things of one service (0.10.0). One bid is one
--  price for all of them. Older versions know one recipe per request, so to them
--  it goes out without a recipe and with the names in its words; the list itself
--  is in a field they don't read. Nobody asks an older version for several
--  things at its list price: the "2" at the end of an offer says who can take it.
--  "I have the materials" travels the same way: words in front of the note, and
--  their length in a last field, so that newer versions can tell them apart.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E
local N, S = E.Net, E.Services

local M = {}
E.Market = M

M.offers = {}          -- [key] = { key, addr, name, class, map, till, list = { [code] = { price, rank, items = { [recipe or 0] = price } } } }
M.jobs = {}            -- [owner key] = { id, key, addr, name, class, map, code, recipe, price, text, at, till, bids = { [key] = bid } }
M.chat = {}            -- [key/code]: sellers seen in public chat
M.MAX_WANTS = 6        -- things in one request
M.MAX_STACKS = S.MAX_STACKS
M.JOB_TIME = 1800      -- how long a posted job stands
M.CHAT_TIME = 600
local early = {}         -- [owner/bidder] = a bid heard before its job was: { from, fields, at }
local MAX_OFFERS, MAX_JOBS, MAX_BIDS, MAX_CHAT = 500, 200, 40, 60

-- Anything of the market changed. offers: the lowest prices have to be found again;
-- so they are when somebody else says that the market changed.
local low, lowOf, same                -- lowest prices, a number for them, "the offers are the same"
local function changed(offers)
    same = not offers
    E.Fire("MARKET")
    same = nil
end
E.On("MARKET", function() if not same then low = nil end end)
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local function myClass() local _, c = E.Call(UnitClass, "player") return E.Str(c) or "" end
local function myMap() return E.P.zone and E.Num(E.Call(C_Map and C_Map.GetBestMapForUnit, "player")) or 0 end

function M.Zone(map)
    if not map or map == 0 then return nil end
    local info = E.Call(C_Map and C_Map.GetMapInfo, map)
    return type(info) == "table" and E.Str(info.name) or nil
end

-- A provider moved or changed where they meet (Places)
function M.Moved() changed() end

local function class(v) return v and v:match("^[A-Z]+$") and #v < 16 and v or nil end

function M.Players() return count(M.offers) end

-------------------------------------------------------------------------------
--  Sending what is mine
-------------------------------------------------------------------------------
-- Seconds between repeats. More players, fewer repeats.
local function every() return math.floor(math.max(120, math.min(420, M.Players()))) end

-- Numbers travel in base 36 to save room
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local function pack36(n)
    local out = ""
    n = math.max(0, math.floor(n))          -- anything else would never end
    repeat
        local d = n % 36
        out = DIGITS:sub(d + 1, d + 1) .. out
        n = math.floor(n / 36)
    until n == 0
    return out
end
local function int36(v, hi)
    v = v and #v <= 6 and v:match("^%w+$") and tonumber(v, 36)
    return v and v <= hi and v or nil
end

-- One message per service, more when it has many recipes. Every one names all
-- my services, so the others also notice what I switched off.
local MAX_PARTS = 4
local toldFull = {}
local function offerTexts()
    local out = {}
    if not E.char.open or E.Test.on then return out end      -- trying things out stays private
    local list, set, record = S.Offered(), "", E.Badges.Pack()
    for _, s in ipairs(list) do set = set .. s.code end
    for _, s in ipairs(list) do
        local base, things = E.char.offer[s.code].price or 0, S.OnList(s.code)
        -- "anything else" comes last on the list, but must never be what doesn't fit
        if things[#things] and things[#things].id == 0 then table.insert(things, 1, table.remove(things)) end
        local parts, packs, n = { "" }, { "" }, 0
        local function head(part)
            return N.Pack("O", every(), myClass(), myMap(), set, s.code, S.mine[s.code].rank or 0, base, part, "")
        end
        for _, it in ipairs(things) do
            local v = pack36(it.id) .. (it.price ~= base and "-" .. pack36(it.price) or "") .. "."
            local pack = ""
            if S.ByStack(s.code) then
                local many, price = S.Bundle(s.code, it.id)
                pack = pack36(it.id) .. "-" .. pack36(many) .. "-" .. pack36(price) .. "."
            end
            if #head(#parts) + #parts[#parts] + #v + #packs[#parts] + #pack + 5 + (#parts == 1 and record and #record + 1 or 0) > N.MAX then
                if #parts == MAX_PARTS then break end
                parts[#parts + 1], packs[#packs + 1] = "", ""
            end
            parts[#parts], packs[#packs] = parts[#parts] .. v, packs[#packs] .. pack
            n = n + 1
        end
        if n < #things and not toldFull[s.code] then
            toldFull[s.code] = true
            E.Print("%s: only the first %d of %d things fit on the market.", s.name, n, #things)
        end
        for i, text in ipairs(parts) do
            out[#out + 1] = { key = "O" .. s.code .. i, code = s.code, set = set, body = base .. "/" .. (S.mine[s.code].rank or 0) .. "/" .. text .. packs[i],
                text = head(i) .. text .. "~2~" .. #parts .. ((packs[i] ~= "" or i == 1 and record) and "~" .. packs[i] or "") .. (i == 1 and record and "~" .. record or "") }
        end
    end
    return out
end

-- The first part of a service clears it on the other side, so its parts always go
-- together and in order, and none of an earlier round may come after them.
local function sendOffers(list, to, only)
    for _, o in ipairs(list) do if not only or only[o.code] then N.Drop("O" .. o.code, to) end end
    for _, o in ipairs(list) do if not only or only[o.code] then N.Send(o.text, to, o.key) end end
end

-- What a request asks for by name: { id ... }, empty when only its words say it
function M.Wants(job) return job.recipes or job.recipe > 0 and { job.recipe } or {} end

local function packIds(ids)
    local out = {}
    for i, id in ipairs(ids) do out[i] = pack36(id) end
    return table.concat(out, ".")
end
-- Two or more different ids, or nil
local function readIds(text)
    local out, have = {}, {}
    for v in (text or ""):gmatch("%w+") do
        local id = int36(v, 9999999)
        if id and id > 0 and not have[id] and #out < M.MAX_WANTS then have[id] = true; out[#out + 1] = id end
    end
    return #out > 1 and out or nil
end

local function jobText()
    local j = E.char.job
    if not j or j.demo or j.picked then return nil end       -- while the picked one answers it doesn't go out
    local function whole(text, ...)
        return N.Pack("Q", j.id, j.code, j.recipe, j.price, myClass(), myMap(), math.max(1, j.till - time()), text, ...)
    end
    local note, mats, stacks = N.Word(j.text, 120), 0, 0
    if j.stacks then
        local words = S.Stacks(j.stacks) .. (note ~= "" and ", " or "")
        note, stacks = words .. note, #words
    end
    if j.mats then
        local words = M.MATS .. (note ~= "" and ", " or "")
        note, mats = words .. note, #words
    end
    if not j.recipes then
        if j.stacks then return whole(note, "", 0, 0, j.stacks, stacks) end
        if j.mats then return whole(note, "", 0, mats) end
        return whole(note)
    end
    -- names for older versions, then my words, then the list, where my words start,
    -- and how many of them are about the materials
    local ids = packIds(j.recipes)
    local room = N.MAX - #whole(note, ids, 999, mats, 99, 99) - 2
    local names = N.Word(S.Labels(j.code, j.recipes), math.max(0, room)) .. ", "
    return whole(names .. note, ids, #names, mats, j.stacks or 0, stacks)
end

local function bidText(owner, b) return N.Pack("B", owner, b.id, b.price, myClass(), b.rank or 0) end

-- Everything of mine that stands, for everybody or for one newcomer
local function tell(to)
    local j, r = jobText(), E.Votes.Message()
    sendOffers(offerTexts(), to)
    E.Places.Tell(to)
    if j then N.Send(j, to, "Q") end
    for owner, b in pairs(E.char.bids) do
        if M.jobs[owner] and M.jobs[owner].id == b.id then N.Send(bidText(owner, b), to, "B" .. owner) end
    end
    if r then N.Send(r, to, "R") end
    E.Patron.Tell(to)
end

-- After a change of mine: tell everybody once I'm done changing. A service with
-- any change goes out whole; one switched off shows in what the others say.
local lastOffer, lastSet, soon = {}, "", nil
local function summary(list)
    local now = {}
    for _, o in ipairs(list) do now[o.code] = (now[o.code] or "") .. "|" .. o.body end
    return now, list[1] and list[1].set or ""
end
local function offerChanged()
    if soon then return end
    soon = true
    E.After(1.5, function()
        soon = nil
        local list, send = offerTexts(), {}
        local now, set = summary(list)
        for code, body in pairs(now) do if lastOffer[code] ~= body then send[code] = true end end
        if not next(now) then
            if next(lastOffer) then N.Send("C", nil, "C") end
        elseif not next(send) and set ~= lastSet then
            send[list[1].code] = true
        end
        sendOffers(list, nil, send)
        lastOffer, lastSet = now, set
        if next(send) or not next(now) then changed(true) end
    end)
end
E.On("OPEN", offerChanged)
E.On("SERVICES", offerChanged)

local beat
local function heartbeat()
    beat = (beat or 0) + 1
    local mine = beat
    lastOffer, lastSet = summary(offerTexts())
    tell()
    E.After(every() + math.random(0, 15), function() if beat == mine then heartbeat() end end)
end

E.On("ONLINE", function()
    N.Send("?", nil, "?")
    heartbeat()
end)

E.RegisterEvent("PLAYER_LOGOUT", function()
    if not E.char or N.state ~= "live" then return end
    local j = E.char.job
    if j and not j.demo then N.Now(N.Pack("L", j.id)) end       -- it goes out again at the next login
    if E.char.open then N.Now("C") end
end)

-- Somebody new asks: about 25 players answer, the rest is heard at the next repeat
local told = {}          -- [key] = when I last answered, so that asking over and over costs me nothing
N.On("?", function(from)
    local n, t = M.Players(), time()
    if told[from.key] and t - told[from.key] < 20 then return end
    told[from.key] = t
    -- who has nothing on offer is only known from what they say now and then
    if n <= 25 then
        n = 0
        for _, at in pairs(E.db.users) do if t - at < 900 then n = n + 1 end end
    end
    if n > 25 and math.random() > 25 / n then return end
    E.After(math.random(5, 40) / 10, function() tell(from.addr) end)
end)

-------------------------------------------------------------------------------
--  Offers
-------------------------------------------------------------------------------
local function known(code) return S.byCode[code] ~= nil end

-- Recipes heard of, and when last, for the customers' list. One player adds only
-- so many a session, and when it is full only what was long not heard makes room.
local SEEN, SEEN_BY, SEEN_KEEP = 400, 120, 60 * 86400
local added, askedFor = {}, {}
local function remember(code, id, who)
    if id <= 0 then return end
    local seen = E.db.seen
    seen[code] = seen[code] or {}
    local list, now = seen[code], time()
    if list[id] then
        list[id] = now
    elseif (added[who] or 0) < SEEN_BY then
        added[who] = (added[who] or 0) + 1
        if count(list) >= SEEN then
            local old
            for k, at in pairs(list) do if not old or at < list[old] then old = k end end
            if now - list[old] > 7 * 86400 then list[old] = nil end
        end
        if count(list) < SEEN then list[id] = now end
    end
    -- the game learns a spell's name when somebody asks for it, once is enough
    if C_Spell and not askedFor[id] then
        askedFor[id] = true
        if not S.SpellName(id) then E.Call(C_Spell.RequestLoadSpellData, id) end
    end
end

-- What was not in the last round of a player's messages is no longer on offer
local function prune(o)
    local gone = false
    for id, round in pairs(o.heard) do
        if round ~= o.round then o.heard[id], o.items[id] = nil, nil; gone = true end
    end
    o.pruneAt = nil
    return gone
end

N.On("O", function(from, f)
    local gap, map, code = N.Int(f[2], 30, 900), N.Int(f[4], 0, 99999), f[6]
    local rank, base, part = N.Int(f[7], 0, 999), N.Int(f[8], 0, E.MAX_PRICE), N.Int(f[9], 1, MAX_PARTS)
    if not (gap and map and rank and base and part and code and known(code) and f[10] and f[5]:match("^%l*$")) then return end
    local d, new = M.offers[from.key], false
    if not d then
        if M.Players() >= MAX_OFFERS then return end
        d = from
        d.list, new = {}, true
    end
    local set = {}
    for c in f[5]:gmatch("%l%l") do set[c] = true end
    for c in pairs(d.list) do if not set[c] then d.list[c] = nil; new = true end end
    local o = d.list[code]
    if not o or not o.heard then o = { items = {}, heard = {}, round = 0 }; new = true end
    if o.price ~= base or o.rank ~= rank then o.price, o.rank, o.things, new = base, rank, nil, true end
    -- a new round: the old things stay until the whole of it is here
    if part == 1 then o.round = o.round + 1 end
    local packs = {}
    if S.ByStack(code) then
        o.packs = o.packs or {}
        for id, many, p in (f[13] or ""):gmatch("(%w+)%-(%w+)%-(%w+)%.") do
            id, many, p = int36(id, 9999999), int36(many, S.MAX_STACKS), int36(p, E.MAX_PRICE)
            if id and many and many > 0 and p then packs[id] = { many, p } end
        end
    end
    local n = 0
    for id, p in f[10]:gmatch("(%w+)%-?(%w*)%.") do
        id = int36(id, 9999999)
        p = p == "" and base or int36(p, E.MAX_PRICE)
        local pack
        if id and p and o.packs then
            pack = packs[id] or { 1, p }
            if S.Fit(code, pack[1], pack[2]) ~= pack[2] then p = nil          -- outside the limit
            else
                p = S.Cost(pack[1], pack[2], 1)
                local was = o.packs[id]
                if not was or was[1] ~= pack[1] or was[2] ~= pack[2] then o.packs[id], new = pack, true end
            end
        end
        if id and p and n < 100 then
            if o.items[id] ~= p then
                E.Prices.Heard(code, id, p, from.key)
                -- a new thing changes the list, a new price only that thing
                if not o.items[id] and o.things then o.things = nil end
                o.items[id], new = p, true
            end
            o.heard[id] = o.round
            n = n + 1
            remember(code, id, from.key)
        end
    end
    -- versions before 0.16.0 don't say how many parts there are, but one with room left is the last
    local parts = N.Int(f[12], 1, MAX_PARTS)
    if parts and part >= parts or not parts and #table.concat(f, "~") < N.MAX - 20 then
        if prune(o) then o.things, new = nil, true end
    elseif part == 1 then
        o.pruneAt = GetTime() + 30
    end
    if next(o.items) then d.list[code] = o elseif d.list[code] then d.list[code] = nil; new = true end
    local cls = class(f[3])
    if d.class ~= cls or d.map ~= map or d.several ~= (f[11] == "2") then new = true end
    d.addr, d.class, d.map, d.till = from.addr, cls, map, GetTime() + gap * 2.5
    d.several = f[11] == "2"
    if part == 1 then
        local r, was = E.Badges.Read(f[14]), d.record
        d.record = r
        if (r and table.concat({ r.trades, r.buyers, r.up, r.down }, ",")) ~= (was and table.concat({ was.trades, was.buyers, was.up, was.down }, ",")) then new = true end
    end
    if next(d.list) then M.offers[from.key] = d elseif M.offers[from.key] then M.offers[from.key] = nil; new = true end
    if new then changed(true) end
end)

local function drop(key)
    E.Places.Drop(key)
    if M.offers[key] then M.offers[key] = nil; changed(true) end
end
N.On("C", function(from) drop(from.key) end)       -- closed; bids and requests of theirs stay

-- A "WTS enchanting" line in public chat (ChatReader)
function M.SeenSelling(key, sender, cls, code, text)
    if M.offers[key] then return end
    if not M.chat[key .. "/" .. code] and count(M.chat) >= MAX_CHAT then return end
    M.chat[key .. "/" .. code] = { key = key, addr = sender, name = E.FullName(sender), class = cls, code = code, text = text, at = time() }
    changed()
end

-- Me, as others see me
local function myself()
    local me = { key = E.MyKey(), name = E.UnitFullName("player"), class = myClass(), map = myMap(), me = true, list = {} }
    for _, s in ipairs(S.Offered()) do
        local o = { price = E.char.offer[s.code].price or 0, rank = S.mine[s.code].rank or 0, items = {}, packs = S.ByStack(s.code) and {} or nil }
        for _, it in ipairs(S.OnList(s.code)) do
            o.items[it.id] = it.price
            if o.packs then o.packs[it.id] = { S.Bundle(s.code, it.id) } end
        end
        me.list[s.code] = o
    end
    return me
end

function M.Who(key)
    if key == E.MyKey() then return E.char.open and myself() or nil end
    return M.offers[key]
end

-- The lowest price others ask for each thing: [code .. id] = copper. An unusually low
-- one doesn't count, or a single bait price would pull everybody down with it.
local function cheapest()
    if low then return low end
    low, lowOf = {}, (lowOf or 0) + 1
    for _, d in pairs(M.offers) do
        for c, o in pairs(d.list) do
            for id, p in pairs(o.items) do
                local k = c .. id
                if p > 0 and (not low[k] or p < low[k]) and not E.Prices.Unusual(c, id, p) then low[k] = p end
            end
        end
    end
    return low
end

-- How many others sell a thing, and the lowest price they ask
function M.Sellers(code, id)
    local n, min = 0, nil
    for _, d in pairs(M.offers) do
        local p = d.list[code] and d.list[code].items[id]
        if p then
            n = n + 1
            if p > 0 and (not min or p < min) and not E.Prices.Unusual(code, id, p) then min = p end
        end
    end
    return n, min
end

-- Where every thing on offer stands in the order S.Order gives, sorted once for all
-- players: [code] = { of = { [id] = place }, ids, till }. A name the game doesn't
-- know yet can still change the order, so then it is looked at again soon.
local places = {}
local function placesOf(code, ids)
    local p = places[code]
    local good = p and GetTime() < p.till
    for _, id in ipairs(good and ids or {}) do if not p.of[id] then good = false break end end
    if good then return p end
    p = { of = {}, ids = {}, till = math.huge }
    local function put(id)
        if id > 0 and not p.of[id] then
            p.of[id] = 0
            p.ids[#p.ids + 1] = id
            if code ~= "en" and not S.SpellName(id) then p.till = GetTime() + 10 end
        end
    end
    for _, id in ipairs(ids) do put(id) end
    for _, d in pairs(M.offers) do for id in pairs(d.list[code] and d.list[code].items or {}) do put(id) end end
    S.Order(code, p.ids)
    for i, id in ipairs(p.ids) do p.of[id] = i end
    places[code] = p
    return p
end

-- What one player has on offer: { who, code, id, price, best, rival, odd = unusually low }. Others' are
-- kept with the offer until a thing comes or goes.
function M.Things(d, code, prices)
    prices = prices or cheapest()
    local o = d.list[code]
    if not o then return {} end
    local out = o.things
    if out and o.place ~= places[code] or places[code] and GetTime() >= places[code].till then out = nil end
    if not out then
        local ids, at = {}, {}
        for id in pairs(o.items) do if id > 0 then ids[#ids + 1] = id end end
        local p = placesOf(code, ids)
        for i, id in ipairs(ids) do at[i] = p.of[id] end
        table.sort(at)
        out = {}
        for i, n in ipairs(at) do out[i] = { who = d, code = code, recipe = p.ids[n], rank = o.rank, me = d.me } end
        if o.items[0] then out[#out + 1] = { who = d, code = code, recipe = 0, rank = o.rank, me = d.me } end
        if o.heard then o.things, o.place = out, p end
    elseif o.lowOf == lowOf and prices == low then
        return out
    end
    for _, t in ipairs(out) do
        local p, others = o.items[t.recipe], prices[code .. t.recipe]
        local pack = o.packs and o.packs[t.recipe]
        t.n, t.sum = pack and pack[1], pack and pack[2]              -- so many stacks for so much
        t.odd = E.Prices.Unusual(code, t.recipe, p)
        t.price, t.best = p, p > 0 and not t.odd and (not others or p <= others)
        t.rival = d.me and p > 0 and others and others <= p and others or nil
    end
    o.lowOf = prices == low and lowOf or nil
    return out
end

local function chatFits(c, code, tokens)
    if code ~= "" and c.code ~= code or M.offers[c.key] then return false end
    local h = S.Fold(c.text)
    for _, w in ipairs(tokens or {}) do
        if not h:find(w, 1, true) and not S.Match(c.code, 0, { w }) then return false end
    end
    return true
end

-- Which of these fit the search, cheapest first and tips after. fits remembers
-- the answer for every thing, as many players sell the same ones.
local function matching(things, tokens, fits)
    local at, out = {}, {}
    for i, t in ipairs(things) do
        local k = t.code .. t.recipe
        if fits[k] == nil then fits[k] = S.Match(t.code, t.recipe, tokens) end
        -- price and place in one number, which sorts much faster than a comparison of ours
        if fits[k] then at[#at + 1] = (t.price == 0 and E.MAX_PRICE + 1 or t.price) * 1000 + i end
    end
    table.sort(at)
    for i, n in ipairs(at) do out[i] = things[n % 1000] end
    return out
end

-- Players who are equal in all else stand in an order that is different in every
-- session, so nobody is always first because of their name
local seed, lots = math.random(1, 1e6), {}
local function lot(key)
    local n = lots[key]
    if not n then
        n = seed
        for i = 1, #key do n = (n * 31 + key:byte(i)) % 1000003 end
        lots[key] = n
    end
    return n
end

-- What a player asks compared with the usual prices, over all things that fit: 1 is
-- usual, 0.8 is a fifth less. One thing can't pull it further than the limits here.
local function level(hits)
    local sum, n = 0, 0
    for _, t in ipairs(hits) do
        if t.price > 0 and not t.odd then
            local usual = E.Prices.Usual(t.code, t.recipe, E.Prices.SOME)
            sum, n = sum + (usual and math.max(0.5, math.min(3, t.price / usual)) or 1), n + 1
        end
    end
    return n > 0 and math.floor(100 * sum / n + 0.5) or 100
end

-- The offers board, one entry per player:
-- { who, me, tier, hits = things that fit, parts = { { code, n } }, all = how many things
--   they have in total, price, mixed, under, odd }, or { who, chat = row } for a seller seen in chat.
-- A chat row is { who, code, chat = when, text, price = 0, rank = 0 }.
-- The order: one thing is looked for, then its price counts. A service or a search with
-- several things goes by the prices of all of them (level). The whole board has no price to
-- compare: me, then who is in my zone, then badges. What is unusually low comes after the other prices,
-- then tips, and sellers from chat last.
-- near: only who is in this zone, or meets there. only: { [key] = true }, just these.
function M.ByPlayer(code, tokens, near, only)
    local list, prices, fits = {}, cheapest(), {}
    local search = tokens and #tokens > 0
    local function player(d)
        if near and not E.Places.IsNear(d, near) or only and not only[d.key] then return end
        local g
        for _, s in ipairs(S.list) do
            local c = s.code
            if d.list[c] and (code == "" or c == code) then
                local things = M.Things(d, c, prices)
                if search then things = matching(things, tokens, fits) end
                if #things > 0 then
                    g = g or { who = d, me = d.me, hits = {}, parts = {}, all = 0, under = 0, price = 0 }
                    g.parts[#g.parts + 1] = { code = c, n = #things }
                    local hits = g.hits
                    for _, t in ipairs(things) do
                        local p = t.price
                        if hits[1] and p ~= hits[1].price then g.mixed = true end
                        -- the price on the row is an unusually low one only when they have no other
                        if p > 0 and (not g.low or g.low.odd and not t.odd or p < g.price and g.low.odd == t.odd) then g.price, g.low = p, t end
                        if t.rival then g.under = g.under + 1 end
                        hits[#hits + 1] = t
                    end
                end
            end
        end
        if not g then return end
        for _, o in pairs(d.list) do for _ in pairs(o.items) do g.all = g.all + 1 end end
        g.tier = E.Badges.Of(d.key)
        g.odd = g.low and g.low.odd or false
        list[#list + 1] = g
    end
    if E.char.open then player(myself()) end
    for _, d in pairs(M.offers) do player(d) end
    local seen = {}
    for _, c in pairs(M.chat) do
        if not near and not only and chatFits(c, code, tokens) then
            local g = seen[c.key]
            if not g then
                g = { who = c, hits = {}, parts = {}, all = 0, under = 0, price = 0 }
                seen[c.key] = g
                list[#list + 1] = g
            end
            if not g.chat or c.at > g.chat.chat then
                g.who = c
                g.chat = { who = c, code = c.code, price = 0, rank = 0, chat = c.at, text = c.text, id = c.key .. c.code }
            end
        end
    end
    local whole = code == "" and not search
    local zone = whole and E.Places.MyZone()
    local one = true
    local first
    for _, g in ipairs(list) do
        local t = g.hits[1]
        if t then
            first = first or t.code .. t.recipe
            one = one and #g.hits == 1 and t.code .. t.recipe == first
        end
    end
    for _, g in ipairs(list) do
        g.rank = g.chat and 3 or whole and (g.me and -1 or 0) or g.price == 0 and 2 or g.odd and 1 or 0
        g.by = g.chat and -g.chat.chat or whole and (zone and E.Places.IsNear(g.who, zone) and 0 or 1) or one and g.price or level(g.hits)
    end
    table.sort(list, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        if a.by ~= b.by then return a.by < b.by end
        if (a.tier or 0) ~= (b.tier or 0) then return (a.tier or 0) > (b.tier or 0) end
        local x, y = lot(a.who.key), lot(b.who.key)
        if x ~= y then return x < y end
        return a.who.key < b.who.key
    end)
    return list
end

-- How many others offer each service, and how many of them near: { [code] = { n, near } }.
-- Second: how many players are near.
function M.Count(near)
    local out, here = {}, 0
    for _, d in pairs(M.offers) do
        local at = E.Places.IsNear(d, near)
        if at then here = here + 1 end
        for c in pairs(d.list) do
            local n = out[c] or { 0, 0 }
            n[1], n[2] = n[1] + 1, n[2] + (at and 1 or 0)
            out[c] = n
        end
    end
    return out, here
end

-- What a player offers beside the things that fit
function M.Rest(g)
    local has, out, prices = {}, {}, cheapest()
    for _, t in ipairs(g.hits) do has[t.code .. t.recipe] = true end
    for _, s in ipairs(S.list) do
        for _, t in ipairs(M.Things(g.who, s.code, prices)) do
            if not has[t.code .. t.recipe] then out[#out + 1] = t end
        end
    end
    return out
end

-- A little under a price: about 5%, in whole silver where that makes sense. floor:
-- the lowest there can be; nil when there is nothing between.
function M.Under(price, floor)
    if price <= math.max(1, floor or 0) then return nil end
    local p = math.floor(price * 0.95)
    if p >= 200 then p = math.floor(p / 100) * 100 end
    return math.max(1, floor or 0, math.min(p, price - 1))
end

-- The cheapest other price, for as many stacks as I sell. A stack's price is rounded
-- up, so what comes that close to the limit is the limit.
function M.Rival(row)
    if not row.n then return row.rival end
    local low, sum = S.Low(row.code, row.n), row.rival * row.n
    return sum - row.n < low and low or sum
end

-- What "Go lower" makes of my price, or nil when there is nothing between
function M.Lower(row)
    if not row.rival then return nil end
    if not row.n then return M.Under(row.rival) end
    return M.Under(math.min(row.sum, M.Rival(row)), S.Low(row.code, row.n))
end

-- My listed price goes under the cheapest other one, from my click
function M.GoLower(row)
    local p = M.Lower(row)
    if not p then return end
    S.SetPrice(row.code, row.recipe, p)
    if row.n then S.SetStacks(row.code, row.recipe, row.n) end
    E.Print("%s is now %s.", S.Label(row.code, row.recipe), row.n and S.Stacks(row.n) .. " for " .. E.Money(p) or E.Money(p))
    E.Offer.Changed()
end

-------------------------------------------------------------------------------
--  Orders: services I asked for, one per player and service. state: "asked", then
--  "taken". asked = the price I clicked, price = what they said since. An order
--  with a trade behind it always ends in the history, however it ends.
-------------------------------------------------------------------------------
-- Without a service the one that matters most: one they took on, else the first
function M.Order(key, code)
    local found, at
    for i, o in ipairs(E.char.orders) do
        if o.key == key and (not code or o.code == code) and (not found or o.state == "taken" and found.state ~= "taken") then found, at = o, i end
    end
    return found, at
end
local order = M.Order

-- They changed the service after I asked: when there is only one order, it is that one
local function orderFor(key, code)
    local o = order(key, code)
    if o or not code then return o end
    local n, last = 0, nil
    for _, v in ipairs(E.char.orders) do if v.key == key then n, last = n + 1, v end end
    return n == 1 and last or nil
end

local function settled(o) return o.traded or (o.paid or 0) > 0 end
local function remove(o)
    for i, v in ipairs(E.char.orders) do if v == o then table.remove(E.char.orders, i) return true end end
end
-- Off the list, and into the history when we traded
local function close(o)
    if settled(o) then M.Finish(o) else remove(o) end
end

local function addOrder(who, code, price, what)
    local old = order(who.key, code)
    if old then close(old) end
    local o = { key = who.key, addr = who.addr, name = who.name, class = who.class, code = code,
        price = price, asked = price, what = what, state = "asked", at = time(), paid = 0, demo = who.demo }
    table.insert(E.char.orders, o)
    changed()
    return o
end

-- The one I picked for my request won't do it: it goes out again. True when it was theirs.
local function reopen(o)
    local j = E.char.job
    if not j or j.picked ~= o.key or j.code ~= o.code then return false end
    j.picked, j.pickedName, j.pickedAt = nil, nil, nil
    if j.till <= time() then return false end
    if not j.demo then N.Send(jobText(), nil, "Q") end
    return true
end

-- An order that comes to nothing, and what I hear about it
local function fail(o, head)
    close(o)
    local again = reopen(o)
    if not settled(o) then E.Bar.Note(head, again and "Your request is open again. Pick another offer." or "Pick somebody else on the market.", o.code) end
    changed()
end

-- What a thing costs me: price a stack times the stacks, and the way to me
function M.Total(row, stacks, come)
    local p = E.Places.Of(row.who)
    local sum = stacks and row.n and S.Cost(row.n, row.sum, stacks) or row.price * (stacks or 1)
    return math.min(E.MAX_PRICE, sum + (come and p and p.fee or 0))
end

-- row: a thing from M.Things, or somebody seen in chat. stacks: of food or water.
-- come: they come to me, and hear where I wait
function M.Ask(row, note, stacks, come)
    local d = row.who
    note = N.Word(note or "", 100)
    if row.chat then           -- no Handyman there: a whisper, which I send myself
        E.Talk.Open(d, S.byCode[row.code].name, function()
            d.asked = true
            changed()
        end)
        return
    end
    if not d.demo then
        N.Drop("K" .. row.code, d.addr)         -- cancelled a moment ago: the new wish counts
        local text = N.Pack("A", row.code, row.recipes and 0 or row.recipe, myClass(), note, packIds(row.recipes or {}))
        if come then
            local map, x, y = E.Places.Here()
            text = N.Pack(text, stacks or 0, 1, map or 0, x and math.floor(x * 1000 + 0.5) or "", y and math.floor(y * 1000 + 0.5) or "",
                N.Word(E.Places.HereName(), 40))
        elseif stacks then
            text = N.Pack(text, stacks)
        end
        N.Send(text, d.addr)
        E.Patron.Tell(d.addr)
    end
    local wants = M.Wants(row)
    local what = #wants > 0 and S.Labels(row.code, wants) or note ~= "" and note or nil
    if stacks then what = (what or S.byCode[row.code].name) .. ", " .. S.Stacks(stacks) end
    local o = addOrder(d, row.code, M.Total(row, stacks, come), what)
    -- where I go, or that they come to me
    o.come, o.place = come or nil, not come and E.Places.Of(d) or nil
    if d.demo then E.Test.Asked(d) end
    return o
end

-- I don't want it any more, from my click. They hear of it.
function M.DropOrder(o)
    if not o.demo then N.Send(N.Pack("K", o.code), o.addr, "K" .. o.code) end
    close(o)
    reopen(o)
    changed()
end

function M.Finish(o)
    local listed, j = remove(o), E.char.job
    if j and j.picked == o.key and j.code == o.code then M.CloseJob(true) end
    changed()
    if o.demo or not listed then return end
    E.Jobs.Remember({ side = "hire", code = o.code, what = o.what or S.byCode[o.code].name, who = o.name, key = o.key, paid = o.paid or 0, traded = o.traded, price = o.price })
    E.Bar.Rate(o, "s")
end

-- A new customer from the market goes where all customers go: Post offer, and the popup
-- stacks, come = { map, x, y, label }: since 0.18.0
local function lead(from, code, recipe, price, cls, text, won, recipes, stacks, come)
    local guess
    if recipes then guess, recipe = S.Labels(code, recipes), nil elseif recipe > 0 then guess = S.Label(code, recipe) else guess, recipe = S.Guess(code, text) end
    if stacks then guess = (guess or S.byCode[code].name) .. ", " .. S.Stacks(stacks) end
    E.Reader.FromMarket({
        come = come,
        id = from.key .. "/" .. code, key = from.key, addr = from.addr, name = from.name, class = cls, code = code, text = text,
        price = price, won = won, market = true, at = time(), guess = guess, recipe = recipe, recipes = recipes, demo = from.demo,
    })
end

N.On("A", function(from, f, private)
    local recipe = N.Int(f[3], 0, 9999999)
    if not private or not recipe or not known(f[2]) then return end
    local ask = { code = f[2], recipe = recipe, recipes = readIds(f[6]), stacks = S.ByStack(f[2]) and N.Int(f[7], 1, M.MAX_STACKS) or nil }
    local come, fee
    if f[8] == "1" then
        fee = E.Places.Fee()
        local x, y = N.Int(f[10], 0, 1000), N.Int(f[11], 0, 1000)
        come = { map = N.Int(f[9], 0, 99999) or 0, x = x and y and x / 1000, y = x and y and y / 1000, label = E.Clean(f[12], 40) }
        if not come.x then come.x, come.y = nil, nil end
    end
    if not (E.char.open and M.OnOffer(ask)) or not ask.recipes and recipe == 0 and not S.IsOn(f[2], 0)
        or come and not fee then          -- I don't travel any more
        N.Send(N.Pack("N", f[2]), from.addr)
        return
    end
    lead(from, f[2], recipe, math.min(E.MAX_PRICE, M.MyPrice(ask) + (fee or 0)), class(f[4]), E.Clean(f[5], 100), nil, ask.recipes, ask.stacks, come)       -- my price of this moment
end)

-- What a price they name means to me
local function priceLine(o)
    if o.price <= 0 then return "They whisper you now. Pay them in the trade window." end
    if o.price > (o.asked or o.price) then
        return "The price is now " .. E.Money(o.price) .. (o.asked > 0 and ", not " .. E.Money(o.asked) or "") .. ". Cancel on the market if that is too much."
    end
    return "They whisper you now. Pay them " .. E.Money(o.price) .. " in the trade window."
end

local slow = {}          -- [key/code] = { order, job id }: picked, but no answer in time
N.On("Y", function(from, f, private)
    if not private then return end
    local code = known(f[3]) and f[3] or nil
    local o, j = orderFor(from.key, code), E.char.job
    if not code and o and o.state == "taken" then       -- an older version: the one that still waits
        for _, v in ipairs(E.char.orders) do if v.key == from.key and v.state == "asked" then o = v break end end
    end
    if not o then
        -- slower than I waited, but nobody else has it yet
        for k, l in pairs(slow) do
            if l.order.key == from.key and (not code or l.order.code == code) then
                slow[k] = nil
                if j and j.id == l.id and not j.picked then
                    o = l.order
                    o.at = time()
                    table.insert(E.char.orders, o)
                    j.picked = o.key
                end
            end
        end
    end
    if not o then            -- cancelled or given up: so they don't wait for me
        if code then N.Send(N.Pack("K", code), from.addr, "K" .. code) end
        return
    end
    if o.state == "taken" then return end
    o.state, o.price = "taken", N.Int(f[2], 0, E.MAX_PRICE) or o.price
    if j and j.picked == o.key and j.code == o.code then M.CloseJob(true) end
    E.Bar.Note(o.name .. " takes your request", priceLine(o), o.code)
    changed()
end)

N.On("N", function(from, f, private)
    local o = private and order(from.key, known(f[2]) and f[2] or nil)
    if not o then return end
    -- the bid they had when I picked them is gone, a newer one stays
    local j = E.char.job
    local b = j and j.code == o.code and o.state == "asked" and j.bids[o.key]
    if b and b.price == o.asked then j.bids[o.key] = nil end
    fail(o, o.name .. " can't do it now")
end)

N.On("F", function(from, f, private)
    local o = private and orderFor(from.key, known(f[2]) and f[2] or nil)
    if o and (o.state == "taken" or settled(o)) then M.Finish(o) end
end)

-- The customer changed their mind
N.On("K", function(from, f, private)
    if not private or not known(f[2]) then return end
    E.Reader.Cancelled(from.key, f[2])
    E.Jobs.Cancelled(from.key, f[2])
end)

-- The game says this player is not there. What they took on stays: they may be back.
E.On("GONE", function(key)
    if not key then return end
    drop(key)
    local hit = M.jobs[key] ~= nil
    M.jobs[key] = nil
    for _, list in ipairs({ M.jobs, { E.char.job } }) do
        for _, j in pairs(list) do if j.bids[key] then j.bids[key] = nil; hit = true end end
    end
    for _, o in ipairs({ unpack(E.char.orders) }) do
        if o.key == key and o.state == "asked" and not o.demo then fail(o, o.name .. " is offline") end
    end
    if hit then changed() end
end)

-------------------------------------------------------------------------------
--  Jobs and bids
-------------------------------------------------------------------------------
-- My own job looks like everybody else's
function M.MyJob()
    local j = E.char.job
    if not j then return nil end
    if j.till <= time() then M.CloseJob(true) return nil end
    if j.picked then
        local o = order(j.picked, j.code)
        if o and o.state == "taken" then M.CloseJob(true) return nil end
        if not o then reopen({ key = j.picked, code = j.code }) end        -- the order is gone some other way
    end
    j.key, j.name, j.class, j.map, j.me = E.MyKey(), E.UnitFullName("player"), myClass(), myMap(), true
    return j
end

-- wants: spell ids, or none when the words say it (one id as a number will do).
-- false when it can't be: a made-up request never takes the place of a real one.
function M.Post(code, wants, text, price, mats, stacks)
    if E.Test.on and M.MyJob() and not E.char.job.demo then
        E.Print("Your real request is still open. Close it first, or end the test with /handy test clear.")
        return false
    end
    if type(wants) == "number" then wants = wants > 0 and { wants } or {} end
    local recipe, recipes = #wants == 1 and wants[1] or 0, #wants > 1 and wants or nil
    text = E.Clean(text, 120)
    stacks = S.ByStack(code) and stacks or nil
    if price > 0 and M.OutOfLimit({ code = code, recipe = recipe, recipes = recipes, stacks = stacks }, price) then return false end
    E.char.job = { stacks = stacks, id = time() % 1000000, code = code, recipe = recipe, recipes = recipes, mats = mats and S.TakesMats(code) or nil, text = text, price = price, at = time(), till = time() + M.JOB_TIME,
        bids = {}, demo = E.Test.on }
    local t = jobText()
    if t then N.Send(t, nil, "Q") else E.Test.Posted(E.char.job) end
    changed()
    return true
end

-- done: it ran out or somebody has it. Closing it myself also lets go whom I picked.
function M.CloseJob(done)
    local j = E.char.job
    if not j then return end
    E.char.job = nil
    if not j.demo then N.Send(N.Pack("X", j.id), nil, "Q") end
    local o = not done and j.picked and order(j.picked, j.code)
    if o then M.DropOrder(o) end
    changed()
end

-- Their request ended with my bid on it. A moment later, as "you won" can be on its way.
local function over(j)
    local b = E.char.bids[j.key]
    if j.demo or not b or b.id ~= j.id or b.won then return end
    E.After(4, function()
        if E.Jobs.Find(j.key, j.code) or E.Reader.wanted[j.key .. "/" .. j.code] and E.Reader.wanted[j.key .. "/" .. j.code].won then return end
        if E.P.market and not E.db.hidden[j.key] then E.Fire("BID_OVER", j, b) end
    end)
end

local shown = {}          -- [key] = when a request of theirs popped up
N.On("Q", function(from, f)
    local id, price, map, left = N.Int(f[2], 0, 999999), N.Int(f[5], 0, E.MAX_PRICE), N.Int(f[7], 0, 99999), N.Int(f[8], 1, M.JOB_TIME)
    local recipe = N.Int(f[4], 0, 9999999)
    if not id or not recipe or not price or not map or not left or not known(f[3]) then return end
    local old = M.jobs[from.key]
    if not old and count(M.jobs) >= MAX_JOBS then return end
    local again = old and old.id == id
    from.id, from.code, from.recipe, from.price, from.class, from.map = id, f[3], recipe, price, class(f[6]), map
    remember(f[3], recipe, from.key)
    from.recipes = readIds(f[10])
    if from.recipes then
        from.recipe = 0
        for _, r in ipairs(from.recipes) do remember(f[3], r, from.key) end
        f[9] = (f[9] or ""):sub((N.Int(f[11], 0, 250) or 0) + 1)       -- the names are for older versions
    end
    local mats = N.Int(f[12], 1, 40)
    from.mats = mats ~= nil and S.TakesMats(from.code) or nil
    if mats then f[9] = (f[9] or ""):sub(mats + 1) end
    from.stacks = S.ByStack(from.code) and N.Int(f[13], 1, M.MAX_STACKS) or nil
    if from.stacks then f[9] = (f[9] or ""):sub((N.Int(f[14], 0, 40) or 0) + 1) end
    from.text, from.till, from.at = E.Clean(f[9], 120), time() + left, again and old.at or time() - (M.JOB_TIME - left)
    from.bids = again and old.bids or {}
    from.seen = GetTime()
    M.jobs[from.key] = from
    if not again then
        if old then over(old) end
        local b = E.char.bids[from.key]
        if b and b.id == id then from.bids[b.key] = b       -- mine, from before a /reload
        else E.char.bids[from.key] = nil end
        -- a new one, and not the third in a minute from the same player
        if left > M.JOB_TIME - 60 and E.char.open and E.P.jobPopups and M.OnOffer(from)
            and not (shown[from.key] and GetTime() - shown[from.key] < 60) then
            shown[from.key] = GetTime()
            E.Fire("JOB_POSTED", from)
        end
    end
    changed()
    for k, b in pairs(early) do
        if b.fields[2] == from.key then early[k] = nil; M.HearBid(b.from, b.fields, true) end
    end
end)

N.On("X", function(from, f)
    local j = M.jobs[from.key]
    if not j or tostring(j.id) ~= f[2] then return end
    over(j)
    M.jobs[from.key] = nil
    E.char.bids[from.key] = nil
    changed()
end)

-- Its owner only logged out and comes back with the same request: my bid still counts
N.On("L", function(from, f)
    local j = M.jobs[from.key]
    if not j or tostring(j.id) ~= f[2] then return end
    M.jobs[from.key] = nil
    changed()
end)

-- I said no after they picked me: that bid is over, or it would come back to them
function M.ForgetBid(key, code)
    local b, j = E.char.bids[key], M.jobs[key]
    if not b or not b.won or b.ask and b.ask.code ~= code then return end
    E.char.bids[key] = nil
    if j then j.bids[E.MyKey()] = nil end
    changed()
end

-- The customer's own words, with the materials in front
M.MATS = "I have the materials"
function M.Words(job)
    local first = job.stacks and S.Stacks(job.stacks) or job.mats and M.MATS
    if not first then return job.text end
    return first .. (job.text ~= "" and ", " .. job.text or "")
end

-- The least all of it can cost
function M.Floor(job)
    return S.Low(job.code, job.stacks or 1) * math.max(1, #M.Wants(job))
end
-- And the most, or nil
function M.Cap(job)
    local high = S.High(job.code, job.stacks or 1)
    return high and high * math.max(1, #M.Wants(job))
end
-- Tells the player when a price is not allowed
function M.OutOfLimit(job, price)
    local low, high = M.Floor(job), M.Cap(job)
    if price >= low and price <= (high or price) then return false end
    E.Print("%s costs %s. For this it is %s.", S.byCode[job.code].name, S.LimitText(job.code), (high and "at most " or "at least ") .. E.Money(high or low))
    return true
end
-- What is left to say next to the title, which is the words where nothing is named
function M.Note(job)
    if #M.Wants(job) > 0 then return M.Words(job) end
    return job.stacks and S.Stacks(job.stacks) or job.mats and M.MATS or ""
end

function M.Title(job)
    local wants = M.Wants(job)
    return #wants > 0 and S.Labels(job.code, wants) or job.text ~= "" and job.text or S.byCode[job.code].name
end

-- Could I do it, switched on or not?
function M.CanDo(job)
    if job.me then return false end
    for _, id in ipairs(M.Wants(job)) do if not S.Knows(job.code, id) then return false end end
    return S.Knows(job.code, 0)
end

-- Is all of it switched on?
function M.OnOffer(job)
    local wants = M.Wants(job)
    for _, id in ipairs(wants) do if not S.IsOn(job.code, id) then return false end end
    return #wants > 0 or S.Offers(job.code)
end

-- My own prices for all of it; what I do for a tip adds nothing
function M.MyPrice(job)
    local wants, sum = M.Wants(job), 0
    local function one(id)
        if not S.ByStack(job.code) then return S.Price(job.code, id) end
        local n, price = S.Bundle(job.code, id)
        return S.Cost(n, price, job.stacks or 1)
    end
    if #wants == 0 then return one(0) end
    for _, id in ipairs(wants) do sum = sum + one(id) end
    return math.min(sum, E.MAX_PRICE)
end

-- What a player on the offers board asks for all of it, or nil
local function listPrice(d, job)
    local o, sum, wants = d.list[job.code], 0, M.Wants(job)
    if not o or #wants == 0 or (job.recipes and not d.several) then return nil end
    for _, id in ipairs(wants) do
        if not o.items[id] then return nil end
        local pack = o.packs and o.packs[id]
        sum = sum + (pack and S.Cost(pack[1], pack[2], job.stacks or 1) or o.items[id] * (job.stacks or 1))
    end
    if job.stacks and not E.Places.Knows(d) then return nil end
    return math.min(sum, E.MAX_PRICE)
end

-- The bids on a job, lowest first; the earlier one wins a tie
function M.Bids(job)
    local out = {}
    for _, b in pairs(job.bids) do out[#out + 1] = b end
    -- on my own request also everybody who already sells all of it, at their list price
    if job.me then
        for _, d in pairs(M.offers) do
            local p = (d.demo or false) == (job.demo or false) and listPrice(d, job)
            if p and not job.bids[d.key] then
                out[#out + 1] = { key = d.key, addr = d.addr, name = d.name, class = d.class, price = p, rank = d.list[job.code].rank, at = 0,
                    listed = true, who = d, demo = d.demo }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.price ~= b.price then
            if a.price == 0 or b.price == 0 then return b.price == 0 end      -- "tip" is no low price
            return a.price < b.price
        end
        if a.at ~= b.at then return a.at < b.at end
        return a.key < b.key
    end)
    return out
end
function M.Lowest(job) return M.Bids(job)[1] end

-- The job a bid is on, mine or somebody else's
local function jobOf(owner, id)
    local j = owner == E.MyKey() and M.MyJob() or M.jobs[owner]
    return j and j.id == id and j or nil
end

function M.HearBid(from, f, late)
    local id, price = N.Int(f[3], 0, 999999), N.Int(f[4], 0, E.MAX_PRICE)
    if not id or not price or f[2] == from.key then return end
    local j = jobOf(f[2], id)
    if not j then
        if not late and count(early) < 100 then early[f[2] .. "/" .. from.key] = { from = from, fields = f, at = GetTime() } end
        return
    end
    local old = j.bids[from.key]
    if price == 0 then
        j.bids[from.key] = nil
        changed()
        return
    end
    if price < M.Floor(j) or price > (M.Cap(j) or price) then return end
    if not old and count(j.bids) >= MAX_BIDS then return end
    if old and old.price == price then return end
    local before = M.Lowest(j)
    j.bids[from.key] = { key = from.key, addr = from.addr, name = from.name, price = price, class = class(f[5]),
        rank = N.Int(f[6], 0, 999) or 0, at = time() }
    changed()
    if j.me then
        E.Fire("BID", j, j.bids[from.key])
    elseif before and before.me and price < before.price then
        E.Fire("OUTBID", j, j.bids[from.key])
    end
end
N.On("B", function(from, f) M.HearBid(from, f) end)

function M.Bid(job, price)
    local rank = S.mine[job.code] and S.mine[job.code].rank or 0
    -- with what the request says, as after a /reload they may pick me before I hear it again
    local b = { key = E.MyKey(), name = E.UnitFullName("player"), class = myClass(), price = price, rank = rank, at = time(), me = true, id = job.id,
        ask = { code = job.code, recipe = job.recipe, recipes = job.recipes, stacks = job.stacks, text = M.Words(job), class = job.class } }
    job.bids[b.key] = b
    if not job.demo then
        E.char.bids[job.key] = b
        N.Send(bidText(job.key, b), nil, "B" .. job.key)
    else
        E.Test.Bid(job, b)
    end
    changed()
end

function M.TakeBack(job)
    job.bids[E.MyKey()] = nil
    E.char.bids[job.key] = nil
    if not job.demo then N.Send(N.Pack("B", job.key, job.id, 0, myClass(), 0), nil, "B" .. job.key) end
    changed()
end

-- The customer picks a bid. It need not be the lowest one. The request waits until
-- they say yes, and goes out again when they don't. Five minutes: their yes is the
-- whisper they first have to type.
M.ANSWER = 300
function M.Accept(bid)
    local j = M.MyJob()
    if not j or j.picked then return end
    -- answers have no request in them, so an older order with them for this service ends here
    if bid.listed then
        M.Ask({ who = bid.who, code = j.code, recipe = j.recipe, recipes = j.recipes, price = bid.price, n = j.stacks, sum = j.stacks and bid.price }, M.Words(j), j.stacks)
    else
        if not bid.demo then N.Send(N.Pack("W", j.id, bid.price), bid.addr); E.Patron.Tell(bid.addr) end
        local o = addOrder(bid, j.code, bid.price, M.Title(j) .. (j.stacks and ", " .. S.Stacks(j.stacks) or ""))
        local d = M.offers[bid.key]
        o.place = d and E.Places.Of(d) or nil
    end
    j.picked, j.pickedName, j.pickedAt = bid.key, bid.name, time()
    N.Drop("Q")
    changed()
    if bid.demo and not bid.listed then E.Test.Asked(bid) end
end

N.On("W", function(from, f, private)
    if not private then return end
    local b, j = E.char.bids[from.key], M.jobs[from.key]
    -- bids from before 0.16.0 don't say what they were for, then only the request does
    local ask = b and b.ask or j and { code = j.code, recipe = j.recipe, recipes = j.recipes, stacks = j.stacks, text = M.Words(j), class = j.class }
    if not b or not ask or not known(ask.code) or tostring(b.id) ~= f[2] or j and j.id ~= b.id or N.Int(f[3], 1, E.MAX_PRICE) ~= b.price then
        N.Send(ask and N.Pack("N", ask.code) or "N", from.addr)
        return
    end
    M.jobs[from.key] = nil
    local job = b.won and E.Jobs.Find(from.key, ask.code)
    b.won = true                 -- kept, as they pick me again when my answer got lost
    if job then
        N.Send(N.Pack("Y", job.price or b.price, ask.code), from.addr)
    else
        lead(from, ask.code, ask.recipe or 0, b.price, ask.class, ask.text, true, ask.recipes, ask.stacks)
    end
    changed()
end)

-- Jobs for one service or "" for all: mine first, then what I can do, newest first
function M.Jobs(code, tokens)
    local out, me = {}, M.MyJob()
    for _, j in pairs(M.jobs) do
        local fits = code == "" or j.code == code
        if fits and tokens then
            local h = S.Fold(j.text)
            for _, w in ipairs(tokens) do
                local one = { w }
                local hit = h:find(w, 1, true) or S.Match(j.code, 0, one)
                for _, id in ipairs(M.Wants(j)) do hit = hit or S.Match(j.code, id, one) end
                fits = fits and hit and true
            end
        end
        if fits then out[#out + 1] = j end
    end
    local can = {}
    for _, j in ipairs(out) do can[j] = M.CanDo(j) end
    table.sort(out, function(a, b)
        local x, y = can[a], can[b]
        if x ~= y then return x end
        if a.at ~= b.at then return a.at > b.at end
        return a.key < b.key
    end)
    if me then table.insert(out, 1, me) end
    return out
end

-------------------------------------------------------------------------------
--  Housekeeping
-------------------------------------------------------------------------------
function M.Hide(key) E.HidePlayer(key) end
E.On("HIDE", function(key)
    if not key then return end
    if M.jobs[key] and M.jobs[key].bids[E.MyKey()] then M.TakeBack(M.jobs[key]) end
    M.offers[key], M.jobs[key], E.char.bids[key] = nil, nil, nil
    for _, list in ipairs({ M.chat, early }) do
        for k, c in pairs(list) do if (c.from or c).key == key then list[k] = nil end end
    end
    for _, j in pairs(M.jobs) do j.bids[key] = nil end
    if E.char.job then E.char.job.bids[key] = nil end
    for _, o in ipairs({ unpack(E.char.orders) }) do if o.key == key then M.DropOrder(o) end end
    changed(true)
end)

-- Off the market. Sellers seen in chat are not from there and stay.
function M.Forget()
    M.offers, M.jobs, early = {}, {}, {}
    E.Places.Forget()
    E.Patron.Forget()
    changed(true)
end

local function sweep()
    local now, t, gone, offers = GetTime(), time(), false, false
    for k, d in pairs(M.offers) do
        if d.till < now then
            M.offers[k] = nil
            offers = true
        else
            for _, o in pairs(d.list) do
                if o.pruneAt and o.pruneAt < now and prune(o) then o.things = nil; offers = true end
            end
        end
    end
    for k, j in pairs(M.jobs) do
        -- its owner repeats it at least every seven minutes; silence means logged off
        if j.till < t or (not j.demo and now - j.seen > 900) then
            if j.till < t then over(j) end      -- after silence they may be back, and my bid with them
            M.jobs[k] = nil
            gone = true
        end
    end
    for k, b in pairs(E.char.bids) do if t - (b.at or 0) > M.JOB_TIME then E.char.bids[k] = nil end end
    for k, b in pairs(early) do if now - b.at > 450 then early[k] = nil end end
    for k, at in pairs(told) do if t - at > 20 then told[k] = nil end end
    for k, at in pairs(shown) do if now - at > 60 then shown[k] = nil end end
    for k, c in pairs(M.chat) do if t - c.at > M.CHAT_TIME then M.chat[k] = nil; gone = true end end
    local j = E.char.job
    for _, o in ipairs({ unpack(E.char.orders) }) do
        local picked = j and o.state == "asked" and j.picked == o.key and j.code == o.code
        local age = t - (picked and j.pickedAt or o.at)
        if o.state == "taken" and age > 7200 then
            close(o)
            gone = true
        elseif o.state ~= "taken" and age >= (picked and M.ANSWER or 900) then
            if picked and not o.demo and not settled(o) then slow[o.key .. "/" .. o.code] = { order = o, id = j.id } end
            fail(o, o.name .. " didn't answer")
        end
    end
    for k, l in pairs(slow) do if not j or j.id ~= l.id then slow[k] = nil end end
    M.MyJob()
    if gone or offers then changed(offers) end
end

E.On("LOGIN", function()
    E.Every(15, sweep)
    for i = #E.char.orders, 1, -1 do
        local o = E.char.orders[i]
        if type(o) ~= "table" or o.demo or not o.key or not known(o.code) then table.remove(E.char.orders, i) else o.at = o.at or time() end
    end
    for k, b in pairs(E.char.bids) do
        if type(b) ~= "table" or time() - (b.at or 0) > M.JOB_TIME then E.char.bids[k] = nil end
    end
    for _, list in pairs(E.db.seen) do
        for id, at in pairs(list) do if at < time() - SEEN_KEEP then list[id] = nil end end
    end
end)
E.On("SWITCH_MARKET", function(on)
    if on then N.Start() return end
    -- the request waits here in case I come back, so it goes like at logout
    local j, words = E.char.job, { "C" }
    if j and not j.demo then table.insert(words, 1, N.Pack("L", j.id)) end
    N.Leave(words, M.Forget)
end)
