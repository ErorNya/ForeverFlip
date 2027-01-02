-- The player's own auctions: the list the game sends, the copy Sync reads, the check whether each is still
-- the cheapest, and cancels with what they cost. Adds to F.Trade and loads after Trade.lua.
local F = ForeverFlip
local U = F.Util
local M = F.Market
local T = F.Trade
local displayName = T.shared.displayName
local setPosting = T.shared.setPosting
local shownOrder = T.shared.shownOrder

local function clock()
    return F.Engine.clock()
end

local function char()
    return F.Engine.char()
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

function T.hasOwnedItem(id)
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

-- Units on sale of the characters whose goods can be sold here, in every house, by item, as last seen there.
function T.listedUnits()
    local now, out = clock(), {}
    for _, who in ipairs(F.Analytics.characters(true)) do
        local snapshots = F.Engine.sharesGoods(who.owner, who.data) and who.data.ownedSnapshots or {}
        for _, snap in pairs(snapshots) do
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

-- Whether a gear auction shows another ending than the listing. Only a name the game gave with the auction
-- counts: without one its key is made of the item's own name, which every ending shares.
local function anotherEnding(a, l)
    local shown, listed = U.levelOf(a.key), U.levelOf(l.key)
    if shown and listed then
        return shown ~= listed
    end
    local name = a.title or U.linkName(a.link)
    if not name or name == "" or not l.name or a.key == l.key then
        return false
    end
    return U.keyName(name) ~= U.keyName(l.name)
end

