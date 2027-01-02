-- Vendor -> auction house: items a merchant sells for less than they fetch on the auction house
-- (after the 5% cut and the deposit), with measured sales. Read when a merchant window opens; each
-- purchase is a click of the player.
local F = ForeverFlip
local U = F.Util
local M = F.Market
local V = {}
F.Merchant = V

local function historyFor(id, link)
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local key = F.AH.keyFor(id, link)
    if key and history[key] then
        return key, history[key]
    end
    for _, k in ipairs({ U.key("commodity", id), U.key("item", id) }) do
        if history[k] then
            return k, history[k]
        end
    end
end

-- Merchant item info: the capability adapter's (Compat.merchantItem).
local function merchantInfo(i)
    return F.Compat.merchantItem(i)
end

-- Units of the item bought here that the bags do not show yet.
local function underWay(key)
    local n = 0
    for _, t in ipairs(V.pending) do
        if t.key == key then
            n = n + t.qty - t.done
        end
    end
    return n
end

-- Units of the item in the bags. Gear is counted by its ending too: another ending of the same item is
-- another thing, and its arrival is no answer of the merchant.
local function inBags(key, id)
    if U.parseKey(key).kind ~= "gear" then
        return F.Crafting.have(id, true)
    end
    local n = 0
    for _, item in ipairs(F.AH.merchantItems()) do
        n = n + (item.key == key and item.count or 0)
    end
    return n
end

-- The goods as a row of the shopping list: whole lots of the merchant's, or one lot when the entry
-- names no quantity. What the wallet does not cover at all still stands: the click says why.
local function listed(id, link, unit, bundle, available)
    for _, key in ipairs({ F.AH.keyFor(id, link) or false, U.key("commodity", id), U.key("item", id) }) do
        local e, max, left
        if key then
            e, max, left = F.Shopping.atPrice(key, unit)
        end
        if e then
            local want = (left or bundle) - underWay(key)
            if want < 1 then
                return nil
            end
            local lots = math.ceil(want / bundle)
            if available >= 0 then
                lots = math.min(lots, available)
            end
            lots = math.min(lots, math.max(1, math.floor(F.Engine.wallet() / unit / bundle)))
            return lots > 0 and { key = key, shop = e, max = max, qty = lots * bundle } or nil
        end
    end
end

-- Units of the key bought for resale and not sold yet, those still on their way to the bags included.
local function held(key)
    local position = F.Engine.char().positions[key]
    return (position and position.qty or 0) + underWay(key)
end

