-------------------------------------------------------------------------------
--  Handyman / Net.lua
--  Hidden messages between Handyman users: one chat channel that every client
--  joins, and hidden whispers. Nothing here shows up in anybody's chat.
--    * Everything goes through one queue, under the game's limit of ten
--      messages and then one a second. A held or throttled message is retried.
--      Answers between two players go first, offers and stars last.
--    * The game says who sent a message, so nobody can speak for another.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E

local N = {}
E.Net = N

N.PREFIX = "Handyman2"        -- goes up whenever the fields of a message change
N.NAMES = { "HandymanMarket", "HandymanMarketB", "HandymanMarketC" }
N.MAX = 250                       -- bytes in one message; the game takes 255
local BURST, RATE, QUEUE = 6, 0.8, 120

local slot, wanted, tried = 1, false, 0
local queue, tokens, filled, ticking = {}, BURST, 0, false
local handlers, heardFrom = {}, {}
local whispered, byHand = {}, {}
N.state = "off"                   -- off, joining, live, refused, full

local function setState(s)
    if N.state ~= s then N.state = s; E.Fire("MARKET") end
end

function N.IsOurs(name) return name ~= nil and name:find("^HandymanMarket") ~= nil end

-- The first of our channels that I'm in: its number, and its place in N.NAMES
local function channel()
    for i, name in ipairs(N.NAMES) do
        local id = E.Num(E.Call(GetChannelName, name))
        if id and id > 0 then return id, i end
    end
end

-------------------------------------------------------------------------------
--  Sending
-------------------------------------------------------------------------------
-- 1: an answer somebody waits for. 2: news for everybody. 3: offers, stars and
-- all that newcomers are told, which comes again anyway.
local ANSWER, BULK = { W = 1, A = 1, Y = 1, N = 1, F = 1, K = 1 }, { O = 3, R = 3, P = 3 }
local function rank(text, to)
    local kind = text:match("^[^~]*")
    if to then return ANSWER[kind] or kind == "Z" and 2 or 3 end
    return BULK[kind] or 2
end

-- Behind the others of its rank, or in front of them when it goes again
local function put(m, again)
    local i = 1
    while queue[i] and (queue[i].rank < m.rank or not again and queue[i].rank == m.rank) do i = i + 1 end
    table.insert(queue, i, m)
end

local function transmit(text, to, id)
    return E.Call(C_ChatInfo.SendAddonMessage, N.PREFIX, text, to and "WHISPER" or "CHANNEL", to or id)
end

-- The next one that can go: without a channel only whispers, and none that failed
-- a moment ago. What waits for a channel for two minutes is no news any more.
local function take(id, now)
    local i = 1
    while queue[i] do
        local m = queue[i]
        if not m.to and not id and now - m.at > 120 then
            table.remove(queue, i)
        elseif (m.to or id) and now >= (m.wait or 0) then
            return table.remove(queue, i)
        else
            i = i + 1
        end
    end
end

local function pump()
    local now = GetTime()
    tokens = math.min(BURST, tokens + (now - filled) * RATE)
    filled = now
    while queue[1] and tokens >= 1 and not E.Locked() do
        local id = channel()
        local m = take(id, now)
        if not m then break end
        tokens = tokens - 1
        if m.to then whispered[E.Key(m.to) or ""] = now end
        local r = transmit(m.text, m.to, id)
        m.tries = (m.tries or 0) + 1
        if r == 3 or r == 8 or r == 11 then              -- too fast, or held back by the game
            if m.tries < 20 then put(m, true) end
            tokens = -2
        elseif r == 12 and m.to then
            E.Fire("GONE", E.Key(m.to))
        elseif r == 9 or r == 7 and not m.to then        -- failed for no reason of ours: a few more times
            if m.tries < 5 then m.wait = now + 2 * m.tries; put(m, true)
            elseif r == 7 then setState("refused") end
        elseif r == 4 and not m.to then
            setState("refused")
        end
    end
    if queue[1] then E.After(1.3, pump) else ticking = false end
end

