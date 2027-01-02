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

-- Why the purchase may not go on, or nil. The check of a deal worked its units out from the gold, the stock and
-- the bags of that moment, and all three can change before the click and again before the confirmation. An
-- order has a quantity of the player's own, and a deal for a merchant or for disenchanting has no item limit.
local function outgrown(d, qty, cost)
    local D = F.Deals
    local route = d.route or D.routeOf(d)
    if (route == "flip" or route == "median") and cost > D.itemRoom(d.key) then
        return "spend_limit"
    elseif route == "median" and cost > D.medianRoom(d.key) then
        return "spend_limit"
    elseif d.id and not d.order and F.Market.check(F.db.settings, "carryLimit") then
        local room = T.carryRoom(d.id, d.key)
        if room and qty > room then
            return "carry_limit"
        end
    end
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

-- Whether Buy is shown pressable, as T.wayShown is for Cancel and Bid. The sniper and the automatic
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
-- sniper) turn the throttle off and on every half second, and Cancel and Bid blinked with
-- it. Their clicks go through T.wayFree, which makes the background work rest: such a button stays
-- on while only background work holds the way. A search the player asked for turns it off until it is over:
-- gear is read version by version, the way is free for one frame between two of them, and Post flashed there.
function T.wayShown()
    if not F.AH.isOpen() or F.AH.restricted() or T.busy() or T.postingNow() or F.Deals.asking() then
        return false
    end
    return T.wayReady(true) or not F.Deals.foreground()
end

-- Whether Post is shown pressable: a click on it would go through now. A refused one had to be pressed
-- again, right after the price check of the selected item most of all. It stays on only beside searches
-- that go on by themselves (D.resting), or it would blink with each of them.
function T.postShown()
    if not T.wayShown() then
        return false
    end
    return not F.Deals.searching() and not F.Sniper.inFlight() and F.AH.available() or not F.Deals.resting()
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
    -- A resale keeps to One item's limit, a market reset to its own limits as well (a day's spending, a
    -- share of the money on hand): the units are worked out again from what is left of them.
    local over = outgrown(deal, one and 1 or deal.kind == "commodity" and deal.qty or 1, cost)
    if over then
        if not deal.browseOrder then
            F.Deals.verify(deal.key)
        end
        return false, over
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
        scope = F.Engine.scope(),
        visit = F.Engine.visit,
    }
    -- An earlier purchase reported as not gone through can still be answered before this one, unless this is
    -- the same lot again.
    local last = T.noReply
    local lot1 = deal.kind ~= "commodity" and deal.lots and deal.lots[1]
    if last and clock() - last.at <= T.LATE_WATCH and not (lot1 and lot1.auctionID == last.op.auctionID) then
        op.before = last.op
    end
    if deal.kind == "commodity" then
        op.shopMin, op.one = deal.shopMin, one
        op.sellerLots = deal.sellerLots
        op.state, op.qty, op.cost, op.estimate = "quote", deal.qty, deal.cost, deal.cost
        op.maxUnit = deal.maxUnit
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
        -- The answer can come before the call returns: the operation is set first.
        T.op = op
        if not pcall(F.AH.buyItem, firstLot.auctionID, firstLot.unit) then
            if T.op == op then
                T.op = nil
            end
            return false, "error"
        end
    end
    -- Money leaving the wallet from now on may be this purchase: an earlier one reported as not gone
    -- through is no longer watched for (T.onMoney).
    T.late = nil
    F.Engine.changed()
    return true
end

-- A purchase that did not go through: its item is read again. The order of Undercuts reads it itself, to know
-- when nothing is left to buy.
local function readAgain(op)
    if op.order and T.fightOrder and T.fightOrder.key == op.key then
        T.checkOrder()
    elseif not op.browseOrder then
        F.Deals.verify(op.key)
    end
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
        -- A key can confirm before the page draws a dearer price: it waits like a double click (T.confirm).
        op.raised = op.state == "quoted" and total > op.cost or nil
        op.state, op.cost, op.at = "quoted", total, clock()
        op.quotedAt = GetTime and GetTime() or nil
        F.Engine.notify("quote_ready")
    else
        F.Engine.try("AH.cancelQuote", F.AH.cancelQuote)
        T.op = nil
        op.result = "price_changed"
        F.Engine.notify(op.result)
        readAgain(op)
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
        readAgain(op)
        F.Engine.changed()
    end
end

