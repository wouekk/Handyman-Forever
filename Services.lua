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
}
S.byCode, S.byLine = {}, {}
for i, s in ipairs(S.list) do
    s.order = i
    s.icon = ICONS .. s.icon
    S.byCode[s.code] = s
    if s.line then S.byLine[s.line] = s end
end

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
    end
    return out
end

function S.Scan()
    if not E.char then return end
    local lines, mine = skillLines(), {}
    local _, class = UnitClass("player")
    for _, s in ipairs(S.list) do
        if s.code == "lo" then
            if class == "ROGUE" and knows(1804) then
                mine.lo = lines[633] or { rank = (E.Num(E.Call(UnitLevel, "player")) or 1) * 5, max = 0 }
            end
        elseif s.line then
            mine[s.code] = lines[s.line]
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
function S.SetPrice(code, id, copper) item(code, id).price = copper end

-- Its own price, else the one for the whole service. 0 is a tip.
function S.Price(code, id)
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

-- The words a search looks in
local words = {}
local function haystack(code, id)
    local k = code .. id
    if not words[k] then
        local e = code == "en" and E.Enchants.byId[id]
        local text = S.Label(code, id) .. " " .. (S.SpellName(id) or "") .. (e and " " .. e.what or "")
        if not S.SpellName(id) then return text:lower() end
        words[k] = text:lower()
    end
    return words[k]
end

function S.Match(code, id, tokens)
    local h = haystack(code, id)
    for _, w in ipairs(tokens) do if not h:find(w, 1, true) then return false end end
    return true
end

