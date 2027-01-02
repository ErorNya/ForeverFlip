-- Advisor: what to do next with the money, the stock and the time (the Advisor pages).
--
-- Measured on a save of WoW Forever (one house, three full scans in 75 minutes): the cheap lots of a
-- full scan were gone within the hour, new ones came at 15-22 gold an hour, nearly all the profit of
-- a small character came from selling its own loot, and half its money sat in stock that did not
-- sell. So the Advisor ranks by gold per gold per day (turnover), measures what the sniper finds,
-- reviews the stock against the market, says what to gather, compares the houses, names who
-- undercuts the player, and keeps the stock of every character.
--
-- A service: it reads the other services and the saved data, never the UI and never the auction
-- house API (the rows it reads come from AH through Trade and Deals). Nothing here buys, posts or
-- cancels: every action stays a click of the player's.
local F = ForeverFlip
local U = F.Util
local A = {}
F.Advisor = A

local function clock()
    return F.Engine.clock()
end

local function char(owner)
    return F.Data.char(F.db, owner or F.Engine.owner())
end

local function historyOf(scope)
    return F.Data.market(F.db, scope or F.Engine.scope()).history
end

-- The pages are drawn up to four times a second while something changes. Houses compares every item
-- of every scanned house of the realm, Warehouse prices every item of every character: their lists
-- are kept for A.CACHE_SECONDS per auction house, and a new snapshot or scan of the bags clears
-- Warehouse's (Architecture: nothing heavy in a single frame).
A.CACHE_SECONDS = 30
local cache = {}
A.cache = cache
-- Between-houses is also event driven.  A page may use the last completed rows, and it starts a
-- realm-wide comparison only when a full scan came since (Analytics.opened), never by a price-age timer.
local housesPending
-- Whether the list kept under `name` still stands, and what it must match.
local function kept(name, seconds)
    local scope, now = F.Engine.scope(), clock()
    local owner = F.Engine.owner()
    local live = name == "plan" or name == "counts" or name == "basket"
    local wallet = live and F.Engine.wallet()
    local version = live and F.Engine.version
    local c = cache[name]
    local hit = F.Data.sameMarket(c, scope, F.db.markets[scope])
        and c.owner == owner
        and c.wallet == wallet
        and c.version == version
        and now >= c.at
        and now - c.at < (seconds or A.CACHE_SECONDS)
    return hit, scope, now, owner, wallet, version
