-------------------------------------------------------------------------------
--  Handyman / Services.lua
--  The service catalogue, what this character can do, and the recipe index.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E

local S = {}
E.Services = S

local ICONS = "Interface\\Icons\\"

-- cast: the spell the job bar's button casts (a profession's own spell opens it)
S.list = {
    { code = "en", name = "Enchanting",     cast = 7411,  line = 333, icon = "Trade_Engraving" },
    { code = "ta", name = "Tailoring",      cast = 3908,  line = 197, icon = "Trade_Tailoring" },
    { code = "lo", name = "Lockpicking",    class = "ROGUE", cast = 1804,  line = 633, icon = "Spell_Nature_MoonKey", unit = "box" },
    { code = "bs", name = "Blacksmithing",  cast = 2018,  line = 164, icon = "Trade_BlackSmithing" },
    { code = "lw", name = "Leatherworking", cast = 2108,  line = 165, icon = "INV_Misc_ArmorKit_17" },
    { code = "al", name = "Alchemy",        cast = 2259,  line = 171, icon = "Trade_Alchemy" },
    { code = "eg", name = "Engineering",    cast = 4036,  line = 202, icon = "Trade_Engineering" },
    { code = "sm", name = "Smelting",       cast = 2656,  line = 186, icon = "Spell_Fire_FlameBlades" },
    { code = "ck", name = "Cooking",        cast = 2550,  line = 185, icon = "INV_Misc_Food_15" },
    { code = "fa", name = "First Aid",      cast = 3273,  line = 129, icon = "Spell_Holy_SealOfSacrifice" },
    { code = "po", name = "Mage portals",   class = "MAGE", icon = "Spell_Arcane_PortalIronForge",
      spells = { 10059, 11416, 11417, 11418, 11419, 11420 } },
    -- the mage reads a scroll that takes them to a party member, then opens the portal there
    { code = "tp", name = "Portal with pickup", class = "MAGE", item = 213548, itemSpell = 434752, icon = "Spell_Arcane_TeleportIronForge",
      help = "You go to the customer with a Scroll of Liminal Passage and open their portal there. Both of you must rest in an inn or city, and they must be in your party. Each trip uses up a scroll.",
      ask = "Write below where you want to go. The mage comes to you while you wait in an inn or city." },
    { code = "su", name = "Summons",        class = "WARLOCK", cast = 698, icon = "Spell_Shadow_Twilight" },
    { code = "fw", name = "Food and water", class = "MAGE", icon = "INV_Drink_18",
      spells = { 5504, 5505, 5506, 6127, 10138, 10139, 10140, 587, 597, 990, 6129, 10144, 10145, 28612 } },
    -- the Loom, the Arcane Salvager ...: put up at a campfire, for everybody near it (Stations.lua)
    { code = "st", name = "Camp stations", icon = "Spell_Fire_Fire", ask = "No camp station with that name." },
}
S.byCode, S.byLine = {}, {}
for i, s in ipairs(S.list) do
    s.order = i
    s.icon = ICONS .. s.icon
    S.byCode[s.code] = s
    if s.line then S.byLine[s.line] = s end
end

-------------------------------------------------------------------------------
--  Words. Chat is read in lower case and without accents, so "Kürschner" and
--  "kurschner" are the same word. string.lower only knows a to z.
-------------------------------------------------------------------------------
local FOLD = {}
for i, plain in ipairs({ "a", "a", "a", "a", "a", "a", "ae", "c", "e", "e", "e", "e", "i", "i", "i", "i",
    "d", "n", "o", "o", "o", "o", "o", " ", "o", "u", "u", "u", "u", "y", "th", "ss" }) do
    FOLD["\195" .. string.char(127 + i)] = plain                               -- À to ß
    FOLD["\195" .. string.char(159 + i)] = i == 32 and "y" or plain            -- à to ÿ
end
for two, plain in ("Ąa ąa Ćc ćc Ęe ęe Łl łl Ńn ńn Śs śs Źz źz Żz żz Ёе ёе"):gmatch("([\192-\223][\128-\191])(%S+)") do FOLD[two] = plain end
for i = 0, 31 do                                                               -- А to Я
    FOLD["\208" .. string.char(144 + i)] = i < 16 and "\208" .. string.char(176 + i) or "\209" .. string.char(112 + i)
end
function S.Fold(text)
    return ((text or ""):lower():gsub("\197\147", "oe"):gsub("[\195\196\197\208\209][\128-\191]", FOLD))
end

-- The words of a line, with one space around each. Arrows, quotes and smileys go;
-- "15agi" is two words, "2h" and "10g" stay one.
function S.Flat(text)
    text = S.Fold(text):gsub("[\240-\247][\128-\191]+", " "):gsub("\226[\128-\191][\128-\191]", " "):gsub("\194[\128-\191]", " ")
    text = text:gsub("(%d)[.,](%d)", "%1%2"):gsub("[^%w\128-\255]+", " ")
    text = text:gsub("%f[%w]two%s?hand%a*", "2h"):gsub("%f[%w]2%s?hand%a*", "2h"):gsub("%f[%w](%d+)(%a%a+)", "%1 %2")
    return " " .. text .. " "
end

local function set(list)
    local t = {}
    for w in list:gmatch("%S+") do t[w] = true end
    return t
end
S.Set = set

