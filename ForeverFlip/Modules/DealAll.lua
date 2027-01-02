-- What All shows: the deals and leads of every strategy with the bids and trips of their own pages,
-- each once, after the switches and limits of Settings, Buying. The four filters of that page (ready to
-- buy, limited data, Sale chance and cost) work on the page of every strategy too; the switches and the
-- order of the strategies are about All only. The page says what it has chosen through a `view`
-- (UI.common.allView): `page`, the page of Deals shown; `selected`, the deal chosen on it; `chosen`, the
-- same on All; `opened`, the deal a banner opened; `direction` and `offers`, the trip Between houses plans.
-- Simple mode's Buy list hands in its own (UI.common.simpleDeals), with `trips`: it has no rows of other
-- pages, so a lot found for a trip is listed itself.
local F = ForeverFlip
local U = F.Util
local A = { round = 0 }
F.DealAll = A

-- Counts the redraws: what is the same for every deal of one is worked out once in it.
function A.nextRound()
    A.round = A.round + 1
end

-- The switch of each strategy in All (Settings, Buying), by the name its rows carry.
local allSwitch = {}
for _, strategy in ipairs(F.Rules.STRATEGIES) do
    allSwitch[strategy[3]] = strategy[1]
end

-- Whether All shows a strategy at all.
function A.shows(route)
    return F.db.settings[allSwitch[route]] ~= false
end

function A.anyShown()
    for route in pairs(allSwitch) do
        if A.shows(route) then
            return true
        end
    end
    return false
end

function A.readyOnly()
    return F.db.settings.allReadyOnly == true
end

local function leastChance()
    return tonumber(F.db.settings.allMinSaleChance) or 0
end

-- The selected deal while its price is being checked, its quote waits for Confirm or its purchase
-- is on the way: a check clears the figures the filters read, and dropping the row would cancel it.
local function inUse(d, rules)
    local op = F.Trade.op
    return rules.chosen == d.key
        and not d.review
        and (op and op.key == d.key or F.Trade.quoteFor(d, op) or F.Deals.pending(d.key))
end

-- The limit is worked out once a redraw, not for every deal of it.
local costLimit = {}
local function costCap()
    local s, c = F.db.settings, costLimit
    local round, version = A.round, F.Engine.version
    if c.round ~= round or c.version ~= version or c.settings ~= s or c.value ~= s.allMaxGold then
        c.round, c.version, c.settings, c.value = round, version, s, s.allMaxGold
        c.cap = F.Market.goldLimit(s, "allMaxGold", F.Engine.wallet())
    end
    return c.cap
end

-- Hide resales with limited data: fewer than two pairs of scans compared at this price.
local function thinData(key, exit, now)
    if not F.db.settings.allHideWeak then
        return false
    end
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    local sale = h and F.Market.saleability(h, exit, now)
    return not sale or not sale.known or (sale.pairs or 0) < 2
end

-- What an auction house sale has to show for a row that is not a deal: the data behind it and its
-- Sale chance. Second value: the filter that hides it.
local function saleAllowed(key, exit, now, chanceOf)
    if thinData(key, exit, now) then
        return false, "weak"
    end
    local minimum = leastChance()
    if minimum <= 0 then
        return true
    end
    local saleChance = chanceOf(now)
    if U.finite(saleChance) and saleChance >= minimum then
        return true
    end
    return false, "saleChance"
end

