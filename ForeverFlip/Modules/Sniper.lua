-- Fast sniper. A browse query with an empty search returns every item of the auction house with
-- its lowest price (7718 items in 8.5 seconds over 16 requests, seen on WoW Forever); a key query
-- (SearchForItemKeys) returns the same for up to 100 chosen items in one request. Items whose
-- lowest price may be a deal become candidates; each candidate is then read with an exact search
-- and evaluated with the full deal rules (F.Deals) before anything can be bought.
--
-- One round: the whole house page by page, then a pause. During the pause, the hot items of the
-- last scan and the shopping list are re-read in batches of 100 keys. Exact checks of candidates
-- come first: no browse request is sent while candidates wait.
local F = ForeverFlip
local U = F.Util
local S = {}
F.Sniper = S

S.PAUSE = 2.5 -- seconds between two rounds of the whole house
S.KEYS = 100 -- items per key query
S.TIMEOUT = 10 -- seconds without an answer before a query is given up
S.CHECK_WAIT = 10 -- seconds the next page of a round waits for the checks of what it found
S.BETWEEN = 30 -- seconds of checks between two rounds, before the next one starts anyway
S.REJUDGE = 120 -- seconds before an unchanged lowest price is judged again
S.OTHERS_KEPT = 600 -- seconds an exit by the site's sales or of a market reset is kept (otherExits)
S.BUDGET = 3 -- milliseconds of browse rows read per frame
S.PER_FRAME = 300 -- browse rows read per frame where the game has no profiler to time them

-- Browses other addons (or the player) send are read too, but only their new rows, a few per
-- frame: re-reading every row at each page froze the game while another addon browsed the whole
-- house (ForeverForge Auction 2.1.14 fixed the same freeze). A frame is bounded by time, not rows:
-- a row of gear is judged for every known ending of its item ID, and 300 such rows took 35 ms.
S.backlog, S.backlogAt, S.outsideRead = {}, 1, 0

S.candidates = {} -- keys waiting for an exact check, best first: { key, score }
S.KEPT = 200 -- how many of them wait at most
-- And while a quick scan reads the house: siftQuick drops the finds the filters hide only after that,
-- and with 200 places those, often the best by return, left none for the finds the pages show.
S.QUICK_KEPT = 1000
S.judged = {} -- key -> { price, at } of the last judgement
S.rounds, S.items, S.found = 0, 0, 0

-- Only runtime rows use these schemas. The tooltip keeps its named fields
-- and the read loop updates dense numeric slots without allocating a row.
local function columns(fields)
    return {
        __index = function(row, name)
            local slot = fields[name]
            if slot then
                return rawget(row, slot)
            end
        end,
        __newindex = function(row, name, value)
            rawset(row, fields[name] or name, value)
        end,
    }
end
local liveLow = columns({ price = 1, qty = 2, at = 3, own = 4 })
local judged = columns({ price = 1, at = 2 })
local candidateRow = columns({ key = 1, score = 2, sifted = 3 })

local function now()
    return GetTime and GetTime() or F.Engine.clock()
end

function S.supported()
    return F.AH.canBrowse()
end

