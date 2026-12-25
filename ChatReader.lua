-------------------------------------------------------------------------------
--  Handyman / ChatReader.lua
--  Reads public chat for "LF enchanter" lines and whispers for customers, so
--  anybody can become one without having Handyman. Reads only: nothing here
--  sends anything. Reader.Classify is pure and is what the tests exercise.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E
local S = E.Services

local R = {}
E.Reader = R

R.KEEP = 900          -- seconds a line stays listed
R.MAX = 60
R.wanted = {}         -- [key/code] = { key, addr, name, class, code, text, at, whisper }

-------------------------------------------------------------------------------
--  Words
-------------------------------------------------------------------------------
local WORDS = {
    en = "enchanter enchanters enchanting enchant enchants chant chants chanter ench",
    ta = "tailor tailors tailoring",
    lo = "lockpick lockpicks lockpicking lockpicker lockpickers lockpicked locksmith",
    bs = "blacksmith blacksmiths blacksmithing bs",
    lw = "leatherworker leatherworkers leatherworking lw",
    al = "alchemist alchemists alchemy alch transmute transmutes xmute xmutes",
    eg = "engineer engineers engineering engi",
    sm = "smelt smelter smelting smelts",
    ck = "cook cooks cooking chef",
    po = "portal portals port ports",
    su = "summon summons summoning",
}
local PHRASES = {
    { "lo", "lock pick" }, { "lo", "pick lock" }, { "lo", "pick locks" }, { "lo", "pick my lock" },
    { "fa", "first aid" }, { "fw", "mage food" }, { "fw", "mage water" }, { "fw", "food and water" },
    { "fw", "food water" }, { "fw", "water and food" }, { "fw", "conjured food" }, { "fw", "conjured water" },
    { "fw", "conjure water" }, { "fw", "conjure food" },
}
local TRAVEL = { tp = "po", teleport = "po" }          -- in whispers only
local WORD = {}
for code, list in pairs(WORDS) do for w in list:gmatch("%S+") do WORD[w] = code end end

local function set(list)
    local t = {}
    for w in list:gmatch("%S+") do t[w] = true end
    return t
end
local BUY = set("wtb lf iso need needs needing buying anyone any someone want paying looking lfs")
local SELL = set("wts selling lfw offering offer sell wtsell w2s providing")
local GROUP = set("lfm lf1m lf2m lf3m lf4m lfg tank healer heals dps recruiting recruit guild raid dungeon boost")
-- after a service word these make it goods, not a service
local GOODS = set("mats mat materials rod rods recipe recipes formula pattern patterns plans schematic schematics dust trainer trainers leveling levelling quest book manual bag bags")

local function flat(text)
    return " " .. text:lower():gsub("[^%w\128-\255]+", " ") .. " "
end

-- Splits a chat line into its own words and the service its craft links name.
-- Item links are taken out: "WTS [Enchanting Rod]" sells an item.
local function strip(text)
    local linkCode, craft
    text = text:gsub("|H(%a+):([^|]*)|h%[?(.-)%]?|h", function(kind, data, name)
        if kind == "enchant" then
            craft = name:gsub("^[^:]+: ", "")
            if name:lower():find("^enchant") or name:lower():find("enchanting") then linkCode = linkCode or "en" end
            return " "
        elseif kind == "trade" then
            local line = tonumber(data:match(":(%d+)$"))
            linkCode = linkCode or (line and S.byLine[line] and S.byLine[line].code)
            return " " .. name .. " "
        elseif kind == "spell" then
            return " " .. name .. " "
        end
        return " "
    end)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|c[%w_]+:", ""):gsub("|[rR]", ""):gsub("|T.-|t", ""):gsub("|A.-|a", "")
    return text, linkCode, craft
end

-- The localized profession names of this client count too
local function localWords()
    for _, s in ipairs(S.list) do
        local n = s.line and S.SpellName(s.cast)
        n = n and n:lower()
        if n and not n:find("%s") and not WORD[n] then WORD[n] = s.code end
    end