-- The people and the work, by service. In here and not in ChatReader, because
-- these words never name a recipe.
S.WORDS = {
    en = [[enchanter enchanters enchanting enchant enchants enchantment enchantments chant chants chanter chanters ench
        disenchant disenchanter disenchanters disenchanting]],
    ta = [[tailor tailors tailoring]],
    lo = [[lockpick lockpicks lockpicking lockpicker lockpickers lockpicked locksmith]],
    bs = [[blacksmith blacksmiths blacksmithing bs smith]],
    lw = [[leatherworker leatherworkers leatherworking lw]],
    al = [[alchemist alchemists alchemy alch transmute transmutes xmute xmutes]],
    eg = [[engineer engineers engineering engi]],
    sm = "smelt smelter smelting smelts",
    ck = [[cook cooks cooking chef]],
    po = [[portal portals port ports]],
    su = [[summon summons summoning summ]],
    st = "loom looms salvager salvagers fermenter fermenters hybridizer",
}
S.WORD = {}
for code, list in pairs(S.WORDS) do for w in pairs(set(list)) do S.WORD[w] = code end end

function S.SpellName(id)
    return id and C_Spell and E.Str(E.Call(C_Spell.GetSpellName, id)) or nil
end

local function knows(id)
    if E.Plain(E.Call(IsPlayerSpell, id)) then return true end
    return C_SpellBook and E.Plain(E.Call(C_SpellBook.IsSpellKnown, id)) and true or false
end

-- A recipe is no spell of the spellbook. Without the profession window a "no"
-- can also mean "not loaded yet", so only a "yes" counts.
local function learned(id)
    local info = C_TradeSkillUI and E.Call(C_TradeSkillUI.GetRecipeInfo, id)
    return type(info) == "table" and E.Plain(info.learned) and true or false
end

-------------------------------------------------------------------------------
--  What this character can do: S.mine[code] = { rank, max }
-------------------------------------------------------------------------------
S.mine = {}
S.skills = {}              -- [skill line] = { rank, max }, also those without a service
S.links = {}

local function skillLines()
    local out = {}
    local list = { E.Call(GetProfessions) }
    for i = 1, 6 do
        if list[i] then
            local _, _, rank, max, _, _, line = E.Call(GetProfessionInfo, list[i])
            line = E.Num(line)
            if line then out[line] = { rank = E.Num(rank) or 0, max = E.Num(max) or 0 } end
        end
    end
    if C_SkillInfo and C_SkillInfo.GetNumSkillLines then
        for i = 1, E.Num(E.Call(C_SkillInfo.GetNumSkillLines)) or 0 do
            local info = E.Call(C_SkillInfo.GetSkillLineInfo, i)
            local line = type(info) == "table" and E.Num(info.skillID)
            local rank = line and E.Num(info.rank)
            if rank and rank > 0 and not out[line] then out[line] = { rank = rank, max = E.Num(info.maxRank) or 0 } end
        end
        -- a skill under a folded heading is not in that list; lockpicking is asked for by its number
        local lock = not out[633] and E.Call(C_SkillInfo.GetSkillLineInfoByID, 633)
        local rank = type(lock) == "table" and E.Num(lock.rank)
        if rank and rank > 0 then out[633] = { rank = rank, max = E.Num(lock.maxRank) or 0 } end
    end
    return out
end

function S.Scan()
    if not E.char then return end
    local lines, mine = skillLines(), {}
    S.skills = lines
    local _, class = UnitClass("player")
    for _, s in ipairs(S.list) do
        if s.code == "lo" then
            if class == "ROGUE" and knows(1804) then
                mine.lo = lines[633] or { rank = (E.Num(E.Call(UnitLevel, "player")) or 1) * 5, max = 0 }
            end
        elseif s.line then
            mine[s.code] = lines[s.line]
        elseif s.code == "st" then           -- the skill is what counts: who has no blueprint can buy one ready made
            local names = {}
            for _, c in ipairs(E.Stations.list) do
                if lines[c.line] and lines[c.line].rank >= c.need then names[c.id] = S.SpellName(c.id) or c.name end
            end
            if next(names) then
                mine.st = { rank = 0, max = 0 }
                E.char.recipes.st = names
            end
        elseif s.code == "su" then
            if class == "WARLOCK" and knows(s.cast) then mine.su = { rank = 0, max = 0 } end
        elseif s.code == "tp" then
            if mine.po then mine.tp = { rank = 0, max = 0 } end
        elseif class == s.class then
            local names
            for i, id in ipairs(s.spells) do
                if knows(id) then
                    names = names or {}
                    -- of water and food only the best one: a later rank takes the place of the one before
                    if s.code == "fw" then
                        for j = i <= 7 and 1 or 8, i - 1 do names[s.spells[j]] = nil end
                    end
                    names[id] = S.SpellName(id)
                end
            end
            if names then
                mine[s.code] = { rank = 0, max = 0 }
                E.char.recipes[s.code] = names
            end
        end
    end
    S.mine = mine
    if mine.en then       -- enchants the game already tells about without the window
        local list = E.char.recipes.en or {}
        for _, e in ipairs(E.Enchants.list) do
            if not list[e.id] and (knows(e.id) or learned(e.id)) then list[e.id] = S.SpellName(e.id) end
        end
        if next(list) then E.char.recipes.en = list end
    end
    for code in pairs(mine) do
        if not E.char.offer[code] then E.char.offer[code] = { price = 0, items = {} } end
    end
    E.Fire("SERVICES")
end

-------------------------------------------------------------------------------
--  Things on offer. A thing is a recipe or spell by its id; id 0 is the service
--  itself (lockpicking, summons) or, for a craft, "anything else I can make".
--  Only top enchants start switched on.
-------------------------------------------------------------------------------
function S.Single(code) return code == "lo" or code == "su" or code == "tp" end

-- Work that uses up materials: the crafts, not lockpicking or spells
function S.TakesMats(code) return S.byCode[code].line ~= nil and not S.Single(code) end

-- How many things one request can name. Camp items share a cooldown of an hour, so one player
-- puts up one.
function S.Most(code) return code == "st" and 1 or 6 end

