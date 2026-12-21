-- Each run gets a fresh test client. Build the inputs before starting the timer.
local F = ForeverFlip
local Data, Deals, UI = F.Data, F.Deals, F.UI
local settings = F.db.settings
settings.autoVerify, settings.autoScan, settings.sniper = false, false, false
local metrics = { logical_frames = 0, semantic_assertions = 0 }
local function check(condition, message, key)
    if not condition then
        error(message .. " " .. tostring(key or ""))
    end
    metrics.semantic_assertions = metrics.semantic_assertions + 1
end

local function sample()
    metrics.heap_peak_kb = math.max(metrics.heap_peak_kb, collectgarbage("count"))
end

local function slice()
    metrics.logical_frames = metrics.logical_frames + 1
    assert(metrics.logical_frames < 100000, "The workload did not finish")
    sample()
end

local function frame()
    run(0.05)
    slice()
end

local function idle()
    run(5)
    assert(not F.db.errors or not F.db.errors[1], "The addon logged an error")
    metrics.heap_after_idle_kb = collectgarbage("count")
    collectgarbage("collect")
    collectgarbage("collect")
    metrics.heap_after_gc_kb = collectgarbage("count")
end

local scenarios = {}
function scenarios.histories(sizes)
    local home, neutral = F.Transfer.houses("out")
    local a, b = Data.market(F.db, home).history, Data.market(F.db, neutral).history
    local day = math.floor(now / 86400)
    local n, split = sizes.histories, math.floor(sizes.histories / 2)
    assert(a ~= b)
    for i = 1, n do
        local history = i <= split and a or b
        local price = 200 + i % 191
        history["i:" .. (100000 + i)] = {
            days = {
                { d = day - 1, m = 100, min = 95, n = 10, s = 3 },
                { d = day, m = price, min = price - 10, n = 20, s = 5 },
            },
            scan = { at = now, market = price, low = price - 10 },
            units = 20,
        }
    end
    return { home = split, neutral = n - split, sales = 8 * n, packed = n }, function()
        local packed = 0
        -- Age both houses by the normal grace period before the second pass.
        for _, at in ipairs({ now, now + Data.REPACK_AFTER + 1 }) do
            for _ = 1, math.ceil(n / 256) + 3 do
                packed = packed + Data.repackStep(F.db, 256, at)
                slice()
            end
        end
        local result = { home = 0, neutral = 0, sales = 0, packed = packed }
        for _, history in ipairs({ a, b }) do
            Data.borrowDays(function()
                for key, h in pairs(history) do
                    local i = tonumber(key:match("^i:(%d+)$")) - 100000
                    check((i <= split) == (history == a), "Wrong house", key)
                    local side = history == a and "home" or "neutral"
                    result[side] = result[side] + 1
                    local price, scan, days = 200 + i % 191, h.scan, h.days
                    check(scan.market == price and scan.low == price - 10 and scan.at == now, "Scan price changed", key)
                    check(
                        #days == 2 and days[1].d == day - 1 and days[1].m == 100 and days[1].s == 3,
                        "Old day changed",
                        key
                    )
                    check(
                        days[2].d == day and days[2].m == price and days[2].min == price - 10 and days[2].s == 5,
                        "New day changed",
                        key
                    )
                    check(h.units == 20 and days[1].n == 10 and days[2].n == 20, "Unit count changed", key)
                    check(rawget(h, "sz") and rawget(h, "dz") and not rawget(h, "days"), "Opened history", key)
                    result.sales = result.sales + days[1].s + days[2].s
                    if result[side] % 256 == 0 then
                        sample()
                    end
                end
            end)
        end
        return result
    end
end

