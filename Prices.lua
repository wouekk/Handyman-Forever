-------------------------------------------------------------------------------
--  Handyman / Prices.lua
--  What a thing usually costs: the median of what different players asked on the
--  market in the last seven days. It is a guide and never blocks a price:
--    * an offer under half of it is marked "unusually low" and gets no top spot;
--    * the order of the market compares prices with it (M.ByPlayer).
--  Every player counts once per thing, with their newest price. Each client only
--  knows what it heard itself, so two players can see slightly different medians.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E

local P = {}
E.Prices = P

P.DAYS = 7
P.ENOUGH = 5            -- so many players before a price is called unusual
P.SOME = 3              -- and before it helps with the order
P.LOW = 0.5
local VOICES, THINGS, NEW = 15, 2000, 120      -- players per thing, things in all, new things from one player a session
local ONE = E.MAX_PRICE + 1                     -- [thing][player] = day * ONE + price, one number to keep the saved file small

local medians, added, things = {}, {}, 0
local function today() return math.floor(time() / 86400) end

-- A price somebody else asks right now. Tips tell nothing.
function P.Heard(code, id, price, who)
    if price <= 0 then return end
    local k, all = code .. id, E.db.prices
    local list = all[k]
    if not list then
        if things >= THINGS or (added[who] or 0) >= NEW then return end
        added[who], things = (added[who] or 0) + 1, things + 1
        list = {}
        all[k] = list
    end
    local v = today() * ONE + price
    if list[who] == v then return end
    if not list[who] then
        local n, old = 0, nil
        for p, w in pairs(list) do
            n = n + 1
            if not old or w < list[old] then old = p end
        end
        if n >= VOICES then
            if math.floor(list[old] / ONE) >= today() then return end
            list[old] = nil
        end
    end
    list[who], medians[k] = v, nil
end

-- The median and how many players it comes from, or nil when fewer than enough
function P.Usual(code, id, enough)
    local k = code .. id
    local m = medians[k]
    if not m then
        local all, from = {}, today() - P.DAYS
        for _, v in pairs(E.db.prices[k] or {}) do
            if math.floor(v / ONE) > from then all[#all + 1] = v % ONE end
        end
        table.sort(all)
        local n = #all
        m = { n, n > 0 and math.floor((all[math.floor((n + 1) / 2)] + all[math.floor(n / 2) + 1]) / 2) or 0 }
        medians[k] = m
    end
    if m[1] >= (enough or P.ENOUGH) then return m[2], m[1] end
end

function P.Unusual(code, id, price)
    local usual = price > 0 and P.Usual(code, id)
    return usual and price < usual * P.LOW or false
end

E.On("LOGIN", function()
    local from = today() - P.DAYS
    things = 0
    for k, list in pairs(E.db.prices) do
        for who, v in pairs(type(list) == "table" and list or {}) do
            if type(v) ~= "number" or math.floor(v / ONE) <= from then list[who] = nil end
        end
        if type(list) ~= "table" or not next(list) then E.db.prices[k] = nil else things = things + 1 end
    end
end)
-- A day later the oldest prices no longer count
E.On("LOGIN", function() E.Every(3600, function() medians = {} end) end)