end
local function cached(name, fn, seconds)
    local hit, scope, now, owner, wallet, version = kept(name, seconds)
    local c = cache[name]
    if F.Log.dev() then
        F.Log.cache(name, hit, c and type(c.result[1]) == "table" and #c.result[1] or 0, c and now - c.at)
    end
    if hit then
        return unpack(c.result)
    end
    local result = { F.Data.reading(fn) }
    cache[name] = F.Data.stampMarket({
        at = now,
        result = result,
        owner = owner,
        wallet = wallet,
        version = version,
    }, scope, F.db.markets[scope])
    return unpack(result)
end

local function nameOf(key, id)
    local item = U.parseKey(key)
    id = id or (item and item.id)
    local name = id and U.itemInfo(id)
    if name then
        return name
    end
    if id then
        F.AH.requestItem(id)
    end
    if item and item.name and item.name ~= "" then
        return item.name
    end
    return id and ("item:" .. id) or key
end

local function usualOf(key, history)
    local h = key and history[key]
    local usual = h and not U.otherLanguage(key) and F.Market.usual(h)
    if U.finite(usual) and usual > 0 then
        return usual, h
    end
end

-- Usual price and Est./day (at the usual price) of an item, and its history; nil without a price.
function A.estimate(key, history, job, over)
    history = history or historyOf()
    local usual, h = usualOf(key, history)
    if not usual then
        return nil
    end
    local sale = F.Deals.saleability(key, h, usual, job and job.now or clock(), history, job, over)
    if not sale then
        return false
    end
    local perDay = sale.known and U.finite(sale.perDay) and sale.perDay or nil
    return usual, perDay, h
end

-- Money

-- Bought from the shopping list or to disenchant: for the player's own use, not to sell.
function A.ownUse(p)
    return p.mode == "shop" or p.mode == "disenchant"
end

-- Stock the player removed from Stock review or By item (it was sold or used outside the addon, which
-- never saw it go): p.hidden holds the units it had then, and Data.stockLeft leaves them out. The
-- record and its cost stay for the Journal; the row comes back with the units of a new purchase.
function A.stockHidden(p)
    return type(p) == "table" and U.finite(p.hidden) and (p.qty or 0) <= p.hidden
end

-- `scope`: the characters By item shows (Analytics.characters), else this one.
function A.hideStock(key, scope)
    local done = false
    for _, who in ipairs(F.Analytics.characters(scope)) do
        local p = type(key) == "string" and type(who.data.positions) == "table" and who.data.positions[key]
        if type(p) == "table" and F.Data.stockLeft(p) > 0 then
            p.hidden, done = p.qty, true
        end
    end
    return done
end

-- Rows the player removed from the other Advisor tabs (right-click, after a confirmation), by tab
-- and row: db.advisorHidden[tab][id] = when. Removing hides the row only; the prices, rivals and
-- stock it was made of stay, and Settings > Data > Reset Advisor rows brings every one back.
A.HIDE_TABS = { gather = true, houses = true, rivals = true, chars = true, merchants = true, learn = true }

function A.rowId(tab, e)
    if type(e) ~= "table" then
        return nil
    end
    if tab == "houses" then
        return tostring(e.key) .. "|" .. tostring(e.from) .. "|" .. tostring(e.to)
    elseif tab == "learn" then
        return tostring(e.spell)
    elseif tab == "rivals" then
        return e.name and tostring(e.name) or nil
    elseif tab == "merchants" then
        return tostring(e.key or e.name) .. "|" .. tostring(e.npc or "")
    end
    return e.key and tostring(e.key) or nil
end

local function hiddenOf(tab)
    local all = F.db and type(F.db.advisorHidden) == "table" and F.db.advisorHidden
    return all and type(all[tab]) == "table" and all[tab] or nil
end

-- `list` without the rows the player removed from tab `tab`.
function A.visible(tab, list)
    local hidden = hiddenOf(tab)
    if not hidden or next(hidden) == nil or type(list) ~= "table" then
        return list
    end
    local out = {}
    for _, e in ipairs(list) do
        local id = A.rowId(tab, e)
        if not (id and hidden[id]) then
            out[#out + 1] = e
        end
    end
    return out
end

function A.hideRow(tab, e)
    local id = A.HIDE_TABS[tab] and A.rowId(tab, e)
    if not id or not F.db then
        return false
    end
    F.db.advisorHidden = type(F.db.advisorHidden) == "table" and F.db.advisorHidden or {}
    F.db.advisorHidden[tab] = type(F.db.advisorHidden[tab]) == "table" and F.db.advisorHidden[tab] or {}
    F.db.advisorHidden[tab][id] = F.Engine.clock()
    return true
end

-- How many rows are removed, over every tab, stock of every character included; with `restore`, they
-- all come back.
function A.hiddenRows(restore)
    local n = 0
    for _, rows in pairs(F.db and type(F.db.advisorHidden) == "table" and F.db.advisorHidden or {}) do
        for _ in pairs(type(rows) == "table" and rows or {}) do
            n = n + 1
        end
    end
    for _, c in pairs(F.db and F.db.chars or {}) do
        for _, p in pairs(type(c) == "table" and type(c.positions) == "table" and c.positions or {}) do
            if type(p) == "table" and p.hidden then
                n = n + (F.Data.stockLeft(p) < (p.qty or 0) and 1 or 0)
                p.hidden = not restore and p.hidden or nil
            end
        end
    end
    if restore and F.db then
        F.db.advisorHidden = nil
    end
    return n
end

-- Gold on hand and the cost of the stock held.
function A.capital()
    local cash = F.Engine.wallet()
    local stock = 0
    for _, p in pairs(char().positions) do
        if not A.ownUse(p) then
            local _, cost = F.Data.stockLeft(p)
            stock = stock + (U.finite(cost) and cost or 0)
        end
    end
    local total = cash + stock
    return { cash = cash, stock = stock, total = total, stockShare = total > 0 and stock / total or 0 }
end

-- What a deal is expected to bring: a resale's profit weighted by Sale chance
-- and what is left when it does not (Market.expectedProfit); a merchant always pays.
-- A market reset of an item nobody was seen to buy has no Sale chance, and looking for one again in the site's
-- figures and in similar items took a third of the plan's time. No answer stands for A.SILENT_KEEP seconds while
-- the deal stays the same, as the Expected figure of Deals does.
A.SILENT_KEEP = 10
local silent = setmetatable({}, { __mode = "k" })
function A.gain(d)
    if d.forecast and (d.mode == "flip" or d.mode == "median") then
        local kept, now = silent[d], clock()
        if
            kept
            and kept.forecast == d.forecast
            and kept.exit == d.exit
            and kept.qty == d.qty
            and now >= kept.at
            and now - kept.at < A.SILENT_KEEP
        then
            return 0
        end
        local p = F.Deals.dealSaleChance(d)
        silent[d] = not p
                and not F.Deals.estimatesDue()
                and { forecast = d.forecast, exit = d.exit, qty = d.qty, at = now }
            or nil
        -- A missing forecast cannot justify spending the projected profit.
        return p and F.Market.dealExpected(d, p) or 0
    end
    if d.mode ~= "vendor" and U.finite(d.ev) then
        return d.ev
    end
    return d.profit
end

-- Turnover: what a deal brings per gold put in, per day the gold is away. A vendor deal comes back
-- at once (an hour is counted); a resale as fast as the market takes its units.
function A.turnover(d)
    if type(d) ~= "table" or not U.finite(d.profit) or not U.finite(d.cost) or d.cost <= 0 then
        return nil
    end
    local days
    if d.mode == "vendor" then
        days = 0
    else
        local per = d.perDay
        if not U.finite(per) or per <= 0 then
            return nil
        end
        days = math.max(1, d.qty or 1) / per
    end
    local gain = A.gain(d)
    return gain / d.cost / math.max(days, 1 / 24), days, gain
end

-- The deals found now, fastest money first (at most n).
function A.fastDeals(n)
    local out = {}
    for _, d in ipairs(F.Deals.shown()) do
        local t, days, gain = A.turnover(d)
        if t and not d.over and d.profit > 0 and gain > 0 then
            out[#out + 1] = { deal = d, turnover = t, days = days, gain = gain }
        end
    end
    table.sort(out, function(a, b)
        if a.turnover ~= b.turnover then
            return a.turnover > b.turnover
        end
        return a.deal.key < b.deal.key
    end)
    for i = #out, (n or 5) + 1, -1 do
        out[i] = nil
    end
    return out
end

-- The item's own record: money it has lost the character so far (sales less cost and deposits),
-- with the units sold and bought; nil unless it lost at least A.LOSS.
A.LOSS = 100
function A.record(key)
    local s = char().stats[key]
    if s and U.finite(s.profit) and s.profit <= -A.LOSS then
        return -s.profit, s.sold or 0, s.bought or 0
    end
end

-- What to buy with the gold on hand: the deals with the most expected money per gold per day, as
-- many as the gold covers. Items that lost money before are left out.
function A.basket()
    local out = { money = F.Engine.wallet(), cost = 0, gain = 0, deals = {} }
    for _, f in ipairs(A.fastDeals(math.huge)) do
        local d = f.deal
        if not A.record(d.key) and out.cost + d.cost <= out.money then
            out.cost, out.gain = out.cost + d.cost, out.gain + f.gain
            out.deals[#out.deals + 1] = f
        end
    end
    return out
end

-- The stock held, against the market
-- Each position: what it cost, where it sells now (the price My items would post, Trade.quote; the
-- market's own price when the player's minimum is above it), the money it brings or loses there, the days the market needs to take it, and a
-- verdict: sell_now (sells below its cost and slowly, nothing of it sold for days, or holiday goods), vendor (a
-- merchant pays more), slow (over a week to sell), wait (below cost, but it sells fast), hold.
A.STALE_DAYS, A.SLOW_DAYS = 3, 7
function A.review(p, key, now, slice)
    now = now or clock()
    local item = U.parseKey(key)
    local qty = math.max(1, p.qty or 1)
    local unit = (p.cost or 0) / qty
    local usual, perDay, h = A.estimate(key)
    -- One price for an item on every page, with the player's rules and the expected lost deposits.
    local q = F.Trade.quote(key, item and item.id, slice)
    local exit, net, floored
    if q and not q.guess then
        if q.belowFloor then
            exit, net, floored = q.marketPost, q.marketNet, true
        else
            exit, net = q.post, q.net
        end
    end
    net = U.finite(net) and net > 0 and net or nil
    local vendor = item and F.AH.vendorPrice(item.id) or nil
    local days = U.finite(perDay) and perDay > 0 and qty / perDay or nil
    local age = math.max(0, (now - (p.since or now)) / 86400)
    local verdict
    if U.finite(vendor) and vendor > 0 and (not net or vendor >= net) then
        verdict = "vendor"
    elseif not net then
        verdict = age >= A.STALE_DAYS and "sell_now" or "wait"
    elseif not days then
        verdict = age >= A.STALE_DAYS and "sell_now" or "wait"
    elseif net < unit and days > 2 then
        verdict = "sell_now"
    elseif days > A.SLOW_DAYS then
        verdict = "slow"
    elseif net < unit then
        verdict = "wait"
    else
        verdict = "hold"
    end
    if verdict ~= "vendor" and item and F.Season.sellNow(item.id, now) then
        verdict = "sell_now"
    end
    return {
        key = key,
        name = U.realName(p.name, key) or nameOf(key),
        qty = qty,
        cost = p.cost or 0,
        unit = unit,
        exit = exit,
        floored = floored,
        net = net,
        result = net and math.floor((net - unit) * qty) or nil,
        perDay = perDay,
        days = days,
        age = age,
        usual = usual,
        long = h and h.lp or nil,
        vendor = vendor,
        verdict = verdict,
    }
end

function A.positions(now, slice)
    local out, seen = {}, {}
    for key, p in pairs(char().positions) do
        local left, cost = 0, 0
        if type(p) == "table" and not A.ownUse(p) then
            left, cost = F.Data.stockLeft(p)
        end
        if left > 0 then
            out[#out + 1] = A.review({ qty = left, cost = cost, since = p.since, name = p.name }, key, now, slice)

            local item = U.parseKey(key)
            if item then
                seen[item.id] = true
            end
        end
    end
    -- Stock the site's journal counts for the account (other characters' purchases too), unless
    -- this character's own records already list the item. Two expiries in a row: sell at the market.
    for _, row in ipairs(F.Plans and F.Plans.held() or {}) do
        if not seen[row.item] then
            seen[row.item] = true
            local key = F.AH.keyFor(row.item)
            if key then
                local e = A.review({ qty = row.held, cost = row.cost }, key, now, slice)
                e.site = true
                e.siteScope, e.siteItem = row.scope, row.item
                if row.expired >= 2 and (e.verdict == "hold" or e.verdict == "slow" or e.verdict == "wait") then
                    e.verdict = "sell_now"
                end
                out[#out + 1] = e
            end
        end
    end
    table.sort(out, function(a, b)
        if a.cost ~= b.cost then
            return a.cost > b.cost
        end
        return a.key < b.key
    end)
    return out
end

-- The sniper's catch
-- F.db.sniperStats = { since, seconds (sniper running), found, foundProfit, bought, boughtProfit }:
-- what became buyable, what of it the player bought, while the sniper ran. Its gold an hour is the
-- money this house offers to a fast buyer; the share bought tells how much of it the player takes.
function A.stats()
    local s = F.db.sniperStats
    if type(s) ~= "table" then
        s = { since = clock(), seconds = 0, found = 0, foundProfit = 0, bought = 0, boughtProfit = 0 }
        F.db.sniperStats = s
    end
    return s
end

A.FOUND_AGAIN = 600 -- the same item found again within 10 minutes is the same lot
A.foundAt, A.boughtOf = {}, {}
function A.onFound(d)
    -- Only while the sniper runs: its gold an hour is divided by the time it ran.
    if type(d) ~= "table" or not d.key or not U.finite(d.profit) or d.profit <= 0 or not F.Sniper.active() then
        return
    end
    local now = clock()
    if A.foundAt[d.key] and now - A.foundAt[d.key] < A.FOUND_AGAIN then
        return
    end
    A.foundAt[d.key] = now
    A.foundCount = (A.foundCount or 0) + 1
    if A.foundCount >= 500 then
        -- The sniper finds thousands of items in a long session: lots older than FOUND_AGAIN go.
        A.foundCount = 0
        for key, at in pairs(A.foundAt) do
            if now - at >= A.FOUND_AGAIN then
                A.foundAt[key], A.boughtOf[key] = nil, nil
            end
        end
    end
    local s = A.stats()
    s.found, s.foundProfit = s.found + 1, s.foundProfit + math.floor(d.profit)
end

function A.onBought(op)
    -- Only what was counted as found: a craft material or an older deal is not the sniper's catch.
    local at = type(op) == "table" and op.key and A.foundAt[op.key]
    if not at or clock() - at >= A.FOUND_AGAIN then
        return
    end
    local s = A.stats()
    -- Gear is bought a lot a click: one find counts once, so bought never passes found.
    if A.boughtOf[op.key] ~= at then
        A.boughtOf[op.key] = at
        s.bought = s.bought + 1
    end
    if U.finite(op.exit) and U.finite(op.cost) and U.finite(op.qty) then
        local profit = op.mode == "vendor" and op.exit * op.qty - op.cost or F.Market.net(op.exit, op.qty) - op.cost
        s.boughtProfit = s.boughtProfit + math.max(0, math.floor(profit))
    end
end

-- Gold an hour found and bought while the sniper ran; nil before 10 minutes of it.
function A.sniperRate()
    local s = A.stats()
    if s.seconds < 600 then
        return nil, s
    end
    local hours = s.seconds / 3600
    return s.foundProfit / hours, s, s.boughtProfit / hours, s.found > 0 and s.bought / s.found or nil
end

-- Time at the auction house, by day (char().activity[day] = seconds): with the day's profit of the
-- journal it gives the gold an hour at the auction house.
A.KEEP_DAYS = 30
function A.tick(elapsed)
    if not F.db or not U.finite(elapsed) or elapsed <= 0 or elapsed > 5 then
        return
    end
    if F.AH.isOpen() then
        local c = char()
        c.activity = type(c.activity) == "table" and c.activity or {}
        local day = math.floor(clock() / 86400)
        if not c.activity[day] then
            -- A new day: days older than A.KEEP_DAYS go (pruned here, not by the page that reads them).
            for old in pairs(c.activity) do
                if old < day - A.KEEP_DAYS then
                    c.activity[old] = nil
                end
            end
        end
        c.activity[day] = (c.activity[day] or 0) + elapsed
        if F.Sniper.active() then
            local s = A.stats()
            s.seconds = s.seconds + elapsed
        end
    end
    if A.bagsDirty and clock() - A.bagsDirty >= 2 then
        A.flushBags()
    end
end

-- Selling prices that learn
-- Posts of an item that nearly all sold (90% of at least 5) were priced lower than buyers would
-- pay: the next goes up to 10% above the cheapest other seller, never above the usual price.
A.ADAPT_RATE, A.ADAPT_POSTS, A.ADAPT_UP = 0.9, 5, 0.1
function A.adaptivePrice(item, price, cheapest, usual)
    if type(item) ~= "table" or not U.finite(price) or not U.finite(cheapest) or cheapest <= 0 then
        return nil
    end
    local name = item.name or (item.link and U.linkName(item.link)) or (item.id and U.itemInfo(item.id))
    local rate, r = F.Trade.rate(name)
    if not rate or not r or (r.sold + r.failed) < A.ADAPT_POSTS or rate < A.ADAPT_RATE then
        return nil
    end
    local up = cheapest * (1 + A.ADAPT_UP)
    if U.finite(usual) and usual > 0 then
        up = math.min(up, usual)
    end
    up = U.stepDown(up)
    if not U.finite(up) or up <= price then
        return nil
    end
    return up
end

-- What to gather
-- The common materials of each gathering profession. The market takes some in thousands a day and
-- others in a few dozen: in one save iron ore sold 149 a day, the heavy stone of the same veins
-- 3,872. Rows: price, Est./day, the gold a day the market takes, what the bags hold.
A.GATHER = {
    mining = {
        2770,
        2771,
        2775,
        2772,
        2776,
        3858,
        7911,
        10620,
        11370,
        2835,
        2836,
        2838,
        7912,
        12365,
        774,
        818,
        1210,
        1705,
        1206,
        1529,
        3864,
        7909,
        7910,
        12361,
        12799,
        12800,
    },
    herbalism = {
        2447,
        765,
        2449,
        785,
        2450,
        2452,
        2453,
        3820,
        3355,
        3369,
        3356,
        3357,
        3818,
        3821,
        3358,
        3819,
        4625,
        8831,
        8836,
        8838,
        8839,
        8845,
        8846,
        13463,
        13464,
        13465,
        13466,
        13467,
        13468,
    },
    skinning = { 2934, 2318, 783, 2319, 4232, 4234, 4235, 4304, 8169, 8170, 8171, 15417, 15412, 15414, 15408 },
    cloth = { 2589, 2592, 4306, 4338, 14047, 14256 },
}
A.GATHER_ORDER = { "mining", "herbalism", "skinning", "cloth" }

function A.gathering(group)
    local history = historyOf()
    local out = {}
    for _, id in ipairs(A.GATHER[group] or {}) do
        local key = F.AH.keyFor(id) or U.key("commodity", id)
        local usual, perDay, h = A.estimate(key, history)
        if usual then
            out[#out + 1] = {
                key = key,
                id = id,
                name = nameOf(key, id),
                usual = usual,
                perDay = perDay,
                market = perDay and usual * perDay or nil,
                have = F.Compat.itemCount(id, true),
                long = h and h.lp or nil,
            }
        end
    end
    table.sort(out, function(a, b)
        local x, y = a.market or -1, b.market or -1
        if x ~= y then
            return x > y
        end
        return a.id < b.id
    end)
    return out
end

-- Recipes of the character made of the group's materials: the product's value after the cut against
-- the materials at their usual price. Smelting in that save gave -17% to +5% for 13 of 16 recipes:
-- selling the ore was as good or better.
function A.processing(group)
    local wanted = {}
    for _, id in ipairs(A.GATHER[group] or {}) do
        wanted[id] = true
    end
    local history = historyOf()
    local out, prices = {}, {}
    local function priceOf(id)
        if prices[id] == nil then
            prices[id] = usualOf(F.AH.keyFor(id) or U.key("commodity", id), history) or false
        end
        return prices[id]
    end
    local function materials(r)
        local uses, mats = false, 0
        for _, m in ipairs(r.r) do
            uses = uses or wanted[m[1]] == true
        end
        for _, m in ipairs(uses and r.r or {}) do
            local usual = priceOf(m[1])
            if not usual then
                return 0
            end
            mats = mats + usual * (m[2] or 1)
        end
        return mats
    end
    for _, r in pairs(char().recipes or {}) do
        if type(r) == "table" and type(r.r) == "table" and r.out then
            local mats = materials(r)
            local product = mats > 0 and priceOf(r.out)
            if product then
                local outKey = F.AH.keyFor(r.out) or U.key("commodity", r.out)
                local item = U.parseKey(outKey)
                local value = F.Market.unitNet(r.out, item.kind, outKey, product) * math.max(1, r.n or 1)
                out[#out + 1] = { name = r.name, value = value, mats = mats, gain = (value - mats) / mats }
            end
        end
    end
    table.sort(out, function(a, b)
        return a.gain > b.gain
    end)
    return out
end

-- Other auction houses
-- The houses of the realm the player has scanned (a faction house and the neutral one can be
-- reached by one character): an item cheap in one and selling in the other, after the cut of the
-- house it is sold in (5%, a neutral one 15%). Nothing is moved by itself: the player buys, carries
-- and posts.
A.HOUSE_GAIN, A.HOUSE_PER_DAY = 0.2, 1
A.HOUSE_FRESH = 86400 -- a buy price seen longer ago may be gone: listed last, shown grey
-- Sales from shared scans alone count here only with half a day watched and several units gone,
-- and never for gear: one lot of it cancelled reads as a sale, at whatever price it asked (two
-- hours of data offered a trip worth 255 gold from one such lot).
A.HOUSE_SHARED_HOURS, A.HOUSE_SHARED_SOLD = 12, 5
local function sharedRate(key, h, usual)
    local c = type(h) == "table" and h.community
    if key:sub(1, 2) == "g:" or type(c) ~= "table" then
        return nil
    end
    if (c.h or 0) < A.HOUSE_SHARED_HOURS or (c.s or 0) < A.HOUSE_SHARED_SOLD then
        return nil
    end
    return F.Deals.communityRate(h, usual, nil, key)
end
-- A shared scan of the house newer than the player's own, or nil.
local function newerShared(h)
    local shared = type(h) == "table" and type(h.shared) == "table" and h.shared or nil
    if shared and U.finite(shared.at) and shared.at > (type(h.scan) == "table" and h.scan.at or 0) then
        return shared
    end
end
local function lowOf(h)
    if type(h) ~= "table" then
        return nil
    end
    local shared = newerShared(h)
    if shared and U.finite(shared.min) and shared.min > 0 then
        return shared.min, shared.at
    end
    local low = type(h.scan) == "table" and h.scan.low or nil
    local at = U.finite(low) and h.scan.at or nil
    if not U.finite(low) and type(h.days) == "table" and h.days[#h.days] then
        local day = h.days[#h.days]
        low, at = day.min, U.finite(day.d) and day.d * 86400 or nil
    end
    if U.finite(low) and low > 0 then
        return low, at
    end
end

-- The cheapest price known of an item: the last check of it, else the last scan.
function A.lowest(key)
    local check = F.Trade.prices and F.Trade.prices[key]
    local price = check and clock() - check.at <= A.SELLER_SECONDS and F.Trade.priceLevel(key, check.rows)
    return price or lowOf(F.Data.market(F.db, F.Engine.scope()).history[key])
end

-- A comparison can take several seconds on two busy houses. Only an explicit refresh or
-- confirmed scan requests it. During redraws we can age the rows already on screen.
A.HOUSES_SECONDS = 600
local function housesStamp()
    local parts = { tostring(F.Engine.house), tostring(F.Locale.current), tostring(U.itemRevision) }
    local live = F.Scan.last
    local realm = F.Engine.realm()
    for scope, m in pairs(F.db.markets or {}) do
        if type(scope) == "string" and type(m) == "table" and scope:sub(1, #realm + 1) == realm .. "-" then
            local last = type(m.last) == "table" and m.last.at
            if live and live.scope == scope and live.at then
                last = live.at
            end
            parts[#parts + 1] = scope
                .. "="
                .. tostring(last)
                .. "/"
                .. tostring(m.siteAt)
                .. "/"
                .. tostring(m.siteRevision)
                .. "/"
                .. tostring(m.siteSalesRevision)
                .. "/"
                .. tostring(m.siteBody)
                .. "/"
                .. tostring(m.siteSalesBody)
                .. "/"
                .. tostring(m.syncScanAt)
        end
    end
    table.sort(parts)
    return table.concat(parts, ";")
end

-- A neutral house asks five times the deposit of a faction's (15% cut besides). The game tells
-- the deposit of the house in use only, so another house's is scaled from it.
A.NEUTRAL_DEPOSIT = 5
local function depositAt(scope, item, key, price, qty)
    local deposit
    if qty then
        deposit = F.Market.postDeposit(item.id, item.kind, qty, F.Market.duration(key, qty, price))
    else
        deposit = F.Market.unitDeposit(item.id, item.kind, nil, key, price)
    end
    local there, here = scope:match("%-Neutral$") ~= nil, F.Engine.house == "Neutral"
    if there == here then
        return deposit
    end
    return there and deposit * A.NEUTRAL_DEPOSIT or deposit / A.NEUTRAL_DEPOSIT
end

-- A small stack can pay the same minimum deposit as a large one. Recheck
-- the trip with the actual stack after applying the wallet and bag limits.
function A.tripNet(row, qty)
    local item = U.parseKey(row.key)
    local net = F.Market.net(row.sell, qty, F.Engine.cutFor(row.to))
    return net - math.ceil(depositAt(row.to, item, row.key, row.sell, qty))
end

-- One item of `from` against house `to` (job: the comparison, see A.compareHouses): a row in
-- job.out when carrying it there pays.
local function compareItem(job, from, to, toHistory, cut, key, h, over)
    local out, here, now = job.out, job.here, job.now
    -- An item the other house never saw is skipped before its prices are read: on
    -- 31,000 items against 7,000 most have no counterpart. Then the gain before the
    -- deposit (which only lowers it) is checked before the sales, the costly part:
    -- most items are not worth the trip.
    local there = toHistory[key]
    local price = there and not U.otherLanguage(key) and F.Market.usual(there)
    local buy, at
    if U.finite(price) and price > 0 then
        buy, at = lowOf(h)
        local checked = from == here and job.changed and job.changed[key]
        if type(checked) == "table" and checked.at >= (at or 0) then
            buy, at = checked.low, checked.at
        end
    end
    local usual, perDay
    if buy and (price * (1 - cut) - buy) / buy >= A.HOUSE_GAIN then
        usual, perDay = A.estimate(key, toHistory, job, over)
        if usual == false then
            return false
        end
        -- A house the player never scanned twice: the shared scans' sales.
        if usual and not perDay then
            perDay = sharedRate(key, toHistory[key], usual)
        end
    end
    if usual and perDay and perDay >= A.HOUSE_PER_DAY then
        local item = U.parseKey(key)
        local sell = usual * (1 - cut) - depositAt(to, item, key, usual)
        local gain = (sell - buy) / buy
        if gain >= A.HOUSE_GAIN then
            local shared = newerShared(toHistory[key])
            local listed = shared and shared.n or toHistory[key].units
            local carry, most = F.Market.carry(perDay, listed)
            local stack = item.kind ~= "gear" and select(8, U.itemInfo(item.id)) or 1
            stack = math.max(1, tonumber(stack) or 1)
            out[#out + 1] = {
                key = key,
                name = nameOf(key),
                carry = carry,
                carryMost = most,
                slots = math.ceil(most / stack),
                stack = stack,
                listed = listed,
                from = from,
                to = to,
                buy = buy,
                sell = usual,
                gain = gain,
                profit = sell - buy,
                perDay = perDay,
                here = from == here,
                at = at,
                fresh = U.finite(at) and now - at <= A.HOUSE_FRESH or false,
            }
        end
    end
end

local function houseScopes()
    local realm = F.Engine.realm()
    local scopes = {}
    for scope in pairs(F.db.markets or {}) do
        if type(scope) == "string" and scope:sub(1, #realm + 1) == realm .. "-" then
            scopes[#scopes + 1] = scope
        end
    end
    table.sort(scopes)
    return scopes
end

-- How far the change log of each house goes.
local function changesSeen(scopes)
    local seen = {}
    for _, scope in ipairs(scopes) do
        seen[scope] = F.Share.changeCount(historyOf(scope))
    end
    return seen
end

-- The items changed since the comparison `c` kept: nil when none did, false when the logs do not tell.
local function changedItems(c)
    local keys = {}
    for _, scope in ipairs(houseScopes()) do
        if not F.Share.changesSince(historyOf(scope), c.seen[scope] or 0, keys) then
            return false
        end
    end
    return next(keys) ~= nil and keys or nil
end

-- `changed`: the only items to compare, for the rows of the comparison `kept`.
local function housesJob(stamp, why, changed, kept)
    local scopes = houseScopes()
    local legs = {}
    for i, from in ipairs(scopes) do
        for j = i + 1, #scopes do
            legs[#legs + 1] = { from = from, to = scopes[j] }
        end
    end
    if why then
        F.Log.trace("houses.compare", "%s", why)
    end
    return {
        scopes = scopes,
        legs = legs,
        leg = 1,
        out = {},
        here = F.Engine.scope(),
        now = clock(),
        stamp = stamp,
        seen = changesSeen(scopes),
        changed = changed,
        kept = kept,
    }
end

local function changedKeys(job, fromHistory, toHistory)
    job.keys, job.cursor = {}, 1
    for key in pairs(job.changed) do
        if fromHistory[key] and toHistory[key] then
            job.keys[#job.keys + 1] = key
        end
    end
end

-- The items both houses know, listed before they are compared: a scan may add items between two
-- frames. The smaller house is walked. False while the frame's share is spent; an item added
-- meanwhile starts the list again, because it can move the others in the table.
local function sharedKeys(job, leg, fromHistory, toHistory, over)
    local list = job.listing
    local revision = tostring(F.Share.historyRevision[fromHistory]) .. tostring(F.Share.historyRevision[toHistory])
    if not list or list.revision ~= revision or list.key ~= nil and rawget(list.a, list.key) == nil then
        local function size(scope)
            local last = F.db.markets[scope].last
            local stats = type(last) == "table" and last.stats
            return type(stats) == "table" and U.finite(stats.items) and stats.items or math.huge
        end
        local a, b = fromHistory, toHistory
        if size(leg.to) < size(leg.from) then
            a, b = b, a
        end
        list = { a = a, b = b, keys = {}, revision = revision }
        job.listing = list
    end
    local a, b, keys, seen = list.a, list.b, list.keys, 0
    local key = next(a, list.key)
    while key ~= nil do
        if b[key] then
            keys[#keys + 1] = key
        end
        seen = seen + 1
        if over and seen % 64 == 0 and over() then
            list.key = key
            return false
        end
        key = next(a, key)
    end
    job.keys, job.cursor, job.listing = keys, 1, nil
    return true
end

-- Works through the comparison until `over()` says the frame's share is spent (nil: to the end).
local function housesSome(job, over)
    while job.leg <= #job.legs do
        local leg = job.legs[job.leg]
        local fromHistory, toHistory = historyOf(leg.from), historyOf(leg.to)
        if not job.keys and job.changed then
            changedKeys(job, fromHistory, toHistory)
        elseif not job.keys and not sharedKeys(job, leg, fromHistory, toHistory, over) then
            return false
        end
        local cut, reverseCut = F.Engine.cutFor(leg.to), F.Engine.cutFor(leg.from)
        local keys = job.keys
        while job.cursor <= #keys do
            local key = keys[job.cursor]
            local h, there = fromHistory[key], toHistory[key]
            if h and there then
                if not job.reverse and compareItem(job, leg.from, leg.to, toHistory, cut, key, h, over) == false then
                    return false
                end
                if compareItem(job, leg.to, leg.from, fromHistory, reverseCut, key, there, over) == false then
                    job.reverse = true
                    return false
                end
            end
            job.cursor, job.reverse = job.cursor + 1, nil
            if over and over() then
                return false
            end
        end
        job.leg, job.keys = job.leg + 1, nil
    end
    if job.kept then
        local rows = job.kept.result[1]
        for _, row in ipairs(rows) do
            if not job.changed[row.key] then
                job.out[#job.out + 1] = row
            end
        end
        job.out.judged = rows.judged
    end
    table.sort(job.out, function(a, b)
        if a.fresh ~= b.fresh then
            return a.fresh
        end
        local x, y = a.profit * math.min(a.perDay, 10), b.profit * math.min(b.perDay, 10)
        if x ~= y then
            return x > y
        end
        return a.key < b.key
    end)
    return true
end

function A.compareHouses()
    local job = housesJob()
    F.Data.reading(housesSome, job)
    return job.out, #job.scopes
end

A.HOUSES_MS = 3
A.HOUSES_WAITED_MS = 12 -- while a page has no rows to show until it ends (job.waited)
A.housesJob = nil
A.housesRevision = 0
function A.pauseHouses()
    if F.Scan.busy() or F.Raw.importing() then
        if A.housesJob then
            housesPending = { scope = A.housesJob.here }
        end
        A.housesJob = nil
        return true
    end
    return false
end

-- The change log covers saved prices that arrived since the previous result. A Quick Scan
-- cannot replace a missing baseline or a log that no longer names all the changed items.
function A.requestHouses(reason, keys)
    local scope = F.Engine.scope()
    local c = cache.houses
    local kept, changed
    if reason == "quick scan" then
        local job = A.housesJob
        if job and job.here == scope then
            job.more = job.more or {}
            for key, check in pairs(keys) do
                job.more[key] = check
            end
            return true
        end
        if not (c and c.scope == scope) then
            housesPending = { scope = scope }
            return false
        end
        kept, changed = c, changedItems(c)
        if changed == false or c.stamp ~= housesStamp() then
            -- A Sync import may replace a whole price history without listing its keys.
            housesPending = { scope = scope, full = true }
        elseif changed and not (housesPending and housesPending.full) then
            housesPending = nil
        end
        changed = changed or {}
        for key, value in pairs(keys) do
            changed[key] = value
        end
    else
        housesPending = nil
    end
    if A.pauseHouses() then
        housesPending = { scope = scope }
        return false
    end
    A.housesJob = housesJob(housesStamp(), reason or "manual", changed, kept)
    return true
end

function A.onShared(scope, site)
    local realm = F.Engine.realm() .. "-"
    if not scope or scope:sub(1, #realm) == realm then
        local here = F.Engine.scope()
        local full = site or housesPending and housesPending.scope == here and housesPending.full
        housesPending = { scope = here, full = full }
    end
end

function A.onSettingsChanged()
    if F.Analytics.due("houses") then
        return -- its page compares with the new settings
    end
    if A.housesJob or cache.houses and cache.houses.scope == F.Engine.scope() then
        return A.requestHouses("settings")
    end
end

function A.housesStatus()
    local scope = F.Engine.scope()
    local c = cache.houses
    if c and c.scope ~= scope then
        c = nil
    end
    return {
        calculated = c ~= nil,
        working = A.housesJob ~= nil and A.housesJob.here == scope,
        pending = housesPending ~= nil and housesPending.scope == scope or F.Analytics.due("houses"),
        at = c and c.updated,
        rows = c and #c.result[1],
    }
end

-- A price seen over a day ago may be gone (A.HOUSE_FRESH): asked again of rows kept for longer.
local function judgeAge(c, now)
    if now - (c.judged or c.at) < A.HOUSES_SECONDS then
        return
    end
    c.judged = now
    c.result[1].judged = now
    for _, row in ipairs(c.result[1]) do
        row.fresh = U.finite(row.at) and now - row.at <= A.HOUSE_FRESH or false
    end
end

-- The page can give an existing comparison priority while it has no rows. Neither it
-- nor the menu count requests work. Nil means there is no completed comparison yet.
function A.houses(defer)
    local scope, c = F.Engine.scope(), cache.houses
    if c and c.scope == scope then
        judgeAge(c, clock())
        return unpack(c.result)
    end
    local job = A.housesJob
    if job and job.here == scope then
        job.waited = job.waited or defer == "page"
        return nil, #job.scopes
    end
    return nil, #houseScopes()
end

local function housesSlice(job)
    local limit = debugprofilestop
        and debugprofilestop() + F.Engine.workSlice(job.waited and A.HOUSES_WAITED_MS or A.HOUSES_MS)
    local count = 0
    return housesSome(job, function()
        count = count + 1
        if limit then
            return debugprofilestop() >= limit
        end
        return count >= 150
    end)
end

function A.housesStep()
    local job = A.housesJob
    if not job or A.pauseHouses() then
        return
    end
    if job.here ~= F.Engine.scope() then
        A.housesJob = nil
        return
    end
    if F.Data.reading(housesSlice, job) then
        local stamp = housesStamp()
        if job.stamp ~= stamp then
            -- A Sync import may finish between slices. Keep the last complete rows until
            -- the next scan or the player's next update.
            A.housesJob = nil
            housesPending = { scope = job.here }
            F.Engine.changed()
            return
        end
        A.housesJob = nil
        A.housesRevision = A.housesRevision + 1
        cache.houses = {
            scope = job.here,
            at = job.kept and job.kept.at or job.now, -- the age of the rows that stayed
            updated = job.now,
            judged = job.kept and job.kept.judged,
            result = { job.out, #job.scopes },
            stamp = job.stamp,
            seen = job.seen,
        }
        if job.more then
            A.requestHouses("quick scan", job.more)
        end
        F.Engine.changed()
    end
end

-- Who undercuts the player
-- Full scans name no seller on WoW Forever; an exact search names the seller of each lot. Every
-- price check of an item the player sells (Trade.checkPrice) tells who is the cheapest now and
-- whether that is under the player's last price: F.db.rivals[scope][name] = { cheapest,
-- items = { key = the lot last counted }, hits = { times undercut }, at }.
A.RIVAL_WEEK = 7 * 86400 -- older undercuts no longer count
A.SELLER_SECONDS = 3600 -- how long a price check says who is cheapest
A.sellerOf = {} -- scope|key -> { name, at }: the cheapest other seller at the last check

local function recentHits(r)
    local n, since = 0, clock() - A.RIVAL_WEEK
    for _, at in ipairs(type(r.hits) == "table" and r.hits or {}) do
        if at >= since then
            n = n + 1
        end
    end
    return n
end

function A.noteRival(key, rows)
    local first = type(rows) == "table" and rows[1]
    local name = first and first.owner
    local scope = F.Engine.scope()
    local here = scope .. "|" .. tostring(key)
    A.sellerOf[here] = nil
    if type(name) ~= "string" or name == "" or F.AH.isPlayer(name) then
        return
    end
    A.sellerOf[here] = { name = name, at = clock() }
    F.db.rivals = type(F.db.rivals) == "table" and F.db.rivals or {}
    local house = F.db.rivals[scope] or {}
    F.db.rivals[scope] = house
    local r = house[name] or { cheapest = 0, items = {} }
    house[name] = r
    r.at = clock()
    local mine = F.db.lastPosted and F.db.lastPosted[key]
    -- One lot against one price of the player's counts once, however often it is checked.
    local lot = tostring(first.auctionID or first.unit) .. "@" .. tostring(mine)
    if r.items[key] ~= lot then
        r.items[key] = lot
        r.last = key
        r.cheapest = r.cheapest + 1
        if U.finite(mine) and U.finite(first.unit) and first.unit < mine then
            local hits, since = {}, clock() - A.RIVAL_WEEK
            for _, at in ipairs(type(r.hits) == "table" and r.hits or {}) do
                if at >= since and #hits < 49 then
                    hits[#hits + 1] = at
                end
            end
            table.insert(hits, 1, clock())
            r.hits = hits
        end
    end
    A.pruneRivals(house)
end

-- A seller not seen for A.RIVAL_DAYS is forgotten: every price check may name a new one, and the
-- saved file has a limit. Run at most once an hour.
A.RIVAL_DAYS = 30
function A.pruneRivals(house, now)
    now = now or clock()
    if A.prunedAt and now - A.prunedAt < 3600 then
        return
    end
    A.prunedAt = now
    for name, r in pairs(house) do
        if type(r) ~= "table" or not U.finite(r.at) or now - r.at > A.RIVAL_DAYS * 86400 then
            house[name] = nil
        end
    end
end

-- A seller who undercut the player 5 times or more in the last 7 days is one
-- not to fight: each repost costs a deposit and the price only goes down.
A.FIGHT_LIMIT = 5
function A.rivals()
    local out = {}
    for name, r in pairs((F.db.rivals or {})[F.Engine.scope()] or {}) do
        local keys = {}
        for key in pairs(r.items or {}) do
            keys[#keys + 1] = key
        end
        -- The item they were last seen cheapest on comes first.
        table.sort(keys, function(a, b)
            if (a == r.last) ~= (b == r.last) then
                return a == r.last
            end
            return a < b
        end)
        local under = recentHits(r)
        out[#out + 1] = {
            name = name,
            under = under,
            cheapest = r.cheapest or 0,
            items = #keys,
            keys = keys,
            at = r.at,
            avoid = under >= A.FIGHT_LIMIT,
        }
    end
    table.sort(out, function(a, b)
        if a.under ~= b.under then
            return a.under > b.under
        end
        if a.cheapest ~= b.cheapest then
            return a.cheapest > b.cheapest
        end
        return a.name < b.name
    end)
    return out
end

-- The seller not worth fighting who is the cheapest of the item now, for the posting pages:
-- name and undercuts of the week, or nil.
function A.rivalOn(key)
    local scope = F.Engine.scope()
    local s = A.sellerOf[scope .. "|" .. tostring(key)]
    if not s or clock() - s.at > A.SELLER_SECONDS then
        return nil
    end
    local r = ((F.db.rivals or {})[scope] or {})[s.name]
    local under = r and recentHits(r) or 0
    if under >= A.FIGHT_LIMIT then
        return s.name, under
    end
end

-- Stock of every character
-- What is not bound in the bags (and the bank while it is open) of each character, and what waited in
-- its mailbox when last open, by item ID: char().stock = { bags, bank, mail, at }.
local function quantity(info)
    local n = info and tonumber(info.stackCount)
    if not n then
        n = info and info.itemID and 1 or 0
    end
    if not U.finite(n) or n <= 0 then
        return 0
    end
    return math.floor(n)
end

local function slotRecord(info)
    if type(info) ~= "table" or not info.itemID or info.isBound then
        return nil
    end
    local count = quantity(info)
    return count > 0 and { id = info.itemID, count = count } or nil
end

local function readBags(list)
    local out, state = {}, {}
    for _, bag in ipairs(list) do
        local slots = {}
        for slot = 1, F.Compat.bagSlots(bag) do
            local info = F.Compat.bagItem(bag, slot)
            -- Bound things (the Hearthstone, quest items, worn gear) can never be sold.
            local record = slotRecord(info)
            if record then
                out[record.id] = (out[record.id] or 0) + record.count
                slots[slot] = record
            elseif type(info) == "table" and info.itemID and not info.isBound then
                -- A zero stack is a settled empty result. Keep an explicit zero for old
                -- snapshots that expose it, while delta updates never create negative stock.
                out[info.itemID] = out[info.itemID] or 0
            end
        end
        state[bag] = slots
    end
    return out, state
end

local function addQuantity(stock, id, amount)
    local current = math.max(0, tonumber(stock[id]) or 0) + amount
    if current > 0 then
        stock[id] = current
    else
        stock[id] = nil
    end
end

local function slotChanged(stock, slots, slot, info)
    local old = slots[slot]
    local id = type(info) == "table" and not info.isBound and info.itemID
    local count = id and quantity(info) or 0
    if id and count <= 0 then
        return false
    elseif old and old.id == id then
        if old.count ~= count then
            addQuantity(stock, id, count - old.count)
            old.count = count
        end
        return true
    end
    if old then
        addQuantity(stock, old.id, -old.count)
    end
    if id then
        addQuantity(stock, id, count)
    end
    slots[slot] = id and { id = id, count = count } or nil
    return true
end

local function bagChanged(stock, slots, bag)
    local count = tonumber(F.Compat.bagSlots(bag))
    if not U.finite(count) or count < 0 then
        return false
    end
    local previous = slots[bag] or {}
    slots[bag] = previous
    for slot = 1, count do
        local info = F.Compat.bagItem(bag, slot)
        if not slotChanged(stock, previous, slot, info) then
            return false
        end
    end
    for slot in pairs(previous) do
        if slot > count then
            slotChanged(stock, previous, slot, nil)
        end
    end
    return true
end

function A.bagsChanged()
    -- With the bank open it is read at once: what moved out of it would else count twice.
    if A.bankOpen then
        A.snapshot(true)
        return
    end
    A.bagsDirty = A.bagsDirty or clock()
end

function A.bagUpdate(bag)
    bag = tonumber(bag)
    if not bag then
        A.bagsFull = true
    else
        local place
        for _, index in ipairs(F.Compat.bagIndexes() or {}) do
            if index == bag then
                place = "bags"
                break
            end
        end
        if not place and A.bankOpen then
            for _, index in ipairs(F.Compat.bankIndexes() or {}) do
                if index == bag then
                    place = "bank"
                    break
                end
            end
        end
        if not place then
            A.bagsFull = true
            A.bagsDirty = A.bagsDirty or clock()
            return
        end
        A.pendingBags = A.pendingBags or {}
        A.pendingBags[bag] = place
    end
    A.bagsDirty = A.bagsDirty or clock()
end

function A.flushBags()
    if not A.bagsDirty then
        return
    end
    if A.bagsFull or type(A.pendingBags) ~= "table" then
        A.bagsFull, A.pendingBags = nil, nil
        A.bagsDirty = nil
        A.snapshot(A.bankOpen)
        return
    end
    local c = char()
    c.stock = type(c.stock) == "table" and c.stock or {}
    if type(A.slotState) ~= "table" or type(A.slotState.bags) ~= "table" or type(c.stock.bags) ~= "table" then
        A.bagsFull, A.pendingBags = true, nil
        return
    end
    local changed = false
    for bag, place in pairs(A.pendingBags) do
        local stock = place == "bank" and c.stock.bank or c.stock.bags
        local state = place == "bank" and A.slotState.bank or A.slotState.bags
        if type(stock) ~= "table" or type(state) ~= "table" or not bagChanged(stock, state, bag) then
            A.bagsFull = true
            break
        end
        changed = true
    end
    A.pendingBags = nil
    if A.bagsFull then
        A.bagsFull, A.bagsDirty = nil, nil
        A.snapshot(A.bankOpen)
    elseif changed then
        A.bagsDirty = nil
        cache.warehouse = nil
        c.stock.at = clock()
        F.Engine.changed(true)
    else
        A.bagsDirty = nil
    end
end

-- BANKFRAME_OPENED and BANKFRAME_CLOSED: the bank can be read only in between.
function A.bank(open)
    A.bankOpen = open
    if open then
        A.snapshot(true)
    end
end

function A.snapshot(bank)
    if not F.db then
        return
    end
    local c = char()
    c.stock = type(c.stock) == "table" and c.stock or {}
    local bags, bagState = readBags(F.Compat.bagIndexes())
    c.stock.bags, A.slotState = bags, A.slotState or {}
    A.slotState.bags = bagState
    if bank then
        -- A bank frame can report zero slots for one or two frames while its data is
        -- loading. Do not replace a good snapshot with that transient empty answer.
        local indexes = F.Compat.bankIndexes()
        local slots = 0
        for _, bag in ipairs(indexes or {}) do
            slots = slots + (tonumber(F.Compat.bagSlots(bag)) or 0)
        end
        if slots > 0 then
            local bank, bankState = readBags(indexes)
            c.stock.bank = bank
            A.slotState.bank = bankState
        elseif type(c.stock.bank) ~= "table" then
            c.stock.bank = {}
        end
    end
    A.bagsDirty, A.bagsFull, A.pendingBags = nil, nil, nil
    c.stock.at = clock()
    cache.warehouse = nil
end

-- MAIL_INBOX_UPDATE: the mailbox can be read only while it is open.
function A.mailbox()
    if not F.db then
        return
    end
    local c = char()
    c.stock = type(c.stock) == "table" and c.stock or {}
    c.stock.mail = F.Mail.stock()
    cache.warehouse = nil
end

-- Every item held by any character of the realm: { id, name, owners = { name = units }, total, value }.
function A.warehouse()
    return cached("warehouse", A.countWarehouse)
end

function A.learnable()
    return cached("learnable", F.Levelling.learnable)
end

local PLACES = { "bags", "bank", "mail" }

-- What the player's other characters of this realm hold of an item, as last seen: { name, units }
-- each, the largest first.
function A.others(id)
    local mine, realm, out = F.Engine.owner(), F.Engine.realmName(), {}
    for owner, c in pairs(F.db.chars or {}) do
        if type(owner) == "string" and owner ~= mine and owner:sub(1, #realm + 1) == realm .. "-" then
            local units = 0
            local stock = type(c.stock) == "table" and c.stock or nil
            for _, place in ipairs(PLACES) do
                units = units + math.max(0, tonumber(stock and stock[place] and stock[place][id]) or 0)
            end
            if units > 0 then
                out[#out + 1] = { F.Engine.characterName(owner), units }
            end
        end
    end
    table.sort(out, function(a, b)
        if a[2] ~= b[2] then
            return a[2] > b[2]
        end
        return a[1] < b[1]
    end)
    return out
end

function A.countWarehouse()
    local realm = F.Engine.realmName() -- owners carry no " (HC)", unlike auction houses
    local history = historyOf()
    local items = {}
    for owner, c in pairs(F.db.chars or {}) do
        if type(owner) == "string" and owner:sub(1, #realm + 1) == realm .. "-" and type(c.stock) == "table" then
            local who = owner:sub(#realm + 2)
            for _, place in ipairs(PLACES) do
                for id, n in pairs(c.stock[place] or {}) do
                    n = math.max(0, tonumber(n) or 0)
                    if n > 0 then
                        local e = items[id] or { id = id, owners = {}, total = 0 }
                        items[id] = e
                        e.owners[who] = (e.owners[who] or 0) + n
                        e.total = e.total + n
                    end
                end
            end
        end
    end
    local out = {}
    for id, e in pairs(items) do
        e.key = F.AH.keyFor(id) or U.key("commodity", id)
        e.name = nameOf(e.key, id)
        local usual = A.estimate(e.key, history)
        e.value = usual and usual * e.total or nil
        out[#out + 1] = e
    end
    table.sort(out, function(a, b)
        local x, y = a.value or -1, b.value or -1
        if x ~= y then
            return x > y
        end
        return a.id < b.id
    end)
    return out
end

-- Merchants with limited stock (Merchant.learnLimited): what a visit brings on the auction house.
function A.limited()
    local history = historyOf()
    local out = {}
    for id, e in pairs(F.db.limited or {}) do
        local key = F.AH.keyFor(id) or U.key("commodity", id)
        local usual, perDay = A.estimate(key, history)
        local item = U.parseKey(key)
        local each = usual and F.Market.unitNet(id, item.kind, key, usual) - (e.price or 0) or nil
        out[#out + 1] = {
            id = id,
            key = key,
            name = U.realName(e.name, key) or nameOf(key, id),
            npc = e.npc,
            zone = e.zone,
            price = e.price,
            full = e.full,
            avail = e.avail,
            at = e.at,
            each = each,
            visit = each and each * math.max(1, e.full or 1) or nil,
            perDay = perDay,
        }
    end
    table.sort(out, function(a, b)
        local x, y = a.visit or -math.huge, b.visit or -math.huge
        if x ~= y then
            return x > y
        end
        return a.id < b.id
    end)
    return out
end

A.GOOD_DAY = 1.07 -- as Analytics' "Sell now"

-- The hover shows the first A.PLAN_NAMED items: the ones that bring the most, then by name. Only those are put
-- in order and named. Sorting and naming all 2,600 deals took half of the plan's time, and every item the game
-- had not loaded was asked of the server.
A.PLAN_NAMED = 5
local function named(e)
    if not e.name and e.key then
        e.name = nameOf(e.key)
    end
    return e.name
end
local function bringsMore(a, b)
    local x, y = a.gold or -1, b.gold or -1
    if x ~= y then
        return x > y
    end
    return tostring(named(a)) < tostring(named(b))
end
local function nameFirst(items)
    local last = A.PLAN_NAMED
    for i = 2, #items do
        local e, at = items[i], math.min(i, last + 1)
        if bringsMore(e, items[at - 1]) then
            if i > last then
                items[i], at = items[last], last
            end
            while at > 1 and bringsMore(e, items[at - 1]) do
                items[at] = items[at - 1]
                at = at - 1
            end
            items[at] = e
        end
    end
    for i = 1, math.min(last, #items) do
        named(items[i])
    end
end

-- The plan: what to do now, best gold a minute first
-- { id, gold (copper, nil when not known), minutes, count, items = { { name, gold, count } } }.
-- Gold is what doing it gains: the profit of a purchase; for posting and losing stock, what the
-- auction house pays above a merchant; for junk, what the merchant pays less what it cost.
-- Minutes are rough: a purchase or a post is a few seconds, a merchant sale is one click.
function A.plan()
    local out = {}
    local function add(id, gold, minutes, count, items)
        if (count or 0) > 0 then
            items = items or {}
            nameFirst(items)
            out[#out + 1] = { id = id, gold = gold, minutes = math.max(0.5, minutes), count = count, items = items }
        end
    end
    local deals, dealGold, bought = 0, 0, {}
    for _, d in ipairs(F.Deals.shown()) do
        if not d.over and U.finite(d.profit) and d.profit > 0 and (d.qty or 0) > 0 then
            local gain = math.max(0, A.gain(d))
            deals, dealGold = deals + 1, dealGold + gain
            bought[#bought + 1] = { name = d.name, key = d.key, gold = gain }
        end
    end
    add("buy", dealGold, deals * 0.2, deals, bought)
    if out[#out] and out[#out].id == "buy" then
        -- Deals counts the leads to review with them; only the deals themselves can be bought.
        out[#out].reviews = F.Deals.appendReviews("all")
    end
    local post, postGold, posts = 0, nil, {}
    local winter, winterGold, goods = 0, nil, {} -- holiday goods, a line of their own
    local counts = {} -- the bags read once, not once per item
    for _, b in ipairs(F.AH.bagRows()) do
        counts[b.key] = (counts[b.key] or 0) + b.count
    end
    -- The stock held, the posts, the merchant's list and the gains below ask for the same items: each is
    -- priced once.
    local slice = { quotes = {}, ways = {} }
    -- What loses value has its own line: not counted under posting too.
    local positions = A.positions(nil, slice)
    local losingKey = {}
    for _, r in ipairs(positions) do
        losingKey[r.key] = r.verdict == "sell_now" or nil
    end
    local toPost = F.Trade.toPostAll(true, slice)
    local seasonal = {}
    for _, b in ipairs(toPost) do
        local holiday = F.Season.sellNow(b.id)
        seasonal[b.key] = holiday or nil
        if holiday or not losingKey[b.key] then
            local q = F.Trade.quote(b.key, b.id, slice)
            local gain
            if q and U.finite(q.net) then
                -- What the selling limits let go, as toPostAll counts it: the reserve brings nothing.
                local units = F.Trade.postQuantity(b, counts[b.key] - (b.forCraft or 0), counts[b.key])
                gain = math.max(0, q.net - (U.finite(q.vendor) and q.vendor or 0)) * units
            end
            local row = { name = nameOf(b.key, b.id), gold = gain }
            if holiday then
                winter, goods[#goods + 1] = winter + 1, row
                winterGold = gain and (winterGold or 0) + gain or winterGold
            else
                post, posts[#posts + 1] = post + 1, row
                postGold = gain and (postGold or 0) + gain or postGold
            end
        end
    end
    add("post", postGold, post * 0.15, post, posts)
    add("winter", winterGold, winter * 0.15, winter, goods)
    local junk, junkGold, junkOf, junkItems = 0, 0, {}, {}
    local held, costed = char().positions, {}
    for _, v in ipairs(F.Trade.vendorSellList(nil, nil, slice)) do
        local gain = v.price or 0
        local p = held[v.key]
        if p and p.mode == "vendor" and (p.qty or 0) > 0 then
            -- Bought to sell to a merchant: only what is above its cost is gained.
            local units = math.min(v.count or 0, p.qty - (costed[v.key] or 0))
            costed[v.key] = (costed[v.key] or 0) + units
            gain = math.max(0, gain - (p.cost or 0) / p.qty * units)
        end
        junk, junkGold = junk + 1, junkGold + gain
        local item = junkOf[v.key]
        if not item then
            item = { name = nameOf(v.key, v.id), gold = 0 }
            junkOf[v.key] = item
            junkItems[#junkItems + 1] = item
        end
        item.gold = item.gold + gain
    end
    add("vendor", junkGold, 0.5, junk, junkItems)
    local under, lots, underGold = 0, {}, nil
    local list = F.Trade.undercutList()
    local advice = {}
    if list[1] then
        for _, plan in ipairs(F.Trade.fightPlans()) do
            advice[plan.auction.auctionID] = plan
        end
    end
    for _, a in ipairs(list) do
        under = under + 1
        -- What the advised way out is expected to bring above leaving the auction where it is.
        local plan = advice[a.auctionID]
        local best, wait = plan and plan.best, plan and plan.wait
        local gain
        if plan and plan.verdict == "wait" then
            gain = 0
        elseif best and U.finite(best.ev) and wait and U.finite(wait.ev) then
            gain = math.max(0, best.ev - wait.ev)
        end
        if gain then
            underGold = (underGold or 0) + gain
        end
        lots[#lots + 1] = {
            name = nameOf(a.key, a.id),
            gold = gain,
            count = a.qty,
            note = plan and plan.verdict == "wait" and F.Locale.text("wait") or nil,
        }
    end
    add("undercut", underGold, under * 0.2, under, lots)
    local cut, cutGold, losing = 0, 0, {}
    for _, r in ipairs(positions) do
        if r.verdict == "sell_now" and not seasonal[r.key] then
            local gain = math.max(0, (r.net or 0) - (r.vendor or 0)) * r.qty
            cut, cutGold = cut + 1, cutGold + gain
            losing[#losing + 1] = { name = r.name, gold = gain }
        end
    end
    add("liquidate", cutGold, cut * 0.3, cut, losing)
    -- Items that usually sell dearer at this time of the week (the scans' own pattern). No gold of
    -- its own: they are already counted under posting.
    local good, history = {}, historyOf()
    for _, b in ipairs(toPost) do
        local h = history[b.key]
        local t = h and F.Market.timing(h, clock())
        if t and t.ready and t.now >= A.GOOD_DAY and t.spread >= 0.08 then
            good[#good + 1] = { name = nameOf(b.key, b.id), note = "+" .. U.percent(t.now - 1) .. "%" }
        end
    end
    add("goodday", nil, #good * 0.15, #good, good)
    -- What a character of this realm can craft now because its cooldown is over. The hover names the
    -- ones still running too.
    local ready, readyGold, crafts = 0, 0, {}
    for _, e in ipairs(F.Crafting.cooldowns()) do
        if e.profit > 0 then
            local over = e.left == 0
            if over then
                ready, readyGold = ready + 1, readyGold + e.profit
            end
            crafts[#crafts + 1] = {
                name = e.who and e.name .. ", " .. e.who or e.name,
                gold = over and e.profit or nil,
                left = not over and e.left or nil,
            }
        end
    end
    if ready > 0 then
        out[#out + 1] = { id = "cooldown", gold = readyGold, minutes = ready, count = ready, items = crafts }
    end
    -- One form of an essence bought to be sold as the other.
    local turns, turnGold = {}, 0
    for i, e in ipairs(F.Disenchant.conversions()) do
        local from, into = nameOf(e.key, e.id), nameOf(e.goal, e.goalID)
        turnGold = turnGold + e.profit
        turns[i] = {
            name = string.format(F.Locale.text("%d %s into %d %s"), e.qty, from, e.makes, into),
            gold = e.profit,
            key = e.key,
            goal = e.goal,
            from = from,
            into = into,
            qty = e.qty,
            makes = e.makes,
            cost = e.cost,
            sell = e.sell,
        }
    end
    add("essences", turnGold, #turns, #turns, turns)
    local short = {}
    for _, e in ipairs(F.Crafting.restock()) do
        short[#short + 1] = { name = e.name, note = e.have .. "/" .. e.want }
    end
    add("restock", nil, #short, #short, short)
    -- Every other advice needs prices: with none of this auction house the scan is the first thing.
    if not F.Scan.last and F.Compat.caps.fullScan then
        add("scan", nil, 1, 1)
    end
    if not F.db.settings.sniper then
        -- What the player really took of its finds, not everything it saw.
        local _, _, taken = A.sniperRate()
        add("sniper", taken and taken > 0 and taken / 3 or nil, 20, 1)
    end
    table.sort(out, function(a, b)
        if (a.id == "scan") ~= (b.id == "scan") then
            return a.id == "scan"
        end
        local x, y = (a.gold or -1) / a.minutes, (b.gold or -1) / b.minutes
        if x ~= y then
            return x > y
        end
        return a.id < b.id
    end)
    return out
end

-- The plan as the page shows it: it reads the bags and prices every item in them, so it is not
-- built again with each redraw.
A.PLAN_SECONDS = 2
function A.shownPlan()
    return cached("plan", A.plan, A.PLAN_SECONDS)
end

-- Whether the page shows the plan it has, so a redraw prices nothing.
function A.planKept()
    return (kept("plan", A.PLAN_SECONDS))
end

-- And the best buys under it (A.basket), which go through every deal as well.
function A.shownBasket()
    return cached("basket", A.basket, A.PLAN_SECONDS)
end

-- The kinds of items ready to sell in the bags, merged as For sale merges them. `slice` keeps the
-- prices read for one pass.
function A.forSale()
    local seen, slice, count = {}, {}, 0
    for _, b in ipairs(F.AH.bagRows()) do
        if not seen[b.key] and not F.Trade.hidden(b.key) then
            seen[b.key] = true
            count = count + (F.Trade.concealed(b.key, b.id, slice) and 0 or 1)
        end
    end
    return count
end

-- Beside the plan: { sale, listed, undercut }.
function A.counts()
    return cached("counts", function()
        return { sale = A.forSale(), listed = #(F.Trade.owned or {}), undercut = #F.Trade.undercutList() }
    end, A.PLAN_SECONDS)
end

-- And the gold there is with the two limits a purchase meets, nil where there is none.
function A.purse()
    local wallet = F.Engine.wallet()
    return {
        gold = wallet,
        visit = F.Deals.visitLimit(),
        deal = F.Market.goldLimit(F.db.settings, "spendShare", wallet, 0.8),
    }
end

-- A hardcore realm (its scope carries " (HC)").
function A.hardcore()
    return tostring(F.Engine.scope()):find("%(HC%)") ~= nil
end

-- Since the last logout
-- What sold and came back while the character was away, in the chat tab. The journal learns of it
-- only from the mail, so the report waits for the mailbox to close (A.report).
function A.login()
    if A.reported or not F.db then
        return
    end
    A.reported = true
    local since = char().lastSeen
    A.since = U.finite(since) and since or nil
end

-- MAIL_CLOSED: said once, after the first mailbox visit that booked something.
function A.report()
    local since = A.since
    if not since or not F.db then
        return
    end
    local c = char()
    local sold, money, expired = 0, 0, 0
    for _, e in ipairs(c.journal or {}) do
        if (e.at or 0) > since then
            if e.kind == "sell" then
                sold, money = sold + (e.qty or 0), money + (e.amount or 0)
            elseif e.kind == "expired" then
                expired = expired + 1
            end
        end
    end
    local text = A.reportText(sold, money, expired)
    if text then
        A.since = nil
        F.Log.add("info", text)
    end
    return text
end

-- One chat line for what a mailbox visit booked: MAIL_SHOW marks the journal's end, MAIL_CLOSED
-- says what came after it.
local mailMark
function A.mailOpened()
    local journal = F.db and char().journal
    mailMark = journal and (journal[#journal] or true) or nil
end

function A.mailClosed()
    local mark = mailMark
    mailMark = nil
    if not mark then
        return nil
    end
    local sold, money, bought, back = 0, 0, 0, 0
    local journal = char().journal
    for i = #journal, 1, -1 do
        local e = journal[i]
        if e == mark then
            break
        end
        if e.kind == "sell" then
            sold, money = sold + (e.qty or 0), money + (e.amount or 0)
        elseif e.kind == "buy" then
            bought = bought + (e.qty or 0)
        elseif e.kind == "expired" or e.kind == "cancel" or e.kind == "return" then
            back = back + 1
        end
    end
    if sold == 0 and bought == 0 and back == 0 then
        return nil
    end
    local text = F.Locale.text("Mail: %d sold for %s, %d bought, %d auctions came back.")
    return string.format(text, sold, U.money(money), bought, back)
end

function A.reportText(sold, money, expired)
    if sold == 0 and expired == 0 then
        return nil
    end
    local L = F.Locale.text
    return string.format(
        L("While you were away: %d sold for %s, %d auctions came back."),
        sold,
        U.money(money),
        expired
    )
end

function A.logout()
    if F.db then
        char().lastSeen = clock()
        A.snapshot(false)
    end
end
