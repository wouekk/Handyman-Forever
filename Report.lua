-------------------------------------------------------------------------------
--  Handyman / Report.lua
--  Report a problem. The player says what went wrong, Handyman adds what a fix
--  needs (versions, settings, errors), and it goes to GitHub or any chat. The
--  game lets addons open no links and use no clipboard, so both ways end in a
--  selected text to copy. Reports are public: no names of players go in.
-------------------------------------------------------------------------------
local _, ns = ...
local E = ns.E
local T = E.Theme

local R = {}
E.Report = R

local format, floor, concat = string.format, math.floor, table.concat

R.MIN = 10                  -- letters before a report says anything
R.MAX = 1000                -- letters the player can write
R.LINK_MAX = 6000           -- GitHub refuses addresses over about 8000
local ADDONS_MAX = 400

-------------------------------------------------------------------------------
--  The report
-------------------------------------------------------------------------------
-- Keeps line breaks, drops the game's escape codes and trailing spaces
local function clean(text)
    text = tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|+", "/")
    text = text:gsub("\r", ""):gsub("[%z\1-\9\11-\31]", " ")
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function letters(text)
    local _, n = clean(text):gsub("[^\128-\191%s]", "")
    return n
end

-- At most n bytes, with no half letter at the end
local function cut(text, n)
    if #text <= n then return text end
    text = text:sub(1, n + 1)
    return (text:gsub("[^\128-\191][\128-\191]*$", ""))
end

