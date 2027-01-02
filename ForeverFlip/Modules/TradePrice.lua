-- What to ask for an item and for how long: the prices of the last searches, the floor and the cap of a
-- post, the suggestion of the Sell page (T.quote) and the duration whose lost deposits cost least.
-- Adds to F.Trade and loads after Trade.lua.
local F = ForeverFlip
local U = F.Util
local M = F.Market
local T = F.Trade

local function clock()
    return F.Engine.clock()
end

local function char()
    return F.Engine.char()
end

-- Price suggestion for a bag item: one legal step below the cheapest listing of another seller,
-- never below the price that returns what the item cost.
T.prices = {} -- key -> { rows, at }

-- A check that got no answer is remembered too: the Sell page then says so instead of asking for
-- a check again.
T.noAnswer = {}
function T.rememberPrice(k, rows)
    if rows then
        -- No reply, and the last full scan saw no other seller (Deals.timeoutSearch): asOf is the
        -- time of that scan, because the silence itself proves nothing.
        local silent = F.Deals.silentKey == k and #rows == 0 or nil
        local last = silent and F.Scan.last
        T.prices[k] = { rows = rows, at = clock(), silent = silent, asOf = last and last.at or nil }
        F.Deals.priceChanged(k)
        T.noAnswer[k] = nil
        F.Crafting.priceChanged(k)
        if F.Advisor then
            F.Advisor.noteRival(k, rows)
        end
        T.noticeUndercuts(k)
    elseif not F.Deals.clearing then -- Stop or a closed auction house cut the check short
        T.noAnswer[k] = clock()
    end
end

-- A check older than T.PACK_AFTER seconds is kept for the item's warnings and its own auctions'
-- standing, but no longer as tables: a commodity's answer holds every lot, thousands of tables, and
-- each item checked in a session kept them all. Its rows are packed into one string
-- (Util.packRows) and read back the first time anything asks for check.rows (PACKED); one read
-- back is packed again after T.PACK_AFTER more seconds.
T.PACK_AFTER = 600
T.PACK_EVERY = 5
T.PACK_MIN_ROWS = 4
T.PACK_PER_PASS = 16
T.PACK_INSPECT_PER_PASS = 128
local PACKED = {
    __index = function(t, k)
        if k ~= "rows" then
            return nil
        end
        local s = rawget(t, "packedRows")
        if not s then
            return nil
        end
        local rows = U.unpackRows(s)
        rawset(t, "packedRows", nil)
        rawset(t, "rows", rows)
        rawset(t, "openedAt", clock()) -- packed again only after T.PACK_AFTER unused
        return rows
    end,
}

function T.packPrices(now)
    if now < (T.packAt or 0) then
        return
    end
    T.packAt = now + T.PACK_EVERY
    -- A pass through fresh or already packed checks still costs time, even if it packs none.
    local packed, cursor = 0, T.packCursor
    if cursor ~= nil and rawget(T.prices, cursor) == nil then
        cursor = nil
    end
    for _ = 1, T.PACK_INSPECT_PER_PASS do
        local check
        cursor, check = next(T.prices, cursor)
        if cursor == nil then
            break
        end
        local rows = type(check) == "table" and rawget(check, "rows")
        local mt = type(check) == "table" and getmetatable(check)
        if
            type(rows) == "table"
            and (mt == nil or mt == PACKED)
            and #rows >= T.PACK_MIN_ROWS
            and U.finite(check.at)
            and now - check.at > T.PACK_AFTER
            and now - (rawget(check, "openedAt") or 0) > T.PACK_AFTER
        then
            local s = U.packRows(rows)
            if s then
                rawset(check, "rows", nil)
                rawset(check, "packedRows", s)
                setmetatable(check, PACKED)
                packed = packed + 1
                if packed >= T.PACK_PER_PASS then
                    break
                end
            end
        end
    end
    T.packCursor = cursor
end

