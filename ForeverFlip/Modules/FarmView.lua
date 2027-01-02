-- What the pages of Farm say: the rows, the sentence about the chosen one, its button, the facts beside the chart and
-- the side of the maps. The Modern pages, those of Classic 3.5 and the Simple window draw the same description, so
-- they cannot tell the player three different things.
--
-- V.page(view) returns a table: rows, on (the chosen row), count, cost, profit, say, hint, main and buttons
-- ({ label, act, arg, off }), facts ({ label, value, cls }), items (what the chart can show), and for the pages
-- without a chart box or map. What a button does is in UI/UIFarm.lua. A row with `pin` stays over the sorted ones.
local F = ForeverFlip
local U = F.Util
local Farm = F.Farm
local T = F.FarmTrip
local P = F.FarmPlan
local R = F.FarmRoute
local K = F.FarmStock
local C = F.Compat
local Share = F.FarmShare
local V = {}
F.FarmView = V

local floor, min, max = math.floor, math.min, math.max

local function L(text)
    return F.Locale.text(text)
end
local function phrase(text, ...)
    return string.format(L(text), ...)
end

-- The pages opened from another one by a button, with that page.
V.PARENT = { zones = "all", server = "all" }
V.TABS = { "all", "gather", "vendors", "map", "run", "runs" }
V.SPANS = { { 1, "Today" }, { 7, "7 days" }, { 30, "30 days" } }
V.TIMES = { { 20, "20 min" }, { 60, "1 hour" }, { 0, "Unlimited" } }
V.KINDS = { { "both", "All" }, { "ore", "Ore" }, { "herb", "Herbs" }, { "shop", "Merchants" } }

V.NONE = "—" -- no value; Classic writes "-" (ClassicFarm.lua)
V.chosen = {} -- the row the player pressed, by page
V.days = { runs = 7, loot = 1 }

-- An estimate to the copper promises more than it knows: two units are enough.
function V.round(copper)
    copper = copper or 0
    local size = math.abs(copper)
    local step = size >= 1000000 and 10000 or size >= 10000 and 100 or 1
    return floor(copper / step + 0.5) * step
end

local function money(copper)
    return U.money(V.round(copper))
end

-- Minutes and seconds: 7:05.
function V.clock(secs)
    secs = floor(max(0, secs or 0))
    if secs >= 3600 then
        return string.format("%d:%02d:%02d", floor(secs / 3600), floor(secs / 60) % 60, secs % 60)
    end
    return string.format("%d:%02d", floor(secs / 60), secs % 60)
end

local function ago(at)
    local days = U.localDay(F.Engine.clock()) - U.localDay(at)
    if days <= 0 then
        return L("today")
    elseif days == 1 then
        return L("yesterday")
    end
    return phrase("%d days ago", days)
end
V.ago = ago

