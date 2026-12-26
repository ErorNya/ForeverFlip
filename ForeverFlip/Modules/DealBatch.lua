-- Checks of many deals at once: Check all and Check prices, the one price query they begin with and the
-- quick check of an old list. Adds to F.Deals and loads after Deals.lua, whose queue sends the searches.
local F = ForeverFlip
local U = F.Util
local D = F.Deals
local S = D.shared
local indexDeals = S.indexDeals
local indexedDeal = S.indexedDeal
local settings = S.settings
local routeOf = S.routeOf
local regroup = S.regroup
local order = S.order
local awaited = S.awaited
local reviewRows = S.reviewRows
local precise = S.precise
local deferred = S.deferred
local addCallback = S.addCallback
local browseForeign = S.browseForeign
local closePre = S.closePre
local versionName = S.versionName
local promote = S.promote
local onlyYours = S.onlyYours
local routeLimit = S.routeLimit
local preWaiting = S.preWaiting
local dealExit = S.dealExit
local invalidateScanRows = S.invalidateScanRows

local function clock()
    return F.Engine.clock()
end

function D.canBulk(scope, count)
    return type(scope) == "string" and scope:sub(1, 6) == "deals:" and count >= D.BULK_MIN and F.AH.canSearchKeys()
end

local function rememberVerified(batch)
    batch.wasVerified = {}
    for _, d in ipairs(D.list) do
        if d.verified and batch.keySet[d.key] then
            batch.wasVerified[d] = d.verified
        end
    end
end

local function sharePending(batch)
    if D.search and deferred(batch, D.search.key) then
        promote(batch, D.search)
    end
    for _, r in ipairs(D.requests) do
        if deferred(batch, r.key) then
            promote(batch, r)
        end
    end
end

local function finishBatch(batch)
    local previous = F.Engine.prices
    local held = batch.heldKeys and #batch.heldKeys > 0
    batch.active = batch.done < batch.total or held or false
    if not batch.active then
        -- Only resolved keys have search positions. Count the missing IDs in the final totals.
        if batch.missingIDs then
            batch.done, batch.total = batch.done + #batch.missingIDs, batch.total + #batch.missingIDs
        end
        batch.items, batch.nextFirst, batch.pre, batch.gearByID, batch.prices = nil, nil, nil, nil, nil
        batch.versions, batch.tableOrder, batch.send, batch.keySet, batch.passive = nil, nil, nil, nil, nil
        batch.wasVerified, batch.live, batch.leads, batch.sweeps, batch.infoAt = nil, nil, nil, nil, nil
        if not D.clearing then
            if batch.failed > 0 and not batch.bulk then
                D.reportUnanswered(batch)
            end
            if batch.bulk then
                D.quickDone, D.quickAt = nil, clock()
            end
            D.reportBatchTime(batch)
        end
    end
    F.Engine.changed()
    if batch.pricesOnly then
        F.Crafting.pricesPublished(previous)
    end
end

local function sendBatch(batch, first)
    if (batch.verifyDeals or batch.screenPrices) and batch.total > 1 and D.startPre(batch, first) then
        return
    end
    local last = batch.total
    if last >= first + D.PRE_IDS then
        last = first + D.PRE_IDS - 1
        batch.nextFirst = last + 1
        sharePending(batch)
    end
    for i = first, last do
        if D.batch ~= batch then
            break
        end
        batch.send(batch.keys[i])
    end
end

-- Marks the item's deal and review rows: its check got no answer.
function D.checkFailed(key)
    if D.clearing then
        return
    end
    local d = D.get(key, "all")
    if d then
        for route in D.eachRoute(d) do
            route.verified, route.checkFailed = nil, true
        end
    end
    local reviews = F.Scan.last and F.Scan.last.reviews
    if reviews then
        for _, rows in pairs(reviews) do
            if rows[key] then
                rows[key].checkedAt, rows[key].checkFailed = nil, true
            end
        end
    end
    F.Engine.changed()
end

-- An item the player has listed whose search went unanswered, and that the last full scan (of
-- any age) saw no other seller of. On WoW Forever that silence is the usual answer for "nobody else
-- sells it"; sending it once more in the same batch only doubled the wait (30 items: 6 minutes).
-- Such a key is reported once as "no answer" instead of retried. It is never taken as "cheapest".
local function silentOwn(key)
    if not F.Trade.alone(key, math.huge) then
        return false
    end
    for a in F.Trade.eachOwned(key) do
        if a.key == key and not a.sold then
            return true
        end
    end
    return false
end