-- Reports are public, so names of players the text can be about become "(player)":
-- the whole name in any spelling, a part of it as it is written in a name.
local function known()
    local out, have = {}, {}
    local function put(name)
        name = E.FullName(name)
        if name and not have[name] then have[name] = true; out[#out + 1] = name end
    end
    local function all(list) for _, d in pairs(list or {}) do put(d.name or d.who) end end
    put(E.UnitFullName("player"))
    all(E.char.jobs); all(E.char.orders); all(E.Reader.wanted); all(E.Market.jobs); all(E.db.history)
    for _, name in ipairs(E.Talk.Names()) do put(name) end
    table.sort(out, function(a, b) return #a > #b end)
    return out
end

local function anonymous(text)
    local function hide(pattern) text = text:gsub("%f[%w\128-\255]" .. pattern .. "%f[^%w\128-\255]", "(player)") end
    local function plain(s) return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end
    local names, parts = known(), {}
    for _, name in ipairs(names) do
        local both = {}
        for part in name:gmatch("%S+") do
            both[#both + 1] = plain(part):gsub("%a", function(c) return "[" .. c:upper() .. c:lower() .. "]" end)
            if #part > 2 then parts[#parts + 1] = plain(part) end
        end
        if #both > 1 then hide(table.concat(both, "[%s%-]+")) end
    end
    for _, part in ipairs(parts) do hide(part) end
    return (text:gsub("%(player%)%-%w+", "(player)"))          -- the server behind a name
end

local function versions()
    local v, build = E.Call(GetBuildInfo)
    return format("Handyman %s, game %s (%s), %s", E.VERSION, tostring(v or "?"), tostring(build or "?"), tostring(E.Call(GetLocale) or "?"))
end

local function character()
    local _, class = E.Call(UnitClass, "player")
    return format("%s, level %s, %s", tostring(E.Str(class) or "?"), tostring(E.Num(E.Call(UnitLevel, "player")) or "?"),
        tostring(E.Str(E.Call(UnitFactionGroup, "player")) or "?"))
end

local function work()
    local names = {}
    for i, s in ipairs(E.Services.Offered()) do names[i] = s.name end
    local job = E.Jobs.Current()
    local now = job and E.Services.byCode[job.code]
    return format("%s, offers %s, %d customer(s)%s", E.char.open and "open" or "closed", #names > 0 and concat(names, ", ") or "nothing",
        #E.char.jobs, now and (", now " .. now.name) or "")
end

local function settings()
    local out = {}
    for k, v in pairs(E.DEFAULTS) do
        if type(v) ~= "table" and E.P[k] ~= v then out[#out + 1] = k .. "=" .. tostring(E.P[k]) end
    end
    table.sort(out)
    return #out > 0 and concat(out, ", ") or "as they came"
end

local function addons()
    local api = C_AddOns or {}
    local out = {}
    for i = 1, E.Call(api.GetNumAddOns) or 0 do
        local name = E.Str(E.Call(api.GetAddOnInfo, i))
        if name and name ~= "Handyman" and not name:find("^Blizzard_") and not name:find("^EllesmereUI.") and E.Call(api.IsAddOnLoaded, i) then
            local version = name == "EllesmereUI" and E.Str(E.Call(api.GetAddOnMetadata, i, "Version"))
            out[#out + 1] = name .. (version and " " .. version or "")
        end
    end
    local text = concat(out, ", ")
    if #text > ADDONS_MAX then text = cut(text, ADDONS_MAX) .. "..." end
    return text ~= "" and text or "none"
end

-- What goes along, the most useful first: a link that is too long loses the end
function R.Details()
    local d = { versions(), "Character: " .. character(), "Page: " .. (E.UI.Page() or "window closed") }
    for _, e in ipairs(E.errors) do
        d[#d + 1] = format("Error%s, %s ago: %s", e.count > 1 and " x" .. e.count or "", E.Ago(e.at) == "now" and "under 1m" or E.Ago(e.at), anonymous(e.text))
    end
    if #E.errors == 0 then d[#d + 1] = "Errors: none" end
    d[#d + 1] = "Customers: " .. work()
    d[#d + 1] = format("Market: %s, %d other(s)", E.Net.state, E.Market.Players())
    d[#d + 1] = "Changed settings: " .. settings()
    d[#d + 1] = "Other addons: " .. addons()
    return d
end

local function whole(words, details) return words .. "\n\n---\n- " .. concat(details, "\n- ") end
function R.Text(text, details) return whole(anonymous(clean(text)), details) end

local function encode(text)
    return (text:gsub("[^%w%-%._~]", function(c) return format("%%%02X", c:byte()) end))
end

-- The address of a new GitHub issue with everything filled in, and whether
-- something had to be left out
function R.Link(text, details)
    local all = anonymous(clean(text))
    local title = all:match("^[^\n]*")
    local short = cut(title, 80)
    local url = E.ISSUES .. "?title=" .. encode(short .. (short ~= title and "..." or "")) .. "&body="
    local room = R.LINK_MAX - #url
    local kept = { unpack(details) }
    local body = encode(whole(all, kept))
    while #body > room and #kept > 1 do
        kept[#kept] = nil
        body = encode(whole(all, kept))
    end
    local words = all
    while #body > room do
        words = cut(words, floor(#words * 0.9))
        body = encode(whole(words .. "...", kept))
    end
    return url .. body, #kept < #details or words ~= all
end

-------------------------------------------------------------------------------
--  Window
-------------------------------------------------------------------------------
local W, H, PAD = 500, 436, 24
local win, details

local function showWrite()
    win.copy:Hide()
    win.write:Show()
    win.sub:SetText("Say what went wrong and what you expected.")
end

local function showCopy(text, sub, note)
    win.write:Hide()
    win.copy:Show()
    win.sub:SetText(sub)
    win.note:SetText(note)
    win.copied = nil
    win.out.text = text
    win.out:SetText(text)
    win.out:SetFocus()
    win.out:HighlightText()
end

local function refresh()
    local enough = letters(win.words:GetText()) >= R.MIN
    win.link:SetEnabled(enough)
    win.text:SetEnabled(enough)
    win.need:SetText(enough and "Reports are public." or "Write a few words first.")
end

local function build()
    win = T.Window({ name = "Handyman_Report", width = W, height = H, store = E.P.report, defPoint = "CENTER", strata = "DIALOG", corner = 22, escape = true })
    local title = T.Text(win.body, "title")
    title:SetPoint("TOPLEFT", PAD, -17)
    title:SetText("Report a problem")
    win.sub = T.Text(win.body, "sub", "dim")
    win.sub:SetPoint("TOPLEFT", PAD, -46)
    local line = T.Line(win.body, 0.34)
    line:SetPoint("TOPLEFT", 0, -72); line:SetPoint("TOPRIGHT", 0, -72)
    win.close = T.IconButton(win.body, "close", 30, function() win:Hide() end, nil, "red")
    win.close:SetPoint("TOPRIGHT", -14, -18)

    -- first: what went wrong
    win.write = CreateFrame("Frame", nil, win.body)
    win.write:SetPoint("TOPLEFT", PAD, -88); win.write:SetPoint("BOTTOMRIGHT", -PAD, PAD - 4)
    win.words = T.Area(win.write, W - PAD * 2, 112, "What were you doing, and what happened?", true)
    win.words.frame:SetPoint("TOPLEFT")
    win.words:SetMaxLetters(R.MAX)
    win.words:HookScript("OnTextChanged", refresh)
    local head = T.Text(win.write, "strong")
    head:SetPoint("TOPLEFT", 0, -126)
    head:SetText("Handyman adds this")
    local cap = T.Text(win.write, "cap", "faint", "RIGHT")
    cap:SetPoint("TOPRIGHT", 0, -128)
    cap:SetText("No player names")
    local card = T.Card(win.write)
    card:SetPoint("TOPLEFT", 0, -148); card:SetPoint("BOTTOMRIGHT", 0, 44)
    win.scroll = T.Scroll(card)
    win.scroll:SetPoint("TOPLEFT", 14, -10); win.scroll:SetPoint("BOTTOMRIGHT", -20, 10)
    win.added = T.Wrap(T.Text(win.scroll.body, "sub", "dim"), W - PAD * 2 - 34, 60)
    win.added:SetPoint("TOPLEFT")
    win.link = T.Button(win.write, "Report on GitHub", nil, 32, function()
        local url, short = R.Link(win.words:GetText(), details)
        showCopy(url, "This address opens a new report with everything filled in.",
            short and "Paste it in your browser. Some details did not fit in it; Copy report has them all."
                or "Paste it in your browser. You need a free GitHub account to send it.")
    end, "gold")
    win.link:SetPoint("BOTTOMRIGHT")
    win.text = T.Button(win.write, "Copy report", nil, 32, function()
        showCopy(R.Text(win.words:GetText(), details), "The whole report as text.", "Paste it wherever you want to send it.")
    end)
    win.text:SetPoint("RIGHT", win.link, "LEFT", -8, 0)
    win.need = T.Text(win.write, "cap", "faint")
    win.need:SetPoint("BOTTOMLEFT", 0, 10)

    -- then: take it along
    win.copy = CreateFrame("Frame", nil, win.body)
    win.copy:SetPoint("TOPLEFT", PAD, -88); win.copy:SetPoint("BOTTOMRIGHT", -PAD, PAD - 4)
    win.how = T.Text(win.copy, "head")
    win.how:SetPoint("TOPLEFT")
    win.out = T.Area(win.copy, W - PAD * 2, 200, nil, true)
    win.out.frame:SetPoint("TOPLEFT", 0, -28)
    win.note = T.Wrap(T.Text(win.copy, "sub", "dim"), W - PAD * 2, 2)
    win.note:SetPoint("TOPLEFT", 0, -240)
    win.how:SetText("Press Ctrl+C to copy")
    -- it can be copied, not changed
    win.out:HookScript("OnTextChanged", function(self, typed)
        if typed then self:SetText(self.text); self:HighlightText() end
    end)
    win.out:HookScript("OnEditFocusGained", function(self) win.how:SetText("Press Ctrl+C to copy"); self:HighlightText() end)
    win.out:SetScript("OnMouseUp", function(self) self:HighlightText() end)
    win.out:HookScript("OnKeyDown", function(_, key)
        if key == "C" and IsControlKeyDown() then win.copied = true; win.how:SetText("Copied") end
    end)
    local back = T.Button(win.copy, "Back", nil, 32, showWrite)
    back:SetPoint("BOTTOMLEFT")
    local done = T.Button(win.copy, "Done", nil, 32, function()
        if win.copied then win.words:SetText("") end      -- not copied: keep what they wrote
        win:Hide()
    end, "gold")
    done:SetPoint("BOTTOMRIGHT")
end

function R.Open()
    if not win then build() end
    if win:IsShown() then win:Raise() return end
    details = R.Details()
    win.added:SetText(concat(details, "\n"))
    showWrite()
    win:Show()
    win.scroll:SetTall(win.added:GetStringHeight())
    refresh()
end
