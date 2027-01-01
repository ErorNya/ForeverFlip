-- The Farm tab. First what every look shares: what the buttons do, what the cells say and how a page is asked to
-- draw itself again. Then the pages of the Modern window. What a page shows is in Modules/FarmView.lua.
local UI = ForeverFlip.UI
local S = UI.shared
local F, U, L = S.F, S.U, S.L
local button, text = S.button, S.text
local Farm, T, V, P = F.Farm, F.FarmTrip, F.FarmView, F.FarmPlan
local C = UI.common.farm

-- What the buttons do. `look` belongs to the window in use: go(view) opens a page of it, sell() the place to post.
local ACTS = {}

function C.refresh()
    UI.refresh()
end

function C.press(b, page, look)
    if b and not b.off and ACTS[b.act] then
        F.Engine.input()
        ACTS[b.act](b.arg, page, look)
        F.Engine.changed(true)
        C.refresh()
    end
end

-- Every start ends on the Run page, where the new run is the first row.
local function began(run, look)
    if run then
        V.newRun()
        look.go("run")
    end
end

local function limit()
    local minutes = P.time()
    return minutes > 0 and minutes * 60 or nil
end

function ACTS.start(row, page, look)
    began(P.startRun(row, page.trip), look)
end

function ACTS.begin(goal, _, look)
    began(Farm.start({ map = goal.map, what = goal.what }, limit()), look)
end

function ACTS.route(_, _, look)
    local stops = T.route()
    if stops[2] then
        local goal = { map = stops[1].map, what = T.routeWhat(stops), way = T.packRoute(stops) }
        began(Farm.start(goal, limit()), look)
    end
end

-- To a merchant, and with no one to visit to the auction house: the card leads there as it leads to a vein.
function ACTS.visit(npc, _, look)
    began(P.startVisit(npc), look)
end

function ACTS.house(map, _, look)
    began(Farm.start({ map = map, what = "shop" }), look)
end

-- The Map page, with what the button was about on it.
local function showMap(look, map, with, more)
    V.showMap(map, with, more)
    look.go("map")
end

function ACTS.trip(row, _, look)
    showMap(look, row.map, "trip", { row = row })
end

function ACTS.vendormap(npc, _, look)
    local visit = P.visitOf(npc)
    if visit then
        showMap(look, visit.who.map, "vendor", { npc = npc })
    end
end

function ACTS.loopmap(row, _, look)
    if row then
        V.choose("gather", row.id)
        showMap(look, row.map, "loop", { row = row })
    else
        showMap(look, V.mapNow())
    end
end

function ACTS.runmap(run, _, look)
    local first = run.buy and run.buy[1]
    showMap(look, first and first.map or run.map, "run", { run = run })
end

function ACTS.loop(_, _, look)
    showMap(look, V.mapNow(), "loop", { what = V.what() })
end

function ACTS.places(_, _, look)
    showMap(look, V.mapNow())
end