-- A click captures the complete current category before sending anything. Each accepted key has
-- one completion callback, including a vanished deal, a timeout, and a cancelled request.
-- `mode`: true = deal checks (a deal is kept, updated or dropped), false = price checks (Check
-- price), or a function(key, complete) that sends a page's own check and returns true when accepted.
local function queueBatch(batch, keys, mode, bulk, liveLimit)
    local scope, verifyDeals = batch.scope, mode == true
    local snapshot, seen, items = {}, {}, {}
    for _, key in ipairs(keys) do
        if type(key) == "number" and not seen[key] then
            seen[key] = true
            batch.missingIDs = batch.missingIDs or {}
            batch.missingIDs[#batch.missingIDs + 1] = key
        elseif not seen[key] then
            local item = U.parseKey(key)
            if item then
                snapshot[#snapshot + 1] = key
                seen[key] = #snapshot
                items[#snapshot] = item
            end
        end
    end
    local last = F.Scan.last
    local current = last and last.scope == F.Engine.scope() and last.listed and clock() - (last.at or 0) <= 1200
    batch.screenPrices = mode == false
        and (scope == "crafting" or scope == "levelling" or scope == "journal")
        and #snapshot >= D.BULK_MIN
        and not current
        and F.AH.canSearchKeys()
    batch.bulk = verifyDeals and bulk == true and D.canBulk(scope, #snapshot)
    batch.verifyDeals = verifyDeals
    batch.pricesOnly = mode == false
    batch.keys, batch.items, batch.keySet = snapshot, items, seen
    batch.total, batch.active = #snapshot, #snapshot > 0
    batch.failed = batch.missingIDs and #batch.missingIDs or 0
    if not batch.active then
        if batch.failed > 0 then
            finishBatch(batch)
        end
        return batch.total
    end
    local strategy = verifyDeals and type(scope) == "string" and scope:match("^deals:(.+)$")
    local reviews = strategy and reviewRows(strategy)
    if reviews and next(reviews) then
        batch.leads = {}
        for _, key in ipairs(snapshot) do
            batch.leads[key] = reviews[key]
        end
        for _, d in ipairs(D.list) do
            if batch.leads[d.key] and D.route(d, strategy) then
                batch.leads[d.key] = nil
            end
        end
    end
    if batch.bulk then
        batch.liveLimit, batch.live = liveLimit or 0, {}
        rememberVerified(batch)
        batch.settled = 0
    end
    F.Log.trace(
        "batch.start",
        "%s %d items, mode %s",
        tostring(scope),
        #snapshot,
        batch.bulk and "bulk" or type(mode) == "function" and "custom" or tostring(mode)
    )
    local ready, cursor, publishing = {}, 1, false
    batch.passive = {}
    local function publish(index, action)
        if batch.bulk then
            if action then
                action()
            end
            return
        end
        ready[index] = action or true
        if publishing or index ~= cursor then
            return
        end
        publishing = true
        while ready[cursor] and D.batch == batch and not D.clearing do
            local nextAction = ready[cursor]
            ready[cursor] = nil
            cursor = cursor + 1
            if nextAction ~= true then
                nextAction()
            end
        end
        publishing = false
    end
    local function send(key, settled, ahead, request, observedAt)
        if not request and not ahead and batch.promoted and batch.promoted[key] then
            return
        end
        local finished = false
        local function complete(_, rows, completeRows)
            if finished or D.clearing then
                return
            end
            finished = true
            if batch.pending[key] == complete then
                batch.pending[key] = nil
            end
            -- A price check is answered by the cheapest lots (the search is sorted by price); a
            -- deal check needs the whole list of the item.
            local success = settled ~= nil or rows ~= nil and (completeRows or (mode == false and #rows > 0))
            if settled == "price" then
                invalidateScanRows(key)
                D.remove(key) -- the lowest price is at or above what the deal sells for
            elseif verifyDeals then
                local ok, err = pcall(D.verifyCallback, key, rows, completeRows)
                if not ok then
                    F.Engine.report(err)
                    success = false
                end
            end
            if not success and verifyDeals then
                D.checkFailed(key)
            end
            batch.done = batch.done + 1
            if batch.bulk and success and not settled then
                if D.get(key, "all") or reviews and reviews[key] then
                    batch.exact = (batch.exact or 0) + 1
                else
                    batch.settled = batch.settled + 1
                end
            end
            F.Log.trace(
                "batch.item",
                "%s %d/%d %s%s",
                key,
                batch.done,
                batch.total,
                success and "ok" or "no answer",
                settled and (" settled " .. tostring(settled)) or ""
            )
            if not success then
                batch.failed = batch.failed + 1
                batch.failedKeys[#batch.failedKeys + 1] = key
                -- Silence on a bag check is the server's "nobody sells it": not sent again.
                if mode == false and rows == nil and ((scope == "sell" and D.silentKey == key) or silentOwn(key)) then
                    batch.noRetry = batch.noRetry or {}
                    batch.noRetry[key] = true
                end
            end
            -- A search without an answer is sent once more at once, ahead of the rest: the batch
            -- goes top to bottom as the page is sorted. Sent again at the end of the batch, it
            -- left a row above the one being checked showing its old scan status, as if skipped.
            if not success and not (batch.noRetry and batch.noRetry[key]) and D.batch == batch and not D.clearing then
                batch.noRetry = batch.noRetry or {}
                batch.noRetry[key] = true
                batch.retried = true
                batch.done, batch.failed = batch.done - 1, batch.failed - 1
                batch.failedKeys[#batch.failedKeys] = nil
                F.Log.trace("batch.retry", "%s sent again at once", key)
                batch.send(key, nil, true)
                F.Engine.changed()
                return
            end
            if batch.keySet[key] >= cursor then
                publish(batch.keySet[key])
            end
            if not publishing then
                finishBatch(batch)
            end
        end
        local function answer(action)
            local index = batch.keySet[key]
            if index == cursor then
                action()
            else
                batch.passive[key] = function()
                    ready[index], batch.passive[key] = nil, nil
                end
                publish(index, function()
                    batch.passive[key] = nil
                    action()
                end)
            end
        end
        batch.pending[key] = complete
        if request then
            addCallback(request, complete)
            return
        end
        -- Settled by Check all's first query (D.PRE_IDS): nobody sells the item, or its lowest price
        -- leaves the deal no profit.
        if settled and mode ~= false then
            answer(function()
                batch.settled = (batch.settled or 0) + 1
                complete(key, settled == "absent" and {} or nil, settled == "absent")
            end)
            return
        end
        -- A price check of an item a fresh full scan saw no lot of: nobody else sells it, and the
        -- server would not answer the search (WoW Forever). Checking the bags trusts a scan up to
        -- D.BAG_SCAN_AGE old: each such item waited for that silence, 36 items took minutes.
        if
            mode == false and (settled == "absent" or F.Scan.notListed(key, scope == "sell" and D.BAG_SCAN_AGE or nil))
        then
            local at = observedAt or F.Engine.clock()
            answer(function()
                local price = F.Trade.prices[key]
                if not price or (price.at or 0) < at then
                    F.Trade.prices[key] = { rows = {}, at = at }
                    F.Trade.noAnswer[key] = nil
                    F.Crafting.priceChanged(key)
                end
                if settled then
                    batch.settled = (batch.settled or 0) + 1
                end
                complete(key, {}, true)
            end)
            return
        end
        -- Check all on My auctions. An item of the player's that the last full scan (up to
        -- D.ALONE_AGE old) saw no other seller of, and no check since saw one of: its search would
        -- wait D.FAST_WAIT for an answer WoW Forever never sends. Answered at once as "only
        -- yours as of the scan" (asOf); the page says how old that is and a Search button sends a
        -- real search for one item. Only this page: Undercuts and buying always search.
        if mode == false and scope == "auctions" and onlyYours(key) then
            local lastScan = F.Scan.last
            local at = F.Engine.clock()
            answer(function()
                local price = F.Trade.prices[key]
                if not price or (price.at or 0) < at then
                    F.Trade.prices[key] = { rows = {}, at = at, asOf = lastScan and lastScan.at }
                    F.Crafting.priceChanged(key)
                end
                complete(key, {}, true)
            end)
            return
        end
        local accepted
        if type(mode) == "function" then
            accepted = mode(key, complete, ahead)
        elseif verifyDeals then
            local purpose = not (batch.leads and batch.leads[key]) and "batch" or nil
            accepted = D.enqueue(key, complete, complete, true, ahead, nil, purpose)
        else
            accepted = F.Trade.checkPrice(key, complete, true, ahead)
        end
        if not accepted then
            -- Refused right now: a full scan waiting for its answer holds every search that is
            -- not the player's own click, and the game's throttle holds one too. That is not an
            -- answer, so the key is not counted as failed (which told the player "no answer for:
            -- ..." for searches that were never sent): it waits for the batch's next pass, which
            -- goes as soon as the scan settles. A key already waiting is not queued twice.
            if F.Scan.blocking() and not (batch.heldSet and batch.heldSet[key]) then
                batch.heldSet = batch.heldSet or {}
                batch.heldSet[key] = true
                batch.heldKeys = batch.heldKeys or {}
                batch.heldKeys[#batch.heldKeys + 1] = key
                return
            end
            if F.Scan.blocking() then
                return -- already waiting: the next pass has it
            end
            complete(key, nil, false)
        end
    end
    batch.send = send
    local requested = {}
    for i, item in ipairs(batch.items) do
        if verifyDeals and item.kind == "gear" and not item.level then
            batch.gearByID = batch.gearByID or {}
            local siblings = batch.gearByID[item.id] or {}
            batch.gearByID[item.id] = siblings
            siblings[#siblings + 1] = i
        end
        if F.AH.keyInfoReady and not requested[item.id] then
            requested[item.id] = true
            local cached = item.kind ~= "commodity" and F.AH.cachedKeys and F.AH.cachedKeys(item, true)
            local ok, keyReady = pcall(F.AH.keyInfoReady, item, cached and cached[1])
            if ok and not keyReady then
                batch.infoAt = batch.infoAt or {}
                batch.infoAt[batch.keys[i]] = precise()
            end
        end
    end
    if batch.bulk then
        batch.nextFirst = 1
        sharePending(batch)
        D.batchRetry()
    else
        sendBatch(batch, 1)
    end
    F.Engine.changed()
    return batch.total
end

-- A recipe may be visible before the game knows which auction key its materials use.
-- Freeze the IDs at click time so changing filters cannot change a waiting check.
D.BATCH_KEY_WAIT = 3
function D.startBatch(scope, keys, mode, bulk, liveLimit)
    if D.clearing or not F.AH.isOpen() or D.batch and D.batch.active then
        return false
    end
    keys = keys or {}
    local batch = {
        scope = scope,
        house = F.Engine.scope(),
        revision = F.Engine.version,
        startAt = clock(),
        preciseAt = precise(),
        done = 0,
        failed = 0,
        failedKeys = {},
        pending = {},
        provisional = 0,
    }
    D.batch = batch
    if mode == false and (scope == "crafting" or scope == "levelling") then
        local missing = {}
        for i, key in ipairs(keys) do
            if type(key) == "number" then
                missing[#missing + 1] = i
            end
        end
        if #missing > 0 then
            batch.keys = {}
            for i, key in ipairs(keys) do
                batch.keys[i] = key
            end
            batch.active, batch.total = true, #keys
            batch.resolving = { positions = missing, count = #missing, left = 0, cursor = 1, house = F.Engine.scope() }
            F.Engine.changed()
            return batch.total
        end
    end
    return queueBatch(batch, keys, mode, bulk, liveLimit)
end

-- Poll only missing keys. Either item event can arrive first and neither guarantees a usable key.
local function resolveBatch(batch)
    local wait, now = batch.resolving, precise()
    if wait.house ~= F.Engine.scope() then
        D.batch = nil
        F.Engine.changed()
        return
    end
    local expired = now - batch.preciseAt >= D.BATCH_KEY_WAIT
    if not expired and wait.nextTry and now < wait.nextTry then
        return
    end
    local missing = wait.positions
    if wait.cursor == 1 then
        wait.final = expired
    end
    -- Compact the unresolved positions as we go. The filtered order in batch.keys stays fixed.
    for i = wait.cursor, math.min(wait.count, wait.cursor + 63) do
        local slot = missing[i]
        local key = F.AH.keyFor(batch.keys[slot])
        if key then
            batch.keys[slot] = key
        else
            wait.left = wait.left + 1
            missing[wait.left] = slot
        end
        wait.cursor = i + 1
    end
    if wait.cursor <= wait.count then
        return
    end
    if wait.left > 0 and not wait.final then
        wait.count, wait.left = wait.left, 0
        wait.cursor, wait.nextTry = 1, now + 0.2
        return
    end
    batch.resolving = nil
    queueBatch(batch, batch.keys, false)
end

local function screening(batch, key)
    if batch.retryOnly then
        return batch.live[key] == "retry"
    end
    return not (batch.promoted and batch.promoted[key])
end

function D.startPre(batch, first)
    if D.pre and D.pre.quick then
        closePre()
        D.quickDone = nil
    end
    if D.pre or D.search or D.foreground() or browseForeign(nil) or F.Shopping.lookup then
        if batch.bulk then
            batch.nextFirst = first
            return true
        end
        return false
    end
    if not batch.bulk and not F.AH.canSearchKeys() then
        return false
    end
    if F.Scan.blocking() or F.Trade.busy() or F.Trade.postingNow() or D.batchPaused() then
        batch.nextFirst = first
        return true
    end
    local blocked = F.Sniper.inFlight() or not F.AH.ready()
    if blocked then
        batch.waitAt = batch.waitAt or clock()
        if clock() - batch.waitAt < (batch.bulk and F.AH.STUCK + 1 or D.PRE_WAIT) then
            batch.nextFirst = first
            return true
        end
        if not batch.bulk then
            return false
        end
    end
    batch.waitAt = nil
    local ids, idSet, last = {}, {}, batch.total
    local query, versions = {}, {}
    local wide = batch.wide
    local limit = batch.limit or D.PRE_IDS
    for i = first, last do
        local item = batch.items[i]
        local id = item.id
        if screening(batch, batch.keys[i]) then
            if batch.bulk and not wide then
                local k = F.AH.dealKey(item)
                local v = versionName(k)
                if not versions[id] or not versions[id][v] then
                    if #query >= limit then
                        last = i - 1
                        break
                    end
                    versions[id] = versions[id] or {}
                    versions[id][v] = true
                    query[#query + 1] = k
                end
            elseif not wide and not idSet[id] and #ids >= limit then
                last = i - 1
                break
            end
            if not idSet[id] then
                idSet[id] = true
                ids[#ids + 1] = id
            end
        end
    end
    if #ids == 0 then
        if batch.bulk then
            D.startLive(batch)
        end
        return true
    end
    F.Sniper.yield()
    local pre = { batch = batch, ids = ids, idSet = idSet, rows = {}, pages = 0, at = clock() }
    pre.first, pre.last, pre.house = first, last, F.Engine.scope()
    pre.wide = wide
    D.pre, batch.pre = pre, pre
    local sent
    if not blocked then
        F.AH.claimQuery(pre, "browse", "checkAll", 1)
        if wide then
            sent = pcall(F.AH.browse)
        elseif batch.bulk then
            sent = pcall(F.AH.searchVersions, query)
        else
            sent = pcall(F.AH.searchKeys, ids)
        end
    end
    if not sent then
        F.AH.releaseQuery(pre)
        if not batch.bulk then
            D.pre, batch.pre = nil, nil
            return false
        end
        pre.failed, pre.reason = true, blocked and "throttle" or "request refused"
    end
    -- An answer inside the call (D.onPreBrowse) may have finished it already.
    D.preStep(batch)
    return true
end

local function endingPrices(id)
    local keys = type(F.db.itemKeys) == "table" and F.db.itemKeys[id]
    if type(keys) == "table" and type(keys.list) == "table" then
        local base
        for _, v in ipairs(keys.list) do
            if type(v) ~= "table" or v.mixed then
                return false
            end
            local ending = U.endingName(id, v.s)
            if v.e and v.e ~= ending then
                return false
            end
            if v.n and v.n ~= "" and v.n ~= ending then
                base = base or U.keyName(U.itemInfo(id) or "")
                if v.n ~= base then
                    return false
                end
            end
        end
    end
    return {}
end

local function lowestOf(pre)
    local low, prices = {}, pre.batch and {} or nil
    local endings = pre.batch and pre.batch.bulk and {}
    local quantities = pre.batch and pre.batch.leads and {}
    if pre.wide then
        local selected = {}
        for _, r in ipairs(pre.rows) do
            if pre.idSet[r.id] then
                selected[#selected + 1] = r
            end
        end
        pre.rows = selected
    end
    for _, r in ipairs(pre.rows) do
        if type(r) ~= "table" or r.itemKey and type(r.itemKey) ~= "table" then
            return nil
        end
        local k = r.itemKey
        local id = k and k.itemID or r.id
        local price, qty = r.minPrice, r.totalQuantity or r.qty
        if not pre.idSet[id] or not U.finite(price) or price <= 0 or not U.finite(qty) or qty <= 0 then
            pre.reason = "unexpected row"
            return nil
        end
        low[id] = math.min(low[id] or price, price)
        if quantities then
            quantities[id] = (quantities[id] or 0) + qty
        end
        if endings and endings[id] ~= false then
            local suffix = k and k.itemSuffix
            local name = U.finite(suffix) and suffix > 0 and U.endingName(id, suffix)
            local byName = name and (endings[id] or endingPrices(id))
            if byName then
                byName[name] = math.min(byName[name] or price, price)
            end
            endings[id] = byName or false
        end
        if prices and k and U.finite(k.itemSuffix) and k.itemSuffix ~= 0 and U.finite(k.itemLevel) then
            local version = versionName(k)
            local seen = prices[id] or {}
            prices[id] = seen
            seen[version] = math.min(seen[version] or price, price)
        end
    end
    pre.prices, pre.endings, pre.quantities = prices, endings, quantities
    return low
end

-- The lowest price of the item is at or above what the deal sells for: no profit is left.
local function above(key, price, d)
    local limit, inclusive = dealExit(key, d)
    return limit and (price > limit or price == limit and not inclusive)
end

local function screenRoutes(d, price)
    local shopping = F.Shopping.entry(d.key)
    local keep, dropped = false, false
    for route in D.eachRoute(d) do
        local limit, inclusive = routeLimit(route, shopping)
        if not U.finite(limit) or limit <= 0 then
            return d
        end
        if price > limit or price == limit and not inclusive then
            dropped = true
        else
            if route.key ~= d.key then
                return d
            end
            keep = true
        end
    end
    if not dropped then
        return d
    end
    if not keep then
        return shopping and shopping.max and price <= shopping.max and d or nil
    end
    local surviving = {}
    for route in D.eachRoute(d) do
        local limit, inclusive = routeLimit(route, shopping)
        if price < limit or inclusive and price == limit then
            surviving[routeOf(route)] = route
        end
    end
    return regroup(d, surviving.flip, surviving.vendor, surviving.shop, surviving.disenchant, surviving.median)
end

function D.startLive(batch)
    local live = batch.live
    if not live or not next(live) then
        return
    end
    -- Offers the first query told nothing of: one browse of the whole house instead of a search each,
    -- unless every one of them gets its search anyway.
    local unresolved = batch.unresolved or 0
    if not batch.wide and unresolved >= D.BULK_RECOVERY and unresolved > (batch.liveLimit or 0) then
        batch.retryOnly, batch.wide, batch.nextFirst = true, true, 1
        batch.unresolved = 0
        F.Engine.changed()
        return
    end
    batch.checkingLots = true
    batch.listingStart = batch.listingStart or batch.done
    local sent = 0
    for i = batch.liveCursor or 1, #batch.keys do
        if D.batch ~= batch or not batch.active then
            break
        end
        local key = batch.keys[i]
        if live[key] then
            if sent >= D.PRE_IDS then
                batch.liveCursor = i
                break
            end
            live[key] = nil
            local d = indexedDeal(key) or batch.leads and batch.leads[key]
            if not d then
                batch.done, batch.settled = batch.done + 1, batch.settled + 1
            elseif d.verified and d.verified >= batch.startAt and batch.wasVerified[d] ~= d.verified then
                batch.exact, batch.done = (batch.exact or 0) + 1, batch.done + 1
            else
                sent = sent + 1
                batch.send(key)
            end
        end
    end
    if not next(live) then
        batch.live, batch.liveCursor = nil, nil
    end
    if D.batch == batch and batch.active then
        finishBatch(batch)
    end
end

local function uncertain(pre, low, item)
    if not low or pre.rejected and pre.rejected.ids[item.id] then
        return true
    end
    if not low[item.id] then
        return pre.wide or pre.rejected ~= nil or item.kind == "gear"
    end
    return false
end

local function screenReview(batch, pre, low, i, d, now)
    local item = batch.items[i]
    if uncertain(pre, low, item) then
        return "retry"
    end
    local price = low[item.id]
    if not price then
        invalidateScanRows(d.key, item.id)
        D.remove(d.key)
        return
    end
    if item.kind == "item" then
        return "exact"
    end
    local unit = price
    if item.kind == "gear" then
        local endings = pre.endings[item.id]
        unit = endings and endings[item.name]
        if not unit then
            return "exact"
        end
    end
    d.provisional, d.browseUnit, d.checkFailed, d.checkedAt = now, unit, nil, nil
    if d.mode == "vendor" and d.vendor and F.AH.vendorPrice(item.id) == d.vendor then
        local t = F.Market.thresholds(settings(), d.vendor)
        local gain = d.vendor - unit
        local total = gain * pre.quantities[item.id]
        local belowUnit = gain < math.max(1, t.vendorMinProfit)
        if gain > 0 and (belowUnit or total < t.vendorMinDeal or gain / unit < t.vendorMinROI) then
            if item.kind == "gear" then
                local keys = F.AH.cachedKeys(item)
                local seen = pre.prices[item.id]
                for _, k in ipairs(keys or {}) do
                    if not seen or not seen[versionName(k)] then
                        return "exact"
                    end
                end
            end
            d.review = belowUnit and "unit" or total < t.vendorMinDeal and "total" or "roi"
            return "review"
        end
    end
    return true
end

local function bulkResults(batch, pre, low)
    local now, kept = clock(), 0
    local changedOrder, present = false, {}
    for _, d in ipairs(D.list) do
        local index = batch.keySet[d.key]
        if
            index
            and index >= pre.first
            and index <= pre.last
            and screening(batch, d.key)
            and not (batch.leads and batch.leads[d.key])
        then
            local item = batch.items[index]
            local retry = uncertain(pre, low, item)
            local price = not retry and low[item.id]
            local endings = price and item.kind == "gear" and not d.anyEnding and pre.endings[item.id]
            local unit = item.kind == "commodity" and price or endings and endings[item.name]
            price = unit or price
            if d.verified and d.verified >= batch.startAt and batch.wasVerified[d] ~= d.verified then
                batch.live[d.key] = nil
                batch.promoted = batch.promoted or {}
                batch.promoted[d.key] = true
                batch.done = batch.done + 1
                batch.exact = (batch.exact or 0) + 1
            elseif pre.changed and pre.changed[d.key] then
                present[index] = "exact"
            else
                local previous = d
                if retry then
                    present[index] = "retry"
                elseif not price then
                    d = nil
                elseif item.kind == "gear" then
                    if endings and not unit or above(d.key, price, d) then
                        present[index] = "retry"
                        price, unit = nil, nil
                    end
                elseif item.kind ~= "item" then
                    d = screenRoutes(d, price)
                end
                if not d then
                    invalidateScanRows(previous.key, item.id)
                else
                    present[index] = present[index] or true
                    changedOrder = changedOrder or previous ~= d or d.verified ~= nil
                    for route in D.eachRoute(d) do
                        route.verified, route.provisional, route.tried = nil, price and now or nil, now
                        route.browseUnit, route.checkFailed = unit or nil, nil
                    end
                end
            end
        end
        if d then
            kept = kept + 1
            if D.list[kept] ~= d then
                D.list[kept] = d
            end
        end
    end
    for i = #D.list, kept + 1, -1 do
        D.list[i] = nil
    end
    if changedOrder then
        table.sort(D.list, order)
        indexDeals()
    end
    for i = pre.first, pre.last do
        local key = batch.keys[i]
        if screening(batch, key) then
            batch.live[key] = nil
            if batch.leads and batch.leads[key] then
                present[i] = pre.changed and pre.changed[key] and "exact"
                    or screenReview(batch, pre, low, i, batch.leads[key], now)
            end
            if not present[i] then
                batch.settled = batch.settled + 1
                batch.done = batch.done + 1
            elseif present[i] == "retry" then
                batch.live[key] = "retry"
                batch.unresolved = (batch.unresolved or 0) + 1
            elseif present[i] == "exact" then
                batch.live[key] = true
            elseif batch.liveLimit > 0 and present[i] ~= "review" then
                batch.liveLimit = batch.liveLimit - 1
                batch.live[key] = true
            else
                batch.provisional = batch.provisional + 1
                batch.done = batch.done + 1
            end
        end
    end
    if not batch.retryOnly then
        batch.screened = pre.last
    end
    if not batch.nextFirst and next(batch.live) then
        D.startLive(batch)
    else
        finishBatch(batch)
    end
end

-- Called every frame while the first query waits: once it is answered (or D.PRE_WAIT passed),
-- each item is settled from it or gets its exact search.
function D.preStep(batch)
    local pre = batch.pre
    if not pre then
        return false
    end
    if preWaiting(pre) then
        return true
    end
    if D.pre == pre then
        closePre()
    end
    batch.pre = nil
    local low = pre.full and not pre.foreign and not pre.failed and pre.house == F.Engine.scope() and lowestOf(pre)
    if low and pre.prices then
        batch.prices = batch.prices or {}
        for id, prices in pairs(pre.prices) do
            if not (pre.rejected and pre.rejected.ids[id] or pre.changedIDs and pre.changedIDs[id]) then
                batch.prices[id] = { prices = prices, at = pre.at, scope = pre.house }
            end
        end
    end
    local last = pre.last
    if last < batch.total then
        batch.nextFirst = last + 1
    end
    if batch.bulk then
        local rejected = pre.rejected
        F.Log.trace(
            "batch.browse",
            "%s %d ids, %d pages, %d usable rows, %d empty, %d malformed, %s",
            pre.wide and "house" or "keys",
            #pre.ids,
            pre.pages + 1,
            #pre.rows,
            rejected and rejected.empty or 0,
            rejected and rejected.count - rejected.empty or 0,
            pre.reason or (low and "complete" or pre.foreign and "foreign" or pre.failed and "failed" or "timeout")
        )
        if pre.interrupted or pre.overflow and #pre.ids > 1 then
            if pre.overflow then
                batch.limit = math.max(1, math.floor(#pre.ids / 2))
            end
            batch.nextFirst = pre.first
        elseif
            not pre.wide
            and batch.total - pre.first + 1 >= D.BULK_RECOVERY
            and (not low or not next(low))
            and pre.house == F.Engine.scope()
        then
            batch.wide, batch.nextFirst = true, pre.first
        else
            bulkResults(batch, pre, low)
        end
        return true
    end
    for i = pre.first, last do
        if D.batch ~= batch or not batch.active then
            return true
        end
        local key, item = batch.keys[i], batch.items[i]
        local settled
        if not (pre.changed and pre.changed[key]) and not uncertain(pre, low, item) then
            local price = low[item.id]
            if batch.screenPrices then
                if item.kind == "commodity" and not price and next(low) and not pre.rejected then
                    settled = "absent"
                end
            elseif not price then
                settled = "absent"
            elseif item.kind ~= "item" then
                -- Gear and commodities: the browse price is one unit's (an item stack's is not).
                if not (batch.leads and batch.leads[key]) and above(key, price) then
                    settled = "price"
                end
            end
        end
        batch.send(key, settled, nil, nil, pre.at)
    end
    F.Engine.changed()
    return true
end

-- Whether the list is old enough for the quick check (D.QUICK_AGE).
function D.quickDue(now)
    return D.quickDone or now - math.max(D.listAt or 0, D.quickAt or 0) >= D.QUICK_AGE
end

-- Starts the quick check (D.QUICK_AGE) when it is due and nothing else waits. More than
-- D.PRE_IDS items need another query in the next idle frame (D.quickDone holds the IDs asked).
function D.quickCheck(now)
    if not D.quickDue(now) then
        return false
    end
    if
        D.pre
        or D.search
        or #D.list == 0
        or F.AH.queryHeld("browse", 2)
        or (D.batch and D.batch.active)
        or not F.AH.canSearchKeys()
        or browseForeign(nil)
        -- Peeked: the one message a stuck throttle lets through is not spent on background work.
        or not F.AH.ready(true)
        or F.Scan.blocking()
        or F.Trade.busy()
        or F.Sniper.inFlight()
        or (F.AH.nativeShown and F.AH.nativeShown())
    then
        return false
    end
    if not D.quickDone then
        D.quickDone = {}
    end
    local ids, idSet = {}, {}
    for _, d in ipairs(D.shown()) do
        local item = U.parseKey(d.key)
        if item and item.kind ~= "gear" and not idSet[item.id] and not D.quickDone[item.id] then
            idSet[item.id] = true
            ids[#ids + 1] = item.id
            if #ids >= D.PRE_IDS then
                break
            end
        end
    end
    if #ids == 0 then
        D.quickDone, D.quickAt = nil, now
        return false
    end
    for _, id in ipairs(ids) do
        D.quickDone[id] = true
    end
    F.Sniper.yield()
    local pre = { quick = true, ids = ids, idSet = idSet, rows = {}, pages = 0, at = now }
    D.pre = pre
    F.AH.claimQuery(pre, "browse", "quickCheck", 2)
    if not pcall(F.AH.searchKeys, ids) then
        F.AH.releaseQuery(pre)
        D.pre, D.quickDone, D.quickAt = nil, nil, now
        return false
    end
    F.Log.trace("quick.check", "%d items asked", #ids)
    return true
end

-- Every frame while the quick check waits: once answered (or D.PRE_WAIT passed), the deals the
-- answer proves stale leave the list. An answer not whole, or another query's, removes nothing.
function D.quickStep()
    local pre = D.pre
    if not F.AH.isOpen() then
        F.AH.releaseQuery(pre)
        D.pre, D.quickDone = nil, nil
        return
    end
    if preWaiting(pre) then
        return
    end
    closePre()
    local low = pre.full and not pre.foreign and not pre.failed and lowestOf(pre)
    if not low then
        D.quickDone, D.quickAt = nil, clock()
        F.Log.trace("quick.check", "no whole answer: nothing removed")
        return
    end
    local removed = 0
    for i = #D.list, 1, -1 do
        local d = D.list[i]
        local item = U.parseKey(d.key)
        local price = item and low[item.id]
        local fresh = (d.verified or 0) >= pre.at or (d.found or 0) >= pre.at
        local stale = false
        if item and pre.idSet[item.id] and not fresh and not uncertain(pre, low, item) and not awaited(d.key) then
            if not price then
                stale = true
            elseif item.kind == "commodity" then
                -- A commodity's browse price is one unit's (an item stack's is not).
                stale = above(d.key, price, d)
            end
        end
        if stale then
            invalidateScanRows(d.key, item.id)
            table.remove(D.list, i)
            removed = removed + 1
        end
    end
    F.Log.trace("quick.check", "%d items answered, %d deals removed", #pre.ids, removed)
    if removed > 0 then
        F.Log.add(
            "scan",
            string.format(
                F.Locale.text("Quick check: %d deals nobody sells any more or without profit removed."),
                removed
            )
        )
        F.Engine.changed()
    end
end

-- How long Check all took, in the log: the measure the 30 seconds are judged by in the game.
function D.reportBatchTime(batch)
    if batch.timeReported or not batch.startAt then
        return
    end
    batch.timeReported = true
    local seconds = clock() - batch.startAt
    local exact = batch.preciseAt and precise() - batch.preciseAt or seconds
    F.Log.stat("batch." .. tostring(batch.scope) .. ".s", exact)
    if batch.total > 0 then
        F.Log.stat("batch.perItem.s", exact / batch.total)
    end
    if batch.reused then
        F.Log.stat("batch.reused", batch.reused)
    end
    F.Log.trace(
        "batch.end",
        "%s %d items in %.1fs, settled %d, no answer %d, stalls %d, provisional %d, verified %d, fallback %d",
        tostring(batch.scope),
        batch.total,
        exact,
        batch.settled or 0,
        batch.failed or 0,
        batch.stalls or 0,
        batch.provisional or 0,
        batch.exact or 0,
        batch.unresolved or 0
    )
    D.lastBatch = {
        scope = batch.scope,
        total = batch.total,
        seconds = seconds,
        reused = batch.reused or 0,
        settled = batch.settled or 0,
        bulk = batch.bulk,
        provisional = batch.provisional or 0,
        exact = batch.exact or 0,
        failed = batch.failed,
    }
    if batch.bulk then
        F.Log.add(
            "scan",
            string.format(
                F.Locale.text(
                    "Check all: %d items in %d s (%d verified, %d price only, %d removed, %d without an answer)."
                ),
                batch.total,
                math.floor(seconds + 0.5),
                batch.exact or 0,
                batch.provisional,
                batch.settled or 0,
                batch.failed
            )
        )
        return
    end
    F.Log.add(
        "scan",
        string.format(
            F.Locale.text("Check all: %d items in %d s (%d settled by price checks, %d without an answer)."),
            batch.total,
            math.floor(seconds + 0.5),
            batch.settled or 0,
            batch.failed
        )
    )
end

function D.batchRetry()
    local batch = D.batch
    if D.pre and D.pre.quick then
        D.quickStep()
    elseif D.pre and (D.pre.batch ~= batch or not F.AH.isOpen()) then
        F.AH.releaseQuery(D.pre)
        D.pre = nil -- its batch ended or was cancelled: nothing waits for the answer
    end
    if not batch or not batch.active or not F.AH.isOpen() then
        return
    end
    if batch.resolving then
        resolveBatch(batch)
        return
    end
    if batch.pre then
        D.preStep(batch)
        return
    end
    if batch.liveCursor and not next(batch.pending) and not batch.heldKeys then
        D.startLive(batch)
        return
    end
    local first = batch.nextFirst
    if first and not next(batch.pending) then
        if D.search or D.foreground() then
            return
        end
        batch.nextFirst = nil
        sendBatch(batch, first)
        return
    end
    -- Held searches first: the player's Check all should start the moment the scan settles, not
    -- after the unanswered ones have been tried again.
    local held = batch.heldKeys
    if held and #held > 0 and not F.Scan.blocking() then
        batch.heldKeys, batch.heldSet = nil, nil
        for _, key in ipairs(held) do
            if D.batch ~= batch then
                return
            end
            batch.send(key)
        end
    end
end

-- The items still without an answer after the second try, named in the chat once. On WoW Forever
-- the server does not answer a search for an item nobody else sells.
function D.reportUnanswered(batch)
    local names = {}
    for _, key in ipairs(batch.failedKeys) do
        local item = U.parseKey(key)
        local name = item and (U.itemInfo(item.id) or item.name) or key
        names[#names + 1] = name
    end
    batch.unanswered = names
    if batch.missingIDs then
        local missing = {}
        for _, id in ipairs(batch.missingIDs) do
            local name = U.itemInfo(id) or string.format(F.Locale.text("Item %d"), id)
            names[#names + 1] = name
            missing[#missing + 1] = name
        end
        F.Log.add(
            "scan",
            string.format(F.Locale.text("Could not load auction data for %s."), table.concat(missing, ", "))
        )
        if #batch.failedKeys == 0 then
            return
        end
    end
    F.Log.add(
        "scan",
        string.format(
            F.Locale.text(
                "no answer for: %s. Either nobody else sells them, or the server did not answer their search: the next check searches them by name."
            ),
            table.concat(names, ", ", 1, #batch.failedKeys)
        )
    )
end

function D.batchProgress(scope)
    local batch = D.batch
    if not batch or scope and batch.scope ~= scope then
        return 0, 0, false, 0
    end
    local skipped = batch.active and batch.missingIDs and #batch.missingIDs or 0
    return batch.done + skipped, batch.total + skipped, batch.active, batch.failed
end
