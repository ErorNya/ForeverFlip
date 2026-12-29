-- Bids. Items (not commodities) can carry a bid. An auction that ends soon (setting bidTime) and whose
-- next bid is well below what the item is worth (the vendor price, or the usual auction price
-- after the cut for an item that sells) is a bid candidate. The full scan finds candidates; an
-- exact search reads the auction itself before a bid is placed with a click. A won auction is
-- booked as stock when the "You won" line or mail arrives; an outbid mail closes the bid.
local F = ForeverFlip
local U = F.Util
local B = {}
F.Bids = B

B.FRESH = 60 -- seconds an exact read of a bid auction stays valid

B.candidates = {} -- best first: { key, id, kind, bid, count, value, profit, band }
B.offers = {} -- key -> { auctionID, bid, qty, at } from the last exact read

local function char()
    return F.Engine.char()
end

-- A bid the game's Bids list no longer shows: its auction is over (the mail tells whether it was
-- won), or, never listed since it was placed (b.missed, B.onLive), the server did not take it.
local liveByScope = {}
local function gone(b)
    if b.seen then
        local at = b.scope and liveByScope[b.scope] or not b.scope and B.liveAt
        return U.finite(at) and b.seen < at
    end
    return b.missed ~= nil
end

-- What a bid holds of the visit's spending (F.Engine.spent, Trade.overLimit): the money leaves with
-- the bid and comes back when someone bids more. A bid counts its amount while it holds it, and the
-- count is taken off again once it is outbid or lost (only within the visit it was counted in:
-- F.Engine.spent starts again at each visit). Rebids in one bidding war counted each amount again.
local function release(b)
    if b.counted and b.countedVisit == F.Engine.visit then
        F.Engine.spent = math.max(0, (F.Engine.spent or 0) - b.counted)
    end
    b.counted, b.countedVisit = nil, nil
end
B.release = release

local function hold(b, amount)
    release(b)
    F.Engine.spent = (F.Engine.spent or 0) + amount
    b.counted, b.countedVisit = amount, F.Engine.visit
end

-- Commit a planner reservation only after the auction house accepts a pending
-- rebid or buyout. A dropped retry leaves the budget and daily count unused.
local function commitPlan(b, extra)
    local p = b and b.plan
    if not p or not U.finite(extra) or extra <= 0 then
        return
    end
    p.spent = (p.spent or 0) + math.floor(extra)
    local today = math.floor(F.Engine.clock() / 86400)
    if p.day ~= today then
        p.day, p.today = today, 0
    end
    p.today = (p.today or 0) + 1
end

-- Seconds a rebid or buyout sent from My bids waits for the Bids list to show it (b.pending).
B.PENDING = 30

local function named(row)
    local names = row.owners
    if type(names) == "table" then
        -- Even a partially named bucket is evidence of multiple owners.
        for i in pairs(names) do
            if i ~= 1 then
                return true
            end
        end
    end
    local name = type(names) == "table" and names[1] or row.owner
    return type(name) == "string"
        and name ~= ""
        and name ~= "?"
        and name ~= "Unknown"
        and name ~= UNKNOWN
        and name ~= UNKNOWNOBJECT
end

-- Exact searches may omit a seller already named in My Bids. The auction ID,
-- house and active lifetime must all match. Never infer ownership from a price.
function B.sellerFor(auctionID, row)
    if auctionID and not named(row) then
        local bids = char().bids
        local b = bids and bids[auctionID]
        if b and b.scope == F.Engine.scope() and not gone(b) and (not b.ends or b.ends > F.Engine.clock()) then
            return b
        end
    end
    return row
end

-- Keep the gross selling price separate from what the seller keeps. A bid is for
-- the whole auction, while Sells at and the sale history both use one unit.
function B.value(key, id, history)
    local vendor = F.AH.vendorPrice(id)
    local market, h = F.Deals.sellPriceOf(key, history)
    if h and U.finite(market) and market > 0 then
        local exit = U.stepDown(market)
        local s = F.Market.saleability(h, exit, F.Engine.clock())
        if s.known and s.perDay >= F.Market.check(F.db.settings, "bidMinSales") then
            local item = U.parseKey(key)
            local net = F.Market.unitNet(id, item and item.kind, key, exit)
            if net > (vendor or 0) then
                return net, exit, "auction", F.Market.net(exit, 1) - net
            end
        end
    end
    if vendor and vendor > 0 then
        return vendor, vendor, "vendor", 0
    end
    return nil
end

-- Full scan row with a bid, by the game's time band: under 30 minutes, up to 2 hours, up to 12, up to
-- 48. The scan passes only the bands of the setting bidTime. `ends` is the latest time the auction can
-- end.
B.BAND_END = { [0] = 1800, [1] = 7200, [2] = 43200, [3] = 172800 }
-- Store one dense key sequence and parallel columns until ranking has finished.
-- Lua interns the key and owner strings. Keep the numbers at full precision.
local function bidLot(key, kind, id, bid, count, band, ends, seller)
    return {
        key = key,
        id = id,
        kind = kind,
        bid = bid,
        owner = seller.owner,
        owners = seller.owners,
        count = count,
        band = band,
        ends = ends,
    }
end

