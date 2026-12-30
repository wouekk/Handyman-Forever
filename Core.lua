-------------------------------------------------------------------------------
--  Handyman / Core.lua
--  Namespace, secret-value guards, event bus, saved variables, names, money.
--  Globals: Handyman, HandymanDB, SLASH_HANDYMAN1/2. Frames: "Handyman_*".
-------------------------------------------------------------------------------
local ADDON, ns = ...

local E = {}
_G.Handyman = E
ns.E = E

E.VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or "unknown"
E.ADDON = ADDON
E.ISSUES = "https://github.com/wouekk/Handyman-Forever/issues/new"          -- where Report.lua sends bugs

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local format, floor = string.format, math.floor

-------------------------------------------------------------------------------
--  Secret-value guards (12.x engine): test before comparing or joining
-------------------------------------------------------------------------------
function E.Plain(v)
    if type(v) == "nil" then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

function E.Str(v)
    if type(v) ~= "string" then return nil end
    v = E.Plain(v)
    if v == nil or v == "" then return nil end
    return v
end

function E.Num(v)
    if type(v) ~= "number" then return nil end
    return E.Plain(v)
end

-- Calls an API that may be missing or refuse; nil when it does.
function E.Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return unpack(r, 2, table.maxn(r))
end

function E.Print(msg, ...)
    if select("#", ...) > 0 then msg = format(msg, ...) end
    DEFAULT_CHAT_FRAME:AddMessage("|cfff0c869Handy|rman: " .. tostring(msg))
end

-------------------------------------------------------------------------------
--  Event bus
-------------------------------------------------------------------------------
local frame = CreateFrame("Frame", "Handyman_EventFrame")
local handlers, listeners = {}, {}

