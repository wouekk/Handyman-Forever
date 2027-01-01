-------------------------------------------------------------------------------
--  Handyman / Stations.lua
--  Camp stations: what a profession can put up at a campfire for everybody near
--  it, the Loom or the Arcane Salvager. Only the better ones, from a skill of 125
--  on; the first one of each profession is a buff that anybody has at 20.
--  Ids were checked on Forever data (1 Jan 2027).
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E

local C = {}
E.Stations = C

-- id: the recipe that makes it. item: what is put down. line, need: the profession
-- and the skill it takes. say: what players call it in chat; without it the words are
-- too common to tell ("anvil", "field guide").
C.list = {
    { id = 1263078, item = 279990, line = 171, need = 300, name = "Alchemy Laboratory", say = { "alchemy laboratory", "alchemy lab", "alch lab" } },
    { id = 1263005, item = 279970, line = 171, need = 140, name = "Fermenter", say = { "fermenter" } },
    { id = 1263073, item = 279955, line = 164, need = 300, name = "Master Forge", say = { "master forge" } },
    { id = 1263041, item = 279988, line = 164, need = 140, name = "Anvil" },
    { id = 1263067, item = 279982, line = 185, need = 300, name = "Iron Oven", say = { "iron oven" } },
    { id = 1262978, item = 279957, line = 185, need = 140, name = "Cookie's Feast", say = { "cookie s feast", "cookies feast" } },
    { id = 1263082, item = 279987, line = 333, need = 300, name = "Arcane Forge", say = { "arcane forge" } },
    { id = 1263056, item = 279985, line = 333, need = 140, name = "Arcane Salvager", say = { "arcane salvager", "salvager" } },
    { id = 1263083, item = 279989, line = 202, need = 300, name = "Anarchist's Workbench", say = { "anarchist s workbench", "anarchists workbench", "anarchist workbench" } },
    { id = 1263034, item = 279949, line = 202, need = 140, name = "Repair Bot", say = { "repair bot" } },
    { id = 1263001, item = 279951, line = 129, need = 300, name = "Plague Doctor's Laboratory", say = { "plague doctor s laboratory", "plague doctors laboratory", "plague doctor laboratory", "plague doctor s lab", "plague doctor lab" } },
    { id = 1262996, item = 279940, line = 129, need = 140, name = "Toxin Study", say = { "toxin study" } },
    { id = 1262998, item = 279966, line = 356, need = 300, name = "Fishing Hut", say = { "fishing hut" } },
    { id = 1262990, item = 279965, line = 356, need = 140, name = "Fishing Rack", say = { "fishing rack" } },
    { id = 1263070, item = 279947, line = 182, need = 300, name = "Seed Hybridizer", say = { "seed hybridizer", "hybridizer" } },
    { id = 1262980, item = 279964, line = 182, need = 140, name = "Greenhouse", say = { "greenhouse" } },
    { id = 1263079, item = 279945, line = 165, need = 300, name = "Sewing Machine", say = { "sewing machine" } },
    { id = 1263031, item = 279941, line = 165, need = 125, name = "Tanning Rack", say = { "tanning rack" } },
    { id = 1263071, item = 279952, line = 186, need = 300, name = "Molten Foundry", say = { "molten foundry" } },
    { id = 1262975, item = 279948, line = 186, need = 140, name = "Rock Garden", say = { "rock garden" } },
    { id = 1262982, item = 279938, line = 393, need = 300, name = "Trapper's Workbench", say = { "trapper s workbench", "trappers workbench", "trapper workbench" } },
    { id = 1262985, item = 279969, line = 393, need = 140, name = "Field Guide" },
    { id = 1263080, item = 279959, line = 197, need = 300, name = "Loom", say = { "loom" } },
    { id = 1263032, item = 279943, line = 197, need = 140, name = "Spinning Wheel", say = { "spinning wheel" } },
}
C.PROFESSION = { [171] = "Alchemy", [164] = "Blacksmithing", [185] = "Cooking", [333] = "Enchanting", [202] = "Engineering", [129] = "First Aid",
    [356] = "Fishing", [182] = "Herbalism", [165] = "Leatherworking", [186] = "Mining", [393] = "Skinning", [197] = "Tailoring" }

C.byId = {}
for i, s in ipairs(C.list) do
    s.order = i
    C.byId[s.id] = s
end