function B.consider(j, key, kind, r)
    local left = B.BAND_END[r.band]
    if kind == "commodity" or not left or (r.minBid or 0) <= 0 then
        return
    end
    local bids, count, ends = j.bids, math.max(1, r.count or 1), F.Engine.clock() + left
    if not bids then
        bids = { id = {}, kind = {}, bid = {}, owner = {}, owners = {}, count = {}, band = {}, ends = {} }
        j.bids = bids
    elseif not bids.bid then
        -- A caller supplying a list of ordinary lots must keep that representation.
        bids[#bids + 1] = bidLot(key, kind, r.id, r.minBid, count, r.band, ends, r)
        return
    end
    local i = #bids + 1
    bids[i], bids.id[i], bids.kind[i] = key, r.id, kind
    bids.bid[i], bids.count[i] = r.minBid, count
    bids.band[i], bids.ends[i] = r.band, ends
    if r.owner ~= nil then
        bids.owner[i] = r.owner
    end
    if r.owners ~= nil then
        bids.owners[i] = r.owners
    end
end

-- Candidates and their price checks belong to the scan. A bid the player placed
-- belongs to the character and must still be matched with the auction mail.
function B.expireCandidates(scope)
    if type(F.db.bidCandidates) == "table" then
        F.db.bidCandidates[scope] = nil
    end
    for key, offer in pairs(B.offers) do
        if (offer.scope or B.scope) == scope then
            B.offers[key] = nil
        end
    end
    if B.scope == scope then
        B.candidates, B.at = {}, nil
    end
    F.DealAll.expireBids(scope)
end

-- Each house keeps its own candidates across a reload until the offers expire.
function B.current()
    local scope = F.Engine.scope()
    if B.scope ~= scope then
        local saved = F.db.bidCandidates and F.db.bidCandidates[scope]
        B.candidates = type(saved) == "table" and type(saved.list) == "table" and saved.list or {}
        B.at, B.scope = type(saved) == "table" and saved.at or nil, scope
    end
    -- Candidates whose auction ended are removed in place: the list is the saved one, so a candidate
    -- a check drops (B.read) stays dropped after a /reload.
    local now = F.Engine.clock()
    local kept = 0
    for _, candidate in ipairs(B.candidates) do
        if (not candidate.ends or candidate.ends > now) and F.Sellers.status(candidate, scope) ~= "blocked" then
            kept = kept + 1
            B.candidates[kept] = candidate
        end
    end
    for i = kept + 1, #B.candidates do
        B.candidates[i] = nil
    end
    -- An item the player ignores is left out but stays saved: Show again brings it back, to be
    -- checked before a bid (Shopping.block forgets what was read of it).
    local shown
    for i, candidate in ipairs(B.candidates) do
        local blocked = F.Shopping.blocked(candidate.key)
        if blocked and not shown then
            shown = {}
            for before = 1, i - 1 do
                shown[before] = B.candidates[before]
            end
        elseif shown and not blocked then
            shown[#shown + 1] = candidate
        end
    end
    return shown or B.candidates
end

-- The chance a bid holds until the auction ends, by its time band: under 30 minutes few others come
-- to outbid it; up to 2 hours many do; a longer band is a coin toss.
B.WIN = { [0] = 1, [1] = 0.7 }
local function score(c)
    return (c.profit or 0) * (B.WIN[c.band] or 0.5)
end
-- The order of candidates: profit times that chance first, then more profit, then by key.
local function before(x, profit, key, b)
    local y = score(b)
    if x ~= y then
        return x > y
    end
    if profit ~= b.profit then
        return profit > b.profit
    end
    return key < b.key
end
local function ahead(a, b)
    return before(score(a), a.profit, a.key, b)
end

local function rankLots(j, history, done)
    local settings = F.Market.thresholds(F.db.settings)
    local minSales, most = F.Market.check(F.db.settings, "bidMinSales"), F.Market.check(F.db.settings, "bidsKept")
    local rank = j.bidRank
    if
        not rank
        or rank.sellers ~= F.Sellers.revision
        or rank.items ~= F.Shopping.revision
        or rank.minProfit ~= settings.minProfit
        or rank.minROI ~= settings.minROI
        or rank.minSales ~= minSales
        or rank.most ~= most
    then
        rank = {
            index = 1,
            out = {},
            worth = {},
            sellers = F.Sellers.revision,
            items = F.Shopping.revision,
            minProfit = settings.minProfit,
            minROI = settings.minROI,
            minSales = minSales,
            most = most,
        }
        j.bidRank = rank
    end
    local out, worth = rank.out, rank.worth
    local bids = j.bids or {}
    local seller = bids.bid and {}
    for i = rank.index, #bids do
        local key, id, count, bid, band
        if seller then
            key, id, count, bid, band = bids[i], bids.id[i], bids.count[i], bids.bid[i], bids.band[i]
        else
            local row = bids[i]
            key, id, count, bid, band = row.key, row.id, row.count, row.bid, row.band
        end
        local value = worth[key]
        if value == nil then
            if not F.Shopping.blocked(key) then
                local unit, exit, route, risk = B.value(key, id, history)
                value = unit and { unit = unit, exit = exit, route = route, risk = risk }
            end
            value = value or false
            worth[key] = value
        end
        local dearest = value and B.maxBid(value.unit * count)
        local profit = dearest and bid <= dearest and value.unit * count - bid
        local n = #out
        if profit and (n < most or before(profit * (B.WIN[band] or 0.5), profit, key, out[n])) then
            if seller then
                seller.owner, seller.owners = bids.owner[i], bids.owners[i]
            end
            if F.Sellers.status(seller or bids[i], j.scope) ~= "blocked" then
                local c = seller and bidLot(key, bids.kind[i], id, bid, count, band, bids.ends[i], seller) or bids[i]
                c.value = value.unit * count
                c.exit, c.route, c.unitRisk = value.exit, value.route, value.risk
                c.profit = profit
                local lo, hi = 1, n + 1
                while lo < hi do
                    local mid = math.floor((lo + hi) / 2)
                    if ahead(c, out[mid]) then
                        hi = mid
                    else
                        lo = mid + 1
                    end
                end
                table.insert(out, lo, c)
                out[most + 1] = nil
            end
        end
        if done and i % 8 == 0 and done() then
            rank.index = i + 1
            return nil
        end
    end
    rank.index = #bids + 1
    return out
end

function B.rank(j, history, done)
    return F.Data.reading(rankLots, j, history, done)
end

function B.finish(j, history)
    local out = B.rank(j, history)
    j.bidRank, j.bids = nil, nil
    B.candidates, B.at, B.scope = out, F.Engine.clock(), j.scope
    F.db.bidCandidates = type(F.db.bidCandidates) == "table" and F.db.bidCandidates or {}
    F.db.bidCandidates[j.scope] = { at = B.at, list = out }
    F.Engine.changed()
end

function B.get(key)
    if B.scope and B.scope ~= F.Engine.scope() then
        B.current()
    end
    if F.Shopping.blocked(key) then
        return nil
    end
    for _, c in ipairs(B.candidates) do
        if c.key == key and F.Sellers.status(c) ~= "blocked" then
            return c
        end
    end
end

-- Exact read of a candidate: the auction with the lowest next bid still worth it.
function B.check(key, done, priority)
    return F.Deals.enqueue(key, function(k, rows, complete)
        if rows ~= nil and complete then
            B.read(k)
        else
            B.offers[k] = nil
        end
        if done then
            done(k, rows, complete)
        end
    end, done and ("bidall:" .. key) or ("bid:" .. key), done ~= nil, priority, nil, "bids")
end

-- The answer of a candidate's search: its best bid, or the candidate is dropped.
function B.rows(k)
    local item = U.parseKey(k)
    -- Gear was searched version by version: read the bids of every version searched (also
    -- versions whose auctions are all bid-only).
    local keys = F.Deals.versions or {}
    local ok, rows = true, {}
    if #keys == 0 then
        ok, rows = pcall(F.AH.bidRows, item)
    else
        for _, sk in ipairs(keys) do
            local got, part = pcall(F.AH.bidRows, item, sk)
            ok = ok and got
            for _, r in ipairs(got and part or {}) do
                rows[#rows + 1] = r
            end
        end
    end
    return ok and rows or nil
end

function B.read(k)
    local c = B.get(k)
    local rows = B.rows(k)
    B.offers[k] = nil
    if not rows or not c then
        return
    end
    local unitValue = c.value / c.count
    local mine = char().bids or {}
    local best
    for _, r in ipairs(rows or {}) do
        local profit = unitValue * r.qty - r.bid
        local most = B.maxBid(unitValue * r.qty)
        -- An auction the player leads is no offer: its next bid would only raise the player's
        -- own bid. Outbid there, or with a bid the server did not take, the player can bid again.
        local own = mine[r.auctionID]
        local seller = B.sellerFor(r.auctionID, r)
        if
            (not own or own.outbid or gone(own))
            and F.Sellers.status(seller) ~= "blocked"
            and most
            and r.bid <= most
            and (not best or profit > best.profit)
        then
            best = {
                auctionID = r.auctionID,
                bid = r.bid,
                qty = r.qty,
                profit = profit,
                at = F.Engine.clock(),
                owner = seller.owner,
                owners = seller.owners,
                scope = F.Engine.scope(),
            }
        end
    end
    B.offers[k] = best
    if not best then
        for i, x in ipairs(B.candidates) do
            if x.key == k then
                table.remove(B.candidates, i)
                break
            end
        end
    end
    F.Engine.changed()
end

function B.offer(key)
    local o = B.offers[key]
    if
        o
        and not F.Shopping.blocked(key)
        and (not o.scope or o.scope == F.Engine.scope())
        and F.Sellers.status(B.sellerFor(o.auctionID, o)) ~= "blocked"
        and F.Engine.clock() - o.at <= B.FRESH
    then
        return o
    end
end

-- An exact search can return a different stack from the full scan. Reprice the
-- whole row together so the table, check and booking all describe that stack.
function B.figures(c)
    local o = B.offer(c.key)
    local count = math.max(1, c.count or 1)
    local qty = o and o.qty or count
    local bid = o and o.bid or c.bid or 0
    local worth = (c.value or 0) / count * qty
    local exit, route, risk = c.exit, c.route, c.unitRisk
    if not route then
        -- Candidates saved before the route was recorded only have a net value.
        local vendor = F.AH.vendorPrice(c.id)
        if vendor and vendor > 0 and vendor * count >= (c.value or 0) then
            exit, route = vendor, "vendor"
        else
            local market = F.Deals.sellPriceOf(c.key)
            exit, route = market and U.stepDown(market), "auction"
            if exit then
                risk = F.Market.unitDeposit(c.id, c.kind, nil, c.key, exit)
            end
        end
    end
    return {
        offer = o,
        qty = qty,
        cost = bid,
        exit = exit,
        route = route,
        profit = worth - bid,
        risk = (risk or 0) * qty,
    }
end

function B.saleChance(c, now, row)
    row = row or B.figures(c)
    if row.route == "vendor" then
        return 1, false
    end
    if row.route == "auction" then
        return F.Deals.saleChanceOf(c.key, row.exit, row.qty, now or F.Engine.clock())
    end
    return nil, false
end

-- A click places the bid read by the last check.
local function sendBid(key, o, listing)
    if F.Shopping.blocked(key) then
        return false, "ignored"
    end
    if not o then
        return false, "verify_first"
    end
    if o.bid > F.Engine.wallet() then
        return false, "no_money"
    end
    if F.Trade.overLimit(o.bid) or o.bid > F.Deals.budget() then
        return false, "spend_limit"
    end
    local bids = char()
    bids.bids = bids.bids or {}
    local previous = bids.bids[o.auctionID]
    if previous and previous.cap and o.bid > previous.cap then
        return false, "over_cap"
    end
    if not F.Trade.wayFree() then
        return false, "buy_busy"
    end
    local c = not listing and B.get(key)
    local item = U.parseKey(key)
    local id = c and c.id or item and item.id
    if id and not F.AH.searchedLast(id) then
        -- Another item was searched since this auction was read: the server takes a bid, like a
        -- purchase, only from the last item search and drops it without an answer. It is read
        -- again, and the next click bids.
        if not listing then
            B.offers[key] = nil
            B.check(key)
        end
        return false, "buy_recheck"
    end
    if not pcall(F.AH.bid, o.auctionID, o.bid) then
        return false, "error"
    end
    local linked = U.linkName(o.link) -- empty before the item is loaded
    local name = linked ~= "" and linked or (item and item.name) or (id and U.itemInfo(id)) or key
    local seller = B.sellerFor(o.auctionID, o)
    local planExtra = previous and previous.plan and math.max(0, o.bid - (previous.counted or 0))
    if previous then
        release(previous)
    end
    local bid = {
        key = key,
        scope = F.Engine.scope(),
        owner = seller.owner,
        owners = seller.owners,
        name = name,
        qty = o.qty,
        amount = o.bid,
        value = c and c.value / math.max(1, c.count or 1) * o.qty or nil,
        at = F.Engine.clock(),
        ends = c and c.ends or nil,
        -- What the player set for this auction on My bids holds for a bid sent from another page too.
        cap = previous and previous.cap,
        plan = previous and previous.plan,
    }
    bids.bids[o.auctionID] = bid
    commitPlan(bid, planExtra) -- counted as sent, like the gold below: nothing here waits in b.pending
    -- The money leaves at once (it comes back only when someone bids more): a bid counts toward the
    -- spending limit of the visit like a purchase, while it holds the money.
    hold(bid, o.bid)
    B.liveDue = F.Engine.clock() + 2
    B.offers[key] = nil
    F.Engine.notify("bid_placed")
    F.Engine.changed()
    return true
end

function B.place(key)
    return sendBid(key, B.offer(key))
end

function B.canBid(key, lot, amount)
    if
        not lot
        or not lot.bid
        or not lot.auctionID
        or lot.scope ~= F.Engine.scope()
        or not lot.at
        or F.Engine.clock() - lot.at > B.FRESH
        or not F.AH.isOpen()
    then
        return false, "verify_first"
    end
    if not U.finite(amount) or amount % 1 ~= 0 or amount < lot.bid or (lot.buyout and amount >= lot.buyout) then
        return false, "values"
    end
    local mine = (char().bids or {})[lot.auctionID]
    if mine and not mine.outbid and not gone(mine) then
        return false, "verify_first"
    end
    if mine and mine.cap and amount > mine.cap then
        return false, "over_cap"
    end
    if F.Shopping.blocked(key) or F.Sellers.status(B.sellerFor(lot.auctionID, lot)) == "blocked" then
        return false, "ignored"
    end
    if amount > F.Engine.wallet() then
        return false, "no_money"
    end
    if F.Trade.overLimit(amount) or amount > F.Deals.budget() then
        return false, "spend_limit"
    end
    return true
end

function B.placeListing(key, lot, amount)
    local allowed, why = B.canBid(key, lot, amount)
    if not allowed then
        return false, why
    end
    local item = U.parseKey(key)
    if not item or not lot.searchKey or item.id ~= lot.searchKey.itemID or not F.AH.searchedLast(item.id) then
        return false, "verify_first"
    end
    local ok, rows = pcall(F.AH.bidRows, item, lot.searchKey)
    for _, row in ipairs(ok and rows or {}) do
        if
            row.auctionID == lot.auctionID
            and row.bid == lot.bid
            and row.buyout == lot.buyout
            and row.link == lot.link
        then
            row.at, row.scope = lot.at, lot.scope
            local valid, failure = B.canBid(key, row, amount)
            if not valid then
                return false, failure
            end
            row.bid = amount
            return sendBid(key, row, true)
        end
    end
    return false, "verify_first"
end

-- Finished bids, newest last: { auctionID, key, name, qty, amount, value, outcome = won | lost, at, ended }.
B.LOG = 40
local function finishBid(id, b, outcome)
    local c = char()
    if outcome == "lost" then
        release(b) -- the money came back
    end
    c.bids[id] = nil
    c.bidLog = type(c.bidLog) == "table" and c.bidLog or {}
    c.bidLog[#c.bidLog + 1] = {
        auctionID = id,
        key = b.key,
        name = b.name,
        qty = b.qty,
        amount = b.amount,
        value = b.value,
        outcome = outcome,
        at = b.at,
        ended = F.Engine.clock(),
    }
    U.keepNewest(c.bidLog, B.LOG)
end

-- What a bid pays when it wins: a rebid or buyout sent from My bids and not yet shown by the Bids
-- list (b.pending) is the newer amount.
local function wonAmount(b)
    return b.pending and b.pending.amount or b.amount
end

-- The bid an outbid line or mail is about. The line names only the item: a bid still running is taken
-- before one already outbid. The mail returns the gold of one bid (`paid`) and can lie in the mailbox
-- while a newer bid on the item leads, so it is only about a bid of that amount, and of two such bids
-- about the one already outbid.
local function openBid(name, paid)
    local c = char()
    local lower = string.lower(name or "")
    local found, foundBid
    for id, b in pairs(c.bids or {}) do
        if string.lower(b.name or "") == lower and (paid == nil or paid == wonAmount(b)) then
            if not found or (b.outbid ~= nil) == (paid ~= nil) and (foundBid.outbid ~= nil) ~= (paid ~= nil) then
                found, foundBid = id, b
            end
        end
    end
    return found, foundBid
end

-- The bid a won line or a buyer invoice belongs to. The game says "You won an auction for X" for a
-- buyout too: another lot of the same item bought outright (the game's Buy tab, another addon) closed
-- a bid still running on it, at the bid's amount. So an invoice must name the bid's amount, and a
-- line without an amount is a bid's only when the last Bids list no longer showed it running (else
-- its mail books it, with the amount).
local function wonBid(name, paid)
    local c = char()
    local lower = string.lower(name or "")
    local found, foundBid
    for id, b in pairs(c.bids or {}) do
        if string.lower(b.name or "") == lower then
            local fits
            if paid ~= nil then
                fits = paid == wonAmount(b) or paid == b.amount
            else
                fits = not (b.seen and not gone(b))
            end
            if fits and (not found or foundBid.outbid and not b.outbid) then
                found, foundBid = id, b
            end
        end
    end
    return found, foundBid
end

-- Whether an invoice of `paid` is for a bid of this character: one still open, or one already booked as won.
function B.paid(name, paid)
    if wonBid(name, paid) then
        return true
    end
    local c, lower = char(), string.lower(name)
    for _, b in ipairs(type(c.bidLog) == "table" and c.bidLog or {}) do
        if b.outcome == "won" and b.amount == paid and string.lower(b.name or "") == lower then
            return true
        end
    end
    return false
end

-- The bid on an auction the game names; without its ID, the one `find` makes out by name and amount.
local function namedBid(find, name, paid, auctionID)
    if auctionID then
        return auctionID, (char().bids or {})[auctionID]
    end
    return find(name, paid)
end

-- "You won an auction for X" or the "Auction won" mail of a bid: the item becomes stock. `paid`:
-- the amount the buyer invoice names, when it comes from one.
function B.won(name, fromInvoice, paid, auctionID)
    local id, b = namedBid(wonBid, name, paid, auctionID)
    if not b then
        return false
    end
    if b.pending then
        local pending = b.pending
        b.amount, b.pending = pending.amount, nil
        commitPlan(b, pending.planExtra)
    end
    -- A bid from the game's own window read before its item was loaded has no key yet. Without one
    -- it is not booked here: the buyer invoice of its mail books the item.
    if not b.key and b.id then
        b.key = F.AH.keyFor(b.id, b.link)
    end
    if not b.key then
        return false
    end
    local c = char()
    finishBid(id, b, "won")
    if not fromInvoice then
        F.Trade.awaitBuyerInvoice(b.name, b.qty)
    end
    local vendor = F.AH.vendorPrice((U.parseKey(b.key) or {}).id or 0)
    local mode = vendor and b.value and vendor * b.qty >= b.value and "vendor" or "flip"
    F.Data.addPosition(c, b.key, b.name, b.qty, b.amount, mode, nil, F.Engine.clock(), true, nil, nil, nil, b.link)
    F.Data.log(c, {
        at = F.Engine.clock(),
        kind = "buy",
        key = b.key,
        name = b.name,
        qty = b.qty,
        amount = b.amount,
        bid = true,
        mode = mode,
    })
    F.Engine.notify("bid_won")
    F.Engine.changed()
    return true
end

-- "You have been outbid on X" or its mail: the money comes back at once, while the auction still
-- runs and can be bid on again. The bid stays listed as outbid until the auction ends (then lost).
-- `paid`: the gold in the mail.
function B.outbid(name, paid, auctionID)
    local _, b = namedBid(openBid, name, paid, auctionID)
    if b then
        b.outbid = b.outbid or F.Engine.clock()
        release(b) -- the money came back
        B.liveDue = 0 -- the next bid the house takes is asked for at once
        F.Engine.changed()
        return true
    end
    return false
end

-- My bids
-- The game's Bids list is asked for every minute while the auction house is open and a bid runs
-- (or My bids is shown), and read on BIDS_UPDATED. It tells for each auction whether the player
-- leads and the next bid the house takes. Bids placed in the game's own window are tracked too.
B.LIVE_EVERY = 60
B.BAND_MAX = { [0] = 1800, [1] = 7200, [2] = 43200, [3] = 172800 }
B.MAIL_GRACE = 3600 -- seconds after an auction's latest end for its "won" line or mail

function B.step()
    if not F.AH.isOpen() or F.Engine.clock() < (B.liveDue or 0) then
        return
    end
    local bids = char().bids
    local running = bids ~= nil and next(bids) ~= nil
    local shown = F.Engine.screen().section == "mybids"
    -- Like a purchase, the query waits for a sniper browse or a post (AUCTION_CREATED) still
    -- unanswered: the game queues a message behind an unanswered one, and on WoW Forever some are
    -- never answered. The throttle is asked last: after a long "not ready" it lets one message
    -- through, which a query that is not sent must not use up.
    if
        (running or shown)
        and not F.Deals.searching()
        and not F.Scan.blocking()
        and not F.Trade.busy()
        and not (F.Sniper.inFlight and F.Sniper.inFlight())
        and not (F.Trade.postingNow and F.Trade.postingNow())
        and F.AH.ready()
    then
        B.liveDue = F.Engine.clock() + B.LIVE_EVERY
        F.Engine.try("AH.queryBids", F.AH.queryBids)
    end
end

function B.onLive()
    local ok, list = pcall(F.AH.bids)
    if not ok or type(list) ~= "table" then
        return
    end
    local c = char()
    c.bids = c.bids or {}
    local now = F.Engine.clock()
    local scope = F.Engine.scope()
    local seen = {}
    for _, r in ipairs(list) do
        seen[r.auctionID] = true
        local b = c.bids[r.auctionID]
        if not b and r.id then
            -- A bid placed in the game's own window: its worth is reckoned like any bid's.
            b = { qty = 1, amount = r.bid, at = now, native = true }
            c.bids[r.auctionID] = b
        end
        if b and (not b.scope or b.scope == scope) then
            b.scope = scope
            if named(r) then
                b.owner, b.owners = r.owner, r.owners
            end
            -- Read before its item is loaded, a bid has no key or name yet: a later read fills them
            -- in, and the item is kept for its "won" line (B.won).
            if not b.key and r.id then
                b.key, b.id, b.link = F.AH.keyFor(r.id, r.link), r.id, r.link
            end
            -- A bid sent before its item was loaded has its name from the key, in small letters. The
            -- list's link has the real one, or reads "[]" until then.
            local linked = U.linkName(r.link)
            if linked and linked ~= "" then
                b.name = linked
            elseif not U.realName(b.name, b.key) then
                b.name = r.id and U.itemInfo(r.id) or b.key
            end
            -- A rebid sent from My bids counts once the list shows it: the highest bid reached its
            -- amount, or the server names the player as the highest bidder. Not shown in time, or
            -- another player named as leading, it was not taken and the last amount the house took
            -- stays (B.answer).
            local p = b.pending
            if p then
                if r.leading == true or U.finite(r.bid) and r.bid >= p.amount then
                    b.amount, b.pending = p.amount, nil
                    commitPlan(b, p.planExtra)
                    if not b.counted then
                        hold(b, b.amount)
                    end
                elseif r.leading == false or now - (p.at or 0) > B.PENDING then
                    b.pending = nil
                end
            end
            local leading = r.leading
            if leading and not b.pending and U.finite(r.bid) and U.finite(b.amount) and r.bid > b.amount then
                b.amount = r.bid -- raised in the game's own window: its mail returns this amount
            end
            if leading == nil then
                -- The highest bidder is not named: the player leads while the highest bid is still
                -- the amount the player bid and the house took (never advise bidding against yourself).
                leading = not U.finite(r.bid) or not U.finite(b.amount) or r.bid <= b.amount
            end
            b.next, b.buyout, b.band = r.minBid, r.buyout, r.band
            if not leading and not b.pending then
                release(b) -- the money came back
            end
            b.outbid = not leading and (b.outbid or now) or nil
            b.seen, b.missed = now, nil
            local latest = now + (B.BAND_MAX[r.band] or B.BAND_MAX[3])
            b.ends = math.min(b.ends or latest, latest)
        end
    end
    -- A bid gone from the list has ended: lost when someone else led it; one the player led waits
    -- for its "won" line or mail (B.won). A bid the list has not shown since it was placed (10
    -- seconds give the server time to list it) was not taken, or its auction ended at once. Missed
    -- while its auction could still run, it is forgotten B.MAIL_GRACE after that auction's latest
    -- end; one first missed later (the house was closed meanwhile) waits for its mail like the
    -- others (B.prune).
    for id, b in pairs(c.bids) do
        if (not b.scope or b.scope == scope) and not seen[id] and now - (b.at or 0) > 10 then
            if b.outbid then
                finishBid(id, b, "lost")
            elseif not b.seen then
                b.missed = b.missed or now
                if b.ends and b.missed < b.ends and now > b.ends + B.MAIL_GRACE then
                    release(b)
                    c.bids[id] = nil
                end
            end
        end
    end
    B.liveAt, liveByScope[scope] = now, now
    F.Sellers.onBids(scope, seen)
    F.Engine.changed()
end

-- Highest bid on `qty` units worth `value` (money they bring, B.value x qty) that still leaves the
-- minimum profit and return of Settings: a bid costs nothing when outbid (the money comes back), so
-- bidding again pays whenever winning at that price would.
function B.maxBid(value)
    return F.Market.maxBuy(value, "auction", F.db.settings)
end

-- A bid can be left in the purchase planner until its buying window opens.
-- Plans use the same validated shape as shopping-list plans.
function B.setPlan(auctionID, plan)
    local b = char().bids and char().bids[auctionID]
    if not b then
        return false
    end
    local old = b.plan
    b.plan = F.Shopping.cleanPlan(plan)
    if b.plan and old then
        b.plan.spent, b.plan.day, b.plan.today = old.spent, old.day, old.today
    end
    F.Engine.changed()
    return true
end

function B.planWaiting(b, now)
    local p = b and b.plan
    if type(p) ~= "table" or not F.Shopping or not F.Shopping.waiting then
        return nil
    end
    local why, arg = F.Shopping.waiting(b.key, now, { plan = p })
    now = now or F.Engine.clock()
    local today = math.floor(now / 86400)
    local reserved = b.pending and b.pending.planExtra or 0
    if p.budget and (p.spent or 0) + reserved >= p.budget then
        return "budget"
    end
    if p.perDay and p.day == today and (p.today or 0) + (reserved > 0 and 1 or 0) >= p.perDay then
        return "today"
    end
    return why, arg
end

-- The buttons and the final click use the same spending limits. A buyout only
-- needs the part of its price the auction house does not already hold.
local function answerAmount(b, how, wallet)
    local amount = how == "buyout" and b.buyout or how == "rebid" and b.next
    if not amount then
        return nil, "verify_first"
    end
    if b.cap and amount > b.cap then
        return nil, "over_cap"
    end
    local extra = math.max(0, amount - (b.counted or 0))
    if b.plan and b.plan.budget and (b.plan.spent or 0) + extra > b.plan.budget then
        return nil, "planned_later"
    end
    if amount > wallet then
        return nil, "no_money"
    end
    -- One deal is about the whole price of the auction, a visit only about the gold still to leave.
    if amount > F.Deals.budget() or F.Trade.overLimit(extra) then
        return nil, "spend_limit"
    end
    return amount
end

-- Every bid of the player with its state and the advice:
--   status   leading | outbid | ended (gone from the game's Bids list; the mail tells) | won | lost
--   advice   rebid    outbid, and the next bid still leaves the minimum profit
--            buyout   outbid or leading with hours left, and the buyout still leaves it: other
--                     bidders get hours to come back, the buyout ends the auction now
--            hold     leading: nothing to do
--            let_go   outbid past what the item is worth to you
--            no_money the next bid is more than you have
--            spend_limit  the price goes over One deal or what the visit may still spend
function B.mine()
    local c = char()
    local scope = F.Engine.scope()
    local history = F.Data.market(F.db, scope).history
    local wallet = F.Engine.wallet()
    local minProfit = F.Market.thresholds(F.db.settings).minProfit
    local out = {}
    for id, b in pairs(c.bids or {}) do
        local item = U.parseKey(b.key or "")
        local unit = item and B.value(b.key, item.id, history)
        local value = unit and unit * (b.qty or 1) or b.value
        local row = {
            auctionID = id,
            seller = F.Sellers.status(b, b.scope),
            key = b.key,
            id = item and item.id,
            name = b.name,
            qty = b.qty or 1,
            mine = b.amount,
            next = b.next,
            buyout = b.buyout,
            band = b.band,
            value = value,
            at = b.at,
            live = true,
            plan = b.plan,
            cap = b.cap,
        }
        row.maxBid = B.maxBid(value)
        -- The player's own limit for this auction (My bids, Bid up to) caps what the advice bids.
        row.cap = b.cap
        if b.cap and (not row.maxBid or b.cap < row.maxBid) then
            row.maxBid = b.cap
        end
        -- A bid plan limits only new money. Keep the amount already held on
        -- the auction available, then cap the next answer by the plan's
        -- remaining budget. This keeps the advice and the action in sync.
        local waiting, waitingArg = B.planWaiting(b)
        row.waiting = waiting
        row.waitingArg = waitingArg
        if b.plan and b.plan.budget and row.maxBid then
            local reserved = b.pending and b.pending.planExtra or 0
            local remaining = math.max(0, b.plan.budget - (b.plan.spent or 0) - reserved)
            row.maxBid = math.min(row.maxBid, (b.counted or 0) + remaining)
        end
        if b.outbid then
            row.status = "outbid"
        elseif gone(b) then
            row.status = "ended"
        else
            row.status = "leading"
        end
        local buyoutPays = b.buyout and row.maxBid and b.buyout <= row.maxBid
        if row.seller == "blocked" then
            row.advice = "ignored"
        elseif row.status == "outbid" then
            if buyoutPays and (b.band or 3) >= 2 then
                row.advice, row.price = "buyout", b.buyout
            elseif b.next and row.maxBid and b.next <= row.maxBid then
                row.advice, row.price = b.next > wallet and "no_money" or "rebid", b.next
            elseif buyoutPays then
                row.advice, row.price = "buyout", b.buyout
            elseif b.next then
                row.advice = "let_go"
            end
        elseif row.status == "leading" then
            row.advice = buyoutPays and (b.band or 0) >= 2 and "buyout" or "hold"
            row.price = row.advice == "buyout" and b.buyout or b.amount
        end
        if row.advice == "buyout" and b.buyout > wallet then
            row.advice = "no_money"
        end
        if waiting then
            row.advice, row.price = "planned_later", nil
        end
        if
            not waiting
            and row.status ~= "ended"
            and row.seller ~= "blocked"
            and not (b.pending and F.Engine.clock() - (b.pending.at or 0) <= B.PENDING)
        then
            local again, whyBid = answerAmount(b, "rebid", wallet)
            local whole, whyBuy = answerAmount(b, "buyout", wallet)
            row.canBid = row.status == "outbid" and again ~= nil
            row.canBuy = whole ~= nil
            -- The price a spending limit holds back: the page names the reason beside a dead button.
            row.overLimit = row.status == "outbid" and whyBid == "spend_limit" and b.next
                or whyBuy == "spend_limit" and b.buyout
                or nil
            if (row.advice == "rebid" and whyBid or row.advice == "buyout" and whyBuy) == "spend_limit" then
                row.advice = "spend_limit"
            end
        end
        row.profit = value and row.price and value - row.price or nil
        if row.profit and row.profit < minProfit and row.advice == "hold" then
            row.thin = true
        end
        if not b.scope or b.scope == scope then
            out[#out + 1] = row
        end
    end
    for i = #(c.bidLog or {}), 1, -1 do
        local l = c.bidLog[i]
        if F.Engine.clock() - (l.ended or 0) <= 2 * 86400 then
            local item = U.parseKey(l.key or "")
            out[#out + 1] = {
                auctionID = l.auctionID,
                key = l.key,
                id = item and item.id,
                name = l.name,
                qty = l.qty or 1,
                mine = l.amount,
                value = l.value,
                status = l.outcome,
                profit = l.outcome == "won" and l.value and l.amount and l.value - l.amount or nil,
                at = l.ended,
            }
        end
    end
    return out
end

-- The answer to an outbid: bid the next amount the house takes, or buy the auction out.
-- The most the player will bid on one of their auctions (nil: no limit of their own).
function B.setCap(auctionID, cap)
    local b = char().bids and char().bids[auctionID]
    if not b then
        return false
    end
    b.cap = U.finite(cap) and cap > 0 and math.floor(cap) or nil
    F.Engine.changed()
    return true
end

-- `shown`: the amount the page names for it. The list of bids can raise the next bid a moment before the page is
-- drawn again, and that click would have bid the new amount unseen.
function B.answer(auctionID, how, shown)
    local c = char()
    local b = c.bids and c.bids[auctionID]
    -- An auction gone from the game's Bids list is over: a bid would fail, and its amount would
    -- replace the one the "won" mail is booked with.
    if not b or b.scope and b.scope ~= F.Engine.scope() or gone(b) or F.Sellers.status(b) == "blocked" then
        return false, "nothing_to_bid"
    end
    local now = F.Engine.clock()
    -- One answer at a time: the last one is still waiting for the Bids list to show it.
    if b.pending and now - (b.pending.at or 0) <= B.PENDING then
        return false, "buy_busy"
    end
    -- A stale pending request was not accepted. Drop its reservation before
    -- checking the plan so a retry can use the same budget and daily slot.
    if b.pending then
        b.pending = nil
    end
    if B.planWaiting(b, now) then
        return false, "planned_later"
    end
    local amount, reason = answerAmount(b, how, F.Engine.wallet())
    if not amount then
        return false, reason
    end
    if shown and amount > shown then
        F.Engine.urgent = true
        F.Engine.changed()
        return false, "bid_changed"
    end
    if not F.AH.isOpen() or not F.Trade.wayFree() then
        return false, "buy_busy"
    end
    -- Like a purchase, the server takes a bid only right after a search of its item and drops it
    -- without an answer otherwise (sendBid): the item is searched again, and the next click bids.
    local item = U.parseKey(b.key or "")
    local id = b.id or item and item.id
    if id and not F.AH.searchedLast(id) then
        if b.key then
            B.check(b.key)
        end
        return false, "buy_recheck"
    end
    if not pcall(F.AH.bid, auctionID, amount) then
        return false, "error"
    end
    -- Sent, not yet taken: the amount waits in b.pending until the Bids list shows it (B.onLive).
    -- Taken at once as the bid's amount, a dropped rebid read as leading against the rival's bid.
    local planExtra = b.plan and math.max(0, amount - (b.counted or 0)) or nil
    hold(b, amount)
    b.pending = {
        amount = amount,
        at = now,
        buyout = how == "buyout" or nil,
        planExtra = planExtra,
    }
    b.at, b.outbid, b.seen, b.missed = now, nil, nil, nil
    b.next = nil
    B.liveDue = F.Engine.clock() + 2
    F.Engine.notify(how == "buyout" and "bid_bought" or "bid_placed")
    F.Engine.changed()
    return true
end

function B.open()
    local out = {}
    for id, b in pairs(char().bids or {}) do
        out[#out + 1] = { auctionID = id, key = b.key, name = b.name, amount = b.amount, at = b.at }
    end
    table.sort(out, function(a, b)
        return a.at > b.at
    end)
    return out
end

-- Bids older than two days are closed (the mail was missed): lost when outbid, else forgotten.
function B.prune()
    local c = char()
    for id, b in pairs(c.bids or {}) do
        if F.Engine.clock() - (b.at or 0) > 2 * 86400 then
            if b.outbid then
                finishBid(id, b, "lost")
            else
                release(b)
                c.bids[id] = nil
            end
        end
    end
end