-- The first figure and the player's own minutes in it.
local function careful(row)
    if not row or row.kind ~= "gather" or row.dim or not row.qty and (row.own or 0) == 0 then
        return nil
    end
    local out = {}
    local sample = row.entry and row.entry.sample
    if Farm.personal(row.what) then
        out[1] = phrase("You measured %s of the first 60 minutes here.", row.own)
    elseif sample then
        out[1] = phrase("~ uses reports from %s players. You have %s of 60 minutes here.", sample.n, row.own)
    elseif (row.own or 0) == 0 then
        out[1] = L("~ is a careful first figure. Your own runs replace it bit by bit, in full after an hour.")
    elseif row.own < 60 then
        out[1] = phrase("~ is still part first figure: %s of 60 minutes here are your own.", row.own)
    end
    local r = Farm.rateOf(row.map, row.what)
    if r and (r.stops or 0) > 0 then
        out[#out + 1] =
            phrase("You found something at %s of %s stops.", floor((r.found or 0) + 0.5), floor(r.stops + 0.5))
    end
    if row.crowd and (row.crowd.cut or 0) > 0 then
        out[#out + 1] = phrase("Others are after the same goods. The estimate is %s%% lower.", U.percent(row.crowd.cut))
    end
    -- Smelting often loses, so the answer is worth a line in both cases.
    if row.craft then
        local n = U.percent(row.craft.gain)
        out[#out + 1] = n > 0 and phrase("Crafting %s from it brings %s%% more than selling it.", row.craft.name, n)
            or phrase("Crafting %s from it brings %s%% less than selling it.", row.craft.name, -n)
    end
    return out[1] and table.concat(out, "\n") or nil
end

local function crowdSentence(crowd)
    if not crowd or not crowd.n then
        return L("Who else is there: no data.")
    elseif crowd.n == 0 then
        return L("No other players have reported farming this here.")
    elseif crowd.n == 1 then
        return L("1 other farms there now.")
    end
    return phrase("%s others farm there now.", crowd.n)
end

local function endless()
    return L("No limit: the figures are for an hour, you end the run yourself.")
end

local function house(zone)
    return T.nearestBox("house", zone and { map = zone, x = 0.5, y = 0.5 } or nil)
end

-- The chosen row and the one advised
local function pick(view, rows)
    local best, on = P.best(rows), nil
    for _, r in ipairs(rows) do
        if r.id == V.chosen[view] then
            on = r
        end
    end
    return on or best, best
end

V.STOCK_NOTE = {
    new = "Nobody has seen it there yet, so it is not in the sum.",
    no = "It was not on the shelf at the last visit.",
    told = "Only one player reported it. It counts once a second one has seen it, or you have.",
}

local function stateNote(offer)
    local info = offer.info
    if info and info.interval and (offer.state == "out" or info.back) then
        return phrase(
            "Sold out last time. In %s checks, you saw it back after a median of %s min.",
            info.samples,
            floor(info.interval / 60 + 0.5)
        )
    elseif info and info.estimated == false and (offer.state == "out" or info.back) then
        return L("Sold out at the last visit. Restock time unknown.")
    elseif offer.state == "out" and info and info.wait then
        local left = (info.since or info.at) + info.wait - F.Engine.clock()
        return phrase("Sold out at the last visit. Likely back in %s min.", max(1, floor(left / 60 + 0.5)))
    elseif offer.state == "new" and info and info.back then
        return L("It was sold out at the last visit and is likely back by now.")
    elseif offer.state == "new" and offer.seller.known then
        return L("Other players saw it there, but he has only a few at a time, so it is not in the sum.")
    elseif offer.state == "new" and offer.seller.from then
        return phrase(
            "Only %s names this merchant, and nobody has seen it there yet, so it is not in the sum.",
            offer.seller.from
        )
    end
    return V.STOCK_NOTE[offer.state] and L(V.STOCK_NOTE[offer.state])
end

local function stockNote(offer)
    local note = stateNote(offer)
    if offer.who.walks then
        local walks = L("This merchant walks a long way and may be elsewhere.")
        return note and walks .. " " .. note or walks
    end
    return note
end

-- What the bar says about a row and is not in its columns, and what its button does.
local function about(row, best)
    if not row then
        return "", nil, nil
    elseif row.kind == "vendor" then
        local visit, offer = P.visitOf(row.who.npc), row.offer
        local text
        if row.level then
            text = phrase("Your level is %s, the way there needs %s.", F.Compat.level() or "?", row.level)
        elseif row.poor then
            text = phrase("You have %s, that is not enough.", U.money(F.Engine.wallet()))
        elseif visit then
            local cost, gain = 0, 0
            for _, o in ipairs(visit.buy) do
                cost, gain = cost + o.price * o.qty, gain + o.gain * o.qty
            end
            text = (best and L("Best visit now:") .. " " or "")
                .. phrase(
                    "%s. Goods worth buying: %s, cost %s, profit %s.",
                    row.who.name,
                    #visit.buy,
                    money(cost),
                    money(gain)
                )
        end
        -- The card leads to him; a run under way takes him in and goes on after him.
        return text or "",
            stockNote(offer),
            {
                label = L(Farm.run() and "Add to run" or "Start run"),
                act = "visit",
                arg = row.who.npc,
                off = (row.poor or row.level) and true or nil,
            }
    elseif row.needs then
        return L("Your character cannot gather this yet.") .. " " .. phrase("It needs %s.", row.needs),
            L("Learn it first, then a run can start."),
            { label = L("Start run"), act = "start", off = true }
    end
    local text = best and L("Best to gather now.") .. " " or ""
    if row.level then
        text = phrase("Your level is %s, the way there needs %s.", F.Compat.level() or "?", row.level)
    elseif row.dim then
        text = L("The way there takes all of your time.")
    elseif Farm.personal(row.what) and not row.qty and (row.own or 0) == 0 then
        text = L("Start a run here to measure your yield. Farm keeps the zone only.")
    elseif not row.qty then
        text = text
            .. (
                (row.own or 0) > 0 and L("No yield recorded on your runs here.")
                or L("No figure before your first run there.")
            )
    elseif Farm.personal(row.what) then
        text = L("Your own runs set the estimate for this zone.")
    elseif P.time() == 0 then
        text = text .. endless()
    else
        text = text .. crowdSentence(row.crowd)
    end
    return text, careful(row), { label = L("Start run"), act = "start", arg = row, off = row.dim }
end

-- What the best trip has besides the farming.
local function tripSentence(trip)
    if P.time() == 0 then
        return endless()
    end
    local first = trip.before[1]
    if first then
        local certain, maybe = 0, 0
        for _, o in ipairs(first.buy) do
            local gain = o.gain * o.qty
            if o.state == "in" or o.state == "one" then
                certain = certain + gain
            else
                maybe = maybe + gain
            end
        end
        return certain > 0 and phrase("%s on the way has goods that bring %s more.", first.who.name, money(certain))
            or phrase("%s on the way may have goods that bring %s more.", first.who.name, money(maybe))
    end
    local after = trip.after[1]
    if after then
        return phrase(
            "Then post it in %s and buy %s goods there: profit %s in all.",
            trip.box.zone,
            #after.buy,
            money(trip.certain)
        )
    elseif trip.box then
        return phrase("Then post it in %s.", trip.box.zone)
    end
    return crowdSentence(trip.row.crowd)
end

-- The facts beside the chart
local function sellsIn(days)
    if not days then
        return V.NONE
    elseif days > 365 then
        return L(">1 year")
    elseif days < 1 / 24 then
        return L("<1 h")
    elseif days < 1 then
        return phrase("~%d h", floor(days * 24 + 0.5))
    end
    return phrase("~%.1f d", days)
end

local function swing(key)
    local h = key and F.Data.market(F.db, F.Engine.scope()).history[key]
    local stats = h and F.Market.priceStats(F.Market.dayPrices(h.days, F.Engine.clock(), 14, "m"))
    if stats and (stats.n or 0) >= 2 and (stats.median or 0) > 0 then
        return string.format("±%d%%", U.percent((stats.high - stats.low) / 2 / stats.median))
    end
    return V.NONE
end

local function seen(offer)
    local info = offer.info
    if info and info.others or not info and offer.seller.known then
        return L("by other players")
    end
    return info and info.at and ago(info.at) or L("never")
end

local function itemFacts(row, part)
    local q = part and part.q
    local own = { L("Others here"), row.crowd and row.crowd.t or L("no data"), row.crowd and row.crowd.cls or "none" }
    if row.kind == "vendor" then
        own = { L("Last seen"), seen(row.offer), row.status.cls }
    elseif Farm.personal(row.what) then
        own = { L("Minutes"), tostring(row.own or 0) }
    elseif row.kind ~= "gather" then
        own = { L("Have"), q and Farm.count(Farm.holding(q.id, q.key)) or V.NONE }
    end
    return {
        { L("Usual price"), q and q.usual and U.tableMoney(q.usual) or V.NONE },
        own,
        { L("Sells in"), sellsIn(q and q.perDay and q.perDay > 0 and (part.qty or 1) / q.perDay or nil) },
        { L("Price swing"), swing(q and q.key) },
    }
end

V.part = {} -- which material of a mixed row the chart shows, by page
local function chart(page, row)
    page.items = {}
    for i, part in ipairs(row and row.parts or {}) do
        if i <= 4 and part.key then
            page.items[i] = part
        end
    end
    page.part = page.items[V.part[page.view] or 1] or page.items[1]
    page.facts = row and row.facts or itemFacts(row or {}, page.part)
end

function V.choose(view, id)
    if V.chosen[view] ~= id then
        V.chosen[view], V.part[view] = id, nil
    end
end

-- Pages
local pages = {}

local function empty(page, text, step)
    page.empty = text
    page.step = step
end

local function waiting(page)
    page.rows = {}
    page.working = true
    page.count = V.NONE
    empty(page, L("Working out what pays now…"))
    page.say = ""
    chart(page, nil)
    return page
end

local function ways(rows)
    return phrase(P.time() == 0 and "Ways: %s, for an hour" or "Ways: %s", #rows)
end

function pages.all(page)
    local rows = P.allRows()
    page.gold, page.span = true, "time"
    page.buttons = {
        { label = L("Which server"), act = "server" },
        { label = L("Where to go"), act = "zones" },
    }
    if not rows then
        return waiting(page)
    end
    page.rows = rows
    page.count = phrase(
        P.time() == 0 and "Gather, an hour: %s + Vendors: %s" or "Gather: %s + Vendors: %s",
        #P.gatherRows(),
        #P.vendorRows()
    )
    local on, best = pick("all", rows)
    page.on = on
    chart(page, on)
    if not on then
        page.say = L("Nothing pays here right now. A full scan brings the prices.")
        empty(page, L("No prices of materials yet: a full scan or the site's prices bring them."), "scan")
        page.main = { label = L("Start run"), act = "start", off = true }
        return page
    end
    local trip = on == best and on.kind == "gather" and P.trip(on)
    if trip then
        page.say, page.main = L("Best now.") .. " " .. tripSentence(trip), { label = L("Go"), act = "trip", arg = on }
        page.hint = careful(on)
    else
        page.say, page.hint, page.main = about(on, on == best)
    end
    return page
end

-- Keep the examples out of prices and hourly rates. The player supplies both on a run.
local function localHint(row)
    local examples = Farm.examples(row.map)
    if not examples or row.dim then
        return nil
    end
    local function names(ids)
        local first = Farm.nameOf(ids[1])
        return ids[2] and first .. ", " .. Farm.nameOf(ids[2]) or first
    end
    if row.what == "skin" then
        local beast = examples.beast
        if beast then
            return phrase("For %s, look for %s near %s, %s.", Farm.nameOf(beast[1]), beast[2], beast[3], beast[4])
        elseif examples.skin then
            return phrase("Players skinned creatures here for %s.", names(examples.skin))
        elseif examples.lure then
            return phrase("To summon a beast in this zone, use %s at its bait spot.", names(examples.lure))
        end
    elseif row.what == "fish" then
        local shore = examples.shore
        if shore then
            return phrase("Players caught %s near %s, %s.", Farm.nameOf(shore[1]), shore[2], shore[3])
        elseif examples.water and examples.pools then
            return phrase(
                "Try open water for %s and pools for %s.",
                Farm.nameOf(examples.water[1]),
                Farm.nameOf(examples.pools[1])
            )
        elseif examples.pools then
            return phrase("Try fishing in pools for %s.", names(examples.pools))
        elseif examples.water then
            return phrase("Try open water for %s.", names(examples.water))
        elseif examples.fish then
            return phrase("You can fish here for %s.", names(examples.fish))
        end
    end
end

function pages.gather(page)
    local rows = P.gatherRows()
    page.span = "time"
    page.buttons = { { label = L("Map"), act = "loopmap" } }
    if not rows then
        return waiting(page)
    end
    page.rows, page.count = rows, ways(rows)
    local on, best = pick("gather", rows)
    page.on = on
    chart(page, on)
    if not on then
        page.say = L("No material known here yet. Gather something: the addon learns its place and its rate.")
        empty(page, page.say)
        page.main = { label = L("Start run"), act = "start", off = true }
        return page
    end
    page.say, page.hint, page.main = about(on, on == best)
    page.buttons[1].arg, page.buttons[1].off = on, on.dim and true or nil
    if Farm.personal(on.what) then
        local hint = localHint(on)
        if hint then
            page.hint = page.hint and hint .. "\n" .. page.hint or hint
        end
        page.buttons = {}
        return page
    end
    if
        F.AH.isRetail()
        and on.entry
        and not on.dim
        and (on.own or 0) == 0
        and not next(on.entry.rate)
        and (on.what == "ore" or on.what == "herb" or on.what == "both")
    then
        page.hint = L("A loop needs three separate stops. Gather here to record places and measure your yield.")
    end
    if F.AH.isRetail() then
        if on.qty and not on.dim and (on.own or 0) < 60 and not page.hint and not (on.entry and on.entry.sample) then
            page.hint =
                L("Farm starts with an equal share for each material on the route. Your runs refine the estimate.")
        end
    else
        page.hint = page.hint or L("Only the price and who else is there decide: these sell by the hundred a day.")
    end
    return page
end

function pages.vendors(page)
    local rows = P.vendorRows()
    page.gold = true
    page.buttons = {}
    if not rows then
        return waiting(page)
    end
    page.rows = rows
    local cost, profit, certain = P.sums(rows)
    page.count, page.cost, page.profit = phrase("%s of %s in stock", certain, #rows), cost, profit
    local on, best = pick("vendors", rows)
    -- The best visit, not the best single item: one way to a merchant pays for all of his goods.
    if not V.chosen.vendors or on == best then
        local first = P.allVisits()[1]
        for _, r in ipairs(first and #first.buy > 0 and rows or {}) do
            if r.offer == first.buy[1] and not r.dim then
                best = r
                on = V.chosen.vendors and on or r
            end
        end
    end
    page.on = on
    chart(page, on)
    if not on then
        page.say = L("No merchant sells anything that pays now.")
        empty(
            page,
            L("Goods show here once their prices are known: a full scan or the site's prices bring them."),
            "scan"
        )
        page.main = { label = L("Start run"), act = "visit", off = true }
        return page
    end
    page.say, page.hint, page.main = about(on, on == best)
    local listed = F.db.shopping and F.db.shopping[on.key] ~= nil
    page.buttons[1] = { label = L("Map"), act = "vendormap", arg = on.who.npc }
    page.buttons[2] = { label = L(listed and "On your list" or "Add to list"), act = "list", arg = on }
    page.hint = page.hint
        or F.AH.isRetail() and L("Most goods of Retail merchants are bound, so few can be sold on.")
        or L("The sum counts only what was seen in stock.")
    return page
end

-- Rows of loot
V.HOW = {
    m = "mined",
    h = "picked",
    s = "skinned",
    e = "from enemies",
    c = "from a chest",
    q = "from a quest",
    f = "fished",
    i = "opened",
    o = "found",
}

local function extend(row, more)
    for field, value in pairs(more or {}) do
        row[field] = value
    end
    return row
end

local function piece(key, qty, more)
    if key == "coin" then
        local row = { id = "coin", kind = "coin", name = L("Coins of enemies"), qty = nil, profit = qty, counts = true }
        row.icon, row.parts, row.status = 133784, {}, { t = "", cls = "" }
        return extend(row, more)
    end
    local q = Farm.quote(key)
    local worth, sells, counts = Farm.worth(key, qty)
    return extend({
        id = key,
        kind = "loot",
        item = q.id,
        key = key,
        name = Farm.nameOf(q.id),
        qty = qty,
        ask = q.ask or q.vendor > 0 and q.vendor or nil,
        profit = worth,
        day = q.perDay,
        chance = q.ask and Farm.chance(q, qty) or nil,
        sells = sells,
        counts = counts,
        status = { t = L("ready"), cls = "up" },
        parts = { { id = q.id, key = key, qty = qty, money = worth, q = q } },
    }, more)
end

local function byProfit(a, b)
    if (a.profit or 0) ~= (b.profit or 0) then
        return (a.profit or 0) > (b.profit or 0)
    end
    return a.id < b.id
end

local function sums(page, rows, word)
    page.rows = rows
    page.cost, page.profit = P.sums(rows)
    page.count = phrase(word, #rows)
end

-- Where a run was: the zone, or the first of the zones of a route.
local function placeOf(way, place)
    local maps = way and T.routeMaps(way) or {}
    if #maps > 1 then
        return phrase("%s and %s more", Farm.placeName(maps[1]), #maps - 1)
    end
    return Farm.placeName(maps[1] or place)
end

-- Something a merchant of the run is asked for.
local function wish(stop, i)
    local row = piece(F.AH.keyFor(stop.items[i]) or "c:" .. stop.items[i], stop.qty[i], {
        id = "b:" .. stop.npc .. ":" .. stop.items[i],
        sub = stop.name .. ", " .. Farm.placeName(stop.map),
        status = { t = L("to buy"), cls = "some" },
        counts = false,
    })
    local price = stop.price and stop.price[i]
    if price then
        row.cost, row.profit = price, row.profit and row.profit - price * stop.qty[i]
    end
    return row
end

-- A run that is not finished, as a row over what it brought.
local function liveRow(run, current)
    local worth, hour = Farm.worthNow(run)
    local minutes = floor(run.secs / 60)
    local parts, units, buys = {}, 0, 0
    for key, qty in pairs(run.loot) do
        if key ~= "coin" then
            local q = Farm.quote(key)
            units = units + qty
            parts[#parts + 1] = { id = q.id, key = key, qty = qty, money = (q.ask or q.vendor) * qty, q = q }
        end
    end
    table.sort(parts, function(a, b)
        if a.money ~= b.money then
            return a.money > b.money
        end
        return a.id < b.id
    end)
    for _, stop in ipairs(run.buy or {}) do
        buys = buys + (stop.gain or 0)
    end
    local first = run.buy and run.buy[1]
    local shop = run.what == "shop"
    local name = not shop and placeOf(run.way, run.map)
        or first and first.name
        or L("Auction house") .. ", " .. Farm.placeName(run.map)
    local crowd = not shop and P.crowd(run.map, run.what) or nil
    return {
        id = "a:" .. run.at,
        pin = true,
        kind = "run",
        run = run,
        icon = 132248,
        item = parts[1] and parts[1].id,
        name = name,
        sub = (run.way and L("Your route") or P.whatName(run.what)) .. " • " .. phrase("%s min", minutes),
        qty = units > 0 and units or nil,
        profit = shop and buys or worth,
        about = shop and "~" or nil,
        counts = not shop,
        status = current and not run.paused and { t = L("running"), cls = "up" } or { t = L("paused"), cls = "some" },
        parts = parts,
        facts = {
            { L("Minutes"), tostring(minutes) },
            { L("Expected"), run.plan and U.tableMoney(V.round(run.plan)) or V.NONE },
            { L("Profit an hour"), hour and hour > 0 and U.tableMoney(V.round(hour)) or V.NONE },
            { L("Others here"), crowd and crowd.t or V.NONE, crowd and crowd.cls },
        },
    }
end

local runRow

-- Delete for the chosen run, and Undo while there is one to bring back.
local function dropButtons(page, one)
    if one then
        page.buttons[#page.buttons + 1] = { label = L("Delete run"), act = "drop", arg = one }
    end
    if Farm.canUndrop() then
        page.buttons[#page.buttons + 1] = { label = L("Undo"), act = "undrop" }
    end
end

-- The id of the row a run has on the Run page and, finished, in My runs.
function V.rowID(one)
    for _, run in ipairs(Farm.runs()) do
        if run == one then
            return "a:" .. one.at
        end
    end
    return "r:" .. one.at
end

-- The runs that are not finished, or the one that ended last, and under them what the chosen one brought.
V.runAt = nil -- the row of the run whose loot shows
function V.newRun()
    V.runAt, V.chosen.run = nil, nil -- the run under way is the first one
end
function pages.run(page)
    local live = Farm.runs()
    local current = Farm.run()
    local rows, goods = {}, {}
    for i, run in ipairs(live) do
        rows[i] = liveRow(run, run == current)
    end
    local session = not current and (Farm.result or not live[1] and Farm.sessions(30)[1]) or nil
    if session then
        local row = runRow(session)
        row.pin = true
        table.insert(rows, 1, row)
    end
    page.buttons = {}
    local on = rows[1]
    for _, row in ipairs(rows) do
        if row.id == V.chosen.run then
            V.runAt = row.id
        end
    end
    for _, row in ipairs(rows) do
        on = row.id == V.runAt and row or on
    end
    if on and on.run then
        for _, stop in ipairs(T.errands(on.run)) do
            for i in ipairs(stop.items) do
                goods[#goods + 1] = wish(stop, i)
            end
        end
        for key, qty in pairs(on.run.loot) do
            goods[#goods + 1] = piece(key, qty)
        end
    elseif on then
        for _, e in ipairs(Farm.sessionLoot(on.session)) do
            local left = e.qty - e.sold
            goods[#goods + 1] = piece(e.key, e.qty, {
                status = left > 0 and { t = L("ready"), cls = "up" } or { t = L("sold"), cls = "up" },
                paid = e.sold,
            })
        end
    end
    table.sort(goods, byProfit)
    page.cost, page.profit = P.sums(goods)
    page.count = live[1] and phrase("Runs: %s, items: %s", #live, #goods) or phrase("Items: %s", #goods)
    page.on = on
    for _, row in ipairs(goods) do
        if row.id == V.chosen.run then
            page.on = row
        end
        rows[#rows + 1] = row
    end
    page.rows = rows
    chart(page, page.on)
    if not on then
        page.say = L("No run yet. Start one on Everything, Gather, Vendors or the Map.")
        empty(page, L("Your runs show here with what they bring, priced and ready for Sell."), "farm")
        page.main = { label = L("Start run"), act = "tab", arg = "gather" }
        dropButtons(page)
        return page
    end
    local run = on.run
    if run then
        page.buttons = {
            { label = L("Map"), act = "runmap", arg = run },
            run == current and not run.paused and { label = L("Pause"), act = "pause" }
                or { label = L("Finish"), act = "finish", arg = run },
        }
        dropButtons(page, run)
        page.main = run == current and not run.paused and { label = L("Finish"), act = "finish" }
            or { label = L("Resume"), act = "resume", arg = run }
        local first = run.buy and run.buy[1]
        if run ~= current then
            page.say = L("This run waits. Resume takes it up again and sets the other one aside.")
        elseif run.paused then
            page.say = phrase("Paused after %s min. Time and gold an hour do not count.", floor(run.secs / 60))
        elseif first then
            page.say = phrase("The arrow leads to %s, %s.", first.name, Farm.placeName(first.map))
        elseif run.what == "shop" then
            page.say = phrase("The arrow leads to the auction house in %s. The run ends there.", on.name)
        else
            page.say = phrase("A run is under way: %s min so far.", floor(run.secs / 60))
        end
        if first and run.what ~= "shop" then
            page.hint = L("The farming goes on after the merchant.")
        elseif first then
            page.hint = L("Start a run on Gather or the Map and both become one: the merchant first, then the farming.")
        end
        return page
    end
    if not goods[1] then
        page.say = phrase("Run finished in %s. Nothing was looted, so there is nothing to post.", V.clock(session.secs))
        page.main = { label = L("Start run"), act = "tab", arg = "gather" }
        dropButtons(page, session)
        return page
    end
    local box = house(type(session.place) == "number" and session.place or nil)
    page.say = box
            and phrase(
                "Run finished in %s. Post it in %s: until then it has earned nothing.",
                V.clock(session.secs),
                box.zone
            )
        or phrase(
            "Run finished in %s. Post it at the auction house: until then it has earned nothing.",
            V.clock(session.secs)
        )
    page.main = { label = L("Open Sell"), act = "sell" }
    if box and not F.AH.isOpen() then
        page.buttons[1] = { label = L("Lead me there"), act = "house", arg = box.map }
        for _, v in ipairs(P.allVisits()) do
            if v.who.map == box.map and #v.buy > 0 and v.gain > 0 then
                page.hint = phrase(
                    "%s stands in the same city: goods worth buying %s, cost %s, profit %s.",
                    v.who.name,
                    #v.buy,
                    money(v.cost),
                    money(v.gain)
                )
                break
            end
        end
    end
    dropButtons(page, session)
    page.hint = page.hint or V.learned(session)
    return page
end

-- What a run taught, in one sentence.
function V.learned(session)
    local t = session.taught
    if type(t) ~= "table" then
        return (session.farmed or 0) < 60 and session.what and L("Too short to change a figure.") or nil
    end
    local name = Farm.nameOf(t.id)
    if t.from == 0 then
        return phrase(
            "%s: %s an hour on this run. There was no figure before, so the table shows this one.",
            name,
            t.hour
        )
    elseif t.now < 60 then
        return phrase(
            "%s: %s an hour on this run. %s of 60 minutes are now your own, so the table goes from ~%s to ~%s.",
            name,
            t.hour,
            t.now,
            t.from,
            t.to
        )
    elseif t.own < 60 then
        return phrase(
            "%s: %s an hour on this run. You have farmed it for an hour, so the table shows your own %s.",
            name,
            t.hour,
            t.to
        )
    end
    return phrase("%s: %s an hour on this run, usually %s. The table now shows %s.", name, t.hour, t.from, t.to)
end

local function onSale(session)
    for _, e in ipairs(Farm.sessionLoot(session)) do
        if e.key ~= "coin" and e.sold < e.qty and F.Trade.onSale(e.key) > 0 then
            return true
        end
    end
end

function runRow(session)
    local earned, rest, units, sold = Farm.sessionMoney(session)
    local parts, chance, all = {}, nil, 0
    for _, e in ipairs(Farm.sessionLoot(session)) do
        if e.key ~= "coin" then
            local q = Farm.quote(e.key)
            parts[#parts + 1] = { id = e.id, key = e.key, qty = e.qty, money = e.worth, q = q }
            all = all + (q.ask or q.vendor) * e.qty
            local c = e.sold < e.qty and q.ask and Farm.chance(q, e.qty - e.sold) or nil
            chance = c and min(chance or 1, c) or chance
        end
    end
    local done = units > 0 and sold >= units
    local status = done and { t = L("sold"), cls = "up" }
        or onSale(session) and { t = L("on sale"), cls = "" }
        or { t = L("not posted"), cls = "some" }
    local minutes = max(1, floor(session.secs / 60 + 0.5))
    local profit = earned + rest
    local crowd = P.crowd(session.place, session.what)
    return {
        id = "r:" .. session.at,
        kind = "run",
        session = session,
        icon = 132248,
        item = parts[1] and parts[1].id,
        name = placeOf(session.way, session.place),
        sub = ago(session.at) .. " • " .. phrase("%s min", minutes),
        qty = units > 0 and units or nil,
        ask = all > 0 and all or nil,
        profit = profit,
        chance = not done and chance or nil,
        status = status,
        counts = done,
        parts = parts,
        facts = {
            { L("Minutes"), tostring(minutes) },
            { L("Expected"), session.plan and U.tableMoney(V.round(session.plan)) or V.NONE },
            { L("Profit an hour"), U.tableMoney(V.round(profit / max(60, session.farmed or session.secs) * 3600)) },
            { L("Others here"), crowd.t, crowd.cls },
        },
    }
end

function pages.runs(page)
    local rows = {}
    for i, session in ipairs(Farm.sessions(V.days.runs)) do
        rows[i] = runRow(session)
    end
    page.span, page.skip = "days", { cost = true, day = true }
    page.buttons = { { label = L("Loot"), act = "loot" } }
    local _, profit, certain = P.sums(rows)
    page.rows, page.profit, page.count = rows, profit, phrase("Runs: %s, sold: %s", #rows, certain)
    page.on = rows[1]
    for _, r in ipairs(rows) do
        if r.id == V.chosen.runs then
            page.on = r
        end
    end
    chart(page, page.on)
    dropButtons(page, page.on and page.on.session)
    if not page.on then
        page.say = L("No run in these days. Look at another span of days, or start one.")
        empty(page, L("Runs and visits to dungeons show here by themselves."), "farm")
        page.main = { label = L("Start run"), act = "tab", arg = "gather" }
        return page
    end
    local session = page.on.session
    if session.auto then
        page.say = L("You set no goal, the addon noticed it by itself.")
        page.hint = L("A dungeon counts like any other run.")
        page.main = { label = L("Go to Sell"), act = "sell" }
        return page
    end
    local learned = page.on == rows[1] and V.learned(session)
    page.say = learned
        or session.way and L("You rode a route of your own.")
        or session.plan and phrase(
            "Expected %s, sold for %s.",
            money(session.plan),
            money((Farm.sessionMoney(session)))
        )
        or L("This run had no expected sum.")
    page.main = { label = L("Run again"), act = "again", arg = session }
    local from, to = Share.usual(session.place)
    page.hint = from and phrase("Usually busy there from %s to %s.", V.hour(from), V.hour(to))
        or L("Bought units count as sold first. Sales by all your characters count, never for more than you looted.")
    return page
end

function V.hour(h)
    return string.format("%02d:00", h)
end

function pages.loot(page)
    local rows, alone = {}, 0
    for _, e in ipairs(Farm.loot(V.days.loot)) do
        local places, most, name = 0, 0, nil
        for place, n in pairs(e.places) do
            places = places + 1
            if n > most then
                most, name = n, Farm.placeName(place)
            end
        end
        local row = piece(e.key, e.qty, {
            sub = places > 1 and phrase("%s and %s more", name, places - 1) or name,
            status = { t = L(V.HOW[e.how] or "found"), cls = "" },
        })
        row.id = e.how .. row.id
        rows[#rows + 1] = row
        if e.how ~= "m" and e.how ~= "h" and row.counts then
            alone = alone + (row.profit or 0)
        end
    end
    table.sort(rows, byProfit)
    sums(page, rows, "Items: %s")
    page.cost = nil
    page.span, page.skip = "days", { cost = true }
    page.buttons = { { label = L("My runs"), act = "tab", arg = "runs" } }
    page.on = pick("loot", rows)
    chart(page, page.on)
    page.main = { label = L("Go to Sell"), act = "sell", off = not rows[1] or nil }
    page.hint = L("What you bought, traded, or took from the mail or the bank is not loot.")
    if rows[1] then
        page.say = alone > 0 and phrase("%s of it came from enemies, chests and quests.", money(alone))
            or L("Everything you loot is noted here without a button.")
    else
        page.say = L("Nothing looted in these days.")
        empty(page, L("Everything you loot is noted here without a button."))
    end
    return page
end

-- Where to go
local function whence(map, note)
    local place = map and Farm.placeName(map) or L("this zone")
    local others, who = map and Share.others(map), Share.who
    local last
    for _, s in ipairs(Farm.saved().sessions) do
        if s.place == map and (s.stops or 0) > 0 then
            last = s
            break
        end
    end
    local usual
    local r = last and Farm.rateOf(map, last.what)
    if r and (r.stops or 0) >= T.ENOUGH then
        usual = floor((r.found or 0) / r.stops * last.stops + 0.5)
    end
    local counted = who and who.map == map and who
    local crowd = map and P.crowd(map) or { cls = "none" }
    return {
        head = phrase("Where the word for %s comes from", place),
        lines = note and { note } or {},
        pairs = {
            {
                L("Forever Flip players who share that they farm here"),
                not Share.on() and L("sharing is off") or not others and L("no data") or others == 0 and L(
                    "no reports now"
                ) or phrase("%s now", others),
                Share.on() and crowd.cls or "none",
            },
            {
                L("Stops with something on your last run here"),
                not last and L("no run of yours here yet")
                    or usual and phrase("%s of %s, usually %s", last.found or 0, last.stops, usual)
                    or phrase("%s of %s, one run is no usual yet", last.found or 0, last.stops),
                last and "" or "none",
            },
            {
                L("Players of your side in the zone (/who)"),
                counted and counted.n and phrase("%s, counted just now", counted.n) or counted and L("asking…") or L(
                    "not counted yet"
                ),
                counted and counted.n and "some" or "none",
            },
        },
    }
end

function pages.zones(page)
    local rows = P.zoneRows()
    page.columns = F.AH.isRetail() and "places" or "zones"
    if not rows then
        return waiting(page)
    end
    page.rows, page.count = rows, phrase("Zones: %s", #rows)
    page.on = pick("zones", rows)
    local map = page.on and page.on.map
    local guess
    for _, r in ipairs(rows) do
        guess = guess or r.guess
    end
    page.box = whence(
        map,
        guess
            and not F.AH.isRetail()
            and L(
                "A ~ marks an estimate from flight records or distance. Your own time takes over after you fly that way."
            )
    )
    page.buttons = {
        { label = L("Count"), act = "who", arg = map, off = map == nil or nil },
        { label = L("Which server"), act = "server" },
    }
    if not Share.on() then
        page.buttons[3] = { label = L("Share and see"), act = "consent" }
    end
    page.main = { label = L("Back"), act = "tab", arg = "all" }
    page.say = L("Names are never shown. The game hides layers, so this is the whole zone, not only your layer.")
    if F.AH.isRetail() then
        page.say = P.time() == 0 and endless()
            or phrase("Profit for %s min includes travel and posting time.", P.time())
    end
    if not rows[1] then
        empty(page, L("No zone pays yet. A full scan or the site's prices bring what the materials cost."), "scan")
    end
    return page
end

-- Which server
function pages.server(page)
    page.columns = "servers"
    page.buttons = {}
    page.main = { label = L("Back"), act = "tab", arg = "zones" }
    if F.AH.isRetail() then
        page.rows = {}
        page.say = ""
        page.box = {
            head = L("On Retail it does not matter for ore, herbs and cloth"),
            lines = {
                L("Everything that stacks has one price in the whole region, so every server sells it alike."),
                L("Gear, recipes and pets still have a price on each server: compare those on Between houses."),
            },
            pairs = {},
        }
        empty(page, page.box.lines[1])
        return page
    end
    local rows = P.serverRows()
    if not rows then
        return waiting(page)
    end
    local houses, better, where = P.houses(), {}, nil
    page.rows, page.count = rows, phrase("Materials: %s, servers: %s", #rows, #houses + 1)
    page.on = pick("server", rows)
    for _, r in ipairs(rows) do
        if r.counts and #better < 6 and (not where or r.house == where) then
            where = r.house
            better[#better + 1] = r.name
        end
    end
    page.box = { head = "", lines = {}, pairs = {} }
    if where then
        page.box.head =
            phrase("On %s these pay at least %s%% more: %s.", where, U.percent(P.MOVE), table.concat(better, ", "))
        page.box.lines[1] = L("The other materials cost about the same, so they are no reason to move.")
    elseif #houses == 0 then
        page.box.head = L("You have prices of one server only")
        page.box.lines[1] =
            L("Log in with a character on another server and open its auction house, then its prices stand here too.")
    else
        page.box.head = L("Nothing pays clearly more on another server of yours")
    end
    page.say = phrase(
        "Sells at is for %s, where you are now. Only servers where you have a character.",
        V.houseName(F.Engine.scope())
    )
    if not rows[1] then
        empty(page, L("No prices of materials yet: a full scan or the site's prices bring them."), "scan")
    end
    return page
end

function V.houseName(scope)
    local realm, side = tostring(scope):match("^(.*)%-([^%-]+)$")
    return realm and realm .. ", " .. L(side) or tostring(scope)
end

-- The Map page
-- One zone or a whole continent with every place on it. V.at = { map, with, npc, row, run }: `with` is what another
-- page sent the player here for ("loop", "trip", "vendor" or "run") and stays until they go to another zone.
-- page.map = { map, places, closed (those the character cannot gather), stops, at, passed, pins, zones, route = true
-- for an open way with numbers, tap = "stop" or "route" for what a click on a place does, shops = the merchants }.
V.at = {}
V.kind = "both" -- what the page shows, one of V.KINDS
V.only = nil -- one material of the zone, chosen beside the map
V.stop = nil -- the stop chosen on the loop, "x:y"
V.ASKED = 0.2 -- seconds in which the page opens with what it was asked for

local function stopID(s)
    return floor(s.x) .. ":" .. floor(s.y)
end
V.stopID = stopID

-- From a button of another page.
function V.showMap(map, with, more)
    V.at = extend({ map = map, with = with, asked = F.Engine.uptime() }, more)
    V.stop, V.only = nil, nil
end

-- From the menu the page shows every place of the zone it was left at.
function V.opened(view)
    if view == "map" and F.Engine.uptime() - (V.at.asked or -V.ASKED) >= V.ASKED then
        V.at, V.stop = { map = V.at.map }, nil
    end
end

local function isZone(map)
    local _, kind = C.mapInfo(map)
    return map ~= nil and (kind or 3) > 2
end

local function knows(map)
    return Farm.zone(map) ~= nil
        or T.own(map)[1] ~= nil
        or next(F.FarmAddons.tally(map)) ~= nil
        or Share.places(map)[1] ~= nil
end

-- The map the page shows: at first the zone of the player, or its continent where nothing grows, as in a city.
function V.mapNow()
    if not V.at.map then
        local run, me = Farm.run(), T.me()
        local map = Farm.here.map or me and me.map or run and run.map
        if map and not knows(map) and not K.onMap(map)[1] then
            local _, _, parent = C.mapInfo(map)
            map = parent and parent > 0 and V.zones(parent)[1] and parent or map
        end
        V.at.map = map or C.topMap()
    end
    return V.at.map
end

-- As on the game's own map: a left click goes into the zone under the pointer, a right click goes back out.
function V.goTo(map)
    if map and map ~= V.mapNow() and C.mapArt(map) then
        V.at, V.stop, V.only = { map = map }, nil, nil
        return true
    end
end

function V.goIn(x, y)
    return V.goTo(C.mapAt(V.mapNow(), x, y))
end

function V.goOut()
    local _, _, parent = C.mapInfo(V.mapNow())
    return parent and parent > 0 and V.goTo(parent)
end

function V.onlyMine()
    return F.db.settings.farmCan ~= false
end

local function kindWanted(id)
    local group = Farm.group(id)
    return (group == "ore" or group == "herb") and (V.kind == "both" or V.kind == group)
end

local function able()
    local known = {}
    return function(id, need)
        local key = need and id .. ":" .. need or id
        if known[key] == nil then
            known[key] = P.can(id, need)
        end
        return known[key]
    end
end

local function stamp(map)
    return table.concat(
        { map, V.kind, tostring(V.only), tostring(V.onlyMine()), T.version, Share.version, P.skills },
        " "
    )
end

-- The places of a zone by the switch and the kind: { places, closed, hidden, list = { { id, n, can } } }. Worked out
-- again when one of them or the places change, not at every redraw.
local zoneData = {}
function V.places(map)
    local key = stamp(map)
    if zoneData.key == key then
        return zoneData
    end
    local can, count, mine, counted = able(), {}, {}, {}
    local data = { key = key, places = {}, closed = {}, hidden = 0, list = {} }
    for _, p in ipairs(T.places(map, kindWanted)) do
        local open, chosen = false, V.only == nil
        for _, item in ipairs(p.items) do
            if kindWanted(item.id) then
                local yes = can(item.id, item.need)
                open = open or yes and (not V.only or V.only == item.id)
                mine[item.id] = mine[item.id] or yes
                chosen = chosen or item.id == V.only
                -- A small and a rich vein at the same spot are one place for thorium.
                if (yes or not V.onlyMine()) and counted[item.id] ~= p then
                    counted[item.id] = p
                    count[item.id] = (count[item.id] or 0) + 1
                end
            end
        end
        if chosen then
            local list = open and data.places or data.closed
            list[#list + 1] = p
        end
    end
    for id, n in pairs(count) do
        data.list[#data.list + 1] = { id = id, n = n, can = mine[id] }
    end
    table.sort(data.list, function(a, b)
        if a.can ~= b.can then
            return a.can
        elseif a.n ~= b.n then
            return a.n > b.n
        end
        return a.id < b.id
    end)
    if V.onlyMine() then
        data.hidden, data.closed = #data.closed, {}
    end
    zoneData = data
    return data
end

-- The zones of a continent or of the world with how many places each has: { map, name, n, all, x, y (0-1) }.
-- With Merchants chosen it counts those, and the zone has shops = true.
local worldData = {}
function V.zones(map)
    local key, shops = stamp(map) .. " " .. K.version, V.kind == "shop"
    if worldData.key == key then
        return worldData.list
    end
    local can, list = able(), {}
    local function mine(id, need)
        return kindWanted(id) and can(id, need)
    end
    local function sum(kid, depth)
        if shops then
            local n = #K.onMap(kid.id)
            return n, n, n > 0
        end
        local all = T.tally(kid.id, kindWanted)
        local n, found = T.tally(kid.id, mine), knows(kid.id)
        if kid.kind and kid.kind <= 2 and depth < 3 then
            for _, k in ipairs(C.mapKids(kid.id)) do
                local more, whole, known = sum(k, depth + 1)
                n, all, found = n + more, all + whole, found or known
            end
        end
        return n, all, found
    end
    for _, kid in ipairs(C.mapKids(map)) do
        local n, all, found = sum(kid, 1)
        local left, right, high, low = C.mapRect(kid.id, map)
        if found and left then
            list[#list + 1] = {
                map = kid.id,
                name = kid.name,
                n = n,
                all = all,
                shown = V.onlyMine() and n or all,
                shops = shops or nil,
                x = (left + right) / 2,
                y = (high + low) / 2,
            }
        end
    end
    table.sort(list, function(a, b)
        if a.shown ~= b.shown then
            return a.shown > b.shown
        end
        return U.nameBefore(a.name, b.name)
    end)
    worldData = { key = key, list = list }
    return list
end

-- What the goods of a visit cost and bring: with what is surely there, or all of it when nobody knows.
local function visitSums(visit)
    local cost, gain = 0, 0
    for _, o in ipairs(visit.offers) do
        cost, gain = cost + o.price * o.qty, gain + o.gain * o.qty
    end
    return cost, visit.gain > 0 and money(visit.gain) or phrase("%s if in stock", money(gain))
end

-- A merchant on a map: { npc, name, x, y (0-1), walks, stand = all that is known of his goods, or nil before the first
-- answer, visit = the same when something can be bought there }.
local function shopFor(who, stand)
    return {
        npc = who.npc,
        name = who.name,
        x = who.x,
        y = who.y,
        walks = who.walks,
        stand = stand,
        visit = stand and stand.offers[1] and stand or nil,
    }
end

function V.shopOf(npc)
    local who = K.person(npc)
    return who and shopFor(who, P.standOf(npc))
end

-- The merchants of a zone: first those worth the way (`paying` of them), then those who bring less (`little`), then
-- the rest.
local shopData = {}
function V.shops(map)
    local people = K.onMap(map)
    local stands = P.stands(people)
    if shopData.stands == stands and shopData.people == people then
        return shopData
    end
    local data, rank = { stands = stands, people = people, list = {}, paying = 0, little = 0 }, {}
    for i, who in ipairs(people) do
        local shop = shopFor(who, stands and stands[who.npc])
        data.list[i] = shop
        rank[shop] = shop.visit and (shop.visit.worth and 1 or 2) or 3
        data.paying = data.paying + (rank[shop] == 1 and 1 or 0)
        data.little = data.little + (rank[shop] == 2 and 1 or 0)
    end
    table.sort(data.list, function(a, b)
        if rank[a] ~= rank[b] then
            return rank[a] < rank[b]
        elseif rank[a] == 3 then
            return a.npc < b.npc
        end
        return P.byGain(a.visit, b.visit)
    end)
    shopData = data
    return data
end

local KEPT = { out = "sold out", held = "you already hold a day of its sales", gold = "too dear" }

-- What the mark of a merchant says: { head, lines = { { left, right } }, hint }. It is what his window would list, as far
-- as his goods are known.
function V.shopCard(shop)
    local lines, visit, stand = {}, shop.visit, shop.stand
    if visit then
        for i, o in ipairs(visit.offers) do
            if i <= 5 then
                lines[i] = {
                    Farm.nameOf(o.item),
                    o.shop and L("on your shopping list") or phrase("+%s each", money(o.gain)),
                }
            end
        end
        if #visit.offers > 5 then
            lines[6] = { phrase("and %s more", #visit.offers - 5) }
        end
    elseif stand then
        local read = K.opened(shop.npc)
        lines[1] = { L(read and "Nothing here pays now." or "Nothing known here pays now.") }
        if not read then
            lines[2] = { L("Open the window once, and the map knows all goods here.") }
        end
    else
        lines[1] = { L("Working out what pays now…") }
    end
    for i, o in ipairs(stand and stand.left or {}) do
        if i <= 3 then
            lines[#lines + 1] = { Farm.nameOf(o.item), L(KEPT[o.why]) }
        end
    end
    if visit then
        local cost, gain = visitSums(visit)
        lines[#lines + 1] = { L("Cost"), money(cost) }
        lines[#lines + 1] = { L("Profit"), gain }
        if not visit.worth then
            lines[#lines + 1] = { L("It is little, so Build route leaves this merchant out.") }
        end
    end
    if shop.walks then
        lines[#lines + 1] = { L("This merchant walks a long way and may be elsewhere.") }
    end
    return { head = shop.name, lines = lines, hint = visit and L("Click to see the goods and start a run.") or nil }
end

-- Build route: a way through everything the page shows of the zone. The loop or the plan may still be worked out, so
-- V.building keeps what was asked for until both are there.
V.building = nil -- { map, kind, only }

local function withShops()
    return V.kind == "shop" or V.kind == "both" and not V.only
end

local function stillAsked()
    local b = V.building
    return b ~= nil and not V.at.with and b.map == V.mapNow() and b.kind == V.kind and b.only == V.only
end

function V.build()
    V.building = { map = V.mapNow(), kind = V.kind, only = V.only }
    V.goOn()
end

function V.goOn()
    if not stillAsked() then
        V.building = nil
        return
    end
    local map, npcs = V.building.map, {}
    if withShops() then
        if not P.answer() then
            return
        end
        local visits = {}
        for _, shop in ipairs(V.shops(map).list) do
            visits[#visits + 1] = shop.visit
        end
        for i, visit in ipairs(P.round(visits)) do
            npcs[i] = visit.who.npc
        end
    end
    local what = V.kind ~= "shop" and V.what() or nil
    local stops, wait = T.through(map, what, npcs)
    if wait then
        return
    end
    V.building = nil
    if stops and stops[1] then
        T.keepRoute(stops)
    else
        local known = what and T.known(map, what) or 0
        F.Engine.notify(phrase("You have %s of the %s stops needed for a loop here.", known, R.LEAST))
    end
end

-- What a run over the whole zone would gather: the chosen material, or the kinds the character can gather there.
function V.what()
    if V.only or V.kind == "ore" or V.kind == "herb" then
        return V.only or V.kind
    end
    local has = {}
    for _, e in ipairs(V.places(V.mapNow()).list) do
        if e.can then
            has[Farm.group(e.id)] = true
        end
    end
    return has.ore and not has.herb and "ore" or has.herb and not has.ore and "herb" or "both"
end

local function gatherRow(map, what)
    for _, r in ipairs(P.gatherRows() or {}) do
        if r.map == map and r.what == what then
            return r
        end
    end
end

-- The seconds of one lap of a route, or without the way back to its start; nil while it crosses the sea.
local function lapOf(route, once)
    local flat = route[1] and T.project(route, nil, route[1].map) or {}
    for _, s in ipairs(flat) do
        if not s then
            return nil
        end
    end
    return (R.length(flat) - (once and flat[2] and R.dist(flat[#flat], flat[1]) or 0)) / T.speed()
end

local function lapWords(secs)
    return phrase("%s min a lap", max(1, floor(secs / 60 + 0.5)))
end

local function othersSide(side, map)
    local crowd = P.crowd(map)
    side[#side + 1] = { "h", L("Others here") }
    side[#side + 1] = { crowd.cls, crowd.t }
end

local function back()
    return { label = L("All places"), act = "places" }
end

local function drawLoop(page, what, minutes)
    local map = page.map
    T.shown = { map = map.map, what = what }
    local stops, secs, places, wait = T.fit(map.map, what, minutes and minutes > 0 and minutes * 60 or nil)
    map.what, map.tap = what, "stop"
    map.stops, map.lap, map.sum, map.wait = stops or {}, secs or 0, places or 0, wait
    for i, s in ipairs(map.stops) do
        if stopID(s) == V.stop then
            map.at = i
        end
    end
    local zone = Farm.zone(map.map)
    local cloth = zone and zone.cloth and zone.cloth[what]
    map.known = not wait and not map.stops[1] and T.known(map.map, what) or 0
    if Farm.personal(what) then
        page.say = L("Farm measures your yield in this zone without marking individual stops.")
    elseif wait then
        page.say = L("Working out the way from the places found so far…")
    elseif map.known > 0 then
        page.say = phrase("You have %s of the %s stops needed for a loop here.", map.known, R.LEAST)
    elseif not map.stops[1] and type(what) == "number" then
        page.say = phrase("No places of %s known here yet. Every one you find is kept.", P.whatName(what))
    elseif not map.stops[1] then
        page.say = L("No places known here yet. Every vein and plant you find is kept, and the loop comes by itself.")
    else
        page.say = phrase("%s stops, %s min a lap at your speed.", #map.stops, max(1, floor(secs / 60 + 0.5)))
        if cloth and cloth.kills then
            page.hint = phrase(
                "Players killed %s enemies of levels %s–%s solo. The estimated chance of cloth is %s%%.",
                cloth.kills,
                cloth.low,
                cloth.top,
                cloth.chance
            )
        elseif cloth then
            page.hint = phrase("Look for enemies at levels %s–%s along the loop.", cloth.low, cloth.top)
        else
            page.hint = L(
                "A vein comes back somewhere else in the zone, so the loop passes as many places as your time allows."
            )
        end
    end
end

-- All places first; then what can be done with the chosen stop, or with the loop as a whole.
local function loopButtons(page)
    local map = page.map
    local stop = map.at and map.stops[map.at]
    local out = T.leftCount(map.map)
    page.buttons = { back() }
    if stop then
        local wide, high = T.sheet(map.map)
        page.buttons[2] = {
            label = L("Set waypoint"),
            act = "waypoint",
            arg = { map = map.map, x = stop.x / wide, y = stop.y / high, name = phrase("stop %s of the loop", map.at) },
        }
        page.buttons[3] = { label = L("Leave out"), act = "leaveOut", arg = { map = map.map, stop = stop } }
        return
    end
    page.buttons[2] = { label = L("Change route"), act = "copyloop", arg = map, off = not map.stops[1] or nil }
    if out > 0 then
        page.buttons[3] = { label = phrase("Bring back %s", out), act = "bringBack", arg = map.map }
    end
end

-- What another page sent the player here for. Each returns true when it filled the page.
local sent = {}

function sent.loop(page)
    local map = page.map.map
    local what = V.at.row and V.at.row.what or V.at.what or V.what()
    local row = gatherRow(map, what) or V.at.row
    drawLoop(page, what, P.time())
    page.on = row
    local side = { { "h", P.whatName(what) } }
    local function add(kind, text)
        side[#side + 1] = { kind, text }
    end
    if page.map.sum > 0 then
        add("b", phrase("Places: %s", Farm.count(page.map.sum)))
        add("", L("where it can appear"))
        add("b", phrase("On the loop: %s", #page.map.stops))
        add("", lapWords(page.map.lap))
    elseif page.map.known > 0 then
        add("", phrase("%s of %s stops", page.map.known, R.LEAST))
    elseif not page.map.wait then
        add("", L("no places known yet"))
    end
    add("gap")
    othersSide(side, map)
    if not F.AH.isRetail() then
        add("gap")
        add("", L("Straight lines: it does not know cliffs or caves."))
    end
    page.side = side
    loopButtons(page)
    page.main = row and { label = L("Start run"), act = "start", arg = row, off = row.dim }
        or { label = L("Start run"), act = "begin", arg = { map = map, what = what } }
    return true
end

function sent.trip(page)
    local trip = P.trip(V.at.row)
    if not trip then
        return
    end
    page.trip, page.on = trip, trip.row
    drawLoop(page, trip.row.what, trip.farm)
    local pins = page.map.pins
    local side, n = { { "h", L("One trip") } }, 0
    local function step(title, note)
        n = n + 1
        side[#side + 1] = { "b", n .. ". " .. title }
        side[#side + 1] = { "", note }
    end
    local function shop(v)
        local gain, cost = 0, 0
        for _, o in ipairs(v.buy) do
            gain, cost = gain + o.gain * o.qty, cost + o.price * o.qty
        end
        local text = v.gain > 0 and phrase("%s for %s", money(gain), money(cost))
            or phrase("%s if in stock", money(gain))
        local minutes = v.extra and v.extra >= 60 and phrase("%s min", floor(v.extra / 60 + 0.5)) .. ", " or ""
        step(phrase("Ask %s", v.who.name), minutes .. text)
    end
    for i, v in ipairs(trip.before) do
        shop(v)
        if v.who.map == trip.row.map then
            pins[#pins + 1] =
                { n = tostring(i), x = v.who.x, y = v.who.y, name = v.who.name, text = Farm.nameOf(v.buy[1].item) }
        end
    end
    if trip.way >= 60 then
        step(phrase("To %s", page.title), (trip.guess and "~" or "") .. phrase("%s min", floor(trip.way / 60 + 0.5)))
    end
    local farmed = trip.about .. money(trip.farmed)
    step(
        trip.row.name,
        P.time() == 0 and phrase("%s an hour", farmed) or phrase("%s min", floor(trip.farm + 0.5)) .. ", " .. farmed
    )
    if trip.box then
        step(
            phrase("Post in %s", trip.box.zone),
            (trip.box.guess and "~" or "") .. phrase("%s min", max(1, floor(trip.box.secs / 60 + 0.5)))
        )
        for _, v in ipairs(trip.after) do
            shop(v)
        end
    end
    side[#side + 1] = { "gap" }
    side[#side + 1] = { "h", L("Profit") }
    local certain = trip.about .. money(trip.certain)
    side[#side + 1] = { "up", P.time() == 0 and phrase("%s an hour", certain) or certain }
    othersSide(side, trip.row.map)
    page.side = side
    loopButtons(page)
    page.main = { label = L("Start run"), act = "start", arg = trip.row, off = trip.row.dim }
    return true
end

function sent.vendor(page)
    local on = P.visitOf(V.at.npc)
    if not on then
        return
    end
    page.visit = on
    local pins = page.map.pins
    local function pin(v)
        pins[#pins + 1] = {
            n = tostring(#pins + 1),
            x = v.who.x,
            y = v.who.y,
            name = v.who.name .. "  " .. floor(v.who.x * 100 + 0.5) .. ", " .. floor(v.who.y * 100 + 0.5),
            text = #v.offers == 1 and Farm.nameOf(v.offers[1].item) or phrase("%s goods", #v.offers),
        }
    end
    pin(on)
    for _, shop in ipairs(V.shops(on.who.map).list) do
        if shop.visit and shop.visit.worth and shop.npc ~= on.who.npc and #pins < 4 then
            pin(shop.visit)
        end
    end
    local first, cost, gain = on.offers[1], visitSums(on)
    for _, o in ipairs(on.offers) do
        if o.state == "in" then
            first = o
        end
    end
    local word = P.stockWord(first.state, first.seller and first.seller.known)
    page.side = {
        { "h", L("Merchant") },
        { "b", on.who.name },
        { "h", L("Status") },
        { word.cls, word.t },
        { "h", L("Last seen") },
        { "b", seen(first) },
        { "gap" },
        { "h", L("Cost") },
        { "b", money(cost) },
        { "h", L("Profit") },
        { on.gain > 0 and "up" or "some", gain },
        { "gap" },
    }
    for i, o in ipairs(on.offers) do
        if i <= 6 then
            page.side[#page.side + 1] = { "", Farm.nameOf(o.item) }
        end
    end
    page.buttons = { { label = L("Back to list"), act = "tab", arg = "vendors" }, back() }
    page.main = {
        label = L(Farm.run() and "Add to run" or "Start run"),
        act = "visit",
        arg = on.who.npc,
        off = not on.buy[1] or nil,
    }
    page.say = L(
        "Merchants of the other side are not shown. When several sell the same, the trip takes the one on the shortest way."
    )
    return true
end

-- The way of a run that is not finished; the one under way knows which stops are behind.
function sent.run(page)
    local run, current = V.at.run, Farm.run()
    local live
    for _, one in ipairs(Farm.runs()) do
        live = live or one == run
    end
    if not live then
        return
    end
    local map, trail = page.map, run == current and T.trail or nil
    local stops = trail and trail.stops or run.way and T.readRoute(run.way) or {}
    map.what, map.route = run.what, run.way ~= nil
    map.stops = (run.way or run.map == map.map) and T.project(stops, run.map, map.map) or {}
    map.at, map.passed = trail and not T.detour() and trail.at or nil, trail and trail.passed
    for i, stop in ipairs(run.buy or {}) do
        if stop.map == map.map then
            map.pins[#map.pins + 1] = {
                n = tostring(i),
                x = stop.x,
                y = stop.y,
                name = stop.name,
                text = #stop.items == 1 and Farm.nameOf(stop.items[1]) or phrase("%s goods", #stop.items),
            }
        end
    end
    local house = run.house
    if house and house.map == map.map and not map.pins[1] then
        map.pins[1] = { n = "", x = house.x, y = house.y, name = house.name, text = Farm.placeName(house.map) }
    end
    local worth, hour = Farm.worthNow(run)
    page.side = {
        { "h", run.way and L("Your route") or P.whatName(run.what) },
        { run.paused and "some" or "up", L(run.paused and "paused" or "running") },
        { "gap" },
        { "h", L("Time") },
        { "b", V.clock(run.secs) },
        { "h", L("Worth so far") },
        { "b", money(worth) },
    }
    if hour then
        page.side[#page.side + 1] = { "", phrase("%s an hour", money(hour)) }
    end
    if stops[1] then
        page.side[#page.side + 1] = { "h", L("Stops") }
        page.side[#page.side + 1] = { "b", trail and trail.at .. " / " .. #stops or tostring(#stops) }
    end
    page.buttons = {
        { label = L("Back to run"), act = "tab", arg = "run" },
        back(),
        run == current and not run.paused and { label = L("Pause"), act = "pause" } or nil,
    }
    page.main = run == current and not run.paused and { label = L("Finish"), act = "finish" }
        or { label = L("Resume"), act = "resume", arg = run }
    page.say = L("White is the next stop, a hole marks one you have passed.")
    return true
end

-- The player's own route beside the map.
local function routeSide(side, route, lap, errands)
    side[#side + 1] = { "gap" }
    side[#side + 1] = { "h", L("Your route") }
    side[#side + 1] = { "b", phrase("Stops: %s", #route) }
    if lap and #route > 1 then
        side[#side + 1] = { "", errands and phrase("%s min", max(1, floor(lap / 60 + 0.5))) or lapWords(lap) }
    end
    local seenMap, shops = {}, 0
    for _, s in ipairs(route) do
        shops = shops + (s.npc and 1 or 0)
    end
    if shops > 0 and not errands then
        side[#side + 1] = { "", phrase("Merchants on it: %s", shops), mark = "shop" }
    end
    for _, s in ipairs(route) do
        if not seenMap[s.map] then
            seenMap[s.map] = true
            side[#side + 1] = { "", Farm.placeName(s.map), act = "zone", arg = s.map }
        end
    end
end

-- The merchants beside the map: a line that shows them alone, or then who has goods that pay.
local function shopSide(side, shops)
    if V.kind == "both" and shops.list[1] then
        side[#side + 1] = { "", phrase("Merchants: %s", #shops.list), act = "shops", mark = "shop" }
    end
    if V.kind ~= "shop" then
        return
    end
    side[#side + 1] = { "h", L("Merchants") }
    for i, shop in ipairs(shops.list) do
        if i <= min(9, shops.paying) then
            local _, gain = visitSums(shop.visit)
            side[#side + 1] = { "", shop.name .. ": " .. gain, act = "vendormap", arg = shop.npc, mark = "shop" }
        end
    end
    local idle = #shops.list - shops.paying - shops.little
    if not shops.list[1] then
        side[#side + 1] = { "", L("none known yet") }
    end
    if shops.paying > 9 then
        side[#side + 1] = { "", phrase("and %s more", shops.paying - 9) }
    end
    if shops.little > 0 then
        side[#side + 1] = { "", phrase("bring less than %s: %s", money(K.least()), shops.little), mark = "little" }
    end
    if idle > 0 then
        side[#side + 1] = { "", phrase("nothing that pays now: %s", idle), mark = "idle" }
    end
end

-- Every place, and the route the player makes of them.
local function everyPlace(page, zone, data)
    local map, route = page.map, T.route()
    local side, shops = {}, { list = {}, paying = 0, little = 0 }
    map.stops, map.route = T.project(route, nil, map.map), true
    map.tap = zone and "route" or nil
    if zone and (V.kind == "both" or V.kind == "shop") then
        shops = V.shops(map.map)
        map.shops = shops.list
    end
    if zone and V.kind == "shop" then
        shopSide(side, shops)
    elseif zone then
        side[1] = { "h", L("In this zone") }
        for i, e in ipairs(data.list) do
            if i <= 9 then
                side[#side + 1] = {
                    e.id == V.only and "b" or "",
                    Farm.nameOf(e.id) .. ": " .. e.n,
                    act = "material",
                    arg = e.id,
                    mark = Farm.group(e.id),
                    dim = not e.can,
                }
            end
        end
        if not data.list[1] then
            side[#side + 1] = { "", L("no places known yet") }
            local possible = {}
            for id in pairs(data.hidden == 0 and Farm.grows(map.map) or {}) do
                if kindWanted(id) and (not V.onlyMine() or P.can(id)) then
                    possible[#possible + 1] = id
                end
            end
            table.sort(possible)
            for i = 1, min(#possible, 9) do
                side[#side + 1] = { "", Farm.nameOf(possible[i]) }
            end
        end
        shopSide(side, shops)
    else
        side[1] = { "h", L(V.kind == "shop" and "Merchants" or "Places") }
        for i, e in ipairs(map.zones) do
            if i <= 9 then
                side[#side + 1] = { "", e.name .. ": " .. Farm.count(e.shown), act = "zone", arg = e.map }
            end
        end
    end
    local errands = route[1] ~= nil and T.routeWhat(route) == "shop"
    local lap = lapOf(route, errands)
    if route[1] then
        routeSide(side, route, lap, errands)
    elseif zone then
        side[#side + 1] = { "gap" }
        othersSide(side, map.map)
    end
    page.side = side
    page.buttons = {}
    if zone then
        local grows = data.places[1] or data.closed[1]
        local pays = withShops() and shops.paying > 0
        page.buttons[1] = { label = L("Build route"), act = "build", off = not (grows or pays) or nil }
        page.buttons[2] = { label = L("Show loop"), act = "loop", off = not grows or nil }
    end
    if T.canUndo() then
        page.buttons[#page.buttons + 1] = { label = L("Undo"), act = "undo" }
    end
    if route[1] then
        page.buttons[#page.buttons + 1] = { label = L("Clear route"), act = "clear" }
    end
    page.main = { label = L("Start run"), act = "route", off = #route < (errands and 1 or 2) or nil }
    page.hint =
        L("Left click goes into a zone, right click goes back out. The wheel zooms, and you can drag the enlarged map.")
    if
        map.map == 2482
        and not F.AH.isRetail()
        and (V.kind == "herb" or V.kind == "both")
        and (not V.only or V.only == 248823)
        and not route[1]
        and P.can(248823)
        and T.tally(map.map, function(id)
            return id == 248823
        end) == 0
    then
        page.hint = phrase(
            "Look for %s around X 40–50, Y 70–80 or X 20–30, Y 50–60. Exact spots are unknown.",
            Farm.nameOf(248823)
        )
    end
    if stillAsked() then
        page.say = L("Working out the way from the places found so far…")
    elseif errands and not route[2] then
        page.say = phrase("Start run leads you to %s.", route[1].name)
    elseif errands and lap then
        page.say = phrase(
            "Your route: %s merchants, %s min. After the last one the arrow leads to the auction house.",
            #route,
            max(1, floor(lap / 60 + 0.5))
        )
    elseif route[2] then
        page.say = lap and phrase("Your route: %s stops, %s.", #route, lapWords(lap))
            or phrase("Your route: %s stops. It crosses the sea, so its time is not known.", #route)
    elseif route[1] then
        page.say = L("One stop so far. A run needs two.")
    elseif map.map and not zone then
        page.say = V.kind == "shop" and L("Click a zone to see its merchants.") or L("Click a zone to see its places.")
    elseif V.kind == "shop" or shops.list[1] and data.hidden == 0 and not data.places[1] and not data.closed[1] then
        page.say = shops.paying > 0
                and L(
                    "Build route takes the large golden bags and buys each good at one of them. Or click one to see what pays there."
                )
            or shops.little > 0 and L("These merchants bring little now. Click a small golden bag to see what.")
            or shops.list[1] and L("None of these merchants has known goods that pay now.")
            or L("No merchants known here yet. Everyone whose window you open is kept.")
    elseif data.hidden > 0 and not data.places[1] then
        page.say = L('Everything here needs a skill you do not have. Turn off "Only what I can gather" to see it.')
    elseif not data.places[1] and not data.closed[1] then
        page.say = L("No places known here yet. Every vein and plant you find is kept, and the loop comes by itself.")
    else
        page.say =
            L("Build route leads through everything shown here. Or click the places you want, in the order you want.")
    end
end

function pages.map(page)
    local map = V.mapNow()
    local zone = isZone(map)
    page.can, page.span, page.title = true, "kind", map and Farm.placeName(map) or ""
    page.map = { map = map, stops = {}, pins = {}, places = {}, closed = {}, zones = {} }
    local data = { places = {}, closed = {}, list = {}, hidden = 0 }
    local shown, hidden = 0, 0
    if zone and map then
        data = V.places(map)
        page.map.places, page.map.closed = data.places, data.closed
        shown, hidden = #data.places + #data.closed, data.hidden
    elseif map then
        page.map.zones = V.zones(map)
        for _, e in ipairs(page.map.zones) do
            shown, hidden = shown + e.shown, hidden + e.all - e.shown
        end
    end
    if V.kind == "shop" then
        shown = zone and map and #V.shops(map).list or shown
    end
    page.count = phrase(V.kind == "shop" and "Merchants: %s" or "Places: %s", Farm.count(shown))
        .. (hidden > 0 and ", " .. phrase("hidden: %s", Farm.count(hidden)) or "")
    if not (V.at.with and sent[V.at.with](page)) then
        everyPlace(page, zone, data)
    end
    return page
end

function V.page(view)
    local make = pages[view] or pages.all
    local page = { view = pages[view] and view or "all", buttons = {}, rows = {}, hint = nil, say = "" }
    return F.Data.reading(make, page)
end

-- What a dot of a map says. It never promises a vein, because an addon cannot see one.
-- spot = { x, y (yards), items = { { id } } }.
function V.dot(map, spot, state)
    local lines, herb, dated = {}, false, false
    local finds, own, interval = T.finds(map, spot.x, spot.y, R.DOT, spot.items)
    for i, item in ipairs(spot.items or {}) do
        if i <= 5 then
            local q = Farm.quoteID(item.id)
            local group = Farm.group(item.id)
            local need = item.need or F.Static.places and F.Static.places.skill[Farm.plain(item.id)]
            herb = group == "herb"
            local skill = need and phrase(herb and "Herbalism %s" or "Mining %s", P.skillText(item.id, need))
            local source = ""
            if item.seen ~= nil and not own[item.id] then
                dated = true
                if F.AH.isRetail() then
                    source = " • " .. L("Reported in Retail")
                elseif item.nearby then
                    source = " • " .. L("Spotted nearby in WoW Forever. No gather recorded.")
                else
                    source = " • " .. L(item.seen and "Seen nearby in WoW Forever" or "Classic records only")
                end
            end
            lines[#lines + 1] = {
                Farm.nameOf(item.id) .. (skill and " • " .. skill or "") .. source,
                q.ask and U.tableMoney(q.ask) or "",
            }
        end
    end
    if (spot.places or 1) > 1 then
        lines[#lines + 1] = { L("Places close together"), tostring(spot.places) }
    end
    if spot.from then
        lines[#lines + 1] = { L("Known from"), spot.from }
    end
    if dated then
        lines[#lines + 1] = { L("List date"), F.Static.places.date }
    end
    if spot.n == 1 then
        lines[#lines + 1] = { L("1 report, not on the loop yet"), "" }
    else
        lines[#lines + 1] = { L("Your finds here"), finds > 0 and tostring(finds) or L("none yet") }
    end
    if interval then
        lines[#lines + 1] = { L("Median time between your finds"), phrase("%s min", floor(interval / 60 + 0.5)) }
    end
    if state == "next" then
        lines[#lines + 1] = { L("Next stop"), "" }
    elseif state == "done" then
        lines[#lines + 1] = { L("Passed on this lap"), "" }
    end
    return { head = L(herb and "Herbs can grow here" or "Ore can appear here"), lines = lines }
end

-- What the tooltip of a vein or plant adds: its price, the player's own rate in this zone and the gold of an hour.
function V.vein(material)
    local map = Farm.here.map
    if not map or not material then
        return nil
    end
    local q = Farm.quoteID(material)
    local lines = { { Farm.nameOf(material), q.ask and U.tableMoney(q.ask) or L("no price yet") } }
    local plain = Farm.plain(material)
    local what = F.AH.isRetail() and Farm.group(plain) or plain
    local rate, own = Farm.rate(map, what, P.can)
    if not rate[plain] and not F.AH.isRetail() then
        what = Farm.group(plain)
        rate, own = Farm.rate(map, what, P.can)
    end
    local factor = P.forecast({ map = map, what = what }, 1)
    local amount, sum = 0, 0
    for id, hour in pairs(rate) do
        if Farm.plain(id) == plain then
            local each = Farm.quoteID(id)
            amount = amount + hour * factor
            sum = sum + hour * factor * (each.net or each.vendor)
        end
    end
    if amount > 0 then
        local mark = (own < 60 or factor < 1) and "~" or ""
        lines[2] = {
            L(own > 0 and "Your rate here" or "First figure"),
            phrase("%s an hour", mark .. Farm.count(amount)),
        }
        lines[3] = { "", phrase("%s an hour", mark .. money(sum)) }
    end
    return lines
end