-- The game's own words about a thing. A station is told best by its item.
function S.Tooltip(tip, code, id)
    local c = code == "st" and E.Stations.byId[id]
    if c then E.Call(tip.SetItemByID, tip, c.item) else E.Call(tip.SetSpellByID, tip, id) end
end

-- Scrolls in my bags for a service that uses one up
function S.Stock(code)
    local s = S.byCode[code]
    return s.item and (E.Num(E.Call(C_Item and C_Item.GetItemCount, s.item)) or 0) or nil
end

function S.Knows(code, id)
    if id == 0 then return S.mine[code] ~= nil end
    return S.mine[code] ~= nil and E.char.recipes[code] ~= nil and E.char.recipes[code][id] ~= nil
end

-- Switched on in the list, whatever the switch of the whole service says
function S.Ticked(code, id)
    local o = E.char.offer[code]
    if not o or not S.Knows(code, id) then return false end
    local it = o.items[id]
    if it and it.on ~= nil then return it.on end
    local e = code == "en" and E.Enchants.byId[id]
    return e and e.top or false
end

-- On offer: its own switch and the one of the whole service
function S.IsOn(code, id)
    return not S.IsOff(code) and S.Ticked(code, id)
end

-- The switch of a whole service. The switches and prices under it stay.
function S.IsOff(code)
    local o = E.char.offer[code]
    return o ~= nil and o.off == true
end
function S.TurnOff(code, off)
    if E.char.offer[code] then E.char.offer[code].off = off or nil end
end

local function item(code, id)
    local o = E.char.offer[code]
    o.items[id] = o.items[id] or {}
    return o.items[id]
end
function S.Switch(code, id, on) item(code, id).on = on end
-- nil: no price of its own any more, the one of the whole service counts again
function S.SetPrice(code, id, copper) item(code, id).price = copper end

-- Conjured food and water are sold as a number of stacks for a price, "3 stacks for
-- 1g". The limit keeps the market reasonable: least = true means that so many stacks
-- cost at least that much, false that they cost at most that much.
local LIMIT = { fw = { stacks = 3, price = 10000, least = true } }
S.MAX_STACKS = 40
function S.ByStack(code) return code == "fw" end
function S.Stacks(n) return n == 1 and "1 stack" or n .. " stacks" end

-- The lowest and the highest price of so many stacks. No limit: 0 and nil.
function S.Low(code, n)
    local l = LIMIT[code]
    return l and l.least and math.ceil(l.price * n / l.stacks) or 0
end
function S.High(code, n)
    local l = LIMIT[code]
    return l and not l.least and math.floor(l.price * n / l.stacks) or nil
end
function S.Fit(code, n, price)
    return math.min(math.max(price, S.Low(code, n)), S.High(code, n) or E.MAX_PRICE)
end
-- What the player reads about it: "at least 1g for 3 stacks"
function S.LimitText(code)
    local l = LIMIT[code]
    return l and (l.least and "at least " or "at most ") .. E.Money(l.price) .. " for " .. S.Stacks(l.stacks) or nil
end

-- What so many stacks cost where n stacks cost price
function S.Cost(n, price, stacks) return math.min(E.MAX_PRICE, math.ceil(price * stacks / n)) end

-- How I sell it: so many stacks, for so much. Without a price of its own it is the
-- price of the limit. A price from before there were stacks is for one.
function S.Bundle(code, id)
    local o, l = E.char.offer[code], LIMIT[code]
    local it = o and o.items[id or 0]
    local own = it and it.price or o and (o.price or 0) > 0 and o.price or nil
    local n = it and it.stacks or own and 1 or l.stacks
    return n, own and S.Fit(code, n, own) or math.ceil(l.price * n / l.stacks), it and it.price ~= nil
end
function S.SetStacks(code, id, n) item(code, id).stacks = n end

-- Its own price, else the one for the whole service. 0 is a tip. By the stack it is
-- the price of one, to compare with others.
function S.Price(code, id)
    if S.ByStack(code) then
        local n, price = S.Bundle(code, id)
        return S.Cost(n, price, 1)
    end
    local o = E.char.offer[code]
    if not o then return 0 end
    local it = o.items[id or 0]
    return it and it.price or o.price or 0
end

-- What to call a thing: an enchant by what it gives, a craft by the item it makes
function S.Label(code, id, bare)
    if id == 0 then return S.Single(code) and S.byCode[code].name or "Anything else" end
    local e = code == "en" and E.Enchants.byId[id]
    if e then
        local l = E.Enchants.Label(e)
        return bare and l or e.slot .. ": " .. l
    end
    local c = code == "st" and E.Stations.byId[id]
    if c then return S.SpellName(id) or c.name end
    local name = E.char.recipes[code] and E.char.recipes[code][id] or S.SpellName(id)
    if not name then return "Recipe " .. id end
    if code == "en" then
        local slot, what = name:match("^Enchant (.-) %- (.+)$")
        if slot then return bare and what or slot .. ": " .. what end
    end
    return name
end

-- Several things in one line: "Crusader + INT +22", "Portal: Ironforge + Stormwind"
function S.Labels(code, ids)
    local out = {}
    for i, id in ipairs(ids) do
        local l = S.Label(code, id)
        out[i] = i > 1 and code == "po" and l:gsub("^[^:]+: ", "") or l
    end
    return table.concat(out, " + ")
end

