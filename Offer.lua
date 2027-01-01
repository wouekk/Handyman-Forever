-------------------------------------------------------------------------------
--  Handyman / Offer.lua
--  Being open for work, the advert line, and the small bar that posts it.
--  The game only lets a chat line out on a click, so nothing posts by itself:
--  the bar shows when the next advert may go.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E
local S, T = E.Services, E.Theme

local O = {}
E.Offer = O

O.GAP = 180            -- seconds between adverts in the same channel
-- In front of every offer. The game lets nobody send a colour, so it goes out as
-- plain words and every Handyman paints it for its own player (O.Shown).
local TAG = "[Handyman] "
O.MAX = 250 - #TAG     -- bytes for the offer itself in one chat line

function O.SetOpen(on)
    if on and #S.Offered() == 0 then
        E.Print("Switch on at least one service first.")
        return false
    end
    E.char.open = on
    E.Fire("OPEN")
    return true
end

-- After a change to the ticks or prices
function O.Changed()
    if E.char.open and #S.Offered() == 0 then
        O.SetOpen(false)
        E.Print("Nothing is on offer now, so you are closed.")
    end
    O.Reselect()
    E.Fire("OPEN")
end

-------------------------------------------------------------------------------
--  The line
-------------------------------------------------------------------------------
local NAMES = { po = "Portals", fw = "Mage food and water", su = "Summons", tp = "Portal with pickup (I come to your inn)" }

local services = false       -- am I in a services channel?

function O.InAdvert(code) return E.char.adSkip[code] ~= true end

-- Class services go to the services channel where there is one, the rest to Trade
local function fits(s, place)
    if place.kind == "services" then return s.class ~= nil end
    return not (s.class and services)
end

-- How the line writes one thing: "Crusader", "Bracer INT +9", "Stormwind"
local function short(code, id)
    if id == 0 then return "and more" end
    if code == "en" then
        local full, bare = S.Label(code, id), S.Label(code, id, true)
        return full:find("^Weapon: %u%l") and bare or (full:gsub(": ", " ", 1))
    end
    return (S.Label(code, id):gsub("^[^:]+: ", ""))
end

-- What Handyman fills in, in this order, and my own words around it: a text is a
-- row of words and of the numbers of these three. Nothing of mine: just the three.
local LIST, WHERE, TAIL = 1, 2, 3
local PLAIN = { "WTS ", LIST, WHERE, TAIL }

local function join(parts, fill)
    local out = ""
    for _, p in ipairs(parts) do
        local t = fill[p] or p
        if fill[p] and out:find("[.!?]$") then t = t:gsub("^%. ?", " ") end      -- "Cheap!" and ". Whisper me!"
        out = out .. t
    end
    return out
end

