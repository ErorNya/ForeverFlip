-- Found deals and their exact verification. A deal from the full scan is only a lead: before it
-- can be bought, an exact search reads the item's current listings and the deal is evaluated
-- again with them. Searches run one at a time; explicit batches may use the faster server gate.
local F = ForeverFlip
local U = F.Util
local D = {}
F.Deals = D

D.list = {} -- deals of the current scope, best first
local indexedList, indexedSize, positions, indexedScope, managedList

-- Only positions are cached. Route selection always reads the live row, so
-- changing a filter, the wallet or a subroute never resurrects an old offer.
local function indexDeals()
    local list = D.list
    indexedList, indexedSize, indexedScope, positions = list, #list, D.scope, {}
    for i = #list, 1, -1 do
        positions[list[i].key] = i
    end
end

local function indexedDeal(key)
    local list = D.list
    if indexedList ~= list or indexedSize ~= #list or indexedScope ~= D.scope then
        indexDeals()
    end
    local i = positions[key]
    if i and list[i] and list[i].key == key then
        return list[i], i
    elseif not i and list == managedList then
        return
    end
    -- Older callers can supply a list and swap a row in place. A miss in
    -- an unowned list must remain observable even if its length is unchanged.
    indexDeals()
    i = positions[key]
    return list[i], i
