-------------------------------------------------------------------------------
--  Handyman / ServicesPage.lua
--  The Services page: my professions and my class on the left, everything the
--  chosen one can offer on the right, each with its own price and switch. Top
--  enchants I don't know yet are listed too, greyed out.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E
local T, S, O = E.Theme, E.Services, E.Offer

local P = {}
E.ServicesPage = P

local ui, now, all = {}, nil, false
local note = {}                -- what Refresh found: { code, text }, for a few seconds
local LEFT, ROW, TOP = 150, 36, 52

-- "class", or a profession's code
local function sections()
    local out, class = {}, nil
    local _, mine = E.Call(UnitClass, "player")
    for _, s in ipairs(S.list) do
        -- everything my class can offer, learned or not
        if S.mine[s.code] or s.class == mine then
            if s.class then
                class = class or { code = "class", name = E.Str((E.Call(UnitClass, "player"))) or "Class", icon = s.icon, services = {} }
                table.insert(class.services, s)
            else
                out[#out + 1] = { code = s.code, name = s.name, icon = s.icon, services = { s }, rank = S.mine[s.code].rank }
            end
        end
    end
    if class then out[#out + 1] = class end
    return out
end

local function onCount(sec)
    local n = 0
    for _, s in ipairs(sec.services) do n = n + #S.OnList(s.code, true) end
    return n
end

-- The switch above the list, for all of Enchanting or all of my class
local function isOff(sec)
    for _, s in ipairs(sec.services) do if S.mine[s.code] and not S.IsOff(s.code) then return false end end
    return true
end
local function canSwitch(sec)
    for _, s in ipairs(sec.services) do if S.mine[s.code] then return true end end
    return false
end

local function sectionButton(i)
    local b = CreateFrame("Button", nil, ui.left)
    b:SetSize(LEFT, 52)
    b:SetPoint("TOPLEFT", 0, -(i - 1) * 56)
    b.card = T.Card(b)
    b.card:SetAllPoints()
    b.card:SetFrameLevel(b:GetFrameLevel())
    local top = CreateFrame("Frame", nil, b)
    top:SetAllPoints()
    top:SetFrameLevel(b:GetFrameLevel() + 2)
    b.bar = T.Fill(top, "OVERLAY", "accent", 1)
    b.bar:SetPoint("TOPLEFT", 1, -8); b.bar:SetPoint("BOTTOMLEFT", 1, 8)
    b.bar:SetWidth(3)
    T.OnAccent(function(r, g, bb) b.bar:SetVertexColor(r, g, bb, 1) end)
    b.icon = T.Icon(top, 30)
    b.icon:SetPoint("LEFT", 12, 0)
    b.name = T.Text(top, "strong")
    b.name:SetPoint("TOPLEFT", 50, -10)
    b.name:SetWidth(LEFT - 56)
    b.sub = T.Text(top, "cap", "faint")
    b.sub:SetPoint("TOPLEFT", 50, -28)
    T.Hover(b)
    b:SetScript("OnClick", function()
        now = b.code
        ui.search:ClearFocus()
        ui.search:SetText("")
        ui.list.offset = 0
        P.Refresh()
    end)
    return b
end

local function savePrice(field, text, set)
    local v = E.ParseMoney(text)
    if v then set(v) else E.Print("Write a price like 1g 50s, 50s, or tip.") end
    field.saved = true
    O.Changed()
end

local function makeRow(parent)
    local r = CreateFrame("Frame", nil, parent)
    r.head = T.Text(r, "cap", "faint")
    r.head:SetPoint("BOTTOMLEFT", 14, 7)
    r.name = T.Text(r, "strong")
    r.name:SetPoint("LEFT", 14, 0)
    r.name:SetWidth(196)
    r.switch = T.Switch(r, function() return r.item ~= nil and r.item.known and S.Ticked(r.item.code, r.item.id) end, function(v)
        S.Switch(r.item.code, r.item.id, v)
        O.Changed()
    end)
    r.switch:SetPoint("RIGHT", -14, 0)
    r.price = T.Field(r, 76, 26, "tip")
    r.price:SetPoint("RIGHT", r.switch, "LEFT", -10, 0)
    r.price:SetJustifyH("RIGHT")
    r.price.hint:SetJustifyH("RIGHT")
    r.price:SetMaxLetters(14)
    T.Color(r.price, "gold")
    r.price:OnDone(function(t)
        local it = r.item
        if not it or it.head or not it.known or t == r.price.was then return end
        savePrice(r.price, t, function(v) S.SetPrice(it.code, it.id, v) end)
    end)
    r.missing = T.Text(r, "cap", "faint", "RIGHT")
    r.missing:SetPoint("RIGHT", -14, 0)
    r.missing:SetText("Not learned")
    r:EnableMouse(true)
    T.Hover(r, r.switch)
    r:HookScript("OnEnter", function(self)
        local it = self.item
        if not it or it.head then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if it.id > 0 then E.Call(GameTooltip.SetSpellByID, GameTooltip, it.id)      -- the game's own words
        else GameTooltip:AddLine(it.label) end
        if it.id == 0 and S.byCode[it.code].help then
            GameTooltip:AddLine(S.byCode[it.code].help, 1, 1, 1, true)
            GameTooltip:AddLine("Scrolls in your bags: " .. S.Stock(it.code), 0.94, 0.78, 0.41)
        end
        if not it.known then
            GameTooltip:AddLine(it.code == "tp" and "Needs a portal spell. Yours come at level 40." or "You don't have this one yet.", 0.95, 0.48, 0.43)
        elseif it.id == 0 and not S.Single(it.code) then
            GameTooltip:AddLine("Lets customers ask for anything you can make, not only what is switched on.", 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    r:HookScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end

local function fillRow(r, it)
    if r.item and r.price:HasFocus() and (r.item.id ~= it.id or r.item.code ~= it.code) then r.price:ClearFocus() end
    r.item = it
    local head, known = it.head ~= nil, it.known
    r.head:SetShown(head)
    r.name:SetShown(not head)
    r.switch:SetShown(not head and known)
    r.price:SetShown(not head and known)
    r.missing:SetShown(not head and not known)
    r.light:SetShown(not head)
    if head then r.head:SetText(it.head) return end
    r.name:SetText(it.label)
    T.Color(r.name, not known and "faint" or S.Ticked(it.code, it.id) and "text" or "dim")
    if not known then return end
    r.switch.on:SetAlpha(1)
    r.switch._hmP = nil                       -- another thing sits in this row now: no sliding
    r.switch._hmTo = nil
    r.switch:Refresh()
    if not r.price:HasFocus() then
        local p = S.Price(it.code, it.id)
        r.price.was = p > 0 and E.Money(p) or ""
        r.price:SetText(r.price.was)
    end
end

local function say(code, text)
    local mine = { code = code, text = text }
    note = mine
    P.Refresh()
    C_Timer.After(5, function() if note == mine then note = {}; E.UI.Refresh() end end)
end

local function reread()
    local code, name = now, ui.sec.name
    if code == "class" then S.Scan(); say(code, "Up to date.") return end
    S.Reread(code, function(ok, new)
        say(code, not ok and "Open " .. name .. " yourself to read it." or new == 0 and "Up to date, nothing new."
            or "Up to date, " .. new .. " new.")
    end)
end

function P.Build(page)
    ui.left = CreateFrame("Frame", nil, page)
    ui.left:SetPoint("TOPLEFT"); ui.left:SetPoint("BOTTOMLEFT")
    ui.left:SetWidth(LEFT)
    ui.buttons = {}
    local f = CreateFrame("Frame", nil, page)
    f:SetPoint("TOPLEFT", LEFT + 14, 0); f:SetPoint("BOTTOMRIGHT")
    ui.right = f
    ui.head = T.Card(f)
    ui.head:SetPoint("TOPLEFT"); ui.head:SetPoint("TOPRIGHT")
    ui.head:SetHeight(TOP - 8)
    ui.headName = T.Text(ui.head, "strong")
    ui.headName:SetPoint("TOPLEFT", 14, -7)
    ui.headSub = T.Text(ui.head, "cap", "faint")
    ui.headSub:SetPoint("TOPLEFT", 14, -25)
    ui.headSub:SetPoint("RIGHT", -92, 0)
    ui.master = T.Switch(ui.head, function() return ui.sec ~= nil and not isOff(ui.sec) end, function(v)
        for _, s in ipairs(ui.sec.services) do S.TurnOff(s.code, not v) end
        O.Changed()
    end)
    ui.master:SetPoint("RIGHT", -14, 0)
    ui.reread = T.IconButton(ui.head, "refresh", 28, reread, function()
        return now == "class" and "Look again at what you have learned."
            or ("Read your recipes again. Opens %s for a moment. Your switches and prices stay."):format(ui.sec and ui.sec.name or "it")
    end)
    ui.reread:SetPoint("RIGHT", ui.master, "LEFT", -10, 0)
    ui.search = T.Field(f, 136, 28, "Search")
    ui.search:SetPoint("TOPLEFT", 0, -TOP)
    ui.search:HookScript("OnTextChanged", function(self) if self:HasFocus() then P.List() end end)
    ui.all = T.Button(f, "", nil, 28, function() all = not all; P.Refresh() end, "quiet")
    ui.all:SetPoint("LEFT", ui.search, "RIGHT", 4, 0)
    ui.base = T.Field(f, 84, 28, "tip")
    ui.base:SetPoint("TOPRIGHT", 0, -TOP)
    ui.base:SetJustifyH("RIGHT")
    ui.base.hint:SetJustifyH("RIGHT")
    ui.base:SetMaxLetters(14)
    T.Color(ui.base, "gold")
    ui.base:OnDone(function(t)
        if t == ui.base.was or not E.char.offer[now] then return end
        savePrice(ui.base, t, function(v) E.char.offer[now].price = v end)
    end)
    T.Tip(ui.base, function(_, t) t:AddLine("The price of everything here that has none of its own.", 1, 1, 1, true) end)
    ui.baseText = T.Text(f, "sub", "faint", "RIGHT")
    ui.baseText:SetPoint("RIGHT", ui.base, "LEFT", -8, 0)
    ui.baseText:SetText("Price")
    ui.list = T.List(f, ROW, makeRow, fillRow)
    ui.list:SetPoint("TOPLEFT", 0, -TOP - 38)
    ui.list:SetPoint("BOTTOMRIGHT", 0, 0)
    ui.none = T.Wrap(T.Text(ui.list, "body", "dim", "CENTER"), 280, 5)
    ui.none:SetPoint("CENTER", 0, 10)
    ui.empty = T.Wrap(T.Text(page, "body", "dim", "CENTER"), 360, 4)
    ui.empty:SetPoint("TOP", 0, -120)
    ui.empty:SetText("This character has nothing to offer yet. Learn a crafting profession, lockpicking, portals or summoning.")
end

-- Opens the page at one service
function P.Open(code)
    now = S.byCode[code].class and "class" or code
    E.UI.Show("services")
end

local function section()
    local list = sections()
    for _, s in ipairs(list) do if s.code == now then return s, list end end
    now = list[1] and list[1].code
    return list[1], list
end

function P.List()
    local sec = section()
    if not sec then return end
    local tokens, rows, group = S.Tokens(ui.search:GetText()), {}, nil
    for _, s in ipairs(sec.services) do
        local things
        if S.Single(s.code) then things = { { id = 0, label = S.Label(s.code, 0), group = "", known = S.mine[s.code] ~= nil } }
        elseif s.code == "po" then
            things = {}
            for i, id in ipairs(S.Order("po", S.Portals())) do things[i] = { id = id, label = S.Label("po", id), known = S.Knows("po", id) } end
        else things = S.Rows(s.code, tokens, all) end
        for _, it in ipairs(things) do
            it.code = s.code
            local g = sec.code == "class" and ((s.code == "po" or s.code == "tp") and "Portals" or s.code == "fw" and "Food and water" or "Services") or it.group
            if g ~= group and g and g ~= "" then rows[#rows + 1] = { head = g } end
            group = g
            rows[#rows + 1] = it
        end
    end
    ui.list:SetItems(rows)
    local unread = sec.code ~= "class" and S.RecipeCount(sec.code) == 0
    ui.none:SetShown(#rows == 0 or (unread and sec.code ~= "en"))
    ui.none:SetText(unread and "Open " .. sec.name .. " once, and everything you can make shows up here. The game only tells while that window is open."
        or "Nothing here has that name.")
end

function P.Refresh()
    local sec, list = section()
    ui.left:SetShown(sec ~= nil); ui.right:SetShown(sec ~= nil); ui.empty:SetShown(sec == nil)
    if not sec then return end
    for i = 1, math.max(#list, #ui.buttons) do
        local d = list[i]
        if d and not ui.buttons[i] then ui.buttons[i] = sectionButton(i) end
        local b = ui.buttons[i]
        b:SetShown(d ~= nil)
        if d then
            b.code = d.code
            b.icon:SetTexture(d.icon)
            b.name:SetText(d.name)
            local n = onCount(d)
            b.sub:SetText((d.rank and d.rank > 0 and d.rank .. ", " or "") .. (isOff(d) and canSwitch(d) and "off" or n == 0 and "0 offered" or n .. " offered"))
            T.Color(b.name, d.code == now and "text" or "dim")
            b.bar:SetShown(d.code == now)
        end
    end
    if ui.sec == nil or ui.sec.code ~= sec.code then ui.master._hmP, ui.master._hmTo = nil, nil end      -- another switch now: no sliding
    ui.sec = sec
    local off, n = isOff(sec), onCount(sec)
    ui.master:SetShown(canSwitch(sec))
    ui.master:Refresh()
    ui.headName:SetText("Offer " .. sec.name)
    ui.headSub:SetText(note.code == sec.code and note.text or not canSwitch(sec) and "Nothing learned yet." or off and "Off. Your choices and prices below are kept."
        or n == 0 and "Nothing offered yet. Switch it on below." or n .. " offered")
    ui.list:SetAlpha(off and 0.5 or 1)
    local craft = sec.code ~= "class"
    ui.base:SetShown(craft); ui.baseText:SetShown(craft)
    ui.search:SetShown(craft)
    ui.all:SetShown(sec.code == "en" and S.RecipeCount("en") > 0)
    ui.all:SetLabel(all and "Top only" or "All I know")
    ui.list:SetPoint("TOPLEFT", 0, craft and -TOP - 38 or -TOP)
    if craft and not ui.base:HasFocus() then
        local p = E.char.offer[now].price or 0
        ui.base.was = p > 0 and E.Money(p) or ""
        ui.base:SetText(ui.base.was)
    end
    P.List()
end