-- The line for a channel, and what it was filled in with. place: one of O.Places();
-- without one, everything that is ticked. bare: without my skill numbers, to compare
-- two lines. own: my own words around it.
local function write(noLink, place, bare, own)
    local list = {}
    for _, s in ipairs(S.Offered()) do
        if O.InAdvert(s.code) and (not place or fits(s, place)) then list[#list + 1] = s end
    end
    if #list == 0 then return "", { "", "", "" } end
    local parts, craft = {}, false
    for i, s in ipairs(list) do
        local rank, on = S.mine[s.code].rank, S.OnList(s.code)
        -- one price for all goes in front, different prices behind each thing
        local same = on[1].price
        for _, it in ipairs(on) do if it.price ~= same then same = nil end end
        local cost = same and same > 0 and E.Money(same) or ""
        if S.ByStack(s.code) then
            cost = ""
            for i, it in ipairs(on) do
                local n, price = S.Bundle(s.code, it.id)
                local words = price > 0 and S.Stacks(n) .. " for " .. E.Money(price) or ""
                if i == 1 then cost = words elseif words ~= cost then cost = "" break end
            end
        end
        local p = { name = NAMES[s.code] or s.name, rank = rank > 0 and not bare and " " .. rank or "", on = {}, n = 0, code = s.code,
            price = cost ~= "" and " (" .. cost .. ")" or "" }
        if not S.Single(s.code) and s.code ~= "fw" and not (#on == 1 and on[1].id == 0) then
            for _, it in ipairs(on) do
                p.on[#p.on + 1] = short(s.code, it.id) .. (not same and it.price > 0 and " " .. E.Money(it.price) or "")
            end
        end
        parts[i] = p
        craft = craft or (s.line ~= nil and s.code ~= "lo")
    end
    -- where: only what I set myself
    local spot, fee = E.Places.Spot(), E.Places.Fee()
    local where = spot and E.Places.Name(spot)
    where = where and ". Meet at " .. where or ""
    if fee then where = where .. ". I can come to your inn" .. (fee > 0 and " (+" .. E.Money(fee) .. ")" or "") end
    local fill = { [WHERE] = where, [TAIL] = craft and ". Your mats, tips welcome. Whisper me!" or ". Whisper me!" }
    local function whole()
        local out = {}
        for i, p in ipairs(parts) do
            local t = (p.link or p.name .. p.rank) .. p.price
            if p.n > 0 then
                t = t .. ": " .. table.concat(p.on, ", ", 1, p.n)
                if p.n < #p.on then t = t .. " +" .. (#p.on - p.n) .. " more" end
            end
            out[i] = t
        end
        fill[LIST] = table.concat(out, "; ")
        return join(own or PLAIN, fill)
    end
    -- Every service I offer is named, so what matters less goes first: my skill
    -- numbers, "your mats", the prices. Only then does a service stay out.
    for _, less in ipairs({
        function() for _, p in ipairs(parts) do p.rank = "" end end,
        function() fill[TAIL] = ". Whisper me!" end,
        function() for _, p in ipairs(parts) do p.price = "" end end,
    }) do
        if #whole() > O.MAX then less() end
    end
    while #parts > 1 and #whole() > O.MAX do parts[#parts] = nil end
    -- every service names its things in turn, as long as they fit
    local function name(most)
        local grew = true
        while grew do
            grew = false
            for _, p in ipairs(parts) do
                if p.n < math.min(#p.on, most) and not p.full then
                    p.n = p.n + 1
                    if #whole() > O.MAX then p.n = p.n - 1; p.full = true else grew = true end
                end
            end
        end
    end
    -- One thing of each, then my recipe lists as links anybody can click, then the
    -- rest. A link is long: put in first, it took the room of the services after it.
    name(1)
    if E.P.link and not noLink then
        for _, p in ipairs(parts) do
            p.link = S.links[p.code]
            if p.link and #whole() > O.MAX then p.link = nil end
        end
    end
    name(math.huge)
    return whole(), fill
end

-- The line Handyman writes
function O.Auto(noLink, place, bare)
    return (write(noLink, place, bare))
end

-------------------------------------------------------------------------------
--  My own text, one per kind of channel. It holds no escape codes: the game
--  refuses a line with broken ones, and a recipe link is only good for one
--  session. "[Enchanting]" stands for the link.
--  It follows what I pick: own.parts are my words around the list of services, the
--  meeting place and the ending, and those three are always written fresh. A text
--  in which I changed the list itself has no parts. It gives way to Handyman's line
--  at the next pick, and waits in E.char.oldAdverts in case I want it back.
-------------------------------------------------------------------------------
function O.Own(place) return place and E.char.adverts[place.kind] end

-- "[Enchanting]" becomes the link where there is one and it fits, else plain words
function O.Linked(text, noLink)
    local spots = {}
    for _, s in ipairs(S.list) do
        local link = s.line and S.links[s.code]
        for _, label in ipairs(s.line and { link and link:match("%[(.-)%]") or s.name, S.SpellName(s.cast) or s.name, s.name } or {}) do
            local a, b = text:find("[" .. label .. "]", 1, true)
            while a do
                spots[#spots + 1] = { label = label, link = not noLink and E.P.link and link }
                text = text:sub(1, a - 1) .. "\1" .. #spots .. "\2" .. text:sub(b + 1)
                a, b = text:find("[" .. label .. "]", 1, true)
            end
        end
    end
    local room = O.MAX - #text:gsub("\1(%d+)\2", function(i) return spots[tonumber(i)].label end)
    return (text:gsub("\1(%d+)\2", function(i)
        local spot = spots[tonumber(i)]
        if not spot.link or #spot.link - #spot.label > room then return spot.label end
        room = room - (#spot.link - #spot.label)
        return spot.link
    end))
end

local function plain(line) return (line:gsub("|c.-|H.-|h(.-)|h|r", "%1")) end

-- Handyman's line as text that can be edited, and what it was filled in with. Where
-- nothing I offer belongs in that channel, all I offer: there is always something to
-- start from.
function O.Editable(place, parts)
    local line, fill = write(false, place, false, parts)
    if line == "" then line, fill = write(false, nil, false, parts) end
    return plain(line), { plain(fill[LIST]), fill[WHERE], fill[TAIL] }
end

-- My own words around what Handyman filled in, or nil when the list is no longer in there
function O.Parts(text, fill)
    local a, b = text:find(fill[LIST], 1, true)
    if not a or fill[LIST] == "" then return nil end
    local parts, rest = { text:sub(1, a - 1), LIST }, text:sub(b + 1)
    local function slot(which)
        a, b = rest:find(fill[which], 1, true)
        if not a then return end
        parts[#parts + 1], parts[#parts + 2] = rest:sub(1, a - 1), which
        rest = rest:sub(b + 1)
    end
    if fill[WHERE] ~= "" then
        slot(WHERE)
        slot(TAIL)
    else                     -- no place yet: one picked later goes before the ending, else to the end
        slot(TAIL)
        if parts[#parts] == TAIL then table.insert(parts, #parts, WHERE)
        else
            parts[#parts + 1], parts[#parts + 2] = rest, WHERE
            rest = ""
        end
    end
    parts[#parts + 1] = rest
    return parts
end

-- My own text as it reads now
function O.OwnText(place)
    local own = O.Own(place)
    return own and (own.parts and O.Editable(place, own.parts) or own.text)
end

-- What becomes of the [names] in a text: "unread" and the profession when its recipe
-- list was not opened since login, "long" when a link does not fit, else nil
function O.LinkProblem(text)
    if not E.P.link then return nil end
    local linked
    for label in text:gmatch("%[(.-)%]") do
        for _, s in ipairs(S.list) do
            if s.line and not S.Single(s.code) and S.mine[s.code] then
                local link = S.links[s.code]
                if label == s.name or label == S.SpellName(s.cast) or link and label == link:match("%[(.-)%]") then
                    if not link then return "unread", S.SpellName(s.cast) or s.name end
                    linked = linked or O.Linked(text)
                    if not linked:find(link, 1, true) then return "long" end
                end
            end
        end
    end
end

-- An empty text, or the one Handyman writes anyway, is no text of my own.
-- fill: what Handyman had filled in when I started from it
function O.SetOwn(place, text, fill)
    text = E.Clean(text, O.MAX)
    local auto, now = O.Editable(place)
    if text == "" or text == auto then
        E.char.adverts[place.kind] = nil
    else
        E.char.adverts[place.kind] = { text = text, from = O.Auto(true, place, true), parts = O.Parts(text, now) or fill and O.Parts(text, fill) }
    end
    E.Fire("OPEN")
end

-- Up to 0.15.1 the skill numbers were saved too. A skill point is no change to check.
local function unranked(line)
    for _, s in ipairs(S.list) do
        local a, b = (line or ""):find(NAMES[s.code] or s.name, 1, true)
        if a then line = line:sub(1, b) .. line:sub(b + 1):gsub("^ %d+", "") end
    end
    return line
end

-- What I offer changed after I wrote my text, and the text can't follow by itself
function O.Stale(place)
    local own = O.Own(place)
    if not own or own.parts then return false end
    local from = unranked(own.from)
    return from ~= O.Auto(true, place, true) and from ~= unranked(O.Auto(true, place))
end

-- The line that goes out: mine where I wrote one. A channel that nothing on
-- offer belongs in stays without an advert, my text or not.
function O.Text(noLink, place)
    local auto, own = O.Auto(noLink, place), O.OwnText(place)
    local line = own and auto ~= "" and O.Linked(own, noLink) or auto
    -- a text written before the tag came can be too long for both
    return line ~= "" and line:sub(1, #TAG - 1) ~= TAG:sub(1, -2) and #line + #TAG <= 255 and TAG .. line or line
end

-- An offer as Handyman shows it, with the tag in gold. nil: there is no tag in front
function O.Shown(text)
    local rest = text:sub(1, #TAG) == TAG and text:sub(#TAG)
    return rest and "|cfff0c869[Handyman]|r" .. rest or nil
end

-- The same for offers in the chat window, mine and those of others. Lines without the
-- tag, and lines the game keeps from addons, are handed back untouched.
E.On("LOGIN", function()
    local add = ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter or ChatFrame_AddMessageEventFilter
    if type(add) ~= "function" then return end
    E.Call(add, "CHAT_MSG_CHANNEL", function(_, _, text, ...)
        text = E.Str(text)
        text = text and O.Shown(text)
        if text then return false, text, ... end
        return false
    end)
end)

-- I picked something else: services, recipes, prices, or where we meet. A text that
-- can't follow makes room for Handyman's line.
function O.Reselect()
    local gone
    for kind, own in pairs(E.char.adverts) do
        local place = { kind = kind }
        if own.parts then own.text = O.OwnText(place)
        elseif O.Stale(place) and O.Auto(true, place) ~= "" then
            E.char.oldAdverts[kind] = own.text
            E.char.adverts[kind] = nil           -- taking one out while going over them is allowed
            gone = true
        end
    end
    if gone then E.Print("Your offer text now shows what you picked. Your own text is kept: Edit text, then Bring back my text.") end
end

-- Texts from before 0.20.0, which still match what is on offer, learn to follow
E.On("LOGIN", function()
    E.After(5, function()
        for kind, own in pairs(E.char.adverts) do
            local place = { kind = kind }
            if not own.parts and not O.Stale(place) then
                local _, fill = O.Editable(place)
                own.parts = O.Parts(own.text, fill)
            end
        end
    end)
end)

-------------------------------------------------------------------------------
--  Where. Blizzard's advertising rules (support article 187406, read 25 Dec
--  2026) allow items and profession services in Trade chat only. Where the game
--  has a services channel, portals, summons and the like belong there. So no
--  other channel can be ticked, and one click posts in one channel.
-------------------------------------------------------------------------------
-- Channels that addons talk in
local function hiddenChannel(name)
    return E.Net.IsOurs(name) or name:find("^Wuber") or name:find("^PSZ%w+$") or name == "PSGroupFinder"
        or name:lower():find("^layer") or name:lower():find("defense")
end

local TRADE, SERVICES = 2, 42          -- the game's numbers for these channels, in every language
local function kindOf(id, name)
    local info = E.Call(C_ChatInfo and C_ChatInfo.GetChannelInfoFromIdentifier, tostring(id))
    local zone = type(info) == "table" and E.Num(info.zoneChannelID)
    local low = name:lower()
    if zone == SERVICES or low == "services" or low:find("^trade %(services%)") then return "services" end
    if zone == TRADE or low == "trade" or low:find("^trade %-") then return "trade" end
end

-- Every public channel I'm in: { id, name, kind, away }. Only those with a kind take
-- adverts. away: outside a city Trade and Services stay on the list, but the game
-- marks them as disabled and drops every line sent there without a word.
function O.Places()
    local out, list = {}, { E.Call(GetChannelList) }
    services = false
    for i = 1, table.maxn(list), 3 do
        local id, name = E.Num(list[i]), E.Str(list[i + 1])
        if id and name and not hiddenChannel(name) then
            local kind = kindOf(id, name)
            if kind == "services" then services = true end
            local away = E.Plain(list[i + 2]) == true
            if not away and E.Plain(E.Call(C_ChatInfo and C_ChatInfo.IsChannelRegional, id)) then
                away = E.Plain(E.Call(C_ChatInfo.IsRegionalServiceAvailable)) == false
            end
            out[#out + 1] = { id = id, kind = kind, away = away, name = kind == "services" and "Services" or (name:gsub(" %- .*$", "")) }
        end
    end
    return out
end

function O.InPlace(p) return p.kind ~= nil and E.P.adSkip[p.kind] ~= true end

-- The ticked channels that have something to say
function O.Queue()
    local out = {}
    for _, p in ipairs(O.Places()) do
        if O.InPlace(p) and not p.away and (#S.Offered() == 0 or O.Text(true, p) ~= "") then out[#out + 1] = p end
    end
    return out
end

-- When I posted: { at = { [channel] = time() }, last }, saved, so that the wait and
-- the ten minutes in which whispers are answers go on after a /reload.
local function posted()
    local p = E.char.posted
    if type(p) ~= "table" or type(p.at) ~= "table" then
        p = { at = {} }
        E.char.posted = p
    end
    return p
end
local function since(t)
    local d = type(t) == "number" and time() - t or 1e6
    return d < 0 and 1e6 or d            -- the clock was put back
end
local function wait(p) return math.max(0, O.GAP - since(posted().at[p.name])) end

-- The channel the next click posts in, or nil; and how many are ticked
function O.Place()
    local best, queue = nil, O.Queue()
    for _, p in ipairs(queue) do if not best or wait(p) < wait(best) then best = p end end
    return best, #queue
end
function O.Wait()
    local p = O.Place()
    return p and wait(p) or 0
end
O.WaitIn = wait
function O.Posted() return since(posted().last) < O.GAP end
function O.JustAdvertised() return since(posted().last) < 600 end

-- "Post offer", or with more channels the one that comes next
function O.Label()
    local p, n = O.Place()
    return p and n > 1 and "Post in " .. p.name or "Post offer"
end

-- Why there is no channel to post in, and whether that is only because of where I
-- am: ticked channels are there, but the game has them switched off here
function O.Nowhere()
    local names = {}
    for _, p in ipairs(O.Places()) do if O.InPlace(p) and p.away then names[#names + 1] = p.name end end
    if #names == 0 then return "Offers are only allowed in Trade chat. Go to a city, and tick Trade here.", false end
    return table.concat(names, " and ") .. (#names > 1 and " don't work here. They need" or " doesn't work here. It needs")
        .. " a capital city, and this changes by itself when you enter one.", true
end

local function gold(text) return O.Shown(text) or text end

-- Called from a click only. p: a channel from O.Queue()
function O.Post(p)
    if #S.Offered() == 0 then E.Print("Switch on at least one service first.") return end
    -- the channel as it is now, not as it was when the button was drawn
    local now
    for _, q in ipairs(O.Queue()) do if p and q.id == p.id then now = q end end
    p = now
    if not p then E.Print((O.Nowhere())) return end
    if wait(p) > 0 then E.Print("You can post in %s again in %d seconds.", p.name, wait(p)) return end
    if E.Test.on then            -- trying things out stays private
        E.Print("Test, not posted in " .. p.name .. ": " .. gold(O.Text(false, p)))
        return
    end
    -- should the game refuse the recipe link, the plain line goes instead
    local ok, why = E.Say(O.Text(false, p), "CHANNEL", p.id)
    if not ok and why ~= "locked" then ok, why = E.Say(O.Text(true, p), "CHANNEL", p.id) end
    if not ok then
        E.Print(why == "locked" and "The game holds back chat right now. Try again in a moment."
            or why == "long" and "Your offer is too long for one chat line. Shorten it." or "The game didn't take your offer. Try again.")
        return
    end
    posted().at[p.name], posted().last = time(), time()
    if not E.char.open then O.SetOpen(true) end      -- so the answers are caught
    E.Fire("OPEN")
end

function O.Advertise() O.Post(O.Place()) end

function O.Clock()
    local w = O.Wait()
    return ("%d:%02d"):format(math.floor(w / 60), w % 60)
end

-------------------------------------------------------------------------------
--  The two menus on the Post offer page: { label, note, tip, on, dead, click }
-------------------------------------------------------------------------------
-- One tick always stays: an advert without a service or a channel is none
local function only(list, on)
    local n = 0
    for _, v in ipairs(list) do if on(v) then n = n + 1 end end
    return n <= 1
end

function O.ServiceMenu()
    local out, list = {}, S.Offered()
    local function on(s) return O.InAdvert(s.code) end
    for i, s in ipairs(list) do
        out[i] = { label = s.name, note = #S.OnList(s.code) .. " offered", on = on(s), click = function()
            if on(s) and only(list, on) then return end
            E.char.adSkip[s.code] = on(s) or nil
            O.Reselect()
            E.Fire("OPEN")
        end }
    end
    return out
end

function O.PlaceMenu()
    local out, list = {}, O.Places()
    for i, p in ipairs(list) do
        out[i] = { label = p.name, on = O.InPlace(p), dead = not p.kind, note = not p.kind and "No offers" or p.away and "Not here" or nil,
            tip = p.kind and p.away and "Only works in a capital city. You can tick it now for later." or not p.kind and "Blizzard only allows offers in Trade chat, and in the services channel where there is one."
                or p.kind == "services" and "For portals, food, summons and lockpicking."
                or services and "For professions. Portals and other class services go to Services." or nil,
            click = function()
                if O.InPlace(p) and only(list, O.InPlace) then return end
                E.P.adSkip[p.kind] = O.InPlace(p) or nil
                E.Fire("OPEN")
            end }
    end
    return out
end

function O.Subject()
    local list, n, name = S.Offered(), 0, nil
    for _, s in ipairs(list) do if O.InAdvert(s.code) then n = n + 1; name = s.name end end
    return n == 1 and name or n == #list and "All services" or n .. " services"
end

function O.PlaceNames()
    local names = {}
    for _, p in ipairs(O.Places()) do if O.InPlace(p) then names[#names + 1] = p.name end end
    return #names > 0 and table.concat(names, ", ") or "No channel"
end

-------------------------------------------------------------------------------
--  The small bar, on screen while open for work
-------------------------------------------------------------------------------
local bar
local function build()
    bar = T.Window({ name = "Handyman_OfferBar", width = 336, height = 44, store = E.P.offerPos, corner = 18, defPoint = "TOP", defY = -130 })
    bar.logo = T.Color(T.Art(bar.body, "emblem", 28, 28), "gold")
    bar.logo:SetPoint("LEFT", 11, 0)
    bar.ad = T.Button(bar.body, "", 148, 28, O.Advertise, "gold", "shout")
    bar.ad:SetPoint("LEFT", 48, 0)
    T.Tip(bar.ad, function(_, t)
        local p = O.Place()
        t:AddLine(p and "Posts this in " .. p.name or "No channel to post in")
        t:AddLine(p and gold(O.Text(false, p)) or (O.Nowhere()), 1, 1, 1, true)
    end)
    bar.ad:SetMotionScriptsWhileDisabled(true)
    bar.open = T.Button(bar.body, "", 100, 28, function() E.UI.Toggle() end, "plain")
    bar.open:SetPoint("LEFT", bar.ad, "RIGHT", 6, 0)
    bar.close = T.IconButton(bar.body, "close", 22, function()
        O.ShowBar(false)
        E.Print("The offer bar is hidden, you are still open. Show it again on the Post offer page, or with /handy bar.")
    end, "Hide this bar. You stay open for work.")
    bar.close:SetPoint("RIGHT", -6, 0)
end

function O.ShowBar(on)
    E.P.offerBar = on
    O.RefreshBar()
    E.UI.Refresh()
end

function O.RefreshBar()
    if not E.char then return end
    if not (E.char.open and E.P.offerBar) then
        if bar then bar:Hide() end
        return
    end
    if not bar then build() end
    local place = O.Place()
    local ready = place ~= nil and O.Wait() == 0
    bar.ad:SetLabel(not place and (select(2, O.Nowhere()) and "Only in a city" or "No channel") or ready and O.Label() or "Again in " .. O.Clock())
    if bar.ad.ready ~= ready then
        bar.ad.ready = ready
        bar.ad:SetKind(ready and "gold" or "plain")
        bar.ad:SetEnabled(ready)
    end
    local n = #E.UI.Rows()
    bar.open:SetLabel(n == 1 and "1 customer" or n > 1 and (n .. " customers") or "Window")
    bar:Show()
end
for _, m in ipairs({ "OPEN", "LEAD", "JOBS", "SERVICES" }) do E.On(m, O.RefreshBar) end
E.On("LOGIN", function()
    E.Every(1, function()
        O.RefreshBar()
        E.UI.Tick()
    end)
end)