-- The rows of the Bids page: `figures` by candidate, `hidden` counts what each filter leaves out and
-- `unready` has the bids that only wait for a check, for Check all. A check reads the bid, so that is
-- what "ready" means here. `selected`: the bid chosen there, which stays while its check is on the way.
-- The menu counts the bids on every redraw of a page of Deals, so the answers are kept as the rows of
-- All are: until the next change, for a second at most.
local bidsKept = {}
function A.bids(now, selected)
    local s, version, scope = F.db.settings, F.Engine.version, F.Engine.scope()
    local kept, at, source = bidsKept, math.floor(now), F.Bids.current()
    if
        kept.version == version
        and kept.scope == scope
        and kept.at == at
        and kept.selected == selected
        and kept.source == source
        and kept.count == #source
        and kept.settings == s
        and kept.round == A.round
    then
        return kept.list, kept.figures, kept.hidden, kept.unready
    end
    local list, figures, hidden, unready, listed = {}, {}, {}, {}, {}
    local cap = costCap()
    for _, c in ipairs(source) do
        -- One exact search returns the best current auction for this key. Several scanned lots may point
        -- to it, but it can only be won once.
        if not listed[c.key] then
            local row = F.Bids.figures(c)
            listed[c.key] = row.offer
            local shown, why = true, nil
            if cap and row.cost and row.cost > cap then
                shown, why = false, "cost"
            elseif row.route == "auction" then
                shown, why = saleAllowed(c.key, row.exit, now, function()
                    return (F.Bids.saleChance(c, now, row))
                end)
            end
            if shown and A.readyOnly() and not row.offer and not (selected == c.key and F.Deals.pending(c.key)) then
                shown, why = false, "ready"
                unready[#unready + 1] = c
            end
            if shown then
                list[#list + 1], figures[c] = c, row
            else
                hidden[why] = (hidden[why] or 0) + 1
            end
        end
    end
    bidsKept = {
        version = version,
        scope = scope,
        at = at,
        selected = selected,
        source = source,
        count = #source,
        settings = s,
        round = A.round,
        list = list,
        figures = figures,
        hidden = hidden,
        unready = unready,
    }
    return list, figures, hidden, unready
end

-- The bids, as rows that open their page (see INFO in UIDeals.lua).
local function bidInfo(out)
    local seen = {}
    for _, c in ipairs(F.Bids.current()) do
        -- One auction can be won once, though several scanned lots may point to it.
        if not seen[c.key] then
            seen[c.key] = true
            local row = F.Bids.figures(c)
            out[#out + 1] = {
                info = "bids",
                key = "info:bids:" .. c.key,
                itemKey = c.key,
                id = c.id,
                qty = row.qty,
                cost = row.cost,
                exit = row.exit,
                profit = row.profit,
                resale = row.route == "auction",
                route = row.route,
                saleChanceOf = function(now)
                    return F.Bids.saleChance(c, now, row)
                end,
                rateOf = row.route == "auction" and function(now, history)
                    return F.Deals.rateOf(c.key, history[c.key], row.exit, now, row.qty)
                end or nil,
                target = c.key,
            }
        end
    end
end

-- The house the goods of Between houses are carried to: Est./day and Sale chance are its own, as that page shows them.
local function tripHouse(view)
    local trip = F.Transfer.trip()
    return trip and trip.to or select(2, F.Transfer.houses(view.direction))
end

-- Whether a trip's goods are as likely to sell there as Minimum Sale chance asks.
local function tripSells(to, key, price, now, qty)
    local minimum = leastChance()
    if minimum <= 0 then
        return true
    end
    local _, saleChance = F.Deals.houseSales(to, key, price, now, qty)
    return U.finite(saleChance) and saleChance >= minimum
end

-- The lots of the trip Between houses offers or has under way, the ones its tab counts. A lot found
-- at the auction house for a trip under way has the figures of its listings.
local function transferInfo(out, view)
    local found = {}
    for _, d in ipairs(F.Deals.list) do
        for route in F.Deals.eachRoute(d) do
            if route.transfer then
                found[d.key] = route
                break
            end
        end
    end
    local to = tripHouse(view)
    local function add(key, e, name)
        local item, sell = U.parseKey(key), e.sell or e.exit
        local rate = e.perDay
        out[#out + 1] = {
            info = "transfer",
            key = "info:transfer:" .. key,
            itemKey = key,
            id = item and item.id,
            link = e.link,
            name = name,
            qty = e.qty,
            cost = e.cost,
            exit = sell,
            profit = e.profit,
            to = to,
            saleChanceOf = function(now)
                local _, saleChance, site = F.Deals.houseSales(to, key, sell, now, e.qty)
                return saleChance, site
            end,
            rateOf = function(now)
                local perDay, _, site = F.Deals.houseSales(to, key, sell, now, e.qty)
                perDay = perDay or rate
                return { known = perDay ~= nil, perDay = perDay, siteAt = site and now or nil }
            end,
            target = key,
        }
    end
    local lines, plan
    if view.offers then
        lines, plan = view.offers()
    end
    for _, line in ipairs(lines or {}) do
        if not line.bought or line.bought < line.qty then
            add(line.key, found[line.key] or line, line.name)
            found[line.key] = nil
        end
    end
    for key, route in pairs(found) do
        add(key, route)
    end
    -- What the filters kept out of the plan, by the filter (Transfer.plan).
    return plan and plan.hidden
end

-- The rows as their pages have them, before the filters of All.
local infoKept = {}
-- All keeps a function for each candidate's sale chance, even while the page is hidden.
function A.expireBids(scope)
    if bidsKept.scope == scope then
        bidsKept = {}
    end
    if infoKept.scope == scope then
        infoKept = {}
    end
end

local function infoSource(now, view)
    local version, scope = F.Engine.version, F.Engine.scope()
    local direction = view.direction
    local kept = infoKept
    if kept.version ~= version or kept.direction ~= direction or kept.scope ~= scope or kept.at ~= math.floor(now) then
        kept = { version = version, scope = scope, direction = direction }
        kept.at, kept.rows = math.floor(now), {}
        bidInfo(kept.rows)
        kept.left = transferInfo(kept.rows, view)
        infoKept = kept
    end
    return kept.rows, kept.left
end

-- The same filters as a deal's: the strategy's switch, the profile's limits, the cost, and for what
-- is sold at the auction house the data behind it and its Sale chance. None of them is ready to buy here.
-- Second value: the filter that hides the row (HIDDEN in UIDeals.lua), nil for a strategy switched off.
local asResale, asKind = { mode = "flip" }, {}
local function infoAllowed(row, now)
    asKind.key, asKind.id = row.itemKey, row.id
    if not A.shows(row.info) or not F.Deals.listsKind(asKind) then
        return false
    elseif A.readyOnly() then
        return false, "ready"
    end
    if row.info == "bids" then
        asResale.profit, asResale.cost = row.profit, row.cost
        if not F.Deals.profileAllows(asResale) then
            return false, "limits"
        end
    end
    local cap = costCap()
    if cap and row.cost and row.cost > cap then
        return false, "cost"
    end
    if row.info == "transfer" then
        local sells = tripSells(row.to, row.target, row.exit, now, row.qty)
        return sells, not sells and "saleChance" or nil
    elseif not row.resale then
        return true
    end
    return saleAllowed(row.itemKey, row.exit, now, row.saleChanceOf)
end

local function countHidden(hidden, why, n)
    if hidden and why then
        hidden[why] = (hidden[why] or 0) + (n or 1)
    end
end

-- The rows All adds to the deals, filtered; `out` gets them at its end and `hidden` the count of
-- what each filter leaves out. Second value: how many there were before the filters.
function A.info(view, now, out, hidden)
    out = out or {}
    now = now or F.Engine.clock()
    local rows, left = infoSource(now, view)
    local count = #rows
    for _, row in ipairs(rows) do
        local shown, why = infoAllowed(row, now)
        if shown then
            out[#out + 1] = row
        else
            countHidden(hidden, why)
        end
    end
    -- The goods the same filters keep out of the trip have no row to ask about.
    for why, n in pairs(left or {}) do
        count = count + n
        if A.shows("transfer") then
            countHidden(hidden, A.readyOnly() and "ready" or why, n)
        end
    end
    return out, count
end

-- The pages of one strategy the four filters work on. Between houses and Bids ask for them on their own
-- (Transfer.plan, A.bids); the shopping list, Crafting and Leveling have none.
local FILTERED = { flip = true, median = true, vendor = true, disenchant = true }

-- What the settings ask of every row of `page` (All when none is given), read once for a walk of the whole
-- list: with 4,500 deals reading them again for each one was the largest part of a redraw.
function A.rules(view, page)
    page = page or "all"
    local all = page == "all"
    local shows = {}
    if all then
        for route in pairs(allSwitch) do
            shows[route] = A.shows(route)
        end
    end
    local filtered = all or FILTERED[page] or false
    local cap, readyOnly = filtered and costCap() or nil, filtered and A.readyOnly()
    local limits, kinds = F.Deals.limitsNow(), F.Sniper.skipsKinds()
    local sale = filtered and (F.db.settings.allHideWeak or leastChance() > 0)
    local filters = (readyOnly or cap or sale) and true or false
    local here = not all and view.page == page
    return {
        view = view,
        page = page,
        -- The row in use on this page: see inUse.
        chosen = all and view.chosen or here and view.selected or nil,
        -- The player asked for this one by name, so its own page shows it whatever the filters say.
        opened = not all and view.opened or nil,
        shows = shows,
        limits = limits,
        kinds = kinds,
        readyOnly = readyOnly,
        cap = cap,
        sale = sale,
        filters = filters,
        -- Only the strategy switches decide, so a deal's own route is enough to tell.
        open = not (kinds or limits or filters),
    }
end

local function buyReady(d, rules)
    if F.Trade.buyShown(d) then
        return true
    end
    -- The chosen row stays while its check is fresh: gear is bought from the last search only, and the
    -- sniper's next one took the row away from the player. Pointing at Buy asks its price again.
    -- The lot Buy first is about to buy stays too: the run checks it before it takes a click.
    local run = F.Trade.run
    return inUse(d, rules)
        or rules.view.selected == d.key and F.Trade.canBuy(d)
        or run ~= nil and run.key == d.key and d.mode == run.route and not d.review
end

-- Whether a resale has the sales and the Sale chance the filters ask for, kept for each deal. Every redraw of any page
-- asks for every deal, for the count in the side menu. The answers run out after VERDICT_KEEP seconds (up
-- to half less, by the price), at a new scan, with the site's new prices and with another record of the
-- item. Asked again inside the redraw, 3,000 deals took 80 ms outside the game and more in it. So the
-- redraw keeps the old answer, and A.step asks again in the frames after it. A deal checked again,
-- stock bought or sold and the two settings do ask at once.
local VERDICT_KEEP = 10
local verdicts = setmetatable({}, { __mode = "k" })
local verdictRecord = setmetatable({}, { __mode = "kv" })
local basis = {}
local function verdictBasis()
    -- Read once a redraw: the same for every deal of it.
    local round, version = A.round, F.Engine.version
    local s, last = F.db.settings, F.Scan.last
    if basis.round ~= round or basis.version ~= version or basis.settings ~= s then
        local market = F.Data.market(F.db, F.Engine.scope())
        local char = F.Engine.char()
        basis.round, basis.version = round, version
        basis.settings, basis.history, basis.char = s, market.history, char
        basis.owner = tostring(F.Engine.scope()) .. "|" .. tostring(char)
        basis.prices = table.concat({
            tostring(market.siteAt),
            tostring(market.siteRevision),
            tostring(market.siteSalesRevision),
        }, "|")
    end
    basis.scan = last and last.at
    if basis.used ~= basis.owner or basis.minimum ~= s.allMinSaleChance or basis.weak ~= s.allHideWeak then
        basis.used, basis.minimum, basis.weak = basis.owner, s.allMinSaleChance, s.allHideWeak
        verdicts = setmetatable({}, { __mode = "k" })
        A.due = nil
    end
    return basis
end

local function askVerdict(d, now, score)
    local from = verdictBasis()
    local shown, why = true, nil
    if thinData(d.key, d.exit, now) then
        shown, why = false, "weak"
    else
        local minimum = leastChance()
        if minimum > 0 then
            local saleChance = (score or F.Deals.dealSaleChance)(d, now)
            if not (U.finite(saleChance) and saleChance >= minimum) then
                shown, why = false, "saleChance"
            end
        end
    end
    local p, stats = from.char.positions[d.key], from.char.stats[d.key]
    local v = verdicts[d] or {}
    v.at, v.till = now, now + VERDICT_KEEP * (1 - (U.finite(d.exit) and d.exit or 0) % 97 / 194)
    v.prices, v.scan, v.waits = from.prices, from.scan, nil
    v.hours, v.saleChance = F.Market.MAX_LISTING_HOURS, d.saleChance
    v.exit, v.qty, v.verified, v.checked = d.exit, d.qty, d.verified, d.checkedAt
    v.held, v.since, v.sold = p and p.qty, p and p.since, stats and stats.lastSale
    v.shown, v.why = shown, why
    verdicts[d], verdictRecord[d] = v, rawget(from.history, d.key)
    return shown, why
end

local function saleVerdict(d, now, score)
    local from = verdictBasis()
    local p, stats = from.char.positions[d.key], from.char.stats[d.key]
    local v = verdicts[d]
    if
        not v
        or v.hours ~= F.Market.MAX_LISTING_HOURS
        or v.saleChance ~= d.saleChance
        or d.forecast and d.forecast.at and v.scan ~= from.scan
        or v.exit ~= d.exit
        or v.qty ~= d.qty
        or v.verified ~= d.verified
        or v.checked ~= d.checkedAt
        or v.held ~= (p and p.qty)
        or v.since ~= (p and p.since)
        or v.sold ~= (stats and stats.lastSale)
    then
        return askVerdict(d, now, score)
    end
    if
        not v.waits
        and (
            now < v.at
            or now >= v.till
            or v.prices ~= from.prices
            or v.scan ~= from.scan
            or verdictRecord[d] ~= rawget(from.history, d.key)
        )
    then
        local job = A.due or { next = 1 }
        job[#job + 1], v.waits = d, true
        A.due = job
    end
    return v.shown, v.why
end

-- Asks again for the deals whose answer ran out, a slice a frame. The page is drawn again only when the
-- filters leave other deals than before.
function A.step()
    local job, now = A.due, F.Engine.clock()
    local done = F.Share.budget(1, 16, 4)
    verdictBasis()
    while A.due == job and job.next <= #job do
        local d = job[job.next]
        job.next = job.next + 1
        local v = verdicts[d]
        if v and v.waits then
            local shown, why = v.shown, v.why
            askVerdict(d, now)
            job.changed = job.changed or v.shown ~= shown or v.why ~= why
        end
        if done() then
            break
        end
    end
    if A.due == job and job.next > #job then
        A.due = nil
        if job.changed then
            F.Engine.changed()
        end
    end
end

-- Forgets the queue of A.step with the page it was for, so it does not hold the deals of a scan. A deal
-- still marked as waiting was never asked about again and kept its old answer until the next check.
function A.dropDue()
    local job = A.due
    A.due = nil
    for i = job and job.next or 1, job and #job or 0 do
        local v = verdicts[job[i]]
        if v then
            v.waits = nil
        end
    end
end

-- The filters that are about the lot itself, not about its check. A market reset is a resale too: it has a
-- Sale chance, and Minimum Sale chance is about every row that has to sell.
local function worthShowing(d, now, score, rules)
    local cap, cost = rules.cap, d.offer and d.offer.cost or d.cost
    if cap and cost and cost > cap then
        return false, "cost"
    end
    if d.mode ~= "flip" or not rules.sale then
        return true
    end
    return saleVerdict(d, now, score)
end

-- The four filters of Settings, Buying, the same on All and on the page of a strategy. Second value: the
-- one that hides the row (HIDDEN in UIDeals.lua). Third: the row is left only because it is in use.
local function passes(d, now, score, held, rules)
    if rules.readyOnly and not buyReady(d, rules) then
        return false, "ready"
    end
    local shown, why = worthShowing(d, now, score, rules)
    if not shown and held and inUse(d, rules) then
        return true, nil, true
    end
    return shown, why
end

-- Whether All shows this route, and else the filter that hides it.
local function matchesRoute(d, now, score, held, rules)
    if rules.shows[F.Deals.routeOf(d)] == false then
        return false
    elseif rules.limits and not F.Deals.profileAllows(d, rules.limits) then
        return false, "limits"
    end
    return passes(d, now, score, held, rules)
end

-- Whether the page of its strategy shows this route: the filters alone, since the page has the kinds and
-- the profile's limits from Deals.visible and Deals.appendReviews.
local function onPage(d, now, score, rules)
    if not rules.filters or rules.opened == d.key then
        return true
    end
    return passes(d, now, score, true, rules)
end

-- Whether any page of Deals shows a find of Quick scan with the filters of now, so the scan spends its checks
-- on those alone (Sniper.lua). "Ready to buy" is not asked, because the check is what makes a find ready, and
-- a strategy switched off in All still has its own page. `rules`: A.rules of All.
function A.onSomePage(d, now, rules)
    for route in F.Deals.eachRoute(d) do
        if
            route.transfer
            or F.Deals.listsKind(d, F.Deals.routeOf(route))
                and (not rules.limits or F.Deals.profileAllows(route, rules.limits))
                and worthShowing(route, now, nil, rules)
        then
            return true
        end
    end
    return false
end

-- The same for a resale that is no deal yet, by what one unit costs and the price it would sell at.
function A.resaleOnPage(key, exit, price, now, rules)
    if rules.cap and price > rules.cap then
        return false
    elseif not rules.sale then
        return true
    end
    return (saleAllowed(key, exit, now, function()
        return (F.Deals.saleChanceOf(key, exit, 1, now))
    end))
end

-- Whether the filters hide `d` on the page of a strategy the player looks at.
function A.hidesOnPage(view, d, now)
    local route = FILTERED[view.page] and F.Deals.route(d, view.page)
    return route and not onPage(route, now, nil, A.rules(view, view.page)) or false
end

-- For Buy first and Buy next on the page of a strategy: whether the filters leave a lot to them, nil when no
-- filter is on. Both check a lot before they buy it, so "ready" is not asked of it.
function A.buyFilter(page)
    local rules = FILTERED[page] and A.rules({}, page)
    if not rules or not (rules.cap or rules.sale) then
        return nil
    end
    local now = F.Engine.clock()
    return function(d)
        return (worthShowing(d, now, nil, rules))
    end
end

-- The deal All shows for `d`: its first route that passes every filter. A lot bought for a trip is
-- one row of Between houses, so it is nil here while that strategy is on (Simple mode lists it: see
-- `trips` above). Second value without a route: the filter that hides the lot. Third: it is such a trip.
-- `ignoreSelection`: as if the deal were not the chosen one.
-- A chosen deal keeps the route its quote is for, then the one that passes without being in use: the row
-- of a vendor offer turned into the resale hidden behind it, and Confirm cancelled the purchase.
function A.route(rules, d, now, score, ignoreSelection)
    if rules.open and not d.transfer and rules.shows[F.Deals.routeOf(d)] ~= false then
        return d
    elseif rules.kinds and not F.Deals.listsKind(d) then
        return nil, "kind"
    end
    local op = not ignoreSelection and rules.chosen == d.key and F.Trade.op or nil
    local quoted = op and op.key == d.key and op.route or nil
    local hiddenBy, passing, kept
    for route in F.Deals.eachRoute(d) do
        if route.transfer then
            local cap = rules.cap
            if
                rules.shows.transfer ~= false
                and not rules.readyOnly
                and not (cap and route.cost and route.cost > cap)
                and tripSells(tripHouse(rules.view), d.key, route.exit, now, route.qty)
            then
                if rules.view.trips then
                    return route
                end
                return nil, nil, true
            end
        else
            local shown, why, held = matchesRoute(route, now, score, not ignoreSelection, rules)
            if not shown then
                hiddenBy = hiddenBy or why
            elseif quoted and quoted == F.Deals.routeOf(route) or not quoted and not held then
                return route
            elseif held then
                kept = kept or route
            else
                passing = passing or route
            end
        end
    end
    local route = passing or kept
    return route, not route and hiddenBy or nil
end

-- A.route for a walk that asks about many deals (Deals.appendReviews), with the settings read once.
local function routeByRules(rules)
    return function(d, now)
        return A.route(rules, d, now)
    end
end

-- The same for the reviews each strategy's page counts, by the page; nil when no filter is on.
local function reviewsByRules(view)
    if not A.rules(view, "flip").filters then
        return nil
    end
    local rules = {}
    return function(d, page, now)
        rules[page] = rules[page] or A.rules(view, page)
        return (onPage(d, now, nil, rules[page]))
    end
end

-- How many reviews the page of a strategy lists.
function A.reviewCount(view, filter)
    return F.Deals.appendReviews(filter, nil, nil, nil, nil, reviewsByRules(view))
end

-- The rows of a strategy's page the filters leave, in place. `counts` gets what each filter hides, and the
-- rows that only wait for a check (unready): Check all on that page is how they become ready.
local function pageRows(list, score, rules, counts)
    if not rules.filters then
        return list
    end
    local now, kept, hidden, unready = F.Engine.clock(), 0, {}, {}
    local size = #list
    for i = 1, size do
        local d = list[i]
        local shown, why = onPage(d, now, score, rules)
        if not shown and why == "ready" and counts then
            local worth, other = worthShowing(d, now, score, rules)
            if worth then
                unready[#unready + 1] = d
            else
                why = other
            end
        end
        if shown then
            kept = kept + 1
            list[kept] = d
        else
            countHidden(hidden, why)
        end
    end
    for i = size, kept + 1, -1 do
        list[i] = nil
    end
    if counts then
        counts.hidden, counts.unready = hidden, unready
    end
    return list
end

-- The rows of a page of Deals. `counts` gets what each filter hides (hidden), and for All what stands
-- among the rows: reviews, checked, ready and the rows of other pages (info). `actionable`: deals only, as
-- Simple mode lists them. It has no strategy pages to check a hidden deal on, so `counts` also gets the
-- deals that only wait for a check (unready).
function A.list(view, filter, score, actionable, counts)
    local list = F.Deals.visible(filter)
    local offers = #list
    local rules = A.rules(view)
    if not actionable then
        F.Deals.appendReviews(filter, list, A.shows, counts, routeByRules(rules), reviewsByRules(view))
    end
    if filter ~= "all" then
        return pageRows(list, score, A.rules(view, filter), counts)
    end
    local now, kept, reviews, checked, ready = F.Engine.clock(), 0, 0, 0, 0
    local hidden = counts and {}
    countHidden(hidden, #F.Deals.list > offers and "kind", #F.Deals.list - offers)
    local unready, checkable
    if counts and actionable and rules.readyOnly then
        unready, checkable = {}, A.rules(view)
        checkable.readyOnly = nil
    end
    -- Items whose hidden deal gave its row to another strategy's review: they are on the list.
    local replaced = counts and counts.replaced
    for i, d in ipairs(list) do
        local route, why = A.route(rules, d, now, score)
        if not route then
            if unready then
                local waiting, other = A.route(checkable, d, now, score)
                why = other
                if waiting and not waiting.transfer then
                    unready[#unready + 1], why = waiting, "ready"
                end
            end
            if not (replaced and replaced[d.key]) then
                countHidden(hidden, why)
            end
        else
            kept = kept + 1
            list[kept] = route
            if i > offers then
                reviews = reviews + 1
                checked = checked + ((d.checkedAt or d.verified) and 1 or 0)
            elseif route.verified then
                checked = checked + 1
                ready = ready + (F.Deals.readyNow(route, now) and 1 or 0)
            end
        end
    end
    if counts then
        counts.reviews, counts.checked, counts.ready, counts.hidden = reviews, checked, ready, hidden
        counts.unready = unready
    end
    for i = #list, kept + 1, -1 do
        list[i] = nil
    end
    if not actionable then
        A.info(view, now, list, hidden)
    end
    if counts then
        counts.info = #list - kept
    end
    return list
end

-- One count for a page, the same rows its table lists. Returns the count, the review leads among it and,
-- for "all", the checked deals among it, those whose check is still fresh enough to buy on, and the rows
-- of other pages (bids and trips), checked there.
function A.count(view, filter, score, firstOnly, counts)
    local now, count, checked, ready = F.Engine.clock(), 0, 0, 0
    local rules = A.rules(view, filter)
    for _, d in ipairs(F.Deals.list) do
        local route
        if filter == "all" then
            route = A.route(rules, d, now, score)
        else
            route = F.Deals.route(d, filter)
            local listed = route and F.Deals.listsKind(d, filter) and F.Deals.profileAllows(route, rules.limits)
            route = listed and onPage(route, now, score, rules) and route or nil
        end
        if route then
            if firstOnly then
                return 1
            end
            count = count + 1
            if route.verified then
                checked = checked + 1
                ready = ready + (F.Deals.readyNow(route, now) and 1 or 0)
            end
        end
    end
    if firstOnly then
        return 0, 0
    end
    local reviews, info = 0, 0
    if filter == "all" then
        local leads = counts and counts.leads
        if not leads then
            leads = {}
            F.Deals.appendReviews("all", leads, A.shows, counts, routeByRules(rules), reviewsByRules(view))
        end
        for _, d in ipairs(leads) do
            if A.route(rules, d, now, score) then
                reviews = reviews + 1
                checked = checked + ((d.checkedAt or d.verified) and 1 or 0)
            end
        end
        info = #A.info(view, now)
        count = count + info
    else
        reviews = counts and counts[filter] or A.reviewCount(view, filter)
    end
    return count + reviews, reviews, checked, ready, info
end

-- Count the strategy badges in one pass. A lot can have several routes,
-- but each badge counts it once, using the same route as the table. With a `view` the filters count too.
local seenScratch = {}
function A.countRoutes(skip, view)
    -- seen is cleared and kept (see Deals.lua, placedScratch); totals goes back to the caller.
    local totals, seen = {}, seenScratch
    for k in pairs(seen) do
        seen[k] = nil
    end
    local D, now = F.Deals, F.Engine.clock()
    local limits, kinds = D.limitsNow(), F.Sniper.skipsKinds()
    local rules = {}
    local function counted(d, route, mode)
        if kinds and not D.listsKind(d, mode) or limits and not D.profileAllows(route, limits) then
            return false
        elseif not view then
            return true
        end
        rules[mode] = rules[mode] or A.rules(view, mode)
        return (onPage(route, now, nil, rules[mode]))
    end
    for i, d in ipairs(D.list) do
        for route in D.eachRoute(d) do
            local mode = D.routeOf(route)
            if mode and mode ~= skip and seen[mode] ~= i and (route == d or D.route(d, mode) == route) then
                seen[mode] = i
                if counted(d, route, mode) then
                    totals[mode] = (totals[mode] or 0) + 1
                end
            end
        end
    end
    return totals
end