-- Auctions the game reported as created that no list of the player's auctions showed yet, by ID (T.onSale).
T.unlisted = {}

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
            saleChance = l.saleChance,
            saleHours = l.saleHours,
            perDay = l.perDay,
        })
        F.Engine.notify("posted")
        -- Posted again: the advice to sell it to a merchant (T.fight "vendor") was not taken.
        if type(F.db.toVendor) == "table" then
            F.db.toVendor[l.key] = nil
        end
    end
    l.ids[#l.ids + 1] = auctionID
    T.unlisted[auctionID] = { key = l.key, scope = l.scope, at = clock(), qty = l.auctions == 1 and l.qty or 1 }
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
function T.cancelDeposit(c, a, qty)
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
    local deposit, estimated = T.cancelDeposit(char(), a, a.qty or 1)
    return deposit, estimated, T.cancelFee(a.auctionID)
end

-- The deposits the open auctions of this house hold, of the posts whose deposit is known.
function T.depositsHeld()
    local sum, c = 0, char()
    for _, a in ipairs(T.owned or {}) do
        if not a.sold and a.key then
            local deposit, estimated = T.cancelDeposit(c, a, a.qty or 1)
            sum = sum + (estimated and 0 or deposit)
        end
    end
    return sum
end

-- The player's auction of that number. A stack that sold in part can be in the list twice, the sold part and the
-- rest: the rest is meant, because it can still be cancelled.
function T.ownedAuction(id)
    local sold
    for _, a in ipairs(id and T.owned or {}) do
        if a.auctionID == id then
            if not a.sold then
                return a
            end
            sold = sold or a
        end
    end
    return sold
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
function T.cancelSent(id)
    local list = char().cancels
    return T.cancelled[id] ~= nil or (type(list) == "table" and list[id] ~= nil)
end

-- The lowest price of the player's own auctions of an item, nil without one.
function T.ownCheapest(key)
    local low
    for a in T.eachOwned(key) do
        local price = a.key == key and not a.sold and not T.cancelSent(a.auctionID) and a.price
        if U.finite(price) and price > 0 and (not low or price < low) then
            low = price
        end
    end
    return low
end

-- The cancel did not go through: its units are on sale again, and nothing is booked.
function T.undoCancel(c, id, matched)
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

-- What the auction told as sold was listed at: { key, price = one unit, qty }, with `total` once the list
-- shows it sold. The kept listings also answer away from the auction house. Without the ID the name
-- answers when all its listings have one price and quantity.
T.BID_END = 60
local function listedAs(name, auctionID)
    local id, now, found = auctionID and tostring(auctionID), clock(), nil
    for _, snap in pairs(char().ownedSnapshots or {}) do
        for rowID, row in pairs(snap.rows) do
            if id == rowID or not id and name and string.lower(displayName(row.key)) == string.lower(name) then
                -- A bid wins when the auction ends, and its amount is not the listed price.
                if row.expires - now <= T.BID_END or found and (found.price ~= row.price or found.qty ~= row.qty) then
                    return nil
                end
                found = row
            end
        end
    end
    if found or not id then
        return found
    end
    for a in T.eachOwned() do
        if a.auctionID == auctionID and a.sold and a.key and a.total then
            return a
        end
    end
end

-- The game's line about a sale has no price, and its notice does not say how many units of a stack went.
function T.tellSale(name, count, auctionID)
    local row = listedAs(name, auctionID)
    if not row then
        return
    end
    local L, qty = F.Locale.text, count or (row.total or row.qty == 1) and row.qty
    name = name or displayName(row.key)
    if qty == 1 then
        tell(string.format(L("%s sold for %s."), name, U.exactMoney(row.price)))
    elseif qty then
        tell(string.format(L("%s x%d sold for %s."), name, qty, U.exactMoney(row.total or row.price * qty)))
    else
        local all = U.exactMoney(row.price * row.qty)
        tell(string.format(L("%s sold for %s each, %s if all %d went."), name, U.exactMoney(row.price), all, row.qty))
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
-- Stock saved before Retail gear had its level in the key moves to the level the game shows (F.Data.adoptLevels).
-- Not while a purchase is under way, which holds the key it was made with.
local function adoptLevels(c, seen)
    if F.Compat.gearByLevel() and not T.op then
        F.Data.adoptLevels(F.db, c, function()
            local keys = {}
            for i, thing in ipairs(seen()) do
                keys[i] = thing.key or ""
            end
            return keys
        end)
    end
end

function T.onBags()
    if not F.db then
        return
    end
    local c = char()
    adoptLevels(c, F.AH.merchantItems)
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
function T.bookCancel(c, id)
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
    adoptLevels(c, function()
        return owned
    end)
    local changed = false
    -- A post confirmed late, after the next one was sent, gave its auction ID to that post's listing
    -- (T.onAuctionCreated): the list tells each auction's item. An ID of another item leaves the
    -- listing, and a listing of this house short of IDs takes an auction of its item no listing names.
    -- `byId`: the auctions on sale, or sold when nothing of them is left; `gone`: what sold, a part too.
    local byId, gone, named, sold, scope = {}, {}, {}, {}, F.Engine.scope()
    local snapshot = listingSnapshot(c, scope, not incomplete)
    if snapshot then
        snapshot.complete = not incomplete
    end
    for _, a in ipairs(owned) do
        if a.sold then
            gone[a.auctionID] = a
        end
        if not a.sold or not byId[a.auctionID] then
            byId[a.auctionID] = a
        end
        if
            snapshot
            and not a.sold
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
    for id in pairs(snapshot and incomplete and gone or {}) do
        if byId[id].sold then
            closeListing(snapshot, id)
        end
    end
    for id, post in pairs(T.unlisted) do
        -- A list asked for before the post does not hold it yet.
        if byId[id] or clock() - post.at > 60 or complete ~= false and T.ownedAsked and T.ownedAsked > post.at then
            T.unlisted[id] = nil
        end
    end
    local shortBy, now, cancelled = nil, clock(), {}
    for _, l in ipairs(c.listings) do
        local here = l.scope == nil or l.scope == scope
        local item = here and U.parseKey(l.key)
        for i = #(l.ids or {}), 1, -1 do
            local id = l.ids[i]
            local a = byId[id]
            if a and item and (a.id ~= item.id or item.kind == "gear" and anotherEnding(a, l)) then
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
                if a and gone[id] and not sold[id] and (l.open or 0) > 0 then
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
            -- A part booked as sold before the cancel says nothing about the rest.
            local part = byId[id] and byId[id].sold and (c.booked[id] or math.huge) < rec.at
            if byId[id] and not part then
                local matches = cancelled[id] or {}
                T.undoCancel(c, id, matches)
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
                T.bookCancel(c, id)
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
            F.Farm.onSale(l.key, qty, net, T.paidUnits(c, l.key), l.scope)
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
            T.bookCancel(c, id)
            c.cancels[id] = nil
        end
    end
    if changed then
        F.Engine.notify("sold")
        F.Engine.changed()
    end
    T.noticeUndercuts()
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

-- Why no posting queue would put the item back on sale, nil when one would: the player keeps it, or ignores it and
-- did not buy it to resell. The buttons that take the next auction pass over it, since a cancel would only lose
-- the deposit.
function T.noRepost(key)
    if T.hidden(key) then
        return "kept"
    elseif not F.Shopping.blocked(key) then
        return nil
    end
    -- Of an ignored item only the stock bought to resell is posted (T.toPost). What was bought to use, to
    -- disenchant or for a merchant stays in the bags unless its way is the auction house now.
    local p = char().positions[key]
    if not p or (p.qty or 0) <= 0 or p.mode == "shop" or p.mode == "other" then
        return "ignored"
    end
    local way = "auction"
    if p.mode == "disenchant" then
        way = T.routeChoice(key)
    elseif p.mode == "vendor" then
        local item = U.parseKey(key)
        way = T.routeChoice(key) or item and T.sellWay(key, item.id, p.qty)
    end
    return way ~= "auction" and "ignored" or nil
end

-- Undercut own auctions worth reposting: the repost price would still reach the item's floor.
function T.undercutList()
    local out = {}
    for _, a in ipairs(T.owned or {}) do
        local status, cheapest = T.ownedStatus(a)
        if T.cancelSent(a.auctionID) then
            status = nil -- cancelled, until a list shows the cancel refused
        end
        local item = status == "undercut" and not T.noRepost(a.key) and U.parseKey(a.key)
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
    T.rememberPrice(key, rows)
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

-- A chat line for each own auction a check or a scan shows undercut, once per item and price. They sound too,
-- except an item no posting queue would put up again: there is nothing to answer.
-- `key` (optional): that item's only.
T.toldUndercut = {}
local function noticeNamed()
    T.noticeUndercuts()
    return false
end
function T.noticeUndercuts(key)
    for a in T.eachOwned(key) do
        if a.key and a.price and (not key or a.key == key) and not T.cancelSent(a.auctionID) then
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
                    if not T.noRepost(a.key) then
                        F.Log.sound("undercut")
                    end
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
    return a and a.auctionID and not a.sold and not T.cancelSent(a.auctionID) and F.AH.isOpen() or false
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
        local lost, estimated = T.cancelDeposit(c, a, qty)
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
