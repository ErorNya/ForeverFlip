local F = ForeverFlip
local U = F.Util
local M = {}
-- The loops over an item's own days below test numbers inline instead of through U.finite: they
-- run for every day of every item in a scan (U.finite was a fifth of its time), and saved numbers
-- are never the client's secret values. Infinity and NaN fail the same comparisons.
local huge = math.huge
F.Market = M

M.CUT = 0.05 -- auction house cut on a sale; set per auction house by F.Engine (15% on a neutral house)
M.BUCKET = math.log(1.02)
-- Sale levels relative to the scan market value (see recordFlow).
M.LEVELS = { 0.6, 0.75, 0.9, 1.05 }
-- Units per day are smoothed as if PRIOR_HOURS more hours had been watched with no sale: one unit
-- gone in a 15-minute pair is ~5.6 a day, not 96. The prior fades as hours of data add up.
M.PRIOR_HOURS = 4

-- What Market needs to know from the rest of the addon, handed in by Core (Engine.wireMarket), so
-- Market itself reaches no game-facing module. Unwired (Market loaded alone), each answers
-- "unknown": no item kind, no vendor price, no sale rate, Auto's duration unknown, the clock at 0.
-- Keep the unwired adapters permissive.  The real functions receive the arguments
-- documented beside each field, while the standalone test module may call them
-- before Core wires the game-facing implementations.
local function unknown() end
M.env = {
    kindOf = unknown, -- AH.kindOf(id)
    vendorPrice = unknown, -- AH.vendorPrice(id, true)
    clientVendorPrice = unknown, -- AH.clientVendorPrice(id)
    depositFn = unknown, -- AH.depositFn(id, kind, d)
    isRetail = unknown, -- AH.isRetail(): its deposits differ
    saleRate = unknown, -- Trade.rate(name)
    durationFor = unknown, -- Trade.durationFor(key, qty, price, slice)
    durationHours = unknown, -- Trade.DURATION_HOURS[d]
    durationSetting = unknown, -- the duration setting
    canDisenchant = unknown, -- Disenchant.canDisenchant()
    disenchantValue = unknown, -- Disenchant.value(id)
    decodeDays = unknown, -- Data.decodeDays(text): daily rows kept as one string
    soldDays = unknown, -- Data.soldDays(h, first, today, site): the sales in them, added up
    clock = function()
        return 0
    end,
    -- Data.reading(fn, ...): fn reading item records in place; Data.ownDays(h): the record's own
    -- daily rows, to change. Without Data: fn called, h.days.
    reading = function(fn, ...)
        return fn(...)
    end,
    ownDays = function(h)
        return h.days
    end,
}

function M.use(env)
    for k, fn in pairs(env) do
        M.env[k] = fn
    end
end

-- Price histogram of every listing of an item in a full scan, stored flat without a table per
-- bucket: [2b] = units, [2b + 1] = cheapest unit price of bucket b (2% wide buckets).
function M.bucketAdd(buckets, unit, qty)
    local b = 2 * math.floor(math.log(unit) / M.BUCKET)
    local q = buckets[b]
    if q then
        buckets[b] = q + qty
        if unit < buckets[b + 1] then
            buckets[b + 1] = unit
        end
    else
        buckets[b], buckets[b + 1] = qty, unit
    end
end

-- Typical asking price: the price at 30% of the listed volume. Skips the few cheapest units
-- (bargains) and never reaches the expensive tail.
local bucketKeys = {} -- one list for every item: a full scan asks for tens of thousands
function M.bucketValue(buckets)
    local keys, count, total = bucketKeys, 0, 0
    for b, q in pairs(buckets) do
        if b % 2 == 0 then
            count = count + 1
            keys[count] = b
            total = total + q
        end
    end
    if total == 0 then
        return nil, 0
    end
    if count == 1 then
        return math.floor(buckets[keys[1] + 1]), total
    end
    for i = #keys, count + 1, -1 do
        keys[i] = nil
    end
    table.sort(keys)
    local seen = 0
    for i = 1, count do
        local b = keys[i]
        seen = seen + buckets[b]
        if seen >= total * 0.3 then
            return math.floor(buckets[b + 1]), total
        end
    end
end

-- The middle value, or the mean of the two middle ones; it sorts `values`. wholeMedian: rounded, for
-- prices and units.
function M.median(values)
    table.sort(values)
    local n = #values
    return (values[math.floor((n + 1) / 2)] + values[math.floor(n / 2) + 1]) / 2
end

local function wholeMedian(values)
    return math.floor(M.median(values) + 0.5)
end

-- The profit thresholds of the settings, each with its default when unset: the one place the rest
-- of the addon reads minProfit, minROI and vendorMinProfit from. Data.DEFAULTS takes its defaults
-- from here (Market reaches no other module).
M.THRESHOLDS = {
    minProfit = 100, -- copper per resale deal
    minROI = 0.2, -- resale return on the money spent
    vendorMinProfit = 10, -- copper per unit of a vendor deal
    -- A whole vendor deal must bring this much and this return. 0 here (unwired): Data.DEFAULTS
    -- gives a profile 10 silver and 5%. In one scan 4,077 of 4,093 lots under the vendor price
    -- earned under 10 copper each, and the list showed 64 purchases for 3.85 silver.
    vendorMinDeal = 0,
    vendorMinROI = 0,
    disenchantMaxLoss = 1, -- the highest chance that a disenchant deal loses money; 1 = no limit
}
-- A limit is one saved number in one unit: "percent" or "exact" in s.settingsUnits (Core/Rules.lua
-- lists the fields). A setting without a unit there is in the unit it always had, so the functions
-- below ask only for the other one.
-- NO_LIMIT stands where 0 already means "spend nothing": one deal, one item and the Market reset.
M.NO_LIMIT = -1

-- What a found offer must pass besides the player's limits (Settings, Deal checks), with the value
-- each has until the player changes it. Data.DEFAULTS copies them; a number that takes NO_LIMIT is
-- off with it, a switch is off with false.
M.CHECKS = {
    resaleMinSales = 0.5, -- sales a day at the resale price
    resaleDays = 1, -- days of those sales one resale may buy
    resaleNewUnits = 2, -- units while only one pair of scans (15 minutes) has measured the item
    resaleSeenOnly = true, -- no more units than were ever seen bought at the price
    resaleNeedsData = true, -- an item without measured sales is no resale
    skipNeverSold = true, -- nor is one watched for M.WATCHED_HOURS without a sale
    resetDays = 3, -- days of sales one market reset may buy
    resetMinSaleChance = 0.1, -- the least Sale chance of a whole reset, once its sales are measured well
    resetNeedsGain = true, -- a reset that loses money on average is left out
    resetMaxLots = 40, -- auctions of one reset: more is too much to buy in clicks
    resetMaxCuts = 1, -- undercuts expected before its units sell
    capUsual = true, -- without a sale seen, a resale asks no more than the usual price
    capPaid = true, -- nothing asks more than buyers were seen paying
    capGap = true, -- a reset stays under a jump in the listed prices
    capSources = true, -- no reset where own and shared scans disagree on the price
    hideOverGold = true, -- resales and resets over the gold limits are left out
    countHeld = true, -- units held count towards the days of sales
    lowerUnsold = true, -- stock that does not sell lowers Est./day
    carryLimit = true, -- no more of a unique item than the character can carry
    bidTime = 1, -- the longest time left of a bid: 0 = 30 min, 1 = 2 h, 2 = 12 h, 3 = any
    bidMinSales = 0.5, -- sales a day before a bid counts on the auction price
    bidsKept = 100, -- bids kept from a scan
    tripMinReturn = 0.25, -- return of a trip between houses: the neutral one has few buyers
    disenchantKnown = true, -- disenchant deals only for a character who knows Disenchant
    scanRows = 40, -- cheapest auctions kept of each item of a full scan
}
function M.check(s, key)
    local value = s and s[key]
    if value == nil then
        return M.CHECKS[key]
    end
    return value
end
local check = M.check

-- A check that is a most: math.huge without a limit.
function M.checkMost(s, key)
    local value = check(s, key)
    return value == M.NO_LIMIT and math.huge or value
end
local checkMost = M.checkMost

function M.unit(s, key)
    local units = s and s.settingsUnits
    return type(units) == "table" and units[key] or nil
end

-- A profit of `share` of what the sale brings is a return of share / (1 - share) on the cost.
function M.returnOf(share)
    share = tonumber(share)
    if not U.finite(share) or share <= 0 then
        return 0
    end
    return share < 1 and share / (1 - share) or math.huge
end

-- A minimum profit as copper and as a return: one of the two is 0, by the unit of the setting.
local function profitFloor(s, key, default)
    local value = tonumber(s[key]) or default
    if not U.finite(value) or value < 0 then
        value = 0
    end
    if M.unit(s, key) == "percent" then
        return 0, M.returnOf(value)
    end
    return value, 0
end

-- dealMinProfit and dealMinROI (Settings -> Every deal) raise each kind's own limit: a whole deal of
-- any kind must bring that much and that return.
function M.floors(s)
    s = s or {}
    local profit, share = profitFloor(s, "dealMinProfit", 0)
    local roi = tonumber(s.dealMinROI) or 0
    return profit, math.max(U.finite(roi) and math.max(0, roi) or 0, share)
end

-- The least profit and return of a resale. The Sniper asks for each browsed row: no table is built.
function M.resaleFloors(s)
    s = s or M.THRESHOLDS
    local profit, roi = M.floors(s)
    local resale, resaleROI = profitFloor(s, "minProfit", M.THRESHOLDS.minProfit)
    return math.max(resale, profit), math.max(s.minROI or M.THRESHOLDS.minROI, roi, resaleROI)
end

-- The least profit of one unit sold to a merchant who pays `vendor` for it.
local function vendorUnit(s, vendor)
    local value = s.vendorMinProfit or M.THRESHOLDS.vendorMinProfit
    if M.unit(s, "vendorMinProfit") == "percent" then
        return U.finite(vendor) and math.ceil(vendor * value - 1e-6) or 0
    end
    return value
end

-- The settings the thresholds come from, as they were when `base` was worked out. A page asks for
-- every row, and working them out again each time was a quarter of a redraw.
local FROM = {
    "dealMinProfit",
    "dealMinROI",
    "minProfit",
    "minROI",
    "vendorMinDeal",
    "vendorMinROI",
}
local base, fromValue, fromUnit = nil, {}, {}
local function baseThresholds(s)
    local units = type(s.settingsUnits) == "table" and s.settingsUnits or nil
    local same = base ~= nil
    for i = 1, #FROM do
        local key = FROM[i]
        local value, unit = s[key], units and units[key]
        if fromValue[i] ~= value or fromUnit[i] ~= unit then
            fromValue[i], fromUnit[i], same = value, unit, false
        end
    end
    if not same then
        local d = M.THRESHOLDS
        local profit, roi = M.floors(s)
        local deal, dealROI = profitFloor(s, "vendorMinDeal", d.vendorMinDeal)
        base = {}
        base.minProfit, base.minROI = M.resaleFloors(s)
        base.vendorMinDeal = math.max(deal, profit)
        base.vendorMinROI = math.max(s.vendorMinROI or d.vendorMinROI, roi, dealROI)
    end
    return base
end

-- `vendor`: the vendor price of one unit, for a profit per unit set as a share of it. `out` is
-- filled instead of a new table, for a caller that asks for every row of a list.
function M.thresholds(s, vendor, out)
    s = s or {}
    local from = baseThresholds(s)
    out = out or {}
    out.minProfit, out.minROI = from.minProfit, from.minROI
    out.vendorMinProfit = vendorUnit(s, vendor)
    out.vendorMinDeal, out.vendorMinROI = from.vendorMinDeal, from.vendorMinROI
    -- A sum of chances equal to the limit can lie a hair above it.
    out.maxLoss = (s.disenchantMaxLoss or M.THRESHOLDS.disenchantMaxLoss) + 1e-9
    return out
end

-- The gold limits: the unit each always had, "gold" a number of gold, "copper" and "percent" a share of
-- `gold` (copper). The other unit is a share, or copper. Returns copper, or nil without a limit.
M.GOLD_LIMITS = {
    spendShare = "percent",
    itemShare = "percent",
    medianShare = "percent",
    medianItemGold = "gold",
    medianDayGold = "gold",
    allMaxGold = "gold",
    spendLimit = "gold",
    sniperMinPrice = "copper",
    sniperMaxPrice = "copper",
}
M.ZERO_IS_NO_LIMIT = { allMaxGold = true, spendLimit = true, sniperMinPrice = true, sniperMaxPrice = true }
function M.goldLimit(s, key, gold, default)
    local value = tonumber(s and s[key]) or default or 0
    if not U.finite(value) then
        value = default or 0
    end
    if value == M.NO_LIMIT or M.ZERO_IS_NO_LIMIT[key] and value <= 0 then
        return nil
    end
    local first = M.GOLD_LIMITS[key]
    local unit = M.unit(s, key) or (first == "percent" and "percent" or "exact")
    if unit == "percent" then
        return math.floor(math.max(0, gold or 0) * math.max(0, value) + 1e-6)
    elseif first == "gold" then
        return math.floor(math.max(0, value) * 10000 + 0.5)
    end
    return math.floor(math.max(0, value))
end

-- What a merchant is expected to pay after the player's margin (Settings -> Vendor safeguards).
-- Second value: whether the margin took anything.
function M.vendorEstimate(price, s)
    local margin = tonumber(s and s.vendorMargin) or 0
    if not U.finite(margin) or margin <= 0 then
        return price, false
    end
    if M.unit(s, "vendorMargin") == "exact" then
        return math.max(1, price - math.floor(margin)), true
    end
    return math.max(1, math.floor(price * (1 - math.min(90, margin) / 100))), true
end

-- Units of `available` left on the shelf for other buyers. A share is rounded down, so a single
-- unit is still a deal.
function M.leftForOthers(s, available)
    local value = tonumber(s and s.leaveLots) or 0
    if not U.finite(value) or value <= 0 then
        return 0
    end
    if M.unit(s, "leaveLots") == "percent" then
        return math.floor(available * math.min(1, value) + 1e-6)
    end
    return math.floor(value)
end

-- The smallest profit a notice is shown for, of a deal that costs `cost`.
function M.alertFloor(s, cost)
    local value = tonumber(s and s.alertMinProfit) or 0
    if M.unit(s, "alertMinProfit") == "percent" then
        return math.ceil((cost or 0) * value - 1e-6)
    end
    return value
end

-- Selling (Settings -> Selling). `held`: units of one item in the bags and on sale together, so a
-- share does not shrink with every click that posts a part of them.
--   reserveUnits  units kept in the bags. A share is rounded down: 10% of a single sword is none,
--                 and rounded up it would never be posted.
--   postUnits     the most units one click posts, nil without a cap (a share of 100%)
--   lotCap        the most lots of one item on sale, nil without a cap; `lots` = the lots the whole
--                 stock would make
--   relistGain    what a new post must bring over the old one: `net` is one unit at the old price
--                 after the cut
function M.reserveUnits(s, held)
    local value = tonumber(s and s.reserveShare) or 0
    if not U.finite(value) or value <= 0 then
        return 0
    end
    if M.unit(s, "reserveShare") == "exact" then
        return math.floor(value)
    end
    return math.floor(held * math.min(1, value) + 1e-6)
end

function M.postUnits(s, held)
    local value = tonumber(s and s.stackShare) or 1
    if not U.finite(value) or value <= 0 then
        return nil
    end
    if M.unit(s, "stackShare") == "exact" then
        return math.max(1, math.floor(value))
    end
    return value < 1 and math.max(1, math.ceil(held * value - 1e-6)) or nil
end

function M.lotCap(s, lots)
    local value = tonumber(s and s.listingCap) or 0
    if not U.finite(value) or value <= 0 then
        return nil
    end
    if M.unit(s, "listingCap") == "percent" then
        return math.max(1, math.ceil(lots * math.min(1, value) - 1e-6))
    end
    return math.floor(value)
end

function M.relistGain(s, net, qty)
    local value = tonumber(s and s.relistGain) or 0
    if not U.finite(value) or value <= 0 then
        return 0
    end
    return (M.unit(s, "relistGain") == "exact" and value or math.max(0, net) * value) * qty
end

-- What a sale must bring per unit after the cut to cover `cost` with the least profit wanted.
function M.sellCost(s, cost)
    local value = tonumber(s and s.sellMinReturn) or 0.05
    value = U.finite(value) and math.max(0, value) or 0.05
    if M.unit(s, "sellMinReturn") == "exact" then
        return cost + value
    end
    return M.tidy(cost * (1 + value))
end

-- Copper worked out with a percent, without the noise of binary fractions: 900 * 1.08 came out a hair above
-- 972 and 540 / 1.08 a hair below 500, so a price or a bid at the limit went a whole step off.
function M.tidy(copper)
    return math.floor(copper * 10000 + 0.5) / 10000
end

-- A price limit of the Selling page (undercutPercent, minPricePercent, maxPricePercent) in copper:
-- a share of `price`, or the copper typed. Nil when the setting is 0, or when a share has no price.
function M.priceLimit(s, key, price)
    local value = tonumber(s and s[key]) or 0
    if not U.finite(value) or value <= 0 then
        return nil
    end
    if M.unit(s, key) == "exact" then
        return value
    end
    return U.finite(price) and price * value or nil
end

-- The long price of an item: an average of its usual prices with a 30-day half-life, one number
-- (h.lp) kept for items traded often enough to have daily records. A usual price far above it is a
-- market at its peak; far below, a dip. Its time is the scan's (h.scan.at) before the new one.
M.LONG_HALF_LIFE = 30 * 86400
function M.recordLong(h, market, now, before)
    if type(h) ~= "table" or not U.finite(market) or market <= 0 or type(h.days) ~= "table" then
        return
    end
    -- h.lpAt: since when the long price is kept (one kept before lpAt existed counts from now).
    if not U.finite(h.lp) or h.lp <= 0 or not U.finite(before) then
        h.lp, h.lpAt = market, now
        return
    end
    h.lpAt = U.finite(h.lpAt) and h.lpAt or now
    local weight = 1 - 0.5 ^ (math.max(0, now - before) / M.LONG_HALF_LIFE)
    h.lp = h.lp + (market - h.lp) * weight
end

-- The usual price against the long one: "peak" at 30% or more above it, "dip" at 25% or more below,
-- else "normal"; with the ratio and the long price. Nil until the long price is a week old: a
-- younger one is little more than the usual price itself. A peak passes (the long price is where
-- the market comes back to), so a resale that asks M.PEAK_HIGH times the long price or more is less
-- likely to sell. Sales at that price reached 90% of the predicted rate.
M.LONG_MIN_DAYS, M.PEAK_RATIO, M.DIP_RATIO, M.PEAK_HIGH, M.PEAK_CHANCE = 7, 1.3, 0.75, 1.6, 0.9
function M.longTrend(h, now)
    if type(h) ~= "table" or not U.finite(h.lp) or h.lp <= 0 or not U.finite(h.lpAt) then
        return nil
    end
    now = now or M.env.clock()
    if not U.finite(now) or now - h.lpAt < M.LONG_MIN_DAYS * 86400 then
        return nil
    end
    local usual = M.usual(h)
    if not U.finite(usual) or usual <= 0 then
        return nil
    end
    local ratio = usual / h.lp
    local state = ratio >= M.PEAK_RATIO and "peak" or ratio <= M.DIP_RATIO and "dip" or "normal"
    return state, ratio, h.lp
end

-- The gap rule: listings cheapest first ({unit, qty}); once 15% of the units are passed, a lot
-- dearer than the one before by more than half is where the real market ends and the asking
-- prices nobody pays begin. Returns the last price before that jump, or nil without one.
M.GAP_SHARE, M.GAP_RATIO = 0.15, 1.5
function M.gapPrice(rows)
    local total = 0
    for _, r in ipairs(rows or {}) do
        total = total + (r.qty or 0)
    end
    if total <= 0 then
        return nil
    end
    local seen = 0
    for i, r in ipairs(rows) do
        local prev = rows[i - 1]
        if prev and seen >= total * M.GAP_SHARE and r.unit > prev.unit * M.GAP_RATIO then
            return prev.unit
        end
        seen = seen + (r.qty or 0)
    end
    return nil
end

-- A listing above this asks a price nobody pays: a chestplate that goes for 1g stood at 90g, and a resale
-- was to sell just under it. On one house 4.4% of the units listed asked over three times the usual price, and
-- 0.6% of the units sold went for that. What the item long cost and what buyers paid count too. nil without a usual price.
M.FAKE_RATIO = 3
function M.fakeAbove(h, paidTop)
    local usual = M.usual(h)
    if not usual then
        return nil
    end
    return M.FAKE_RATIO * math.max(usual, U.finite(h.lp) and h.lp or 0, paidTop or M.paidTop(h) or 0)
end

