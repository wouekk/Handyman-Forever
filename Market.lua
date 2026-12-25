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
--              B my bid (0 = taken back)      R stars, Z no stars for me (Stars.lua)
--  Whispered:  A I want your service   W you won my job   Y on my way
--              N sorry, no            F finished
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
M.JOB_TIME = 1800      -- how long a posted job stands
M.CHAT_TIME = 600
local early = {}         -- [owner/bidder] = a bid heard before its job was: { from, fields, at }
local MAX_OFFERS, MAX_JOBS, MAX_BIDS, MAX_CHAT = 500, 200, 40, 60

local function changed() E.Fire("MARKET") end
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local function myClass() local _, c = E.Call(UnitClass, "player") return E.Str(c) or "" end
local function myMap() return E.P.zone and E.Num(E.Call(C_Map and C_Map.GetBestMapForUnit, "player")) or 0 end

function M.Zone(map)
    if not map or map == 0 then return nil end
    local info = E.Call(C_Map and C_Map.GetMapInfo, map)
    return type(info) == "table" and E.Str(info.name) or nil
end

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
local function offerTexts()
    local out = {}
    if not E.char.open or E.Test.on then return out end      -- trying things out stays private
    local list, set = S.Offered(), ""
    for _, s in ipairs(list) do set = set .. s.code end
    for _, s in ipairs(list) do
        local base = E.char.offer[s.code].price or 0
        local function head(part)
            return N.Pack("O", every(), myClass(), myMap(), set, s.code, S.mine[s.code].rank or 0, base, part, "")
        end
        local part, text = 1, head(1)
        for _, it in ipairs(S.OnList(s.code)) do
            local v = pack36(it.id) .. (it.price ~= base and "-" .. pack36(it.price) or "") .. "."
            if #text + #v + 2 > N.MAX then
                out[#out + 1] = { key = "O" .. s.code .. part, text = text .. "~2" }
                part = part + 1
                if part > MAX_PARTS then text = nil break end
                text = head(part)
            end
            text = text .. v
        end
        if text then out[#out + 1] = { key = "O" .. s.code .. part, text = text .. "~2" } end
    end
    return out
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
    if not j or j.demo then return nil end
    local function whole(text, ...)
        return N.Pack("Q", j.id, j.code, j.recipe, j.price, myClass(), myMap(), math.max(1, j.till - time()), text, ...)
    end
    local note, mats = N.Word(j.text, 120), 0
    if j.mats then
        local words = M.MATS .. (note ~= "" and ", " or "")
        note, mats = words .. note, #words
    end
    if not j.recipes then
        if j.mats then return whole(note, "", 0, mats) end
        return whole(note)
    end
    -- names for older versions, then my words, then the list, where my words start,
    -- and how many of them are about the materials
    local ids = packIds(j.recipes)
    local room = N.MAX - #whole(note, ids, 999, mats) - 2
    local names = N.Word(S.Labels(j.code, j.recipes), math.max(0, room)) .. ", "
    return whole(names .. note, ids, #names, mats)
end

local function bidText(owner, b) return N.Pack("B", owner, b.id, b.price, myClass(), b.rank or 0) end

-- Everything of mine that stands, for everybody or for one newcomer
local function tell(to)
    local j, r = jobText(), E.Stars.Message()
    for _, o in ipairs(offerTexts()) do N.Send(o.text, to, o.key) end
    if j then N.Send(j, to, "Q") end
    for owner, b in pairs(E.char.bids) do
        if M.jobs[owner] and M.jobs[owner].id == b.id then N.Send(bidText(owner, b), to, "B" .. owner) end
    end
    if r then N.Send(r, to, "R") end
    local z = E.Stars.Choice()
    if z then N.Send(z, to, "Z") end
end

-- After a change of mine: tell everybody once I'm done changing
local lastOffer, soon = {}, nil
local function offerChanged()
    if soon then return end
    soon = true
    C_Timer.After(1.5, function()
        soon = nil
        local now, sent = {}, false
        for _, o in ipairs(offerTexts()) do
            now[o.key] = o.text
            if lastOffer[o.key] ~= o.text then N.Send(o.text, nil, o.key); sent = true end
        end
        if not next(now) and next(lastOffer) then N.Send("C") end
        lastOffer = now
        if sent or not next(now) then changed() end
    end)
end
E.On("OPEN", offerChanged)
E.On("SERVICES", offerChanged)

local beat
local function heartbeat()
    beat = (beat or 0) + 1
    local mine = beat
    lastOffer = {}
    for _, o in ipairs(offerTexts()) do lastOffer[o.key] = o.text end
    tell()
    C_Timer.After(every() + math.random(0, 15), function() if beat == mine then heartbeat() end end)
end

E.On("ONLINE", function()
    N.Send("?")
    heartbeat()
end)

E.RegisterEvent("PLAYER_LOGOUT", function()
    if E.char and E.char.open and N.state == "live" then
        N.Now("C")
    end
end)

-- Somebody new asks: about 25 players answer, the rest is heard at the next repeat
N.On("?", function(from)
    local n = M.Players()
    if n > 25 and math.random() > 25 / n then return end
    C_Timer.After(math.random(5, 40) / 10, function() tell(from.addr) end)
end)

-------------------------------------------------------------------------------
--  Offers
-------------------------------------------------------------------------------
local function known(code) return S.byCode[code] ~= nil end

-- The game learns a spell's name when somebody asks for it
local function remember(code, id)
    local seen = E.db.seen
    seen[code] = seen[code] or {}
    if id > 0 and not seen[code][id] and count(seen[code]) < 400 then seen[code][id] = true end
    if id > 0 and C_Spell and not S.SpellName(id) then E.Call(C_Spell.RequestLoadSpellData, id) end
end

N.On("O", function(from, f)
    local gap, map, code = N.Int(f[2], 30, 900), N.Int(f[4], 0, 99999), f[6]
    local rank, base, part = N.Int(f[7], 0, 999), N.Int(f[8], 0, E.MAX_PRICE), N.Int(f[9], 1, MAX_PARTS)
    if not (gap and map and rank and base and part and code and known(code) and f[10] and f[5]:match("^%l*$")) then return end
    local d = M.offers[from.key]
    if not d then
        if M.Players() >= MAX_OFFERS then return end
        d = from
        d.list = {}
    end
    local set = {}
    for c in f[5]:gmatch("%l%l") do set[c] = true end
    for c in pairs(d.list) do if not set[c] then d.list[c] = nil end end
    local o = part > 1 and d.list[code] or { items = {} }
    o.price, o.rank = base, rank
    local n = 0
    for id, p in f[10]:gmatch("(%w+)%-?(%w*)%.") do
        id = int36(id, 9999999)
        p = p == "" and base or int36(p, E.MAX_PRICE)
        if id and p and n < 100 then o.items[id] = p; n = n + 1; remember(code, id) end
    end
    if next(o.items) then d.list[code] = o end
    d.addr, d.class, d.map, d.till = from.addr, class(f[3]), map, GetTime() + gap * 2.5
    d.several = f[11] == "2"
    if next(d.list) then M.offers[from.key] = d end
    changed()
end)

local function drop(key)
    if M.offers[key] then M.offers[key] = nil; changed() end
end
N.On("C", function(from) drop(from.key) end)
E.On("GONE", function(key) if key then drop(key) end end)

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
        local o = { price = E.char.offer[s.code].price or 0, rank = S.mine[s.code].rank or 0, items = {} }
        for _, it in ipairs(S.OnList(s.code)) do o.items[it.id] = it.price end
        me.list[s.code] = o
    end
    return me
end

function M.Who(key)
    if key == E.MyKey() then return E.char.open and myself() or nil end
    return M.offers[key]
end

-- The lowest price others ask for each thing: [code .. id] = copper
local function cheapest()
    local low = {}
    for _, d in pairs(M.offers) do
        for c, o in pairs(d.list) do
            for id, p in pairs(o.items) do
                local k = c .. id
                if p > 0 and (not low[k] or p < low[k]) then low[k] = p end
            end
        end
    end
    return low
end

-- How many others sell a thing, and the lowest price they ask
function M.Sellers(code, id)
    local n, low = 0, nil
    for _, d in pairs(M.offers) do
        local p = d.list[code] and d.list[code].items[id]
        if p then
            n = n + 1
            if p > 0 and (not low or p < low) then low = p end
        end
    end
    return n, low
end

-- What one player has on offer: { who, code, id, price, best, rival }
function M.Things(d, code, low)
    low = low or cheapest()
    local ids, out, o = {}, {}, d.list[code]
    if not o then return out end
    for id in pairs(o.items) do if id > 0 then ids[#ids + 1] = id end end
    S.Order(code, ids)
    if o.items[0] then ids[#ids + 1] = 0 end
    for i, id in ipairs(ids) do
        local p, others = o.items[id], low[code .. id]
        out[i] = { who = d, code = code, recipe = id, price = p, rank = o.rank, me = d.me,
            best = p > 0 and (not others or p <= others), rival = d.me and p > 0 and others and others <= p and others or nil }
    end
    return out
end

-- The offers board. Without search words one row per player and service, with
-- them one row per recipe that fits. Cheapest first, tips after, chat last.
function M.Offers(code, tokens)
    local rows, low = {}, cheapest()
    local search = tokens and #tokens > 0
    local function put(r)
        r.stars, r.votes = E.Stars.Of(r.who.key, "s")
        r.id = r.who.key .. r.code .. (r.recipe or "")
        rows[#rows + 1] = r
    end
    local function player(d)
        for c, o in pairs(d.list) do
            if code == "" or c == code then
                local things = M.Things(d, c, low)
                if search then
                    for _, t in ipairs(things) do
                        if t.recipe > 0 and S.Match(c, t.recipe, tokens) then put(t) end
                    end
                elseif #things == 1 then
                    put(things[1])
                else
                    local from, under, mixed = nil, 0, false
                    for _, t in ipairs(things) do
                        if from and t.price ~= from then mixed = true end
                        if t.price > 0 and (not from or from == 0 or t.price < from) then from = t.price end
                        if t.rival then under = under + 1 end
                    end
                    put({ who = d, code = c, things = things, price = from or 0, mixed = mixed, rank = o.rank, me = d.me, under = under })
                end
            end
        end
    end
    if E.char.open then player(myself()) end
    for _, d in pairs(M.offers) do player(d) end
    for _, c in pairs(M.chat) do
        local fits = code == "" or c.code == code
        if fits and search then
            local h = c.text:lower()
            for _, w in ipairs(tokens) do if not h:find(w, 1, true) then fits = false end end
        end
        if fits and not M.offers[c.key] then put({ who = c, code = c.code, price = 0, rank = 0, chat = c.at, text = c.text }) end
    end
    local function rank(r) return r.chat and 2 or r.price == 0 and 1 or 0 end
    table.sort(rows, function(a, b)
        if a.code ~= b.code then return S.byCode[a.code].order < S.byCode[b.code].order end
        local x, y = rank(a), rank(b)
        if x ~= y then return x < y end
        if a.price ~= b.price then return a.price < b.price end
        if a.chat and a.chat ~= b.chat then return a.chat > b.chat end
        if (a.stars or 0) ~= (b.stars or 0) then return (a.stars or 0) > (b.stars or 0) end
        return a.id < b.id
    end)
    return rows
end

-- The same board, one entry per player:
-- { who, me, stars, votes, hits = things that fit, parts = { { code, n } }, all = how many things
--   they have in total, price, mixed, under }, or { who, chat = row } for a seller seen in chat.
-- Me first on the whole board, otherwise the cheapest first.
function M.ByPlayer(code, tokens)
    local list, by = {}, {}
    for _, r in ipairs(M.Offers(code, tokens)) do
        local g = by[r.who.key]
        if not g then
            g = { who = r.who, me = r.me, stars = r.stars, votes = r.votes, hits = {}, parts = {}, all = 0, under = 0, price = 0, chat = r.chat and r }
            by[r.who.key] = g
            list[#list + 1] = g
        end
        if r.chat then
            if r.chat > g.chat.chat then g.chat = r end
        else
            local part = g.parts[#g.parts]
            if not part or part.code ~= r.code then part = { code = r.code, n = 0 }; g.parts[#g.parts + 1] = part end
            for _, t in ipairs(r.things or { r }) do
                if #g.hits > 0 and t.price ~= g.price then g.mixed = true end
                if t.price > 0 and (g.price == 0 or t.price < g.price) then g.price = t.price end
                if t.rival then g.under = g.under + 1 end
                g.hits[#g.hits + 1] = t
                part.n = part.n + 1
            end
        end
    end
    for _, g in ipairs(list) do
        for _, o in pairs(g.who.list or {}) do for _ in pairs(o.items) do g.all = g.all + 1 end end
    end
    local whole = code == "" and not (tokens and #tokens > 0)
    local function rank(g) return whole and g.me and -1 or g.chat and 2 or g.price == 0 and 1 or 0 end
    table.sort(list, function(a, b)
        local x, y = rank(a), rank(b)
        if x ~= y then return x < y end
        if a.price ~= b.price then return a.price < b.price end
        if a.chat and a.chat.chat ~= b.chat.chat then return a.chat.chat > b.chat.chat end
        if (a.stars or 0) ~= (b.stars or 0) then return (a.stars or 0) > (b.stars or 0) end
        return a.who.key < b.who.key
    end)
    return list
end

-- What a player offers beside the things that fit
function M.Rest(g)
    local has, out, low = {}, {}, cheapest()
    for _, t in ipairs(g.hits) do has[t.code .. t.recipe] = true end
    for _, s in ipairs(S.list) do
        for _, t in ipairs(M.Things(g.who, s.code, low)) do
            if not has[t.code .. t.recipe] then out[#out + 1] = t end
        end
    end
    return out
end

-- A little under a price: about 5%, in whole silver where that makes sense
function M.Under(price)
    if price <= 1 then return nil end
    local p = math.floor(price * 0.95)
    if p >= 200 then p = math.floor(p / 100) * 100 end
    return math.max(1, math.min(p, price - 1))
end

-- My listed price goes under the cheapest other one, from my click
function M.GoLower(row)
    local p = row.rival and M.Under(row.rival)
    if not p then return end
    S.SetPrice(row.code, row.recipe, p)
    E.Print("%s is now %s.", S.Label(row.code, row.recipe), E.Money(p))
    E.Offer.Changed()
end

-------------------------------------------------------------------------------
--  Orders: services I asked for. state: "asked", then "taken"
-------------------------------------------------------------------------------
local function order(key)
    for i, o in ipairs(E.char.orders) do if o.key == key then return o, i end end
end
M.Order = order

local function addOrder(who, code, price, what)
    local old, i = order(who.key)
    if old then table.remove(E.char.orders, i) end
    table.insert(E.char.orders, { key = who.key, addr = who.addr, name = who.name, class = who.class, code = code,
        price = price, what = what, state = "asked", at = time(), paid = 0, demo = who.demo })
    changed()
end

-- row: a thing from M.Things, or somebody seen in chat
function M.Ask(row, note)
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
        N.Send(row.recipes and N.Pack("A", row.code, 0, myClass(), note, packIds(row.recipes)) or N.Pack("A", row.code, row.recipe, myClass(), note), d.addr)
    end
    local wants = M.Wants(row)
    addOrder(d, row.code, row.price, #wants > 0 and S.Labels(row.code, wants) or note ~= "" and note or nil)
    if d.demo then E.Test.Asked(d) end
end

function M.DropOrder(o)
    local _, i = order(o.key)
    if i then table.remove(E.char.orders, i) end
    changed()
end

function M.Finish(o)
    M.DropOrder(o)
    if o.demo then return end
    E.Jobs.Remember({ side = "hire", code = o.code, what = o.what or S.byCode[o.code].name, who = o.name, key = o.key, paid = o.paid or 0, traded = o.traded })
    E.Bar.Rate(o, "s")
end

-- A new customer from the market goes where all customers go: Post offer, and the popup
local function lead(from, code, recipe, price, cls, text, won, recipes)
    local guess
    if recipes then guess, recipe = S.Labels(code, recipes), nil elseif recipe > 0 then guess = S.Label(code, recipe) else guess, recipe = S.Guess(code, text) end
    E.Reader.FromMarket({
        id = from.key .. "/" .. code, key = from.key, addr = from.addr, name = from.name, class = cls, code = code, text = text,
        price = price, won = won, market = true, at = time(), guess = guess, recipe = recipe, recipes = recipes, demo = from.demo,
    })
end

N.On("A", function(from, f, private)
    local recipe = N.Int(f[3], 0, 9999999)
    if not private or not recipe or not known(f[2]) then return end
    local ask = { code = f[2], recipe = recipe, recipes = readIds(f[6]) }
    if not ask.recipes and recipe == 0 and not S.IsOn(f[2], 0) then N.Send("N", from.addr) return end
    if not (E.char.open and M.OnOffer(ask)) then N.Send("N", from.addr) return end
    lead(from, f[2], recipe, M.MyPrice(ask), class(f[4]), E.Clean(f[5], 100), nil, ask.recipes)       -- my price of this moment
end)

N.On("Y", function(from, f, private)
    local o = private and order(from.key)
    if not o or o.state == "taken" then return end
    o.state, o.price = "taken", N.Int(f[2], 0, E.MAX_PRICE) or o.price
    E.Bar.Note(o.name .. " takes your request", "They whisper you now. Pay them in the trade window.", o.code)
    changed()
end)

N.On("N", function(from, _, private)
    local o = private and order(from.key)
    if not o then return end
    M.DropOrder(o)
    E.Bar.Note(o.name .. " can't do it now", "Pick somebody else on the market.", o.code)
end)

N.On("F", function(from, _, private)
    local o = private and order(from.key)
    if o and o.state == "taken" then M.Finish(o) end
end)

-------------------------------------------------------------------------------
--  Jobs and bids
-------------------------------------------------------------------------------
-- My own job looks like everybody else's
function M.MyJob()
    local j = E.char.job
    if not j then return nil end
    if j.till <= time() then M.CloseJob() return nil end
    j.key, j.name, j.class, j.map, j.me = E.MyKey(), E.UnitFullName("player"), myClass(), myMap(), true
    return j
end

-- wants: spell ids, or none when the words say it (one id as a number will do)
function M.Post(code, wants, text, price, mats)
    if type(wants) == "number" then wants = wants > 0 and { wants } or {} end
    local recipe, recipes = #wants == 1 and wants[1] or 0, #wants > 1 and wants or nil
    text = E.Clean(text, 120)
    E.char.job = { id = time() % 1000000, code = code, recipe = recipe, recipes = recipes, mats = mats and S.TakesMats(code) or nil, text = text, price = price, at = time(), till = time() + M.JOB_TIME,
        bids = {}, demo = E.Test.on }
    local t = jobText()
    if t then N.Send(t, nil, "Q") else E.Test.Posted(E.char.job) end
    changed()
end

function M.CloseJob()
    local j = E.char.job
    if not j then return end
    E.char.job = nil
    if not j.demo then N.Send(N.Pack("X", j.id), nil, "Q") end
    changed()
end

N.On("Q", function(from, f)
    local id, price, map, left = N.Int(f[2], 0, 999999), N.Int(f[5], 0, E.MAX_PRICE), N.Int(f[7], 0, 99999), N.Int(f[8], 1, M.JOB_TIME)
    local recipe = N.Int(f[4], 0, 9999999)
    if not id or not recipe or not price or not map or not left or not known(f[3]) then return end
    local old = M.jobs[from.key]
    if not old and count(M.jobs) >= MAX_JOBS then return end
    local same = old and old.id == id
    from.id, from.code, from.recipe, from.price, from.class, from.map = id, f[3], recipe, price, class(f[6]), map
    remember(f[3], recipe)
    from.recipes = readIds(f[10])
    if from.recipes then
        from.recipe = 0
        for _, r in ipairs(from.recipes) do remember(f[3], r) end
        f[9] = (f[9] or ""):sub((N.Int(f[11], 0, 250) or 0) + 1)       -- the names are for older versions
    end
    local mats = N.Int(f[12], 1, 40)
    from.mats = mats ~= nil and S.TakesMats(from.code) or nil
    if mats then f[9] = (f[9] or ""):sub(mats + 1) end
    from.text, from.till, from.at = E.Clean(f[9], 120), time() + left, same and old.at or time() - (M.JOB_TIME - left)
    from.bids = same and old.bids or {}
    from.seen = GetTime()
    M.jobs[from.key] = from
    if not same then
        local b = E.char.bids[from.key]
        if b and b.id == id then from.bids[b.key] = b       -- mine, from before a /reload
        else E.char.bids[from.key] = nil end
        if left > M.JOB_TIME - 60 and E.char.open and E.P.jobPopups and M.OnOffer(from) then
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
    M.jobs[from.key] = nil
    E.char.bids[from.key] = nil
    changed()
end)

-- The customer's own words, with the materials in front
M.MATS = "I have the materials"
function M.Words(job)
    if not job.mats then return job.text end
    return M.MATS .. (job.text ~= "" and ", " .. job.text or "")
end
-- What is left to say next to the title, which is the words where nothing is named
function M.Note(job)
    if #M.Wants(job) > 0 then return M.Words(job) end
    return job.mats and M.MATS or ""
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
    if #wants == 0 then return S.Price(job.code, 0) end
    for _, id in ipairs(wants) do sum = sum + S.Price(job.code, id) end
    return math.min(sum, E.MAX_PRICE)
end

-- What a player on the offers board asks for all of it, or nil
local function listPrice(d, job)
    local o, sum, wants = d.list[job.code], 0, M.Wants(job)
    if not o or #wants == 0 or (job.recipes and not d.several) then return nil end
    for _, id in ipairs(wants) do
        if not o.items[id] then return nil end
        sum = sum + o.items[id]
    end
    return math.min(sum, E.MAX_PRICE)
end

-- The bids on a job, lowest first; the earlier one wins a tie
function M.Bids(job)
    local out = {}
    for _, b in pairs(job.bids) do out[#out + 1] = b end
    -- on my own request also everybody who already sells all of it, at their list price
    if job.me then
        for _, d in pairs(M.offers) do
            local p = listPrice(d, job)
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
    local b = { key = E.MyKey(), name = E.UnitFullName("player"), class = myClass(), price = price, rank = rank, at = time(), me = true, id = job.id }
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

-- The customer picks a bid. It need not be the lowest one.
function M.Accept(bid)
    local j = E.char.job
    if not j then return end
    if bid.listed then
        M.Ask({ who = bid.who, code = j.code, recipe = j.recipe, recipes = j.recipes, price = bid.price }, M.Words(j))
        M.CloseJob()
        return
    end
    if not bid.demo then N.Send(N.Pack("W", j.id, bid.price), bid.addr) end
    addOrder(bid, j.code, bid.price, M.Title(j))
    M.CloseJob()
    if bid.demo then E.Test.Asked(bid) end
end

N.On("W", function(from, f, private)
    local b, j = E.char.bids[from.key], M.jobs[from.key]
    if not private or not b or tostring(b.id) ~= f[2] or not j or j.id ~= b.id or N.Int(f[3], 1, E.MAX_PRICE) ~= b.price then return end
    E.char.bids[from.key] = nil
    M.jobs[from.key] = nil
    lead(from, j.code, j.recipe, b.price, j.class, M.Words(j), true, j.recipes)
    changed()
end)

-- Jobs for one service or "" for all: mine first, then what I can do, newest first
function M.Jobs(code, tokens)
    local out, me = {}, M.MyJob()
    for _, j in pairs(M.jobs) do
        local fits = code == "" or j.code == code
        if fits and tokens and #tokens > 0 then
            local h = j.text:lower()
            for _, w in ipairs(tokens) do fits = fits and h:find(w, 1, true) ~= nil end
            for _, id in ipairs(M.Wants(j)) do fits = fits or S.Match(j.code, id, tokens) end
        end
        if fits then out[#out + 1] = j end
    end
    table.sort(out, function(a, b)
        local x, y = M.CanDo(a), M.CanDo(b)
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
function M.Hide(key)
    E.db.hidden[key] = true
    M.offers[key], M.jobs[key] = nil, nil
    for k, c in pairs(M.chat) do if c.key == key then M.chat[k] = nil end end
    changed()
end

function M.Forget()
    M.offers, M.jobs, M.chat = {}, {}, {}
    changed()
end

local function sweep()
    local now, t, gone = GetTime(), time(), false
    for k, d in pairs(M.offers) do if d.till < now then M.offers[k] = nil; gone = true end end
    for k, j in pairs(M.jobs) do
        -- its owner repeats it at least every seven minutes; silence means logged off
        if j.till < t or (not j.demo and now - j.seen > 900) then M.jobs[k] = nil; E.char.bids[k] = nil; gone = true end
    end
    for k, b in pairs(early) do if now - b.at > 450 then early[k] = nil end end
    for k, c in pairs(M.chat) do if t - c.at > M.CHAT_TIME then M.chat[k] = nil; gone = true end end
    for i = #E.char.orders, 1, -1 do
        if t - E.char.orders[i].at > (E.char.orders[i].state == "taken" and 7200 or 900) then table.remove(E.char.orders, i); gone = true end
    end
    M.MyJob()
    if gone then changed() end
end

E.On("LOGIN", function()
    for i = #E.char.orders, 1, -1 do if E.char.orders[i].demo then table.remove(E.char.orders, i) end end
    C_Timer.NewTicker(15, sweep)
end)
E.On("SWITCH_MARKET", function(on)
    if on then N.Start() else
        N.Send("C")
        C_Timer.After(1, function() if not E.P.market then N.Stop(); M.Forget() end end)
    end
end)