end

-------------------------------------------------------------------------------
--  "buy" | "sell", service code, craft name from a link; nil when unsure
-------------------------------------------------------------------------------
function R.Classify(raw)
    local text, code, craft = strip(raw)
    local low = flat(text)
    local words, side, group = {}, nil, false
    for w in low:gmatch("%S+") do words[#words + 1] = w end
    for i, w in ipairs(words) do
        if GROUP[w] then group = true end
        if not side then
            if SELL[w] then side = "sell"
            elseif BUY[w] then side = "buy" end
        elseif side == "buy" and (w == "wts" or w == "lfw") then
            side = "sell"        -- "Need a port? WTS portals"
        end
        if w == "looking" and words[i + 1] == "for" and words[i + 2] == "work" then side = "sell" end
        if w == "lf" and words[i + 1] == "work" then side = "sell" end
    end
    if low:find(" your mats ", 1, true) or low:find(" ur mats ", 1, true) then side = "sell" end
    if not side then return nil end

    if not code then
        for _, p in ipairs(PHRASES) do
            if low:find(" " .. p[2] .. " ", 1, true) then code = p[1] break end
        end
    end
    if not code then
        -- boxes: only with a word for opening them
        if low:find(" lockbox", 1, true) or low:find(" junkbox", 1, true) or low:find(" locked box", 1, true) then
            for _, w in ipairs(words) do
                if w == "open" or w == "opened" or w == "opening" or w == "unlock" or w == "unlocked" or w == "unlocking"
                    or w == "pick" or w == "picked" or w == "rogue" then code = "lo" break end
            end
        end
    end
    if not code then
        for i, w in ipairs(words) do
            local c = WORD[w]
            if c and not GOODS[words[i + 1] or ""] and not (c == "po" and words[i - 1] == "menethil") then
                code = c
                break
            end
        end
    end
    if not code or group then return nil end
    return side, code, craft
end

-------------------------------------------------------------------------------
--  Listening
-------------------------------------------------------------------------------
local function prune(list)
    local n, oldest, oldKey = 0, math.huge, nil
    for k, e in pairs(list) do
        if time() - e.at > R.KEEP then
            list[k] = nil
        else
            n = n + 1
            if e.at < oldest then oldest, oldKey = e.at, k end
        end
    end
    if n > R.MAX then list[oldKey] = nil end
end

-- A portal wish goes to the mage who only offers the visit
local function route(code) return code == "po" and not S.Offers("po") and S.Offers("tp") and "tp" or code end

-- The service a whisper is about: a service word, or a recipe of mine it names
function R.ServiceIn(text)
    local plain, code = strip(text)
    local low = flat(plain)
    for _, p in ipairs(PHRASES) do
        if not code and low:find(" " .. p[2] .. " ", 1, true) then code = p[1] end
    end
    if not code then
        for w in low:gmatch("%S+") do code = code or WORD[w] or TRAVEL[w] end
    end
    -- "can I tp to you": a visit, or a portal? That is for me to ask.
    if code == "po" then
        for w, who in low:gmatch("(%S+) to (%S+)") do
            if (WORD[w] == "po" or TRAVEL[w]) and (who == "you" or who == "u" or who == "me") then return nil end
        end
    end
    if not code and (low:find("lockbox", 1, true) or low:find("junkbox", 1, true)) then code = "lo" end
    code = route(code)
    if code then return S.Offers(code) and code or nil end
    for _, s in ipairs(S.Offered()) do
        if S.Guess(s.code, plain) then return s.code end
    end
end

local function classOf(guid)
    guid = E.Str(guid)
    if not guid then return nil end
    local _, c = E.Call(GetPlayerInfoByGUID, guid)
    return E.Str(c)
end

local function add(text, sender, guid, code, craft, whisper, unclear)
    local key, class = E.Key(sender), classOf(guid)
    local id = key .. "/" .. code
    local old = R.wanted[id]
    local plain = E.Clean((strip(text)), 160)
    if craft then plain = plain .. " (" .. craft .. ")" end
    local guess, recipe
    if not unclear then guess, recipe = S.Guess(code, (craft or "") .. " " .. plain) end
    -- chat that asks for something I can make but switched off is not for me
    if recipe and not whisper and not S.IsOn(code, recipe) and not S.IsOn(code, 0) then return end
    local row = {
        id = id, key = key, addr = sender, name = E.FullName(sender), class = class, code = code, text = plain,
        at = time(), guess = guess, recipe = recipe, whisper = whisper or (old and old.whisper), unclear = unclear,
    }
    R.wanted[id] = row
    prune(R.wanted)
    E.Fire("LEAD", row, old == nil)
end

-- sender's key, or nil for myself, hidden players and values kept secret
local function from(text, sender)
    text, sender = E.Str(text), E.Str(sender)
    local key = E.char and text and E.Key(sender)
    if not key or key == E.MyKey() or E.db.hidden[key] then return nil end
    return key, text, sender
end

function R.Heard(text, sender, guid)
    if not (E.P and E.P.readChat) then return end
    local key
    key, text, sender = from(text, sender)
    if not key then return end
    local side, code, craft = R.Classify(text)
    if side == "buy" then code = route(code) end
    if side == "buy" and S.Offers(code) then add(text, sender, guid, code, craft)
    elseif side == "sell" and code then
        local plain = E.Clean((strip(text)), 120)
        E.Market.SeenSelling(key, sender, classOf(guid), code, craft and (plain .. " (" .. craft .. ")") or plain)
    end
end

-- While open: a whisper that names a service of mine, or any first whisper in
-- the ten minutes after an advert.
function R.Whispered(text, sender, guid)
    if not (E.P and E.P.readWhispers and E.char and E.char.open) then return end
    local key
    key, text, sender = from(text, sender)
    local job = key and E.Jobs.Find(key)
    if job and not job.unclear then E.Jobs.HearPlace(job, text) end
    if not key or job and not job.unclear then return end
    local _, _, craft = strip(text)
    local code = R.ServiceIn(text)
    if job then
        if code then E.Jobs.Clear(job, code, E.Clean((strip(text)), 160)) end
        return
    end
    for _, row in pairs(R.wanted) do
        if row.key == key and row.whisper then
            if row.unclear and code then          -- now they say what it is
                row.unclear, row.code, row.text = nil, code, E.Clean((strip(text)), 160)
                row.guess, row.recipe = S.Guess(code, (craft or "") .. " " .. row.text)
                E.Fire("LEAD", row, false)
            end
            return
        end
    end
    local unclear
    if not code and E.Offer.JustAdvertised() then
        local first = S.Offered()[1]
        code, unclear = first and first.code, true
    end
    if code then add(text, sender, guid, code, craft, true, unclear) end
end
E.RegisterEvent("CHAT_MSG_WHISPER", function(text, sender, _, _, _, _, _, _, _, _, _, guid) R.Whispered(text, sender, guid) end)

for _, ev in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_SAY", "CHAT_MSG_YELL" }) do
    E.RegisterEvent(ev, function(text, sender, _, _, _, _, _, _, _, _, _, guid) R.Heard(text, sender, guid) end)
end

-- A customer who asked on the market, or whose job I won
function R.FromMarket(row)
    R.wanted[row.id] = row
    E.Fire("LEAD", row, true)
end

function R.Drop(row, taken)
    R.wanted[row.id] = nil
    if row.market and not taken and not row.demo then E.Net.Send("N", row.addr) end
    E.Fire("LEAD")
end

function R.Hide(row)
    E.db.hidden[row.key] = true
    for id, r in pairs(R.wanted) do if r.key == row.key then R.wanted[id] = nil end end
    E.Fire("LEAD")
end

E.On("LOGIN", function()
    localWords()
    C_Timer.NewTicker(30, function()
        prune(R.wanted)
        E.Fire("LEAD")
    end)
end)
