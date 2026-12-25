-- Buying and selling. Every purchase, post and vendor sale starts from a click of the player;
-- nothing is bought or listed automatically.
local F = ForeverFlip
local U = F.Util
local M = F.Market
local T = {}
F.Trade = T

local function clock()
    return F.Engine.clock()
end

local function char()
    return F.Engine.char()
end

local function displayName(key, link)
    local item = U.parseKey(key)
    -- The client hands out links named "[]" while an item is not loaded: the item's own name then.
    local name = U.linkName(link)
    if name == "" then
        name = nil
    end
    name = name or (item and U.itemInfo(item.id))
    if not name and item then
        F.AH.requestItem(item.id)
        return "item:" .. item.id, true
    end
    return name or key
end

-- A name written down before the client had loaded the item is asked for again.
local function savedName(name, key)
    return U.realName(name, key) or displayName(key)
end

function T.busy()
    return T.op ~= nil and T.op.state ~= "done"
end

-- A post waits for the game's AUCTION_HOUSE_AUCTION_CREATED (up to 10 seconds) before the next one:
-- a second post meanwhile would take the place of the first in T.lastPost.
function T.postingNow()
    local l = T.lastPost
    return l ~= nil and #l.ids < l.auctions and clock() - l.at < (#l.ids == 0 and 10 or 30)
end

-- Buying
-- T.op = { state = "quote" | "quoted" | "awaiting", key, kind, id, qty, cost, unit, auctionID, deal }
-- A purchase goes out only while no search waits for its answer and the server is ready: the game
-- queues a message behind an unanswered one, and on WoW Forever some are never answered, so a
-- purchase sent then never left (no money spent, no answer). Background searches rest while a
-- checked deal is selected (Deals.holding), so the way is free within a second or two.
local function sellerAllowed(deal)
    if not F.Sellers.allowed(deal) then
        return false
    end
    -- My Bids may have supplied the owner since this item's last check.
    local lot = deal.kind ~= "commodity" and deal.lots and deal.lots[1]
    if lot and lot.auctionID then
        local row = deal.sellerLots and deal.sellerLots[1] or lot
        return F.Sellers.status(F.Bids.sellerFor(lot.auctionID, row)) ~= "blocked"
    end
    return true
end

-- How many more of a unique item the player can take, or nil when the item has no such limit. A unit
-- bought and still in the mail counts, because the next one could not be taken out beside it. One
-- up for sale does not: nobody carries it.
T.carryLimits = {}
function T.carryRoom(id, key)
    local limit = T.carryLimits[id]
    if limit == nil then
        if not U.itemInfo(id) then
            return nil
        end
        limit = F.Compat.carryLimit(id)
        T.carryLimits[id] = limit
    end
    if not limit then
        return nil
    end
    local p = char().positions[key]
    local waiting = p and p.qty or 0
    for a in T.eachOwned(key) do
        waiting = waiting - (a.sold and 0 or a.qty or 1)
    end
    return math.max(0, limit - math.max(waiting, F.Compat.itemCount(id, true)))
end

function T.canBuy(deal)
    return deal
        and not deal.review
        and (not deal.approvedLead or F.Deals.forPurchase(deal.key, deal.mode) == deal)
        and (deal.mode ~= "vendor" or not F.AH.refusedByMerchant(deal))
        and not deal.pendingDeposit
        and not deal.limitsChanged
        and not deal.provisional
        and deal.verified
        and clock() - deal.verified <= F.Deals.FRESH
        and not T.busy()
        and F.AH.isOpen()
        and sellerAllowed(deal)
        and F.Shopping.rangeAllows(deal)
end

function T.quoteFor(deal, op)
    return op ~= nil
        and deal ~= nil
        and op.key == deal.key
        and (op.state == "quote" or op.state == "quoted")
        and not deal.review
        and not deal.limitsChanged
        and not deal.pendingDeposit
        and not deal.provisional
        and op.route == F.Deals.routeOf(deal)
        and op.order == deal.order
        and op.browseOrder == deal.browseOrder
        and (not op.estimate or op.qty == deal.qty and op.estimate == deal.cost)
        and op.transfer == deal.transfer
        and op.plan == deal.plan
end

function T.matchesQuote(key, mode)
    local op = T.op
    return op ~= nil and op.key == key and T.quoteFor(F.Deals.forPurchase(key, mode), op)
end

-- The deal's lot can be bought from its check: a commodity always, an item only while its search
-- is the last item search (the server sells it from that search alone).
local function lotReady(deal)
    return deal.kind == "commodity" or F.AH.searchedLast(deal.id, deal.key)
end

-- Selection and mouse movement may prepare read-only data; buying still needs a click.
-- An explicit row click asks for the exact lots again, even after Check all.
-- Invalidate every route for this key while the shared request is pending.
function T.checkSelection(key)
    if not key or not F.AH.isOpen() then
        return false
    end
    F.Engine.input()
    T.cancel()
    F.Deals.clearReview()
    local deal = F.Deals.get(key, "all")
    if deal then
        for route in F.Deals.eachRoute(deal) do
            route.verified = nil
        end
    end
    F.Engine.message = nil
    return F.Deals.verify(key, nil, "selection")
end

-- Whether the check `key` already has is one Buy can act on, so there is nothing to ask again.
function T.checked(key, mode)
    local deal = F.Deals.forPurchase(key, mode)
    return deal and T.canBuy(deal) and lotReady(deal) or false
end

function T.prepareBuy(key, mode)
    local deal = F.Deals.forPurchase(key, mode)
    if not deal or T.busy() or not F.AH.isOpen() then
        return false
    end
    if T.checked(key, mode) then
        return true
    end
    deal.verified = nil -- a failed preparation cannot leave the earlier ready mark usable
    F.Engine.message = nil
    F.Deals.verify(key)
    F.Engine.changed()
    return false
end

-- The button is actionable only once the query/quote connection is available.
function T.readyToBuy(deal)
    return T.canBuy(deal)
        and not (deal.mode == "vendor" and deal.short)
        and not T.postingNow()
        and not F.Deals.pending(deal.key)
        and not F.Deals.searching()
        and not F.Sniper.inFlight()
        and F.AH.available()
        and lotReady(deal)
end

-- Whether Buy is shown pressable, as T.wayShown is for Post and Cancel. The sniper and the automatic
-- checks hold the way for a moment at a time, and Buy went grey with each of them: a player missed
-- deals waiting for it. A click on a busy way is refused with "press Buy again" and makes the
-- background rest (T.buy, T.wayFree), so the next click buys. The deal's own check, a search the
-- player asked for and a post still turn it off.
function T.buyShown(deal)
    if T.readyToBuy(deal) then
        return true
    end
    return T.canBuy(deal)
            and not (deal.mode == "vendor" and deal.short)
            and not F.Deals.pending(deal.key)
            and lotReady(deal)
            and T.wayShown()
        or false
end

