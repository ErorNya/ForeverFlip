-- What to sell to a merchant (Sell all, Sell junk, gear the character cannot use) and the paced sale of it.
-- Adds to F.Trade and loads after Trade.lua.
local F = ForeverFlip
local U = F.Util
local T = F.Trade
local savedName = T.shared.savedName
local bagCounts = T.shared.bagCounts

local function clock()
    return F.Engine.clock()
end

local function char()
    return F.Engine.char()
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

-- Everything to sell at a merchant, stack by stack: every bag item whose Best is "vendor" (Selling page:
-- a merchant pays at least what the auction house leaves, or it was bought for one), resale stock
-- included: once its resale no longer pays, the merchant is the better way and the sale closes the
-- position. Left out: hidden items. What the stock cost decides the way (T.boughtWay) and is not asked
-- again here: with deposits lost on the auction house in it, Selling said Vendor and this list kept the
-- item back. { bag, slot, key, id, count, price, link }, dearest first.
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

-- What the player needs stays out of a sale made with one click: a piece of an equipment set, and as many units as
-- the quests in the log ask for. A stack goes whole, so one that would take a needed unit stays. An item the
-- player sends to a merchant goes all the same. This makes the check for one list: true, the stack stays.
-- `items`: the bags. `stock`: stacks bought for a merchant, which leave whatever the quests ask for. `what`: the list
-- whose names the merchant page shows, nil for a check that is only asked about one item.
local held = {} -- list -> the names it left in the bags (T.heldNames)
-- The quest log is read once a frame: the merchant page makes three lists at each unit bought.
local questFrame, questItems
local function questsAsk()
    local t = GetTime and GetTime()
    if not t or t ~= questFrame then
        questFrame, questItems = t, F.Compat.questItems()
    end
    return questItems
