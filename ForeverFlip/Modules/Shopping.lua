-- Shopping list and ignored items. A shopping entry is an item the player wants at or below a
-- price ("Linen Cloth up to 30c"); any lot at or below it becomes a "shop" deal, found by the full
-- scan, the sniper and the player's own searches like any other deal. Ignored items never become
-- deals and are skipped by the sniper and Post all.
local F = ForeverFlip
local U = F.Util
local S = {}
F.Shopping = S

local function list()
    F.db.shopping = type(F.db.shopping) == "table" and F.db.shopping or {}
    return F.db.shopping
end

-- The ignore list: key -> item name (db.ignored; the game's blocked actions are db.blockedActions).
local function blockedList()
    F.db.ignored = type(F.db.ignored) == "table" and F.db.ignored or {}
    return F.db.ignored
end

-- Looking an item up
-- The game turns a name into an item only for items it has seen this session (in the bags, mostly):
-- "Rugged Leather" typed by a player without one was unknown. Such a name is searched on the auction
-- house, whose answer names every item listed, in the client's own language.
S.LOOKUP_TIMEOUT = 8 -- seconds
S.LOOKUP_PAGES = 3
S.lookup = nil -- { text or id, done, at, sent, answered, pages }, or a list check (S.checkList)
S.LIST_KEYS = 100 -- items one request asks for, as the sniper's
S.LIST_PAGES = 20
S.LIST_NAMES = 2 -- seconds an answer waits for the names of its gear

local function finish(key, name, message)
    local p = S.lookup
    S.lookup = nil
    if p then
        F.AH.releaseQuery(p)
        p.done(key, name, message)
    end
end

-- The key of an item known by its ID; nil while the auction house does not know its kind yet.
local function byID(id, link)
    link = link or select(2, U.itemInfo(id))
    local key = F.AH.keyFor(id, link)
    if key then
        return key, U.linkName(link) or U.itemInfo(id) or ("item:" .. id)
    end
end

-- Finds the item of a link, an item ID or a name: done(key, name), or done(nil, nil, message).
-- At once when the game knows it, else after the auction house has answered (S.step).
function S.find(text, done)
    text = type(text) == "string" and text:match("^%s*(.-)%s*$") or ""
    F.AH.releaseQuery(S.lookup)
    S.lookup = nil
    if text == "" then
        return done(nil, nil, "unknown_item")
    end
    local id, link = tonumber(text:match("item:(%d+)")), nil
    if id then
        link = text:find("|h", 1, true) and text or nil
    elseif text:match("^%d+$") then
        id = tonumber(text)
    else
        link = select(2, U.itemInfo(text))
        id = link and tonumber(link:match("item:(%d+)"))
    end
    if id then
        -- A name or an ID says no item level: the rule is for all of them.
        local whole = not text:find("|h", 1, true)
        local key, name = byID(id, link)
        if key then
            return done(whole and U.wholeKey(key) or key, name)
        end
        S.lookup = { id = id, link = link, whole = whole, done = done, at = F.Engine.clock() }
    elseif F.AH.isOpen() and F.AH.canBrowse() then
        S.lookup = { text = text, done = done, at = F.Engine.clock(), pages = 1 }
    else
        done(nil, nil, "unknown_item")
    end
end

-- The browse answer to a lookup: the item of that name, or the only one containing it.
local function read(p)
    local wanted, part = U.fold(p.text), U.searchText(p.text)
    local rows, unnamed = F.AH.browseNames()
    if p.importChoices then
        if unnamed then
            return
        end
        if not F.AH.browseFull() then
            if p.pages >= S.LOOKUP_PAGES then
                return finish(nil, nil, "incomplete")
            end
            p.pages, p.answered, p.at = p.pages + 1, false, F.Engine.clock()
            F.Engine.try("AH.browseMore", F.AH.browseMore)
            return
        end
        return finish(rows)
    end
    local names, first, count = {}, nil, 0
    for _, r in ipairs(rows) do
        local name = U.fold(r.name)
        if name == wanted then
            return finish(U.key(r.kind, r.id, r.name), r.name)
        end
        if U.searchText(name):find(part, 1, true) and not names[name] then
            names[name], count = true, count + 1
            first = first or r
            if count <= 4 then
                names[count] = r.name
            end
        end
    end
    if unnamed then
        return -- names still on their way from the server
    end
    if not F.AH.browseFull() and p.pages < S.LOOKUP_PAGES then
        p.pages, p.answered, p.at = p.pages + 1, false, F.Engine.clock()
        F.Engine.try("AH.browseMore", F.AH.browseMore)
    elseif count == 1 then
        finish(U.key(first.kind, first.id, first.name), first.name)
    elseif count > 1 then
        finish(
            nil,
            nil,
            string.format(F.Locale.text("Several items match: %s. Type the full name."), table.concat(names, ", "))
        )
    else
        finish(nil, nil, "not_listed")
    end
end

-- The answer to a part of the list. Gear comes one row per version, and a row names its ending or level
-- only once the game has loaded the item, so a complete answer is read again until it does.
local function readList(p)
    local now = F.Engine.clock()
    if not F.AH.browseFull() then
        if p.pages >= S.LIST_PAGES then
            return finish(nil, nil, "search_failed")
        end
        p.pages, p.answered, p.at = p.pages + 1, false, now
        F.Engine.try("AH.browseMore", F.AH.browseMore)
        return
    end
    if p.readAt and now - p.readAt < 0.2 then
        return
    end
    local rows, asked = F.AH.browseResults(), {}
    for _, id in ipairs(p.parts[p.part]) do
        asked[id] = true
    end
    for _, row in ipairs(rows) do
        if not asked[row.id] then
            p.answered = false -- the late answer to another search: an event does not name its request
            return
        end
    end
    p.readAt, p.fullAt = now, p.fullAt or now
    local low, unnamed = {}, false
    for _, row in ipairs(rows) do
        local key, link, title = F.AH.browseIdentity(row)
        if key then
            local known = low[key]
            if not known then
                known = { price = row.minPrice, qty = 0, link = link, name = title }
                low[key] = known
            end
            -- The lowest price of a row can be the player's own auction, which nobody can buy from themself.
            if row.minPrice <= known.price then
                known.price, known.own = row.minPrice, row.containsOwnerItem and true or nil
            end
            known.qty = known.qty + row.qty
        else
            unnamed = true
        end
    end
    if unnamed and now - p.fullAt < S.LIST_NAMES then
        return
    end
    for key, v in pairs(low) do
        p.low[key] = v
    end
    if p.part < #p.parts then
        F.AH.releaseQuery(p)
        p.part, p.pages, p.at = p.part + 1, 1, now
        p.sent, p.answered, p.readAt, p.fullAt = nil, nil, nil, nil
        return
    end
    local wanted, prices = {}, {}
    for _, key in ipairs(p.keys) do
        wanted[key] = true
        prices[key] = p.low[key]
    end
    -- A rule for a Retail piece at every level, or for every pet of a cage, takes the lowest of them.
    for key, v in pairs(p.low) do
        local rule = not wanted[key] and U.covering(wanted, key)
        if rule and wanted[rule] and (not prices[rule] or v.price < prices[rule].price) then
            prices[rule] = v
        end
    end
    finish({ keys = p.keys, prices = prices, at = now, scope = p.scope })
end

-- Every item the player watches: the starred ones, under the key this client writes now, then the
-- shopping list. Each once, and none that is ignored.
local function watched(key)
    key = U.currentKey(key)
    return U.parseKey(key) and not S.blocked(key) and key or nil
end
function S.watchKeys(favorites)
    local out, seen = {}, {}
    local function add(key)
        key = watched(key)
        if key and not seen[key] then
            seen[key] = true
            out[#out + 1] = key
        end
    end
    local starred = {}
    for key, on in pairs(favorites or {}) do
        if on and type(key) == "string" then
            starred[#starred + 1] = key
        end
    end
    table.sort(starred)
    for _, key in ipairs(starred) do
        add(key)
    end
    for _, key in ipairs(S.keys()) do
        add(key)
    end
    return out
end

-- Whether that list has anything in it. The Buy page asks on every redraw, so it is not built for the answer.
function S.watching(favorites)
    for key, on in pairs(favorites or {}) do
        if on and type(key) == "string" and watched(key) then
            return true
        end
    end
    for _, key in ipairs(S.keys()) do
        if watched(key) then
            return true
        end
    end
    return false
end

-- Whether something else asks the auction house, so that the list has to wait.
function S.listBusy()
    local batch = F.Deals.batch
    return not F.AH.isOpen()
        or not F.AH.canSearchKeys()
        or S.lookup ~= nil
        or F.Scan.busy()
        or batch ~= nil and batch.active == true
        or F.Sniper.quick ~= nil
        or F.Trade.busy()
        or F.Trade.postingNow()
        or false
end

-- Asks for the lowest price of every key: done({ keys, prices[key] = { price, qty, own, link, name }, at,
-- scope }), a key nobody sells without a price, or done(nil, nil, message). False when it cannot start.
function S.checkList(keys, done)
    if #keys == 0 or S.listBusy() then
        return false
    end
    local parts, seen = { {} }, {}
    for _, key in ipairs(keys) do
        local id = U.parseKey(key).id
        if not seen[id] then
            seen[id] = true
            if #parts[#parts] >= S.LIST_KEYS then
                parts[#parts + 1] = {}
            end
            table.insert(parts[#parts], id)
        end
    end
    S.lookup = {
        parts = parts,
        part = 1,
        pages = 1,
        low = {},
        keys = keys,
        scope = F.Engine.scope(),
        done = done,
        at = F.Engine.clock(),
    }
    F.Engine.changed()
    return true
end

-- What a watched item is worth buying at. `low` is its answer of the list check, or a saved price.
function S.verdict(key, low, history, now)
    local item, s = U.parseKey(key), F.db.settings
    local sells, h = F.Deals.sellPriceOf(key, history)
    local sale = sells and F.Deals.rateOf(key, h, sells, now, 1)
    local e = S.saved(key)
    local max = e and S.maxOf(e, key)
    return F.Market.listVerdict(low and low.price, sells, {
        id = item.id,
        key = key,
        kind = item.kind,
        own = low and low.own,
        max = U.finite(max) and max > 0 and max or nil,
        -- Sales of the item itself: the other endings' say nothing certain about this one.
        measured = sale and sale.known and not sale.sibling and sale.perDay >= F.Market.check(s, "resaleMinSales"),
    }, s)
end

-- Every frame: sends the waiting lookup when the way is free, and gives up after a while.
function S.step()
    S.stepImport()
    local p = S.lookup
    if not p then
        return
    end
    local now = F.Engine.clock()
    if not p.id and (not p.sent or not F.AH.ownsQuery(p)) and F.AH.foreignAt then
        -- The foreign-answer guard can be longer than the name lookup itself.
        -- Give the first displaced request one bounded window for a clean retry.
        p.retryAfter = p.retryAfter or math.min(p.at + F.AH.FOREIGN_WAIT, F.AH.foreignAt + F.AH.FOREIGN_WAIT)
    end
    if now - math.max(p.at, p.retryAfter or 0) > S.LOOKUP_TIMEOUT then
        return finish(nil, nil, p.parts and "search_failed" or "unknown_item")
    end
    if p.id then
        local key, name = byID(p.id, p.link)
        if key then
            finish(p.whole and U.wholeKey(key) or key, name)
        end
    elseif not p.sent or not F.AH.ownsQuery(p) then
        if p.sent then
            F.AH.releaseQuery(p)
            p.sent, p.answered, p.pages = nil, nil, 1
        end
        if F.Deals.browsing() or F.Scan.blocking() or F.Trade.busy() or F.AH.foreignRecent() or not F.AH.ready() then
            return
        end
        F.Sniper.yield()
        F.AH.claimQuery(p, "browse", "shopping", 0)
        p.sent, p.at = true, F.Engine.clock()
        if p.parts then
            if not pcall(F.AH.searchKeys, p.parts[p.part]) then
                finish(nil, nil, "search_failed")
            end
        elseif not pcall(F.AH.nameBrowse, p.text) then
            finish(nil, nil, "unknown_item")
        end
    elseif p.answered then
        (p.parts and readList or read)(p)
    end
end

-- AUCTION_HOUSE_BROWSE_RESULTS_*: true when the answer was the lookup's.
function S.onBrowse()
    local p = S.lookup
    if not p or not p.sent or not F.AH.ownsQuery(p) then
        return false
    end
    p.answered = true
    (p.parts and readList or read)(p)
    return true
end

function S.onBrowseFailure()
    local p = S.lookup
    if not p or not p.sent then
        return false
    end
    finish(nil, nil, p.parts and "search_failed" or "unknown_item")
    return true
end

-- entry = { max = copper per unit, or percent = of the item's normal price, qty = units wanted
-- (nil: any), name }
-- Optional min is an inclusive price per unit in copper. Older entries have no lower bound.
-- `resell` (optional): the price the units are resold at (a buy out against an undercut, from
-- Selling -> Undercuts). Such an entry counts down as units are bought and goes when done.
S.PERCENT_MAX = 1000

-- "80%" -> nil, 80; "1g 50s" -> 15000; nil when it is neither.
function S.parseMax(text)
    local percent = tostring(text or ""):match("^%s*(%d+)%s*%%%s*$")
    if percent then
        -- "%d" also takes bytes of Cyrillic letters, which are no number.
        percent = tonumber(percent)
        if percent and percent >= 1 and percent <= S.PERCENT_MAX then
            return nil, percent
        end
        return nil
    end
    local max = U.parseMoney(text)
    return max and max > 0 and max or nil
end

-- What the entry buys up to, each, today: a percentage follows the normal price at this auction
-- house, and buys nothing while there is none.
function S.maxOf(e, key)
    if not e.percent then
        return e.max
    end
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    local usual = h and F.Market.usual(h)
    return U.finite(usual) and math.floor(usual * e.percent / 100) or 0
end

local function resolved(key, e)
    if not e or not e.percent then
        return e
    end
    return { min = e.min, max = S.maxOf(e, key), percent = e.percent, qty = e.qty, name = e.name, plan = e.plan }
end

-- Purchase planner: when a saved entry may be bought. e.plan = { from, to (hours of the day, the
-- window wraps past midnight when from > to), best (only in the item's cheapest part of the day,
-- Market.timing), budget (copper for the whole entry), spent, perDay (buys a day), day, today }.
-- Nothing is bought by itself: outside its plan an entry makes no deal and no alert, and its row
-- says when it will.
local function hourOf(now)
    local t = date("*t", now)
    return t and t.hour or 0
end

function S.cleanPlan(plan)
    if type(plan) ~= "table" then
        return nil
    end
    local function hour(v)
        v = tonumber(v)
        return v and v >= 0 and v <= 23 and math.floor(v) or nil
    end
    local out = {
        from = hour(plan.from),
        to = hour(plan.to),
        best = plan.best == true or nil,
        budget = U.finite(plan.budget) and plan.budget > 0 and math.floor(plan.budget) or nil,
        spent = U.finite(plan.spent) and plan.spent > 0 and math.floor(plan.spent) or nil,
        perDay = U.finite(plan.perDay) and plan.perDay >= 1 and math.floor(plan.perDay) or nil,
        day = plan.day,
        today = plan.today,
    }
    if not out.from or not out.to or out.from == out.to then
        out.from, out.to = nil, nil
    end
    if not (out.from or out.best or out.budget or out.perDay) then
        return nil
    end
    return out
end

function S.setPlan(key, plan)
    local e = S.saved(key)
    if not e then
        return false
    end
    local old = e.plan
    plan = S.cleanPlan(plan)
    if plan and old then
        plan.spent, plan.day, plan.today = old.spent, old.day, old.today
    end
    e.plan = plan
    F.Engine.changed()
    return true
end

-- What purchases still without an answer (Trade.keepUnknown) would take from the saved rule: copper and buys of
-- today from its plan, and units. They may have gone through, so they count until the Journal or the mail
-- settles them.
local function unanswered(key, e, now)
    local cost, today, units = 0, 0, 0
    if e ~= S.saved(key) then
        return cost, today, units -- the plan of a bid (Bids.planWaiting)
    end
    local rule = U.covering(list(), key)
    for _, u in ipairs(F.Engine.char().unknown or {}) do
        local same = u.key == key or U.covering(list(), u.key) == rule
        if same and u.planned then
            cost = cost + (u.cost or 0)
            today = today + (U.localDay(u.at) == U.localDay(now) and 1 or 0)
        end
        if same and u.rule and u.rule == e.id then
            units = units + (u.qty or 0)
        end
    end
    return cost, today, units
end

-- Why the entry waits now, or nil when it may be bought: "hours" (and the hour it opens), "best"
-- (and the part of the day, 1 night .. 4 evening), "budget", "today" (the day's buys are made),
-- "unanswered" (a purchase without an answer may have used up the rest).
function S.waiting(key, now, e)
    e = e or S.saved(key)
    if not e then
        return nil
    end
    now = now or F.Engine.clock()
    local cost, buys, units = unanswered(key, e, now)
    if units > 0 and e.qty and units >= e.qty then
        return "unanswered"
    end
    local p = e.plan
    if type(p) ~= "table" then
        return nil
    end
    if p.budget and (p.spent or 0) >= p.budget then
        return "budget"
    end
    local today = p.day == U.localDay(now) and p.today or 0
    if p.perDay and today >= p.perDay then
        return "today"
    end
    if
        cost > 0 and p.budget and (p.spent or 0) + cost >= p.budget
        or buys > 0 and p.perDay and today + buys >= p.perDay
    then
        return "unanswered"
    end
    if p.from and p.to and not F.Market.inHours(hourOf(now), p.from, p.to) then
        return "hours", p.from
    end
    if p.best then
        local h = F.db and F.Data.market(F.db, F.Engine.scope()).history[key]
        local t = h and F.Market.timing(h, now)
        if t and t.ready and t.low and t.low.p and not F.Market.inSlot(t.low, now) then
            return "best", t.low.p
        end
    end
    return nil
end

-- The units the entry still lets the player buy, at most `qty`: what is left of its plan's budget at
-- its price limit, without what a purchase with no answer yet may have taken.
local function plannedQty(key, e, max, qty)
    local cost, _, units = unanswered(key, e, F.Engine.clock())
    qty = qty and qty - units
    local p = e.plan
    if type(p) ~= "table" or not p.budget or not U.finite(max) or max <= 0 then
        return qty
    end
    local left = math.floor((p.budget - (p.spent or 0) - cost) / max)
    return qty and math.min(qty, left) or left
end

-- The player's own entry when a merchant's price for one unit fits it now, and the units it still
-- lets the player buy (nil: no limit). An order of Undercuts, a trip or a site plan is not asked.
function S.atPrice(key, unit)
    local e = S.saved(key)
    if not e or e.resell or S.waiting(key, nil, e) then
        return nil
    end
    local max = S.maxOf(e, key)
    if not S.inRange(math.floor(unit + 0.5), e.min, max) then
        return nil
    end
    return e, max, plannedQty(key, e, max, e.qty)
end

function S.validRange(min, max)
    return min == nil
        or U.finite(min)
            and min >= 1
            and min <= 99999999999
            and min == math.floor(min)
            and (max == nil or U.finite(max) and min <= max)
end

function S.inRange(unit, min, max)
    return U.finite(unit) and U.finite(max) and unit <= max and (min == nil or U.finite(min) and unit >= min)
end

function S.add(key, max, qty, name, resell, percent, min)
    percent = U.finite(percent) and percent >= 1 and math.min(math.floor(percent), S.PERCENT_MAX) or nil
    if not U.parseKey(key) or not percent and (not U.finite(max) or max <= 0) then
        return false
    end
    -- Editing the maximum alone (including from the price book) keeps a saved floor.
    local old = list()[key]
    if min == nil and type(old) == "table" then
        min = old.min
    end
    if not S.validRange(min, max) then
        return false
    end
    list()[key] = {
        min = min,
        max = not percent and math.floor(max) or nil,
        percent = percent,
        qty = U.finite(qty) and qty > 0 and math.floor(qty) or nil,
        name = name,
        resell = U.finite(resell) and resell > 0 and math.floor(resell) or nil,
        -- An edit of the price or quantity keeps the entry's purchase plan.
        plan = type(old) == "table" and old.plan or nil,
    }
    F.Engine.changed()
    return true
end

-- `qty` units more are needed: an item already on the list keeps the price and the rest the player
-- set, and only its number of units grows to that. An entry for any number stays one.
function S.want(key, max, qty, name)
    local old = S.saved(key)
    if not old then
        return S.add(key, max, qty, name)
    end
    if old.qty and old.qty < qty then
        old.qty = qty
        F.Engine.changed()
    end
    return true
end

-- The money and the buys of the day a purchase takes from the player's own plan.
local function countPlan(p, cost)
    p.spent = (p.spent or 0) + (U.finite(cost) and cost or 0)
    local today = U.localDay(F.Engine.clock())
    if p.day ~= today then
        p.day, p.today = today, 0
    end
    p.today = (p.today or 0) + 1
end

-- Whether the deal is bought under the player's own plan for the item (not a site plan, a trip or
-- an order of Undercuts). Its budget and buys a day count wherever the button was: All too.
function S.planned(d)
    local e = d.mode == "shop" and not (d.order or d.plan or d.transfer) and S.saved(d.key)
    return e and type(e.plan) == "table" or nil
end

function S.planBought(key, cost)
    local e = S.saved(key)
    if e and type(e.plan) == "table" then
        countPlan(e.plan, cost)
    end
end

-- A purchase whose outcome is not known yet is saved with the rule it was made for. The rule is named by an ID,
-- because after a reload it is another table. An edit makes a new rule (S.add), which starts without one.
local ruleCount = 0
function S.ruleID(e)
    if not e.id then
        ruleCount = ruleCount + 1
        e.id = F.Engine.clock() .. "-" .. ruleCount
    end
    return e.id
end

function S.ruleByID(key, id)
    local e = id and S.saved(key)
    return e and e.id == id and e or nil
end

-- Units of the item were bought: a buy-out entry counts them down. `strategy`: the purchase's; only
-- one made for a trip between houses counts toward the trip.
function S.bought(key, qty, strategy, op)
    -- Only a purchase from My list uses up a personal target. A later edit of the
    -- same item, or a purchase for another route, must leave that target intact.
    if op and op.shoppingRule then
        local e = S.saved(key)
        -- An edit of the price or the quantity keeps the plan (S.add): its money and its buys of the day are
        -- counted also when the edit came before the answer to the purchase.
        local p = e and e.plan
        if type(p) == "table" and type(op.shoppingRule.plan) == "table" then
            countPlan(p, op.cost)
        end
        if e == op.shoppingRule and e.qty then
            e.qty = e.qty - qty
            if e.qty <= 0 then
                S.remove(key)
            end
        end
        return
    end
    if strategy == "transfer" then
        local trip = op and F.Transfer.trip()
        local item = trip and trip.items[key]
        if op and (not item or item.max ~= op.shopMax or item.sell ~= op.resell) then
            return
        end
        return F.Transfer.bought(key, qty, op and op.cost, op and op.scope)
    end
    if strategy then
        return
    end
    local e = S.orders[key] or S.saved(key)
    if not e or not e.resell or not e.qty then
        return
    end
    if op and ((S.orders[key] == e) ~= (op.order == true) or e.max ~= op.shopMax or e.resell ~= op.resell) then
        return
    end
    e.qty = e.qty - (qty or 1)
    if e.qty <= 0 then
        if S.orders[key] == e then
            S.orders[key] = nil
        else
            S.remove(key)
        end
    end
end

-- `key`, and the keys of `rows` it stands for: an entry without a Retail item level holds for each level, while
-- what was found for it is kept under the key of its own level.
local function covered(key, rows)
    local out, entry = { key }, { [key] = true }
    for _, row in ipairs(rows) do
        if row.key ~= key and U.covering(entry, row.key) == key then
            out[#out + 1] = row.key
        end
    end
    return out
end

function S.remove(key)
    key = U.covering(list(), key)
    list()[key] = nil
    S.checked[key] = nil
    for _, k in ipairs(covered(key, F.Deals.list)) do
        if k == key or not S.saved(k) then
            F.Deals.removeShop(k)
        end
    end
    F.Engine.changed()
end

-- Every saved rule of this house at once (the page's Remove all, asked first). Orders from Selling,
-- trips and site plans are not the player's list and stay.
function S.removeAll()
    local n = 0
    for _, key in ipairs(S.keys()) do
        S.remove(key)
        n = n + 1
    end
    return n
end

-- Session-only purchase intents from Selling/Undercuts never overwrite saved shopping rules.
S.orders = {}
function S.orderEntry(key)
    return S.orders[key]
end
function S.order(key, max, qty, name, resell)
    if not U.parseKey(key) or not U.finite(max) or max <= 0 or not U.finite(qty) or qty < 1 then
        return false
    end
    S.orders[key] = { max = math.floor(max), qty = math.floor(qty), name = name, resell = resell, origin = "undercuts" }
    return true
end
function S.dropOrder(key)
    S.orders[key] = nil
end
function S.entry(key)
    -- The player's own rule comes before a site plan's row (F.Plans) for the same item.
    if S.orders[key] then
        return S.orders[key]
    end
    if not F.db then
        return nil
    end
    local transfer = F.Transfer.order(key)
    if transfer then
        return transfer
    end
    local own = S.saved(key)
    if own then
        -- A planned entry outside its hours, best time, budget or day's buys is no deal now.
        if S.waiting(key, nil, own) then
            return nil
        end
        local e = resolved(key, own)
        local qty = plannedQty(key, own, e.max, e.qty)
        if qty and qty < 1 then
            return nil
        end
        if qty ~= e.qty then
            e = {
                min = e.min,
                max = e.max,
                percent = e.percent,
                qty = qty,
                name = e.name,
                resell = e.resell,
                plan = e.plan,
            }
        end
        return e
    end
    return F.Plans.order(key) or nil
end

-- The rule the player saved for the item, never a session order: what the list page shows and
-- removes (S.entry, order first, is what deals are evaluated with).
function S.any()
    return F.db ~= nil and next(list()) ~= nil
end

function S.saved(key)
    return F.db and key and list()[U.covering(list(), key)] or nil
end

function S.maxPrice(key)
    local e = S.saved(key)
    return e and S.maxOf(e, key)
end

-- A saved shopping rule can coexist with an order from Selling or a trip.
-- The list may only offer the route it actually shows.
function S.savedDeal(key)
    local d = F.Deals.forPurchase(key, "shop")
    if d and not (d.order or d.plan or d.transfer) and S.saved(key) and S.rangeAllows(d) then
        return d
    end
end

-- A completed check supersedes today's scan even if nothing was in range.
-- Keep just the lowest unit price, including an explicit empty market.
S.checked = {}
function S.observe(key, rows, scope, now)
    if S.saved(key) then
        S.checked[key] = { at = now, scope = scope, unit = rows[1] and rows[1].unit }
    end
end

function S.cheapest(key, history, now)
    local checked = S.checked[key]
    local h = history[key]
    if
        checked
        and checked.scope == F.Engine.scope()
        and now - checked.at <= 300
        and (not h or (h.lotsAt or 0) <= checked.at)
    then
        return checked.unit, true
    end
    return S.lowestOf(key, history, math.floor(now / 86400))
end

-- The cheapest price scans saw since day `since`: of a rule without a Retail item level, at any level of the piece.
function S.lowestOf(key, history, since)
    local function low(h)
        local last = h and h.days and h.days[#h.days]
        return last and (last.d or 0) >= since and last.min or nil
    end
    local best = low(history[key])
    if U.wholeGear(key) then
        local ctx = { history = history, scope = F.Engine.scope() }
        for _, version in ipairs(F.Sniper.gearFor(U.parseKey(key).id, ctx) or {}) do
            local unit = U.levelOf(version) and low(history[version])
            best = unit and math.min(best or unit, unit) or best
        end
    end
    return best
end

function S.sourceContext()
    local saved, by = F.Engine.char().recipes or {}, {}
    for spell, r in pairs(saved) do
        if r.out and r.r then
            by[r.out] = by[r.out] or {}
            by[r.out][spell] = r
        end
    end
    return { saved = saved, by = by, now = F.Engine.clock(), units = {} }
end

local function material(id, history, ctx)
    if ctx.units[id] then
        return ctx.units[id]
    end
    local key = F.AH.keyFor(id)
    local price = key and S.cheapest(key, history, ctx.now)
    local vendor = F.Crafting.merchantPrice(id)
    if not price then
        price = F.Crafting.buyCost(history, id)
    elseif vendor then
        price = math.min(price, vendor)
    end
    ctx.units[id] = { key = key, price = price }
    return ctx.units[id]
end

-- Compare the materials of one recipe run, divided by its yield. Always
-- show this option, even if buying the finished item costs less.
local function sources(key, history, ctx)
    local item = U.parseKey(key)
    local result = {}
    if not item then
        return result
    end
    local id = item.id
    result.merchant, result.estimated = F.Crafting.merchantPrice(id)
    history = history or F.Data.market(F.db, F.Engine.scope()).history
    ctx = ctx or S.sourceContext()
    local function compare(spell, n, reagents)
        if #reagents == 0 then
            return
        end
        local cost, parts = 0, {}
        for i, m in ipairs(reagents) do
            local unit = material(m[1], history, ctx)
            parts[i] = { id = m[1], qty = m[2], key = unit.key, price = unit.price }
            cost = cost and unit.price and cost + unit.price * m[2]
        end
        local each = cost and cost / n
        if
            not result.recipe
            or (each or math.huge) < (result.craft or math.huge)
            or each == result.craft and spell < result.recipe.spell
        then
            result.craft, result.parts = each, parts
            result.recipe = { spell = spell, out = id, n = n, r = reagents }
        end
    end
    for spell, r in pairs(ctx.by[id] or {}) do
        compare(spell, math.max(1, r.n or 1), r.r)
    end
    -- Check the product index before opening a profession. The character's
    -- saved recipes still take precedence over the bundled Forever data.
    local alternatives = not F.AH.isRetail() and F.Static.recipeProducts(id)
    for spell, lines in pairs(alternatives or {}) do
        if not ctx.saved[spell] then
            if type(lines) ~= "table" then
                lines = { lines }
            end
            for _, line in ipairs(lines) do
                local r = F.Levelling.recipe(line, spell)
                if r and r.item == id then
                    compare(spell, math.max(1, r.makes), r.reagents)
                end
            end
        end
    end
    return result
end

function S.sources(key, history, ctx)
    return F.Data.reading(sources, key, history, ctx)
end

-- Add whole batches for the selected quantity. Keep existing price rules
-- and the finished item so the player can still compare both options.
function S.shopIngredients(key)
    local e = S.saved(key)
    local source = e and S.sources(key)
    if not source or not source.craft then
        return
    end
    local batches = math.ceil((e.qty or 1) / source.recipe.n)
    local first
    for _, part in ipairs(source.parts) do
        local need = batches * part.qty - F.Crafting.have(part.id)
        if need > 0 and part.key and not S.blocked(part.key) then
            local old = S.saved(part.key)
            if not old then
                S.add(part.key, part.price, need, (U.itemInfo(part.id)))
            elseif old.qty and not old.resell then
                old.qty = math.max(old.qty, need)
            end
            first = first or part.key
        end
    end
    if first then
        F.Engine.changed()
    end
    return first
end

-- A refresh reads the same keys for the table, its badge and the toolbar.
-- Callers can reorder the returned list, so keep a private copy of the order.
local orderedKeys
function S.keys()
    local out = {}
    if not F.db then
        orderedKeys = nil
        return out
    end
    local entries, count = list(), 0
    for _ in pairs(entries) do
        count = count + 1
    end
    if orderedKeys and #orderedKeys == count then
        for i, key in ipairs(orderedKeys) do
            if entries[key] == nil then
                out = {}
                break
            end
            out[i] = key
        end
        if #out == count then
            return out
        end
    end
    for key in pairs(entries) do
        out[#out + 1] = key
    end
    table.sort(out)
    orderedKeys = {}
    for i, key in ipairs(out) do
        orderedKeys[i] = key
    end
    return out
end

-- Keep a removed shopping rule separate from active rules and orders.
-- The old ignored map remains readable by previous addon versions.
local function origins()
    if type(F.db.hiddenShopping) ~= "table" then
        F.db.hiddenShopping = {}
    end
    return F.db.hiddenShopping
end

function S.block(key, name, origin)
    if not blockedList()[key] or type(origin) == "table" then
        origins()[key] = origin
    end
    blockedList()[key] = name or key
    S.revision = (S.revision or 0) + 1
    for _, k in ipairs(covered(key, F.Deals.list)) do
        F.Deals.remove(k)
    end
    for _, k in ipairs(covered(key, F.Sniper.candidates)) do
        F.Sniper.forget(k)
    end
    local bids = {}
    for k in pairs(F.Bids.offers) do
        bids[#bids + 1] = { key = k }
    end
    for _, k in ipairs(covered(key, bids)) do
        F.Bids.offers[k] = nil -- shown again, the item is checked before a bid
    end
    F.Engine.changed()
end

function S.unblock(key, restore)
    key = U.covering(blockedList(), key)
    local rule = origins()[key]
    if restore and S.blocked(key) and type(rule) == "table" and not S.saved(key) then
        -- Its plan comes back with what it has spent: without it the item was free to buy at once.
        if S.add(key, rule.max, rule.qty, rule.name, rule.resell, rule.percent, rule.min) then
            list()[key].plan = S.cleanPlan(rule.plan)
        end
    end
    origins()[key] = nil
    blockedList()[key] = nil
    S.revision = (S.revision or 0) + 1
    F.Engine.changed()
end

function S.blocked(key)
    return F.db ~= nil and key ~= nil and blockedList()[U.covering(blockedList(), key)] ~= nil
end

function S.blockedKeys()
    local out = {}
    if not F.db then
        return out
    end
    for key, name in pairs(blockedList()) do
        out[#out + 1] = { key = key, name = name, origin = origins()[key] }
    end
    table.sort(out, function(a, b)
        return tostring(a.name) < tostring(b.name)
    end)
    return out
end

-- The list as text
-- One line: "Forever Flip^Linen Cloth;id=2589;max=80%;qty=20^...". The same format as Goldwright's
-- shopping lists: several lines and lists are all read into the one list here. max in plain digits
-- is copper; s = a gear ending's number, so a list names the same gear in another client language.
S.IMPORT_CHARS = 100000
S.IMPORT_MAX = 500

local function clean(text)
    return (tostring(text or ""):gsub("[%^;|`%c]", " "):match("^%s*(.-)%s*$"))
end

function S.export()
    local parts = { "ForeverFlip" }
    for _, key in ipairs(S.keys()) do
        local e, item = list()[key], U.parseKey(key)
        if item then
            local name = clean(e.name or U.itemInfo(item.id) or ("item:" .. item.id))
            local fields = { name, "id=" .. item.id }
            if item.suffix then
                fields[#fields + 1] = "s=" .. item.suffix
            end
            if e.min then
                fields[#fields + 1] = "min=" .. e.min
            end
            fields[#fields + 1] = "max=" .. (e.percent and e.percent .. "%" or e.max)
            if e.qty then
                fields[#fields + 1] = "qty=" .. e.qty
            end
            parts[#parts + 1] = table.concat(fields, ";")
        end
    end
    return table.concat(parts, "^")
end

local function whole(v)
    local n = v:match("^%d+$") and #v <= 11 and tonumber(v)
    return n and n >= 1 and n or nil
end

function S.parseEntry(piece)
    local e, first = {}, true
    for field in (piece .. ";"):gmatch("([^;]*);") do
        if first then
            first = false
            e.name = clean(U.cut(field, 100):gsub('^%s*"(.*)"%s*$', "%1"))
        else
            local k, v = field:match("^%s*(%a+)%s*=%s*(.-)%s*$")
            k = k and k:lower()
            if k == "id" then
                e.id = whole(v)
            elseif k == "s" then
                e.suffix = tonumber(v:match("^%d+$"))
            elseif k == "qty" then
                e.qty = whole(v)
            elseif k == "min" then
                local min = whole(v)
                if e.min or not min then
                    e.problem = "range"
                end
                e.min = min
            elseif k == "max" then
                if e.max or e.percent then
                    e.problem = "range"
                end
                if v:match("^%d+$") then
                    e.max = whole(v)
                else
                    e.max, e.percent = S.parseMax(v)
                end
                if v ~= "" and not e.max and not e.percent then
                    e.problem = "range"
                end
            end
        end
    end
    if not S.validRange(e.min, e.max) then
        e.problem = "range"
    end
    return e
end

-- Entries whose item's kind the game has not told yet wait here (S.stepImport).
S.importing = nil

function S.importKey(e)
    local kind = F.AH.kindOf(e.id)
    if not kind then
        return false
    end
    -- The client's own name wins, so a pasted list cannot show one item and buy another.
    local name = U.itemInfo(e.id)
    local key
    if kind == "gear" then
        if e.suffix then
            key = "g:" .. e.id .. ":#" .. e.suffix
            name = U.endingName(e.id, e.suffix) or e.name
        else
            if not e.idOnly then
                name = e.name ~= "" and e.name or name
            end
            if not name or name == "" then
                return false
            end
            key = U.key(kind, e.id, name)
        end
    else
        key = U.key(kind, e.id)
        if not name then
            return false
        end
    end
    return key, name
end

local function addImported(e)
    local key, name = S.importKey(e)
    if not key then
        return false
    end
    local old = S.saved(key)
    if
        S.blocked(key)
        or old
            and (old.percent ~= e.percent or old.max and (not e.max or e.max > old.max) or old.min and (not e.min or e.min < old.min) or old.resell)
    then
        return true
    end
    if old and old.qty then
        e.qty = math.min(old.qty, e.qty or old.qty)
    end
    S.add(key, e.max, e.qty, name, nil, e.percent, e.min)
    return true
end

-- Returns how many entries were taken and how many lines had no item ID or price.
function S.import(text)
    if type(text) ~= "string" or #text > S.IMPORT_CHARS then
        return 0, 1
    end
    local taken, skipped, waiting = 0, 0, {}
    for line in text:gmatch("[^\r\n]+") do
        local first = true
        for piece in (line .. "^"):gmatch("([^%^]*)%^") do
            if first then
                first = false -- the list's name
            elseif taken < S.IMPORT_MAX then
                local e = S.parseEntry(piece)
                if e.id and not e.problem and (e.max or e.percent) then
                    taken = taken + 1
                    if not addImported(e) then
                        waiting[#waiting + 1] = e
                    end
                else
                    skipped = skipped + 1
                end
            end
        end
    end
    if #waiting > 0 then
        S.importing = { list = waiting, at = F.Engine.clock() }
    end
    return taken, skipped
end

function S.stepImport()
    local job = S.importing
    if not job then
        return
    end
    local left = {}
    for _, e in ipairs(job.list) do
        if not addImported(e) then
            left[#left + 1] = e
        end
    end
    job.list = left
    if #left == 0 or F.Engine.clock() - job.at > S.LOOKUP_TIMEOUT then
        S.importing = nil
        if #left > 0 then
            local note = F.Locale.text("%d items of the pasted list are unknown to the game and were left out.")
            F.Engine.notify(string.format(note, #left))
        end
    end
end

-- Login: which wanted items the data of the last day already shows at or below their price.
S.CHECK_NAMED = 3
local function loginCheck()
    if not F.db then
        return nil
    end
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local today = math.floor(F.Engine.clock() / 86400)
    local hits = {}
    for _, key in ipairs(S.keys()) do
        local max = S.maxOf(list()[key], key)
        if S.inRange(S.lowestOf(key, history, today - 1), list()[key].min, max) then
            hits[#hits + 1] = list()[key].name or U.itemInfo((U.parseKey(key) or {}).id or 0) or key
        end
    end
    if #hits == 0 then
        return nil
    end
    local named = {}
    for i = 1, math.min(S.CHECK_NAMED, #hits) do
        named[i] = hits[i]
    end
    local text = F.Locale.text("Shopping list: %d wanted items were at or below your price in the latest data (%s).")
    return string.format(text, #hits, table.concat(named, ", ") .. (#hits > #named and ", …" or ""))
end

function S.loginCheck()
    return F.Data.borrowDays(loginCheck)
end

-- The site plan an entry belongs to. The player's own plan is a table and S.entry has applied it, so
-- a deal never carries it: a journal entry's `plan` is the ID the site counts it under.
local function sitePlan(e)
    return type(e.plan) ~= "table" and e.plan or nil
end

-- A shopping deal from listings sorted cheapest first: every unit in the wanted price range,
-- up to the wanted quantity and the budget. "Profit" is the saving against the wanted price.
-- `most`: the units of a unique item the player can still carry. An order keeps the quantity the
-- player gave it.
function S.evaluate(rows, key, budget, request, most)
    local e = request or S.entry(key)
    if not e or not S.validRange(e.min, e.max) then
        return nil
    end
    local item = U.parseKey(key)
    local first = 1
    if e.min then
        -- Only an item auction has a selectable ID. The server always fills a
        -- commodity order with the cheapest units, even below a wanted floor.
        while rows[first] and rows[first].unit < e.min do
            if item and item.kind == "commodity" then
                return nil
            end
            first = first + 1
        end
    end
    local qty, cost, saving, used = 0, 0, 0, {}
    for i = first, #rows do
        local r = rows[i]
        if r.unit > e.max then
            break
        end
        local take = r.qty
        if e.qty then
            take = math.min(take, e.qty - qty)
        end
        if most and not request and S.orders[key] ~= e then
            take = math.min(take, most - qty)
        end
        if cost + take * r.unit > budget then
            take = math.floor((budget - cost) / r.unit)
        end
        if take < 1 then
            break
        end
        qty, cost, saving = qty + take, cost + take * r.unit, saving + take * (e.max - r.unit)
        used[#used + 1] = { unit = r.unit, qty = take, auctionID = r.auctionID }
        if item and item.kind ~= "commodity" or (e.qty and qty >= e.qty) then
            break -- items and gear: one auction per purchase
        end
    end
    if qty < 1 then
        return nil
    end
    local profit = saving
    if e.transfer then
        profit = math.floor(F.Transfer.net(key, qty) - cost + 0.5) -- the other house's cut and deposit
    elseif e.resell then
        profit = F.Market.net(e.resell, qty) - cost
    end
    return {
        mode = "shop",
        shopMin = e.min,
        shopMax = e.max,
        order = request ~= nil or S.orders[key] == e or nil,
        plan = sitePlan(e),
        planMode = e.planMode,
        firstRow = first > 1 and first or nil,
        qty = qty,
        cost = cost,
        exit = e.resell or e.max,
        profit = profit,
        roi = cost > 0 and profit / cost or 0,
        maxUnit = used[#used].unit,
        lots = used,
        resell = e.resell,
        transfer = e.transfer,
        wanted = e.qty,
    }
end

-- Recheck saved ranges at the click, at the server quote and again before
-- confirmation. Session orders and independent resale routes have their own limits.
function S.rangeAllows(d, unit, total)
    if S.blocked(d.key) then
        return false
    end
    if (d.route or d.mode) ~= "shop" then
        return true
    end
    local e = d.browseOrder or S.entry(d.key)
    if
        not e
        or ((d.browseOrder or S.orders[d.key]) == e) ~= (d.order == true)
        or e.transfer ~= d.transfer
        or sitePlan(e) ~= d.plan
        or e.planMode ~= d.planMode
        or e.resell ~= d.resell
        or e.min ~= d.shopMin
        or e.max ~= d.shopMax
        or not S.validRange(e.min, e.max)
        or not U.finite(d.qty)
        or d.qty < 1
        or e.qty and d.qty > e.qty
    then
        return false
    end
    for _, lot in ipairs(d.lots or {}) do
        if not S.inRange(lot.unit, e.min, e.max) then
            return false
        end
    end
    if total ~= nil then
        -- A changed multi-unit total can hide a new cheap stack behind an
        -- in-range average. A fresh exact search must establish every price.
        if not S.inRange(unit, e.min, e.max) or e.min and d.qty > 1 and total ~= d.cost then
            return false
        end
    end
    local cost = total or d.cost
    return U.finite(cost) and S.inRange(cost / d.qty, e.min, e.max)
end
