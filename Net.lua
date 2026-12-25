-------------------------------------------------------------------------------
--  Handyman / Net.lua
--  Hidden messages between Handyman users: one chat channel that every client
--  joins, and hidden whispers. Nothing here shows up in anybody's chat.
--    * Everything goes through one queue, under the game's limit of ten
--      messages and then one a second. A held or throttled message is retried.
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
local whispered = {}
N.state = "off"                   -- off, joining, live, refused, full

local function setState(s)
    if N.state ~= s then N.state = s; E.Fire("MARKET") end
end

function N.IsOurs(name) return name ~= nil and name:find("^HandymanMarket") ~= nil end

local function channel()
    local id = E.Num(E.Call(GetChannelName, N.NAMES[slot]))
    return id and id > 0 and id or nil
end

-------------------------------------------------------------------------------
--  Sending
-------------------------------------------------------------------------------
local function locked()
    return C_ChatInfo and E.Call(C_ChatInfo.InChatMessagingLockdown) == true
end

local function pump()
    local now = GetTime()
    tokens = math.min(BURST, tokens + (now - filled) * RATE)
    filled = now
    while queue[1] and tokens >= 1 and not locked() do
        local m = table.remove(queue, 1)
        local id = m.to or channel()
        if id then
            tokens = tokens - 1
            if m.to then whispered[E.Key(m.to) or ""] = now end
            local r = E.Call(C_ChatInfo.SendAddonMessage, N.PREFIX, m.text, m.to and "WHISPER" or "CHANNEL", id)
            if r == 3 or r == 8 or r == 11 then              -- too fast, or held back by the game
                m.tries = (m.tries or 0) + 1
                if m.tries < 20 then table.insert(queue, 1, m) end
                tokens = -2
            elseif r == 12 and m.to then
                E.Fire("GONE", E.Key(m.to))
            elseif r == 4 or r == 7 then
                if not m.to then setState("refused") end
            end
        end
    end
    if queue[1] then C_Timer.After(1.3, pump) else ticking = false end
end

-- to: a player's address, or nil for everybody. key: a newer message with the
-- same key takes the place of one that still waits.
function N.Send(text, to, key)
    if #text > N.MAX or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    if not to and not wanted then return end
    if key then
        for _, m in ipairs(queue) do
            if m.key == key and m.to == to then m.text = text return end
        end
    end
    if #queue >= QUEUE then return end
    queue[#queue + 1] = { text = text, to = to, key = key }
    if not ticking then
        ticking = true
        C_Timer.After(0.1, pump)
    end
end

-- At once, for a last word at logout
function N.Now(text)
    local id = channel()
    if id and not locked() then E.Call(C_ChatInfo.SendAddonMessage, N.PREFIX, text, "CHANNEL", id) end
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

E.RegisterEvent("CHAT_MSG_ADDON", function(prefix, text, how, sender)
    if E.Str(prefix) ~= N.PREFIX or not E.char then return end
    text, how, sender = E.Str(text), E.Str(how), E.Str(sender)
    local key = E.Key(sender)
    if not text or not key or (how ~= "CHANNEL" and how ~= "WHISPER") then return end
    if key == E.MyKey() then
        if how == "CHANNEL" then setState("live") end       -- my own message came back
        return
    end
    -- off the market only one thing gets in: somebody who wants no stars
    if E.db.hidden[key] or not (wanted or text:find("^Z~")) then return end
    -- one player can't flood the rest
    local h, now = heardFrom[key], GetTime()
    if not h or now - h.at > 10 then h = { at = now, n = 0 }; heardFrom[key] = h end
    h.n = h.n + 1
    if h.n > 30 then return end
    local f = N.Split(text, "~")
    local fn = handlers[f[1]]
    if fn then E.db.users[key] = time() end        -- their Handyman talked to mine
    if fn then fn({ key = key, addr = sender, name = E.Clean(E.FullName(sender), 40) }, f, how == "WHISPER") end
end)

-- "No player named X is currently playing" after one of our hidden whispers
local gone
local function isOurs(_, _, text)
    text = E.Str(text)
    if not text or not ERR_CHAT_PLAYER_NOT_FOUND_S then return false end
    gone = gone or "^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%s", "(.+)", 1) .. "$"
    local key = E.Key(text:match(gone))
    return key ~= nil and whispered[key] ~= nil and GetTime() - whispered[key] < 10
end
E.RegisterEvent("CHAT_MSG_SYSTEM", function(text)
    if isOurs(nil, nil, text) then E.Fire("GONE", E.Key(E.Str(text):match(gone))) end
end)

-------------------------------------------------------------------------------
--  The channel
-------------------------------------------------------------------------------
local function watch(try)
    if not wanted or try ~= tried then return end
    if channel() then
        E.Fire("ONLINE")
        -- my own hello never came back: the game takes no hidden messages from me
        C_Timer.After(25, function() if try == tried and N.state == "joining" then setState("refused") end end)
    elseif slot < #N.NAMES then
        slot = slot + 1
        N.Join()
    else
        slot = 1
        local n = select("#", E.Call(GetChannelList)) / 3
        setState(n >= 9 and "full" or "refused")
    end
end

function N.Join()
    if not wanted then return end
    tried = tried + 1
    setState("joining")
    E.Call(C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix, N.PREFIX)
    if not channel() then E.Call(JoinTemporaryChannel or JoinChannelByName, N.NAMES[slot]) end
    local try = tried
    C_Timer.After(4, function() watch(try) end)
end

function N.Start()
    wanted = true
    N.Join()
end

function N.Stop()
    wanted = false
    queue = {}
    for _, name in ipairs(N.NAMES) do
        if (E.Num(E.Call(GetChannelName, name)) or 0) > 0 then E.Call(LeaveChannelByName, name) end
    end
    setState("off")
end

E.On("LOGIN", function()
    filled = GetTime()
    E.Call(C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix, N.PREFIX)
    local add = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
    E.Call(add, "CHAT_MSG_SYSTEM", isOurs)
    -- late enough that General and Trade keep their usual numbers
    C_Timer.After(10, function() if E.P.market then N.Start() end end)
    C_Timer.NewTicker(60, function()
        local now = GetTime()
        for k, h in pairs(heardFrom) do if now - h.at > 60 then heardFrom[k] = nil end end
        for k, t in pairs(whispered) do if now - t > 60 then whispered[k] = nil end end
        if wanted and not channel() then N.Join() end       -- dropped, or a slot came free
    end)
end)