-- Checks tell the lots of the auction house they were made at: another house (a neutral one, the
-- other faction's) has other sellers and prices. Called when the house changes.
function T.forgetHouse()
    T.packAt, T.packCursor = nil, nil
    for k in pairs(T.prices) do
        T.prices[k] = nil
    end
    for k in pairs(T.noAnswer) do
        T.noAnswer[k] = nil
    end
end

-- A full scan read in the last 5 minutes stands for a price search of an item to post: its other
-- sellers' lots are what the search would return (one search per item, gear by name and then
-- version by version, took minutes in game). Not for an item the player has listed: the scan may
-- not tell those lots apart. Returns { rows, at, scan = true } or nil. A scan restored from the saved
-- data has no groups: a partial one an older version saved is never used here.
T.SCAN_ROWS = 10
function T.scanPrice(key)
    local last = F.Scan.last
    if not last or type(last.groups) ~= "table" or last.scope ~= F.Engine.scope() then
        return nil
    end
    if clock() - (last.at or 0) > 300 then
        last.groups = nil -- too old to stand for a search: the memory is given back
        return nil
    end
    local item = U.parseKey(key)
    if not item then
        return nil
    end
    -- A scan that names the owners leaves the player's own lots out: it prices their items too.
    if not last.ownersKnown and T.hasOwnedItem(item.id) then
        return nil
    end
    -- A check of the item since the scan (Deals) holds its lots now, less the units bought since.
    -- After a purchase without one, the scan still lists the lots just bought: a price below them
    -- would undercut lots that are gone.
    local checked = type(last.checkedGroups) == "table" and last.checkedGroups[key] or nil
    if
        not checked
        and (last.unread and last.unread[item.id] or type(last.purchased) == "table" and last.purchased[key])
    then
        return nil
    end
    -- An item the scan did not see needs no price either: nobody sells it (T.noSellers).
    local g = checked or last.groups[key]
    if type(g) ~= "table" or type(g.rows) ~= "table" or #g.rows == 0 then
        return nil
    end
    local rows = {}
    for _, r in ipairs(g.rows) do
        rows[#rows + 1] = { unit = r.unit, qty = r.qty }
    end
    table.sort(rows, function(a, b)
        return a.unit < b.unit
    end)
    while #rows > T.SCAN_ROWS do
        rows[#rows] = nil
    end
    return { rows = rows, at = last.at, scan = true }
end

-- The others' price that counts for an item (Market.priceLevel; commodities only: gear and single
-- items are bought one version at a time), and the units listed below it.
function T.priceLevel(key, rows)
    if not (rows and rows[1]) then
        return nil, 0
    end
    if key:sub(1, 2) ~= "c:" then
        return rows[1].unit, 0
    end
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    return M.priceLevel(h, rows, F.Deals.trust(key, clock()))
end

local function scanLots(h)
    local seq, rows, units = M.unpackLots(h.lots), {}, 0
    for i = 1, #seq, 3 do
        rows[#rows + 1] = { unit = seq[i], qty = seq[i + 1] }
        units = units + seq[i + 1]
    end
    return rows, units
end
T.scanLots = scanLots

-- The same lots, cheapest first, unpacked once for each scan: every quote of an item asks for them, and a
-- redraw of My items unpacked and sorted the lots of 120 items again. Read only.
local scanRows = setmetatable({}, { __mode = "k" })
local function cheaper(a, b)
    return a.unit < b.unit
end
function T.scanRows(h)
    local kept = scanRows[h]
    if not kept or kept.lots ~= h.lots then
        kept = { lots = h.lots, rows = scanLots(h) }
        table.sort(kept.rows, cheaper)
        scanRows[h] = kept
    end
    return kept.rows
end

-- The price level of the last full scan's lots, when they are of today; nil without them.
local function scanLevel(key, h)
    if not (h and h.lotsAt and math.floor(h.lotsAt / 86400) == math.floor(clock() / 86400)) then
        return nil
    end
    return (T.priceLevel(key, T.scanRows(h)))
end

-- The newest lots known of an item, when they were seen and how many units that scan had, for the Price
-- history window: a price check, the last full scan or an exported one. A scan saves 300 lots of an item, the
-- oldest: of a longer list the cheapest are shown as long as the scan is in memory.
function T.lotsSeen(key)
    local item = U.parseKey(key)
    if not item then
        return nil
    end
    local scope = F.Engine.scope()
    local lots, at, units = F.Raw.lots(scope, item.id, F.AH.variant(item))
    local h = F.Data.market(F.db, scope).history[key]
    if h and h.lots and (h.lotsAt or 0) > (at or 0) then
        local held
        lots, held = scanLots(h)
        at, units = h.lotsAt, h.units
        if held < (units or 0) then
            lots = F.Scan.cheapestLots(key, at) or lots
        end
    end
    local check = T.prices[key]
    if check and check.at > (at or 0) then
        return check.rows, check.at
    end
    return lots, at, units
end

-- The cheapest price that counts of a check up to 5 minutes old (Check price, Check all), nil
-- without one.
function T.freshCheapest(key)
    local check = key and T.prices[key]
    if check and clock() - check.at <= 300 then
        return (T.priceLevel(key, check.rows))
    end
end

-- Units the others list below `price` by a check up to 5 minutes old that is newer than the last
-- scan's lots, for the Sale chance of the price that check suggests: judged against the older lots, a price
-- under everyone else read 0% while thousands of units sold since still stood in front of it.
-- nil without such a check. The rows of a check do not change, and a busy commodity has thousands: the
-- count is kept by price, because the pages ask for it on every sort.
local belowIn = setmetatable({}, { __mode = "k" })
function T.unitsBelow(key, price, h, now)
    local check = key and T.prices[key]
    if not check or check.scan or check.silent or now < check.at or now - check.at > 300 then
        return nil
    end
    if h and U.finite(h.lotsAt) and h.lotsAt >= check.at then
        return nil
    end
    local rows = check.rows
    local counts = belowIn[rows]
    if not counts then
        counts = {}
        belowIn[rows] = counts
    end
    local ahead = counts[price]
    if not ahead then
        local past = false
        ahead = 0
        for _, r in ipairs(rows) do
            if r.unit < price then
                ahead = ahead + (r.qty or 1)
            else
                past = true
            end
        end
        if not past and rows[1] then
            -- The search is read from the cheapest lot up and may stop below this price.
            ahead = math.max(ahead, M.listedBelow(h, price, now))
        end
        counts[price] = ahead
    end
    return ahead
end

function T.checkPrice(key, callback, fast, ahead)
    if not callback and not fast then
        return F.Deals.enqueue(key, T.rememberPrice, T.rememberPrice, fast)
    end
    return F.Deals.enqueue(key, function(k, rows, complete)
        -- The search is sorted by price: its first pages hold the cheapest lots, which is all a
        -- price needs, also when an item has more lots than the pages read.
        if not fast or complete or (rows and #rows > 0) then
            T.rememberPrice(k, rows)
        end
        if callback then
            callback(k, rows, complete)
        end
    end, callback or T.rememberPrice, fast, ahead)
end

-- The price that goes ahead of a seller asking `price`: under it, or the same price with the setting
-- matchPrice (players report that at an equal price the newest auction sells first).
function T.undercut(price)
    if F.db.settings.matchPrice then
        return U.stepDown(price)
    end
    local step = U.below(price)
    local off = M.priceLimit(F.db.settings, "undercutPercent", price)
    if off then
        return math.min(step, math.max(U.priceGrid, U.stepDown(price - off)))
    end
    return step
end

-- The price that answers a seller asking `cheapest`: the undercut, or, where that would break the
-- item's floor, the seller's own price when the player lets a post match it (setting matchLowest).
-- Second value: true when it matches.
function T.answerPrice(cheapest, floor)
    local price = T.undercut(cheapest)
    if floor and price < floor and cheapest >= floor and F.db.settings.matchLowest then
        return U.stepDown(cheapest), true
    end
    return price, false
end

-- The reason "undercut" of a price that only equals the cheapest seller's (matchPrice) is "same".
local function reasonOf(why, price, cheapest)
    if why == "undercut" and F.db.settings.matchPrice and price == U.stepDown(cheapest) then
        return "same"
    end
    return why
end

-- A cheapest seller above this is ignored when pricing: the setting maxPricePercent (of the usual price, or
-- typed in copper), and a fake price (Market.fakeAbove) without it too. A share of the usual price never leaves
-- out a seller who asks what buyers paid (Market.salePrice): a wall of cheap ore had made 31c the usual price, and
-- once it was bought the next seller at 1s 31c was ignored while buyers paid 1s 99c. `paidTop`, `paid`: from
-- Market.saleLevels, for a caller that has read them.
function T.postLimit(usual, h, paidTop, paid)
    local s = F.db.settings
    if not paidTop then
        local top, _, median = M.saleLevels(h)
        paidTop, paid = top or 0, median
    end
    local limit, fake = M.priceLimit(s, "maxPricePercent", usual), M.fakeAbove(h, paidTop)
    if limit and paid and M.unit(s, "maxPricePercent") ~= "exact" then
        limit = math.max(limit, paid)
    end
    return limit and fake and math.min(limit, fake) or limit or fake
end

-- Lowest price a post of `item` may use: break-even of the stock and the global minimum percent
-- of the usual price. Second value: which of them it is ("cost", "percent" or "plan").
function T.floorFor(item)
    local s = F.db.settings
    local position = char().positions[item.key]
    -- The price paid per unit and the least margin a sale must bring over it (Settings, 5% by default). Deposits
    -- its posts lost stay out: they are gone at any price, and with them each failed post raised the next one.
    -- For the whole stock where it sells as one lot: the cut of one unit alone is rounded down, up to nothing.
    local held = position and position.qty > 0
    local units = held and item.kind == "commodity" and position.qty or 1
    local floor = held and M.breakEven(M.tidy(M.sellCost(s, F.Data.paidUnit(position)) * units), units) or nil
    local source = floor and "cost"
    local least = M.priceLimit(s, "minPricePercent", F.Deals.usualOf(item.key))
    least = least and U.stepUp(least)
    if least and least > (floor or 0) then
        floor, source = least, "percent"
    end
    -- A site plan that resells the item: never below what its buy price needs to break even.
    local plan = F.Plans.sell(item.key)
    if plan and plan.floor and plan.floor > (floor or 0) then
        floor, source = plan.floor, "plan"
    end
    return floor, source
end

-- Price of an item nobody sells and Forever Flip has no market price for, with its source:
-- "last" = the player's last post of it, "aux" = auxForever's usual price, "history" = the item's
-- older market data (T.historyPrice), "similar" = its other versions' usual price, then two guesses:
-- "cost" = the stock's break-even plus 25%, "vendor" = 1.5 x the vendor price (the game's own
-- default). Guesses are only suggestions: the posting queues never use them.
T.GUESSES = { cost = true, vendor = true }

-- What the history knows of an item without a usual price of its last scan: the newest day's usual
-- price (h.days, own and shared scans), the sales between scans (h.flow), else the cheapest price
-- buyers paid lot by lot (h.sales). Nil when the history holds none of it.
local function historyPrice(h)
    if type(h) ~= "table" then
        return nil
    end
    if type(h.days) == "table" then
        for i = #h.days, 1, -1 do
            local d = h.days[i]
            local m = type(d) == "table" and (d.m or d.min)
            if U.finite(m) and m > 0 then
                return m
            end
        end
    end
    if type(h.flow) == "table" and U.finite(h.flow.market) and h.flow.market > 0 then
        return h.flow.market
    end
    local b = type(h.sales) == "table" and h.sales.b
    if type(b) == "table" then
        -- b[2k] = units, b[2k+1] = cheapest price of bucket k: the price of the median unit sold.
        local total, buckets = 0, {}
        for i = 2, #b - 1, 2 do
            if U.finite(b[i]) and b[i] > 0 and U.finite(b[i + 1]) and b[i + 1] > 0 then
                total = total + b[i]
                buckets[#buckets + 1] = { units = b[i], price = b[i + 1] }
            end
        end
        table.sort(buckets, function(x, y)
            return x.price < y.price
        end)
        local seen = 0
        for _, k in ipairs(buckets) do
            seen = seen + k.units
            if seen >= total / 2 then
                return k.price
            end
        end
    end
end
T.historyPrice = historyPrice

-- Another version of the same item (another ending of a gear item, or the item without one) with a
-- usual price: the median of those prices.
local function similarPrice(key, id)
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local keys = F.Data.keysOf(history).byId[id]
    if not keys or keys == key then
        return nil
    end
    local prices = {}
    for _, k in ipairs(type(keys) == "string" and { keys } or keys) do
        if k ~= key and not U.otherLanguage(k) then
            local h = history[k]
            local p = h and (M.usual(h) or historyPrice(h))
            if U.finite(p) and p > 0 then
                prices[#prices + 1] = p
            end
        end
    end
    if #prices == 0 then
        return nil
    end
    return U.stepDown(M.median(prices))
end

function T.fallbackPrice(item)
    local last = F.db.lastPosted and F.db.lastPosted[item.key]
    if U.finite(last) and last > 0 then
        return last, "last"
    end
    local aux = F.Engine.auxPrice and F.Engine.auxPrice(item.id)
    if aux then
        return aux, "aux"
    end
    -- The item's own older market data, then its other versions'.
    local known = F.Data.reading(historyPrice, F.Data.market(F.db, F.Engine.scope()).history[item.key])
    if known then
        return known, "history"
    end
    local similar = item.id and F.Data.reading(similarPrice, item.key, item.id)
    if similar then
        return similar, "similar"
    end
    local position = char().positions[item.key]
    if position and position.qty > 0 then
        return math.floor(M.breakEven(F.Data.paidUnit(position), 1) * 1.25), "cost"
    end
    local vendor = F.AH.vendorPrice(item.id)
    if vendor then
        return math.floor(vendor * 1.5), "vendor"
    end
end

-- There are no known competing sellers: the last check found no lot, or the server did not answer
-- the check of an item the last full scan did not see, or a recent full scan did not see it at all.
-- On WoW Forever an exact search for an item without any lot gets no answer.
function T.noSellers(key)
    local check = T.prices[key]
    if check and clock() - check.at <= 300 then
        return #check.rows == 0
    end
    local silent = T.noAnswer[key] and clock() - T.noAnswer[key] <= 300
    return F.Scan.notListed(key) or (silent and not (F.Scan.last and F.Scan.last.listed and F.Scan.last.listed[key]))
end

-- The Deals strategy the stock of an item was bought for: "median" (Market reset: it sells at the
-- median), "resale" (Resale: at the price its deal chose from the sales, T.postCap), or nil
-- (bought by hand, or none held).
function T.heldStrategy(key)
    local p = char().positions[key]
    if not p or (p.qty or 0) <= 0 then
        return nil
    end
    if p.strategy == "median" then
        return "median"
    elseif p.mode == "flip" then
        return "resale"
    end
end

-- The highest price stock is posted at, under the cheapest other lot: what buyers paid
-- (M.saleCap); for Resale stock, also the price its deal chose by Sale chance and Est./day (the
-- position's exit), so it is posted where it was expected to sell. Without sales seen there is no
-- cap: the usual, normal or last price stands.
function T.postCap(key, h, strategy)
    local paid = M.saleCap(h)
    if strategy ~= "resale" or not paid then
        return paid
    end
    local p = char().positions[key]
    local planned = p and U.finite(p.exit) and p.exit > 0 and p.exit or nil
    return planned and math.max(paid, planned) or paid
end

-- Price of the stock a strategy bought (T.heldStrategy): a market reset at the median, never
-- above the cheapest other lot (undercut). nil: the usual market price decides.
local function strategyPrice(item, h, cheapest)
    if T.heldStrategy(item.key) ~= "median" then
        return nil
    end
    local target = M.usualTarget(h, clock())
    if not U.finite(target) or target <= 0 then
        return nil
    end
    local price, why = U.stepDown(target), "median"
    if U.finite(cheapest) then
        local under = T.undercut(cheapest)
        if under and under < price then
            price, why = under, "undercut"
        end
    end
    return price, why
end
-- A few lots far below everything else (Market.cliff) among the checked ones of the item, when the
-- suggested price follows them: said as a warning, the price is not changed. Returns the sentence.
function T.decoy(item)
    local check = T.prices[item.key]
    local rows = check and check.rows
    if not rows or not rows[2] then
        return nil
    end
    local units, low, nextPrice = M.cliff(rows, (F.Deals.usualOf(item.key)))
    local followed = units and T.priceLevel(item.key, rows)
    if not units or not followed or followed >= nextPrice then
        return nil
    end
    local text = F.Locale.text("Possible decoy: %d listed from %s, far below the next seller at %s. Check the price.")
    return string.format(text, units, U.money(low), U.money(nextPrice))
end
T.warned = {} -- key -> the decoy sentence already shown by Post next

-- Suggested price: below the cheapest other seller (by the undercut setting); the normal price when
-- nobody else sells or the cheapest asks more than the maximum; else a fallback price.
-- Returns price, floor, cheapest, why ("undercut", "same", "match", "own", "normal", "sales", "last", "aux",
-- "cost", "vendor").
function T.suggest(item)
    local check = T.prices[item.key]
    local floor = T.floorFor(item)
    if not check or clock() - check.at > 300 then
        if not T.noSellers(item.key) then
            return nil, floor, nil
        end
        check = { rows = {}, at = clock() }
    end
    local usual, h = F.Deals.usualOf(item.key)
    local normal = usual
    local cap = T.postLimit(normal, h)
    local cheapest, passed = T.priceLevel(item.key, check.rows)
    -- With skipOwn off the player's own auctions count too: a new post joins the cheapest of them at
    -- its price. It is never undercut, that would only take money off the player's own lot.
    local own = F.db.settings.skipOwn == false and T.ownCheapest(item.key)
    -- One pricing path is shared by the Resale exit and the tooltip (Market.postPrice); the player's normal price
    -- stands over what sales reached, and stock bought by a Deals strategy sells as it planned.
    local strategy = T.heldStrategy(item.key)
    local price, why
    if strategy == "median" then
        price, why = strategyPrice(item, h, cheapest)
    end
    if not price then
        price, why = M.postPrice({
            kind = item.kind,
            usual = normal,
            cap = T.postCap(item.key, h, strategy),
            cheapest = cheapest,
            limit = cap,
            undercut = T.undercut,
        })
    end
    if why == "usual" then
        why = "normal"
    end
    -- Advisor: an item whose posts nearly always sold goes a little above the cheapest seller.
    if price and why == "undercut" and F.db.settings.adaptivePrice and F.Advisor then
        local up = F.Advisor.adaptivePrice(item, price, cheapest, normal)
        if up then
            price, why = up, "adaptive"
        end
    end
    if not price then
        local fallback, source = T.fallbackPrice(item)
        if fallback then
            price, why = U.stepDown(fallback), source
        end
    end
    if price and cap and price > cap then
        price, why = U.stepDown(cap), why == "undercut" and "normal" or why
    end
    if own and (not cheapest or own <= cheapest) and (not cap or own <= cap) then
        price, why = own, "own"
    elseif price and why == "undercut" and floor and price < floor then
        local answer, matched = T.answerPrice(cheapest, floor)
        if matched then
            price, why = answer, "match"
        end
    end
    if price and price < U.priceGrid then
        price = U.priceGrid
    end
    -- passed: units cheaper than `cheapest` that sell before they matter; the fifth and sixth
    -- results say so on the Sell page.
    return price, floor, cheapest, reasonOf(why, price, cheapest), passed, check.rows[1] and check.rows[1].unit
end

-- One price for an item, the same on every page (the tooltip, the Sell page, its Best column):
--   post      price each to post at: one step below the cheapest other seller (T.suggest) from a
--             check or full scan up to 5 minutes old; without one, an estimate from the usual
--             price (why = "estimate"); never below the floor (break-even and global settings)
--   net       what one unit brings after the cut and the deposits expected to be lost (F.Market.advice)
--   profit    net - what you paid each (stock only)
-- and the vendor price and disenchanting to compare with. Returns a table (see below) or nil when
-- the key is not an item.
local function workQuote(key, id, slice)
    local item = U.parseKey(key)
    if not item then
        return nil
    end
    id = id or item.id
    item = { key = key, id = id, kind = item.kind }
    local check = T.prices[key]
    if not (check and clock() - check.at <= 300) then
        local scanned = T.scanPrice(key)
        if scanned then
            T.prices[key] = scanned
        end
    end
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    h = type(h) == "table" and h or nil
    local price, floor, cheapest, why = T.suggest(item)
    local live = price ~= nil
    if not price then
        local normal = M.usual(h)
        -- The cheapest lot of today's full scan is undercut as a check would (a seller far above
        -- the usual price is ignored): posting above it waits behind it.
        local today = h and type(h.days) == "table" and h.days[#h.days]
        local low = today
                and today.d == math.floor(clock() / 86400)
                and U.finite(today.min)
                and today.min > 0
                and today.min
            or nil
        if low then
            local level = scanLevel(key, h)
            low = level and math.max(low, level) or low
        end
        local strategy = T.heldStrategy(key)
        local estimate, how
        if strategy == "median" then
            estimate, how = strategyPrice(item, h, low)
        end
        if not estimate then
            estimate, how = M.postPrice({
                kind = item.kind,
                usual = normal,
                cap = T.postCap(key, h, strategy),
                cheapest = low,
                limit = T.postLimit(normal, h),
                undercut = T.undercut,
            })
        end
        if estimate then
            -- No check: what sells (the usual price, or what buyers paid when that is lower).
            price, why = estimate, how == "undercut" and "undercut" or how == "sales" and "sales" or "estimate"
            cheapest = cheapest or (how == "undercut" and low or nil)
            if why == "undercut" and cheapest and floor and price < floor then
                local answer, matched = T.answerPrice(cheapest, floor)
                if matched then
                    price, why = answer, "match"
                end
            end
            why = reasonOf(why, price, cheapest)
        else
            local fallback, source = T.fallbackPrice(item)
            if fallback then
                price, why = U.stepDown(fallback), source
            end
        end
    end
    local q = {
        key = key,
        why = why,
        live = live,
        cheapest = cheapest,
        floor = floor,
        guess = T.GUESSES[why] or false,
    }
    local plan = F.Plans.sell(key)
    if plan then
        q.planTitle, q.planTarget = plan.plan.title, plan.target
    end
    if price and floor and price < floor then
        q.market, q.belowFloor = price, true
        price = U.stepUp(floor)
    end
    local position = char().positions[key]
    if position and position.qty > 0 then
        q.cost = position.cost / position.qty
        q.breakEven = M.breakEven(q.cost, 1)
    end
    -- A guessed price is only a starting point for the Sell page: it brings no money in any sum.
    local advice = M.advice(id, key, h, not q.guess and price or nil, slice)
    q.post = price
    if advice then
        q.net, q.tries, q.lost, q.perDay = advice.auction, advice.tries, advice.lost, advice.perDay
        q.deposit = advice.deposit
        q.post = advice.post or q.post
        q.vendor, q.vendorHow, q.disenchant = advice.vendor, advice.vendorHow, advice.disenchant
        q.best, q.value = advice.best, advice.value
    end
    -- A floor protects the player's posting price; it is not evidence that buyers
    -- pay that much. Choose the exit using the market price before that uplift.
    if q.belowFloor and not q.guess then
        local market = M.advice(id, key, h, q.market, slice)
        if market then
            q.marketPost, q.marketNet = market.post, market.auction
            q.marketLost, q.marketTries, q.marketPerDay = market.lost, market.tries, market.perDay
            q.marketDeposit = market.deposit
            q.best, q.value = market.best, market.value
        end
    end
    if q.net and q.cost then
        q.profit = q.net - q.cost
    end
    q.post = q.post or price
    return q
end

-- With `slice.quotes` (a table) each item is worked out once for the slice, or for the redraw (T.prepared).
function T.quote(key, id, slice)
    local quotes = T.prepared and T.prepared.quotes or slice and slice.quotes
    if not quotes then
        return workQuote(key, id, slice)
    end
    local q = quotes[key]
    if q == nil then
        q = workQuote(key, id, slice) or false
        quotes[key] = q
    end
    return q or nil
end

-- The same three client periods price an actual post and a hypothetical resale.
function T.readDurations(event)
    local previous = M.MAX_LISTING_HOURS
    T.DURATION_HOURS = F.Compat.readAuctionHours(F.db and F.db.settings, event)
    M.MAX_LISTING_HOURS = F.Compat.maxAuctionHours()
    if F.db and previous ~= M.MAX_LISTING_HOURS then
        F.Deals.clearEstimates()
        F.Engine.changed()
    end
end
T.readDurations()
T.DURATION_SLACK = M.DURATION_SLACK
T.OUTCOMES_MIN = 4 -- units of the item's own posts that sold or expired
T.OUTCOMES_DAYS = 30

-- The item's own posts, from the journal: units sold, units that expired, and the average hours
-- they were posted for (24 for posts made before the duration was recorded), over the last
-- T.OUTCOMES_DAYS days. Cancelled posts are left out: the player took them back (an undercut,
-- counted by b), they neither sold nor ran out.
local function outcomeEntries(key, slice)
    if not slice or not key then
        return char().journal
    end
    if not slice.outcomes then
        local entries = {}
        for _, e in ipairs(char().journal) do
            if e.key and (e.kind == "sell" or e.kind == "expired" or e.kind == "post") then
                local list = entries[e.key] or {}
                entries[e.key] = list
                list[#list + 1] = e
            end
        end
        slice.outcomes = entries
    end
    return slice.outcomes[key]
end

local noEntries = {}

-- Units sold and expired, the mean hours of a post and its mean units, from the player's own posts of
-- the last T.OUTCOMES_DAYS days. Four values, not a table: the scan asks for every item it evaluates.
local function outcomeFigures(key, slice)
    local since = clock() - T.OUTCOMES_DAYS * 86400
    local sold, expired, posted, hours, units = 0, 0, 0, 0, 0
    for _, e in ipairs(outcomeEntries(key, slice) or noEntries) do
        if e.key == key and (e.at or 0) >= since then
            local n = tonumber(e.qty) or 0
            if e.kind == "sell" then
                sold = sold + n
            elseif e.kind == "expired" then
                expired = expired + (tonumber(e.lossQty) or n)
            elseif e.kind == "post" then
                posted, units = posted + 1, units + n
                hours = hours + (tonumber(e.hours) or 24)
            end
        end
    end
    return sold, expired, posted > 0 and hours / posted or 24, posted > 0 and units / posted or nil
end

-- Posts of an item that came back since it last sold, and what they lost in deposits and fees. An
-- expired mail for units a cancel already booked (lossQty 0) is the same post twice.
T.FAILS_WARN = 3
function T.failsInARow(key)
    local journal = char().journal
    local since = clock() - T.OUTCOMES_DAYS * 86400
    local n, lost = 0, 0
    for i = #journal, 1, -1 do
        local e = journal[i]
        if (e.at or 0) < since then
            break
        elseif e.key == key then
            if e.kind == "sell" then
                break
            elseif e.kind == "cancel" or e.kind == "expired" and e.lossQty ~= 0 then
                n, lost = n + 1, lost + (tonumber(e.amount) or 0)
            end
        end
    end
    return n, lost
end

function T.personalHours(key, qty, slice)
    local sold, expired, postHours, lot = outcomeFigures(key, slice)
    if sold + expired >= T.OUTCOMES_MIN and expired > 0 then
        -- The share of units that sold within their post (half a unit of prior each way) gives the
        -- per-hour chance of a sale: 1 - share = exp(-hours / T).
        local share = (sold + 0.5) / (sold + expired + 1)
        local perLot = postHours / -math.log(1 - share)
        return perLot * math.max(1, qty / (lot or qty)), "own posts"
    end
    local own = char().stats[key]
    if own and (own.sold or 0) >= 3 and U.finite(own.days) and own.days > 0 then
        return own.days / own.sold * 24 * qty, "own sales"
    end
end

function T.expectedHours(key, qty, price, slice, plan)
    qty = qty or 1
    if not plan or plan.ownHours == nil then
        local own, source = T.personalHours(key, qty, slice)
        if plan then
            plan.ownHours, plan.source = own or false, source
        end
        if own then
            return own, source
        end
    elseif plan.ownHours then
        return plan.ownHours, plan.source
    end
    local usual, h = F.Deals.usualOf(key)
    local at = price or usual
    -- A bare price is common when valuing recipe materials. It cannot
    -- supply a rate, so avoid starting the peer-estimate work for it.
    if
        not at
        or not h
        or not (h.sales or h.flow or h.shared or h.community or h.siteSoldDays or h.localSoldDays or h.days)
    then
        return nil
    end
    local now = clock()
    -- Use the same observed units and leading site sample as a resale.
    -- No sibling search is needed just to compare listing deposits.
    local localRate = M.demandAt(h, at)
    local site = M.leadingDemand(F.Deals.siteDemand(key, h, at, now), localRate.pairs)
    local sample = site or localRate
    local data = not site and (h.sales or h.flow)
    local age = data and data.at and now - data.at or 0
    local rate = sample.perDay * F.Deals.trust(key, now)
    local ahead = T.unitsBelow(key, at, h, now) or M.listedBelow(h, at, now)
    local hours = M.termHours(rate, sample.pairs, age, qty, ahead)
    if hours then
        return hours, "market"
    end
end

-- Undercuts an hour on the item's house (M.undercutRate), 0 when not measured.
function T.undercutsPerHour(key)
    local _, h = F.Deals.usualOf(key)
    local cut = h and M.undercutRate(h)
    return cut and U.finite(cut.perHour) and math.max(0, cut.perHour) or 0
end

-- The deposit of posting `qty` units of `key` for duration `d` (1 to 3).
-- One auction for a commodity stack, one per item otherwise (M.postDeposit).
function T.depositFor(key, qty, d)
    local item = U.parseKey(key)
    if not item then
        return nil
    end
    return M.postDeposit(item.id, item.kind, qty, d)
end

-- The preview needs all three costs. The price comparison only needs
-- the chosen term. Share deposits across candidate prices of the same lot.
local function fillCosts(costs, key, qty, price, slice, plan)
    local hours, source = T.expectedHours(key, qty, price, slice, plan)
    if not hours then
        return nil, 3
    end
    local b = plan and plan.cuts or T.undercutsPerHour(key)
    local short, mid, long
    if plan and plan.short then
        short, mid, long = plan.short, plan.mid, plan.long
    else
        short = T.depositFor(key, qty or 1, 1) or 0
        mid = T.depositFor(key, qty or 1, 2) or 0
        long = T.depositFor(key, qty or 1, 3) or 0
        if plan then
            plan.short, plan.mid, plan.long, plan.cuts = short, mid, long, b
        end
    end
    local choice, best = M.bestTerm(costs, hours, b, (price or 0) * (qty or 1), short, mid, long, T.DURATION_HOURS)
    return best, choice, hours, source, b
end

-- The Sale chance at every term, for comparing prices and for the tooltip. The term itself still comes from the
-- deposits and the queue (fillCosts), so comparing prices never changes how long the player's lots stand.
local function termChances(key, qty, price, hours, plan)
    if not price or not hours or not F.Deals or not F.Deals.saleChanceOf then
        return nil
    end
    local chances = {}
    local approximates = {}
    plan = plan or {}
    plan.termChance = plan.termChance or {}
    local cache = plan.termChance[price]
    if not cache then
        cache = {}
        plan.termChance[price] = cache
    end
    for d = 1, 3 do
        local cached = cache[d]
        local chance, approx
        if cached then
            chance, approx = cached.chance, cached.approx
        else
            chance, approx = F.Deals.saleChanceOf(key, price, qty, nil, nil, T.DURATION_HOURS[d])
            cache[d] = { chance = chance, approx = approx }
        end
        if U.finite(chance) then
            chances[d] = chance
            approximates[d] = approx or false
        end
    end
    return chances, approximates
end

function T.durationCosts(key, qty, price, slice)
    local costs = {}
    local best, choice, hours, source, b = fillCosts(costs, key, qty, price, slice)
    if not best then
        return nil, 3
    end
    return costs, choice, hours, source, b, termChances(key, qty or 1, price, hours)
end

local costScratch = {}

function T.planTerm(plan, price, slice)
    local _, d, hours, _, cuts = fillCosts(costScratch, plan.key, plan.qty, price, slice, plan)
    termChances(plan.key, plan.qty, price, hours, plan) -- planAt reads them from plan.termChance
    local risk = d == 1 and plan.short or d == 2 and plan.mid or plan.long
    if not risk then
        risk = T.depositFor(plan.key, plan.qty, d) or 0
        plan.long = risk
    end
    return d, risk, hours, cuts
end

function T.durationFor(key, qty, price, slice)
    if price then
        price = U.stepDown(price)
    end
    local d = F.db and F.db.settings.duration
    if d == 1 or d == 2 or d == 3 then
        return d
    end
    if not key then
        return 3
    end
    local best, choice = fillCosts(costScratch, key, qty, price, slice)
    return best and choice or 3
end