function scenarios.deals(sizes)
    local list, total, spend = {}, 0, 0
    for i = 1, sizes.deals do
        local key, qty, price, risk = "c:" .. (500000 + i), 1 + i % 4, 400 + i % 211, i % 9
        local cost = (i % 5 == 0 and 900 or 100 + i % 37) * qty
        local gross = price * qty
        local profit = gross - math.floor(gross * 0.05 + 0.5) - cost - risk
        total, spend = total + profit, spend + cost
        list[i] = { key = key, mode = "flip", qty = qty, cost = cost, exit = price, risk = risk, profit = profit }
    end
    UI.show("deals:all")
    local view = UI.dealView()
    UI.dealSort, UI.dealDescending = 5, true
    return { rows = #list, profit = total, cost = spend }, function()
        local history = Data.market(F.db, F.Engine.scope()).history
        local estimate, score = UI.common.dealReaders(history, now)
        local sorted = UI.common.orderDeals(list, view, false, now, estimate, score)
        slice()
        local copy = {}
        for i, d in ipairs(sorted) do
            copy[#sorted - i + 1] = d
        end
        local repeated = UI.common.orderDeals(copy, view, false, now, estimate, score)
        local result = { rows = #repeated, profit = 0, cost = 0 }
        local prev
        for i, d in ipairs(repeated) do
            check(d == sorted[i], "The second sort moved a deal", d.key)
            check(
                not prev or prev.profit > d.profit or prev.profit == d.profit and prev.key < d.key,
                "Profit order changed",
                d.key
            )
            local quote = Deals.checkDeal(d, d.exit, now)
            check(quote.qty == d.qty and quote.price == d.exit and quote.cost == d.cost, "The quote changed", d.key)
            check(quote.profit == d.profit, "Wrong cut or deposit", d.key)
            result.profit, result.cost = result.profit + quote.profit, result.cost + quote.cost
            prev = d
            if i % 256 == 0 then
                sample()
            end
        end
        slice()
        return result
    end
end

local function lots(count, vendor)
    local cost, units = 0, 0
    for i = 1, count do
        local id, unit, qty = 500000 + i, 40 + i % 37, 2 + i % 4
        addItem(id, "Cloth " .. i, vendor, "commodity")
        addAuction(id, unit, qty)
        cost, units = cost + unit * qty, units + qty
    end
    return { rows = count, units = units, cost = cost }
end

function scenarios.scan(sizes)
    local expected = lots(sizes.scan_ids, 0)
    local history = Data.market(F.db, F.Engine.scope()).history
    return expected,
        function()
            assert(F.Scan.start())
            fire("REPLICATE_ITEM_LIST_UPDATE")
            while F.Scan.busy() do
                frame()
            end
            local last = assert(F.Scan.last)
            check(last.skipped == 0 and last.stats.items == sizes.scan_ids, "Incomplete Full Scan")
            local result = { rows = 0, units = 0, cost = 0 }
            for i, item in ipairs(auctions) do
                local h = history["c:" .. item.item]
                check(h and h.scan and h.scan.market == item.buyout / item.count, "Full Scan price", i)
                check(h.units == item.count, "Full Scan quantity", i)
                result.rows = result.rows + 1
                result.units, result.cost = result.units + h.units, result.cost + h.units * h.scan.market
            end
            return result
        end
end

function scenarios.quick(sizes)
    enableBrowse(100)
    local expected, sniper = lots(sizes.quick_rows, 0), F.Sniper
    return expected,
        function()
            assert(sniper.startQuick())
            while sniper.quick do
                if browsePendingNow() then
                    browseAnswer()
                end
                frame()
            end
            check(sniper.rounds == 1 and sniper.lastQuick.items == sizes.quick_rows, "Incomplete Quick Scan")
            local result = { rows = 0, units = 0, cost = 0 }
            for i, item in ipairs(auctions) do
                local low = sniper.low(item.item)
                check(low and low.price == item.buyout / item.count, "Quick Scan price", i)
                check(low.qty == item.count, "Quick Scan quantity", i)
                result.rows = result.rows + 1
                result.units, result.cost = result.units + low.qty, result.cost + low.qty * low.price
            end
            return result
        end
end

function scenarios.check_all(sizes)
    local n = sizes.visible_check_all_rows
    local expected = lots(n, 100)
    enableBrowse(100)
    fullScan()
    UI.show("deals:all")
    UI.dealSort, UI.dealDescending = 5, true
    UI.refresh()
    assert(#UI.dealSorted == n)
    local order = {}
    for i, d in ipairs(UI.dealSorted) do
        order[i] = d.key
    end
    return expected,
        function()
            UI.checkStatuses()
            local batch = assert(Deals.batch)
            check(batch.total == n and batch.scope == "deals:all", "Wrong Check All selection")
            for i, key in ipairs(order) do
                check(batch.keys[i] == key, "Check All order", i)
            end
            while batch.active do
                if browsePendingNow() then
                    browseAnswer()
                elseif Deals.search and not Deals.search.waitKey then
                    answer()
                end
                frame()
            end
            check(batch.failed == 0 and batch.done == n, "Incomplete Check All")
            local result = { rows = batch.done, units = 0, cost = 0 }
            local verified = 0
            for i, item in ipairs(auctions) do
                local d = Deals.get("c:" .. item.item)
                check(d and d.cost == item.buyout and d.qty == item.count, "Changed Check All lot", i)
                check(d.profit == 100 * item.count - item.buyout, "Changed vendor profit", i)
                verified = verified + (d.verified and 1 or 0)
                result.units, result.cost = result.units + d.qty, result.cost + d.cost
            end
            check(verified > 0 and verified + (batch.provisional or 0) == n, "Wrong Check All verification state")
            metrics.verified, metrics.provisional = verified, batch.provisional or 0
            return result
        end
end

function scenarios.sync()
    local home, neutral = F.Transfer.houses("out")
    local S, at = F.Share, now - 60
    local legacy = "FF1|" .. neutral .. "|" .. S.enc(at) .. "|c:10,a,9,2"
    local current = "FF3|"
        .. home
        .. "|"
        .. S.enc(at)
        .. "|c:10,2s,28,5,0.28.2s.5.4//fc."
        .. S.enc(32500)
        .. "."
        .. S.enc(825000)
        .. ".k/sh.0.4/0.2s"
    ForeverFlipShared = {
        generated = now,
        scans = { legacy, current },
        official = { [neutral] = at, [home] = at },
        revisions = { [neutral] = "aa.01", [home] = "ab.01" },
    }
    settings.shareReceive = true
    return { legacy = 10, current = 100, sold = 4, perDay = 3.25, sure = 0.825 }, function()
        F.Raw.startImport()
        while F.Raw.job do
            frame()
        end
        local old, new = F.db.markets[neutral].history["c:10"], F.db.markets[home].history["c:10"]
        check(old.shared.min == 9 and old.shared.n == 2, "Wrong FF1 listing")
        check(not old.shared.sure and not old.shared.perDay, "FF1 invented a forecast")
        check(new.shared.min == 80 and new.shared.n == 5 and new.days[1].s == 4, "Wrong FF3 listing")
        local rate = Deals.rateOf("c:10", new, 100, now)
        check(rate.known and rate.perDay == new.shared.perDay, "Wrong sale estimate")
        return {
            legacy = old.shared.m,
            current = new.shared.m,
            sold = new.days[1].s,
            perDay = rate.perDay,
            sure = Deals.sureOf("c:10", 100, 1, now),
        }
    end
end

function scenarios.crafting()
    local C = F.Crafting
    local history = Data.market(F.db, F.Engine.scope()).history
    for id = 61, 64 do
        addItem(id, "Item " .. id, 0, "commodity")
        local key, price = "c:" .. id, id == 61 and 10 or 500
        history[key] = { scan = { market = price, low = price, at = now } }
        F.Trade.prices[key] = { rows = { { unit = price, qty = 100 } }, at = now }
    end
    F.Engine.char().recipes = {
        [100] = { name = "Bars", out = 62, n = 2, r = { { 61, 3 } }, learned = true },
        [101] = { name = "Part", out = 63, n = 1, r = { { 62, 1 } }, learned = true },
        [102] = { name = "Plate", out = 64, n = 1, r = { { 63, 2 } }, learned = true },
    }
    return { recipes = 3, cost = 30, output = 2, spend = 60, ore = 6 }, function()
        local rows = C.profits(true)
        local row = assert(C.rowByID(rows, 102))
        check(row.route == "auction" and row.profit == row.value - 30, "Wrong craft profit")
        local plan = assert(C.plan(102, row, 2, { anySales = true }))
        local order = C.materialOrder(plan)
        check(#order == 1 and order[1].id == 61 and order[1].total == plan.spend, "Wrong purchase order")
        check(plan.cost == plan.spend and plan.profit == row.profit * 2, "The plan and recipe disagree")
        slice()
        return { recipes = #rows, cost = row.cost, output = plan.output, spend = plan.spend, ore = order[1].qty }
    end
end

return function(name, sizes)
    local expected, workload = scenarios[name](sizes)
    collectgarbage("collect")
    metrics.heap_before_kb = collectgarbage("count")
    metrics.heap_peak_kb = metrics.heap_before_kb
    return expected,
        function()
            local result = workload()
            sample()
            return result
        end,
        idle,
        metrics
end
