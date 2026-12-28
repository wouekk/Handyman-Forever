-------------------------------------------------------------------------------
--  Handyman / Places.lua
--  Where providers are, and where the work is done. A provider picks one:
--    * "where I am": others see my place, and it moves with me;
--    * a meeting point: that place is shown, and where I am stays with me;
--  and beside it "I come to you", for a price. The customer then waits in an inn
--  or city.
--  Message: P~map~x~y~point~fee~label. x and y go from 0 to 1000 and are empty
--  when the player doesn't want to be on the map; point is 1 for a meeting point;
--  fee is "-" for who doesn't travel. Every open provider since 0.18.0 sends one,
--  also with nothing in it, so it says too that the other side knows stacks and
--  travel. Older versions ignore it.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E
local N = E.Net

local L = {}
E.Places = L

local LABEL = 40                -- bytes of a place's name
local MOVED = 15                -- yards that count as another place
local MAX = 500
local of = {}                   -- [key] = { map, x, y, point, fee, label, at }

-------------------------------------------------------------------------------
--  Maps
-------------------------------------------------------------------------------
local function info(map)
    local i = map and map > 0 and E.Call(C_Map and C_Map.GetMapInfo, map)
    return type(i) == "table" and i or nil
end

-- The zone or city a map belongs to: a floor or a cave counts as the zone around it
local ZONE = 3
function L.Zone(map)
    for _ = 1, 6 do
        local i = info(map)
        local kind, up = i and E.Num(i.mapType), i and E.Num(i.parentMapID)
        if not kind or kind <= ZONE or not up or up == 0 then break end
        map = up
    end
    return map and map > 0 and map or nil
end

function L.ZoneName(map)
    local i = info(L.Zone(map))
    return i and E.Str(i.name) or nil
end