-- The loop the addon worked out becomes the player's own route, to add and take off stops.
function ACTS.copyloop(map, _, look)
    local stops = {}
    for i = 1, math.min(#map.stops, T.MOST) do
        local s = map.stops[i]
        stops[i] = { map = map.map, x = s.x, y = s.y, n = 1, group = UI.common.farmMap.groupOf(map.map, map.what, s) }
    end
    T.keepRoute(stops)
    showMap(look, map.map)
end

function ACTS.undo()
    T.undo()
end

function ACTS.clear()
    T.keepRoute({})
end

function ACTS.material(id)
    V.only = V.only ~= id and id or nil
end

-- The merchants alone, and with the next click everything again.
function ACTS.shops()
    V.kind, V.only = V.kind ~= "shop" and "shop" or "both", nil
end

function ACTS.zone(map)
    V.goTo(map)
end

function ACTS.pause()
    Farm.pause("you")
end

function ACTS.resume(run)
    Farm.resume(run)
    V.newRun()
end

function ACTS.drop(one)
    if Farm.drop(one) then
        V.newRun()
        V.chosen.runs = nil
        F.Engine.notify(L("Run deleted. Undo brings it back."))
    end
end

function ACTS.undrop()
    local one = Farm.undrop()
    if one then
        -- The row comes back chosen, so it is plain which run it was.
        V.newRun()
        V.runAt, V.chosen.runs = V.rowID(one), V.rowID(one)
    end
end

for _, view in ipairs({ "server", "zones", "loot" }) do
    ACTS[view] = function(_, _, look)
        look.go(view)
    end
end

function ACTS.tab(view, _, look)
    look.go(view)
end

function ACTS.sell(_, _, look)
    look.sell()
end

function ACTS.finish(run, _, look)
    Farm.finish(run)
    V.newRun()
    look.go("run")
end

-- The same zone and material again. The plan knows its sum, unless the zone fell out of the table since.
function ACTS.again(session, _, look)
    local row
    for _, r in ipairs(not session.way and P.gatherRows() or {}) do
        if r.map == session.place and r.what == session.what then
            row = r
        end
    end
    local goal = { map = session.place, what = session.what, way = session.way }
    began(row and P.startRun(row) or Farm.start(goal, limit()), look)
end

function ACTS.list(row)
    if F.db.shopping[row.key] then
        F.Shopping.remove(row.key)
        F.Engine.notify(L("Taken off the shopping list."))
    else
        F.Shopping.add(row.key, row.cost, math.max(1, math.floor(row.qty or 1)), row.name)
        F.Engine.notify(L("Added to the shopping list."))
    end
end

function ACTS.waypoint(to)
    if F.Compat.showSpot(to.map, to.x, to.y, true) then
        F.Engine.notify(string.format(L("Waypoint set: %s. It takes the place of your own pin."), to.name))
    else
        F.Engine.notify(L("The game takes no pin on this map."))
    end
end

function ACTS.who(map)
    F.FarmShare.askWho(map)
end

function ACTS.leaveOut(arg)
    if not T.leaveOut(arg.map, arg.stop) then
        F.Engine.notify(L("A loop needs a few stops, so this one stays."))
    end
    V.stop = nil
end

function ACTS.bringBack(map)
    T.bringBack(map)
end

-- Sharing is off until the player has read what it sends.
C.CONSENT = {
    "While a run is on, the addon tells other Forever Flip users of your server which zone you farm and what. They do the same.",
    "The channel gets your zone and goal while you gather there. Fishing and skinning stay private.",
    "Also sent: what a merchant has left of the goods he runs out of, when you open his window.",
    "Never sent: where exactly you are, your gold, your bags.",
    "What one player reports is shown. It counts once a second player confirms it.",
    "The game puts your character name on every addon message. Forever Flip does not show or keep it.",
    "Off until you turn it on. Change it any time in Settings.",
}
function C.share(on)
    F.db.settings.farmShare = on and true or false
    F.FarmShare.onRun()
    F.Engine.changed(true)
    if UI.syncFarm then
        UI.syncFarm() -- the switch of the Settings page, which waited for the answer
    end
    C.refresh()
end

function ACTS.consent()
    local lines = {}
    for i, line in ipairs(C.CONSENT) do
        lines[i] = L(line)
    end
    UI.common.ask("FOREVERFLIP_FARM_SHARE", {
        title = L("See where it is crowded?"),
        note = table.concat(lines, "\n"),
        glyph = "eye",
        accept = "Share and see",
        cancel = "Not now",
        onAccept = function()
            C.share(true)
        end,
    })
end
C.askShare = ACTS.consent

-- What the cells say
local TONES = {
    quiet = "good",
    up = "good",
    ["in"] = "good",
    one = "good",
    some = "warn",
    told = "warn",
    new = "warn",
    busy = "bad",
    no = "bad",
    none = "soft",
}
function C.paint(words, cls)
    return (UI.C[TONES[cls] or "white"] or "") .. words .. "|r"
end

function C.money(copper)
    return copper and U.tableMoney(V.round(copper)) or UI.common.none()
end

function C.qty(row)
    return row.qty and (row.about or "") .. Farm.count(row.qty) or UI.common.none()
end

-- Green counts in the sum; amber does not, because nobody has seen the goods or nothing sold yet.
function C.profit(row)
    if not row.profit then
        return UI.common.none()
    end
    local tone = row.dim and "soft" or row.profit < 0 and "bad" or row.counts and "good" or "warn"
    return UI.C[tone] .. (row.about or "") .. U.tableMoney(V.round(row.profit)) .. "|r"
end

function C.status(row)
    return C.paint(UI.sentence(row.status.t), row.status.cls)
end

function C.minutes(row)
    if not row.minutes then
        return UI.common.none()
    end
    return (row.guess and "~" or "") .. math.floor(row.minutes + 0.5)
end

C.CELLS = {
    qty = C.qty,
    cost = function(row)
        return C.money(row.cost)
    end,
    ask = function(row)
        return C.money(row.ask)
    end,
    there = function(row)
        return C.money(row.there)
    end,
    profit = C.profit,
    day = function(row)
        return UI.perDay(row.day)
    end,
    chance = function(row)
        return UI.saleChanceText(row.chance)
    end,
    status = C.status,
    minutes = C.minutes,
    best = function(row)
        return row.best or UI.common.none()
    end,
    house = function(row)
        return row.house
    end,
}

-- What a column sorts by. What cannot be gathered or reached yet stays at the end.
function C.value(row, field)
    if field == "name" then
        return row.name
    elseif field == "status" then
        return row.status.t
    elseif field == "best" or field == "house" then
        return row[field]
    end
    local v = row[field]
    return v and (row.dim and v - 1e12 or v) or nil
end

function C.icon(row)
    return row.icon or UI.shared.icon(row.item) -- Classic brings icons of its own
end

function C.goldLabel()
    return string.format(L("Count my gold (%s)"), U.money(math.floor(F.Engine.wallet() / 10000) * 10000))
end

-- The switch under a page: the gold of the player where goods are bought, the skills on the Map.
-- { on, label, short, title, about }; C.flip(page, on) sets it. Nil for a page without one.
function C.switch(page)
    if page.gold then
        return {
            on = F.db.settings.farmGold ~= false,
            label = C.goldLabel(),
            short = L("Count my gold"),
            title = "Count my gold",
            about = "On: only goods you can pay for now are in the sum, the best return first. Off: as if you had all the gold for them.",
        }
    elseif page.can then
        return {
            on = V.onlyMine(),
            label = L("Only what I can gather"),
            short = L("Only mine"),
            title = "Only what I can gather",
            about = "On: places your Mining or Herbalism is enough for. Off: every known place, those out of your reach are faint.",
        }
    end
end

function C.flip(page, on)
    if page.gold then
        F.db.settings.farmGold = on and true or false
        F.Engine.changed()
    else
        UI.optionSet("farmCan", on and true or false)
        F.Engine.changed(true)
    end
    C.refresh()
end

-- The hover of that switch, asked when the pointer comes: the page may have changed since.
function C.switchTip(box, page)
    local function word(field)
        return function()
            local switch = C.switch(page())
            return switch and switch[field] or ""
        end
    end
    UI.tip(box, word("title"), word("about"), "ANCHOR_TOP")
end

-- The Time of the trip, the Days of what is behind or the kinds of places: the choices, the current one and what a
-- click does.
C.SPAN_NAMES = { time = "Time", days = "Days", kind = "Places" }
function C.spans(page)
    local out = {}
    for i, e in ipairs(page.span == "time" and V.TIMES or page.span == "kind" and V.KINDS or V.SPANS) do
        out[i] = { L(e[2]), e[1] }
    end
    return out, page.span == "time" and P.time() or page.span == "kind" and V.kind or V.days[page.view]
end

function C.setSpan(page, value)
    if page.span == "time" then
        F.db.settings.farmTime = value
    elseif page.span == "kind" then
        V.kind, V.only = value, nil
    else
        V.days[page.view] = value
    end
    F.Engine.changed(page.span ~= "time")
    C.refresh()
end

-- The whole sentence of the bar: what matters first, the note in the hover.
function C.words(page)
    return page.say .. (page.hint and page.hint ~= "" and "\n" .. page.hint or "")
end

-- The words of a line beside the map, with the mark its places have on it.
function C.sideText(line, colour)
    local words = colour and C.paint(line[2], colour) or line[2]
    return line.mark and UI.common.farmMap.sign(line.mark) .. words or words
end

-- A line beside the map that does something: opens a zone, or leaves one material on it.
function C.sideLine(parent, fs, line, page, look)
    local b = rawget(fs, "hit")
    if not (line and line.act) then
        if b then
            b:Hide()
        end
        return
    end
    if not b then
        b = CreateFrame("Button", nil, parent)
        b:SetPoint("TOPLEFT", fs, "TOPLEFT", -4, 2)
        b:SetPoint("BOTTOMRIGHT", fs, "BOTTOMRIGHT", 2, -2)
        local glow = b:CreateTexture(nil, "HIGHLIGHT")
        glow:SetAllPoints()
        glow:SetColorTexture(1, 1, 1, 0.08)
        b:SetScript("OnClick", function(self)
            C.press(self.line, self.page, self.look)
        end)
        fs.hit = b
    end
    b.line, b.page, b.look = line, page, look
    b:Show()
end

-- Why a page has no rows, and the one thing to do about it.
function C.explain(t, page, look)
    if page.empty and #page.rows == 0 then
        if not t.explain then
            t.empty:SetText(page.empty) -- Classic's lists have words only, the bar has the button
            t.empty:Show()
        elseif page.step == "scan" then
            t.explain(page.empty, UI.scanStep(true))
        elseif page.step == "farm" then
            t.explain(page.empty, "Gather", function()
                F.Engine.input()
                look.go("gather")
            end)
        else
            t.explain(page.empty)
        end
    else
        t.empty:Hide()
    end
end

-- The rows of a list, for the number on its chip; nothing while the plan is still being worked out.
function C.counter(list)
    return function()
        local rows = P[list]()
        return rows and #rows - (rows[1] and rows[1].kind == "bags" and 1 or 0)
    end
end

-- The list of a page: a table for each set of columns, of which the page's own shows. `columns` = { deals = {...},
-- zones = ..., places = ..., servers = ... }, each column with its `field`. The looks differ in three things:
-- `o.bind(row, key)` ties a row to its item, `o.note(t, row, words)` writes what stands under the name, and
-- `o.chance(row, cell, chance)` draws the sale chance. Returns the function that fills it with a page.
function C.tableList(area, columns, rows, o)
    local tables, all, shown = {}, {}, nil
    local make = UI.shared.table_
    local function click(row)
        if row.id then
            V.choose(shown.view, row.id)
            C.refresh()
        end
    end
    for kind, list in pairs(columns) do
        local t = make(area, list, rows, click, nil, o.size)
        t.columns = list
        for i, column in ipairs(list) do
            if column.field == "chance" and o.prepare then
                o.prepare(t, i - 1)
            end
        end
        tables[kind] = t
        all[#all + 1] = t
    end

    local function fillRow(t, r, e, on)
        if not e then
            r.id = nil
            o.bind(r)
            r:Hide()
            return
        end
        r.id = e.id
        local item = (e.kind == "vendor" or e.kind == "loot" or e.kind == "server") and e.key
            or e.kind == "gather" and e.parts and e.parts[1] and e.parts[1].key
            or nil
        o.bind(r, item)
        r.selected:SetShown(e == on)
        r.icon:SetTexture(C.icon(e))
        r.icon:SetAlpha(e.dim and 0.5 or 1)
        r.name:SetText(e.dim and UI.C.soft .. e.name .. "|r" or e.name)
        if o.note then
            o.note(t, r, e.sub ~= "" and e.sub or nil)
        end
        for i = 2, #t.columns do
            local field = t.columns[i].field
            if field == "chance" and o.chance then
                o.chance(r, i - 1, e.chance)
            else
                r.cols[i - 1]:SetText(C.CELLS[field](e))
            end
        end
        r:Show()
    end

    local sorted
    return function(page, look)
        shown = page
        local kind = page.columns or "deals"
        for name, other in pairs(tables) do
            if name ~= kind then
                other.show(false)
            end
        end
        local t = tables[kind]
        t.show(true)
        -- A page leaves out a column whose cells would all be empty; the others stay where they are.
        for i, column in ipairs(t.columns) do
            local skip = page.skip and page.skip[column.field] or false
            t.headers[i]:SetShown(not skip)
            for _, r in ipairs(i > 1 and t.rows or {}) do
                r.cols[i - 1]:SetAlpha(skip and 0 or 1)
            end
        end
        if sorted ~= page.view then
            sorted = page.view
            t.offset = 0
        end
        -- The runs stay over what they brought, however it is sorted.
        local pinned, rest = {}, {}
        for _, e in ipairs(page.rows) do
            local to = e.pin and pinned or rest
            to[#to + 1] = e
        end
        local list = t.sort(rest, function(e, column)
            return C.value(e, t.columns[column].field)
        end)
        if pinned[1] then
            for _, e in ipairs(t.sorted) do
                pinned[#pinned + 1] = e
            end
            t.sorted = pinned
            list = t.window(pinned)
        end
        for i, r in ipairs(t.rows) do
            fillRow(t, r, list[i], page.on)
        end
        C.explain(t, page, look)
        return t
    end,
        all
end

-- The pages of Farm take the place of their parent in the menu.
function C.menuID(id)
    local view = type(id) == "string" and id:match("^farm:(%a+)$") or nil
    return view and V.PARENT[view] and "farm:" .. V.PARENT[view] or id
end

-- Away from the auction house this window opens by itself; Classic has a small one for it (ClassicFarm.lua).
function UI.openFarmAway(view)
    if UI.win.away then
        UI.show("farm:" .. view)
    else
        UI.common.keepAwayRoute("farm:" .. view)
        UI.openAway()
    end
end

-- Opens a page of Farm wherever the player is: in the window that is open, or in the one for the open world.
function C.openAt(view)
    V.opened(view)
    if not F.AH.isOpen() then
        UI.openFarmAway(view)
        return
    elseif UI.common.openSimpleFarm(view) then
        return
    end
    if not (UI.frame and UI.frame:IsVisible()) then
        UI.openFromButton()
    end
    if UI.frame then
        UI.show("farm:" .. view)
    end
end

-- The Map page on a run, from its card.
function C.openRunMap(run)
    local first = run.buy and run.buy[1]
    V.showMap(first and first.map or run.map, "run", { run = run })
    C.openAt("map")
end

-- Once the player's saved data is there and the window's look is chosen.
local started
function C.start()
    if started then
        return
    end
    started = true
    F.Engine.listen("farmPlan", function()
        F.Engine.changed(true)
    end)
    -- A stop, a piece of loot or a new word about a zone: a Farm page that is open shows it.
    for _, event in ipairs({ "farmRun", "farmLoot", "farmWay", "farmOthers" }) do
        F.Engine.listen(event, function()
            if UI.section == "farm" then
                F.Engine.changed(true)
            end
        end)
    end
    UI.common.farmMap.start()
    UI.common.farmRun.start()
end

-- The Modern window
local ROWS = 14
local COLUMNS = {
    deals = {
        { "Name", field = "name" },
        {
            "Qty",
            52.1,
            nil,
            "Expected units in the time you have. ~ marks a short sample or a crowd adjustment.",
            field = "qty",
        },
        {
            "Avg each",
            98.3,
            nil,
            "What a unit costs at the merchant. Gathering costs nothing.",
            money = true,
            field = "cost",
        },
        { "Sells at", 98.3, nil, "The price of a unit at your auction house.", money = true, field = "ask" },
        {
            "Profit",
            143,
            nil,
            "After the auction house cut, for as many units as the market takes. Amber is not in the sum: nobody has seen the goods yet, or nothing sold so far.",
            money = true,
            field = "profit",
        },
        { "Est./day", 96.4, nil, "Units a day that sell at this price.", field = "day" },
        { "Sale chance", 127, nil, "The chance of selling it all in one listing.", field = "chance" },
        { "Status", 78.7, nil, "Who else farms there, or whether the merchant has it.", field = "status" },
    },
    zones = {
        { "Name", field = "name" },
        { "Cost", 124, nil, "What the goods of its merchants cost.", money = true, field = "cost" },
        {
            "Profit",
            143,
            nil,
            "Farming and the merchants of the zone together, in the time you have.",
            money = true,
            field = "profit",
        },
        { "Minutes", 96, nil, "The way there from where you are.", field = "minutes" },
        { "Status", 118, nil, "Who else farms there.", field = "status" },
    },
    places = {
        { "Name", field = "name" },
        { "Best there", 120, nil, "What pays most in the zone.", field = "best" },
        { "Profit", 170, nil, "For the time you chose, or one hour with no limit.", money = true, field = "profit" },
        { "Status", 118, nil, "Who else farms there.", field = "status" },
    },
    servers = {
        { "Name", field = "name" },
        { "Sells at", 110, nil, "The price where you are now.", money = true, field = "ask" },
        { "Sell in", 190, nil, "The house among your characters that pays clearly more.", field = "house" },
        { "Sells there", 120, nil, "Its price there.", money = true, field = "there" },
        { "Est./day", 96, nil, "Units a day that sell there.", field = "day" },
        { "Sale chance", 127, nil, "The chance of selling it all in one listing.", field = "chance" },
    },
}
C.COLUMNS = COLUMNS

local GLYPHS = { "coins", "eye", "clock", "swing" }
local RUN_GLYPHS = { "clock", "coins", "trending-up", "eye" }
local state = { view = "all" }
UI.farmState = state

local look = {
    go = function(view)
        UI.show(view == "loot" and "farm:loot" or "farm:" .. view)
    end,
    sell = function()
        UI.show("sell:sale")
    end,
}
state.look = look

-- Under the chart's own place: where the word about a zone comes from, or what "Which server" found.
local function box(p)
    local theme = UI.theme
    local b = CreateFrame("Frame", nil, p)
    b:SetPoint("TOPLEFT", state.insight.frame, "TOPLEFT")
    b:SetPoint("BOTTOMRIGHT", state.insight.frame, "BOTTOMRIGHT", UI.STAT_CARD + UI.PAGE_GAP, 0)
    theme.panel(b, theme.rgb.panel, theme.rgb.line)
    b.head = text(b, "GameFontHighlight")
    b.head:SetFontObject(theme.strong("ForeverFlipFarmBox", 13.2, theme.rgb.white))
    b.head:SetPoint("TOPLEFT", 15, -13)
    b.head:SetPoint("RIGHT", -15, 0)
    b.lines = {}
    local function line(i)
        local row = b.lines[i]
        if not row then
            row = {
                left = text(b, "GameFontHighlightSmall"),
                right = text(b, "GameFontHighlightSmall"),
            }
            row.left:SetFontObject(theme.text("ForeverFlipFarmBoxLine", 11.4, theme.rgb.soft))
            row.right:SetFontObject(theme.text("ForeverFlipFarmBoxValue", 11.4, theme.rgb.white))
            row.right:SetPoint("TOPRIGHT", b, "TOPRIGHT", -15, -40 - (i - 1) * 23)
            row.right:SetJustifyH("RIGHT")
            row.left:SetPoint("TOPLEFT", b, "TOPLEFT", 15, -40 - (i - 1) * 23)
            row.left:SetPoint("RIGHT", row.right, "LEFT", -14, 0)
            row.left:SetWordWrap(false)
            b.lines[i] = row
        end
        return row
    end
    function b.fill(content)
        b.head:SetText(content.head)
        local n = 0
        for _, pair in ipairs(content.pairs) do
            n = n + 1
            line(n).left:SetText(pair[1])
            line(n).right:SetText(C.paint(pair[2], pair[3]))
        end
        for _, words in ipairs(content.lines) do
            n = n + 1
            line(n).left:SetText(words)
            line(n).right:SetText("")
        end
        for i = n + 1, #b.lines do
            line(i).left:SetText("")
            line(i).right:SetText("")
        end
    end
    b:Hide()
    return b
end

-- A zone with the words beside it, in place of the table and the chart; the strip under the table moves over to it.
local SIDE = 196
local function mapPage(p)
    local theme = UI.theme
    local frame = CreateFrame("Frame", nil, p)
    frame:SetPoint("TOPLEFT")
    frame:SetPoint("BOTTOMRIGHT", 0, UI.PAGE_FOOT + UI.PAGE_GAP)
    theme.panel(frame, theme.rgb.panel, theme.rgb.line)
    frame.map = UI.common.farmMap.panel(frame, text)
    frame.map:SetPoint("TOPLEFT", 8, -8)
    frame.name = text(frame.map, "GameFontHighlight")
    frame.name:SetFontObject(theme.strong("ForeverFlipFarmZone", 14, theme.rgb.white))
    frame.name:SetPoint("TOPLEFT", 10, -8)
    frame.side = {}
    local fonts = {
        h = theme.text("ForeverFlipFarmSideHead", 11.4, theme.rgb.muted),
        b = theme.strong("ForeverFlipFarmSide", 12.3, theme.rgb.white),
        t = theme.text("ForeverFlipFarmSideText", 11.4, theme.rgb.soft),
    }
    function frame.fill(page)
        local width, height = frame:GetSize()
        width, height = tonumber(width) or UI.PAGE_WIDTH, tonumber(height) or 480
        frame.map.show(page.map, math.max(200, width - SIDE - 24), math.max(140, height - 16 - UI.TABLE_FOOT))
        frame.name:SetText(page.title or "")
        local last, gap = nil, 0
        local n = 0
        for _, line in ipairs(page.side or {}) do
            if line[1] == "gap" then
                gap = 12
            else
                n = n + 1
                local fs = frame.side[n]
                if not fs then
                    fs = text(frame, "GameFontHighlightSmall")
                    fs:SetWidth(SIDE - 8)
                    fs:SetSpacing(2)
                    frame.side[n] = fs
                end
                fs:SetAlpha(line.dim and 0.5 or 1)
                C.sideLine(frame, fs, line, page, look)
                fs:SetFontObject(fonts[line[1]] or line[1] == "" and fonts.t or fonts.b)
                fs:SetText(C.sideText(line, line[1] ~= "h" and line[1] ~= "b" and line[1] ~= "" and line[1] or nil))
                fs:ClearAllPoints()
                if last then
                    fs:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -(line[1] == "h" and 10 or 4) - gap)
                else
                    fs:SetPoint("TOPLEFT", frame.map, "TOPRIGHT", 12, -4)
                end
                fs:Show()
                last, gap = fs, 0
            end
        end
        for i = n + 1, #frame.side do
            frame.side[i]:Hide()
            C.sideLine(frame, frame.side[i])
        end
    end
    frame:Hide()
    return frame
end

-- The materials of a mixed row stand as small icons over the chart: a click shows the price of that one.
local function partButtons(view)
    local list = {}
    for i = 1, 4 do
        local b = CreateFrame("Button", nil, view.frame)
        b:SetSize(19, 19)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        UI.theme.itemRim(b, b.icon)
        b:SetPoint("RIGHT", view.historyLink, "LEFT", -10 - (4 - i) * 24, 0)
        b:SetScript("OnClick", function()
            F.Engine.input()
            V.part[state.page.view] = b.index
            C.refresh()
        end)
        UI.barHover(b, function()
            return b.part and Farm.nameOf(b.part.id)
        end)
        b:Hide()
        list[i] = b
    end
    return list
end

function UI.createFarm(p)
    state.insight = UI.buildInsight(p)
    state.parts = partButtons(state.insight)
    local area = UI.pageList(p, 0, true, UI.PAGE_FOOT)
    state.area = area
    local all
    state.fill, all = C.tableList(area, COLUMNS, ROWS, {
        size = UI.PAGE_SIZE,
        bind = UI.bindRowItem,
        prepare = UI.addChanceBars,
        chance = UI.showSaleChance,
        note = function(t, r, words)
            t.rowNote(r, words)
        end,
    })
    local foot = UI.tableFoot(area, all, { {}, { L("Cost") }, { L("Profit"), "green" } }, 3)
    state.foot = foot
    state.span = UI.selectField(foot, 96, function()
        return C.spans(state.page)
    end, function(value)
        C.setSpan(state.page, value)
    end)
    state.span:SetPoint("RIGHT", foot.prev, "LEFT", -12, -UI.theme.TEXT_LIFT)
    state.spanLabel = text(foot, "GameFontHighlightSmall")
    state.spanLabel:SetFontObject(UI.theme.text("ForeverFlipFootLabel", 11.4, UI.theme.rgb.soft))
    state.spanLabel:SetPoint("RIGHT", state.span, "LEFT", -8, UI.theme.TEXT_LIFT)
    local gold = CreateFrame("CheckButton", nil, foot, "UICheckButtonTemplate")
    gold:SetSize(40, 24)
    UI.skin("check", gold)
    gold:SetScript("OnClick", function(self)
        C.flip(state.page, self:GetChecked())
    end)
    C.switchTip(gold, function()
        return state.page
    end)
    state.gold = gold
    state.goldLabel = text(foot, "GameFontHighlightSmall")
    state.goldLabel:SetFontObject(UI.theme.text("ForeverFlipFootLabel", 11.4, UI.theme.rgb.soft))
    state.goldLabel:SetPoint("RIGHT", gold, "LEFT", -4, UI.theme.TEXT_LIFT)

    state.box = box(p)
    state.map = mapPage(p)

    local bar = UI.actionBar(p)
    state.bar, state.buttons = bar, {}
    for i = 1, 4 do
        state.buttons[i] = UI.barButton(button(bar, "Map", 87, function()
            C.press(state.page.buttons[i], state.page, look)
        end))
    end
    state.main = UI.barButton(
        button(bar, "Start run", 118, function()
            C.press(state.page.main, state.page, look)
        end),
        true
    )
end

local function fillFoot(page)
    local foot, tiles = state.foot, state.foot.tiles
    local home = page.map and state.map or state.area
    if foot.home ~= home then
        foot.home = home
        foot:SetParent(home)
        foot:ClearAllPoints()
        foot:SetPoint("BOTTOMLEFT", home, "BOTTOMLEFT", 1, 1)
        foot:SetPoint("BOTTOMRIGHT", home, "BOTTOMRIGHT", -1, 1)
        for _, part in ipairs({ foot.prev, foot.next, foot.pages }) do
            part:SetShown(home == state.area)
        end
        state.span:ClearAllPoints()
        if page.map then
            state.span:SetPoint("RIGHT", foot, "RIGHT", -12, 0)
        else
            state.span:SetPoint("RIGHT", foot.prev, "LEFT", -12, -UI.theme.TEXT_LIFT)
        end
    end
    tiles[1]:set(page.count or "")
    for i, sum in pairs({ [2] = page.cost or false, [3] = page.profit or false }) do
        tiles[i]:SetShown(sum ~= false)
        if sum then
            tiles[i]:set(U.tableMoney(V.round(sum)), sum < 0 and UI.theme.rgb.red or nil)
        end
    end
    -- Profit alone moves up to the count, where Cost stands on the other pages.
    tiles[3]:SetPoint("LEFT", page.cost and tiles[2] or tiles[1], "RIGHT", 8.8, 0)
    local span = page.span ~= nil
    state.span:SetShown(span)
    state.spanLabel:SetShown(span)
    if span then
        state.span.show()
        state.spanLabel:SetText(L(C.SPAN_NAMES[page.span]))
    end
    local switch = C.switch(page)
    state.gold:SetShown(switch ~= nil)
    state.goldLabel:SetShown(switch ~= nil)
    if switch then
        state.gold:SetChecked(switch.on)
        state.goldLabel:SetText(switch.label)
        state.gold:ClearAllPoints()
        state.gold:SetPoint(
            "RIGHT",
            span and state.spanLabel or foot.prev,
            "LEFT",
            -14,
            span and -UI.theme.TEXT_LIFT or 0
        )
    end
end

local function fillChart(page)
    local view, on, part = state.insight, page.on, page.part
    UI.previewMarket(view, part and part.key, part and part.q and part.q.ask, true, part and part.id)
    local own = on and on.facts ~= nil
    local list = {}
    local rgb = UI.theme.rgb
    local tones = { quiet = rgb.green, up = rgb.green, some = rgb.amber, told = rgb.amber, new = rgb.amber }
    tones["in"], tones.one, tones.busy, tones.no, tones.none = rgb.green, rgb.green, rgb.red, rgb.red, rgb.muted
    for i, fact in ipairs(page.facts) do
        list[i] = { fact[1], fact[2], tones[fact[3]], (own and RUN_GLYPHS or GLYPHS)[i] }
    end
    view.setFacts(list, own)
    local n = page.items and #page.items or 0
    for i, b in ipairs(state.parts) do
        local slot = i - (4 - n)
        local item = n > 1 and page.items[slot] or nil
        b.part, b.index = item, slot
        b:SetShown(item ~= nil)
        if item then
            b.icon:SetTexture(S.icon(item.id))
            b:SetAlpha(item == page.part and 1 or 0.45)
        end
    end
    -- The name of the item ends before the first of them.
    if state.namedFor ~= n then
        state.namedFor = n
        view.name:SetPoint("RIGHT", n > 1 and state.parts[4 - n + 1] or view.historyLink, "LEFT", -12, 0)
    end
end

function UI.refreshFarm()
    local page = V.page(UI.farmView or "all")
    state.page = page
    local map, boxed = page.map ~= nil, page.box ~= nil and page.map == nil
    state.map:SetShown(map)
    state.area:SetShown(not map)
    state.box:SetShown(boxed)
    state.insight.frame:SetShown(not map and not boxed)
    fillFoot(page)
    if map then
        state.map.fill(page)
    else
        state.fill(page, look)
        if boxed then
            state.box.fill(page.box)
        else
            fillChart(page)
        end
    end
    for i, b in ipairs(state.buttons) do
        local spec = page.buttons[i]
        b:SetShown(spec ~= nil)
        if spec then
            b:SetText(spec.label)
            b:SetEnabled(not spec.off)
        end
    end
    state.main:SetShown(page.main ~= nil)
    if page.main then
        state.main:SetText(page.main.label)
        state.main:SetEnabled(not page.main.off)
    end
    UI.barButtons(state.bar, state.buttons, { state.main })
    state.bar.say(C.words(page))
end