-- Errors of this session for Report.lua, newest first. Reports are public, so
-- quoted text with a space in it goes: it can be a player's name. So do the
-- names of everybody I deal with, quoted or not.
E.errors = {}
local told
local function known()
    local names = {}
    local function put(v)
        v = E.Str(v)
        if v and #v > 3 then names[#names + 1] = v:lower() end
    end
    local function all(list)
        for _, d in pairs(type(list) == "table" and list or {}) do
            if type(d) == "table" then put(d.addr); put(d.name); put(d.key) end
        end
    end
    put(E.UnitFullName("player"))
    for key in pairs(E.db and E.db.chars or {}) do put(key) end
    all(E.char and E.char.jobs); all(E.char and E.char.orders)
    all(E.Reader and E.Reader.wanted); all(E.Market and E.Market.jobs)
    table.sort(names, function(a, b) return #a > #b end)      -- the name with its server before the name
    return names
end
local function anonymous(text)
    local ok, names = pcall(known)
    for _, n in ipairs(ok and names or {}) do
        local low, from = text:lower(), 1
        local a, b = low:find(n, from, true)
        while a do
            text = text:sub(1, a - 1) .. "..." .. text:sub(b + 1)
            low, from = text:lower(), a + 3
            a, b = low:find(n, from, true)
        end
    end
    return text
end
local function failed(where, err)
    E.lastError = where .. ": " .. tostring(err)
    local text = anonymous(E.lastError):gsub("(['\"])[^'\"\n]* [^'\"\n]*%1", "%1...%1"):gsub("[|%c]", " "):sub(1, 300)
    local e
    for i, x in ipairs(E.errors) do
        if x.text == text then e = table.remove(E.errors, i) break end
    end
    e = e or { text = text, count = 0 }
    e.count, e.at = e.count + 1, time()
    table.insert(E.errors, 1, e)
    E.errors[6] = nil
    if E.P and E.P.debug then
        E.Print("|cffff5555error|r in %s", E.lastError)
    elseif not told then
        told = true
        E.Print("Something went wrong. Type /handy report to send a bug report.")
    end
end

local function run(where, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then failed(where, err) end
end
E.Run = run

-- Timers through run, so that their errors reach the report too
function E.After(sec, fn) C_Timer.After(sec, function() run("timer", fn) end) end
function E.Every(sec, fn) return C_Timer.NewTicker(sec, function() run("ticker", fn) end) end

-- Work that can come in heaps, such as hundreds of chat lines at once when a channel
-- opens: done at once, but only so many milliseconds in one frame. The rest waits for
-- the next frames, always in the order it came.
local BUDGET = 3
local waiting, first, last = {}, 1, 0
local frameAt, spent = nil, 0
local pacer
local function timed(fn, ...)
    local start = debugprofilestop and debugprofilestop() or 0
    run("paced", fn, ...)
    spent = spent + (debugprofilestop and debugprofilestop() or 0) - start
end
local function goOn()
    frameAt, spent = GetTime(), 0
    while first <= last and spent < BUDGET do
        local w = waiting[first]
        waiting[first] = nil
        first = first + 1
        timed(w.fn, unpack(w, 1, w.n))
    end
    if first > last then
        first, last = 1, 0
        pacer:Hide()
    end
end
function E.Paced(fn, ...)
    if frameAt ~= GetTime() then frameAt, spent = GetTime(), 0 end
    if first > last and spent < BUDGET then timed(fn, ...) return end
    last = last + 1
    waiting[last] = { fn = fn, n = select("#", ...), ... }
    if not pacer then
        pacer = CreateFrame("Frame")
        pacer:SetScript("OnUpdate", goOn)
    end
    pacer:Show()
end

function E.RegisterEvent(event, fn)
    if not handlers[event] then
        if C_EventUtils and C_EventUtils.IsEventValid and not E.Call(C_EventUtils.IsEventValid, event) then return end
        if not pcall(frame.RegisterEvent, frame, event) then return end
        handlers[event] = {}
    end
    local list = handlers[event]
    list[#list + 1] = fn
end

frame:SetScript("OnEvent", function(_, event, ...)
    for _, fn in ipairs(handlers[event] or {}) do run(event, fn, ...) end
end)

function E.On(msg, fn)
    listeners[msg] = listeners[msg] or {}
    table.insert(listeners[msg], fn)
end

function E.Fire(msg, ...)
    for _, fn in ipairs(listeners[msg] or {}) do run(msg, fn, ...) end
end

-- At once, or after the fight. The same function waits only once.
local afterCombat = {}
function E.RunOutOfCombat(fn)
    if not InCombatLockdown() then fn() return end
    for _, f in ipairs(afterCombat) do if f == fn then return end end
    afterCombat[#afterCombat + 1] = fn
end
E.RegisterEvent("PLAYER_REGEN_ENABLED", function()
    local list = afterCombat
    afterCombat = {}
    for _, fn in ipairs(list) do run("after combat", fn) end
end)

-------------------------------------------------------------------------------
--  Names. A player on Forever has a first name and a surname. The game writes
--  them with a space or a hyphen between, and sometimes adds "-" and the server
--  the player is on. FullName gives "First Surname" for all of these, so one
--  player has one key. To whisper or invite, use the name as the game gave it.
-------------------------------------------------------------------------------
-- Is this a server and not a surname? Surnames have no digits in them.
local function isServer(part)
    if part:find("%d") then return true end
    local function plain(s) return (s:gsub(" ", ""):lower()) end
    local home = E.Str(E.Call(GetNormalizedRealmName)) or E.Str(E.Call(GetRealmName))
    part = plain(part)
    return part:sub(1, 6) == "camwow" or home ~= nil and part == plain(home)
end

-- Looks at what follows the last hyphen
function E.FullName(name)
    name = E.Str(name)
    local cut = name and name:find("%-[^%-]*$")
    if not cut or cut == 1 or cut == #name then return name end
    local front, rest = name:sub(1, cut - 1), name:sub(cut + 1)
    if front:find(" ") then return front end                    -- both names are in front: a server
    if isServer(rest) then return E.FullName(front) end
    if rest:find(" ") then return name end                      -- a hyphen inside the first name
    return front .. " " .. rest
end

-- A letter outside a to z is several bytes. On some systems %s and %c take one of
-- those for a space (the second half of a Russian "Р"), so the bytes are named here.
local BLANK, CONTROL = "[ \t-\r]+", "[|%z\1-\31\127]"
E.NAME = 90               -- bytes in a full name: two times 12 letters of up to 3, and some room

function E.Key(name)
    name = E.FullName(name)
    return name and name:lower():gsub(BLANK, " ") or nil
end

function E.UnitFullName(unit)
    local first, surname = E.Call(UnitName, unit)
    first, surname = E.Str(first), E.Str(surname)
    if not first or first == UNKNOWNOBJECT then return nil end
    return surname and (first .. " " .. surname) or first
end

-- A name from a key, for players of whom only the key was kept: "ann lee" is Ann Lee
function E.NameOf(key)
    return (key:gsub("%f[^ %z][a-z]", string.upper))
end

function E.MyKey()
    return E.Key(E.UnitFullName("player"))
end

-- The group unit, target or trade partner with this key
function E.UnitFor(key)
    local units = { "target" }
    for i = 1, 4 do units[#units + 1] = "party" .. i end
    if E.Call(IsInRaid) then for i = 1, 40 do units[#units + 1] = "raid" .. i end end
    for _, u in ipairs(units) do
        if E.Key(E.UnitFullName(u)) == key then return u end
    end
end

function E.InGroupWith(key)
    local u = E.UnitFor(key)
    if u and u ~= "target" then return true end
    return u == "target" and (E.Call(UnitInParty, "target") or E.Call(UnitInRaid, "target")) and true or false
end

function E.ClassColor(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 0.93, 0.93, 0.95
end

function E.ClassHex(class)
    local r, g, b = E.ClassColor(class)
    return format("%02x%02x%02x", floor(r * 255 + 0.5), floor(g * 255 + 0.5), floor(b * 255 + 0.5))
end

-- Other players' text is only shown or sent through this: no escape codes
function E.Clean(v, limit)
    v = tostring(v == nil and "" or v):gsub(CONTROL, " "):gsub(BLANK, " "):gsub("^ ", ""):gsub(" $", "")
    if #v > limit then
        v = v:sub(1, limit):gsub("[\192-\255][\128-\191]*$", function(tail)      -- no half letter at the end
            local b = tail:byte()
            return #tail < (b >= 240 and 4 or b >= 224 and 3 or 2) and "" or tail
        end)
    end
    return v
end

-------------------------------------------------------------------------------
--  Money and time
-------------------------------------------------------------------------------
function E.Money(c)
    c = floor(tonumber(c) or 0)
    if c <= 0 then return "0" end
    local g, s, k = floor(c / 10000), floor(c / 100) % 100, c % 100
    local out = {}
    if g > 0 then out[#out + 1] = g .. "g" end
    if s > 0 then out[#out + 1] = s .. "s" end
    if k > 0 then out[#out + 1] = k .. "c" end
    return table.concat(out, " ")
end

function E.PriceText(c)
    if not c or c <= 0 then return "tip" end
    return E.Money(c)
end

E.MAX_PRICE = 99999999    -- 9999g 99s 99c

-- "1g 50s", "1g50", "2.5g", "50s", "3" (gold) -> copper; "" and "tip" -> 0; else nil.
-- "1,000" is a thousand to one player and one to the next, and "1 50" can be
-- 1g 50s or 150g, so both are refused instead of guessed.
function E.ParseMoney(text)
    text = (text or ""):lower()
    if text:find("%d%s+[%d.,]") then return nil end
    text = text:gsub(",", "."):gsub("%s+", "")
    if text == "" or text == "tip" or text == "tips" or text == "free" then return 0 end
    if (text .. " "):find("%.%d%d%d%D") then return nil end
    if text:match("^%d+%.?%d*$") then
        text = text .. "g"
    else      -- a number at the end is the next smaller coin
        text = text:gsub("^(%d+g)(%d%d?)$", "%1%2s"):gsub("^(%d*g?%d+s)(%d%d?)$", "%1%2c")
    end
    local total, rest = 0, text
    for unit, mult in pairs({ g = 10000, s = 100, c = 1 }) do
        local n
        n = rest:match("(%d+%.?%d*)" .. unit)
        if n then
            total = total + floor(tonumber(n) * mult + 0.5)
            rest = rest:gsub("%d+%.?%d*" .. unit, "", 1)
        end
    end
    if rest ~= "" or total > E.MAX_PRICE then return nil end
    return total
end

-- Midnight at the start of the day of t, also on the days the clock changes
function E.Midnight(t)
    local d = date("*t", t or time())
    return time({ year = d.year, month = d.month, day = d.day, hour = 0, min = 0, sec = 0 })
end

function E.Ago(t)
    local d = time() - (t or 0)
    if d < 60 then return "now" end
    if d < 3600 then return floor(d / 60) .. "m" end
    if d < 86400 then return floor(d / 3600) .. "h" end
    return floor(d / 86400) .. "d"
end

-------------------------------------------------------------------------------
--  Chat lines. Only ever called from a click on one of our buttons.
-------------------------------------------------------------------------------
-- true, or false and why: "locked" (the game takes no chat right now), "long"
-- (over 255 bytes, never cut) or "error"
function E.Say(text, chatType, target)
    local fn = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if type(fn) ~= "function" or type(text) ~= "string" then return false, "error" end
    if #text > 255 then return false, "long" end
    if E.Locked() then return false, "locked" end
    if not pcall(fn, text, chatType, nil, target) then return false, "error" end
    return true
end

-- Does the game hold back chat and hidden messages right now?
function E.Locked()
    return C_ChatInfo ~= nil and E.Call(C_ChatInfo.InChatMessagingLockdown) == true
end

function E.Whisper(addr, text) return E.Say(text, "WHISPER", addr) end

function E.Invite(addr)
    local fn = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    return type(fn) == "function" and (pcall(fn, addr)) or false
end

function E.Sound()
    if E.P.sound and SOUNDKIT then
        E.Call(PlaySound, SOUNDKIT.READY_CHECK or SOUNDKIT.TELL_MESSAGE or 8960)
    end
end

-------------------------------------------------------------------------------
--  Saved variables
-------------------------------------------------------------------------------
local DEFAULTS = {
    windowAlpha = 0.96,
    theme = "brown",          -- brown, gray, black or blue (Theme.lua)
    scale = 1,
    euiFont = false,          -- EllesmereUI's font instead of Inter
    sound = true,
    readChat = true,          -- list players asking for my services in public chat
    readWhispers = true,      -- list whispers that ask for a service, or follow an advert
    popups = true,
    autoInvite = false,       -- invite new customers without a click (J.AutoInvite): everybody chooses that for themselves
    market = false,           -- join the live market: everybody chooses that for themselves
    jobPopups = true,         -- pop up posted jobs I can do, and lower bids than mine
    dock = true,              -- the job card sits in the whisper window while that is open
    talk = true,              -- the whisper window comes back when a customer writes
    zone = true,              -- show my zone on the market
    onMap = true,             -- others see my place on their map while I'm open
    mapPins = true,           -- show others on my world map
    miniPins = true,          -- and on my minimap
    partyPins = true,         -- customers in my party on both, wherever they go
    pinScale = 1,             -- how big all these pins are
    offerBar = true,          -- the small bar with Advertise while open
    haveMats = true,          -- the last choice on a request: I bring the materials
    link = true,              -- put my clickable recipe list in the advert
    stayOpen = false,         -- still open for work after a new login
    bar = {}, window = {}, popup = {}, rate = {}, talkWindow = {}, report = {}, advertWindow = {}, adSkip = {}, offerPos = {},
    minimap = { show = true, angle = 160 },
    patronSparkles = true,    -- small gold stars around the badges of Patrons
    debug = false,
}

E.DEFAULTS = DEFAULTS

-- Fills in what is missing, or of another kind than it should be
local function merge(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            merge(dst[k], v)
        elseif type(dst[k]) ~= type(v) then
            dst[k] = v
        end
    end
    return dst
end

local function sub(t, k)
    if type(t[k]) ~= "table" then t[k] = {} end
    return t[k]
end

-- These say since when, so that they can go one day. Up to 0.15.1 they said true, and
-- somebody can go back to that version and return: so this looks at every login.
local function dated(db)
    local now = time()
    local function date(list)
        for k, v in pairs(list) do if type(v) ~= "number" then list[k] = v and now or nil end end
    end
    date(sub(db, "hidden"))
    for code, list in pairs(sub(db, "seen")) do
        if type(list) == "table" then date(list) else db.seen[code] = nil end
    end
end

-- What older versions saved, brought up to date once, one step per version of
-- the saved data. A step must take data of any age and with parts missing.
local VERSION = 4
local STEPS = {
    -- everything up to 0.15.1, which counted as version 2 without steps
    [3] = function(db)
        -- left over from 0.1.0, which could also hire other players
        db.favourites = nil
        local p = sub(db, "profile")
        p.shareZone, p.inviteOnAccept, p.advertIn = nil, nil, nil
        for k, c in pairs(sub(db, "chars")) do
            if type(c) ~= "table" then
                db.chars[k] = nil
            else
                -- one text for every channel, until 0.9.1
                if type(c.advert) == "string" and c.advert ~= "" then
                    local ads = sub(c, "adverts")
                    for _, kind in ipairs({ "trade", "services" }) do
                        ads[kind] = ads[kind] or { text = E.Clean(c.advert, 200), from = "" }
                    end
                end
                -- 0.1.0; Reply sent a ready-made whisper, until 0.11.2; one service, one channel, until 0.6.0
                c.advert, c.mine, c.note, c.reply, c.adFor = nil, nil, nil, nil, nil
                for code, o in pairs(sub(c, "offer")) do
                    if type(o) == "table" then      -- until 0.4.0 a whole profession was on or off
                        o.on, o.text, o.items = nil, nil, type(o.items) == "table" and o.items or {}
                    else
                        c.offer[code] = nil
                    end
                end
            end
        end
    end,
    -- stars gave way to votes (Votes.lua), and nobody opts out any more
    [4] = function(db)
        db.noStars = nil
        sub(db, "profile").rated = nil
        for _, c in pairs(sub(db, "chars")) do if type(c) == "table" then c.wasOut = nil end end
    end,
}

function E.InitDB()
    if type(HandymanDB) ~= "table" then HandymanDB = {} end
    for v = (type(HandymanDB.version) == "number" and HandymanDB.version or 0) + 1, VERSION do
        if STEPS[v] then run("saved data " .. v, STEPS[v], HandymanDB) end
        HandymanDB.version = v
    end
    run("saved data", dated, HandymanDB)
    local db = merge(HandymanDB, {
        version = VERSION, profile = DEFAULTS, chars = {}, history = {}, hidden = {}, users = {}, ratings = {}, seen = {}, prices = {},
        patron = { tips = {}, rank = 0, expiresAt = 0 },       -- what I tipped, and the badge it gave me (Patron.lua)
        ignored = {},         -- { { text, at } }: chat lines that are no customers, without who wrote them (ChatReader.lua)
    })
    for i = #db.ignored, 1, -1 do
        local e = db.ignored[i]
        if type(e) ~= "table" or type(e.text) ~= "string" or type(e.at) ~= "number" then table.remove(db.ignored, i) end
    end
    E.db, E.P = db, db.profile
    local key = E.MyKey() or "?"
    db.chars[key] = merge(db.chars[key] or {}, {
        offer = {},           -- [service code] = { price, items = { [spellID or 0] = { on, price } } }
        recipes = {},         -- [service code] = { [spellID] = name }
        groups = {},          -- [service code] = { [spellID] = the heading it is under }
        jobs = {},            -- work taken on, kept over a /reload
        adverts = {},         -- [channel kind] = { text, from, parts }: my own adverts (Offer.lua)
        oldAdverts = {},      -- [channel kind] = my own text that gave way to a new pick
        open = false,
        adSkip = {},          -- [service code] = true: not in the advert
        orders = {},          -- services I asked others for
        bids = {},            -- [customer key] = my bid on their job
        given = {},           -- ["s:key" or "b:key"] = { [day] = { stars, at } }: votes I gave
        meet = { come = false, fee = 0 },      -- where I meet customers (Places.lua)
    })
    E.char = db.chars[key]
    for _, o in pairs(E.char.offer) do o.items = o.items or {} end
    if E.char.job and E.char.job.demo then E.char.job = nil end
end

-- Never see this player again. Everybody who listens to HIDE clears away their own.
function E.HidePlayer(key)
    if not key or key == E.MyKey() then return end
    -- made-up players only go for now
    if not (E.Test and E.Test.on and key:find("^demo ")) then E.db.hidden[key] = time() end
    E.Fire("HIDE", key)
end

E.RegisterEvent("PLAYER_LOGIN", function()
    E.InitDB()
    E.Fire("LOGIN")
end)

E.RegisterEvent("PLAYER_ENTERING_WORLD", function(isLogin)
    if isLogin and E.char and not E.P.stayOpen then E.char.open = false end
    E.Fire("WORLD", isLogin)
end)

-------------------------------------------------------------------------------
--  Slash commands
-------------------------------------------------------------------------------
SLASH_HANDYMAN1 = "/handyman"
SLASH_HANDYMAN2 = "/handy"
SlashCmdList["HANDYMAN"] = function(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    if cmd == "" then
        E.UI.Toggle()
    elseif cmd == "open" or cmd == "close" then
        E.Offer.SetOpen(cmd == "open")
    elseif cmd == "post" or cmd == "ad" then
        E.Offer.Advertise()
    elseif cmd == "bar" then
        E.Offer.ShowBar(not E.P.offerBar)
        E.Print(E.P.offerBar and "The offer bar shows while you are open." or "The offer bar is hidden.")
    elseif cmd == "report" then
        E.Report.Open()
    elseif cmd == "test" then
        local what, rank = rest:lower():match("^(%S*)%s*(%S*)$")
        if what == "patron" then E.Test.Patron(tonumber(rank)) else E.Test.Run(what == "clear") end
    elseif cmd == "status" then
        E.Print("%s, %s, %d service(s) offered, market %s with %d other(s)%s", E.VERSION, E.char.open and "open" or "closed",
            #E.Services.Offered(), E.Net.state, E.Market.Players(),
            E.lastError and (", last error: " .. E.lastError) or "")
    else
        E.Print("/handy, /handy post, /handy open, /handy close, /handy bar, /handy status, /handy report, /handy test, /handy test patron 1, /handy test patron 2, /handy test clear")
    end
end