-- Returns true, or false and the message it showed (a caller passing on its own would replace it).
function T.confirm()
    local op = T.op
    if not op or op.state ~= "quoted" then
        return false
    end
    if op.raised and T.confirmTooSoon() then
        return false, "quote_ready"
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
    elseif T.overLimit(op.cost) or op.route ~= "vendor" and op.cost > F.Deals.budget() then
        why = "spend_limit"
    else
        why = outgrown(op, op.qty, op.cost)
    end
    if not why and (not F.AH.isOpen() or F.AH.restricted()) then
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
    -- The answer can come before the call returns.
    op.state, op.at = "awaiting", clock()
    if not pcall(F.AH.confirm, op.id, op.qty) then
        op.state = "quoted"
        F.Engine.notify("error")
        return false, "error"
    end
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

-- Buy run: every deal of a page bought click after click (the Buy first button of T.RUN_PAGES). The game
-- takes a purchase only from a click, and an item auction only right after a search of that item:
-- so the run checks one deal at a time, just before the click that buys it, and the next lot of
-- the same item is bought without a new search. Check all and the sniper rest meanwhile, so
-- nothing else takes the way to the server. A deal that can no longer be bought is skipped.
-- T.run = { route = its page, key = deal being bought, skipped = { [key] = true }, bought = lots, clicked = time }
T.RUN_PAGES = { vendor = true, disenchant = true }

-- The page a run buys from: that of the run under way, else the one on screen.
local function runRoute()
    local page = T.run and T.run.route or F.Engine.screen().filter
    return T.RUN_PAGES[page] and page or "vendor"
end

-- Score exactly the purchase a click can send. A commodity buys a quantity, while an item
-- result's qty counts separate auctions and only its first auction can be bought per click.
-- What a run click on `d` buys: the quantity and its cost, the lots taken added to `used` when given.
-- Counting and choosing the next click need only the two numbers, so they build no tables.
local function runFigures(d, used)
    if not d or not T.RUN_PAGES[d.mode] or not U.finite(d.exit) or type(d.lots) ~= "table" then
        return 0, 0
    end
    -- A vendor offer the purse covers none of is on the page (listed whole) but not bought, like a piece
    -- over the gold limits.
    if d.short or d.over then
        return 0, 0
    end
    local budget = F.Deals.spendable()
    if d.mode ~= "vendor" then
        budget = math.min(budget, F.Deals.budget()) -- T.buy refuses more
    end
    local qty, cost = 0, 0
    for _, lot in ipairs(d.lots) do
        if not U.finite(lot.unit) or lot.unit <= 0 or lot.unit >= d.exit then
            break
        end
        local take
        if d.kind == "commodity" then
            take = math.min(lot.qty or 1, math.floor((budget - cost) / lot.unit))
        else
            -- A full scan names no auction: the run's check brings its ID before a click buys it.
            take = (lot.auctionID or not d.verified) and lot.unit <= budget and 1 or 0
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
-- filter, the profile's limits or the filters of Settings, Buying hide is never bought.
local function eachRunDeal(fn)
    local page = runRoute()
    local only, allowed, limits = F.Engine.screen().onlyDeals, F.DealAll.buyFilter(page), F.Deals.limitsNow()
    for _, entry in ipairs(F.Deals.list) do
        -- A lot that pays both ways is bought here as the deal of this page (Deals.route).
        local d = F.Deals.route(entry, page)
        if
            d
            and not (T.run and T.run.skipped[d.key])
            and (not only or only[d.key])
            and F.Deals.listsKind(entry, page)
            and (not limits or F.Deals.profileAllows(d, limits))
            and (not allowed or allowed(d))
        then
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