-- Takes waiting messages back: those whose key starts with this, for one address,
-- for everybody (to = nil), or all whispers (to = "*")
function N.Drop(key, to)
    for i = #queue, 1, -1 do
        local m = queue[i]
        if m.key and m.key:sub(1, #key) == key and (m.to == to or to == "*" and m.to) then table.remove(queue, i) end
    end
end

-- to: a player's address, or nil for everybody. key: a newer message with the
-- same key takes the place of one that still waits.
function N.Send(text, to, key)
    if #text > N.MAX or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    if not to and not wanted then return end
    local m = { text = text, to = to, key = key, rank = rank(text, to), at = GetTime() }
    -- news for everybody overtakes what newcomers are told: the old word must not come after it
    if text == "C" then for _, k in ipairs({ "O", "P" }) do N.Drop(k); N.Drop(k, "*") end
    elseif key and not to and m.rank == 2 then
        for i = #queue, 1, -1 do if queue[i].key == key and queue[i].to then table.remove(queue, i) end end
    end
    if key then
        for _, q in ipairs(queue) do
            if q.key == key and q.to == to then q.text, q.at = text, m.at return end
        end
    end
    if #queue >= QUEUE then           -- full: the last of the offers and stars makes room
        if m.rank == 3 or queue[#queue].rank < 3 then return end
        table.remove(queue)
    end
    put(m)
    if not ticking then
        ticking = true
        E.After(0.1, pump)
    end
end

-- At once, past the queue, for a last word. True when the game took it.
function N.Now(text)
    local id = channel()
    return id ~= nil and not E.Locked() and transmit(text, nil, id) == 0
end

-- I'm about to whisper this player myself: should the game say that they are not
-- there, that line is meant for me and stays
function N.Manual(key)
    whispered[key], byHand[key] = nil, GetTime()
end

-------------------------------------------------------------------------------
--  Fields: joined with ~, lists inside a field with ^ and =
-------------------------------------------------------------------------------
function N.Word(v, limit) return (E.Clean(v, limit):gsub("[~%^=]", " ")) end
function N.Pack(...)
    local t = { ... }
    for i = 1, #t do t[i] = tostring(t[i]) end
    return table.concat(t, "~")
end
function N.Split(text, sep)
    local out = {}
    for v in (text .. sep):gmatch("([^%" .. sep .. "]*)%" .. sep) do out[#out + 1] = v end
    return out
end
-- A whole number between lo and hi, or nil
function N.Int(v, lo, hi)
    v = v and v:match("^%d+$") and tonumber(v)
    return v and v >= lo and v <= hi and v or nil
end

-------------------------------------------------------------------------------
--  Receiving: N.On("O", function(from, fields, private) end)
--  from = { key, addr, name }
-------------------------------------------------------------------------------
function N.On(kind, fn) handlers[kind] = fn end

local function received(text, how, sender)
    text, how, sender = E.Str(text), E.Str(how), E.Str(sender)
    local key = E.Key(sender)
    if not text or not key or (how ~= "CHANNEL" and how ~= "WHISPER") then return end
    if key == E.MyKey() then
        -- my own message came back. After "refused" I still have to say what I missed.
        if how == "CHANNEL" and wanted then
            local late = N.state == "refused"
            setState("live")
            if late then E.Fire("ONLINE") end
        end
        return
    end
    -- off the market only one thing gets in: somebody who wants no stars. Just after
    -- a /reload I'm on it already, though not in the channel yet.
    if E.db.hidden[key] or not (wanted or E.P.market or text:find("^Z~")) then return end
    -- one player can't flood the rest
    local h, now = heardFrom[key], GetTime()
    if not h or now - h.at > 10 then h = { at = now, n = 0 }; heardFrom[key] = h end
    h.n = h.n + 1
    if h.n > 30 then return end
    local f = N.Split(text, "~")
    local fn = handlers[f[1]]
    if fn then E.db.users[key] = time() end        -- their Handyman talked to mine
    if fn then fn({ key = key, addr = sender, name = E.Clean(E.FullName(sender), E.NAME) }, f, how == "WHISPER") end
end
E.RegisterEvent("CHAT_MSG_ADDON", function(prefix, text, how, sender)
    if E.Str(prefix) == N.PREFIX and E.char then E.Paced(received, text, how, sender) end
end)

-- "No player named X is currently playing". After one of our hidden whispers the
-- line stays out of the chat; whoever caused it, that player is gone.
local gone
local function missing(text)
    text = E.Str(text)
    if not text or not ERR_CHAT_PLAYER_NOT_FOUND_S then return nil end
    gone = gone or "^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%s", "(.+)", 1) .. "$"
    return E.Key(text:match(gone))
end
local function isOurs(_, _, text)
    local key, now = missing(text), GetTime()
    return key ~= nil and whispered[key] ~= nil and now - whispered[key] < 10
        and not (byHand[key] and now - byHand[key] < 10)
end
E.RegisterEvent("CHAT_MSG_SYSTEM", function(text)
    local key = E.char and missing(text)
    if key then E.Fire("GONE", key) end
end)

-------------------------------------------------------------------------------
--  The channel
-------------------------------------------------------------------------------
local WAIT = 12               -- seconds the game gets to let me into a channel
local looked = -60            -- when I last looked whether it did

-- No room for one more channel? The number counts the game's own ones too.
local function full()
    local n, max = E.Num(E.Call(C_ChatInfo and C_ChatInfo.GetNumActiveChannels)), nil
    if type(Constants) == "table" and type(Constants.ChatFrameConstants) == "table" then
        max = E.Num(Constants.ChatFrameConstants.MaxChatChannels)
    end
    return n ~= nil and max ~= nil and n >= max
end

-- One channel is enough: the first one, where the others are
local function leaveSpare()
    local _, at = channel()
    for i, name in ipairs(N.NAMES) do
        if at and i > at and (E.Num(E.Call(GetChannelName, name)) or 0) > 0 then E.Call(LeaveChannelByName, name) end
    end
end

-- On a spare channel while the others are on the main one: every ten minutes I ask
-- for the main one again, three times at most: the game may ask for a password
local asked, asks = 0, 0
local function home()
    local _, at = channel()
    if at == 1 or N.state ~= "live" or full() or asks >= 3 or GetTime() - asked < 600 then return end
    asked, asks = GetTime(), asks + 1
    E.Call(JoinTemporaryChannel or JoinChannelByName, N.NAMES[1])
    E.After(10, function()
        local _, now = channel()
        if wanted and now == 1 then N.Join() end          -- there it is: say hello again
    end)
end

function N.Join()
    if not wanted then return end
    tried = tried + 1
    local try, waited = tried, 0
    if not channel() and full() then setState("full") return end
    setState("joining")
    E.Call(C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix, N.PREFIX)
    if not channel() then E.Call(JoinTemporaryChannel or JoinChannelByName, N.NAMES[slot]) end
    local function look()
        if not wanted or try ~= tried then return end
        looked = GetTime()
        if channel() then
            slot = 1
            leaveSpare()
            E.Fire("ONLINE")
            -- my own hello never came back: the game takes no hidden messages from me
            E.After(25, function() if try == tried and N.state == "joining" then setState("refused") end end)
            return
        end
        waited = waited + 1
        if waited < WAIT then
            E.After(1, look)
        elseif slot < #N.NAMES then
            slot = slot + 1
            N.Join()
        else
            slot = 1
            setState(full() and "full" or "refused")
        end
    end
    E.After(1, look)
end

function N.Start()
    wanted, slot = true, 1
    N.Join()
end

local function stop()
    wanted = false
    -- answers I owe somebody still go
    for i = #queue, 1, -1 do
        if not queue[i].to or queue[i].rank == 3 then table.remove(queue, i) end
    end
    for _, name in ipairs(N.NAMES) do
        if (E.Num(E.Call(GetChannelName, name)) or 0) > 0 then E.Call(LeaveChannelByName, name) end
    end
    setState("off")
end
function N.Stop() tried = tried + 1; stop() end

-- Off the market with some last words, then done(). They go at once; one the game
-- holds back gets a few seconds more.
function N.Leave(words, done)
    tried = tried + 1
    local try, at, live = tried, GetTime(), N.state == "live"
    local function go()
        if try ~= tried then return end          -- back on the market meanwhile
        while words[1] and live and N.Now(words[1]) do table.remove(words, 1) end
        if words[1] and live and GetTime() - at < 8 then E.After(1, go) return end
        stop()
        done()
    end
    for i = #queue, 1, -1 do if not queue[i].to then table.remove(queue, i) end end
    go()
end

E.On("LOGIN", function()
    filled = GetTime()
    E.Call(C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix, N.PREFIX)
    local add = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
    E.Call(add, "CHAT_MSG_SYSTEM", isOurs)
    -- late enough that General and Trade keep their usual numbers
    E.After(10, function() if E.P.market and not wanted then N.Start() end end)
    E.Every(60, function()
        local now = GetTime()
        for k, h in pairs(heardFrom) do if now - h.at > 60 then heardFrom[k] = nil end end
        for _, list in ipairs({ whispered, byHand }) do
            for k, t in pairs(list) do if now - t > 60 then list[k] = nil end end
        end
        if not wanted then return end
        if not channel() then
            if now - looked > 3 then N.Join() end       -- dropped, or a slot came free
        else
            home()
            leaveSpare()
            -- in the channel and still not heard: "!" means nothing to anybody, but
            -- when it comes back to me I'm live after all
            if N.state ~= "live" then N.Send("!", nil, "!") end
        end
    end)
end)
