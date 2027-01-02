-- Analytics for speculation: own results (profit per day, return, hit rate, turnover) and the
-- market seen by the full scans (liquid items, gaps below the usual price, price moves).
local F = ForeverFlip
local U = F.Util
local A = {}
F.Analytics = A

local DAY = 86400

-- Positions bought for the player's own use: shopping-list items (crafting materials) and gear
-- bought to disenchant. Post next bought never offers them and only a sale takes a position out,
-- so once used they would stay "stock" for good.
local OWN_USE = { shop = true, disenchant = true }

local function char()
    return F.Engine.char()
end

-- nil means the player, true every character here, a full owner key one character.
-- Split at the final dash: a different realm may start with this realm's name. A second character of
-- one name has a GUID after "~", with dashes of its own.
local function onRealm(owner, realm)
    return type(owner) == "string" and owner:gsub("~.*$", ""):match("^(.*)%-[^%-]+$") == realm
end

function A.characters(scope)
    if not scope then
        local owner = F.Engine.owner()
        return { { owner = owner, name = F.Engine.characterName(owner), data = char() } }
    end
    local realm, out = F.Engine.realmName(), {}
    for owner, c in pairs(F.db.chars or {}) do
        if (scope == true or scope == owner) and onRealm(owner, realm) and type(c) == "table" then
            out[#out + 1] = { owner = owner, name = F.Engine.characterName(owner), data = c }
        end
    end
    table.sort(out, function(a, b)
        return a.owner < b.owner
    end)
    return out
end

-- Never run repairs or build missing caches on another character's saved tables.
function A.lots(c, scope)
    if not scope then
        return F.Data.lots(c)
    end
    if type(c.lots) == "table" and c.lotsJoined == 1 then
        return c.lots
    end
    return F.Data.lots({ journal = c.journal, lots = U.copy(c.lots), lotSeq = c.lotSeq })
end

-- Footers use the same stock valuation as the player's trade summary. They do
-- not need to rebuild and sort item charts on every scroll of the Journal.
function A.summary(days, scope)
    if not scope then
        return F.Trade.summary(days)
    end
    local total = { spent = 0, earned = 0, profit = 0, sales = 0, buys = 0, held = 0 }
    for _, who in ipairs(A.characters(scope)) do
        local row = F.Trade.summary(days, who.data)
        for field in pairs(total) do
            total[field] = total[field] + row[field]
        end
    end
    return total
end

-- Journal kinds of a post that came back: `amount` is the deposit (and cancel fee) lost.
local LOSS = { expired = true, cancel = true, ["return"] = true }

-- The start of the local calendar day holding `now` (the player's midnight, not UTC's) and the
-- start of the next one. date("*t") gives the local clock; the hours, minutes and seconds past
-- midnight are taken off. The next day starts at the midnight before the noon 36 hours later, so a
-- 23- or 25-hour day (summer time) still ends at the next local midnight.
local function midnight(now)
    local t = date("*t", now)
    return now - ((t.hour or 0) * 3600 + (t.min or 0) * 60 + (t.sec or 0))
end

function A.dayStart(now)
    now = math.floor(now or F.Engine.clock())
    local start = midnight(now)
    return start, midnight(start + 36 * 3600)
end

-- The last `days` local days, today included: the first one's midnight and the end of today. Counted back
-- from noon, which summer time never moves to another day.
function A.lastDays(days, now)
    local start, stop = A.dayStart(now)
    return days == 1 and start or midnight(start + 12 * 3600 - (days - 1) * DAY), stop
end

local addEntry = F.Data.addEntry

-- Own results over `days` days: totals, per-day profit, return, hit rate and the best and worst
-- items. Profit is booked when a sale is recorded (cost of the units sold is subtracted), and when
-- a deposit or fee is lost with none of the item in stock.
-- `days` 1 is Today: the local calendar day so far (from local midnight), worked out from the
-- journal with its hours. 7 and 30 days use the daily records (they outlive the 500-entry journal), which
-- are kept by local day too.
local function recordItem(byItem, e, sale, profit)
    local item = byItem[e.key]
    if not item then
        item = { key = e.key, name = e.name, profit = 0, sales = 0, earned = 0 }
        byItem[e.key] = item
    end
    item.name = item.name or e.name
    item.profit, item.sales = item.profit + profit, item.sales + (sale and (e.qty or 1) or 0)
    item.earned = item.earned + (sale and (e.amount or 0) or 0)
end

-- The profit of an entry that counts for its item: every sale, and a deposit or fee lost while none of the item
-- was held, which left its profit at once (Data.addCost). One lost on stock joined the stock's cost and counts
-- with the sale. The second answer: whether it is a sale.
local function itemProfit(e)
    local sale = e.kind == "sell" or e.kind == "vendor"
    if not e.key or not sale and not (LOSS[e.kind] and U.finite(e.profit)) then
        return nil, sale
    end
    return e.profit or 0, sale
end

local function auctionHour(e)
    return e.kind == "sell" and (e.hour or e.at and date and tonumber(date("%H", e.at))) or nil
end

-- What was sold, by item, by hour of the day (units sold at auction) and by day (units and sales).
local function newTally(days)
    local t = { items = {}, hours = {}, days = {} }
    for hour = 0, 23 do
        t.hours[hour] = 0
    end
    for _, d in ipairs(days) do
        t.days[d.day] = { units = 0, sales = 0 }
    end
    return t
end

local function tally(t, e, day)
    local hour, profit, sale = auctionHour(e), itemProfit(e)
    if hour and t.hours[hour] then
        t.hours[hour] = t.hours[hour] + (e.qty or 1)
    end
    local on = sale and t.days[day]
    if on then
        on.units, on.sales = on.units + (e.qty or 1), on.sales + 1
    end
    if profit then
        recordItem(t.items, e, sale, profit)
    end
end

-- The sales of the period that left the journal, added up once: a busy month has thousands, and the page is
-- drawn again often. A day's text is another string as soon as a sale joins it.
local pastTallies = setmetatable({}, { __mode = "k" })
local function pastTally(c, days)
    local texts, kept = type(c.pastSales) == "table" and c.pastSales or {}, pastTallies[c]
    local same = kept and #kept.texts == #days
    for i, d in ipairs(days) do
        same = same and kept.t.days[d.day] and kept.texts[i] == (texts[d.day] or false)
    end
    if not same then
        kept = { texts = {}, t = newTally(days) }
        for i, d in ipairs(days) do
            kept.texts[i] = texts[d.day] or false
            F.Data.eachPastSale(c, d.day, function(e)
                tally(kept.t, e, d.day)
            end)
        end
        pastTallies[c] = kept
    end
    return kept.t
end

local function addTally(t, more, stats)
    for hour, units in pairs(more.hours) do
        t.hours[hour] = t.hours[hour] + units
    end
    for day, on in pairs(more.days) do
        local d = t.days[day]
        d.units, d.sales = d.units + on.units, d.sales + on.sales
    end
    for key, item in pairs(more.items) do
        local s = stats and stats[key]
        local e = { key = key, name = s and s.name, qty = item.sales, amount = item.earned }
        recordItem(t.items, e, true, item.profit)
    end
end

-- Keep a directory of consecutive offsets inside the selected period. Journals
-- can shift at the 500-entry cap or change in the middle after an owner merge.
-- Compare their timestamps and read the actual entries in place. The weak
-- directory holds neither journal rows nor names, only one period per owner.
local journalBlocks = setmetatable({}, { __mode = "k" })
local function currentBlocks(journal, cache, start, stop)
    if not cache or cache.start ~= start or cache.stop ~= stop or cache.count ~= #journal then
        return false
    end
    local dates = cache.dates
    for i = 1, cache.count do
        if journal[i].at ~= dates[i] then
            return false
        end
    end
    return true
end

function A.journalBlocks(c, start, stop)
    local journal = c.journal
    if type(journal) ~= "table" then
        return
    end
    local cached = journalBlocks[journal]
    if currentBlocks(journal, cached, start, stop) then
        return cached
    end
    local blocks, dates, block = {}, {}, nil
    for i, entry in ipairs(journal) do
        local at = entry.at
        dates[i] = at
        if type(at) ~= "number" or not (at >= start and at < stop) then
            block = nil
        elseif block then
            block.last = i
        else
            block = { first = i, last = i }
            blocks[#blocks + 1] = block
        end
    end
    cached = { count = #journal, blocks = blocks, dates = dates, start = start, stop = stop }
    journalBlocks[journal] = cached
    return cached
end

local function rankItems(byItem)
    local items = {}
    for _, item in pairs(byItem) do
        items[#items + 1] = item
    end
    table.sort(items, function(a, b)
        if a.profit ~= b.profit then
            return a.profit > b.profit
        end
        return a.key < b.key
    end)
    -- Every item of the period, best first (Analytics, My results); its return is the profit
    -- against what the units sold had cost, nil without a sale.
    for _, item in ipairs(items) do
        local cost = item.earned - item.profit
        item.roi = item.sales > 0 and cost > 0 and item.profit / cost or nil
    end
    return items
end

-- `hourFilter` (0-23) or `dayFilter` (a Util.localDay) also lists the items of that hour's auctions or of
-- that day: selectedItems.
function A.results(days, now, scope, hourFilter, dayFilter)
    days = days or 7
    now = now or F.Engine.clock()
    local characters = A.characters(scope)
    local today = U.localDay(now)
    local rangeStart, rangeStop = A.lastDays(days, now)
    local r = {
        days = {},
        spent = 0,
        earned = 0,
        profit = 0,
        cost = 0,
        sales = 0,
        wins = 0,
        buys = 0,
        vendor = 0,
        auction = 0,
    }
    for i = 1, days do
        r.days[i] = { day = today - days + i, profit = 0, earned = 0, spent = 0, sales = 0, buys = 0 }
    end
    if days == 1 then
        r.since = rangeStart
        -- Today's chart is by the hour: 24 buckets from local midnight (a 25-hour day puts its
        -- last hour into the 24th).
        r.hours = {}
        for h = 1, 24 do
            r.hours[h] = {
                hour = h - 1,
                profit = 0,
                earned = 0,
                spent = 0,
                sales = 0,
                buys = 0,
                cost = 0,
                wins = 0,
                vendor = 0,
                auction = 0,
            }
        end
    end
    -- Totals from the daily records (they outlive the 500-entry journal); items and hours from the journal
    -- and the sales that left it (Data.eachPastSale).
    local sold, selected = newTally(r.days), (hourFilter or dayFilter) and {}
    r.saleHours = sold.hours
    local function select(e, day)
        local profit, sale = itemProfit(e)
        if profit and (dayFilter and day == dayFilter or hourFilter and auctionHour(e) == hourFilter) then
            recordItem(selected, e, sale, profit)
        end
    end
    for _, who in ipairs(characters) do
        local c = who.data
        local daily = days == 1 and {} or scope and F.Data.readDaily(c) or F.Data.daily(c)
        for _, d in ipairs(r.days) do
            local t = daily[d.day]
            if t then
                local spent, earned, profit = t.spent or 0, t.earned or 0, t.profit or 0
                r.spent, r.buys = r.spent + spent, r.buys + (t.buys or 0)
                r.earned, r.profit, r.sales = r.earned + earned, r.profit + profit, r.sales + (t.sales or 0)
                r.cost, r.wins = r.cost + (t.cost or 0), r.wins + (t.wins or 0)
                r.vendor, r.auction = r.vendor + (t.vendor or 0), r.auction + (t.auction or 0)
                d.profit, d.earned, d.spent = d.profit + profit, d.earned + earned, d.spent + spent
                d.sales, d.buys = d.sales + (t.sales or 0), d.buys + (t.buys or 0)
            end
        end
        local day, dayFrom, dayTo = today, 0, 0
        local function count(e)
            if r.hours then
                addEntry(r, e)
                local h = math.min(24, math.floor((e.at - rangeStart) / 3600) + 1)
                addEntry(r.hours[h], e)
            end
            tally(sold, e, day)
            if selected then
                select(e, day)
            end
        end
        if r.hours then
            -- Today is counted from the entries alone, those that left the journal since midnight included.
            for _, e in ipairs(F.Data.earlierToday(c, rangeStart, rangeStop)) do
                count(e)
            end
        else
            addTally(sold, pastTally(c, r.days), c.stats)
            for _, d in ipairs(selected and r.days or {}) do
                if not dayFilter or d.day == dayFilter then
                    F.Data.eachPastSale(c, d.day, function(e)
                        select(e, d.day)
                    end)
                end
            end
        end
        local index = A.journalBlocks(c, rangeStart, rangeStop)
        for _, block in ipairs(index and index.blocks or {}) do
            for i = block.first, block.last do
                local e = c.journal[i]
                if not r.hours and (e.at < dayFrom or e.at >= dayTo) then
                    day, dayFrom, dayTo = U.localDay(e.at), A.dayStart(e.at)
                end
                count(e)
            end
        end
    end
    if r.hours then
        r.days[1].profit, r.days[1].earned, r.days[1].spent = r.profit, r.earned, r.spent
        r.days[1].sales, r.days[1].buys = r.sales, r.buys
    end
    -- Units sold each day. Versions before pastSales let some sales go: each of those counts as one unit, and the
    -- day is marked, because more may have been sold.
    for _, d in ipairs(r.days) do
        local on = sold.days[d.day]
        local gone = math.max(0, d.sales - on.sales)
        d.units, d.partial = on.units + gone, gone > 0
    end
    r.roi = r.cost > 0 and r.profit / r.cost or nil
    r.hitRate = r.sales > 0 and r.wins / r.sales or nil
    r.perDay = r.profit / days
    local items = rankItems(sold.items)
    r.items = items
    if selected then
        r.selectedItems, r.selectedHour, r.selectedDay = rankItems(selected), hourFilter, dayFilter
    end
    r.best, r.worst = {}, {}
    for i = 1, math.min(3, #items) do
        if items[i].profit > 0 then
            r.best[#r.best + 1] = items[i]
        end
    end
    for i = #items, math.max(1, #items - 2), -1 do
        if items[i].profit < 0 then
            r.worst[#r.worst + 1] = items[i]
        end
    end
    -- Money in stock and how long sold items took to sell (from the item statistics).
    local held, stale, daysSum, sold = 0, 0, 0, 0
    for _, who in ipairs(characters) do
        local c = who.data
        for key, p in pairs(c.positions or {}) do
            if not OWN_USE[p.mode] then
                local _, cost = F.Data.stockLeft(p)
                held = held + cost
                local s = c.stats and c.stats[key]
                if p.since and now - p.since > 3 * DAY and not (s and s.lastSale and s.lastSale >= p.since) then
                    stale = stale + cost
                end
            end
        end
        for _, s in pairs(c.stats or {}) do
            daysSum, sold = daysSum + (s.days or 0), sold + (s.sold or 0)
        end
    end
    r.held, r.stale = held, stale
    r.avgDays = sold > 0 and daysSum / sold or nil
    -- Turnover: money returned by sales per day against the money in stock.
    r.turnover = held > 0 and (r.earned / days) / held or nil
    return r
end

-- The way a lot came and is dealt (F.STRATEGIES ids), as the Journal and the strategy results name
-- it: "craft" or "disenchant" (the products of a chain, or stock bought to disenchant), "bid"
-- (won with a bid), "median" (a market reset), "vendor" (bought for a merchant) or "flip" (bought
-- for resale; also purchases made elsewhere).
function A.lotKind(lot)
    if lot.chain then
        local first = lot.events and lot.events[1]
        return first and first.source == "disenchant" and "disenchant" or "craft"
    end
    if lot.bid then
        return "bid"
    end
    if lot.strategy == "median" or lot.strategy == "transfer" or lot.strategy == "level" then
        return lot.strategy
    end
    if lot.mode == "disenchant" then
        return "disenchant"
    end
    return lot.mode == "vendor" and "vendor" or "flip"
end

-- What each way of trading really earned with the lots bought in the last `days` days (1: today
-- from local midnight): money spent, units sold of those bought, money back after the cut, deposits
-- lost, the profit of the units that are gone (what they brought, less what they cost and the
-- deposits), the money still in unsold units, and how long a lot took to sell out. The pages'
-- Profit and Sale chance are forecasts; this is what the purchases of each strategy turned into.
-- Shopping-list purchases (own use) are left out, and so are the units made into other items: their cost
-- counts with what was made of them. A list in F.STRATEGIES order, strategies with a
-- purchase only: { id, label, lots, qty, sold, spent, received, lost, profit, held, roi, days,
-- perDay (return a day on the money of the units gone) }.
function A.strategies(days, now, scope)
    days = days or 7
    now = now or F.Engine.clock()
    local since, stop = A.lastDays(days, now) -- the same days as the overview
    local by = {}
    for _, who in ipairs(A.characters(scope)) do
        -- Units the player said are gone leave the oldest lots first, as a sale would.
        local gone = {}
        for key, p in pairs(who.data.positions or {}) do
            gone[key] = (p.qty or 0) - F.Data.stockLeft(p)
        end
        for _, lot in ipairs(A.lots(who.data, scope)) do
            local removed = math.min(math.max(0, lot.left or 0), gone[lot.key] or 0)
            if removed > 0 then
                gone[lot.key] = gone[lot.key] - removed
            end
            local at = lot.at or 0
            local qty = (lot.qty or 0) - (lot.converted or 0)
            if at >= since and at < stop and lot.mode ~= "shop" and qty > 0 then
                local id = A.lotKind(lot)
                local s = by[id]
                if not s then
                    s = { id = id, lots = 0, qty = 0, sold = 0, spent = 0, received = 0, lost = 0, used = 0, held = 0 }
                    s.closedDays, s.closed = 0, 0
                    by[id] = s
                end
                local left = math.max(0, lot.left or 0)
                -- Round the removed share once per lot as in Data.takePosition. Keep the
                -- remaining copper with the stock before combining different owners.
                local cost = (lot.cost or 0) - (lot.convertedCost or 0)
                local used = math.floor(cost * (qty - left) / qty + 0.5)
                s.lots, s.qty, s.sold = s.lots + 1, s.qty + qty, s.sold + (lot.sold or 0)
                s.spent = s.spent + cost
                s.received = s.received + (lot.received or 0)
                s.lost = s.lost + (lot.lost or 0)
                s.used = s.used + used
                s.held = s.held + (left > 0 and math.floor((cost - used) * (left - removed) / left + 0.5) or 0)
                if left <= 0 and lot.soldAt and lot.at then
                    s.closedDays, s.closed = s.closedDays + math.max(0, lot.soldAt - lot.at) / DAY, s.closed + 1
                end
            end
        end
    end
    local out = {}
    for _, st in ipairs(F.STRATEGIES) do
        local s = by[st.id]
        if s then
            s.label = st.label
            s.profit = s.received - s.used - s.lost
            s.roi = s.used > 0 and s.profit / s.used or nil
            s.days = s.closed > 0 and s.closedDays / s.closed or nil
            -- The return on the money a day it was tied up (at least a day: a lot sold in an hour
            -- does not earn its return 24 times over).
            s.perDay = s.roi and s.days and s.roi / math.max(1, s.days) or nil
            s.closedDays, s.closed = nil, nil
            out[#out + 1] = s
        end
    end
    return out
end

-- The market of the current auction house from the saved scan history.
--   liquid:   most units gone per day near the usual price
--   gaps:     today's cheapest far below the usual price, weighted by how much sells
--   falling:  usual price dropped most against the 5-day average (possible buys)
--   rising:   usual price rose most (possible sells of own stock)
-- Only the page after a full scan (A.opened), a quick scan or an explicit refresh starts a job. The previous
-- report stays on screen until the next calculation finishes, even when shared prices arrive.
local cache, building, pending, fullPending
-- The houses whose last full scan a report has yet to take in, each with the prices quick scans confirmed since.
-- Worked out after every scan, the market lists and Between houses took a quarter of its time, and most
-- scans end with neither page open.
local waiting = { market = {}, houses = {} }

-- `lastAt`: the time of the last complete full scan, which every item it listed carries as
-- h.scan.at (Market.recordFlow); nil when there is none to tell.
local function rowOf(key, h, b)
    local market = type(h) == "table" and type(h.scan) == "table" and h.scan.market
    if U.finite(market) and market > 0 and not U.otherLanguage(key) then
        if not b.partial then
            b.items = b.items + 1
        end
        -- Count retained history, but only held stock can rank without a current listing.
        local checked = b.changed and b.changed[key]
        local listed = not b.lastAt or h.scan.at == b.lastAt
        if type(checked) == "table" and checked.at >= (h.scan.at or 0) then
            listed = checked.low ~= nil
        else
            checked = nil
        end
        if not listed and b.positions[key] == nil then
            return
        end
        local now = b.now
        -- Before the sale rate, which then adds up these rows instead of reading their text once more.
        local days = type(h.days) == "table" and h.days or {}
        local s = F.Market.saleability(h, market, now)
        local today = days[#days]
        -- The last daily record is an earlier day's while no scan has listed the item today.
        local cheap = today and today.d == math.floor(now / DAY) and today.min or nil
        if checked then
            cheap = checked.low
        end
        local sum, n = 0, 0
        for i = math.max(1, #days - 5), #days - 1 do
            if U.finite(days[i].m) then
                sum, n = sum + days[i].m, n + 1
            end
        end
        local avg = n > 0 and sum / n or nil
        local perDay = s.known and s.perDay or nil
        -- The timing model is built anew for each item: only the two lists that show it read it,
        -- Cheap now (half a sale a day or more) and Sell now (stock held).
        local timing
        if (perDay or 0) >= 0.5 or b.positions[key] ~= nil then
            timing = F.Market.timing(h, now)
        end
        -- Reuse one row while scanning. Only a candidate that enters a heap needs its own table.
        local r = b.current or {}
        b.current = r
        r.row = nil
        r.timing = timing and timing.ready and timing or nil
        r.key, r.market, r.cheap = key, market, cheap
        r.perDay, r.units = perDay, h.units
        r.change, r.listed = avg and avg > 0 and (market - avg) / avg or nil, listed
        r.gap, r.score = nil, nil
        if cheap and cheap < market * U.TUNING.gapShare then
            r.gap = market * U.TUNING.gapShare - cheap
            r.score = r.gap * math.min(r.perDay or 0, 10)
        end
        return r
    end
end

-- Sorting the whole history six ways would make the last frame the most expensive.
local VIEWS = { "liquid", "gaps", "falling", "rising", "cheapNow", "sellNow" }
local function better(a, b)
    return a.value > b.value or a.value == b.value and a.row.key < b.row.key
end

local function materialize(state)
    if state.retained then
        return state
    end
    local row = state.row
    if not row then
        row = {
            retained = true,
            timing = state.timing,
            key = state.key,
            market = state.market,
            cheap = state.cheap,
            perDay = state.perDay,
            units = state.units,
            change = state.change,
            listed = state.listed,
            gap = state.gap,
            score = state.score,
        }
        state.row = row
    end
    return row
end

local function ranked(heap, state, value)
    if not value then
        return
    end
    if #heap < 50 then
        local entry = { row = materialize(state), value = value }
        local i = #heap + 1
        heap[i] = entry
        while i > 1 do
            local parent = math.floor(i / 2)
            if not better(heap[parent], entry) then
                break
            end
            heap[i], heap[parent] = heap[parent], entry
            i = parent
        end
    else
        -- Reuse the displaced entry. Most rows never enter a full heap.
        local worst = heap[1]
        if not heap.reserve then
            heap.overflow = true
        end
        if not (value > worst.value or value == worst.value and (state.key or state.row.key) < worst.row.key) then
            if heap.reserve then
                ranked(heap.reserve, state, value)
            end
            return
        end
        if heap.reserve then
            ranked(heap.reserve, worst, worst.value)
        end
        worst.row, worst.value = materialize(state), value
        local i = 1
        while i * 2 <= #heap do
            local child = i * 2
            if child < #heap and better(heap[child], heap[child + 1]) then
                child = child + 1
            end
            if not better(heap[i], heap[child]) then
                break
            end
            heap[i], heap[child] = heap[child], heap[i]
            i = child
        end
    end
end

local function collect(b, r)
    -- An item the last full scan did not list (bought out, no longer sold) keeps its last figures
    -- in the history for 14 days (F.Scan.stale): it is nothing to buy now and no current price
    -- move. Selling own stock needs no other seller.
    if r.listed then
        ranked(b.top.liquid, r, r.perDay and r.perDay > 0 and r.perDay)
        ranked(b.top.gaps, r, r.score and r.score > 0 and r.score)
        ranked(b.top.falling, r, r.change and r.change < -U.TUNING.trendMove and -r.change)
        ranked(b.top.rising, r, r.change and r.change > U.TUNING.trendMove and r.change)
        ranked(b.top.cheapNow, r, r.timing and r.timing.now <= 0.93 and (r.perDay or 0) >= 0.5 and -r.timing.now)
    end
    ranked(b.top.sellNow, r, r.timing and r.timing.now >= 1.07 and b.positions[r.key] ~= nil and r.timing.now)
end

-- Keep a second group of at most fifty candidates for each list. If an exact
-- check rules out a winner, the next item can take its place without scanning
-- every history again. Only the visible fifty need sorting.
local function summarize(b)
    local result = { scope = b.scope, items = b.items, seen = b.seen, reserve = {} }
    for _, view in ipairs(VIEWS) do
        local heap, rows = b.top[view], {}
        table.sort(heap, better)
        for i, entry in ipairs(heap) do
            rows[i] = entry.row
        end
        result[view], result.reserve[view] = rows, heap.reserve
        if #rows < 50 and heap.reserve.overflow then
            -- A quick scan used all the replacements. Flag the incomplete report
            -- instead of starting another pass over the house on its own.
            pending, fullPending = b.scope, b.scope
        end
    end
    return result
end

local function seed(b, base)
    local seen = {}
    local function retain(row)
        if not b.changed[row.key] and not seen[row.key] then
            seen[row.key] = true
            collect(b, row)
        end
    end
    for _, view in ipairs(VIEWS) do
        b.top[view].reserve.overflow = base.reserve[view].overflow
        for _, row in ipairs(base[view]) do
            retain(row)
        end
        for _, entry in ipairs(base.reserve[view]) do
            retain(entry.row)
        end
    end
end

-- Keep only a cursor, never a second list of all the keys in a busy house.
local function buildSome(b, done)
    local source = b.changed or b.history
    local key = next(source, b.cursor)
    while key do
        local row = rowOf(key, b.history[key], b)
        if row then
            collect(b, row)
        end
        if done and done() then
            b.cursor = key
            return false
        end
        key = next(source, key)
    end
    return true
end

local function begin(reason, at, changed)
    local scope = F.Engine.scope()
    local market = F.Data.market(F.db, scope)
    local history = market.history
    local last = F.Scan.last
    local top = {}
    for _, view in ipairs(VIEWS) do
        top[view] = { reserve = {} }
    end
    local b = {
        scope = scope,
        items = changed and cache.items or 0,
        top = top,
        now = at or F.Engine.clock(),
        positions = char().positions,
        partial = changed ~= nil,
        changed = changed,
        history = history,
        revision = F.Share.historyRevision[history],
        seen = F.Share.changeCount(history),
        reason = reason,
        -- A partial scan left items out that are still listed.
        lastAt = last and last.scope == scope and not last.partial and last.at or nil,
    }
    if changed then
        seed(b, cache)
    end
    building = b
    return true
end

function A.build(done)
    local b = building
    if not b then
        return true
    end
    if b.scope ~= F.Engine.scope() then
        building = nil
        return true
    end
    if
        not b.changed
        and (
            b.revision ~= F.Share.historyRevision[b.history]
            or b.cursor and not rawget(b.history, b.cursor)
            or not F.db.markets[b.scope]
            or b.history ~= F.db.markets[b.scope].history
        )
    then
        -- A changed table can move the next key. Never publish a mixture of two scans.
        building, pending = nil, b.scope
        F.Engine.changed()
        return true
    end
    if not F.Data.borrowDays(buildSome, b, done) then
        return false
    end
    building = nil
    cache = summarize(b)
    cache.calculatedAt, cache.reason = b.now, b.reason
    if b.more then
        A.onQuickConfirmed(b.scope, b.more, true)
    end
    F.Engine.changed()
    return true
end

function A.stepDue()
    return building ~= nil and not F.Scan.busy() and not F.Raw.importing()
end

-- Whether a page has no market lists to show until this job ends (A.opened).
function A.awaited()
    return building ~= nil and building.waited == true and A.stepDue()
end

A.WAITED_MS = 12 -- of a frame for such a page, as Advisor.HOUSES_WAITED_MS
function A.step()
    if A.stepDue() then
        local busy = F.Sniper.quick or #F.Sniper.backlog > 0
        local ms = building.waited and A.WAITED_MS or busy and 1 or 2
        A.build(F.Share.budget(ms, busy and 40 or 80, 4))
    end
end

local function marketReport()
    local scope = F.Engine.scope()
    local old = cache and cache.scope == scope and cache or nil
    return old, building ~= nil and building.scope == scope
end

A.market = marketReport

function A.refresh(reason, at)
    reason = reason or "manual"
    pending, fullPending = nil, nil
    local scope = F.Engine.scope()
    waiting.market[scope] = nil
    if F.Advisor.requestHouses(reason) then
        waiting.houses[scope] = nil
    end
    return begin(reason, at)
end

function A.onFullScan(scope)
    local here = F.Engine.scope()
    if scope and scope ~= here then
        return false
    end
    building = nil -- of the prices before this scan
    waiting.market[here], waiting.houses[here] = {}, {}
    F.Engine.changed()
    return true
end

-- Whether a full scan of this house is newer than the report: "market" or "houses".
function A.due(report)
    return waiting[report][F.Engine.scope()] ~= nil
end

-- The page has no lists to read meanwhile, so the work gets more of each frame.
local function hurry(scope)
    if building and building.scope == scope and not marketReport() then
        building.waited = true
    end
end

-- A page that shows the report calls this on every redraw. It starts the work a full scan left.
function A.opened(report)
    local scope = F.Engine.scope()
    if report == "market" then
        hurry(scope)
    end
    local checks = waiting[report][scope]
    if not checks or F.Scan.busy() or F.Raw.importing() then
        return false
    end
    waiting[report][scope] = nil
    checks = next(checks) and checks
    if report == "houses" then
        F.Advisor.requestHouses("full scan")
        if checks then
            F.Advisor.requestHouses("quick scan", checks)
        end
        return true
    end
    pending, fullPending = nil, nil
    begin("full scan")
    building.more = checks
    hurry(scope)
    return true
end

-- Prices confirmed while the report waits for its page join it there.
local function keepFor(report, scope, keys)
    local checks = waiting[report][scope]
    if not checks then
        return false
    end
    for key, check in pairs(keys) do
        checks[key] = check
    end
    return true
end

function A.onQuickConfirmed(scope, keys, replay)
    if scope ~= F.Engine.scope() or type(keys) ~= "table" or not next(keys) then
        return false
    end
    if not replay and not keepFor("houses", scope, keys) then
        F.Advisor.requestHouses("quick scan", keys)
    end
    if keepFor("market", scope, keys) then
        return true
    end
    if building and building.scope == scope then
        building.more = building.more or {}
        for key, check in pairs(keys) do
            building.more[key] = check
        end
        return true
    end
    if not cache or cache.scope ~= scope then
        pending = scope
        return false
    end
    local changed = {}
    local history = F.Data.market(F.db, scope).history
    if not F.Share.changesSince(history, cache.seen, changed) then
        pending, fullPending = scope, scope
    elseif next(changed) and fullPending ~= scope then
        pending = nil
    end
    for key, check in pairs(keys) do
        changed[key] = check
    end
    return begin("quick scan", nil, changed)
end

function A.onShared(scope, site)
    if scope == F.Engine.scope() then
        pending = scope
        -- A site snapshot can change existing records without naming them in the change log.
        if site then
            fullPending = scope
        end
    end
end

function A.status()
    local old, working = marketReport()
    return {
        calculated = old ~= nil,
        working = working,
        pending = pending == F.Engine.scope() or A.due("market"),
        at = old and old.calculatedAt,
        reason = old and old.reason,
        items = old and old.items,
    }
end

-- Lifetime rows. Weight time by units and sale rate by posts, never by character.
function A.itemStats(scope)
    if not scope then
        return F.Trade.itemStats()
    end
    local byItem, rows = {}, {}
    for _, who in ipairs(A.characters(scope)) do
        local c = who.data
        for _, s in ipairs(F.Trade.itemStats(c)) do
            local row = byItem[s.key]
            if not row then
                row = {
                    key = s.key,
                    name = s.name,
                    bought = 0,
                    stock = 0,
                    sold = 0,
                    profit = 0,
                    time = 0,
                    posts = 0,
                    wins = 0,
                }
                byItem[s.key] = row
                rows[#rows + 1] = row
            end
            row.bought, row.stock = row.bought + s.bought, row.stock + s.stock
            row.sold, row.profit = row.sold + s.sold, row.profit + s.profit
            row.stale = row.stale or s.stale
            row.time = row.time + (s.avgDays or 0) * s.sold
            local rate = c.rates and c.rates[string.lower(s.name)]
            if rate then
                row.posts = row.posts + (rate.sold or 0) + (rate.failed or 0)
                row.wins = row.wins + (rate.sold or 0)
            end
        end
    end
    for _, row in ipairs(rows) do
        row.days = row.sold > 0 and row.bought > 0 and row.time > 0 and row.time / row.sold or nil
        row.rate = row.posts >= 3 and row.wins / row.posts or nil
    end
    table.sort(rows, function(a, b)
        if a.stale ~= b.stale then
            return a.stale
        end
        if a.profit ~= b.profit then
            return a.profit > b.profit
        end
        return a.key < b.key
    end)
    return rows
end

-- How many rows itemStats has, without building and sorting them: the menu asks on every redraw.
function A.itemCount(scope)
    local seen, n = {}, 0
    for _, who in ipairs(A.characters(scope)) do
        for _, list in ipairs({ who.data.stats or {}, who.data.positions or {} }) do
            for key in pairs(list) do
                if not seen[key] and not F.Trade.statCleared(who.data, key) then
                    seen[key], n = true, n + 1
                end
            end
        end
    end
    return n
end

local function quote(value)
    return '"' .. tostring(value or ""):gsub('"', '""') .. '"'
end

function A.house(e)
    return e.scope and e.scope:match("%-([^%-]+)$") or "Unknown"
end

-- A sale invoice may have no known house. Do not assign it to the house open now.
function A.csv(scope, house)
    local lines = {
        "date,kind,item,quantity,amount_copper,profit_copper,character,house,first_local,last_local,coverage,timezone",
    }
    local events = {}
    for _, who in ipairs(A.characters(scope)) do
        local journal = who.data.journal or {}
        who.coverage = #journal >= 500 and "last_500" or "retained"
        for i, e in ipairs(journal) do
            if not house or A.house(e) == house then
                local at = e.at or 0
                who.first = math.min(who.first or at, at)
                who.last = math.max(who.last or at, at)
                events[#events + 1] = { e = e, at = at, who = who, i = i }
            end
        end
    end
    table.sort(events, function(a, b)
        if a.at ~= b.at then
            return a.at < b.at
        end
        if a.who.owner ~= b.who.owner then
            return a.who.owner < b.who.owner
        end
        return a.i < b.i
    end)
    for _, event in ipairs(events) do
        local e, who = event.e, event.who
        lines[#lines + 1] = string.format(
            "%s,%s,%s,%d,%d,%s,%s,%s,%s,%s,%s,local",
            date("%Y-%m-%d %H:%M", e.at or 0),
            tostring(e.kind),
            quote(e.name or e.key),
            e.qty or 0,
            math.floor(e.amount or 0),
            e.profit and tostring(math.floor(e.profit)) or "",
            quote(who.owner),
            quote(A.house(e)),
            date("%Y-%m-%d %H:%M", who.first),
            date("%Y-%m-%d %H:%M", who.last),
            who.coverage
        )
    end
    return table.concat(lines, "\n")
end

-- What the units bought to be sold cost, those on sale included.
local function stockCost(c)
    local total = 0
    for _, p in pairs(c.positions or {}) do
        if not OWN_USE[p.mode] then
            local _, cost = F.Data.stockLeft(p)
            total = total + cost
        end
    end
    return total
end

-- Gold and stock at cost of each character, one value per day (kept 60 days).
function A.recordGold(now)
    if not F.db then
        return
    end
    now = now or F.Engine.clock()
    F.db.gold = type(F.db.gold) == "table" and F.db.gold or {}
    local owner = F.Engine.owner()
    local days = type(F.db.gold[owner]) == "table" and F.db.gold[owner] or {}
    F.db.gold[owner] = days
    local day = U.localDay(now)
    days[day] = F.Engine.wallet()
    local c = char()
    c.stockDays = c.stockDays or {}
    c.stockDays[day] = stockCost(c)
    for _, kept in ipairs({ days, c.stockDays }) do
        for d in pairs(kept) do
            -- A later day is a UTC day of an earlier version, or of the time zone the player came from.
            if d < day - 60 or d > day then
                kept[d] = nil
            end
        end
    end
end

-- The value of day `d`, or of the last day before it that has one.
local function onDay(kept, d)
    local value, at
    for day, v in pairs(kept) do
        if day <= d and (not at or day > at) then
            value, at = v, day
        end
    end
    return value
end

-- The last `count` days of all the realm's characters, oldest first: { day, gold, stock }. Without a
-- visit a day keeps the amounts of the day before. A character first seen on a later day counts with
-- its first amount from the start, so it does not look like a gain. `gold` is nil before the first day
-- known, `stock` while no character's stock was written down.
function A.goldDays(count, now)
    now = now or F.Engine.clock()
    local realm, today = F.Engine.realmName(), U.localDay(now)
    local out, from, start = {}, math.huge, today - count + 1
    for i = 1, count do
        out[i] = { day = start + i - 1 }
    end
    local owners = {}
    for owner, days in pairs(F.db.gold or {}) do
        if onRealm(owner, realm) and next(days) then
            local first, last = math.huge, 0
            for d in pairs(days) do
                first, last = math.min(first, d), math.max(last, d)
            end
            from = math.min(from, first)
            owners[#owners + 1] = { days = days, first = first, last = last, data = F.db.chars[owner] or {} }
        end
    end
    for _, o in ipairs(owners) do
        local kept = o.data.stockDays or {}
        local gold, stock = onDay(o.days, math.max(start, o.first)), onDay(kept, start)
        for _, e in ipairs(out) do
            gold = o.days[e.day] or gold
            -- Since its last visit nothing of a character's stock changed.
            stock = kept[e.day] or stock or e.day >= o.last and stockCost(o.data)
            if e.day >= from then
                e.gold = (e.gold or 0) + gold
                if stock then
                    e.stock = (e.stock or 0) + stock
                end
            end
        end
    end
    return out
end

-- Characters of this realm: gold now and `back` days ago, stock at cost.
function A.realm(back, now)
    now = now or F.Engine.clock()
    local realm = F.Engine.realmName()
    local today = U.localDay(now)
    local out = { gold = 0, before = 0, stock = 0, chars = 0 }
    for owner, days in pairs(F.db.gold or {}) do
        if onRealm(owner, realm) and type(days) == "table" then
            local latest, latestDay, past, pastDay, first, firstDay
            for d, v in pairs(days) do
                if not firstDay or d < firstDay then
                    first, firstDay = v, d
                end
                if not latestDay or d > latestDay then
                    latest, latestDay = v, d
                end
                if d <= today - back and (not pastDay or d > pastDay) then
                    past, pastDay = v, d
                end
            end
            out.chars = out.chars + 1
            out.gold = out.gold + (latest or 0)
            -- First seen since then: its first amount, as the chart counts it (A.goldDays).
            out.before = out.before + (past or first or 0)
        end
    end
    for owner, c in pairs(F.db.chars or {}) do
        if onRealm(owner, realm) and type(c) == "table" then
            if not (F.db.gold and F.db.gold[owner]) then
                out.chars = out.chars + 1
            end
            out.stock = out.stock + stockCost(c)
        end
    end
    return out
end

-- Score only posts with a recorded forecast and listing period.
-- Did sales of the item, booked by invoice,
-- reach the posted units within it? Sales of the item count for each post they follow, so posts of
-- one item close together share them. Returns M.calibration's result plus `predicted` and
-- `observed` (means over the records), or nil with fewer than A.CALIBRATION_MIN records.
A.CALIBRATION_MIN = 10
function A.calibration(now, scope)
    now = now or F.Engine.clock()
    local records = {}
    for _, who in ipairs(A.characters(scope)) do
        local journal = who.data.journal or {}
        for i, e in ipairs(journal) do
            local horizon = U.finite(e.saleHours) and e.saleHours > 0 and e.saleHours * 3600
            if
                horizon
                and e.kind == "post"
                and U.finite(e.saleChance)
                and e.saleChance >= 0
                and e.saleChance <= 1
                and U.finite(e.qty)
                and e.qty > 0
                and (e.hours == nil or U.finite(e.hours) and e.hours >= e.saleHours)
                and U.finite(e.at)
                and now - e.at >= horizon
            then
                local sold = 0
                for j = i + 1, #journal do
                    local s = journal[j]
                    if U.finite(s.at) and s.at > e.at + horizon then
                        break
                    end
                    if s.kind == "sell" and s.key == e.key then
                        sold = sold + (s.qty or 0)
                    end
                end
                records[#records + 1] = { p = e.saleChance, ok = sold >= e.qty }
            end
        end
    end
    if #records < A.CALIBRATION_MIN then
        return nil, #records
    end
    local out = F.Market.calibration(records)
    local predicted, observed = 0, 0
    for _, r in ipairs(records) do
        predicted, observed = predicted + r.p, observed + (r.ok and 1 or 0)
    end
    out.predicted, out.observed = predicted / #records, observed / #records
    return out, #records
end

function A.invalidate()
    if cache then
        pending = F.Engine.scope()
    end
end
