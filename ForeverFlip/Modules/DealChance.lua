-- Sale chance and Est./day of an item at a price, the figures every page shows: from the player's own sales, the
-- site's rates and, where neither has enough, the items like it. Adds to F.Deals and loads after Deals.lua.
local F = ForeverFlip
local U = F.Util
local D = F.Deals
local importedRate, siteStands -- defined with the site rates below

local function clock()
    return F.Engine.clock()
end

-- Keep an item's estimate while its inputs stay the same. Only the age of the sales moves
-- it then: over an hour by 0.1 percentage points at most, on 6,501 items of a real save.
D.CHANCE_KEEP = 600
-- The same for the estimates from similar items and the site's Sale chance.
D.ESTIMATE_KEEP = 30
-- An entry of these caches is kept up to this share of its time less, by its price or item: a page
-- works out all of its deals at once, and when they all ran out together one redraw took half a
-- second on 317 deals.
D.CHANCE_SPREAD = 0.5
local function spreadOf(v)
    local n
    if type(v) == "number" and U.finite(v) then
        n = math.floor(math.abs(v))
    elseif type(v) == "string" and #v > 0 then
        n = #v * 31 + v:byte(-1) * 7 + v:byte(math.ceil(#v / 2))
    else
        return 0
    end
    return (n % 151) / 151 * D.CHANCE_SPREAD
end
local function kept(entry, now, by, keep)
    return entry and now >= entry.at and now - entry.at < (keep or D.ESTIMATE_KEEP) * (1 - spreadOf(by))
end
D.chanceCache = {}
local WEAK_VALUES = { __mode = "v" }
-- Items whose Sale chance is kept. Tooltips work it out for every item hovered in the bags, about 2 KB an
-- item, and nothing dropped an item until the auction house closed: past this many, the items not
-- asked for in the last D.CHANCE_IDLE seconds are dropped.
D.CHANCE_ITEMS = 300
D.CHANCE_IDLE = 30
D.chanceItems = 0
function D.sweepChances(now)
    local n = 0
    for key, slots in pairs(D.chanceCache) do
        if now >= slots.asked and now - slots.asked < D.CHANCE_IDLE then
            n = n + 1
        else
            D.chanceCache[key] = nil
        end
    end
    -- Many items in use at once: the next sweep waits for as many again, so it stays rare.
    D.chanceItems, D.chanceLive = n, n * 2
end
-- How many times Sale chance was worked out instead of read from the cache (DEV mode counts it per process).
D.chanceComputed = 0
-- The units a deal leaves to sell: a resale's units plus those of it already held; otherwise the
-- units in the bags (at least one).
function D.sellQty(d, key)
    if d and (d.mode == "flip" or d.mode == "median") then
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

-- One Sale chance for an item and a price on every page. The sales log can take hundreds of comparisons
-- per price, so reuse that work while the queue, the player's results and the rates still agree.
function D.saleChanceAt(key, price, now, qty, queue, selling)
    qty, selling = qty or 1, selling or F.Market.MAX_LISTING_HOURS
    if not key or not U.finite(price) or price <= 0 then
        return nil
    end
    now = now or clock()
    local scope = F.Engine.scope()
    local h = F.Data.market(F.db, scope).history[key]
    -- The site's rate, when there is one, is the prior of the item's own sales (Market.saleChance).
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
    local slots = D.chanceCache[key]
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
            -- whose Sale chance was shown. One gone no longer matches (`present` tells a collected
            -- table from one that was never there), and Sale chance is worked out again.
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
        if not D.chanceCache[key] then
            D.chanceItems = (D.chanceItems or 0) + 1
            if D.chanceItems > math.max(D.CHANCE_ITEMS, D.chanceLive or 0) then
                D.sweepChances(now)
            end
        end
        D.chanceCache[key] = slots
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
    -- The price modes compare a price over several listing times: one forecast each (the fraction).
    local slot = price + selling / 1024
    local c = slots.prices[slot]
    queue = queue or checkedQueue(key, price, h, now)
    local ahead = queue and queue.ahead
    local hit = kept(c, now, price, D.CHANCE_KEEP)
        and c.prior == prior
        and c.siteAt == siteAt
        and c.ahead == ahead
        and c.qty == qty
        and c.selling == selling
    if F.Log.dev() then
        F.Log.cache("saleChance", hit, D.chanceItems, c and now - c.at)
    end
    if hit then
        return c.saleChance, c.parts
    end
    D.chanceComputed = D.chanceComputed + 1
    local saleChance, parts = F.Market.saleChance(h, price, qty, now, trust, queue, rounds, prior, selling)
    if not U.finite(saleChance) and daily and daily.perDay > 0 then
        saleChance, parts =
            F.Market.rateSaleChance(h, daily.perDay, daily.hours, price, qty, now, daily.at, trust, queue, nil, selling)
        if parts then
            parts.daily = true
            parts.site = U.finite(siteRate) and siteAt or nil
        end
    end
    for old, entry in pairs(slots.prices) do
        if now < entry.at or now - entry.at >= D.CHANCE_KEEP then
            slots.prices[old] = nil
        end
    end
    slots.prices[slot] = {
        at = now,
        saleChance = saleChance,
        parts = parts,
        prior = prior,
        qty = qty,
        selling = selling,
        siteAt = siteAt,
        ahead = ahead,
    }
    return saleChance, parts
