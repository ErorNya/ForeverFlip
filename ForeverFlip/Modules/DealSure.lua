-- Sure and Est./day of an item at a price, the figures every page shows: from the player's own sales, the
-- site's rates and, where neither has enough, the items like it. Adds to F.Deals and loads after Deals.lua.
local F = ForeverFlip
local U = F.Util
local D = F.Deals
local BOUGHT_OUT = D.BOUGHT_OUT
local importedRate, siteStands -- defined with the site rates below

local function clock()
    return F.Engine.clock()
end

-- How sure a deal is to pay back at its Sells at price (0 to 1, Market.confidence), and the parts
-- of it: a vendor deal is sure (a merchant pays at once); a resale is reckoned from its sales.
-- Seconds a Sure is kept while nothing it is reckoned from changes. Only the age of the sales moves
-- it then: over an hour by 0.1 percentage points at most, on 6,501 items of a real save.
D.SURE_KEEP = 600
-- The same for the estimates from similar items and the site's Sure.
D.ESTIMATE_KEEP = 30
-- An entry of these caches is kept up to this share of its time less, by its price or item: a page
-- works out all of its deals at once, and when they all ran out together one redraw took half a
-- second on 317 deals.
D.SURE_SPREAD = 0.5
local function spreadOf(v)
    local n
    if type(v) == "number" and U.finite(v) then
        n = math.floor(math.abs(v))
    elseif type(v) == "string" and #v > 0 then
        n = #v * 31 + v:byte(-1) * 7 + v:byte(math.ceil(#v / 2))
    else
        return 0
    end
    return (n % 151) / 151 * D.SURE_SPREAD
end
local function kept(entry, now, by, keep)
    return entry and now >= entry.at and now - entry.at < (keep or D.ESTIMATE_KEEP) * (1 - spreadOf(by))
end
D.sureCache = {}
local WEAK_VALUES = { __mode = "v" }
-- Items whose Sure is kept. Tooltips work it out for every item hovered in the bags, about 2 KB an
-- item, and nothing dropped an item until the auction house closed: past this many, the items not
-- asked for in the last D.SURE_IDLE seconds are dropped.
D.SURE_ITEMS = 300
D.SURE_IDLE = 30
D.sureItems = 0
function D.sureSweep(now)
    local n = 0
    for key, slots in pairs(D.sureCache) do
        if now >= slots.asked and now - slots.asked < D.SURE_IDLE then
            n = n + 1
        else
            D.sureCache[key] = nil
        end
    end
    -- Many items in use at once: the next sweep waits for as many again, so it stays rare.
    D.sureItems, D.sureLive = n, n * 2
end
-- How many times Sure was worked out instead of read from the cache (DEV mode counts it per process).
D.sureComputed = 0
function D.sure(d, now)
    if not d then
        return nil
    end
    if d.mode == "vendor" then
        return 1
    end
    if d.mode ~= "flip" or not U.finite(d.exit) then
        return nil
    end
    return D.sureAt(d.key, d.exit, now)
end

-- The units a deal leaves to sell: a resale's units plus those of it already held; otherwise the
-- units in the bags (at least one).
function D.sellQty(d, key)
    if d and d.mode == "flip" then
        local p = F.Engine.char().positions[d.key]
        return (d.qty or 1) + (p and p.qty or 0)
    end
    local ok, n = pcall(F.Trade.bagCount, key or (d and d.key))
    return math.max(1, ok and tonumber(n) or 1)
end

local function expiredLots(h, now)
    return h and U.finite(h.lotsAt) and now - h.lotsAt > F.Market.LISTED_AGE
end

-- The queue in front of a lot at `price` as a price check just read it (Trade.unitsBelow); nil when
-- the last scan's lots are the newest known.
local function checkedQueue(key, price, h, now)
    local ahead = F.Trade.unitsBelow(key, price, h, now)
    return ahead and { ahead = ahead } or nil
end

-- One Sure for an item and a price on every page. The sales log can take hundreds of comparisons
-- per price, so reuse that work while the queue, the player's results and the rates still agree.
function D.sureAt(key, price, now)
    if not key or not U.finite(price) or price <= 0 then
        return nil
    end
    now = now or clock()
    local scope = F.Engine.scope()
    local h = F.Data.market(F.db, scope).history[key]
    -- The site's rate, when there is one, is the prior of the item's own sales (Market.confidence).
    local siteRate, siteAt, siteHours, forecast = importedRate(key, h, price, now)
    if siteStands(h, forecast, siteHours) then
        return nil
    end
    local sales = h and h.sales
    local data = sales and (sales.pairs or 0) > 0 and sales or h and h.flow
    local daily = h and F.Market.dailySales(h, now)
    local at = data and data.at
    local watched = data and (data.watched or data.hours)
    local last = data and data.log and data.log[#data.log]
    local rounds = F.Trade.rounds(key, now)
    local trust = D.trust(key, now)
    local expired = expiredLots(h, now)
    local cuts = sales and sales.cuts
    local war = F.Market.priceWar(h, now, rounds)
    local lots, lotsAt = h and h.lots, h and h.lotsAt
    local site = h and h.community
    local slots = D.sureCache[key]
    local quote = h and h.shared
    local present = (data and "d" or "")
        .. (last and "l" or "")
        .. (cuts and "c" or "")
        .. (war and "w" or "")
        .. (lots and "o" or "")
        .. (site and "s" or "")
        .. (quote and "q" or "")
    local refs = slots and slots.refs
    if
        not slots
        or slots.scope ~= scope
        or slots.trust ~= trust
        or slots.expired ~= expired
        or slots.present ~= present
        or refs.site ~= site
        or refs.quote ~= quote
        or refs.data ~= data
        or slots.at ~= at
        or slots.watched ~= watched
        or refs.last ~= last
        or refs.cuts ~= cuts
        or refs.war ~= war
        or refs.lots ~= lots
        or slots.lotsAt ~= lotsAt
        or slots.dailyAt ~= (daily and daily.at)
        or slots.dailyUnits ~= (daily and daily.units)
        or slots.dailyDays ~= (daily and daily.days)
    then
        slots = {
            scope = scope,
            trust = trust,
            expired = expired,
            -- The record's tables it was worked out from, held weakly: a record packed again (or
            -- read in place, Data.reading) lets them go instead of the cache keeping every item
            -- whose Sure was shown. One gone no longer matches (`present` tells a collected
            -- table from one that was never there), and Sure is worked out again.
            present = present,
            refs = setmetatable({
                data = data,
                last = last,
                cuts = cuts,
                war = war,
                lots = lots,
                site = site,
                quote = quote,
            }, WEAK_VALUES),
            at = at,
            watched = watched,
            lotsAt = lotsAt,
            dailyAt = daily and daily.at,
            dailyUnits = daily and daily.units,
            dailyDays = daily and daily.days,
            asked = now,
            prices = {},
        }
        if not D.sureCache[key] then
            D.sureItems = (D.sureItems or 0) + 1
            if D.sureItems > math.max(D.SURE_ITEMS, D.sureLive or 0) then
                D.sureSweep(now)
            end
        end
        D.sureCache[key] = slots
    end
    slots.asked = now
    local prior = siteRate
    if siteAt and now - siteAt > 3 * 3600 and U.finite(at) and now - at <= 3 * 3600 then
        prior = nil
    end
    if daily and U.finite(daily.perDay) and daily.perDay > 0 then
        if U.finite(prior) and prior > 0 and U.finite(siteHours) and siteHours > 0 then
            prior = (prior * siteHours + daily.perDay * daily.hours) / (siteHours + daily.hours)
        else
            prior = daily.perDay
        end
    end
    local c = slots.prices[price]
    local queue = checkedQueue(key, price, h, now)
    local ahead = queue and queue.ahead
    local hit = kept(c, now, price, D.SURE_KEEP) and c.prior == prior and c.siteAt == siteAt and c.ahead == ahead
    if F.Log.dev() then
        F.Log.cache("sure", hit, D.sureItems, c and now - c.at)
    end
    if hit then
        return c.sure, c.parts
    end
    D.sureComputed = D.sureComputed + 1
    local sure, parts = F.Market.confidence(h, price, 1, now, trust, queue, rounds, prior)
    if not U.finite(sure) and daily and daily.perDay > 0 then
        sure, parts = F.Market.rateConfidence(h, daily.perDay, daily.hours, price, 1, now, daily.at, trust, queue)
        if parts then
            parts.daily = true
            parts.site = U.finite(siteRate) and siteAt or nil
        end
    end
    for old, entry in pairs(slots.prices) do
        if now < entry.at or now - entry.at >= D.SURE_KEEP then
            slots.prices[old] = nil
        end
    end
    slots.prices[price] = {
        at = now,
        sure = sure,
        parts = parts,
        prior = prior,
        siteAt = siteAt,
        ahead = ahead,
    }
    return sure, parts