-- The most to pay for what is worth `value` once bought (money it brings: a merchant's price, the
-- auction net after the cut and the deposit, a disenchant value), the one rule of Bids, Sniper,
-- Disenchant and the vendor deals:
--   vendor        value - vendorMinProfit (at least 1c): the setting is per unit
--   other routes  both the minimum profit and the minimum return: min(value - minProfit,
--                 value / (1 + minROI))
-- `perUnit`: `value` is one unit of a deal whose size is not known yet (the Sniper's filter), so
-- only the return is asked here; the minimum profit is judged on the whole deal later.
function M.maxBuy(value, route, s, perUnit)
    if not U.finite(value) or value <= 0 then
        return nil
    end
    s = s or M.THRESHOLDS
    if route == "vendor" then
        return value - math.max(1, vendorUnit(s, value))
    end
    local minProfit, minROI = M.resaleFloors(s)
    local byReturn = value / (1 + math.max(0, minROI))
    if perUnit then
        return math.floor(M.tidy(byReturn))
    end
    return math.floor(M.tidy(math.min(value - minProfit, byReturn)))
end

-- A ladder at a selling price the player typed: what one unit may cost for the return the settings ask,
-- how many stand at or under that, and what they bring after the cut and the deposit. The sales are not
-- asked, because the price is the player's own guess. `item`: { id, key, kind, settings }.
function M.flipAt(rows, price, item)
    if not U.finite(price) or price <= 0 then
        return nil
    end
    local value = M.unitNet(item.id, item.kind, item.key, price)
    local limit = math.max(0, M.maxBuy(value, "flip", item.settings, true) or 0)
    local qty, cost = 0, 0
    for _, r in ipairs(rows) do
        if r.unit <= limit then
            qty, cost = qty + r.qty, cost + r.qty * r.unit
        end
    end
    local deposit = qty > 0 and M.postDeposit(item.id, item.kind, qty) or 0
    return {
        mode = "flip",
        exit = price,
        maxUnit = limit,
        qty = qty,
        cost = cost,
        profit = M.net(price, qty) - cost - deposit,
    }
end

-- One item turned into another by hand: `take` units of what is bought make `give` of what is sold.
-- `o`: { lots = { { unit, qty } }, sell = price of one made, perDay = units of it that still sell in a day,
-- take, give, cut, deposit = expected loss on one made, settings }. Buys the cheapest lots that leave the
-- return the settings ask, in whole runs, and makes no more than a day sells. Nil when it does not pay.
function M.convert(o)
    if not U.finite(o.sell) or o.sell <= 0 then
        return nil
    end
    local deposit = o.deposit or 0
    local value = (M.net(o.sell, o.give, o.cut) - deposit * o.give) / o.take
    local limit = M.maxBuy(value, "flip", o.settings, true)
    local runs = math.floor((o.perDay or 0) / o.give)
    if not limit or runs < 1 then
        return nil
    end
    local lots, there = {}, 0
    for _, lot in ipairs(o.lots or {}) do
        if lot.unit <= limit then
            lots[#lots + 1], there = lot, there + lot.qty
        end
    end
    runs = math.min(runs, math.floor(there / o.take))
    if runs < 1 then
        return nil
    end
    table.sort(lots, function(a, b)
        return a.unit < b.unit
    end)
    local qty, makes = runs * o.take, runs * o.give
    local left, cost, maxUnit = qty, 0, nil
    for _, lot in ipairs(lots) do
        local n = math.min(left, lot.qty)
        if n <= 0 then
            break
        end
        left, cost, maxUnit = left - n, cost + n * lot.unit, lot.unit
    end
    local profit = math.floor(M.net(o.sell, makes, o.cut) - deposit * makes - cost)
    if profit <= 0 or profit < M.resaleFloors(o.settings) then
        return nil
    end
    return {
        qty = qty,
        makes = makes,
        maxUnit = maxUnit,
        cost = cost,
        sell = o.sell,
        profit = profit,
        perDay = o.perDay,
    }
end

-- An item the player watches, at its lowest price now. `sells`: what one unit sells for, nil while that is
-- not known. `facts`: { id, key, kind, max = the player's own most for it, measured = its sales were seen,
-- own = the lowest auction is the player's }. It pays at or under the limit, and without a price of the
-- player's own only where buyers were seen, because an asking price alone is no buyer.
function M.listVerdict(lowest, sells, facts, settings)
    local out = { sells = U.finite(sells) and sells > 0 and sells or nil }
    if facts.max then
        out.buyUpTo = facts.max
    elseif out.sells then
        local value = M.unitNet(facts.id, facts.kind, facts.key, out.sells)
        out.buyUpTo = math.max(0, M.maxBuy(value, "flip", settings, true) or 0)
    end
    out.pays = out.buyUpTo ~= nil
        and U.finite(lowest)
        and lowest > 0
        and lowest <= out.buyUpTo
        and not facts.own
        and (facts.max ~= nil or facts.measured == true)
    return out
end

local function qtyAbove(buckets, price)
    local qty = 0
    for b, q in pairs(buckets) do
        if b % 2 == 0 and buckets[b + 1] >= price then
            qty = qty + q
        end
    end
    return qty
end

local function levelsAbove(buckets, market)
    local levels, above = M.LEVELS, {}
    for i = 1, #levels do
        above[i] = 0
    end
    if U.finite(market) then
        for b, q in pairs(buckets) do
            if b % 2 == 0 then
                local unit = buckets[b + 1]
                for i = 1, #levels do
                    if unit < levels[i] * market then
                        break
                    end
                    above[i] = above[i] + q
                end
            end
        end
    end
    return above
end

-- Sales between two full scans, per price level. Units priced at or above LEVELS[i] x market that
-- left the auction house between two scans (up to 3 hours apart) count as sold at that level.
-- Cheap lots bought by other resellers do not raise the higher levels; expired or cancelled
-- auctions count too (an upper bound) and new listings hide sales (a lower bound). Decays with a
-- 2-day half-life. `h` is the item's saved history table and is updated in place.
-- `sold` ({ [price] = units }, optional): the sales the lot comparison confirmed for this pair of
-- scans. When given, units sold above each level come from it instead of the units that went
-- missing, which also counts auctions cancelled, expired or moved to another price.
function M.recordFlow(h, buckets, market, now, sold)
    local prev = h.scan
    local above = levelsAbove(buckets, market)
    if
        type(prev) == "table"
        and U.finite(prev.at)
        and prev.at < now
        and now - prev.at <= 3 * 3600
        and U.finite(prev.market)
        and type(prev.above) == "table"
    then
        local hours = (now - prev.at) / 3600
        local f = h.flow
        if type(f) ~= "table" or type(f.sold) ~= "table" then
            f = { hours = 0, sold = { 0, 0, 0, 0 }, pairs = 0, at = now }
        end
        local decay = 0.5 ^ (math.max(0, now - (f.at or now)) / (48 * 3600))
        -- Hours watched, not decayed: what a level that never saw a unit go was watched for (the
        -- unseen-sales chance of M.advice). Saves from before it start from the decayed hours.
        f.watched = (U.finite(f.watched) and f.watched or f.hours) + hours
        f.hours = f.hours * decay + hours
        local current = not sold and (prev.market == market and above or levelsAbove(buckets, prev.market))
        for i, level in ipairs(M.LEVELS) do
            local gone
            if sold then
                gone = 0
                for price, units in pairs(sold) do
                    if price >= level * prev.market then
                        gone = gone + units
                    end
                end
            else
                gone = math.max(0, (prev.above[i] or 0) - current[i])
            end
            f.sold[i] = (f.sold[i] or 0) * decay + gone
        end
        -- The levels were measured against the market of the scan before (prev.market), and
        -- demandAt maps a price to a level through f.market, so it keeps that one. With the new
        -- market, once the cheap units sold and the usual price doubled, units gone at the old
        -- price read as sold at nearly twice it.
        f.pairs, f.at, f.market = math.min(99, (f.pairs or 0) + 1), now, prev.market
        h.flow = f
    end
    local last = type(h.scan) == "table" and h.scan or nil
    M.recordLong(h, market, now, last and last.at or nil)
    -- was/wasAt: the scan before, which the "price fell" warning compares with (M.warnings).
    h.scan = U.scanRow(now, market, above, last and last.market, last and last.at)
end

-- What makes buying or posting an item riskier at the moment, from the player's own scans of the
-- last day: { flood = { units, usual }, crowd = { sellers, usual }, drop = { was, now } }, each only
-- when true. flood: twice as many units listed as on a usual day. crowd: half as many sellers again.
-- drop: the price 15% under the scan before. "Usual" is the median of at least M.WARN_DAYS earlier
-- days (h.days[].n units, .o sellers).
M.WARN_DAYS, M.WARN_AGE = 3, 86400
M.WARN_DROP = 0.85
local function usualDay(values)
    return #values >= M.WARN_DAYS and wholeMedian(values) or nil
end

function M.warnings(h, now)
    local out = {}
    local scan = type(h) == "table" and h.scan
    if type(scan) ~= "table" or not U.finite(scan.at) or now - scan.at > M.WARN_AGE then
        return out
    end
    local today, units, sellers, selling = math.floor(scan.at / 86400), {}, {}, nil
    for _, d in ipairs(type(h.days) == "table" and h.days or {}) do
        if d.d == today then
            selling = d.o
        elseif d.d and d.d < today then
            units[#units + 1] = d.n
            sellers[#sellers + 1] = d.o
        end
    end
    local usual = usualDay(units)
    if usual and U.finite(h.units) and h.units >= 2 * usual and h.units >= usual + 5 then
        out.flood = { units = h.units, usual = usual }
    end
    usual = usualDay(sellers)
    if usual and selling and selling >= 1.5 * usual and selling >= usual + 3 then
        out.crowd = { sellers = selling, usual = usual }
    end
    if
        U.finite(scan.was)
        and U.finite(scan.market)
        and scan.at - (scan.wasAt or 0) <= M.WARN_AGE
        and scan.market <= M.WARN_DROP * scan.was
    then
        out.drop = { was = scan.was, now = scan.market }
    end
    return out
end

-- Estimated units per day sold at or above 85% of `price`, rounded to the level that does not
-- overcount. pairs = 0 means not enough scans yet (two scans make one pair).
function M.demandAt(h, price)
    local lots = U.finite(price) and M.lotDemand(h, price)
    if lots then
        return lots
    end
    local f = h and h.flow
    if
        type(f) ~= "table"
        or type(f.sold) ~= "table"
        or not U.finite(f.market)
        or f.market <= 0
        or not U.finite(price)
        or not U.finite(f.hours)
        or f.hours <= 0
    then
        return { pairs = 0, perDay = 0 }
    end
    local want, level = M.SOLD_FLOOR * price / f.market, nil
    for i, x in ipairs(M.LEVELS) do
        if x >= want then
            level = i
            break
        end
    end
    -- Above the highest level nothing was measured: sales below it are not sales at this price.
    local sold = level and f.sold[level] or 0
    return { pairs = f.pairs or 0, perDay = sold / (f.hours + M.PRIOR_HOURS) * 24, sold = sold, hours = f.hours }
end

-- Time of the week. Each scan's usual price is compared with the item's long-run baseline; the
-- ratio is averaged per weekday (7) and per part of the day (4: night, morning, day, evening)
-- as two separate factors, so a few weeks of scans are enough. price ~ base x day[w] x part[p].
-- Stored compactly in h.t = { b = baseline, w = {7}, wn = {7}, p = {4}, pn = {4} }.
-- Thousands of items in one scan share a timestamp. Convert that timestamp once.
local slotAt, slotDay, slotPart, slotDate
local function timingSlot(now)
    if now and now == slotAt and date == slotDate then
        return slotDay, slotPart
    end
    local t = date("*t", now)
    slotAt, slotDate = now, date
    slotDay, slotPart = t.wday, math.floor(t.hour / 6) + 1
    return slotDay, slotPart
end
M.slot = timingSlot

-- Whether `hour` (0-23) is in [from, to), a span that may run past midnight.
function M.inHours(hour, from, to)
    if from < to then
        return hour >= from and hour < to
    end
    return hour >= from or hour < to
end

-- Whether `now` falls in a timing slot: its hour window when it has one, else its part of the day.
function M.inSlot(slot, now)
    if slot.from and slot.to then
        return M.inHours(date("*t", now).hour, slot.from, slot.to)
    end
    local _, part = timingSlot(now)
    return part == slot.p
end

local function addTimingSample(values, counts, i, ratio)
    local n = math.min((counts[i] or 0) + 1, 20)
    local old = values[i] or 1
    values[i] = old + (ratio - old) / n
    counts[i] = n
end

function M.recordTiming(h, market, now, units)
    if not U.finite(market) or market <= 0 then
        return
    end
    local t = type(h.t) == "table" and h.t or { w = {}, wn = {}, p = {}, pn = {} }
    h.t = t
    if not U.finite(t.b) or t.b <= 0 then
        t.b = market
        return
    end
    local ratio = math.max(0.2, math.min(5, market / t.b))
    local w, p = timingSlot(now)
    addTimingSample(t.w, t.wn, w, ratio)
    addTimingSample(t.p, t.pn, p, ratio)
    -- How much is listed at each part of the day against how much usually is (M.postTime).
    if U.finite(units) and units > 0 then
        if U.finite(t.ub) and t.ub > 0 then
            ratio = math.max(0.2, math.min(5, units / t.ub))
            t.u, t.un = t.u or {}, t.un or {}
            addTimingSample(t.u, t.un, p, ratio)
            t.ub = t.ub + (units - t.ub) * 0.05
        else
            t.ub = units
        end
    end
    t.b = t.b + (market - t.b) * 0.05
end

-- recordTiming averages strictly positive ratios. The lowest product is the lowest
-- weekday times the lowest part, and likewise for the highest. Keep the first tie.
local function timingRange(values, counts, size, minimum)
    local n = 0
    local low, high, first, last
    for i = 1, size do
        if (counts[i] or 0) >= minimum then
            n = n + 1
            local f = values[i] or 1
            if not low or f < low then
                low, first = f, i
            end
            if not high or f > high then
                high, last = f, i
            end
        end
    end
    return n, low, high, first, last
end

-- Website history is a sliding window. Recompute from the distinct chart slots on demand;
-- replaying a pack must never add another month's observations to the player's scan counters.
local RESIDUAL_LIMIT = math.log(1.5)
local function residual(price, base)
    return math.max(-RESIDUAL_LIMIT, math.min(RESIDUAL_LIMIT, math.log(price / base)))
end

-- As in the site's marketTiming: shrink the median log premium towards zero with
-- two neutral observations, then centre the factors at a geometric mean of one.
local function factors(samples, size)
    local values, sum, n = {}, 0, 0
    for i = 1, size do
        local group = samples[i]
        if group then
            values[i] = M.median(group) * #group / (#group + 2)
            sum, n = sum + values[i], n + 1
        end
    end
    for i, value in pairs(values) do
        values[i] = math.exp(value - sum / n)
    end
    return values
end

-- The same 24 clock hours apply to thousands of items. Let the client convert each
-- timestamp once, including any clock change during the observation window.
local hourParts, partsAt, partsDate
local function localParts(hour)
    if partsAt ~= hour or date ~= partsDate then
        hourParts, partsAt, partsDate = {}, hour, date
        for i = hour - M.HOURS_KEPT + 1, hour do
            local _, p = timingSlot(i * 3600)
            hourParts[i] = p
        end
    end
    return hourParts
end

local function historyTiming(h, now)
    local hours = M.rangePrices(h, now, "hours")
    local fromSite
    for _, point in ipairs(hours) do
        if point.site then
            fromSite = true
            break
        end
    end
    if not fromSite then
        return
    end
    local today = math.floor(now / 86400)
    local month = M.rangePrices(h, now, "month")
    local n = #month - (#month > 0 and month[#month].d == today and 1 or 0)
    local t = { w = {}, p = {}, wn = {}, pn = {}, site = true, hours = #hours, dates = n }
    if #hours < 6 or n < 4 then
        return t
    end
    local byHour = localParts(math.floor(now / 3600))
    local periods, prices = {}, {}
    for _, point in ipairs(hours) do
        local p = byHour[point.d]
        periods[p] = periods[p] or {}
        t.pn[p] = (t.pn[p] or 0) + 1
        periods[p][t.pn[p]] = point.v
        prices[#prices + 1] = point.v
    end
    -- One rolling 24-hour block: six consecutive prices do not make six independent days.
    local level = M.median(prices)
    for i, group in pairs(periods) do
        periods[i] = #group >= 2 and { residual(M.median(group), level) } or nil
    end
    t.p = factors(periods, 4)

    -- A daily observation belongs to a UTC calendar day, never to midnight in the
    -- player's time zone. Leave the incomplete day out of the weekday estimate.
    local dates, daily, weekdays = {}, {}, {}
    for _, point in ipairs(month) do
        if point.d < today then
            dates[point.d] = point.v
            daily[#daily + 1] = point.v
        end
    end
    level = M.median(daily)
    for day, value in pairs(dates) do
        local window = {}
        for d = day - 3, day + 3 do
            window[#window + 1] = dates[d]
        end
        local w = (day + 4) % 7 + 1 -- 1970-01-01 was Thursday
        weekdays[w] = weekdays[w] or {}
        t.wn[w] = (t.wn[w] or 0) + 1
        weekdays[w][t.wn[w]] = residual(value, #window >= 3 and M.median(window) or level)
    end
    t.w = factors(weekdays, 7)
    return t
end

local function pattern(t, now)
    local days, lowDay, highDay, lowW, highW = timingRange(t.w, t.wn, 7, 1)
    local parts, lowPart, highPart, lowP, highP = timingRange(t.p, t.pn, 4, 2)
    local result = { ready = false, days = days, parts = parts, model = t, preliminary = t.site }
    if days < 4 or parts < 3 then
        return result
    end
    local w, p = timingSlot(now)
    if highDay / lowDay < 1.005 and highPart / lowPart < 1.005 then
        result.flat = true
        return result
    end
    if t.site then
        w = (math.floor(now / 86400) + 4) % 7 + 1
        if highDay / lowDay < 1.005 then
            lowDay, highDay, lowW, highW = 1, 1, nil, nil
        end
        if highPart / lowPart < 1.005 then
            lowPart, highPart, lowP, highP = 1, 1, nil, nil
        end
    end
    result.ready = true
    result.low = { f = lowDay * lowPart, w = lowW, p = lowP, preliminary = t.site }
    result.high = { f = highDay * highPart, w = highW, p = highP, preliminary = t.site }
    result.now = (lowW and t.w[w] or 1) * (lowP and t.p[p] or 1)
    result.spread = result.high.f / result.low.f - 1
    return result
end

-- The cheapest and dearest two hours of the day in the player's clock, from the site's two-week
-- profile (h.hp: price by UTC hour as a factor of the item's average). Six-hour blocks such as
-- "6 PM - 12 AM" were too wide to act on. The site sends a profile only for an item whose dearest and
-- cheapest hour differ by more than chance, about 1 in 50. Nil without one, or when it is older than
-- 3 days.
M.HOUR_WINDOW = 2

-- The factors by UTC hour, 0 to 23: read from the site's own text (24 numbers x1000 in base 36), or
-- the table an earlier release saved.
function M.hourFactors(hp)
    local f = type(hp) == "table" and hp.f
    if type(f) == "table" then
        return f
    elseif type(f) ~= "string" then
        return nil
    end
    local out, hour = {}, 0
    for field in f:gmatch("[^%.]+") do
        local v = tonumber(field, 36)
        out[hour] = U.finite(v) and v > 0 and v <= 1e4 and v / 1000 or nil
        hour = hour + 1
    end
    return hour == 24 and out or nil
end

function M.hourWindow(h, now)
    local hp = type(h) == "table" and h.hp
    if type(hp) ~= "table" or not U.finite(hp.n) or hp.n < 5 then
        return nil
    end
    if U.finite(hp.at) and U.finite(now) and now - hp.at > 3 * 86400 then
        return nil
    end
    local hourly = M.hourFactors(hp)
    if not hourly then
        return nil
    end
    local day = math.floor((now or 0) / 86400) * 86400
    local best, worst
    for start = 0, 23 do
        local sum, n = 0, 0
        for i = 0, M.HOUR_WINDOW - 1 do
            local f = hourly[(start + i) % 24]
            if U.finite(f) and f > 0 then
                sum, n = sum + f, n + 1
            end
        end
        if n == M.HOUR_WINDOW then
            local f = sum / n
            if not best or f < best.f then
                best = { f = f, utc = start }
            end
            if not worst or f > worst.f then
                worst = { f = f, utc = start }
            end
        end
    end
    if not best or worst.f / best.f < 1.01 then
        return nil
    end
    local function clock(slot)
        local t = date("*t", day + slot.utc * 3600)
        slot.from = t.hour
        slot.to = (t.hour + M.HOUR_WINDOW) % 24
        local _, part = timingSlot(day + slot.utc * 3600)
        slot.p = part
        return slot
    end
    return { low = clock(best), high = clock(worst), days = hp.n }
end

local function partTiming(h, now)
    local t = type(h) == "table" and h.t
    local measured
    if
        type(t) == "table"
        and type(t.w) == "table"
        and type(t.p) == "table"
        and type(t.wn) == "table"
        and type(t.pn) == "table"
    then
        measured = pattern(t, now)
        if measured.ready or measured.flat then
            return measured
        end
    end
    if type(h) == "table" and h.siteHours and U.finite(now) then
        local site = historyTiming(h, now)
        if site then
            return pattern(site, now)
        end
    end
    return measured or { ready = false }
end

-- The six-hour pattern of the scans and the site, with the two-hour window of the site's profile
-- in place of its cheapest and dearest parts when there is one (`hours`). Whether the item is dear
-- right now (`now`, `spread`) comes from its own pattern alone: that one promised +16% and the price
-- stood 16% higher, while the profile promised +19% and the price was no higher than usual.
function M.timing(h, now)
    local result = partTiming(h, now)
    local window = M.hourWindow(h, now)
    if not window then
        return result
    end
    local out = {}
    for k, v in pairs(result) do
        out[k] = v
    end
    if not result.ready then
        out.now, out.spread = 1, 0
    end
    out.ready, out.flat, out.preliminary, out.hours = true, nil, nil, true
    out.low, out.high = window.low, window.high
    return out
end

-- Whether a pattern is worth naming a time for: hours the site found, or parts of the day that
-- differ by 5%.
function M.showTimes(timing)
    return timing and timing.ready and (timing.hours or timing.spread >= 0.05) or false
end

-- Best time to post: the part of the day (1 night, 2 morning, 3 day, 4 evening, local time) when
-- the item has asked the most, and among equals when the fewest were listed; and the dearest
-- weekday. { part, price (factor), listed (factor, or nil), day (1 Sunday), dayPrice }, or nil
-- while the pattern is not known. It reads the six-hour pattern alone: the site's hour profile has
-- no model of the parts of the day to weigh.
function M.postTime(h, now)
    local timing = partTiming(h, now)
    if not timing.ready then
        return nil, timing.flat
    end
    local t = timing.model
    if timing.preliminary then
        local high = timing.high
        return { part = high.p, day = high.w, price = t.p[high.p], dayPrice = t.w[high.w], preliminary = true }
    end
    local best
    for p = 1, 4 do
        if (t.pn[p] or 0) >= 2 then
            local price = t.p[p] or 1
            local listed = t.un and (t.un[p] or 0) >= 2 and t.u[p] or nil
            local score = price / math.sqrt(math.sqrt(listed or 1))
            if not best or score > best.score then
                best = { part = p, price = price, listed = listed, score = score }
            end
        end
    end
    for w = 1, 7 do
        if (t.wn[w] or 0) >= 1 and (not best.day or (t.w[w] or 1) > best.dayPrice) then
            best.day, best.dayPrice = w, t.w[w] or 1
        end
    end
    return best
end

-- Display metadata for the existing demand model. Unknown is not an observed zero; old
-- estimates stay numeric but carry the age of the last usable full-scan pair.
-- `quiet`: the hours watched, not decayed, since the last sale counted at the price (nil in saves
-- from before that count); `hours` decays with the sales.
local quietHours -- with M.recordSales, below

-- A listed day with no sales counts towards the average. A gap in the
-- scans does not. Keep local observations separate from the site's sample.
function M.dailySales(h, now, span, site)
    if type(h) ~= "table" then
        return nil
    end
    local today = math.floor((now or M.env.clock()) / 86400)
    span = span or M.MONTH_KEPT
    if site and h.fd then
        -- The days up to this one hold prices of another collector and no sales (F.Share, "fd"). Counted as
        -- days without a sale, they made the item look hard to sell.
        span = math.min(span, today - h.fd)
        if span < 1 then
            return nil
        end
    end
    local first = today - span + 1
    local retained = site and h.siteSoldDays or not site and h.localSoldDays
    local units, covered, last, oldest = M.env.soldDays(h, first, today, site)
    if not units then
        local days = h.days
        if type(days) ~= "table" then
            if not retained then
                return nil
            end
            days = {}
        end
        units, covered, last = 0, 0, nil
        oldest = days[1] and days[1].d
        for _, day in ipairs(days) do
            local d = type(day) == "table" and day.d
            if type(d) == "number" and d >= first and d <= today then
                local shared = U.dayShared(day)
                local sold
                if site and shared then
                    sold = day.ls and (day.cs or 0) or day.s or 0
                elseif not site then
                    sold = day.ls or not shared and day.s or U.dayLm(day) and 0
                end
                if type(sold) == "number" and sold >= 0 and sold < huge then
                    units, covered = units + sold, covered + 1
                    last = d
                end
            end
        end
    end
    if retained or units > 0 then
        local before = oldest or today + 1
        local prices = site and h.sharedDays or not site and h.mo
        local older, sum, latest = M.ringBefore(retained, today, span, before)
        local counted = 0
        units = units + sum
        if latest then
            last = math.max(last or latest, latest)
        end
        if units > 0 and prices then
            counted = M.ringBefore(prices, today, span, before)
        end
        covered = covered + math.max(older, counted)
    end
    -- A single price observation with no sales is not a measured zero.
    if covered == 0 or units <= 0 then
        return nil
    end
    return {
        units = units,
        days = covered,
        hours = covered * 24,
        perDay = units / covered,
        at = not site and h.scan and h.scan.at or last * 86400,
    }
end

-- A partial Quick Scan may leave an empty flow record. That is not evidence
-- against measured local daily sales, and must not hide them behind a site estimate.
local function dailyFallback(out, daily, price, now)
    if daily and U.finite(price) and price > 0 then
        out.known, out.perDay, out.hours, out.at, out.daily = true, daily.perDay, daily.hours, daily.at, daily
        out.age = U.finite(now) and math.max(0, now - daily.at) or nil
        out.stale = out.age ~= nil and out.age > 3 * 3600
        out.pairs, out.quiet = 0, nil
    end
    return out
end

function M.saleability(h, price, now)
    local out = { known = false, pairs = 0, stale = false }
    local s = type(h) == "table" and h.sales
    if type(s) == "table" and (s.pairs or 0) >= 1 and U.finite(price) and price > 0 then
        local d = M.lotDemand(h, price)
        out.pairs, out.at, out.hours = s.pairs, s.at, s.hours
        out.quiet = quietHours(s, 0.85 * price)
        if out.at and U.finite(now) then
            out.age = math.max(0, now - out.at)
            out.stale = out.age > 3 * 3600
        end
        if d then
            out.known, out.perDay, out.lots = true, d.perDay, true
            local daily = (out.pairs < M.RELIABLE_PAIRS or out.stale) and M.dailySales(h, now)
            if daily then
                out.perDay = M.withPrior(out.perDay, out.hours, daily.perDay)
                out.daily = daily
            end
        else
            return dailyFallback(out, M.dailySales(h, now), price, now)
        end
        return out
    end
    local daily = M.dailySales(h, now)
    local f = type(h) == "table" and h.flow
    if type(f) ~= "table" then
        return dailyFallback(out, daily, price, now)
    end
    out.pairs = U.finite(f.pairs) and math.max(0, f.pairs) or 0
    out.at = U.finite(f.at) and f.at or nil
    out.hours = U.finite(f.hours) and f.hours > 0 and f.hours or nil
    -- A level's units gone only decay and never reach 0 again: none seen there is none in all the
    -- hours watched.
    out.quiet = U.finite(f.watched) and f.watched or nil
    if out.at and U.finite(now) then
        out.age = math.max(0, now - out.at)
        out.stale = out.age > 3 * 3600
    end
    if
        out.pairs < 1
        or not out.hours
        or type(f.sold) ~= "table"
        or not U.finite(f.market)
        or f.market <= 0
        or not U.finite(price)
        or price <= 0
        or 0.85 * price / f.market > M.LEVELS[#M.LEVELS]
    then
        return dailyFallback(out, daily, price, now)
    end
    for i = 1, #M.LEVELS do
        if not U.finite(f.sold[i]) or f.sold[i] < 0 then
            return dailyFallback(out, daily, price, now)
        end
    end
    local demand = M.demandAt(h, price)
    if U.finite(demand.perDay) and demand.perDay >= 0 then
        out.known, out.perDay = true, demand.perDay
    end
    if daily and out.known and (out.pairs < M.RELIABLE_PAIRS or out.stale) then
        out.perDay = M.withPrior(out.perDay, out.hours, daily.perDay)
        out.daily = daily
    end
    return out
end

-- Usual price of an item and when it was measured: the player's own last scan, or a scan another
-- player shared (F.Share) when that one is newer. Returns price, time, sharer (nil when own).
function M.usual(h)
    if type(h) ~= "table" then
        return nil
    end
    local own = type(h.scan) == "table" and U.finite(h.scan.market) and h.scan.market > 0 and h.scan or nil
    local shared = type(h.shared) == "table" and U.finite(h.shared.m) and h.shared.m > 0 and h.shared or nil
    if shared and (not own or (shared.at or 0) > (own.at or 0)) then
        return shared.m, shared.at, shared.from or "?"
    end
    if own then
        return own.market, own.at
    end
end

-- Sales tracked auction by auction
-- A full scan lists the auctions of an item in the order they were created, with a time-left band
-- (0 = under 30 minutes, 1 = up to 2 hours, 2 = up to 12 hours, 3 = longer). Comparing two scans
-- lot by lot tells sales apart from expiry and cancelling:
--  * a lot that got smaller was partly bought (an auction can only be cancelled as a whole);
--  * a lot that disappeared counts as sold only if it could not have expired in between (its band
--    guaranteed more time than passed) and no cheaper lot of the item survived (buyers take the
--    cheapest first, so a vanished lot above a surviving cheaper one was cancelled or reposted).
-- Lots are stored as flat triples {price, count, band, price, count, band, ...}.
M.BAND_MIN = { [0] = 0, [1] = 1800, [2] = 7200, [3] = 43200 }
M.LOTS = 300 -- lots kept per item between scans (the oldest, which is where sales are seen)
M.SALE_HALF_LIFE = 3 * 86400

-- The seller of a lot as a short number, so lots can be told apart by seller without keeping
-- names: 0 = unknown (no owner in the scan). Two sellers can share a tag (1 in 16 million).
local MAX_OWNER_TAGS = 8192
function M.ownerTag(owner, cache)
    if type(owner) ~= "string" or owner == "" then
        return 0
    end
    local known = cache and cache[owner]
    if known then
        return known
    end
    local h = 5381
    for i = 1, #owner do
        h = (h * 33 + owner:byte(i)) % 16777213
    end
    if cache and (cache[0] or 0) < MAX_OWNER_TAGS then
        cache[owner] = h + 1
        cache[0] = (cache[0] or 0) + 1
    end
    return h + 1
end

function M.packOwners(owners)
    local parts = {}
    for i = 1, math.min(#owners, M.LOTS) do
        parts[i] = string.format("%d", owners[i] or 0)
    end
    return parts[1] and table.concat(parts, ",") or nil
end

function M.unpackOwners(text)
    local out = {}
    if type(text) == "string" then
        for n in text:gmatch("%d+") do
            out[#out + 1] = tonumber(n)
        end
    end
    return out
end

local function compatible(prev, i, cur, k, po, co)
    local a, b = 3 * i - 2, 3 * k - 2
    if prev[a] ~= cur[b] or cur[b + 1] > prev[a + 1] or cur[b + 2] > prev[a + 2] then
        return false
    end
    -- Both sellers known and different: not the same lot (one taken down, another posted).
    local o1, o2 = po and po[i] or 0, co and co[k] or 0
    return o1 == 0 or o2 == 0 or o1 == o2
end

-- Units sold between two scans `dt` seconds apart: total and { [price] = units }, then the whole
-- lots that vanished among them ({ price, count, owner, ... }: sales only once a later scan shows
-- they were not posted again, see M.confirmGone), the new lots of `cur` that are not the repost of
-- a lot that vanished ({ ["price:count"] = lots }) and the sellers of those new lots
-- ({ [owner tag] = lots }). `prevOwners`/`curOwners` (optional): the seller tag of each lot
-- (M.ownerTag). A lot that vanished while its seller posted a new lot of the item, at any price or
-- count, was taken down and posted again (undercutting), not sold: seen in game as sales that
-- never happened, which made an item look ten times as wanted as it was. A new lot of an unknown
-- seller says nothing of the kind unless its price is the same too: in Blizzard's hourly data, where
-- lots have ids, a lot of the same size came no more often after the cheapest one was gone than in
-- any other hour.
-- Buyers of a commodity get the cheapest units first, so of all lots at most one is left bought in
-- part, and everything under it was bought. A scan has no ids: every other lot that seems to have
-- shrunk went as a whole while a smaller one was posted at its price. Reading those as sales made
-- 2.7 times the units really sold.
function M.trackSales(prev, cur, dt, prevOwners, curOwners)
    local np, nc = math.floor(#prev / 3), math.floor(#cur / 3)
    local match = {}
    local k = 1
    for i = 1, np do
        if k <= nc and prev[3 * i - 1] == cur[3 * k - 1] and compatible(prev, i, cur, k, prevOwners, curOwners) then
            match[i] = k
            k = k + 1
        end
    end
    -- New lots by price, and what tells without a look at each whether a lot can be among them: the least
    -- time left of every size, the smallest size and the sellers.
    local free, offered = {}, {}
    for n = k, nc do
        local p, qty = cur[3 * n - 2], cur[3 * n - 1]
        free[p] = free[p] or {}
        table.insert(free[p], n)
        local new = offered[p] or { bands = {}, least = qty, owners = {} }
        offered[p] = new
        new.bands[qty] = math.min(new.bands[qty] or 3, cur[3 * n])
        new.least = math.min(new.least, qty)
        new.owners[curOwners and curOwners[n] or 0] = true
    end
    local cheapest = math.huge
    for i = 1, np do
        local price, qty = prev[3 * i - 2], prev[3 * i - 1]
        local new = not match[i] and offered[price]
        local owner = prevOwners and prevOwners[i] or 0
        if new and (new.bands[qty] or 4) <= prev[3 * i] and (owner == 0 or new.owners[0] or new.owners[owner]) then
            local list = free[price]
            for n, c in ipairs(list) do
                if cur[3 * c - 1] == qty and compatible(prev, i, cur, c, prevOwners, curOwners) then
                    match[i] = c
                    table.remove(list, n)
                    break
                end
            end
        end
        if match[i] then
            cheapest = math.min(cheapest, price)
        end
    end
    -- The lot bought in part: the dearest that no untouched lot undercuts, and of its price the one
    -- that lost the fewest units.
    local part, place, bought
    local tried = {}
    for i = 1, np do
        local price, qty = prev[3 * i - 2], prev[3 * i - 1]
        local new = not match[i] and price <= cheapest and offered[price]
        local above = not part or price > prev[3 * part - 2]
        local owner = prevOwners and prevOwners[i] or 0
        local kind = new and new.least < qty and price .. ":" .. qty .. ":" .. prev[3 * i] .. ":" .. owner
        if kind and not tried[kind] and (above or price == prev[3 * part - 2]) then
            tried[kind] = true
            for n, c in ipairs(free[price]) do
                local less = qty - cur[3 * c - 1]
                if less > 0 and (above or less < bought) and compatible(prev, i, cur, c, prevOwners, curOwners) then
                    part, place, bought, above = i, n, less, false
                end
            end
        end
    end
    local sold, byPrice, boughtUpTo = 0, {}, -math.huge
    local function add(price, units)
        sold = sold + units
        byPrice[price] = (byPrice[price] or 0) + units
    end
    if part then
        boughtUpTo = prev[3 * part - 2]
        match[part] = table.remove(free[boughtUpTo], place)
        cheapest = math.min(cheapest, boughtUpTo)
        add(boughtUpTo, bought)
    end
    -- A lot that vanished while a new lot of the same price and count appeared was posted again
    -- (cancelled and reposted, or expired and reposted), not sold: the new one runs longer, so it
    -- does not match as the same lot. In game one seller's 65-80 silver bracers were read as sales
    -- this way while the item sold at 3-4 silver, and resale prices came out ten times too high.
    local reposted, gone, sellers = {}, {}, {}
    -- New lots posted below the cheapest lot of the scan before: undercuts, the measure of how
    -- quickly the item's sellers answer each other (see F.Trade.fightPlan).
    local before, undercuts = math.huge, 0
    for i = 1, np do
        before = math.min(before, prev[3 * i - 2])
    end
    for _, list in pairs(free) do
        for _, n in ipairs(list) do
            if cur[3 * n - 2] < before then
                undercuts = undercuts + 1
            end
            local key = cur[3 * n - 2] .. ":" .. cur[3 * n - 1]
            reposted[key] = (reposted[key] or 0) + 1
            local o = curOwners and curOwners[n] or 0
            if o > 0 then
                sellers[o] = (sellers[o] or 0) + 1
            end
        end
    end
    for i = 1, np do
        local price, count, band = prev[3 * i - 2], prev[3 * i - 1], prev[3 * i]
        if not match[i] and price < boughtUpTo then
            add(price, count)
        elseif not match[i] then
            local key = price .. ":" .. count
            local o = prevOwners and prevOwners[i] or 0
            if (reposted[key] or 0) > 0 then
                reposted[key] = reposted[key] - 1
            elseif o > 0 and (sellers[o] or 0) > 0 then
                sellers[o] = sellers[o] - 1 -- the same seller posted again: a repost
            elseif (M.BAND_MIN[band] or 0) >= dt and price <= cheapest then
                add(price, count)
                gone[#gone + 1] = price
                gone[#gone + 1] = count
                gone[#gone + 1] = o
            end
        end
    end
    return sold, byPrice, gone, reposted, sellers, undercuts
end

-- Sales between two complete searches of one item, `dt` seconds apart. A search answers with units
-- per price, not auction by auction, so this counts less than a scan can: only units gone at or
-- below the cheapest price still listed (buyers take the cheapest first), from lots that could not
-- have expired in between or that stood under a price some units were bought at. Units newly listed at
-- another price are other sellers' lots and hide no sale (see M.trackSales). `prev` and `cur` are
-- search rows { unit, qty, band (may be nil) }. Returns { [price] = units sold }, empty when nothing
-- was sold.
function M.lookSales(prev, cur, dt)
    local before, after, band = {}, {}, {}
    local function each(rows, fn)
        if type(rows) == "table" and type(rows[1]) == "number" then
            for i = 1, #rows, 3 do
                fn(rows[i], rows[i + 1], rows[i + 2] >= 0 and rows[i + 2] or nil)
            end
        else
            for _, r in ipairs(rows or {}) do
                fn(r.unit, r.qty, r.band)
            end
        end
    end
    each(prev, function(unit, qty, timeBand)
        before[unit] = (before[unit] or 0) + qty
        if timeBand then
            band[unit] = math.min(band[unit] or timeBand, timeBand)
        end
    end)
    each(cur, function(unit, qty)
        after[unit] = (after[unit] or 0) + qty
    end)
    local floor = math.huge
    for price in pairs(after) do
        if before[price] then
            floor = math.min(floor, price)
        end
    end
    local reached = floor < math.huge and after[floor] < before[floor]
    local sold = {}
    for price, units in pairs(before) do
        local gone = units - (after[price] or 0)
        local through = reached and price < floor
        local lasting = not band[price] or (M.BAND_MIN[band[price]] or 0) >= dt
        if gone > 0 and price <= floor and (through or lasting) then
            sold[price] = gone
        end
    end
    return sold
end

-- New lots of a scan as { ["price:count"] = lots }: every lot, when there is nothing to compare with.
function M.lotKeys(seq)
    local keys = {}
    for i = 1, #seq - 2, 3 do
        local key = seq[i] .. ":" .. seq[i + 1]
        keys[key] = (keys[key] or 0) + 1
    end
    return keys
end

-- Sellers of a scan's lots as { [owner tag] = lots } (unknown sellers left out).
function M.lotSellers(owners)
    local out = {}
    for _, o in ipairs(owners or {}) do
        if o > 0 then
            out[o] = (out[o] or 0) + 1
        end
    end
    return out
end

-- Whole lots that vanished are only suspected sales: the seller may have cancelled the auction and
-- post it again later (the price and count come back as a new lot), and the time-left bands cannot
-- tell that apart. A suspect is confirmed by the next scan of the item (up to M.CONFIRM_WITHIN
-- later) when no new lot of the same price and count appeared there, or when the item is gone from
-- the house altogether. A lot that shrank confirms a partial sale: an auction can be
-- cancelled only as a whole. `fresh` is the new lots of that next scan (taken as they are used);
-- adds the confirmed units to byPrice and returns how many lots turned out to be reposts.
-- `sellers` (optional, { [owner tag] = lots } of that next scan's new lots): a suspect whose seller
-- posted the item again is a repost too, whatever the new price or count. Suspects are
-- { price, count, owner, ... } (owner 0 = unknown).
M.CONFIRM_WITHIN = 3 * 3600
function M.confirmGone(pending, fresh, byPrice, sellers)
    local reposts = 0
    for i = 1, #pending - 2, 3 do
        local price, count, o = pending[i], pending[i + 1], pending[i + 2] or 0
        local key = price .. ":" .. count
        if (fresh[key] or 0) > 0 then
            fresh[key] = fresh[key] - 1
            reposts = reposts + 1
        elseif o > 0 and sellers and (sellers[o] or 0) > 0 then
            sellers[o] = sellers[o] - 1
            reposts = reposts + 1
        else
            byPrice[price] = (byPrice[price] or 0) + count
        end
    end
    return reposts
end

function M.packPending(gone)
    local parts = {}
    for i = 1, math.min(#gone, 3 * M.LOTS) - 2, 3 do
        parts[#parts + 1] = string.format("%.0f:%d:%d", gone[i], gone[i + 1], gone[i + 2] or 0)
    end
    return parts[1] and table.concat(parts, ",") or nil
end

-- Suspects as { price, count, owner, ... }; older saves without the owner read as owner 0.
function M.unpackPending(text)
    local list = {}
    if type(text) == "string" then
        for entry in text:gmatch("[^,]+") do
            local p, c, o = entry:match("^([%d%.]+):(%d+):?(%d*)$")
            if p then
                list[#list + 1] = tonumber(p)
                list[#list + 1] = tonumber(c)
                list[#list + 1] = tonumber(o) or 0
            end
        end
    end
    return list
end

function M.packLots(seq)
    local n = math.min(#seq, 3 * M.LOTS)
    local parts = {}
    for i = 1, n, 3 do
        parts[#parts + 1] = string.format("%.0f:%d:%d", seq[i], seq[i + 1], seq[i + 2])
    end
    return table.concat(parts, ",")
end

function M.unpackLots(text)
    local seq = {}
    if type(text) ~= "string" then
        return seq
    end
    for p, c, b in text:gmatch("([%d%.]+):(%d+):(%d)") do
        seq[#seq + 1] = tonumber(p)
        seq[#seq + 1] = tonumber(c)
        seq[#seq + 1] = tonumber(b)
    end
    return seq
end

-- Adds the sales seen between two scans to the item's decayed sale distribution h.sales =
-- { hours, pairs, at, b = price histogram of sold units, confirmedUnits, lots, log, recent }. Returns the
-- units added. `lots` (optional, { [price] = units }): the part of byPrice that are whole lots
-- confirmed gone; the rest are lots bought in part (confirmed sales). What each figure is made of:
--   confirmedUnits / lots   decayed units of each kind, for the evidence shown with every estimate
--   log           the last M.SALE_LOG sales: "time:price:units:kind" (p = part of a lot, l = lot)
--   recent        units seen per scan pair, the last 12 pairs
--   watched       hours watched, not decayed; soldAt: when the last sale at each price was (below)
-- One-off sweeps: a pair that saw more than M.SWEEP times the median of the pairs before it (at
-- least 3) is counted at that ceiling: one buyer clearing a shelf (often another reseller) is no
-- daily demand, and counting it whole let one scan pair decide a day of buying. Ordinary evenings
-- come in bursts as well: at 3 times the median, Est./day added up to 71% of what sold.
M.SALE_LOG = 30
M.SWEEP = 10

-- The unseen-sales chance of M.advice needs the hours an item was watched since its last sale at
-- a price. s.hours decays (3-day half-life): it levels off near 104 hours, and stays under a day
-- for a player who scans a few hours a day, so months without a sale read as four days at most.
-- Kept beside it: s.watched, the hours of scan pairs without decay, and s.soldAt = { price,
-- watched, ... }, the last sale at each price as s.watched was then: prices rising, those hours
-- falling (a sale also answers for every price below it, so the older ones it covers go).
M.SOLD_AT = 8
local function noteSold(s, price)
    local list = {}
    for i = 1, #s.soldAt - 1, 2 do
        if s.soldAt[i] > price then
            list[#list + 1], list[#list + 2] = s.soldAt[i], s.soldAt[i + 1]
        end
    end
    if not list[2] or list[2] < s.watched then
        table.insert(list, 1, s.watched)
        table.insert(list, 1, price)
    end
    -- Over M.SOLD_AT the dearest, oldest sale is forgotten: as if nothing sold that high.
    while #list > 2 * M.SOLD_AT do
        list[#list], list[#list - 1] = nil, nil
    end
    s.soldAt = list
end

-- Hours watched since the last sale at or above `price`; nil for sales saved before the count.
function quietHours(s, price)
    if not U.finite(s.watched) then
        return nil
    end
    local list = type(s.soldAt) == "table" and s.soldAt or {}
    for i = 1, #list - 1, 2 do
        if list[i] >= price then
            return math.max(0, s.watched - list[i + 1])
        end
    end
    return s.watched
end

-- `undercuts` (optional): new lots posted below the cheapest lot of the scan before, kept decayed
-- in s.cuts like the sales (M.undercutRate).
function M.recordSales(h, byPrice, dt, now, lots, undercuts)
    local s = type(h.sales) == "table" and h.sales or { hours = 0, pairs = 0, at = now, b = {} }
    s.b = type(s.b) == "table" and s.b or {}
    -- The units of s.b that came from whole lots that vanished (M.LOT_WEIGHT), by price.
    s.bl = type(s.bl) == "table" and s.bl or {}
    local total = 0
    for price, units in pairs(byPrice) do
        if price > 0 and units > 0 then
            total = total + units
        end
    end
    local scale = 1
    local decay = 0.5 ^ (math.max(0, now - (s.at or now)) / M.SALE_HALF_LIFE)
    s.rates = type(s.rates) == "table" and s.rates or {}
    s.recent = nil -- counts per pair of the older model: pairs of different lengths are not alike
    s.sweeps = (s.sweeps or 0) * decay
    -- Sales kept from older formulas (F.Data.commitStats) count as measured again after as many
    -- new pairs as a reliable sample needs; what they held decays meanwhile.
    if s.legacy and dt > 0 then
        s.newPairs = (s.newPairs or 0) + 1
        if s.newPairs >= M.RELIABLE_PAIRS then
            s.legacy, s.newPairs = nil, nil
        end
    end
    if dt > 0 then
        local hours = dt / 3600
        local swept = false
        if #s.rates >= 3 then
            local sorted = {}
            for i, v in ipairs(s.rates) do
                sorted[i] = v
            end
            local ceiling = math.max(5, M.SWEEP * M.median(sorted) * hours)
            if total > ceiling then
                scale, swept = ceiling / total, true
            end
        end
        s.sweeps = s.sweeps + (swept and 1 or 0)
        s.pairsSeen = (s.pairsSeen or s.pairs or 0) * decay + 1
        s.rates[#s.rates + 1] = total * scale / math.max(hours, 1 / 60)
        U.keepNewest(s.rates, 12)
    end
    s.confirmedUnits = (s.confirmedUnits or 0) * decay
    s.lots = (s.lots or 0) * decay
    s.cuts = (s.cuts or 0) * decay + (dt > 0 and undercuts or 0)
    if dt > 0 then
        if (undercuts or 0) > 0 and now > (s.cutAt or 0) then
            s.priorCutAt, s.cutAt = s.cutAt or 0, now
        elseif not s.cutAt then
            s.cutAt = 0
        end
    end
    s.log = type(s.log) == "table" and s.log or {}
    -- Saves from before s.watched start it from their decayed hours (the measure used until then).
    s.watched = (U.finite(s.watched) and s.watched or U.finite(s.hours) and s.hours or 0) + dt / 3600
    s.soldAt = type(s.soldAt) == "table" and s.soldAt or {}
    s.hours = (s.hours or 0) * decay + dt / 3600
    for _, hist in ipairs({ s.b, s.bl }) do
        for b, units in pairs(hist) do
            if b % 2 == 0 then
                if units * decay < 0.01 then
                    hist[b], hist[b + 1] = nil, nil
                else
                    hist[b] = units * decay
                end
            end
        end
    end
    local sold = 0
    for price, units in pairs(byPrice) do
        if price > 0 and units > 0 then
            local counted = units * scale
            M.bucketAdd(s.b, price, counted)
            sold = sold + counted
            local whole = math.min(units, lots and lots[price] or 0)
            s.lots = s.lots + whole * scale
            if whole > 0 then
                M.bucketAdd(s.bl, price, whole * scale)
            end
            s.confirmedUnits = s.confirmedUnits + (units - whole) * scale
            if whole > 0 then
                s.log[#s.log + 1] = string.format("%d:%.0f:%d:l", now, price, whole)
            end
            if units - whole > 0 then
                s.log[#s.log + 1] = string.format("%d:%.0f:%d:p", now, price, units - whole)
            end
            noteSold(s, price)
        end
    end
    U.keepNewest(s.log, M.SALE_LOG)
    M.forgetLog(s.log)
    if dt > 0 then
        s.pairs = math.min(99, (s.pairs or 0) + 1)
    end
    s.at = now
    h.sales = s
    return sold
end

-- What the sales of an item rest on, for the evidence shown with Est./day and Sells at:
-- { units, confirmedUnits, lots, hours, pairs, buys, low, median, high, sweeps, at } from the sales at or
-- above `floor` (all with nil); nil without any sale seen.
function M.saleEvidence(h, floor)
    local s = type(h) == "table" and h.sales
    if type(s) ~= "table" or type(s.log) ~= "table" or not s.log[1] then
        return nil
    end
    local prices, units, buys, confirmedUnits, lots, at = {}, 0, 0, 0, 0, nil
    for _, entry in ipairs(s.log) do
        local t, price, n, kind = entry:match("^(%d+):([%d%.]+):(%d+):(%a)$")
        price, n = tonumber(price), tonumber(n)
        if price and n and (not floor or price >= floor) then
            buys, units = buys + 1, units + n
            if kind == "l" then
                lots = lots + n
            else
                confirmedUnits = confirmedUnits + n
            end
            for _ = 1, math.min(n, 50) do
                prices[#prices + 1] = price
            end
            at = math.max(at or 0, tonumber(t) or 0)
        end
    end
    if buys == 0 then
        return nil
    end
    local median = wholeMedian(prices)
    return {
        units = units,
        confirmedUnits = confirmedUnits,
        lots = lots,
        buys = buys,
        hours = s.hours,
        pairs = s.pairs,
        low = prices[1],
        median = median,
        high = prices[#prices],
        sweeps = s.sweeps or 0,
        at = at,
    }
end

-- Find the median and the higher percentile in one pass over the same sorted buckets.
local function soldQuantile(h, share, need)
    local s = type(h) == "table" and h.sales
    if type(s) ~= "table" or type(s.b) ~= "table" then
        return nil
    end
    local keys, total = {}, 0
    for b, units in pairs(s.b) do
        if b % 2 == 0 then
            keys[#keys + 1] = b
            total = total + units
        end
    end
    if total < (need or 3) then
        return nil
    end
    if #keys > 1 then
        table.sort(keys)
    end
    local seen = 0
    local median, upper
    for _, b in ipairs(keys) do
        seen = seen + s.b[b]
        if not median and seen >= total * 0.5 then
            median = math.floor(s.b[b + 1])
        end
        if not upper and seen >= total * 0.75 then
            upper = math.floor(s.b[b + 1])
        end
        if seen >= total * share then
            return math.floor(s.b[b + 1]), median, upper, total
        end
    end
end

-- True when the item's lots were watched long enough (an hour of scan pairs) to have seen a sale.
M.WATCHED_HOURS = 1
function M.watched(h)
    local s = type(h) == "table" and h.sales
    return type(s) == "table" and U.finite(s.hours) and s.hours >= M.WATCHED_HOURS
end

-- Typical price of the units seen sold (median), or nil without at least 3 sales.
function M.salePrice(h)
    return (soldQuantile(h, 0.5, 3))
end

-- Outliers may be reposts. Never count on more than this multiple of the median sale.
M.CAP_SPREAD = 3
local function cappedSale(h, share)
    local cap, median = soldQuantile(h, share, 0.5)
    if cap and median then
        cap = math.min(cap, math.floor(median * M.CAP_SPREAD))
    end
    return cap
end

-- Even a single confirmed sale limits the price.
function M.saleCap(h)
    return cappedSale(h, 0.75)
end

-- The price level of other sellers a new lot has to beat. Buyers take the cheapest first, so units
-- that sell within M.QUICK_HOURS are gone before they matter: undercutting one cheap unit of an
-- item that sells hundreds a day sold the whole stock for it, while Deals advised buying that unit
-- and asking the next price. `rows`: others' lots { unit, qty }, cheapest first. Returns the level,
-- and the units listed below it (0: the cheapest lot counts).
M.QUICK_HOURS = 1
function M.priceLevel(h, rows, trust)
    if not (rows and rows[1]) then
        return nil, 0
    end
    local ahead, level = 0, rows[1].unit
    for i = 1, #rows - 1 do
        ahead = ahead + (rows[i].qty or 1)
        local higher = rows[i + 1].unit
        local d = M.lotDemand(h, higher)
        if not d or d.pairs < 2 or ahead > d.perDay * (trust or 1) / 24 * M.QUICK_HOURS then
            break
        end
        level = higher
    end
    local below = 0
    for _, r in ipairs(rows) do
        if r.unit < level then
            below = below + (r.qty or 1)
        end
    end
    return level, below
end

-- The one price to sell at, the same on every page (the tooltip's recommendation, the Sell page,
-- the Resale exit), and why:
--   "undercut"  one step under the cheapest lot others leave on sale (o.cheapest), unless it asks
--               more than o.limit (the maximum share of the usual price): such a lot is ignored
--   "sales"     at most what buyers really paid (o.cap, M.saleCap): asking prices above it do not sell
--   "usual"     one step under the usual price, when no lot is to undercut
-- o: kind, usual (the usual price, or the player's normal price), cap, cheapest, limit, undercut
-- (function(price), U.below by default). Returns price, why; nil without any price.
function M.postPrice(o)
    local cap = U.finite(o.cap) and o.cap > 0 and o.cap or nil
    local sells, sellsWhy = U.finite(o.usual) and o.usual > 0 and o.usual or nil, "usual"
    if cap and (not sells or cap < sells) then
        sells, sellsWhy = cap, "sales"
    end
    local price, why
    if U.finite(o.cheapest) and not (sells and U.finite(o.limit) and o.cheapest > o.limit) then
        price, why = (o.undercut or U.below)(o.cheapest), "undercut"
    elseif sells then
        price, why = U.stepDown(sells), sellsWhy
    end
    if price and cap and price > U.stepDown(cap) then
        price, why = U.stepDown(cap), "sales"
    end
    return price, why
end

-- Units of the sold-units histogram at or above `floor`, split into units bought out of a lot in
-- part (confirmed) and units of whole lots that vanished (inferred: M.LOT_WEIGHT). Saves without the
-- split (s.bl) count every unit as confirmed, as before.
local function soldAbove(s, floor)
    local all = qtyAbove(type(s.b) == "table" and s.b or {}, floor)
    local lots = type(s.bl) == "table" and math.min(all, qtyAbove(s.bl, floor)) or 0
    return all - lots, lots
end
M.soldAbove = soldAbove

-- A whole lot that vanished is no purchase seen: its seller may have taken it down. It counts as this
-- share of a sale in Est./day. In Blizzard's hourly data the cheapest lots vanish 5 to 13 times as often
-- as the lots far behind them, which nobody buys: about 1 in 7 was taken down. At half a sale Est./day
-- came to 57-79% of what sold in the next two days, at this share to 97-103%.
M.LOT_WEIGHT = 0.85
-- The same for Sale chance, where buyers count and not units: whole lots go several at once to one of them.
M.SALE_LOT_WEIGHT = 0.5
-- A sale at this share of a price or more counts as a sale at the price (Est./day and Sale chance alike). The
-- site's Sale chance counts from 95%: that is closer over days of sales, and worse over the few hours one
-- player's scans watch.
M.SOLD_FLOOR = 0.85

-- Units per day sold at or above 85% of `price` from the lot-tracked sales; nil without data.
-- sold = effective units (part-lot units + M.LOT_WEIGHT x whole-lot units), units = all units
-- seen gone, lots = the whole-lot units among them.
local function lotDemand(h, price)
    local s = type(h) == "table" and h.sales
    if type(s) ~= "table" or (s.pairs or 0) < 1 or not U.finite(s.hours) or s.hours <= 0 then
        return nil
    end
    local saleChance, lots = soldAbove(s, M.SOLD_FLOOR * price)
    local units = saleChance + M.LOT_WEIGHT * lots
    return {
        pairs = s.pairs,
        perDay = units / (s.hours + M.PRIOR_HOURS) * 24,
        sold = units,
        units = saleChance + lots,
        lots = lots,
        hours = s.hours,
    }
end
M.lotDemand = lotDemand

-- Chances of sales
-- The negative binomial behind Sale chance and the anti-undercut plan (Trade.fightPlan): see the
-- Anti-undercut comment in Trade.lua for the model.
-- The error function (Abramowitz and Stegun 7.1.26), for the normal approximation of the chances
-- of many units (M.saleChances).
local function erf(x)
    local sign = x < 0 and -1 or 1
    x = math.abs(x)
    local t = 1 / (1 + 0.3275911 * x)
    local y = 1
        - (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - 0.284496736) * t + 0.254829592)
            * t
            * math.exp(-x * x)
    return sign * y
end

-- Chances of the units sold in `t` hours when n units sold in h hours watched (M.saleChances):
-- the negative binomial of a Gamma(n + 1/2, (h + M.PRIOR_HOURS) / 24) rate. Returns tail(k) =
-- P(N >= k); a normal approximation beyond M.CHANCE_TERMS units.
M.CHANCE_TERMS = 20000
function M.saleChances(sold, hours, t, prior, priorHours)
    local shape = math.max(0, U.finite(sold) and sold or 0) + (U.finite(prior) and prior > 0 and prior or 0.5)
    local exposure = (
        math.max(0, U.finite(hours) and hours or 0) + (U.finite(priorHours) and priorHours or M.PRIOR_HOURS)
    ) / 24
    local days = math.max(0, U.finite(t) and t or 0) / 24
    if days <= 0 then
        return function(k)
            return k <= 0 and 1 or 0
        end
    end
    local p = exposure / (exposure + days) -- the chance of "no sale" in each step of the mixture
    local mean = shape * (1 - p) / p
    local sd = math.sqrt(mean / p)
    local tails = { [0] = 1 }
    local log1p = math.log(1 - p)
    -- log P(N = n), stepped n by n: kept as a log, a term too small for a number is still exact.
    local logTerm = shape * math.log(p)
    local below, n = 0, 0
    -- Past the mean the terms only shrink. Once one is too small to change `below`, no later one can,
    -- and every further tail is the last one: a lot behind thousands of units stepped through them
    -- all, two fifths of the time a full scan took to evaluate.
    local settled
    return function(k)
        if k <= 0 then
            return 1
        end
        if settled and k > n and k <= M.CHANCE_TERMS then
            return settled
        end
        if k > M.CHANCE_TERMS then
            local z = (k - 0.5 - mean) / math.max(sd, 1e-9)
            return math.max(0, math.min(1, 1 - 0.5 * (1 + erf(z / math.sqrt(2)))))
        end
        while n < k do
            local sum = below + math.exp(logTerm)
            if sum == below and n > mean then
                settled = tails[n]
                return settled
            end
            below = sum
            logTerm = logTerm + math.log((n + shape) / (n + 1)) + log1p
            n = n + 1
            tails[n] = math.max(0, math.min(1, 1 - below))
        end
        return tails[k]
    end
end

-- Expected units of a lot of `qty` sold behind `ahead` units, with tail(k) = P(N >= k):
-- sum over j = 1..qty of P(N >= ahead + j).
function M.expectedSold(tail, ahead, qty)
    local units = 0
    for j = 1, math.max(0, qty or 0) do
        local p = tail(ahead + j)
        units = units + p
        if p < 1e-6 then
            break
        end
    end
    return units
end

-- The same for a rate a day that is known, but not from which hours: sales come in bursts, so the
-- chances stay as wide as those of half a sale (M.RATE_SHAPE).
-- Past M.RATE_EXACT units the sum over them is the error function to four digits.
M.RATE_SHAPE, M.RATE_EXACT = 0.5, 64
function M.rateChances(perDay, t)
    local mean = perDay * t / 24
    if mean <= 0 then
        return function(k)
            return k <= 0 and 1 or 0
        end
    end
    local near = M.saleChances(0, 24 * M.RATE_SHAPE / perDay, t, M.RATE_SHAPE, 0)
    return function(k)
        if k <= M.RATE_EXACT then
            return near(k)
        end
        return 1 - erf(math.sqrt((k - 0.5) / (2 * mean)))
    end
end

-- Chances of a lot behind `ahead` cheaper units: the buyers of any price (`shelf`) have to clear those
-- and the lot, and as many have to pay the lot's own price (`atPrice`), so the smaller chance counts.
-- Both are tails of P(N >= k). Counting the cheaper units against the buyers of the lot's price alone
-- said 0% for 23,900 lots of which 18% sold one unit (docs/analytics-model.md).
function M.behind(atPrice, shelf, ahead)
    if ahead <= 0 then
        return atPrice
    end
    return function(k)
        return k <= 0 and 1 or math.min(shelf(ahead + k), atPrice(k))
    end
end

-- The probability that buyers take the whole batch at the asking price within the listing period.
--   n     units seen bought at or above M.SOLD_FLOOR of the price (decayed, lot-tracked full
--         scans), in h hours watched; the same sales as Est./day (M.lotDemand)
--   real  a decrease in a lot's size confirms a purchase; a whole lot that vanished may be a
--         reseller clearing it (or a repost), and counts half (M.SALE_LOT_WEIGHT):
--         real = (confirmedUnits + lots / 2) / (confirmedUnits + lots)
--   trust own results of the item (stock that did not sell lowers it, Deals.trust)
--   m     units per purchase at the price (the sale log: units / buys, at least 1): four units
--         bought at once are one buyer, not four. Purchases are what is uncertain, so the chance
--         is that of ceil(qty / m) purchases from n / m seen
--   ahead units buyers take before yours: those listed below the price at the last scan
--         (M.listedBelow). So a lower price raises Sale chance twice (more buyers at 85% of it and up,
--         fewer units before it) and a higher one lowers it twice
--   P     P(B >= ceil((qty + ahead) / m)) for B, the purchases in H hours, a negative binomial with
--         a Gamma((n x real / m + 0.5) x trust, (h + 4) / 24 days) rate (M.saleChances)
--   saleChance  = P x the age of the data (M.freshness), at most M.UNSEEN_CHANCE_MAX while n is 0, and never
--         certain (M.likely)
-- Rivals, a price war and one buyer clearing the shelf take nothing off. The sales were counted
-- while rivals undercut, and their cheaper lots are the queue: taking buyers away once more said
-- 25% where 72% of 48,000 posts sold (docs/analytics-model.md).
-- Returns saleChance, and its parts for the explanation.
M.MAX_LISTING_HOURS = 48
M.SALE_PRIOR, M.SALE_PRIOR_HOURS = 0.5, 4
-- No auction is certain to sell. Lots the formula gives 99% or more sold in 96 cases of 100, in 2 hours in 93, and up to
-- 90% it promises no more than what sold (docs/analytics-model.md). So what is above 90% is drawn together
-- under M.CHANCE_MAX. A plain limit would make neighbouring prices equal, and Best would take the dearer one.
-- Only a merchant buys for certain.
M.CHANCE_RIGHT, M.CHANCE_MAX = 0.9, 0.97
function M.likely(p)
    if p <= M.CHANCE_RIGHT then
        return p
    end
    return M.CHANCE_RIGHT + (math.min(1, p) - M.CHANCE_RIGHT) * (M.CHANCE_MAX - M.CHANCE_RIGHT) / (1 - M.CHANCE_RIGHT)
end
-- The most Sale chance says while nobody was seen paying the price. Such lots sold in 56% of cases for items
-- listed most of the day and in 41 to 45% for the rarely listed ones.
M.UNSEEN_CHANCE_MAX = 0.5
-- Lots of the last scan older than this say nothing of the queue in front of a new lot.
M.LISTED_AGE = 24 * 3600

-- Units other lots offered strictly below `price` at the last scan (h.lots), or 0 when the scan is
-- older than M.LISTED_AGE. Buyers take the cheapest lot first, so these units sell before a lot
-- posted at `price` (the queue, below): posting cheaper jumps them, posting dearer adds them.
-- `queue.ahead`: the units counted by a price check newer than that scan (Trade.unitsBelow).
-- One quote asks at several prices of an item, and a redraw of My items or the plan asks for every stack
-- in the bags again, so the lots read last are kept by their text.
M.LOTS_KEPT = 256
local readLots, readCount = {}, 0
local function lotsOf(text)
    local seq = readLots[text]
    if not seq then
        if readCount >= M.LOTS_KEPT then
            readLots, readCount = {}, 0
        end
        seq = M.unpackLots(text)
        readLots[text], readCount = seq, readCount + 1
    end
    return seq
end
function M.listedBelow(h, price, now, queue)
    if queue and U.finite(queue.ahead) then
        return queue.ahead
    end
    if type(h) ~= "table" or not U.finite(price) or price <= 0 then
        return 0
    end
    if U.finite(now) and U.finite(h.lotsAt) and now - h.lotsAt > M.LISTED_AGE then
        return 0
    end
    local units = 0
    if queue then
        for unit, qty in pairs(queue.remaining) do
            if unit < price then
                units = units + qty
            end
        end
        return units
    end
    if type(h.lots) ~= "string" then
        return 0
    end
    local seq = lotsOf(h.lots)
    for i = 1, #seq, 3 do
        if seq[i] < price then
            units = units + seq[i + 1]
        end
    end
    return units
end
-- Weight of sales data `age` seconds old: half after 30 days. Sale chance worked out from data 1 to 7 days
-- old was right to within a tenth, so its age is shown beside it instead of taken off it.
M.AGE_HALF_LIFE = 30 * 86400
M.SHOW_AGE = 6 * 3600
function M.freshness(age)
    return 0.5 ^ (math.max(0, age or 0) / M.AGE_HALF_LIFE)
end

-- What every Sale chance is made of, once its purchases are counted: `buys` purchases of `m` units each in
-- `hours` watched, `ahead` units before yours. `start`: the purchases assumed before any is seen.
-- `top`: the most the evidence allows. Returns the Sale chance and its parts (`more` holds the rest).
local function batchProbability(buys, start, hours, m, qty, ahead, age, top, more, selling, asTail)
    selling = selling or M.MAX_LISTING_HOURS
    local tail = M.saleChances(buys, hours, selling, start, M.SALE_PRIOR_HOURS)
    local fresh = M.freshness(age)
    if asTail then
        -- Undercuts also values partial fills. One distribution supplies
        -- both expected units and the chance of selling the entire lot.
        return function(k)
            return k <= 0 and 1 or M.likely(math.min(top, tail(math.ceil((k + ahead) / m)) * fresh))
        end
    end
    local need = math.max(1, math.ceil(((qty or 1) + ahead) / m))
    local p = tail(need)
    more.p, more.buys, more.start, more.need, more.perBuy = p, buys, start, need, m
    more.hours, more.selling, more.ahead = hours, selling, ahead
    more.age, more.fresh, more.top = age, fresh, top
    return M.likely(math.min(top, p * fresh)), more
end

-- Seconds since `at`, 0 when either time is not known.
local function ageOf(now, at)
    return U.finite(now) and U.finite(at) and math.max(0, now - at) or 0
end

-- Before lots were tracked over two scans, only the older measure is there: units that
-- disappeared near the price (h.flow), which also counts expired, cancelled and reposted lots.
-- It gives a number too, with every unit counted as a whole lot (real = 1/2), never above
-- M.FLOW_CHANCE_MAX: a disappearance is no purchase seen.
M.FLOW_CHANCE_MAX = 0.5
local function flowSaleChance(h, price, qty, now, trust, queue, selling, asTail)
    local f = type(h) == "table" and h.flow
    if type(f) ~= "table" or (f.pairs or 0) < 1 or not U.finite(price) or price <= 0 then
        return nil
    end
    -- Listings that disappeared, not sales: M.demandAt counts from M.SOLD_FLOOR of the price it is
    -- given, and is asked for one high enough to count from 95% of this price.
    local d = M.demandAt({ flow = f }, price * 0.95 / M.SOLD_FLOOR)
    if not U.finite(d.sold) or not U.finite(d.hours) then
        return nil
    end
    trust = U.finite(trust) and math.max(0, trust) or 1
    local ahead = M.listedBelow(h, price, now, queue)
    return batchProbability(
        d.sold * M.SALE_LOT_WEIGHT * trust,
        M.SALE_PRIOR * trust,
        d.hours,
        1,
        qty,
        ahead,
        ageOf(now, f.at),
        M.FLOW_CHANCE_MAX,
        { units = d.sold, real = M.SALE_LOT_WEIGHT, flow = true },
        selling,
        asTail
    )
end

-- Sale chance from a sales rate measured elsewhere (the site's community scans, Deals.saleChanceOf), when the
-- item has no lots of its own compared over two scans: `perDay` units a day seen over `hours`
-- hours, `at` when the rate was measured. The same chance as M.saleChance (the units listed below
-- the price are the queue, the data loses weight with age), never above M.RATE_CHANCE_MAX: units
-- gone from the listings were not all bought, and the price they went at is not known. A rate of 0
-- gives a Sale chance only with `unsold`: the item was watched for days and none left (Deals.churnEstimate).
M.RATE_CHANCE_MAX = 0.6
function M.rateSaleChance(h, perDay, hours, price, qty, now, at, trust, queue, unsold, selling)
    if not U.finite(perDay) or perDay < 0 or perDay == 0 and not unsold or not U.finite(hours) or hours <= 0 then
        return nil
    end
    if not U.finite(price) or price <= 0 then
        return nil
    end
    trust = U.finite(trust) and math.max(0, trust) or 1
    local sold = perDay * hours / 24
    -- The rate counts units of any price. On days gear cost 2 to 3 times its usual price it sold 0.4 times
    -- as often as at it, and at 5 to 10 times 0.3 times at most, so Sale chance falls as the price rises above
    -- the usual price of today or of the last days, whichever is higher.
    local usual = math.max(M.usual(h) or 0, (M.medianTarget(h, now)) or 0)
    local saleChance, parts = batchProbability(
        sold * trust,
        M.SALE_PRIOR * trust,
        hours,
        1,
        qty,
        M.listedBelow(h, price, now, queue),
        ageOf(now, at),
        M.RATE_CHANCE_MAX,
        { units = sold, real = 1, site = true },
        selling
    )
    return usual > 0 and usual < price and saleChance * usual / price or saleChance, parts
end

-- A price war: the undercuts an hour of an item whose cheapest price was cut again and again in the
-- last hours, or which the player undercut back often. It is said beside the item and makes a route
-- doubtful (M.routeVerdict); Sale chance does not change with it.
M.WAR_RATE = 1 / 4
M.WAR_ROUNDS = 3
M.WAR_WINDOW = 6 * 3600

function M.priceWar(h, now, rounds)
    local s = type(h) == "table" and h.sales
    local own = (rounds or 0) >= M.WAR_ROUNDS and rounds / 24 or nil
    if
        type(s) ~= "table"
        or not U.finite(now)
        or not U.finite(s.at)
        or now < math.floor(s.at)
        or now - s.at > M.WAR_WINDOW
    then
        return own
    end
    local last, prior = s.cutAt, s.priorCutAt
    if last == nil then
        if (s.pairs or 0) < 3 or (s.cuts or 0) < 3 then
            return own
        end
    elseif
        not U.finite(last)
        or not U.finite(prior)
        or prior <= 0
        or prior >= last
        or last - prior > M.WAR_WINDOW
        or math.floor(last) > now
        or now - last > M.WAR_WINDOW
    then
        return own
    end
    local rate = M.undercutRate(h)
    if rate and rate.perHour >= M.WAR_RATE then
        return math.max(rate.perHour, own or 0)
    end
    return own
end

-- The purchases of a sales log as numbers. Several figures of an item read the same log.
local logRead = { price = {}, qty = {}, lot = {} }
local function readLog(log)
    local r, count = logRead, #log
    if r.log == log and r.count == count and r.first == log[1] and r.last == log[count] then
        return r
    end
    r.log, r.count, r.first, r.last = log, count, log[1], log[count]
    local n = 0
    for i = 1, count do
        local price, qty, kind = log[i]:match("^%d+:([%d%.]+):(%d+):(%a)$")
        price, qty = tonumber(price), tonumber(qty)
        if price and qty then
            n = n + 1
            r.price[n], r.qty[n], r.lot[n] = price, qty, kind == "l"
        end
    end
    r.n = n
    return r
end

function M.forgetLog(log)
    if logRead.log == log then
        logRead.log = nil
    end
end

-- Purchases at or above `floor` in the sales log: how many, their units, and the units bought out
-- of a lot in part and in whole lots (as M.saleEvidence counts them); nil without any.
local function boughtAbove(s, floor)
    local log = s.log
    if type(log) ~= "table" or not log[1] then
        return nil
    end
    local r = readLog(log)
    local buys, confirmedUnits, lots = 0, 0, 0
    for i = 1, r.n do
        if r.price[i] >= floor then
            buys = buys + 1
            if r.lot[i] then
                lots = lots + r.qty[i]
            else
                confirmedUnits = confirmedUnits + r.qty[i]
            end
        end
    end
    if buys == 0 then
        return nil
    end
    return buys, confirmedUnits + lots, confirmedUnits, lots
end

-- Units in a usual purchase near `price`, at least 1: four units bought at once are one buyer.
function M.purchaseSize(h, price)
    local s = type(h) == "table" and h.sales
    if type(s) ~= "table" or not U.finite(price) then
        return 1
    end
    local buys, units = boughtAbove(s, M.SOLD_FLOOR * price)
    return buys and math.max(1, units / buys) or 1
end

function M.saleChance(h, price, qty, now, trust, queue, rounds, prior, selling, asTail)
    local s = type(h) == "table" and h.sales
    if type(s) ~= "table" or (s.pairs or 0) < 1 then
        return flowSaleChance(h, price, qty, now, trust, queue, selling, asTail)
    end
    if not U.finite(price) or price <= 0 then
        return nil
    end
    local floor = M.SOLD_FLOOR * price
    local partUnits, lotUnits = soldAbove(s, floor)
    local units = partUnits + lotUnits
    -- Sales at the price only, like n: purchases far below it say nothing of buyers at this price.
    local seen, seenUnits, confirmedUnits, lots = boughtAbove(s, floor)
    if not seen then
        confirmedUnits, lots = math.max(0, s.confirmedUnits or 0), math.max(0, s.lots or 0)
    end
    local real = (confirmedUnits + lots) > 0 and (confirmedUnits + lots * M.SALE_LOT_WEIGHT) / (confirmedUnits + lots)
        or 1
    if type(s.bl) == "table" and units > 0 then
        -- The split by price is kept (s.bl): the share at this price exactly, not from the log.
        real = (partUnits + lotUnits * M.SALE_LOT_WEIGHT) / units
    end
    trust = U.finite(trust) and math.max(0, trust) or 1
    local m = seen and math.max(1, seenUnits / seen) or 1
    -- `prior`: units a day measured elsewhere (the site's scans, Deals.saleChanceAt) stand in for the
    -- purchases assumed before the scans show sales; the item's own hours outweigh it as they add up.
    local start = M.SALE_PRIOR * trust
    if U.finite(prior) and prior > 0 then
        start = math.max(start, prior * M.SALE_PRIOR_HOURS / 24 * trust / m)
    end
    local cut = M.undercutRate(h)
    return batchProbability(
        units * real * trust / m,
        start,
        s.hours or 0,
        m,
        qty,
        M.listedBelow(h, price, now, queue),
        ageOf(now, s.at),
        units > 0 and 1 or start > M.SALE_PRIOR * trust and M.RATE_CHANCE_MAX or M.UNSEEN_CHANCE_MAX,
        {
            units = units,
            real = real,
            rival = cut and cut.perHour or 0,
            war = M.priceWar(h, now, rounds),
            prior = start > M.SALE_PRIOR * trust and prior or nil,
        },
        selling,
        asTail
    )
end

-- The December 2026 holdout covers a purchase of all units below 90% of this
-- scan's usual price. The outcome is demand for the batch, including the queue.
-- The two fits use log odds, size, units needed, stock and listings. Commodities
-- also use time watched and time since the last pair of scans.
local fits = {
    c = { -1.143462632, 0.245701664, -0.417932988, -0.030033296, 0.393064641, 0.222981844, 0.071283186, -0.085319945 },
    i = { -0.958960339, 0.341761356, -0.306368304, 0, 0.358583498, 0.024938421 },
}

local function calibrated(item, price, qty, bought, ahead, p, parts)
    if
        not parts
        or M.MAX_LISTING_HOURS ~= 24
        or parts.selling ~= 24
        or item.scope ~= "EU Normal-Alliance"
        or price ~= item.market
        or qty ~= bought
        or bought ~= item.cheap
        or bought < 1
        or item.trust ~= 1
        or parts.flow
        or not U.finite(p)
        or p < 0
        or p > 1
    then
        return p
    end
    local b = fits[item.key:sub(1, 1)]
    local s = item.history.sales
    if
        not b
        or not s
        or not U.finite(s.hours)
        or s.hours < 0
        or not U.finite(s.at)
        or s.at > item.at
        or item.units < qty + ahead
        or item.lots < 1
    then
        return p
    end
    local log = math.log
    -- The fits were made on the forecast as it was before M.likely.
    local clipped = math.min(0.999, math.max(0.001, math.min(parts.top, parts.p * parts.fresh)))
    local z = b[1]
        + b[2] * log(clipped / (1 - clipped))
        + b[3] * log(qty)
        + b[4] * log(qty + ahead)
        + b[5] * log(item.units)
        + b[6] * log(item.lots)
    if b[7] then
        z = z + b[7] * log(1 + s.hours) + b[8] * log(1 + (item.at - s.at) / 3600)
    end
    parts.calibrated = true
    return M.likely(1 / (1 + math.exp(-math.min(60, math.max(-60, z)))))
end

-- Keep only the inputs a resale can ask for after the scan. The history is
-- updated once by Scan.trackLots. A later search can write to the live record.
function M.saleBook(scope, key, at, h, counts, lots, usual, trust, rounds)
    local units, cheap = 0, 0
    for p, n in pairs(counts) do
        units = units + n
        if usual and p < usual * 0.9 then
            cheap = cheap + n
        end
    end
    local s, history = h and h.sales, {}
    if s and (s.pairs or 0) > 0 then
        -- Skip the rolling rates, sweep counters and calendar history.
        history.sales = {
            at = s.at,
            hours = s.hours,
            pairs = s.pairs,
            cuts = s.cuts,
            cutAt = s.cutAt,
            priorCutAt = s.priorCutAt,
            b = U.copy(s.b),
            bl = U.copy(s.bl),
            log = U.copy(s.log),
            confirmedUnits = s.confirmedUnits,
            lots = s.lots,
        }
    elseif h then
        history.flow = U.copy(h.flow)
    end
    return {
        scope = scope,
        key = key,
        at = at,
        history = history,
        counts = counts,
        market = usual,
        cheap = cheap,
        units = units,
        lots = lots,
        trust = trust or 1,
        rounds = rounds,
    }
end

-- Rates imported from the website describe demand per day. Use the
-- listing time and the queue from this client, including partial hours.
function M.rateTail(rate, shelf, ahead, selling, trust, age)
    trust = math.min(1, trust or 1)
    local tail = M.rateChances(rate * trust, selling)
    if ahead > 0 then
        tail = M.behind(tail, M.rateChances(shelf * trust, selling), ahead)
    end
    local fresh = M.freshness(age)
    return function(k)
        return k <= 0 and 1 or M.likely(tail(k) * fresh)
    end
end

-- The price history of a quote, its daily rows read back from their string (Deals.freezeSaleRate). The last
-- one stays open, because an item is asked about at several prices in a row. A save of 3.9.0-beta.1 or
-- earlier has the rows themselves.
local opened = {}
local function quoteHistory(q)
    local kept = q.history
    if not kept.dz then
        return kept
    end
    if opened.quote ~= q then
        opened.quote = q
        opened.history = {
            days = M.env.decodeDays(kept.dz),
            siteHours = kept.siteHours,
            siteSoldHours = kept.siteSoldHours,
            scan = kept.scan,
        }
    end
    return opened.history
end

function M.saleFromScan(item, price, qty, bought, peak, selling)
    selling = selling or M.MAX_LISTING_HOURS
    if item.missing then
        return nil
    end
    local below = 0
    for p, n in pairs(item.counts) do
        if p < price then
            below = below + n
        end
    end
    local ahead = math.max(0, below - bought)
    local p, parts
    local q = item.quote
    if
        not q
        or (
            not peak
            and item.market == price
            and item.cheap == bought
            and qty == bought
            and M.MAX_LISTING_HOURS == 24
            and selling == 24
            and item.scope == "EU Normal-Alliance"
            and item.history.sales
        )
    then
        p, parts =
            M.saleChance(item.history, price, qty, item.at, item.trust, { ahead = ahead }, item.rounds, nil, selling)
        if not peak then
            p = calibrated(item, price, qty, bought, ahead, p, parts)
        end
    end
    if q and not (parts and parts.calibrated) then
        local h = quoteHistory(q)
        local rate = q.rate * M.shareAbove(h, q.usual, price, q.rate, item.at)
        if q.hourly then
            p = M.rateTail(rate, q.shelf, ahead, selling, item.trust, item.at - q.at)(qty)
            parts = nil
        else
            p, parts = M.rateSaleChance(
                h,
                rate,
                q.hours,
                price,
                qty,
                item.at,
                q.at,
                item.trust,
                { ahead = ahead },
                nil,
                selling
            )
        end
        return p, parts, ahead, true
    end
    return p, parts, ahead
end

-- Undercuts of an item per hour: new lots posted below the cheapest lot, over the hours its lots
-- were watched (with the same prior hours as the sales, so one scan pair does not decide it).
-- { perHour, cuts, hours }; nil before the first scan pair.
-- Price cuts a hour seen in the hourly price rings (the site's, else the player's own): a fall
-- of the price from one known hour to the next, at most three hours apart. What the rivals' answer
-- rate falls back to before the scan pairs measured any undercut. Nil under 6 hours watched.
function M.hourlyCuts(h, now)
    if type(h) ~= "table" then
        return nil
    end
    local hour = math.floor((now or 0) / 3600)
    for _, ring in ipairs({ h.siteHours, h.hr }) do
        local cuts, watched, prev = 0, 0, nil
        for _, point in ipairs(M.ringPoints(ring, hour, M.HOURS_KEPT)) do
            local gap = prev and point.d - prev.d
            if gap and gap <= 3 then
                watched = watched + gap
                if point.v < prev.v * 0.999 then
                    cuts = cuts + 1
                end
            end
            prev = point
        end
        if watched >= 6 then
            return { perHour = cuts / watched, cuts = cuts, hours = watched, hourly = true }
        end
    end
    return nil
end

function M.undercutRate(h)
    local s = type(h) == "table" and h.sales
    if type(s) ~= "table" or (s.pairs or 0) < 1 or not U.finite(s.hours) then
        return nil
    end
    local cuts = U.finite(s.cuts) and s.cuts or 0
    return { perHour = cuts / (s.hours + M.PRIOR_HOURS), cuts = cuts, hours = s.hours }
end

-- Sample quality and confidence limits
-- What an Est./day or a Sale chance rests on, so a page can show "no reliable data" instead of a number
-- made of one scan pair, and limits around the number otherwise. See docs/analytics-model.md.
M.RELIABLE_PAIRS = 4 -- scan pairs compared lot by lot (an hour of 15-minute scans)
-- Hours of those pairs, not decayed: after 2 hours Est./day is off by 6.5 times, after 8 by 2.
M.RELIABLE_HOURS = 8
M.RELIABLE_AGE = 3 * 86400 -- sales data older than this says nothing reliable of today
M.LIMIT_Z = 1.2816 -- 80% two-sided limits (10% below, 10% above)

-- Quantile of a Gamma(a, 1) variable at standard normal `z` (Wilson-Hilferty; within a few
-- percent from a = 0.5 up, which is all limits shown as whole units need).
local function gammaQuantile(a, z)
    if a <= 0 then
        return 0
    end
    local c = 1 / (9 * a)
    local x = 1 - c + z * math.sqrt(c)
    return x > 0 and a * x * x * x or 0
end
M.gammaQuantile = gammaQuantile

-- Limits of a rate per day from `units` seen in `hours` (Jeffreys prior: shape purchases + 1/2),
-- with the same smoothing hours as the estimate itself. `perBuy`: units in a usual purchase. Twenty
-- units bought at once are one event, not twenty: counted as units, the upper limit held for 21 to
-- 49% of items instead of 90%. No unit seen: the lower limit is 0.
function M.rateRange(units, hours, perBuy)
    units, hours = math.max(0, units or 0), math.max(0, hours or 0)
    local m = U.finite(perBuy) and math.max(1, perBuy) or 1
    local days = (hours + M.PRIOR_HOURS) / 24
    local shape = units / m + 0.5
    local low = units > 0 and gammaQuantile(shape, -M.LIMIT_Z) * m / days or 0
    return low, gammaQuantile(shape, M.LIMIT_Z) * m / days
end

-- Standard normal distribution function.
local function normalCDF(z)
    return 0.5 * (1 + erf(z / math.sqrt(2)))
end

-- P(N >= k) for N ~ Poisson(lambda).
function M.poissonTail(lambda, k)
    if k <= 0 then
        return 1
    end
    if not U.finite(lambda) or lambda <= 0 then
        return 0
    end
    if lambda > 500 then
        return math.max(0, math.min(1, 1 - normalCDF((k - 0.5 - lambda) / math.sqrt(lambda))))
    end
    local term, sum = math.exp(-lambda), 0
    for j = 0, k - 1 do
        sum = sum + term
        term = term * lambda / (j + 1)
        if sum >= 1 then
            return 0
        end
    end
    return math.max(0, math.min(1, 1 - sum))
end

-- How good the sales sample of an item is at `price`.
-- { level = "none" | "low" | "ok", reliable, reason, pairs, watched, hours, age, stale, inferred,
--   partUnits, lotUnits, effective, perDay, perDayLow, perDayHigh }
-- reason: "legacy" (measured by older formulas, kept by a rebuild that had no raw scan of the
-- item), "no_data" (nothing compared yet), "flow_only" (only units that disappeared, which counts
-- expired, cancelled and moved lots too), "few_pairs", "few_hours", "stale". Zero sales over enough
-- hours is reliable data: Est./day 0 with an upper limit.
function M.quality(h, price, now)
    local q = { level = "none", reliable = false, reason = "no_data", pairs = 0 }
    local s = type(h) == "table" and h.sales
    if type(s) ~= "table" or (s.pairs or 0) < 1 or not U.finite(s.hours) or s.hours <= 0 then
        local f = type(h) == "table" and h.flow
        if type(f) == "table" and (f.pairs or 0) >= 1 then
            q.level, q.reason, q.inferred, q.pairs = "low", "flow_only", true, f.pairs
        end
        return q
    end
    q.pairs = s.pairs
    q.watched = U.finite(s.watched) and s.watched or s.hours
    q.hours = s.hours
    if U.finite(now) and U.finite(s.at) then
        q.age = math.max(0, now - s.at)
    end
    if U.finite(price) and price > 0 then
        local confirmedUnits, lots = soldAbove(s, M.SOLD_FLOOR * price)
        q.partUnits, q.lotUnits = confirmedUnits, lots
        q.effective = confirmedUnits + M.LOT_WEIGHT * lots
        q.perDay = q.effective / (s.hours + M.PRIOR_HOURS) * 24
        q.perDayLow, q.perDayHigh = M.rateRange(q.effective, s.hours, M.purchaseSize(h, price))
    end
    q.level, q.reliable, q.reason = "ok", true, nil
    q.legacy = s.legacy and true or nil
    if q.age and q.age > M.RELIABLE_AGE then
        q.level, q.reliable, q.reason, q.stale = "low", false, "stale", true
    elseif q.pairs < M.RELIABLE_PAIRS then
        q.level, q.reliable, q.reason = "low", false, "few_pairs"
    elseif q.watched < M.RELIABLE_HOURS then
        q.level, q.reliable, q.reason = "low", false, "few_hours"
    elseif q.legacy then
        q.level, q.reliable, q.reason = "low", false, "legacy"
    end
    return q
end

-- The 80% limits of a Sale chance from the parts M.saleChance or M.rateSaleChance gave with it: the chance at
-- the lower and the upper limit of the same purchase rate (Poisson at that rate over M.MAX_LISTING_HOURS),
-- for the same queue, purchase size, age and top. Returns low, high.
function M.chanceLimits(saleChance, parts)
    if not U.finite(saleChance) or type(parts) ~= "table" then
        return nil
    end
    local days = (parts.selling or M.MAX_LISTING_HOURS) / 24
    local shape, watched = parts.buys + parts.start, (parts.hours + M.SALE_PRIOR_HOURS) / 24
    local function at(z)
        local rate = gammaQuantile(shape, z) / watched
        return math.min(parts.top, M.poissonTail(rate * days, parts.need) * parts.fresh)
    end
    return math.min(at(-M.LIMIT_Z), saleChance), math.max(at(M.LIMIT_Z), saleChance)
end

-- Predictions against what happened. `records`: { { p = predicted chance (Sale chance), ok = sold within
-- the horizon }, ... }. Returns { n, brier, bins = { { from, to, n, predicted, observed }, ... } }
-- (5 bins of 20%); nil without records.
function M.calibration(records)
    local bins, n, brier = {}, 0, 0
    for i = 1, 5 do
        bins[i] = { from = (i - 1) / 5, to = i / 5, n = 0, predicted = 0, observed = 0 }
    end
    for _, r in ipairs(records or {}) do
        if type(r) == "table" and U.finite(r.p) then
            local p = math.max(0, math.min(1, r.p))
            local b = bins[math.min(5, math.floor(p * 5) + 1)]
            local hit = r.ok and 1 or 0
            b.n, b.predicted, b.observed = b.n + 1, b.predicted + p, b.observed + hit
            n, brier = n + 1, brier + (p - hit) ^ 2
        end
    end
    if n == 0 then
        return nil
    end
    for _, b in ipairs(bins) do
        if b.n > 0 then
            b.predicted, b.observed = b.predicted / b.n, b.observed / b.n
        else
            b.predicted, b.observed = nil, nil
        end
    end
    return { n = n, brier = brier / n, bins = bins }
end

-- Lowest prices seen outside full scans (the sniper's browse rounds, the player's searches) lower
-- today's cheapest price of an item. `r` = { id, minPrice, containsOwnerItem }. Only a commodity's
-- lowest price is a buyout (of other items it may be a bid), and a row with the player's own
-- units may show their price: full scans leave both out of the cheapest, and the player's own 40c
-- cloth read as a bargain below the usual 1 silver (Analytics, shared scans).
local function lowerToday(h, day, price)
    local days = h.days
    local today = type(days) == "table" and days[#days]
    return today and today.d == day and (not today.min or price < today.min) or false
end
function M.learnLow(history, r, now, kind, key)
    -- Browse readers already resolved the item kind. Reusing it avoids another AH key-info call
    -- for every repeated row in a large backlog. Keep the lookup for older callers.
    kind = kind or M.env.kindOf(r.id)
    if kind ~= "commodity" or r.containsOwnerItem then
        return
    end
    local h = history[key or U.key(kind, r.id)]
    if type(h) ~= "table" then
        return
    end
    -- Looked at in place: the sniper reads every commodity of each browse round, and nearly all
    -- are no cheaper than today's lowest. Only a record that gets a lower price is read back.
    local day = math.floor(now / 86400)
    if not M.env.reading(lowerToday, h, day, r.minPrice) then
        return
    end
    local days = M.env.ownDays(h)
    local today = type(days) == "table" and days[#days]
    if today then
        U.dayOpen(today)
        today.min = r.minPrice
    end
end

-- A deposit is returned on a sale and lost when the auction expires (M.deposit estimates it).
M.POSTINGS = 2
M.MAX_FAILED = 20
M.STACK = 20

-- Decoys: a few lots far below everything else, and then a jump up to where the others are (a real
-- price drop is a staircase). `rows`: others' lots { unit, qty }, cheapest first; `recent`: the
-- item's usual price, or nil. The cheapest lots are such a cliff when they hold at most a quarter
-- of the units, the next one asks at least three times as much, and (with a usual price) they are
-- under half of it while the next is at least half of it. Returns their units, their cheapest price
-- and the next price, or nil. Without a usual price at least four units must be listed.
M.CLIFF = { ratio = 3, share = 0.25, below = 0.5, wall = 0.5, blind = 4 }
function M.cliff(rows, recent)
    local units = 0
    for _, r in ipairs(rows) do
        units = units + r.qty
    end
    local C = M.CLIFF
    recent = U.finite(recent) and recent > 0 and recent or nil
    if not recent and units < C.blind then
        return nil
    end
    local most = math.max(1, units * C.share)
    local sum, skipped, price = 0, nil, nil
    for i = 2, #rows do
        sum = sum + rows[i - 1].qty
        if sum > most then
            break
        end
        local low, high = rows[i - 1].unit, rows[i].unit
        if high >= low * C.ratio and (not recent or low < recent * C.below and high >= recent * C.wall) then
            skipped, price = sum, high
        end
    end
    if skipped then
        return skipped, rows[1].unit, price
    end
end

-- How many units to take to another house: what it sells in half a day (safeUnits) to a day (at most),
-- less the more of it is listed there: none once two days' worth is listed.
function M.carry(perDay, listed)
    if not U.finite(perDay) or perDay <= 0 then
        return 0, 0
    end
    local room = math.max(0, math.min(1, (2 * perDay - (listed or 0)) / perDay))
    local most = math.floor(perDay * room)
    local safeUnits = math.floor(perDay * room / 2)
    if most >= 1 and safeUnits < 1 then
        safeUnits = 1
    end
    return safeUnits, most
end

-- What one unit of an item brings, the single sum every page shows (the tooltip, the Sell page and
-- its Best column, the posting queues through F.Trade.quote):
--   auction    = post price - the house cut - the deposits expected to be lost
--   lost       = (tries - 1) x deposit per unit: the deposit comes back with the sale, so only the
--                posts that expire before it cost money
--   tries      = posts it takes to sell one unit: from your own sale rate of the item once known,
--                else from the units measured sold per day at the post price and the undercuts an
--                hour (M.postChance), else M.POSTINGS
-- and compares it with the vendor price and disenchanting (a character who can).
-- { best, value, post, vendor, vendorHow, auction, tries, lost, deposit (one post's, per unit),
-- disenchant }; nil when nothing is known.
-- `post` (optional): the price each to post at (F.Trade.quote); without it the usual price.
M.UNSEEN_SALES = 0.5

-- The chance that a post sells within `hours` before it is undercut or runs out: buyers come
-- `sales` times an hour and rivals undercut `cuts` times an hour, whichever is first. An undercut
-- post counts as unsold, because buyers take the cheaper lot.
function M.postChance(sales, cuts, hours)
    local either = sales + cuts
    return either > 0 and sales / either * (1 - math.exp(-either * hours)) or 0
end

-- Each failed listing loses its deposit. Compare costs per successful sale
-- so a long but frequently undercut auction cannot win just by sitting idle.
M.DURATION_SLACK = 0.02
function M.termLoss(hours, cuts, deposit, length, horizon)
    local p = M.postChance(1 / math.max(hours, 0.01), cuts, length)
    if not horizon then
        return p <= 0.001 and math.huge or deposit * (1 - p) / p
    end
    -- For comparing prices, only charge attempts within the forecast horizon.
    local attempts = math.max(1, math.floor(horizon / length))
    if p < 1e-8 then
        return deposit * attempts
    end
    return deposit * (1 - p) * (1 - (1 - p) ^ attempts) / p
end

-- Expected deposits lost before the whole batch sells when one listing has the
-- supplied Sale chance. A successful post returns its deposit, so the failed
-- attempts form a geometric series. Unknown chances still use termLoss below.
function M.chanceLoss(chance, deposit)
    if not U.finite(chance) or not U.finite(deposit) then
        return nil
    end
    chance = math.max(0, math.min(1, chance))
    if chance <= 0 then
        return deposit > 0 and math.huge or 0
    end
    return deposit * (1 - chance) / chance
end

function M.bestTerm(costs, hours, cuts, gross, short, middle, long, lengths)
    local best = 1
    for d = 1, 3 do
        local deposit = d == 1 and short or d == 2 and middle or long
        costs[d] = M.termLoss(hours, cuts, deposit, lengths and lengths[d] or M.env.durationHours(d))
        if costs[d] < costs[best] then
            best = d
        end
    end
    local slack = math.max(1, M.DURATION_SLACK * gross)
    for d = 3, best + 1, -1 do
        if costs[d] <= costs[best] + slack then
            return d, best
        end
    end
    return best, best
end

-- A high asking price must not increase what unsold stock is worth.
function M.listingValue(net, cost, chance, vendor, worth, risk, hours, cuts, duration)
    local loss = hours and M.termLoss(hours, cuts, risk, M.env.durationHours(duration), M.MAX_LISTING_HOURS)
        or (1 - chance) * risk
    return M.expectedProfit(net, cost, 0, chance, vendor, worth) - loss
end

function M.advice(id, key, h, post, slice)
    local item = U.parseKey(key)
    if not item then
        return nil
    end
    local vendor, vendorHow = M.env.vendorPrice(id, true)
    local out = { vendor = vendor, vendorHow = vendorHow }
    local price = post or (h and M.usual(h))
    price = U.finite(price) and U.stepDown(price) or 0
    if price > 0 then
        local d = M.duration(key, item.kind == "commodity" and M.STACK or 1, price, slice)
        local one = M.unitDeposit(id, item.kind, d)
        -- Sale rates are kept by the name of the mail or invoice: for gear the full name with its
        -- ending, which the key carries ("of Healing"); the item's own name lacks the ending.
        local name = item.kind == "gear" and item.name ~= "" and item.name or U.itemInfo(id)
        local rate = name and M.env.saleRate(name)
        -- s = the chance one post sells: your own share of posts that sold, else from the units
        -- sold a day and the undercuts over the post's duration (M.postChance). Posts that expire
        -- before the sale lose their deposit: E[failed] = (1 - s) / s, at most M.MAX_FAILED. A known share of
        -- 0 (3 posts or more, none sold) is that worst case, not unknown: read as unknown, 0 of 50
        -- posted again with no deposit counted lost, while 1 of 20 counted 19.
        local success = 1 / M.POSTINGS
        if rate then
            success = rate
        elseif h then
            local s = M.saleability(h, price, M.env.clock() or 0)
            if s.known and s.perDay then
                -- No sale seen is no proof that none comes: over the hours the item was watched
                -- since its last sale at the price it counts as half a sale (Jeffreys), so a short
                -- watch leaves a fair chance and a long one nearly none. Taken as zero, a day
                -- without sales of a 28-silver glove booked 20 lost deposits against its post and
                -- sent it to a merchant for 3 silver. The hours are not decayed (s.quiet): the
                -- decayed ones level off near four days, and stay under one for a player who scans
                -- a few hours a day, so months without a sale kept a chance of 11-39% a post.
                local perDay = s.perDay
                if perDay <= 0 then
                    local watched = U.finite(s.quiet) and s.quiet or U.finite(s.hours) and s.hours or 24
                    perDay = M.UNSEEN_SALES / math.max(1, watched / 24)
                end
                local hours = M.env.durationHours(d) or 24
                local cut = M.undercutRate(h)
                success = M.postChance(perDay / 24, cut and cut.perHour or 0, hours)
                out.perDay = s.perDay
            end
        end
        local failed = success > 0 and math.min(M.MAX_FAILED, (1 - success) / success) or M.MAX_FAILED
        out.tries = 1 + failed
        out.lost = math.floor(failed * one + 0.5)
        out.deposit = one
        out.post = price
        out.auction = M.net(price, 1) - out.lost
    end
    if item.kind == "gear" and M.env.canDisenchant() then
        out.disenchant = M.env.disenchantValue(id)
    end
    for _, k in ipairs({ "vendor", "auction", "disenchant" }) do
        local v = out[k]
        if U.finite(v) and v > 0 and (not out.value or v > out.value) then
            out.best, out.value = k, v
        end
    end
    return out.best and out or nil
end

-- Held stock judged on each route apart: the auction house and a vendor are two separate
-- tests, so a lot that passes one is not dropped from the other. `q` is a sell quote (F.Trade.quote:
-- post, net, lost, tries, perDay, vendor, vendorHow, cost, guess, belowFloor and its market*
-- fields), `count` the units, `s` the settings. Each route reads, for all `count` units:
--   revenue  what the buyers pay (the post price, or the vendor price)
--   cost     what the stock cost (0 when unknown)
--   cut      the house cut (auction only)
--   lost     the deposits expected to be lost before it sells (auction only)
--   deposit  the deposit of one post (auction only; `lost` when the quote does not name it)
--   profit   revenue - cut - lost - cost
--   threshold  the minimum profit (auction: minProfit and minROI; vendor: vendorMinProfit a unit)
--   pass     the route clears its threshold
-- `both` is true when the two routes pass. nil fields mean the route cannot be judged.
function M.sellRoutes(q, count, s)
    q, s = q or {}, s or {}
    count = math.max(1, math.floor(tonumber(count) or 1))
    local each = U.finite(q.cost) and q.cost > 0 and q.cost or 0
    local cost = each * count
    local limits = M.thresholds(s, q.vendor)
    local out = {}
    if U.finite(q.vendor) and q.vendor > 0 then
        local revenue = q.vendor * count
        -- vendorMinProfit is per unit (M.maxBuy, the vendor deals): each of the `count` units earns it.
        local min = limits.vendorMinProfit * count
        out.vendor = {
            revenue = revenue,
            cost = cost,
            cut = 0,
            lost = 0,
            profit = revenue - cost,
            threshold = min,
            confirmed = q.vendorHow ~= "estimate",
            pass = revenue - cost >= min,
        }
    end
    -- The route is judged at the market price; a minimum above it only lifts the price posted.
    local post = q.belowFloor and q.marketPost or q.post
    local net = q.belowFloor and q.marketNet or q.net
    if not q.guess and U.finite(post) and post > 0 and U.finite(net) then
        local revenue = post * count
        local cut = revenue - M.net(post, count)
        local lost = ((q.belowFloor and q.marketLost or q.lost) or 0) * count
        local profit = revenue - cut - lost - cost
        local min, minROI = limits.minProfit, limits.minROI
        local roi = cost > 0 and profit / cost or nil
        out.auction = {
            revenue = revenue,
            cost = cost,
            cut = cut,
            lost = lost,
            deposit = ((q.belowFloor and q.marketDeposit or q.deposit) or q.lost or 0) * count,
            profit = profit,
            roi = roi,
            threshold = min,
            minROI = minROI,
            tries = q.belowFloor and q.marketTries or q.tries,
            perDay = q.belowFloor and q.marketPerDay or q.perDay,
            pass = profit >= min and (roi == nil or roi >= minROI),
        }
    end
    out.both = (out.vendor and out.vendor.pass and out.auction and out.auction.pass) and true or false
    return out
end

-- Which route sells held stock when both pay (M.sellRoutes: `both`). The player is asked only when
-- the choice is really open; an obvious one is made here:
--   1. a vendor pays at least the auction house's profit (A) -> vendor: at once, nothing at risk;
--   2. the auction house, counting the chance it does not sell (E, below), adds less than
--      ROUTE_GAIN of the vendor's profit (V), and at least the vendor's threshold -> vendor: not worth
--      the wait;
--   3. nothing makes the auction house doubtful -> auction;
--   4. something does (Sale chance under ROUTE_CHANCE, too few sales to trust the figures, a price war on
--      the item) but a vendor pays under ROUTE_FAIR of A -> auction anyway: the vendor price is
--      too poor to fall back on;
--   5. otherwise -> undecided: the auction house likely pays more but may not, and a vendor pays
--      a fair price. The player chooses.
-- E = M.expectedProfit of the auction house at Sale chance S. Without a Sale chance, E is the auction house's
-- profit and the chance is counted as a doubt. `info` = { saleChance, reliable, war }. Returns
-- { way = "vendor" | "auction" | "undecided", why, expected, gain, doubts = { "saleChance" | "sales" |
-- "war" } }, or nil when the two routes do not both pay.
M.ROUTE_GAIN = U.TUNING.routeGain
M.ROUTE_CHANCE = U.TUNING.routeChance
M.ROUTE_FAIR = U.TUNING.routeFair

function M.routeVerdict(routes, info, s)
    local a, v = routes and routes.auction, routes and routes.vendor
    if not (routes and routes.both and a and v) then
        return nil
    end
    info, s = info or {}, s or {}
    local out = { doubts = {} }
    local saleChance = U.finite(info.saleChance) and info.saleChance or nil
    if saleChance then
        out.expected = M.expectedProfit(a.revenue - a.cut, a.cost, a.deposit, saleChance, v.revenue)
    else
        out.expected = a.profit
    end
    out.gain = out.expected - v.profit
    if v.profit >= a.profit then
        out.way, out.why = "vendor", "vendor_more"
        return out
    end
    if out.gain < math.max(M.ROUTE_GAIN * math.max(0, v.profit), v.threshold or M.thresholds(s).vendorMinProfit) then
        out.way, out.why = "vendor", "small_gain"
        return out
    end
    if not saleChance or saleChance < M.ROUTE_CHANCE then
        out.doubts[#out.doubts + 1] = "saleChance"
    end
    if info.reliable == false then
        out.doubts[#out.doubts + 1] = "sales"
    end
    if info.war then
        out.doubts[#out.doubts + 1] = "war"
    end
    if #out.doubts == 0 then
        out.way, out.why = "auction", "ah_more"
    elseif v.profit < M.ROUTE_FAIR * a.profit then
        out.way, out.why = "auction", "vendor_poor"
    else
        out.way, out.why = "undecided", "doubtful"
    end
    return out
end

-- Every deposit Forever Flip counts comes from here, so advice, deals, the sniper, merchant offers,
-- crafting, bids, posts, cancels and the anti-undercut plan agree. The game's own deposit is used
-- when known (F.AH.depositFn); else it is estimated from the vendor price. A commodity stack is one
-- auction and pays one deposit; other items are one auction each.
-- WoW Forever takes 5%, 20% and 60% of the vendor price for 2, 8 and 24 hours, and at least 1 copper
-- (what posts really cost there, 21 November to 9 December 2026; before that the least was 1 silver).
M.FOREVER_DEPOSIT = { 0.05, 0.2, 0.6 }
-- Retail: 15% for the shortest duration, twice that for the middle one and four times for the
-- longest, and at least 1 silver.
M.DEPOSIT_TIMES = { 1, 2, 4 }

-- The duration a post of `qty` units of `key` at `price` goes for (1 to 3): the setting, or Auto's
-- choice for the item (Trade.durationFor: the deposits expected lost before it sells, the longer
-- duration when two are close, 24 hours while its sales are not known). Without a key: the
-- setting, or 24 hours.
function M.duration(key, qty, price, slice)
    return M.env.durationFor(key, qty, price, slice) or 3
end

-- Estimated deposit of one auction of `units` units of an item the vendor buys at `vendor`, posted
-- for duration `d` (default: the shortest).
function M.deposit(vendor, units, d)
    local worth = (vendor or 0) * (units or 1)
    if M.env.isRetail() then
        return math.max(100, math.floor(worth * 0.15) * (M.DEPOSIT_TIMES[d or 1] or 1))
    end
    -- The hundredth part keeps 0.6 x 5 at 3: in binary it falls a hair short of it.
    return math.max(1, math.floor(worth * (M.FOREVER_DEPOSIT[d or 1] or M.FOREVER_DEPOSIT[1]) + 0.01))
end

-- Deposits a resale of `qty` units puts at risk: one auction for a commodity stack, one per item.
-- `deposit` (optional) is the game's deposit for a stack of n units (see F.AH.depositFn); the
-- estimate is for duration `d` (default: the duration posts go for now).
function M.depositRisk(kind, vendor, qty, deposit, d)
    d = d or M.duration()
    if kind == "commodity" then
        return deposit and deposit(qty) or M.deposit(vendor, qty, d)
    end
    return qty * (deposit and deposit(1) or M.deposit(vendor, 1, d))
end

-- The deposit of posting `qty` units of item `id` (kind "commodity", "gear" or "item", default:
-- the auction house's) for duration `d` (default: the duration posts go for now).
function M.postDeposit(id, kind, qty, d)
    d = d or M.duration()
    kind = kind or M.env.kindOf(id)
    return M.depositRisk(kind, M.env.clientVendorPrice(id), qty or 1, M.env.depositFn(id, kind, d), d)
end

-- The deposit per unit of a resale of `key` at `price`: a commodity goes as a stack of M.STACK
-- (one deposit shared by its units), other items one a post; for duration `d`, else the duration
-- the post would go for (M.duration). The sniper asks for it at every browse row: kept per item for
-- a minute (M.resetUnitDeposits when the game's deposits are read again).
local unitDeposits, unitDepositsAt = {}, nil
function M.resetUnitDeposits()
    unitDeposits, unitDepositsAt = {}, nil
end
function M.unitDeposit(id, kind, d, key, price)
    local minute = math.floor(M.env.clock() / 60)
    if minute ~= unitDepositsAt then
        unitDeposits, unitDepositsAt = {}, minute
    end
    -- Auto's choice is kept apart from a duration asked for, and apart for each duration setting.
    local slot = d or ("auto" .. tostring(M.env.durationSetting()))
    local byId = unitDeposits[slot]
    if not byId then
        byId = {}
        unitDeposits[slot] = byId
    end
    local v = byId[id]
    if not v then
        kind = kind or M.env.kindOf(id)
        local units = kind == "commodity" and M.STACK or 1
        v = M.postDeposit(id, kind, units, d or M.duration(key, units, price)) / units
        byId[id] = v
    end
    return v
end

-- The price of an item over time, for the chart of the price history window. Built from the
-- daily history (`days`: { d = UTC day, m = usual price, min = cheapest }) and the raw full scans
-- (`scans`: { { at, unit = cheapest unit price, n = units listed }, ... }, Raw.pricePoints).
-- Returns { from, to, usual = { {t, v} }, cheap = { {t, v} }, scans = { {t, v, n} },
-- gaps = { {from, to} }, low, high, empty }: points in time order inside the last `span` days
-- (default M.SERIES_DAYS), and the stretches longer than M.SERIES_GAP seconds without any point
-- (no scan ran then: the line is not drawn across them).
M.SERIES_DAYS = 14
M.SERIES_GAP = 36 * 3600

function M.priceSeries(days, scans, now, span, unit)
    span = span or M.SERIES_DAYS
    unit = unit or 86400
    local gap = unit == 3600 and unit * 1.5 or M.SERIES_GAP
    local from = (math.floor(now / unit) - span + 1) * unit
    local out = { from = from, to = now, unit = unit, usual = {}, cheap = {}, scans = {}, gaps = {} }
    local times = {}
    local function keep(list, t, v, n)
        if U.finite(t) and U.finite(v) and v > 0 and t >= from and t <= now then
            list[#list + 1] = { t = t, v = v, n = n }
            times[#times + 1] = t
            out.low = math.min(out.low or v, v)
            out.high = math.max(out.high or v, v)
        end
    end
    for _, d in ipairs(type(days) == "table" and days or {}) do
        if type(d) == "table" and U.finite(d.d) and d.d * unit <= now then
            -- Centre a completed bucket and cap the open bucket at the last observation.
            local t = math.min(now, d.d * unit + unit / 2)
            if d.auctionator then
                -- A separate display series, excluded from the normal range.
                out.auctionator = out.auctionator or {}
                keep(out.auctionator, t, d.min)
            else
                keep(out.usual, t, d.m)
                keep(out.cheap, t, d.min)
            end
        end
    end
    for _, s in ipairs(type(scans) == "table" and scans or {}) do
        if type(s) == "table" then
            keep(out.scans, s.at, s.unit, s.n)
        end
    end
    local function byTime(a, b)
        return a.t < b.t
    end
    table.sort(out.usual, byTime)
    table.sort(out.cheap, byTime)
    table.sort(out.scans, byTime)
    table.sort(times)
    out.empty = #times == 0
    local last = from
    for _, t in ipairs(times) do
        if t - last > gap then
            out.gaps[#out.gaps + 1] = { from = last, to = t }
        end
        last = t
    end
    if now - last > gap then
        out.gaps[#out.gaps + 1] = { from = last, to = now }
    end
    return out
end

-- The scale of a price chart: never tighter than 10% either side of the normal price, so a copper
-- of movement does not look like a swing.
M.CHART_ROOM = 0.1
function M.chartScale(low, high, normal)
    if U.finite(normal) and normal > 0 then
        low = math.min(low, math.floor(normal * (1 - M.CHART_ROOM)))
        high = math.max(high, math.ceil(normal * (1 + M.CHART_ROOM)))
    end
    if high <= low then
        low, high = math.max(0, low - 1), high + 1
    end
    return low, high
end

-- The usual range of a series: its 25th and 75th percentile and median; nil with under 4 points.
function M.normalRange(points)
    local values = {}
    for _, p in ipairs(points) do
        values[#values + 1] = p.v
    end
    if #values < 4 then
        return nil
    end
    table.sort(values)
    local function at(share)
        local x = 1 + (#values - 1) * share
        local i = math.floor(x)
        return values[i] + ((values[i + 1] or values[i]) - values[i]) * (x - i)
    end
    return at(0.25), at(0.75), at(0.5)
end

-- Lots as price levels, cheapest first: { { unit, qty, total (units at or below) } }.
function M.levels(rows)
    local by, order = {}, {}
    for _, r in ipairs(rows) do
        local level = by[r.unit]
        if not level then
            level = { unit = r.unit, qty = 0 }
            by[r.unit] = level
            order[#order + 1] = level
        end
        level.qty = level.qty + r.qty
    end
    table.sort(order, function(a, b)
        return a.unit < b.unit
    end)
    local total = 0
    for _, level in ipairs(order) do
        total = total + level.qty
        level.total = total
    end
    return order
end

-- True when no gap lies between times `a` and `b` (a <= b): the line may join the two points.
function M.seriesJoined(series, a, b)
    for _, g in ipairs(series.gaps or {}) do
        if a <= g.from and b >= g.to then
            return false
        end
    end
    return true
end

-- The production chain of one unit of an item, for its tooltip. Four routes compared:
--   auction     net after the cut and the deposits expected lost (M.advice), with Sale chance
--   vendor      what a merchant pays
--   disenchant  the expected value of the materials after the cut (Disenchant.value)
--   craft       the item's worth as a material of the best recipe (M.craftValue)
-- `r`: { auction, saleChance, vendor, disenchant, craft = { value, name } } (nil: the route has no
-- figure). Returns { best = route, routes = { { route, value, saleChance, name }, ... } } with the routes
-- best first, or nil when no route has a figure.
M.SALE_UNLIKELY = 0.1
function M.chainRoutes(r)
    r = r or {}
    local routes = {}
    local function add(route, value, extra)
        if U.finite(value) and (value > 0 or route == r.way) then
            local x = { route = route, value = math.floor(value + 0.5) }
            for k, v in pairs(extra or {}) do
                x[k] = v
            end
            routes[#routes + 1] = x
        end
    end
    -- `way`: how Selling sells the item. That route is listed even when lost deposits take all of it, or the tooltip
    -- has only another one to name.
    -- The auction house is ranked by what it brings on average (M.expectedProfit; its net already
    -- counts the deposits), shown at its net. A vendor goes first unless that is M.ROUTE_GAIN better,
    -- as in M.routeVerdict, so the tooltip and My items send an item the same way. Below
    -- M.SALE_UNLIKELY it is "unlikely to sell" and never recommended over another route.
    local saleChance = U.finite(r.saleChance) and math.max(0, math.min(1, r.saleChance)) or nil
    local score = saleChance and M.expectedProfit(r.auction, 0, 0, saleChance, r.vendor) or nil
    if score and U.finite(r.vendor) and score - r.vendor < M.ROUTE_GAIN * r.vendor then
        score = math.min(score, r.vendor - 1)
    end
    add("auction", r.auction, {
        saleChance = r.saleChance,
        post = r.post,
        score = score,
        unlikely = saleChance ~= nil and saleChance < M.SALE_UNLIKELY or nil,
    })
    add("vendor", r.vendor)
    add("disenchant", r.disenchant)
    if type(r.craft) == "table" then
        add("craft", r.craft.value, { name = r.craft.name })
    end
    if #routes == 0 then
        return nil
    end
    local order = { auction = 1, vendor = 2, disenchant = 3, craft = 4 }
    table.sort(routes, function(a, b)
        if (a.unlikely or false) ~= (b.unlikely or false) then
            return not a.unlikely
        end
        local x, y = a.score or a.value, b.score or b.value
        if x ~= y then
            return x > y
        end
        return order[a.route] < order[b.route]
    end)
    return { best = routes[1].route, routes = routes }
end

-- What one unit of material `id` is worth crafted by a recipe row (Crafting.profits: value = what
-- the products bring, cost = every material at its price): the products' value less the other
-- materials, shared over the units of `id` the recipe takes. `unitCost` is the price of `id` that
-- row.cost counted. nil when the recipe does not take it or has no value.
function M.craftValue(row, id, unitCost)
    if type(row) ~= "table" or not U.finite(row.value) or not U.finite(row.cost) then
        return nil
    end
    local count = 0
    for _, m in ipairs(row.reagents or {}) do
        if m[1] == id then
            count = count + (m[2] or 0)
        end
    end
    local used = (U.finite(unitCost) and unitCost or 0) * count
    local nested = row.inputs and row.inputs[id]
    if nested then
        count, used = count + nested.count, used + nested.value
    end
    if count <= 0 then
        return nil
    end
    local others = row.cost - used
    return (row.value - others) / count, count
end

-- Money left after selling `qty` units at `price` each on the auction house. The game takes a whole
-- percent of the sale, rounded down to the copper (every sale in the maintainer's mail). `cut`:
-- the share another house takes; default, the one in use.
function M.net(price, qty, cut)
    local gross = price * qty
    return gross - math.floor(gross * U.percent(cut or M.CUT) / 100)
end

-- What one unit sold at `price` brings after the cut and its share of the deposit (M.unitDeposit):
-- the per-unit value of a resale, as Bids, Sniper and the merchant's resale judge it.
function M.unitNet(id, kind, key, price)
    return M.net(price, 1) - M.unitDeposit(id, kind, nil, key, price)
end

-- What a post of `units` at `price` brings after the cut and the deposit, for the duration it would
-- go for (M.duration): net minus deposit, the net, the deposit and that duration's hours.
function M.auctionNet(id, kind, key, price, units)
    units = math.max(1, units or 1)
    local d = M.duration(key, units, price)
    local deposit = M.postDeposit(id, kind, units, d)
    local net = M.net(price, units)
    return net - deposit, net, deposit, M.env.durationHours(d)
end

-- Lowest legal listing price that returns `cost` for `qty` units after the cut.
function M.breakEven(cost, qty)
    -- Not below the cost itself. The cut is rounded, so the price that returns the cost can be a
    -- step or two below cost / (1 - CUT): from there, down while a step lower still returns it,
    -- then up until it does (net only grows with the price). Stepping up from the cost took half
    -- a million steps for a 1000-gold commodity.
    local step = U.priceGrid
    local low = math.max(step, U.stepUp(cost / qty))
    local price = math.max(low, U.stepUp(cost / qty / (1 - M.CUT)))
    while price - step >= low and M.net(price - step, qty) >= cost do
        price = price - step
    end
    while M.net(price, qty) < cost do
        price = price + step
    end
    return price
end

-- Resale below the median ("Below median" on the Deals page, opt-in). Lots priced under the
-- item's median of the last M.MEDIAN_DAYS daily usual prices are bought and relisted at that
-- median. It is a strategy of its own, with its own money limits. An item whose sales sample is
-- not reliable (M.quality) is offered `weak` (greyed in Deals, "few sales data"): at most a day of
-- its measured sales, one unit when none is measured. Hidden, the page stayed empty for every player
-- without two scan pairs of an item, and nobody could tell why.
M.MEDIAN_DAYS = 7 -- daily usual prices the median is taken over
M.MEDIAN_MIN_DAYS = 3 -- fewer days of prices give no median
M.MEDIAN_WEAK_DAYS = 1 -- a weak find: at most this many days of its sales (at least one unit)
-- A reset relists at most at the price this share of the units seen sold reached: the 7-day
-- median is made of asking prices, and one above every price buyers paid is only on paper.
M.RESET_PAID_SHARE = 0.9
-- A reset holds only while nobody posts under it: the undercuts expected in the hours its units take
-- to sell are counted (M.CHECKS.resetMaxCuts) once this many were seen.
M.RESET_CUTS_SEEN = 2

-- Best needs all three levels. Sort the histogram once per item, even
-- when the three prices differ. Apply the same spread and sample guards.
function M.saleLevels(h)
    local high, median, upper, units = soldQuantile(h, M.RESET_PAID_SHARE, 0.5)
    if high and median then
        local limit = math.floor(median * M.CAP_SPREAD)
        return math.min(high, limit), math.min(upper, limit), units >= 3 and median or nil
    end
end

-- The highest price a market reset may count on: what M.RESET_PAID_SHARE of the units seen sold
-- reached, at most M.CAP_SPREAD times their median; nil before one sale is seen.
function M.paidTop(h)
    return cappedSale(h, M.RESET_PAID_SHARE)
end

-- What selling on the auction house is worth on average, everywhere the addon weighs a sale with its
-- chance: `net` after the cut when it sells (chance `saleChance`, the deposit comes back), and otherwise
-- what the stock still brings less the deposit of the post:
--   left     = max(vendor price of the units, min(net, worth) / 2)
--   expected = saleChance x net + (1 - saleChance) x (left - deposit) - cost
-- Half of the net price, because lots posted at the usual price that did not sell in 48 hours and
-- were posted again brought 0.55 to 0.61 of it. `worth`: what the units bring after the cut at the
-- price they normally sell for, when the price asked may be above it. Half of a price nobody pays is
-- no money: without this a lot asked at twice its paid price looked better than one that sells.
-- `vendor`: what a vendor pays for all the units, or nil. Without a Sale chance, the profit with the deposit
-- lost.
M.UNSOLD_SHARE = 0.5
-- `net`, `cost`, `deposit` and `vendor` are checked by the callers: every redraw asks this about each
-- market reset, and checking each figure twice took a tenth of the redraw.
local function expectedOf(net, cost, deposit, saleChance, vendor, worth)
    if not U.finite(saleChance) then
        return net - deposit - cost
    end
    -- Compared here and not with math.min and math.max: a redraw of Deals asks once for each deal.
    if saleChance < 0 then
        saleChance = 0
    elseif saleChance > 1 then
        saleChance = 1
    end
    local left = (U.finite(worth) and worth < net and worth or net) * M.UNSOLD_SHARE
    if vendor > left then
        left = vendor
    end
    return saleChance * net + (1 - saleChance) * (left - deposit) - cost
end

function M.expectedProfit(net, cost, deposit, saleChance, vendor, worth)
    if not U.finite(net) or not U.finite(cost) then
        return nil
    end
    deposit = U.finite(deposit) and deposit or 0
    return expectedOf(net, cost, deposit, saleChance, U.finite(vendor) and vendor or 0, worth)
end

-- What a unit normally goes for, whatever is asked for it: the usual price, at most what buyers paid
-- (`paid`, M.saleCap) and, on a peak, the top of the long band (`peakTop`). nil without a usual price.
local function normalPrice(usual, paid, peakTop)
    if not U.finite(usual) or usual <= 0 then
        return nil
    end
    return math.min(usual, paid or usual, peakTop or usual)
end

-- The top of the long price's band while the item stands on a peak (M.longTrend), else nil.
local function peakBand(trend, long)
    return trend == "peak" and U.stepDown(long * M.PEAK_RATIO) or nil
end

local function paidExit(saleCap)
    return U.finite(saleCap) and saleCap > 0 and U.stepDown(saleCap) or nil
end

-- The same for a deal, a craft or a bid that carries its profit, cost, deposit (`risk`) and units
-- (`qty`), with `worth` as above. `vendor`: what a vendor pays for one unit; without it the deal's own
-- figure, else the item's.
function M.dealExpected(d, saleChance, vendor)
    if type(d) ~= "table" or not U.finite(d.profit) or not U.finite(d.cost) then
        return nil
    end
    local risk = U.finite(d.risk) and d.risk or 0
    vendor = U.finite(vendor) and vendor or U.finite(d.vendor) and d.vendor or d.id and M.env.vendorPrice(d.id, true)
    return expectedOf(d.profit + d.cost + risk, d.cost, risk, saleChance, (vendor or 0) * (d.qty or 1), d.worth)
end

-- The return a day on the money a deal ties up: its expected profit against its cost, over the
-- days its units take to sell at `perDay` (at least a day). nil without a rate.
function M.dayReturn(ev, cost, qty, perDay)
    if not U.finite(ev) or not U.finite(cost) or cost <= 0 or not U.finite(perDay) or perDay <= 0 then
        return nil
    end
    local days = math.max(1, (qty or 1) / perDay)
    return ev / cost / days, days
end

-- A thin purchase rate leaned on a similar items' rate (`prior`, units a day): the M.PRIOR_HOURS
-- the estimate adds to its hours watched count `prior`'s sales instead of none, so one scan pair
-- reads between the two and many scan pairs read as the item's own.
function M.withPrior(perDay, hours, prior)
    if not U.finite(perDay) or not U.finite(prior) or prior <= 0 then
        return perDay
    end
    hours = U.finite(hours) and math.max(0, hours) or 0
    return perDay + prior * M.PRIOR_HOURS / (hours + M.PRIOR_HOURS)
end

-- Similar items: a plain item's or commodity's sales lean on those of items of the same key type at
-- about its usual price and with about as many units listed (the neighbouring cells of M.peerCell:
-- within a factor of 2 either way). Their rates are averaged geometrically, so a few fast sellers
-- do not make every slow item look fast. M.PEER_HOURS of that rate stand in for the M.PRIOR_HOURS
-- of no sale, and the item's own hours outweigh them as they add up. One sale in a few hours read
-- as several a day and no sale as 0: against TSM's region sales (tools/calibrate.py, 18.11.2026,
-- with Deals.saleability's cap at the item's own upper limit) the typical error went from x5.7 to
-- x4.2 and the order of items from 0.66 to 0.73.
M.PEER_HOURS = 8
M.PEER_MIN = 5 -- similar items with sales data needed for their rate to count
M.PEER_OFFSET = 0.1 -- units a day added before the logarithm, so items at 0 a day count too

-- The cell of an item among similar ones: its price band and its listed-units band (powers of 2).
-- nil without a usual price.
function M.peerCell(h, usual)
    if not U.finite(usual) or usual <= 0 then
        return nil
    end
    local scan = type(h) == "table" and type(h.scan) == "table" and h.scan or {}
    local listed = 0
    if type(scan.above) == "table" and U.finite(scan.above[1]) then
        listed = math.max(0, scan.above[1])
    end
    local log2 = math.log(2)
    return math.floor(math.log(usual) / log2 + 0.5), math.floor(math.log(listed + 1) / log2 + 0.5)
end

-- Units a day that left the listings over the last `span` days before `now`: the falls of the
-- listed count between day records at most two days apart, over the days they cover. A sale and an
-- expiry both lower the count, so this is an upper bound of the sales; nil, watched below 2 days.
-- Also the units sold a day the same records hold (the site's or the player's), nil without any.
function M.listingFalls(h, now, span)
    local days = type(h) == "table" and type(h.days) == "table" and h.days or nil
    if not days then
        return nil, 0
    end
    local today = math.floor((now or 0) / 86400)
    local falls, watched, sold, soldDays, prev = 0, 0, 0, 0, nil
    for _, d in ipairs(days) do
        if type(d) == "table" and U.finite(d.d) and d.d <= today and d.d > today - (span or 14) then
            if U.finite(d.s) and d.s > 0 then
                sold, soldDays = sold + d.s, soldDays + 1
            end
            if U.finite(d.n) and d.n >= 0 then
                local gap = prev and d.d - prev.d
                if gap and gap >= 1 and gap <= 2 then
                    falls, watched = falls + math.max(0, prev.n - d.n), watched + gap
                end
                prev = d
            end
        end
    end
    if watched < 2 then
        return nil, watched
    end
    return falls / watched, watched, soldDays > 0 and sold / soldDays or nil
end

-- The value an item adds to its cell, and the similar items' rate from a cell sum of `n` values;
-- nil below M.PEER_MIN items.
function M.peerValue(perDay)
    return math.log(math.max(0, perDay) + M.PEER_OFFSET)
end

function M.peerRate(sum, n)
    if not U.finite(sum) or not n or n < M.PEER_MIN then
        return nil
    end
    return math.max(0, math.exp(sum / n) - M.PEER_OFFSET)
end

-- Units a day from `units` (effective) seen in `hours` with M.PEER_HOURS of the similar items'
-- rate `peer` in place of the M.PRIOR_HOURS of no sale.
function M.withPeers(units, hours, peer)
    hours = U.finite(hours) and math.max(0, hours) or 0
    return (math.max(0, units or 0) + peer * M.PEER_HOURS / 24) / (hours + M.PEER_HOURS) * 24
end

-- The median of an item's daily usual prices over the last `span` days before `now` (today
-- included); nil and the days found when fewer than M.MEDIAN_MIN_DAYS have a price.
local function medianTarget(h, now, span)
    span = span or M.MEDIAN_DAYS
    local days = type(h) == "table" and type(h.days) == "table" and h.days or {}
    local today = math.floor((now or 0) / 86400)
    local values = {}
    for _, d in ipairs(days) do
        local m, day = type(d) == "table" and d.m, type(d) == "table" and d.d
        if type(m) == "number" and m > 0 and m < huge and type(day) == "number" then
            if day <= today and day > today - span then
                values[#values + 1] = m
            end
        end
    end
    if #values < M.MEDIAN_MIN_DAYS then
        local low
        for _, v in ipairs(values) do
            if not low or v < low then
                low = v
            end
        end
        return nil, #values, low
    end
    return wholeMedian(values), #values
end

function M.medianTarget(h, now, span)
    local median, n = medianTarget(h, now, span)
    return median, n
end

-- A short sample uses the lowest known price and marks the result as weak.
function M.usualTarget(h, now)
    local median, n, low = medianTarget(h, now)
    if median then
        return median, n, false
    end
    if type(h) ~= "table" then
        return nil, 0
    end
    local usual = M.usual(h)
    if usual and (not low or usual < low) then
        low = usual
    end
    local flow = type(h.flow) == "table" and h.flow.market
    if U.finite(flow) and flow > 0 and (not low or flow < low) then
        low = flow
    end
    if not low then
        return nil, n
    end
    return low, n, true
end

local function lotPrefix(rows, count, lastQty)
    local lots = {}
    for i = 1, count do
        local r = rows[i]
        lots[i] = { unit = r.unit, qty = i == count and lastQty or r.qty, auctionID = r.auctionID }
    end
    return lots
end

local function queueAfterPurchase(h, now, rows, count, lastQty, queue)
    if not queue then
        if not h or not h.lots or not (h.sales or h.flow) then
            return nil
        end
        if not U.finite(h.lotsAt) or not U.finite(now) or now < h.lotsAt or now - h.lotsAt > M.LISTED_AGE then
            return nil
        end
        local seq, remaining = M.unpackLots(h.lots), {}
        for i = 1, #seq, 3 do
            local unit = seq[i]
            remaining[unit] = (remaining[unit] or 0) + seq[i + 1]
        end
        queue = { remaining = remaining, through = 0 }
    end
    local remaining = queue.remaining
    for i = queue.through + 1, count do
        local row = rows[i]
        local unit = math.floor(row.unit + 0.5)
        if remaining[unit] then
            local left = remaining[unit] - (i == count and lastQty or row.qty)
            remaining[unit] = left > 0 and left or nil
        end
    end
    queue.through = count
    return queue
end

-- Evaluates one item's listings (cheapest first) for a market reset (Deals -> Market reset): every
-- lot under the item's usual price bought at once, to relist alone at that price.
-- ctx: kind, history, now, market (the resale cap, resaleCap in Deals, or nil), held (units in stock),
-- budget (copper this item may take: the smallest of the strategy's limits), trust, deposit,
-- depositVendor, vendor (what a vendor pays for one), duration, settings {minProfit, minROI},
-- siteDemand and siteChance (the site's sales, for an item without scan pairs of its own).
-- Returns the deal { mode = "flip", strategy = "median", qty, cost, exit, median, days, profit,
-- roi, maxUnit, lots, perDay, quality, saleChance, weak } or nil and a reason:
-- "no_median" (too few days of prices), "sources_disagree"
-- (own and shared medians far apart, M.sourcesDisagree), "no_gap",
-- "budget", "enough_stock", "small", "too_much" (more on sale under the price than sells in a few
-- days, or more lots than resetMaxLots), "undercut" (rivals post under it before it sells).
M.RESET_TRUST_HOURS = 2

-- The site's sales near `price` when the player's own scans have no figure, or a shorter one than the
-- site's forecast (`stands`, Deals.siteDemand); nil when the own scans are the figure.
function M.leadingDemand(site, pairs)
    return site and (pairs < 1 or site.stands) and site or nil
end

local function siteDemandFor(ctx, price, pairs)
    return M.leadingDemand(ctx.siteDemand and ctx.siteDemand(price, ctx), pairs)
end

-- A rate supported by fewer than two observations or an old local
-- sample cannot distinguish the three listing durations reliably.
function M.termHours(rate, pairsSeen, age, batch, ahead)
    if rate and rate > 0 and (pairsSeen or 0) >= 2 and (age or 0) <= 3 * 3600 then
        return 24 * (batch + ahead) / rate
    end
end

-- The winner keeps the probability used to weigh its proceeds. A sale with
-- no evidence has no percentage, even if a price cap lets the route through.
function M.sameForecast(c, item, price, qty, bought, peak, selling)
    return c
        and c.at == item.at
        and c.scope == item.scope
        and c.key == item.key
        and c.hours == (selling or M.MAX_LISTING_HOURS)
        and c.price == price
        and c.qty == qty
        and c.bought == bought
        and c.peak == (peak or nil)
end

local function batchChance(ctx, price, bought, queue, site, peak, selling)
    local qty = bought + (ctx.held or 0)
    local item = ctx.saleBook and ctx.saleBook(ctx)
    local p, parts, approx
    if item then
        local cached = ctx.previousSale
        if cached and M.sameForecast(cached.forecast, item, price, qty, bought, peak, selling) then
            return cached.saleChance, cached.chanceParts, cached.forecast.approx
        end
        cached = ctx.previousReset
        if cached and M.sameForecast(cached.forecast, item, price, qty, bought, peak, selling) then
            return cached.saleChance, cached.chanceParts, cached.forecast.approx
        end
        local _
        p, parts, _, approx = M.saleFromScan(item, price, qty, bought, peak, selling)
    end
    if not item and site and ctx.siteChance then
        p = ctx.siteChance(price, qty, ctx, queue, selling)
        approx = U.finite(p)
    end
    if not item and not p then
        p, parts =
            M.saleChance(ctx.history, price, qty, ctx.now, ctx.trust, queue, ctx.rounds, site and site.perDay, selling)
    end
    if not U.finite(p) then
        return nil
    end
    p = math.max(0, math.min(1, p))
    return peak and p * M.PEAK_CHANCE or p, parts, approx
end

function M.dealHours(d)
    return d and d.duration and d.duration ~= 3 and M.env.durationHours(d.duration) or M.MAX_LISTING_HOURS
end

function M.setSaleChance(d, p, parts, approx, qty, item, peak)
    d.saleChance, d.chanceParts = p, parts
    d.forecast = {
        price = d.exit,
        qty = qty,
        bought = d.qty,
        hours = M.dealHours(d),
        at = item and item.at,
        scope = item and item.scope,
        key = item and item.key,
        approx = approx or nil,
        peak = peak or nil,
    }
end

-- The winning bid removes the cheap lots. Count only the queue left
-- in front of this exit, plus stock the player still needs to sell.
local termCosts = {}
function M.dealTerm(ctx, price, qty, rate, pairsSeen, site, nextUnit)
    local vendor = ctx.depositVendor or ctx.vendor
    local long = M.depositRisk(ctx.kind, vendor, qty, ctx.deposit, ctx.duration or 3)
    if not ctx.id then
        return ctx.duration or 3, long
    end
    local h = ctx.history
    local batch = qty + (ctx.held or 0)
    if ctx.personalHours and ctx.ownBatch ~= batch then
        ctx.ownBatch = batch
        ctx.ownHours = ctx.personalHours(ctx.site.key, batch, ctx.slice)
    end
    local data = h and (h.sales or h.flow)
    local age = not site and data and ageOf(ctx.now, data.at) or 0
    local ahead = 0
    if not ctx.ownHours and nextUnit and nextUnit < price then
        local book = ctx.saleBook and ctx.saleBook(ctx)
        if book and book.counts then
            for unit, n in pairs(book.counts) do
                if unit < price then
                    ahead = ahead + n
                end
            end
        else
            for _, row in ipairs(ctx.buyRows or {}) do
                if row.unit >= price then
                    break
                end
                ahead = ahead + row.qty
            end
        end
        ahead = math.max(0, ahead - qty)
    end
    local hours = ctx.ownHours or M.termHours(rate, pairsSeen, age, batch, ahead)
    if not hours then
        return 3, long
    end
    if ctx.shortDeposit == nil then
        ctx.shortDeposit = M.env.depositFn(ctx.id, ctx.kind, 1) or false
        ctx.middleDeposit = M.env.depositFn(ctx.id, ctx.kind, 2) or false
        local cut = M.undercutRate(h)
        ctx.cuts = cut and cut.perHour or 0
    end
    local short = M.depositRisk(ctx.kind, vendor, qty, ctx.shortDeposit, 1)
    local mid = M.depositRisk(ctx.kind, vendor, qty, ctx.middleDeposit, 2)
    local d = M.bestTerm(termCosts, hours, ctx.cuts, price * qty, short, mid, long)
    return d, d == 1 and short or d == 2 and mid or long, hours
end

-- The most units of a reset with `days` of its sales allowed, stock included. A weak find keeps to
-- M.MEDIAN_WEAK_DAYS, and to one unit on trust unless it was watched without a sale (`unsold`).
local function resetMost(perDay, days, weak, unsold)
    if days == math.huge then
        return days
    end
    local most = math.floor(perDay * (weak and math.min(M.MEDIAN_WEAK_DAYS, days) or days))
    return weak and not unsold and math.max(most, 1) or most
end

-- The same of a resale: at least one unit of an item that sells often enough.
local function resaleMost(perDay, days)
    return days == math.huge and days or math.max(1, math.floor(perDay * days))
end

-- Worth less than nothing on average: what a reset loses unsold outweighs what it earns sold.
function M.resetLoses(d, vendor)
    local ev = d.saleChance and M.dealExpected(d, d.saleChance, vendor) or d.ev
    return U.finite(ev) and ev <= 0
end

-- The price a reset relists at before the gap rule: the usual price (at most `market`), never above what
-- buyers were seen paying (most of them), because an asking-price median nobody paid was a reset that sat
-- on the shelf. Returns it, what was paid and whether that lowered it, then what M.usualTarget returns.
local function resetTarget(h, now, s, market)
    local median, days, short = M.usualTarget(h, now)
    if not median then
        return nil
    end
    local target = median
    if U.finite(market) and market > 0 then
        target = math.min(target, market)
    end
    local paid = M.paidTop(h)
    local paidCap = check(s, "capPaid") and U.finite(paid) and paid > 0 and paid < target
    return paidCap and paid or target, paid, paidCap, median, days, short
end

-- The relist price of a reset for the sniper, which knows an item's lowest price and none of its lots: nil
-- unless at least one unit sells there within resetDays by the player's scans or the site (`siteDemand`).
-- The unit a full scan offers on trust is left out, because every item nobody buys would take a price check.
function M.resetExit(h, now, s, siteDemand)
    local target, _, _, _, _, short = resetTarget(h, now, s)
    local exit = target and U.stepDown(target)
    if not exit or exit <= 0 or check(s, "capSources") and M.sourcesDisagree(h, now) then
        return nil
    end
    local q = M.quality(h, exit, now)
    local site = M.leadingDemand(siteDemand(exit), q.pairs)
    local perDay = site and site.perDay or q.perDay or 0
    local weak = short or not (site and site.pairs >= 2 or not site and q.reliable)
    return perDay > 0 and resetMost(perDay, checkMost(s, "resetDays"), weak, true) >= 1 and exit or nil
end

function M.evaluateMedian(rows, ctx)
    local s = ctx.settings or {}
    local h = ctx.history
    local now = ctx.now or 0
    local target, paid, paidCap, median, medianDays, short = resetTarget(h, now, s, ctx.market)
    if not target then
        return nil, "no_median"
    end
    -- The gap rule: lots far dearer than the cheap ones are asking prices nobody pays, and a usual
    -- price drawn up by them is no price to relist at. Sales seen above the jump prove it wrong.
    local gap = check(s, "capGap") and M.gapPrice(ctx.allListings or rows)
    if U.finite(gap) and gap > 0 and gap < target and not (U.finite(paid) and paid > gap) then
        target = gap
    end
    local exit = U.stepDown(target)
    if ctx.excludedUnit and exit and ctx.excludedUnit < exit then
        return nil, "blocked"
    end
    if not U.finite(exit) or exit <= 0 then
        return nil, "no_median"
    end
    -- Own scans and shared scans far apart: the combined median mixes two different pictures.
    if check(s, "capSources") and M.sourcesDisagree(h, now) then
        return nil, "sources_disagree"
    end
    -- A market reset buys EVERY unit listed under the price it relists at, or nothing: a seller
    -- left below it would sell first and the reset would be a plain resale (Deals -> Resale buys
    -- part of the listings under a higher price that stays). Units at or above the relist price
    -- are no competition and stay.
    local qty, cost, count = 0, 0, 0
    for i, r in ipairs(rows) do
        if r.unit >= exit then
            break
        end
        qty, cost = qty + r.qty, cost + r.qty * r.unit
        count = i
    end
    if qty < 1 then
        return nil, "no_gap"
    end
    if ctx.most and qty > ctx.most then
        return nil, "carried"
    end
    if count > checkMost(s, "resetMaxLots") then
        return nil, "too_much"
    end
    local q = M.quality(h, exit, now)
    -- The site's sales stand in, as they do for a resale. Without them a player who scans twice a day was
    -- offered one speculative unit of everything and never a whole reset.
    local site = siteDemandFor(ctx, exit, q.pairs)
    local weak = short or not q.reliable
    if site then
        weak = short or site.pairs < 2
    end
    local trust = U.finite(ctx.trust) and ctx.trust or 1
    local perDay = (site and site.perDay or q.perDay or 0) * trust
    local held = ctx.held or 0
    local counted = check(s, "countHeld") and held or 0
    -- The whole supply must sell in a few days of the item's sales (a day with weak data). One
    -- unit on trust only until M.RESET_TRUST_HOURS were watched: no sale by then is an item nobody
    -- buys at that price, however few days its price is known (a 5g lot offered to relist at an
    -- asking price of 990g that never sold).
    local seen, watched = q.pairs, q.watched or 0
    if site then
        seen, watched = M.RELIABLE_PAIRS, site.hours
    end
    local unsold = seen >= M.RELIABLE_PAIRS and watched >= M.RESET_TRUST_HOURS and not q.stale and perDay <= 0
    local cap = resetMost(perDay, checkMost(s, "resetDays"), weak, unsold) - counted
    if cap < 1 then
        return nil, counted > 0 and "enough_stock" or "not_selling"
    end
    if qty > cap then
        return nil, "too_much"
    end
    -- Undercut often: a rival posts under the reset price before its units sell, and they wait
    -- behind him.
    local cut, cuts = M.undercutRate(h), nil
    if cut and cut.cuts >= M.RESET_CUTS_SEEN and perDay > 0 then
        cuts = cut.perHour * (qty + counted) / perDay * 24
        if cuts > checkMost(s, "resetMaxCuts") then
            return nil, "undercut"
        end
    end
    local over = cost > (ctx.budget or 0)
    if over and check(s, "hideOverGold") then
        return nil, "budget"
    end
    local duration, risk = M.dealTerm(ctx, exit, qty, perDay, site and site.pairs or q.pairs, site)
    local net = M.net(exit, qty)
    local profit = net - cost - risk
    local roi = cost > 0 and profit / cost or 0
    local thresholds = M.thresholds(s)
    if profit < thresholds.minProfit or roi < thresholds.minROI then
        return nil, profit > 0 and "small" or "no_gap"
    end
    local best = {
        mode = "flip",
        strategy = "median",
        duration = duration,
        qty = qty,
        cost = cost,
        exit = exit,
        median = median,
        days = medianDays,
        profit = profit,
        roi = roi,
        risk = risk,
        maxUnit = rows[count].unit,
        perDay = perDay,
        reset = true,
        paidCap = paidCap or nil,
        over = over or nil,
        counted = counted > 0 and counted or nil,
        neverSold = ctx.neverSold,
        unsold = unsold or nil,
        cuts = cuts,
    }
    best.quality, best.weak, best.siteSales = q, weak or nil, site and true or nil
    local queue
    if not (ctx.saleBook and ctx.saleBook(ctx)) then
        queue = queueAfterPurchase(h, now, rows, count)
    end
    local selling = M.dealHours(best)
    local saleChance, parts, approx = batchChance(ctx, exit, best.qty, queue, site, nil, selling)
    if not saleChance and not ctx.book and ctx.chanceEstimate then
        saleChance = ctx.chanceEstimate(exit, best.qty + held, ctx, selling)
        approx = U.finite(saleChance)
    end
    M.setSaleChance(best, saleChance, parts, approx, best.qty + held, ctx.book)
    -- The median can stand far above today's price, and unsold stock brings half of today's.
    local trend, _, long = M.longTrend(h, now)
    local normal = normalPrice(M.usual(h), paidExit(ctx.saleCap), peakBand(trend, long))
    best.worth = normal and M.net(normal, qty) or nil
    if U.finite(saleChance) then
        best.ev = M.expectedProfit(net, cost, risk, saleChance, (ctx.vendor or 0) * qty, best.worth)
    end
    if (saleChance or 1) < check(s, "resetMinSaleChance") then
        return nil, "not_selling"
    end
    if check(s, "resetNeedsGain") and M.resetLoses(best, ctx.vendor) then
        return nil, "not_selling"
    end
    best.lots, best.lotCount = lotPrefix(rows, count), count
    return best
end

-- Whether a listed resale or reset still passes the checks of M.CHECKS with the settings `s`.
function M.passes(d, s)
    local rate, units = d.perDay or 0, (d.qty or 0) + (d.counted or 0)
    if d.strategy == "median" then
        if
            units > resetMost(rate, checkMost(s, "resetDays"), d.weak, d.unsold)
            or (d.saleChance or 1) < check(s, "resetMinSaleChance")
            or (d.lotCount or 0) > checkMost(s, "resetMaxLots")
            or (d.cuts or 0) > checkMost(s, "resetMaxCuts")
            or check(s, "resetNeedsGain") and M.resetLoses(d) -- the dearest question, so it comes last
        then
            return false
        end
    elseif d.mode == "flip" and d.scanPairs then
        if d.scanPairs < 1 then
            if check(s, "resaleNeedsData") then
                return false
            end
        elseif rate < check(s, "resaleMinSales") or units > resaleMost(rate, checkMost(s, "resaleDays")) then
            return false
        end
        if
            d.scanPairs < 2 and units > checkMost(s, "resaleNewUnits")
            or d.seen and units > math.max(1, d.seen) and check(s, "resaleSeenOnly")
        then
            return false
        end
    end
    return not (d.neverSold and check(s, "skipNeverSold") or d.over and check(s, "hideOverGold"))
end

-- Market reference
-- What an item's price has been, by source, for its tooltip and its history window. Only the
-- history of the open house is read (it is kept per house and faction), so houses never mix:
--   own        the player's own full scans; the only source of what was listed at a scan (the
--              cheapest unit and the units of the last scan, h.scan.low and h.units)
--   community  scans shared by other players (guild, realm channel, the Sync helper's community
--              data): observations of the market, never a listing
--   external   reserved and empty: Undermine Exchange documents no API for WoW Forever
-- Each day record keeps the combined usual price and cheapest (m, min: what the median strategy
-- reads) and, per source, lm/lmin (own scans) and cm/cmin (shared scans). Older records without
-- them count in the combined figures only.
M.REF_DAYS = 14
M.REF_MIN_DAYS = 5 -- days of prices before an item can be called undervalued
M.REF_UNDER = 0.75 -- the cheapest at most this share of the median is undervalued
M.REF_SPLIT_DAYS = 3 -- days each source needs before the two are compared
M.REF_DISAGREE = 0.25 -- own and community medians further apart than this disagree
M.REF_CURRENT_AGE = 2 * 3600 -- an own scan older than this says nothing of the cheapest now
M.TREND_SPANS = { 3, 7, 14 }
M.TREND_MIN_DAYS = 3

-- A short price history kept as one string, so the saved data stays small: "S:v1,v2,...", where S
-- is the number of the last slot (an hour or a day since 1970) and the values run up to it, one per
-- slot, an empty one where no scan read the item. Scan keeps 24 hours (h.hr) and 30 days (h.mo).
M.HOURS_KEPT, M.MONTH_KEPT = 24, 30

-- `into`: a table to reuse for the values (its entries past the count are stale), so the callers
-- below that only read the values before their next call make no new table per read.
local ringScratch = {}
local function ringRead(text, into)
    local last, body = tostring(text or ""):match("^([0-9]+):(.*)$")
    last = tonumber(last)
    local values = into or {}
    if not last then
        return nil, values
    end
    local i = 0
    for piece in (body .. ","):gmatch("([^,]*),") do
        i = i + 1
        values[i] = tonumber(piece)
    end
    return last, values, i
end

-- A whole ring of `size` slots: its last slot and its values. Digits by name: %d is far slower.
local WHOLE = {}
local function wholeRing(text, size)
    local shape = WHOLE[size]
    if not shape then
        shape = "^([0-9]+):(" .. ("[0-9]*,"):rep(size - 1) .. "[0-9]*)$"
        WHOLE[size] = shape
    end
    return text:match(shape)
end

-- The string with `value` set for `slot` (later slots than the last shift the older ones out).
function M.ringPut(text, slot, value, size)
    if not (U.finite(slot) and U.finite(value) and value > 0) then
        return text
    end
    slot, value = math.floor(slot), math.floor(value + 0.5)
    if not text then
        return slot .. ":" .. string.rep(",", size - 1) .. value
    end
    text = tostring(text)
    local last = tonumber(text:match("^([0-9]+):[0-9,]*$"))
    if last then
        local shift = slot - last
        if shift >= size then
            return slot .. ":" .. string.rep(",", size - 1) .. value
        end
        local _, body = wholeRing(text, size)
        if shift >= 0 and body then
            if shift == 0 then
                return slot .. ":" .. (body:match("^(.*,)") or "") .. value
            end
            local first = 1
            for _ = 1, shift do
                first = body:find(",", first, true) + 1
            end
            return slot .. ":" .. body:sub(first) .. string.rep(",", shift) .. value
        end
    end
    return M.ringMerge(text, slot, { [0] = value }, size)
end

-- Merge many website observations at once. Offsets count backwards from the
-- pack's timestamp. A missing observation preserves any price already held.
-- A site pack merges up to four rings into every item record, so the usual ones are cut out of the
-- text by one match whose shape counts the slots; the kept slots stay text.
local mergeValues, mergeParts = {}, {}
local SHAPES = {}
-- A ring of `size` whole numbers, `drop` slots left out at its start and `again` at its end.
local function ringKept(text, drop, again, size)
    local id = (size * 64 + drop) * 64 + again
    local shape = SHAPES[id]
    if not shape then
        shape = "^[0-9]+:"
            .. ("[0-9]*,"):rep(drop)
            .. "("
            .. ("[0-9]*,"):rep(size - drop - again)
            .. ")"
            .. ("[0-9]*,"):rep(again - 1)
            .. "[0-9]*$"
        SHAPES[id] = shape
    end
    return text:match(shape)
end

-- Every slot of a ring of `size` whole numbers (at most 32), one capture each.
local SLOTS = {}
local function ringSlots(text, size)
    local shape = SLOTS[size]
    if not shape then
        shape = "^[0-9]+:" .. ("([0-9]*),"):rep(size - 1) .. "([0-9]*)$"
        SLOTS[size] = shape
    end
    return text:match(shape)
end

-- The ring moved on by `shift` slots with `value` in the slot `offset` before its last.
local PLACES = {}
local function ringPlace(text, slot, shift, offset, value, size)
    if offset == size - 1 then
        return nil
    end
    local id = (size * 64 + shift) * 64 + offset
    local shape = PLACES[id]
    if not shape then
        shape = "^[0-9]+:"
            .. ("[0-9]*,"):rep(shift)
            .. "("
            .. ("[0-9]*,"):rep(size - offset - 1)
            .. ")[0-9]*"
            -- An empty capture would give its position instead of an empty text.
            .. (offset > shift and "(" .. (",[0-9]*"):rep(offset - shift) .. ")" or "")
            .. "$"
        PLACES[id] = shape
    end
    local older, newer = text:match(shape)
    return older and slot .. ":" .. older .. tostring(value) .. (newer or "") .. (","):rep(shift)
end

local function joinOffsets(offsets, deepest)
    local parts = mergeParts
    for o = 0, deepest do
        local v = offsets[o]
        parts[deepest + 1 - o] = v and tostring(v) or ""
    end
    return table.concat(parts, ",", 1, deepest + 1)
end

-- A whole ring not ahead of `slot`, with offsets inside it; nil for any other.
local function ringQuick(text, slot, offsets, size)
    local deepest, given = 0, 0
    for o in pairs(offsets) do
        if o < 0 or o >= size or o % 1 ~= 0 then
            return nil
        end
        given = given + 1
        if o > deepest then
            deepest = o
        end
    end
    local colon = given > 0 and size <= 32 and text:find(":", 1, true)
    local last = colon and tonumber(text:sub(1, colon - 1))
    if not last or last > slot then
        return nil
    end
    local shift = slot - last
    if given == deepest + 1 then
        -- Every slot since the last pack, and the last few of the ring again.
        if given == size then
            return ringKept(text, 0, 1, size) and slot .. ":" .. joinOffsets(offsets, deepest)
        elseif shift <= deepest then
            local kept = ringKept(text, shift, given - shift, size)
            return kept and slot .. ":" .. kept .. joinOffsets(offsets, deepest)
        end
    end
    if given == 1 and shift <= deepest and offsets[deepest] then
        return ringPlace(text, slot, shift, deepest, offsets[deepest], size)
    end
    local held = mergeValues
    if shift < size then
        held = { ringSlots(text, size) }
        if not held[1] then
            return nil
        end
    elseif not ringKept(text, 0, 1, size) then
        return nil
    end
    local parts = mergeParts
    for i = 1, size do
        local v = offsets[size - i]
        if v == nil then
            parts[i] = i + shift <= size and held[i + shift] or ""
        else
            parts[i] = v and tostring(v) or ""
        end
    end
    return slot .. ":" .. table.concat(parts, ",", 1, size)
end

function M.ringMerge(text, slot, offsets, size)
    text = tostring(text or "")
    local quick = ringQuick(text, slot, offsets, size)
    if quick then
        return quick
    end
    -- A ring of whole numbers keeps their text: reading and writing each one again took most of this.
    local values, n = mergeValues, 0
    local last
    local at, body = text:match("^([0-9]+):([0-9,]*)$")
    if at then
        last = tonumber(at)
        for piece in (body .. ","):gmatch("([^,]*),") do
            n = n + 1
            values[n] = piece
        end
    else
        last, values, n = ringRead(text, mergeValues)
    end
    local top, parts, count = math.max(last or slot, slot), mergeParts, 0
    for s = top - size + 1, top do
        local v = offsets[slot - s]
        if v == nil and last and s <= last then
            v = values[s - last + n]
        end
        count = count + 1
        parts[count] = v and tostring(v) or ""
    end
    return top .. ":" .. table.concat(parts, ",", 1, count)
end

-- Adds `value` to the ring's slot (a count, where ringPut keeps the last price).
function M.ringAdd(text, slot, value, size)
    if not (U.finite(slot) and U.finite(value) and value > 0) then
        return text
    end
    slot = math.floor(slot)
    for _, point in ipairs(M.ringPoints(text, slot, 1)) do
        value = value + point.v
    end
    return M.ringPut(text, slot, value, size)
end

-- The ring's prices in the `size` slots up to `now` (a slot number), oldest first: { { d = slot, v } }.
function M.ringPoints(text, now, size)
    if not text then
        return {}
    end
    local last, values, n = ringRead(text, ringScratch)
    local out = {}
    if not last then
        return out
    end
    for i = 1, n do
        local s, v = last - n + i, values[i]
        if v and v > 0 and s <= now and s > now - size then
            out[#out + 1] = { d = s, v = v }
        end
    end
    return out
end

-- The points of the ring in the `size` slots up to `now` and before slot `before`: their count, the
-- sum of their values and the latest slot, as ringPoints would give them, without a table per point
-- (dailySales reads two rings for every item of a scan).
function M.ringBefore(text, now, size, before)
    if not text then
        return 0, 0, nil
    end
    local last, values, n = ringRead(text, ringScratch)
    if not last then
        return 0, 0, nil
    end
    local count, sum, latest = 0, 0, nil
    for i = 1, n do
        local s, v = last - n + i, values[i]
        if v and v > 0 and s <= now and s > now - size and s < before then
            count, sum = count + 1, sum + v
            latest = s
        end
    end
    return count, sum, latest
end

-- Sales above the usual price
-- The site works Est./day and Sale chance out at an item's usual price. What sells above it is read from the
-- item's own past: the units sold in the hours of the last day and on the days before (two weeks, half
-- the weight every 3 days) while the usual price stood that high, as a share of those sold while it stood
-- at today's. An item with little past leans on what all items showed: at p times the usual price the
-- sales fall with the fourth power of p. In proportion to the price, as before, Est./day came to 5
-- times what sold at 1.1 times the usual price and to 21 times at 1.5 (docs/analytics-model.md).
M.ABOVE_FLOOR = 0.95 -- a usual price of this share of a price or more counts as reaching it
M.ABOVE_POWER = 4
M.ABOVE_DAYS = 0.5 -- days of sales the rule of all items weighs as much as

-- What the item read last sold at each level of its usual price: a scan asks about several prices of
-- one item in turn.
local levels = { n = 0, price = {}, sold = {}, hourPrice = {}, hourSold = {} }
local function slotValue(last, values, count, slot)
    local i = last and count - last + slot
    return i and i >= 1 and i <= count and values[i] or nil
end
local function addLevel(l, price, units)
    if U.finite(price) and price > 0 and U.finite(units) and units > 0 then
        l.n = l.n + 1
        l.price[l.n], l.sold[l.n] = price, units
    end
end
local function siteLevels(h, now)
    local l, hour = levels, math.floor(now / 3600)
    local days = type(h.days) == "table" and h.days or nil
    if
        l.h == h
        and l.hour == hour
        and l.prices == h.siteHours
        and l.units == h.siteSoldHours
        and l.days == days
        and l.dayCount == (days and #days)
    then
        return l
    end
    l.h, l.hour, l.prices, l.units = h, hour, h.siteHours, h.siteSoldHours
    l.days, l.dayCount = days, days and #days
    l.n = 0
    local lastPrice, prices, priceCount = ringRead(h.siteHours, l.hourPrice)
    local lastSold, sold, soldCount = ringRead(h.siteSoldHours, l.hourSold)
    local recent, watched = 0, 0
    for back = 0, M.HOURS_KEPT - 1 do
        local price = slotValue(lastPrice, prices, priceCount, hour - back)
        local units = slotValue(lastSold, sold, soldCount, hour - back)
        if price or units then
            local weight = 0.5 ^ (back * 3600 / M.SALE_HALF_LIFE)
            watched, recent = watched + weight, recent + weight * (units or 0)
            addLevel(l, price, weight * (units or 0))
        end
    end
    l.perDay = lastSold and watched > 0 and recent / watched * 24 or nil
    -- The hours reach into yesterday: with them the days start the day before it.
    local today = math.floor(now / 86400)
    local first = lastSold and 2 or 0
    for _, d in ipairs(days or {}) do
        local back = U.finite(d.d) and today - d.d or -1
        if back >= first and back < 14 and U.dayShared(d) then
            addLevel(l, d.m, 0.5 ^ (back * 86400 / M.SALE_HALF_LIFE) * (d.ls and d.cs or not d.ls and d.s or 0))
        end
    end
    return l
end

-- The share of an item's sales (`perDay` a day at its usual price) that is left at `price`: 1 up to the
-- usual price, never more than the usual price is of `price`.
function M.shareAbove(h, usual, price, perDay, now)
    if not U.finite(usual) or usual <= 0 or not U.finite(price) or price <= usual then
        return 1
    end
    local all, above = 0, 0
    if h then
        local l = siteLevels(h, now)
        for i = 1, l.n do
            if l.price[i] >= M.ABOVE_FLOOR * usual then
                all = all + l.sold[i]
                if l.price[i] >= M.ABOVE_FLOOR * price then
                    above = above + l.sold[i]
                end
            end
        end
    end
    local part = usual / price
    local assumed = M.ABOVE_DAYS * perDay
    local share = all + assumed > 0 and (above + assumed * part ^ M.ABOVE_POWER) / (all + assumed)
        or part ^ M.ABOVE_POWER
    return math.min(part, share)
end

-- Units a day buyers take at whatever is cheapest: the site's rate, or its last day when that was busier.
function M.shelfRate(h, perDay, now)
    return math.max(perDay, h and siteLevels(h, now).perDay or 0)
end

-- Compare two local market observations roughly 24 hours apart. Daily
-- medians and a live buyout are different measures and cannot fill a gap.
function M.dayChange(h, now)
    local scan = type(h) == "table" and h.scan
    if
        not scan
        or not U.finite(scan.at)
        or scan.at > now
        or now - scan.at > M.REF_CURRENT_AGE
        or not U.finite(scan.market)
        or scan.market <= 0
    then
        return
    end
    local previous
    if U.finite(scan.wasAt) and math.abs(scan.at - scan.wasAt - 86400) <= 3600 then
        previous = scan.was
    end
    if not U.finite(previous) or previous <= 0 then
        local hour = math.floor(scan.at / 3600) - 24
        local point = M.ringPoints(h.hr, hour, 1)[1]
        previous = point and point.v
    end
    if U.finite(previous) and previous > 0 then
        return scan.market / previous - 1, previous, scan.market
    end
end

-- What the month's rings keep of a daily row that leaves the records. `newest`: the last row left.
function M.retireDay(h, old, newest)
    local shared = U.dayShared(old)
    local mine = old.ls or not shared and old.s
    local site = shared and (old.ls and (old.cs or 0) or old.s)
    if U.finite(mine) and mine > 0 then
        h.localSoldDays = M.ringPut(h.localSoldDays, old.d, mine, M.MONTH_KEPT)
    end
    if U.finite(site) and site > 0 then
        h.siteSoldDays = M.ringPut(h.siteSoldDays, old.d, site, M.MONTH_KEPT)
    end
    if U.dayCm(old) and not U.dayLm(old) and newest and old.d > newest.d - M.MONTH_KEPT then
        h.sharedDays = M.ringPut(h.sharedDays, old.d, old.m, M.MONTH_KEPT)
    end
end

function M.trimDays(h, limit)
    local days = h.days
    while #days > limit do
        local old = table.remove(days, 1)
        M.retireDay(h, old, days[#days])
    end
end

-- The chart's points of an item for one range: "hours" (the last 24 hours, one point an hour),
-- "week" or "month" (the last 7 or 30 days, one a day; the days' own records fill the days the
-- month string has not seen yet). Oldest first: { { d, v } }, with `filled` on the days of another
-- collector (h.fd), which the charts name; `unit` 3600 or 86400; then the
-- range's first and last slot, so the chart sets each point at its own time across the whole range.
function M.rangePrices(h, now, range, site)
    local unit = range == "hours" and 3600 or 86400
    local size = range == "hours" and M.HOURS_KEPT or range == "month" and M.MONTH_KEPT or 7
    local top = math.floor((now or 0) / unit)
    if type(h) ~= "table" then
        return {}, unit, top - size + 1, top
    end
    local slots, out = {}, {}
    if range == "hours" then
        local localHours = M.ringPoints(h.hr, top, size)
        if not (site or h.siteHours) then
            return localHours, unit, top - size + 1, top
        end
        for _, p in ipairs(M.ringPoints(h.siteHours, top, size)) do
            p.site = true
            slots[p.d] = p
        end
        if site and site.at <= now then
            local hour = math.floor(site.at / unit)
            slots[hour] = { d = hour, v = site.m, site = true }
        end
        for _, p in ipairs(localHours) do
            slots[p.d] = p
        end
    else
        if h.sharedDays then
            for _, p in ipairs(M.ringPoints(h.sharedDays, top, size)) do
                p.filled = h.fd and p.d <= h.fd or nil
                slots[p.d] = p
            end
        end
        for _, day in ipairs(type(h.days) == "table" and h.days or {}) do
            if type(day) == "table" and U.finite(day.m) and day.m > 0 and U.finite(day.d) and day.d > top - size then
                -- External minima are a display fallback. An official market price
                -- already in the slot is a better comparison with our own scans.
                if not day.auctionator or not slots[day.d] then
                    local filled = h.fd and day.d <= h.fd and U.dayShared(day) or nil
                    slots[day.d] = { d = day.d, v = day.m, auctionator = day.auctionator, filled = filled }
                end
            end
        end
        for _, p in ipairs(M.ringPoints(h.mo, top, size)) do
            slots[p.d] = p
        end
    end
    for slot = top - size + 1, top do
        if slots[slot] then
            out[#out + 1] = slots[slot]
        end
    end
    return out, unit, top - size + 1, top
end

-- The chosen period of a chart, or the next longer one for which `has(range)` is true. Without site
-- hours an item often has one price in the last 24 hours and two weeks of daily ones, and a chart left
-- on 24 hours by the item before looked empty.
local LONGER = { hours = "week", week = "month" }
function M.widerRange(chosen, has)
    local range = chosen
    while range and not has(range) do
        range = LONGER[range]
    end
    return range or chosen
end

-- Units sold a day at any price: the mean of the bars the week's chart shows, from the first of them to
-- yesterday, days without a sale included. Nil before a day is over.
function M.soldADay(h, now)
    local points, _, _, today = M.salesPoints(h, now, "week")
    local units, first = 0, nil
    for _, point in ipairs(points) do
        if point.d < today then
            units, first = units + point.v, math.min(first or point.d, point.d)
        end
    end
    return first and units / (today - first) or nil
end

-- A scan pair may appear in the log, the daily count and the website's scans.
-- Keep the larger count per slot. Never spread a daily total across invented hours.
function M.salesPoints(h, now, range)
    local hourly = range == "hours"
    local unit = hourly and 3600 or 86400
    local size = hourly and M.HOURS_KEPT or range == "month" and M.MONTH_KEPT or 7
    local top = math.floor((now or 0) / unit)
    local first, out, slots = top - size + 1, {}, {}
    if type(h) ~= "table" then
        return out, unit, first, top
    end
    local function put(slot, qty, site)
        if U.finite(slot) and slot >= first and slot <= top and U.finite(qty) and qty > 0 then
            local old = slots[slot]
            if not old or qty > old.v or qty == old.v and not site then
                slots[slot] = { d = slot, v = qty, sales = true, site = site }
            end
        end
    end
    for _, point in ipairs(M.ringPoints(hourly and h.siteSoldHours or not hourly and h.siteSoldDays, top, size)) do
        put(point.d, point.v, true)
    end
    if not hourly then
        for _, point in ipairs(M.ringPoints(h.localSoldDays, top, size)) do
            put(point.d, point.v)
        end
        for _, day in ipairs(type(h.days) == "table" and h.days or {}) do
            if type(day) == "table" and not day.auctionator then
                put(day.d, day.s, U.dayShared(day))
                put(day.d, day.cs, true)
                put(day.d, day.ls)
            end
        end
    end
    local log = type(h.sales) == "table" and h.sales.log
    local logged = {}
    for _, entry in ipairs(type(log) == "table" and log or {}) do
        if type(entry) == "string" then
            local at, qty = entry:match("^(%d+):[%d%.]+:(%d+):[lp]$")
            at, qty = tonumber(at), tonumber(qty)
            if U.finite(at) and at <= now and U.finite(qty) and qty > 0 then
                local slot = math.floor(at / unit)
                logged[slot] = (logged[slot] or 0) + qty
            end
        end
    end
    for slot, qty in pairs(logged) do
        put(slot, qty)
    end
    for slot = first, top do
        out[#out + 1] = slots[slot]
    end
    return out, unit, first, top
end

-- The day records' `field` prices of the last `span` days before `now` (today included), oldest
-- first: { { d, v }, ... }.
function M.dayPrices(days, now, span, field)
    local today = math.floor((now or 0) / 86400)
    local out = {}
    for _, d in ipairs(type(days) == "table" and days or {}) do
        local v = type(d) == "table" and U.dayField(d, field)
        if U.finite(v) and v > 0 and U.finite(d.d) and d.d <= today and d.d > today - span then
            out[#out + 1] = { d = d.d, v = v }
        end
    end
    table.sort(out, function(a, b)
        return a.d < b.d
    end)
    return out
end

-- { n, median, mean, low, high, first, last (day numbers) } of the points' prices; { n = 0 } without.
function M.priceStats(points)
    local values, sum = {}, 0
    for _, p in ipairs(points or {}) do
        values[#values + 1] = p.v
        sum = sum + p.v
    end
    local n = #values
    if n == 0 then
        return { n = 0 }
    end
    local median = wholeMedian(values)
    return {
        n = n,
        median = median,
        mean = math.floor(sum / n + 0.5),
        low = values[1],
        high = values[n],
        first = points[1].d,
        last = points[n].d,
    }
end

-- The price trend over the last `span` days: { span, n = days with a price, change = last / first
-- - 1, slope = least-squares change a day as a share of the mean }; nil and n with fewer than
-- M.TREND_MIN_DAYS days.
function M.trend(points, now, span)
    local today = math.floor((now or 0) / 86400)
    local pts = {}
    for _, p in ipairs(points or {}) do
        if p.d <= today and p.d > today - span then
            pts[#pts + 1] = p
        end
    end
    local n = #pts
    if n < M.TREND_MIN_DAYS then
        return nil, n
    end
    local sx, sy, sxx, sxy = 0, 0, 0, 0
    for _, p in ipairs(pts) do
        local x = p.d - today
        sx, sy, sxx, sxy = sx + x, sy + p.v, sxx + x * x, sxy + x * p.v
    end
    local denom = n * sxx - sx * sx
    local slope = denom > 0 and (n * sxy - sx * sy) / denom or 0
    local mean = sy / n
    return { span = span, n = n, change = pts[n].v / pts[1].v - 1, slope = mean > 0 and slope / mean or 0 }
end

-- How far apart the own and the community medians are, as a share of the lower; nil while either
-- has fewer than M.REF_SPLIT_DAYS days.
function M.sourceGap(own, community)
    if
        not own
        or not community
        or (own.n or 0) < M.REF_SPLIT_DAYS
        or (community.n or 0) < M.REF_SPLIT_DAYS
        or not U.finite(own.median)
        or not U.finite(community.median)
    then
        return nil
    end
    local low = math.min(own.median, community.median)
    if low <= 0 then
        return nil
    end
    return math.abs(own.median - community.median) / low
end

-- True (and the gap) when the item's own and community prices of the last M.REF_DAYS disagree by
-- more than M.REF_DISAGREE: the combined median is then no target to buy below.
function M.sourcesDisagree(h, now)
    local days = type(h) == "table" and h.days or nil
    if type(days) ~= "table" or #days < M.REF_SPLIT_DAYS then
        return false, nil
    end
    local today = math.floor((now or 0) / 86400)
    local own, community = {}, {}
    for _, d in ipairs(days) do
        local day = type(d) == "table" and d.d
        if type(day) == "number" and day <= today and day > today - M.REF_DAYS then
            local lm = U.dayLm(d)
            if U.finite(lm) and lm > 0 then
                own[#own + 1] = lm
            end
            local cm = U.dayCm(d)
            if U.finite(cm) and cm > 0 then
                community[#community + 1] = cm
            end
        end
    end
    if #own < M.REF_SPLIT_DAYS or #community < M.REF_SPLIT_DAYS then
        return false, nil
    end
    local gap = M.sourceGap({ n = #own, median = wholeMedian(own) }, {
        n = #community,
        median = wholeMedian(community),
    })
    return gap ~= nil and gap > M.REF_DISAGREE, gap
end

-- Whether the cheapest of the last own scan is well below the combined median (information only).
-- { flagged, reason, ratio, days, need }; reason when not flagged: "no_current" (no own scan with a
-- price), "old_scan" (older than M.REF_CURRENT_AGE), "few_days" (fewer than M.REF_MIN_DAYS days of
-- prices), "no_reliable" (M.quality `q` not reliable), "disagree" (own and community medians far
-- apart), "no_gap".
function M.undervalued(ref, q)
    local c, med = ref.current, ref.combined
    local u = { flagged = false, days = med.n, need = M.REF_MIN_DAYS }
    if not c then
        u.reason = "no_current"
    elseif c.age > M.REF_CURRENT_AGE then
        u.reason = "old_scan"
    elseif med.n < M.REF_MIN_DAYS then
        u.reason = "few_days"
    elseif not (q and q.reliable) then
        u.reason = "no_reliable"
    elseif ref.disagree then
        u.reason = "disagree"
    else
        u.ratio = c.price / med.median
        if u.ratio <= M.REF_UNDER then
            u.flagged = true
        else
            u.reason = "no_gap"
        end
    end
    return u
end

-- The market reference of one item (its history `h` of the open house) at `now`:
-- { combined, own, community = M.priceStats + seen (time of the last scan of that source),
--   current = { price, at, age, units, vsMedian, vsMean } (the last own scan) or nil,
--   community.cheapest/units (its last shared scan), external = { available = false, reason },
--   trends = { { span, n, change, slope } or { span, n }, ... }, gap, disagree, under }.
function M.marketReference(h, now)
    h = type(h) == "table" and h or {}
    local days = h.days
    local all = M.dayPrices(days, now, M.REF_DAYS, "m")
    local ref = {
        combined = M.priceStats(all),
        own = M.priceStats(M.dayPrices(days, now, M.REF_DAYS, "lm")),
        community = M.priceStats(M.dayPrices(days, now, M.REF_DAYS, "cm")),
        external = { available = false, reason = "no_api" },
        trends = {},
    }
    local scan = type(h.scan) == "table" and h.scan or nil
    if scan and U.finite(scan.at) then
        ref.own.seen = scan.at
        if U.finite(scan.low) and scan.low > 0 then
            local c = { price = scan.low, at = scan.at, age = math.max(0, now - scan.at) }
            c.units = U.finite(h.units) and h.units or nil
            if U.finite(ref.combined.median) and ref.combined.median > 0 then
                c.vsMedian = c.price / ref.combined.median - 1
                c.vsMean = c.price / ref.combined.mean - 1
            end
            ref.current = c
        end
    end
    local shared = type(h.shared) == "table" and h.shared or nil
    if shared and U.finite(shared.at) then
        ref.community.seen = shared.at
        ref.community.cheapest = U.finite(shared.min) and shared.min or nil
        ref.community.units = U.finite(shared.n) and shared.n or nil
    end
    for _, span in ipairs(M.TREND_SPANS) do
        local t, n = M.trend(all, now, span)
        ref.trends[#ref.trends + 1] = t or { span = span, n = n }
    end
    ref.gap = M.sourceGap(ref.own, ref.community)
    ref.disagree = ref.gap ~= nil and ref.gap > M.REF_DISAGREE
    ref.under = M.undervalued(ref, M.quality(h, ref.combined.median, now))
    return ref
end

function M.listingLead(rows, ctx)
    if not rows[3] or ctx.noResale or (ctx.held or 0) > 0 or not U.finite(ctx.usual) or ctx.usual <= 0 then
        return
    end
    local h, kind = ctx.history, ctx.kind
    if
        M.watched(h)
        or h and h.flow and M.watched({ sales = h.flow })
        or M.sourcesDisagree(h, ctx.now)
        or (M.demandAt(h, ctx.usual).pairs or 0) > 0
    then
        return
    end
    local first = rows[1]
    if not first or not U.finite(first.unit) or first.unit <= 0 then
        return
    end
    local cost, qty, count = 0, 0, 0
    local cap = math.min(ctx.budget, ctx.itemBudget, ctx.usual * 4)
    for i, row in ipairs(rows) do
        if row.unit ~= first.unit then
            break
        end
        if not U.finite(row.qty) or row.qty <= 0 then
            return
        end
        count, qty, cost = i, qty + row.qty, cost + row.qty * row.unit
        if qty > math.min(5, ctx.most or 5) or cost > cap then
            return
        end
    end
    local nextLot = rows[count + 1]
    if not nextLot or not rows[count + 2] or not U.finite(nextLot.unit) or nextLot.unit > first.unit * 2 then
        return
    end
    local price = math.min(ctx.usual, nextLot.unit, ctx.excludedUnit or math.huge, ctx.limit or math.huge)
    local gap = M.gapPrice(ctx.allListings or rows)
    local exit = math.min(U.stepDown(math.min(price, gap or price)), (ctx.undercut or U.below)(nextLot.unit))
    if not exit or exit <= first.unit or exit < nextLot.unit * 0.8 then
        return
    end
    local support = false
    for i = count + 2, math.min(#rows, count + 12) do
        local row = rows[i]
        if not U.finite(row.unit) or row.unit > nextLot.unit * 1.25 then
            break
        end
        if row.owner and row.owner ~= "" and nextLot.owner and nextLot.owner ~= "" then
            support = row.owner ~= nextLot.owner
        else
            support = row.unit > nextLot.unit
        end
        if support then
            break
        end
    end
    if not support then
        return
    end
    local risk = M.depositRisk(kind, ctx.depositVendor or ctx.vendor, qty, ctx.deposit, ctx.duration)
    local profit = M.net(exit, qty) - cost - risk
    local t = M.thresholds(ctx.settings)
    if profit <= 0 or profit < t.minProfit or profit / cost < t.minROI then
        return
    end
    return {
        mode = "flip",
        review = "listings",
        duration = ctx.duration or 3,
        qty = qty,
        cost = cost,
        exit = exit,
        profit = profit,
        roi = profit / cost,
        risk = risk,
        maxUnit = first.unit,
        exitNext = nextLot.unit,
        lots = lotPrefix(rows, count, rows[count].qty),
    }
end

-- A rare ending: a green with one or two auctions of its ending, at no more than half of what the item's other
-- endings go for (`others`, the middle one of at least ENDING_PEERS). Counted in the site's data, 125 of 224 such
-- lone auctions sold (56%), and 41 to 50% of those at about the others' price: a row to review, never a deal.
M.ENDING_LOTS, M.ENDING_PEERS, M.ENDING_SHARE = 2, 3, 0.5
M.ENDING_CHANCE = 0.45 -- the middle of those 41 to 50%: it is posted at about the others' price
function M.endingLead(rows, ctx, others)
    local first, second = rows[1], rows[2]
    if
        not first
        or not U.finite(first.unit)
        or first.unit <= 0
        or first.qty ~= 1
        or first.unit > others * M.ENDING_SHARE
        or first.unit > math.min(ctx.budget, ctx.itemBudget)
        or ctx.noResale
        or (ctx.held or 0) > 0
    then
        return
    end
    local rival = math.min(second and second.unit or math.huge, ctx.excludedUnit or math.huge)
    local exit = U.stepDown(rival < math.huge and math.min(others, (ctx.undercut or U.below)(rival)) or others)
    if exit <= first.unit then
        return
    end
    local risk = M.depositRisk(ctx.kind, ctx.depositVendor or ctx.vendor, 1, ctx.deposit, ctx.duration)
    local profit = M.net(exit, 1) - first.unit - risk
    local t = M.thresholds(ctx.settings)
    if profit <= 0 or profit < t.minProfit or profit / first.unit < t.minROI then
        return
    end
    return {
        mode = "flip",
        review = "ending",
        siblingPrice = others,
        duration = ctx.duration or 3,
        qty = 1,
        cost = first.unit,
        exit = exit,
        profit = profit,
        roi = profit / first.unit,
        risk = risk,
        maxUnit = first.unit,
        exitNext = second and second.unit or nil,
    }
end

local function vendorPrefix(rows, vendor, limit, s, thresholds)
    local qty, cost = 0, 0
    local cap
    local roi = thresholds.vendorMinROI
    for _, row in ipairs(rows) do
        if row.unit > limit then
            break
        end
        local nextQty, nextCost = qty + row.qty, cost + row.qty * row.unit
        if not cap and roi > 0 and (nextQty * vendor - nextCost) / nextCost < roi then
            local low, high = 0, row.qty - 1
            while low < high do
                local take = math.ceil((low + high) / 2)
                local spend = cost + take * row.unit
                if ((qty + take) * vendor - spend) / spend >= roi then
                    low = take
                else
                    high = take - 1
                end
            end
            cap = qty + low
        end
        qty, cost = nextQty, nextCost
    end
    -- Setting leaveLots: the priciest units below the vendor price stay listed for others.
    local leave = M.leftForOthers(s, qty)
    if qty <= leave then
        return 0, qty == 0 and "unit" or "leave"
    end
    if qty * vendor - cost < thresholds.vendorMinDeal then
        return 0, "total"
    end
    if cap == 0 then
        return 0, "roi"
    end
    return math.min(qty - leave, cap or qty)
end

local exitList = {}

-- Evaluates one item's listings (sorted cheapest first: {unit, qty, ...}).
-- ctx: kind, vendor (vendor sell price or nil), budget (copper), history (saved table or nil),
-- market (typical asking price or nil), now, settings {vendorMinProfit, minProfit, minROI},
-- most (units of a unique item the player can still carry, or nil for any number).
-- Returns the best deal or nil and a short reason.
--
-- Vendor deal: every unit priced below the vendor price, sold to any vendor right away. No cut,
-- no waiting, no market risk.
--
-- Resale: buy every unit below the exit price; the exit is one legal step below the cheapest unit
-- left after buying (a resale above it would not sell before that cheaper lot), never above the
-- usual price of the last days while no sale was seen, and it needs demand near the exit price. At
-- most a day of those sales is bought (M.CHECKS has each of these rules and what it starts with).
function M.evaluate(rows, ctx, why)
    local s = ctx.settings or {}
    local kind = ctx.kind
    local budget = ctx.budget or 0
    local best, reason = nil, "no_gap"
    local most = ctx.most or math.huge
    if most < 1 then
        return nil, "carried"
    end

    local thresholds
    if U.finite(ctx.vendor) and ctx.vendor > 0 and rows[1] and rows[1].unit < ctx.vendor then
        -- A merchant pays at once. The offer is what the shelf holds
        -- below the vendor price; `qty` and `cost` are the part the bags can pay for now
        -- (ctx.vendorBudget, else the ordinary budget of ctx.budget), and `offer` is every unit: a
        -- lot too dear for the purse is still worth seeing, so the table shows the whole offer with
        -- the money it needs (F.Deals.fitWallet splits it against the wallet on every refresh).
        local money = ctx.vendorBudget or budget
        local qty, cost, used = 0, 0, {}
        -- Setting vendorMinProfit is per unit: only lots that each earn it are taken. Counted on
        -- the whole deal, 3 units at 7c passed a 15c minimum, and the page showed profits of 7c.
        local limit = M.maxBuy(ctx.vendor, "vendor", s)
        thresholds = M.thresholds(s, ctx.vendor)
        local allowed, rejected = vendorPrefix(rows, ctx.vendor, limit, s, thresholds)
        allowed = math.min(allowed, most)
        local offerQty, offerCost, offerLots = 0, 0, {}
        for _, r in ipairs(rows) do
            if r.unit > limit or offerQty >= allowed then
                break
            end
            local take = math.min(r.qty, allowed - offerQty)
            offerQty, offerCost = offerQty + take, offerCost + take * r.unit
            offerLots[#offerLots + 1] = { unit = r.unit, qty = take, auctionID = r.auctionID }
            -- What the money covers, cheapest lots first, for the part that can be bought now.
            -- A commodity takes part of a lot; an item row is a bucket of identical auctions and
            -- takes as many whole ones as the money buys.
            local fits = take
            if U.finite(money) then
                fits = math.max(0, math.min(take, math.floor((money - cost) / r.unit)))
            end
            if fits >= 1 then
                qty, cost = qty + fits, cost + fits * r.unit
                used[#used + 1] = { unit = r.unit, qty = fits, auctionID = r.auctionID }
            end
        end
        -- The offer as found: it is what the row shows, and the lots the affordable part is taken
        -- from (Fit to wallet re-splits it whenever the purse changes).
        local offer = {
            qty = offerQty,
            cost = offerCost,
            profit = offerQty * ctx.vendor - offerCost,
            roi = offerCost > 0 and (offerQty * ctx.vendor - offerCost) / offerCost or 0,
            lots = offerLots,
        }
        local profit = qty * ctx.vendor - cost
        if qty > 0 then
            best = {
                mode = "vendor",
                qty = qty,
                cost = cost,
                exit = ctx.vendor,
                profit = profit,
                roi = profit / cost,
                maxUnit = used[#used].unit,
                lots = used,
                offer = offer,
            }
        elseif offerQty > 0 then
            -- Nothing fits the purse, but the offer is real: it is listed with no money of its own
            -- (qty 0), so the player sees the deal and the money it needs. `short` marks it.
            best = {
                mode = "vendor",
                qty = 0,
                cost = 0,
                exit = ctx.vendor,
                profit = offer.profit,
                roi = offer.roi,
                maxUnit = offerCost > 0 and math.floor(offerCost / math.max(1, offerQty) + 0.5) or nil,
                lots = {},
                offer = offer,
                short = true,
            }
        else
            reason = "small"
            if why then
                why.vendor = rejected
            end
        end
        -- The whole offer must be worth the clicks: each lot is a purchase and a confirmation.
        if best and (offer.profit < thresholds.vendorMinDeal or offer.roi < thresholds.vendorMinROI) then
            best, reason = nil, "small"
            if why then
                why.vendor = offer.profit < thresholds.vendorMinDeal and "total" or "roi"
            end
        end
    end

    -- A deal is returned alone: `best and nil or reason` is always `reason`.
    if ctx.vendorOnly then
        if best then
            return best
        end
        return nil, reason
    end
    -- Watched and never seen sold: the asking prices are no price to resell at (in game, gear
    -- bought at 27 silver to resell at the 94 silver others asked, and nobody paid that).
    if ctx.noResale then
        if why then
            why.resale = "not_selling"
        end
        if best then
            return best
        end
        return nil, reason == "no_gap" and "not_selling" or reason
    end

    -- Resale: try every prefix of the cheapest listings. Each prefix has its own exit price and
    -- needs measured sales at that price; at most resaleDays of those sales are held (units already
    -- in stock count). The deposits are counted as a cost: they are lost if the lots do not sell.
    local vendorSmall = why and reason == "small"
    if vendorSmall then
        reason = "no_gap"
    end
    local market = ctx.market
    local held = ctx.held or 0
    local counted = check(s, "countHeld") and held or 0
    local flipBudget = math.min(budget, ctx.itemBudget or budget)
    -- With hideOverGold off, a resale too dear for the gold is listed (`over`) for the player to see what
    -- it would take, but only where nothing within the gold is worth buying.
    local gold = flipBudget
    if not check(s, "hideOverGold") then
        flipBudget = math.huge
    end
    local minSales, newUnits = check(s, "resaleMinSales"), checkMost(s, "resaleNewUnits")
    local days, seenOnly = checkMost(s, "resaleDays"), check(s, "resaleSeenOnly")
    local needsData, usualOnly = check(s, "resaleNeedsData"), check(s, "capUsual")
    local mostRows = check(s, "scanRows")
    -- On a peak (M.longTrend) the top of the long price's band is tried as an exit of its own: the
    -- surer price wins when it brings more.
    local trend, trendRatio, long = M.longTrend(ctx.history, ctx.now)
    local peakTop = peakBand(trend, long)
    local flip, flipCount, flipLastQty, queue, bestRank, bestSite, bestPeak
    local qty, cost = 0, 0
    local post = { kind = kind }
    if U.finite(ctx.usual) then
        post.usual, post.limit, post.undercut = ctx.usual, ctx.limit, ctx.undercut
    else
        post.usual, post.cap = market, market
    end
    local saleExit = paidExit(ctx.saleCap)
    local normal = normalPrice(U.finite(ctx.usual) and ctx.usual or market, saleExit, peakTop)
    local top, topWhy
    -- No sale seen: the next lot is only what somebody asks, so the price stays within the usual one
    -- of the last days, once three are known (a sword bought at 5g was to sell at 60g, the next lot's price).
    local usualTop
    for i, r in ipairs(rows) do
        local take = math.min(r.qty, most - qty)
        if cost + r.unit * take > flipBudget then
            take = math.floor((flipBudget - cost) / r.unit)
        end
        if take < 1 then
            if cost == 0 then
                reason, vendorSmall = "budget", false
            end
            break
        end
        local over = cost + take * r.unit > gold
        if over and flip and not flip.over then
            break
        end
        qty, cost = qty + take, cost + take * r.unit
        local nextUnit = take < r.qty and r.unit or (rows[i + 1] and rows[i + 1].unit)
        if ctx.excludedUnit then
            nextUnit = math.min(nextUnit or ctx.excludedUnit, ctx.excludedUnit)
        end
        -- The prices this prefix may sell at: one step under the next lot left (the highest; within
        -- the player's maximum share of the usual price), and below it what buyers really paid
        -- (M.saleCap). The median is Market reset's price, not Resale's. Each is judged by the sales seen at it (Est./day caps
        -- the units, Sale chance weighs the money): the one expected to bring the most wins, so Resale
        -- sells where it is bought, and buys only what sells there.
        if i == 1 or post.cheapest ~= nextUnit then
            post.cheapest = nextUnit
            top, topWhy = M.postPrice(post)
            if usualOnly and not saleExit and U.finite(top) and top > r.unit then
                usualTop = usualTop or (M.medianTarget(ctx.history, ctx.now)) or math.huge
                if usualTop < top then
                    top, topWhy = U.stepDown(usualTop), "median"
                end
            end
        end
        -- Pairs of price and reason in one list shared by every row of every item: a table per row
        -- was 65 bytes of garbage for each of a scan's 200,000 rows.
        local prices, priceCount = exitList, 0
        if U.finite(top) and top > r.unit then
            prices[1], prices[2], priceCount = top, topWhy, 2
            if saleExit and saleExit > r.unit and saleExit < top then
                prices[3], prices[4], priceCount = saleExit, "sales", 4
            end
            if peakTop and peakTop ~= saleExit and peakTop > r.unit and peakTop < top then
                prices[priceCount + 1], prices[priceCount + 2] = peakTop, "long"
                priceCount = priceCount + 2
            end
        end
        -- The usual price is another possible exit for the purchase the
        -- 24-hour fit covers. The same sales, stock and money checks follow.
        local offer = ctx.site
        local target = offer and offer.market
        if
            ctx.saleBook
            and M.MAX_LISTING_HOURS == 24
            and held == 0
            and offer
            and ctx.scope == "EU Normal-Alliance"
            and target
            and market
            and target <= market
            and target == U.stepDown(target)
            and r.unit < target * 0.9
            and (not nextUnit or nextUnit >= target * 0.9)
            and target ~= top
            and (not top or target >= top or target ~= saleExit and target ~= peakTop)
            and (not ctx.limit or target <= ctx.limit)
            and (not usualTop or target <= usualTop)
            and (not peakTop or target <= peakTop)
            and (not ctx.excludedUnit or ctx.excludedUnit >= target)
            and fits[offer.key:sub(1, 1)]
        then
            local item = ctx.saleBook(ctx)
            if item and item.cheap == qty and item.market == target and item.trust == 1 and item.history.sales then
                prices[priceCount + 1], prices[priceCount + 2] = target, "usual"
                priceCount = priceCount + 2
            end
        end
        -- Try the normal price between the confirmed sale and the
        -- next seller when the same purchase leaves room for both.
        if
            ctx.id
            and priceCount > 0
            and saleExit
            and normal
            and ctx.usual
            and ctx.usual > saleExit
            and ctx.usual < top
        then
            local middle = U.stepDown(ctx.usual)
            if
                middle > math.max(saleExit, r.unit)
                and middle ~= peakTop
                and prices[priceCount - 1] ~= middle
                and (not ctx.limit or middle <= ctx.limit)
                and (not ctx.excludedUnit or middle <= ctx.excludedUnit)
            then
                prices[priceCount + 1], prices[priceCount + 2] = middle, "usual"
                priceCount = priceCount + 2
            end
        end
        local stop = false
        for n = 1, priceCount, 2 do
            local exit, exitWhy = prices[n], prices[n + 1]
            local net = M.net(exit, qty)
            if net > cost then
                local d = M.demandAt(ctx.history, exit)
                -- The site's hourly data is the sales figure until the own scans have watched the item
                -- for longer, so the row has an Est./day and a Sale chance instead of waiting in review.
                d = siteDemandFor(ctx, exit, d.pairs) or d
                -- Own results: stock of this item that did not sell lowers the estimate.
                d.perDay = d.perDay * (ctx.trust or 1)
                local unmeasured = d.pairs < 1
                if unmeasured and needsData then
                    reason, stop, vendorSmall = "collecting", true, false
                    break
                end
                -- An item nobody measured has no rate to hold it to: only the units on trust count.
                local cap = unmeasured and math.huge or resaleMost(d.perDay, days)
                local slow = not unmeasured and d.perDay < minSales
                -- One pair of scans (15 minutes) is a thin sample: few units until a second.
                local thin = false
                if d.pairs < 2 and cap > newUnits then
                    cap, thin = newUnits, true
                end
                -- No more units than were ever seen bought at the price: a day rate made of one or
                -- two purchases is no promise of more (seen in game: a few sales read as 20 a day).
                local seen = not unmeasured and U.finite(d.sold) and math.floor(d.sold + 0.5) or nil
                if seenOnly and seen and seen < cap then
                    cap, thin = math.max(1, seen), true
                end
                local duration, risk, hours, profit, roi
                if not slow and qty + counted <= cap then
                    duration, risk, hours = M.dealTerm(ctx, exit, qty, d.perDay, d.pairs, d.site, nextUnit)
                    profit = net - cost - risk
                    roi = profit / cost
                    thresholds = thresholds or M.thresholds(s)
                end
                if not profit then
                    if reason ~= "small" then
                        -- "thin": it sells, but too few purchases were seen yet to buy this many.
                        reason = counted > 0 and not slow and "enough_stock"
                            or thin and not slow and "thin"
                            -- Under an hour of scans (a fresh start) proves nothing about the
                            -- price: the item is still being learned, not refused.
                            or not M.watched(ctx.history) and not M.watched({
                                sales = type(ctx.history) == "table" and ctx.history.flow,
                            }) and not (d.site and (d.hours or 0) >= M.WATCHED_HOURS) and "collecting"
                            or "not_selling"
                    end
                elseif profit > 0 and profit >= thresholds.minProfit and roi >= thresholds.minROI then
                    if not (ctx.saleBook and ctx.saleBook(ctx)) then
                        queue = queueAfterPurchase(ctx.history, ctx.now, rows, i, take, queue)
                    end
                    local peak = trend == "peak" and exit >= long * M.PEAK_HIGH
                    local chance, parts, approx = batchChance(ctx, exit, qty, queue, d.site and d, peak)
                    local saleChance = chance
                    if not saleChance then
                        local paid = U.finite(ctx.saleCap) and ctx.saleCap > 0 and ctx.saleCap or nil
                        saleChance = (not paid or exit <= paid) and 1 or 0
                        if peak then
                            saleChance = saleChance * M.PEAK_CHANCE
                        end
                    end
                    local worth = normal and M.net(normal, qty) or nil
                    local rank = M.listingValue(
                        net,
                        cost,
                        saleChance,
                        (ctx.vendor or 0) * qty,
                        worth,
                        risk,
                        hours,
                        ctx.cuts,
                        duration
                    )
                    if not flip or rank > bestRank then
                        bestRank, bestSite, bestPeak = rank, d.site and d, peak
                        flipCount, flipLastQty = i, take
                        flip = {
                            mode = "flip",
                            qty = qty,
                            cost = cost,
                            exit = exit,
                            profit = profit,
                            roi = roi,
                            maxUnit = r.unit,
                            perDay = d.perDay,
                            siteSales = d.site or nil,
                            -- What M.passes judges a listed resale by.
                            scanPairs = d.pairs,
                            seen = seen,
                            counted = counted > 0 and counted or nil,
                            neverSold = ctx.neverSold,
                            over = over or nil,
                            risk = risk,
                            duration = duration,
                            worth = worth,
                            -- Where the exit price came from (M.postPrice; the Resale panel and
                            -- the tooltip say why): the next lot left on sale, or what sells.
                            exitNext = nextUnit,
                            exitWhy = exitWhy,
                            -- The usual price against the long one, on a peak (the UI warns).
                            peak = trend == "peak" and trendRatio or nil,
                            long = trend == "peak" and long or nil,
                        }
                        M.setSaleChance(flip, chance, parts, approx, qty + held, ctx.book, peak)
                    end
                else
                    reason = "small"
                end
            end
        end
        if stop then
            break
        end
        if take < r.qty or i >= mostRows then
            break
        end
    end
    -- The two routes are judged on their own: a lot that passes both is a vendor deal and a resale.
    -- The one that pays more leads (the All list, the tooltip); the other rides along as `alt`, so
    -- the Resale and To vendor lists each still show it.
    if flip then
        flip.lots = lotPrefix(rows, flipCount, flipLastQty)
        local selling = M.dealHours(flip)
        if selling ~= M.MAX_LISTING_HOURS then
            -- Only the winning price needs a second forecast. Later
            -- candidates may have consumed more of the temporary queue.
            if not ctx.book then
                queue = queueAfterPurchase(ctx.history, ctx.now, rows, flipCount, flipLastQty)
            end
            local p, parts, approx = batchChance(ctx, flip.exit, flip.qty, queue, bestSite, bestPeak, selling)
            M.setSaleChance(flip, p, parts, approx, flip.qty + held, ctx.book, bestPeak)
        end
        if flip.saleChance then
            flip.ev = M.dealExpected(flip, flip.saleChance, ctx.vendor)
        end
    elseif why then
        why.resale = reason
    end
    if flip and best then
        if flip.profit > best.profit then
            flip.alt, best = best, flip
        else
            best.alt = flip
        end
    elseif flip then
        best = flip
    end
    if best then
        return best
    end
    return nil, vendorSmall and "small" or reason
end