end

-- Other gear endings supply a rate. Price the requested batch only when
-- its listing time and queue are known.
D.siblingCache = {}
D.PEER_SAMPLE = 200
-- Built again on a new scan, shared scan or import, and else after this many seconds for the age of
-- the sales: every gear record of the house is read for it, 2 seconds of frames on 31,000 items.
D.PEER_REFRESH = 1800
local LOG_TWO = math.log(2)
-- One gear record as a peer: { key, perDay } at its usual price, or false (no usual price,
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
    return { key = key, perDay = sale.perDay }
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

-- An ending got its name since the build, so its records count now: the endings of that item are read
-- again when a page asks. The averages of the price bands take it in at the next refresh.
local function readLearned(job)
    local ids = job and job.itemRevision ~= U.itemRevision and U.learnedSince(job.itemRevision)
    if not ids then
        return
    end
    for _, id in ipairs(ids) do
        for _, key in ipairs(job.ids[id] or {}) do
            job.values[key] = nil
        end
        job.items[id] = nil
    end
    D.siblingCache = {}
    job.itemRevision = U.itemRevision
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
    readLearned(peers)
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
    local perDay, n = 0, 0
    for _, entry in ipairs(siblingsOf(data, item.id)) do
        if entry.key ~= key then
            perDay, n = perDay + entry.perDay, n + 1
        end
    end
    local value
    if n > 0 then
        value = { perDay = perDay / n, n = n }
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

-- Estimate the share of disappearing auctions that sold from commodities with few listings.
local function newChurn(at)
    return { at = at, sold = 0, falls = 0, n = 0 }
end
local function addChurn(sample, h)
    local scan = sample.n < D.CHURN_SAMPLE and type(h) == "table" and type(h.scan) == "table" and h.scan
    local listed = scan and type(scan.above) == "table" and scan.above[1]
    if U.finite(listed) and listed <= D.CHURN_LISTED then
        local fell, _, perDay = F.Market.listingFalls(h, sample.at, 14)
        if fell and fell > 0 and perDay then
            sample.sold, sample.falls, sample.n = sample.sold + perDay, sample.falls + fell, sample.n + 1
        end
    end
end
local churnBy = setmetatable({}, { __mode = "k" })
local function keepChurn(history, sample)
    local share = sample.n >= 20 and math.max(0.1, math.min(1, sample.sold / sample.falls)) or D.CHURN_SHARE
    churnBy[history] = { at = sample.at, value = share }
    return share
end

-- Plain items and commodities: the cells of Market.peerCell over the house's history, built once
-- per scan. cells[type .. price band .. ":" .. listed band] = { sum, n } of Market.peerValue at
-- each item's usual price; own[key] = the item's own value, left out of its similar items. The
-- sample of D.churnShare is taken on the way, so no tooltip has to read the commodities again.
local function newCells(stamp, revision)
    return { stamp = stamp, revision = revision, cells = {}, own = {}, churn = newChurn(clock()) }
end
local function addPeerCell(built, k, h)
    local tag = type(k) == "string" and k:sub(1, 2)
    -- A new key can arrive after a page finished the pass and saved its sample.
    if tag == "c:" and built.churn then
        addChurn(built.churn, h)
    end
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

-- Built in place (Data.reading): every plain item and commodity of the house, none kept unpacked.
-- One per house: Between houses asks for both, and with one kept they were built in turn, the
-- 31,000 items of a house read again each time.
local peerCellsBy = setmetatable({}, { __mode = "k" })
local function keepCells(history, built)
    peerCellsBy[history] = built
    if built.churn then
        -- A tooltip may have taken a newer sample while the frames read these cells.
        local current = churnBy[history]
        if not current or current.at <= built.churn.at then
            keepChurn(history, built.churn)
        end
        built.churn = nil
    end
end
local function peerPass(history, stamp, revision)
    return {
        history = history,
        keys = F.Data.keysOf(history).plain,
        cursor = 1,
        built = newCells(stamp, revision),
    }
end
-- The cells are means over thousands of items: a few that joined or left change none of them, and each
-- one had the whole house read again.
D.CELL_DRIFT = 100
local function sameCells(built, stamp, revision)
    return built.stamp == stamp and math.abs((built.revision or 0) - (revision or 0)) < D.CELL_DRIFT
end
local function samePass(pass, history, stamp, revision)
    return pass and pass.history == history and sameCells(pass.built, stamp, revision)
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
        keepCells(pass.history, pass.built)
        estimates = nil -- what was worked out from the earlier cells (itemPeerEstimate)
        return earlier ~= nil
    end
end
local function itemPeerCells(history, job, over)
    local last = F.Scan.last
    local stamp = last and last.at or 0
    local revision = F.Share.historyRevision[history]
    local built = peerCellsBy[history]
    if built and sameCells(built, stamp, revision) then
        return built.cells, built.own
    end
    -- What the frames have begun (cellPass) is read on from there. readCells puts it away at the next frame.
    local begun = samePass(cellPass, history, stamp, revision) and cellPass
    if over and job then
        local pass = begun or job.peerPass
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
        if not begun then
            cellPass = peerPass(history, stamp, revision)
        end
        return built.cells, built.own
    else
        local pass = begun or peerPass(history, stamp, revision)
        while not F.Data.reading(readCellsSome, pass) do
        end
        built = pass.built
    end
    keepCells(history, built)
    return built.cells, built.own
end

-- The first cells of a session, read after the login a slice a frame (D.step): the tooltip of the first
-- plain item took 150 ms for them, measured outside the game. They start from the keys of the house, which
-- the frames are still reading right after a loading screen: false asks again a second later
-- (Core.loginHousekeeping).
function D.readCellsAhead()
    if F.Data.keysDue() then
        return false
    end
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
        if U.finite(q.perDay) and q.perDay >= 0 and U.finite(q.hours) and q.hours > 0 then
            local share = F.Market.shareAbove(h, q.m, price, q.perDay, now or clock())
            return q.perDay * share, q.at, q.hours, true, q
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
    -- A month of daily records is useful for a displayed estimate and Sale chance,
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

-- A site import during a scan or a later price check must not move a
-- published deal. Copy the rate and price history only when that rate leads. The daily prices are kept as
-- one string: as rows they were 94,000 tables after a scan of 240,000 auctions. `prefix`: the text of all
-- of them but the last, when the scan has it (Data.scanDayPrefix).
function D.freezeSaleRate(item, h, prefix)
    local M = F.Market
    local rate, at, hours, hourly, source = importedRate(item.key, h, nil, item.at, nil, item.scope)
    if not rate or not source or not U.finite(hours) or hours <= 0 then
        return
    end
    if not siteStands(h, hourly, hours) and (item.history.sales or h.flow and (h.flow.pairs or 0) > 0) then
        return
    end
    local usual = source.m or M.usual(h)
    local dz = F.Data.encodeDays(h.days, true, prefix)
    item.quote = {
        rate = rate,
        at = at or item.at,
        hours = hours,
        hourly = hourly,
        shelf = M.shelfRate(h, rate, item.at),
        usual = usual,
        history = {
            dz = dz,
            days = not dz and U.copy(h.days) or nil,
            siteHours = U.copy(h.siteHours),
            siteSoldHours = U.copy(h.siteSoldHours),
            scan = U.copy(h.scan),
        },
    }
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
-- (D.peerRate), less above its usual price, read as a Sale chance over D.PEER_HOURS of watching. Many
-- deals showed "-" under Est./day and Sale chance; this fills them, greyed with "~" as an approximation.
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

local function sameQueue(hit, h, qty, trust, now, queue, selling)
    return hit.qty == qty
        and hit.selling == (selling or F.Market.MAX_LISTING_HOURS)
        and hit.trust == trust
        and hit.lots == (h and h.lots)
        and hit.expired == expiredLots(h, now)
        and hit.ahead == (queue and queue.ahead)
end

local function queueEntry(h, qty, trust, now, value, queue, selling)
    return {
        at = now,
        qty = qty,
        selling = selling or F.Market.MAX_LISTING_HOURS,
        trust = trust,
        lots = h and h.lots,
        expired = expiredLots(h, now),
        ahead = queue and queue.ahead,
        value = value,
    }
end

local function itemPeerEstimate(key, price, qty, now, queue, selling)
    local history = F.Data.market(F.db, F.Engine.scope()).history
    estimateState(history)
    local slots = D.itemPeerCache[key]
    local hit = slots and slots[price]
    local h = history[key]
    local trust = D.trust(key, now)
    queue = queue or checkedQueue(key, price, h, now)
    local reuse = kept(hit, now, price) and sameQueue(hit, h, qty, trust, now, queue, selling)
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
        local saleChance =
            F.Market.rateSaleChance(h, rate, D.PEER_HOURS, price, qty, now, nil, trust, queue, nil, selling)
        value = { perDay = rate, saleChance = saleChance, n = n, peers = true }
    end
    slots = slots or {}
    slots[price] = queueEntry(h, qty, trust, now, value, queue, selling)
    D.itemPeerCache[key] = slots
    return value or nil
end

-- The last resort when no sale of the item or of similar items was measured: the falls of its
-- listed count (Market.listingFalls), the part of them that were sales taken from the commodities
-- of few listings whose units sold are known. Falls count expiries too, so the share stays at most
-- 1; with too few such commodities it is D.CHURN_SHARE. A count that never fell reads as 0 a day. Two weeks
-- of falls hardly move in an hour, so it is worked out once in D.CHURN_KEEP seconds.
D.CHURN_SHARE, D.CHURN_SAMPLE, D.CHURN_LISTED, D.CHURN_KEEP = 0.5, 400, 50, 3600
-- The first cells of a session and those after a scan bring it (keepCells). It is read here only when
-- somebody asks before them, or an hour later without a new scan. Keep the order of peerPass
-- because a different first 400 could change the estimate without a single sale.
local function readChurn(history, sample)
    for _, key in ipairs(F.Data.keysOf(history).plain) do
        if key:sub(1, 2) == "c:" then
            addChurn(sample, history[key])
            if sample.n >= D.CHURN_SAMPLE then
                return
            end
        end
    end
end

function D.churnShare(history, now)
    now = now or clock()
    local state = churnBy[history]
    if state and now - state.at < D.CHURN_KEEP and now >= state.at then
        return state.value
    end
    local sample = newChurn(now)
    F.Data.reading(readChurn, history, sample)
    return keepChurn(history, sample)
end

function D.churnEstimate(key, price, qty, now, queue, selling)
    if not F.db or not U.finite(price) or price <= 0 then
        return nil
    end
    local history = F.Data.market(F.db, F.Engine.scope()).history
    estimateState(history)
    local slots = D.churnCache[key]
    local hit = slots and slots[price]
    local h = history[key]
    local trust = D.trust(key, now)
    queue = queue or checkedQueue(key, price, h, now)
    if kept(hit, now, price) and sameQueue(hit, h, qty, trust, now, queue, selling) then
        return hit.value or nil
    end
    local fell, watched = F.Market.listingFalls(h, now, 14)
    local value = false
    if fell then
        local rate = fell > 0 and fell * D.churnShare(history, now) or 0
        rate = rate * F.Market.shareAbove(h, F.Market.usual(h), price, rate, now)
        local saleChance =
            F.Market.rateSaleChance(h, rate, watched * 24, price, qty, now, nil, trust, queue, true, selling)
        value = { perDay = rate, saleChance = saleChance, n = watched, peers = true, churn = true }
    end
    slots = slots or {}
    slots[price] = queueEntry(h, qty, trust, now, value, queue, selling)
    D.churnCache[key] = slots
    return value or nil
end

-- No sales figure of its own: gear reads the item's other endings, else gear of about `price`;
-- a plain item or commodity reads similar items (itemPeerEstimate). Without any of these, the
-- falls of its own listed count (D.churnEstimate).
function D.otherEstimate(key, price, qty, now, queue, selling)
    if not U.finite(price) or price <= 0 then
        return nil
    end
    local item = U.parseKey(key)
    if not item then
        return nil
    end
    now, qty = now or clock(), math.max(1, qty or 1)
    local other
    if item.kind == "gear" then
        other = D.siblingEstimate(key, now) or D.peerEstimate(price, now)
        if other and other.perDay == 0 then
            -- Similar gear that never sold says less than the item's own listings going.
            return D.churnEstimate(key, price, qty, now, queue, selling)
                or { perDay = 0, n = other.n, peers = other.peers, saleChance = 0 }
        end
        if other and U.finite(other.perDay) then
            local h = F.Data.market(F.db, F.Engine.scope()).history[key]
            local p = F.Market.rateSaleChance(
                h,
                other.perDay,
                D.PEER_HOURS,
                price,
                qty,
                now,
                nil,
                D.trust(key, now),
                queue or checkedQueue(key, price, h, now),
                nil,
                selling
            )
            return { perDay = other.perDay, n = other.n, peers = other.peers, saleChance = p }
        end
    elseif F.db then
        other = itemPeerEstimate(key, price, qty, now, queue, selling)
    end
    return other or D.churnEstimate(key, price, qty, now, queue, selling)
end

-- One probability for the requested quantity and time. Only the source changes
-- when the item has too little history of its own.
function D.saleChanceOf(key, price, qty, now, queue, selling)
    if not U.finite(price) or price <= 0 or not key then
        return nil, false
    end
    qty, selling = qty or 1, selling or F.Market.MAX_LISTING_HOURS
    if not U.finite(qty) or qty < 1 or qty % 1 ~= 0 or not U.finite(selling) or selling < 0 then
        return nil, false
    end
    local p, parts = D.saleChanceAt(key, price, now, qty, queue, selling)
    if U.finite(p) then
        return p, false, parts
    end
    local site = D.siteChance(key, price, qty, now, queue, selling)
    if U.finite(site) then
        return site, true
    end
    local other = D.otherEstimate(key, price, qty, now, queue, selling)
    if other and U.finite(other.saleChance) then
        return other.saleChance, true
    end
    return nil, false
end

-- Sale chance from the site's community scans alone (Market.rateSaleChance), for an item none of the
-- player's own scan pairs has measured yet: the rate Est./day falls back to (importedRate) over the
-- hours the community watched it. Nil without a current site rate.
-- Kept D.ESTIMATE_KEEP seconds a key and price: the pages ask for it on every refresh.
D.siteChanceCache = setmetatable({}, { __mode = "k" })
-- A price check or a recent scan tells us how many cheaper units buyers will take first.
-- At or above the usual price the scan must be newer than the site's quote.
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
-- Apply the site's rate to the whole batch and the client's listing time.
local function forecastChance(q, h, rate, price, qty, now, at, trust, queue, selling)
    local M = F.Market
    local ahead = 0
    if siteLeast(q, h, price, now, queue) then
        ahead = M.listedBelow(h, price, now, queue)
    elseif price > q.m then
        ahead = math.ceil((q.n or 0) * D.SITE_BELOW)
    end
    local shelf = ahead > 0 and M.shelfRate(h, q.perDay, now) or rate
    return M.rateTail(rate, shelf, ahead, selling, trust, now - at)(qty)
end

function D.siteChance(key, price, qty, now, queue, selling)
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
    selling = selling or F.Market.MAX_LISTING_HOURS
    local slots = D.siteChanceCache[source]
    if not slots then
        slots = {}
        D.siteChanceCache[source] = slots
    end
    -- Each listing time has its own forecast even at the same price.
    local slot = price + selling / 1024
    local hit = slots[slot]
    local reuse = kept(hit, now, price)
        and hit.rate == rate
        and hit.hours == hours
        and sameQueue(hit, h, qty, trust, now, queue, selling)
    if F.Log.dev() then
        F.Log.cache("site", reuse, nil, hit and now - hit.at)
    end
    if not reuse then
        local saleChance
        if forecast then
            saleChance = forecastChance(source, h, rate, price, qty, now, siteAt, trust, queue, selling)
        else
            saleChance = F.Market.rateSaleChance(h, rate, hours, price, qty, now, siteAt, trust, queue, nil, selling)
        end
        hit = queueEntry(h, qty, trust, now, nil, queue, selling)
        hit.saleChance = saleChance
        hit.rate, hit.hours = rate, hours
        slots[slot] = hit
    end
    return hit.saleChance
end

-- Est./day and Sale chance of an item at another auction house than the one in use (Between houses sells
-- where it does not buy): that house's own sales first, its site rate when it has none. Returns
-- perDay, saleChance, site (true when the site's figure stands in); nil, nil without either.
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
-- Sale chance at that house from its site figures: the forecast, or the rate behind the lots known (siteLeast).
local function awayChance(q, h, rate, hours, price, now, at, forecast, qty)
    if forecast then
        return forecastChance(q, h, rate, price, qty, now, at, nil, nil, F.Market.MAX_LISTING_HOURS)
    end
    return F.Market.rateSaleChance(h, rate, hours, price, qty, now, at)
end
function D.houseSales(scope, key, price, now, qty)
    qty = qty or 1
    if not scope or not key or not U.finite(price) or price <= 0 then
        return nil
    end
    now = now or clock()
    local market = F.db.markets and F.db.markets[scope]
    local h = market and market.history and market.history[key]
    if type(h) ~= "table" then
        local rate, at, hours, forecast, source = importedRate(key, h, price, now, market and market.history, scope)
        if forecast then
            return rate, awayChance(source, nil, rate, hours, price, now, at, forecast, qty), true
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
        and hit.qty == qty
        and hit.selling == F.Market.MAX_LISTING_HOURS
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
        return hit.perDay, hit.saleChance, hit.site
    end
    local sale = F.Market.saleability(h, price, now)
    local community, at, hours, forecast, source = importedRate(key, h, price, now, market.history, scope)
    local perDay = sale.known and U.finite(sale.perDay) and sale.perDay or nil
    local site = not perDay and community ~= nil
    perDay = perDay or community
    local saleChance = F.Market.saleChance(h, price, qty, now, nil, nil, nil, community)
    if not U.finite(saleChance) and sale.daily then
        saleChance = F.Market.rateSaleChance(h, perDay, sale.hours, price, qty, now, sale.at)
    end
    if not U.finite(saleChance) and community then
        saleChance = awayChance(source, h, community, hours, price, now, at, forecast, qty)
        site = site or U.finite(saleChance)
    end
    saleChance = U.finite(saleChance) and saleChance or nil
    byPrice[price] = {
        at = now,
        version = rev,
        qty = qty,
        selling = F.Market.MAX_LISTING_HOURS,
        perDay = perDay,
        saleChance = saleChance,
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
    return perDay, saleChance, site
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

-- Forgets every Sale chance and estimate worked out so far (D.clear).
function D.clearEstimates()
    D.chanceCache = {}
    D.itemPeerCache, D.churnCache = {}, {}
    estimates = nil
    D.chanceItems = 0
end

-- The deal's Sale chance, or the one of the item's other endings when it has none (approx = true).
function D.dealSaleChance(d, now)
    if d and d.info then
        if not d.saleChanceOf then
            return nil, false
        end
        return d.saleChanceOf(now)
    end
    if d and d.mode == "disenchant" then
        local last, c = F.Scan.last, d.forecast
        local scope = d.scope or D.scope or F.Engine.scope()
        if not (last and last.scope == scope and last.saleBooks) then
            return F.Disenchant.saleChance(d.id, d.qty)
        end
        if
            c
            and c.at == last.at
            and c.scope == scope
            and c.key == d.key
            and c.qty == d.qty
            and c.price == d.exit
            and c.hours == F.Market.MAX_LISTING_HOURS
        then
            return d.saleChance, c.approx or false
        end
        local p, approximate = F.Disenchant.saleChance(d.id, d.qty, nil, last.saleBooks)
        F.Market.setSaleChance(d, p, nil, approximate, d.qty, { at = last.at, scope = scope, key = d.key })
        return p, approximate
    end
    if d and d.mode == "vendor" then
        return 1, false
    end
    -- A rare ending has no sales of its own to count, and the other endings' say nothing of a lone auction.
    if d and d.siblingPrice then
        return F.Market.ENDING_CHANCE, true
    end
    if
        not d
        or (d.mode ~= "flip" and d.mode ~= "median")
        or not d.key
        or not U.finite(d.exit)
        or d.exit <= 0
        or not U.finite(d.qty or 1)
        or (d.qty or 1) < 1
    then
        return nil, false
    end
    local qty = D.sellQty(d)
    local M, last, c = F.Market, F.Scan.last, d.forecast
    local scope = d.scope or D.scope or F.Engine.scope()
    local item = last and last.scope == scope and last.saleBooks and last.saleBooks[d.key]
    local selling = M.dealHours(d)
    local peak = d.peak and d.long and d.exit >= d.long * M.PEAK_HIGH
    local p, approx, parts
    if item then
        if d.saleChance and M.sameForecast(c, item, d.exit, qty, d.qty, peak, selling) then
            return d.saleChance, c.approx or false, d.chanceParts
        end
        local ahead
        p, parts, ahead, approx = M.saleFromScan(item, d.exit, qty, d.qty or 0, peak, selling)
        if not p and ahead then
            -- The scan had no sales of it: what Est./day goes by, from the site or similar items.
            p, approx, parts = D.saleChanceOf(d.key, d.exit, qty, now, { ahead = ahead }, selling)
            if D.estimatesDue() then
                return p, approx, parts -- the items it leans on are still being read
            end
        end
    elseif c and c.at then
        -- A retained row can outlive its snapshot. A price search cannot
        -- recreate a missing queue or move a forecast between auction houses.
        if
            c.scope == scope
            and c.key == d.key
            and c.price == d.exit
            and c.qty == qty
            and c.bought == d.qty
            and c.hours == selling
            and c.peak == (peak or nil)
            and (not last or last.scope == scope and (last.at == c.at or last.unread and last.unread[d.id]))
        then
            return d.saleChance, c.approx or false, d.chanceParts
        end
        d.ev, d.saleChance, d.chanceParts = nil, nil, nil
        return nil, false
    elseif last and last.saleBooks and last.scope == scope and not d.review then
        return nil, false
    elseif
        c
        and c.price == d.exit
        and c.qty == qty
        and c.bought == d.qty
        and c.hours == selling
        and c.peak == (peak or nil)
        and d.saleChance
        and not c.live
        and not (last and last.saleBooks)
    then
        return d.saleChance, c.approx or false, d.chanceParts
    else
        local history = F.Data.market(F.db, scope).history[d.key]
        local below = M.listedBelow(history, d.exit, now or clock())
        p, approx, parts =
            D.saleChanceOf(d.key, d.exit, qty, now, { ahead = math.max(0, below - (d.qty or 0)) }, selling)
    end
    if p and peak then
        p = p * M.PEAK_CHANCE
    end
    -- A temporary row without a scan uses the time-limited estimate cache.
    -- Reading it must not convert a preview into a ranked offer.
    if item or c then
        M.setSaleChance(d, p, parts, approx, qty, item, peak)
        if not item then
            d.forecast.live = true
        end
        d.ev = p and M.dealExpected(d, p)
    end
    return p, approx or false, parts
end