-- `first`: only the purchase of the next click is wanted. The deals go in the order of the page's
-- table as the player sorted it (the screen's runOrder, Engine.screen): Buy first buys the top row that can be bought,
-- never one further down. Deals the table has not shown yet follow, by profit; exact ties use the
-- key so selection stays stable. The run asks for the first one every frame: it is found in one
-- pass, where sorting all of them made 190 KB of garbage a frame with 400 deals.
function T.runTargets(first)
    local order = F.Engine.screen().runOrder or {}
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

-- A run ends by itself when its page is left or no click came for T.RUN_IDLE seconds:
-- it holds Check all and the sniper while it lasts.
T.RUN_IDLE = 60

function T.runStart()
    T.run = { route = runRoute(), skipped = {}, bought = 0, clicked = clock() }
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

local function runLeft()
    local ui = F.Engine.screen()
    return ui.frame and (not ui.shown or ui.section ~= "deals" or ui.filter ~= T.run.route)
end

-- Called every frame: keeps the next deal of the run checked and ready for the next click.
function T.runStep()
    local run = T.run
    if not run then
        return
    end
    if not F.AH.isOpen() or runLeft() or clock() - run.clicked > T.RUN_IDLE then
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
        local done = run.route == "disenchant" and "run_done_disenchant" or "run_done"
        F.Engine.notify(run.bought > 0 and done or "no_deal")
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
    return op ~= nil and T.run ~= nil and op.key == T.run.key and op.route == T.run.route and op.state == "quoted"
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
    if T.run and runLeft() then
        T.run = nil -- the page changed since the last frame: this click is for the run of the new one
    end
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
        and not (T.run and op.key == T.run.key and op.route == T.run.route)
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
    local d = T.run.key and F.Deals.forPurchase(T.run.key, T.run.route)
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
    local ok, why = T.buy(d.key, T.run.route)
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
    local d = T.run.key and F.Deals.forPurchase(T.run.key, T.run.route)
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

-- The visit's spending takes a purchase once: when it is booked, or already while nobody knows whether it went
-- through (keepUnknown), because its money may be gone. A purchase of an earlier visit is not this one's.
local function countSpent(op)
    if not op.spent and op.visit == F.Engine.visit then
        op.spent = true
        F.Engine.spent = (F.Engine.spent or 0) + (op.cost or 0)
    end
end

-- A purchase made for a shopping rule without an item level (U.wholeGear) is stock of the level it bought.
local function stockKey(op)
    return U.wholeGear(op.key) and op.link and F.AH.keyFor(U.keyID(op.key), op.link) or op.key
end

local function bookPurchase(c, op, name, source)
    local key = stockKey(op)
    countSpent(op)
    awaitInvoice(c, name, op.qty)
    F.Data.addPosition(
        c,
        key,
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
        op.link,
        nil,
        op.maxUnit and op.maxUnit * op.qty ~= op.cost or nil
    )
    F.Data.log(c, {
        at = clock(),
        kind = "buy",
        key = key,
        name = name,
        qty = op.qty,
        amount = op.cost,
        mode = op.mode,
        strategy = op.strategy,
        plan = op.plan or false,
        scope = op.scope,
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
    readAgain(op)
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
    countSpent(op)
    c.unknown = c.unknown or {}
    c.unknown[#c.unknown + 1] = {
        at = op.at,
        key = op.key,
        link = U.wholeGear(op.key) and op.link or nil,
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
        rule = op.shoppingRule and F.Shopping.ruleID(op.shoppingRule),
        -- The dearest unit of the order: a letter with a dearer one is another purchase's (T.onBuyerInvoice).
        maxUnit = op.kind == "commodity" and op.maxUnit or nil,
        scope = op.scope,
        visit = op.visit,
        spent = op.spent,
    }
    T.op = nil
    F.Plans.changed() -- its units may be bought already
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
function notices.sold(name, count, auctionID)
    T.ownedDue = 0
    F.Log.sound("sold")
    T.tellSale(name, count, auctionID)
    -- One greeting a year, after the game's own line about the sale.
    if F.db.settings.tellAuctions ~= false and F.Season.firstSale() then
        F.Log.add("trade", F.Locale.text("Merry Christmas. Your first sale of the day."), { chat = true })
    end
end
function notices.expired()
    T.ownedDue = 0
    F.Log.sound("expired")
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
-- True when the line was about an auction.
function T.onChat(msg)
    if U.secret(msg) or type(msg) ~= "string" then
        return
    end
    for _, line in ipairs(CHAT_LINES) do
        local pattern = U.globalPattern(_G[line[1]])
        local text = pattern and msg:match(pattern)
        if text then
            tell("chat", line[2], text)
            return true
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
    F.Plans.changed()
    T.noReply = nil
    if wasBought then
        u.shoppingRule = F.Shopping.ruleByID(u.key, u.rule)
        bookPurchase(c, u, u.name, "unknown_settled")
    elseif u.spent and u.visit == F.Engine.visit then
        F.Engine.spent = math.max(0, (F.Engine.spent or 0) - (u.cost or 0))
    end
    F.Engine.changed()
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

-- Why the game does not take `qty` units of the item in one post, or nil when it does.
local function tooMany(item, qty)
    local free, held = F.AH.postCount(item)
    if qty <= free then
        return nil
    end
    for _, b in ipairs(F.AH.bagRows()) do
        if b.key == item.key and b.locked and not b.bound then
            return "bag_locked"
        end
    end
    if free < 1 or qty > held then
        return "values"
    end
    return string.format(F.Locale.text("The game lets you post %d of %d now."), free, held)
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
    if item and item.locked then
        T.dismissPostWarning()
        return false, "bag_locked"
    end
    if
        not item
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
    local over = tooMany(item, qty)
    if over then
        T.dismissPostWarning()
        return false, over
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
    -- Keep the batch forecast and its own horizon, even if the player
    -- changes the default duration before the sale reaches the journal.
    local okChance, saleChance = pcall(F.Deals.saleChanceOf, item.key, price, qty, listing.at, nil, listing.hours)
    if not okChance then
        F.Engine.report("post Sale chance: " .. tostring(saleChance))
    elseif U.finite(saleChance) then
        listing.saleChance, listing.saleHours = math.floor(saleChance * 1000 + 0.5) / 1000, listing.hours
    end
    local record = F.Data.market(F.db, listing.scope).history[item.key]
    local okSale, sale = pcall(F.Deals.rateOf, item.key, record, price, listing.at, qty)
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
            T.undoCancel(c, x.id)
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

-- The stack of `b`'s item a post names. The game does not take one it is still moving, so another one goes first.
local function freeStack(items, b)
    if b.locked then
        for _, other in ipairs(items) do
            if other.key == b.key and not other.locked and (b.kind ~= "gear" or other.link == b.link) then
                return other
            end
        end
    end
    return b
end

-- Whether the game is moving every stack of the item now, so a click can post it a moment later.
local function allLocked(key)
    local found = false
    for _, b in ipairs(F.AH.bagRows()) do
        if b.key == key and not b.bound then
            if not b.locked then
                return false
            end
            found = true
        end
    end
    return found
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

-- Units of an item on sale now and the lots they make: what the game lists with the posts it reported since,
-- or the posts booked here when they are more (the game's list is empty until the auction house sends it).
function T.onSale(key)
    local units, lots = 0, 0
    for a in T.eachOwned(key) do
        if a.key == key and not a.sold and not T.cancelSent(a.auctionID) then
            units, lots = units + (a.qty or 1), lots + 1
        end
    end
    local item = U.parseKey(key)
    local scope, booked, posts = F.Engine.scope(), 0, 0
    for id, post in pairs(T.unlisted) do
        if post.key == key and post.scope == scope and not T.cancelSent(id) then
            units, lots = units + post.qty, lots + 1
        end
    end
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
function T.postQuantity(item, available, held, anyLots)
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
    cap = not anyLots and cap or nil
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
-- `anyLots`: the player picked the item, so the listing cap takes nothing off (the button warns).
function T.approvedQuantity(item, available, held, anyLots)
    local qty = T.postQuantity(item, available, held, anyLots)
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
    if s.sellHideNoHistory and not F.Deals.usualOf(key) then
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
            b = freeStack(items, b)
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

-- The 14-day median is a possible patient price only when it
-- represents an actual improvement over the competitive listing.
function T.patientPrice(key, quick)
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    local points = M.dayPrices(type(h) == "table" and h.days or nil, clock(), M.REF_DAYS, "m")
    local median = M.priceStats(points).median
    if not U.finite(median) or median <= 0 then
        return nil
    end
    local target = U.stepDown(math.floor(median + 0.5))
    return target > (quick or 0) and target or nil
end

-- The post bar's Sale switch: "auto" (the default), "quick" or "patient".
function T.saleSetting()
    local mode = F.db.settings.saleMode
    return (mode == "quick" or mode == "patient") and mode or "auto"
end

-- When no probability can be estimated but volume is measured, only
-- wait for a gain of at least 10% with at most two days of stock.
T.AUTO_GAIN = 0.10
T.AUTO_DAYS = 2

function T.autoChoice(key, quick, qty, patient)
    patient = patient or U.finite(quick) and quick > 0 and T.patientPrice(key, quick)
    if not patient then
        return false, "sales"
    end
    local gain = patient / quick - 1
    if gain < T.AUTO_GAIN then
        return false, "gain", gain
    end
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    local s = F.Deals.rateOf(key, h, patient, clock(), qty)
    local perDay = s and s.known and U.finite(s.perDay) and s.perDay or nil
    if not perDay or perDay <= 0 then
        return false, "sales", gain
    end
    if math.max(1, qty or 1) / perDay > T.AUTO_DAYS then
        return false, "slow", gain, perDay
    end
    return true, "patient", gain, perDay
end

-- What the three modes aim at (T.salePlan):
--   Quick     the most money expected within hours: in front of the cheapest seller where that sells
--             sooner, even of one with a few units, which the competitive price passes
--   Best      the most money expected from one listing, with what unsold stock is still worth
--   Patient   the highest price that likely sells within T.PATIENT_HOURS of posting it again, or that
--             the item was at on half of the last 14 days and still on one of the last three
T.PATIENT_HOURS, T.PATIENT_CHANCE, T.PATIENT_DAYS = 72, 0.5, 5
-- Besides the competitive price, a step under a few of the listed prices is compared: behind a small lot
-- an item often sells as soon as in front of it.
T.OFFERS, T.OFFER_STEP = 5, 0.03

-- The others' lots known now, cheapest first: a price check, or all lots of today's full scan (a price
-- read from the scan holds only the cheapest).
local function listedRows(key, h, now)
    local check = T.prices[key]
    check = check and now - check.at <= 300 and check or nil
    if check and not check.scan or not (h and h.lots and U.finite(h.lotsAt) and now - h.lotsAt < 86400) then
        return check and check.rows or {}
    end
    return T.scanRows(h)
end

-- `price` on the grid, and in front of a seller who asks the same.
local function inFront(rows, price)
    price = U.stepDown(price)
    for _, r in ipairs(rows) do
        if r.unit == price then
            return T.undercut(price)
        elseif r.unit > price then
            break
        end
    end
    return price
end

-- The prices over the competitive one, up to `top`, in order: the known ones and the steps under listed
-- prices, spread over the whole way.
local function offers(rows, quick, top, known)
    local out, seen, last = {}, {}, quick
    local function add(price)
        if price > quick and price <= top and not seen[price] then
            out[#out + 1], seen[price] = price, true
        end
    end
    local step = 1 + math.max(T.OFFER_STEP, (top / quick) ^ (1 / (T.OFFERS + 1)) - 1)
    for _, r in ipairs(top > quick and rows or {}) do
        local price = r.unit > last * step and T.undercut(r.unit) or 0
        if price > top then
            break
        elseif price >= last * step then
            add(price)
            last = price
        end
    end
    for _, price in pairs(known) do
        add(inFront(rows, price))
    end
    table.sort(out)
    return out
end

-- The Sale chance of a price within listing length `term` (1 to 3), asked once a plan.
local function chanceIn(plan, price, term, now)
    plan.termChance = plan.termChance or {}
    local byTerm = plan.termChance[price] or {}
    plan.termChance[price] = byTerm
    if not byTerm[term] then
        local p, approx =
            F.Deals.saleChanceOf(plan.key, price, plan.qty, now, nil, T.DURATION_HOURS[term] or plan.horizon)
        byTerm[term] = { chance = p, approx = approx }
    end
    return byTerm[term].chance, byTerm[term].approx
end

-- Quick. A decoy far below everyone else is not followed, and neither is a price a merchant beats.
local function soonest(plan, rows, usual, floor, now)
    local quick, first = plan.quick, rows[1]
    if not first or M.cliff(rows, usual) then
        return quick
    end
    local front = math.max(T.undercut(first.unit), U.stepUp(floor or 0))
    if front >= quick or M.net(front, plan.qty) <= plan.vendor then
        return quick
    end
    for term = plan.fixed or 2, plan.fixed or 3 do
        local ahead, behind = chanceIn(plan, front, term, now), chanceIn(plan, quick, term, now)
        if not U.finite(ahead) or not U.finite(behind) then
            return quick
        elseif math.max(ahead, behind) >= 0.01 then
            return ahead * front > behind * quick and front or quick
        end
    end
    return quick
end

-- The price the days back, at most `target` (their median): not over what the item reached in the last
-- three, because a price that is gone may not come back. Also on how many of the known days it was at
-- that price or higher. nil with too few days.
local function daysPrice(h, rows, target, now)
    local points = M.dayPrices(type(h) == "table" and h.days or nil, now, M.REF_DAYS, "m")
    if #points < T.PATIENT_DAYS then
        return nil
    end
    local recent, n = 0, 0
    for _, p in ipairs(points) do
        if p.d > math.floor(now / 86400) - T.PATIENT_HOURS / 24 then
            recent = math.max(recent, p.v)
        end
    end
    local price = inFront(rows, math.min(target, recent))
    for _, p in ipairs(points) do
        n = n + (p.v >= price and 1 or 0)
    end
    return price, n, #points
end

-- Patient, over the Best price: it has to bring more after the deposits of the posts it takes.
local function patientAt(plan, h, rows, prices, target, now)
    local top, best = prices[#prices], plan.best
    if not top or not best or top <= best then
        return
    end
    local posts = math.ceil(T.PATIENT_HOURS / plan.horizon)
    local least = M.net(best, plan.qty)
        + (posts - 1) * (plan.fixed and plan.risk or plan.long or T.depositFor(plan.key, plan.qty, 3) or 0)
    local function pays(price)
        return price and price > best and M.net(price, plan.qty) > least
    end
    local backed, days, known
    if target then
        backed, days, known = daysPrice(h, rows, target, now)
    end
    if pays(backed) then
        plan.patient, plan.patientDays, plan.patientKnown = backed, days, known
    end
    for i = #prices, 1, -1 do
        local price = prices[i]
        if not pays(price) or plan.patient and price <= plan.patient then
            break
        end
        local p = F.Deals.saleChanceOf(plan.key, price, plan.qty, now, nil, T.PATIENT_HOURS)
        if U.finite(p) and p >= T.PATIENT_CHANCE or p == nil and price == target then
            plan.patient, plan.patientDays, plan.patientKnown = price, nil, nil
            break
        end
    end
end

-- Rank prices with the duration each one will use. A chance over 24 hours cannot
-- score a price that Best will post for 2 hours, because its chance may be zero then.
local function planAt(plan, price, now, slice)
    local key, qty = plan.key, plan.qty
    local d, risk, hours, cuts
    if plan.fixed then
        d = plan.fixed
        plan.risk = plan.risk or T.depositFor(key, qty, d) or 0
        risk = plan.risk
    else
        d, risk, hours, cuts = T.planTerm(plan, price, slice)
    end
    local chance, approx = chanceIn(plan, price, d or 3, now)
    local score
    if U.finite(chance) then
        score = M.listingValue(M.net(price, qty), 0, chance, plan.vendor, plan.worth, risk, hours, cuts, d)
    end
    if not plan.price or score and (not plan.score or score > plan.score) then
        plan.price, plan.score, plan.duration = price, score, d
        plan.chance, plan.approx = chance, approx
    end
end

-- One calculation per row of this redraw. A typed price belongs only to
-- the selected row. A manually chosen time still applies to every price.
-- plan.soon, plan.best and plan.patient (nil when nothing over Best holds) are what Quick, Best and
-- Patient ask; plan.price is the one in use. `priceOnly`: only that one is worked out.
function T.salePlan(item, qty, quick, floor, manual, slice, priceOnly)
    local key, now = item.key, clock()
    qty = math.max(1, math.floor(qty or item.count or 1))
    local mode, setting = T.saleSetting(), F.db.settings.duration
    local fixed = T.DURATION_HOURS[setting] and setting or nil
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    local usual = M.usual(h)
    local market = quick and U.stepDown(quick) or 0
    quick = quick and math.max(market, U.stepUp(floor or 0)) or 0
    local plan = { key = key, qty = qty, quick = quick, fixed = fixed, horizon = T.DURATION_HOURS[fixed or 3] }
    if quick > market then
        -- The market is below what the player asks at least: the modes start from there (UI.common.modeTip).
        plan.minimum, plan.market = quick, market
    end
    if quick > 0 then
        plan.vendor = (item.id and F.AH.vendorPrice(item.id) or 0) * qty
        local rows = listedRows(key, h, now)
        plan.soon = soonest(plan, rows, usual, floor, now)
        if not (priceOnly and mode == "quick") then
            local cap, paid, typical = M.saleLevels(h)
            plan.worth = M.net(math.min(usual or quick, paid or usual or quick), qty)
            -- Best asks at most what buyers paid, or without sales seen the 14-day median. Patient may ask
            -- as much more as still counts as a sale at the price (M.SOLD_FLOOR).
            local median = T.patientPrice(key, quick)
            local limit = T.postLimit(usual, h, cap or 0, typical) or math.huge
            local most = U.stepDown(math.min(cap or median or 0, limit))
            local top = U.stepDown(math.min(cap and cap / M.SOLD_FLOOR or median or 0, limit))
            local target = median and inFront(rows, math.min(median, top))
            local prices = offers(rows, quick, top, { usual or 0, paid or 0, typical or 0, target or 0, most })
            planAt(plan, quick, now, slice)
            if plan.chance ~= nil then
                if plan.soon < quick then
                    planAt(plan, plan.soon, now, slice)
                end
                for _, price in ipairs(prices) do
                    if price <= most then
                        planAt(plan, price, now, slice)
                    end
                end
            elseif target and T.autoChoice(key, quick, qty, target) then
                -- Only a daily rate is known. Keep the conservative volume gate.
                plan.price = target
            end
            plan.best = plan.price
            patientAt(plan, h, rows, prices, target, now)
        end
    end
    local price = plan.best
    if manual ~= nil then
        plan.manual = true
        local typed = U.stepDown(manual)
        price = typed > 0 and typed or nil
    elseif mode == "quick" then
        price = plan.soon
    elseif mode == "patient" then
        price = plan.patient or price
    end
    if price ~= plan.price then
        plan.price, plan.score, plan.duration, plan.chance, plan.approx = price, nil, nil, nil, nil
    end
    if plan.price and not priceOnly then
        plan.duration = plan.duration or T.durationFor(key, qty, plan.price, slice)
        plan.hours = T.DURATION_HOURS[plan.duration]
        if not plan.score or not U.finite(plan.chance) then
            plan.chance, plan.approx = F.Deals.saleChanceOf(key, plan.price, qty, now, nil, plan.hours)
        end
    end
    return plan
end

-- What each of the three modes asks for the item now (plan.soon, plan.best, plan.patient), for the hints of
-- their buttons; nil without a price to start from.
function T.modePlan(item, qty)
    local price, floor, _, why = T.suggest(item)
    if not price or T.GUESSES[why] then
        return nil
    end
    return T.salePlan(item, qty, price, F.db.settings.belowMin ~= "hold" and floor or nil)
end

-- The price a click of Post next or Post all posts the item at now, and why; nil when a click would
-- not post it (no fresh price, a guess, or held below its floor). The one figure shown beside those
-- buttons must be this one. `approved`: an item held below its floor has its price all the same.
function T.clickPrice(item, approved, qty)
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
    if price then
        local hold = F.db.settings.belowMin == "hold"
        local plan = T.salePlan(item, qty, price, not hold and floor or nil, nil, nil, true)
        price = plan.price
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
            local match = not only or item.key == only
            local held = match and T.bagCount(item.key)
            -- What a recipe takes stays in the bags here too: the button names only the selling limits.
            local free = match and (item.unposted or held - (item.forCraft or 0))
            local qty = match and T.approvedQuantity(item, math.min(F.AH.postCount(item), free), held)
            local price = match and T.clickPrice(item, true, qty)
            if price or list == kept and match and not T.priceRead(item.key) then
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
    local waiting, locked = false, false
    for _, item in ipairs(list) do
        if not T.held[item.key] then
            local qty = quantity(item)
            local price, why = T.clickPrice(item, nil, qty)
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
                qty = price and qty or 0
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
                if price and allLocked(item.key) then
                    locked = true
                else
                    T.held[item.key] = true
                end
            end
        end
    end
    -- A ready item gets this hardware click before any bulk search can occupy the connection.
    readAhead(list)
    if waiting then
        return true, "checking"
    end
    return false, locked and "bag_locked" or "nothing_to_post"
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

-- A click on a posting button. `approved`: what the button offered beyond the player's limits ("Approve
-- once", UI.common.approvePost): { item, qty, price }. The click posts only that: with another price or
-- quantity by now the page shows it first. A key press or a button that did not say so posts within them.
-- The lists come in the order they are posted in.
local function postQueue(queue, kept, approved, quantity)
    if not approved then
        local ok, why, short = postFirst(queue, quantity)
        if not ok and why == "nothing_to_post" and T.limitedPost(queue, kept) then
            why = "over_limits"
        elseif short and #queue > 1 then
            why = why .. " " .. string.format(F.Locale.text("Items left to post: %d."), #queue)
        end
        return ok, why
    end
    local item, qty, price = T.limitedPost(queue, kept, approved.item.key)
    if not item then
        return false, "nothing_to_post"
    elseif not price then
        readAhead({ item })
        return true, "checking"
    elseif price ~= approved.price or qty ~= approved.qty then
        F.Engine.changed()
        return false, "post_changed"
    end
    return T.post(item, qty, price, T.durationFor(item.key, qty, price))
end

-- The units one click of Post next posts of an item of its queue: of a purchase what is not on sale yet,
-- of anything else what the bags hold less what a recipe takes.
function T.nextQuantity(item)
    local held = T.bagCount(item.key)
    local free = item.unposted or held - (item.forCraft or 0)
    return (T.postQuantity(item, math.min(F.AH.postCount(item), free), held))
end

function T.postNext(approved)
    local rank = shownOrder("sell")
    local queue, kept = T.toPost()
    return postQueue(U.inOrder(queue, rank), U.inOrder(kept, rank), approved, T.nextQuantity)
end

-- What Post next of the Modern window goes through: the purchases, then everything else For sale can
-- post, each part in the order of `rank` (the rows as the page shows them). That window has no Post all,
-- so with only loot or crafted goods in the bags the purchases alone left the button grey.
function T.toPostNext(slice, rank)
    slice = slice or {}
    local queue, kept = T.toPost(slice)
    local bought = {}
    for _, list in ipairs({ queue, kept }) do
        for _, item in ipairs(list) do
            bought[item.key] = true
        end
    end
    local function followedBy(first, rest)
        local out = U.inOrder(first, rank)
        for _, item in ipairs(U.inOrder(rest, rank)) do
            if not bought[item.key] then
                out[#out + 1] = item
            end
        end
        return out
    end
    local all, allKept = T.toPostAll(false, slice)
    return followedBy(queue, all), followedBy(kept, allKept)
end

function T.postNextShown(approved)
    local queue, kept = T.toPostNext(nil, shownOrder("sell"))
    return postQueue(queue, kept, approved, T.nextQuantity)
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
    hiddenList()[U.covering(hiddenList(), key)] = nil
    F.Engine.changed()
end

function T.hidden(key)
    return F.db ~= nil and key ~= nil and hiddenList()[U.covering(hiddenList(), key)] ~= nil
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

-- Sale chance of an item on the way it is sold, for the Selling page: 1 at a vendor (paid at once), of what
-- it is made into (the product at the recipe's price) or gives when disenchanted (its materials), else
-- of `count` units at `post` on the auction house. Returns saleChance, approx; nil when it is not known.
function T.waySaleChance(way, key, id, post, count, selling, slice)
    if way == "vendor" then
        return 1, false
    elseif way == "craft" then
        local route = T.craftRoute(id)
        local row = route and route.row
        if row then
            return F.Crafting.saleChanceOf(row)
        end
        return nil, false
    elseif way == "disenchant" then
        return F.Disenchant.saleChance(id, count, selling)
    end
    local qty = math.max(1, count or 1)
    selling = selling or F.Compat.auctionHours(T.durationFor(key, qty, post, slice))
    return F.Deals.saleChanceOf(key, post, qty, nil, nil, selling)
end

-- The route the player chose for an item both routes pay for (F.db.routeChoice[key], "auction" or
-- "vendor"), or nil. Forever Flip does not choose between two good sales: the player does.
function T.routeChoice(key)
    local choices = F.db.routeChoice
    local c = type(choices) == "table" and choices[U.covering(choices, key)] or nil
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
    local choices = F.db.routeChoice
    if type(choices) == "table" then
        if not way then
            key = U.covering(choices, key)
        end
        choices[key] = way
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
    local item = U.parseKey(key)
    if way == "auction" and item and F.Season.resaleOver(item.id, clock()) then
        if routes then
            routes.seasonOver = true
        end
        return nil
    end
    if way == "vendor" and q and U.finite(q.vendor) and q.vendor * p.qty < p.cost - (p.lost or 0) then
        -- The units cost more than a merchant pays. Deposits lost since are gone either way and do not count.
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
local function workWay(key, id, count, slice, loose)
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
        local saleChance = T.waySaleChance("auction", key, id, post, n, nil, slice)
        local quality = F.Deals.qualityAt(key, post, clock())
        verdict = M.routeVerdict(routes, {
            saleChance = saleChance,
            reliable = quality and quality.reliable,
            war = M.priceWar(h, clock(), T.rounds(key)) ~= nil,
        }, F.db.settings)
        routes.verdict, routes.saleChance = verdict, saleChance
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
    if name == "auction" and routes.seasonOver and routes.vendor then
        -- The player's minimum can ask more than the last buyers pay, and nobody comes after them.
        local chance = T.waySaleChance("auction", key, id, q.post, n, nil, slice)
        if chance and chance < M.SALE_UNLIKELY then
            return "vendor", q.vendor, q, routes, false
        end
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

-- With `slice.ways` (a table) each way is worked out once for the slice, or for the redraw (T.prepared).
function T.sellWay(key, id, count, slice, loose)
    local pass = T.prepared or slice
    local ways = count and pass and pass.ways
    if not ways then
        return workWay(key, id, count, slice, loose)
    end
    local at = key .. (loose and "|loose|" or "|") .. count
    local w = ways[at]
    if not w then
        w = { workWay(key, id, count, slice, loose) }
        ways[at] = w
    end
    return w[1], w[2], w[3], w[4], w[5], w[6]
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
            b = freeStack(bags, b)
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
    local rank = shownOrder("sell")
    local queue, kept = T.toPostAll(auctionOnly)
    return postQueue(U.inOrder(queue, rank), U.inOrder(kept, rank), approved, function(item)
        local spare = T.bagCount(item.key)
        return (T.postQuantity(item, math.min(F.AH.postCount(item), spare - (item.forCraft or 0)), spare))
    end)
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

-- Summary for the journal: the last `days` days, today included. From the daily totals, as
-- Analytics: the journal keeps its last 500 entries only, and posts alone fill it in a busy day.
function T.summary(days, character)
    local c = character or char()
    local today = U.localDay(clock())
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

-- For the files that add to F.Trade.
T.shared = {
    displayName = displayName,
    savedName = savedName,
    setPosting = setPosting,
    shownOrder = shownOrder,
    settleAwaited = settleAwaited,
    takeAwaited = takeAwaited,
    bagCounts = bagCounts,
}