end

-- Est./day and Sure of a gear ending from the item's other endings, each at its own usual price:
-- { perDay (the endings' average), sure (their median), n (endings counted) }, or nil (not gear,
-- or no other ending with sales data). An approximation: the pages show it greyed with "~".
D.siblingCache = {}
D.PEER_SAMPLE = 200
-- Built again on a new scan, shared scan or import, and else after this many seconds for the age of
-- the sales: every gear record of the house is read for it, 2 seconds of frames on 31,000 items.
D.PEER_REFRESH = 1800
local LOG_TWO = math.log(2)
-- One gear record as a peer: { key, perDay, sure } at its usual price, or false (no usual price,
-- no sales measured, another language).
local function peerOf(key, h, now)
    local usual = F.Market.usual(h)
    if not U.finite(usual) or usual <= 0 or U.otherLanguage(key) then
        return false
    end
    local sale = F.Market.saleability(h, usual, now)
    if not sale.known or not U.finite(sale.perDay) then
        return false
    end
    return { key = key, perDay = sale.perDay, sure = F.Market.confidence(h, usual, 1, now) }
end

-- Whether a record at `usual` still counts towards a price band: each takes its first
-- D.PEER_SAMPLE items. Once a band is full, its items are not read for it; their sales were more
-- than half of the time of a build (each record's daily rows decoded for its rate).
local function bandsWant(bands, usual, band)
    for i = band - 1, band + 1 do
        local group = bands[i]
        if (not group or group.n < D.PEER_SAMPLE) and usual >= 2 ^ (i - 1) and usual <= 2 ^ (i + 1) then
            return true
        end
    end
    return false
end

local function collectPeer(job, key, h)
    local id = tonumber(key:match("^g:(%d+):"))
    if id then
        local ids = job.ids[id]
        if not ids then
            ids = {}
            job.ids[id] = ids
        end
        ids[#ids + 1] = key
    end
    local usual = F.Market.usual(h)
    if not U.finite(usual) or usual <= 0 then
        return
    end
    local bands = job.bands
    local band = math.floor(math.log(usual) / LOG_TWO + 0.5)
    if not bandsWant(bands, usual, band) then
        return
    end
    local entry = peerOf(key, h, job.at)
    job.values[key] = entry
    if not entry then
        return
    end
    for i = band - 1, band + 1 do
        local group = bands[i]
        if (not group or group.n < D.PEER_SAMPLE) and usual >= 2 ^ (i - 1) and usual <= 2 ^ (i + 1) then
            if not group then
                group = { perDay = 0, n = 0, peers = true }
                bands[i] = group
            end
            group.perDay = group.perDay + entry.perDay
            group.n = group.n + 1
            if U.finite(entry.sure) then
                group[#group + 1] = entry.sure
            end
        end
    end
end

-- The endings of the gear on the Deals page, read before the page asks for them: the first redraw
-- after a build read about 400 records at once, most of a frame that took 70 ms.
D.PEER_AHEAD = 4000 -- records at most
local function pageGear()
    local ids, seen = {}, {}
    local function add(key)
        local id = type(key) == "string" and tonumber(key:match("^g:(%d+):"))
        if id and not seen[id] then
            seen[id] = true
            ids[#ids + 1] = id
        end
    end
    for _, d in ipairs(D.list) do
        add(d.key)
    end
    local limits = D.limitsNow()
    for _, mode in ipairs(D.REVIEW_MODES) do
        for key, d in pairs(D.reviewRows(mode) or {}) do
            if D.profileAllows(d, limits) then
                add(key)
            end
        end
    end
    return ids
end
-- The endings of one item, some with 200 of them, until `over()` says the frame's share is spent:
-- false then, and the next call goes on from the records already read.
local function readGear(job, id, over)
    for _, key in ipairs(job.ids[id] or {}) do
        if job.values[key] == nil then
            job.values[key] = peerOf(key, job.history[key], job.at)
            if over and over() then
                return false
            end
        end
    end
    return true
end
local function readAhead(job, limit)
    local read = 0
    local function over()
        read, job.aheadLeft = read + 1, job.aheadLeft - 1
        if limit then
            return read % 4 == 0 and debugprofilestop() >= limit
        end
        return read >= 100
    end
    while job.ahead <= #job.gear and job.aheadLeft > 0 do
        if not readGear(job, job.gear[job.ahead], over) then
            return false
        end
        job.ahead = job.ahead + 1
    end
    return true
end

local peers
local function readPeersSome(job)
    local limit = debugprofilestop and debugprofilestop() + F.Engine.workSlice(2)
    local keys = job.keys
    local stop = not limit and job.cursor + 300
    while job.cursor <= #keys do
        local key = keys[job.cursor]
        job.cursor = job.cursor + 1
        collectPeer(job, key, job.history[key])
        if stop and job.cursor >= stop or limit and job.cursor % 16 == 0 and debugprofilestop() >= limit then
            return
        end
    end
    if not job.ahead then
        for i, group in pairs(job.bands) do
            job.bands[i] = {
                perDay = group.perDay / group.n,
                sure = group[1] and F.Market.median(group),
                n = group.n,
                peers = true,
            }
        end
        job.gear = pageGear()
        job.ahead, job.aheadLeft = 1, D.PEER_AHEAD
    end
    if not readAhead(job, limit) then
        return
    end
    job.keys, job.gear = nil, nil
    D.siblingCache = {}
end

-- The other endings of gear item `id` as peers, worked out the first time a page asks for them
-- after a build (D.siblingEstimate): most items never show on a page.
local function siblingsOfSome(job, id)
    local list = {}
    for _, key in ipairs(job.ids[id] or {}) do
        local entry = job.values[key]
        if entry == nil then
            entry = peerOf(key, job.history[key], job.at)
            job.values[key] = entry
        end
        if entry then
            list[#list + 1] = entry
        end
    end
    return list
end
local function siblingsOf(job, id)
    local list = job.items[id]
    if not list then
        list = F.Data.reading(siblingsOfSome, job, id)
        job.items[id] = list
    end
    return list
end

-- Read in place (Data.reading): every gear record of the house, none kept unpacked.
local function readPeers(job)
    F.Data.reading(readPeersSome, job)
end

-- Built after the player's own scan, after the site's prices are merged and every D.PEER_REFRESH
-- seconds; not while the merge runs (the login built it twice, before and after the merge), nor
-- for each scan another player shares (the next refresh takes those in).
local function gearEstimates(now)
    now = now or clock()
    local scope = F.Engine.scope()
    local market = F.Data.market(F.db, scope)
    local history = market.history
    local stamp = F.Scan.last and F.Scan.last.at
    if F.Raw and F.Raw.job ~= nil then
        return peers and peers.history == history and not peers.keys and peers or nil
    end
    local imported = F.Raw and F.Raw.community
    if
        not F.Data.sameMarket(peers, scope, market)
        or peers.stamp ~= stamp
        or peers.imported ~= imported
        or now < peers.at
        or not peers.keys and now - peers.at >= D.PEER_REFRESH
    then
        peers = F.Data.stampMarket({
            stamp = stamp,
            imported = imported,
            at = now,
            keys = F.Data.keysOf(history).gear,
            cursor = 1,
            ids = {},
            values = {},
            items = {},
            bands = {},
        }, scope, market)
        readPeers(peers)
    end
    if not peers.keys then
        return peers
    end
end

-- For a job that spans frames: whether the endings D.siblingEstimate would read are still being read.
local function siblingsPending(key, now, over)
    local id = over and key:sub(1, 2) == "g:" and tonumber(key:match("^g:(%d+):"))
    local data = id and gearEstimates(now)
    return data and not data.items[id] and not readGear(data, id, over)
end

function D.siblingEstimate(key, now)
    if type(key) ~= "string" or key:sub(1, 2) ~= "g:" or not F.db then
        return nil
    end
    now = now or clock()
    local data = gearEstimates(now)
    if not data then
        return nil
    end
    local c = D.siblingCache[key]
    if kept(c, now, key) then
        return c.value or nil
    end
    local item = U.parseKey(key)
    if not item then
        return nil
    end
    local perDay, n, sures = 0, 0, {}
    for _, entry in ipairs(siblingsOf(data, item.id)) do
        if entry.key ~= key then
            perDay, n = perDay + entry.perDay, n + 1
            if U.finite(entry.sure) then
                sures[#sures + 1] = entry.sure
            end
        end
    end
    local value
    if n > 0 then
        value = { perDay = perDay / n, sure = sures[1] and F.Market.median(sures), n = n }
    else
        local price = F.Market.usual(data.history[key])
        value = U.finite(price) and price > 0 and data.bands[math.floor(math.log(price) / LOG_TWO + 0.5)] or false
    end
    D.siblingCache[key] = { at = now, value = value }
    return value or nil
end

function D.peerEstimate(price, now)
    local data = gearEstimates(now)
    return data and data.bands[math.floor(math.log(price) / LOG_TWO + 0.5)] or nil
end

-- Plain items and commodities: the cells of Market.peerCell over the house's history, built once
-- per scan. cells[type .. price band .. ":" .. listed band] = { sum, n } of Market.peerValue at
-- each item's usual price; own[key] = the item's own value, left out of its similar items.
local function addPeerCell(built, k, h)
    local tag = type(k) == "string" and k:sub(1, 2)
    if tag == "c:" or tag == "i:" then
        local M = F.Market
        local usual = M.usual(h)
        local d = U.finite(usual) and usual > 0 and M.lotDemand(h, usual)
        if d then
            local band, listed = M.peerCell(h, usual)
            local cell = tag .. band .. ":" .. listed
            local c = built.cells[cell] or { sum = 0, n = 0 }
            local v = M.peerValue(d.perDay)
            c.sum, c.n = c.sum + v, c.n + 1
            built.cells[cell], built.own[k] = c, v
        end
    end
end

local function buildPeerCells(history, built)
    for k, h in pairs(history) do
        addPeerCell(built, k, h)
    end
end

-- Built in place (Data.reading): every plain item and commodity of the house, none kept unpacked.
-- One per house: Between houses asks for both, and with one kept they were built in turn, the
-- 31,000 items of a house read again each time.
local peerCellsBy = setmetatable({}, { __mode = "k" })
local function peerPass(history, stamp, revision)
    return {
        history = history,
        keys = F.Data.keysOf(history).plain,
        cursor = 1,
        built = { stamp = stamp, revision = revision, cells = {}, own = {} },
    }
end
local function samePass(pass, history, stamp, revision)
    return pass and pass.history == history and pass.built.stamp == stamp and pass.built.revision == revision
end

-- The page's own cells after a new scan or price import: the earlier ones stand while D.step reads
-- the new ones a slice a frame. Read in one go, the first redraw after a full scan froze the game
-- for almost half a second.
local cellPass
local function readCellsSome(pass, limit)
    local first = pass.cursor
    while pass.cursor <= #pass.keys do
        local k = pass.keys[pass.cursor]
        pass.cursor = pass.cursor + 1
        addPeerCell(pass.built, k, pass.history[k])
        if
            limit and pass.cursor % 8 == 0 and debugprofilestop() >= limit
            or not limit and pass.cursor - first >= 300
        then
            return false
        end
    end
    return true
end
local estimates
local function readCells()
    local pass = cellPass
    local limit = debugprofilestop and debugprofilestop() + F.Engine.workSlice(2)
    if F.Data.reading(readCellsSome, pass, limit) then
        -- The first cells of a session (D.readCellsAhead) change nothing a page has drawn.
        local earlier = peerCellsBy[pass.history]
        cellPass = nil
        peerCellsBy[pass.history] = pass.built
        estimates = nil -- what was worked out from the earlier cells (itemPeerEstimate)
        return earlier ~= nil
    end
end
local function itemPeerCells(history, job, over)
    local last = F.Scan.last
    local stamp = last and last.at or 0
    local revision = F.Share.historyRevision[history]
    local built = peerCellsBy[history]
    if built and built.stamp == stamp and built.revision == revision then
        return built.cells, built.own
    end
    if over and job then
        local pass = job.peerPass
        if not samePass(pass, history, stamp, revision) then
            pass = peerPass(history, stamp, revision)
            job.peerPass = pass
        end
        built = pass.built
        while pass.cursor <= #pass.keys do
            local k = pass.keys[pass.cursor]
            pass.cursor = pass.cursor + 1
            addPeerCell(built, k, history[k])
            if over() then
                return nil
            end
        end
        job.peerPass = nil
    elseif built and history == F.Data.market(F.db, F.Engine.scope()).history then
        if not samePass(cellPass, history, stamp, revision) then
            cellPass = peerPass(history, stamp, revision)
        end
        return built.cells, built.own
    else
        built = { stamp = stamp, revision = revision, cells = {}, own = {} }
        F.Data.reading(buildPeerCells, history, built)
    end
    peerCellsBy[history] = built
    return built.cells, built.own
end

-- The first cells of a session, read after the login a slice a frame (D.step): the tooltip of the first
-- plain item took 150 ms for them, measured outside the game.
function D.readCellsAhead()
    local market = F.db.markets[F.Engine.scope()]
    local history = market and market.history
    if history and not cellPass and not peerCellsBy[history] then
        cellPass = peerPass(history, F.Scan.last and F.Scan.last.at or 0, F.Share.historyRevision[history])
    end
    return true
end

-- Units a day of the items similar to a plain item or commodity (Market.peerCell), at their usual
-- prices, and how many there are; nil for gear, without a usual price or with too few of them.
-- `history` defaults to the scope's.
function D.peerRate(key, h, history, job, over)
    local tag = type(key) == "string" and key:sub(1, 2)
    if (tag ~= "c:" and tag ~= "i:") or not F.db and not history then
        return nil
    end
    history = history or F.Data.market(F.db, F.Engine.scope()).history
    local band, listed = F.Market.peerCell(h, F.Market.usual(h))
    if not band then
        return nil
    end
    local cells, own = itemPeerCells(history, job, over)
    if not cells then
        return nil, nil, true
    end
    local sum, n = 0, 0
    for b = band - 1, band + 1 do
        for l = listed - 1, listed + 1 do
            local c = cells[tag .. b .. ":" .. l]
            if c then
                sum, n = sum + c.sum, n + c.n
            end
        end
    end
    if own[key] then
        sum, n = sum - own[key], n - 1
    end
    local rate = F.Market.peerRate(sum, n)
    return rate, rate and n or nil
end

-- A site estimate belongs to one exact item in one auction house. A stale
-- view can still hold the previous house's history while the UI switches.
-- Cross-house comparisons explicitly supply their destination history.
function importedRate(key, h, price, now, history, scope)
    if type(h) ~= "table" and not (h == nil and F.Raw.job and F.Raw.job.previews) then
        return nil
    end
    scope = scope or F.Engine.scope()
    local market = F.db and F.db.markets[scope]
    history = history or market and market.history
    local q = (market and market.history or nil) == history and F.Raw.siteQuote(scope, key, h, now)
    if q then
        if
            U.finite(q.perDay)
            and q.perDay >= 0
            and U.finite(q.sure)
            and q.sure >= 0
            and q.sure <= 1
            and U.finite(q.hours)
            and q.hours > 0
        then
            -- The chance of one unit falls as the price rises, the units sold far faster (M.shareAbove).
            local part = U.finite(price) and price > q.m and q.m / price or 1
            local share = F.Market.shareAbove(h, q.m, price, q.perDay, now or clock())
            return q.perDay * share, q.at, q.hours, q.sure * part, q
        end
        -- A legacy pack can have a month of sales but too few recent hours.
        if not D.communityRate(h, price, now, key) then
            local daily = F.Market.dailySales(h, now, nil, true)
            if daily then
                local share = F.Market.shareAbove(h, q.m, price, daily.perDay, now or clock())
                return daily.perDay * share, q.at, daily.hours, nil, q
            end
        end
    end
    local c = h and h.community
    if type(c) ~= "table" then
        return nil
    end
    if
        c.at ~= nil
        and (not history or history[key] ~= h or not market or history ~= market.history or market.siteAt ~= c.at)
    then
        return nil
    end
    return D.communityRate(h, price, now, key), c.at, c.h, nil, c
end

-- Keep the volume cap tied to measured listings. A display estimate alone cannot qualify a buy.
function D.siteDemand(key, h, price, now)
    if type(h) ~= "table" then
        return nil
    end
    now = now or clock()
    local rate, at, hours, forecast, source = importedRate(key, h, price, now)
    if not rate or not U.finite(hours) or hours <= 0 or not source then
        return nil
    end
    -- A month of daily records is useful for a displayed estimate and Sure,
    -- but it is not a recent listing-pair check that can qualify a purchase.
    if not U.finite(source.perDay) and not U.finite(source.s) then
        return nil
    end
    return {
        pairs = hours >= 24 and 2 or 1,
        perDay = rate,
        sold = rate * hours / 24,
        hours = hours,
        at = at,
        site = true,
        stands = siteStands(h, forecast, hours),
    }
end

local function siteFigure(e, rate, siteAt, now)
    e.known, e.perDay, e.priorCommunity, e.at = true, rate, true, siteAt
    e.siteOnly, e.siteAt = true, siteAt
    e.age = math.max(0, now - siteAt)
    e.stale = e.age > 3 * 3600
    return e
end

-- Whether the site's forecast is used instead of the player's own scans: it is until they have watched
-- the item for longer. Two scans 15 minutes apart see hardly a sale, and going by them alone left a
-- house of 1,300 resale deals with 5.
function siteStands(h, forecast, hours)
    if not forecast then
        return false
    end
    local own = type(h) == "table" and h.sales
    if type(own) ~= "table" or (own.pairs or 0) < 1 then
        own = type(h) == "table" and h.flow
    end
    return type(own) ~= "table" or (own.pairs or 0) < 1 or not U.finite(own.hours) or hours > own.hours
end

-- Est./day of an item at `price` (Market.saleability), the one figure the Deals column, the deal
-- detail and the tooltip show. A plain item or commodity with lots watched leans on
-- similar items (D.peerRate, Market.withPeers) always: their weight fades as its own hours add up.
-- Above its usual price their rate counts less (Market.shareAbove), and it never goes past what the
-- item's own sales allow (their upper 80% limit). While the item's own sample is thin
-- (Market.quality not reliable), gear leans on its other endings or on gear of about its price
-- (D.siblingEstimate) instead of on none: one scan pair read 0 a day for gear whose kind sells
-- every day. The more hours its own lots were watched, the less the others count
-- (Market.withPrior). `history` (optional) is the scope's history.
function D.saleability(key, h, price, now, history, job, over)
    now = now or clock()
    if U.finite(price) and price > 0 then
        local rate, siteAt, hours, forecast = importedRate(key, h, price, now, history)
        if siteStands(h, forecast, hours) then
            return siteFigure({ pairs = 0 }, rate, siteAt, now)
        end
    end
    local sale = F.Market.saleability(h, price, now)
    local own = sale.known and U.finite(sale.perDay) and F.Market.lotDemand(h, price)
    local peer
    if own then
        local _, pending
        peer, _, pending = D.peerRate(key, h, history, job, over)
        if pending then
            return nil
        end
    end
    if peer then
        -- Never past the upper 80% limit of the item's own sales: a commodity in a busy cell read
        -- 9 a day after 7 hours with none sold.
        local _, high = F.Market.rateRange(own.sold, own.hours, F.Market.purchaseSize(h, price))
        peer = math.min(peer * F.Market.shareAbove(h, F.Market.usual(h), price, peer, now), high or peer)
        sale.perDay = F.Market.withPeers(own.sold, own.hours, peer)
        sale.prior, sale.priorPeers = peer, true
    elseif sale.known and U.finite(sale.perDay) then
        local q = F.Market.quality(h, price, now)
        if not q.reliable then
            if siblingsPending(key, now, over) then
                return nil
            end
            local other = D.siblingEstimate(key, now)
            local community, siteAt = importedRate(key, h, price, now, history)
            if other and U.finite(other.perDay) and other.perDay > 0 then
                sale.perDay = F.Market.withPrior(sale.perDay, sale.hours, other.perDay)
                sale.prior, sale.priorPeers = other.perDay, other.peers
            elseif community and not (siteAt and now - siteAt > 3 * 3600 and not sale.stale) then
                -- Vanished listings also include cancellations. Use them only
                -- as a prior, bounded by the local sample's upper 80% limit.
                local observed = own or F.Market.demandAt(h, price)
                local _, high = F.Market.rateRange(observed.sold, observed.hours, F.Market.purchaseSize(h, price))
                community = math.min(community, high)
                sale.perDay = math.min(high, F.Market.withPrior(sale.perDay, sale.hours, community))
                sale.prior, sale.priorCommunity = community, true
                sale.siteAt = siteAt
                if siteAt then
                    -- Keep the local timestamp for the source-specific tooltip.
                    -- A combined value is only as current as its older input.
                    sale.age = math.max(sale.age or 0, now - siteAt)
                    sale.stale = sale.age > 3 * 3600
                end
            end
        end
    end
    return sale
end

-- The part of h.community's units that were sales, by the kind of item: "c" commodities, "i" plain
-- items, "g" gear. Community scans count every unit fewer than the scan before, also the cancelled and
-- the expired ones, which gear has most of. The site (a record with its time, `at`) follows each lot
-- and leaves those out. Measured on ten days of one house in Blizzard's data (24.12.2026).
D.COMMUNITY_SHARE = { c = 0.75, i = 0.5, g = 0.3 }
D.SITE_SHARE = { c = 0.9, i = 0.85, g = 0.85 }
D.COMMUNITY_HOURS = 2
function D.communityShare(key, c)
    local share = c.at ~= nil and D.SITE_SHARE or D.COMMUNITY_SHARE
    return share[type(key) == "string" and key:sub(1, 1) or "i"] or share.i
end

-- Units a day sold of those that left the item's listings (h.community = { s, h }: units gone between
-- scans in a row and the hours they covered, Raw.importCommunity). Nil under 2 hours watched; less above
-- the usual price (Market.shareAbove).
function D.communityRate(h, price, now, key)
    local c = type(h) == "table" and h.community
    if type(c) ~= "table" or not U.finite(c.s) or not U.finite(c.h) or c.h < D.COMMUNITY_HOURS then
        return nil
    end
    now = now or clock()
    if c.at ~= nil and (not U.finite(c.at) or now - c.at > F.Share.MAX_AGE or c.at - now > F.Share.FUTURE) then
        return nil
    end
    local rate = c.s / c.h * 24 * D.communityShare(key, c)
    rate = rate * F.Market.shareAbove(h, F.Market.usual(h), price, rate, now)
    return rate > 0 and rate or nil
end

-- A plain item or commodity with no sales figure of its own: the units a day of similar items
-- (D.peerRate), less above its usual price, read as a Sure over D.PEER_HOURS of watching. Many
-- deals showed "-" under Est./day and Sure; this fills them, greyed with "~" as an approximation.
D.PEER_HOURS = 24
D.itemPeerCache, D.churnCache = {}, {}
local function estimateState(history)
    local stamp = F.Scan.last and F.Scan.last.at or 0
    local revision = F.Share.historyRevision[history]
    if not estimates or estimates.history ~= history or estimates.stamp ~= stamp or estimates.revision ~= revision then
        estimates = { history = history, stamp = stamp, revision = revision }
        D.itemPeerCache, D.churnCache = {}, {}
    end
    return estimates
end

local function sameQueue(hit, h, qty, trust, now, queue)
    return hit.qty == qty
        and hit.trust == trust
        and hit.lots == (h and h.lots)
        and hit.expired == expiredLots(h, now)
        and hit.ahead == (queue and queue.ahead)
end

local function queueEntry(h, qty, trust, now, value, queue)
    return {
        at = now,
        qty = qty,
        trust = trust,
        lots = h and h.lots,
        expired = expiredLots(h, now),
        ahead = queue and queue.ahead,
        value = value,
    }
end

local function itemPeerEstimate(key, price, qty, now)
    local history = F.Data.market(F.db, F.Engine.scope()).history
    estimateState(history)
    local slots = D.itemPeerCache[key]
    local hit = slots and slots[price]
    local h = history[key]
    local trust = D.trust(key, now)
    local queue = checkedQueue(key, price, h, now)
    local reuse = kept(hit, now, price) and sameQueue(hit, h, qty, trust, now, queue)
    if F.Log.dev() then
        F.Log.cache("peer", reuse, nil, hit and now - hit.at)
    end
    if reuse then
        return hit.value or nil
    end
    local rate, n = D.peerRate(key, h)
    local value = false
    if U.finite(rate) and rate > 0 then
        rate = rate * F.Market.shareAbove(h, F.Market.usual(h), price, rate, now)
        local sure = F.Market.rateConfidence(h, rate, D.PEER_HOURS, price, qty, now, nil, trust, queue)
        value = { perDay = rate, sure = sure, n = n, peers = true }
    end
    slots = slots or {}
    slots[price] = queueEntry(h, qty, trust, now, value, queue)
    D.itemPeerCache[key] = slots
    return value or nil
end

-- The last resort when no sale of the item or of similar items was measured: the falls of its
-- listed count (Market.listingFalls), the part of them that were sales taken from the commodities
-- of few listings whose units sold are known. Falls count expiries too, so the share stays at most
-- 1; with too few such commodities it is D.CHURN_SHARE. A count that never fell reads as 0 a day. Two weeks
-- of falls hardly move in an hour, so it is worked out once in D.CHURN_KEEP seconds.
D.CHURN_SHARE, D.CHURN_SAMPLE, D.CHURN_LISTED, D.CHURN_KEEP = 0.5, 400, 50, 3600
-- Read in place (Data.reading): the commodities of the house, none kept unpacked.
local function churnSample(history, now)
    local sold, falls, n = 0, 0, 0
    for _, key in ipairs(F.Data.sampleKeys(history, "c:")) do
        local h = history[key]
        if type(h) == "table" then
            local scan = type(h.scan) == "table" and h.scan
            local listed = scan and type(scan.above) == "table" and scan.above[1]
            if U.finite(listed) and listed <= D.CHURN_LISTED then
                local fell, _, perDay = F.Market.listingFalls(h, now, 14)
                if fell and fell > 0 and perDay then
                    sold, falls, n = sold + perDay, falls + fell, n + 1
                    if n >= D.CHURN_SAMPLE then
                        return sold, falls, n
                    end
                end
            end
        end
    end
    return sold, falls, n
end

local churnBy = setmetatable({}, { __mode = "k" })
function D.churnShare(history, now)
    now = now or clock()
    local state = churnBy[history]
    if not state or now - state.at >= D.CHURN_KEEP or now < state.at then
        local sold, falls, n = F.Data.reading(churnSample, history, now)
        state = { at = now, value = n >= 20 and math.max(0.1, math.min(1, sold / falls)) or D.CHURN_SHARE }
        churnBy[history] = state
    end
    return state.value
end

function D.churnEstimate(key, price, qty, now)
    if not F.db or not U.finite(price) or price <= 0 then
        return nil
    end
    local history = F.Data.market(F.db, F.Engine.scope()).history
    estimateState(history)
    local slots = D.churnCache[key]
    local hit = slots and slots[price]
    local h = history[key]
    local trust = D.trust(key, now)
    local queue = checkedQueue(key, price, h, now)
    if kept(hit, now, price) and sameQueue(hit, h, qty, trust, now, queue) then
        return hit.value or nil
    end
    local fell, watched = F.Market.listingFalls(h, now, 14)
    local value = false
    if fell then
        local rate = fell > 0 and fell * D.churnShare(history, now) or 0
        rate = rate * F.Market.shareAbove(h, F.Market.usual(h), price, rate, now)
        local sure = F.Market.rateConfidence(h, rate, watched * 24, price, qty, now, nil, trust, queue, true)
        value = { perDay = rate, sure = sure, n = watched, peers = true, churn = true }
    end
    slots = slots or {}
    slots[price] = queueEntry(h, qty, trust, now, value, queue)
    D.churnCache[key] = slots
    return value or nil
end

-- No sales figure of its own: gear reads the item's other endings, else gear of about `price`;
-- a plain item or commodity reads similar items (itemPeerEstimate). Without any of these, the
-- falls of its own listed count (D.churnEstimate).
function D.otherEstimate(key, price, qty, now)
    local other = D.siblingEstimate(key, now)
    local item = not other and U.parseKey(key)
    if not item or not U.finite(price) or price <= 0 then
        return other
    end
    now = now or clock()
    if item.kind == "gear" then
        other = D.peerEstimate(price, now)
    elseif F.db then
        other = itemPeerEstimate(key, price, math.max(1, qty or 1), now)
    end
    return other or D.churnEstimate(key, price, math.max(1, qty or 1), now)
end

-- Sure of `qty` units at `price` as every page shows it: the item's own (D.sureAt), else the
-- approximation of D.otherEstimate. Returns sure, approx. `queue`: D.BOUGHT_OUT for a deal, which
-- buys every lot under its price.
function D.sureOf(key, price, qty, now, queue)
    local sure = U.finite(price) and price > 0 and D.sureAt(key, price, now) or nil
    if U.finite(sure) then
        return sure, false
    end
    local site = D.siteSure(key, price, 1, now, queue)
    if U.finite(site) then
        return site, true
    end
    local other = D.otherEstimate(key, price, qty, now)
    if other and U.finite(other.sure) then
        return other.sure, true
    end
    return nil, false
end

-- The chance that everything a deal leaves to sell (D.sellQty) sells in the hours of Sure, and how many
-- units that is: Sure is about one and reads the same for 5 units and for 500. Nil for one unit.
function D.stackSure(d, now)
    local qty = d.mode == "flip" and D.sellQty(d) or 1
    if qty <= 1 then
        return nil
    end
    local one, approx = D.sureOf(d.key, d.exit, qty, now, BOUGHT_OUT)
    local all
    if approx then
        all = D.siteSure(d.key, d.exit, qty, now, BOUGHT_OUT)
        if not all then
            local other = D.otherEstimate(d.key, d.exit, qty, now)
            all = other and other.sure
        end
    else
        all = d.evSure -- worked out with the deal from the player's own scans
    end
    return one and U.finite(all) and math.min(one, all) or nil, qty
end

-- Sure from the site's community scans alone (Market.rateConfidence), for an item none of the
-- player's own scan pairs has measured yet: the rate Est./day falls back to (importedRate) over the
-- hours the community watched it. Nil without a current site rate.
-- Kept D.ESTIMATE_KEEP seconds a key and price: the pages ask for it on every refresh.
D.siteSureCache = setmetatable({}, { __mode = "k" })
-- The site works its Sure out at an item's usual price, behind every cheaper lot: thousands of units
-- of a busy commodity make that 0. A lot posted under them waits behind none, so the site's figure
-- is only the least the Sure can be once the lots cheaper than the price are known: below the usual
-- price from a check, the last scan, or because the price is not above the site's cheapest; from the
-- usual price up only from a check or a scan newer than the site's.
local function siteLeast(q, h, price, now, queue)
    if not U.finite(q.m) then
        return false
    elseif queue then
        return true
    end
    local lots = h ~= nil and h.lots ~= nil and not expiredLots(h, now)
    if price >= q.m then
        return lots and U.finite(h.lotsAt) and U.finite(q.at) and h.lotsAt > q.at
    end
    return lots or U.finite(q.min) and price <= q.min
end

-- The part of the listed units that stands at the usual price or under it at least: the site takes the
-- price where they reach it.
D.SITE_BELOW = 0.3
-- Sure of `qty` units from the site's forecast `sure` of one at `price`. The forecast holds for a lot
-- with nothing cheaper left beside it: at 1.25 times the usual price such lots sold in 94% where it said
-- 84%, but in 45% where it said 70% while cheaper lots stayed, so those units are counted in front of it.
local function forecastSure(q, h, rate, hours, price, qty, now, at, sure, trust, queue)
    local M = F.Market
    local known, ahead = siteLeast(q, h, price, now, queue), 0
    if known then
        ahead = M.listedBelow(h, price, now, queue)
    elseif price > q.m then
        ahead = math.ceil((q.n or 0) * D.SITE_BELOW)
    end
    local above = price > q.m and ahead > 0
    local tail
    if qty > 1 or above then
        trust = math.min(1, trust or 1)
        tail = M.behind(
            M.rateChances(rate * trust, M.SURE_HOURS),
            M.rateChances(M.shelfRate(h, q.perDay, now) * trust, M.SURE_HOURS),
            ahead
        )
    end
    if above then
        sure = math.min(sure, tail(1))
    elseif known then
        sure = math.max(M.rateConfidence(h, rate, hours, price, 1, now, at, trust, queue) or 0, sure)
    end
    return M.stackSure(sure, tail, qty)
end

function D.siteSure(key, price, qty, now, queue)
    if not key or not U.finite(price) or price <= 0 then
        return nil
    end
    now = now or clock()
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    local rate, siteAt, hours, forecast, source = importedRate(key, h, price, now)
    if not rate then
        return nil
    end
    local trust = D.trust(key, now)
    queue = queue or checkedQueue(key, price, h, now)
    qty = qty or 1
    if forecast then
        forecast = forecast * F.Market.freshness(now - siteAt) * math.min(1, trust or 1)
        if qty <= 1 and price <= source.m and not siteLeast(source, h, price, now, queue) then
            return forecast
        end
    end
    local slots = D.siteSureCache[source]
    if not slots then
        slots = {}
        D.siteSureCache[source] = slots
    end
    -- A deal's row asks for one unit and its details for all of them.
    local slot = qty > 1 and -price or price
    local hit = slots[slot]
    local reuse = kept(hit, now, price)
        and hit.rate == rate
        and hit.hours == hours
        and sameQueue(hit, h, qty, trust, now, queue)
    if F.Log.dev() then
        F.Log.cache("site", reuse, nil, hit and now - hit.at)
    end
    if not reuse then
        local sure
        if forecast then
            sure = forecastSure(source, h, rate, hours, price, qty, now, siteAt, forecast, trust, queue)
        else
            sure = F.Market.rateConfidence(h, rate, hours, price, qty, now, siteAt, trust, queue)
        end
        hit = queueEntry(h, qty, trust, now, nil, queue)
        hit.sure = sure
        hit.rate, hit.hours = rate, hours
        slots[slot] = hit
    end
    return hit.sure
end

-- Est./day and Sure of an item at another auction house than the one in use (Between houses sells
-- where it does not buy): that house's own sales first, its site rate when it has none. Returns
-- perDay, sure, site (true when the site's figure stands in); nil, nil without either.
D.houseSalesCache = {}
D.HOUSE_SALES_KEEP = 300
local function sweepHouseSales(now)
    local count = 0
    for scope, keys in pairs(D.houseSalesCache) do
        for key, prices in pairs(keys) do
            for price, entry in pairs(prices) do
                if now - entry.at >= 5 or not entry.refs.h then
                    prices[price] = nil
                else
                    count = count + 1
                end
            end
            if next(prices) == nil then
                keys[key] = nil
            end
        end
        if next(keys) == nil then
            D.houseSalesCache[scope] = nil
        end
    end
    D.houseSalesItems = count
end
-- Sure at that house from its site figures: the forecast, or the rate behind the lots known (siteLeast).
local function awaySure(q, h, rate, hours, price, now, at, forecast)
    if forecast then
        return forecastSure(q, h, rate, hours, price, 1, now, at, forecast * F.Market.freshness(now - at))
    end
    return F.Market.rateConfidence(h, rate, hours, price, 1, now, at)
end
function D.houseSales(scope, key, price, now)
    if not scope or not key or not U.finite(price) or price <= 0 then
        return nil
    end
    now = now or clock()
    local market = F.db.markets and F.db.markets[scope]
    local h = market and market.history and market.history[key]
    if type(h) ~= "table" then
        local rate, at, hours, forecast, source = importedRate(key, h, price, now, market and market.history, scope)
        if forecast then
            return rate, awaySure(source, nil, rate, hours, price, now, at, forecast), true
        end
        return nil
    end
    local rev = F.Engine and F.Engine.version or 0
    local byKey = D.houseSalesCache[scope]
    if not byKey then
        byKey = {}
        D.houseSalesCache[scope] = byKey
    end
    local byPrice = byKey[key]
    if not byPrice then
        byPrice = {}
        byKey[key] = byPrice
    end
    local hit = byPrice[price]
    if
        hit
        and hit.version == rev
        and now >= hit.at
        and now - hit.at < 5
        and hit.refs.h == h
        and hit.siteAt == market.siteAt
        and hit.revision == market.siteRevision
        and hit.salesRevision == market.siteSalesRevision
        and hit.refs.shared == h.shared
        and hit.refs.community == h.community
    then
        return hit.perDay, hit.sure, hit.site
    end
    local sale = F.Market.saleability(h, price, now)
    local community, at, hours, forecast, source = importedRate(key, h, price, now, market.history, scope)
    local perDay = sale.known and U.finite(sale.perDay) and sale.perDay or nil
    local site = not perDay and community ~= nil
    perDay = perDay or community
    local sure = F.Market.confidence(h, price, 1, now, nil, nil, nil, community)
    if not U.finite(sure) and sale.daily then
        sure = F.Market.rateConfidence(h, perDay, sale.hours, price, 1, now, sale.at)
    end
    if not U.finite(sure) and community then
        sure = awaySure(source, h, community, hours, price, now, at, forecast)
        site = site or U.finite(sure)
    end
    sure = U.finite(sure) and sure or nil
    byPrice[price] = {
        at = now,
        version = rev,
        perDay = perDay,
        sure = sure,
        site = site,
        siteAt = market.siteAt,
        revision = market.siteRevision,
        salesRevision = market.siteSalesRevision,
        refs = setmetatable({ h = h, shared = h.shared, community = h.community }, WEAK_VALUES),
    }
    D.houseSalesItems = (D.houseSalesItems or 0) + 1
    if D.houseSalesItems > D.HOUSE_SALES_KEEP then
        sweepHouseSales(now)
    end
    return perDay, sure, site
end

-- Est./day as every page shows it: D.saleability, else D.otherEstimate (`sibling`: its count).
function D.rateOf(key, h, price, now, qty)
    now = now or clock()
    local e = D.saleability(key, h, price, now)
    if not e.known and U.finite(price) and price > 0 then
        local rate, siteAt = importedRate(key, h, price, now)
        if rate and siteAt then
            siteFigure(e, rate, siteAt, now)
        end
    end
    if not e.known then
        local other = D.otherEstimate(key, price, qty or 1, now)
        if other then
            e.known, e.perDay, e.sibling, e.peers = true, other.perDay, other.n, other.peers
            e.churn = other.churn
        end
    end
    return e
end

-- Whether the site's figures lead the player's own scans for an item (siteStands), as in Deals.
function D.siteLeads(key, h, price, now)
    local _, _, hours, forecast = importedRate(key, h, price, now)
    return siteStands(h, forecast, hours)
end

-- The usual price of an item (Market.usual of its history) and the history: the one reader of
-- Trade's floors and the pages. `history` defaults to the scope's.
function D.usualOf(key, history)
    history = history or F.Data.market(F.db, F.Engine.scope()).history
    local h = key and history[key]
    return h and F.Market.usual(h) or nil, h
end

-- The price an item sells for now: a fresh check (Check all, Trade.freshCheapest) before the
-- usual price. What Crafting and Disenchant value products and materials at.
function D.priceOf(key, history)
    local usual, h = D.usualOf(key, history)
    local live = key and F.Trade.freshCheapest(key)
    return live or usual, h
end

-- What one unit sells for, wherever a page counts money coming in (bids, merchant goods, craft
-- products, disenchanting materials): D.priceOf, never above what buyers paid (Market.saleCap),
-- as the tooltip's recommendation and Selling do.
function D.sellPriceOf(key, history)
    local price, h = D.priceOf(key, history)
    local cap = F.Market.saleCap(h)
    if price and cap and cap < price then
        price = cap
    end
    return price, h
end

-- How good the sales sample of an item is at `price` (Market.quality).
function D.qualityAt(key, price, now)
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    return F.Market.quality(h, price, now or clock())
end

-- Whether the items the estimates lean on are still being read.
function D.estimatesDue()
    return peers and peers.keys or cellPass
end

-- Reads a slice of them (D.step, each frame while D.estimatesDue).
function D.estimatesStep()
    if peers and peers.keys then
        readPeers(peers)
        if not peers.keys then
            D.guessResets()
            F.Engine.changed()
        end
    elseif cellPass then
        if readCells() then
            F.Engine.changed()
        end
        if not cellPass then
            D.guessResets()
        end
    end
end

-- Forgets every Sure and estimate worked out so far (D.clear).
function D.clearEstimates()
    D.sureCache = {}
    D.itemPeerCache, D.churnCache = {}, {}
    estimates = nil
    D.sureItems = 0
end

-- The deal's Sure, or the one of the item's other endings when it has none (approx = true).
function D.dealSure(d, now)
    if d and d.info then
        if not d.sureOf then
            return nil, false
        end
        return d.sureOf(now)
    end
    if d and d.mode == "disenchant" then
        -- The materials' own sale is not in it, so it is an estimate.
        local loss = F.Disenchant.lossOf(d)
        return loss and 1 - loss, loss ~= nil
    end
    if d and d.review then
        if d.mode == "vendor" then
            return 1, false
        elseif d.mode ~= "flip" or not U.finite(d.exit) then
            return nil, false
        end
        return D.sureOf(d.key, d.exit, D.sellQty(d), now, D.BOUGHT_OUT)
    end
    local sure = D.sure(d, now)
    if U.finite(sure) or not d or (d.mode ~= "flip" and d.mode ~= "median") then
        return sure, false
    end
    return D.sureOf(d.key, d.exit, D.sellQty(d), now, D.BOUGHT_OUT)
end
