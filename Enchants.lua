-------------------------------------------------------------------------------
--  Handyman / Enchants.lua
--  The enchants of WoW Forever by what they give. In every line the best one
--  comes first; it is the "top" enchant for that stat and slot. Spell ids and
--  numbers were checked against Forever data on 25 Dec 2026, the lower ranks and
--  Revelation on 27 Dec. Not in here: Insight and Recovery (ids not known yet)
--  and ranks whose number no source gives.
--    slot | what it gives | spell:number spell:number ...
--  % stands for the number. A line that starts with - has no top enchant.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E

local DATA = [[
Weapon|Crusader|20034
Weapon|Spell power +%|22749:30
Weapon|Healing +%|22750:55
Weapon|Agility +%|23800:15
Weapon|Strength +%|23799:15
Weapon|Intellect +%|23804:22
Weapon|Spirit +%|23803:22
Weapon|Weapon damage +%|20031:5 13943:4 13693:3 13503:2 7788:1
Weapon|Lifestealing|20032
Weapon|Unholy Weapon|20033
Weapon|Icy Chill|20029
Weapon|Fiery Weapon|13898
Weapon|Revelation|1248805
-Weapon|Demonslaying|13915
-Weapon|Beast damage +%|13653:6 7786:2
-Weapon|Elemental damage +%|13655:6
-Weapon|Winter's Might|21931
2H weapon|Spell power +%|1219580:65 1248607:55
2H weapon|Healing +%|1248636:100
2H weapon|Agility +%|27837:25 1248510
2H weapon|Strength +%|1248668:25 1248511:15
2H weapon|Intellect +%|20036:9 7793:5
2H weapon|Spirit +%|20035:9 13380:5
2H weapon|Weapon damage +%|20030:9 13937:7 13695:6 13529:5 7745:4
Chest|All stats +%|20025:4 13941:3 13700:2 13626:1
Chest|Intellect +%|20028:10 13917:8 13663:6 13607:4 7776:3 7443:2
Chest|Stamina +%|20026:10 13858:8 13640:6 7857:4 7748:3 7420:2
-Chest|Absorbs % damage|1249071:50 13538:25 7426:10
Bracer|Spell power +%|1220624:16
Bracer|Healing +%|23802:24 1248498:16 1248459:8
Bracer|Intellect +%|1248661:9 20008:7 13822:5 13622:3 1248458:3
Bracer|Stamina +%|20011:9 13945:7 13648:5 13501:4 7457:3 7418:2
Bracer|Agility +%|1248599:9 1248500:7 1248497:5 1248460:4 7779:3
Bracer|Strength +%|20010:9 13939:7 13661:5 13536:4 7782:3
Bracer|Spirit +%|20009:9 13846:7 13642:5 7859:4 7766:3
Bracer|Defense +%|1248665:9 13931:7 13646 7428:3
Bracer|Mana every 5 sec +%|23801:4
Gloves|Agility +%|25080:15 20012:10 13815:7
Gloves|Strength +%|1248640:15 20013:10 13887:7
Gloves|Healing +%|25079:35
Gloves|Fire damage +%|25078:20
Gloves|Frost damage +%|25074:20
Gloves|Shadow damage +%|25073:20
Gloves|Arcane damage +%|1213626:20
Gloves|Holy damage +%|1213622:20
Gloves|Nature damage +%|1248645:20
Gloves|Attack and cast speed +%%|13948:1
Gloves|Threat +%%|25072:2
-Gloves|Herbalism +%|13868:5 13617:2
-Gloves|Mining +%|13841:5 13612:2
-Gloves|Skinning +%|1248528:10 13698:5
-Gloves|Fishing|13620
-Gloves|Riding speed|13947
-Gloves|Lotus Claw|1294054
Boots|Run speed +%%|1328948:8 13890:4
Boots|Agility +%|20023:7 13935:5 13637:4 7867:3
Boots|Stamina +%|20020:7 13836:5 13644:4 7863:3
Boots|Spirit +%|20024:5 13687:4
Cloak|Agility +%|1219587:5 13882:3 13419:3
Cloak|Dodge +%%|25086:1
Cloak|Armor +%|20015:70 13746:60 13635:30 13421:20 7771:10
Cloak|All resistances +%|20014:5 13794:3 7454:2
Cloak|Fire resistance +%|25081:15 13657:12 7861:10
Cloak|Nature resistance +%|25082:15
-Cloak|Shadow resistance +%|13522:10
Cloak|Threat -%%|25084:2
Cloak|Better stealth|25083
Shield|Critical strike +%%|1220623:1
Shield|Stamina +%|1219581:12 20017:9 13817:7 13631:5 13378:3
Shield|Spirit +%|20016:9 13905:7 13659:5 13485:3
-Shield|Frost resistance +%|13933:8
-Shield|Block +%%|13689:2
-Shield|Armor +%|13464:30
Off-hand|Intellect +%|1219577:9
Off-hand|Spirit +%|1219578:12
Off-hand|Intellect +6, spirit +5|1219579
Necklace|Spell power +%|1249057:6
Necklace|Healing +%|1249058:11
Necklace|Agility +%|1249059:5
Necklace|Strength +%|1249019:5
Necklace|Defense|1249060
]]