-- The same test without its side effect. Buttons use T.wayShown: a refused click ("the auction
-- house is busy") makes background work rest (T.wayFree), so the click after it goes through.
-- `peek` false (a click): the throttle watchdog is kept up to date (AH.ready).
function T.wayReady(peek)
    return F.AH.isOpen()
        and not F.AH.restricted()
        and not T.busy()
        and not T.postingNow()
        and not F.Deals.searching()
        and not F.Sniper.inFlight()
        and F.AH.ready(peek ~= false)
end

-- Whether a button that needs the way is shown pressable. Background searches (Check all, the
-- sniper) turn the throttle off and on every half second, and Post, Cancel and Bid blinked with
-- it. Their clicks go through T.wayFree, which makes the background work rest: such a button stays
-- on while only background work holds the way. A search the player asked for still turns it off.
function T.wayShown()
    if not F.AH.isOpen() or F.AH.restricted() or T.busy() or T.postingNow() then
        return false
    end
    if T.wayReady(true) then
        return true
    end
    return not F.Deals.foreground()
end

-- The way to the server is free: no search waits for its answer and the throttle is ready. When it
-- is not, background work rests for a few seconds so the next click goes through.
--
-- The server takes about two messages a second, a purchase among them, and the game lets an addon
-- buy, bid or post only inside a real click: a click that came too early cannot be sent later by
-- itself. So it is remembered (T.early), and the moment the way is free the page says to press
-- again and Buy reads "Buy now" (T.watchWay), instead of leaving the player to guess when.
T.WAY_WAIT = 8
function T.wayFree(key)
    if T.wayReady(false) then
        T.early = nil
        return true
    end
    F.Deals.holdUntil = clock() + 5
    T.early = { key = key, untilAt = clock() + T.WAY_WAIT }
    return false
end

-- "wait" while an early click on Buy of this deal waits for its turn, "now" once the way is free.
function T.buyTurn(key)
    local w = T.early
    if not w or w.key ~= key then
        return nil
    end
    return w.free and "now" or "wait"
end

local BUSY_MESSAGE = { buy_busy = true, post_busy = true }
function T.watchWay()
    local w = T.early
    if not w then
        return
    elseif clock() > w.untilAt then
        T.early = nil
        F.Engine.changed()
    elseif not w.free and T.wayReady(true) then
        w.free = true
        F.Deals.holdUntil = math.max(F.Deals.holdUntil or 0, clock() + 5)
        if BUSY_MESSAGE[F.Engine.message] then
            F.Engine.notify("way_free")
        end
        F.Engine.urgent = true
    end
end

-- Whether a click can take a single unit of the deal: a commodity for a merchant. Other items are
-- bought one auction per click anyway.
function T.canTakeOne(deal)
    return deal ~= nil and deal.mode == "vendor" and deal.kind == "commodity"
end

-- Whether the purchase under way takes one unit of this deal instead of all of it.
function T.takingOne(deal)
    local op = T.op
    return op ~= nil and op.one == true and op.key == deal.key and op.route == F.Deals.routeOf(deal)
end

-- `mode` (optional): the route to buy of a lot that pays both ways (Deals.get); else the page's.
-- `one`: a single unit, to see that a merchant takes it.
function T.buy(key, mode, one)
    if T.ambiguous and clock() - (T.ambiguous.at or 0) > 30 then
        T.ambiguous = nil
    end
    local deal = F.Deals.forPurchase(key, mode)
    if not T.canBuy(deal) then
        return false, "verify_first"
    end
    one = one and T.canTakeOne(deal) or false
    if deal.mode == "vendor" then
        F.Deals.fitWallet(deal, one)
        -- A vendor offer is listed whole even when the purse covers none of it: the click says so
        -- rather than asking the auction house for nothing. The spending limit is named first: it
        -- is the reason the purse is empty while the bags still hold the money.
        if deal.qty < 1 then
            if
                F.Engine.wallet() >= (deal.offer and deal.offer.cost or 0)
                or F.Engine.wallet() >= (deal.lots and deal.lots[1] and deal.lots[1].unit or math.huge)
            then
                return false, "spend_limit"
            end
            return false, "no_money"
        end
    end
    -- Item buckets may contain many auctions; this click buys only the first auction.
    local lot = deal.lots and deal.lots[1]
    local cost = deal.kind == "commodity" and deal.cost or lot and lot.unit or deal.cost
    if cost > F.Engine.wallet() then
        return false, "no_money"
    end
    if T.overLimit(cost) then
        return false, "spend_limit"
    end
    -- Listed over the gold limits (setting hideOverGold off): read again, for the gold there is now.
    if deal.over then
        F.Deals.verify(deal.key)
        return false, "spend_limit"
    end
    -- One deal can be a share of the gold: with less of it than at the check the lot is read again,
    -- to buy what the share allows now. A vendor deal and an approved exception have no such limit.
    if deal.mode ~= "vendor" and not deal.approvedLead and cost > F.Deals.budget() then
        if not deal.browseOrder then
            F.Deals.verify(deal.key)
        end
        return false, "spend_limit"
    end
    -- A resale below the median keeps to its own limits as well (a day's spending, a share
    -- of the money on hand).
    if deal.strategy == "median" and cost > F.Deals.medianRoom() then
        return false, "spend_limit"
    end
    if not T.wayFree(deal.key) then
        return false, "buy_busy"
    end
    if deal.id and not lotReady(deal) then
        -- Another item was searched since this lot was read: the server would drop the purchase.
        -- The lot is read again (it goes first), and the next click buys.
        T.prepareBuy(deal.key, mode)
        return false, "buy_recheck"
    end
    if deal.browseOrder and not F.AH.listingAvailable(deal) then
        deal.verified = nil
        return false, "price_changed"
    end
    F.Engine.message = nil
    local op = {
        key = deal.key,
        kind = deal.kind,
        id = deal.id,
        -- Units bought out against an undercut are resold at the player's price.
        mode = deal.planMode or deal.resell and "flip" or deal.mode,
        route = F.Deals.routeOf(deal),
        plan = deal.plan,
        planMode = deal.planMode,
        planned = F.Shopping.planned(deal),
        order = deal.order,
        browseOrder = deal.browseOrder,
        browseRows = deal.browseOrder and deal.rows,
        checkedAt = deal.browseOrder and deal.verified,
        resell = deal.resell,
        transfer = deal.transfer,
        shopMax = deal.shopMax,
        strategy = deal.transfer and "transfer" or not deal.resell and deal.strategy or nil, -- T25: "median"
        exit = deal.resell or deal.exit,
        link = deal.link,
        at = clock(),
    }
    if deal.kind == "commodity" then
        op.shopMin, op.one = deal.shopMin, one
        op.sellerLots = deal.sellerLots
        op.state, op.qty, op.cost, op.estimate = "quote", deal.qty, deal.cost, deal.cost
        -- The price event can arrive before the quote call returns: the operation is set first.
        T.op = op
        if not pcall(F.AH.quote, deal.id, deal.qty) then
            if T.op == op then
                T.op = nil
            end
            return false, "error"
        end
        if T.op ~= op then
            return false, op.result or "price_changed"
        end
    else
        local firstLot = deal.lots and deal.lots[1]
        if not firstLot or not firstLot.auctionID then
            return false, "verify_first"
        end
        op.state, op.qty, op.cost, op.auctionID = "awaiting", 1, firstLot.unit, firstLot.auctionID
        op.money = F.Engine.wallet() -- the price leaving the wallet confirms the purchase (T.onMoney)
        if not pcall(F.AH.buyItem, firstLot.auctionID, firstLot.unit) then
            return false, "error"
        end
        T.op = op
    end
    -- Money leaving the wallet from now on may be this purchase: an earlier one reported as not gone
    -- through is no longer watched for (T.onMoney). Its answer can still come before this one's, unless
    -- this is the same lot again.
    T.late = nil
    local last = T.noReply
    if last and clock() - last.at <= T.LATE_WATCH and not (op.auctionID and op.auctionID == last.op.auctionID) then
        op.before = last.op
    end
    F.Engine.changed()
    return true
end

-- COMMODITY_PRICE_UPDATED (unit price, total price). The game's own dialog also takes a price that
-- comes after the one shown: a confirmed purchase pays the server's last one, so Confirm must name it.
function T.onQuote(unit, total)
    local op = T.op
    if not op or op.state ~= "quote" and op.state ~= "quoted" or op.state == "quoted" and total == op.cost then
        return
    end
    F.Log.trace("buy.quote", "%s x%s: asked %s, deal %s", op.key, tostring(op.qty), tostring(total), tostring(op.cost))
    if
        U.finite(total)
        and U.finite(unit)
        and unit > 0
        and unit <= total
        and U.finite(op.qty)
        and op.qty >= 1
        and total >= op.qty
        and total % 1 == 0
        and total <= (op.state == "quoted" and op.estimate or op.cost)
        and F.Shopping.rangeAllows(op, unit, total)
    then
        op.state, op.cost, op.at = "quoted", total, clock()
        op.quotedAt = GetTime and GetTime() or nil
        F.Engine.notify("quote_ready")
    else
        F.Engine.try("AH.cancelQuote", F.AH.cancelQuote)
        T.op = nil
        op.result = "price_changed"
        F.Engine.notify(op.result)
        if not op.browseOrder then
            F.Deals.verify(op.key)
        end
    end
    F.Engine.changed()
end

function T.onQuoteFailed()
    local op = T.op
    if op and (op.state == "quote" or op.state == "quoted") then
        F.Log.trace("buy.quote", "%s x%s: no price from the server", op.key, tostring(op.qty))
        T.op = nil
        op.result = "price_changed"
        F.Engine.notify(op.result)
        if not op.browseOrder then
            F.Deals.verify(op.key)
        end
        F.Engine.changed()
    end
end

-- Returns true, or false and the message it showed (a caller passing on its own would replace it).
function T.confirm()
    local op = T.op
    if not op or op.state ~= "quoted" then
        return false
    end
    local why
    if
        not F.Sellers.allowed(op)
        or op.estimate and not T.matchesQuote(op.key, op.browseOrder and "browse" or op.route)
        or not F.Shopping.rangeAllows(op)
        or (op.browseOrder and op.browseOrder.scope ~= F.Engine.scope())
    then
        why = "verify_first"
    elseif op.cost > F.Engine.wallet() then
        why = "no_money"
    elseif
        T.overLimit(op.cost)
        or op.route ~= "vendor" and op.cost > F.Deals.budget()
        or op.strategy == "median" and op.cost > F.Deals.medianRoom()
    then
        why = "spend_limit"
    elseif not F.AH.isOpen() or F.AH.restricted() then
        why = "restricted"
    end
    if why then
        op.result = why
        T.cancel()
        F.Engine.notify(why)
        return false, why
    end
    -- A purchase on a stale quote ends in "Internal auction error" on WoW Forever: ask for a new
    -- quote in the same click instead; the next click confirms it.
    local left = F.AH.quoteRemaining()
    if clock() - op.at > 25 or (left and left < 2) then
        F.Engine.try("AH.cancelQuote", F.AH.cancelQuote)
        op.state, op.at = "quote", clock()
        local quoteStatus = "requote"
        if not pcall(F.AH.quote, op.id, op.qty) then
            T.op = nil
            quoteStatus = "quote_expired"
        end
        F.Engine.notify(quoteStatus)
        F.Engine.changed()
        return false, quoteStatus
    end
    op.walletBefore = F.Engine.wallet()
    if not pcall(F.AH.confirm, op.id, op.qty) then
        F.Engine.notify("error")
        return false, "error"
    end
    op.state, op.at = "awaiting", clock()
    F.Engine.changed()
    return true
end

function T.cancel()
    local op = T.op
    if op and (op.state == "quote" or op.state == "quoted") then
        F.Engine.try("AH.cancelQuote", F.AH.cancelQuote)
        T.op = nil
        F.Engine.changed()
    end
end

-- Buy run: every vendor deal bought click after click (the Buy first button, To vendor page). The game
-- takes a purchase only from a click, and an item auction only right after a search of that item:
-- so the run checks one deal at a time, just before the click that buys it, and the next lot of
-- the same item is bought without a new search. Check all and the sniper rest meanwhile, so
-- nothing else takes the way to the server. A deal that can no longer be bought is skipped.
-- T.run = { key = deal being bought, skipped = { [key] = true }, bought = lots, clicked = time }
-- Score exactly the purchase a click can send. A commodity buys a quantity, while an item
-- result's qty counts separate auctions and only its first auction can be bought per click.
-- What a run click on `d` buys: the quantity and its cost, the lots taken added to `used` when given.
-- Counting and choosing the next click need only the two numbers, so they build no tables.
local function runFigures(d, used)
    if not d or d.mode ~= "vendor" or not U.finite(d.exit) or type(d.lots) ~= "table" then
        return 0, 0
    end
    -- A vendor offer the purse covers none of is on the page (listed whole) but not bought.
    if d.short then
        return 0, 0
    end
    local budget = F.Deals.spendable()
    local qty, cost = 0, 0
    for _, lot in ipairs(d.lots) do
        if not U.finite(lot.unit) or lot.unit <= 0 or lot.unit >= d.exit then
            break
        end
        local take
        if d.kind == "commodity" then
            take = math.min(lot.qty or 1, math.floor((budget - cost) / lot.unit))
        else
            take = lot.auctionID and lot.unit <= budget and 1 or 0
        end
        if take < 1 then
            break
        end
        qty, cost = qty + take, cost + take * lot.unit
        if used then
            used[#used + 1] = { unit = lot.unit, qty = take, auctionID = lot.auctionID }
        end
        if d.kind ~= "commodity" then
            break
        end
    end
    return qty, cost
end

local function runPurchase(d)
    local used = {}
    local qty, cost = runFigures(d, used)
    if qty < 1 then
        return nil
    end
    return { qty = qty, cost = cost, profit = qty * d.exit - cost, lots = used }
end

-- The deals a run can buy, each as (deal, profit) to fn, in F.Deals.list order. One the page's quick
-- filter hides is never bought.
local function eachRunDeal(fn)
    local only = F.Engine.screen().onlyDeals
    for _, entry in ipairs(F.Deals.list) do
        -- A lot that pays both ways is bought here as its vendor deal (Deals.route).
        local d = F.Deals.route(entry, "vendor")
        if d and not (T.run and T.run.skipped[d.key]) and (not only or only[d.key]) then
            local qty, cost = runFigures(d)
            if qty >= 1 then
                fn(d, qty * d.exit - cost)
            end
        end
    end
end

-- Whether a goes before b: rows of the table first in its order, then by profit, then by key.
local function runBefore(aRow, aProfit, aKey, bRow, bProfit, bKey)
    if (aRow ~= nil) ~= (bRow ~= nil) then
        return aRow ~= nil
    end
    if aRow and aRow ~= bRow then
        return aRow < bRow
    end
    if aProfit ~= bProfit then
        return aProfit > bProfit
    end
    return aKey < bKey
end

-- `first`: only the purchase of the next click is wanted. The deals go in the order of the To vendor
-- table as the player sorted it (the screen's vendorOrder, Engine.screen): Buy first buys the top row that can be bought,
-- never one further down. Deals the table has not shown yet follow, by profit; exact ties use the
-- key so selection stays stable. The run asks for the first one every frame: it is found in one
-- pass, where sorting all of them made 190 KB of garbage a frame with 400 deals.
function T.runTargets(first)
    local order = F.Engine.screen().vendorOrder or {}
    if first then
        local best, bestRow, bestProfit
        eachRunDeal(function(d, profit)
            local row = order[d.key]
            if not best or runBefore(row, profit, d.key, bestRow, bestProfit, best.key) then
                best, bestRow, bestProfit = d, row, profit
            end
        end)
        return { best }
    end
    local scored = {}
    eachRunDeal(function(d, profit)
        scored[#scored + 1] = { deal = d, profit = profit, row = order[d.key] }
    end)
    table.sort(scored, function(a, b)
        return runBefore(a.row, a.profit, a.deal.key, b.row, b.profit, b.deal.key)
    end)
    local out = {}
    for i, score in ipairs(scored) do
        out[i] = score.deal
    end
    return out
end

-- How many deals the run can still buy (the "Buy next (N left)" button), without ordering them.
function T.runCount()
    local n = 0
    eachRunDeal(function()
        n = n + 1
    end)
    return n
end

-- A run ends by itself when the To vendor page is left or no click came for T.RUN_IDLE seconds:
-- it holds Check all and the sniper while it lasts.
T.RUN_IDLE = 60

function T.runStart()
    T.run = { skipped = {}, bought = 0, clicked = clock() }
    T.runStep()
    F.Engine.changed()
    return T.run ~= nil
end

function T.runStop()
    if T.run then
        T.run = nil
        F.Engine.changed()
    end
end

-- Called every frame: keeps the next deal of the run checked and ready for the next click.
function T.runStep()
    local run = T.run
    if not run then
        return
    end
    local ui = F.Engine.screen()
    local away = ui.frame and (not ui.shown or ui.section ~= "deals" or ui.filter ~= "vendor")
    if not F.AH.isOpen() or away or clock() - run.clicked > T.RUN_IDLE then
        T.run = nil
        F.Engine.changed()
        return
    end
    if T.busy() then
        return
    end
    -- Wallet changes, a completed purchase and live checks can all change the best next click.
    local d = T.runTargets(true)[1]
    if not d then
        -- The other auctions of a bucket just bought are read again (Deals.afterPurchase): they have
        -- no auction ID to buy until that check is back, so the run waits for it.
        if run.key and F.Deals.pending(run.key) then
            return
        end
        T.run = nil
        F.Engine.notify(run.bought > 0 and "run_done" or "no_deal")
        F.Engine.changed()
        return
    end
    if run.key ~= d.key then
        run.key, run.checks = d.key, 0
        F.Engine.emit("select", d.key)
    end
    -- Checked and still fresh (and, for an item, its search is the last one): ready, even when the
    -- way to the server is busy for a moment. Only a stale check is sent again.
    local fresh = T.canBuy(d) and lotReady(d)
    if F.Deals.pending(d.key) then
        -- A Check all request is background priority and rests during a run. Promote this
        -- existing request to a manual check; merely waiting for it would hold it forever.
        local foreground = F.Deals.foreground()
        if not foreground or foreground.key ~= d.key then
            F.Deals.verify(d.key)
        end
        return
    end
    if fresh then
        return
    end
    -- Not checked lately, or another item was searched since: read the lot again. A deal that
    -- stays unconfirmed after two checks is left out of the run.
    run.checks = (run.checks or 0) + 1
    if run.checks > 2 then
        run.skipped[d.key], run.key = true, nil
        return
    end
    F.Deals.verify(d.key)
end

-- The quote of the deal the run is buying (a quote of another deal is not the run's to confirm).
local function runQuote()
    local op = T.op
    return op ~= nil and T.run ~= nil and op.key == T.run.key and op.route == "vendor" and op.state == "quoted"
end

-- The Confirm button appears where Buy was just clicked: a click in the first moment (a double
-- click) is not taken, so the total is on screen before anything is bought.
T.CONFIRM_DELAY = 0.8
function T.confirmTooSoon()
    local op = T.op
    return op ~= nil and op.state == "quoted" and op.quotedAt ~= nil and GetTime() - op.quotedAt < T.CONFIRM_DELAY
end

-- Confirm for a mouse button: a double click on Buy never confirms (T.confirmTooSoon).
function T.confirmClick()
    if T.confirmTooSoon() then
        return false, "quote_ready"
    end
    return T.confirm()
end

-- One click of the run: confirms the run's quoted purchase, or buys the deal the run has ready.
function T.runClick()
    if T.run then
        T.run.clicked = clock()
    end
    if runQuote() then
        local ok, why = T.confirm()
        return ok, why or "confirm"
    end
    -- A quote of another deal (Buy on another page or deal): this button never confirms it.
    local op = T.op
    if
        op
        and not (T.run and op.key == T.run.key and op.route == "vendor")
        and (op.state == "quote" or op.state == "quoted")
    then
        T.cancel()
    end
    if not T.run then
        if not T.runStart() then
            return false, "no_deal"
        end
    end
    T.runStep()
    if not T.run then
        return false, "no_deal"
    end
    local d = T.run.key and F.Deals.forPurchase(T.run.key, "vendor")
    if not d or not T.readyToBuy(d) then
        return false, "run_checking"
    end
    if d.kind == "commodity" then
        local purchase = runPurchase(d)
        if not purchase then
            return false, "no_deal"
        end
        d.qty, d.cost, d.profit, d.lots = purchase.qty, purchase.cost, purchase.profit, purchase.lots
        d.maxUnit = d.lots[#d.lots].unit
        d.roi = d.profit / d.cost
    end
    local ok, why = T.buy(d.key, "vendor")
    if ok then
        T.run.bought = T.run.bought + 1
        T.run.checks = 0
    end
    return ok, why
end

-- The run's state for its button: "confirm", "ready", "checking", "busy" or nil (no run).
function T.runState()
    if runQuote() then
        return "confirm"
    end
    if not T.run then
        return nil
    end
    if T.busy() then
        return "busy"
    end
    local d = T.run.key and F.Deals.forPurchase(T.run.key, "vendor")
    return d and T.readyToBuy(d) and "ready" or "checking"
end

-- Setting spendLimit: what one auction house visit may spend on deals (Deals.visitLimit).
function T.overLimit(cost)
    local limit = F.Deals.visitLimit()
    return limit ~= nil and (F.Engine.spent or 0) + (cost or 0) > limit
end

-- An auction house mail stays in the mailbox up to 30 days: what waits for one is kept that long.
T.MAIL_DAYS = 31

-- Purchases Forever Flip booked whose buyer invoice is still to come by mail (T.onBuyerInvoice
-- must not book them again): name (lower case) -> { n = units, settled = units already accounted
-- for elsewhere, at = time of the last purchase }.
local function awaitInvoice(c, name, qty)
    c.awaitMail = type(c.awaitMail) == "table" and c.awaitMail or {}
    local k = string.lower(name or "")
    local w = c.awaitMail[k]
    if type(w) ~= "table" or clock() - (w.at or 0) > T.MAIL_DAYS * 86400 then
        w = { n = 0, settled = 0 }
    end
    w.n, w.at = w.n + qty, clock()
    c.awaitMail[k] = w
end

-- The units a seller invoice settles are no longer to be booked by their buyer invoice: the sale is
-- proof the purchase went through, so booking its mail again would add stock that was never paid for
-- (in game: bought, sold, the sale's mail read, then the buyer's mail — the item was counted twice
-- and its lot stayed open for good). They are counted as settled; takeAwaited takes them first.
-- Drained here as well as in T.onBuyerInvoice, because the seller's mail is the one that comes first.
local function settleAwaited(c, name, qty)
    local w = type(c.awaitMail) == "table" and c.awaitMail[string.lower(name or "")]
    if type(w) == "table" and (w.n or 0) > 0 then
        local n = math.min(qty or 0, w.n)
        w.n, w.settled = w.n - n, (w.settled or 0) + n
    end
end

function T.awaitBuyerInvoice(name, qty)
    awaitInvoice(char(), name, qty)
end

-- The units of a buyer invoice that belong to purchases awaiting it; returns the units left.
-- Units already accounted for elsewhere (settled: their sale was booked) are consumed first, so the
-- mail of a purchase that has been sold is matched rather than booked a second time.
local function takeAwaited(c, name, count)
    local w = type(c.awaitMail) == "table" and c.awaitMail[string.lower(name or "")]
    if type(w) == "table" and clock() - (w.at or 0) <= T.MAIL_DAYS * 86400 then
        local done = math.min(count, w.settled or 0)
        w.settled, count = (w.settled or 0) - done, count - done
        local n = math.min(count, w.n or 0)
        w.n, count = w.n - n, count - n
    end
    return count
end

-- Purchases booked from their money or event in the last T.OWN_LINE seconds: { name (lower case),
-- qty, at }. Their own "You won an auction" line can still come after that, and it must neither
-- close an open bid on the same item nor confirm the next purchase of it (T.onChat).
T.OWN_LINE = 10
local ownLines = {}

local function forgetOwnLines()
    for i = #ownLines, 1, -1 do
        if clock() - ownLines[i].at > T.OWN_LINE then
            table.remove(ownLines, i)
        end
    end
end

local function bookPurchase(c, op, name, source)
    F.Engine.spent = (F.Engine.spent or 0) + (op.cost or 0)
    awaitInvoice(c, name, op.qty)
    F.Data.addPosition(
        c,
        op.key,
        name,
        op.qty,
        op.cost,
        op.mode,
        op.exit,
        clock(),
        nil,
        source,
        nil,
        op.strategy,
        op.link
    )
    F.Data.log(c, {
        at = clock(),
        kind = "buy",
        key = op.key,
        name = name,
        qty = op.qty,
        amount = op.cost,
        mode = op.mode,
        strategy = op.strategy,
        plan = op.plan or false,
    })
    if op.planned and not op.shoppingRule then
        F.Shopping.planBought(op.key, op.cost)
    end
    if op.route == "shop" and (op.mode == "flip" or op.shoppingRule) and not op.plan then
        F.Shopping.bought(op.key, op.qty, op.strategy, op)
    end
end

local function bought(op, line)
    local name = displayName(op.key, op.link)
    bookPurchase(char(), op, name, "addon")
    if not line then
        forgetOwnLines()
        ownLines[#ownLines + 1] = { name = string.lower(name), qty = op.qty, at = clock() }
    end
    -- A purchase booked late (T.late) must not end another one under way.
    if T.op == op then
        T.op = nil
    end
    op.result = "bought"
    F.Engine.notify(op.result)
    if F.Advisor then
        F.Advisor.onBought(op)
    end
    -- Gear and items are bought one auction per click: the deal is worked out again from the lots
    -- already read, without the lot just bought, so the next click buys the next lot at once.
    F.Deals.afterPurchase(op)
    -- A resale's price is one step below the lot after the ones it buys: a cheap lot left behind
    -- undercuts it. The player is told to buy the rest (in game: one of two 4-silver gloves bought,
    -- the other then sold below the resale price).
    local rest = op.mode == "flip" and op.kind ~= "commodity" and F.Deals.forPurchase(op.key, op.route)
    if rest and rest.mode == "flip" and type(rest.lots) == "table" and #rest.lots > 0 then
        F.Engine.notify("bought_more")
    end
    F.Engine.changed()
end

-- The won line of a purchase booked a moment ago (ownLines) is taken: true when it was one.
local function ownLine(name, count)
    local lower = string.lower(name)
    forgetOwnLines()
    for i, b in ipairs(ownLines) do
        if b.name == lower and (not count or count == b.qty) then
            table.remove(ownLines, i)
            return true
        end
    end
    return false
end

-- Seconds the wallet is watched after a purchase was reported as not gone through.
T.LATE_WATCH = 180

local function failed(op, why)
    T.op = nil
    op.result = why or "buy_failed"
    F.Engine.notify(op.result)
    if not op.browseOrder then
        F.Deals.verify(op.key)
    end
    F.Engine.changed()
end

-- The event names no purchase. While an earlier commodity has no answer yet and this one's price has
-- not left the wallet, the answer is taken for the earlier one, which its won line or its mail books.
function T.onCommodityBought()
    local op = T.op
    if op and op.kind == "commodity" and op.state == "awaiting" then
        local before = op.before
        if before and before.kind == "commodity" and F.Engine.wallet() > op.walletBefore - op.cost then
            op.before = nil
            return
        end
        bought(op)
    end
end

-- A purchase that may have gone through or not: the player settles it in the journal, else its won
-- line or its mail does.
local function keepUnknown(op, why)
    local c = char()
    c.unknown = c.unknown or {}
    c.unknown[#c.unknown + 1] = {
        at = op.at,
        key = op.key,
        name = displayName(op.key, op.link),
        qty = op.qty,
        cost = op.cost,
        mode = op.mode,
        exit = op.exit,
        strategy = op.strategy,
        route = op.route,
        plan = op.plan,
        planned = op.planned,
        order = op.order,
        shopMax = op.shopMax,
        resell = op.resell,
    }
    T.op = nil
    F.Engine.notify(why or "buy_unknown")
    F.Engine.changed()
end

-- The server can report a purchase as failed and deliver it all the same (players report it after
-- "Internal auction error", and then buy twice). Money already gone: the purchase is kept as unknown,
-- and its mail books it. Money still there: the wallet is watched like after no answer (T.onMoney).
function T.onCommodityFailed()
    local op = T.op
    if not op or op.kind ~= "commodity" or op.state ~= "awaiting" then
        return
    end
    local wallet = F.Engine.wallet()
    if op.walletBefore and op.walletBefore - wallet == op.cost then
        keepUnknown(op, "buy_failed_paid")
        return
    end
    T.late = { op = op, at = clock(), untilAt = clock() + T.LATE_WATCH, wallet = wallet }
    failed(op)
end

-- A bid placed or raised since `at` (Bids.place, Bids.answer): it took money from the wallet too.
local function bidSince(at)
    for _, b in pairs(char().bids or {}) do
        if type(b) == "table" and (b.at or 0) >= at then
            return true
        end
    end
    return false
end

-- PLAYER_MONEY: the price of an awaited item purchase left the wallet. On WoW Forever the purchase
-- event does not always come, and the chat line "You won an auction" is hidden from addons on newer
-- clients, so the money is the sign that does not fail.
function T.onMoney()
    local wallet = F.Engine.wallet()
    local late = T.late
    -- What this change took from the wallet: T.late keeps the wallet as of the change before.
    local step = late and (late.wallet or wallet) - wallet
    if late then
        late.wallet = wallet
    end
    local op = T.op
    if op and op.kind ~= "commodity" and op.state == "awaiting" and op.money then
        local spent, before = (op.wallet or op.money) - wallet, op.before
        op.wallet = wallet
        if before and not before.left and spent == before.cost and (spent ~= op.cost or before.result == "bought") then
            -- The price of an earlier purchase without an answer: it says nothing of this one.
            before.left, op.money = true, op.money - spent
        elseif wallet <= op.money - (op.cost or 0) then
            bought(op)
        end
        return
    end
    if late and (clock() > late.untilAt or bidSince(late.at)) then
        -- Over, or a bid took money meanwhile: a change of the purchase's price may be the bid's.
        T.late = nil
    elseif late and not op and step == late.op.cost then
        -- The purchase reported as not gone through was taken after all: one change of exactly its
        -- price, with no other purchase under way (a repair, a deposit or two smaller costs that
        -- only add up to it are not the purchase).
        T.late = nil
        bought(late.op)
        F.Engine.notify("bought_late")
    end
end

function T.onItemBought(auctionID)
    local op = T.op
    local before = op and op.before
    if before and auctionID and before.auctionID == auctionID then
        if before.result ~= "bought" then
            bought(before)
            F.Engine.notify("bought_late")
        end
        return
    end
    if op and op.kind ~= "commodity" and op.state == "awaiting" and (not auctionID or auctionID == op.auctionID) then
        bought(op)
    end
end

-- Never attach diagnostics to T.lastPost. It becomes a saved listing on success.
local postLockdown, postChecked
local postHold

-- A late creation can still settle the listing after the form closes.
-- Keep runtime ownership separate from the copy written to the journal.
function T.releasePost()
    if postHold then
        F.Data.release(postHold, "post")
        postHold = nil
    end
end

local function setPosting(listing)
    T.releasePost()
    T.lastPost = listing
    if listing then
        postHold = F.Data.acquireItem(listing, "post", listing.scope)
    end
end

function T.onError(err)
    -- A post the server refused gets no AUCTION_HOUSE_AUCTION_CREATED: the wait for it ends now
    -- rather than keeping every posting button off for ten seconds. An item the server will not
    -- take is held for this visit, so Post all goes on to the next; a restriction holds nothing.
    local l = T.lastPost
    if l and #l.ids == 0 and clock() - l.at <= 10 then
        setPosting(nil)
        T.dismissPostWarning()
        local codes = Enum and Enum.AuctionHouseError
        if codes and err ~= nil and err == codes.HasRestriction then
            local restriction, checked = F.AH.restricted()
            T.lastPostRestriction = {
                at = clock(),
                sendLockdown = postLockdown,
                replyLockdown = F.Compat.combatLockdown(),
                sendChecked = postChecked,
                replyChecked = checked,
                restriction = restriction,
            }
            F.Engine.notify("post_restricted")
        else
            T.held[l.key] = true
            F.Engine.notify("post_refused")
        end
        F.Engine.changed()
    end
    local op = T.op
    if op and op.state == "awaiting" and op.kind ~= "commodity" then
        -- AUCTION_HOUSE_SHOW_ERROR has no auction ID and may belong to another action. It can
        -- also precede the successful purchase's money/event/chat update. Keep the operation
        -- awaiting confirmation (and block a second Buy) until success or the normal timeout.
        -- The wallet may already have changed before PLAYER_MONEY is dispatched.
        T.onMoney()
        F.Engine.changed()
    end
end

-- A purchase kept as unknown (no answer in 30 seconds, T.step) whose won line came after all is
-- settled as bought: true when the line was one.
local function settleUnknown(name, count)
    local lower = string.lower(name)
    for i, u in ipairs(char().unknown or {}) do
        if string.lower(u.name or "") == lower and (not count or count == u.qty) then
            T.settle(i, true)
            F.Engine.notify("bought")
            return true
        end
    end
    return false
end

-- What the auction house tells of an auction: a sale, an outbid, a won or an expired one. The name can
-- be missing, and so can the auction.
local notices = {}
function notices.outbid(name, _, auctionID)
    if not name and not auctionID then
        F.Bids.liveDue = 0 -- the game's list of bids tells which one
    elseif F.Bids.outbid(name, nil, auctionID) then
        F.Log.sound("outbid")
    end
end
function notices.won(name, count, auctionID)
    if not name or ownLine(name, count) then
        return -- the line of a purchase already booked from its money or event
    end
    local op = T.op
    local waiting = op and op.state == "awaiting"
    if
        waiting
        and string.lower(name) == string.lower(displayName(op.key, op.link))
        and (not count or count == op.qty)
        and (not auctionID or not op.auctionID or auctionID == op.auctionID)
    then
        bought(op, true)
    elseif not settleUnknown(name, count) and not waiting then
        F.Bids.won(name, nil, nil, auctionID)
    end
end
function notices.sold()
    T.ownedDue = 0
    F.Log.sound("sold")
    -- One greeting a year, after the game's own line about the sale.
    if F.db.settings.tellAuctions ~= false and F.Season.firstSale() then
        F.Log.add("trade", F.Locale.text("Merry Christmas. Your first sale of the day."), { chat = true })
    end
end
function notices.expired()
    T.ownedDue = 0
end

-- The current client sends these as events and writes the line in the chat window itself; a client
-- that sends the chat line too tells the same thing twice. One told the other way within
-- T.NOTICE_PAIR seconds is taken once.
T.NOTICE_PAIR = 2
local heard = {}
local function tell(way, kind, text, count, auctionID)
    local name
    if text then
        count = count or tonumber(text:match("%(x(%d+)%)%s*$"))
        name = text:gsub("%s*%(x%d+%)%s*$", "")
    end
    local now = clock()
    for i = #heard, 1, -1 do
        local h = heard[i]
        if now - h.at > T.NOTICE_PAIR then
            table.remove(heard, i)
        elseif h.way ~= way and h.kind == kind and h.name == name then
            table.remove(heard, i)
            return
        end
    end
    heard[#heard + 1] = { way = way, kind = kind, name = name, at = now }
    notices[kind](name, count, auctionID)
end

local CHAT_LINES = {
    { "ERR_AUCTION_OUTBID_S", "outbid" }, -- the bid can still be answered on Shopping list, My bids
    { "ERR_AUCTION_WON_S", "won" }, -- also printed when the purchase event never comes
    { "ERR_AUCTION_SOLD_S", "sold" },
    { "ERR_AUCTION_EXPIRED_S", "expired" },
}
function T.onChat(msg)
    if U.secret(msg) or type(msg) ~= "string" then
        return
    end
    for _, line in ipairs(CHAT_LINES) do
        local pattern = U.globalPattern(_G[line[1]])
        local text = pattern and msg:match(pattern)
        if text then
            tell("chat", line[2], text)
            return
        end
    end
end

local function shown(value)
    if not U.secret(value) then
        return value
    end
end
local NOTICE_KINDS = { AuctionOutbid = "outbid", AuctionWon = "won", AuctionSold = "sold", AuctionExpired = "expired" }
function T.onNotice(notification, text, auctionID)
    if U.secret(notification) then
        return
    end
    for name, kind in pairs(NOTICE_KINDS) do
        if notification == Enum.AuctionHouseNotification[name] then
            tell("event", kind, shown(text), nil, shown(auctionID))
        end
    end
end

function T.onCommodityNotice(name, count)
    if shown(name) and shown(count) then
        tell("event", "won", name, count)
    end
end

-- Between purchases, posts and sales nothing here changes from one frame to the next: the timers of
-- the own-auction and bid lists are looked at ten times a second, not 160.
T.IDLE_EVERY = 0.1
local steppedAt
function T.stepDue(now)
    if T.op or T.run or T.early or T.vendorJob or T.lastPost or T.posting or T.checkQueue and #T.checkQueue > 0 then
        return true
    end
    -- A clock that stands still or went back tells nothing: the step runs.
    return not steppedAt or now <= steppedAt or now - steppedAt >= T.IDLE_EVERY
end

-- A purchase without any answer for 30 seconds is kept as unknown; the player settles it in the
-- journal (the chat line "You won an auction" tells), else its won line or its mail settles it.
function T.step()
    steppedAt = GetTime and GetTime() or clock()
    T.recount()
    T.repairCrafts()
    T.watchWay()
    T.stepVendor()
    T.runStep()
    T.packPrices(clock())
    local op = T.op
    if op and op.state == "awaiting" and op.money and clock() - op.at > 30 then
        -- No money spent in 30 seconds: reported, and the deal is checked again. The server can
        -- still take it later (seen in game: the money left after the report), so the wallet is
        -- watched 3 more minutes and a late purchase is booked then (T.onMoney).
        T.late = { op = op, at = clock(), untilAt = clock() + T.LATE_WATCH, wallet = F.Engine.wallet() }
        T.noReply = { op = op, at = clock() }
        failed(op, "buy_no_answer")
    elseif op and op.state == "awaiting" and clock() - op.at > 30 then
        T.noReply = { op = op, at = clock() }
        keepUnknown(op)
    elseif op and op.state == "quote" and clock() - op.at > 15 then
        T.op = nil
        F.Engine.notify("price_changed")
        F.Engine.changed()
    elseif op and op.state == "quoted" and clock() - op.at > 60 then
        F.Engine.try("AH.cancelQuote", F.AH.cancelQuote)
        T.op = nil
        F.Engine.notify("quote_expired")
        F.Engine.changed()
    end
    local l = T.lastPost
    if l and clock() - l.at > (#l.ids == 0 and 10 or 30) then
        setPosting(nil)
        T.dismissPostWarning()
        F.Engine.notify(#l.ids == 0 and "post_unconfirmed" or "post_partial_unconfirmed")
        F.Engine.changed()
    end
    T.posting = T.postingNow()
    T.stepChecks()
    -- The own-auction list waits only for messages on the wire (a search, a sniper browse, a
    -- purchase, a post's answer), not for queued searches: a paused Check all would hold it, and
    -- a cancel would stay unconfirmed (T.onOwned) while its auction is offered again.
    if
        F.AH.isOpen()
        and clock() >= (T.ownedDue or 0)
        and not F.Deals.searching()
        and not (F.Sniper.inFlight and F.Sniper.inFlight())
        and not F.Scan.blocking()
        and not T.busy()
        and not T.postingNow()
        and not F.Deals.buyHolding()
        and F.AH.ready()
    then
        T.ownedDue = clock() + 60
        if pcall(F.AH.queryOwned) then
            T.ownedAsked = clock()
        end
    end
    F.Bids.step()
end

function T.settle(index, wasBought)
    local c = char()
    local u = c.unknown and c.unknown[index]
    if not u then
        return
    end
    table.remove(c.unknown, index)
    T.noReply = nil
    if wasBought then
        bookPurchase(c, u, u.name, "unknown_settled")
    end
    F.Engine.changed()
end

-- Selling on the auction house
-- Price suggestion for a bag item: one legal step below the cheapest listing of another seller,
-- never below the price that returns what the item cost.
T.prices = {} -- key -> { rows, at }

-- A check that got no answer is remembered too: the Sell page then says so instead of asking for
-- a check again.
T.noAnswer = {}
local function rememberPrice(k, rows)
    if rows then
        -- No reply, and the last full scan saw no other seller (Deals.timeoutSearch): asOf is the
        -- time of that scan, because the silence itself proves nothing.
        local silent = F.Deals.silentKey == k and #rows == 0 or nil
        local last = silent and F.Scan.last
        T.prices[k] = { rows = rows, at = clock(), silent = silent, asOf = last and last.at or nil }
        F.Deals.priceChanged(k)
        T.noAnswer[k] = nil
        F.Crafting.priceChanged(k)
        if F.Advisor then
            F.Advisor.noteRival(k, rows)
        end
        T.noticeUndercuts(k)
    elseif not F.Deals.clearing then -- Stop or a closed auction house cut the check short
        T.noAnswer[k] = clock()
    end
end

-- A check older than T.PACK_AFTER seconds is kept for the item's warnings and its own auctions'
-- standing, but no longer as tables: a commodity's answer holds every lot, thousands of tables, and
-- each item checked in a session kept them all. Its rows are packed into one string
-- (Util.packRows) and read back the first time anything asks for check.rows (PACKED); one read
-- back is packed again after T.PACK_AFTER more seconds.
T.PACK_AFTER = 600
T.PACK_EVERY = 5
T.PACK_MIN_ROWS = 4
T.PACK_PER_PASS = 16
T.PACK_INSPECT_PER_PASS = 128
local PACKED = {
    __index = function(t, k)
        if k ~= "rows" then
            return nil
        end
        local s = rawget(t, "packedRows")
        if not s then
            return nil
        end
        local rows = U.unpackRows(s)
        rawset(t, "packedRows", nil)
        rawset(t, "rows", rows)
        rawset(t, "openedAt", clock()) -- packed again only after T.PACK_AFTER unused
        return rows
    end,
}

function T.packPrices(now)
    if now < (T.packAt or 0) then
        return
    end
    T.packAt = now + T.PACK_EVERY
    -- A pass through fresh or already packed checks still costs time, even if it packs none.
    local packed, cursor = 0, T.packCursor
    if cursor ~= nil and rawget(T.prices, cursor) == nil then
        cursor = nil
    end
    for _ = 1, T.PACK_INSPECT_PER_PASS do
        local check
        cursor, check = next(T.prices, cursor)
        if cursor == nil then
            break
        end
        local rows = type(check) == "table" and rawget(check, "rows")
        local mt = type(check) == "table" and getmetatable(check)
        if
            type(rows) == "table"
            and (mt == nil or mt == PACKED)
            and #rows >= T.PACK_MIN_ROWS
            and U.finite(check.at)
            and now - check.at > T.PACK_AFTER
            and now - (rawget(check, "openedAt") or 0) > T.PACK_AFTER
        then
            local s = U.packRows(rows)
            if s then
                rawset(check, "rows", nil)
                rawset(check, "packedRows", s)
                setmetatable(check, PACKED)
                packed = packed + 1
                if packed >= T.PACK_PER_PASS then
                    break
                end
            end
        end
    end
    T.packCursor = cursor
end

-- Checks tell the lots of the auction house they were made at: another house (a neutral one, the
-- other faction's) has other sellers and prices. Called when the house changes.
function T.forgetHouse()
    T.packAt, T.packCursor = nil, nil
    for k in pairs(T.prices) do
        T.prices[k] = nil
    end
    for k in pairs(T.noAnswer) do
        T.noAnswer[k] = nil
    end
end

-- Only onOwned supplies a complete replacement list. Index its positions lazily.
-- A caller that supplies its own mutable list always gets a fresh walk.
local ownedIndexes = setmetatable({}, { __mode = "k" })
local function ownedIndex()
    local rows = T.owned
    local state = ownedIndexes[rows]
    if not state or state.count ~= #rows or state.scope ~= F.Engine.scope() then
        return
    end
    local index = state.index
    if F.Log.dev() then
        local at = clock()
        F.Log.cache("owned", index ~= nil, state.count, state.created and at - state.created)
        state.created = state.created or at
    end
    if not index then
        index = { nextSlot = {} }
        -- Prepending in reverse preserves seller order with one link per duplicate.
        for i = #rows, 1, -1 do
            local a = rows[i]
            if a.id then
                index[a.id] = true
            end
            if a.itemKey and a.itemKey.itemID then
                index[a.itemKey.itemID] = true
            end
            if a.key then
                if index[a.key] then
                    index.nextSlot[i] = index[a.key]
                end
                index[a.key] = i
            end
        end
        state.index = index
    end
    return index
end

function T.ownedIndexSize()
    local state = ownedIndexes[T.owned]
    return state and state.index and state.scope == F.Engine.scope() and state.count == #T.owned and state.count or 0
end

function T.eachOwned(key)
    local rows = T.owned or {}
    local index = key and ownedIndex()
    local position = index and index[key]
    local i = 0
    return function()
        if index then
            if position then
                local a = rows[position]
                position = index.nextSlot[position]
                return a
            end
            return
        end
        repeat
            i = i + 1
        until not rows[i] or not key or rows[i].key == key
        return rows[i]
    end
end

local function hasOwnedItem(id)
    local index = ownedIndex()
    if index then
        return index[id]
    end
    for _, o in ipairs(T.owned or {}) do
        if o.id == id or (o.itemKey and o.itemKey.itemID == id) then
            return true
        end
    end
end

-- A full scan read in the last 5 minutes stands for a price search of an item to post: its other
-- sellers' lots are what the search would return (one search per item, gear by name and then
-- version by version, took minutes in game). Not for an item the player has listed: the scan may
-- not tell those lots apart. Returns { rows, at, scan = true } or nil. A scan restored from the saved
-- data has no groups: a partial one an older version saved is never used here.
T.SCAN_ROWS = 10
function T.scanPrice(key)
    local last = F.Scan.last
    if not last or type(last.groups) ~= "table" or last.scope ~= F.Engine.scope() then
        return nil
    end
    if clock() - (last.at or 0) > 300 then
        last.groups = nil -- too old to stand for a search: the memory is given back
        return nil
    end
    local item = U.parseKey(key)
    if not item then
        return nil
    end
    -- A scan that names the owners leaves the player's own lots out: it prices their items too.
    if not last.ownersKnown and hasOwnedItem(item.id) then
        return nil
    end
    -- A check of the item since the scan (Deals) holds its lots now, less the units bought since.
    -- After a purchase without one, the scan still lists the lots just bought: a price below them
    -- would undercut lots that are gone.
    local checked = type(last.checkedGroups) == "table" and last.checkedGroups[key] or nil
    if
        not checked
        and (last.unread and last.unread[item.id] or type(last.purchased) == "table" and last.purchased[key])
    then
        return nil
    end
    -- An item the scan did not see needs no price either: nobody sells it (T.noSellers).
    local g = checked or last.groups[key]
    if type(g) ~= "table" or type(g.rows) ~= "table" or #g.rows == 0 then
        return nil
    end
    local rows = {}
    for _, r in ipairs(g.rows) do
        rows[#rows + 1] = { unit = r.unit, qty = r.qty }
    end
    table.sort(rows, function(a, b)
        return a.unit < b.unit
    end)
    while #rows > T.SCAN_ROWS do
        rows[#rows] = nil
    end
    return { rows = rows, at = last.at, scan = true }
end

-- The others' price that counts for an item (Market.priceLevel; commodities only: gear and single
-- items are bought one version at a time), and the units listed below it.
function T.priceLevel(key, rows)
    if not (rows and rows[1]) then
        return nil, 0
    end
    if key:sub(1, 2) ~= "c:" then
        return rows[1].unit, 0
    end
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    return M.priceLevel(h, rows, F.Deals.trust(key, clock()))
end

local function scanLots(h)
    local seq, rows, units = M.unpackLots(h.lots), {}, 0
    for i = 1, #seq, 3 do
        rows[#rows + 1] = { unit = seq[i], qty = seq[i + 1] }
        units = units + seq[i + 1]
    end
    return rows, units
end

-- The price level of the last full scan's lots, when they are of today; nil without them.
local function scanLevel(key, h)
    if not (h and h.lotsAt and math.floor(h.lotsAt / 86400) == math.floor(clock() / 86400)) then
        return nil
    end
    local rows = scanLots(h)
    table.sort(rows, function(a, b)
        return a.unit < b.unit
    end)
    return (T.priceLevel(key, rows))
end

-- The newest lots known of an item, when they were seen and how many units that scan had, for the Price
-- history window: a price check, the last full scan or an exported one. A scan saves 300 lots of an item, the
-- oldest: of a longer list the cheapest are shown as long as the scan is in memory.
function T.lotsSeen(key)
    local item = U.parseKey(key)
    if not item then
        return nil
    end
    local scope = F.Engine.scope()
    local lots, at, units = F.Raw.lots(scope, item.id, item.kind == "gear" and item.name or nil)
    local h = F.Data.market(F.db, scope).history[key]
    if h and h.lots and (h.lotsAt or 0) > (at or 0) then
        local held
        lots, held = scanLots(h)
        at, units = h.lotsAt, h.units
        if held < (units or 0) then
            lots = F.Scan.cheapestLots(key, at) or lots
        end
    end
    local check = T.prices[key]
    if check and check.at > (at or 0) then
        return check.rows, check.at
    end
    return lots, at, units
end

-- The cheapest price that counts of a check up to 5 minutes old (Check price, Check all), nil
-- without one.
function T.freshCheapest(key)
    local check = key and T.prices[key]
    if check and clock() - check.at <= 300 then
        return (T.priceLevel(key, check.rows))
    end
end

-- Units the others list below `price` by a check up to 5 minutes old that is newer than the last
-- scan's lots, for the Sure of the price that check suggests: judged against the older lots, a price
-- under everyone else read 0% while thousands of units sold since still stood in front of it.
-- nil without such a check. The rows of a check do not change, and a busy commodity has thousands: the
-- count is kept by price, because the pages ask for it on every sort.
local belowIn = setmetatable({}, { __mode = "k" })
function T.unitsBelow(key, price, h, now)
    local check = key and T.prices[key]
    if not check or check.scan or check.silent or now < check.at or now - check.at > 300 then
        return nil
    end
    if h and U.finite(h.lotsAt) and h.lotsAt >= check.at then
        return nil
    end
    local rows = check.rows
    local counts = belowIn[rows]
    if not counts then
        counts = {}
        belowIn[rows] = counts
    end
    local ahead = counts[price]
    if not ahead then
        local past = false
        ahead = 0
        for _, r in ipairs(rows) do
            if r.unit < price then
                ahead = ahead + (r.qty or 1)
            else
                past = true
            end
        end
        if not past and rows[1] then
            -- The search is read from the cheapest lot up and may stop below this price.
            ahead = math.max(ahead, M.listedBelow(h, price, now))
        end
        counts[price] = ahead
    end
    return ahead
end

function T.checkPrice(key, callback, fast, ahead)
    if not callback and not fast then
        return F.Deals.enqueue(key, rememberPrice, rememberPrice, fast)
    end
    return F.Deals.enqueue(key, function(k, rows, complete)
        -- The search is sorted by price: its first pages hold the cheapest lots, which is all a
        -- price needs, also when an item has more lots than the pages read.
        if not fast or complete or (rows and #rows > 0) then
            rememberPrice(k, rows)
        end
        if callback then
            callback(k, rows, complete)
        end
    end, callback or rememberPrice, fast, ahead)
end

-- The price that goes ahead of a seller asking `price`: under it, or the same price with the setting
-- matchPrice (players report that at an equal price the newest auction sells first).
function T.undercut(price)
    if F.db.settings.matchPrice then
        return U.stepDown(price)
    end
    local step = U.below(price)
    local off = M.priceLimit(F.db.settings, "undercutPercent", price)
    if off then
        return math.min(step, math.max(U.priceGrid, U.stepDown(price - off)))
    end
    return step
end

-- The price that answers a seller asking `cheapest`: the undercut, or, where that would break the
-- item's floor, the seller's own price when the player lets a post match it (setting matchLowest).
-- Second value: true when it matches.
function T.answerPrice(cheapest, floor)
    local price = T.undercut(cheapest)
    if floor and price < floor and cheapest >= floor and F.db.settings.matchLowest then
        return U.stepDown(cheapest), true
    end
    return price, false
end

-- The reason "undercut" of a price that only equals the cheapest seller's (matchPrice) is "same".
local function reasonOf(why, price, cheapest)
    if why == "undercut" and F.db.settings.matchPrice and price == U.stepDown(cheapest) then
        return "same"
    end
    return why
end

-- A cheapest seller above this is ignored when pricing (setting maxPricePercent of the usual price,
-- or a price typed in copper).
function T.postLimit(usual)
    return M.priceLimit(F.db.settings, "maxPricePercent", usual)
end

local function usualOf(key)
    return F.Deals.usualOf(key)
end

-- Lowest price a post of `item` may use: break-even of the stock and the global minimum percent
-- of the usual price. Second value: which of them it is ("cost", "percent" or "plan").
function T.floorFor(item)
    local s = F.db.settings
    local position = char().positions[item.key]
    -- The stock's real cost per unit (its price plus the deposits and cancel fees its posts lost,
    -- Data.addCost) and the least margin a sale must bring over it (Settings, 5% by default).
    local floor = position and position.qty > 0 and M.breakEven(M.sellCost(s, position.cost / position.qty), 1) or nil
    local source = floor and "cost"
    local least = M.priceLimit(s, "minPricePercent", usualOf(item.key))
    least = least and U.stepUp(least)
    if least and least > (floor or 0) then
        floor, source = least, "percent"
    end
    -- A site plan that resells the item: never below what its buy price needs to break even.
    local plan = F.Plans.sell(item.key)
    if plan and plan.floor and plan.floor > (floor or 0) then
        floor, source = plan.floor, "plan"
    end
    return floor, source
end

-- Price of an item nobody sells and Forever Flip has no market price for, with its source:
-- "last" = the player's last post of it, "aux" = auxForever's usual price, "history" = the item's
-- older market data (T.historyPrice), "similar" = its other versions' usual price, then two guesses:
-- "cost" = the stock's break-even plus 25%, "vendor" = 1.5 x the vendor price (the game's own
-- default). Guesses are only suggestions: the posting queues never use them.
T.GUESSES = { cost = true, vendor = true }

-- What the history knows of an item without a usual price of its last scan: the newest day's usual
-- price (h.days, own and shared scans), the sales between scans (h.flow), else the cheapest price
-- buyers paid lot by lot (h.sales). Nil when the history holds none of it.
local function historyPrice(h)
    if type(h) ~= "table" then
        return nil
    end
    if type(h.days) == "table" then
        for i = #h.days, 1, -1 do
            local d = h.days[i]
            local m = type(d) == "table" and (d.m or d.min)
            if U.finite(m) and m > 0 then
                return m
            end
        end
    end
    if type(h.flow) == "table" and U.finite(h.flow.market) and h.flow.market > 0 then
        return h.flow.market
    end
    local b = type(h.sales) == "table" and h.sales.b
    if type(b) == "table" then
        -- b[2k] = units, b[2k+1] = cheapest price of bucket k: the price of the median unit sold.
        local total, buckets = 0, {}
        for i = 2, #b - 1, 2 do
            if U.finite(b[i]) and b[i] > 0 and U.finite(b[i + 1]) and b[i + 1] > 0 then
                total = total + b[i]
                buckets[#buckets + 1] = { units = b[i], price = b[i + 1] }
            end
        end
        table.sort(buckets, function(x, y)
            return x.price < y.price
        end)
        local seen = 0
        for _, k in ipairs(buckets) do
            seen = seen + k.units
            if seen >= total / 2 then
                return k.price
            end
        end
    end
end
T.historyPrice = historyPrice

-- Another version of the same item (another ending of a gear item, or the item without one) with a
-- usual price: the median of those prices.
local function similarPrice(key, id)
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local keys = F.Data.keysOf(history).byId[id]
    if not keys or keys == key then
        return nil
    end
    local prices = {}
    for _, k in ipairs(type(keys) == "string" and { keys } or keys) do
        if k ~= key and not U.otherLanguage(k) then
            local h = history[k]
            local p = h and (M.usual(h) or historyPrice(h))
            if U.finite(p) and p > 0 then
                prices[#prices + 1] = p
            end
        end
    end
    if #prices == 0 then
        return nil
    end
    return U.stepDown(M.median(prices))
end

function T.fallbackPrice(item)
    local last = F.db.lastPosted and F.db.lastPosted[item.key]
    if U.finite(last) and last > 0 then
        return last, "last"
    end
    local aux = F.Engine.auxPrice and F.Engine.auxPrice(item.id)
    if aux then
        return aux, "aux"
    end
    -- The item's own older market data, then its other versions'.
    local known = F.Data.reading(historyPrice, F.Data.market(F.db, F.Engine.scope()).history[item.key])
    if known then
        return known, "history"
    end
    local similar = item.id and F.Data.reading(similarPrice, item.key, item.id)
    if similar then
        return similar, "similar"
    end
    local position = char().positions[item.key]
    if position and position.qty > 0 then
        return math.floor(M.breakEven(position.cost / position.qty, 1) * 1.25), "cost"
    end
    local vendor = F.AH.vendorPrice(item.id)
    if vendor then
        return math.floor(vendor * 1.5), "vendor"
    end
end

-- Nobody else sells the item for sure: the last check found no lot, or the server did not answer
-- the check of an item the last full scan did not see, or a recent full scan did not see it at all.
-- On WoW Forever an exact search for an item without any lot gets no answer.
function T.noSellers(key)
    local check = T.prices[key]
    if check and clock() - check.at <= 300 then
        return #check.rows == 0
    end
    local silent = T.noAnswer[key] and clock() - T.noAnswer[key] <= 300
    return F.Scan.notListed(key) or (silent and not (F.Scan.last and F.Scan.last.listed and F.Scan.last.listed[key]))
end

-- The Deals strategy the stock of an item was bought for: "median" (Market reset: it sells at the
-- median), "resale" (Resale: at the price its deal chose from the sales, T.postCap), or nil
-- (bought by hand, or none held).
function T.heldStrategy(key)
    local p = char().positions[key]
    if not p or (p.qty or 0) <= 0 then
        return nil
    end
    if p.strategy == "median" then
        return "median"
    elseif p.mode == "flip" then
        return "resale"
    end
end

-- The highest price stock is posted at, under the cheapest other lot: what buyers paid
-- (M.saleCap); for Resale stock, also the price its deal chose by Sure and Est./day (the
-- position's exit), so it is posted where it was expected to sell. Without sales seen there is no
-- cap: the usual, normal or last price stands.
function T.postCap(key, h, strategy)
    local paid = M.saleCap(h)
    if strategy ~= "resale" or not paid then
        return paid
    end
    local p = char().positions[key]
    local planned = p and U.finite(p.exit) and p.exit > 0 and p.exit or nil
    return planned and math.max(paid, planned) or paid
end

-- Price of the stock a strategy bought (T.heldStrategy): a market reset at the median, never
-- above the cheapest other lot (undercut). nil: the usual market price decides.
local function strategyPrice(item, h, cheapest)
    if T.heldStrategy(item.key) ~= "median" then
        return nil
    end
    local target = M.usualTarget(h, clock())
    if not U.finite(target) or target <= 0 then
        return nil
    end
    local price, why = U.stepDown(target), "median"
    if U.finite(cheapest) then
        local under = T.undercut(cheapest)
        if under and under < price then
            price, why = under, "undercut"
        end
    end
    return price, why
end
-- A few lots far below everything else (Market.cliff) among the checked ones of the item, when the
-- suggested price follows them: said as a warning, the price is not changed. Returns the sentence.
function T.decoy(item)
    local check = T.prices[item.key]
    local rows = check and check.rows
    if not rows or not rows[2] then
        return nil
    end
    local units, low, nextPrice = M.cliff(rows, (usualOf(item.key)))
    local followed = units and T.priceLevel(item.key, rows)
    if not units or not followed or followed >= nextPrice then
        return nil
    end
    local text = F.Locale.text("Possible decoy: %d listed from %s, far below the next seller at %s. Check the price.")
    return string.format(text, units, U.money(low), U.money(nextPrice))
end
T.warned = {} -- key -> the decoy sentence already shown by Post next

-- Suggested price: below the cheapest other seller (by the undercut setting); the normal price when
-- nobody else sells or the cheapest asks more than the maximum; else a fallback price.
-- Returns price, floor, cheapest, why ("undercut", "same", "match", "own", "normal", "sales", "last", "aux",
-- "cost", "vendor").
function T.suggest(item)
    local check = T.prices[item.key]
    local floor = T.floorFor(item)
    if not check or clock() - check.at > 300 then
        if not T.noSellers(item.key) then
            return nil, floor, nil
        end
        check = { rows = {}, at = clock() }
    end
    local usual, h = usualOf(item.key)
    local normal = usual
    local cap = T.postLimit(normal)
    local cheapest, passed = T.priceLevel(item.key, check.rows)
    -- With skipOwn off the player's own auctions count too: a new post joins the cheapest of them at
    -- its price. It is never undercut, that would only take money off the player's own lot.
    local own = F.db.settings.skipOwn == false and T.ownCheapest(item.key)
    -- One pricing path is shared by the Resale exit and the tooltip (Market.postPrice); the player's normal price
    -- stands over what sales reached, and stock bought by a Deals strategy sells as it planned.
    local strategy = T.heldStrategy(item.key)
    local price, why
    if strategy == "median" then
        price, why = strategyPrice(item, h, cheapest)
    end
    if not price then
        price, why = M.postPrice({
            kind = item.kind,
            usual = normal,
            cap = T.postCap(item.key, h, strategy),
            cheapest = cheapest,
            limit = cap,
            undercut = T.undercut,
        })
    end
    if why == "usual" then
        why = "normal"
    end
    -- Advisor: an item whose posts nearly always sold goes a little above the cheapest seller.
    if price and why == "undercut" and F.db.settings.adaptivePrice and F.Advisor then
        local up = F.Advisor.adaptivePrice(item, price, cheapest, normal)
        if up then
            price, why = up, "adaptive"
        end
    end
    if not price then
        local fallback, source = T.fallbackPrice(item)
        if fallback then
            price, why = U.stepDown(fallback), source
        end
    end
    if price and cap and price > cap then
        price, why = U.stepDown(cap), why == "undercut" and "normal" or why
    end
    if own and (not cheapest or own <= cheapest) and (not cap or own <= cap) then
        price, why = own, "own"
    elseif price and why == "undercut" and floor and price < floor then
        local answer, matched = T.answerPrice(cheapest, floor)
        if matched then
            price, why = answer, "match"
        end
    end
    if price and price < U.priceGrid then
        price = U.priceGrid
    end
    -- passed: units cheaper than `cheapest` that sell before they matter; the fifth and sixth
    -- results say so on the Sell page.
    return price, floor, cheapest, reasonOf(why, price, cheapest), passed, check.rows[1] and check.rows[1].unit
end

-- One price for an item, the same on every page (the tooltip, the Sell page, its Best column):
--   post      price each to post at: one step below the cheapest other seller (T.suggest) from a
--             check or full scan up to 5 minutes old; without one, an estimate from the usual
--             price (why = "estimate"); never below the floor (break-even and global settings)
--   net       what one unit brings after the cut and the deposits expected to be lost (F.Market.advice)
--   profit    net - what you paid each (stock only)
-- and the vendor price and disenchanting to compare with. Returns a table (see below) or nil when
-- the key is not an item.
function T.quote(key, id, slice)
    local item = U.parseKey(key)
    if not item then
        return nil
    end
    id = id or item.id
    item = { key = key, id = id, kind = item.kind }
    local check = T.prices[key]
    if not (check and clock() - check.at <= 300) then
        local scanned = T.scanPrice(key)
        if scanned then
            T.prices[key] = scanned
        end
    end
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    h = type(h) == "table" and h or nil
    local price, floor, cheapest, why = T.suggest(item)
    local live = price ~= nil
    if not price then
        local normal = M.usual(h)
        -- The cheapest lot of today's full scan is undercut as a check would (a seller far above
        -- the usual price is ignored): posting above it waits behind it.
        local today = h and type(h.days) == "table" and h.days[#h.days]
        local low = today
                and today.d == math.floor(clock() / 86400)
                and U.finite(today.min)
                and today.min > 0
                and today.min
            or nil
        if low then
            local level = scanLevel(key, h)
            low = level and math.max(low, level) or low
        end
        local strategy = T.heldStrategy(key)
        local estimate, how
        if strategy == "median" then
            estimate, how = strategyPrice(item, h, low)
        end
        if not estimate then
            estimate, how = M.postPrice({
                kind = item.kind,
                usual = normal,
                cap = T.postCap(key, h, strategy),
                cheapest = low,
                limit = T.postLimit(normal),
                undercut = T.undercut,
            })
        end
        if estimate then
            -- No check: what sells (the usual price, or what buyers paid when that is lower).
            price, why = estimate, how == "undercut" and "undercut" or how == "sales" and "sales" or "estimate"
            cheapest = cheapest or (how == "undercut" and low or nil)
            if why == "undercut" and cheapest and floor and price < floor then
                local answer, matched = T.answerPrice(cheapest, floor)
                if matched then
                    price, why = answer, "match"
                end
            end
            why = reasonOf(why, price, cheapest)
        else
            local fallback, source = T.fallbackPrice(item)
            if fallback then
                price, why = U.stepDown(fallback), source
            end
        end
    end
    local q = {
        key = key,
        why = why,
        live = live,
        cheapest = cheapest,
        floor = floor,
        guess = T.GUESSES[why] or false,
    }
    local plan = F.Plans.sell(key)
    if plan then
        q.planTitle, q.planTarget = plan.plan.title, plan.target
    end
    if price and floor and price < floor then
        q.market, q.belowFloor = price, true
        price = U.stepUp(floor)
    end
    local position = char().positions[key]
    if position and position.qty > 0 then
        q.cost = position.cost / position.qty
        q.breakEven = M.breakEven(q.cost, 1)
    end
    -- A guessed price is only a starting point for the Sell page: it brings no money in any sum.
    local advice = M.advice(id, key, h, not q.guess and price or nil, slice)
    q.post = price
    if advice then
        q.net, q.tries, q.lost, q.perDay = advice.auction, advice.tries, advice.lost, advice.perDay
        q.deposit = advice.deposit
        q.post = advice.post or q.post
        q.vendor, q.vendorHow, q.disenchant = advice.vendor, advice.vendorHow, advice.disenchant
        q.best, q.value = advice.best, advice.value
    end
    -- A floor protects the player's posting price; it is not evidence that buyers
    -- pay that much. Choose the exit using the market price before that uplift.
    if q.belowFloor and not q.guess then
        local market = M.advice(id, key, h, q.market, slice)
        if market then
            q.marketPost, q.marketNet = market.post, market.auction
            q.marketLost, q.marketTries, q.marketPerDay = market.lost, market.tries, market.perDay
            q.marketDeposit = market.deposit
            q.best, q.value = market.best, market.value
        end
    end
    if q.net and q.cost then
        q.profit = q.net - q.cost
    end
    q.post = q.post or price
    return q
end

-- Posting duration (1 = 2 h, 2 = 8 h, 3 = 24 h). Setting 0 = automatic. A longer post costs a
-- larger deposit, which comes back with the sale and is lost when the post expires or is cancelled;
-- a post that comes back is posted again at the same duration. So each duration costs, per sale,
-- the deposits expected to be lost before it sells:
--   lost(d) = deposit(d) x (1 - p) / p
--   p = a / (a + b) x (1 - exp(-(a + b) x hours(d)))   (the chance it sells before it is undercut
--                                                      or runs out)
-- where a = 1 / T, T the hours the lot is expected to take to sell, and b the undercuts an hour the
-- scans measured on the item (M.undercutRate): an undercut lot stops selling, so on a contested
-- item a long post mostly buys a longer wait behind a cheaper one, and a shorter, cheaper post wins.
-- The cheapest duration wins; when a longer one costs at most T.DURATION_SLACK of the sale more (or
-- the deposits are equal, as for items a merchant pays next to nothing for), the longer one wins: fewer
-- reposts, fewer chances to be undercut while relisting. T comes from, first found:
--   * your own posts of the item that came back resolved (outcomeFigures): units sold against units
--     that expired, over the hours they were posted for, once T.OUTCOMES_MIN units resolved;
--   * your own sales of the item, once 3 units were sold (days from purchase to sale, per unit);
--   * the market: the units ahead of yours in the queue (other sellers' lots at or below your
--     price, from a fresh check, else every unit the last scan listed) plus yours, over the units
--     measured bought per day near that price.
-- 24 hours when none is known: market sales not measured, measured from fewer than two pairs of
-- scans, or older than 3 hours. Deposits come from the game (commodities), from the last post of the
-- item at that duration, else from the vendor price (M.deposit). The Sell page's duration tooltip
-- shows the costs, T and the undercut rate.
-- Retail lists for 12, 24 and 48 hours instead of WoW Forever's 2, 8 and 24 (the same three
-- choices, other deposits). Read again on entering the world; the table is changed in
-- place, so whoever holds it sees the client's hours.
T.DURATION_HOURS = { 2, 8, 24 }
T.RETAIL_DURATION_HOURS = { 12, 24, 48 }
T.FOREVER_DURATION_HOURS = { 2, 8, 24 }
function T.readDurations()
    local hours = F.AH.isRetail() and T.RETAIL_DURATION_HOURS or T.FOREVER_DURATION_HOURS
    for d = 1, 3 do
        T.DURATION_HOURS[d] = hours[d]
    end
end
T.readDurations()
T.DURATION_SLACK = 0.02
T.OUTCOMES_MIN = 4 -- units of the item's own posts that sold or expired
T.OUTCOMES_DAYS = 30

-- The item's own posts, from the journal: units sold, units that expired, and the average hours
-- they were posted for (24 for posts made before the duration was recorded), over the last
-- T.OUTCOMES_DAYS days. Cancelled posts are left out: the player took them back (an undercut,
-- counted by b), they neither sold nor ran out.
local function outcomeEntries(key, slice)
    if not slice or not key then
        return char().journal
    end
    if not slice.outcomes then
        local entries = {}
        for _, e in ipairs(char().journal) do
            if e.key and (e.kind == "sell" or e.kind == "expired" or e.kind == "post") then
                local list = entries[e.key] or {}
                entries[e.key] = list
                list[#list + 1] = e
            end
        end
        slice.outcomes = entries
    end
    return slice.outcomes[key]
end

local noEntries = {}

-- Units sold and expired, the mean hours of a post and its mean units, from the player's own posts of
-- the last T.OUTCOMES_DAYS days. Four values, not a table: the scan asks for every item it evaluates.
local function outcomeFigures(key, slice)
    local since = clock() - T.OUTCOMES_DAYS * 86400
    local sold, expired, posted, hours, units = 0, 0, 0, 0, 0
    for _, e in ipairs(outcomeEntries(key, slice) or noEntries) do
        if e.key == key and (e.at or 0) >= since then
            local n = tonumber(e.qty) or 0
            if e.kind == "sell" then
                sold = sold + n
            elseif e.kind == "expired" then
                expired = expired + (tonumber(e.lossQty) or n)
            elseif e.kind == "post" then
                posted, units = posted + 1, units + n
                hours = hours + (tonumber(e.hours) or 24)
            end
        end
    end
    return sold, expired, posted > 0 and hours / posted or 24, posted > 0 and units / posted or nil
end

-- Posts of an item that came back since it last sold, and what they lost in deposits and fees. An
-- expired mail for units a cancel already booked (lossQty 0) is the same post twice.
T.FAILS_WARN = 3
function T.failsInARow(key)
    local journal = char().journal
    local since = clock() - T.OUTCOMES_DAYS * 86400
    local n, lost = 0, 0
    for i = #journal, 1, -1 do
        local e = journal[i]
        if (e.at or 0) < since then
            break
        elseif e.key == key then
            if e.kind == "sell" then
                break
            elseif e.kind == "cancel" or e.kind == "expired" and e.lossQty ~= 0 then
                n, lost = n + 1, lost + (tonumber(e.amount) or 0)
            end
        end
    end
    return n, lost
end

function T.expectedHours(key, qty, price, slice)
    qty = qty or 1
    local sold, expired, postHours, lot = outcomeFigures(key, slice)
    if sold + expired >= T.OUTCOMES_MIN and expired > 0 then
        -- The share of units that sold within their post (half a unit of prior each way) gives the
        -- per-hour chance of a sale: 1 - share = exp(-hours / T).
        local share = (sold + 0.5) / (sold + expired + 1)
        local perLot = postHours / -math.log(1 - share)
        return perLot * math.max(1, qty / (lot or qty)), "own posts"
    end
    local own = char().stats[key]
    if own and (own.sold or 0) >= 3 and U.finite(own.days) and own.days > 0 then
        return own.days / own.sold * 24 * qty, "own sales"
    end
    local usual, h = usualOf(key)
    local at = price or usual
    if not at or not h then
        return nil
    end
    local s = M.saleability(h, at, clock())
    if not s.known or s.stale or (s.pairs or 0) < 2 or not s.perDay or s.perDay <= 0 then
        return nil
    end
    local ahead = 0
    local check = T.prices[key]
    if check and clock() - check.at <= 300 then
        for _, r in ipairs(check.rows) do
            if r.unit <= at then
                ahead = ahead + (r.qty or 1)
            end
        end
    else
        ahead = U.finite(h.units) and h.units or 0
    end
    return (ahead + qty) / s.perDay * 24, "market"
end

-- Undercuts an hour on the item's house (M.undercutRate), 0 when not measured.
function T.undercutsPerHour(key)
    local _, h = usualOf(key)
    local cut = h and M.undercutRate(h)
    return cut and U.finite(cut.perHour) and math.max(0, cut.perHour) or 0
end

-- The deposit of posting `qty` units of `key` for duration `d` (1 to 3).
-- One auction for a commodity stack, one per item otherwise (M.postDeposit).
function T.depositFor(key, qty, d)
    local item = U.parseKey(key)
    if not item then
        return nil
    end
    return M.postDeposit(item.id, item.kind, qty, d)
end

-- Expected deposits lost per sale for each duration: { [d] = copper }, the choice, T in hours,
-- where T came from ("own posts", "own sales", "market") and the undercuts an hour.
-- The deposit-at-risk of each duration, written into `costs`; the choice, the hours, their source
-- and the undercuts an hour.
local function fillCosts(costs, key, qty, price, slice)
    local hours, source = T.expectedHours(key, qty, price, slice)
    if not hours then
        return nil, 3
    end
    local a = 1 / math.max(hours, 0.01)
    local b = T.undercutsPerHour(key)
    local best = nil
    for d = 1, 3 do
        local deposit = T.depositFor(key, qty or 1, d) or 0
        local p = M.postChance(a, b, T.DURATION_HOURS[d])
        costs[d] = p <= 0.001 and math.huge or deposit * (1 - p) / p
        if not best or costs[d] < costs[best] then
            best = d
        end
    end
    local slack = math.max(1, T.DURATION_SLACK * (price or 0) * (qty or 1))
    local choice = best
    for d = 3, best + 1, -1 do
        if costs[d] <= costs[best] + slack then
            choice = d
            break
        end
    end
    return best, choice, hours, source, b
end

function T.durationCosts(key, qty, price, slice)
    local costs = {}
    local best, choice, hours, source, b = fillCosts(costs, key, qty, price, slice)
    if not best then
        return nil, 3
    end
    return costs, choice, hours, source, b
end

local costScratch = {}

function T.durationFor(key, qty, price, slice)
    local d = F.db and F.db.settings.duration
    if d == 1 or d == 2 or d == 3 then
        return d
    end
    if not key then
        return 3
    end
    local best, choice = fillCosts(costScratch, key, qty, price, slice)
    return best and choice or 3
end

-- The server drops a post whose deposit the player cannot pay and says nothing. The line that says so
-- instead, or nil when the purse covers it or the game does not name the deposit.
local function depositShort(item, qty, duration)
    local gold, deposit = F.Engine.wallet(), F.AH.bagDeposit(item, duration, qty)
    if not deposit or deposit <= gold then
        return nil
    end
    local most, over = 0, qty
    while over - most > 1 do
        local n = math.floor((most + over) / 2)
        if (F.AH.bagDeposit(item, duration, n) or 0) <= gold then
            most = n
        else
            over = n
        end
    end
    local L = F.Locale.text
    if most == 0 then
        return string.format(L("The deposit is %s and you have %s."), U.exactMoney(deposit), U.exactMoney(gold))
    end
    return string.format(
        L("The deposit is %s and you have %s. You can post %d at most."),
        U.exactMoney(deposit),
        U.exactMoney(gold),
        most
    )
end

-- A third value, true, comes with a post the deposit stopped.
function T.post(item, qty, price, duration, bid)
    if T.postingNow() or not F.AH.isOpen() then
        return false, "busy"
    end
    -- In combat (and the game's other addon restrictions) the server refuses the post and no
    -- answer comes: said at once instead of waiting for it.
    local restriction, checked = F.AH.restricted()
    if restriction then
        return false, "restricted"
    end
    -- Like a purchase, a post waits for a search in flight and for the server (T.wayFree).
    if not T.wayFree() then
        return false, "post_busy"
    end
    if
        not item
        or item.locked
        or item.bound
        or not U.finite(qty)
        or qty < 1
        or qty % 1 ~= 0
        or not U.finite(price)
        or price < 1
        or price % 1 ~= 0
        or not U.finite(duration)
        or duration % 1 ~= 0
        or not T.DURATION_HOURS[duration]
    then
        T.dismissPostWarning()
        return false, "values"
    end
    -- The Selling row and its ItemLocation may be stale by the time the protected API is
    -- reached.  Re-read the exact bag slot after validating the user values and before checking
    -- the available quantity.  This also refreshes item.loc for the call below.
    local ready, reason = F.AH.postItemReady(item)
    if not ready then
        T.dismissPostWarning()
        return false, reason or "bag_changed"
    end
    if qty > F.AH.postCount(item) then
        T.dismissPostWarning()
        return false, "values"
    end
    -- On the game's price grid (U.stepDown): a price off it is dropped by the server without an answer.
    price = U.stepDown(price)
    if price < U.priceGrid then
        T.dismissPostWarning()
        return false, "values"
    end
    -- A starting bid belongs to an item auction only, and the game refuses one above the buyout.
    if bid ~= nil then
        bid = U.finite(bid) and U.stepDown(bid) or nil
        if item.kind == "commodity" or not bid or bid < U.priceGrid or bid > price then
            T.dismissPostWarning()
            return false, "values"
        end
    end
    local short = depositShort(item, qty, duration)
    if short then
        T.dismissPostWarning()
        return false, short, true
    end
    local confirm = T.pendingPost
        and T.pendingPost.key == item.key
        and T.pendingPost.bag == item.bag
        and T.pendingPost.slot == item.slot
        and T.pendingPost.link == item.link
        and T.pendingPost.kind == item.kind
        and T.pendingPost.price == price
        and T.pendingPost.qty == qty
        and T.pendingPost.duration == duration
        and T.pendingPost.bid == bid
    local request = {
        key = item.key,
        bag = item.bag,
        slot = item.slot,
        link = item.link,
        kind = item.kind,
        price = price,
        qty = qty,
        duration = duration,
        bid = bid,
    }
    F.AH.learnDeposit(item, duration)
    -- Booked when the game reports the created auction (AUCTION_HOUSE_AUCTION_CREATED).
    local listing = {
        key = item.key,
        name = displayName(item.key, item.link),
        qty = qty,
        price = price,
        at = clock(),
        ids = {},
        open = qty,
        auctions = item.kind == "commodity" and 1 or qty,
        deposit = T.depositFor(item.key, qty, duration),
        hours = T.DURATION_HOURS[duration], -- what the post went for (outcomeFigures)
        scope = F.Engine.scope(), -- the house whose own-auction list holds its auctions (T.onOwned)
    }
    -- The prediction at posting time, kept on the journal entry so Analytics can set it
    -- against what sold (Sure of the price in 2 days, Est./day at the price). `sureOne` marks that
    -- Sure as one of the price alone: older entries predicted the whole quantity.
    local okSure, sure = pcall(F.Deals.sureAt, item.key, price, listing.at)
    if not okSure then
        F.Engine.report("post Sure: " .. tostring(sure))
    elseif U.finite(sure) then
        listing.sure, listing.sureOne = math.floor(sure * 1000 + 0.5) / 1000, true
    end
    local okSale, sale =
        pcall(F.Market.saleability, F.Data.market(F.db, listing.scope).history[item.key], price, listing.at)
    if not okSale then
        F.Engine.report("post Est./day: " .. tostring(sale))
    elseif type(sale) == "table" and sale.known and U.finite(sale.perDay) then
        listing.perDay = math.floor(sale.perDay * 100 + 0.5) / 100
    end
    postLockdown, postChecked = F.Compat.combatLockdown(), checked
    T.pendingPost, T.lastItem = nil, request
    setPosting(listing)
    local ok, needs, failure = pcall(F.AH.post, item, qty, price, duration, confirm, bid)
    if #listing.ids == 0 then
        if not ok or failure == "post_unavailable" then
            setPosting(nil)
            T.dismissPostWarning(request)
            return false, ok and failure or "error"
        end
        if T.lastPost ~= listing then
            if T.pendingPost == request then
                return true, "confirm"
            end
            return false, F.Engine.message or "post_rejected"
        end
        if needs and not confirm then
            setPosting(nil)
            T.pendingPost = request
            return true, "confirm"
        end
    end
    T.late = nil
    T.ownedDue = clock() + 3
    F.Engine.changed()
    -- "Auction created" only when the game reports it (T.onAuctionCreated).
    return true, "post_sent"
end

-- AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED right after a purchase, a post or a cancel: the server
-- threw it away.
local undoCancel
function T.onDropped()
    local op = T.op
    if op and op.state == "awaiting" and clock() - op.at <= 3 then
        -- The dropped event carries no request id. Preserve an audit record so a
        -- late success cannot be attributed to a different purchase, while the
        -- visible operation is released for a retry.
        T.ambiguous = { kind = "buy", op = op, at = clock() }
        -- Keep the operation alive. A payload-less drop may belong to a foreign
        -- request, and the next success event must still settle our purchase.
        F.Engine.notify("buy_ambiguous")
        F.Engine.changed()
        return
    end
    local l, x = T.lastPost, T.lastCancel
    local post = l and #l.ids == 0 and clock() - l.at <= 3
    -- A cancel, unless the own-auction list was asked for after it (that may be what was dropped).
    local cancel = x and clock() - x.at <= 3 and not (T.ownedAsked and T.ownedAsked > x.at)
    if cancel and not (post and l.at > x.at) then
        T.lastCancel = nil
        local c = char()
        local rec = type(c.cancels) == "table" and c.cancels[x.id]
        if rec and not rec.booked then
            undoCancel(c, x.id)
            F.Engine.notify("throttled")
            F.Engine.changed()
            return
        end
    end
    if post then
        setPosting(nil)
        T.dismissPostWarning()
        F.Engine.notify("post_dropped")
        F.Engine.changed()
    end
end

-- A warning belongs to one posting request. Keep lastPost intact in case a creation
-- event arrives after the player left the form or closed the auction house.
function T.dismissPostWarning(request)
    if not request or T.lastItem == request then
        T.pendingPost, T.lastItem = nil, nil
    end
end

function T.onPostError()
    local l = T.lastPost
    if not T.pendingPost and (not l or #l.ids > 0 or clock() - l.at > 10) then
        return
    end
    setPosting(nil)
    T.dismissPostWarning()
    F.Engine.notify("post_rejected")
end

-- The game asks to confirm a post (price far from the market, etc.): the next Post click confirms.
function T.onPostWarning()
    local l = T.lastPost
    if l and clock() - l.at < 10 and #l.ids == 0 then
        setPosting(nil)
        T.pendingPost = T.lastItem
        if T.pendingPost then
            F.Engine.notify("confirm")
        else
            F.Engine.changed()
        end
    end
end

-- Sync reads this private per-house copy only for accounts that enabled listing alerts.
-- An owned-auctions response replaces a whole house. A post or cancel updates one ID.
local function listingSnapshot(c, scope, replace)
    if not scope then
        return
    end
    c.ownedSnapshots = c.ownedSnapshots or {}
    local prior = c.ownedSnapshots[scope]
    local snap = (not replace and prior) or { rows = {}, complete = replace }
    snap.at = clock()
    if not replace and (not snap.pruned or snap.at - snap.pruned >= 3600) then
        snap.pruned = snap.at
        for id, row in pairs(snap.rows) do
            if row.expires <= snap.at then
                snap.rows[id] = nil
            end
        end
        for id, at in pairs(snap.removed or {}) do
            if at <= snap.at - 172800 then
                snap.removed[id] = nil
            end
        end
    end
    snap.revision = (prior and prior.revision or 0) + 1
    c.ownedSnapshots[scope] = snap
    return snap
end

-- T.owned, then what this character's last visit to each other house saw there and has not ended since,
-- the first to end on top: { key, qty, price, timeLeft, away = the house's side, seen }. Only shown:
-- from here nothing can be checked, cancelled or known to have sold.
function T.ownedEverywhere()
    local here, now, away = F.Engine.scope(), clock(), {}
    for scope, snap in pairs(char().ownedSnapshots or {}) do
        for _, row in pairs(scope ~= here and snap.rows or {}) do
            if row.expires > now then
                away[#away + 1] = {
                    key = row.key,
                    qty = row.qty,
                    price = row.price,
                    timeLeft = row.expires - now,
                    away = scope:match("%-(%a+)$"),
                    seen = snap.at,
                }
            end
        end
    end
    if #away == 0 then
        return T.owned or {}
    end
    table.sort(away, function(a, b)
        if a.timeLeft ~= b.timeLeft then
            return a.timeLeft < b.timeLeft
        end
        return a.key < b.key
    end)
    local out = {}
    for _, list in ipairs({ T.owned or {}, away }) do
        for _, a in ipairs(list) do
            out[#out + 1] = a
        end
    end
    return out
end

-- Units on sale of every character of the realm in every house, by item, as last seen there.
function T.listedUnits()
    local now, out = clock(), {}
    for _, who in ipairs(F.Analytics.characters(true)) do
        for _, snap in pairs(who.data.ownedSnapshots or {}) do
            for _, row in pairs(snap.rows) do
                local item = row.expires > now and U.parseKey(row.key)
                if item then
                    out[item.id] = (out[item.id] or 0) + row.qty
                end
            end
        end
    end
    return out
end

-- Missing rows in a partial response are unknown. Only an explicit confirmation
-- can retire their IDs on the site before the next complete refresh.
local function closeListing(snap, id)
    local key = tostring(id)
    snap.rows[key] = nil
    snap.removed = snap.removed or {}
    snap.removed[key] = snap.at
end

local function trackListing(snap, id, key, price, qty, expires)
    local index = tostring(id)
    if snap.removed then
        snap.removed[index] = nil
    end
    snap.rows[index] = { key = key, price = price, qty = qty, expires = expires }
end

function T.onAuctionCreated(auctionID)
    local l = T.lastPost
    if not l or clock() - l.at > 30 or not U.finite(auctionID) or auctionID < 1 or auctionID % 1 ~= 0 then
        return
    end
    for _, id in ipairs(l.ids) do
        if id == auctionID then
            return
        end
    end
    if #l.ids == 0 then
        if type(F.db.lastPosted) ~= "table" then
            F.db.lastPosted = {}
        end
        F.db.lastPosted[l.key] = l.price
        local c = char()
        c.listings[#c.listings + 1] = l
        F.Data.log(c, {
            at = l.at,
            kind = "post",
            key = l.key,
            scope = l.scope,
            name = l.name,
            qty = l.qty,
            amount = l.price * l.qty,
            deposit = l.deposit,
            hours = l.hours,
            sure = l.sure,
            sureOne = l.sureOne,
            perDay = l.perDay,
        })
        F.Engine.notify("posted")
        -- Posted again: the advice to sell it to a merchant (T.fight "vendor") was not taken.
        if type(F.db.toVendor) == "table" then
            F.db.toVendor[l.key] = nil
        end
    end
    l.ids[#l.ids + 1] = auctionID
    if auctionID and l.scope and l.hours then
        local snap = listingSnapshot(char(), l.scope, false)
        trackListing(snap, auctionID, l.key, l.price, l.auctions == 1 and l.qty or 1, l.at + l.hours * 3600)
    end
    if #l.ids >= l.auctions then
        if T.lastItem then
            T.lastItem.completed = true
        end
        setPosting(nil)
    end
    F.Engine.changed()
end

-- Cancels
-- A post Forever Flip did not make is taken as an 8-hour one when its cancel books the deposit.
local CANCEL_DURATION = 2

-- The player's listings (T.post) that hold auction `auctionID`.
local function listingsOf(c, auctionID)
    local out = {}
    for _, l in ipairs(type(c.listings) == "table" and c.listings or {}) do
        for _, id in ipairs(l.ids or {}) do
            if id == auctionID then
                out[#out + 1] = l
                break
            end
        end
    end
    return out
end

-- The deposit a cancel of `qty` units of auction `a` gives up: the share of what its post paid,
-- from the listing that made it (T.post), and true when it is estimated instead (no listing of the
-- player's holds the auction). T.cancelAuction books it, T.fightPlan weighs it.
local function cancelDeposit(c, a, qty)
    for _, l in ipairs(listingsOf(c, a.auctionID)) do
        if l.deposit and (l.qty or 0) > 0 then
            return math.floor(l.deposit * qty / l.qty + 0.5), false
        end
    end
    return T.depositFor(a.key, qty, CANCEL_DURATION) or 0, true
end

-- What a cancel of the auction gives up: the deposit, true when that is an estimate, and the fee (nil
-- when the game gives none).
function T.cancelLoss(a)
    local deposit, estimated = cancelDeposit(char(), a, a.qty or 1)
    return deposit, estimated, T.cancelFee(a.auctionID)
end

-- The deposits the open auctions of this house hold, of the posts whose deposit is known.
function T.depositsHeld()
    local sum, c = 0, char()
    for _, a in ipairs(T.owned or {}) do
        if not a.sold and a.key then
            local deposit, estimated = cancelDeposit(c, a, a.qty or 1)
            sum = sum + (estimated and 0 or deposit)
        end
    end
    return sum
end

-- Cancelling loses the deposit (and maybe more: GetCancelCost); the item comes back by mail. The loss
-- is booked once the cancel is seen done: the next own-auction list asked for after it no longer
-- shows the auction (T.onOwned), or its "Auction cancelled" mail comes (T.onFailedPost). A cancel the
-- server throws away or refuses (the auction sold meanwhile) costs nothing, and the auction can be
-- cancelled again. c.cancels[auctionID] = { at, scope, key, name, qty, lost (deposit and fee),
-- estimated, listed (units taken off its listing, l.open -> l.cancelled), back (units no listing
-- waits for, matched to their mail by name), booked (time) }.
T.cancelled = {} -- auctionID -> time: cancels sent this session and not seen refused

local function cancelsOf(c)
    c.cancels = type(c.cancels) == "table" and c.cancels or {}
    return c.cancels
end

-- A cancel of the auction was sent and not seen refused: it is neither offered nor sent again.
local function cancelSent(id)
    local list = char().cancels
    return T.cancelled[id] ~= nil or (type(list) == "table" and list[id] ~= nil)
end

-- The lowest price of the player's own auctions of an item, nil without one.
function T.ownCheapest(key)
    local low
    for a in T.eachOwned(key) do
        local price = a.key == key and not a.sold and not cancelSent(a.auctionID) and a.price
        if U.finite(price) and price > 0 and (not low or price < low) then
            low = price
        end
    end
    return low
end

-- The cancel did not go through: its units are on sale again, and nothing is booked.
function undoCancel(c, id, matched)
    local rec = cancelsOf(c)[id]
    for _, l in ipairs(rec and (matched or listingsOf(c, id)) or {}) do
        if (rec.listed or 0) > 0 then
            local n = math.min(rec.listed, l.cancelled or 0)
            l.open, l.cancelled, rec.listed = (l.open or 0) + n, (l.cancelled or 0) - n, rec.listed - n
        end
    end
    c.cancels[id], T.cancelled[id] = nil, nil
    for key, e in pairs(type(c.reposts) == "table" and c.reposts or {}) do
        e.ids[id] = nil
        if not next(e.ids) then
            c.reposts[key] = nil
        end
    end
end

-- Chat notices about the player's own auctions (Settings: tellAuctions), also with the Trade lines
-- of the general chat off.
local function tell(text)
    if F.db.settings.tellAuctions ~= false then
        F.Log.add("trade", text, { chat = true })
    end
end

-- Units of the item in the bags. Gear by its ending: another one is not the cancelled auction.
local function inBags(key, item, bags)
    if item.kind ~= "gear" then
        return F.Compat.itemCount(item.id)
    end
    local n = 0
    for _, b in ipairs(bags or F.AH.merchantItems()) do
        if b.key == key then
            n = n + (b.count or 1)
        end
    end
    return n
end

-- A cancelled auction's items come back by mail: c.reposts[key] = { at, name, base = units in the
-- bags, ids = { [auctionID] = true } } until the bags hold more than that.
local function awaitReturn(c, key, name, auctionID)
    local item = U.parseKey(key)
    if not item then
        return
    end
    c.reposts = type(c.reposts) == "table" and c.reposts or {}
    local e = c.reposts[key] or { ids = {}, base = inBags(key, item) }
    e.at, e.name, e.ids[auctionID] = clock(), name, true
    c.reposts[key] = e
end

-- BAG_UPDATE_DELAYED.
function T.onBags()
    if not F.db then
        return
    end
    local c = char()
    local bags
    for key, e in pairs(type(c.reposts) == "table" and c.reposts or {}) do
        local item = U.parseKey(key)
        if item and item.kind == "gear" then
            bags = bags or F.AH.merchantItems()
        end
        local n = item and inBags(key, item, bags) or 0
        if not item or clock() - (e.at or 0) > T.MAIL_DAYS * 86400 then
            c.reposts[key] = nil
        elseif n > e.base then
            c.reposts[key] = nil
            tell(string.format(F.Locale.text("%s is back in your bags: post it again from Selling."), e.name or key))
        else
            e.base = n -- units used or posted meanwhile
        end
    end
end

-- The cancel went through: its deposit and fee join the stock's real cost, once. The record stays
-- while its mail is still to come.
local function bookCancel(c, id)
    local rec = cancelsOf(c)[id]
    if rec and not rec.booked then
        rec.booked = clock()
        if rec.scope then
            closeListing(listingSnapshot(c, rec.scope, false), id)
        end
        if rec.key then
            F.Data.addCost(c, rec.key, rec.lost or 0, rec.at, rec.qty)
            -- Logged, so a recount of the journal (F.Data.recount) keeps it.
            F.Data.log(c, {
                at = rec.at,
                kind = "cancel",
                key = rec.key,
                scope = rec.scope,
                name = rec.name,
                qty = rec.qty,
                amount = rec.lost or 0,
                estimated = rec.estimated,
            })
        end
    end
    if rec and rec.booked and (rec.listed or 0) + (rec.back or 0) <= 0 then
        c.cancels[id] = nil
    end
end

-- Own auctions refreshed: auctions marked sold are booked once, with their real quantity and price.
T.owned = {}
function T.onOwned()
    local ok, owned, complete = pcall(F.AH.owned)
    if not ok then
        return
    end
    local incomplete = complete == false
    for _, a in ipairs(owned) do
        a.key = F.AH.keyFor(a.id, a.link, nil, a.title)
        if
            not a.key
            or (not a.sold and a.hasBuyout and (not a.timeLeft or a.timeLeft <= 0 or not a.price or a.price <= 0))
        then
            incomplete = true
        end
    end
    if T.owned then
        ownedIndexes[T.owned] = nil
    end
    T.owned = owned
    ownedIndexes[owned] = { scope = F.Engine.scope(), count = #owned }
    -- Read again a few times while the items load (each try asks for their data).
    T.unnamedTries = incomplete and (T.unnamedTries or 0) + 1 or 0
    if incomplete and T.unnamedTries <= 5 then
        T.ownedDue = math.min(T.ownedDue or math.huge, clock() + 3)
    end
    local c = char()
    c.booked = c.booked or {}
    local changed = false
    -- A post confirmed late, after the next one was sent, gave its auction ID to that post's listing
    -- (T.onAuctionCreated): the list tells each auction's item. An ID of another item leaves the
    -- listing, and a listing of this house short of IDs takes an auction of its item no listing names.
    local byId, named, sold, scope = {}, {}, {}, F.Engine.scope()
    local snapshot = listingSnapshot(c, scope, not incomplete)
    if snapshot then
        snapshot.complete = not incomplete
    end
    for _, a in ipairs(owned) do
        byId[a.auctionID] = a
        if snapshot then
            if a.sold and incomplete then
                closeListing(snapshot, a.auctionID)
            elseif
                not a.sold
                and a.key
                and a.price
                and a.price > 0
                and a.timeLeft
                and a.timeLeft > 0
                and a.hasBuyout
            then
                local expires = snapshot.at + math.min(172800, math.floor(a.timeLeft))
                trackListing(snapshot, a.auctionID, a.key, a.price, a.qty, expires)
            end
        end
    end
    local shortBy, now, cancelled = nil, clock(), {}
    for _, l in ipairs(c.listings) do
        local here = l.scope == nil or l.scope == scope
        local item = here and U.parseKey(l.key)
        for i = #(l.ids or {}), 1, -1 do
            local id = l.ids[i]
            local a = byId[id]
            if a and item and a.id ~= item.id then
                table.remove(l.ids, i)
            elseif here then
                named[id] = true
                if a and type(c.cancels) == "table" and c.cancels[id] then
                    local matches = cancelled[id] or {}
                    if matches[#matches] ~= l then
                        matches[#matches + 1] = l
                    end
                    cancelled[id] = matches
                end
                -- A duplicate ID can only sell once. Prefer the first open listing
                -- of this house, even if a stale listing still carries the ID.
                if a and a.sold and not sold[id] and (l.open or 0) > 0 then
                    sold[id] = l
                end
            end
        end
        -- Its own late IDs come within 30 seconds of the post (T.onAuctionCreated).
        if
            l.scope == scope
            and l.key
            and l.ids
            and #l.ids < (l.auctions or 1)
            and now - (l.at or 0) > 30
            and (l.open or 0) > 0
        then
            shortBy = shortBy or {}
            local list = shortBy[l.key]
            if not list then
                list = { head = 1 }
                shortBy[l.key] = list
            end
            list[#list + 1] = l
        end
    end
    for _, a in ipairs(shortBy and owned or {}) do
        local list = a.key and not named[a.auctionID] and shortBy[a.key]
        local l = list and list[list.head]
        if l then
            l.ids[#l.ids + 1], named[a.auctionID] = a.auctionID, true
            if a.sold then
                sold[a.auctionID] = l
            end
            if #l.ids >= (l.auctions or 1) then
                list.head = list.head + 1
            end
        end
    end
    -- Cancels sent before this list was asked for: an auction still listed, or sold meanwhile, was
    -- not cancelled (the server threw the cancel away or refused it); the others were. Settled
    -- before the sales, so a sale the cancel came too late for is booked here.
    for id, rec in pairs(type(c.cancels) == "table" and c.cancels or {}) do
        if not rec.booked and T.ownedAsked and rec.at < T.ownedAsked and rec.scope == scope then
            if byId[id] then
                local matches = cancelled[id] or {}
                undoCancel(c, id, matches)
                -- A late cancel can lose the race with a sale. Its units are
                -- available again only after undoCancel.
                if byId[id].sold then
                    for _, listing in ipairs(matches) do
                        if (listing.open or 0) > 0 then
                            sold[id] = listing
                            break
                        end
                    end
                end
            elseif complete ~= false then
                bookCancel(c, id)
            end
        end
    end
    for _, a in ipairs(owned) do
        local l = sold[a.auctionID]
        if l and a.sold and not c.booked[a.auctionID] and l.open > 0 then
            c.booked[a.auctionID] = clock()
            local qty = math.min(a.qty, l.open)
            l.open = l.open - qty
            -- The invoice of this sale comes later by mail: it must not book it again.
            l.awaiting = (l.awaiting or 0) + qty
            local unit = a.price or l.price
            local gross = a.total and a.total * qty / math.max(a.qty, 1) or unit * qty
            local net = M.net(gross, 1)
            local cost = F.Data.sale(c, l.key, l.name, qty, net, clock())
            F.Data.log(c, {
                at = clock(),
                kind = "sell",
                key = l.key,
                scope = l.scope or scope,
                postedAt = l.at,
                name = l.name,
                qty = qty,
                amount = net,
                profit = net - cost,
            })
            changed = true
        end
    end
    -- Forget finished listings and old booking marks. An auction lasts a day at most: after 3 days
    -- its units are no longer on sale. Its mail stays up to 30 days, so a listing whose sale's
    -- invoice or cancel's mail is still to come is kept until then: the mail is matched, not booked
    -- again.
    for i = #c.listings, 1, -1 do
        local l = c.listings[i]
        local age = clock() - (l.at or clock())
        if age > 3 * 86400 then
            l.open = 0
            if age > T.MAIL_DAYS * 86400 or ((l.awaiting or 0) <= 0 and (l.cancelled or 0) <= 0) then
                table.remove(c.listings, i)
            end
        end
    end
    for id, at in pairs(c.booked) do
        if clock() - at > 7 * 86400 then
            c.booked[id] = nil
        end
    end
    -- A cancel whose mail never came: taken as done (no list showed it refused).
    for id, rec in pairs(type(c.cancels) == "table" and c.cancels or {}) do
        if clock() - (rec.at or 0) > T.MAIL_DAYS * 86400 then
            bookCancel(c, id)
            c.cancels[id] = nil
        end
    end
    if changed then
        F.Engine.notify("sold")
        F.Engine.changed()
    end
    T.noticeUndercuts()
end

-- Sale invoices and failed posts
-- Sale rate of an item: posts that sold against posts that came back (expired or cancelled).
function T.rate(name)
    local r = name and char().rates and char().rates[string.lower(name)]
    if not r or r.sold + r.failed < 3 then
        return nil, r
    end
    return r.sold / (r.sold + r.failed), r
end

local function rateOf(name)
    local c = char()
    c.rates = c.rates or {}
    local k = string.lower(name)
    c.rates[k] = c.rates[k] or { sold = 0, failed = 0 }
    return c.rates[k]
end

-- The cut of each house is learned from invoices: 5% on a faction house, 15% on a neutral one. The
-- game takes a whole percent and rounds it down to the copper, so one invoice says it exactly.
local function learnCut(inv)
    if inv.bid < 1000 or inv.cut <= 0 then
        return
    end
    local percent = U.percent(inv.cut / inv.bid)
    if percent < 1 then
        return
    end
    local scope = F.Engine.realm() .. "-" .. (percent > 10 and "Neutral" or F.Engine.homeSide())
    F.db.cuts = F.db.cuts or {}
    F.db.cuts[scope] = percent / 100
    F.Engine.applyCut()
end

-- "Auction successful": the real money of a sale. Units not booked yet from the own-auction list are
-- booked here, with the exact amount after the cut.
local bookInvoice
function T.onInvoice(inv)
    local c = char()
    local net = inv.bid - inv.cut
    learnCut(inv)
    c.invoices = c.invoices or {}
    table.insert(c.invoices, 1, { at = clock(), item = inv.item, qty = inv.count, net = net, cut = inv.cut })
    while #c.invoices > 200 do
        table.remove(c.invoices)
    end
    bookInvoice(c, inv.item, inv.count, net, clock())
end

-- Invoices saved before the count was read right (qty 0): their sales were never booked, so the
-- stock stayed open and the sale rates counted only failures. Booked once now, the count taken
-- from the listing's price (gold before the cut / price per unit), else 1.
function T.repairInvoices()
    local c = char()
    if c.invoicesRepaired or type(c.invoices) ~= "table" then
        return 0
    end
    c.invoicesRepaired = true
    local fixed = 0
    for i = #c.invoices, 1, -1 do
        local inv = c.invoices[i]
        if type(inv) == "table" and type(inv.item) == "string" and (inv.qty or 0) < 1 and U.finite(inv.net) then
            local bid, count = inv.net + (inv.cut or 0), 1
            local name = string.lower(inv.item)
            for _, l in ipairs(c.listings or {}) do
                if string.lower(l.name or "") == name and U.finite(l.price) and l.price > 0 then
                    count = math.max(1, math.floor(bid / l.price + 0.5))
                    break
                end
            end
            inv.qty = count
            bookInvoice(c, inv.item, count, inv.net, inv.at or clock())
            fixed = fixed + 1
        end
    end
    return fixed
end

-- The name auction mail gives an item, in lower case: the game's own. A saved one can be missing (the
-- item was not loaded yet). Gear goes by the saved name, which carries its ending.
local function mailName(key, saved)
    local item = U.parseKey(key)
    return string.lower(item and item.kind ~= "gear" and U.itemInfo(item.id) or saved or "")
end

-- A sale known from its invoice; `late`: booked long after it (F.Data.log).
local function bookSold(c, key, name, qty, amount, at, listing, late)
    local cost = F.Data.sale(c, key, name, qty, amount, at)
    F.Data.log(c, {
        at = at,
        kind = "sell",
        key = key,
        scope = listing and listing.scope,
        postedAt = listing and listing.at,
        source = "seller_invoice",
        name = name,
        qty = qty,
        amount = amount,
        profit = amount - cost,
    }, late)
end

function bookInvoice(c, item, count, net, at)
    local inv = { item = item, count = count }
    local r = rateOf(inv.item)
    r.sold = r.sold + inv.count
    local name = string.lower(inv.item)
    -- The purchase behind these units is booked: its buyer invoice is no longer expected. Done
    -- before the early return below, which is the path taken when the owned-auction list has
    -- already booked the sale.
    settleAwaited(c, name, inv.count)
    -- Units already booked from the owned-auction list (T.onOwned) are only matched here.
    local remaining = inv.count
    for _, l in ipairs(c.listings) do
        if remaining > 0 and string.lower(l.name or "") == name and (l.awaiting or 0) > 0 then
            local n = math.min(remaining, l.awaiting)
            l.awaiting, remaining = l.awaiting - n, remaining - n
        end
    end
    if remaining <= 0 then
        F.Engine.changed()
        return
    end
    local allocations, order = {}, {}
    local listing, ambiguous
    for _, l in ipairs(c.listings) do
        if string.lower(l.name or "") == name and l.open > 0 then
            ambiguous = ambiguous or listing ~= nil
            listing = l
        end
    end
    if ambiguous or not listing or listing.open < remaining then
        listing = nil
    end
    local function allocate(key, qty)
        if not allocations[key] then
            allocations[key] = 0
            order[#order + 1] = key
        end
        allocations[key] = allocations[key] + qty
        remaining = remaining - qty
    end
    for _, l in ipairs(c.listings) do
        if remaining > 0 and string.lower(l.name or "") == name and l.open > 0 then
            local qty = math.min(remaining, l.open)
            l.open = l.open - qty
            allocate(l.key, qty)
        end
    end
    -- Remaining units may have been posted outside Forever Flip, even if an older listing exists.
    for key, p in pairs(c.positions) do
        if remaining > 0 and mailName(key, p.name) == name and p.mode ~= "vendor" then
            local qty = math.min(remaining, math.max(0, p.qty - (allocations[key] or 0)))
            if qty > 0 then
                allocate(key, qty)
            end
        end
    end
    local allocated, distributed = 0, 0
    for _, key in ipairs(order) do
        local qty = allocations[key]
        allocated = allocated + qty
        local cumulative = math.floor(net * allocated / inv.count + 0.5)
        local amount = cumulative - distributed
        distributed = cumulative
        bookSold(c, key, inv.item, qty, amount, at, listing)
        F.Engine.notify("sold")
    end
    F.Engine.changed()
end

-- Up to 3.8.0-beta.1 a craft was booked under its recipe's name. No mail carries it, so bars smelted
-- as "Smelt Bronze" and posted on the game's own Sell tab stayed in stock after they sold.
-- T.repairCrafts puts the item's name on such products once per character and books the saved
-- invoices that missed them.
T.CRAFT_NAMES = 1

-- Units of `key` booked as sold, by the second: from invoices, and from the own-auction list, whose
-- invoices came later. The journal has dropped its oldest entries and a lot's history holds only units
-- that were in stock, so the larger of the two counts.
local function soldUnits(c, key)
    local journal, history = { mail = {}, list = {} }, { mail = {}, list = {} }
    local function add(to, e)
        if e.kind == "sell" and U.finite(e.at) then
            local by = to[e.source == "seller_invoice" and "mail" or "list"]
            by[e.at] = (by[e.at] or 0) + (e.qty or 0)
        end
    end
    for _, e in ipairs(c.journal) do
        if e.key == key then
            add(journal, e)
        end
    end
    for _, lot in ipairs(F.Data.lots(c)) do
        for _, e in ipairs(lot.key == key and lot.events or {}) do
            add(history, e)
        end
    end
    for way, by in pairs(history) do
        for at, n in pairs(by) do
            journal[way][at] = math.max(journal[way][at] or 0, n)
        end
    end
    return journal.mail, journal.list
end

-- Takes up to `n` units booked between two seconds out of `by`; returns the units left.
local function takeSold(by, from, to, n)
    for at, units in pairs(by) do
        if at >= from and at <= to then
            local taken = math.min(units, n)
            by[at], n = units - taken, n - taken
        end
    end
    return n
end

-- Books what the saved invoices of the item sold and nothing booked, each at its own time and from
-- the units made or bought before it. A sale the auction list booked counts for any later invoice, so
-- in doubt the stock stays. Returns the units.
local function bookMissed(c, key, name)
    local mail, list = soldUnits(c, key)
    local lower, booked = string.lower(name), 0
    for i = #(c.invoices or {}), 1, -1 do
        local inv = c.invoices[i]
        if string.lower(inv.item) == lower then
            -- An invoice is booked in the second it is saved, or in the next one.
            local missed = takeSold(mail, inv.at, inv.at, inv.qty)
            missed = takeSold(mail, inv.at + 1, inv.at + 1, missed)
            missed = takeSold(list, 0, inv.at, missed)
            local p, held = c.positions[key], 0
            for _, lot in ipairs(F.Data.lots(c)) do
                if lot.key == key and lot.at and lot.at <= inv.at then
                    held = held + (lot.left or 0)
                end
            end
            local qty = p and p.mode ~= "vendor" and math.min(missed, held, p.qty) or 0
            if qty > 0 then
                bookSold(c, key, name, qty, math.floor(inv.net * qty / inv.qty + 0.5), inv.at, nil, true)
                booked = booked + qty
                if p.hidden then
                    -- Sold units the player had removed by hand, because they stayed listed.
                    p.hidden = p.hidden > qty and p.hidden - qty or nil
                end
            end
        end
    end
    local p = booked > 0 and c.positions[key]
    for _, lot in ipairs(p and F.Data.lots(c) or {}) do
        if lot.key == key and (lot.left or 0) > 0 then
            p.since = math.max(p.since or 0, lot.at or 0)
            break
        end
    end
    return booked
end

local function renameItem(c, key, name)
    for _, t in ipairs({ c.positions[key] or {}, c.stats[key] or {} }) do
        t.name = name
    end
    local lists = { c.lots, c.journal }
    for _, chain in pairs(c.chains) do
        lists[#lists + 1] = chain.inputs
        lists[#lists + 1] = chain.outputs
    end
    for _, list in ipairs(lists) do
        for _, e in ipairs(list) do
            if e.key == key then
                e.name = name
            end
        end
    end
end

local craftsDue
function T.repairCrafts()
    local c = F.db and char()
    if not c or c.craftNames == T.CRAFT_NAMES or craftsDue and clock() < craftsDue then
        return
    end
    local products, waiting, booked = {}, false, 0
    for _, lot in ipairs(type(c.chains) == "table" and F.Data.lots(c) or {}) do
        local item = lot.chain and U.parseKey(lot.key)
        local name = item and U.itemInfo(item.id)
        if name and lot.name ~= name then
            products[lot.key] = name
        elseif item and not name then
            F.AH.requestItem(item.id)
            waiting = true
        end
    end
    for key, name in pairs(products) do
        booked = booked + bookMissed(c, key, name)
        renameItem(c, key, name)
    end
    -- Items whose names the game has not loaded yet are looked at again two seconds later.
    craftsDue = waiting and clock() + 2 or nil
    if not waiting then
        c.craftNames = T.CRAFT_NAMES
    end
    if booked > 0 then
        local text = "Stock corrected: %d crafted items were sold but still counted as held."
        F.Log.add("info", string.format(F.Locale.text(text), booked), { chat = true })
    end
    if next(products) then
        F.Engine.changed()
    end
end

-- A buyer invoice (the mail with an item bought on the auction house). A won bid closes the bid;
-- a purchase Forever Flip made is only matched; any other purchase (the game's Buy tab, another
-- addon) is booked as stock bought elsewhere ("other": counted, never posted automatically).
function T.onBuyerInvoice(inv, link)
    local c = char()
    local count = takeAwaited(c, inv.item, math.max(1, inv.count or 1))
    -- A purchase kept as unknown (no answer in 30 seconds) went through after all: this is its
    -- mail. It is booked as Forever Flip's purchase, at its own cost, mode and exit, and is no
    -- longer listed to settle (else "It was bought" would book it a second time).
    local lower, i = string.lower(inv.item), 1
    while count > 0 and type(c.unknown) == "table" and c.unknown[i] do
        if string.lower(c.unknown[i].name or "") == lower then
            T.settle(i, true)
            F.Engine.notify("bought")
            count = takeAwaited(c, inv.item, count)
        else
            i = i + 1
        end
    end
    if count <= 0 then
        F.Engine.changed()
        return
    end
    if F.Bids.won(inv.item, true, inv.bid) then
        return
    end
    local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
    local key = id and F.AH.keyFor(id, link)
    if not key or (inv.bid or 0) <= 0 then
        return
    end
    local amount = math.floor(inv.bid * count / math.max(1, inv.count or 1) + 0.5)
    F.Data.addPosition(c, key, inv.item, count, amount, "other", nil, clock(), nil, "buyer_invoice", nil, nil, link)
    -- The mode is logged too: a recount of the journal takes it from here.
    F.Data.log(c, {
        at = clock(),
        kind = "buy",
        key = key,
        name = inv.item,
        qty = count,
        amount = amount,
        mode = "other",
        source = "buyer_invoice",
    })
    F.Engine.notify("bought_elsewhere")
    F.Engine.changed()
end

-- Something was sold to a merchant without Forever Flip's button (seen in the buyback list): stock
-- of it is booked as a vendor sale. `each` is what the merchant paid for one.
function T.onVendorSale(key, qty, each)
    -- Sold by hand: a mark of the anti-undercut (T.fight "vendor") is done with, also for an item
    -- without stock (else the next stock of it, bought for resale, would go to the merchant).
    if type(F.db.toVendor) == "table" then
        F.db.toVendor[key] = nil
    end
    local c = char()
    local p = c.positions[key]
    if not p or p.qty <= 0 then
        return false
    end
    qty = math.min(qty, p.qty)
    local amount = each * qty
    local cost = F.Data.sale(c, key, p.name, qty, amount, clock())
    F.Data.log(c, {
        at = clock(),
        kind = "vendor",
        key = key,
        name = p.name,
        qty = qty,
        amount = amount,
        profit = amount - cost,
    })
    F.Engine.changed()
    return true
end

-- "Auction expired" / "Auction cancelled": the post did not sell, and the item comes back. Its
-- listing no longer counts the units as on sale (else Post next bought would skip them until the
-- listing is forgotten); a cancel Forever Flip made already took them off, and is only matched.
function T.onFailedPost(name, count)
    count = count or 1
    local r = rateOf(name)
    r.failed = r.failed + count
    local c = char()
    local lower, left = string.lower(name or ""), count
    -- Cancels Forever Flip sent (T.cancelAuction), oldest first: their units were taken off already,
    -- also those no listing waited for, and their deposit is booked by the cancel. The mail shows
    -- that a cancel not seen done yet went through.
    local mine = {}
    for id, rec in pairs(type(c.cancels) == "table" and c.cancels or {}) do
        if string.lower(rec.name or "") == lower then
            mine[#mine + 1] = id
        end
    end
    table.sort(mine, function(x, y)
        local a, b = c.cancels[x].at or 0, c.cancels[y].at or 0
        if a ~= b then
            return a < b
        end
        return x < y
    end)
    for _, id in ipairs(mine) do
        local rec = c.cancels[id]
        local due = (rec.listed or 0) + (rec.back or 0)
        if left > 0 and due > 0 then
            local n = math.min(left, due)
            local listed = math.min(n, rec.listed or 0)
            rec.listed, rec.back, left = (rec.listed or 0) - listed, (rec.back or 0) - (n - listed), left - n
            -- Those units' mark on the listing goes with them.
            for _, l in ipairs(c.listings) do
                for _, lid in ipairs(l.ids or {}) do
                    if lid == id and listed > 0 and (l.cancelled or 0) > 0 then
                        local k = math.min(listed, l.cancelled)
                        l.cancelled, listed = l.cancelled - k, listed - k
                    end
                end
            end
            bookCancel(c, id)
        end
    end
    -- Cancels marked on a listing only (sent before the cancels were kept).
    for _, l in ipairs(c.listings) do
        if left > 0 and string.lower(l.name or "") == lower and (l.cancelled or 0) > 0 then
            local n = math.min(left, l.cancelled)
            l.cancelled, left = l.cancelled - n, left - n
        end
    end
    local cancelled = count - left
    -- An expired post loses its deposit: it joins the stock's real cost (a cancel's is booked by the
    -- cancel). A post not made by Forever Flip: its deposit estimated for a 24-hour post.
    local lost, key, estimated = 0, nil, false
    for _, l in ipairs(c.listings) do
        if left > 0 and string.lower(l.name or "") == lower and (l.open or 0) > 0 then
            local n = math.min(left, l.open)
            l.open, left = l.open - n, left - n
            key = l.key
            if l.deposit and (l.qty or 0) > 0 then
                lost = lost + math.floor(l.deposit * n / l.qty + 0.5)
            else
                estimated = true
                lost = lost + (T.depositFor(key, n, 3) or 0)
            end
        end
    end
    if left > 0 then
        for k, p in pairs(c.positions) do
            if not key and mailName(k, p.name) == lower then
                key = k
            end
        end
        if key then
            estimated = true
            lost = lost + (T.depositFor(key, left, 3) or 0)
        end
    end
    if key and lost > 0 then
        F.Data.addCost(c, key, lost, clock(), count - cancelled)
    end
    F.Data.log(c, {
        at = clock(),
        kind = "expired",
        key = key,
        name = name,
        qty = count,
        lossQty = count - cancelled,
        amount = lost,
        estimated = estimated,
        accounted = left == 0 and lost == 0 and not estimated,
    })
    F.Engine.changed()
end

-- Recount of the journal (F.Data.recount), once per character: the returns booked as purchases are
-- found, and the deposits of posts that came back without one are estimated for the duration set
-- in the settings. It waits for the items' merchant prices up to T.RECOUNT_WAIT seconds from its
-- first try (it runs every frame: a count of tries was over long before the item data came back).
T.RECOUNT, T.RECOUNT_WAIT, T.RECOUNT_INTERVAL = 1, 20, 0.05
local recountFrom
local recountDue
function T.recount()
    local c = F.db and char()
    if not c or c.recount == T.RECOUNT or type(c.journal) ~= "table" then
        return
    end
    local now = clock()
    -- GetTime is whole seconds on the test client and on older game builds. Use the
    -- millisecond profiler clock when it exists so the retry throttle does not add
    -- a full second to item-cache recovery.
    local stamp = debugprofilestop and debugprofilestop() / 1000
    if stamp and recountDue and stamp < recountDue then
        return
    end
    recountDue = stamp and (stamp + T.RECOUNT_INTERVAL) or nil
    if not c.returnsMarked then
        for _, e in ipairs(F.Data.markReturns(c.journal)) do
            local r = rateOf(e.name or "")
            r.failed = r.failed + (e.qty or 1)
        end
        c.returnsMarked = true
    end
    recountFrom = recountFrom or now
    local settle = now - recountFrom >= T.RECOUNT_WAIT
    local d = tonumber(F.db.settings.duration)
    d = d and d >= 1 and d <= 3 and d or 2
    local done = F.Data.recount(c, function(key, qty)
        local item = U.parseKey(key)
        if not item then
            return 0
        end
        -- A merchant price of 0 is known too: the vendor does not buy the item.
        if not settle and not F.AH.clientVendorPrice(item.id) and not F.AH.vendorKnown(item.id) then
            return nil
        end
        return T.depositFor(key, qty, d) or 0
    end)
    if done then
        c.recount = T.RECOUNT
        recountDue = nil
        F.Engine.changed()
    end
end

local function bagCounts(bags)
    local n = {}
    for _, b in ipairs(bags) do
        n[b.key] = (n[b.key] or 0) + (b.count or 0)
    end
    return n
end

local function postingBags(slice)
    if not slice.bags then
        slice.bags = F.AH.bagItems()
        slice.counts = bagCounts(slice.bags)
    end
    return slice.bags, slice.counts
end

-- `b.forCraft`: the units of it that stay in the bags for a recipe.
local function postableRoute(b, p, count, auctionOnly, slice)
    b.forCraft = nil
    local function leftOver(name, q)
        local n = T.unitsFor("auction", name, q, count)
        b.forCraft = n > 0 and count - n or nil
        return n > 0
    end
    if p and p.mode == "shop" then
        return false
    end
    local choice = T.routeChoice(b.key)
    if choice then
        return choice == "auction"
    end
    if p and p.mode == "disenchant" then
        return false
    end
    local vendor = p and p.mode == "vendor"
    if not auctionOnly and not vendor and not (p and p.mode == "flip") then
        -- Ordinary bag stock is normally left for Post all without a route lookup. A known craft
        -- route is the exception: keep out what its recipe takes of a material.
        if T.craftRoute(b.id) then
            local name, _, quote = T.sellWay(b.key, b.id, count, slice)
            return name ~= "craft" or leftOver(name, quote)
        end
        return true
    end
    local cached = slice.posting and slice.posting[b.key]
    local way, q
    if cached and cached.count == count then
        way, q = cached.name, cached.quote
    else
        local name, _, quote = T.sellWay(b.key, b.id, count, slice)
        way, q = name, quote
        if slice.posting then
            slice.posting[b.key] = { count = count, name = name, quote = quote }
        end
    end
    if vendor then
        return way == "auction"
    end
    if way == "craft" then
        return leftOver(way, q)
    end
    if way == "undecided" then
        way = q and q.best
    end
    return way ~= "vendor"
end

-- Units of an item on sale now and the lots they make: what the game lists, or the posts booked
-- here when they are more (the game's list is empty until the auction house sends it).
function T.onSale(key)
    local units, lots = 0, 0
    for a in T.eachOwned(key) do
        if a.key == key and not a.sold and not cancelSent(a.auctionID) then
            units, lots = units + (a.qty or 1), lots + 1
        end
    end
    local item = U.parseKey(key)
    local scope, booked, posts = F.Engine.scope(), 0, 0
    for _, l in ipairs(char().listings) do
        if l.key == key and (l.open or 0) > 0 and (l.scope == nil or l.scope == scope) then
            booked = booked + l.open
            posts = posts + (item and item.kind == "commodity" and 1 or l.open)
        end
    end
    return math.max(units, booked), math.max(lots, posts)
end

-- How many of the `available` units one click may post: the reserve stays in the bags, a click
-- posts no more than the player's units per post, and the item gets no more lots than its cap
-- (Settings, Selling). Second value when that leaves none: "reserve" or "cap". `held`: the units
-- in the bags, when the caller has counted them.
function T.postQuantity(item, available, held)
    local s = F.db.settings
    available = math.max(0, available or 0)
    if (tonumber(s.reserveShare) or 0) <= 0 and (tonumber(s.listingCap) or 0) <= 0 and not M.postUnits(s, 2) then
        return available
    end
    local bag = held or T.bagCount(item.key)
    local units, lots = T.onSale(item.key)
    local all = bag + units
    local reserve = M.reserveUnits(s, all)
    local qty = math.min(available, bag - reserve)
    if qty < 1 then
        return 0, available >= 1 and "reserve" or nil
    end
    local per = M.postUnits(s, all)
    local commodity = item.kind == "commodity"
    local sellable = math.max(1, all - reserve)
    local cap = M.lotCap(s, commodity and math.ceil(sellable / (per or sellable)) or sellable)
    if cap and lots >= cap then
        return 0, "cap"
    end
    qty = math.min(qty, per or qty)
    if cap and not commodity then
        qty = math.min(qty, cap - lots)
    end
    return qty
end

-- The units one click posts of an item the player picked: what the limits let it take, and when the
-- reserve or the cap leaves none, as many as one post takes of a stack or one of anything else.
function T.approvedQuantity(item, available, held)
    local qty = T.postQuantity(item, available, held)
    if qty >= 1 or (available or 0) < 1 then
        return qty
    elseif item.kind ~= "commodity" then
        return 1
    end
    return math.min(
        available,
        M.postUnits(F.db.settings, (held or T.bagCount(item.key)) + T.onSale(item.key)) or available
    )
end

-- Which of the player's selling limits (Settings, Selling) a post of `qty` units at `price` goes
-- beyond, or nil: { id = "floor", limit = copper, source = T.floorFor's }, { id = "reserve", limit =
-- units kept }, { id = "stack", limit = units a post }, { id = "cap", limit = auctions, now = on sale }.
-- They hold back what Post next and Post all choose; a post the player asks for goes out, and the
-- button says so first ("Approve once").
function T.overLimits(item, qty, price, held)
    if not item or not U.finite(qty) or qty < 1 then
        return nil
    end
    local s, out = F.db.settings, {}
    local floor, source = T.floorFor(item)
    if floor and U.finite(price) and price < math.floor(floor) then
        out[1] = { id = "floor", limit = floor, source = source }
    end
    local bag = held or T.bagCount(item.key)
    local units, lots = T.onSale(item.key)
    local all = bag + units
    local reserve, per = M.reserveUnits(s, all), M.postUnits(s, all)
    if reserve > 0 and qty > bag - reserve then
        out[#out + 1] = { id = "reserve", limit = reserve }
    end
    if per and qty > per then
        out[#out + 1] = { id = "stack", limit = per }
    end
    local commodity = item.kind == "commodity"
    local sellable = math.max(1, all - reserve)
    local cap = M.lotCap(s, commodity and math.ceil(sellable / (per or sellable)) or sellable)
    if cap and lots + (commodity and 1 or qty) > cap then
        out[#out + 1] = { id = "cap", limit = cap, now = lots }
    end
    return out[1] and out or nil
end

-- Why Settings, Selling keep an item out of For sale and the posting queues: "history" (no usual
-- price yet) or "floor" (the market is below the least it may be posted at); nil when it is shown.
-- Stock for a merchant stays: the auction house price does not decide about it.
function T.concealed(key, id, slice)
    local s = F.db.settings
    if not s.sellHideNoHistory and not s.sellHideBelowFloor then
        return nil
    end
    local p = char().positions[key]
    if p and p.mode == "vendor" or T.routeChoice(key) == "vendor" then
        return nil
    end
    if s.sellHideNoHistory and not usualOf(key) then
        return "history"
    end
    if s.sellHideBelowFloor then
        local q = T.quote(key, id, slice)
        if q and q.belowFloor and not q.guess then
            return "floor"
        end
    end
    return nil
end

-- Bought for resale, still in the bags and not yet listed: oldest purchase first. `unposted` is
-- what is left to post of each: the units bought, less those on sale already. Second value: those
-- only the reserve or the cap keeps back (T.limitedPost).
function T.toPost(slice)
    slice = slice or {}
    local c = char()
    local listed = {}
    for _, l in ipairs(c.listings) do
        listed[l.key] = (listed[l.key] or 0) + l.open
    end
    local items, bags = postingBags(slice)
    local out, kept, seen = {}, {}, {}
    for _, b in ipairs(items) do
        local p = c.positions[b.key]
        local own = p and p.mode == "other"
        if p and not own and not T.hidden(b.key) and not seen[b.key] and not F.Transfer.carrying(b.key) then
            seen[b.key] = true
            local unposted = math.min(p.qty - (listed[b.key] or 0), bags[b.key])
            if
                unposted >= 1
                and not T.concealed(b.key, b.id, slice)
                and postableRoute(b, p, bags[b.key], false, slice)
            then
                b.position, b.unposted = p, math.min(unposted, bags[b.key] - (b.forCraft or 0))
                local list = T.postQuantity(b, b.unposted, bags[b.key]) >= 1 and out or kept
                list[#list + 1] = b
            end
        end
    end
    local function older(a, b)
        local x, y = a.position.since or 0, b.position.since or 0
        if x ~= y then
            return x < y
        end
        return a.key < b.key
    end
    table.sort(out, older)
    table.sort(kept, older)
    return out, kept
end

-- One click of a posting queue: the first item that is not held reads its price or is posted.
-- Below the floor an item is posted at the floor, or held (skipped) with the "hold" setting.
T.held = {}
-- Every item of a posting queue without a fresh price is searched at once (one search after
-- another, in the background): the price is read before its turn comes, so each next click posts.
local function readAhead(list)
    for _, item in ipairs(list) do
        local check = T.prices[item.key]
        if not (check and clock() - check.at <= 300) then
            local scanned = T.scanPrice(item.key)
            if scanned then
                T.prices[item.key], check = scanned, scanned
            end
        end
        if
            not T.held[item.key]
            and not (check and clock() - check.at <= 300)
            and not T.noSellers(item.key)
            and not F.Deals.pending(item.key)
        then
            T.checkPrice(item.key, nil, true)
        end
    end
end

T.readPrices = readAhead

-- The model's patient sale: the price sales of the item usually reach, its 14-day median
-- (Market.marketReference), at least a copper over the quick price. Nil without a median.
function T.patientPrice(key, quick)
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    local ref = M.marketReference(type(h) == "table" and h or nil, clock())
    local median = ref and ref.combined and ref.combined.median
    if not U.finite(median) or median <= 0 then
        return nil
    end
    return math.floor(math.max(median, (quick or 0) + 1) + 0.5)
end

-- The post bar's Sale switch: "auto" (the default), "quick" or "patient".
function T.saleSetting()
    local mode = F.db.settings.saleMode
    return (mode == "quick" or mode == "patient") and mode or "auto"
end

-- Auto picks Patient only when waiting pays and the item sells often enough to go at the usual
-- price within an auction's time: the usual price at least T.AUTO_GAIN over the quick one, and
-- sales at that price that take the whole stack in T.AUTO_DAYS days. Otherwise it sells Quick.
T.AUTO_GAIN = 0.10
T.AUTO_DAYS = 2

-- Whether Auto would sell `key` Patient, and why: "gain" (it pays little more), "sales" (no sales
-- known at the usual price), "slow" (the stack would take too long) or "patient".
function T.autoChoice(key, quick, qty)
    local patient = U.finite(quick) and quick > 0 and T.patientPrice(key, quick)
    if not patient then
        return false, "sales"
    end
    local gain = patient / quick - 1
    if gain < T.AUTO_GAIN then
        return false, "gain", gain
    end
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    local s = M.saleability(type(h) == "table" and h or nil, patient, clock())
    local perDay = s and s.known and U.finite(s.perDay) and s.perDay or nil
    if not perDay or perDay <= 0 then
        return false, "sales", gain
    end
    if math.max(1, qty or 1) / perDay > T.AUTO_DAYS then
        return false, "slow", gain, perDay
    end
    return true, "patient", gain, perDay
end

-- Whether `key` sells at the patient price as the Sale switch is set (Auto decides per item).
function T.patientFor(key, quick, qty)
    local mode = T.saleSetting()
    if mode == "auto" then
        return (T.autoChoice(key, quick, qty))
    end
    return mode == "patient"
end

-- The price a click of Post next or Post all posts the item at now, and why; nil when a click would
-- not post it (no fresh price, a guess, or held below its floor). The one figure shown beside those
-- buttons must be this one. `approved`: an item held below its floor has its price all the same.
function T.clickPrice(item, approved)
    -- Local scan data can price a click immediately; only network read-ahead waits.
    local check = T.prices[item.key]
    if not (check and clock() - check.at <= 300) then
        local scanned = T.scanPrice(item.key)
        if scanned then
            T.prices[item.key] = scanned
        end
    end
    local price, floor, _, why = T.suggest(item)
    if T.GUESSES[why] then
        return nil, why -- a guess needs the player's own look on the Sell page
    end
    -- Patient (the Sale switch): the click posts at the price sales usually reach.
    if price and T.patientFor(item.key, price, item.count) then
        price = T.patientPrice(item.key, price) or price
    end
    if price and floor and price < floor then
        if F.db.settings.belowMin ~= "hold" then
            price = U.stepUp(floor)
        elseif not approved then
            return nil, why
        end
    end
    return price, why
end

-- Whether the item's price was read in the last 5 minutes, or nobody else sells it.
function T.priceRead(key)
    local check = T.prices[key]
    return check and clock() - check.at <= 300 or T.noSellers(key)
end

-- What only the player's limits keep in the bags, once a click could post nothing else of the queue:
-- `queue` and `kept` are the two lists of T.toPost or T.toPostAll in the order of the page. Returns
-- the item, the units and the price one approved click posts and the limits it goes beyond
-- (T.overLimits). The price is nil while it is not read: the click reads it. `only`: this item's key.
function T.limitedPost(queue, kept, only)
    for _, item in ipairs(queue) do
        if not T.held[item.key] and (T.clickPrice(item) or not T.priceRead(item.key)) then
            return nil
        end
    end
    for _, list in ipairs({ queue, kept }) do
        for _, item in ipairs(list) do
            local price = (not only or item.key == only) and T.clickPrice(item, true)
            if price or list == kept and (not only or item.key == only) and not T.priceRead(item.key) then
                local held = T.bagCount(item.key)
                local qty = T.approvedQuantity(item, math.min(F.AH.postCount(item), item.unposted or held), held)
                local over = T.overLimits(item, qty, price or nil, held)
                if over then
                    return item, qty, price or nil, over
                end
            end
        end
    end
    return nil
end

-- One click posts the first item of the queue whose price is known; items whose search is still on
-- the way are passed over until their answer comes.
-- One click posts the next bought item: one step below the cheapest other seller, never below
-- the break-even price. Without a fresh price the click reads the listings first; the next click
-- posts.
local function postFirst(list, quantity)
    local waiting = false
    for _, item in ipairs(list) do
        if not T.held[item.key] then
            local price, why = T.clickPrice(item)
            local check = T.prices[item.key]
            if not price and not (check and clock() - check.at <= 300) and not T.noSellers(item.key) then
                waiting = true -- its search is on the way (readAhead)
                F.Log.devTrace(
                    "post.wait",
                    "%s: no fresh price (%s, check %s, searching %s)",
                    item.key,
                    tostring(why),
                    check and string.format("%.0fs old", clock() - check.at) or "none",
                    tostring(F.Deals.pending(item.key) and true or false)
                )
            else
                local qty = price and quantity(item) or 0
                -- A price that follows a possible decoy is said once; the next click posts it.
                local decoy = qty >= 1 and T.decoy(item)
                if decoy and T.warned[item.key] ~= decoy then
                    T.warned[item.key] = decoy
                    local name = displayName(item.key)
                    local text = F.Locale.text("%s: %s Click again to post it.")
                    F.Log.say("Forever Flip: " .. string.format(text, name, decoy))
                    return false, string.format(text, name, decoy)
                end
                if qty >= 1 then
                    F.Log.devTrace("post.go", "%s x%d at %s (%s)", item.key, qty, tostring(price), tostring(why))
                    return T.post(item, qty, price, T.durationFor(item.key, qty, price))
                end
                F.Log.devTrace("post.held", "%s: price %s (%s), qty %d", item.key, tostring(price), tostring(why), qty)
                T.held[item.key] = true
            end
        end
    end
    -- A ready item gets this hardware click before any bulk search can occupy the connection.
    readAhead(list)
    if waiting then
        return true, "checking"
    end
    return false, "nothing_to_post"
end

-- Whether a click on the posting buttons would post: some item of the list has a price to post at
-- (a check of the last 5 minutes, a fresh full scan, or no other seller). Otherwise the click only
-- starts the price searches (postFirst's read-ahead) and the next click posts: the game takes a post
-- only from a click, so it cannot follow on its own when the prices come. The buttons say which.
function T.postReady(list)
    local last = F.Scan.last
    local scanFresh = last
        and type(last.groups) == "table"
        and last.scope == F.Engine.scope()
        and clock() - (last.at or 0) <= 300
    for _, item in ipairs(list) do
        if not T.held[item.key] then
            local check = T.prices[item.key]
            if scanFresh or (check and clock() - check.at <= 300) or T.noSellers(item.key) then
                return true
            end
        end
    end
    return false
end

-- The rank of the page's rows as the player sorted them (UI.order through Engine.screen), or nil.
local function shownOrder(name)
    local order = F.Engine.screen().order
    return order and order(name) or nil
end

-- A click on a posting button. `approved`: the key of the item the button offered beyond the
-- player's limits ("Approve once"); a key press or a button that did not say so posts within them.
local function postQueue(queue, kept, approved, quantity)
    local rank = shownOrder("sell")
    queue, kept = U.inOrder(queue, rank), U.inOrder(kept, rank)
    if not approved then
        local ok, why, short = postFirst(queue, quantity)
        if not ok and why == "nothing_to_post" and T.limitedPost(queue, kept) then
            why = "over_limits"
        elseif short and #queue > 1 then
            why = why .. " " .. string.format(F.Locale.text("Items left to post: %d."), #queue)
        end
        return ok, why
    end
    local item, qty, price = T.limitedPost(queue, kept, approved)
    if not item then
        return false, "nothing_to_post"
    elseif not price then
        readAhead({ item })
        return true, "checking"
    end
    return T.post(item, qty, price, T.durationFor(item.key, qty, price))
end

function T.postNext(approved)
    local queue, kept = T.toPost()
    return postQueue(queue, kept, approved, function(item)
        return (T.postQuantity(item, math.min(F.AH.postCount(item), item.unposted)))
    end)
end

-- Items the player does not want to sell: hidden from the Sell page and skipped by the posting queues.
local function hiddenList()
    F.db.hiddenSell = type(F.db.hiddenSell) == "table" and F.db.hiddenSell or {}
    return F.db.hiddenSell
end

function T.hide(key, name)
    hiddenList()[key] = name or key
    F.Engine.changed()
end

function T.unhide(key)
    hiddenList()[key] = nil
    F.Engine.changed()
end

function T.hidden(key)
    return F.db ~= nil and key ~= nil and hiddenList()[key] ~= nil
end

-- Keeps an item, or puts it back for sale. The key is the one the sale lists use. Returns the item's name
-- and whether it is kept now.
function T.toggleKeptItem(key, link)
    local item = U.parseKey(key)
    local name = U.realName(U.linkName(link), key) or item and U.itemInfo(item.id) or key
    local keep = not T.hidden(key)
    if keep then
        T.hide(key, name)
    else
        T.unhide(key)
    end
    return name, keep
end

-- The same for a slot of the bags; nil when it has nothing to sell.
function T.toggleKept(bag, slot)
    for _, b in ipairs(F.AH.merchantItems()) do
        if b.bag == bag and b.slot == slot then
            return T.toggleKeptItem(b.key, b.link)
        end
    end
end

-- { key, name } of every hidden item, by name.
function T.hiddenItems()
    local out = {}
    for key, name in pairs(hiddenList()) do
        out[#out + 1] = { key = key, name = name }
    end
    table.sort(out, function(a, b)
        return tostring(a.name) < tostring(b.name)
    end)
    return out
end

-- The hidden items now in the bags, one row per item with every stack counted, for the merchant
-- window's Kept view: { key, id, count, price (what a merchant pays for them all), link, bag, slot }.
-- `items` here and in the two lists below: a bag read the caller has already (AH.merchantItems).
function T.keptInBags(items)
    local out, byKey = {}, {}
    for _, b in ipairs(items or F.AH.merchantItems()) do
        if T.hidden(b.key) then
            local row = byKey[b.key]
            local price = (F.AH.vendorPrice(b.id, true) or 0) * b.count
            if row then
                row.count, row.price = row.count + b.count, row.price + price
            else
                row = {
                    key = b.key,
                    id = b.id,
                    count = b.count,
                    price = price,
                    link = b.link,
                    bag = b.bag,
                    slot = b.slot,
                }
                byKey[b.key] = row
                out[#out + 1] = row
            end
        end
    end
    table.sort(out, function(a, b)
        return a.key < b.key
    end)
    return out
end

-- The best learned recipe that uses an item as a material. Crafting is loaded after Trade, so the
-- lookup stays late and harmless while the addon is loading.
function T.craftRoute(id)
    local C = F.Crafting
    if C and C.materialRoute then
        local ok, route = pcall(C.materialRoute, id)
        if ok and type(route) == "table" and U.finite(route.value) and route.value > 0 then
            return route
        end
    end
    return nil
end

-- Where one unit of an item brings the most: "vendor" when a merchant pays at least what the
-- auction house leaves after the cut and the deposits, "auction" when the auction house pays more,
-- "disenchant" when the materials are worth more (a character who can), and "craft" when a learned
-- recipe uses the material for more; "unknown" when the auction house has no price for it yet (a
-- guessed price does not count). The merchant's list and Post AH-worthy never act on a guess.
-- Returns way, value, quote
-- (T.quote): value is what one unit brings that way (for the auction house: after the cut and
-- the deposits), quote.post the price to post at. For "craft", quote.craftUnits is how many units the
-- product's sales take (nil: any number) and quote.nextWay where the others go.
local function plainWay(q)
    if not q or not q.best then
        return "unknown", nil
    end
    if not q.net or q.guess then
        return "unknown", q.vendor
    end
    if q.vendor and q.vendor >= q.net and q.best ~= "disenchant" then
        return "vendor", q.vendor
    end
    return q.best, q.value
end

function T.bestWay(key, id, slice)
    local q = T.quote(key, id, slice)
    local name, value = plainWay(q)
    local craft = T.craftRoute(id)
    if craft and q then
        q.craft, q.craftName = craft.value, craft.name
        q.craftUnits, q.nextWay = F.Crafting.unitsWanted(craft), name
        local current = q.guess and q.vendor or q.value
        -- A guessed auction price is not a real exit. The vendor price remains a valid comparison,
        -- just as the tooltip's chain leaves the guessed auction route out.
        if q.craftUnits ~= 0 and (not q.best or not U.finite(current) or craft.value > current) then
            return "craft", craft.value, q
        end
    end
    return name, value, q
end

-- Of `count` units whose best way is `name` (T.sellWay), those that go `way`: all of them, none, or
-- what a craft leaves over.
function T.unitsFor(way, name, q, count)
    if name == way then
        return count
    elseif name == "craft" and q.craftUnits and q.nextWay == way then
        return math.max(0, count - q.craftUnits)
    end
    return 0
end

-- Sure of an item on the way it is sold, for the Selling page: 1 at a vendor (paid at once), of what
-- it is made into (the product at the recipe's price) or gives when disenchanted (its materials), else
-- of `count` units at `post` on the auction house. Returns sure, approx; nil when it is not known.
function T.waySure(way, key, id, post, count)
    if way == "vendor" then
        return 1, false
    elseif way == "craft" then
        local route = T.craftRoute(id)
        local row = route and route.row
        if row then
            return F.Crafting.sureOf(row)
        end
        return nil, false
    elseif way == "disenchant" then
        return F.Disenchant.sure(id)
    end
    return F.Deals.sureOf(key, post, math.max(1, count or 1))
end

-- The route the player chose for an item both routes pay for (F.db.routeChoice[key], "auction" or
-- "vendor"), or nil. Forever Flip does not choose between two good sales: the player does.
function T.routeChoice(key)
    local c = type(F.db.routeChoice) == "table" and F.db.routeChoice[key] or nil
    return (c == "auction" or c == "vendor") and c or nil
end

-- Remembers the player's route for `key`; any other `way` forgets it.
function T.setRouteChoice(key, way)
    if way ~= "auction" and way ~= "vendor" then
        way = nil
    end
    if way and type(F.db.routeChoice) ~= "table" then
        F.db.routeChoice = {}
    end
    if type(F.db.routeChoice) == "table" then
        F.db.routeChoice[key] = way
    end
end

T.KEEP_DAYS = U.TUNING.keepDays
local BOUGHT_WAY = { flip = "auction", vendor = "vendor", disenchant = "disenchant" }
function T.boughtWay(key, routes, q)
    local p = char().positions[key]
    local way = p and p.qty > 0 and BOUGHT_WAY[p.mode]
    if not way then
        return nil
    end
    local strategy = p.strategy or p.mode
    if routes then
        routes.preferred, routes.strategy = way, strategy
    end
    if way == "disenchant" then
        if q and q.best == way then
            return way, strategy
        end
        return nil
    end
    local route = routes and routes[way]
    local old = clock() - (p.bought or p.since or clock()) > T.KEEP_DAYS * 86400
    if old and not (route and route.pass) then
        return nil -- held long and that way stopped paying: Best decides again
    end
    if routes and q and q.live and q.cheapest and not q.guess then
        local other = routes[way == "auction" and "vendor" or "auction"]
        local verdict = routes.verdict
        if other and other.pass then
            if not (route and route.pass) then
                return nil
            end
            if verdict and verdict.way ~= way and verdict.way ~= "undecided" then
                local margin = math.max(M.ROUTE_GAIN * routes.vendor.profit, routes.vendor.threshold)
                if math.abs(verdict.gain) >= margin and (way == "auction" or verdict.why == "ah_more") then
                    return nil
                end
            end
        end
    end
    return way, strategy
end

-- How `count` units of an item are sold (default: all in the bags): the player's choice first,
-- then the way it was bought for (T.boughtWay), then T.bestWay, except that when both the
-- auction house and a vendor pass their thresholds (Market.sellRoutes) and the verdict is open
-- the player decides: "undecided" until they make a choice. An undecided item goes neither to
-- the merchant's list nor to Post AH-worthy. Returns way, value, quote, routes, chosen, strategy
-- (the Deals strategy that holds the way, or nil).
function T.sellWay(key, id, count, slice, loose)
    local name, value, q = T.bestWay(key, id, slice)
    if not q then
        return name, value, q, nil, false
    end
    local n = math.max(1, math.floor(tonumber(count or T.bagCount(key)) or 1))
    local routes = M.sellRoutes(q, n, F.db.settings)
    local p = char().positions[key]
    if p and p.mode == "shop" then
        return name, value, q, routes, false
    end
    local choice = T.routeChoice(key)
    local verdict
    if routes.both then
        -- Both pay: the obvious cases are decided by F.Market.routeVerdict, at the market price
        -- the routes were judged at; only a really open one is left to the player. Read even
        -- when the player chose, so the page knows the choice settled a doubtful item.
        local post = q.belowFloor and q.marketPost or q.post
        local h = F.Data.market(F.db, F.Engine.scope()).history[key]
        local sure = F.Deals.sureAt(key, post)
        local quality = F.Deals.qualityAt(key, post, clock())
        verdict = M.routeVerdict(routes, {
            sure = sure,
            reliable = quality and quality.reliable,
            war = M.priceWar(h, clock(), T.rounds(key)) ~= nil,
        }, F.db.settings)
        routes.verdict, routes.sure = verdict, sure
    end
    local held, strategy
    if not loose then
        held, strategy = T.boughtWay(key, routes, q)
    end
    if choice == "vendor" and routes.vendor then
        return "vendor", q.vendor, q, routes, true
    elseif choice == "auction" and routes.auction then
        return "auction", q.net, q, routes, true
    end
    if held == "vendor" and routes.vendor then
        return "vendor", q.vendor, q, routes, false, strategy
    elseif held == "auction" and routes.auction then
        return "auction", q.net, q, routes, false, strategy
    elseif held == "disenchant" then
        return "disenchant", q.disenchant, q, routes, false, strategy
    end
    if name ~= "vendor" and name ~= "auction" then
        return name, value, q, routes, false
    end
    if routes.both then
        if not verdict or verdict.way == "undecided" then
            return "undecided", nil, q, routes, false
        end
        if verdict.way == "vendor" then
            return "vendor", q.vendor, q, routes, false
        end
        return "auction", q.net, q, routes, false
    end
    return name, value, q, routes, false
end

-- Every sellable bag item, not only purchases: vendor-deal stock, stock bought from the shopping
-- list or to disenchant (for the player's own use) and blocked items are left out. With `auctionOnly`, items a merchant pays at least as much for
-- (T.bestWay) are left out too: they are better sold to a vendor, as are items the player chose to
-- sell to one (T.sellWay); an item both routes pay for and no choice yet goes by T.bestWay.
-- Second value: those only the reserve or the cap keeps back (T.limitedPost).
function T.toPostAll(auctionOnly, slice)
    slice = slice or {}
    local positions = char().positions
    local out, kept, seen = {}, {}, {}
    local bags, counts = postingBags(slice)
    for _, b in ipairs(bags) do
        if not seen[b.key] then
            seen[b.key] = true
            if
                not T.hidden(b.key)
                and not (F.Shopping and F.Shopping.blocked(b.key))
                and not F.Transfer.carrying(b.key)
                and not T.concealed(b.key, b.id, slice)
                and postableRoute(b, positions[b.key], counts[b.key], auctionOnly, slice)
            then
                local free = counts[b.key] - (b.forCraft or 0)
                local list = T.postQuantity(b, free, counts[b.key]) >= 1 and out or kept
                list[#list + 1] = b
            end
        end
    end
    return out, kept
end

-- Units of every item in the bags, by key: one read of the bags for a whole list.
function T.bagCounts()
    return bagCounts(F.AH.bagRows())
end

function T.bagCount(key)
    local n = 0
    for _, b in ipairs(F.AH.bagRows()) do
        if b.key == key then
            n = n + b.count
        end
    end
    return n
end

function T.postAll(auctionOnly, approved)
    local queue, kept = T.toPostAll(auctionOnly)
    return postQueue(queue, kept, approved, function(item)
        local spare = T.bagCount(item.key)
        return (T.postQuantity(item, math.min(F.AH.postCount(item), spare - (item.forCraft or 0)), spare))
    end)
end

-- An auction asks less than the item may be posted at now (setting flagStale): its floor rose after
-- the post. It is only marked, the player decides about a cancel.
function T.stale(a)
    if not F.db.settings.flagStale or not a or a.sold or not a.key or not U.finite(a.price) then
        return false
    end
    local item = U.parseKey(a.key)
    local floor = item and T.floorFor({ key = a.key, kind = item.kind })
    return floor ~= nil and a.price < floor, floor
end

-- With a least gain set (relistGain), an undercut auction is worth a new post only when that is
-- expected to bring more than waiting does. Without measured sales nothing is known: it stays.
-- The plans walk the sale model, so the answers are kept as long as the badge's count.
local relistKept = {}
local function worthRelisting(a)
    local least = tonumber(F.db.settings.relistGain) or 0
    if least <= 0 then
        return true
    end
    local now, check = clock(), T.prices[a.key]
    if
        not relistKept.at
        or now - relistKept.at >= T.ANSWER_KEEP
        or now < relistKept.at
        or relistKept.least ~= least
    then
        relistKept = { at = now, least = least }
    end
    local kept = relistKept[a]
    if not kept or kept.check ~= check then
        local plan = T.fightPlan(a)
        kept = { check = check, worth = not (plan and plan.undercut and plan.undercut.blocked == "gain") }
        relistKept[a] = kept
    end
    return kept.worth
end

-- Undercut own auctions worth reposting: the repost price would still reach the item's floor.
function T.undercutList()
    local out = {}
    for _, a in ipairs(T.owned or {}) do
        local status, cheapest = T.ownedStatus(a)
        if cancelSent(a.auctionID) then
            status = nil -- cancelled, until a list shows the cancel refused
        end
        local item = status == "undercut" and U.parseKey(a.key)
        if item then
            local floor = T.floorFor({ key = a.key, kind = item.kind })
            if (not floor or T.answerPrice(cheapest, floor) >= floor) and worthRelisting(a) then
                out[#out + 1] = a
            end
        end
    end
    return out
end

-- One click cancels the next undercut auction; the item comes back by mail and is posted again
-- from the Sell page (Post next bought / Post all).
function T.cancelNextUndercut()
    local a = U.inOrder(T.undercutList(), shownOrder("undercuts"), function(x)
        return x.auctionID
    end)[1]
    if not a then
        return false, "nothing_undercut"
    end
    local ok, why = T.cancelClick(a)
    return ok, ok and "cancelled" or why or "post_busy"
end

-- My auctions: price checks one item after another (one search per second), and cancelling.
function T.checksRemaining()
    local done, total, active = F.Deals.batchProgress("auctions")
    if active then
        return total - done
    end
    local count = 0
    for _ in pairs(T.checkingOwned or {}) do
        count = count + 1
    end
    return count
end

-- True when a recent full scan saw no more units of the item than the player had listed then:
-- nobody else sells it. WoW Forever does not answer a search for an item without lots of other
-- players. `maxAge` (optional): how old the full scan may be (20 minutes by default).
function T.alone(key, maxAge)
    local units = F.Scan.listedUnits(key, maxAge)
    if units == nil then
        return false
    end
    local last = F.Scan.last
    if last.ownersKnown then
        return units == 0 -- own lots are not in the count: any unit is another seller's
    end
    -- The count holds the player's own lots of the scan's moment (Scan: ownUnits), not those posted
    -- since: compared with the lots listed now, other sellers' units would pass for the player's.
    return units <= (type(last.ownUnits) == "table" and last.ownUnits[key] or 0)
end

function T.checkOwned()
    local remaining = T.checksRemaining()
    if remaining > 0 then
        return remaining
    end
    local seen, queue = {}, {}
    for _, a in ipairs(U.inOrder(T.owned, shownOrder("auctions"))) do
        if a.key and not a.sold and not seen[a.key] and not T.alone(a.key) then
            seen[a.key] = true
            queue[#queue + 1] = a.key
        end
    end
    T.checkQueue, T.checkingOwned, T.checkTotal = queue, seen, #queue
    F.Engine.changed()
    return #queue
end

local function rememberOwnedPrice(key, rows)
    -- Silence that a full scan explains came as an empty list (Deals.timeoutSearch). Any other may be
    -- a lost reply: taken as "nobody else sells it", it hid a cheaper lot listed since the scan.
    if rows == nil then
        F.Log.trace("owned.silent", "%s: no answer", tostring(key))
    end
    rememberPrice(key, rows)
    if T.checkingOwned then
        T.checkingOwned[key] = nil
    end
    F.Engine.changed()
end

function T.stepChecks()
    local q = T.checkQueue
    if q and #q > 0 then
        local head = q.head or 1
        if F.Deals.enqueue(q[head], rememberOwnedPrice, rememberOwnedPrice, true) and T.checkQueue == q then
            -- Keep the array dense so the other services can still test #q while it drains.
            if head == #q then
                T.checkQueue = {}
            else
                q[head], q.head = false, head + 1
            end
        end
    end
end

-- Status of one own auction: "sold", "alone" (nobody else sells it), "cheapest", "undercut" (with
-- the cheaper price), "no_answer", "pending", or nil (not checked). "alone" comes with the time of
-- the full scan it rests on when no search told it, and true when one was sent and got no reply.
function T.ownedStatus(a)
    if a.sold then
        return "sold"
    end
    local check = a.key and T.prices[a.key]
    if (not check or clock() - check.at > 600) and a.key then
        -- A full scan of the last 5 minutes tells it without a search (T.scanPrice).
        local scanned = T.scanPrice(a.key)
        if scanned then
            T.prices[a.key], check = scanned, scanned
        end
    end
    if not check or clock() - check.at > 600 then
        if a.key and T.alone(a.key) then
            return "alone"
        end
        if a.key and (T.checkingOwned and T.checkingOwned[a.key] or F.Deals.pending(a.key)) then
            return "pending"
        end
        if a.key and T.noAnswer[a.key] and clock() - T.noAnswer[a.key] <= 600 then
            return "no_answer"
        end
        return nil
    end
    local cheapest = T.priceLevel(a.key, check.rows)
    if not cheapest then
        return "alone", nil, check.asOf, check.silent
    end
    if a.price and cheapest < a.price then
        return "undercut", cheapest
    end
    return "cheapest", cheapest
end

-- Units of other sellers that can sell before an own auction, from a check of the last 10 minutes:
-- the cheaper ones, and the most it can be, with those at the same price. The game sells one price
-- in an order it does not tell, so between the two nobody can say. nil without a check.
function T.ahead(a)
    local check = not a.sold and a.price and a.key and T.prices[a.key]
    if not check or clock() - check.at > 600 or not check.rows then
        return nil
    end
    local cheaper, same = 0, 0
    for _, r in ipairs(check.rows) do
        if r.unit > a.price then
            break -- sorted by price
        elseif r.unit < a.price then
            cheaper = cheaper + (r.qty or 1)
        else
            same = same + (r.qty or 1)
        end
    end
    return cheaper, cheaper + same
end

-- Own auctions whose last check got no reply. T.unanswered counts something else: the undercuts
-- whose advice waits for the player.
function T.silentChecks()
    local n = 0
    for _, a in ipairs(T.owned or {}) do
        local status, _, _, silent = T.ownedStatus(a)
        if silent or status == "no_answer" then
            n = n + 1
        end
    end
    return n
end

-- A chat line for each own auction a check or a scan shows undercut, once per item and price.
-- `key` (optional): that item's only.
T.toldUndercut = {}
local function noticeNamed()
    T.noticeUndercuts()
    return false
end
function T.noticeUndercuts(key)
    for a in T.eachOwned(key) do
        if a.key and a.price and (not key or a.key == key) and not cancelSent(a.auctionID) then
            local status, cheapest = T.ownedStatus(a)
            local told = status == "undercut" and (a.key .. ":" .. a.price .. ":" .. cheapest)
            if told and not T.toldUndercut[told] then
                local name, unknown = a.name, nil
                if not name or name == a.key then
                    name, unknown = displayName(a.key, a.link)
                end
                if unknown then
                    -- Right after the auction house opens the client may not have loaded the item: the
                    -- line waits for its name instead of naming "c:2770".
                    F.AH.onItemInfo(U.parseKey(a.key).id, noticeNamed)
                else
                    T.toldUndercut[told] = true
                    tell(
                        string.format(
                            F.Locale.text("Undercut: %s. Yours %s, another seller %s."),
                            name,
                            U.money(a.price),
                            U.money(cheapest)
                        )
                    )
                end
            end
        end
    end
end

-- Cancelling loses the deposit (and maybe more: GetCancelCost); the item comes back by mail. The
-- loss is booked once the cancel is seen done (see Cancels above).
function T.canCancel(a)
    return a and a.auctionID and not a.sold and not cancelSent(a.auctionID) and F.AH.isOpen() or false
end

-- What the game takes for cancelling an auction, besides its deposit: a number, or nil while the
-- game cannot say.
function T.cancelFee(auctionID)
    local ok, fee = pcall(F.AH.cancelCost, auctionID)
    if ok and U.finite(fee) and fee >= 0 then
        return fee
    end
    return ok and not F.AH.hasCancelCost() and 0 or nil
end

-- A click that cancels. A fee is money the player did not see on the button: the first click names it
-- and the second one, on the same auction and fee, pays it. Without a fee one click is enough.
T.CANCEL_ASK = 20
function T.cancelAsked(auctionID)
    local asked = T.feeAsked
    return asked ~= nil
        and asked.id == auctionID
        and clock() - asked.at <= T.CANCEL_ASK
        and asked.fee == T.cancelFee(auctionID)
end

function T.cancelClick(a)
    if not T.canCancel(a) then
        return false
    end
    local fee = T.cancelFee(a.auctionID)
    if not fee then
        return false, "Auction data unavailable. Try Refresh."
    end
    local asked = fee > 0 and T.cancelAsked(a.auctionID)
    -- The second half of a double click is no answer to a question it could not have read.
    if fee > 0 and not (asked and GetTime() - T.feeAsked.shown >= T.CONFIRM_DELAY) then
        if not asked then
            T.feeAsked = { id = a.auctionID, fee = fee, at = clock(), shown = GetTime() }
            F.Engine.wakeAt(clock() + T.CANCEL_ASK + 1)
        end
        local text = F.Locale.text("Cancelling costs %s, and the deposit is lost. Click again to cancel the auction.")
        return false, string.format(text, U.money(fee))
    end
    local ok, why = T.cancelAuction(a, fee)
    if why ~= "post_busy" then
        T.feeAsked = nil
    end
    return ok, why
end

function T.cancelAuction(a, acceptedFee)
    if not T.canCancel(a) then
        return false
    end
    if not T.wayFree() then
        return false, "post_busy"
    end
    local okFee, fee = pcall(F.AH.cancelCost, a.auctionID)
    if acceptedFee ~= nil and (not okFee or (not U.finite(fee) and F.AH.hasCancelCost())) then
        return false, "fee_changed"
    end
    fee = okFee and U.finite(fee) and fee or 0
    if acceptedFee ~= nil and fee ~= acceptedFee then
        return false, "fee_changed"
    end
    local sent, reply = pcall(F.AH.cancel, a.auctionID)
    if not sent or reply == false then
        return false
    end
    local c = char()
    local qty = a.qty or 1
    local rec = { at = clock(), scope = F.Engine.scope(), key = a.key, name = a.name, qty = qty, listed = 0 }
    for _, l in ipairs(listingsOf(c, a.auctionID)) do
        -- This auction is still in the house, so units its post no longer counts were taken off for an
        -- equal lot: the letter of an expired one names only the item (T.onFailedPost).
        for _, twin in ipairs(c.listings) do
            local short = qty - rec.listed - l.open
            if short > 0 and twin ~= l and twin.key == l.key and (twin.open or 0) > 0 then
                local n = math.min(short, twin.open)
                twin.open, l.open = twin.open - n, l.open + n
            end
        end
        local n = math.min(l.open, qty - rec.listed)
        l.open = l.open - n
        -- The "Auction cancelled" mail comes later: it must not take units off again.
        l.cancelled = (l.cancelled or 0) + n
        rec.listed, rec.name = rec.listed + n, rec.name or l.name
    end
    -- Units no listing waits for (a post made elsewhere, or units another mail of the item already
    -- took off): their mail is matched by name, so it books no deposit again.
    rec.back = qty - rec.listed
    rec.name = rec.name or (a.key and displayName(a.key, a.link))
    -- A cancel loses the post's deposit and the game's fee: both join the stock's real cost.
    -- A post not made by Forever Flip: its deposit estimated for an 8-hour post.
    if a.key then
        local lost, estimated = cancelDeposit(c, a, qty)
        rec.lost, rec.estimated = lost + fee, estimated
    end
    cancelsOf(c)[a.auctionID] = rec
    T.cancelled[a.auctionID] = clock()
    if a.key then
        awaitReturn(c, a.key, rec.name, a.auctionID)
    end
    T.lastCancel = { id = a.auctionID, at = clock() }
    T.ownedDue = clock() + 2
    F.Engine.notify("cancelled")
    F.Engine.changed()
    return true
end

-- Anti-undercut
-- When another seller lists an item cheaper than the player's auction, every way out is priced and
-- the player chooses. Each option's value is its expected money, from the item's measured sales.
--
-- Sales. Buyers take the cheapest lots first. The units sold in t hours at or above a price p are
-- counted from the lot-tracked full scans: n units in h hours watched. The rate is not taken as
-- known: with few sales it is uncertain, so it is a Gamma(n + 1/2, (h + M.PRIOR_HOURS) / 24 days)
-- belief, and the units sold in t hours follow the matching negative binomial (T.saleChances). Four
-- units in one hour no longer read as a sure 22 a day: the chances stay wide until more is seen.
-- A lot behind k units (other sellers' cheaper lots, the player's own cheaper lots, then its own)
-- sells u units: E[min(max(N - k, 0), qty)], so a stack sells in part (T.expectedSold). The buyers
-- who reach a lot must accept its price: the demand is measured at the lot's own price.
--
-- Deposits come back with a sale and are lost on expiry or cancel. Unsold units come back by mail
-- and are worth what posting them again brings (F.Trade.quote), at least a merchant's price.
--
-- Rival undercutters. A seller who answers each undercut makes a single step down last only until
-- the answer. The answer rate c per hour is the item's undercuts seen between full scans
-- (M.undercutRate) or the player's own answers in the last day / 24, the higher. A lot first in line
-- stays first for E[min(T, t)] = (1 - e^(-ct)) / c hours; after an answer the rest waits behind the
-- rival's new lot.
--   wait     keep the auction until it ends;
--   undercut cancel (deposit lost, and the game may charge more) and post one step below the cheaper
--            seller (T.undercut) for the duration the item needs;
--   buyout   buy the cheaper units (shopping list) so yours is first again; sell them at your price;
--   raise    buy every other seller's lot below a higher target (the next seller above yours less
--            a step, at most the price sales reach, M.saleCap), cancel yours and post all at the
--            target: a shelf cleared of cheap lots sells at the price buyers pay;
--   vendor   cancel and sell to a merchant.
-- Not offered: undercut below the item's floor; buyout and raise when the units cost more than
-- the money one deal may use or are more than T.BUYOUT_UNITS. Without measured sales the chances
-- are not known: wait and buyout are not priced, raise is not offered, and the advice is to wait.
T.WAR_ROUNDS = M.WAR_ROUNDS
T.WAR_RATE = M.WAR_RATE
T.BUYOUT_UNITS = 50

local function fights()
    F.db.fights = type(F.db.fights) == "table" and F.db.fights or {}
    return F.db.fights
end

-- Times the player answered an undercut of the item in the last day.
function T.rounds(key, now)
    local list = type(F.db.fights) == "table" and F.db.fights[key]
    if type(list) ~= "table" then
        return 0
    end
    now = now or clock()
    local n = 0
    for _, at in ipairs(list) do
        if U.finite(at) and at <= now and now - at <= 86400 then
            n = n + 1
        end
    end
    return n
end

-- The Sure maths (the chances of units sold in t hours, the units of a lot sold behind others)
-- live in Market (M.saleChances, M.expectedSold); these names stay for the callers.
T.saleChances = M.saleChances
T.expectedSold = M.expectedSold

-- The answer rate of rival sellers per hour (see the comment above) and where it comes from.
function T.answerRate(key, h)
    local own = T.rounds(key) / 24
    local seen = M.undercutRate(h)
    if not seen or (seen.cuts or 0) == 0 then
        -- No undercut measured by scan pairs: the price falls of the hourly price history.
        seen = M.hourlyCuts(h, clock()) or seen
    end
    local scans = seen and seen.perHour or 0
    return math.max(own, scans), seen
end

-- Demand at `price` when no scan pair measured the item's sales: the Est./day every page shows
-- (the site's sales, similar items, the falls of its listings; Deals.rateOf), as units sold in
-- T.ESTIMATE_HOURS, so the chances below stay wide. Nil when nothing at all is known.
T.ESTIMATE_HOURS = 48
function T.estimatedDemand(key, h, price, qty)
    if not (U.finite(price) and price > 0) then
        return nil
    end
    local e = F.Deals.rateOf(key, h, price, clock(), qty)
    if not e.known or not U.finite(e.perDay) or e.perDay < 0 then
        return nil
    end
    local source = e.siteAt and "site" or e.churn and "listings" or (e.sibling or e.peers) and "similar" or "scans"
    return {
        sold = e.perDay * T.ESTIMATE_HOURS / 24,
        hours = T.ESTIMATE_HOURS,
        perDay = e.perDay,
        pairs = 0,
        estimated = source,
    }
end

-- Units of a lot first in line at `price` sold in `t` hours when rivals answer at c per hour:
-- first for E[min(T, t)], then behind the rival's new lot of `rivalQty` for the rest.
local function soldUnderFire(d, ahead, qty, t, c, rivalQty)
    local first = c > 0 and (1 - math.exp(-c * t)) / c or t
    local early = T.expectedSold(T.saleChances(d.sold, d.hours, first), ahead, qty)
    local rest = math.floor(qty - early + 0.5)
    if c <= 0 or rest <= 0 or t - first <= 0 then
        return early
    end
    local late = T.expectedSold(T.saleChances(d.sold, d.hours, t - first), ahead + rivalQty, rest)
    -- The answer comes in only part of the cases: the rest of the time the lot stays first.
    local answered = 1 - math.exp(-c * t)
    local stayed = T.expectedSold(T.saleChances(d.sold, d.hours, t), ahead, qty)
    return math.min(qty, (1 - answered) * stayed + answered * (early + late))
end

function T.fightPlan(a)
    if not a or a.sold or not a.key then
        return nil
    end
    local status, cheapest = T.ownedStatus(a)
    if status ~= "undercut" or not cheapest then
        return nil
    end
    local item = U.parseKey(a.key)
    if not item then
        return nil
    end
    local qty, price = a.qty or 1, a.price or 0
    local check = T.prices[a.key]
    local rows = check and check.rows or {}
    local ahead, buyCost = 0, 0
    local endsFirst, endsLast, untimed -- the time-left bands of the cheaper lots
    local wall -- the cheapest other seller above the player's price
    for _, r in ipairs(rows) do
        if r.unit < price then
            ahead = ahead + (r.qty or 1)
            buyCost = buyCost + r.unit * (r.qty or 1)
            untimed = untimed or r.band == nil
            endsFirst = math.min(endsFirst or 3, r.band or 3)
            endsLast = math.max(endsLast or 0, r.band or 0)
        elseif r.unit > price and (not wall or r.unit < wall) then
            wall = r.unit
        end
    end
    -- The player's own lots of the item that buyers reach before a lot at `at`: worked out for each
    -- price an option posts at (an own lot between the new and the old price is behind the new one).
    local function ownBelow(at)
        local n = 0
        for o in T.eachOwned(a.key) do
            if
                o ~= a
                and not o.sold
                and o.key == a.key
                and (o.price or 0) > 0
                and (o.price < at or (o.price == at and (o.auctionID or 0) < (a.auctionID or 0)))
            then
                n = n + (o.qty or 1)
            end
        end
        return n
    end
    local ownAhead = ownBelow(price)
    local rivalQty = rows[1] and rows[1].qty or 1
    local floor = T.floorFor({ key = a.key, kind = item.kind })
    local new = T.answerPrice(cheapest, floor)
    -- A post of `units` at `at` pays the deposit the post itself books (T.depositFor, for the
    -- duration T.post would pick); cancelling gives up the deposit the cancel books (T.cancel).
    local function depositFor(units, at, d)
        return T.depositFor(a.key, units, d or T.durationFor(a.key, units, at)) or 0
    end
    local deposit, depositGuess = cancelDeposit(char(), a, qty)
    local okCost, extra = pcall(F.AH.cancelCost, a.auctionID)
    local fee = okCost and U.finite(extra) and extra or 0
    local cancel = deposit + fee -- what cancelling gives up, for the page: the deposit and the fee
    local vendor = (F.AH.vendorPrice(item.id, true) or 0)
    -- An unsold unit comes back: worth posting again (the quote), at least a merchant's price.
    local again = 0
    local okQuote, q = pcall(T.quote, a.key, item.id)
    if okQuote and type(q) == "table" and U.finite(q.value) then
        again = q.value
    end
    local fallback = math.max(vendor, again)
    local h = F.Data.market(F.db, F.Engine.scope()).history[a.key]
    h = type(h) == "table" and h or nil
    local d = M.demandAt(h, price)
    local known = (d.pairs or 0) > 0
    -- Without measured pairs the chances rest on the Est./day of the item, marked as estimated.
    local estimated = not known and T.estimatedDemand(a.key, h, price, qty)
    if estimated then
        d, known = estimated, true
    end
    -- Demand at another price: measured there, else estimated there, else the one at our price.
    local function demandAt(at)
        local there = M.demandAt(h, at)
        if (there.pairs or 0) > 0 then
            return there
        end
        return estimated and T.estimatedDemand(a.key, h, at, qty) or nil
    end
    local c, seen = T.answerRate(a.key, h)
    local left = (a.timeLeft or 0) / 3600
    local plan = {
        auction = a,
        key = a.key,
        new = new,
        cheapest = cheapest,
        ahead = ahead,
        ownAhead = ownAhead,
        floor = floor,
        cancel = cancel,
        cancelDeposit = deposit,
        cancelFee = fee,
        estimatedDeposit = depositGuess,
        endsFirst = not untimed and endsFirst or nil,
        endsLast = not untimed and endsLast or nil,
        fallback = fallback,
        rate = known and d.perDay or nil,
        sold = d.sold,
        hours = d.hours,
        thin = known and (estimated or (d.sold or 0) < 10 or (d.hours or 0) < 6) and true or nil,
        estimated = estimated and estimated.estimated or nil,
        answers = c * 24,
        answersHourly = seen and seen.hourly or nil,
        cutsSeen = seen and seen.cuts or nil,
        rounds = T.rounds(a.key),
        options = {},
    }
    local function add(o)
        plan.options[#plan.options + 1] = o
        plan[o.id] = o
    end
    -- Money of `units` sold out of `lot` at `at` each: the sale, its deposit back, the rest again.
    local function value(units, lot, at, dep)
        return units * M.net(at, 1) + dep * units / math.max(lot, 1) + (lot - units) * fallback
    end
    -- Wait: behind the cheaper units and own cheaper lots until the auction ends.
    if known then
        local tail = T.saleChances(d.sold, d.hours, left)
        local units = T.expectedSold(tail, ahead + ownAhead, qty)
        add({ id = "wait", p = tail(ahead + ownAhead + qty), units = units, ev = value(units, qty, price, deposit) })
    else
        add({ id = "wait", unknown = true, ev = nil })
    end
    -- Undercut: cancel, then first in line at the new price until a rival answers.
    if floor and new < floor then
        add({ id = "undercut", blocked = "floor" })
    else
        local dNew = T.durationFor(a.key, qty, new)
        local hours = T.DURATION_HOURS[dNew] or 24
        local newDeposit = depositFor(qty, new, dNew)
        if known then
            local d2 = demandAt(new) or d
            local ownNew = ownBelow(new)
            local units = soldUnderFire(d2, ownNew, qty, hours, c, rivalQty)
            local tail = T.saleChances(d2.sold, d2.hours, hours)
            add({
                id = "undercut",
                p = tail(ownNew + qty),
                units = units,
                answered = 1 - math.exp(-c * hours),
                ev = value(units, qty, new, newDeposit) - newDeposit - fee,
                hours = hours,
            })
        else
            add({ id = "undercut", ev = M.net(new, qty) - fee, guess = true, hours = hours })
        end
    end
    -- The least a new post must bring over waiting (setting relistGain), when both are known.
    local gain = M.relistGain(F.db.settings, M.net(price, 1), qty)
    local wait, repost = plan.wait, plan.undercut
    if gain > 0 and wait.ev and repost.ev and not repost.guess and repost.ev - wait.ev < gain then
        repost.blocked, plan.gain = "gain", gain
    end
    -- Buy out the cheaper units: yours is first again, theirs follow at your price for a day.
    local budget = F.Deals.budget()
    if ahead > 0 and ahead <= T.BUYOUT_UNITS and buyCost <= budget then
        if known then
            local mine = soldUnderFire(d, ownAhead, qty, left, c, rivalQty)
            local resell = depositFor(ahead, price)
            local theirs = soldUnderFire(d, ownAhead + qty, ahead, 24, c, rivalQty)
            add({
                id = "buyout",
                cost = buyCost,
                units = ahead,
                p = T.saleChances(d.sold, d.hours, left)(ownAhead + qty),
                ev = value(mine, qty, price, deposit) + value(theirs, ahead, price, resell) - resell - buyCost,
            })
        else
            add({ id = "buyout", cost = buyCost, units = ahead, unknown = true })
        end
    else
        add({ id = "buyout", blocked = ahead > T.BUYOUT_UNITS and "many" or "money", cost = buyCost, units = ahead })
    end
    -- Raise: clear the shelf below a higher target, then post everything at the target.
    if known then
        local cap = M.saleCap(h)
        local target = wall and U.below(wall) or nil
        if cap then
            target = target and math.min(target, cap) or cap
        end
        if target and target > price then
            local units, cost = 0, 0
            for _, r in ipairs(rows) do
                if r.unit < target then
                    units = units + (r.qty or 1)
                    cost = cost + r.unit * (r.qty or 1)
                end
            end
            if units > T.BUYOUT_UNITS or cost > budget then
                add({
                    id = "raise",
                    blocked = units > T.BUYOUT_UNITS and "many" or "money",
                    cost = cost,
                    units = units,
                    target = target,
                })
            else
                local lot = qty + units
                local d3 = demandAt(target) or { sold = 0, hours = d.hours }
                local all = depositFor(lot, target)
                local ownTarget = ownBelow(target)
                local sold = soldUnderFire(d3, ownTarget, lot, 24, c, rivalQty)
                add({
                    id = "raise",
                    cost = cost,
                    units = units,
                    target = target,
                    expect = sold,
                    p = T.saleChances(d3.sold, d3.hours, 24)(ownTarget + lot),
                    ev = value(sold, lot, target, all) - all - fee - cost,
                })
            end
        end
    end
    -- Vendor: cancel now and sell to a merchant.
    if vendor > 0 then
        add({ id = "vendor", ev = vendor * qty - fee })
    end
    local best
    for _, o in ipairs(plan.options) do
        if o.ev and not o.blocked and (not best or o.ev > best.ev) then
            best = o
        end
    end
    -- Without measured sales waiting is not priced: it stays the advice unless a merchant is.
    if not known and best and best.id ~= "vendor" then
        best = plan.wait
    end
    plan.best = best or plan.wait
    plan.verdict = plan.best.id
    plan.war = M.priceWar(h, clock(), plan.rounds) ~= nil
    plan.net = plan.best.ev or 0
    return plan
end

-- Plans of every undercut auction: those where acting pays most first. An auction whose buy-out is
-- running is marked (plan.ordering) rather than dropped: it is no longer an undercut to answer, but
-- the row must stay so its own "buy out" can carry the order on (buying the next unit). The mark
-- goes for good once the order ends: T.fightOrderActive clears the job, or T.fightOrderDone says
-- the buy-out was carried out and the position is no longer that undercut.
local ORDER = { undercut = 1, raise = 2, buyout = 3, vendor = 4, wait = 5 }
function T.fightPlans()
    local out = {}
    local job = T.fightOrderActive()
    for _, a in ipairs(T.owned or {}) do
        local plan = not cancelSent(a.auctionID) and T.fightPlan(a)
        if plan then
            plan.ordering = job ~= nil and job.auctionID == a.auctionID
            out[#out + 1] = plan
        end
    end
    table.sort(out, function(x, y)
        if ORDER[x.verdict] ~= ORDER[y.verdict] then
            return ORDER[x.verdict] < ORDER[y.verdict]
        end
        if x.net ~= y.net then
            return x.net > y.net
        end
        return x.auction.auctionID < y.auction.auctionID
    end)
    return out
end

-- T.waiting: the undercut auctions left as they are (Wait, or a buy-out that ended), by auction ID,
-- with the cheapest price they were left at. Another price asks for an answer again.

-- A pending direct buyout stays in this tab until all requested units are purchased.
function T.fightOrderActive()
    local job = T.fightOrder
    if job and not F.Shopping.orderEntry(job.key) then
        -- The order is done (its units bought): Answer next leaves the auction until its prices
        -- change, and a check of the item is sent so the row shows what is left after the buy,
        -- not the lots just bought. The row says "bought", not "wait": the player did not choose
        -- to wait, and every button stays usable on it.
        T.waiting = T.waiting or {}
        T.waiting[job.auctionID] = job.cheapest
        T.waitWhy = T.waitWhy or {}
        T.waitWhy[job.auctionID] = "bought"
        T.fightOrder = nil
        F.Log.trace(
            "fight.done",
            "%s auction %s: order ended, checked again",
            tostring(job.key),
            tostring(job.auctionID)
        )
        T.checkPrice(job.key)
        job = nil
    end
    return job
end

-- Auctions worth answering (Answer next). `plans`: T.fightPlans() when the caller has them already
-- (each plan prices every option: building them twice per page refresh doubled its cost). An auction
-- whose buy-out runs is not counted: its decision is taken, and Answer next carries that order on
-- itself (the job counts as the one answerable thing).
function T.fightCount(plans)
    local job = T.fightOrderActive()
    local n = job and 1 or 0
    for _, plan in ipairs(plans or T.fightPlans()) do
        local waited = T.waiting and T.waiting[plan.auction.auctionID] == plan.cheapest
        if
            plan.verdict ~= "wait"
            and not waited
            and not plan.ordering
            and not (job and job.auctionID == plan.auction.auctionID)
            and plan[plan.verdict]
            and not plan[plan.verdict].blocked
        then
            n = n + 1
        end
    end
    return n
end

-- The red count at Selling: the undercut auctions whose advice still waits for the player's answer,
-- the same ones Answer next goes through. Advice to wait needs no answer, so it is not counted (the
-- badge counted auctions advised to wait too). Planning walks the sale model for every
-- auction, so the count is kept for T.ANSWER_KEEP seconds; the Undercuts page, which plans anyway,
-- passes its plans and refreshes it.
T.ANSWER_KEEP = 2
function T.unanswered(plans)
    local now = clock()
    local kept = T.answerCount
    if not plans and kept and now - kept.at < T.ANSWER_KEEP and now >= kept.at then
        return kept.n
    end
    local n = T.fightCount(plans)
    T.answerCount = { n = n, at = now }
    return n
end

function T.fightOrderReady()
    local job = T.fightOrderActive()
    if not job then
        return false
    end
    if T.op and T.op.key == job.key and T.op.order and T.op.state == "quoted" then
        return true
    end
    local deal = F.Deals.forPurchase(job.key, "shop")
    return deal and deal.order and T.readyToBuy(deal)
end

-- Whether a click on the running order's button does something: buys when its check is ready, or
-- sends the check again when the last one ended without a lot to buy (no answer, the lots gone).
-- The button stayed disabled for good after such a check: nothing was pending, nothing ready.
function T.fightOrderClickable()
    local job = T.fightOrderActive()
    if not job then
        return false
    end
    return T.fightOrderReady() or not T.busy() and not F.Deals.pending(job.key) and T.wayReady()
end

function T.fightOrderClick()
    local job = T.fightOrderActive()
    if not job then
        return false, "nothing_to_fight"
    end
    if T.op and T.op.key == job.key and T.op.order and T.op.state == "quoted" then
        local ok, why = T.confirmClick()
        return ok, why or "confirm"
    end
    if not T.fightOrderReady() then
        if not T.busy() and not F.Deals.pending(job.key) then
            F.Log.trace("fight.recheck", "%s auction %s", tostring(job.key), tostring(job.auctionID))
            F.Deals.verify(job.key)
        end
        return false, "run_checking"
    end
    return T.buy(job.key, "shop")
end

local function startFightOrder(plan, target, units)
    if not F.Shopping.order(plan.key, U.below(target), units, U.linkName(plan.auction.link), target) then
        return false
    end
    T.fightOrder = { key = plan.key, auctionID = plan.auction.auctionID, cheapest = plan.cheapest }
    F.Deals.verify(plan.key)
    F.Engine.changed()
    return true, "run_checking"
end

local function remember(key)
    local list = fights()[key]
    list = type(list) == "table" and list or {}
    local now = clock()
    for i = #list, 1, -1 do
        if now - list[i] > 86400 then
            table.remove(list, i)
        end
    end
    list[#list + 1] = now
    fights()[key] = list
end

-- Carries out an option of a plan. undercut: cancels (the item comes back by mail and is posted
-- again from My items, one step below the cheaper seller). vendor: cancels and marks the item for
-- the merchant's Sell all. buyout: puts the cheaper units on the shopping list (up to one step
-- below your price) and checks them: they are bought from Shopping list, Deals from the list.
-- raise: puts every lot below the target on the shopping list and cancels the auction.
-- wait: nothing changes; the auction is left out of Answer next until the prices change.
function T.fight(plan, id)
    id = id or plan.verdict
    local o = plan[id]
    if not o or o.blocked then
        return false
    end
    F.Log.trace("fight.click", "%s auction %s: %s", tostring(plan.key), tostring(plan.auction.auctionID), id)
    if id == "wait" then
        T.waiting = T.waiting or {}
        T.waiting[plan.auction.auctionID] = plan.cheapest
        T.waitWhy = T.waitWhy or {}
        T.waitWhy[plan.auction.auctionID] = nil
        F.Engine.changed()
        return true
    end
    if id == "buyout" then
        local job = T.fightOrderActive()
        if job and job.key == plan.key then
            return T.fightOrderClick()
        end
        if T.busy() then
            return false, "buy_busy"
        end
        return startFightOrder(plan, plan.auction.price or 0, o.units)
    end
    if id == "raise" then
        -- The order is checked before the cancel: a refused order (a target with no price below it,
        -- no units left) after the cancel lost the auction and its deposit and bought nothing.
        local item = U.parseKey(plan.key)
        local max = U.finite(o.target) and U.below(o.target)
        if not (item and U.finite(max) and max > 0 and U.finite(o.units) and o.units >= 1) then
            return false, "nothing_to_fight"
        end
        local sent, why = T.cancelClick(plan.auction)
        if not sent then
            return false, why or "post_busy"
        end
        remember(plan.key)
        return startFightOrder(plan, o.target, o.units)
    end
    local sent, why = T.cancelClick(plan.auction)
    if not sent then
        return false, why
    end
    remember(plan.key)
    if id == "vendor" then
        F.db.toVendor = type(F.db.toVendor) == "table" and F.db.toVendor or {}
        F.db.toVendor[plan.key] = clock()
        local reposts = char().reposts
        if type(reposts) == "table" then
            reposts[plan.key] = nil -- it goes to a merchant, not back on sale
        end
    end
    return true
end

-- One click: the next actionable auction plan is answered, including buyout, raise and vendor.
function T.fightNext()
    if T.fightOrderActive() then
        return T.fightOrderClick()
    end
    local plans = U.inOrder(T.fightPlans(), shownOrder("undercuts"), function(plan)
        return plan.auction.auctionID
    end)
    for _, plan in ipairs(plans) do
        local waited = T.waiting and T.waiting[plan.auction.auctionID] == plan.cheapest
        if
            plan.verdict ~= "wait"
            and not waited
            and not plan.ordering -- its buy-out already runs: not another undercut to answer
            and plan[plan.verdict]
            and not plan[plan.verdict].blocked
        then
            local ok, why = T.fight(plan)
            return ok, why or (ok and (plan.verdict == "wait" and "fight_wait" or "cancelled") or "post_busy")
        end
    end
    return false, "nothing_to_fight"
end

-- After a full scan: a line in the chat when auctions of the player are worth answering.
function T.afterScan()
    T.noticeUndercuts()
    local n = T.fightCount()
    if n > 0 and n ~= T.toldFights then
        local L = F.Locale.text
        F.Log.add(
            "trade",
            string.format(L("%d of your auctions were undercut and are worth answering: Selling, Undercuts."), n)
        )
    end
    T.toldFights = n
end

-- Purchases for personal use are excluded even when held for more than three days.
local function staleStock(p, lastSale, now)
    return p
            and p.mode ~= "shop"
            and p.mode ~= "disenchant"
            and F.Data.stockLeft(p) > 0
            and p.since
            and now - p.since > 3 * 86400
            and (not lastSale or now - lastSale > 3 * 86400)
        or false
end

-- The price view only needs the footer, without the lifetime trade history.
function T.staleCount()
    local c, now, n = char(), clock(), 0
    for key, p in pairs(c.positions) do
        local s = c.stats[key]
        if staleStock(p, s and s.lastSale, now) then
            n = n + 1
        end
    end
    return n
end

-- Whether By item has nothing to tell of `key`: none of it sold, and the player removed what was left.
function T.statCleared(c, key)
    local s, p = c.stats and c.stats[key], c.positions and c.positions[key]
    return F.Advisor.stockHidden(p) and (s and s.sold or 0) <= 0
end

-- Statistics per item: totals, stock and how long it has been held.
function T.itemStats(character)
    local c = character or char()
    local out, now = {}, clock()
    for key, s in pairs(c.stats or {}) do
        if not T.statCleared(c, key) then
            local p = c.positions and c.positions[key]
            local unitsBought, sold, days = s.bought or 0, s.sold or 0, s.days or 0
            local left, leftCost = F.Data.stockLeft(p)
            out[#out + 1] = {
                key = key,
                name = savedName(s.name, key),
                bought = unitsBought,
                sold = sold,
                profit = s.profit or 0,
                rate = not character and T.rate(s.name) or nil,
                avgDays = sold > 0 and days / sold or nil,
                -- Days to sell only for units bought through Forever Flip (their purchase time is known).
                days = sold > 0 and unitsBought > 0 and days > 0 and days / sold or nil,
                stock = left,
                stockCost = leftCost,
                held = p and p.since and (now - p.since) / 86400 or nil,
                lastSale = s.lastSale,
                stale = staleStock(p, s.lastSale, now),
            }
        end
    end
    for key, p in pairs(c.positions or {}) do
        if not (c.stats and c.stats[key]) and not T.statCleared(c, key) then
            local left, leftCost = F.Data.stockLeft(p)
            out[#out + 1] = {
                key = key,
                name = savedName(p.name, key),
                bought = p.qty,
                sold = 0,
                profit = 0,
                stock = left,
                stockCost = leftCost,
                held = p.since and (now - p.since) / 86400 or nil,
                stale = staleStock(p, nil, now),
            }
        end
    end
    table.sort(out, function(a, b)
        if a.stale ~= b.stale then
            return a.stale
        end
        if a.profit ~= b.profit then
            return a.profit > b.profit
        end
        return a.key < b.key
    end)
    return out
end

-- An item the anti-undercut sent to a merchant (T.fight "vendor") joins Sell all for
-- T.VENDOR_MARK_DAYS: time for the cancelled auction's units to come back by mail and reach a
-- merchant. The mark ends sooner when the item leaves another way (sold by hand, posted again): a
-- mark kept for good sold later stock of the item, bought for resale, at the merchant's price.
T.VENDOR_MARK_DAYS = 3
local function vendorMarked(key)
    local marks = type(F.db.toVendor) == "table" and F.db.toVendor or nil
    local at = marks and marks[key]
    if not at then
        return false
    end
    if U.finite(at) and clock() - at <= T.VENDOR_MARK_DAYS * 86400 then
        return true
    end
    marks[key] = nil -- too old: the item is judged like any other again
    return false
end

-- Everything to sell at a merchant, stack by stack: vendor-deal stock (never at a loss), and every
-- bag item whose Best is "vendor" (Selling page: a merchant pays at least what the auction house
-- leaves), resale stock included: once its resale no longer pays, the merchant is the better way
-- and the sale closes the position. Left out: hidden items, and vendor-deal
-- stock a merchant would pay less for than it cost. { bag, slot, key, id, count, price, link },
-- dearest first.
--
-- T.vendorRefusedCount is how many stacks the last call left out because a merchant was seen to
-- refuse them (the item data prices them all the same), counted from that call's own bag read: the
-- Merchant tab tells them apart from the ones left out for another reason (hidden, a
-- bound piece), and asking for the count costs no second read of every bag. T.vendorRefusedNames has
-- each such item once.
T.vendorRefusedCount, T.vendorRefusedNames = 0, {}

-- Whether this stack is the profession tool to keep: the first one met of each tool, unless it was
-- bought to resell or the player chose a route for it. `kept` is one walk's own table.
function T.keepsTool(key, id, kept)
    if kept[key] or not F.AH.isTool(id) or T.routeChoice(key) then
        return false
    end
    local p = char().positions[key]
    if p and (p.qty or 0) > 0 then
        return false
    end
    kept[key] = true
    return true
end

local function saleRow(b, price)
    return {
        bag = b.bag,
        slot = b.slot,
        loc = b.loc,
        key = b.key,
        id = b.id,
        count = b.count,
        link = b.link,
        guid = b.guid,
        price = price * b.count,
    }
end

local function dearestFirst(a, b)
    if a.price ~= b.price then
        return a.price > b.price
    end
    return a.key < b.key
end

-- `again`: only the bags or the money moved since the last list, so the way to sell found for an item
-- stands while its number does. Worked out anew for every item, 45 stacks took most of the frame at
-- each unit bought.
local WAYS_KEPT = 60
local vendorWays = { at = 0, whole = {}, loose = {} }
function T.vendorSellList(items, again)
    local c, tools = char(), {}
    local age = clock() - vendorWays.at
    if not again or age < 0 or age > WAYS_KEPT then
        vendorWays = { at = clock(), whole = {}, loose = {} }
    end
    items = items or F.AH.merchantItems()
    -- Vendor-deal stock is the units bought: the smallest stacks of the item that hold them (bought
    -- units merged into a stack of looted ones cannot be told apart). The item's other stacks are
    -- judged like any bag item: else farmed units worth more at the auction house went too.
    local smallest, stock, held = {}, {}, {}
    for i, b in ipairs(items) do
        smallest[i] = b
    end
    table.sort(smallest, function(a, b)
        if a.count ~= b.count then
            return a.count < b.count
        end
        if a.bag ~= b.bag then
            return a.bag < b.bag
        end
        return a.slot < b.slot
    end)
    for _, b in ipairs(smallest) do
        local p = c.positions[b.key]
        if p and p.qty > 0 and p.mode == "vendor" and (held[b.key] or 0) < p.qty then
            held[b.key], stock[b] = (held[b.key] or 0) + b.count, true
        end
    end
    local out, refused, names, told = {}, 0, {}, {}
    local counts, slice, spare = bagCounts(items), {}, {}
    local function toVendor(b, loose)
        local cache = loose and vendorWays.loose or vendorWays.whole
        local kept, count = cache[b.key], counts[b.key]
        if not kept or kept.count ~= count then
            local name, _, q = T.sellWay(b.key, b.id, count, slice, loose)
            kept = { count = count, vendor = T.unitsFor("vendor", name, q, count) }
            cache[b.key] = kept
        end
        -- A stack goes whole, so one that would take units a recipe needs stays.
        local left = (spare[kept] or kept.vendor) - b.count
        if left >= 0 then
            spare[kept] = left
        end
        return left >= 0
    end
    for _, b in ipairs(items) do
        local price = F.AH.vendorPrice(b.id, true)
        -- The item data prices some items a merchant refuses (poisons): left off the list rather
        -- than offered and refused, and counted so the page can say why they are missing.
        local takes = price and price > 0 and F.AH.accepts(b)
        if
            takes
            and not T.hidden(b.key)
            and not b.locked
            and not F.Transfer.carrying(b.key)
            and T.routeChoice(b.key) ~= "auction"
        then
            local p = c.positions[b.key]
            local eligible
            if stock[b] then
                eligible = price * p.qty >= p.cost and toVendor(b)
            elseif p and p.mode == "shop" then
                eligible = false
            elseif p and p.mode == "disenchant" then
                eligible = not b.bound and T.routeChoice(b.key) == "vendor"
            else
                -- An item both routes pay for waits for the player's choice (T.sellWay). A bound
                -- item stays, unless a merchant is all it is good for (AH.vendorJunk: read cards).
                eligible = F.AH.vendorJunk(b.id)
                    or not b.bound
                        and (vendorMarked(b.key) or not T.keepsTool(b.key, b.id, tools) and toVendor(
                            b,
                            p and p.mode == "vendor"
                        ))
            end
            if eligible and (stock[b] or T.routeChoice(b.key) == "vendor" or not F.AH.unopened(b)) then
                out[#out + 1] = saleRow(b, price)
            end
        elseif not F.AH.accepts(b) and (F.AH.clientVendorPrice(b.id) or 0) > 0 then
            -- Priced by the item data, but a merchant was seen to refuse it: the one case the page
            -- explains (a hidden item needs no line).
            refused = refused + 1
            local name = U.linkName(b.link) or U.itemInfo(b.id)
            if name and not told[name] then
                told[name], names[#names + 1] = true, name
            end
        end
    end
    table.sort(out, dearestFirst)
    T.vendorRefusedCount, T.vendorRefusedNames = refused, names
    return out
end

-- Every grey item in the bags, as the Sell All Junk button of the game's merchant window takes them:
-- that button went out of sight with the game's window. Left in the bags: what the player keeps or
-- sends to the auction house, and stock bought for another use than a merchant.
function T.junkList(items)
    local c, out = char(), {}
    for _, b in ipairs(items or F.AH.merchantItems()) do
        if (b.quality or select(3, U.itemInfo(b.link or b.id))) == 0 and not b.locked and not b.hasNoValue then
            local price = F.AH.vendorPrice(b.id, true)
            local p = c.positions[b.key]
            if
                price
                and price > 0
                and F.AH.accepts(b)
                and not T.hidden(b.key)
                and not F.Transfer.carrying(b.key)
                and T.routeChoice(b.key) ~= "auction"
                and not (p and p.qty > 0 and p.mode ~= "vendor")
            then
                out[#out + 1] = saleRow(b, price)
            end
        end
    end
    table.sort(out, dearestFirst)
    return out
end

-- Equipment in the bags the class can never use (AH.unusableGear), to sell to a merchant: bound
-- pieces, and pieces the auction house would not pay more for. Hidden items and resale stock stay.
-- { bag, slot, key, id, count, price, link }, dearest first. Second, the pieces whose materials bring
-- more than the merchant (`disenchant`), for a character who can disenchant them.
function T.unusableGearList()
    local c = char()
    local out, better = {}, {}
    if not F.Compat.caps.container then
        return out, better
    end
    for bag = 0, 4 do
        for slot = 1, F.Compat.bagSlots(bag) do
            local info = F.Compat.bagItem(bag, slot)
            local id = info and info.itemID
            if
                id
                and not info.isLocked
                and F.AH.unusableGear(id, info.hyperlink, ItemLocation and ItemLocation:CreateFromBagAndSlot(bag, slot))
            then
                local key = F.AH.keyFor(id, info.hyperlink)
                local p = key and c.positions[key]
                local price = F.AH.vendorPrice(id, true)
                local auction = not info.isBound and key and (T.routeChoice(key) or T.bestWay(key, id)) == "auction"
                if
                    price
                    and price > 0
                    and not auction
                    and not (key and T.hidden(key))
                    and not (p and p.qty > 0 and p.mode ~= "vendor")
                then
                    local count = info.stackCount or 1
                    local disenchant = F.Disenchant.beats(id, price)
                    local list = disenchant and better or out
                    list[#list + 1] = {
                        bag = bag,
                        slot = slot,
                        disenchant = disenchant,
                        loc = ItemLocation and ItemLocation:CreateFromBagAndSlot(bag, slot),
                        key = key or ("i:" .. id),
                        id = id,
                        count = count,
                        link = info.hyperlink,
                        guid = info.itemGUID,
                        price = price * count,
                    }
                end
            end
        end
    end
    table.sort(out, function(a, b)
        return a.price > b.price
    end)
    return out, better
end

-- Sells a whole list (Sell all: T.vendorSellList; gear the class cannot use: T.unusableGearList; grey
-- items: T.junkList) to the open merchant, in paced batches. Selling every stack in one frame lost part of them: the
-- server took 17 of 24 (seen in game), the rest stayed in the bags and was booked as sold anyway.
-- Now T.VENDOR_BATCH stacks go every T.VENDOR_GAP seconds (T.stepVendor). Each sent stack is a
-- merchant transaction (Merchant.track): sold once it left its bag slot, and still there after
-- T.VENDOR_WAIT seconds it is sent again (up to 3 tries). Returns the stacks and money of the whole list; the chat line with what
-- really sold comes at the end.
T.VENDOR_BATCH = 6
T.VENDOR_GAP = 0.3
T.VENDOR_WAIT = 2

local function preciseNow()
    return GetTime and GetTime() or clock()
end

-- Item ID and quantity alone do not identify a stack.  A replacement with the same ID and count
-- must never be sold or booked as the queued item.  Hyperlinks distinguish gear suffixes and the
-- client item GUID closes the same-link case where it is available.
local function slotHolds(v)
    local info = F.Compat.bagItem(v.bag, v.slot)
    if not info or info.itemID ~= v.id or (info.stackCount or 1) ~= v.count then
        return false
    end
    if v.link and info.hyperlink and v.link ~= info.hyperlink then
        return false
    end
    if v.guid then
        return F.Compat.currentGuid(v.bag, v.slot, info, v.loc) == v.guid
    end
    return true
end

-- A stack that left its slot: booked (stock as its sale, the buyback entry only matched). A stack
-- can hold more units than the stock (looted ones merged into it): only the stock's units are its
-- sale, at the stack's price each, as with a sale by hand (T.onVendorSale).
local function bookVendorSale(job, v)
    local c = char()
    job.sold, job.money = job.sold + 1, job.money + v.price
    if type(F.db.toVendor) == "table" then
        F.db.toVendor[v.key] = nil -- marked by the anti-undercut: sold now
    end
    local p = c.positions[v.key]
    if p and p.qty > 0 then
        local name, qty = savedName(p.name, v.key), math.min(v.count, p.qty)
        local amount = math.floor(v.price * qty / v.count)
        local cost = F.Data.sale(c, v.key, name, qty, amount, clock())
        F.Data.log(c, {
            at = clock(),
            kind = "vendor",
            key = v.key,
            name = name,
            qty = qty,
            amount = amount,
            profit = amount - cost,
        })
    end
end

local SOLD = {
    all = "sold %d stacks to the vendor for %s",
    gear = "sold %d pieces of gear you cannot use for %s",
    junk = "sold %d stacks of junk for %s",
}
local function finishVendorJob(job)
    T.vendorJob = nil
    if job.sold > 0 then
        F.Log.add("trade", string.format(F.Locale.text(SOLD[job.what]), job.sold, U.money(job.money)))
    end
    if job.failed > 0 then
        local text = "%d stacks did not sell: the merchant did not take them"
        if job.refused then
            text = "%d stacks did not sell: the merchant does not buy them, so they are no vendor deals"
        end
        F.Log.add("trade", string.format(F.Locale.text(text), job.failed))
    end
    F.Engine.changed()
end

-- Nothing more of the sale is sent. A stack queued to be sent again after a try may have gone
-- meanwhile (the answer to its try came late): booked as sold; else the merchant watch stops
-- expecting it.
local function dropQueue(job)
    for _, v in ipairs(job.queue) do
        if v.expected and not slotHolds(v) then
            bookVendorSale(job, v)
        elseif v.expected then
            F.Merchant.cancelExpectedSale(v.id, v.count)
        end
    end
    job.queue = {}
end

-- One sent stack as a merchant transaction: booked once it left its slot; not taken in time, it
-- is sent again (up to 3 tries) or counted as not sold; the merchant closed, it stays unsold.
local function sendStack(job, v)
    job.out = job.out + 1
    F.Compat.useBagItem(v.bag, v.slot)
    F.Merchant.track({
        kind = "sell",
        qty = 1,
        wait = T.VENDOR_WAIT,
        seen = function()
            return slotHolds(v) and 0 or 1
        end,
        onDone = function()
            job.out = job.out - 1
            bookVendorSale(job, v)
        end,
        onGiveUp = function(_, closing)
            job.out = job.out - 1
            if not closing and v.tries < 3 then
                table.insert(job.queue, 1, v) -- not taken: sent again
                return
            end
            F.Merchant.cancelExpectedSale(v.id, v.count)
            if not closing then
                job.failed = job.failed + 1
                -- Three tries over a stack the merchant never took: it does not buy the item. Its
                -- deals go with it, so it is not bought again for a merchant that refuses it.
                -- Only while the merchant is open: a sale cut short by the window closing or by a
                -- throttled UseContainerItem says nothing about what the merchant buys, and a wrong
                -- verdict would keep a good item off the list until /ff refused clear.
                if MerchantFrame and MerchantFrame:IsShown() and slotHolds(v) then
                    F.AH.noteRefused(v.id)
                    job.refused = true
                end
            end
        end,
    })
end

-- One step of a vendor sale (every frame, from T.step): sent stacks are settled (Merchant.settle),
-- and the next batch goes once the gap has passed.
function T.stepVendor()
    local job = T.vendorJob
    if not job then
        return
    end
    if not MerchantFrame or not MerchantFrame:IsShown() then
        -- The merchant was closed: what left the bags is booked, the rest stays unsold.
        F.Merchant.settle(true)
        dropQueue(job)
        finishVendorJob(job)
        return
    end
    F.Merchant.settle()
    local t = preciseNow()
    if #job.queue > 0 and t - (job.last or -10) >= T.VENDOR_GAP then
        job.last = t
        for _ = 1, T.VENDOR_BATCH do
            local v = table.remove(job.queue, 1)
            if not v then
                break
            end
            if slotHolds(v) then
                v.tries = (v.tries or 0) + 1
                if not v.expected then
                    F.Merchant.expectSale(v.id, v.count)
                    v.expected = true
                end
                sendStack(job, v)
            elseif v.expected then
                -- Queued again after a try, whose answer came late: it was sold after all (the
                -- merchant watch counts it as this sale, Merchant.expectSale).
                bookVendorSale(job, v)
            end
        end
    end
    if #job.queue == 0 and job.out == 0 then
        finishVendorJob(job)
    end
end

-- `listOf` makes the list, only once the merchant is open and no other sale is under way.
local function startVendorJob(listOf, what)
    if not MerchantFrame or not MerchantFrame:IsShown() or T.vendorJob then
        return 0, 0
    end
    local list = listOf()
    if #list == 0 then
        return 0, 0
    end
    local money, stacks = 0, #list
    for _, v in ipairs(list) do
        money = money + v.price
    end
    T.vendorJob = { queue = list, out = 0, sold = 0, money = 0, failed = 0, what = what }
    T.stepVendor() -- the first batch goes with the click
    F.Engine.changed()
    return stacks, money
end

function T.sellAllToVendor()
    return startVendorJob(T.vendorSellList, "all")
end

-- Gear I can't use goes the same paced way: sold in one frame, it ran the loop that lost part of
-- Sell all, and the chat said all of it sold.
function T.sellUnusableGear()
    return startVendorJob(T.unusableGearList, "gear")
end

function T.sellJunk()
    return startVendorJob(T.junkList, "junk")
end

-- Stop (Deals.stopAll): nothing more is sent; the stacks already sent are booked by the next steps.
function T.stopVendor()
    local job = T.vendorJob
    if not job then
        return
    end
    dropQueue(job)
    if job.out == 0 then
        finishVendorJob(job)
    end
end

-- True while a vendor sale is under way (Sell all, Sell junk and Gear I can't use wait).
function T.sellingToVendor()
    return T.vendorJob ~= nil
end

-- Summary for the journal: the last `days` days, today included. From the daily totals, as
-- Analytics: the journal keeps its last 500 entries only, and posts alone fill it in a busy day.
function T.summary(days, character)
    local c = character or char()
    local today = math.floor(clock() / 86400)
    local s = { spent = 0, earned = 0, profit = 0, sales = 0, buys = 0 }
    local daily = character and F.Data.readDaily(c) or F.Data.daily(c)
    for day = today - (days or 7) + 1, today do
        local d = daily[day]
        if d then
            s.spent, s.buys = s.spent + (d.spent or 0), s.buys + (d.buys or 0)
            s.earned, s.sales = s.earned + (d.earned or 0), s.sales + (d.sales or 0)
            s.profit = s.profit + (d.profit or 0)
        end
    end
    local held = 0
    for _, p in pairs(c.positions or {}) do
        local _, cost = F.Data.stockLeft(p)
        held = held + cost
    end
    s.held = held
    return s
end
