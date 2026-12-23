-- What a Waylaid Crate or a Craftsman's Writ costs to fill (Data/Orders.lua): each of a crate's
-- bundles does, so the cheapest one is the one to give.
local F = ForeverFlip
local O = {}
F.Orders = O

-- { { id, count } ... } of an order item, or nil. The numbers are WoW Forever's items.
function O.of(id)
    local text = id and not F.AH.isRetail() and F.Static.orders[id]
    if not text then
        return nil
    end
    local out = {}
    for count, item in text:gmatch("(%d+)x(%d+)") do
        out[#out + 1] = { id = tonumber(item), count = tonumber(count) }
    end
    return out
end

-- The reputation a writ gives when it is handed in, or nil: the game's data does not name a crate's.
function O.reputation(id)
    local text = id and not F.AH.isRetail() and F.Static.orders[id]
    return text and tonumber(text:match("%+(%d+)")) or nil
end

-- The same rows with prices, the cheapest first and those without a price last: `value` of the whole
-- bundle, `have` in the bags and `cost` of the units still missing. Units already held count in
-- `value`, because they could be sold instead. `priceOf(id)` and `heldOf(id)` answer for one item.
function O.priced(id, priceOf, heldOf)
    local rows = O.of(id)
    for i, r in ipairs(rows or {}) do
        local each = priceOf(r.id)
        r.at, r.have = i, math.min(r.count, math.max(0, heldOf(r.id) or 0))
        if each then
            r.value, r.cost = each * r.count, each * (r.count - r.have)
        end
    end
    table.sort(rows or {}, function(a, b)
        if a.value ~= b.value then
            return a.value ~= nil and (b.value == nil or a.value < b.value)
        end
        return a.at < b.at
    end)
    return rows
end