-- Every id of a service in the order it is shown: enchants by slot, the rest by name
local function order(code, ids)
    local by, src = {}, E.Enchants
    for i, e in ipairs(src.list) do by[e.id] = i end
    table.sort(ids, function(a, b)
        local x, y = code == "en" and by[a] or 1e6, code == "en" and by[b] or 1e6
        if x ~= y then return x < y end
        local p, q = S.Label(code, a), S.Label(code, b)
        if p ~= q then return p < q end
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
    for _, fn in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsNPCCrafting" }) do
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

local asked                                   -- the profession S.Reread opened: { s, had, done, close }
local function finish(ok)
    local a = asked
    asked = nil
    if ok and a.close then E.Call(C_TradeSkillUI.CloseTradeSkill) end
    local new = 0
    for id in pairs(E.char.recipes[a.s.code] or {}) do if not a.had[id] then new = new + 1 end end
    a.done(ok, new)
end

function S.ReadRecipes()
    local s = openService()
    if not s or not S.mine[s.code] then return end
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
-- did not open it.
function S.Reread(code, done)
    local s = S.byCode[code]
    if asked then return end
    if InCombatLockdown() then E.Print("Not in combat. Try again after the fight.") return end
    S.Scan()
    if not s.line or S.Single(code) then done(true, 0) return end
    local f = ProfessionsFrame
    local a = { s = s, had = {}, done = done, close = not (f and f:IsShown()) }
    for id in pairs(E.char.recipes[code] or {}) do a.had[id] = true end
    asked = a
    if not a.close and openService() == s then S.ReadRecipes() end
    if asked ~= a then return end
    E.Call(C_TradeSkillUI and C_TradeSkillUI.OpenTradeSkill, s.line)
    for _, wait in ipairs({ 1.5, 2.5 }) do C_Timer.After(wait, function() if asked == a then S.ReadRecipes() end end) end
    C_Timer.After(3, function() if asked == a then finish(false) end end)
end

-- A recipe learned just now goes on the list at once, window or not
local function learnedNow(id)
    id = E.Num(id)
    if not id or not E.char then return end
    local info = C_TradeSkillUI and E.Call(C_TradeSkillUI.GetProfessionInfoByRecipeID, id)
    local s = type(info) == "table" and (S.byLine[E.Num(info.professionID) or 0] or S.byLine[E.Num(info.parentProfessionID) or 0])
        or E.Enchants.byId[id] and S.byCode.en
    local list = s and S.mine[s.code] and E.char.recipes[s.code]
    if not list or list[id] then return end          -- a profession never read is read whole, on opening
    list[id] = S.SpellName(id)
    if not list[id] then return end
    E.Print("%s is new in My services%s.", S.Label(s.code, id), S.IsOn(s.code, id) and ", and on offer" or "")
    E.Fire("SERVICES")
end

local pending
local function later()
    if pending then return end
    pending = true
    C_Timer.After(0.6, function() pending = nil; S.ReadRecipes() end)
end
E.RegisterEvent("TRADE_SKILL_SHOW", later)
E.RegisterEvent("TRADE_SKILL_LIST_UPDATE", later)
E.RegisterEvent("NEW_RECIPE_LEARNED", function(id) learnedNow(id); later() end)

-------------------------------------------------------------------------------
--  Matching words to recipes
-------------------------------------------------------------------------------
local ABBR = {
    agi = "agility", int = "intellect", stam = "stamina", sta = "stamina", str = "strength",
    spi = "spirit", spr = "spirit", wep = "weapon", weap = "weapon", mongo = "mongoose",
    ["2h"] = "2h", bracers = "bracer", glove = "gloves", boot = "boots", chests = "chest",
    sw = "stormwind", ["if"] = "ironforge", darn = "darnassus", org = "orgrimmar", og = "orgrimmar",
    uc = "undercity", tb = "thunder", xmute = "transmute", robes = "robe", bags = "bag",
}
local STOP = {}
for w in ([[a an the to on in for my me your with and or of i need want wtb lf looking can anyone any someone pls plz
    please enchant enchanting enchanter enchants chant craft crafter make made mats have got own tip tips will pay
    recipe portal port ports city it is do does who]]):gmatch("%S+") do STOP[w] = true end
-- words that say which item, not which effect: never enough on their own in a chat line
local WEAK = {}
for w in ([[weapon boots bracer cloak chest gloves shield major greater lesser minor superior bag robe elixir
    potion flask leather cloth mail plate iron steel bronze copper silver gold linen wool silk]]):gmatch("%S+") do WEAK[w] = true end

function S.Tokens(text)
    local out = {}
    text = (text or ""):lower():gsub("[^%w\128-\255%s]", " ")
    for w in text:gmatch("%S+") do
        w = ABBR[w] or w
        if not STOP[w] and not w:match("^%d+$") and #w > 1 then out[#out + 1] = w end
    end
    return out
end

-- Recipes of mine for a search: every word must be in the name.
-- Returns up to max of { code, id, name }, shortest names first.
function S.Find(code, text, max)
    local tokens = S.Tokens(text)
    local out = {}
    if #tokens == 0 then return out end
    for c, list in pairs(E.char.recipes) do
        if (code == "" or c == code) and S.Offers(c) then
            for id, name in pairs(list) do
                local low, all = name:lower(), true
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

-- The recipe of mine a chat line most likely means: its label and id, or nil
function S.Guess(code, text)
    local tokens, best, bestScore = S.Tokens(text), nil, 0
    for id, name in pairs(E.char.recipes[code] or {}) do
        local low, score, strong = haystack(code, id), 0, false
        for _, w in ipairs(tokens) do
            if #w >= 3 and low:find(w, 1, true) then
                score = score + (WEAK[w] and 1 or 3)
                if not WEAK[w] and #w >= 4 then strong = true end
            end
        end
        score = score - #name / 1000
        if strong and (score > bestScore or (score == bestScore and best and id < best)) then
            best, bestScore = id, score
        end
    end
    if best then return S.Label(code, best), best end
end

E.On("LOGIN", function() C_Timer.After(2, S.Scan) end)
local soon
local function rescan()
    if soon then return end
    soon = true
    C_Timer.After(1, function() soon = nil; S.Scan() end)
end
E.RegisterEvent("SKILL_LINES_CHANGED", rescan)
E.RegisterEvent("SPELLS_CHANGED", rescan)