end
D.byName = {} -- item IDs whose plain search got no answer: searched by name instead
-- Seconds a verification stays valid for buying. A lot's buyout never changes: one bought by someone
-- meanwhile only makes the purchase fail, for nothing. 2 minutes was shorter than checking a page of
-- gear deals (a browse by name, then each version), so the first ones went back to "check again".
D.FRESH = 300
-- Seconds a selected, checked deal holds background searches back, counted from its selection or
-- its check, whichever is later: long enough to press Buy, short enough that Check all never looks
-- stuck behind a deal the player only looked at (120 seconds did, in game; 15 seconds still
-- stopped Check all at every click on a row). Pointing at Buy holds it as long as it stays there.
D.SELECTED_HOLD = 3
-- New searches in a rolling minute at most; the server's throttle is the real pace.
D.PER_MINUTE = 200
-- Minimum gap for player requests, Check all and fast checks.
D.GAP = 0.2
-- Use the fast gap for the best candidates when the rolling minute has room.
-- Count all search starts, including clicks and batches, across browse rounds.
D.SNIPE_BURST = 20
D.SNIPE_GAP = 0.4
-- Total time spent waiting for sent replies across browse/versions/pages. Per-message
-- timeouts alone allow dozens of slow versions to monopolize the whole manual queue.
D.MAX_SEARCH_TIME = 30
-- Seconds without an answer before a search counts as unanswered: answers come within a second or
-- two, and WoW Forever never answers a search of an item nobody else sells. Check all's searches
-- give up sooner (they are sent once more at the end of the batch).
D.ANSWER_WAIT = 10
D.FAST_WAIT = 5
-- Check all on a deal page first asks for the lowest price of every item in one query (as the
-- sniper does, up to D.PRE_IDS items): an item nobody sells any more, or whose lowest price is at
-- or above what the deal sells for, is settled from that answer. Each of those waited for an
-- exact search the server never answers (WoW Forever), 35 deals took minutes. D.PRE_WAIT: seconds
-- the answer is waited for; without it every item gets its exact search as before.
D.PRE_IDS = 100
D.PRE_WAIT = 4
D.PRE_PAGES = 5
D.BULK_MIN = 40
-- How many offers left by that query get their exact listings: Fast check the leading few, Check all
-- as many as stay checked for D.FRESH seconds at the server's pace, with time left to buy.
D.BULK_LIVE = 10
D.BULK_ALL = 100
D.BULK_RECOVERY = 40
-- Checking the bags (Check all on My items): a full scan up to this old stands for the searches of
-- the items it did not see, and one item's search gets at most D.BAG_SEARCH_TIME seconds of waiting
-- (a gear item with many remembered versions nobody sells waited 5 s for each, up to 30 s).
D.BAG_SCAN_AGE = 2 * 3600
D.BAG_SEARCH_TIME = 12
-- A Check all that made no progress for D.STALL_GIVEUP seconds while nothing the player does holds
-- it (a full scan, a purchase, a post, another page) gives up its oldest item as "no answer" and
-- goes on: "Checking Bags: 14/15" stood for good in game. The trace says what held the item.
D.STALL_GIVEUP = 45
-- Trace (Log.trace): a Check all batch with no item finished for this many seconds is written down
-- with what every search and gate is doing, again each time as long as it stays stuck; a search
-- that took longer than D.SLOW_SEARCH seconds is kept among the slowest (Log.slow).
D.STALL_TRACE = 10
D.SLOW_SEARCH = 5
-- A deal check of gear reads only the item-key versions whose lowest price (any ending, a bid or
-- the player's own lot included) is at most D.VERSION_REACH times what the deal sells for: lots of
-- the others cannot change the deal, as a page past that price already ends a version's reading.
-- Every version waited ~0.65 s for the throttle: a gear row of 30 versions took 20 s of Check all.
-- A remembered list of D.VERSION_QUERY versions or more is priced first, all in one query, gear
-- or not. A remembered version sold out since gets no answer at all on WoW Forever: the last
-- vendor deals of Check all waited 13 s each on such a second version (10 items, 137 s), where the
-- price query costs one throttle wait (~0.7 s) and drops it.
D.VERSION_REACH = 1.2
D.VERSION_QUERY = 2
D.VERSION_WAIT = 3

local function clock()
    return F.Engine.clock()
end

local function settings()
    return F.db.settings
end

-- The money one deal may use (settings.spendShare, Market.goldLimit), never more than there is; the
-- crafting plan uses the same.
function D.budget()
    local wallet = F.Engine.wallet()
    local limit = F.Market.goldLimit(settings(), "spendShare", wallet, 0.8)
    return limit and math.min(limit, wallet) or wallet
end

-- The money one item may hold in all, stock and new resale (settings.itemShare); math.huge without
-- a limit.
function D.itemBudget()
    return F.Market.goldLimit(settings(), "itemShare", F.Engine.wallet(), 0.3) or math.huge
end

-- What one auction house visit may spend on deals (settings.spendLimit), nil without a limit. A
-- share is taken of the gold the visit began with: of the gold left, it would shrink with each buy.
function D.visitLimit()
    return F.Market.goldLimit(settings(), "spendLimit", D.goldBase("visit"))
end

-- The copper a share of a gold limit is taken of (Rules.FIELDS[key].gold): what is carried now, what
-- the visit began with, or what there was before today's resets.
function D.goldBase(kind)
    local wallet = F.Engine.wallet()
    if kind == "visit" then
        return F.Engine.visitGold or wallet + (F.Engine.spent or 0)
    elseif kind == "day" then
        return wallet + D.medianSpent()
    end
    return wallet
end

-- What may be spent now: the money in the bags, and no more than what is left of this visit's limit.
function D.spendable()
    local wallet, limit = F.Engine.wallet(), D.visitLimit()
    return limit and math.min(wallet, limit - (F.Engine.spent or 0)) or wallet
end

-- What purchases without an answer cost (Trade.keepUnknown). They may have gone through, so the limits count
-- them until the player or their mail settles them.
local function unanswered(counts)
    local cost = 0
    for _, u in ipairs(F.Engine.char().unknown or {}) do
        if counts(u) then
            cost = cost + (u.cost or 0)
        end
    end
    return cost
end

-- One item may hold at most this share of the money (in stock plus the new purchase).
function D.itemRoom(key)
    local p = F.Engine.char().positions[key]
    local waiting = unanswered(function(u)
        return u.key == key
    end)
    return math.max(0, D.itemBudget() - (p and p.cost or 0) - waiting), p and p.qty or 0
end

-- How far the scan estimate of sales is trusted for an item, from own results: stock bought a
-- day ago and not sold since halves it, three days quarter it (setting lowerUnsold).
function D.trust(key, now)
    if not F.Market.check(settings(), "lowerUnsold") then
        return 1
    end
    local c = F.Engine.char()
    local named = c.stats[key] and c.stats[key].name or c.positions[key] and c.positions[key].name
    local rate = named and F.Trade.rate(named)
    local factor = rate and math.max(0.25, math.min(1, rate / 0.5)) or 1
    return factor * D.ownTrust(c, key, now)
end

function D.ownTrust(c, key, now)
    local p = c.positions[key]
    if not p or not p.since or p.qty <= 0 then
        return 1
    end
    local s = c.stats[key]
    if s and s.lastSale and s.lastSale >= p.since then
        return 1
    end
    local held = (now or clock()) - p.since
    if held > 3 * 86400 then
        return 0.25
    elseif held > 86400 then
        return 0.5
    end
    return 1
end

-- Price a resale may count on: the usual asking price, capped by what buyers really paid (setting
-- capPaid). Second value true for an item watched for an hour or more without one confirmed sale:
-- its asking prices are not a price anyone pays, so with skipNeverSold it has none.
local function resaleCap(market, history, cap, s)
    if cap and U.finite(market) then
        return F.Market.check(s, "capPaid") and math.min(market, cap) or market
    end
    if not cap and F.Market.watched(history) then
        return not F.Market.check(s, "skipNeverSold") and market or nil, true
    end
    return market or cap
end

-- The day is the player's calendar day, as in Analytics: counted from UTC midnight, the limit came
-- back at 03:00 in Kyiv and a purchase at 02:30 counted toward the day before.
function D.medianSpent(now)
    now = now or clock()
    local from, to
    if F.Analytics and F.Analytics.dayStart then
        from, to = F.Analytics.dayStart(now)
    else
        from = math.floor(now / 86400) * 86400
        to = from + 86400
    end
    local spent, char = 0, F.Engine.char()
    for _, list in ipairs({ char.journal, F.Data.earlierToday(char, from, to) }) do
        for _, e in ipairs(list) do
            if e.kind == "buy" and e.strategy == "median" and (e.at or 0) >= from and (e.at or 0) < to then
                spent = spent + (e.amount or 0)
            end
        end
    end
    return spent
        + unanswered(function(u)
            return u.strategy == "median" and (u.at or 0) >= from and (u.at or 0) < to
        end)
end

-- Copper the resale below the median may still spend: the day's limit less today's
-- purchases, its share of the money on hand and, with `key`, the item's limit less the stock of it.
-- Never more than the ordinary budget (D.budget). A day's limit set as a share is taken of the gold
-- before today's resets (what is left plus what they cost), so it does not shrink as they are bought.
function D.medianRoom(key, now, slice)
    local s = settings()
    local wallet = F.Engine.wallet()
    -- One synchronous scan slice shares a journal total. Between frames purchases may settle.
    -- A live trade never supplies a slice and always reads the current journal.
    local spent = slice and slice.spent
    if not spent then
        spent = D.medianSpent(now)
        if slice then
            slice.spent = spent
        end
    end
    local limit = F.Market.goldLimit
    local day, each = limit(s, "medianDayGold", wallet + spent), limit(s, "medianShare", wallet)
    local room = math.min(D.budget(), day and day - spent or math.huge, each or math.huge)
    if key then
        local p = F.Engine.char().positions[key]
        local item = limit(s, "medianItemGold", wallet)
        room = math.min(room, item and item - (p and p.cost or 0) or math.huge)
    end
    return math.max(0, room)
end

-- The market reset is off when its share of the gold or its day's gold is 0 (it has no switch).
function D.medianOff()
    local s = settings()
    local function off(key)
        local value = tonumber(s[key]) or 0
        return value <= 0 and value ~= F.Market.NO_LIMIT
    end
    return s.median == false or off("medianShare") or off("medianDayGold")
end

local function ctxSiteDemand(price, ctx)
    return D.siteDemand(ctx.site.key, ctx.history, price, ctx.now)
end

-- A route sells under every lot it leaves, so nothing cheaper waits in front of it.
local BOUGHT_OUT = { ahead = 0 }
D.BOUGHT_OUT = BOUGHT_OUT
local function ctxSiteChance(price, qty, ctx, queue, selling)
    return D.siteChance(ctx.site.key, price, qty, ctx.now, queue and queue.ahead and queue or BOUGHT_OUT, selling)
end

-- What the row of a reset shows while its sales are not measured well.
local function ctxChanceEstimate(price, qty, ctx, selling)
    return (D.saleChanceOf(ctx.site.key, price, qty, ctx.now, BOUGHT_OUT, selling))
end

-- `seq`: the lots the item's history keeps. `counts` (units by price) and `lots`: those it has no room for.
local function addBook(ctx, books, seq, counts, lots)
    local g = ctx.site
    counts = counts or {}
    for i = 1, #seq, 3 do
        local price = seq[i]
        counts[price] = (counts[price] or 0) + seq[i + 1]
    end
    local book = F.Market.saleBook(
        ctx.scope,
        g.key,
        ctx.now,
        ctx.history,
        counts,
        (lots or 0) + #seq / 3,
        g.market,
        ctx.trust,
        ctx.rounds
    )
    book.id = g.id
    D.freezeSaleRate(book, ctx.history, ctx.slice and ctx.slice.dayPrefix)
    books[g.key] = book
    return book
end

-- A scan keeps books only for items that pass the checks set at that time. A looser profile lists more of
-- them from the same scan, and without a book none of those had a Sale chance until the next full scan.
-- The item's history still holds the lots of that scan, all of them when their units add up.
local function scannedBook(ctx, last)
    local h = ctx.history
    if not (ctx.fromScan and h and h.lotsAt == last.at) then
        return
    end
    local seq, units = F.Market.unpackLots(h.lots), 0
    for i = 2, #seq, 3 do
        units = units + seq[i]
    end
    return units == h.units and addBook(ctx, last.saleBooks, seq) or nil
end

-- A full scan builds this table, and a reprice of that scan adds to it. It stays private to the job until
-- Scan.last changes. Exact checks use the accepted snapshot.
local function saleBook(ctx)
    if ctx.book ~= nil then
        return ctx.book
    end
    local g, books = ctx.site, ctx.saleBooks
    if not books then
        local last = F.Scan.last
        local scanned = last and last.scope == ctx.scope and last.saleBooks
        ctx.book = scanned and (scanned[g.key] or scannedBook(ctx, last)) or false
        if scanned and ctx.scope == D.scope then
            local old = indexedDeal(g.key)
            ctx.previousSale = D.route(old, "flip")
            ctx.previousReset = D.route(old, "median")
        end
        if not ctx.book and (scanned or ctx.incomplete) then
            -- Missing after a partial scan or save trimming. Keep a matching
            -- saved result, but never substitute the lots from a price search.
            ctx.book = { key = g.key, scope = ctx.scope, at = scanned and last.at or ctx.now, missing = true }
        end
        return ctx.book
    end
    ctx.book = books[g.key] or addBook(ctx, books, g.seq or {}, g.extraPrices, g.extraLots)
    return ctx.book
end

local function evaluation(g, history, now, slice)
    local room, held = D.itemRoom(g.key)
    local saleCap, s = F.Market.saleCap(history), settings()
    local cap, neverSold = resaleCap(g.market, history, saleCap, s)
    return {
        id = g.id,
        kind = g.kind,
        personalHours = F.Trade.personalHours,
        slice = slice,
        history = history,
        now = now or clock(),
        held = held,
        itemBudget = room,
        market = cap,
        saleCap = saleCap,
        noResale = neverSold and F.Market.check(s, "skipNeverSold") or F.Season.resaleOff(g.id, now),
        neverSold = neverSold,
        trust = D.trust(g.key, now),
        rounds = F.Trade.rounds(g.key, now),
        depositVendor = F.AH.clientVendorPrice(g.id),
        -- Unmeasured listing leads use the longest term. Measured exits
        -- compare all three deposits independently of the Selling form.
        deposit = F.AH.depositFn(g.id, g.kind, 3),
        duration = 3,
        settings = s,
        -- One function each for every item, reading the item from the context passed back: a closure
        -- pair per item was 300 bytes of garbage for each of the scan's items.
        site = g,
        scope = g.scope or D.scope or F.Engine.scope(),
        saleBook = saleBook,
        saleBooks = slice and slice.saleBooks,
        fromScan = slice and slice.fromScan,
        incomplete = slice and slice.incomplete,
        siteDemand = ctxSiteDemand,
        siteChance = ctxSiteChance,
        chanceEstimate = ctxChanceEstimate,
    }
end

-- The most units any route of a new deal asks for.
local function unitsOf(d)
    local alt = d.alt
    return math.max((d.offer or d).qty or 0, alt and (alt.offer or alt).qty or 0)
end

-- Whether a route just found asks for more units than the player can carry of a unique item. ctx.most
-- then holds the limit and the caller works the route out again. The tooltip is read only here,
-- because a scan has thousands of items without a deal.
local function overCarry(d, g, ctx)
    if not d or ctx.most or not F.Market.check(settings(), "carryLimit") then
        return false
    end
    local room = F.Trade.carryRoom(g.id, g.key)
    if not room or unitsOf(d) <= room then
        return false
    end
    ctx.most = room
    return true
end

function D.evaluateMedian(g, history, now, ctx, slice)
    if D.medianOff() then
        return nil, "off"
    end
    if not ctx and F.Shopping.blocked(g.key) then
        return nil, "blocked"
    end
    if not ctx then
        ctx = evaluation(g, history, now, slice)
        ctx.vendor = F.AH.vendorPrice(g.id)
    end
    if ctx.noResale then
        return nil, "not_selling"
    end
    -- Resale and median share the same lot, deposit and stock. Only resale uses the
    -- ordinary price cap. The median route uses Market.paidTop instead.
    ctx.market = nil
    ctx.budget = math.min(ctx.itemBudget, D.medianRoom(g.key, now, slice))
    if not ctx.buyRows then
        ctx.buyRows, ctx.excludedUnit = F.Sellers.buyRows(g.rows, g.kind, g.scope)
        ctx.allListings = g.rows
    end
    local median, why = F.Market.evaluateMedian(ctx.buyRows, ctx)
    if overCarry(median, g, ctx) then
        median, why = F.Market.evaluateMedian(ctx.buyRows, ctx)
    end
    F.Sellers.attach(median, ctx.buyRows, g.kind)
    return median, why
end

local function routeOf(d)
    return d.strategy == "median" and "median" or d.mode
end

D.routeOf = routeOf

function D.medianOf(d)
    return d and type(d.median) == "table" and d.median or nil
end

local function nextRoute(d, previous)
    if not previous then
        return d
    end
    if previous == d and d.alt then
        return d.alt
    end
    local reset = D.medianOf(d)
    if reset and (previous == d or previous == d.alt) then
        return reset
    end
    if d.others then
        if previous == d or previous == d.alt or previous == reset then
            return d.others[1]
        end
        for i, route in ipairs(d.others) do
            if previous == route then
                return d.others[i + 1]
            end
        end
    end
end

-- Most deals have one route, and a redraw of Deals walks the routes of every deal three times.
local function onlyRoute(d, previous)
    if not previous then
        return d
    end
end

function D.eachRoute(d)
    if d and (d.alt or d.others or type(d.median) == "table") then
        return nextRoute, d
    end
    return onlyRoute, d -- nothing for no deal
end

function D.route(d, mode)
    if not d or not mode or mode == "all" or routeOf(d) == mode then
        return d
    end
    if mode == "median" then
        return D.medianOf(d)
    end
    if d.alt and routeOf(d.alt) == mode then
        return d.alt
    end
    if d.others then
        for _, other in ipairs(d.others) do
            if routeOf(other) == mode then
                return other
            end
        end
    end
    return nil
end

local function extra(d, route)
    if route and route ~= d then
        d.others = d.others or {}
        d.others[#d.others + 1] = route
    end
end

local function compose(ordinary, shop, de, reset)
    local lead = shop and (shop.order or shop.transfer) and shop or ordinary or shop
    if de and (not lead or not de.keep and lead.mode ~= "shop" and de.profit > lead.profit) then
        lead = de
    end
    if not lead then
        return reset
    end
    if ordinary and ordinary ~= lead then
        extra(lead, ordinary)
        extra(lead, ordinary.alt)
        ordinary.alt = nil
    end
    extra(lead, shop)
    extra(lead, de)
    lead.median = reset
    return lead
end

local function finishRoute(d, g, vendor, now, rows, ctx)
    d.key, d.kind, d.id, d.link = g.key, g.kind, g.id, g.link
    d.market, d.vendor, d.found = g.market, vendor, now or clock()
    d.carry = ctx and ctx.most
    if d.mode == "flip" and ctx and not ctx.deposit and not ctx.depositVendor and not F.AH.vendorKnown(g.id) then
        d.pendingDeposit = d.duration or ctx.duration
    end
    if d.mode == "vendor" then
        d.vendorHow = select(2, F.AH.vendorPrice(g.id))
    end
    if rows then
        F.Sellers.attach(d, rows, g.kind)
    end
end

function D.reviewIndex()
    return { vendor = {}, flip = {}, disenchant = {} }
end

local function clearReviews(reviews, key)
    local changed
    for _, rows in pairs(reviews) do
        if rows[key] then
            rows[key], changed = nil, true
        end
    end
    return changed
end

-- A small positive margin is a lead, never an automatic purchase. Keep the
-- leave-lots preference and the seller-filtered prefix even for a manual review.
local function vendorLead(reason, g, vendor, now, rows)
    if
        (reason ~= "unit" and reason ~= "total" and reason ~= "roi")
        or not vendor
        or F.AH.refusedByMerchant({ itemID = g.id })
    then
        return
    end
    local s = settings()
    local ctx = {
        kind = g.kind,
        vendor = vendor,
        vendorOnly = true,
        vendorBudget = math.huge,
        settings = {
            vendorMinProfit = reason == "unit" and 1 or F.Market.thresholds(s, vendor).vendorMinProfit,
            leaveLots = s.leaveLots,
            vendorMinDeal = 0,
            vendorMinROI = 0,
            settingsUnits = { leaveLots = F.Market.unit(s, "leaveLots") },
        },
    }
    local preview = F.Market.evaluate(rows, ctx)
    if overCarry(preview, g, ctx) then
        preview = F.Market.evaluate(rows, ctx)
    end
    if preview and preview.profit > 0 then
        finishRoute(preview, g, vendor, now, rows, ctx)
        return preview
    end
end

local function reviewVendor(reviews, reason, g, vendor, now, rows)
    local preview = vendorLead(reason, g, vendor, now, rows)
    reviews.vendor[g.key] = preview
    if preview then
        preview.review = reason
        preview.offer, preview.lots = nil, nil
    end
end

local function disenchantRoute(g, rows, vendor, now, ctx, slice)
    if g.kind ~= "gear" or not F.Disenchant.active() then
        return
    end
    local de, preview, missing = F.Disenchant.evaluate(rows, g.id, ctx.budget, nil, ctx.most)
    if overCarry(de, g, ctx) then
        de = F.Disenchant.evaluate(rows, g.id, ctx.budget, nil, ctx.most)
    end
    local reviews = slice and slice.reviews
    if missing and slice and slice.waitGear then
        -- A cached vendor price says nothing about item level or quality.
        local keys = slice.waitGear[g.id]
        if not keys then
            keys = {}
            slice.waitGear[g.id] = keys
            F.AH.requestItem(g.id)
        end
        keys[g.key] = true
    end
    local offer = de or preview
    if offer then
        local keep = F.Disenchant.sellValue(g.id, g.kind, g.key, vendor, ctx.usual)
        if keep and U.finite(offer.exit) and keep >= offer.exit then
            offer.keep = keep
        end
    end
    if preview and reviews then
        finishRoute(preview, g, vendor, now, rows, ctx)
        preview.lots = nil
        reviews.disenchant = reviews.disenchant or {}
        reviews.disenchant[g.key] = preview
    end
    return de
end

-- What the other endings of a green go for, when so few of this one are listed that it may be a rare one. A full
-- scan has them all (slice.endings); a later check reads this item alone and keeps the scan's answer.
local function otherEndings(g, before, slice)
    local M = F.Market
    if g.kind ~= "gear" or #g.rows > M.ENDING_LOTS or F.AH.isRetail() then
        return nil
    end
    if before and before.review == "ending" then
        return before.siblingPrice
    end
    local prices = slice.endings and slice.endings(g)
    return prices and #prices >= M.ENDING_PEERS and math.floor(M.median(prices)) or nil
end

function D.evaluate(g, vendor, history, now, slice)
    local reviews = slice and slice.reviews
    local before = reviews and reviews.flip[g.key]
    if reviews then
        slice.hadReview = clearReviews(reviews, g.key)
    end
    local why = slice and slice.why
    if why then
        why.vendor, why.resale = nil, nil
    end
    if F.Shopping.blocked(g.key) then
        return nil, "blocked"
    end
    local ctx = evaluation(g, history, now, slice)
    if
        ctx.saleBooks
        and (
            slice.keepBook
            or F.Disenchant.isMaterial(g.id)
            or ctx.scope == D.scope and #D.list > 0 and indexedDeal(g.key)
        )
    then
        -- A fresh verification can survive this scan even if the new lots
        -- would fail the filters before we reached the resale calculation.
        saleBook(ctx)
    end
    ctx.vendor, ctx.vendorBudget = vendor, F.Engine.wallet()
    ctx.budget = D.budget()
    -- Use the same price and posting limit as Sell.
    ctx.usual = F.Market.usual(history) or g.market
    ctx.limit, ctx.undercut = F.Trade.postLimit(ctx.usual, history), F.Trade.undercut
    local rows, excludedUnit = F.Sellers.buyRows(g.rows, g.kind, g.scope)
    if #rows == 0 and excludedUnit then
        return nil, "blocked", "blocked"
    end
    ctx.buyRows, ctx.allListings, ctx.excludedUnit = rows, g.rows, excludedUnit
    if why and vendor and excludedUnit and excludedUnit < vendor and rows[1] and rows[1].unit >= vendor then
        why.vendor = "blocked"
    end
    local deal, reason = F.Market.evaluate(rows, ctx, why)
    if overCarry(deal, g, ctx) then
        deal, reason = F.Market.evaluate(rows, ctx, why)
    end
    if reviews and why then
        if why.vendor then
            reviewVendor(reviews, why.vendor, g, vendor, now, rows)
        end
        if why.resale == "collecting" then
            local preview = F.Market.listingLead(rows, ctx)
            if preview and not overCarry(preview, g, ctx) then
                if ctx.saleBooks then
                    saleBook(ctx)
                end
                finishRoute(preview, g, vendor, now, rows, ctx)
                preview.lots = nil
                reviews.flip[g.key] = preview
            end
        end
        local others = not D.route(deal, "flip") and not reviews.flip[g.key] and otherEndings(g, before, slice)
        local rare = others and F.Market.endingLead(rows, ctx, others)
        if rare and not overCarry(rare, g, ctx) then
            finishRoute(rare, g, vendor, now, rows, ctx)
            reviews.flip[g.key] = rare
        end
    end
    local de = disenchantRoute(g, rows, vendor, now, ctx, slice)
    if slice and slice.reviewsOnly then
        return
    end
    if D.route(deal, "vendor") and F.AH.refusedByMerchant({ itemID = g.id }) then
        if deal.mode == "vendor" then
            deal = deal.alt
        else
            deal.alt = nil
        end
        reason = "refused"
    end
    local shop = F.Shopping.evaluate(rows, g.key, ctx.budget, nil, ctx.most)
    if shop and not shop.order and overCarry(shop, g, ctx) then
        shop = F.Shopping.evaluate(rows, g.key, ctx.budget, nil, ctx.most)
    end
    local median, medianWhy = D.evaluateMedian(g, history, now, ctx, slice)
    local lead = compose(deal, shop, de, median)
    if not lead then
        return nil, reason, medianWhy
    end
    for route in D.eachRoute(lead) do
        finishRoute(route, g, vendor, now, route ~= median and rows or nil, ctx)
    end
    return lead, nil, medianWhy
end

local function regroup(d, flip, vendor, shop, de, reset)
    if d then
        d.alt, d.others = nil, nil
        if routeOf(d) ~= "median" then
            d.median = nil
        end
    end
    local lead = vendor or flip
    if flip and vendor then
        if flip.profit > vendor.profit then
            lead, flip.alt = flip, vendor
        else
            vendor.alt = flip
        end
    end
    return compose(lead, shop, de, reset)
end

local function priceDeposit(d, clientPrice, vendor, slice)
    if
        not d
        or d.vendor and not d.pendingDeposit
        or not U.finite(d.risk)
        or not U.finite(d.cost)
        or d.cost <= 0
        or not U.finite(d.qty)
        or not U.finite(d.profit)
    then
        return d
    end
    local market = F.Market
    local duration = d.pendingDeposit or d.duration or 3
    local risk
    if d.pendingDeposit and d.perDay and d.exit and d.forecast then
        -- The client price arrived after the scan. Use the same batch
        -- and the same book to compare the three newly known deposits.
        local last = F.Scan.last
        local book = last and last.saleBooks and last.saleBooks[d.key]
        local ctx = {
            kind = d.kind,
            id = d.id,
            site = d,
            slice = slice,
            now = d.found,
            history = book and book.history or F.Data.market(F.db, d.scope or F.Engine.scope()).history[d.key],
            held = math.max(0, (d.forecast.qty or d.qty) - d.qty),
            personalHours = F.Trade.personalHours,
            book = book,
            saleBook = saleBook,
            deposit = F.AH.depositFn(d.id, d.kind, 3),
            depositVendor = clientPrice,
            duration = 3,
        }
        local pairsSeen = d.scanPairs or d.quality and d.quality.pairs
        duration, risk = market.dealTerm(ctx, d.exit, d.qty, d.perDay, pairsSeen, d.siteSales, d.exitNext)
        if duration ~= d.duration then
            d.duration = duration
            D.dealSaleChance(d, clock())
        end
    else
        local deposit = F.AH.depositFn(d.id, d.kind, duration)
        risk = market.depositRisk(d.kind, clientPrice, d.qty, deposit, duration)
    end
    local extraRisk = risk - d.risk
    local pending = d.pendingDeposit
    d.vendor, d.pendingDeposit = vendor, nil
    if extraRisk <= 0 then
        return d, pending ~= nil
    end
    local op = F.Trade.op
    if op and op.key == d.key and op.route == routeOf(d) then
        F.Trade.cancel()
    end
    d.risk, d.profit, d.verified = risk, d.profit - extraRisk, nil
    d.roi = d.profit / d.cost
    if d.ev then
        d.ev = market.dealExpected(d, d.saleChance, vendor)
    end
    local limits = market.thresholds(settings())
    local loses = d.strategy == "median" and market.check(settings(), "resetNeedsGain") and market.resetLoses(d, vendor)
    if d.profit > 0 and d.profit >= limits.minProfit and d.roi >= limits.minROI and not loses then
        return d, true
    end
    return nil, true
end

function D.priceDeposits(key, clientPrice, vendor, last, slice)
    local reviews = last.reviews and last.reviews.flip
    if reviews and reviews[key] then
        local profit = reviews[key].profit
        local lead = priceDeposit(reviews[key], clientPrice, vendor, slice)
        reviews[key] = lead
        -- Thousands of these prices arrive after a scan and most change no figure: the page then shows the
        -- vendor price with its next redraw, and keeps everything it worked out.
        if lead and lead.profit == profit then
            F.Engine.lateDirty = true
        else
            F.Engine.changed()
        end
    end
    local d = D.get(key, "all")
    if not d then
        return
    end
    local oldFlip, oldReset = D.route(d, "flip"), D.route(d, "median")
    local flip, changed = priceDeposit(oldFlip, clientPrice, vendor, slice)
    local reset, resetChanged = priceDeposit(oldReset, clientPrice, vendor, slice)
    if changed or resetChanged then
        local lead = regroup(d, flip, D.route(d, "vendor"), D.route(d, "shop"), D.route(d, "disenchant"), reset)
        if lead then
            D.add(lead, last.scope)
        else
            D.remove(key)
        end
        return not flip and oldFlip or nil, not reset and oldReset or nil
    end
end

local function changeRoute(d, mode, replacement)
    local vendor, shop, de = D.route(d, "vendor"), D.route(d, "shop"), D.route(d, "disenchant")
    if mode == "vendor" then
        vendor = replacement
    elseif mode == "shop" then
        shop = replacement
    elseif mode == "disenchant" then
        de = replacement
    end
    return regroup(d, D.route(d, "flip"), vendor, shop, de, D.route(d, "median"))
end

function D.lateVendor(g, vendor, now, why, reviews)
    if F.Shopping.blocked(g.key) or F.AH.refusedByMerchant({ itemID = g.id }) then
        return nil, "blocked"
    end
    local rows, excluded = F.Sellers.buyRows(g.rows, g.kind, g.scope)
    if excluded and (not rows[1] or rows[1].unit >= vendor) then
        return nil, "blocked"
    end
    local ctx = {
        kind = g.kind,
        settings = settings(),
        vendor = vendor,
        vendorOnly = true,
        vendorBudget = F.Engine.wallet(),
    }
    local deal, reason = F.Market.evaluate(rows, ctx, why)
    if overCarry(deal, g, ctx) then
        deal, reason = F.Market.evaluate(rows, ctx, why)
    end
    if reviews then
        reviewVendor(reviews, why.vendor, g, vendor, now, rows)
    end
    if deal then
        finishRoute(deal, g, vendor, now, rows, ctx)
    end
    return deal, reason
end

function D.addVendor(old, vendor, scope)
    if scope == D.scope and F.Sellers.allowed(vendor, scope) then
        D.add(changeRoute(old, "vendor", vendor), scope)
    end
end

-- Revisit only the gear route. Item data can arrive after the scan or a newer exact check.
-- A saved scan can supply a review row, never a new purchase route.
function D.lateDisenchant(g, last, recovered)
    if not g or g.kind ~= "gear" or not g.rows[1] or F.Shopping.blocked(g.key) then
        return
    end
    local old = D.get(g.key, "all")
    if old and (old.verified or old.provisional or old.quick or D.route(old, "disenchant")) then
        return
    end
    local vendor = F.AH.vendorPrice(g.id)
    local rows = F.Sellers.buyRows(g.rows, g.kind, last.scope)
    local ctx = { budget = D.budget(), usual = D.usualOf(g.key) or g.market }
    local de = disenchantRoute(g, rows, vendor, last.at, ctx, last)
    local preview = last.reviews and last.reviews.disenchant and last.reviews.disenchant[g.key]
    if recovered then
        if de and last.reviews then
            finishRoute(de, g, vendor, last.at, rows, ctx)
            de.lots, de.review = nil, true
            last.reviews.disenchant = last.reviews.disenchant or {}
            last.reviews.disenchant[g.key] = de
            preview = de
        end
        if preview then
            preview.recovered = true
            F.Engine.changed()
        end
    elseif de then
        finishRoute(de, g, vendor, last.at, rows)
        D.add(changeRoute(old, "disenchant", de), last.scope)
    elseif preview then
        F.Engine.changed()
    end
end

local function dropRoute(index, mode)
    local lead = changeRoute(D.list[index], mode)
    if lead then
        D.list[index] = lead
    else
        table.remove(D.list, index)
    end
end

function D.removeShop(key, transfer)
    local d, i = indexedDeal(key)
    local shop = d and D.route(d, "shop")
    if shop and not shop.order and not shop.plan and (shop.transfer or false) == (transfer or false) then
        dropRoute(i, "shop")
    end
end

function D.refused(id, mode)
    mode = mode or "vendor"
    local dropped = false
    local reviews = F.Scan.last and F.Scan.last.reviews
    for k, d in pairs(reviews and reviews[mode] or {}) do
        if d.id == id then
            reviews[mode][k], dropped = nil, true
        end
    end
    for i = #D.list, 1, -1 do
        local d = D.list[i]
        if d.id == id and D.route(d, mode) then
            dropRoute(i, mode)
            dropped = true
        end
    end
    if dropped then
        F.Engine.changed()
    end
end

-- A saved scan in a second house can predate a refusal learned elsewhere.
-- Keep any independent route, but do not revive the rejected one on login.
function D.restoreAllowed(d)
    if D.route(d, "vendor") and F.AH.refusedByMerchant(d) then
        d = changeRoute(d, "vendor")
    end
    if d and D.route(d, "disenchant") and F.Disenchant.refuses(d.id) then
        d = changeRoute(d, "disenchant")
    end
    return d
end

local function order(a, b)
    if (a.verified ~= nil) ~= (b.verified ~= nil) then
        return a.verified ~= nil
    end
    if a.profit ~= b.profit then
        return a.profit > b.profit
    end
    return a.key < b.key
end

-- A newer local price can arrive while Check all waits for a browse page. Only the
-- affected keys in this request need an exact check in place of the older answer.
function D.priceChanged(key)
    local pre = D.pre
    local batch = pre and pre.batch
    local index = batch and batch.keySet and batch.keySet[key]
    if index and index >= pre.first and index <= pre.last then
        pre.changed = pre.changed or {}
        pre.changed[key] = true
        pre.changedIDs = pre.changedIDs or {}
        pre.changedIDs[batch.items[index].id] = true
    end
end

-- The row the player chose, while its own check is on the way. That check decides whether the row
-- stays: a browse price or a scan that ended meanwhile took it from the list, and the selection with it.
local function awaited(key)
    return F.Engine.screen().selected == key and D.pending(key)
end

function D.replace(deals, scope, unread)
    -- Keep deals verified a moment ago; the scan may be older than that check. Only within the
    -- same auction house: another house's lots are not on sale here.
    local sameHouse = scope == D.scope
    D.scope = scope
    local keep, now = {}, clock()
    for _, d in ipairs(D.list) do
        if
            sameHouse
            and (d.verified and now - d.verified < D.FRESH or unread and unread[d.id] or awaited(d.key))
            and not F.Shopping.blocked(d.key)
            and F.Sellers.allRoutesAllowed(d, scope)
        then
            keep[d.key] = d
        end
    end
    D.list = {}
    indexedList, indexedSize, positions = nil, nil, nil
    if D.pre and D.pre.batch then
        local pre = D.pre
        for i = pre.first, pre.last do
            D.priceChanged(pre.batch.keys[i])
        end
    end
    for _, d in ipairs(deals) do
        if not F.Shopping.blocked(d.key) and not U.otherLanguage(d.key) and F.Sellers.allRoutesAllowed(d, scope) then
            local old = keep[d.key]
            D.list[#D.list + 1] = old and old.verified and now - old.verified < D.FRESH and old or d
        end
        keep[d.key] = nil
    end
    for _, d in pairs(keep) do
        D.list[#D.list + 1] = d
    end
    table.sort(D.list, order)
    managedList = D.list
    indexDeals()
    F.Engine.changed()
end

function D.add(deal, scope)
    if scope ~= D.scope or U.otherLanguage(deal.key) or not F.Sellers.allRoutesAllowed(deal, scope) then
        return
    end
    D.priceChanged(deal.key)
    for route in D.eachRoute(deal) do
        if route.pendingDeposit then
            F.Scan.watchDeposit(route)
        end
    end
    -- Wallet changes and failed checks can change the rank of an existing row in place.
    -- Detect that during the key lookup. Otherwise only the incoming row needs moving.
    local _, old = indexedDeal(deal.key)
    -- `order` written out: called twice a row, it was a quarter of a quick scan's time.
    local previous, at, unsorted
    local lastChecked, lastProfit
    local newChecked, newProfit = deal.verified ~= nil, deal.profit
    for i, d in ipairs(D.list) do
        if i ~= old then
            local checked, profit = d.verified ~= nil, d.profit
            if previous then
                local before
                if checked ~= lastChecked then
                    before = checked
                elseif profit ~= lastProfit then
                    before = profit > lastProfit
                else
                    before = d.key < previous.key
                end
                if before then
                    unsorted = true
                    break
                end
            end
            if not at then
                local before
                if newChecked ~= checked then
                    before = newChecked
                elseif newProfit ~= profit then
                    before = newProfit > profit
                else
                    before = deal.key < d.key
                end
                if before then
                    at = old and old < i and i - 1 or i
                end
            end
            previous, lastChecked, lastProfit = d, checked, profit
        end
    end
    if unsorted then
        D.list[old or #D.list + 1] = deal
        table.sort(D.list, order)
        indexDeals()
    else
        if old then
            table.remove(D.list, old)
        end
        at = at or #D.list + 1
        table.insert(D.list, at, deal)
        indexedSize = #D.list
        for i = math.min(old or indexedSize, at), math.max(old or indexedSize, at) do
            positions[D.list[i].key] = i
        end
    end
    F.Engine.changed()
    if deal.verified and not deal.review and not deal.limitsChanged and not deal.pendingDeposit then
        local screen = F.Engine.screen()
        -- A deal Check all confirms waits for the batch's next repaint (Engine.BACKGROUND_GAP) unless
        -- it is the selected row: each confirmed deal redrew the whole page at once, 500 redraws and
        -- 167 MB of memory in a Check all of 500 deals.
        local batch = D.batch
        local background = batch and batch.active and batch.keySet and batch.keySet[deal.key]
        if screen.shown and screen.section == "deals" and not (background and screen.selected ~= deal.key) then
            F.Engine.urgent = true -- next paint, without the input hold on background checks
        end
    end
end

-- A quick scan's find, listed at once (the player saw nothing until the whole house was read and
-- every candidate checked, minutes later): the deal its lowest price makes of one unit, the only
-- unit the browse vouches for. It is marked `quick` (Status: from quick scan) until its exact check
-- replaces or removes it; buying checks it first like any deal of a scan. A deal checked a moment
-- ago is kept.
local function foundDeal(key, price, now, anyEnding)
    local old = D.get(key)
    if old and (old.verified and now - old.verified < D.FRESH or awaited(key)) then
        return nil
    end
    local item = U.parseKey(key)
    if not item then
        return nil
    end
    local history = F.Data.market(F.db, D.scope).history[key]
    local g = {
        key = key,
        kind = item.kind,
        id = item.id,
        rows = { { unit = price, qty = 1 } },
        market = old and old.market or (history and history.scan and history.scan.market),
        link = old and old.link,
    }
    local ok, deal = pcall(D.evaluate, g, F.AH.vendorPrice(item.id), history, now)
    if not ok then
        F.Engine.report("Deals.evaluate: " .. tostring(deal))
    end
    if not ok or not deal then
        return nil
    end
    if anyEnding then
        -- The browse priced the item, not this ending: only a merchant pays every ending alike.
        deal = D.route(deal, "vendor")
        if not deal then
            return nil
        end
        deal.alt, deal.median, deal.others, deal.anyEnding = nil, nil, nil, true
        deal.key, deal.kind, deal.id, deal.link = key, item.kind, item.id, nil
    end
    for route in D.eachRoute(deal) do
        route.quick, route.found = true, now
    end
    return deal
end

-- Returns the key listed, or nil. `keys`: one key, or the keys of every ending of one piece of gear
-- the browse priced together. The browse gives one lowest price an item, whatever its ending: listed
-- under each ending, one cheap Giant Club made 13 identical rows (seen in game). One row then, and
-- an unchecked find of another ending of the item leaves the list. With `anyEnding` the price may
-- be any ending's, so no resale is listed: one ending's dear asking price read as "Sells at" 99g
-- for boots whose other versions go for 3g. The exact check lists it under the ending it finds.
function D.addFound(keys, price, now, anyEnding)
    if not D.scope or D.scope ~= F.Engine.scope() then
        return nil
    end
    now = now or clock()
    if type(keys) ~= "table" then
        keys = { keys }
    end
    local best, observed, excluded
    for _, key in ipairs(keys) do
        local blocked = F.Sellers.blockedPrice(key, price, D.scope)
        local deal = not blocked and foundDeal(key, price, now, anyEnding)
        excluded = excluded or blocked
        if deal and (not best or (deal.profit or 0) < (best.profit or 0)) then
            best = deal
        end
        if deal and blocked == false and (not observed or (deal.profit or 0) < (observed.profit or 0)) then
            observed = deal
        end
    end
    -- One browse price covers every ending. An unrelated ending with no
    -- observation at this price cannot reinstate the excluded one.
    if anyEnding and best and (excluded or F.Sellers.excludedEnding(best.id, price, D.scope)) then
        best = observed
    end
    if not best then
        return nil
    end
    if #keys > 1 or anyEnding then
        for i = #D.list, 1, -1 do
            local d = D.list[i]
            if d.quick and not d.verified and d.id == best.id and d.key ~= best.key and not awaited(d.key) then
                table.remove(D.list, i)
            end
        end
    end
    D.add(best, D.scope)
    return best.key
end

-- The deals D.applyLimits took from the list. They belong to one scan of one house.
D.heldByLimits = { deals = {} }
local function heldDeals()
    local last, held = F.Scan.last, D.heldByLimits
    if held.scope ~= D.scope or held.at ~= (last and last.at) then
        held.scope, held.at, held.deals = D.scope, last and last.at, {}
    end
    return held.deals
end

local function meetsAny(d, t)
    for route in D.eachRoute(d) do
        if D.meetsLimits(route, t) then
            return true
        end
    end
    return false
end

-- Lists the held deals that meet the limits `t` again. Returns whether there was one.
local function releaseHeld(t)
    local held, released = heldDeals(), false
    for key, d in pairs(held) do
        if meetsAny(d, t) and not D.get(key, "all") then
            held[key] = nil
            D.add(d, D.scope)
            released = true
        end
    end
    return released
end

-- The resets listed whose Sale chance is an estimate, asked again a slice a frame each time the estimates were
-- read anew (D.step): one judged before they were there stayed listed at 2% under a Least Sale chance of 30%.
local guesses
function D.guessResets()
    guesses = { at = 0 }
    for _, list in ipairs({ D.list, heldDeals() }) do
        for _, d in pairs(list) do
            local reset = D.route(d, "median")
            if
                reset
                and not (reset.forecast and reset.forecast.at)
                and (not reset.saleChance or reset.forecast and reset.forecast.approx)
            then
                guesses[#guesses + 1] = reset
            end
        end
    end
end
local function stepGuesses()
    local limit = debugprofilestop and debugprofilestop() + F.Engine.workSlice(2)
    local selected = F.Engine.screen().selected
    repeat
        guesses.at = guesses.at + 1
        local reset = guesses[guesses.at]
        if not reset then
            if guesses.new then
                releaseHeld(F.Market.thresholds(settings()))
                F.Engine.changed()
            end
            guesses = nil
            return
        elseif reset.key ~= selected then
            local saleChance =
                D.saleChanceOf(reset.key, reset.exit, D.sellQty(reset), nil, BOUGHT_OUT, F.Market.dealHours(reset))
            if saleChance and saleChance ~= reset.saleChance then
                F.Market.setSaleChance(reset, saleChance, nil, true, D.sellQty(reset))
                reset.ev = F.Market.dealExpected(reset, saleChance)
                guesses.new = true
            end
        end
    until limit and debugprofilestop() >= limit or not limit and guesses.at % 100 == 0
end

-- Whether a route of a listed deal still meets the player's limits (Market.thresholds `t`), as a
-- scan tests them while it builds the list. A shopping list entry has the player's own most and passes.
function D.meetsLimits(route, t)
    local mode = route.mode
    if mode == "vendor" then
        local qty = route.qty or 0
        if qty <= 0 or not U.finite(route.cost) or not U.finite(route.vendor) then
            return true
        end
        local unit = route.cost / qty
        local gain = route.vendor - unit
        -- A least profit per unit set as a share is a share of this item's vendor price.
        local least = F.Market.unit(settings(), "vendorMinProfit") == "percent"
                and F.Market.thresholds(settings(), route.vendor).vendorMinProfit
            or t.vendorMinProfit
        return gain >= math.max(1, least)
            and gain * qty >= t.vendorMinDeal
            and (unit <= 0 or gain / unit >= t.vendorMinROI)
    elseif mode == "flip" or mode == "median" or mode == "disenchant" then
        if not U.finite(route.profit) or not U.finite(route.cost) or route.cost <= 0 then
            return true
        end
        if mode == "disenchant" and t.maxLoss < 1 and (F.Disenchant.lossOf(route) or 0) > t.maxLoss then
            return false
        end
        return route.profit >= t.minProfit
            and route.profit / route.cost >= t.minROI
            and F.Market.passes(route, settings())
    end
    return true
end

-- A preset or a changed limit once the scan's lots are no longer in memory (a scan over five
-- minutes old, or one restored after /reload): its deals cannot be priced again, so the ones that
-- no longer meet the limits are held back, and held ones that meet them again come back.
function D.applyLimits()
    local held, t = heldDeals(), F.Market.thresholds(settings())
    local changed = false
    for i = #D.list, 1, -1 do
        local d = D.list[i]
        if not meetsAny(d, t) then
            held[d.key] = d
            table.remove(D.list, i)
            changed = true
        end
    end
    changed = releaseHeld(t) or changed
    if changed then
        F.Engine.changed()
    end
    return changed
end

function D.remove(key)
    local _, at = indexedDeal(key)
    if at then
        table.remove(D.list, at)
        positions[key], indexedSize = nil, #D.list
        for i = at, indexedSize do
            positions[D.list[i].key] = i
        end
        F.Engine.changed()
    end
end

-- A replacement browse page can withdraw many offers at once. Keep the order of the
-- remaining deals and never remove an exact check on the strength of a browse result.
function D.withdrawQuick(ids)
    local kept = 0
    for i, d in ipairs(D.list) do
        local remove = ids[d.id] and d.quick and not d.verified and not awaited(d.key)
        if remove then
            for route in D.eachRoute(d) do
                if route.verified or not route.quick then
                    remove = false
                    break
                end
            end
        end
        if not remove then
            kept = kept + 1
            if kept ~= i then
                D.list[kept] = d
            end
        end
    end
    if kept < #D.list then
        for i = #D.list, kept + 1, -1 do
            D.list[i] = nil
        end
        F.Engine.changed()
    end
end

-- The last second still counts. The same check drives the row, the sort and the ready count.
function D.freshUntil(at, limit, now)
    if at and now - at <= limit then
        F.Engine.wakeAt(math.floor(at + limit) + 1)
        return true
    end
    return false
end

-- The one meaning of "ready" for the table, its foot and the scan card.
function D.readyNow(d, now)
    return not d.limitsChanged and D.freshUntil(d.verified, D.FRESH, now)
end

-- The deal of an item. A lot that pays both ways has one entry (the better route) with the other
-- as d.alt: `mode` asks for a route, else the route of the Deals page shown (D.view, set by the
-- UI), so selecting, checking and buying on the To vendor page act on the vendor deal. A lot
-- without that route returns its deal as it is.
D.view = nil
-- `asShown`: the caller acts on the row itself (a purchase, Buy next). Simple mode names "all" in those
-- calls, and the filters choose its rows as they do on All: without them a key bought a deal the list hid,
-- and Buy took another route than the row showed. D.get("all") still answers with the whole entry.
local function viewFilter(mode, asShown)
    if not mode and D.view == "all" then
        return F.Engine.screen().allRoute
    elseif mode == "all" and asShown then
        local screen = F.Engine.screen()
        return screen.simple and screen.allRoute or nil
    end
end

local function viewed(d, mode, filter)
    if filter then
        return filter(d, clock())
    end
    return D.route(d, mode or D.view)
end

local function lookup(key, mode, strict)
    local d = key and indexedDeal(key)
    if d then
        local route = viewed(d, mode, viewFilter(mode, strict))
        if route or strict then
            return route
        end
        return d
    end
end

function D.get(key, mode)
    return lookup(key, mode, false)
end

local function reviewRows(mode)
    local last = F.Scan.last
    if settings().reviewLeads == false or not last or not last.reviews or last.scope ~= F.Engine.scope() then
        return
    end
    if mode == "disenchant" and not F.Disenchant.active() then
        return
    end
    return last.reviews[mode]
end
D.reviewRows = reviewRows

-- Setting profileLimits: rows the limits of now would not list are left out (a deal of an older scan,
-- a review, a bid). The limits are worked out first: a share compared as the number it is saved as
-- (0.2) let every profit of a copper through, and the limits of every deal were not asked at all.
local rowLimits = {}
-- For a caller that asks for a whole list: the limits once, false when the setting is off. A profit
-- per unit set as a share needs the item's vendor price, which D.meetsLimits asks for itself.
function D.limitsNow()
    return settings().profileLimits and F.Market.thresholds(settings()) or false
end
function D.profileAllows(d, limits)
    if limits == nil then
        limits = settings().profileLimits and F.Market.thresholds(settings(), d and d.vendor, rowLimits)
    end
    if not limits or not d then
        return true
    end
    return D.meetsLimits(d, limits)
end

-- Whether a page lists an item of this kind. One switched off in Settings, Buying is on no page but
-- Disenchant, which has nothing but gear. What the shopping list, an order or a trip asks for stays.
-- A redraw asks about each deal five times, so the answers are kept for it: 4,500 deals took 9 ms more.
local kindKept = {}
function D.listsKind(d, page)
    if page == "disenchant" or not F.Sniper.skipsKinds() then
        return true
    end
    local version, round = F.Engine.version, F.DealAll.round
    if kindKept.version ~= version or kindKept.round ~= round then
        kindKept = { version = version, round = round, lists = {} }
    end
    local lists = kindKept.lists[d.key]
    if lists == nil then
        lists = not F.Sniper.skipsKind(d.key, d.id) or F.Shopping.entry(d.key) ~= nil
        kindKept.lists[d.key] = lists
    end
    return lists
end

-- The deals without the kinds switched off, for what counts or buys them outside the pages.
function D.shown()
    if not F.Sniper.skipsKinds() then
        return D.list
    end
    local out = {}
    for _, d in ipairs(D.list) do
        if D.listsKind(d) then
            out[#out + 1] = d
        end
    end
    return out
end

local function reviewAllowed(d)
    return d and d.review and not F.Shopping.blocked(d.key) and not U.otherLanguage(d.key) and F.Sellers.allowed(d)
end

-- One selection only. This never enters D.list, saved scans, Buy first, alerts
-- or Buy next. Replacing the underlying review invalidates its approval.
-- The pages whose review rows can be approved once: To vendor, Disenchant, and Resale for a rare ending.
D.APPROVABLE = { vendor = true, disenchant = true, flip = true }
function D.approvable(d)
    return d and D.APPROVABLE[d.mode] and (d.mode ~= "flip" or d.review == "ending") or false
end

-- What the approved row is worth now: the vendor's price, the disenchant value of the item, or for a rare ending
-- the price of the others, which only the next scan can change.
local function approvedExit(d)
    if d.mode == "disenchant" then
        return (F.Disenchant.value(d.id))
    elseif d.mode == "flip" then
        return d.exit
    end
    return F.AH.vendorPrice(d.id)
end

-- Only the current selection may use an approval. A late reply for an
-- earlier selection must not approve it again, even if the key matches.
local reviewHold
function D.clearReview()
    if reviewHold then
        F.Data.release(reviewHold, "review")
        reviewHold = nil
    end
    D.reviewApproval = nil
end

local function approvedReview(key, mode)
    local d = D.reviewApproval
    if not d or d.key ~= key or d.mode ~= mode then
        return
    end
    local rows, screen = reviewRows(mode), F.Engine.screen()
    local lead = rows and rows[key]
    if
        screen.section == "deals"
        and screen.filter == mode
        and screen.selected == key
        and lead == d.approvedLead
        and reviewAllowed(lead)
        and lead.checkedAt
        and not lead.limitsChanged
        and not lead.provisional
        and d.verified
        and clock() - d.verified <= D.FRESH
        and approvedExit(d) == d.exit
    then
        return d
    end
    D.clearReview()
end

function D.forPurchase(key, mode)
    if mode == "browse" then
        local d = D.browseOffer
        if d and d.key == key and d.browseOrder.scope == F.Engine.scope() then
            return d
        end
        return nil
    end
    local d = lookup(key, mode, true)
    local page = mode or D.view
    if not d and D.APPROVABLE[page] then
        return approvedReview(key, page)
    end
    return d
end

-- Whether the filters of All (`allow`, DealAll.route) leave a listed deal no route. A lot of a trip is
-- not hidden by them: Between houses has its row.
local function hiddenDeal(d, allow, now)
    local route, _, trip = allow(d, now)
    return not route and not trip
end

function D.review(key, mode)
    if mode == "all" then
        -- All has no reviews of its own. Match the first visible strategy,
        -- in the same order used to build the table.
        local listed, screen = indexedDeal(key), F.Engine.screen()
        -- Simple mode lists no reviews, so its filters never put one in the place of a deal.
        local filter = not screen.simple and screen.allRoute or nil
        if listed and not (filter and hiddenDeal(listed, filter, clock())) then
            return nil
        end
        for _, route in ipairs(D.REVIEW_MODES) do
            local rows = reviewRows(route)
            local lead = rows and rows[key]
            if
                not (listed and D.route(listed, route))
                and reviewAllowed(lead)
                and D.listsKind(lead)
                and D.profileAllows(lead)
                and (not filter or filter(lead, clock(), nil, true))
            then
                return lead
            end
        end
        return nil
    end
    local rows = reviewRows(mode)
    local d = rows and rows[key]
    if reviewAllowed(d) and not D.forPurchase(key, mode) then
        return d
    end
end

-- The review leads of every strategy page, each item once: All lists what the Resale, To vendor and
-- Disenchant pages list, so its count is never below one of theirs (All read 6 beside To vendor 69).
-- `enabled(route)`: whether All shows that strategy (Settings -> Deals -> Strategies in All).
-- `allow`: the filters of All (DealAll.route). An item two strategies found is one row, the first that
-- passes them: a resale under Minimum Sale chance once took the place of the vendor offer behind it.
D.REVIEW_MODES = { "flip", "vendor", "disenchant" }
-- The listed deal of an item, for a walk over the reviews on every redraw: 260 reviews had a set of all 2,900
-- deals made for them each time. A list that did not come from a scan has no lasting index.
local function listedDeals()
    if D.list == managedList then
        return indexedDeal
    end
    local listed = {}
    for _, d in ipairs(D.list) do
        listed[d.key] = d
    end
    return function(key)
        return listed[key]
    end
end

-- A set of keys rebuilt on every redraw of a Deals page. Lua keeps a table's room after its keys are cleared,
-- so one reused set costs nothing after the first redraw. Cleared after use, so no deal is kept alive.
local placedScratch = {}
local function clearSet(t)
    for k in pairs(t) do
        t[k] = nil
    end
end
local function appendAllReviews(out, enabled, counts, current, page, allow, counted)
    -- Taken out while in use: a nested call (an enabled() that counts) gets a set of its own.
    local placed, n, now = placedScratch or {}, 0, clock()
    placedScratch = nil
    -- The row of an item: its first review, else the first one the filters of All let through, also in
    -- place of a deal they hide.
    local function place(k, d, deal)
        local at = placed[k]
        if not at and not deal then
            n = n + 1
            if out then
                out[#out + 1] = d
            end
            placed[k] = out and #out or 0
        elseif out and allow and allow(d, now) then
            if at then
                if not allow(out[at], now) then
                    out[at] = d
                end
            elseif hiddenDeal(deal, allow, now) then
                n = n + 1
                out[#out + 1] = d
                placed[k] = #out
                if counts then
                    counts.replaced = counts.replaced or {}
                    counts.replaced[k] = true
                end
            end
        end
    end
    local limits, listed = D.limitsNow(), listedDeals()
    for _, mode in ipairs(D.REVIEW_MODES) do
        local show = not enabled or enabled(mode)
        local rows = (counts or show) and reviewRows(mode)
        local total = 0
        for k, d in pairs(rows or {}) do
            local existing = listed(k)
            -- A deal by the same strategy stands for its review.
            if
                not (existing and D.route(existing, mode))
                and D.profileAllows(d, limits)
                and reviewAllowed(d)
                and D.listsKind(d, mode)
            then
                if counts then
                    total = total + ((not counted or counted(d, mode, now)) and 1 or 0)
                    if mode == current and page then
                        page[#page + 1] = D.APPROVABLE[mode] and approvedReview(k, mode) or d
                    end
                end
                if show and D.listsKind(d) then
                    place(k, d, existing)
                end
            end
        end
        if counts then
            counts[mode] = total
        end
    end
    clearSet(placed)
    placedScratch = placed
    return n
end

-- `counted(d, page, now)`: whether the filters leave a review on the page of its strategy (DealAll.lua). It
-- decides the numbers alone: `out` gets every review, and the page says what it hides.
function D.appendReviews(mode, out, enabled, counts, allow, counted)
    if mode == "all" then
        return appendAllReviews(out, enabled, counts, nil, nil, allow, counted)
    end
    if counts and (mode == "flip" or D.APPROVABLE[mode]) then
        counts.leads = {}
        appendAllReviews(counts.leads, enabled, counts, mode, out, allow, counted)
        return counts[mode]
    end
    local rows = reviewRows(mode)
    if not rows or not next(rows) then
        return 0
    end
    local n, limits, now, listed = 0, D.limitsNow(), clock(), listedDeals()
    for k, d in pairs(rows) do
        local existing = listed(k)
        if
            not (existing and D.route(existing, mode))
            and D.profileAllows(d, limits)
            and reviewAllowed(d)
            and D.listsKind(d, mode)
        then
            n = n + ((not counted or counted(d, mode, now)) and 1 or 0)
            if out then
                out[#out + 1] = D.APPROVABLE[mode] and approvedReview(k, mode) or d
            end
        end
    end
    return n
end

function D.visible(filter)
    local out, limits, kinds = {}, D.limitsNow(), F.Sniper.skipsKinds()
    for _, d in ipairs(D.list) do
        -- Deals of the last scan stay listed until the next one; buying checks them first. A lot
        -- that pays both ways is listed on the Resale and the To vendor page, each with its route.
        local shown = filter == "all" and d or D.route(d, filter)
        if
            shown
            and (not kinds or D.listsKind(d, filter))
            and (filter == "all" or not limits or D.profileAllows(shown, limits))
        then
            out[#out + 1] = shown
        end
    end
    return out
end

-- Exact search
-- Foreground work is FIFO except for the latest explicit row selection. It
-- takes the next safe slot, never the reply to a search already on the wire.
local selection
D.requests = {}
D.queued = {} -- queued key -> request; batch setup remains linear even for a whole category
D.sent = {} -- successful or attempted new searches during the last rolling minute
local sentFirst = 1

-- The rolling window leaves expired slots as holes until the next compaction. Read the
-- recent entries from the live end so a sniper burst is paced by real searches only.
function D.sentAtBack(count)
    count = math.max(1, tonumber(count) or 1)
    for i = #D.sent, sentFirst, -1 do
        local at = D.sent[i]
        if at then
            count = count - 1
            if count == 0 then
                return at
            end
        end
    end
end
D.infoSince = {} -- key -> since when its search waits for the item's auction house data
-- A search waits for an answer. A gear search between two of its steps (waitKey: its next version
-- is not sent yet) has nothing on the way: a purchase may go meanwhile.
function D.searching()
    return D.search ~= nil and not D.search.waitKey
end

-- A recent selection (D.SELECTED_HOLD), or the pointer on Buy: leave the connection for purchasing.
local function purchaseSelection(ui)
    if ui.section == "shop" then
        return F.Shopping.savedDeal(ui.selected)
    elseif ui.section == "deals" then
        return D.forPurchase(ui.selected, ui.simple and "all" or nil)
    end
end

local function selectedHold(ui)
    local selected = purchaseSelection(ui)
    if not selected then
        return false
    end
    if ui.buyHoverKey == ui.selected then
        return true
    end
    if not selected.verified then
        return false
    end
    return clock() - math.max(selected.verified, ui.selectedAt or 0) <= D.SELECTED_HOLD
end

-- The player is about to buy: a Buy click found the way busy (holdUntil), or a checked deal was
-- just selected on the Deals page. Every search that is not a click of the player waits then, the
-- searches of Check all and the next step of a gear search too, so the way frees within a second.
-- The search of the selected item itself never waits (`key`): the player is waiting for it, and
-- holding it behind its own selection stopped Check all for good (seen in game).
function D.buyHolding(key)
    if clock() < (D.holdUntil or 0) or F.Trade.run then
        return true
    end
    local ui = F.Engine.screen()
    if not ui.frame or not ui.shown then
        return false
    end
    if key ~= nil and key == ui.selected then
        return false
    end
    return selectedHold(ui)
end

-- The pages where the player posts and cancels: background searches rest there (D.holding), and
-- only their own checks run (D.batchPaused).
D.SELLING = { sell = true, auctions = true, undercuts = true }

-- Whether the player is at one of them with the pointer over the window, about to click. With the
-- pointer elsewhere the background work goes on there too.
function D.sellHolding()
    local ui = F.Engine.screen()
    return ui.frame and ui.shown and ui.pointer and D.SELLING[ui.section] or false
end

D.SELL_REST = 4
function D.batchPaused()
    local batch = D.batch
    if not batch or not batch.active then
        return false
    end
    local ui = F.Engine.screen()
    if ui.housePage or F.AH.nativeShown and F.AH.nativeShown() then
        batch.sellSection = nil
        return true
    end
    if not ui.frame or not ui.shown or not D.SELLING[ui.section] or D.SELLING[batch.scope] then
        batch.sellSection = nil
        return false
    end
    local now = GetTime and GetTime() or clock()
    if batch.sellSection ~= ui.section or F.Engine.interacting() or F.Trade.busy() or F.Trade.postingNow() then
        batch.sellSection, batch.resumeAt = ui.section, now + D.SELL_REST
    end
    return now < (batch.resumeAt or 0)
end

-- Whether the pointer is over the Deals footer (its Buy, Check price and Ignore buttons; the whole
-- window where there is no such footer) with a checked deal selected: Buy stays ready instead of
-- turning to "queued" with every message of the sniper. Over the list the scans go on, because a
-- player reading the deals missed new ones. Check all goes on (D.buyHolding).
function D.dealHolding()
    local ui = F.Engine.screen()
    local pointer = ui.dealPointer
    if pointer == nil then
        pointer = ui.pointer
    end
    if not (ui.frame and ui.shown and pointer) then
        return false
    end
    local d = purchaseSelection(ui)
    return d ~= nil and d.verified ~= nil and clock() - d.verified <= D.FRESH
end

-- Background work (the sniper, automatic checks) waits while the player is about to buy or post:
-- a freshly checked deal is selected (D.SELECTED_HOLD seconds), or the Selling page is open. A purchase or
-- a post sent while the sniper's messages are in flight is often thrown away by the server, and
-- the throttle stays busy.
function D.holding()
    if D.dealHolding() then
        return true
    end
    -- Settings: only the player's clicks search. Another addon's page: its searches and posts
    -- have the way (F.AH.playerUse).
    if settings().backgroundSearch == false or F.AH.playerUse and F.AH.playerUse() == "other" then
        return true
    end
    -- A clicked full scan waits for the way (Scan.request).
    if F.Scan.wanted or F.Engine.interacting() then
        return true
    end
    if clock() < (D.holdUntil or 0) or F.Trade.run then
        return true -- a click found the way busy, or a Buy first run is on
    end
    local ui = F.Engine.screen()
    if not ui.frame or not ui.shown then
        return false
    end
    -- The Undercuts page too: its answers cancel auctions, and a cancel sent while a search of
    -- the sniper waited found the way busy (Answer next took three clicks in game).
    if ui.housePage or D.sellHolding() then
        return true
    end
    return selectedHold(ui)
end

-- The Buy button, Buy next and Buy first shrink a vendor deal to D.spendable; T.overLimit stays the
-- last guard of a purchase.

-- A vendor deal is listed as the whole offer (d.offer: every unit on the shelf below the vendor
-- price, its cost and its lots); what can be bought now is the part the money covers, cheapest lots
-- first. The merchant pays for each unit at once, so there is nothing to wait for; an item row is a
-- bucket of identical auctions bought one by one and a part of it fits too. The buyable part lives
-- in d.qty, d.cost and d.lots (the money a click spends); d.offer.qty and d.offer.cost are what the
-- row shows, so an offer too dear for the purse is still read in full. d.short says none of it fits.
-- Every split starts from the offer's lots, so the deal grows back when the money does. `one`: a
-- single unit to try at a merchant (Trade.buy); it stays while that purchase is under way.
function D.fitWallet(d, one)
    if not d or d.mode ~= "vendor" then
        return d
    end
    local offer = d.offer
    if type(offer) ~= "table" then
        -- A deal found before the offer was kept (an entry of an older list): the deal is the offer.
        offer = { qty = d.qty or 0, cost = d.cost or 0, profit = d.profit, roi = d.roi, lots = d.lots }
        d.offer = offer
    end
    local lots = offer.lots or d.lots
    if type(lots) ~= "table" or not U.finite(d.exit) then
        return d
    end
    local budget, budgetSpent = D.spendable(), d.fitBudget
    one = one or F.Trade.takingOne(d)
    if budgetSpent == budget and one == (d.fitOne or false) then
        return d
    end
    -- Money left for this deal: everything when the offer costs no more than the purse
    -- (the offer itself stays the whole one on the shelf). The spending limit is in `spendable`.
    local user = budget >= (offer.cost or 0) and math.huge or budget
    local qty, cost, used = 0, 0, {}
    for _, l in ipairs(lots) do
        local unit = l.unit or 0
        local take = unit > 0 and math.min(l.qty or 1, math.floor((user - cost) / unit)) or 0
        if one then
            take = math.min(take, 1 - qty)
        end
        if take < 1 then
            break
        end
        qty, cost = qty + take, cost + take * unit
        used[#used + 1] = { unit = unit, qty = take, auctionID = l.auctionID }
    end
    d.fitBudget, d.fitOne = budget, one
    d.qty, d.cost, d.lots = qty, cost, used
    -- maxUnit is the priciest unit of the affordable part: a deal that pays for the lots it buys.
    d.maxUnit = used[#used] and used[#used].unit or nil
    d.profit = qty * d.exit - cost
    d.roi = cost > 0 and d.profit / cost or 0
    d.short = qty < 1
    return d
end

-- What to try before buying a whole stack no merchant has paid this account for yet: "buy" one unit,
-- or "sell" one already in hand. The client's price has been right each time it was checked, but
-- item data also prices things merchants refuse, so this is a suggestion and Buy still takes it all.
function D.testBuy(d)
    if
        not d
        or not F.Trade.canTakeOne(d)
        or d.review
        or d.refused
        or (d.offer or d).qty < 2
        or F.AH.merchantPaid(d.id)
    then
        return nil
    end
    local p = F.Engine.char().positions[d.key]
    return (p and p.qty > 0 or F.Compat.itemCount(d.id, true) > 0) and "sell" or "buy"
end

-- The best deal the player can buy now (Buy next key): checked deals first, then by profit. Never one
-- the quick filter of the page on screen or the filters of Settings, Buying hide.
function D.best(mode)
    local wallet = F.Engine.wallet()
    local filter = viewFilter(mode, true)
    local allowed = not mode and D.view and F.DealAll.buyFilter(D.view)
    local only = F.Engine.screen().onlyDeals
    for _, entry in ipairs(D.list) do
        local d = viewed(entry, mode, filter)
        if d and (not only or only[d.key]) and D.listsKind(entry, mode or D.view) and (not allowed or allowed(d)) then
            D.fitWallet(d)
            if d.cost <= wallet and not d.short and not d.over and not F.Trade.overLimit(d.cost) then
                return d
            end
        end
    end
end

local function precise()
    return GetTime and GetTime() or clock()
end

local function deferred(batch, key)
    if batch and batch.live and (key and batch.live[key] or not key and next(batch.live)) then
        return true
    end
    if batch and batch.retryOnly then
        return false
    end
    local first = batch and (batch.nextFirst or batch.pre and batch.pre.first)
    return first and (not key or (batch.keySet[key] or 0) >= first and not (batch.promoted and batch.promoted[key]))
end

function D.pending(key)
    if D.search and (key and D.search.key == key or not key and D.search.source == "manual") then
        return true
    end
    if key and D.queued[key] or not key and #D.requests > 0 then
        return true
    end
    if deferred(D.batch, key) or key and D.batch and D.batch.active and D.batch.pending and D.batch.pending[key] then
        return true
    end
    -- Called every frame: no table is made for a missing queue (outside the auction house).
    local checks = F.Trade.checkQueue
    if checks then
        for i = checks.head or 1, #checks do
            if not key or checks[i] == key then
                return true
            end
        end
    end
    -- Keep a dropped/timed-out background check visible as pending until its bounded retry
    -- runs; callers must distinguish it from a key that has never been checked.
    if D.backgroundRetry and (not key or D.backgroundRetry.key == key) then
        return true
    end
    return false
end

local function addCallback(r, callback, identity)
    if not callback then
        return
    end
    identity = identity or callback
    for _, cb in ipairs(r.callbacks) do
        if cb.identity == identity then
            return
        end
    end
    r.callbacks[#r.callbacks + 1] = { run = callback, identity = identity }
end

-- Pacing and priority are independent: a click can promote an already queued fast batch.
local function priority(r)
    return r.priority or (r.source ~= "manual" and 2 or r.fast and 1 or 0)
end

local function sendQuery(r, channel, fn, ...)
    local owner = r.bids and "bids" or r.listings and "listings" or r.fast and "batch" or r.source or "manual"
    local lease = F.AH.claimQuery(r, channel, owner, priority(r))
    if channel == "exact" then
        local market = F.db.markets[lease.scope]
        local h = market and market.history and market.history[r.key]
        if type(h) == "table" then
            lease.history = F.Data.acquire(h, "exact")
        end
    end
    r.pageState = nil
    local ok, sent = pcall(fn, ...)
    if not ok or sent == false then
        if r.queryLease == lease then
            F.AH.releaseQuery(r)
        end
        return false
    end
    return true
end

-- The player's own click (r.click: asked or promoted while Engine.interacting, half a second after a
-- button, a row or a key binding). Only such a request goes while a full scan waits for its answer:
-- the preparation on Buy hover and the frame step of Buy first ask with the same priority
-- without a click, and their searches kept the scan's answer from coming.
local function isClick(r)
    return r.click and priority(r) == 0 or false
end

function D.foreground()
    if D.search and priority(D.search) == 0 then
        return D.search, true
    end
    local first = D.requests[1]
    if first and priority(first) == 0 then
        return first, false
    end
end

-- Whether such a search holds the way or takes it as soon as it is free. One that waits behind a full scan
-- (isClick) sends nothing until the scan has its answer.
function D.asking()
    local r = D.foreground()
    return r ~= nil and (isClick(r) or not (F.Scan.blocking() or F.Scan.wanted))
end

function D.checkProgress(key)
    if not key then
        return nil, 0
    end
    local r = D.search and D.search.key == key and D.search or D.queued[key]
    if not r then
        return D.pending(key) and "queued" or nil, 0
    end
    local now = precise()
    local elapsed = math.max(0, math.floor(now - (r.selectedAt or r.createdAt or now)))
    if r ~= D.search then
        return "queued", elapsed
    end
    if r.phase == "browse" or r.phase == "prices" then
        return "browse", elapsed
    end
    local pages = (r.phase == "keys" and r.keyPages or r.pages) or 0
    if r.waitPage or pages > 0 then
        return "pages", elapsed, pages + (r.waitPage and 2 or 1)
    end
    if r.phase == "keys" and r.keys and #r.keys > 1 then
        return "versions", elapsed, r.keyIndex, #r.keys
    end
    return "checking...", elapsed
end

local function before(r, other, ahead)
    local p, q = priority(r), priority(other)
    return p < q or p == q and (r == selection or ahead and other ~= selection)
end

local function queueRequest(r, ahead)
    local pos = #D.requests + 1
    local last = D.requests[#D.requests]
    if last and before(r, last, ahead) then
        for i, queued in ipairs(D.requests) do
            if before(r, queued, ahead) then
                pos = i
                break
            end
        end
    end
    table.insert(D.requests, pos, r)
    D.queued[r.key] = r
end

-- Only unsent gear steps may be parked. Removing an on-the-wire request is not cancellation.
local function parkSearch()
    local s = D.search
    if s and s.waitKey then
        F.AH.releaseQuery(s)
        D.search = nil
        queueRequest(s, true)
        return true
    end
    return false
end

local function newRequest(key, callback, source, identity, fast, inspect)
    local item = inspect and { id = inspect.version.itemID, kind = "gear", name = "" } or U.parseKey(key)
    if not item then
        return nil
    end
    local now = precise()
    local r = { key = key, item = item, source = source or "manual", callbacks = {}, readyAt = now, fast = fast }
    r.createdAt, r.inspect = now, inspect
    r.priority = priority(r)
    r.dealPages = source == "sniper"
    addCallback(r, callback, identity)
    return r
end

-- Waits that are only the normal pace of the queue: counted in the statistics, not traced each time.
local PACING = { another_search = true, gap = true }

-- Why request `r` is held back now (nil: it goes). The time of each reason adds up on the request
-- (r.held, seconds) and in the statistics (wait.<reason>.s); a change of reason is traced.
local function noteHeld(r, why, now)
    if r.heldWhy == why then
        return
    end
    if r.heldWhy and r.heldSince then
        local spent = now - r.heldSince
        r.held = r.held or {}
        r.held[r.heldWhy] = (r.held[r.heldWhy] or 0) + spent
        F.Log.stat("wait." .. r.heldWhy .. ".s", spent)
    end
    r.heldWhy, r.heldSince = why, why and now or nil
    if why and not PACING[why] then
        F.Log.trace("search.held", "%s %s", r.key, why)
    end
end

-- The reasons a request waited, longest first: "throttle 3.2s, full_scan 1.0s".
local function heldText(r)
    local list = {}
    for why, spent in pairs(r.held or {}) do
        list[#list + 1] = { why = why, spent = spent }
    end
    table.sort(list, function(a, b)
        return a.spent > b.spent
    end)
    local out = {}
    for i, h in ipairs(list) do
        if i > 4 then
            break
        end
        out[#out + 1] = string.format("%s %.1fs", h.why, h.spent)
    end
    return #out > 0 and table.concat(out, ", ") or "-"
end

-- The end of a request in the trace and the statistics: how long from asked to answered, from the
-- first message sent, what it waited for, its phase and versions.
local function traceEnd(r, rows, complete)
    if not F.Log.tracing() then
        return
    end
    local now = precise()
    noteHeld(r, nil, now)
    local total = now - (r.createdAt or now)
    local answer = r.sentAt and now - r.sentAt or 0
    local outcome = rows == nil and "failed" or complete and "complete" or "partial"
    local kind = priority(r) == 0 and "click" or priority(r) == 1 and "batch" or "background"
    F.Log.stat("search." .. kind .. ".s", total)
    F.Log.stat("search.answer.s", answer)
    local why = string.format(
        "%s, %s, %.1fs after sending, phase %s, versions %d, sent %d, waited: %s",
        outcome,
        kind,
        answer,
        tostring(r.phase or "plain"),
        r.keys and #r.keys or 0,
        r.attempts or 0,
        heldText(r)
    )
    F.Log.trace("search.end", "%s %.2fs %s, rows %d", r.key, total, why, rows and #rows or 0)
    local slow = kind == "batch" and answer or total
    if slow >= D.SLOW_SEARCH then
        F.Log.slow(slow * 1000, r.key, why)
    end
end

local sharedVerification
local function completeRequest(r, rows, complete)
    if not r or r.completed then
        return
    end
    F.AH.releaseQuery(r)
    r.pageState, r.completed = nil, true
    if selection == r then
        selection = nil
        -- A failed check and a review row need to leave "checking..." as promptly
        -- as a verified deal, even during a background batch.
        if not D.clearing then
            F.Engine.urgent = true
        end
    end
    if not D.clearing then
        traceEnd(r, rows, complete)
    end
    -- Gear: the item-key versions searched, for callbacks that read each of them (bids). Kept
    -- apart from the arguments: callbacks such as D.verifyCallback take a 4th argument of their own.
    -- The keys the answer was read under: the exact key of a plain search answered under it, the
    -- versions of the search that answered a request from its sweep (r.readKeys).
    local previousVersions, previous = D.versions, sharedVerification
    D.versions = r.readKeys or r.keys
    sharedVerification = (r.readAt or r.callbacks and #r.callbacks > 1) and { key = r.key, rows = rows, at = r.readAt }
        or nil
    for _, cb in ipairs(r.callbacks or {}) do
        local ok, err = pcall(cb.run, r.key, rows, complete)
        if not ok then
            F.Engine.report(err)
        end
    end
    D.versions, sharedVerification = previousVersions, previous
end

local function batchHeld(r, paused)
    local batch = D.batch
    local owned = F.Trade.checkingOwned
    return priority(r) > 0
        and not (owned and owned[r.key])
        and batch
        and batch.keySet
        and batch.keySet[r.key]
        and (paused or paused == nil and D.batchPaused())
end

-- A batch from another page stays queued while Selling is open. Its paused head
-- must not hold this page's own checks behind it; retain FIFO among runnable work.
-- `clicks`: a full scan waits for its answer, only the player's clicks may go.
local function nextRequest(clicks)
    local paused
    for i, r in ipairs(D.requests) do
        if priority(r) == 0 then
            if not clicks or isClick(r) then
                return r, i
            end
        elseif clicks then
            break
        else
            if paused == nil then
                paused = D.batchPaused()
            end
            if not paused or not batchHeld(r, true) then
                return r, i
            end
        end
    end
end

-- Whether the background rests for the player's click, so whatever still holds the way is over in a
-- moment and nothing follows it: a hold (D.buyHolding), or the pointer over a Selling page with no
-- search of that page to do.
function D.resting()
    if D.buyHolding() then
        return true
    end
    local batch = D.batch
    return D.sellHolding() and not (batch and batch.active and not D.batchPaused()) and not nextRequest()
end

-- A browse of ours that ended without its answer (dropped, timed out, stopped) may still be
-- answered, and that answer would be read as the answer to the next gear search. It is noted with
-- its item (F.AH.droppedBrowse): a search of the same item sends the same browse, so the late answer
-- is as good as its own (a dropped browse's retry was never complete before).
local function browseLeft(s)
    local left, now = F.AH.droppedBrowse, clock()
    if left and left.id ~= s.item.id and now - left.at < F.AH.FOREIGN_WAIT then
        -- Answers of two items may be on the way: the older one is foreign to both.
        F.AH.foreignAt = math.max(F.AH.foreignAt or 0, left.at)
    end
    F.AH.droppedBrowse = { id = s.item.id, at = now }
end

-- A browse sent now may get somebody else's answer: a browse of another addon, or of ours for
-- another item, a moment ago.
local function browseForeign(id)
    local left = F.AH.droppedBrowse
    if left and left.id ~= id and clock() - left.at < F.AH.FOREIGN_WAIT then
        return true
    end
    return F.AH.foreignRecent()
end

local function closePre()
    local pre = D.pre
    F.AH.releaseQuery(pre)
    if pre and not pre.full and not pre.failed then
        F.AH.foreignAt = clock()
    end
    D.pre = nil
end

local nextGearKey -- below: the next version of a gear search
local keepVersions -- below: the versions of a gear search worth reading

-- Check all asks the versions' prices of the gear items waiting in one query, not one an item: each
-- query costs a turn of the server's throttle (half a second and more). An answer stands for
-- D.VERSION_FRESH seconds, for the versions it asked about.
D.VERSION_FRESH = 15
D.VERSION_KEYS = 40 -- versions in one query, few enough for one page of answer
D.versionSeen = {} -- id -> { at, scope, asked = { "level:suffix" }, prices }

local function versionName(k)
    return (k.itemLevel or 0) .. ":" .. (k.itemSuffix or 0)
end

local function forgetBatchItem(id)
    local batch = D.batch
    if not id or not batch or not batch.active then
        return
    end
    if batch.versions then
        batch.versions[id] = nil
    end
    if batch.prices then
        batch.prices[id] = nil
    end
    D.versionSeen[id] = nil
    if batch.sweeps and batch.gearByID then
        for _, i in ipairs(batch.gearByID[id] or {}) do
            batch.sweeps[batch.keys[i]] = nil
        end
    end
end

-- The prices known for every one of `keys`, or nil.
local function seenPrices(id, keys)
    local batch = D.batch
    if not (batch and batch.active) then
        return nil
    end
    local found = batch.prices and batch.prices[id]
    if found and clock() - found.at < D.VERSION_FRESH and found.scope == F.Engine.scope() then
        local prices = found.prices
        for _, k in ipairs(keys) do
            if (k.itemSuffix or 0) == 0 and not F.AH.levelOf(k) or not prices[versionName(k)] then
                prices = nil
                break
            end
        end
        if prices then
            return prices
        end
    end
    local seen = D.versionSeen[id]
    if not seen or seen.scope ~= F.Engine.scope() or clock() - seen.at >= D.VERSION_FRESH then
        return nil
    end
    for _, k in ipairs(keys) do
        if not seen.asked[versionName(k)] then
            return nil
        end
    end
    return seen.prices
end

-- The keys to ask for request `r` and, in a Check all, for the gear waiting behind it. Returns the
-- keys and, by item ID, the versions among them.
local function versionQuery(r, keys)
    local query, asked = {}, {}
    local function add(id, list)
        asked[id] = asked[id] or {}
        for _, k in ipairs(list) do
            if not asked[id][versionName(k)] then
                asked[id][versionName(k)] = true
                query[#query + 1] = k
            end
        end
    end
    add(r.item.id, keys)
    local batch = D.batch
    local pos = batch and batch.active and batch.keySet and batch.keySet[r.key]
    if not pos then
        return query, asked
    end
    local last = batch.nextFirst and batch.nextFirst - 1 or batch.total
    for i = pos + 1, math.min(last, pos + D.VERSION_KEYS) do
        if #query + D.VERSION_QUERY > D.VERSION_KEYS then
            break
        end
        local item = batch.items[i]
        local list = item
            and item.kind ~= "commodity"
            and not (batch.promoted and batch.promoted[batch.keys[i]])
            and F.AH.cachedKeys(item)
        if list and #list >= D.VERSION_QUERY and #query + #list <= D.VERSION_KEYS and not seenPrices(item.id, list) then
            add(item.id, list)
        end
    end
    return query, asked
end

local function rememberVersions(s, rows)
    if s.foreign or not F.AH.browseFull() then
        return
    end
    local current, index = nil, {}
    for id, asked in pairs(s.asked or {}) do
        local prices = F.AH.versionPrices(id, rows, index)
        for name in pairs(prices) do
            if not asked[name] and (s.dealCheck or name:match(":0$")) then
                prices = {}
                break
            end
        end
        if id == s.item.id then
            current = prices
        end
        if next(prices) ~= nil then
            D.versionSeen[id] = { at = clock(), scope = F.Engine.scope(), asked = asked, prices = prices }
        end
    end
    return current
end

-- Why request `r` cannot be sent now, or nil. The order is the order the gates are asked in: the
-- throttle last (AH.ready lets one message through a stuck throttle).
local function refusal(r, now)
    if D.clearing then
        return "clearing"
    elseif D.search then
        return "another_search"
    elseif D.pre and priority(r) > 0 then
        return "pre_query"
    elseif (priority(r) > 0 or r.selectedAt and r ~= selection) and D.buyHolding(r.key) then
        return "buy_hold"
    elseif not F.AH.isOpen() then
        return "ah_closed"
    elseif F.Trade.busy() then
        return "trade_busy"
    elseif F.Trade.postingNow() then
        return "posting"
    elseif F.Sniper.inFlight() then
        return "sniper"
    elseif F.Shopping.lookup and F.Shopping.lookup.sent then
        return "lookup"
    -- A full scan waits for its answer: only the player's own clicks go meanwhile.
    elseif F.Scan.blocking() and not isClick(r) then
        return "full_scan"
    elseif batchHeld(r) then
        return "batch_paused"
    -- The game's own Buy or Sell page is shown: what it shows is not replaced.
    elseif priority(r) > 0 and F.AH.nativeShown and F.AH.nativeShown() then
        return "native_page"
    -- The server's throttle paces the searches (as in Auctionator). D.GAP only keeps answers
    -- that come inside the call from sending every queued search in one frame. D.snipe
    -- separately paces new browse candidates.
    elseif now - (D.lastRequest or -10) < ((priority(r) >= 2 and not r.fast) and 1 or D.GAP) then
        return "gap"
    elseif #D.sent - sentFirst + 1 >= D.PER_MINUTE then
        return "per_minute"
    elseif not F.AH.ready() then
        return "throttle"
    end
end

local function searchFeedback(r, finished)
    if r.source == "sniper" and not r.selectedAt and not F.Shopping.saved(r.key) then
        local screen = F.Engine.screen()
        if
            screen.section == "deals"
            and not screen.simple
            and not screen.selected
            and not screen.buyHoverKey
            and not F.Trade.run
            and not D.get(r.key, "all")
        then
            local reviewed = false
            for _, mode in ipairs(D.REVIEW_MODES) do
                local rows = reviewRows(mode)
                if rows and rows[r.key] then
                    reviewed = true
                    break
                end
            end
            if not reviewed then
                return
            end
        end
    end
    if finished then
        local previous = F.Engine.prices
        F.Engine.changed()
        F.Crafting.pricesPublished(previous)
    else
        F.Engine.dirty = true
    end
end

local function startRequest(r, index)
    local now = precise()
    while D.sent[sentFirst] and now - D.sent[sentFirst] >= 60 do
        D.sent[sentFirst] = false
        sentFirst = sentFirst + 1
    end
    if sentFirst > D.PER_MINUTE or sentFirst > #D.sent then
        local n = 0
        for i = sentFirst, #D.sent do
            n = n + 1
            D.sent[n] = D.sent[i]
        end
        for i = #D.sent, n + 1, -1 do
            D.sent[i] = nil
        end
        sentFirst = 1
    end
    local batch = D.batch
    local saved = batch and batch.sweeps and batch.sweeps[r.key]
    if saved and index and not D.search and not batchHeld(r) then
        batch.sweeps[r.key] = nil
        local age = clock() - saved.at
        if
            priority(r) == 1
            and r.dealCheck
            and not r.listings
            and not r.inspect
            and batch.pending[r.key]
            and saved.scope == F.Engine.scope()
            and age >= 0
            and age < D.VERSION_FRESH
        then
            batch.reused = (batch.reused or 0) + 1
            table.remove(D.requests, index)
            D.queued[r.key] = nil
            r.readKeys, r.readAt = saved.keys, saved.at
            completeRequest(r, saved.rows, true)
            return true
        end
    end
    local why = refusal(r, now)
    if why then
        noteHeld(r, why, now)
        return false
    end
    if D.pre then
        if not D.pre.full then
            D.pre.interrupted = D.pre.batch and D.pre.batch.bulk and not D.pre.foreign
            D.pre.foreign = true
        end
        closePre()
    end
    -- An item the client has no auction house data for yet: asked for, and the search waits up to
    -- two seconds for it (the server often ignores the search of such an item).
    -- Ordinary items (including recipes) can carry nonzero key levels too. Reuse the
    -- server's owned/browse key instead of first waiting for an ignored zero-level query.
    local cached, every
    if r.inspect then
        cached = { r.inspect.version }
    elseif r.item.kind ~= "commodity" and F.AH.cachedKeys then
        cached, every = F.AH.cachedKeys(r.item)
    end
    local plain = not (cached or r.item.kind == "gear" or D.byName[r.item.id] or r.browseAgain)
    local byName = not plain and not cached and F.AH.canSearchGear()
    if
        not plain
        and not cached
        and r.fast
        and D.batch
        and D.batch.active
        and D.batch.bulk
        and browseForeign(r.item.id)
    then
        noteHeld(r, "foreign_browse", now)
        return false
    end
    if (cached or plain) and F.AH.keyInfoReady and not F.AH.keyInfoReady(r.item, cached and cached[1]) then
        -- Kept per item, not per request: an automatic check or a sniper candidate is a new request
        -- at every try, and its wait never ran out (nothing behind it was ever checked).
        local pendingInfo = priority(r) == 1 and batch and batch.infoAt and batch.infoAt[r.key]
        local since = D.infoSince[r.key] or pendingInfo or now
        D.infoSince[r.key] = since
        -- Some ordinary items (recipes and quest items included) have no
        -- zero-level key. Resolve the real key immediately if we know the name.
        if r == selection and plain and r.item.kind == "item" and F.AH.canSearchGear() and U.itemInfo(r.item.id) then
            byName = true
        elseif now - since < 2 then
            noteHeld(r, "item_info", now)
            return false
        end
    end
    D.infoSince[r.key] = nil
    noteHeld(r, nil, now)
    if index then
        table.remove(D.requests, index)
        D.queued[r.key] = nil
    end
    if r.waitKey then
        D.search, r.waitKey, r.at, r.budgetAt = r, nil, clock(), now
        if not sendQuery(r, "exact", F.AH.searchKey, r.keys[r.keyIndex], r.inspect) then
            D.search = nil
            completeRequest(r, nil, false)
        end
        searchFeedback(r)
        return true
    end
    -- Cached answers and dropped-message events may fire inside the API call.
    r.at, r.pages, r.budgetAt, r.readKeys = clock(), 0, now, nil
    r.waitPage, r.pruned, r.limited, r.ownSkipped, r.resent = nil, nil, nil, nil, nil
    r.sharedIDs, r.hasBids, r.reused, r.readAt = nil, nil, nil, nil
    D.search, D.lastRequest = r, now
    if r == selection and not r.sentAt then
        F.Engine.urgent = true
    end
    D.sent[#D.sent + 1] = now
    r.attempts = (r.attempts or 0) + 1
    r.sentAt = r.sentAt or now
    F.Log.trace(
        "search.start",
        "%s source %s, priority %d, try %d, queued %.2fs",
        r.key,
        tostring(r.source),
        priority(r),
        r.attempts,
        now - (r.createdAt or now)
    )
    local ok
    -- Gear, and items whose plain search got no answer, are searched by name: a browse lists their
    -- exact item keys, then each key is searched.
    if cached then
        -- Its versions are known from an earlier browse: they are searched straight away.
        r.phase, r.keys, r.keyIndex, r.found, r.foundIDs, r.allComplete = "keys", cached, 0, {}, {}, true
        r.cached = not (r.inspect or r.item.level or r.item.battlePetSpeciesID)
        r.every, r.shared = every and r.item.kind == "gear", {}
        -- Many versions: their prices first, in one query, and only the versions listed are read
        -- (a deal check: only those within its reach). A ring of 35 versions took 25 s of My
        -- auctions' Check prices, one version after another, all but one of them empty.
        if not r.inspect and #cached >= D.VERSION_QUERY and not (r.dealCheck and not D.get(r.key)) then
            local known = not r.listings and seenPrices(r.item.id, cached)
            if known then
                r.foreign = nil
                keepVersions(r, known)
            else
                r.phase, r.foreign = "prices", browseForeign(r.item.id)
                F.Sniper.yield()
                local query
                query, r.asked = versionQuery(r, cached)
                if sendQuery(r, "browse", F.AH.searchVersions, query) then
                    searchFeedback(r)
                    return true
                end
                r.phase = "keys"
            end
        end
        nextGearKey(r)
        searchFeedback(r)
        return true
    end
    if byName then
        -- Gear: a browse by name first (its item-key versions), then each version (see AH.lua).
        r.phase, r.keys, r.keyIndex, r.found, r.foundIDs, r.allComplete = "browse", nil, 0, {}, {}, true
        r.cached = nil
        -- A browse somebody else sent just before may answer in place of this one.
        r.foreign = browseForeign(r.item.id)
        F.Sniper.yield()
        ok = sendQuery(r, "browse", F.AH.gearBrowse, r.item)
    else
        r.phase = nil
        ok = sendQuery(r, "exact", F.AH.search, r.item)
    end
    if not ok and D.search == r then
        D.search = nil
        D.sent[#D.sent] = nil -- the API refused it: nothing was sent
        if r.fast or (r.attempts or 0) >= 3 then
            completeRequest(r, nil, false)
            searchFeedback(r, true)
            return true
        end
        if index then
            table.insert(D.requests, index, r)
            D.queued[r.key] = r
        end
        return false
    end
    searchFeedback(r)
    return true
end

-- Immediate API, retained for background work and callers that need a started/not-started answer.
function D.request(key, callback, source, fast)
    if D.pending() then
        return false
    end
    local r = newRequest(key, callback, source, nil, fast)
    return r and startRequest(r) or false
end

local function promote(batch, r)
    batch.promoted = batch.promoted or {}
    batch.promoted[r.key] = true
    if batch.live then
        batch.live[r.key] = nil
    end
    r.priority, r.source = math.min(priority(r), 1), "manual"
    batch.send(r.key, nil, nil, r)
end

-- Manual requests are accepted even while throttled or another search is in flight. A repeated
-- key shares that query; each distinct callback is retained and completed once.
-- `ahead`: before the other requests of its priority (a batch's second try of an item).
function D.enqueue(key, callback, identity, fast, ahead, inspect, purpose)
    local listings = purpose == true or purpose == "listings" or purpose == "bids"
    local dealCheck = purpose == "batch"
    local dealPages = dealCheck or purpose == "verify" or purpose == "selection"
    if D.clearing or not F.AH.isOpen() then
        return false
    end
    local r
    if D.search and D.search.key == key then
        r = D.search
    else
        r = D.queued[key]
    end
    local background = D.backgroundRetry
    if background and background.key == key then
        D.backgroundRetry = nil
        if r then
            for _, cb in ipairs(background.callbacks) do
                addCallback(r, cb.run, cb.identity)
            end
        else
            r = background
        end
    end
    if not fast and D.batch and D.batch.active then
        local item = r and r.item or not inspect and U.parseKey(key)
        forgetBatchItem(item and item.id)
    end
    if r then
        r.priority = math.min(priority(r), fast and 1 or 0)
        if
            (listings and not r.listings and (r.pruned or r.limited))
            or (not dealCheck and (r.reused or r.dealCheck and r.pruned))
            or (not dealPages and r.dealPages and r.limited)
        then
            r.restartListings = true
        end
        r.listings = r.listings or listings
        r.source = "manual"
        r.fast = r.fast or fast
        r.dealCheck = r.dealCheck and dealCheck
        r.dealPages = r.dealPages and dealPages
        -- Only a single check asked by a click marks it (not Check all's, which a click starts too).
        r.click = r.click or not fast and F.Engine.interacting()
        addCallback(r, callback, identity)
    else
        r = newRequest(key, callback, "manual", identity, fast, inspect)
        if not r then
            return false
        end
        r.listings, r.dealCheck, r.dealPages = listings, dealCheck, dealPages
        r.click = not fast and F.Engine.interacting()
    end
    if purpose == "bids" then
        r.bids = true
    end
    if purpose == "selection" then
        selection, r.selectedAt = r, precise()
    end
    if D.search == r then
        if r.queryLease then
            r.queryLease.priority = priority(r)
        end
        searchFeedback(r)
        return true
    end
    if D.queued[key] then
        for i, queued in ipairs(D.requests) do
            if queued == r then
                table.remove(D.requests, i)
                break
            end
        end
    end
    if D.search and before(r, D.search) then
        parkSearch()
    end
    local batch = D.batch
    if not fast and batch and batch.passive and batch.passive[key] then
        batch.passive[key]()
        promote(batch, r)
    elseif not fast and deferred(batch, key) then
        promote(batch, r)
    end
    queueRequest(r, ahead)
    if D.requests[1] == r and precise() >= r.readyAt then
        startRequest(r, 1)
    end
    searchFeedback(r)
    return true
end

-- A Buy row with an unknown ending needs the actual links. Keep its one
-- read in the normal manual queue under a non-tradable key, separate from
-- every deal, order, cached sweep and price verification.
function D.inspectVersion(version, callback, spec)
    local low, high = spec and spec.minLevel or 0, spec and spec.maxLevel or 0
    local key = "browse:" .. version.itemID .. ":" .. (version.itemLevel or 0) .. ":" .. (version.itemSuffix or 0)
    -- Different ranges can return different links for the very same key.
    local inspect = { version = version, minLevel = low, maxLevel = high }
    return D.enqueue(key .. ":" .. low .. ":" .. high, callback, nil, nil, nil, inspect)
end

local function finishSearch(rows, complete)
    local s = D.search
    F.AH.releaseQuery(s)
    s.pageState = nil
    D.search = nil
    if s.restartListings and not D.clearing and F.AH.isOpen() then
        s.restartListings, s.waitKey, s.waitPage, s.waited = nil, nil, nil, 0
        s.readyAt = precise()
        queueRequest(s, true)
    else
        completeRequest(s, rows, complete)
    end
    searchFeedback(s, true)
end

-- WoW Forever never answers a search of an item no other player sells. A search with no answer of
-- an item the player has listed, that the last full scan (up to D.ALONE_AGE old) saw no other
-- seller of and no check since saw one of, is that case: answered with no lots, its item-key
-- versions kept. Before, each such check waited for nothing, forgot the versions (the next check
-- browsed again) and was sent a second time. A lost reply looks the same, so D.silentKey marks the
-- answer and My auctions says that it rests on the scan. Without a lot of the player's own the
-- silence proves nothing (a slow answer, a lot listed after the scan): deals were removed for it.
D.ALONE_AGE = 2 * 3600
local function onlyYours(key)
    local T = F.Trade
    if not T.alone(key, D.ALONE_AGE) then
        return false
    end
    local listed = false
    for _, a in ipairs(T.owned or {}) do
        if a.key == key and not a.sold then
            listed = true
            break
        end
    end
    -- Another seller seen after the scan: a deal checked since, or a price check since with lots.
    local last = F.Scan.last
    local since = last and last.at or 0
    local d = D.get(key)
    local check = T.prices and T.prices[key]
    return listed
        and not (d and (d.verified or 0) >= since)
        and not (check and (check.at or 0) >= since and type(check.rows) == "table" and #check.rows > 0)
end
D.onlyYours = onlyYours

local function routeLimit(route, shopping)
    if route.mode == "shop" then
        return shopping and shopping.max or route.shopMax, true
    end
    return route.exit, false
end

local function dealExit(key, deal)
    local d = deal or D.get(key, "all")
    if not d then
        return
    end
    local shopping = F.Shopping.entry(key)
    local limit, inclusive = shopping and shopping.max, true
    for route in D.eachRoute(d) do
        local price, shop = routeLimit(route, shopping)
        if not U.finite(price) or price <= 0 then
            return
        end
        if not limit or price > limit then
            limit, inclusive = price, shop
        elseif shop and price == limit then
            inclusive = true
        end
    end
    return limit, inclusive
end

local function cheaper(a, b)
    return a.unit < b.unit
end

local function timeoutSearch(s)
    F.Log.trace(
        "search.timeout",
        "%s phase %s, version %d of %d, waited %.1fs",
        s.key,
        tostring(s.phase or "plain"),
        s.keyIndex or 0,
        s.keys and #s.keys or 0,
        s.waited or 0
    )
    if s.phase == "browse" or s.phase == "prices" then
        browseLeft(s) -- its late browse reply must not certify the next item
    end
    -- Gear: the lots of the versions answered so far are kept. They prove another seller, but the
    -- versions without an answer may hold cheaper lots: not a complete list.
    local found = s.phase == "keys" and #s.found > 0 and s.found
    if not found and not s.waitPage and not s.listings and onlyYours(s.key) then
        D.silentKey = s.key
        finishSearch({}, true)
        D.silentKey = nil
        return
    end
    if s.cached then
        F.AH.forgetKeys(s.item.id)
    end
    if found then
        table.sort(found, cheaper)
        finishSearch(found, false)
        return
    end
    -- The server never answered (not dropped, not an error): a bag check takes it as nobody
    -- selling the item and does not send it again (startBatch).
    D.silentKey = s.key
    finishSearch(nil, false)
    D.silentKey = nil
end

-- The next item-key version of a gear search, or the end of it with every version's rows.
local function appendGear(s, rows, key)
    for _, row in ipairs(rows) do
        if not row.auctionID or not s.foundIDs[row.auctionID] then
            if row.auctionID then
                s.foundIDs[row.auctionID] = true
            end
            row.searchKey = key
            s.found[#s.found + 1] = row
        end
    end
end

local function versionCache(s, create)
    local batch, id = D.batch, s.item.id
    local siblings = batch and batch.active and batch.gearByID and batch.gearByID[id]
    if
        not (siblings and siblings[2] and s.dealCheck and priority(s) == 1 and batch.pending[s.key])
        or s.foreign
        or s.inspect
        or s.listings
        or s.restartListings
    then
        return
    end
    if create then
        batch.versions = batch.versions or {}
        batch.versions[id] = batch.versions[id] or {}
    end
    return batch.versions and batch.versions[id]
end

local function reuseVersion(s, key)
    local cache = versionCache(s)
    local name = versionName(key)
    local saved = cache and cache[name]
    if not saved then
        return false
    end
    local age = clock() - saved.at
    local latest = D.versionSeen[s.item.id]
    local pre = D.batch.prices and D.batch.prices[s.item.id]
    if
        saved.scope ~= F.Engine.scope()
        or age < 0
        or age >= D.VERSION_FRESH
        or latest and latest.at > saved.at
        or pre and pre.at > saved.at
    then
        cache[name] = nil
        return false
    end
    local rows = saved.byName[s.item.name]
    if not rows or not rows[1] then
        return false
    end
    appendGear(s, rows, key)
    s.readAt = math.min(s.readAt or saved.at, saved.at)
    s.reused, s.every = true, false
    D.batch.reused = (D.batch.reused or 0) + 1
    return true
end

function nextGearKey(s)
    F.AH.releaseQuery(s)
    s.pageState = nil
    s.keyIndex, s.keyPages, s.keyRows = s.keyIndex + 1, 0, nil
    local key = s.keys[s.keyIndex]
    while key and reuseVersion(s, key) do
        s.keyIndex = s.keyIndex + 1
        key = s.keys[s.keyIndex]
    end
    if not key then
        if #s.found == 0 and s.pruned and not s.ownSkipped then
            -- No version holds a lot within the deal's reach: the deal's lot is gone.
            finishSearch({}, s.allComplete)
            return
        end
        if #s.found == 0 and (s.cached or s.ownSkipped) and not (s.listings and s.allComplete and not s.ownSkipped) then
            -- None of the remembered versions is listed now: the ending may have moved to a new
            -- version. Unknown for now; the next check browses again. A version passed over for the
            -- player's own lot proves nothing without another seller's lot found elsewhere.
            if s.cached then
                F.AH.forgetKeys(s.item.id)
                if s.selectedAt and not s.ownSkipped and not s.browseAgain and F.AH.canSearchGear() then
                    -- The player waits for this one: browsed again at once, in the same check. Left to
                    -- the next automatic check, the row stood without a price and then vanished.
                    s.browseAgain, s.waitKey, s.waitPage, s.waited = true, nil, nil, 0
                    s.readyAt = precise()
                    D.search = nil
                    queueRequest(s, true)
                    return
                end
            end
            finishSearch(nil, false)
            return
        end
        table.sort(s.found, function(a, b)
            return a.unit < b.unit
        end)
        local shared = s.every and s.allComplete and s.shared
        if
            not shared
            and s.allComplete
            and s.dealCheck
            and not s.limited
            and not s.reused
            and not s.pruned
            and not s.ownSkipped
            and not s.item.level
            and s.item.name
            and s.item.name ~= ""
            and s.found[1]
        then
            shared = { [s.item.name] = s.found }
        end
        finishSearch(s.found, s.allComplete)
        if shared and not s.restartListings then
            D.shareSweep(s.item.id, s.key, shared, s.keys, s.readAt)
        end
        return
    end
    -- Yield between versions: the next frame can serve a new click or purchase first.
    s.phase, s.at, s.waitKey = "keys", clock(), true
    if
        priority(s) == 0
        and (not selection or selection == s)
        and (isClick(s) or not F.Scan.blocking())
        and not F.Trade.busy()
        and F.AH.ready()
    then
        s.waitKey, s.budgetAt = nil, precise()
        if not sendQuery(s, "exact", F.AH.searchKey, key, s.inspect) then
            finishSearch(nil, false)
        end
    end
end

-- One search went through every version of a gear item, each read to its end: the queued checks
-- of the item's other endings are answered from those lots at once, without a search of their
-- own (Check all searched the same versions again for every ending of one item). An ending with
-- no lot there waits for its own search: the versions remembered may be out of date. `keys`: the
-- versions searched, where the answered requests' callbacks read them (D.versions, bids).
function D.shareSweep(id, done, shared, keys, readAt)
    local answered = {}
    local batch = D.batch
    local function collect(key, rows, r)
        local copy = {}
        for i, row in ipairs(rows) do
            copy[i] = row
        end
        table.sort(copy, cheaper)
        if r then
            answered[#answered + 1] = { r = r, rows = copy }
        else
            batch.sweeps = batch.sweeps or {}
            batch.sweeps[key] = { rows = copy, keys = keys, at = readAt or clock(), scope = F.Engine.scope() }
        end
    end
    for i = #D.requests, 1, -1 do
        local r = D.requests[i]
        if
            r.item.kind == "gear"
            and r.item.id == id
            and not r.item.level
            and r.key ~= done
            and not r.selectedAt
            and not r.waitKey
            and not r.inspect
            and not r.listings
        then
            local rows = shared[r.item.name]
            if rows and rows[1] then
                if priority(r) == 1 and batch and batch.active and batch.pending and batch.pending[r.key] then
                    collect(r.key, rows)
                else
                    table.remove(D.requests, i)
                    D.queued[r.key] = nil
                    collect(r.key, rows, r)
                end
            end
        end
    end
    local siblings = batch and batch.nextFirst and batch.gearByID and batch.gearByID[id]
    for _, i in ipairs(siblings or {}) do
        local key = batch.keys[i]
        local rows = not batch.items[i].level and shared[batch.items[i].name]
        if rows and rows[1] and key ~= done and deferred(batch, key) then
            collect(key, rows)
        end
    end
    for i = #answered, 1, -1 do
        local a = answered[i]
        a.r.readKeys, a.r.readAt = keys, readAt
        completeRequest(a.r, a.rows, true)
    end
    if answered[1] then
        F.Engine.changed()
    end
    return #answered
end

-- Browse results while a gear search waits for its versions. Returns true when they were its.
-- A gear search keeps only the versions listed in the browse answer (WoW Forever never answers
-- the search of a version nobody sells); a deal check only those that may hold a lot the deal is
-- decided by (D.VERSION_REACH), from the lowest price of each version. Nothing kept: nobody sells
-- the item now (a deal check: the deal's lot is gone). No price read (a foreign or partial
-- answer): all stay.
function keepVersions(s, known, rows)
    if s.item.kind == "commodity" or s.foreign or not (known or F.AH.browseFull()) then
        return
    end
    local limit = math.huge
    if s.dealCheck then
        local exit = dealExit(s.key)
        if not exit then
            return
        end
        limit = exit * D.VERSION_REACH
    end
    local prices = known or F.AH.versionPrices(s.item.id, rows)
    if next(prices) == nil then
        return
    end
    local kept = {}
    for _, k in ipairs(s.keys) do
        local p = prices[(k.itemLevel or 0) .. ":" .. (k.itemSuffix or 0)]
        if p and p <= limit then
            kept[#kept + 1] = k
        end
    end
    if #kept < #s.keys then
        F.Log.trace("search.versions", "%s %d of %d versions at or under %s", s.key, #kept, #s.keys, tostring(limit))
        s.keys, s.pruned, s.every = kept, true, false
    end
end

local function knownEmptyVersions(s, rejected)
    if not rejected or not rejected.unavailable or #rejected.unavailable ~= rejected.count or not s.asked then
        return false
    end
    for _, k in ipairs(rejected.unavailable) do
        if not s.asked[k.itemID] or not s.asked[k.itemID][versionName(k)] then
            return false
        end
    end
    return true
end

function D.onBrowse(rows, incomplete, rejected)
    local s = D.search
    if s and (s.phase == "browse" or s.phase == "prices") and not F.AH.ownsQuery(s) then
        finishSearch(nil, false)
        return false
    end
    if s and s.phase == "prices" then
        -- The answer to a deal check's query of its versions' prices: only the versions kept.
        s.phase = "keys"
        if not incomplete or rows and knownEmptyVersions(s, rejected) then
            keepVersions(s, rememberVersions(s, rows), rows)
        end
        nextGearKey(s)
        return true
    end
    if not s or s.phase ~= "browse" then
        return false
    end
    local bids = s.listings and rejected and rejected.bidOnly
    if incomplete and bids and #bids == rejected.count then
        s.hasBids = true
        for _, row in ipairs(bids) do
            F.AH.rememberKey(row.itemKey)
            if rows then
                rows[#rows + 1] = row
            end
        end
        incomplete = false
    end
    if incomplete then
        finishSearch(nil, false)
        return true
    end
    local keys, every = F.AH.gearKeys(s.item.id, s.item.name, rows)
    if not keys then
        if not s.foreign and s.pages < 3 and not F.Scan.blocking() and not F.AH.browseFull() then
            s.pages, s.at = s.pages + 1, clock()
            if pcall(F.AH.browseMore) then
                return true
            end
        end
        finishSearch(nil, false)
        return true
    end
    if #keys == 0 then
        -- A complete browse without the item: nobody sells it. Unknown after three pages, and
        -- unknown when somebody else sent a browse meanwhile (the answer may be theirs).
        if not s.foreign then
            finishSearch({}, true)
        else
            finishSearch(nil, false)
        end
        return true
    end
    s.keys, s.keyIndex = keys, 0
    s.every, s.shared = every and not s.foreign, {}
    if s.foreign then
        -- The versions may come from somebody else's browse: some may be missing, so the rows
        -- found cannot prove there is nothing cheaper.
        s.allComplete = false
    elseif not s.hasBids then
        keepVersions(s, nil, rows)
    end
    nextGearKey(s)
    return true
end

-- A query of Check all or of a gear search waits for its browse answer.
function D.browsing()
    local s = D.search
    return D.pre ~= nil or s ~= nil and (s.phase == "browse" or s.phase == "prices")
end

-- Somebody else sent a browse query (AH.hookBrowse): the answer a gear search waits for may be
-- theirs, so it can no longer prove that nobody sells the item.
function D.onForeignBrowse()
    local s = D.search
    if s and (s.phase == "browse" or s.phase == "prices") then
        s.foreign = true
    end
    if D.pre then
        D.pre.foreign = true
    end
end

local function morePre(pre)
    if
        D.foreground()
        or D.batchPaused()
        or F.Scan.blocking()
        or F.Trade.busy()
        or F.Trade.postingNow()
        or not F.AH.ready(true)
    then
        return
    end
    pre.more, pre.pages = nil, pre.pages + 1
    if not pcall(F.AH.browseMore) then
        pre.failed = true
    end
end

local function preWaiting(pre)
    if D.pre ~= pre or pre.full or pre.foreign or pre.failed or clock() - (pre.progressAt or pre.at) >= D.PRE_WAIT then
        return false
    end
    if pre.more then
        morePre(pre)
    end
    return D.pre == pre and not (pre.full or pre.foreign or pre.failed)
end

-- The answer of Check all's first query (D.PRE_IDS), page by page. Returns true when it was its.
local function usablePage(pre, invalid, rejected)
    if not invalid then
        return true
    end
    if not rejected or rejected.unknown then
        return false
    end
    if not pre.wide then
        for id in pairs(rejected.ids) do
            if not pre.idSet[id] then
                return false
            end
        end
    end
    return true
end

function D.onPreBrowse(rows, whole, incomplete, rejected)
    local pre = D.pre
    if not pre or pre.full or pre.failed then
        return false
    end
    if not F.AH.ownsQuery(pre) then
        pre.foreign = true
        return false
    end
    if not usablePage(pre, incomplete, rejected) then
        pre.foreign, pre.reason = true, "unidentified row"
        return true
    end
    local previous = pre.count or 0
    local added = (rows and #rows or 0) + (rejected and rejected.count or 0)
    local full = F.AH.browseFull()
    if not rows or full and not whole then
        local snapshot, invalid, skipped = F.AH.browseResults()
        local count = #snapshot + (skipped and skipped.count or 0)
        if
            not usablePage(pre, invalid, skipped)
            or count < previous + added
            or #snapshot < #pre.rows + (rows and #rows or 0)
        then
            pre.failed, pre.reason = true, "invalid snapshot"
            return true
        end
        for i = #pre.rows + 1, #snapshot - (rows and #rows or 0) do
            F.AH.rememberKey(snapshot[i].itemKey)
        end
        pre.rows, pre.count, pre.rejected = snapshot, count, skipped
    elseif whole then
        pre.rows, pre.count, pre.rejected = rows, added, rejected
    else
        pre.count = previous + added
        for _, r in ipairs(rows) do
            pre.rows[#pre.rows + 1] = r
        end
    end
    pre.answered = true
    local limit = pre.wide and 100 or D.PRE_PAGES
    if pre.count < previous then
        pre.foreign, pre.reason = true, "truncated"
    elseif full then
        pre.full = true
    elseif pre.pages > 0 and pre.count == previous then
        return true
    elseif pre.foreign or pre.pages >= limit or F.Scan.blocking() then
        pre.failed = true
        pre.overflow = not pre.wide and not pre.foreign and pre.pages >= limit and pre.count > 0
    else
        if pre.batch and pre.batch.bulk then
            pre.progressAt = clock()
        end
        pre.more = true
        morePre(pre)
    end
    return true
end

-- A query of Check all is on the way: exact searches and the sniper wait for it (a few seconds).
function D.preFlight()
    return D.pre ~= nil
end

function D.onBrowseFailure()
    if D.pre then
        D.pre.failed, D.pre.reason = true, "browse failure"
        return true
    end
    local s = D.search
    if s and s.phase == "prices" then
        s.phase = "keys"
        nextGearKey(s) -- no prices: every version is searched
        return true
    end
    if not s or s.phase ~= "browse" then
        return false
    end
    finishSearch(nil, false)
    return true
end

local function sameKey(a, b)
    return type(a) == "table"
        and type(b) == "table"
        and a.itemID == b.itemID
        and (a.itemSuffix or 0) == (b.itemSuffix or 0)
        and (a.itemLevel or 0) == (b.itemLevel or 0)
        and (a.battlePetSpeciesID or 0) == (b.battlePetSpeciesID or 0)
end

-- An item-key version holds an auction of the player's own: WoW Forever never answers a search
-- that only the player's own lots match, so its silence is explained.
local function ownVersion(searchKey)
    for _, a in ipairs(F.Trade.owned or {}) do
        if not a.sold and sameKey(a.itemKey, searchKey) then
            return true
        end
    end
    return false
end

-- A whole answer of one commodity or item feeds the sales estimate (F.Scan.observeSearch). Not
-- gear: one ending is spread over several versions.
local function observe(key, kind, rows, searchKey)
    if kind == "gear" then
        return
    end
    local version = kind ~= "commodity" and type(searchKey) == "table" and searchKey
    version = version and (tostring(version.itemLevel) .. ":" .. tostring(version.itemSuffix)) or ""
    if F.Scan.observeSearch(key, rows, F.Engine.scope(), version) ~= nil then
        F.Engine.changed()
    end
end

-- An answer to a search Stop ended, or to one sent at another auction house, while the item was not searched
-- again since, by the player or here. Taken for a search of the player's (D.learn), it marked the deal
-- checked and lit Buy: after Stop, or with another house's price.
local function lateAnswer(itemID)
    local house = F.AH.searchedAt[itemID]
    return F.AH.calledOff[itemID] or house ~= nil and house ~= F.Engine.scope()
end

-- Search results arrived (commodity: itemID; item or gear: item key table).
local function requestPage(s, exact)
    if not F.AH.ready() then
        if not s.waitPage then
            s.at = clock()
        end
        s.waitPage = exact or true
        return
    end
    s.waitPage, s.at = nil, clock()
    if s.phase == "keys" then
        s.keyPages = s.keyPages + 1
    else
        s.pages = s.pages + 1
    end
    local ok, sent
    if exact then
        ok, sent = pcall(F.AH.moreKey, exact)
    else
        ok, sent = pcall(F.AH.more, s.item)
    end
    if (not ok or sent == false) and D.search == s then
        finishSearch(nil, false)
    end
end

function D.onResults(itemID, searchKey)
    if not F.AH.isOpen() then
        return
    end
    local s = D.search
    if s and s.item.id == itemID then
        if not F.AH.ownsQuery(s) then
            finishSearch(nil, false)
            return
        end
        -- Late events must not certify a selected listing via the passive
        -- learning path, or answer a version we have not sent yet.
        local itemEvent = type(searchKey) == "table"
        if
            s.waitKey
            or itemEvent == (s.item.kind == "commodity")
            or itemEvent and (searchKey.battlePetSpeciesID or 0) ~= (s.item.battlePetSpeciesID or 0)
            or s.selectedAt and s.phase and (s.phase ~= "keys" or not sameKey(searchKey, s.keys[s.keyIndex]))
        then
            return
        end
    end
    if s and s.phase == "keys" and s.item.id == itemID and sameKey(searchKey, s.keys[s.keyIndex]) then
        local ok, rows, complete, count, version = pcall(F.AH.rows, s.item, searchKey, true, s)
        -- Pages are counted in results (AH.rows), not in the rows kept: a page of only other
        -- endings' or the player's own lots is the page asked for all the same.
        count = ok and (count or #rows) or 0
        if ok and not complete and (s.waitPage or s.keyPages > 0) and count <= (s.keyRows or 0) then
            return -- the same rows again: wait for the page asked for (or the timeout)
        end
        s.keyRows = count
        -- A version with more listings than one page: up to 3 more pages, unless the cheapest
        -- page already reaches past the deal's price.
        local exit = not complete and s.dealPages and dealExit(s.key)
        local last = ok and rows[#rows]
        local enough = complete or (exit and last and last.unit > exit * D.VERSION_REACH)
        if ok and not enough and s.keyPages < ((s.listings or s.inspect) and 50 or 3) then
            requestPage(s, searchKey)
            return
        end
        s.waitPage = nil
        s.limited = s.limited or ok and not complete
        local wholeVersion = ok and complete
        complete = complete or enough
        -- Every ending's lots of this version: the version learns its ending's name (the next check
        -- searches only its own ending's versions), and other deals of the item can be answered
        -- from this sweep (D.shareSweep). A version not read to its end answers no other deal.
        local okNamed, named, all, mixed = pcall(F.AH.versionRows, searchKey, s.inspect, version, not wholeVersion)
        if s.inspect then
            finishSearch(okNamed and all or nil, okNamed and wholeVersion)
            return
        end
        local cache = versionCache(s, okNamed and wholeVersion)
        if cache then
            cache[versionName(searchKey)] = nil
        end
        if not okNamed or not wholeVersion then
            s.every = false
        elseif (named or mixed) and (s.every or cache) then
            local byName = cache and {}
            local readAt = clock()
            s.readAt = s.readAt or readAt
            for _, r in ipairs(all) do
                local name = named or U.keyName(U.linkName(r.link) or "")
                if name == "" or tonumber((r.link or ""):match("|Hitem:(%d+)")) ~= s.item.id then
                    s.every, byName = false, nil
                    break
                end
                r.searchKey = searchKey
                if byName then
                    local matches = byName[name] or {}
                    matches[#matches + 1] = r
                    byName[name] = matches
                end
                if s.every and (not r.auctionID or not s.sharedIDs or not s.sharedIDs[r.auctionID]) then
                    if r.auctionID and #s.keys > 1 then
                        s.sharedIDs = s.sharedIDs or {}
                        s.sharedIDs[r.auctionID] = true
                    end
                    local list = s.shared[name] or {}
                    list[#list + 1] = r
                    s.shared[name] = list
                end
            end
            if byName and next(byName) then
                cache[versionName(searchKey)] = { at = readAt, scope = F.Engine.scope(), byName = byName }
            end
        end
        if ok then
            appendGear(s, rows, searchKey)
            s.allComplete = s.allComplete and complete
        else
            s.allComplete = false
        end
        nextGearKey(s)
        return
    end
    if not s or s.item.id ~= itemID or s.phase then
        if lateAnswer(itemID) then
            return
        end
        return D.learn(itemID, searchKey)
    end
    -- The answer comes under the item's exact key (it may carry an item level): read it there, not
    -- under the plain key of the request, which would find no rows.
    local exact = type(searchKey) == "table" and s.item.kind ~= "commodity" and searchKey or nil
    local ok, rows, complete, count = pcall(F.AH.rows, s.item, exact, false, s)
    if not ok then
        finishSearch(nil, false)
        return
    end
    -- Callbacks that read the answer themselves (bids) read it there too (D.versions).
    s.readKeys = exact and { exact } or nil
    -- Counted in results, as above: a page of only the player's own lots or of bids is a page too.
    count = count or #rows
    if not complete and (s.waitPage or s.pages > 0) and count <= (s.rows or 0) then
        return -- the same rows again: wait for the page asked for (or the timeout)
    end
    s.rows = count
    -- Enough when complete, or when the cheapest page already reaches past every deal price.
    local exit = not complete and s.dealPages and dealExit(s.key)
    local last = rows[#rows]
    local enough = complete or (exit and last and last.unit > exit * D.VERSION_REACH)
    if not enough and s.pages < (s.listings and 50 or 3) then
        requestPage(s, exact)
        return
    end
    s.waitPage = nil
    if complete then
        observe(s.key, s.item.kind, rows, exact)
    end
    finishSearch(rows, complete or enough)
end

-- The player searched an item in the game's own Buy tab: its listings are a fresh check of the item,
-- so a deal found in them can be bought at once, and a listed deal that is gone disappears.
function D.learn(itemID, searchKey)
    if not F.db or not F.db.settings.learnBrowsing or not D.scope or type(itemID) ~= "number" or not F.AH.isOpen() then
        return
    end
    forgetBatchItem(itemID)
    local kind = F.AH.kindOf(itemID)
    if not kind then
        return
    end
    local keys, level = {}, kind == "gear" and F.AH.levelOf(searchKey)
    if type(searchKey) == "table" and (searchKey.battlePetSpeciesID or 0) ~= 0 then
        keys[1] = F.AH.browseIdentity({ id = itemID, itemKey = searchKey })
    elseif level then
        keys[1] = U.levelKey(itemID, level)
    elseif kind == "gear" then
        local history = F.Data.market(F.db, D.scope).history
        keys = F.Sniper.gearFor(itemID, { scope = D.scope, history = history }) or keys
    else
        keys[1] = U.key(kind, itemID)
    end
    local observed = false
    for _, key in ipairs(keys) do
        local ok, rows, complete = pcall(F.AH.rows, U.parseKey(key), searchKey)
        if ok and rows and #rows > 0 then
            observed = true
            if complete then
                observe(key, kind, rows, searchKey)
            end
            -- One gear ending is spread over several item-key versions: a search of one version
            -- is never a complete check of the ending (prices are still learned below). A Retail
            -- item level is one version.
            D.verifyCallback(key, rows, (kind ~= "gear" or level ~= nil) and (complete or #rows >= 40))
        end
    end
    return observed
end

function D.onDropped()
    local s = D.search
    if D.pre and not D.pre.full and not s then
        D.pre.foreign, D.pre.reason = true, "dropped"
    end
    if s then
        F.AH.releaseQuery(s)
        s.pageState = nil
        D.search = nil
        s.waitPage, s.restartListings = nil, nil
        if s.phase == "browse" or s.phase == "prices" then
            -- Its browse may still be answered: the next gear search of another item must not take
            -- that answer for its own; its own retry may.
            browseLeft(s)
        end
        s.readyAt = precise() + 2
        if (s.attempts or 0) >= 3 then
            completeRequest(s, nil, false)
        elseif s.source == "manual" then
            queueRequest(s, true)
        elseif s.source ~= "sniper" or settings().sniper or F.Sniper.quick then
            D.backgroundRetry = s
        else
            completeRequest(s, nil, false)
        end
        F.Engine.changed()
    end
end

function D.setSniper(enabled)
    settings().sniper = enabled and true or false
    if not enabled and not F.Sniper.quick then
        F.Sniper.reset() -- a quick scan under way goes on: it ends on its own (Sniper.endQuick)
    end
    local r = D.backgroundRetry
    if not enabled and not F.Sniper.quick and r and r.source == "sniper" then
        D.backgroundRetry = nil
        completeRequest(r, nil, false)
    end
    F.Engine.changed()
end

-- Work the Stop button ends: a check of a whole page, queued searches, the checks of own
-- auctions, a sale to a merchant, posting queues, a full scan waiting for its answer.
function D.busy()
    local batch = D.batch
    return (batch and batch.active)
        or #D.requests > 1
        or (F.Trade.checkQueue and #F.Trade.checkQueue > 0)
        or (F.Trade.sellingToVendor and F.Trade.sellingToVendor())
        or (F.Scan.job ~= nil)
        or false
end

-- Whether the Stop button has anything of its own to end: checks, a purchase, a merchant sale. A
-- full scan is left out: it runs for minutes on its own, and Check all during it means "check the
-- page" (the checks wait for the scan) rather than "throw the scan away". F.Deals.busy() still
-- counts the scan, so nothing else starts during one.
function D.stoppingWork()
    local batch = D.batch
    return (batch and batch.active)
        or #D.requests > 0
        or (F.Trade.checkQueue and #F.Trade.checkQueue > 0)
        or (F.Trade.sellingToVendor and F.Trade.sellingToVendor())
        or false
end

-- Stops all of it at once (the Stop button): queued and running searches are dropped (an answer
-- still on its way is ignored), the full scan is stopped, the sniper's round ends, a merchant sale
-- stops after what was sent, a Buy first run ends. Settings stay as they are.
function D.stopAll()
    D.clear()
    D.holdUntil = nil
    if F.Trade.checkQueue then
        F.Trade.checkQueue = {}
    end
    -- The own-auction checks still to send were only in that queue (the sent ones were answered by
    -- D.clear): My auctions must not wait for them as "checking" until the house is closed.
    F.Trade.checkingOwned = nil
    if F.Trade.stopVendor then
        F.Trade.stopVendor()
    end
    -- Its frame step would send the check of its next deal at once.
    if F.Trade.runStop then
        F.Trade.runStop()
    end
    if F.Scan.job then
        F.Scan.stop(true)
    end
    if F.Sniper.reset then
        F.Sniper.reset()
    end
    F.Engine.notify("stopped")
    F.Engine.changed()
end

-- Closing the house cancels queued work too, so reopening cannot replay old selections.
function D.clear()
    indexedList, indexedSize, positions = nil, nil, nil
    managedList = nil
    D.browseOffer = nil
    D.clearReview()
    D.clearEstimates()
    D.clearing = true
    local active, requests, background = D.search, D.requests, D.backgroundRetry
    closePre()
    if active and (active.phase == "browse" or active.phase == "prices") then
        browseLeft(active) -- its answer may still come, as after a timeout
    elseif active and not active.waitKey then
        F.AH.calledOff[active.item.id] = true
    end
    if active or requests[1] or background then
        F.Log.trace(
            "search.cancel",
            "%d queued, %s in flight, %s retry",
            #requests,
            active and active.key or "-",
            background and background.key or "-"
        )
    end
    D.search, D.requests, D.queued, D.backgroundRetry = nil, {}, {}, nil
    D.infoSince = {}
    completeRequest(active, nil, false)
    for _, r in ipairs(requests) do
        completeRequest(r, nil, false)
    end
    completeRequest(background, nil, false)
    D.batch = nil
    D.clearing = nil
    F.Engine.changed()
end

-- D.replace keeps freshly verified rows. An expired offer must disappear even
-- when its last check finished just before the player closed the window.
function D.expire(scope)
    if D.scope ~= scope then
        return
    end
    D.clear()
    D.list, D.heldByLimits, guesses = {}, { deals = {} }, nil
    D.versionSeen = {}
    D.selected, D.holdUntil = nil, nil
    F.DealAll.due = nil
    kindKept = {}
end

local function invalidateScanRows(key, id)
    local last = F.Scan.last
    if not last or last.scope ~= F.Engine.scope() then
        return
    end
    if last.restoreReviews then
        last.restoreReviews.checked[key] = true
    end
    if last.reviews and clearReviews(last.reviews, key) then
        F.Engine.changed()
    end
    local group = last.groups and last.groups[key]
    if last.profileGroups and last.profileGroups[key] then
        local old = last.profileGroups[key]
        local empty = { key = key, kind = old.kind, id = old.id, rows = {}, checked = true }
        last.profileGroups[key] = last.groups and empty or F.Scan.packProfile(empty)
    end
    if group then
        last.checkedGroups = last.checkedGroups or {}
        last.checkedGroups[key] = { key = key, kind = group.kind, id = group.id, rows = {}, checked = true }
        id = group.id
    end
    if not id and last.waitVendor and next(last.waitVendor) then
        id = U.parseKey(key).id
    end
    local waiting = last.waitVendor and last.waitVendor[id]
    if waiting then
        for i = #waiting, 1, -1 do
            if waiting[i].key == key then
                table.remove(waiting, i)
            end
        end
        if not waiting[1] then
            last.waitVendor[id] = nil
        end
    end
end

-- A manual verification is queued; automatic deal checks only attempt an idle slot.
function D.browsePrice(request, rows, complete)
    local key = request.key
    local item = U.parseKey(key)
    if
        not item
        or not U.finite(request.qty)
        or request.qty < 1
        or request.qty % 1 ~= 0
        or request.scope ~= F.Engine.scope()
        or not (rows and complete)
    then
        return nil, "search_failed"
    end
    if F.Shopping.blocked(key) then
        return nil, "ignored"
    end
    local usable, excluded = F.Sellers.buyRows(rows, item.kind, request.scope)
    if request.auctionID then
        if item.kind == "commodity" or request.qty ~= 1 then
            return nil, "unavailable"
        end
        local chosen
        for _, row in ipairs(usable) do
            if row.auctionID == request.auctionID then
                chosen = row
                break
            end
        end
        if not chosen then
            return nil, excluded and "ignored" or "unavailable"
        end
        request.link, request.searchKey = chosen.link, chosen.searchKey
        usable = { chosen }
    end
    local remaining, maximum, total = request.qty, 0, 0
    for _, row in ipairs(usable) do
        if not U.finite(row.unit) or row.unit <= 0 or not U.finite(row.qty) or row.qty <= 0 then
            return nil, "search_failed"
        end
        local take = math.min(row.qty, remaining)
        maximum = math.max(maximum, row.unit)
        total = total + take * row.unit
        remaining = remaining - take
        if remaining == 0 then
            break
        end
    end
    -- A material run buys what is on sale when fewer units are listed than planned.
    if remaining > 0 and request.partial and remaining < request.qty then
        request.qty, remaining = request.qty - remaining, 0
    end
    if remaining > 0 then
        return nil, excluded and "ignored" or "unavailable"
    end
    if total > F.Engine.wallet() then
        return nil, "no_money"
    end
    if F.Trade.overLimit(total) or total > D.budget() then
        return nil, "spend_limit"
    end
    request.max = maximum
    local d = F.Shopping.evaluate(usable, key, total, request)
    if not d or d.qty ~= request.qty or d.cost ~= total or (item.kind ~= "commodity" and not d.lots[1].auctionID) then
        return nil, "unavailable"
    end
    d.id, d.kind, d.key, d.link = item.id, item.kind, key, usable[1].link or request.link
    d.browseOrder, d.verified, d.rows = request, clock(), rows
    F.Sellers.attach(d, usable, d.kind)
    d.sellerLots.scope = request.scope
    return d
end

function D.verify(key, callback, source)
    local batch = D.batch
    local purpose = source == "selection" and "selection" or "verify"
    if not callback and batch and batch.verifyDeals and (batch.pending[key] or deferred(batch, key)) then
        return D.enqueue(key, nil, nil, nil, nil, nil, purpose)
    end
    local done = function(k, rows, complete)
        if not (rows and complete) then
            D.checkFailed(k)
        end
        D.verifyCallback(k, rows, complete, callback)
    end
    return D.enqueue(key, done, callback or D.verifyCallback, nil, nil, nil, purpose)
end

-- The disenchant review row as it stands in a fresh check: the cheapest auction the player may buy
-- from, one item, if its disenchant value is still above its price. It is no dearer than the row
-- the player approved, and it names its auction (gear is bought one auction at a time).
local function disenchantApproval(lead, rows, now)
    local first = rows[1]
    local value = F.Disenchant.value(lead.id)
    if
        not first
        or not U.finite(first.unit)
        or first.unit <= 0
        or first.unit > lead.maxUnit
        or not U.finite(value)
        or value <= first.unit
    then
        return nil
    end
    local d = {
        mode = "disenchant",
        qty = 1,
        cost = first.unit,
        exit = value,
        profit = value - first.unit,
        roi = (value - first.unit) / first.unit,
        maxUnit = first.unit,
        lots = { { unit = first.unit, qty = 1, auctionID = first.auctionID } },
    }
    finishRoute(d, lead, lead.vendor, now, rows)
    return d
end

-- The same for a rare ending: the auction the player approved, at its price or less.
local function endingApproval(lead, rows, now)
    local first = rows[1]
    if lead.review ~= "ending" or not first or first.unit ~= lead.cost or first.qty ~= 1 then
        return nil
    end
    local d = U.copy(lead)
    d.review, d.checkedAt = nil, nil
    d.lots = { { unit = first.unit, qty = 1, auctionID = first.auctionID } }
    finishRoute(d, lead, lead.vendor, now, rows)
    return d
end

-- Explicit, one-use exception to the profit thresholds (To vendor) or to the profit, return and
-- spending limits (Disenchant). The item must already have a real price. Check it again and refuse
-- any increase in cost or quantity.
function D.approveReview(key, mode)
    if not D.APPROVABLE[mode] then
        return false
    end
    local lead, screen = D.review(key, mode), F.Engine.screen()
    if
        not D.approvable(lead)
        or lead.mode ~= mode
        or lead.pendingDeposit
        or not lead.checkedAt
        or lead.limitsChanged
        or lead.provisional
        or lead.profit <= 0
        or screen.section ~= "deals"
        or screen.filter ~= mode
        or screen.selected ~= key
        or D.pending(key)
        or F.Trade.busy()
        or F.Trade.run
        or F.Scan.blocking()
    then
        return false
    end
    local scope = F.Engine.scope()
    F.Engine.input()
    D.clearReview()
    local token = F.Data.acquireItem(lead, "review", scope)
    reviewHold = token
    local function confirm(_, _, rows)
        if reviewHold ~= token then
            return
        end
        local asked = token.record
        D.clearReview()
        local current, ui = D.review(key, mode), F.Engine.screen()
        if
            not rows
            or not current
            or current.mode ~= mode
            or scope ~= F.Engine.scope()
            or ui.section ~= "deals"
            or ui.filter ~= mode
            or ui.selected ~= key
            or current.vendor ~= asked.vendor
            or current.qty ~= asked.qty
            or current.cost > asked.cost
            or current.maxUnit > asked.maxUnit
        then
            return
        end
        local usable = F.Sellers.buyRows(rows, current.kind, scope)
        local d
        if mode == "disenchant" then
            d = disenchantApproval(current, usable, clock())
        elseif mode == "flip" then
            d = endingApproval(current, usable, clock())
        else
            d = vendorLead(current.review, current, current.vendor, clock(), usable)
        end
        -- To vendor buys the whole reviewed offer, so it must cost the same; a disenchant item may
        -- have become cheaper.
        if not d or d.cost > current.cost or mode == "vendor" and d.cost ~= current.cost or d.qty ~= current.qty then
            return
        end
        D.fitWallet(d)
        if mode == "disenchant" and d.cost > F.Engine.wallet() then
            d.short = true
        end
        if d.short or d.profit <= 0 or d.kind ~= "commodity" and not d.lots[1].auctionID then
            F.Engine.notify(d.short and "no_money" or "verify_first")
            return
        end
        d.verified, d.approvedLead = current.checkedAt, current
        reviewHold = F.Data.acquireItem(current, "review", scope)
        D.reviewApproval = d
        F.Engine.urgent = true
        F.Engine.changed()
    end
    local ok, queued = pcall(D.verify, key, confirm)
    if not ok or not queued then
        D.clearReview()
    end
    if not ok then
        error(queued, 0)
    end
    return queued
end

-- A purchase went through: the deal is evaluated again from the rows of its check, less what was
-- bought (the auction for gear and items, the cheapest units for commodities), and keeps the time of
-- its check, so it is checked again once that is too old. No search is sent, except after a bucket:
-- an item row of identical auctions loses only the one bought, and the others stay listed under
-- auction IDs not known yet, which a new search reads before the next purchase.
function D.afterPurchase(op)
    if reviewHold and reviewHold.record.key == op.key then
        D.clearReview()
    end
    forgetBatchItem(op.id)
    if F.Scan.last then
        F.Scan.last.purchased = F.Scan.last.purchased or {}
        F.Scan.last.purchased[op.key] = true
        local reviews = F.Scan.last.reviews
        if reviews then
            clearReviews(reviews, op.key)
        end
    end
    local d = D.get(op.key, "all")
    if op.browseOrder then
        if D.browseOffer and D.browseOffer.browseOrder == op.browseOrder then
            D.browseOffer = nil
        end
        d = { rows = op.browseRows, verified = op.checkedAt }
        op.browseRows = nil
    end
    if not d or type(d.rows) ~= "table" then
        D.verify(op.key)
        return
    end
    local rows, left, bucket = {}, op.kind == "commodity" and (op.qty or 0) or 0, false
    for _, r in ipairs(d.rows) do
        if op.kind ~= "commodity" then
            if not (op.auctionID and r.auctionID == op.auctionID) then
                rows[#rows + 1] = r
            elseif (r.qty or 1) > (op.qty or 1) then
                local copy = U.copy(r)
                copy.qty, copy.auctionID = r.qty - (op.qty or 1), nil
                rows[#rows + 1] = copy
                bucket = true
            end
        elseif left >= (r.qty or 0) then
            left = left - (r.qty or 0)
        else
            local copy = U.copy(r)
            copy.qty = (r.qty or 0) - left
            left = 0
            rows[#rows + 1] = copy
        end
    end
    local verified = d.verified
    D.verifyCallback(op.key, rows, true)
    for route in D.eachRoute(D.get(op.key, "all")) do
        route.verified = not route.pendingDeposit and verified or nil
    end
    if bucket then
        D.verify(op.key)
    end
end

-- The item with the auctions just read, as a price check and the Buy page's advice both judge it.
local function checkedGroup(k, rows, scope)
    local d, item = D.get(k), U.parseKey(k)
    local history = F.Data.market(F.db, scope).history[k]
    return {
        key = k,
        kind = item.kind,
        id = item.id,
        rows = rows,
        market = d and d.market or (history and history.scan and history.scan.market),
        link = d and d.link or (rows[1] and rows[1].link),
    },
        history
end

-- What Deals would say of the auctions the player has open on the Buy page: the resale, or the merchant
-- who pays more, else nil and why there is no resale. Nothing is listed, reviewed or announced, because
-- the player looked at an item and did not ask for a deal.
function D.advise(k, rows, scope)
    if not rows or not rows[1] or not U.parseKey(k) or scope ~= F.Engine.scope() then
        return nil
    end
    local g, history = checkedGroup(k, rows, scope)
    local why = {}
    local lead, reason = D.evaluate(g, F.AH.vendorPrice(g.id), history, clock(), { why = why })
    local flip, vendor = D.route(lead, "flip"), D.route(lead, "vendor")
    if flip and vendor then
        return flip.profit > vendor.profit and flip or vendor
    end
    if flip or vendor then
        return flip or vendor
    end
    return nil, why.resale or reason
end

function D.verifyCallback(k, rows, complete, callback)
    if rows and complete then
        local shared = sharedVerification
        if shared and (shared.key ~= k or shared.rows ~= rows) then
            shared = nil
        end
        if shared and shared.evaluated then
            if callback then
                callback(shared.live, shared.reason, rows)
            end
            return
        end
        local scope, now = F.Engine.scope(), shared and shared.at or clock()
        F.Sellers.observeLow(k, rows, scope, now)
        F.Shopping.observe(k, rows, scope, now)
        local last = F.Scan.last
        local tracked = last
            and last.scope == scope
            and (last.groups and last.groups[k] or last.profileGroups and last.profileGroups[k])
        if not rows[1] then
            invalidateScanRows(k)
            if not callback then
                D.remove(k)
                return
            end
        end
        local item = U.parseKey(k)
        local g, history = checkedGroup(k, rows, scope)
        if tracked and rows[1] then
            -- A negative check supersedes the old scan too. Keep only the prefix evaluation
            -- uses (40 lots and the following price), so a wallet gain can reuse the newest rows.
            local checked = {
                checked = true,
                key = g.key,
                kind = g.kind,
                id = g.id,
                market = g.market,
                link = g.link,
                rows = F.Sellers.prefix(rows, g.kind, 41),
            }
            if last.groups then
                last.checkedGroups = last.checkedGroups or {}
                last.checkedGroups[k] = checked
            end
            if last.profileGroups then
                last.profileGroups[k] = last.groups and checked or F.Scan.packProfile(checked)
            end
        end
        local reviews = last and last.scope == scope and last.reviews
        if last and last.scope == scope and last.restoreReviews then
            last.restoreReviews.checked[k] = true
        end
        local slice = reviews and { why = {}, reviews = reviews } or nil
        local live, reason = D.evaluate(g, F.AH.vendorPrice(item.id), history, now, slice)
        local changed = slice and slice.hadReview
        if reviews then
            for _, byKey in pairs(reviews) do
                if byKey[k] then
                    byKey[k].checkedAt, changed = now, true
                end
            end
        end
        if changed then
            F.Engine.changed()
        end
        if reviews and reviews.flip[k] and reviews.flip[k].pendingDeposit then
            F.Scan.watchDeposit(reviews.flip[k])
        end
        if live then
            for route in D.eachRoute(live) do
                route.verified, route.rows = not route.pendingDeposit and now or nil, rows
                if route.sellerLots then
                    route.sellerLots.scope = scope
                end
            end
            D.add(live, D.scope)
            -- Only what the list took: the notice opens the deal there.
            if D.get(k, "all") == live then
                D.alert(live)
            end
        else
            D.remove(k)
        end
        if shared then
            shared.evaluated, shared.live, shared.reason = true, live, reason
        end
        if callback then
            callback(live, reason, rows)
        end
    elseif callback then
        callback(nil, "search_failed")
    end
end

-- What a stuck batch and the search queue are doing, as one trace line.
function D.stallState(batch)
    local s, head = D.search, D.requests[1]
    local checks = F.Trade.checkQueue
    local function yes(v)
        return tostring(v and true or false)
    end
    return string.format(
        "%s %d/%d (no answer %d, held for the scan %d, retried %s); search %s phase %s version %s/%s waitKey %s held %s waited %.1fs; queue %d head %s held %s; owned checks %d; pre %s, scan blocking %s, trade busy %s, posting %s, paused %s, native page %s",
        tostring(batch.scope),
        batch.done,
        batch.total,
        batch.failed or 0,
        batch.heldKeys and #batch.heldKeys or 0,
        yes(batch.retried),
        s and s.key or "-",
        s and tostring(s.phase or "plain") or "-",
        s and tostring(s.keyIndex or 0) or "-",
        s and s.keys and tostring(#s.keys) or "-",
        s and yes(s.waitKey) or "-",
        s and tostring(s.heldWhy or "-") or "-",
        s and (s.waited or 0) or 0,
        #D.requests,
        head and head.key or "-",
        head and tostring(head.heldWhy or "-") or "-",
        checks and #checks - (checks.head or 1) + 1 or 0,
        yes(D.pre),
        yes(F.Scan.blocking()),
        yes(F.Trade.busy()),
        yes(F.Trade.postingNow()),
        yes(D.batchPaused()),
        yes(F.AH.nativeShown and F.AH.nativeShown())
    )
end

-- A batch with no item finished for D.STALL_TRACE seconds is traced, every D.STALL_TRACE seconds.
-- The stalled batch's oldest unanswered item is given up (see D.STALL_GIVEUP): the search in
-- flight, a queued request, or a key whose answer was lost on the way. Returns what was done.
function D.unstick(batch)
    -- An item given up already waited D.STALL_GIVEUP: it is not tried a second time.
    batch.noRetry = batch.noRetry or {}
    local s = D.search
    if s and batch.pending[s.key] then
        batch.noRetry[s.key] = true
        F.Log.trace("batch.giveup", "%s in search, %s", s.key, heldText(s))
        if s.waitKey then
            D.search = nil
            completeRequest(s, nil, false)
        else
            timeoutSearch(s)
        end
        return "search"
    end
    for _, key in ipairs(batch.keys) do
        local done = batch.pending[key]
        if done then
            batch.noRetry[key] = true
            local r = D.queued[key]
            if r then
                for i, queued in ipairs(D.requests) do
                    if queued == r then
                        table.remove(D.requests, i)
                        break
                    end
                end
                D.queued[key] = nil
                F.Log.trace("batch.giveup", "%s queued, %s", key, heldText(r))
                completeRequest(r, nil, false)
            else
                F.Log.trace("batch.giveup", "%s lost: no search and not queued", key)
            end
            done(key, nil, false) -- nothing if the request's callback already answered it
            return r and "queued" or "lost"
        end
    end
    if (batch.heldKeys and #batch.heldKeys > 0) or batch.nextFirst then
        return nil -- sent from the next frame by D.batchRetry
    end
    -- Nothing is left to answer, yet the batch counts itself unfinished.
    F.Log.trace("batch.giveup", "%s %d/%d with nothing left to answer", tostring(batch.scope), batch.done, batch.total)
    batch.active = false
    D.reportBatchTime(batch)
    F.Engine.changed()
    return "count"
end

local function watchBatch()
    local batch = D.batch
    if not (batch and batch.active) then
        return
    end
    local t = precise()
    local paused = D.batchPaused()
    if paused then
        if not batch.pausedAt then
            batch.pausedAt = t
            F.Log.trace("batch.pause", "%s %d/%d", batch.scope, batch.done, batch.total)
        end
        batch.progressAt, batch.giveupAt = t, t
        return
    elseif batch.pausedAt then
        local held = t - batch.pausedAt
        batch.pausedAt = nil
        batch.pausedSeconds = (batch.pausedSeconds or 0) + held
        F.Log.stat("batch.paused.s", held)
        F.Log.trace("batch.resume", "%s after %.1fs", batch.scope, held)
    end
    if
        batch.lastDone ~= batch.done
        or batch.pre
        or batch.resolving
        or F.Scan.blocking()
        or F.Trade.busy()
        or F.Trade.postingNow()
    then
        batch.giveupAt = t
    end
    batch.giveupAt = batch.giveupAt or t
    if t - batch.giveupAt >= D.STALL_GIVEUP and batch.pending then
        batch.giveupAt = t
        batch.givenUp = (batch.givenUp or 0) + 1
        D.unstick(batch)
    end
    if batch.lastDone ~= batch.done then
        batch.lastDone, batch.progressAt = batch.done, t
        return
    end
    batch.progressAt = batch.progressAt or t
    if t - batch.progressAt >= D.STALL_TRACE and t - (batch.stallAt or 0) >= D.STALL_TRACE then
        batch.stallAt = t
        batch.stalls = (batch.stalls or 0) + 1
        local ok, line = pcall(D.stallState, batch)
        F.Log.trace("batch.stall", "%.0fs without progress: %s", t - batch.progressAt, ok and line or tostring(line))
    end
end

-- Inspect the queues after this frame's browse rows. A new click, retry or candidate can go
-- straight through even when the previous frame had no work.
function D.stepDue(open)
    if reviewHold then
        local lead, screen = reviewHold.record, F.Engine.screen()
        if
            not open
            or screen.section ~= "deals"
            or screen.filter ~= lead.mode
            or screen.selected ~= lead.key
            or D.reviewApproval and clock() - D.reviewApproval.verified > D.FRESH
            or not D.reviewApproval and not D.pending(lead.key)
        then
            D.clearReview()
        end
    end
    if D.estimatesDue() or guesses or D.pre or D.search or D.batch and D.batch.active or #D.requests > 0 then
        return true
    end
    if not open then
        return false
    end
    if D.backgroundRetry or F.Sniper.quick then
        return true
    end
    return settings().sniper and D.scope and #F.Sniper.candidates > 0 or false
end

-- Continue searches and retries that already have a caller.
function D.step()
    if D.estimatesDue() then
        D.estimatesStep()
    elseif guesses then
        stepGuesses()
    end
    D.batchRetry()
    watchBatch()
    local now = clock()
    local s = D.search
    if s and not F.AH.ownsQuery(s) then
        finishSearch(nil, false)
        s = nil
    end
    if s then
        local t = precise()
        if not s.waitKey then
            s.waited = (s.waited or 0) + math.max(0, t - (s.budgetAt or t))
        end
        s.budgetAt = t
        local batch = D.batch
        local bag = batch and batch.active and batch.scope == "sell" and batch.keySet and batch.keySet[s.key]
        if (s.waited or 0) >= (bag and D.BAG_SEARCH_TIME or D.MAX_SEARCH_TIME) then
            timeoutSearch(s)
            s = nil
        end
    end
    -- A full scan waits for its answer: only the player's clicks go meanwhile. A gear search held
    -- between its versions by it gives way to a click.
    local blocking = F.Scan.blocking()
    -- One that waits for its turn (Scan.request) lets the search in flight end; no other begins, Check
    -- all's included, or the click would wait behind a whole list.
    local scanNext = blocking or F.Scan.wanted ~= nil
    local first = s and s.waitKey and nextRequest(scanNext)
    if s and s.waitKey and first and (before(first, s) or batchHeld(s) or scanNext and not isClick(s)) then
        parkSearch()
        s = nil
    end
    -- The throttle is asked last: with a stuck throttle AH.ready lets one message through, and a
    -- step then held back by another test wasted it (the Buy button never got one).
    if s and s.waitKey then
        local why
        if scanNext and not isClick(s) then
            why = "full_scan"
        elseif priority(s) ~= 0 and F.AH.nativeShown and F.AH.nativeShown() then
            why = "native_page"
        elseif batchHeld(s) then
            why = "batch_paused"
        elseif F.Trade.busy() then
            why = "trade_busy"
        elseif F.Trade.postingNow() then
            why = "posting"
        elseif priority(s) ~= 0 and D.buyHolding(s.key) then
            why = "buy_hold"
        elseif s.source == "sniper" and (D.sellHolding() or D.dealHolding()) then
            -- A gear check begun before the player opened a Selling page sends no more versions:
            -- each one closed the way to a Post or Cancel click for a moment, for ten seconds.
            why = "selling_page"
        elseif not F.AH.ready() then
            why = "throttle"
        end
        -- Time held here between versions is not counted against the search's budget (s.waited).
        noteHeld(s, why, precise())
        if not why then
            s.waitKey, s.at, s.budgetAt = nil, now, precise()
            if not sendQuery(s, "exact", F.AH.searchKey, s.keys[s.keyIndex], s.inspect) then
                finishSearch(nil, false)
            end
        end
    end
    s = D.search
    if
        s
        and s.waitPage
        and (not blocking or isClick(s))
        and not F.Trade.busy()
        and not F.Trade.postingNow()
        and not batchHeld(s)
        and (priority(s) == 0 or not (F.AH.nativeShown and F.AH.nativeShown()))
    then
        requestPage(s, type(s.waitPage) == "table" and s.waitPage or nil)
        s = D.search
    end
    if s and s.phase == "prices" and now - s.at > D.VERSION_WAIT then
        -- No answer to the versions' prices: every version is searched, as before.
        F.Log.trace("search.versions", "%s no price answer in %.1fs: every version", s.key, now - s.at)
        browseLeft(s)
        s.phase = "keys"
        nextGearKey(s)
        s = D.search
    end
    -- If the server ignores an item's zero-level key, let a click resolve
    -- its real key by name after the usual version wait. This never approves
    -- a purchase: a matching, complete live answer is still required.
    local resolve = s
        and s.item.kind == "item"
        and not s.byNameTried
        and (not s.phase or s.selectedAt and s.cached and #s.keys == 1)
        and F.AH.canSearchGear()
    local wait = s and (s.fast or s.selectedAt) and D.FAST_WAIT or D.ANSWER_WAIT
    if resolve and s.selectedAt then
        wait = D.VERSION_WAIT
    end
    if s and not s.waitKey and s.phase ~= "prices" and now - s.at > wait then
        -- Nobody else sells it (only yours): no retry by name, it is answered as such.
        local alone = onlyYours(s.key)
        if s.waitPage or (s.pages or 0) > 0 or (s.keyPages or 0) > 0 then
            finishSearch(nil, false)
        elseif s.phase == "keys" and not (alone and #s.found == 0) and ownVersion(s.keys[s.keyIndex]) then
            -- A version with the player's own lot gave no answer: the next one is searched, and the
            -- rows read so far are kept. Other endings are not answered from an unread version.
            s.ownSkipped, s.every = true, false
            nextGearKey(s)
        elseif s.phase == "keys" and s.keyIndex > 1 and not s.resent and not alone then
            -- One version without an answer, after others answered, is asked once more, the lots
            -- read kept. Ending the search there threw every version read away: a check sent again
            -- walked all 23 versions of a gear item from the first (Check all stood on one row for
            -- half a minute). A first version silent is more likely a remembered one gone stale.
            s.resent = true
            F.Log.trace(
                "search.resend",
                "%s version %d of %d: no answer in %.1fs, asked once more",
                s.key,
                s.keyIndex,
                #s.keys,
                now - s.at
            )
            s.keyPages, s.keyRows, s.waitKey, s.at = 0, nil, true, now
        elseif not alone and resolve then
            -- No answer to the plain search: tried again at once by name (a browse lists the
            -- item's exact keys, then each is searched), as gear is. Remembered for next time.
            if s.cached then
                F.AH.forgetKeys(s.item.id)
            end
            D.byName[s.item.id] = true
            s.byNameTried = true
            F.AH.releaseQuery(s)
            D.search = nil
            s.readyAt = precise()
            queueRequest(s, true)
        else
            timeoutSearch(s)
        end
    end
    if D.search or F.Trade.busy() or not F.AH.isOpen() then
        return
    end
    local r, index = nextRequest(scanNext)
    if scanNext and not r then
        return
    end
    if r then
        if precise() >= r.readyAt then
            startRequest(r, index)
        end
        return
    end
    -- Owned-auction checks enter this same FIFO before any new background work.
    if
        D.batch and (D.batch.resolving or D.batch.nextFirst or D.batch.pre)
        or F.Trade.checkQueue and #F.Trade.checkQueue > 0
    then
        return
    end
    -- The player is about to buy or post, or works in the game's own Buy or Sell page: background
    -- searches wait (D.holding).
    if D.holding() or (F.AH.nativeShown and F.AH.nativeShown()) then
        return
    end
    r = D.backgroundRetry
    if r then
        if r.source == "sniper" and not settings().sniper and not F.Sniper.quick then
            D.backgroundRetry = nil
            completeRequest(r, nil, false)
        elseif precise() >= r.readyAt then
            D.backgroundRetry = nil
            if not startRequest(r) then
                D.backgroundRetry = r
            end
            return
        else
            return
        end
    end
    -- Only a player-started scan or the sniper may ask for more prices here.
    D.snipe()
end

-- Whether checking the item sends a browse (gear, and items found by name), which replaces the
-- list of any browse before it.
function D.needsBrowse(key)
    local item = U.parseKey(key)
    return item ~= nil and (item.kind == "gear" or D.byName[item.id] == true) and F.AH.canSearchGear() and true or false
end

-- Sniper: exact checks of candidates found by browse rounds.
function D.snipe()
    if not F.Sniper.active() or not D.scope then
        return false
    end
    -- A quick scan checks its candidates once every page is read and the ones no page shows are out
    -- (Sniper.step).
    local quick = F.Sniper.quick
    if #F.Sniper.candidates == 0 or quick and (not quick.done or quick.sift or #F.Sniper.backlog > 0) then
        return false
    end
    -- The throttle is only looked at (AH.available): with a stuck throttle AH.ready lets one message
    -- through, and taking it here left none for the search itself, nor for the Buy button.
    local t = precise()
    local recent = D.sentAtBack(D.SNIPE_BURST)
    local gap = recent and t - recent < 60 and D.SNIPE_GAP or D.GAP
    if t - (D.lastRequest or -10) < gap or not F.AH.available() then
        return false
    end
    local key = F.Sniper.next()
    if key and D.request(key, F.Sniper.verifyCandidate(), "sniper", true) then
        D.snipes = (D.snipes or 0) + 1
        return true
    end
    if key then
        F.Sniper.putBack(key)
    end
    return false
end

-- A profit increase of more than a fifth can trigger an earlier notice for the same item.
D.alerted = {}
function D.alert(d)
    if d.review or d.limitsChanged or d.pendingDeposit or d.over or d.order then
        return false
    end
    local s = settings()
    -- A deal that can be bought now: the Advisor counts what the sniper and the checks find.
    if F.Advisor then
        F.Advisor.onFound(d)
    end
    if d.profit < F.Market.alertFloor(s, d.cost) then
        return false
    end
    local last = D.alerted[d.key]
    local minutes = tonumber(s.alertRepeatMinutes)
    local interval = U.finite(minutes) and minutes >= 0 and minutes <= 1440 and minutes or 10
    if last and clock() - last.at < interval * 60 and d.profit <= last.profit * 1.2 then
        return false
    end
    D.alerted[d.key] = { at = clock(), profit = d.profit }
    local L = F.Locale.text
    -- Commodities have no link: their key ("c:2772") reached the notice in place of a name.
    local item = U.parseKey(d.key)
    local name = d.link or d.name or item and U.itemInfo(item.id) or item and item.name
    if not name or name == "" then
        if item then
            F.AH.requestItem(item.id)
        end
        name = L("New deal")
    end
    local msg = string.format(
        L("Forever Flip: deal %s • profit %s (%s)"),
        name,
        U.money(d.profit),
        L(d.mode == "shop" and "shopping list" or F.STRATEGY[routeOf(d)] and F.STRATEGY[routeOf(d)].note or "resale")
    )
    F.Log.add("deal", msg, { private = not s.alerts })
    if s.alerts then
        if s.alertSound ~= false then
            F.Log.sound("deal")
        end
        if s.alertFlash and FlashClientIcon then
            -- A failed flash must not stop the deal notice.
            pcall(FlashClientIcon)
        end
        F.Engine.emit("dealNotice", name, d.profit, d.key)
    end
    return true
end

function D.progress()
    local total, done = 0, 0
    for _, d in ipairs(D.shown()) do
        total = total + 1
        if d.verified then
            done = done + 1
        end
    end
    return done, total
end

-- What DealBatch.lua takes from this file, as the page files take theirs from UI.shared.
D.shared = {
    indexDeals = indexDeals,
    indexedDeal = indexedDeal,
    settings = settings,
    routeOf = routeOf,
    regroup = regroup,
    order = order,
    reviewRows = reviewRows,
    precise = precise,
    deferred = deferred,
    addCallback = addCallback,
    browseForeign = browseForeign,
    closePre = closePre,
    versionName = versionName,
    promote = promote,
    onlyYours = onlyYours,
    routeLimit = routeLimit,
    preWaiting = preWaiting,
    dealExit = dealExit,
    invalidateScanRows = invalidateScanRows,
}