-- Quick scan: one round of the whole house asked by the player, the way TSM scans (a browse gives
-- every item's lowest price in about 16 requests, against one full scan per 15 minutes). It runs
-- with the sniper off: its candidates get the same exact check before anything can be bought, and
-- it ends once the round is read and they are checked. { at, items, found, done, sift } while it
-- runs (sift: candidates wait for siftQuick).
S.quick = nil
S.quickGeneration = 0
S.QUICK_MAX = 180 -- seconds a quick scan may take before it is given up
S.KIND_WAIT = 3 -- extra seconds for uncached item keys after the last page is read
-- Lowest prices the browse rounds read, by item ID, for the house in `scope`:
-- { price, qty, at, own } (own: the lowest may be the player's own lot). Kept for the session.
S.lows = { scope = nil }

-- Running: the sniper is on (or a quick scan runs) and the game offers browse queries.
function S.active()
    return F.db and (F.db.settings.sniper or S.quick ~= nil) and S.supported() or false
end

-- A quick scan can start: the game offers browse queries, the auction house is open, and no full
-- scan runs. With the sniper on too: the quick scan then reads one whole round of its own and lists
-- what it finds, which the sniper's rounds do not (it only checks its candidates).
function S.canQuick()
    return F.db ~= nil
        and S.supported()
        and F.AH.isOpen()
        and not S.quick
        and not F.Scan.busy()
        and not F.Scan.rebuilding()
end

function S.startQuick()
    if not S.canQuick() then
        return false
    end
    -- A round of the sniper already under way began before the quick scan: the quick scan's own
    -- round is the next one, sent right after it (S.onResults).
    S.quickGeneration = S.quickGeneration + 1
    S.quick = {
        at = now(),
        items = S.items,
        found = S.found,
        after = S.query,
        generation = S.quickGeneration,
        scope = F.Engine.scope(),
        confirmed = {},
    }
    -- Deals check candidates for the house of its list; with no saved scan here there is none
    -- yet, and the candidates would wait until the quick scan gave up.
    if not F.Deals.scope then
        F.Deals.replace({}, F.Engine.scope())
    end
    S.nextRound = 0
    F.Engine.changed()
    return true
end

-- The quick scan running: items read and candidates found so far, or nil; once the house is read,
-- also the candidates still waiting for their exact check (only the best S.KEPT are kept).
function S.quickProgress()
    local q = S.quick
    if not q then
        return nil
    end
    return S.items - q.items, S.found - q.found, q.done and not q.sift and #S.candidates or nil
end

-- Only an exact answer can replace the saved low. An empty answer means the item
-- disappeared. A late reply still verifies its deal but belongs to the old round.
function S.verifyCandidate()
    local q = S.quick
    local verify = F.Deals.verifyCallback
    if not q then
        return verify
    end
    return function(key, rows, complete)
        if q.confirmed and rows and complete and q.scope == F.Engine.scope() then
            local low = rows[1] and rows[1].unit
            if not rows[1] or U.finite(low) and low > 0 then
                q.confirmed[key] = { low = low, at = F.Engine.clock() }
                -- The quick round can finish before its exact check returns. Keep that
                -- confirmation useful instead of dropping it with S.quick.
                if q ~= S.quick then
                    F.Analytics.onQuickConfirmed(q.scope, { [key] = q.confirmed[key] })
                end
            end
        end
        return verify(key, rows, complete)
    end
end

local function endQuick(message)
    local q = S.quick
    if not q then
        return
    end
    S.quick = nil
    S.lastQuick = { at = F.Engine.clock(), items = S.items - q.items, found = S.found - q.found }
    if not F.db.settings.sniper then
        if S.inFlight() then
            F.AH.foreignAt = F.Engine.clock()
        end
        for _, c in ipairs(S.candidates) do
            S.judged[c.key] = nil
        end
        S.backlog, S.backlogAt = {}, 1
        S.backlogContext = nil
        F.AH.releaseQuery(S.query)
        S.query, S.candidates = nil, {}
    end
    S.keepBest()
    if q.confirmed and next(q.confirmed) then
        F.Analytics.onQuickConfirmed(q.scope, q.confirmed)
    end
    F.Engine.notify(message)
end

-- The player stops the quick scan (the scan button reads Stop quick scan while it runs). What
-- it read is kept.
function S.stopQuick()
    if not S.quick then
        return false
    end
    endQuick("quick_stopped")
    return true
end

-- The lowest price the last browse read for an item of this house, or nil: { price, qty, at, own }.
function S.low(id)
    local lows = S.lows
    if lows.scope ~= F.Engine.scope() then
        return nil
    end
    return lows[id]
end

-- Gear keys by item ID: one item ID covers several endings, told apart only by the exact search.
local gear
-- An ending got its name since the index was built: only the keys of that item are looked up again.
local function indexLearned(index)
    local ids = index and not index.pending and U.learnedSince(index.itemRevision)
    if not ids or not ids[1] then
        return
    end
    local byId = F.Data.keysOf(index.history).byId
    for _, id in ipairs(ids) do
        local keys, known = {}, byId[id]
        for _, key in ipairs(type(known) == "string" and { known } or known or {}) do
            if key:find("^g:%d+:") and index.history[key] then
                keys[#keys + 1] = key
            end
        end
        index.keys[id], index.checked[id] = keys[1] and keys, nil
    end
    index.itemRevision = U.itemRevision
end
local function indexGear(ctx, deadline)
    local last = F.Scan.last
    local scope, history = ctx.scope, ctx.history
    local at = last and last.at
    local shared = F.Share and F.Share.received and F.Share.received[1]
    local importing = F.Raw and F.Raw.job ~= nil
    local market = F.db.markets[scope]
    if not market or market.history ~= history then
        market = { history = history }
    end
    indexLearned(gear)
    local hit = F.Data.sameMarket(gear, scope, market)
        and at == gear.at
        and shared == gear.shared
        and importing == gear.importing
    if F.Log.dev() then
        F.Log.cache("quick-gear", hit, gear and gear.size, gear and F.Engine.clock() - gear.created)
    end
    if not hit then
        local pending = {}
        for key in pairs(history) do
            pending[#pending + 1] = key
        end
        gear = F.Data.stampMarket({
            at = at,
            created = F.Engine.clock(),
            size = #pending,
            shared = shared,
            importing = importing,
            pending = pending,
            cursor = 1,
            keys = {},
            checked = {},
        }, scope, market)
    end
    local pending = gear.pending
    if pending then
        for i = gear.cursor, #pending do
            local key = pending[i]
            local id = type(key) == "string" and tonumber(key:match("^g:(%d+):"))
            if id and history[key] then
                local keys = gear.keys[id] or {}
                keys[#keys + 1] = key
                gear.keys[id] = keys
            end
            if deadline and i % 128 == 0 and debugprofilestop() >= deadline then
                gear.cursor = i + 1
                return false
            end
        end
        gear.pending = nil
    end
    ctx.gear = gear
    return true
end

local function readContext()
    local scope = F.Engine.scope()
    return { history = F.Data.market(F.db, scope).history, scope = scope }
end

function S.gearFor(id, ctx)
    ctx = ctx or readContext()
    if not ctx.gear then
        indexGear(ctx)
    end
    local index = ctx.gear
    local keys = index.keys[id]
    if keys and not index.checked[id] then
        -- Filter in place. `table.remove` shifts every following ending and becomes quadratic
        -- for an item with many learned variants, which is common after a long-lived scan cache.
        local kept = 0
        for i = 1, #keys do
            local key = keys[i]
            if not U.otherLanguage(key) then
                kept = kept + 1
                keys[kept] = key
            end
        end
        for i = kept + 1, #keys do
            keys[i] = nil
        end
        if kept == 0 then
            index.keys[id] = nil
            return nil
        end
        index.checked[id] = true
    end
    return keys
end

-- The part of a threshold that comes from the item's history alone: the exit price and whether enough
-- units a day sell there (resaleMinSales). The exit is the deals' own (Market.postPrice without a lot to
-- undercut: the usual price, at most what buyers paid); where too little sells there, the typical sale price,
-- which a deal tries too. With the typical price alone the sniper passed over lots a full scan
-- listed as deals. Every browse row asked
-- for it again (at every known ending, for gear) though it changes only with the history: kept per
-- history entry until a full scan writes a new h.scan or moves h.sales.at or h.flow.at, a shared
-- scan writes a new h.shared, or the sales model reset drops them. Weak keys: an entry goes with
-- its history (another house, an item pruned). The vendor price, deposit, cut, settings, the
-- disenchant value and the shopping price change without the history (item data that loads, a
-- merchant seen): they are read at every row.
local function newExitCache()
    return setmetatable({}, { __mode = "k" })
end

local exits = newExitCache()

function S.invalidateHistory(h)
    if type(h) == "table" then
        exits[h] = nil
    end
end
-- Read in place (Data.reading): a gear row asks for every ending of the item, and the records read
-- back for it stayed unpacked as long as the sniper ran (27,000 of 34,000 items at one logout, and
-- 11 seconds of /reload to pack them).
local function computeExit(h, minSales, siteDemand)
    local exit, sells = nil, false
    local market = F.Market.usual(h)
    if U.finite(market) and market > 0 then
        local function sellsAt(price)
            local d = F.Market.saleability(h, price, F.Engine.clock())
            if siteDemand then
                d = F.Market.leadingDemand(siteDemand(price), d.pairs)
                return d and d.perDay >= minSales
            end
            return d.known and d.perDay >= minSales
        end
        exit = U.stepDown(math.min(market, F.Market.saleCap(h) or market))
        sells = sellsAt(exit)
        if not sells then
            exit = U.stepDown(F.Market.salePrice(h) or market)
            sells = sellsAt(exit)
        end
    end
    return exit, sells
end
-- Kept against what the record holds without reading it back: its last scan, and its other tables
-- as their packed text (h.z) or, once read back, as those tables.
-- The cache entry of `h` while its history is unchanged (its last scan, its other tables as packed
-- text or read back, the times its sales and flow were measured), a new one otherwise.
local function entryOf(h)
    local scan, z, wz, sz = rawget(h, "scan"), rawget(h, "z"), rawget(h, "wz"), rawget(h, "sz")
    local cz = rawget(h, "cz")
    local shared, sales, flow = rawget(h, "shared"), rawget(h, "sales"), rawget(h, "flow")
    local salesAt = type(sales) == "table" and sales.at or nil
    local flowAt = type(flow) == "table" and flow.at or nil
    local c = exits[h]
    if
        c
        and c[1] == scan
        and c[2] == shared
        and c[3] == sales
        and c[4] == flow
        and c[5] == salesAt
        and c[6] == flowAt
        and c[9] == z
        and c[10] == wz
        and c[11] == sz
        and c[12] == cz
    then
        return c
    end
    c = { scan, shared, sales, flow, salesAt, flowAt, nil, nil, z, wz, sz, cz }
    exits[h] = c
    return c
end
local function exitOf(h)
    local c, minSales = entryOf(h), F.Market.check(F.db.settings, "resaleMinSales")
    if c.exit ~= minSales then
        -- Keep packed histories packed while deriving the cached numeric threshold. The cache stores
        -- only the result and the raw change markers, so there is no reason to expand an item for
        -- the lifetime of the sniper session.
        c[7], c[8] = F.Data.reading(computeExit, h, minSales)
        c.exit = minSales
    end
    return c[7], c[8]
end

-- The other prices a full scan lists a deal at: a resale by the site's sales where the player's own scans
-- have none or fewer (Market.leadingDemand), and the relist price of a market reset. By the own sales alone
-- the sniper passed over every such lot, and it was on Resale and Market reset only after a full scan.
local function computeOthers(h, key, s, sells, reset)
    local t = F.Engine.clock()
    local function siteDemand(price)
        return F.Deals.siteDemand(key, h, price, t)
    end
    local exit, siteSells
    if not sells then
        exit, siteSells = computeExit(h, F.Market.check(s, "resaleMinSales"), siteDemand)
    end
    return siteSells and exit or nil, reset and F.Market.resetExit(h, t, s, siteDemand) or nil
end

-- Kept as exitOf keeps its own, and also until the site's data or a setting behind them changes. Sales
-- and daily prices age without a change, so they are worked out again after S.OTHERS_KEPT.
local OTHER_CHECKS = { "resaleMinSales", "resetDays", "capPaid", "capSources" }
local function otherExits(h, key, s)
    local _, sells = exitOf(h)
    local c, t = entryOf(h), F.Engine.clock()
    local reset = not F.Deals.medianOff()
    local market = F.db.markets[F.Engine.scope()]
    local siteAt = market and market.siteAt
    local o = c.others
    local same = o and t - o.at < S.OTHERS_KEPT and o.reset == reset and o.siteAt == siteAt
    for i = 1, same and #OTHER_CHECKS or 0 do
        same = same and o[i] == F.Market.check(s, OTHER_CHECKS[i])
    end
    if not same then
        o = o or {}
        o.at, o.reset, o.siteAt = t, reset, siteAt
        for i, name in ipairs(OTHER_CHECKS) do
            o[i] = F.Market.check(s, name)
        end
        o.resale, o.relist = F.Data.reading(computeOthers, h, key, s, sells, reset)
        c.others = o
    end
    return o.resale, o.relist
end

-- The most an exit can be (computeExit never sells above the usual price or the sales' median, and a
-- market reset never above the usual price of the last days),
-- after the cut and before the deposit, as the most a deal may cost per unit. A browse row above it
-- can hold no resale deal, so its sell-through is not worked out: that walked the item's daily
-- rows for every known ending of a gear row, 1.8 ms and 34 KB a row, and a quick scan of 14,000
-- items ran past its three minutes. False when the item has no price to sell at.
local function exitCeiling(h, settings)
    local c = entryOf(h)
    local _, roi = F.Market.resaleFloors(settings)
    local reset = not F.Deals.medianOff()
    if c.ceiling == nil or c.roi ~= roi or c.reset ~= reset then
        local market = F.Market.usual(h)
        local top = math.max(U.finite(market) and market or 0, F.Market.salePrice(h) or 0)
        if reset then
            top = math.max(top, (F.Market.usualTarget(h, F.Engine.clock())) or 0)
        end
        c.ceiling = top > 0 and F.Market.maxBuy(F.Market.net(top, 1), "auction", settings, true) or false
        c.roi, c.reset = roi, reset -- the settings the ceiling holds (Market.maxBuy per unit)
    end
    return c.ceiling
end

local function auctionLimit(h, id, kind, key, settings, price)
    if price then
        local ceiling = exitCeiling(h, settings)
        if not ceiling or price > ceiling then
            return nil
        end
    end
    local exit, sells = exitOf(h)
    local resale, relist = otherExits(h, key, settings)
    exit = math.max(sells and exit or 0, resale or 0, relist or 0)
    if exit > 0 then
        return F.Market.maxBuy(F.Market.unitNet(id, kind, key, exit), "auction", settings, true)
    end
end

local function itemLimit(id, kind, s)
    local vendor = F.AH.vendorPrice(id)
    local limit = vendor and F.Market.maxBuy(vendor, "vendor", s) or 0
    if kind == "gear" and F.Disenchant.active() then
        local value = F.Disenchant.value(id)
        if value then
            limit = math.max(limit, F.Market.maxBuy(value, "disenchant", s) or 0)
        end
    end
    return limit
end

-- The highest lowest-price at which an item can still hold a deal; nil when it cannot.
-- With `price` (a browse row's), nil also when no resale at that price can hold a deal.
function S.threshold(key, id, history, ctx, price)
    local item = not ctx and U.parseKey(key)
    local kind = ctx and ctx.kind or item and item.kind
    local s = F.db.settings
    local limit = ctx and ctx.limit
    if not limit then
        limit = itemLimit(id, kind, s)
        if ctx then
            ctx.limit = limit
        end
    end
    local h = history[key]
    if type(h) == "table" then
        local buy = F.Data.reading(auctionLimit, h, id, kind, key, s, price)
        limit = math.max(limit, buy or 0)
    end
    -- What the player buys the item up to: the shopping list, a buy-out order, a trip or a site plan.
    local wanted = F.Shopping and F.Shopping.entry(key)
    if wanted then
        limit = math.max(limit, wanted.max or 0)
    end
    if limit > 0 then
        return limit
    end
end

local function removeCandidate(i)
    local queue = S.candidates
    local c = table.remove(queue, i)
    if queue.byKey then
        queue.byKey[c.key] = nil
    end
    return c.key
end

-- The player ignored the item: its waiting check would only cost a request.
function S.forget(key)
    for i, c in ipairs(S.candidates) do
        if c.key == key then
            removeCandidate(i)
            return
        end
    end
end

-- Drops what waits past S.KEPT. It may be judged again by the next round.
function S.keepBest()
    for i = #S.candidates, S.KEPT + 1, -1 do
        S.judged[removeCandidate(i)] = nil
    end
end

-- `sifted`: it was already found worth its check (siftQuick).
local function enqueue(key, score, sifted)
    local queue, quick = S.candidates, S.quick
    local most = quick and (not quick.done or quick.sift) and S.QUICK_KEPT or S.KEPT
    if #queue >= most and score <= queue[#queue].score then
        return
    end
    if not queue.byKey then
        queue.byKey = {}
        for _, c in ipairs(queue) do
            queue.byKey[c.key] = c
        end
    end
    local old = queue.byKey[key]
    if old then
        if score <= old.score then
            return
        end
        for i, c in ipairs(queue) do
            if c == old then
                table.remove(queue, i)
                break
            end
        end
    elseif #queue >= most then
        removeCandidate(#queue)
    end
    local lo, hi = 1, #queue + 1
    while lo < hi do
        local mid = math.floor((lo + hi) / 2)
        if score > queue[mid].score then
            hi = mid
        else
            lo = mid + 1
        end
    end
    local candidate = old or setmetatable({ key, score, sifted }, candidateRow)
    if old then
        candidate.score = score
    elseif quick and quick.done and not sifted then
        quick.sift = true -- its kind loaded after the last page
    end
    queue.byKey[key] = candidate
    table.insert(queue, lo, candidate)
end

-- The switch of each item class (Enum.ItemClass); weapons and armor have theirs, the rest is "other".
local KINDS = {
    [0] = "sniperNoConsumables",
    [3] = "sniperNoMaterials", -- gems
    [5] = "sniperNoMaterials", -- reagents
    [6] = "sniperNoConsumables", -- ammunition
    [7] = "sniperNoMaterials",
    [8] = "sniperNoConsumables", -- item enhancements
    [9] = "sniperNoRecipes",
}

-- The price and unit limits as numbers. Read once for the rows of one search.
local function limits(s)
    local wallet = F.Engine.wallet()
    local units = tonumber(s.sniperMinUnits) or 0
    return {
        min = F.Market.goldLimit(s, "sniperMinPrice", wallet),
        max = F.Market.goldLimit(s, "sniperMaxPrice", wallet),
        units = units > 0 and units or nil,
        ofStack = F.Market.unit(s, "sniperMinUnits") == "percent",
    }
end

-- Whether the player switched off any kind of item, and whether the kind of this one is (Settings, Buying).
-- F.Deals.listsKind asks it for the pages of Deals.
function S.skipsKinds()
    local s = F.db.settings
    return s.sniperNoGear or s.sniperNoMaterials or s.sniperNoConsumables or s.sniperNoRecipes or s.sniperNoOther
end
function S.skipsKind(key, id)
    local s = F.db.settings
    if key:sub(1, 2) == "g:" then
        return s.sniperNoGear
    elseif not S.skipsKinds() then
        return false
    end
    local class = F.Compat.itemClass(id)
    if class == 2 or class == 4 then
        return s.sniperNoGear
    end
    return class and s[KINDS[class] or "sniperNoOther"]
end

-- What the player asked the sniper and the quick scan to leave out (Settings, Scanning): `price` of a
-- unit and `qty`, the units on sale, are judged when known. What the shopping list or a buy-out order
-- names is still looked for.
local function skipped(key, id, price, qty, l)
    local out = price and (l.min and price < l.min or l.max and price > l.max)
    if not out and qty and l.units and key:sub(1, 2) == "c:" then
        out = qty < (l.ofStack and l.units * (tonumber((select(8, U.itemInfo(id)))) or 1) or l.units)
    end
    out = out or S.skipsKind(key, id)
    return out and not (F.Shopping and F.Shopping.entry(key)) or false
end

-- What already waits for its check when a limit is set.
function S.dropSkipped()
    local l = limits(F.db.settings)
    for i = #S.candidates, 1, -1 do
        local key = S.candidates[i].key
        local item, seen = U.parseKey(key), S.judged[key]
        local low = item and S.lows[item.id]
        if item and skipped(key, item.id, seen and seen.price, low and low.qty, l) then
            removeCandidate(i)
        end
    end
end

-- Whether a find of a quick scan is worth an exact check: only when a page of Deals shows it with the
-- filters of now. The server lets one check through in about 1.2 seconds, so the 163 finds of one scan
-- took over three minutes, and most of them were below Minimum sale chance or over Maximum deal cost.
-- A find left out stays listed as Quick, and choosing it or Check all checks it.
local function worthChecking(key, t, rules)
    if F.Shopping.entry(key) or F.Engine.screen().selected == key then
        return true
    end
    local d = F.Deals.get(key, "all")
    if d then
        return F.DealAll.onSomePage(d, t, rules)
    end
    -- One unit made no deal, and only the check says how many more there are at this price. What a
    -- merchant or the disenchant value pays for has no Sale chance to ask.
    local item, seen = U.parseKey(key), S.judged[key]
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    if not item or not seen or type(h) ~= "table" or seen.price <= itemLimit(item.id, item.kind, F.db.settings) then
        return true
    end
    local exit, sells = exitOf(h)
    local resale, relist = otherExits(h, key, F.db.settings)
    if not (sells or resale or relist) then
        return true
    end
    local function shown(price)
        return F.DealAll.resaleOnPage(key, price, seen.price, t, rules)
    end
    return sells and shown(exit) or resale and shown(resale) or relist and shown(relist) or false
end

-- Takes the finds not worth a check out of the queue, once the house is read and as many a frame as
-- S.BUDGET allows. What it takes out may be judged again by the next scan.
local function siftQuick(quick)
    local deadline = debugprofilestop and debugprofilestop() + F.Engine.workSlice(S.BUDGET)
    local t, rules = F.Engine.clock(), F.DealAll.rules({}, "all")
    for i = #S.candidates, 1, -1 do
        local c = S.candidates[i]
        if not c.sifted then
            if worthChecking(c.key, t, rules) then
                c.sifted = true
            else
                S.judged[removeCandidate(i)] = nil
            end
            if deadline and debugprofilestop() >= deadline then
                return
            end
        end
    end
    quick.sift = false
    S.keepBest()
    F.Engine.changed()
end

-- Judges one lowest price. Also used for prices the player's own browsing shows. `isGear`: one key
-- of several endings priced by one browse row; readRow lists and counts them together.
function S.judge(key, id, price, history, isGear, ctx)
    if F.Shopping and F.Shopping.blocked(key) then
        return false
    end
    local l = ctx and ctx.limits or limits(F.db.settings)
    if ctx then
        ctx.limits = l
    end
    if skipped(key, id, price, ctx and ctx.qty, l) then
        return false
    end
    local seen = S.judged[key]
    local t = ctx and ctx.at or F.Engine.clock()
    if seen and price >= seen.price and t - seen.at < S.REJUDGE then
        return false
    end
    local limit = S.threshold(key, id, history, ctx, price)
    if not limit or price > limit then
        return false
    end
    -- A deal checked in the last D.FRESH seconds keeps its "ready" for that long: the next browse
    -- round queued it again after a minute, and the list showed it queued and checking all the
    -- time. A lower price than the deal's own is news and is checked at once.
    local d = F.Deals.get(key)
    if d and d.verified and t - d.verified < F.Deals.FRESH and price >= (d.maxUnit or 0) then
        return false
    end
    if seen then
        seen.price, seen.at = price, t
    else
        S.judged[key] = setmetatable({ price, t }, judged)
    end
    local score = (limit - price) / limit
    if isGear then
        enqueue(key, score)
        return true
    end
    -- A quick scan lists its find in Deals at once; the finds that already make a deal are
    -- checked first once the house is read. The player's own lot can be the one with this price: such
    -- a find is listed by its check.
    local listed = S.quick ~= nil and not (ctx and ctx.own) and F.Deals.addFound(key, price, t)
    enqueue(key, score + (listed and 1 or 0))
    S.found = S.found + 1
    return true
end

-- The endings of one piece of gear that one browse row priced (S.judge with `gear`): one find, one
-- row in Deals, its listed ending checked first. `exact`: the row named its ending (rowKeys).
local function judgeGear(keys, id, price, ctx, exact)
    local hits
    for _, key in ipairs(keys) do
        if S.judge(key, id, price, ctx.history, true, ctx) then
            hits = hits or {}
            hits[#hits + 1] = key
        end
    end
    if not hits then
        return
    end
    S.found = S.found + 1
    if S.quick == nil or ctx.own then
        return
    end
    -- Without a named ending the price is this exact item's only when the one key known is the item
    -- without an ending.
    local anyEnding = false
    if not exact then
        local base = U.itemInfo(id)
        local item = #keys == 1 and U.parseKey(keys[1])
        anyEnding = not (item and base and item.name == U.keyName(base))
    end
    local listed = F.Deals.addFound(hits, price, ctx.at, anyEnding)
    if anyEnding then
        for _, key in ipairs(hits) do
            enqueue(key, 1) -- checked first: only the check says what the lot is
        end
    elseif listed then
        enqueue(listed, 1)
    end
end

local function listed(keys, key)
    for _, k in ipairs(keys or {}) do
        if k == key then
            return true
        end
    end
    return false
end

-- Keys the player looks for at a price of their own: the shopping list's, those of buy-out orders and
-- what is left to buy on a trip.
local function wantedKeys()
    if not F.Shopping then
        return {}
    end
    local keys = F.Shopping.keys()
    for key in pairs(F.Shopping.orders or {}) do
        keys[#keys + 1] = key
    end
    for _, key in ipairs(F.Transfer.wanted()) do
        keys[#keys + 1] = key
    end
    return keys
end

-- Gear keys of the shopping list and of buy-out orders by item ID, those the history does not list
-- (gearFor): an ending no full scan has seen yet is in no history, and its lots, read by every
-- key query of the shopping list, were never judged (a plain item on the list is).
local function shoppingGear(ctx)
    local out = {}
    for _, key in ipairs(wantedKeys()) do
        local item = U.parseKey(key)
        if item and item.kind == "gear" then
            local known = S.gearFor(item.id, ctx)
            if not listed(known, key) and not listed(out[item.id], key) then
                if not out[item.id] then
                    out[item.id] = {}
                    for i, existing in ipairs(known or {}) do
                        out[item.id][i] = existing
                    end
                end
                table.insert(out[item.id], key)
            end
        end
    end
    return out
end

-- The keys a browse row of gear can hold, and whether the row says which. The game answers one row
-- per version and its item key carries the number of the ending: the price is that ending's alone.
-- Judged against every known ending of the item, one row read back up to 74 histories (138 ms and
-- 24 MB in one frame), and a dear ending made a find of a cheap one's price. Every known ending
-- only when the row has no number, or one this client has no name for yet.
local function rowKeys(r, ctx)
    local wanted = ctx.shopping[r.id]
    local suffix, level = r.itemKey and r.itemKey.itemSuffix, F.AH.levelOf(r.itemKey)
    if level then
        -- A rule for every level of the piece is found from this level's key (Shopping.entry).
        return { U.levelKey(r.id, level) }, true
    end
    local name = suffix and suffix ~= 0 and U.endingName(r.id, suffix)
    if not name then
        return wanted or S.gearFor(r.id, ctx), false
    end
    local keys = { U.key("gear", r.id, name) }
    for _, key in ipairs(wanted or {}) do
        -- An entry of the shopping list written by name before the number was known.
        if key ~= keys[1] and U.currentKey(key) == keys[1] then
            keys[#keys + 1] = key
        end
    end
    return keys, true
end

-- Several gear versions can share an ID and a price. Keep ordinary item IDs numeric.
local function browseKey(row)
    local k = row.itemKey
    if k then
        local level, suffix, species = k.itemLevel or 0, k.itemSuffix or 0, k.battlePetSpeciesID or 0
        if level ~= 0 or suffix ~= 0 or species ~= 0 then
            return row.id .. ":" .. level .. ":" .. suffix .. ":" .. species
        end
    end
    return row.id
end

-- The item and auction key can arrive in either order. The event only schedules work.
-- Recheck the kind under the normal frame budget and keep waiting if it is still missing.
function S.itemReady(id, ok)
    local quick = S.quick
    local pending = quick and quick.pending
    local versions = pending and pending[id]
    if ok and versions then
        for _, row in pairs(versions) do
            if row.generation == quick.generation and not row.queued then
                row.queued = true
                S.backlog[#S.backlog + 1] = row
            end
        end
    end
end

-- One lowest price of a browse or key query: { id, minPrice, qty }. `ctx` keeps what the rows read
-- together share: the history and the shopping list's gear (built at the first gear row).
local function readRow(r, ctx, kind)
    local history = ctx.history
    local quick = S.quick
    local pending = quick and quick.pending
    local versions = pending and pending[r.id]
    local lows = S.lows
    if r.retry then
        if
            not quick
            or r.generation ~= quick.generation
            or not versions
            or versions[r.retry] ~= r
            or r.scope ~= ctx.scope
        then
            return -- stopped scan, newer price or different house
        end
        if not kind then
            r.queued = nil
            return
        end
    elseif lows.scope ~= ctx.scope then
        if lows.scope then
            S.judged, S.candidates = {}, {}
            if pending then
                quick.pending, pending, versions = nil, nil, nil
                quick.incomplete = true
            end
        end
        lows = { scope = ctx.scope }
        S.lows = lows
    end
    local low = lows[r.id]
    local t = r.retry and r.at or F.Engine.clock()
    -- Updated in place: the sniper reads the same items again every few seconds, and a new table
    -- per item and round was most of what reading the browse allocated. Tooltips read the fields
    -- at once and keep none of them.
    if not r.retry then
        S.items = S.items + 1
        if low and getmetatable(low) == liveLow then
            low[1], low[2], low[3], low[4] = r.minPrice, r.qty, t, r.containsOwnerItem or nil
        elseif low then
            low.price, low.qty, low.at, low.own = r.minPrice, r.qty, t, r.containsOwnerItem or nil
        else
            lows[r.id] = setmetatable({ r.minPrice, r.qty, t, r.containsOwnerItem or nil }, liveLow)
        end
    end
    if quick and not kind then
        -- Only unresolved rows need this snapshot. A later version of the same item
        -- can have a higher price and must not hide an earlier bargain.
        quick.pending = pending or {}
        versions = versions or {}
        quick.pending[r.id] = versions
        local key = browseKey(r)
        versions[key] = {
            id = r.id,
            retry = key,
            minPrice = r.minPrice,
            qty = r.qty,
            itemKey = r.itemKey,
            containsOwnerItem = r.containsOwnerItem,
            at = t,
            scope = ctx.scope,
            generation = quick.generation,
        }
        return
    elseif versions then
        versions[r.retry or browseKey(r)] = nil
        if not next(versions) then
            pending[r.id] = nil
        elseif not r.retry then
            S.itemReady(r.id, true)
        end
    end
    ctx.kind, ctx.at, ctx.limit, ctx.own, ctx.qty = kind, t, nil, r.containsOwnerItem, r.qty
    if kind == "gear" then
        ctx.shopping = ctx.shopping or shoppingGear(ctx)
        local keys, exact = rowKeys(r, ctx)
        if keys then
            judgeGear(keys, r.id, r.minPrice, ctx, exact)
        end
    elseif kind then
        local key = F.AH.petOf(r.itemKey) or U.key(kind, r.id)
        if kind == "commodity" and F.Market.learnLow then
            F.Market.learnLow(history, r, t, kind, key)
        end
        S.judge(key, r.id, r.minPrice, history, false, ctx)
    end
end

-- Lowest prices of browse or key queries: { id, minPrice, qty }.
function S.read(rows)
    local ctx = readContext()
    local kinds = {}
    for _, r in ipairs(rows) do
        local kind = kinds[r.id]
        if kind == nil then
            kind = F.AH.kindOf(r.id)
            if kind then
                kinds[r.id] = kind
            end
        end
        readRow(r, ctx, kind)
    end
end

-- Whether a candidate may be checked while a round is open: a check that browses (gear) would take
-- the place of the round's list, and the round began again at its first page, for good while gear
-- kept being found. Those wait for the end of the round.
local function fits(c, open)
    return not (open and F.Deals.needsBrowse(c.key))
end

local function anyFits(open)
    for _, c in ipairs(S.candidates) do
        if fits(c, open) then
            return true
        end
    end
    return false
end

-- The next candidate for an exact check (F.Deals.snipe). None once the next page, or the next
-- round, has waited long enough: the check in flight ends and the browse goes.
function S.next()
    local q = S.query
    local open = q ~= nil and q.kind == "browse"
    if not S.quick then
        local t = now()
        if open and q.more and t - q.at >= S.CHECK_WAIT then
            return nil
        end
        if not q and S.roundAt and t - S.roundAt >= S.BETWEEN then
            return nil
        end
    end
    for i, c in ipairs(S.candidates) do
        if fits(c, open) then
            return removeCandidate(i)
        end
    end
end

-- A candidate whose search could not start (the request budget): first again next time.
function S.putBack(key)
    enqueue(key, math.huge, true)
end

local function idle()
    local D = F.Deals
    return F.AH.isOpen()
        and not F.Scan.blocking()
        and not F.Trade.busy()
        and not F.Trade.postingNow()
        and not D.search
        and not D.preFlight()
        and not F.Shopping.lookup
        and not D.pending()
        and #S.backlog == 0
        -- A quick scan on its own checks nothing until its round is read (D.snipe): waiting here
        -- for candidates other queries left (Check all's) held it at 0 items for good.
        and (S.quick or not F.Scan.othersTurn())
        and (S.quick or #S.candidates == 0 or S.roundAt ~= nil and now() - S.roundAt >= S.BETWEEN)
        and not D.holding()
        -- The game's own Buy or Sell page is shown: a browse now would replace what it shows
        -- (D.holding is false once Forever Flip's frame is hidden for it).
        and not (F.AH.nativeShown and F.AH.nativeShown())
end

-- Item IDs re-read between rounds: the sniper list of the last scan and what the player looks for.
local function watchIDs()
    local ids, seen = {}, {}
    local function add(key)
        local item = U.parseKey(key)
        if item and not seen[item.id] then
            seen[item.id] = true
            ids[#ids + 1] = item.id
        end
    end
    for _, key in ipairs(F.Scan.hot or {}) do
        add(key)
    end
    for _, key in ipairs(wantedKeys()) do
        add(key)
    end
    return ids
end

local function send(kind, ids)
    local q = { kind = kind, at = now() }
    F.AH.claimQuery(q, "browse", S.quick and "quick" or "sniper", 2)
    S.query = q
    local ok
    if kind == "browse" then
        ok = pcall(F.AH.browse)
    else
        ok = pcall(F.AH.searchKeys, ids)
    end
    if not ok and S.query == q then
        F.AH.releaseQuery(q)
        S.query = nil
    elseif ok then
        q.serial = F.AH.browseSerial
    end
end

-- A query of the sniper sent and not answered yet: a gear search waits for it (Deals).
function S.inFlight()
    return S.query ~= nil and not S.query.more and not S.query.answered
end

-- The player uses the game's own Buy tab (AH.playerUse): a query of the sniper still in flight gives
-- way for good. Kept, it took the player's own browse answer for its own and asked for its next
-- pages, which changed the list the player was reading. Its own answer, should it still come, is
-- read as somebody else's (S.onResults) and a gear search does not take it for its browse.
local function abandon()
    if S.query then
        F.AH.releaseQuery(S.query)
        S.query = nil
        S.nextRound = now() + S.PAUSE
        F.AH.foreignAt = F.Engine.clock()
    end
end

-- AH.hookBrowse: the player sent a search of their own.
function S.onPlayerQuery()
    abandon()
end

-- Why the sniper waits for the player, as the text the status shows, or nil.
local PAUSED = {
    purchase = "Sniper paused: a purchase page is open",
    buy = "Sniper paused: you are using the Buy tab",
    sell = "Sniper paused: you are using the Sell tab",
    other = "Sniper paused: another addon's auction page is open",
    off = "Sniper paused: background searches are off in Settings",
    selling = "Sniper paused while your mouse is on a Selling page",
    deal = "Sniper paused while your mouse is on the Buy bar of a checked deal",
    scan = "Sniper paused: another addon's full scan is coming in",
}
local QUICK_PAUSED = {
    purchase = "paused: a purchase page is open",
    buy = "paused: you are using the Buy tab",
    sell = "paused: you are using the Sell tab",
    other = "paused: another addon's auction page is open",
    off = "paused: background searches are off in Settings",
    selling = "paused while your mouse is on a Selling page",
    deal = "paused while your mouse is on the Buy bar of a checked deal",
}
local function pauseKey()
    if not S.active() or not F.AH.isOpen() then
        return nil
    end
    if F.db.settings.backgroundSearch == false then
        return "off"
    end
    local why = F.AH.playerUse and F.AH.playerUse()
    if why and PAUSED[why] then
        return why
    end
    if not S.quick and F.Scan.othersTurn() then
        return "scan"
    end
    -- It rests while the pointer is over a Selling page too (Deals.holding): said, or it looks broken.
    return F.Deals.sellHolding() and "selling" or F.Deals.dealHolding() and "deal" or nil
end
function S.paused()
    local why = pauseKey()
    return why and PAUSED[why] or nil
end
-- The same reason, as the end of a quick scan's status line.
function S.quickPaused()
    local why = S.quick and pauseKey()
    return why and QUICK_PAUSED[why] or nil
end

-- A gear search needs the browse: the round in flight gives way and starts again after a pause.
local function pauseQuery()
    if S.query then
        F.AH.releaseQuery(S.query)
        S.query = nil
        S.nextRound = now() + S.PAUSE
    end
end
S.yield = pauseQuery
S.onFailure = pauseQuery

local function currentQuery()
    local q = S.query
    if q and (not F.AH.ownsQuery(q) or q.serial and q.serial ~= F.AH.browseSerial) then
        pauseQuery()
        return nil
    end
    return q
end

-- The rows of the backlog that S.BUDGET milliseconds allow (S.PER_FRAME without the profiler).
function S.readBacklog()
    local backlog = S.backlog
    -- Keep the per-backlog context across frames. Browse pages frequently repeat an item ID and
    -- rebuilding the gear index and shopping map on every slice made large replies do the same
    -- work once per frame. The context is discarded when the backlog is replaced or completed.
    local ctx = S.backlogContext
    if not ctx or ctx.backlog ~= backlog then
        ctx = readContext()
        ctx.backlog = backlog
        ctx.kindByID = {}
        S.backlogContext = ctx
    end
    local ms = F.Engine.workSlice(S.BUDGET)
    local deadline = debugprofilestop and debugprofilestop() + ms
    local n = 0
    while S.backlogAt <= #backlog do
        local r = backlog[S.backlogAt]
        local kind = ctx.kindByID[r.id]
        if kind == nil then
            kind = F.AH.kindOf(r.id)
            -- A later row or an item-ready event can resolve an uncached kind.
            if kind then
                ctx.kindByID[r.id] = kind
            end
        end
        if kind == "gear" and not ctx.gear and not indexGear(ctx, deadline) then
            return
        end
        backlog[S.backlogAt] = false
        S.backlogAt = S.backlogAt + 1
        n = n + 1
        readRow(r, ctx, kind)
        if S.backlog ~= backlog then
            S.backlogContext = nil
            return -- reset meanwhile (S.reset): a new backlog starts at its own row 1
        end
        if deadline and debugprofilestop() >= deadline or not deadline and n >= S.PER_FRAME then
            break
        end
    end
    if S.backlogAt > #backlog then
        S.backlog, S.backlogAt = {}, 1
        S.backlogContext = nil
    end
end

-- Called every frame.
function S.step(alreadyRead)
    if not alreadyRead and #S.backlog > 0 and F.db then
        S.readBacklog()
    end
    if not S.active() then
        F.AH.releaseQuery(S.query)
        S.query = nil
        return
    end
    local t = now()
    local quick = S.quick
    if quick then
        if pauseKey() then
            quick.at = quick.at + t - (quick.seen or t) -- the player holds it: not its own time
        end
        quick.seen = t
        if quick.done and #S.backlog == 0 and quick.pending then
            quick.waitUntil = quick.waitUntil or (t + S.KIND_WAIT)
            if not next(quick.pending) then
                quick.pending = nil
            elseif t >= quick.waitUntil then
                quick.incomplete, quick.pending = true, nil
            end
        end
        if quick.done and quick.sift and #S.backlog == 0 then
            siftQuick(quick)
        end
        -- Done once the last candidate's check is answered too: the end of a quick scan says
        -- its deals are checked.
        if
            quick.done
            and #S.backlog == 0
            and not quick.pending
            and #S.candidates == 0
            and not F.Deals.search
            and not F.Deals.backgroundRetry
            and #F.Deals.requests == 0
        then
            endQuick(quick.incomplete and "quick_partial" or "quick_done")
            return
        elseif t - quick.at > S.QUICK_MAX then
            endQuick("quick_timeout")
            return
        end
    end
    if F.AH.playerUse and F.AH.playerUse() then
        abandon()
        return
    end
    local q = currentQuery()
    -- A round waiting to ask for its next page is not waiting for an answer.
    if q and not q.more and t - q.at > S.TIMEOUT then
        F.AH.releaseQuery(q)
        S.query, q = nil, nil
        S.nextRound = t + S.PAUSE
    end
    if q then
        -- No next page while a full scan waits for its answer: any query then can keep it away.
        -- ready() comes last: with the throttle stuck it lets one message through, and a gate that
        -- failed after it wasted that one (the Buy button waited 5 seconds more for the next).
        if
            q.more
            and not F.Deals.search
            and not F.Deals.pending()
            and not F.Deals.preFlight()
            and not F.Shopping.lookup
            and (#S.backlog == 0 or quick and q.pageStart and S.backlogAt >= q.pageStart)
            and not F.Trade.busy()
            and not F.Trade.postingNow()
            -- A quick scan reads every page first and checks its candidates after (D.snipe holds
            -- them): checking each page's before asking for the next made the round crawl.
            and (quick or t - q.at >= S.CHECK_WAIT or not anyFits(true))
            and not F.Deals.holding()
            and not F.Scan.blocking()
            and not (F.AH.nativeShown and F.AH.nativeShown())
            and F.AH.ready()
        then
            q.more, q.at, q.answered = false, t, false
            if not pcall(F.AH.browseMore) and S.query == q then
                pauseQuery()
            end
        end
        return
    end
    if quick and quick.done then
        return
    end
    if t >= (S.nextRound or 0) then
        if idle() and F.AH.ready() then
            send("browse")
        end
        return
    end
    -- Pause between rounds: the watched items, a batch of keys per second (not for a quick scan,
    -- whose one round is its whole work).
    if not quick and t - (S.lastKeys or 0) >= 1 and idle() and F.AH.available() then
        local ids = watchIDs()
        if #ids > 0 and F.AH.ready() then
            local from = ((S.keyIndex or 0) % #ids) + 1
            local batch = {}
            for i = from, math.min(#ids, from + S.KEYS - 1) do
                batch[#batch + 1] = ids[i]
            end
            S.keyIndex = from + #batch - 1
            S.lastKeys = t
            send("keys", batch)
        end
    end
end

-- UPDATED can insert rows ahead of the previous page or replace the entire list.
-- Compare with this query's readings, including the page still waiting to be judged.
-- Keep a compact signature per version. A single ID can have several endings with
-- different prices, and a later page may repeat them in a different order.
local function reading(row)
    local price, qty, own = row.minPrice, row.qty, row.containsOwnerItem and 1 or 0
    -- Integer copper, quantity and ownership fit exactly in 53 bits for most rows.
    -- Preserve unusual prices and very large lots without rounding or collisions.
    if price < 2 ^ 33 and qty < 2 ^ 19 and price % 1 == 0 and qty % 1 == 0 then
        return price * 2 ^ 20 + qty * 2 + own
    end
    return string.format("%.17g:%.17g:%d", price, qty, own)
end

-- A replacement can arrive before the previous page or a delayed item reply was read.
-- Discard those rows too, or the next frame will put a withdrawn offer back into Deals.
local function withdraw(ids)
    local pending = S.quick and S.quick.pending
    for id in pairs(ids) do
        S.lows[id] = nil
        if pending then
            pending[id] = nil
        end
    end
    local backlog, kept = S.backlog, 0
    for i = S.backlogAt, #backlog do
        local row = backlog[i]
        if not ids[row.id] then
            kept = kept + 1
            backlog[kept] = row
        end
    end
    for i = #backlog, kept + 1, -1 do
        backlog[i] = nil
    end
    S.backlogAt = 1
    if kept == 0 then
        S.backlogContext = nil
    end
    for key in pairs(S.judged) do
        if ids[tonumber(key:match("^%a:(%d+)"))] then
            S.judged[key] = nil
        end
    end
    for i = #S.candidates, 1, -1 do
        if ids[tonumber(S.candidates[i].key:match("^%a:(%d+)"))] then
            removeCandidate(i)
        end
    end
    F.Deals.withdrawQuick(ids)
end

-- Keep one flat set of readings. A changed gear variant needs all its siblings
-- checked again because they can share the same vendor deal.
local function replacementItems(previous, rows)
    local current, reset = {}, {}
    for _, row in ipairs(rows) do
        current[browseKey(row)] = reading(row)
    end
    for key, value in pairs(previous) do
        if current[key] ~= value then
            local id = type(key) == "number" and key or tonumber(key:match("^(%d+)"))
            reset[id] = true
        end
    end
    if next(reset) then
        withdraw(reset)
    end
    return current, reset
end

-- AUCTION_HOUSE_BROWSE_RESULTS_UPDATED / _ADDED. Results of a query the player sent in the game's
-- own Buy tab are read too (lowest prices and candidates), without changing the round.
-- rows: what the event brought (AH.browseAnswer), the whole list when `whole`; without them the
-- whole list is read here.
function S.onResults(first, rows, whole, incomplete)
    local q = currentQuery()
    if not rows then
        rows, whole = F.AH.browseResults(), true
    end
    local from = 1
    local total
    if not q then
        if whole then
            if first or #rows < S.outsideRead then
                S.outsideRead = 0
            end
            from, total = S.outsideRead + 1, #rows
        else
            total = S.outsideRead + #rows
        end
        for i = from, #rows do
            S.backlog[#S.backlog + 1] = rows[i]
        end
        S.outsideRead = total
        return
    end
    q.answered = true
    q.incomplete = q.incomplete or incomplete
    local previous = whole and q.seen
    local more = q.kind == "browse" and not F.AH.browseFull()
    local seen, reset
    if previous then
        seen, reset = replacementItems(previous, rows)
    elseif more then
        seen = q.seen or {}
    end
    q.pageStart = #S.backlog + 1
    -- Judge our own large pages under the same per-frame bound as other addons' pages.
    for i = 1, #rows do
        local row = rows[i]
        if not previous or reset[row.id] or previous[browseKey(row)] == nil then
            S.backlog[#S.backlog + 1] = row
        end
        if seen and not previous then
            seen[browseKey(row)] = reading(row)
        end
    end
    q.seen = more and seen or nil
    if more then
        q.more, q.at = true, now()
        return
    end
    if q.kind == "browse" then
        if not q.incomplete then
            S.rounds = S.rounds + 1
        end
        S.roundAt = now()
        S.nextRound = S.roundAt + S.PAUSE
        if S.quick and S.quick.after == q then
            S.quick.after = nil
            S.nextRound = S.roundAt -- the sniper's round ended: the quick scan's own goes next
        elseif S.quick then
            -- Read: its candidates are checked next (S.step ends it), with time of their own.
            S.quick.done, S.quick.at, S.quick.incomplete = true, S.roundAt, q.incomplete
            S.quick.sift = true
        end
    end
    F.AH.releaseQuery(q)
    S.query = nil
    F.Engine.changed()
end

-- AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED, heard before the other handlers (Core): a query of the
-- sniper sent just before was thrown away, and nothing answers it. Searches, purchases, posts
-- and the full scan wait while it is in flight (S.inFlight), and they waited out S.TIMEOUT: 10
-- seconds of a dead auction house. An exact search, a purchase or a full scan request still
-- waiting for its answer owns the drop instead (Deals, Trade and Scan handle it).
S.DROP_WINDOW = 3 -- seconds after sending in which a drop is taken for the sniper's
function S.onDropped()
    local q = S.query
    if
        not S.inFlight()
        or now() - q.at > S.DROP_WINDOW
        or F.Deals.searching()
        or F.Trade.busy()
        or F.Scan.blocking()
    then
        return
    end
    F.AH.releaseQuery(q)
    S.query = nil
    S.nextRound = now() + S.PAUSE
    -- Should an answer come after all, a gear search must not take it for its own browse
    -- (AH.foreignRecent): key queries are answered as browse results too.
    F.AH.foreignAt = F.Engine.clock()
    F.Engine.changed()
end

-- The auction house closed or the sniper was switched off.
function S.reset()
    S.quick = nil
    F.AH.releaseQuery(S.query)
    -- What waited for its check goes, so its price is judged again on the next visit.
    S.query, S.candidates, S.judged, S.nextRound, S.roundAt = nil, {}, {}, nil, nil
    S.backlog, S.backlogAt, S.outsideRead = {}, 1, 0
    S.backlogContext = nil
    exits = newExitCache()
end