-- The words a search looks in: the thing itself, and apart from it its service.
-- also: what players call the one who does it.
local ALSO = {
    en = "enchanter", al = "alchemist", lw = "leatherworker", eg = "engineer", ta = "tailor", bs = "blacksmith", ck = "cook",
    lo = "lockpicker lockbox rogue", po = "mage port teleport", tp = "mage port teleport", su = "warlock summoner", fw = "mage",
    st = "campfire camping",
}
local words, called = {}, {}
local function haystack(code, id)
    local k = code .. id
    if not words[k] then
        local e = code == "en" and E.Enchants.byId[id]
        local text = S.Flat(S.Label(code, id) .. " " .. (S.SpellName(id) or "") .. (e and " " .. e.what or "")
            .. (code == "st" and E.Stations.byId[id] and " " .. E.Stations.PROFESSION[E.Stations.byId[id].line] or ""))
        if id ~= 0 and not S.SpellName(id) or e and not e.label then return text end      -- the game may know it later
        words[k] = text
    end
    return words[k]
end
local function service(code)
    if not called[code] then
        local s = S.byCode[code]
        called[code] = S.Flat(s.name .. " " .. (s.line and S.SpellName(s.cast) or "") .. " " .. (ALSO[code] or ""))
    end
    return called[code]
end

local LONG = { sp = "spell power", xmute = "transmute", darn = "darnassus", org = "orgrimmar", og = "orgrimmar", sw = "stormwind",
    uc = "undercity", tb = "thunder", ["if"] = "ironforge", stam = "stamina", hp = "stamina", res = "resistance", bs = "blacksmith",
    lw = "leatherworking", spr = "spirit", dmg = "damage", wep = "weapon", tp = "teleport" }
local function has(h, sv, w)
    if w:find("^%d+$") then return h:find(" " .. w) ~= nil end           -- 9 is not 19
    if h:find(w, 1, true) or sv:find(" " .. w, 1, true) then return true end
    -- "gloves" and "bracers" for one of them
    return #w > 3 and w:sub(-1) == "s" and (h:find(w:sub(1, -2), 1, true) or sv:find(" " .. w:sub(1, -2), 1, true)) and true or false
end

-- tokens: from S.SearchTokens or S.Tokens. id 0 is found by its service.
function S.Match(code, id, tokens)
    local h, sv = haystack(code, id), service(code)
    for _, w in ipairs(tokens) do
        if not has(h, sv, w) and not (LONG[w] and has(h, sv, LONG[w])) then return false end
    end
    return true
end

-- Every id of a service in the order it is shown: enchants by slot, the rest by name
local place
local function order(code, ids)
    if not place then
        place = {}
        for i, e in ipairs(E.Enchants.list) do place[e.id] = i end
    end
    local label = {}
    for _, id in ipairs(ids) do label[id] = S.Label(code, id) end
    table.sort(ids, function(a, b)
        local x, y = code == "en" and place[a] or 1e6, code == "en" and place[b] or 1e6
        if x ~= y then return x < y end
        if label[a] ~= label[b] then return label[a] < label[b] end
        return a < b
    end)
    return ids
end
S.Order = order