-- A spot on a map in the game's own measure: continent, yards north, yards west
function L.World(map, x, y)
    if not map or map == 0 or not x or not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local continent, pos = E.Call(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    continent = E.Num(continent)
    if not continent or type(pos) ~= "table" then return nil end
    local north, west = pos:GetXY()
    north, west = E.Num(north), E.Num(west)
    if not north or not west then return nil end
    return continent, north, west
end

-- Where I stand: map, x, y. Nothing in dungeons, where the game doesn't say.
function L.Here()
    local map = E.Num(E.Call(C_Map and C_Map.GetBestMapForUnit, "player"))
    local pos = map and E.Call(C_Map.GetPlayerMapPosition, map, "player")
    if type(pos) ~= "table" then return map end
    local x, y = pos:GetXY()
    x, y = E.Num(x), E.Num(y)
    if not x or not y or x == 0 and y == 0 then return map end
    return map, x, y
end

-- "Trade District", else the name of the zone
function L.HereName()
    local map = E.Num(E.Call(C_Map and C_Map.GetBestMapForUnit, "player"))
    return E.Clean(E.Str(E.Call(GetSubZoneText)) or L.ZoneName(map) or E.Str(E.Call(GetRealZoneText)) or "", LABEL)
end

function L.Resting() return E.Plain(E.Call(IsResting)) == true end

-- "Trade District, Stormwind City"
function L.Name(p)
    if not p then return nil end
    local zone, label = L.ZoneName(p.map), p.label
    if not label or label == "" then return zone end
    return zone and zone ~= label and not label:find(zone, 1, true) and label .. ", " .. zone or label
end

-------------------------------------------------------------------------------
--  Mine: E.char.meet = { spot = { map, x, y, label } or nil, come, fee }
-------------------------------------------------------------------------------
local function meet() return E.char.meet end

function L.Spot() return meet().spot end
-- What I ask for the way, or nil when I don't travel
function L.Fee() return meet().come and meet().fee or nil end

local function mineChanged() E.Offer.Reselect() E.Fire("PLACE") E.Fire("OPEN") end

function L.SetSpot(spot) meet().spot = spot; mineChanged() end
function L.SetHere()
    local map, x, y = L.Here()
    if not x then E.Print("The game doesn't say where you are in here. Try again outside.") return end
    L.SetSpot({ map = map, x = x, y = y, label = L.HereName() })
end

-- The pin the player put on the world map
function L.MapPin()
    local p = E.Call(C_Map and C_Map.GetUserWaypoint)
    if type(p) ~= "table" or type(p.position) ~= "table" then return nil end
    local x, y = E.Num(p.position.x), E.Num(p.position.y)
    return x and y and { map = E.Num(p.uiMapID) or 0, x = x, y = y, label = "" } or nil
end

function L.SetCome(on) meet().come = on and true or false; mineChanged() end
function L.SetFee(copper) meet().fee = copper; mineChanged() end

-- Is my own place on other players' maps? Who was on the market before 0.18.0 is
-- told first, and has a minute to say no.
local function shares()
    local told = E.db.mapTold
    return E.P.zone and E.P.onMap and told ~= nil and time() - told >= 60
end

-- What others hear of me: a place like in `of`
function L.Mine()
    local spot = L.Spot()
    if spot then
        return { map = spot.map, x = E.P.onMap and spot.x or nil, y = E.P.onMap and spot.y or nil, label = spot.label, point = true, fee = L.Fee() }
    end
    if not shares() then return { map = 0, label = "", fee = L.Fee() } end
    local map, x, y = L.Here()
    return { map = map or 0, x = x, y = y, label = map and L.HereName() or "", fee = L.Fee() }
end

local function whole(v) return v and math.max(0, math.min(1000, math.floor(v * 1000 + 0.5))) or "" end
local function pack(p)
    return N.Pack("P", p.map, whole(p.x), whole(p.y), p.point and 1 or 0, p.fee or "-", N.Word(p.label or "", LABEL))
end

local function speaks() return E.char and E.char.open and not E.Test.on and #E.Services.Offered() > 0 end

-- For everybody, or for one newcomer (Market calls this after the offers)
local said, saidAt, saidPlace = nil, 0, nil
function L.Tell(to)
    if not speaks() then return end
    local p = L.Mine()
    local text = pack(p)
    N.Send(text, to, "P")
    if not to then said, saidAt, saidPlace = text, GetTime(), p end
end

local function far(a, b)
    if a.map ~= b.map or (a.x == nil) ~= (b.x == nil) then return true end
    if not a.x then return false end
    local _, n1, w1 = L.World(a.map, a.x, a.y)
    local _, n2, w2 = L.World(b.map, b.x, b.y)
    if not n1 or not n2 then return math.abs(a.x - b.x) + math.abs(a.y - b.y) > 0.01 end
    return (n1 - n2) ^ 2 + (w1 - w2) ^ 2 > MOVED ^ 2
end

-- While I walk: every 20 seconds at most, less often with many players around
local function gap() return math.max(20, math.min(120, E.Market.Players() / 4)) end
local function walk()
    if not speaks() or N.state ~= "live" then said = nil return end
    if said and GetTime() - saidAt < gap() or E.Plain(E.Call(UnitOnTaxi, "player")) then return end
    local p = L.Mine()
    if said and not far(p, saidPlace) and p.fee == saidPlace.fee and p.point == saidPlace.point and p.label == saidPlace.label then return end
    L.Tell()
end

-- After a click of mine it goes out at once, or as soon as I'm done clicking
local soon
E.On("PLACE", function()
    if soon then return end
    soon = true
    E.After(1.5, function()
        soon = nil
        if speaks() and pack(L.Mine()) ~= said then L.Tell() end
    end)
end)

-------------------------------------------------------------------------------
--  Theirs
-------------------------------------------------------------------------------
-- The place of somebody on the offers board
function L.Of(d)
    if d.me then return L.Mine() end
    return d.demo and d.place or of[d.key]
end

-- Does their version know stacks and travel?
function L.Knows(d) return d.demo or of[d.key] ~= nil end

function L.Drop(key)
    if of[key] then of[key] = nil; E.Fire("PLACES") end
end
function L.Forget() of = {}; E.Fire("PLACES") end

N.On("P", function(from, f)
    local map, fee = N.Int(f[2], 0, 99999), f[6] ~= "-" and N.Int(f[6], 0, E.MAX_PRICE) or nil
    if not map or not f[7] or f[6] ~= "-" and not fee then return end
    local x, y = N.Int(f[3], 0, 1000), N.Int(f[4], 0, 1000)
    local old = of[from.key]
    if not old then
        local n = 0
        for _ in pairs(of) do n = n + 1 end
        if n >= MAX then return end
    end
    local p = { map = map, x = x and y and x / 1000, y = x and y and y / 1000, point = f[5] == "1", fee = fee, label = E.Clean(f[7], LABEL), at = GetTime() }
    if not p.x or not p.y then p.x, p.y = nil, nil end
    of[from.key] = p
    if not old or old.map ~= p.map or old.x ~= p.x or old.y ~= p.y then E.Fire("PLACES") end
    -- where they are on the list: only what the list shows
    if not old or old.map ~= p.map or old.fee ~= p.fee or old.point ~= p.point or old.label ~= p.label then E.Market.Moved() end
end)

-- Is this provider in my zone, or do they meet there?
function L.IsNear(d, zone)
    if not zone then return false end
    local p = L.Of(d)
    return L.Zone(d.map) == zone or p ~= nil and L.Zone(p.map) == zone
end
function L.MyZone() return L.Zone(E.Num(E.Call(C_Map and C_Map.GetBestMapForUnit, "player"))) end

-- Puts the game's own map pin there, from my click
function L.Guide(p)
    if not p or not p.x then return end
    local name, at = L.Name(p) or "Meeting point", ("%d, %d"):format(p.x * 100 + 0.5, p.y * 100 + 0.5)
    local ok = UiMapPoint and E.Plain(E.Call(C_Map.CanSetUserWaypointOnMap, p.map)) ~= false
        and pcall(function() C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(p.map, p.x, p.y)) end)
    if ok then E.Call(C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
    E.Print(ok and "Marked on your map: %s (%s)." or "It is at %s (%s).", name, at)
end

-------------------------------------------------------------------------------
--  Told once: who joined the market before places were part of it
-------------------------------------------------------------------------------
local function tellMe()
    if not E.P.market or E.db.mapTold or not E.char then return end
    if InCombatLockdown() then E.After(30, tellMe) return end
    E.db.mapTold = time()
    if not (E.P.onMap and E.P.zone) then return end
    E.Bar.Popup({
        head = "New: you are on the map", line = "While you are open for work, other Handyman users see where you are.",
        icon = "Interface\\Icons\\INV_Misc_Map_01", id = "map", must = true,
        yes = "OK", no = "Hide my place", onNo = function()
            E.P.onMap = false
            E.Fire("PLACE")
            E.UI.Refresh()
        end,
    })
end

E.On("SWITCH_MARKET", function(on) if on then E.db.mapTold = E.db.mapTold or 0 end end)      -- the Join button says it
E.On("GONE", function(key) if key then L.Drop(key) end end)
E.On("HIDE", function(key) if key then L.Drop(key) end end)
E.On("LOGIN", function()
    E.After(20, tellMe)
    E.Every(5, walk)
    E.Every(60, function()
        for k, p in pairs(of) do
            if GetTime() - p.at > 1200 or not E.Market.offers[k] and GetTime() - p.at > 300 then L.Drop(k) end
        end
    end)
end)
