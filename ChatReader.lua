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
R.SKIP = 900          -- seconds a player I skipped stays away with the same wish in chat
R.wanted = {}         -- [key/code] = { key, addr, name, class, code, text, at, whisper }; one table per wish, changed in place

-------------------------------------------------------------------------------
--  Words. All of them as S.Flat writes them: small, without accents. The
--  service words themselves are in Services.lua.
-------------------------------------------------------------------------------
local set, WORD = S.Set, S.WORD
-- Several words that are one: { service, phrase, craft = the work and not the person }
local PHRASES = {
    { "lo", "lock pick" }, { "lo", "lock picking" }, { "lo", "pick lock" }, { "lo", "pick locks" }, { "lo", "pick my lock" },
    { "fa", "first aid", true },
    { "fw", "mage food" }, { "fw", "mage water" }, { "fw", "food and water" }, { "fw", "food water" }, { "fw", "water and food" },
    { "fw", "conjured food" }, { "fw", "conjured water" }, { "fw", "conjure water" }, { "fw", "conjure food" },
}
for _, c in ipairs(E.Stations.list) do
    for _, w in ipairs(c.say or {}) do
        if w:find(" ", 1, true) then PHRASES[#PHRASES + 1] = { "st", w, true }; PHRASES[#PHRASES + 1] = { "st", w .. "s", true } end
    end
end
local TRAVEL = set("tp teleport teleports")            -- in chat only with a city to go to
local BUY = set([[wtb w2b lf iso need needs needing needed wanted buying want paying pay looking lfs]])
local SELL = set([[wts selling lfw offering offer sell wtsell w2s providing]])
-- these ask too, but only where nothing else says who wants what
local ASK = set("anyone any someone anybody somebody tipping")
local GROUP = set("lfm lfg recruiting recruit recruits recruitment raiders members")
-- raid talk, unless the service is what they ask for: "LF port to IF for raid"
local PARTY = set("tank tanks healer healers heals dps guild raid raids dungeon dungeons boost boosts")

-- The one who does it. "LF enchanter, mats ready" is a customer, "WTS enchanting mats" sells dust.
local PERSON = set([[enchanter enchanters chanter chanters disenchanter disenchanters tailor tailors lockpicker lockpickers locksmith
    blacksmith blacksmiths leatherworker leatherworkers alchemist alchemists engineer engineers smelter cook cooks chef hmlw]])
-- a person where somebody asks for one, else the craft
local EITHER = set("ench alch bs smith lw engi")
local LEAD = set("lf lfs wtb w2b need needs iso")
local LEAD_A = set("a an any the good for")
-- after or before a craft these make it goods, not a service
local MATS = set("mats mat materials")
local READY = set("ready provided supplied in on with here have available included are")
local PLANS = set("recipe recipes formula formulas pattern patterns plans plan schematic schematics blueprint blueprints")
-- "WTS Loom" sells the item, "WTS Loom access" the use of one that stands
local USE = set("access use service up here")
local GOODS = set("rod rods dust shard shards bag bags supplies stuff leveling levelling")
local LESSON = set("trainer trainers quest quests book books manual manuals")
local LEVEL = set("leveling levelling lvling level lvl skilling my")
local WHO = set("someone anyone somebody anybody rogue mage guy person player crafter up available looking lf paying pay tipping")
-- "wtb water 55", "need 3 stacks of food pls": said this short, it is a mage's. What stands between
-- the asking word and the food, and what comes right after it. Anything else ("WTB Elemental Water",
-- "WTB food for pet", "need water boss") is not for a mage.
local MEAL = set("water waters food")
local ASKED = set("lf lfs wtb w2b need needs iso buying want wanted for")
local BEFORE = set([[some any a an the more few lots lot of stack stacks x lvl level lv and or conjured conjure my our please pls plz
    mage crystal drink drinks]])
local AFTER = set([[pls plz please and or stack stacks x lvl level lv from mage mages in at to here asap now tip tips tipping pay paying
    pst whisper w lf wtb need thanks thx ty will can anyone any someone]])
local WISH = set("need needs want wants trying try have how going gotta got")
local VERB = set("cook smelt summon transmute enchant")
-- A seller who tells you what to answer: "Say WTB PORT and you're invited". After these
-- words, "wtb port" is a customer's line in a seller's mouth.
local TELL, TOLD = set("say type write yell shout comment spam"), set("wtb w2b lf lfs need")
local TELL_ME = set("whisper w msg send message")          -- "whisper me, need a port" is a customer: only with wtb
local PORT_PLACE = set("menethil theramore ratchet bay booty")
local STONE = set("ready the boss quest quests stone at available avail provided")
local MONEY = set("g gold gs s silver")

-- Is there an amount of gold at word i: "10g", "5 gold"
local function money(words, i)
    local w = words[i] or ""
    return w:find("^%d+[gs]$") ~= nil or w:find("^%d+$") ~= nil and MONEY[words[i + 1] or ""] or false
end

-- Splits a chat line into its own words and the service its craft links name.
-- Item links are taken out: "WTS [Enchanting Rod]" sells an item. mark: leave a
-- word where a craft link was. Returns the text, the service, the craft, its recipe id.
local function strip(text, mark)
    local linkCode, craft, recipe
    text = text:gsub("|H(%a+):([^|]*)|h%[?(.-)%]?|h", function(kind, data, name)
        local code
        if kind == "enchant" then                    -- how the game links any recipe
            local id = tonumber(data:match("^%d+"))
            local before = name:match("^([^:]+): ")
            craft = name:gsub("^[^:]+: ", "")
            code = id and S.CodeOf(id)
            if not code and before then
                before = S.Fold(before)
                for _, s in ipairs(S.list) do
                    if s.line and (before == S.Fold(s.name) or before == S.Fold(S.SpellName(s.cast))) then code = s.code break end
                end
            end
            if not code and (name:lower():find("^enchant") or name:lower():find("enchanting")) then code = "en" end
            if code then recipe = recipe or id end
            name = ""
        elseif kind == "trade" then
            local line = tonumber(data:match(":(%d+)$"))
            code = line and S.byLine[line] and S.byLine[line].code
        elseif kind ~= "spell" then
            -- "WTS [Plans: Lionheart Helm] blacksmithing" is goods too
            local first = mark and S.Flat(name):match("^ (%S+)")
            name = first and PLANS[first] and "plans" or first == "conjured" and (S.Flat(name):find(" water ", 1, true) and "conjured water" or "conjured food") or ""
        end
        linkCode = linkCode or code
        return " " .. (mark and code and "hl" .. code .. " " or "") .. name .. " "
    end)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|c[%w_]+:", ""):gsub("|[rR]", ""):gsub("|T.-|t", ""):gsub("|A.-|a", "")
    return text, linkCode, craft, recipe
end

-- The localized profession names of this client count too
local function localWords()
    for _, s in ipairs(S.list) do
        local n = s.line and S.SpellName(s.cast)
        n = n and S.Flat(n):match("^ (.-) $")
        if n and n:find(" ") then PHRASES[#PHRASES + 1] = { s.code, n, true }
        elseif n and not WORD[n] then WORD[n] = s.code end
    end
end

-- "first aid" becomes one word, "hcfa" for the craft and "hmlw" for a person
local function split(text)
    local low, words = S.Flat(text), {}
    for _, p in ipairs(PHRASES) do
        if low:find(" " .. p[2] .. " ", 1, true) then low = low:gsub(" " .. p[2] .. " ", (p[3] and " hc" or " hm") .. p[1] .. " ") end
    end
    for w in low:gmatch("%S+") do words[#words + 1] = w end
    return words, low
end

local function serviceWord(w)
    return WORD[w] or #w == 4 and S.byCode[w:sub(3)] and (w:match("^h[lcm]") and w:sub(3)) or nil
end

-- Does word i really name a service, or is it goods, a quest, a harbour ...?
local function counts(words, i, code)
    local w, prev, nxt = words[i], words[i - 1] or "", words[i + 1] or ""
    if w:find("^hl") then return true end
    local before = words[i - 2] or ""
    local asked = LEAD[prev] or LEAD_A[prev] and (LEAD[before] or before == "for" or prev == "any") or false
    if w == "bs" then                                -- "this patch is bs"
        if not (LEAD[prev] or prev == "wts" or prev == "a" and LEAD[before] or nxt == "lfw") then return false end
    elseif w == "smith" or w == "summ" then
        if not (asked or prev == "a" or prev == "an") then return false end
    end
    if LESSON[nxt] then return false end
    local craft = S.byCode[code].line ~= nil and code ~= "lo" or code == "fw"
    local person = PERSON[w] or EITHER[w] and asked
    if MATS[nxt] then
        if not PERSON[w] and not (asked and READY[words[i + 2] or ""]) then return false end
    elseif PLANS[nxt] then
        if not (person and asked) then return false end
    elseif GOODS[nxt] and not person then
        return false
    end
    -- what came before it, up to the word that says buy or sell
    local plans
    for j = i - 1, 1, -1 do
        if BUY[words[j]] or SELL[words[j]] then break end
        plans = plans or PLANS[words[j]]
    end
    if craft and plans and (prev == "for" or not person) then return false end
    if craft and not person then
        if LEVEL[prev] then return false end
        if prev == "for" and before ~= "" and not (WHO[before] or MONEY[before] or before:find("^%d+[gs]$")) then return false end
    end
    if code == "st" then
        if plans or PLANS[nxt] or prev == "field" then return false end          -- a Field Repair Bot is another thing
        if (SELL[prev] or SELL[before]) and not USE[nxt] then return false end
    end
    if VERB[w] and prev == "to" and WISH[before] then return false end
    if code == "po" then
        if PORT_PLACE[prev] or nxt == "of" then return false end
    elseif code == "su" then
        if STONE[nxt] or nxt == "quest" then return false end
        if w == "summon" and (prev == "to" or prev == "help" or prev == "we" or prev == "me") and nxt ~= "me" and nxt ~= "us" and nxt ~= "to" then return false end
        if (prev == "have" or prev == "got") and not ASK[before] then return false end
    end
    return true
end

local function meal(words)
    for i, w in ipairs(words) do
        if MEAL[w] then
            local nxt, after, j = words[i + 1], words[i + 2] or "", i - 1
            local fits = not nxt or MEAL[nxt] or AFTER[nxt] or nxt:find("^%d+%a?$")
                or nxt == "for" and (after == "me" or after == "us" or after == "my" and MEAL[words[i + 3] or ""] or money(words, i + 2))
            while words[j] and (BEFORE[words[j]] or MEAL[words[j]] or words[j]:find("^%d+x?$")) do j = j - 1 end
            local ask, before = words[j] or "", words[j - 1]
            if ask == "for" and before ~= "looking" then ask = "" end
            if ask == "need" and before == "you" then ask = "" end
            if fits and ASKED[ask] then return true end
        end
    end
    return false
end

-- Every word of the line that names a service: { { at, code } ... }
local function hits(words, text, whisper)
    local out = {}
    for i, w in ipairs(words) do
        local code = serviceWord(w)
        if code then
            if counts(words, i, code) then out[#out + 1] = { at = i, code = code } end
        elseif TRAVEL[w] and (whisper or S.City(text)) then
            out[#out + 1] = { at = i, code = "po" }
        end
    end
    if #out > 0 then return out end
    -- boxes and conjured things: only with a word for who does it, or for opening them
    local box, mage, rogue, open, eat
    for i, w in ipairs(words) do
        if w:find("^lockbox") or w:find("^junkbox") then box = i; open = open or whisper
        elseif w == "box" or w == "boxes" then
            box = box or i
            open = open or words[i - 1] == "locked" and whisper
        elseif w == "mage" or w == "mages" then mage = i
        elseif w == "rogue" or w == "rogues" then rogue = i
        elseif w == "open" or w == "opened" or w == "opening" or w == "unlock" or w == "unlocked" or w == "unlocking" or w == "pick" or w == "picked" then open = i
        elseif w == "water" or w == "food" then eat = eat or i end
    end
    if box and (words[box]:find("^box") and words[box - 1] ~= "locked" and rogue and open or not words[box]:find("^box") and (rogue or open)
        or words[box - 1] == "locked" and (rogue or open)) then
        out[1] = { at = box, code = "lo" }
    elseif mage and eat or not whisper and meal(words) then
        out[1] = { at = eat, code = "fw" }
    end
    return out
end

-- Somebody who gives it away wants nothing: "FREE food, water and portals", "portals for free".
-- i: the word that names the service. "LF free port", "any mage giving free water?" still ask.
local GIVE = set("give gives giving have has got doing do offering offer")
local function asksBefore(words, i)
    for j = 1, i - 1 do if ASK[words[j]] then return true end end
    return false
end
local function denied(words, i)          -- "don't buy portals", "stop paying", "no gold needed"
    local prev, before = words[i - 1] or "", words[i - 2] or ""
    if prev == "not" or prev == "dont" or prev == "never" or prev == "stop" or prev == "no" or prev == "t" and before == "don" then return true end
    return (words[i] == "needed" or words[i] == "wanted") and (before == "no" or words[i - 3] == "no")
end
local function gives(words, i)
    local nxt = words[i + 1] or ""
    local last = words[#words]
    if nxt == "needed" or nxt == "wanted" or last == "pls" or last == "plz" or last == "please" then return false end
    local j = i - 1
    while words[j] and (words[j] == "and" or words[j] == "or" or words[j] == "mage" or words[j] == "instant" or MEAL[words[j]] or serviceWord(words[j])) do j = j - 1 end
    if words[j] ~= "free" then
        if nxt ~= "for" or words[i + 2] ~= "free" then return false end
        for k = 1, i - 1 do if ASK[words[k]] or BUY[words[k]] and not denied(words, k) then return false end end
        return true
    end
    j = j - 1
    while words[j] and LEAD_A[words[j]] and words[j] ~= "for" do j = j - 1 end
    local w, before = words[j] or "", words[j - 1] or ""
    if w == "for" then return before ~= "looking" end                 -- "whisper me for free port"
    if GIVE[w] then return not asksBefore(words, j) end
    return not (w == "get" or w == "me" or w == "us" or BUY[w] and not denied(words, j))
end

-- What the word at i says about who wants what: "buy", "sell" or nil
local function sideOf(words, i)
    local w, nxt = words[i], words[i + 1] or ""
    if w == "looking" or w == "lf" or w == "need" then
        local after = w == "looking" and nxt == "for" and words[i + 2] or nxt
        if after == "work" or after == "customers" or after == "clients" then return "sell" end
    end
    if (w == "offer" or w == "offering") and money(words, i + 1) then return "buy" end      -- "will offer 10g to an enchanter"
    if w == "pay" and (nxt == "what" or nxt == "me") then return nil end
    -- "Anyone need a port?" has one to sell, and so has "whisper me if you need a port"
    local prev = words[i - 1] or ""
    if BUY[w] and denied(words, i) then return nil end
    if w == "need" and (nxt == "nothing" or nxt == "anything") then return "sell" end
    if (prev == "who" or prev == "whoever") and (w == "need" or w == "needs" or w == "want" or w == "wants") then return "sell" end
    if w == "giving" and nxt ~= "me" and not asksBefore(words, i) then return "sell" end
    if (prev == "you" or prev == "u" or prev == "ya") and (w == "need" or w == "want" or w == "wanted") then return "sell" end
    if (w == "need" or w == "needs" or w == "needing" or w == "want") and (prev == "anyone" or prev == "anybody" or prev == "someone") then return "sell" end
    return SELL[w] and "sell" or BUY[w] and "buy" or nil
end

-- Does word i tell others what to say? "say wtb", "type LF", "whisper me WTB". asked: this
-- line asked for something before, so "whisper me" is for sellers
local function tells(words, i, asked)
    local w, nxt = words[i], words[i + 1] or ""
    if nxt == "me" or nxt == "us" then nxt = words[i + 2] or "" end
    return TELL[w] and TOLD[nxt] or TELL_ME[w] and not asked and (nxt == "wtb" or nxt == "w2b") or false
end

-------------------------------------------------------------------------------
--  "buy" | "sell", service code, craft name and recipe id from a link; nil when unsure
-------------------------------------------------------------------------------
function R.Classify(raw)
    local text, _, craft, recipe = strip(raw, true)
    local words, low = split(text)
    local found = hits(words, text)
    if #found == 0 then return nil end

    local sides, party, told, asked = {}, false, false, false
    for i, w in ipairs(words) do
        sides[i] = sideOf(words, i)
        if told and sides[i] == "buy" then sides[i] = "sell" end
        told = told or tells(words, i, asked)
        asked = asked or sides[i] == "buy"
        if GROUP[w] or w:find("^lf%d+m?$") then return nil end
        if w == "more" and (words[i - 1] or ""):find("^%d+$") and (sides[i - 2] == "buy") then return nil end       -- "need 2 more"
        party = party or PARTY[w]
    end
    -- Which side a service is on: the last word before it that says so, else the first after it
    local function side(i)
        for j = i - 1, 1, -1 do if sides[j] then return sides[j], j end end
        for j = i + 1, #words do if sides[j] then return sides[j] end end
    end

    local h = found[1]
    if party then            -- raid talk counts only where the service is what they ask for
        h = nil
        for _, f in ipairs(found) do
            for j = f.at - 1, math.max(1, f.at - 4), -1 do
                if PARTY[words[j]] then break end
                if (sides[j] or ASK[words[j]]) and not h then h = f end
            end
        end
        if not h then return nil end
    end
    for _, f in ipairs(found) do
        if gives(words, f.at) and (f.code == h.code or side(h.at) ~= "buy") then return "sell", f.code, craft, recipe end
    end
    local what = side(h.at)
    if what == "buy" then
        for _, f in ipairs(found) do        -- "Need a port? WTS portals"
            if f.code == h.code and f.at > h.at and side(f.at) == "sell" then what = "sell" end
        end
    elseif not what then
        local asks = false
        for j = 1, #words do if ASK[words[j]] and (j < h.at or not low:find(" tips ", 1, true)) then asks = asks or j end end
        local mine = low:find(" your mats ", 1, true) or low:find(" ur mats ", 1, true)
            or low:find(" for tips ", 1, true) or low:find(" tips welcome ", 1, true)
            or words[h.at + 1] == "here" and not (asks and asks < h.at)
        what = mine and "sell" or asks and "buy" or nil
    end
    if not what then return nil end
    return what, h.code, craft, recipe
end

-------------------------------------------------------------------------------
--  Listening
-------------------------------------------------------------------------------
local skipped = {}           -- [id] = when I pressed Skip

local function forget(id)
    R.wanted[id] = nil
    if E.char and E.char.leads then E.char.leads[id] = nil end
end

local function prune(list)
    local n, oldest, oldKey = 0, math.huge, nil
    for k, e in pairs(list) do
        if time() - e.at > R.KEEP then
            forget(k)
        else
            n = n + 1
            -- customers from the market wait for an answer, so chat lines go first
            local at = e.at + (e.market and 1e9 or 0)
            if at < oldest then oldest, oldKey = at, k end
        end
    end
    if n > R.MAX then forget(oldKey) end
    for id, at in pairs(skipped) do if time() - at > R.SKIP then skipped[id] = nil end end
end

-------------------------------------------------------------------------------
--  Messages I ignore: sellers' long lines that look like a customer's. Kept in
--  E.db.ignored as { text, at }, never with who wrote them, and the writer's own
--  name is taken out of the text. Sellers change a word now and then, so a line
--  counts as the same when most of its words are. That needs a long line: short
--  ones ("WTB port") are what customers write, and are never ignored.
-------------------------------------------------------------------------------
local LONG, SAME, MOST = 12, 0.75, 100      -- different words at least; the part that must be the same; lines kept
local raw = setmetatable({}, { __mode = "k" })      -- [row] = the whole line. Not in the row, that one can be saved
local wordsOf = setmetatable({}, { __mode = "k" })  -- [entry of E.db.ignored] = its words

local function wordSet(text)
    local out, n = {}, 0
    for w in S.Flat(text):gmatch("%S+") do
        if not out[w] then out[w] = true; n = n + 1 end
    end
    return out, n
end

-- The line without its writer's name
local function nameless(text, sender)
    local names, all = {}, ""
    for w in S.Fold(E.FullName(sender)):gmatch("[%w\128-\255]+") do names[w] = true; all = all .. w end
    names[all] = true
    text = strip(text):gsub("[%w\128-\255]+", function(w) return names[S.Fold(w)] and "" or nil end)
    return E.Clean(text, 255)
end

local function ignored(text, sender)
    if #E.db.ignored == 0 then return nil end
    local mine, n = wordSet(nameless(text, sender))
    if n < LONG then return nil end
    for _, e in ipairs(E.db.ignored) do
        local w = wordsOf[e]
        if not w then
            w = {}
            w.set, w.n = wordSet(e.text)
            wordsOf[e] = w
        end
        local need, same = SAME * math.max(n, w.n), 0
        if math.min(n, w.n) >= need then
            for k in pairs(mine) do if w.set[k] then same = same + 1 end end
            if same >= need then return e end
        end
    end
end

-- Only a line from public chat, and only a long one
function R.CanIgnore(row)
    local text = raw[row]
    if not text or row.whisper or row.market or row.unclear then return false end
    local _, n = wordSet(nameless(text, row.addr))
    return n >= LONG
end

-- A portal wish goes to the mage who only offers the visit
local function route(code) return code == "po" and not S.Offers("po") and S.Offers("tp") and "tp" or code end

-- Words that ask for something, for whispers without the name of a service
local ASKS = set([[pls plz please make craft enchant price cost costs]])
local function asking(words, low)
    for i, w in ipairs(words) do
        if ASKS[w] or BUY[w] and w ~= "pay" and w ~= "paying" then return true end
        if (w == "can" or w == "could" or w == "would" or w == "do") and (words[i + 1] == "you" or words[i + 1] == "u" or words[i + 1] == "ya") then return true end
    end
    return low:find(" how much ", 1, true) ~= nil or low:find(" for me ", 1, true) ~= nil
        or low:find(" you have ", 1, true) ~= nil or low:find(" u have ", 1, true) ~= nil or low:find(" can i get ", 1, true) ~= nil and not low:find(" invite ", 1, true)
        or low:find(" can i have ", 1, true) ~= nil or low:find(" available ", 1, true) ~= nil and not low:find(" quest ", 1, true)
end

-- Most whispers are just talk, and recipes are made of everyday words: "my health
-- is low", "the water boss is up". So a recipe alone has to be asked for, or be
-- all they wrote; and a stat needs its slot or its number.
local function wishFor(code, text, words, low)
    local _, id, sure = S.Guess(code, text)
    if not id then return false end
    if #words <= 4 and sure.all then return true end
    if code == "en" then
        local e = E.Enchants.byId[id]
        if e and e.n then return sure.num or sure.slot and asking(words, low) or false end
        return asking(words, low)
    end
    return asking(words, low) and (sure.hits > 1 or sure.long >= 7 or sure.part == 1 or code == "fw") or false
end

-- The service a whisper is about: a service word, or a recipe of mine it names.
-- Second: they ask for it, and don't just mention it.
function R.ServiceIn(text)
    local plain, code = strip(text, true)
    local words, low = split(plain)
    local first = hits(words, plain, true)[1]
    code = first and first.code or code
    -- "can I tp to you": a visit, or a portal? That is for me to ask.
    if code == "po" then
        for w, who in low:gmatch("(%S+) to (%S+)") do
            if (WORD[w] == "po" or TRAVEL[w]) and (who == "you" or who == "u" or who == "me") then return nil end
        end
    end
    code = route(code)
    if code then
        if S.Offers(code) then return code, asking(words, low) end
        return nil
    end
    for _, s in ipairs(S.Offered()) do
        if wishFor(s.code, plain, words, low) then return s.code, true end
    end
end

-- A whisper that is an offer itself, not a wish: "FREE food, water and portals at the square,
-- whisper me". Short ones and questions count as a wish, "are you selling portals" too.
local OFFER_LONG = 8
local function isOffer(text)
    if text:find("?", 1, true) or R.Classify(text) ~= "sell" then return false end
    local words = split((strip(text, true)))
    if #words < OFFER_LONG then return false end
    for i, w in ipairs(words) do
        local nxt = words[i + 1] or ""
        if (w == "you" or w == "u" or w == "ya") and (nxt == "are" or nxt == "re" or nxt == "still" or nxt == "have" or nxt == "do" or SELL[nxt]) then return false end
        if (nxt == "you" or nxt == "u" or nxt == "ya") and (w == "can" or w == "could" or w == "would" or w == "will" or w == "do" or w == "are" or w == "r") then return false end
    end
    return true
end

local function classOf(guid)
    guid = E.Str(guid)
    if not guid then return nil end
    local _, c = E.Call(GetPlayerInfoByGUID, guid)
    return E.Str(c)
end

-- What a line says they want: words, the recipe's label, its id. A linked recipe is
-- exact: one I don't have is not guessed into another one.
local function wish(text, code)
    local plain, linked, craft, id = strip(text)
    local shown = E.Clean(plain, 160)
    if craft then shown = shown .. " (" .. E.Clean(craft, 80) .. ")" end
    if id and linked == code then
        if S.Knows(code, id) then return shown, S.Label(code, id), id, { part = 1 } end
        return shown
    end
    return shown, S.Guess(code, craft and craft .. " " .. plain or plain)
end

-- Something I can make but switched off is not for me, unless the line also fits
-- what is on: another rank of that enchant, or a second wish
local function switchedOff(code, text, recipe, sure)
    if code == "st" and not recipe then return S.StationIn(text) ~= nil end          -- one I can't put up
    if not recipe or S.IsOn(code, recipe) or S.IsOn(code, 0) then return false end
    if code == "en" and S.LineOn(recipe) then return false end
    if sure and sure.part < 0.5 and code ~= "en" then return false end         -- one word of a long name: too unsure to drop them
    local _, other, how = S.Guess(code, text, true)
    return not other or how.other and not how.num or false
end

local function add(text, sender, guid, code, whisper, unclear)
    local key, class = E.Key(sender), classOf(guid)
    local id = key .. "/" .. code
    local row = R.wanted[id]
    local shown, guess, recipe, sure
    if unclear then shown = E.Clean((strip(text)), 160) else shown, guess, recipe, sure = wish(text, code) end
    if not whisper then
        if skipped[id] and time() - skipped[id] <= R.SKIP then return end
        if E.Jobs.Find(key, code) then return end          -- I work for them already
        if switchedOff(code, shown, recipe, sure) then return end
    end
    -- the same row stays the same table: popups and the open whisper hold on to it
    local new = row == nil
    row = row or { id = id, key = key, code = code }
    row.addr, row.name, row.class, row.at = sender, E.FullName(sender), class or row.class, time()
    row.whisper = whisper or row.whisper
    if not row.market and not (whisper and not new and not guess and not row.unclear) then      -- "still there?" is no new wish
        row.text, row.guess, row.recipe, row.unclear = shown, guess, recipe, unclear
    end
    raw[row] = not whisper and text or nil
    R.wanted[id] = row
    prune(R.wanted)
    E.Fire("LEAD", row, new)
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
    if side == "buy" and S.Offers(code) then
        local e = ignored(text, sender)
        if e then e.at = time() else add(text, sender, guid, code) end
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
    if not key then return end
    local offer, code, asks = isOffer(text), nil, nil
    if not offer then code, asks = R.ServiceIn(text) end
    local working = false
    for _, job in ipairs(E.char.jobs) do
        if job.key == key then
            working = true
            if job.unclear then
                if code then E.Jobs.Clear(job, code, E.Clean((strip(text)), 160)) end
                return
            end
            E.Jobs.HearPlace(job, text)
        end
    end
    if working then
        -- a second service for somebody I work for: only when they ask for it
        if code and asks and not E.Jobs.Find(key, code) then add(text, sender, guid, code, true) end
        return
    end
    if offer then return end
    local listed
    for id, row in pairs(R.wanted) do
        if row.key == key then
            if row.unclear and code then          -- now they say what it is
                R.wanted[id] = nil
                local new = key .. "/" .. code
                if R.wanted[new] then row.id = new break end          -- a Reply that is open goes on with that one
                row.id, row.unclear, row.code = new, nil, code
                R.wanted[new] = row
                row.at = time()
                row.text, row.guess, row.recipe = wish(text, code)
                E.Fire("LEAD", row, false)
                return
            end
            listed = listed or row
        end
    end
    if code then add(text, sender, guid, code, true) return end
    if E.Talk.Thanked(key) then return end          -- "you too": an answer to my thank you
    if listed then                                -- already on the list: they wrote, that is all there is to know
        if not listed.whisper then
            listed.whisper, listed.addr, listed.at = true, sender, time()
            E.Fire("LEAD", listed, false)
        end
        return
    end
    if E.Offer.JustAdvertised() then
        local first = S.Offered()[1]
        if first then add(text, sender, guid, first.code, true, true) end
    end
end
E.RegisterEvent("CHAT_MSG_WHISPER", function(text, sender, _, _, _, _, _, _, _, _, _, guid) R.Whispered(text, sender, guid) end)

for _, ev in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_SAY", "CHAT_MSG_YELL" }) do
    E.RegisterEvent(ev, function(text, sender, _, _, _, _, _, _, _, _, _, guid)
        if E.P and E.P.readChat then E.Paced(R.Heard, text, sender, guid) end
    end)
end

-- A customer who asked on the market, or whose job I won. Saved, so that they are
-- still there after a /reload: they wait for my answer.
function R.FromMarket(row)
    local old = R.wanted[row.id]
    if old then                       -- the same player in chat before: one row, now with a price
        local whisper = old.whisper
        wipe(old)
        for k, v in pairs(row) do old[k] = v end
        old.whisper = row.whisper or whisper
        row = old
    end
    R.wanted[row.id] = row
    if not row.demo then E.char.leads[row.id] = row end
    E.Fire("LEAD", row, true)
end

local function refuse(row)
    row.gone = true
    if row.market then E.Market.ForgetBid(row.key, row.code) end
    if row.market and not row.demo then E.Net.Send(E.Net.Pack("N", row.code), row.addr) end
end

-- taken: they are a job now. Else it was the Skip button.
function R.Drop(row, taken)
    row.gone = true          -- J.Reply asks, should I still be writing to them
    forget(row.id)
    if not taken then
        skipped[row.id] = time()
        refuse(row)
    end
    E.Fire("LEAD")
end

-- The Ignore button: this line, and what is much like it, is no customer from now on
function R.Ignore(row)
    if not R.CanIgnore(row) then return end
    local list = E.db.ignored
    if not ignored(raw[row], row.addr) then
        list[#list + 1] = { text = nameless(raw[row], row.addr), at = time() }
        if #list > MOST then          -- the one not seen for the longest time goes
            local old = 1
            for i, e in ipairs(list) do if e.at < list[old].at then old = i end end
            table.remove(list, old)
        end
    end
    -- who else is on the list with it
    for id, other in pairs(R.wanted) do
        if other == row or R.CanIgnore(other) and ignored(raw[other], other.addr) then
            other.gone = true
            forget(id)
        end
    end
    E.Fire("LEAD")
end

-- The customer took the request back (message K)
function R.Cancelled(key, code)
    local gone
    for id, row in pairs(R.wanted) do
        if row.key == key and row.market and (not code or row.code == code) then forget(id); row.gone = true; gone = true end
    end
    if gone then E.Fire("LEAD") end
end

function R.Hide(row) E.HidePlayer(row.key) end
E.On("HIDE", function(key)
    for id, row in pairs(R.wanted) do
        if row.key == key then
            forget(id)
            refuse(row)
        end
    end
    E.Fire("LEAD")
end)

E.On("LOGIN", function()
    localWords()
    local saved = {}
    for id, row in pairs(type(E.char.leads) == "table" and E.char.leads or {}) do
        if type(row) == "table" and type(row.at) == "number" and time() - row.at <= R.KEEP and row.key and S.byCode[row.code or ""]
            and not E.db.hidden[row.key] then
            saved[id] = row
            R.wanted[id] = row
        end
    end
    E.char.leads = saved
    E.Every(30, function()
        prune(R.wanted)
        E.Fire("LEAD")
    end)
end)