-- What is switched on: { { id, price } ... }. ticked: also while the service is off
function S.OnList(code, ticked)
    local isOn = ticked and S.Ticked or S.IsOn
    local ids = {}
    for id in pairs(E.char.recipes[code] or {}) do if isOn(code, id) then ids[#ids + 1] = id end end
    order(code, ids)
    if isOn(code, 0) then ids[#ids + 1] = 0 end
    for i, id in ipairs(ids) do ids[i] = { id = id, price = S.Price(code, id) } end
    return ids
end

-- The rows of a profession's page: { id, label, group, known }. For enchants the
-- top ones, known or not, and the best I have where the top one is missing;
-- with all, everything I know.
function S.Rows(code, tokens, all)
    local out, known = {}, E.char.recipes[code] or {}
    local searching = #tokens > 0
    local function put(id, label, group, have)
        if not searching or S.Match(code, id, tokens) then out[#out + 1] = { id = id, label = label, group = group, known = have } end
    end
    if code == "en" then
        local seen, have = {}, {}
        for _, e in ipairs(E.Enchants.list) do
            seen[e.id] = true
            local mine = known[e.id] ~= nil
            if (mine and (all or searching or not have[e.line])) or (e.top and not mine) then
                put(e.id, E.Enchants.Label(e), e.slot, mine)
            end
            have[e.line] = have[e.line] or mine
        end
        if all or searching then
            local rest = {}
            for id in pairs(known) do if not seen[id] then rest[#rest + 1] = id end end
            for _, id in ipairs(order(code, rest)) do put(id, S.Label(code, id), "Other", true) end
        end
    elseif code == "st" then          -- those of my professions, also the ones my skill is too low for
        for _, c in ipairs(E.Stations.list) do
            if S.skills[c.line] then
                put(c.id, S.Label(code, c.id), E.Stations.PROFESSION[c.line], known[c.id] ~= nil)
                if out[#out] and out[#out].id == c.id then out[#out].need = c.need end
            end
        end
    else
        local ids, groups = {}, E.char.groups[code] or {}
        for id in pairs(known) do ids[#ids + 1] = id end
        order(code, ids)
        local names, by = {}, {}
        for _, id in ipairs(ids) do
            local g = groups[id] or ""
            if not by[g] then by[g] = {}; names[#names + 1] = g end
            table.insert(by[g], id)
        end
        table.sort(names)
        for _, g in ipairs(names) do for _, id in ipairs(by[g]) do put(id, S.Label(code, id), g, true) end end
    end
    if not searching and S.byCode[code].line and not S.Single(code) then
        table.insert(out, { id = 0, label = "Anything else I can make", group = "The rest", known = true })
    end
    return out
end

-- The portals of my faction
function S.Portals()
    local horde, out = E.Call(UnitFactionGroup, "player") == "Horde", {}
    for i, id in ipairs(S.byCode.po.spells) do
        if (i <= 2 or id == 11419) ~= horde then out[#out + 1] = id end
    end
    return out
end

-- Recipes a customer can choose from: all enchants, every portal, and the crafts
-- this character knows or has seen on the market
function S.Catalogue(code, tokens, max)
    local ids, have = {}, {}
    local function put(id)
        if not have[id] and (#tokens == 0 or S.Match(code, id, tokens)) then have[id] = true; ids[#ids + 1] = id end
    end
    if code == "en" then
        for _, e in ipairs(E.Enchants.list) do if e.top or #tokens > 0 then put(e.id) end end
    elseif code == "po" then
        for _, id in ipairs(S.Portals()) do put(id) end
    elseif code == "st" then
        for _, c in ipairs(E.Stations.list) do put(c.id) end
    end
    if S.byCode[code].line and not S.Single(code) then
        for id in pairs(E.char.recipes[code] or {}) do if code ~= "en" or #tokens > 0 then put(id) end end
        for id in pairs(E.db.seen[code] or {}) do if code ~= "en" or #tokens > 0 then put(id) end end
    end
    order(code, ids)
    while #ids > max do ids[#ids] = nil end
    return ids
end

-- Is anything of this service switched on?
function S.Offers(code)
    if not S.mine[code] then return false end
    if S.IsOn(code, 0) then return true end
    for id in pairs(E.char.recipes[code] or {}) do if S.IsOn(code, id) then return true end end
    return false
end

-- Services with something switched on, in catalogue order
function S.Offered()
    local out = {}
    for _, s in ipairs(S.list) do if S.Offers(s.code) then out[#out + 1] = s end end
    return out
end

function S.RecipeCount(code)
    local n = 0
    for _ in pairs(E.char.recipes[code] or {}) do n = n + 1 end
    return n
end

-------------------------------------------------------------------------------
--  Recipes: read when the player opens a profession window. The game only
--  gives a character's list while that window is open.
-------------------------------------------------------------------------------
local function openService()
    local T = C_TradeSkillUI
    if not T then return nil end
    for _, fn in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsTradeSkillGuildMember", "IsNPCCrafting" }) do
        if E.Plain(E.Call(T[fn])) then return nil end     -- somebody else's list
    end
    local info = E.Call(T.GetBaseProfessionInfo)
    if type(info) ~= "table" then return nil end
    local s = S.byLine[E.Num(info.professionID) or 0] or S.byLine[E.Num(info.parentProfessionID) or 0]
    if s then return s end
    local a, b = E.Str(info.professionName), E.Str(info.parentProfessionName)
    for _, v in ipairs(S.list) do
        local n = v.line and (S.SpellName(v.cast) or v.name)
        if n and (n == a or n == b) then return v end
    end
end

-- The service a recipe belongs to, or nil
function S.CodeOf(id)
    if E.Enchants.byId[id] then return "en" end
    local info = C_TradeSkillUI and E.Call(C_TradeSkillUI.GetProfessionInfoByRecipeID, id)
    local s = type(info) == "table" and (S.byLine[E.Num(info.professionID) or 0] or S.byLine[E.Num(info.parentProfessionID) or 0])
    return s and s.code or nil
end

local asked                                   -- the profession S.Reread opened: { s, had, done, close, back }
local function finish(ok)
    local a = asked
    asked = nil
    if ok and a.close then E.Call(C_TradeSkillUI.CloseTradeSkill) end
    -- the window was open on another profession: back to that one
    if a.back and openService() ~= a.back then E.Call(C_TradeSkillUI.OpenTradeSkill, a.back.line) end
    local new = 0
    for id in pairs(E.char.recipes[a.s.code] or {}) do if not a.had[id] then new = new + 1 end end
    a.done(ok, new)
end

local later, tries = nil, 0
function S.ReadRecipes()
    local s = openService()
    if not s or not S.mine[s.code] then return end
    -- while the window loads or changes profession the list can be the one before, or half of it
    if E.Plain(E.Call(C_TradeSkillUI.IsTradeSkillReady)) == false or E.Plain(E.Call(C_TradeSkillUI.IsDataSourceChanging)) == true then
        tries = tries + 1
        if tries <= 10 then later() end
        return
    end
    tries = 0
    local ids = E.Call(C_TradeSkillUI.GetAllRecipeIDs)
    if type(ids) ~= "table" or #ids == 0 then return end
    local found, groups, titles, n = {}, {}, {}, 0
    for _, id in ipairs(ids) do
        local info = E.Call(C_TradeSkillUI.GetRecipeInfo, id)
        if type(info) == "table" and E.Plain(info.learned) then
            local name = E.Str(info.name)
            if name then
                found[id] = name
                n = n + 1
                local cat = E.Num(info.categoryID)
                if cat and titles[cat] == nil then
                    local c = E.Call(C_TradeSkillUI.GetCategoryInfo, cat)
                    titles[cat] = type(c) == "table" and E.Str(c.name) or false
                end
                groups[id] = cat and titles[cat] or nil
            end
        end
    end
    if n == 0 then return end
    -- the clickable list other players can open; only good for this session
    S.links[s.code] = E.Str(E.Call(C_TradeSkillUI.GetTradeSkillListLink))
    local first = E.char.recipes[s.code] == nil
    E.char.recipes[s.code], E.char.groups[s.code] = found, groups
    if first then E.Print("%s: %d recipes read. Choose what you offer under My services.", s.name, n) end
    E.Fire("SERVICES")
    if asked and asked.s == s then finish(true) end
end

-- Reads a profession again, from my click: opens its window, reads it, and closes
-- it if it was not open before. Switches and prices are kept apart from the
-- recipes, so they stay. done(ok, how many are new); ok is false when the game
-- did not open it. That the game lets an addon open the window at all is not proven
-- in the game yet; if it says no, the player hears so at once.
function S.Reread(code, done)
    local s = S.byCode[code]
    if asked then return end
    if InCombatLockdown() then E.Print("Not in combat. Try again after the fight.") return end
    S.Scan()
    if not s.line or S.Single(code) then done(true, 0) return end
    local f = ProfessionsFrame
    local a = { s = s, had = {}, done = done, close = not (f and f:IsShown()) }
    local now = not a.close and openService()
    if now and now ~= s then a.back = now end
    for id in pairs(E.char.recipes[code] or {}) do a.had[id] = true end
    asked = a
    if not a.close and openService() == s then S.ReadRecipes() end
    if asked ~= a then return end
    local open = C_TradeSkillUI and C_TradeSkillUI.OpenTradeSkill
    if not open or E.Plain(E.Call(open, s.line)) == false then finish(false) return end
    for _, wait in ipairs({ 1.5, 2.5 }) do E.After(wait, function() if asked == a then S.ReadRecipes() end end) end
    E.After(3, function() if asked == a then finish(false) end end)
end

-- A recipe learned just now goes on the list at once, window or not
local function learnedNow(id)
    id = E.Num(id)
    if not id or not E.char then return end
    local s = S.byCode[S.CodeOf(id) or ""]
    local list = s and S.mine[s.code] and E.char.recipes[s.code]
    if not list or list[id] then return end          -- a profession never read is read whole, on opening
    list[id] = S.SpellName(id)
    if not list[id] then return end
    E.Print("%s is new in My services%s.", S.Label(s.code, id), S.IsOn(s.code, id) and ", and on offer" or "")
    E.Fire("SERVICES")
end

local pending
function later()
    if pending then return end
    pending = true
    E.After(0.6, function() pending = nil; S.ReadRecipes() end)
end
E.RegisterEvent("TRADE_SKILL_SHOW", function() tries = 0; later() end)
E.RegisterEvent("TRADE_SKILL_LIST_UPDATE", later)
E.RegisterEvent("NEW_RECIPE_LEARNED", function(id) learnedNow(id); later() end)

-------------------------------------------------------------------------------
--  Matching words to recipes
-------------------------------------------------------------------------------
local ABBR = {
    agi = "agility", int = "intellect", stam = "stamina", sta = "stamina", str = "strength",
    spi = "spirit", spr = "spirit", stats = "stat", res = "resistance", resist = "resistance", resi = "resistance",
    sp = "spellpower", spd = "spellpower", hp = "health", heal = "healing", dmg = "damage", def = "defense", regen = "regeneration",
    lifesteal = "lifestealing", crus = "crusader", icy = "icychill", armour = "armor",
    wep = "weapon", weap = "weapon", mongo = "mongoose", xmute = "transmute",
}
-- where an enchant goes
local SLOTS = {}
for slot, list in pairs({
    Weapon = "weapon weapons wep weap wpn sword dagger mace axe", ["2H weapon"] = "2h staff polearm",
    Chest = "chest chests robe robes tunic", Bracer = "bracer bracers wrist wrists",
    Gloves = "gloves glove hands", Boots = "boots boot feet shoes",
    Cloak = "cloak cloaks cape", Shield = "shield shields",
    ["Off-hand"] = "offhand oh", Necklace = "neck necklace amulet",
}) do for w in list:gmatch("%S+") do SLOTS[w] = slot end end

local STOP = set([[a an the to on in for my me your with and or of i need want wtb lf looking can anyone any someone pls plz
    please craft crafter make made mats have got own tip tips will pay recipe city it is do does who
    hi hey hello yo some paying that this from at by per each all more one two get gold here there you we us be put into some free now up as]])
for w in pairs(S.WORD) do if w ~= "transmute" and w ~= "xmute" then STOP[w] = true end end
-- words that say which item, how good or how: never enough on their own in a chat line
local WEAK = set([[weapon boots boot bracer cloak chest gloves glove shield major greater lesser minor superior mighty inferior bag robe elixir
    potion flask leather cloth mail plate iron steel bronze copper silver linen wool silk heavy light transmute conjure
    damage power every sec cast attack better skill]])
-- after a number: it counts gold or things, not what an enchant gives
local COUNTS = set("g gold gs s silver c k stack stacks slot slots x min mins")

-- One of several: "bracers" is "bracer"
local function norm(w)
    w = ABBR[w] or w
    return #w > 3 and w:find("[^s]s$") and w:sub(1, -2) or w
end

-- Words written in two parts
local function join(flat)
    return (flat:gsub(" spell power ", " spellpower "):gsub(" spell da?ma?ge? ", " spellpower "):gsub(" spell damage ", " spellpower ")
        :gsub(" life stealing ", " lifestealing "):gsub(" life steal ", " lifestealing "):gsub(" icy chill ", " icychill ")
        :gsub(" demon slaying ", " demonslaying "):gsub(" beast slayer ", " beastslayer "):gsub(" off hand ", " offhand "))
end

function S.Tokens(text)
    local out = {}
    for w in S.Flat(text):gmatch("%S+") do
        w = SLOTS[w] and norm(w) or ABBR[w] or w
        if not STOP[w] and not w:match("^%d+$") and #w > 1 then out[#out + 1] = w end
    end
    return out
end

-- For the search boxes: everything typed counts, also numbers and "enchanter"
local FILLER = set("a an the to on in for my me with and of")
function S.SearchTokens(text)
    local out = {}
    for w in S.Flat(text):gmatch("%S+") do if not FILLER[w] then out[#out + 1] = w end end
    return out
end

-------------------------------------------------------------------------------
--  Cities. "if" is Ironforge and a small word, "darn" and "og" are more than
--  cities too: these need capitals, a "to", a port word or a slash beside them.
-------------------------------------------------------------------------------
local CITY, STEMS, SHAKY = { sw = 1, ["if"] = 2, org = 3, og = 3, uc = 4, darn = 5, darna = 5, tb = 6, thunder = 6 }, {
    { "stormw", 1 }, { "ironf", 2 }, { "orgri", 3 }, { "underc", 4 }, { "darnas", 5 }, { "thunderb", 6 },
}, set("if darn og")
local TO = set("to")
local NOT_TO = set("come coming close next back going walking")          -- "come to SW" is about a person
local FROM = set("in at from near")
local AFTER_IF = set("you u i we they he she it possible the not that this there")
local TRAVEL = set("port ports portal portals tp teleport summon")

local written = {}            -- [i] = city i as this client writes it, false for one too short
local function cityOf(w)
    if CITY[w] then return CITY[w] end
    for _, s in ipairs(STEMS) do if w:sub(1, #s[1]) == s[1] then return s[2] end end
    for i, id in ipairs(S.byCode.po.spells) do
        if written[i] == nil then
            local name = S.SpellName(id)
            name = name and S.Flat(name:gsub("^[^:]+: ", "")):match("^ (.-) $")
            if name then written[i] = #name > 3 and name end          -- else the game may know it later
        end
        if written[i] == w then return i end
    end
end

-- The portal somebody means, or nil: "SW -> IF" is Ironforge, "I'm in SW" is no wish.
-- mine: only one I can open.
function S.City(text, mine)
    text = text or ""
    local shouting = not text:find("%l")
    text = text:gsub("%-+>+", " to "):gsub("=+>+", " to "):gsub(">+", " to "):gsub("\226\134\146", " to "):gsub("/", " / ")
    local raw, w = {}, {}
    for part in text:gmatch("[%w\128-\255/]+") do raw[#raw + 1] = part; w[#w + 1] = S.Fold(part) end
    local aims, named, chain = {}, {}, false
    for i, part in ipairs(w) do
        local city, prev = cityOf(part), w[i - 1] or ""
        local at = (prev == "the" or prev == "city") and i - 2 or i - 1
        local to = TO[w[at] or ""] and not NOT_TO[w[at - 1] or ""]
        local slash = prev == "/" or w[i + 1] == "/"
        if city and SHAKY[part] then
            local caps = raw[i] == part:upper() and not shouting
            local after = to and not (part == "if" and AFTER_IF[w[i + 1] or ""])
            if not (caps or after or slash or part ~= "if" and (TRAVEL[prev] or #w <= 2)) then city = nil end
        end
        if city then
            if to or chain and (prev == "/" or prev == "or" or prev == "and") then
                aims[#aims + 1] = city
                chain = true
            else
                chain = false
                if not FROM[w[at] or ""] and not FROM[prev] and not TO[prev] and w[i + 1] ~= "inn" then named[#named + 1] = city end
            end
        elseif part ~= "/" and part ~= "or" and part ~= "and" then
            chain = false
        end
    end
    for _, city in ipairs(#aims > 0 and aims or named) do
        local id = S.byCode.po.spells[city]
        if not mine or S.Knows("po", id) then return id end
    end
end

-- The camp station a line names, or nil. The longest name wins.
function S.StationIn(text)
    local flat, best, long = S.Flat(text), nil, 0
    for _, c in ipairs(E.Stations.list) do
        for i = 0, #(c.say or {}) do
            local w = i == 0 and S.Flat(S.Label("st", c.id)):sub(2, -2) or c.say[i]
            if #w > long and (flat:find(" " .. w .. " ", 1, true) or flat:find(" " .. w .. "s ", 1, true)) then best, long = c.id, #w end
        end
    end
    return best
end

-- Recipes of mine for a search: every word must be in the name.
-- Returns up to max of { code, id, name }, shortest names first.
function S.Find(code, text, max)
    local out = {}
    if code == "po" then
        local id = S.City(text, true)
        if id and S.Offers("po") then out[1] = { code = "po", id = id, name = E.char.recipes.po[id] } end
        return out
    end
    local tokens = S.Tokens(text)
    if #tokens == 0 then return out end
    for c, list in pairs(E.char.recipes) do
        if (code == "" or c == code) and S.Offers(c) then
            for id, name in pairs(list) do
                local low, all = S.Fold(name), true
                for _, w in ipairs(tokens) do
                    if not low:find(w, 1, true) then all = false break end
                end
                if all then out[#out + 1] = { code = c, id = id, name = name } end
            end
        end
    end
    table.sort(out, function(a, b)
        if #a.name ~= #b.name then return #a.name < #b.name end
        return a.id < b.id
    end)
    while #out > (max or 3) do out[#out] = nil end
    return out
end

-- The words of a recipe: { set = { word = true }, n = how many }
local parts = {}
local function wordsOf(code, id, name)
    local kept = parts[code]
    if not kept then kept = {}; parts[code] = kept end
    if kept[id] then return kept[id] end
    local e = code == "en" and E.Enchants.byId[id]
    local spell = S.SpellName(id)
    local p = { set = {}, n = 0, text = join(S.Flat(spell or name or "")) }
    -- "Mana every 5 sec" in our own list is written MP5 by everybody
    local text = p.text .. (e and join(S.Flat(e.what .. " " .. S.Label(code, id, true))) or "")
    if e and e.slot == "Chest" and e.what:find("^Stamina") then text = text .. "health " end
    if e and e.what:find("^Healing") then text = text .. "healing " end
    for w in text:gmatch("%S+") do
        local n = norm(w)
        if not STOP[w] and not w:find("^%d+$") and not (code == "en" and SLOTS[w]) and not p.set[n] then
            p.set[n] = true
            p.n = p.n + 1
        end
    end
    p.slot = e and e.slot or code == "en" and (spell or name or ""):match("^Enchant (.-) %- ") or nil
    if spell and (not e or e.label) then kept[id] = p end
    return p
end

-- The recipe of mine a chat line most likely means: its label and id, or nil.
-- Third: how sure, for whispers and for things that are switched off:
-- { slot, num, other = a number that fits none, hits, long, part, all }
-- on: only what is on offer.
function S.Guess(code, text, on)
    if code == "po" then
        local id = S.City(text, true)
        if not id or on and not S.IsOn(code, id) then return nil end
        return S.Label(code, id), id, { hits = 1, long = 9, part = 1 }
    end
    if code == "st" then
        local id = S.StationIn(text)
        if not id or not S.Knows(code, id) or on and not S.IsOn(code, id) then return nil end
        return S.Label(code, id), id, { hits = 1, long = 9, part = 1 }
    end
    local flat = join(S.Flat(text))
    local tokens, slots, any, extra = {}, {}, false, false
    for w in flat:gmatch("%S+") do
        local n = tonumber(w:match("^%d+$"))
        if n then
            tokens[#tokens + 1] = { n = n }
        elseif COUNTS[w] and tokens[#tokens] and tokens[#tokens].n then
            tokens[#tokens].n = nil                  -- "5 gold"
        else
            if code == "en" and SLOTS[w] then slots[SLOTS[w]] = true; any = true end
            if not STOP[w] then
                tokens[#tokens + 1] = { w = norm(w), slot = code == "en" and SLOTS[w] ~= nil }
            end
        end
    end
    local best
    local known = E.char.recipes[code] or {}
    local function try(id, name, at, tier)
        local mine = known[id] ~= nil
        if on and not (mine and S.IsOn(code, id)) then return end
        local e, p = code == "en" and E.Enchants.byId[id], wordsOf(code, id, name)
        -- most recipes share no word with the line: out before anything is counted
        local shares = false
        for _, t in ipairs(tokens) do if t.w and not t.slot and p.set[t.w] and #t.w >= 3 then shares = true break end end
        if not shares then return end
        local c = { id = id, mine = mine, tier = tier, order = at, score = 0, hits = 0, long = 0 }
        if any and p.slot then
            if slots[p.slot] and not (p.slot == "Weapon" and slots["2H weapon"]) then c.score, c.slot = 2, true
            elseif p.slot == "2H weapon" and slots.Weapon or p.slot == "Weapon" and slots["2H weapon"] then c.score, c.slot = 1, true
            else return end
        end
        local strong, near, seen = false, 0, {}
        for i, t in ipairs(tokens) do
            local w = t.w
            if w and not t.slot and p.set[w] and #w >= 3 and not seen[w] then
                seen[w] = true
                local weak = WEAK[w] and not (e and w == "damage" and e.what:find("^Weapon damage") and any)
                c.score = c.score + (weak and 1 or 3)
                c.hits, c.long = c.hits + 1, math.max(c.long, #w)
                if not weak then strong = true end
                -- a number beside the word: "9 str", "str bracer +9"
                for d = -2, 2 do
                    local n = tokens[i + d] and tokens[i + d].n
                    if n and n > 0 and e then
                        if n == e.n then near = math.max(near, 5 - math.abs(d)); c.num = true; strong = true else c.other = true end
                    end
                end
            elseif w and not t.slot and not p.set[w] then
                c.rest = true
            end
        end
        if not strong then return end
        c.part = c.hits / math.max(1, p.n)
        c.score = c.score + near - (e and 0 or 0.1 * (p.n - c.hits))
        -- the words in the order of the name: "minor speed" is not "Minor Haste"
        if c.hits > 1 then
            local last
            for _, t in ipairs(tokens) do
                if t.w and last and p.text:find(" " .. last .. " " .. t.w, 1, true) then c.score = c.score + 0.5 break end
                last = t.w
            end
        end
        c.on = mine and S.IsOn(code, id)
        local b = best
        local wins = not b
        if b and c.score ~= b.score then wins = c.score > b.score
        elseif b and c.on ~= b.on then wins = c.on
        elseif b and c.mine ~= b.mine then wins = c.mine
        elseif b and c.tier ~= b.tier then wins = c.tier < b.tier
        elseif b and c.order ~= b.order then wins = c.order < b.order
        elseif b then wins = id < b.id end
        if wins then best = c end
    end
    for w in flat:gmatch("%S+") do if not STOP[w] then extra = true break end end
    if not extra then return nil end
    -- enchants I don't know take part, so "crusader" never becomes something else of mine
    if code == "en" then for i, e in ipairs(E.Enchants.list) do try(e.id, nil, i, e.tier) end end
    for id, name in pairs(E.char.recipes[code] or {}) do
        if not (code == "en" and E.Enchants.byId[id]) then try(id, name, #name, 1) end
    end
    if not best or not best.mine then return nil end
    best.all = not best.rest
    return S.Label(code, best.id), best.id, best
end

-- Another rank of the same enchant is on offer
function S.LineOn(id)
    local e = E.Enchants.byId[id]
    for _, o in ipairs(E.Enchants.list) do
        if e and o.line == e.line and S.IsOn("en", o.id) then return true end
    end
    return false
end

E.On("LOGIN", function() E.After(2, S.Scan) end)
local soon
local function rescan()
    if soon then return end
    soon = true
    E.After(1, function() soon = nil; S.Scan() end)
end
E.RegisterEvent("SKILL_LINES_CHANGED", rescan)
E.RegisterEvent("SPELLS_CHANGED", rescan)