end
local function keeper(what, items, stock)
    local asked, spare, names, told = nil, {}, {}, {}
    if what then
        held[what] = names
    end
    -- Units of the item in the bags beyond what the quests take.
    local function beyond(key, need)
        local units = -need
        for _, b in ipairs(items) do
            if b.key == key and not (stock and stock[b]) then
                units = units + b.count
            end
        end
        return units
    end
    return function(b)
        if T.routeChoice(b.key) == "vendor" then
            return false
        end
        local name = U.itemInfo(b.id) or U.linkName(b.link)
        local stays = F.Compat.inEquipmentSet(b.bag, b.slot)
        if not stays then
            asked = asked or questsAsk()
            local need = name and asked[name]
            if need then
                spare[b.key] = spare[b.key] or beyond(b.key, need)
                stays = spare[b.key] < b.count
                if not stays then
                    spare[b.key] = spare[b.key] - b.count
                end
            end
        end
        if stays and name and not told[name] then
            told[name], names[#names + 1] = true, name
        end
        return stays
    end
end

-- The names the last lists left in the bags, each once.
function T.heldNames()
    local out, told = {}, {}
    for _, names in pairs(held) do
        for _, name in ipairs(names) do
            if not told[name] then
                told[name], out[#out + 1] = true, name
            end
        end
    end
    table.sort(out)
    return out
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

-- Vendor-deal stock is the units bought: the smallest stacks of the item that hold them (bought
-- units merged into a stack of looted ones cannot be told apart). The item's other stacks are
-- judged like any bag item: else farmed units worth more at the auction house went too.
-- Returns stack -> true, and the units those stacks hold by key.
local function vendorStock(items)
    local positions = char().positions
    local smallest, stock, units = {}, {}, {}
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
        local p = positions[b.key]
        if p and p.qty > 0 and p.mode == "vendor" and (units[b.key] or 0) < p.qty then
            units[b.key], stock[b] = (units[b.key] or 0) + b.count, true
        end
    end
    return stock, units
end

-- How many of the `count` units in the bags Sell to vendor takes when Best is "vendor". Fewer than all when only
-- some were bought for a merchant and the others may bring more on the auction house: those wait for the player.
function T.vendorShare(key, id, count)
    local p = char().positions[key]
    if not p or p.mode ~= "vendor" or p.qty >= count or T.routeChoice(key) then
        return count
    end
    if T.sellWay(key, id, count, nil, true) == "vendor" then
        return count
    end
    local _, units = vendorStock(F.AH.merchantItems())
    return math.min(count, units[key] or 0)
end

-- The items the last list left in the bags until the player chooses between the auction house and a merchant.
local waiting = {}
function T.waitingNames()
    return waiting
end

-- Why Sell to vendor leaves a stack in the bags, one after another for the stacks of `items`; nil for a stack it
-- takes. The list and the item's tooltip (T.vendorLeaves) ask the same function: the tooltip said Vendor for a
-- soulbound bag, and the merchant page had nothing to sell. The reasons: "refused" (no merchant buys it, or it has
-- no price), "kept" (the player keeps it), "moving" (the game moves the stack now), "trip" (bought for another
-- house), "own" (bought for the player's own use), "disenchant" (bought for its materials), "bound", "tool",
-- "closed" (a box not opened yet), "needed" (a quest or an equipment set) and "way" (sold another way, or the player
-- has to choose). `ways`: the ways found so far, `needed`: a keeper, `onOpen(stack)`: told of an open choice.
local function leaver(items, stock, needed, ways, slice, onOpen)
    local c, tools = char(), {}
    local counts, spare = bagCounts(items), {}
    local function wayOf(b, loose)
        local cache = loose and ways.loose or ways.whole
        local kept, count = cache[b.key], counts[b.key]
        if not kept or kept.count ~= count then
            local name, _, q = T.sellWay(b.key, b.id, count, slice, loose)
            kept = { count = count, name = name, vendor = T.unitsFor("vendor", name, q, count) }
            cache[b.key] = kept
        end
        return kept
    end
    local function toVendor(b, loose)
        local kept = wayOf(b, loose)
        -- Selling asks the player, or says Vendor for units of which only some were bought for one.
        if kept.name == "undecided" or loose and kept.name ~= "vendor" and wayOf(b, false).name == "vendor" then
            onOpen(b)
        end
        -- A stack goes whole, so one that would take units a recipe needs stays.
        local left = (spare[kept] or kept.vendor) - b.count
        if left >= 0 then
            spare[kept] = left
        end
        return left >= 0
    end
    return function(b, price)
        local choice = T.routeChoice(b.key)
        if not (price and price > 0 and F.AH.accepts(b)) then
            return "refused"
        elseif T.hidden(b.key) then
            return "kept"
        elseif b.locked then
            return "moving"
        elseif F.Transfer.carrying(b.key) then
            return "trip"
        elseif choice == "auction" then
            return b.bound and "bound" or "way"
        elseif stock[b] then
            return not toVendor(b) and "way" or nil
        end
        local p = c.positions[b.key]
        local mode = p and p.mode
        if mode == "shop" then
            return "own"
        elseif mode == "disenchant" then
            if b.bound or choice ~= "vendor" then
                return b.bound and "bound" or "disenchant"
            end
        elseif not F.AH.vendorJunk(b.id) then
            -- An item both routes pay for waits for the player's choice (T.sellWay, T.waitingNames). A bound
            -- item stays, unless a merchant is all it is good for (AH.vendorJunk: read cards).
            if b.bound then
                return "bound"
            elseif not vendorMarked(b.key) then
                if T.keepsTool(b.key, b.id, tools) then
                    return "tool"
                elseif not toVendor(b, mode == "vendor") then
                    return "way"
                end
            end
        end
        if choice == "vendor" then
            return nil
        elseif F.AH.unopened(b) then
            return "closed"
        end
        return needed(b) and "needed" or nil
    end
end

-- Whether the last list left bound items in the bags that a merchant would buy.
T.vendorBound = false

-- `slice`: what the caller's redraw has worked out already (T.quote).
function T.vendorSellList(items, again, slice)
    local age = clock() - vendorWays.at
    if not again or age < 0 or age > WAYS_KEPT then
        vendorWays = { at = clock(), whole = {}, loose = {} }
    end
    items = items or F.AH.merchantItems()
    slice = slice or {}
    local stock = vendorStock(items)
    local out, refused, names, told = {}, 0, {}, {}
    local waits = {}
    waiting, T.vendorBound = {}, false
    local leaves = leaver(items, stock, keeper("all", items, stock), vendorWays, slice, function(b)
        if not waits[b.key] and not T.concealed(b.key, b.id, slice) then
            waits[b.key], waiting[#waiting + 1] = true, U.linkName(b.link) or U.itemInfo(b.id) or b.key
        end
    end)
    for _, b in ipairs(items) do
        local price = F.AH.vendorPrice(b.id, true)
        local why = leaves(b, price)
        if not why then
            out[#out + 1] = saleRow(b, price)
        elseif why == "bound" then
            T.vendorBound = true
        elseif why == "refused" and not F.AH.accepts(b) and (F.AH.clientVendorPrice(b.id) or 0) > 0 then
            -- Priced by the item data (poisons), but a merchant was seen to refuse it: left off the list rather
            -- than offered and refused, and counted so the page can say why it is missing.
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

-- Why the merchant page does not offer an item of the bags whose best way is a merchant (the reasons of leaver), or
-- nil when it offers a stack, or the item is not in the bags. `bound`: the copy looked at is bound, so the free
-- copies beside it do not answer for it. Two more reasons for a bound one, which a button of its own sells: "gear"
-- (the class cannot use it) and "junk" (grey).
function T.vendorLeaves(key, id, bound)
    local items = {}
    for _, b in ipairs(F.AH.merchantItems(id)) do
        if b.key == key then
            items[#items + 1] = b
        end
    end
    local stock = vendorStock(items)
    local leaves = leaver(items, stock, keeper(nil, items, stock), { whole = {}, loose = {} }, {}, function() end)
    local why
    for _, b in ipairs(items) do
        local reason = leaves(b, F.AH.vendorPrice(b.id, true))
        if (b.bound and true or false) == (bound and true or false) then
            if not reason then
                return nil
            elseif reason == "bound" and F.AH.unusableGear(b.id, b.link, b.loc) then
                reason = "gear"
            elseif reason == "bound" and (b.quality or select(3, U.itemInfo(b.link or b.id))) == 0 then
                reason = "junk"
            end
            why = why or reason
        end
    end
    return why
end

-- Every grey item in the bags, as the Sell All Junk button of the game's merchant window takes them:
-- that button went out of sight with the game's window. Left in the bags: what the player keeps, needs or
-- sends to the auction house, a closed box, and stock bought for another use than a merchant.
function T.junkList(items)
    local c, out = char(), {}
    items = items or F.AH.merchantItems()
    local needed = keeper("junk", items)
    for _, b in ipairs(items) do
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
                and (T.routeChoice(b.key) == "vendor" or not F.AH.unopened(b))
                and not needed(b)
            then
                out[#out + 1] = saleRow(b, price)
            end
        end
    end
    table.sort(out, dearestFirst)
    return out
end

-- Equipment in the bags the class can never use (AH.unusableGear), to sell to a merchant: bound
-- pieces, and pieces the auction house would not pay more for. Hidden items, resale stock and what a quest asks for stay.
-- { bag, slot, key, id, count, price, link }, dearest first. Second, the pieces whose materials bring
-- more than the merchant (`disenchant`), for a character who can disenchant them.
function T.unusableGearList()
    local c = char()
    local out, better = {}, {}
    if not F.Compat.caps.container then
        return out, better
    end
    local needed = keeper("gear", F.AH.merchantItems())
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
                    local row = {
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
                    if not needed(row) then
                        list[#list + 1] = row
                    end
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
    F.Farm.onSale(v.key, v.count, v.price, T.paidUnits(c, v.key))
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
            -- The price is what the merchant was expected to pay, until the buyback list shows it.
            sold = { qty = v.count, price = v.price, guess = true },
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
-- is sent again (up to 3 tries) or counted as not sold; the merchant closed or the sale stopped, it stays unsold.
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
            if not closing and not job.stopped and v.tries < 3 then
                table.insert(job.queue, 1, v) -- not taken: sent again
                return
            end
            F.Merchant.cancelExpectedSale(v.id, v.count)
            -- After Stop a stack with tries left says nothing about the merchant: it only stays in the bags.
            if not closing and v.tries >= 3 then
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

-- Stop (Deals.stopAll): nothing is sent any more, not even a stack the merchant did not take the first time. Those
-- he did take are booked by the next steps.
function T.stopVendor()
    local job = T.vendorJob
    if not job then
        return
    end
    job.stopped = true
    dropQueue(job)
    if job.out == 0 then
        finishVendorJob(job)
    end
end

-- True while a vendor sale is under way (Sell all, Sell junk and Gear I can't use wait).
function T.sellingToVendor()
    return T.vendorJob ~= nil
end