-- What the shopping list wants from this merchant, then the profitable goods, best profit first. What the run under
-- way came here for is listed by the rule that sent the player: it may sell less often, or be there to disenchant.
local function offers(now)
    now = now or F.Engine.clock()
    local out, wanted = {}, F.FarmTrip.wanted()
    local budget = F.Deals.budget()
    for i = 1, (GetMerchantNumItems and GetMerchantNumItems() or 0) do
        local name, price, quantity, available, purchasable, extended = merchantInfo(i)
        local link = GetMerchantItemLink and GetMerchantItemLink(i)
        local id = link and tonumber(link:match("item:(%d+)"))
        -- A merchant with two of a herb cannot supply a run of crafts (FarmStock.lua keeps his shelf).
        if id and not extended and (available or -1) < 0 and (price or 0) > 0 and (quantity or 0) > 0 then
            F.Crafting.rememberMerchantPrice(id, price / quantity)
        end
        local want = id
            and purchasable ~= false
            and not extended
            and (price or 0) > 0
            and (quantity or 0) > 0
            and listed(id, link, price / quantity, quantity, available or -1)
        if want then
            want.index, want.name, want.link = i, name, link
            want.unit, want.stack, want.profit = price / quantity, quantity, 0
            want.id, want.left = id, available or -1
            out[#out + 1] = want
        elseif id and purchasable ~= false and not extended and (price or 0) > 0 and (quantity or 0) > 0 then
            local key, h = historyFor(id, link)
            local market = h and F.Market.usual(h)
            local unit = price / quantity
            local exit, each, perDay, day, dust
            if wanted[id] then
                local gain, quote, way, value = F.FarmStock.gain(id, unit)
                if way == "disenchant" and gain > 0 then
                    key = key or F.AH.keyFor(id, link) or U.key("item", id)
                    exit, each, day, dust = quote.ask, gain, F.FarmStock.DUST, value
                end
            end
            if not dust and key and U.finite(market) then
                local item = U.parseKey(key)
                local today = type(h.days) == "table" and h.days[#h.days]
                local low = today and today.min
                ---@diagnostic disable-next-line: param-type-mismatch
                local reference = U.finite(low) and math.min(market, low) or market
                reference = math.min(reference, F.Market.saleCap(h) or reference)
                exit = U.below(reference)
                each = M.unitNet(id, item.kind, key, exit) - unit
                local d = F.Deals.saleability(key, h, exit, now)
                -- As a resale on the auction house: the sales times the item's trust factor, and
                -- at most one day of them held, the stock already held included. Offered without
                -- it, every click (or visit) bought one more day of sales.
                perDay = d.known and d.perDay * F.Deals.trust(key, now) or 0
                if each > 0 and (perDay >= 0.5 or wanted[id] and d.known and d.perDay >= F.FarmStock.RARE) then
                    day = math.max(1, math.floor(perDay))
                end
            end
            if day then
                local qty = day - held(key)
                if (available or -1) >= 0 then
                    qty = math.min(qty, available * quantity)
                end
                -- The merchant sells whole lots only, and one more would be over a day of sales.
                qty = math.floor(math.min(qty, math.floor(budget / unit)) / quantity) * quantity
                if qty >= 1 then
                    out[#out + 1] = {
                        index = i,
                        id = id,
                        left = available or -1,
                        key = key,
                        name = name,
                        link = link,
                        unit = unit,
                        stack = quantity,
                        exit = exit,
                        each = each,
                        perDay = perDay,
                        dust = dust, -- what one is worth disenchanted, where that is the plan
                        qty = qty,
                        profit = math.floor(each * qty),
                    }
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if (a.shop ~= nil) ~= (b.shop ~= nil) then
            return a.shop ~= nil
        elseif a.profit ~= b.profit then
            return a.profit > b.profit
        end
        return a.key < b.key
    end)
    return out
end

-- The list last worked out, and what of it the window drew. The card of a run asks far more often than the window.
local kept, drawn
V.KEEP = 2 -- seconds, for a change nothing tells of

local function work(now)
    local out = F.Data.reading(offers, now)
    local sign = {}
    for i, o in ipairs(out) do
        sign[i] = o.key .. "*" .. o.qty
    end
    kept = { list = out, at = F.Engine.uptime(), gold = F.Engine.wallet(), sign = table.concat(sign, " ") }
    return out
end

function V.offers(now)
    local out = work(now)
    drawn = kept.sign
    return out
end

-- The same list for the card, so that it and the window never name different goods or sums. Goods the client loads
-- late reach the card first: the window is asked to draw itself again then.
function V.shown()
    local age = kept and F.Engine.uptime() - kept.at
    if not age or age < 0 or age >= V.KEEP or kept.gold ~= F.Engine.wallet() then
        work()
        if kept.sign ~= drawn then
            drawn = kept.sign
            F.Engine.merchantMoved()
        end
    end
    return kept.list
end

-- His goods changed, or what the bags hold of them.
function V.forget()
    kept = nil
end

-- Why one of his goods is not on the list though he has it: "held" a day of sales, "poor", "gold" or "rare".
function V.whyNot(id, offer)
    local gain = F.FarmStock.gain(id, offer.unit)
    if held(offer.key) > 0 then
        return "held"
    elseif not gain or gain <= 0 then
        return "poor"
    end
    return offer.unit * offer.stack > F.Deals.budget() and "gold" or "rare"
end

-- The units of one stack of the item (1 for items that do not stack).
local function stackOf(index, id)
    local max = tonumber(GetMerchantItemMaxStack and GetMerchantItemMaxStack(index))
    local itemStack = id and tonumber((select(8, U.itemInfo(id))))
    local stack = max and itemStack and math.min(max, itemStack) or max or itemStack or math.huge
    return math.max(1, stack)
end

-- Sends a purchase in calls of at most one stack each: one call for more ends in "Internal Bag Error".
-- `bundle`: the units of one lot where the merchant sells several at once; a call takes whole lots.
local function send(index, qty, stack, bundle)
    local step = math.max(bundle, math.floor(stack / bundle) * bundle)
    while qty > 0 do
        local n = math.min(qty, step)
        F.Log.devTrace("merchant.buy", "offer %s x%s", tostring(index), tostring(n))
        F.Compat.merchantBuy(index, n)
        qty = qty - n
    end
end

-- The units a click on the goods really buys for the wanted amount: whole lots of a bundle.
function V.units(goods, qty)
    local bundle = math.max(1, goods.stack or 1)
    return math.max(1, math.ceil(qty / bundle)) * bundle
end

-- Buys `qty` units of the merchant's item `index` (Compat.merchantGoods) on a click. What the money does
-- not cover is not started, since half of it would be bought before the merchant refused; of what the
-- bags cannot hold only the part that fits is bought. Returns the units sent, or nil and a reason.
function V.purchase(index, goods, qty)
    local id = tonumber(goods.link and goods.link:match("item:(%d+)"))
    local bundle = math.max(1, goods.stack or 1)
    local stack = stackOf(index, id)
    qty = V.units(goods, qty)
    if (goods.price or 0) / bundle * qty > F.Engine.wallet() then
        return nil, "no_money"
    end
    local room = id and F.Compat.roomFor(id, stack) or qty
    -- With no room at all the call goes out all the same: the game says why itself.
    if room >= bundle and room < qty then
        qty = math.floor(room / bundle) * bundle
    elseif room < bundle then
        qty = bundle
    end
    send(index, qty, stack, bundle)
    return qty
end

-- Merchant transactions
-- Sales and purchases sent to a merchant are booked when the bags show them, never at the click:
-- the merchant may refuse a call (no room, sold out) or its answer may come late. A transaction
-- { kind = "sell" | "buy" | "buyback", qty, wait, seen(), onDone(n), onGiveUp(left, closing) } tells through
-- seen() how many of its units the bags show done; V.settle books the new ones (onDone) and gives up
-- on the rest after `wait` seconds (onGiveUp). A closing merchant ends the sales at once; purchases
-- still arrive after the window closed, so they keep their wait. V.settle runs on every bag change
-- (BAG_UPDATE_DELAYED), when the merchant closes, after a purchase and at every step of a sale.
V.pending = {}
V.BUY_WAIT = 10

local function preciseNow()
    return GetTime and GetTime() or F.Engine.clock()
end

function V.track(t)
    t.done, t.at = 0, preciseNow()
    V.pending[#V.pending + 1] = t
    return t
end

function V.settle(closing)
    if #V.pending == 0 then
        return -- every bag change in the game asks
    end
    V.forget()
    local now, list = preciseNow(), V.pending
    V.pending = {}
    for _, t in ipairs(list) do
        local n = math.min(t.qty, math.max(0, t.seen())) - t.done
        if n > 0 then
            t.done = t.done + n
            t.onDone(n)
        end
        if t.done < t.qty then
            if closing and t.kind == "sell" or now - t.at >= t.wait then
                if t.onGiveUp then
                    t.onGiveUp(t.qty - t.done, closing)
                end
            else
                V.pending[#V.pending + 1] = t
            end
        end
    end
end

-- `n` units of a merchant purchase reached the bags: stock, the journal entry, and the shopping list.
local function bookPurchase(w, n)
    local c = F.Engine.char()
    local cost = math.ceil(w.unit * n)
    local mode = w.mode or w.shop and "shop" or "flip"
    F.Data.addPosition(c, w.key, w.name, n, cost, mode, w.exit, F.Engine.clock())
    F.Data.log(c, {
        at = F.Engine.clock(),
        kind = "buy",
        key = w.key,
        name = w.name,
        qty = n,
        amount = cost,
        -- Without it a recount took the mode of the item's lot: a lot started by an own-use
        -- purchase up to 15 minutes before turned this resale into own use.
        mode = mode,
        merchant = true, -- bought from a merchant: no auction house lot was taken (Scan.ownBought)
    })
    if w.shop then
        F.Shopping.bought(w.key, n, nil, { shoppingRule = w.shop, cost = cost })
    end
    F.Engine.changed()
end

-- Books a purchase as its units reach the bags. Units already on their way belong to the click before.
local function awaitPurchase(w, id, qty)
    local before = inBags(w.key, id) + underWay(w.key)
    V.track({
        kind = "buy",
        key = w.key,
        qty = qty,
        wait = V.BUY_WAIT,
        seen = function()
            return inBags(w.key, id) - before
        end,
        onDone = function(n)
            bookPurchase(w, n)
        end,
    })
end

-- Buys the suggested quantity of one offer (a click) and books it as stock for resale. In calls of at
-- most one stack each: one call for more than a stack ends in "Internal Bag Error", and items that do
-- not stack need a bag slot each. Never more than the free slots of the general bags hold. Returns
-- true and the units bought, or false and a reason (none when the merchant's row is no longer the one
-- offered: the page is only drawn again, as after a click on the goods).
function V.buy(offer)
    if not offer or not BuyMerchantItem then
        return false
    end
    local id = tonumber(offer.link and offer.link:match("item:(%d+)"))
    if not id then
        return false
    end
    local _, price, lot = merchantInfo(offer.index)
    local link = GetMerchantItemLink and GetMerchantItemLink(offer.index)
    if link ~= offer.link or (price or 0) / math.max(1, lot or 1) ~= offer.unit then
        return false
    end
    local stack = stackOf(offer.index, id)
    local bundle = offer.stack or 1
    local qty = math.floor(math.min(offer.qty, F.AH.freeBagSlots() * stack) / bundle) * bundle
    if qty < 1 then
        return false, "bags_full"
    end
    local cost = math.ceil(offer.unit * qty)
    if cost > F.Engine.wallet() then
        return false, "no_money"
    end
    -- Booked as the units reach the bags (merchant transactions above).
    local w = {
        key = offer.key,
        name = U.linkName(offer.link) or offer.name or offer.key,
        unit = offer.unit,
        exit = offer.exit,
        shop = offer.shop,
    }
    awaitPurchase(w, id, qty)
    V.sending = true
    send(offer.index, qty, stack, bundle)
    V.sending = nil
    V.settle()
    F.FarmTrip.bought()
    return true, qty
end

-- What merchants sell for the professions: thread, vials, flux, dyes.
local function supply(id)
    return id and (F.Static.supplies[id] or F.Crafting.VENDOR_REAGENTS[id])
end

-- A supply bought any other way, in the game's own window or in the goods list, so that the crafts it
-- goes into count its price. It is for the player's own use unless the item is held for something else.
-- Runs after the game's BuyMerchantItem.
function V.onBuy(index, quantity)
    if V.sending then
        return
    end
    local name, price, stack, _, _, extended = merchantInfo(index)
    local link = GetMerchantItemLink(index)
    local id = link and tonumber(link:match("item:(%d+)"))
    local key = supply(id) and F.AH.keyFor(id, link)
    if not key or extended or (price or 0) <= 0 then
        return
    end
    stack = math.max(1, stack or 1)
    local held = F.Engine.char().positions[key]
    awaitPurchase({
        key = key,
        name = U.linkName(link) or name or key,
        unit = price / stack,
        mode = held and held.mode or "shop",
    }, id, quantity or stack)
end

-- Refused by hand
-- The item data prices some items no merchant buys, and only a try tells. The player's own
-- right-click is one: the item used at an open merchant, and then the game's "the merchant doesn't
-- want that item". The error names no item, so it is the one used just before that is still in its
-- slot; with two such items nothing is learned.
V.REFUSE_WINDOW = 3
V.used = {}

function V.onUse(bag, slot)
    -- A Sell all job sends several stacks at once and judges its own (T.stepVendor).
    if F.Trade.vendorJob or not MerchantFrame or not MerchantFrame:IsShown() then
        return
    end
    local info = F.Compat.bagItem(bag, slot)
    if info and info.itemID then
        V.used[#V.used + 1] = { bag = bag, slot = slot, id = info.itemID, at = preciseNow() }
    end
end

function V.onError(message)
    if #V.used == 0 or not ERR_VENDOR_NOT_INTERESTED or message ~= ERR_VENDOR_NOT_INTERESTED then
        return
    end
    local now, id, link, several = preciseNow(), nil, nil, false
    local recent = {}
    for _, u in ipairs(V.used) do
        local info = now - u.at <= V.REFUSE_WINDOW and F.Compat.bagItem(u.bag, u.slot)
        if info and info.itemID == u.id then
            recent[#recent + 1] = u
            several = several or id ~= nil and id ~= u.id
            id, link = u.id, info.hyperlink
        end
    end
    V.used = recent
    if id and not several and F.AH.noteRefused(id) then
        local text = F.Locale.text("%s: merchants do not buy it, so it is not offered as a vendor sale any more.")
        F.Log.add("trade", string.format(text, link or U.itemInfo(id) or ("item:" .. id)))
    end
end

function V.hook()
    if not V.hooked then
        V.hooked = F.Compat.onUseBagItem(V.onUse)
        if hooksecurefunc and BuyMerchantItem then
            hooksecurefunc("BuyMerchantItem", V.onBuy)
        end
        if hooksecurefunc and BuybackItem then
            hooksecurefunc("BuybackItem", V.onBuyback)
        end
    end
end

-- What merchants really pay
-- WoW Forever's server pays less than the client's item data says for some items. The buyback list
-- shows what was paid for each of the last things sold, so every price there is remembered for the
-- account (F.db.vendorSeen) and used before the client's (F.AH.vendorPrice). The newest sale wins,
-- so a patch that changes a price is learned at the next sale. Damaged gear sells for less and the
-- list does not say how damaged it was: for gear a lower price only replaces a higher one when the
-- client's price changed (a patch), otherwise the highest seen is kept.
local function buybackInfo(i)
    if C_MerchantFrame and C_MerchantFrame.GetBuybackItemInfo then
        local ok, info = pcall(C_MerchantFrame.GetBuybackItemInfo, i)
        if ok and type(info) == "table" then
            return info.price, info.quantity or info.stackCount
        end
    end
    if GetBuybackItemInfo then
        local _, _, price, quantity = GetBuybackItemInfo(i)
        return price, quantity
    end
end

-- Sales to a merchant made by hand are booked too: the buyback list is compared with the one seen
-- before, and each new entry of an item in stock is a vendor sale (T.onVendorSale). Sales of the
-- Sell vendor deals button are booked by it and only matched here (V.expectSale).
V.buyback, V.expected = nil, {}

function V.expectSale(id, qty)
    V.expected[id] = (V.expected[id] or 0) + qty
end

function V.cancelExpectedSale(id, qty)
    V.expected[id] = math.max(0, (V.expected[id] or 0) - qty)
end

local function buybackEntries()
    local list = {}
    for i = 1, (GetNumBuybackItems and GetNumBuybackItems() or 0) do
        local link = GetBuybackItemLink and GetBuybackItemLink(i)
        local id = link and tonumber(link:match("item:(%d+)"))
        local price, quantity = buybackInfo(i)
        if id and U.finite(price) and U.finite(quantity) and quantity >= 1 then
            list[#list + 1] = {
                index = i,
                id = id,
                link = link,
                price = price,
                qty = quantity,
                sig = link .. "|" .. price .. "|" .. quantity,
            }
        end
    end
    return list
end

-- A full buyback window can hide repeated identical sales. Bag decreases together with
-- exactly matching payment provide independent evidence; neither one alone is a sale.
local function bagSnapshot()
    local counts = {}
    for _, item in ipairs(F.AH.merchantItems()) do
        counts[item.key] = (counts[item.key] or 0) + item.count
    end
    return counts
end

-- What the merchant still offers back, by key: any other sale is final (D.settleSales).
local function settleSales(list)
    local offered = {}
    for _, e in ipairs(list) do
        local key = F.AH.keyFor(e.id, e.link)
        if not key then
            return -- its data is still loading
        end
        offered[key] = true
    end
    F.Data.settleSales(F.Engine.char(), offered)
end

-- The journal's sale a row of the buyback list stands for, nil when it was never in the stock. The list and
-- the journal keep the sales in the same order, so of several equal stacks the row counts from the newest.
local function saleOf(row, key)
    local journal, back = F.Engine.char().journal, {}
    for _, t in ipairs(V.pending) do
        back[t.sale or false] = true
    end
    local same, unlisted, guess = {}, nil, nil
    for i = #journal, 1, -1 do
        local e = journal[i]
        local sold = e.held and e.key == key and e.held.sold
        if sold == nil and e.held and e.key == key then
            -- Seen only by the bags and the money, or sold before the stack was kept: known by its price.
            if not unlisted and math.floor(e.amount / e.qty) == math.floor(row.price / row.qty) then
                unlisted = e
            end
        elseif sold and sold.qty == row.qty and not back[e] then
            if sold.price == row.price then
                same[#same + 1] = e
            elseif sold.guess then
                guess = guess or e
            end
        end
    end
    local place = 1
    for _, other in ipairs(V.buyback) do
        place = place + (other.index > row.index and other.sig == row.sig and 1 or 0)
    end
    return same[math.min(place, #same)] or unlisted or guess
end

-- The list shows what the merchant paid for a stack the Sell button sold.
local function pricePaid(key, sold)
    local journal = F.Engine.char().journal
    for i = #journal, 1, -1 do
        local e = journal[i]
        local kept = e.key == key and e.held and e.held.sold
        if kept and kept.guess and kept.qty == sold.qty then
            e.held.sold = sold
            return
        end
    end
end

-- An item bought back, in the game's own window or in ours: its units return to the stock once they are in
-- the bags, and their sale leaves the journal. Runs after the game's BuybackItem, whose list may have moved
-- up already, so the row is taken from the list seen before the click.
function V.onBuyback(index)
    local row
    for _, e in ipairs(V.buyback or {}) do
        row = e.index == index and e or row
    end
    local key = row and F.AH.keyFor(row.id, row.link)
    if not key then
        return
    end
    local before, at, sale = inBags(key, row.id) + underWay(key), preciseNow(), saleOf(row, key)
    V.track({
        kind = "buyback",
        key = key,
        sale = sale,
        qty = row.qty,
        wait = V.BUY_WAIT,
        seen = function()
            -- The merchant may have refused (no money, no room). Units that come later are others.
            return preciseNow() - at < V.BUY_WAIT and inBags(key, row.id) - before or 0
        end,
        onDone = function(n)
            if sale then
                F.Data.unsell(F.Engine.char(), sale, n)
            end
            -- V.watchBuyback finds sales a full list hides by the money they brought: this was no sale.
            V.knownMoney = (V.knownMoney or 0) - math.floor(row.price * n / row.qty)
            F.Engine.changed()
        end,
    })
end

-- MERCHANT_SHOW establishes the baseline; only later changes are booked.
function V.watchBuyback(first)
    local list, bags, money = buybackEntries(), bagSnapshot(), GetMoney and GetMoney()
    local now = F.Engine.clock()
    if first or not V.buyback then
        settleSales(list)
        V.buyback, V.expected, V.inferred, V.pendingAt = list, {}, {}, nil
        V.bags, V.money, V.knownQty, V.knownMoney = bags, money, {}, 0
        return 0
    end
    local before, sales, prices, visibleQty = {}, {}, {}, {}
    for _, e in ipairs(V.buyback) do
        before[e.sig] = (before[e.sig] or 0) + 1
    end
    local visibleMoney = 0
    for _, e in ipairs(list) do
        local key = F.AH.keyFor(e.id, e.link)
        if key then
            local each = math.floor(e.price / e.qty)
            if prices[key] and prices[key].each ~= each then
                prices[key].ambiguous = true -- durability can change a gear item's vendor price
            else
                prices[key] = prices[key] or { id = e.id, each = each }
            end
        end
        if (before[e.sig] or 0) > 0 then
            before[e.sig] = before[e.sig] - 1
        elseif key then
            -- Bags and money may prove the sale before its new buyback row arrives.
            -- Consume that evidence once when the delayed row becomes visible.
            local qty, each = e.qty, math.floor(e.price / e.qty)
            for _, credit in ipairs(V.inferred or {}) do
                if credit.key == key and credit.each == each and now - credit.at <= 5 then
                    local n = math.min(qty, credit.qty)
                    qty, credit.qty = qty - n, credit.qty - n
                end
            end
            local sold = { qty = e.qty, price = e.price }
            sales[#sales + 1] = { key = key, id = e.id, qty = qty, each = each, sold = sold }
            visibleQty[key] = (visibleQty[key] or 0) + qty
            visibleMoney = visibleMoney + qty * each
        end
    end
    V.knownQty = V.knownQty or {}
    V.knownMoney = (V.knownMoney or 0) + visibleMoney
    for key, n in pairs(visibleQty) do
        V.knownQty[key] = (V.knownQty[key] or 0) + n
    end
    if #list >= 12 and V.bags and money and V.money and (not V.pendingAt or now - V.pendingAt <= 5) then
        local missing, total = {}, 0
        for key, p in pairs(prices) do
            local n = (V.bags[key] or 0) - (bags[key] or 0) - (V.knownQty[key] or 0)
            if n > 0 and p.each > 0 and not p.ambiguous then
                missing[key], total = n, total + n * p.each
            end
        end
        if total > 0 and money - V.money == V.knownMoney + total then
            for key, n in pairs(missing) do
                local p = prices[key]
                sales[#sales + 1] = { key = key, id = p.id, qty = n, each = p.each }
                V.inferred = V.inferred or {}
                V.inferred[#V.inferred + 1] = { key = key, each = p.each, qty = n, at = now }
                V.knownQty[key] = (V.knownQty[key] or 0) + n
            end
            V.knownMoney = V.knownMoney + total
        end
    end
    local settled = money and V.money and money - V.money == V.knownMoney
    for key, n in pairs(V.knownQty) do
        if (V.bags[key] or 0) - (bags[key] or 0) ~= n then
            settled = false
        end
    end
    -- A bag decrease with delayed payment must retain its original baseline too.
    for key in pairs(prices) do
        if (V.bags[key] or 0) - (bags[key] or 0) > (V.knownQty[key] or 0) then
            settled = false
        end
    end
    if not settled then
        V.pendingAt = V.pendingAt or now
    end
    if settled or V.pendingAt and now - V.pendingAt > 5 then
        V.pendingAt = nil
        V.bags, V.money, V.knownQty, V.knownMoney = bags, money, {}, 0
    end
    local booked = 0
    for _, e in ipairs(sales) do
        local n = math.min(V.expected[e.id] or 0, e.qty)
        V.expected[e.id], e.qty = (V.expected[e.id] or 0) - n, e.qty - n
        if n > 0 and e.sold then
            pricePaid(e.key, e.sold)
        end
        if e.qty > 0 and F.Trade.onVendorSale(e.key, e.qty, e.each, e.sold) then
            booked = booked + 1
        end
    end
    local credits = {}
    for _, credit in ipairs(V.inferred or {}) do
        if credit.qty > 0 and now - credit.at <= 5 then
            credits[#credits + 1] = credit
        end
    end
    V.inferred = credits
    V.buyback = list
    return booked
end

-- What the open merchant sells for money: { id, price (of one), avail (pieces, -1 without a limit) }, and whether that
-- is all he has: not while a part of the window is still loading or hidden by its filter.
function V.shelf()
    local out, n = {}, F.Compat.merchantCount()
    local whole = n > 0 and F.Compat.merchantShowsAll()
    for i = 1, n do
        local _, price, quantity, available, purchasable, extended = merchantInfo(i)
        if not price then
            whole = false
        elseif not extended and purchasable ~= false and price > 0 then
            local id = F.Compat.merchantItemID(i)
            if id then
                out[#out + 1] = { id = id, price = price / math.max(1, quantity or 1), avail = available or -1 }
            else
                whole = false
            end
        end
    end
    return out, whole
end

-- One lot of an item of the open merchant: { key, unit, stack }. Otherwise nil and why: "out", "late" while the
-- client has not loaded it, or "no" when the window does not show it.
function V.lotOf(id)
    for i = 1, F.Compat.merchantCount() do
        local _, price, quantity, available, purchasable, extended = merchantInfo(i)
        if
            F.Compat.merchantItemID(i) == id
            and purchasable ~= false
            and not extended
            and (price or 0) > 0
            and (quantity or 0) > 0
        then
            local link = GetMerchantItemLink and GetMerchantItemLink(i)
            if available == 0 then
                return nil, "out"
            elseif not link then
                F.AH.requestItem(id)
                return nil, "late"
            end
            local key = historyFor(id, link) or F.AH.keyFor(id, link) or U.key("item", id)
            return { key = key, unit = price / quantity, stack = quantity }
        end
    end
    return nil, select(2, V.shelf()) and "no" or "late"
end

-- Who sells the supplies of the professions, and where the player stood at their window.
-- F.db.sellers[itemID][name] = { map, x, y, at }.
function V.learnSellers(now)
    now = now or F.Engine.clock()
    local npc = F.Compat.npcName()
    local map, x, y = F.Compat.playerSpot()
    if not npc or not map then
        return
    end
    for i = 1, (GetMerchantNumItems and GetMerchantNumItems() or 0) do
        local _, price, _, available, _, extended = merchantInfo(i)
        local id = F.Compat.merchantItemID(i)
        if supply(id) and not extended and (available or -1) < 0 and (price or 0) > 0 then
            F.db.sellers = F.db.sellers or {}
            F.db.sellers[id] = F.db.sellers[id] or {}
            F.db.sellers[id][npc] = { map = map, x = x, y = y, at = now }
        end
    end
end

-- What this merchant takes off the full price for the character at the window. The dearest stack tells it
-- best, because the game rounds the price of a stack to whole copper. The full prices are WoW Forever's.
function V.learnDiscount(now)
    local npc = F.Compat.npcName()
    if not npc or F.AH.isRetail() then
        return
    end
    local full, paid = 0, nil
    for i = 1, (GetMerchantNumItems and GetMerchantNumItems() or 0) do
        local _, price, quantity, _, _, extended = merchantInfo(i)
        local id = F.Compat.merchantItemID(i)
        local listed = (id and F.Static.supplies[id] or 0) * math.max(1, quantity or 1)
        if listed > full and not extended and (price or 0) > 0 then
            full, paid = listed, price
        end
    end
    if paid then
        local off = math.max(0, math.floor((1 - paid / full) * 100 + 0.5))
        F.Crafting.rememberDiscount(npc, off, now or F.Engine.clock())
    end
end

-- Where to buy `id` from a merchant: { name, map, x, y }. One the player visited, on the same map or the last one,
-- stands before the list of the Farm tab.
function V.seller(id)
    local here = F.Compat.playerSpot()
    local best
    for name, s in pairs(F.db.sellers and F.db.sellers[id] or {}) do
        local near, bestNear = s.map == here, best and best.map == here
        if not best or near and not bestNear or near == bestNear and (s.at or 0) > (best.at or 0) then
            best = { name = name, map = s.map, x = s.x, y = s.y, at = s.at }
        end
    end
    return best or F.FarmStock.nearest(id)
end

function V.learnBuyback(now)
    local seen = F.db and F.db.vendorSeen
    if not seen or not GetNumBuybackItems or not GetBuybackItemLink then
        return 0
    end
    now = now or F.Engine.clock()
    local learned = 0
    for i = 1, (GetNumBuybackItems() or 0) do
        local link = GetBuybackItemLink(i)
        local id = link and tonumber(link:match("item:(%d+)"))
        local price, quantity = buybackInfo(i)
        if id and U.finite(price) and price >= 0 and U.finite(quantity) and quantity >= 1 then
            local each = math.floor(price / quantity)
            local client = F.AH.clientVendorPrice(id)
            local old = seen[id]
            F.AH.refusedItems()[id] = nil -- a merchant bought it: an earlier refusal was wrong
            local keep = type(old) == "table"
                and F.AH.kindOf(id) == "gear"
                and old.c == client
                and U.finite(old.p)
                and old.p > each
            if not keep and (type(old) ~= "table" or old.p ~= each or old.c ~= client) then
                seen[id] = { p = each, t = now, c = client }
                learned = learned + 1
            elseif type(old) == "table" then
                old.t = now
            end
        end
    end
    return learned
end

-- Learned prices that differ from the client's: { { id, seen, client } }, newest first.
function V.differences()
    local out = {}
    for id, r in pairs(F.db and F.db.vendorSeen or {}) do
        if type(r) == "table" and r.c and r.p ~= r.c then
            out[#out + 1] = { id = id, seen = r.p, client = r.c, at = r.t or 0 }
        end
    end
    table.sort(out, function(a, b)
        return a.at > b.at
    end)
    return out
end
