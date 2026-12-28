-------------------------------------------------------------------------------
--  Handyman / AdvertEdit.lua
--  The window that changes the advert before it is posted. Each kind of channel
--  has its own text, because Trade and Services take different things. It is
--  plain text: "[Enchanting]" becomes my recipe link when it is posted.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E
local T, O = E.Theme, E.Offer

local A = {}
E.AdvertEdit = A

local W, H, PAD = 500, 314, 24
local win, place
local drafts = {}            -- [kind] = what is written but not saved yet
local auto = {}              -- [kind] = Handyman's own line, as it was put in the box
local base = {}              -- [kind] = { fill, key }: what was on offer when the text was put in the box

-- Where an advert can go, also one that needs a city I'm not in; without any still
-- a text for Trade
local function places()
    local list = O.Queue()
    for _, p in ipairs(O.Places()) do
        if p.away and O.InPlace(p) and O.Text(true, p) ~= "" then list[#list + 1] = p end
    end
    return #list > 0 and list or { { kind = "trade", name = "Trade" } }
end

local function other()
    for _, p in ipairs(places()) do if p.kind ~= place.kind then return p end end
end

-- The channel as it is now: it may be gone since the window opened
local function live()
    for _, p in ipairs(O.Queue()) do if p.kind == place.kind then return p end end
end

local function note(text)
    if text == "" then return "Leave it empty and Handyman writes it for you." end
    if O.Stale(place) and not drafts[place.kind] then return "Your services or prices changed after you wrote this. Check it before you post." end
    local link, name = O.LinkProblem(text)
    if link == "long" then return "Your recipe link does not fit, so its name goes as plain text. Shorten the text to keep it." end
    if link then return "Open " .. name .. " once to get its recipe link. Until then its name goes as plain text." end
    if place.kind == "trade" and other() then return "Portals and other class services belong in Services, not in Trade." end
    local _, now = O.Editable(place)
    if not O.Parts(text, now) and not (base[place.kind] and O.Parts(text, base[place.kind].fill)) then
        return "You changed the list of services yourself. Pick others, and Handyman writes a new text and keeps this one for you."
    end
    return "Services, prices and meeting place in here change by themselves when you pick others."
end

local function refresh()
    if not win or not win:IsShown() then return end
    local text, p, o = win.text:GetText(), live(), other()
    win.sub:SetText(p and "What players in " .. place.name .. " will read, after the tag [Handyman]." or "You can write it now and post it in a city.")
    win.count:SetText(#text .. " / " .. O.MAX)
    win.note:SetText(note(text))
    win.other:SetShown(o ~= nil)
    if o then win.other:SetLabel("Edit " .. o.name) end
    win.back = text == O.Editable(place) and E.char.oldAdverts[place.kind] or nil
    win.auto:SetLabel(win.back and "Bring back my text" or "Use Handyman's text")
    win.auto:SetEnabled(win.back ~= nil or text ~= O.Editable(place))
    local wait = p and O.WaitIn(p) or 0
    win.post:SetLabel(wait > 0 and ("Again in %d:%02d"):format(math.floor(wait / 60), wait % 60) or "Post in " .. place.name)
    win.post:SetEnabled(p ~= nil and wait == 0)
end

local function key(p) return O.Auto(true, p, true) end

local function fill()
    local kind, own = place.kind, O.OwnText(place)
    local line, with = O.Editable(place)
    if not drafts[kind] then
        if not own then auto[kind] = line end
        base[kind] = { fill = with, key = key(place) }
    end
    win.text:SetText(drafts[kind] or own or line)
    win.text:SetCursorPosition(0)
    refresh()
end

-- I picked something else while this window is open: the text in it follows, with
-- what I have typed around it
local function follow()
    if not win or not win:IsShown() then return end
    local moved
    for kind, b in pairs(base) do
        local p = { kind = kind }
        if b.key ~= key(p) then
            local text = drafts[kind]
            local line, with = O.Editable(p)
            if text and text ~= auto[kind] then
                local parts = O.Parts(text, b.fill)
                if not parts and text ~= "" then E.char.oldAdverts[kind] = text end
                text = parts and O.Editable(p, parts) or line
            elseif text then text = line end
            if text == line or auto[kind] then auto[kind] = line end
            drafts[kind], base[kind] = text, { fill = with, key = key(p) }
            moved = moved or kind == place.kind
        end
    end
    if moved then fill() else refresh() end
end

-- Everything written in this window, for both channels. The open one also counts
-- when nothing was typed: then it was looked at. A channel can be gone by now, so
-- this goes by what was written and not by where I can post. Handyman's own line,
-- left as it was, stays his: it may be an old one when my prices changed meanwhile.
local function save()
    drafts[place.kind] = win.text:GetText()
    for kind, text in pairs(drafts) do
        O.SetOwn({ kind = kind }, text ~= auto[kind] and text or "", base[kind] and base[kind].fill)
    end
    wipe(drafts)
    wipe(auto)
    wipe(base)
end

local function build()
    win = T.Window({ name = "Handyman_AdvertEdit", width = W, height = H, store = E.P.advertWindow, defPoint = "CENTER", strata = "DIALOG", corner = 22, escape = true })
    local title = T.Text(win.body, "title")
    title:SetPoint("TOPLEFT", PAD, -17)
    title:SetText("Edit your offer")
    win.sub = T.Text(win.body, "sub", "dim")
    win.sub:SetPoint("TOPLEFT", PAD, -46)
    local line = T.Line(win.body, 0.34)
    line:SetPoint("TOPLEFT", 0, -72); line:SetPoint("TOPRIGHT", 0, -72)
    win.close = T.IconButton(win.body, "close", 30, function() win:Hide() end, "Close without saving", "red")
    win.close:SetPoint("TOPRIGHT", -14, -18)
    win.other = T.Button(win.body, "", nil, 28, function()
        drafts[place.kind] = win.text:GetText()
        place = other() or place
        fill()
    end, "quiet", "swap")
    win.other:SetPoint("RIGHT", win.close, "LEFT", -6, 0)

    win.text = T.Area(win.body, W - PAD * 2, 120)
    win.text.frame:SetPoint("TOPLEFT", PAD, -88)
    win.text:SetMaxBytes(O.MAX + 1)            -- the game counts one more for the end
    win.text:HookScript("OnTextChanged", function(self, typed)
        if typed then drafts[place.kind] = self:GetText() end
        refresh()
    end)
    win.text:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)      -- a chat line has no breaks
    win.note = T.Wrap(T.Text(win.body, "cap", "faint"), W - PAD * 2 - 80, 2)
    win.note:SetPoint("TOPLEFT", PAD, -216)
    win.count = T.Text(win.body, "cap", "faint", "RIGHT")
    win.count:SetPoint("TOPRIGHT", -PAD, -216)

    win.auto = T.Button(win.body, "Use Handyman's text", nil, 32, function()
        if win.back then
            drafts[place.kind] = win.back
        else
            local text = win.text:GetText()
            if text ~= "" then E.char.oldAdverts[place.kind] = text end
            auto[place.kind] = O.Editable(place)
            drafts[place.kind] = auto[place.kind]
        end
        fill()
    end, "quiet")
    win.auto:SetPoint("BOTTOMLEFT", PAD - 8, 20)
    win.post = T.Button(win.body, "", nil, 32, function()
        local p = live()
        save()
        win:Hide()
        O.Post(p)
    end, "gold", "shout")
    win.post:SetPoint("BOTTOMRIGHT", -PAD, 20)
    win.save = T.Button(win.body, "Save", nil, 32, function() save(); win:Hide() end)
    win.save:SetPoint("RIGHT", win.post, "LEFT", -8, 0)
    win:SetScript("OnHide", function() wipe(drafts); wipe(auto); wipe(base) end)
    E.Every(1, refresh)
end

function A.Open()
    if #E.Services.Offered() == 0 then
        E.Print("Switch on at least one service first.")
        E.UI.Show("services")
        return
    end
    if not win then build() end
    if win:IsShown() then win:Raise() return end
    place = O.Place() or places()[1]
    win:Show()
    fill()
end
E.On("OPEN", follow)
