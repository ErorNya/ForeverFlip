-- What the mail and the merchant say about past sales and purchases, booked into the journal and the stock,
-- and the repairs of entries older versions wrote. Adds to F.Trade and loads after Trade.lua.
local F = ForeverFlip
local U = F.Util
local T = F.Trade
local settleAwaited = T.shared.settleAwaited
local takeAwaited = T.shared.takeAwaited

local function clock()
    return F.Engine.clock()
end

local function char()
    return F.Engine.char()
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
    bookInvoice(c, inv.item, inv.count, net, clock(), inv.bid / math.max(1, inv.count))
end

-- The listings an invoice can be of. The mail gives a name alone, and on Retail the item levels of one piece and the
-- quality ranks of one reagent share theirs: the one with the price paid (`unit`, before the cut) comes first.
local function listingsOf(c, name, unit)
    local out, key, several = {}, nil, false
    for _, l in ipairs(c.listings) do
        if string.lower(l.name or "") == name then
            out[#out + 1] = l
            several = several or key ~= nil and key ~= l.key
            key = key or l.key
        end
    end
    if several and unit then
        local first, rest = {}, {}
        for _, l in ipairs(out) do
            local to = l.price == unit and first or rest
            to[#to + 1] = l
        end
        for _, l in ipairs(rest) do
            first[#first + 1] = l
        end
        out = first
    end
    return out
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

-- Units of an item the player paid for and still has: they count as sold before those he farmed.
function T.paidUnits(c, key)
    local p = c.positions[key]
    return p and p.qty or 0
end

-- A sale known from its invoice; `late`: booked long after it (F.Data.log).
local function bookSold(c, key, name, qty, amount, at, listing, late)
    F.Farm.onSale(key, qty, amount, T.paidUnits(c, key))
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

function bookInvoice(c, item, count, net, at, unit)
    local inv = { item = item, count = count }
    local r = rateOf(inv.item)
    r.sold = r.sold + inv.count
    local name = string.lower(inv.item)
    -- The purchase behind these units is booked: its buyer invoice is no longer expected. Done
    -- before the early return below, which is the path taken when the owned-auction list has
    -- already booked the sale.
    settleAwaited(c, name, inv.count)
    -- Units already booked from the owned-auction list (T.onOwned) are only matched here.
    local remaining, listings = inv.count, listingsOf(c, name, unit)
    for _, l in ipairs(listings) do
        if remaining > 0 and (l.awaiting or 0) > 0 then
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
    for _, l in ipairs(listings) do
        if l.open > 0 then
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
    for _, l in ipairs(listings) do
        if remaining > 0 and l.open > 0 then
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
    F.Farm.onNamedSale(inv.item, remaining, net * remaining / inv.count) -- posted outside Forever Flip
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

-- The purchase without an answer (T.keepUnknown) this letter can belong to: the one of the same units and price,
-- else one it is a part of, as an order can arrive in several letters. A letter with more units, more money or
-- a dearer unit than the order had is another purchase of the item.
local function unknownOf(c, inv, count)
    local lower, part = string.lower(inv.item), nil
    local each = (inv.bid or 0) / math.max(1, inv.count or 1)
    for i, u in ipairs(type(c.unknown) == "table" and c.unknown or {}) do
        local qty, cost = u.qty or 1, u.cost or 0
        if
            string.lower(u.name or "") == lower
            and count <= qty
            and (inv.bid or 0) <= cost
            and each <= (u.maxUnit or cost)
        then
            if inv.count == qty and inv.bid == cost then
                return i
            end
            part = part or i
        end
    end
    return part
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
    local i = count > 0 and unknownOf(c, inv, count)
    if i then
        T.settle(i, true)
        F.Engine.notify("bought")
        count = takeAwaited(c, inv.item, count)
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
-- of it is booked as a vendor sale. `each` is what the merchant paid for one, `sold` the stack as the
-- buyback list shows it ({ qty, price }; nil when a full list hides it).
function T.onVendorSale(key, qty, each, sold)
    -- Sold by hand: a mark of the anti-undercut (T.fight "vendor") is done with, also for an item
    -- without stock (else the next stock of it, bought for resale, would go to the merchant).
    if type(F.db.toVendor) == "table" then
        F.db.toVendor[key] = nil
    end
    local c = char()
    local p = c.positions[key]
    F.Farm.onSale(key, qty, each * qty, T.paidUnits(c, key))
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
        sold = sold,
    })
    F.Engine.changed()
    return true
end

-- "Auction expired" / "Auction cancelled": the post did not sell, and the item comes back. Its
-- listing no longer counts the units as on sale (else Post next bought would skip them until the
-- listing is forgotten); a cancel Forever Flip made already took them off, and is only matched.
-- `link`: the item in the letter. Retail's quality ranks share a name, and only the item tells them apart.
function T.onFailedPost(name, count, link)
    count = count or 1
    local sent = type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
    local function returned(key)
        local item = sent and U.parseKey(key)
        return not item or item.id == sent
    end
    local r = rateOf(name)
    r.failed = r.failed + count
    local c = char()
    local lower, left = string.lower(name or ""), count
    -- Cancels Forever Flip sent (T.cancelAuction), oldest first: their units were taken off already,
    -- also those no listing waited for, and their deposit is booked by the cancel. The mail shows
    -- that a cancel not seen done yet went through.
    local mine = {}
    for id, rec in pairs(type(c.cancels) == "table" and c.cancels or {}) do
        if string.lower(rec.name or "") == lower and returned(rec.key) then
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
            T.bookCancel(c, id)
        end
    end
    -- Cancels marked on a listing only (sent before the cancels were kept).
    for _, l in ipairs(c.listings) do
        if left > 0 and string.lower(l.name or "") == lower and returned(l.key) and (l.cancelled or 0) > 0 then
            local n = math.min(left, l.cancelled)
            l.cancelled, left = l.cancelled - n, left - n
        end
    end
    local cancelled = count - left
    -- An expired post loses its deposit: it joins the stock's real cost (a cancel's is booked by the
    -- cancel). A post not made by Forever Flip: its deposit estimated for a 24-hour post.
    local lost, key, estimated = 0, nil, false
    for _, l in ipairs(c.listings) do
        if left > 0 and string.lower(l.name or "") == lower and returned(l.key) and (l.open or 0) > 0 then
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
            if not key and returned(k) and mailName(k, p.name) == lower then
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
        F.Plans.changed() -- purchases of a plan may have turned out to be returns
        F.Engine.changed()
    end
end