-- Stats are shown short, the way players write them. A search finds both.
local SHORT = {
    ["All stats"] = "ALL STATS", Intellect = "INT", Stamina = "STA", Agility = "AGI", Strength = "STR", Spirit = "SPI",
    ["Spell power"] = "SP", Healing = "HEAL", Defense = "DEF", ["Mana every 5 sec"] = "MP5", Armor = "ARMOR",
    ["Weapon damage"] = "WEAPON DMG", ["Beast damage"] = "BEAST DMG", ["Elemental damage"] = "ELEMENTAL DMG", ["Fire damage"] = "FIRE DMG", ["Frost damage"] = "FROST DMG",
    ["Shadow damage"] = "SHADOW DMG", ["Arcane damage"] = "ARCANE DMG", ["Holy damage"] = "HOLY DMG",
    ["Nature damage"] = "NATURE DMG", ["All resistances"] = "ALL RES", ["Fire resistance"] = "FIRE RES",
    ["Frost resistance"] = "FROST RES", ["Nature resistance"] = "NATURE RES", ["Shadow resistance"] = "SHADOW RES",
    ["Attack and cast speed"] = "HASTE", ["Run speed"] = "RUN SPEED", ["Critical strike"] = "CRIT", Dodge = "DODGE",
    Block = "BLOCK", Threat = "THREAT", ["Better stealth"] = "STEALTH", ["Intellect +6, spirit +5"] = "INT +6, SPI +5",
}

local X = { list = {}, byId = {} }
E.Enchants = X

-- { id, slot, line, tier, top, label, n }: tier 1 is the best of its line, n its number
local line = 0
for low, slot, what, spells in DATA:gmatch("(%-?)([^|\n]+)|([^|\n]+)|([^\n]+)") do
    line = line + 1
    local stat, rest = what:match("^(.-)( [+-]%%.*)$")
    local short = (SHORT[stat or what] or stat or what) .. (rest or "")
    local tier = 0
    for id, n in spells:gmatch("(%d+):?(%d*)") do
        tier = tier + 1
        local label
        if n ~= "" then
            label = short:gsub("%%", n, 1)                      -- a second % stays: "+1%"
        elseif not what:find("%", 1, true) then
            label = short
        end
        local e = { id = tonumber(id), slot = slot, line = line, tier = tier, top = tier == 1 and low == "", label = label, what = what, n = tonumber(n) }
        X.list[#X.list + 1] = e
        X.byId[e.id] = e
    end
end

-- "Intellect +5" when the number is not in the list: the game's own text has it
function X.Label(e)
    if not e.label then
        local text = C_Spell and E.Str(E.Call(C_Spell.GetSpellDescription, e.id))
        local n = text and text:match("by %+?(%d+)")
        local best
        for _, o in ipairs(X.list) do if o.line == e.line and o.tier == 1 then best = o end end
        if n then e.label = best.label:gsub("%d+", n, 1)
        else return best.label:gsub(" %+%d+.*$", "") .. ", lower rank" end
    end
    return e.label
end
