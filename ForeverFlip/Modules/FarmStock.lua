-- Merchants: who sells what, where, and what was left on the shelf at the last visit. Kept apart by auction
-- house, merchant and item. Each game has a list of its own. What players saw in a merchant's window there counts, what
-- only another source names is shown and never counted.
local F = ForeverFlip
local U = F.Util
local C = F.Compat
local R = F.FarmRoute
local Farm = F.Farm
local K = {}
F.FarmStock = K

local floor, min, max = math.floor, math.min, math.max

K.version = 0
K.WAIT = 6 * 3600
K.KNOWN = 30 * 86400 -- goods without a limit count as there, or as not sold, this long after a visit
K.DUST = 5 -- pieces to disenchant from one visit
K.OFTEN = 0.5 -- sales a day from which any profit counts
K.RARE = 0.1 -- sales a day under which nothing does; between the two one piece has to bring K.least()
K.NONE, K.ENDLESS = -3, -1 -- "avail" of what he does not sell, and of what never runs out

-- The least profit worth the way to a merchant: 5 silver, or 10 gold where prices are Retail's.
function K.least()
    return F.AH.isRetail() and 100000 or 500
end

-- The bundled list
-- A merchant who walks a long way (walks) is rarely at the spot of the list.
local people, index = {}, nil

local function trader(n)
    local p = people[n]
    if p == nil then
        local line = F.Static.traders and F.Static.traders.npcs[n]
        local id, side, map, spot, walks, name = tostring(line):match("^(%d+) (%S) (%d+) (....) (~?)(.+)$")
        local x, y = nil, nil
        if id then
            x, y = R.unspot(spot)
        end
        p = x and { npc = tonumber(id), side = side, map = tonumber(map), x = x, y = y, name = name } or false
        if p then
            p.walks = walks == "~" or nil
        end
        people[n] = p
    end
    return p or nil
end

local function indexed()
    if not index then
        index = {}
        for n, line in ipairs(F.Static.traders and F.Static.traders.npcs or {}) do
            index[tonumber(line:match("^%d+"))] = n
        end
    end
    return index
end

-- A merchant the player met stands before the list: the place and the name in the client's language.
local met = {}
function K.person(npc)
    local line = F.db.farm and F.db.farm.npcs and F.db.farm.npcs[npc]
    local kept = met[npc]
    if line and kept and kept.line == line then
        return kept.who
    end
    local n = indexed()[npc]
    local listed = n and trader(n)
    -- Lines kept before the side was saved have none.
    local side, map, spot, name = tostring(line or ""):match("^([HA%-]?)(%d+) (....) (.+)$")
    local x, y = nil, nil
    if map then
        x, y = R.unspot(spot)
    end
    if not x then
        return listed or F.FarmAddons.person(npc)
    end
    local who = {
        npc = npc,
        side = listed and listed.side or side ~= "" and side or "-",
        map = tonumber(map),
        x = x,
        y = y,
        name = name,
        walks = listed and listed.walks,
    }
    met[npc] = { line = line, who = who }
    return who
end

local function mySide()
    return UnitFactionGroup and UnitFactionGroup("player") == "Horde" and "H" or "A"
end

-- What the account keeps of a merchant: "side map spot name", without the first space. One characters of both sides
-- have met trades with both.
local function keepPerson(npc, map, x, y, name)
    local npcs, side = Farm.saved().npcs, mySide()
    local before = tostring(npcs[npc] or ""):match("^[HA%-]")
    side = (not before or before == side) and side or "-"
    npcs[npc] = side .. map .. " " .. R.spot(x, y) .. " " .. name:gsub("[\n;]", " ")
end

-- The merchants on a map who deal with the player's side: those of the list and those the player met.
local byMap, onMap = nil, {}
function K.onMap(map)
    local side = mySide()
    if onMap.map == map and onMap.side == side and onMap.version == K.version then
        return onMap.list
    end
    if not byMap then
        byMap = {}
        for _, line in ipairs(F.Static.traders and F.Static.traders.npcs or {}) do
            local npc, at = line:match("^(%d+) %S (%d+)")
            at = tonumber(at)
            byMap[at] = byMap[at] or {}
            byMap[at][#byMap[at] + 1] = tonumber(npc)
        end
    end
    local list, seen = {}, {}
    local function add(npc)
        local who = not seen[npc] and K.person(npc)
        seen[npc] = true
        if who and who.map == map and (who.side == "-" or who.side == side) then
            list[#list + 1] = who
        end
    end
    for _, npc in ipairs(byMap[map] or {}) do
        add(npc)
    end
    for npc in pairs(F.db.farm and F.db.farm.npcs or {}) do
        add(npc)
    end
    table.sort(list, function(a, b)
        return a.npc < b.npc
    end)
    onMap = { map = map, side = side, version = K.version, list = list }
    return list
end

local goods = {}
-- { price of one, text, from, to (where those who never run out stand in the text), old (the ! before those of them
-- whom no player of this game saw with it) } of the bundled list. Twelve
-- thousand sellers as tables would take a megabyte, so they are read from the text when somebody asks.
local function good(item)
    local g = goods[item]
    if g == nil and F.Static.traders then
        local text = F.Static.traders.goods[item]
        local price, from, to = tostring(text or ""):match("^([%d%.]+) ()%S*()")
        g = price and { price = tonumber(price), text = text, from = from, to = to - 1 } or false
        if g then
            g.old = text:sub(from, g.to):find("!", 1, true)
            g.old = g.old and from + g.old - 1 or to
        end
        goods[item] = g
    end
    return g or nil
end
K.good = good

-- Calls seller(line, limit, wait in seconds, seen by players of this game) for each merchant of an item, until it
-- answers true.
local function each(g, seller)
    for at = g.from, g.old - 1, 2 do
        if seller(R.read2(g.text, at) + 1, nil, nil, true) then
            return
        end
    end
    for at = g.old + 1, g.to, 2 do
        if seller(R.read2(g.text, at) + 1) then
            return
        end
    end
    local at = g.to + 1
    while at do
        local _, last, who, limit, wait, old = g.text:find("^ (%S%S)(%d+):(%d+)(!?)", at)
        -- No minutes: it is known that he has few, but not when they are back.
        wait = wait and tonumber(wait) > 0 and tonumber(wait) * 60 or nil
        if not last or seller(R.read2(who, 1) + 1, tonumber(limit), wait, old == "") then
            return
        end
        at = last + 1
    end
end
K.each = each

-- How many pieces a merchant sells at once: as the last window had it, else by the list. The game keeps it for the
-- item, whoever sells it.
local function listedLot(item)
    local lots = F.Static.traders and F.Static.traders.lots
    return lots and lots[item] or 1
end

function K.lot(item)
    local seen = F.db.farm and F.db.farm.lots
    return seen and seen[item] or listedLot(item)
end

-- The full price of what a merchant of the player's side never runs out of.
function K.always(item)
    local g, side, price = good(item), mySide(), nil
    if g and g.to >= g.from then
        each(g, function(n, limit)
            local listed = trader(n)
            price = not limit and listed and (listed.side == "-" or listed.side == side) and g.price or nil
            return price or limit
        end)
    end
    return price
end

-- Shelves
-- "item,price,avail,most,at,gone,wait;"
local shelves, EMPTY = {}, {}
local FIELDS = "(%d+),([%d%.]+),(%-?%d+),(%d+),(%d+),(%d+),(%d+);"

local function house()
    local scope = F.Engine.scope()
    F.db.stock = type(F.db.stock) == "table" and F.db.stock or {}
    F.db.stock[scope] = type(F.db.stock[scope]) == "table" and F.db.stock[scope] or {}
    return F.db.stock[scope], scope
end

-- Not to be written to.
function K.shelf(npc)
    local saved, scope = house()
    local text = saved[npc]
    if not text then
        return EMPTY
    end
    local key = scope .. "/" .. npc
    local kept = shelves[key]
    if kept and kept.text == text then
        return kept.list
    end
    local list = {}
    for item, price, avail, most, at, gone, wait in tostring(text or ""):gmatch(FIELDS) do
        -- -2 was written for goods the client had not loaded yet: nobody knows whether he sells them.
        if avail ~= "-2" then
            list[tonumber(item)] = {
                price = tonumber(price),
                avail = tonumber(avail),
                most = tonumber(most),
                at = tonumber(at),
                gone = tonumber(gone),
                wait = tonumber(wait),
            }
        end
    end
    shelves[key] = { text = text, list = list }
    return list
end

local function save(npc, list)
    local saved, scope = house()
    local ids, out = {}, {}
    for item in pairs(list) do
        ids[#ids + 1] = item
    end
    table.sort(ids)
    for i, item in ipairs(ids) do
        local e = list[item]
        out[i] =
            string.format("%d,%.10g,%d,%d,%d,%d,%d;", item, e.price, e.avail, e.most, e.at, e.gone or 0, e.wait or 0)
    end
    local text = #out > 0 and table.concat(out) or nil
    saved[npc] = text
    shelves[scope .. "/" .. npc] = { text = text, list = list }
    K.version = K.version + 1
    K.sold = nil
end

-- What one of an item brings above its merchant price, by the best way out: the auction house, or its dust for
-- who can disenchant. Returns the gain, the quote, and "disenchant" with the value then. `q`: the quote where the key is
-- known better than from the item alone.
function K.gain(item, price, q)
    q = q or Farm.quoteID(item)
    local net = q.net
    if q.kind == "gear" or not q.kind and F.AH.kindOf(item) == "gear" then
        local dust = F.Disenchant.canDisenchant() and F.Disenchant.value(item)
        if U.finite(dust) and dust > (net or 0) then
            return dust - price, q, "disenchant", dust
        end
    end
    return net and net - price or nil, q
end

-- An item that binds when picked up is no use to the auction house.
local function binds(id)
    return select(14, U.itemInfo(id)) == 1
end

-- Whether a good is worth buying at `price` to sell on. The map, the Vendors page, the trip and the merchant's own
-- window ask here and nowhere else, so that none of them names a good another leaves out. What a run came for
-- (`wanted`) stays on the list when it brings less than it did at the start.
-- Returns what one brings, the quote, the pieces of a day, "disenchant" with the value, and the sales a day to count on.
function K.judge(item, price, now, q, wanted)
    local gain, exit, value
    gain, q, exit, value = K.gain(item, price, q)
    local worth = gain and (wanted or gain >= K.least())
    if exit and not worth then
        gain, exit, value = q.net and q.net - price, nil, nil
    end
    if not gain or gain <= 0 or binds(item) then
        return nil
    elseif exit then
        return gain, q, K.DUST, exit, value
    end
    local sold = q.perDay or 0
    local counted = sold * F.Deals.trust(q.key, now)
    if counted >= K.OFTEN or worth and sold >= K.RARE then
        return gain, q, max(1, floor(counted)), nil, nil, counted
    end
end

-- The units that go before new ones: what the characters hold, or what was bought for resale, whichever is more, and
-- what a merchant still has to hand over.
function K.held(item, key)
    local position = F.Engine.char().positions[key]
    return max(Farm.holding(item, key), position and position.qty or 0) + F.Merchant.underWay(key)
end

-- How many to buy of `want`: no more than he has, than the gold for one item reaches, and in his whole lots.
function K.amount(want, shelf, lot, gold, price)
    local n = min(want, shelf or math.huge, gold and floor(gold / price) or math.huge)
    return max(0, floor(n / lot) * lot)
end

local function soldOut(e, now)
    if e.avail ~= 0 or (e.gone or 0) == 0 or now < e.at or now - e.at > K.WAIT then
        e.gone = now
    end
    e.avail, e.at = 0, now
end

local function observe(e, avail, whole, now)
    if e.at and (now < e.at or now - e.at > K.WAIT) or avail < 0 then
        e.intervals, e.start, e.gone = nil, nil, 0
    end
    if avail == 0 then
        soldOut(e, now)
        if whole and not e.start then
            e.start = now
        end
    else
        local elapsed = e.start and now - e.start
        if whole and e.avail == 0 and avail > 0 and elapsed and elapsed >= 60 and elapsed <= K.WAIT then
            local times = e.intervals or {}
            times[#times + 1] = elapsed
            if #times > 7 then
                table.remove(times, 1)
            end
            e.intervals = times
        end
        e.gone, e.start = 0, nil
    end
    if not whole then
        e.start = nil
    end
end

-- A merchant's open window tells what he has. Once all of it is there (`whole`) it also tells what he does not have:
-- the game takes what has sold out off the window, so goods that run out are likely back and the rest he does not sell.
-- `rows`: { { id, price (of one), avail (pieces, -1 without a limit) } }.
function K.learn(npc, name, rows, whole, now)
    if not npc then
        return
    end
    if not whole and #rows == 0 then
        local _, scope = house()
        shelves[scope .. "/" .. npc] = nil
        return
    end
    now = now or F.Engine.clock()
    local map, x, y = C.playerSpot()
    if map and type(name) == "string" then
        keepPerson(npc, map, x, y, name)
    end
    if whole then
        Farm.saved().opened[npc] = now
    end
    local list, there = U.copy(K.shelf(npc)), {}
    if not whole then
        for _, e in pairs(list) do
            e.start = nil
        end
    end
    local shown, listed = {}, K.listed(npc)
    for _, row in ipairs(rows) do
        there[row.id] = true
        if row.lot then
            Farm.saved().lots[row.id] = row.lot ~= listedLot(row.id) and row.lot or nil
        end
        local old, line = list[row.id], listed[row.id]
        -- What the list vouches for needs no room of its own until it pays. All the rest is kept, also what brings
        -- nothing today: its price may rise, and then the map has to know who sells it.
        local vouched = line and line.known and line.limit == 0
        if not binds(row.id) and (row.avail >= 0 or old or not vouched or (K.gain(row.id, row.price) or 0) > 0) then
            local e = old or { most = 0, gone = 0, wait = 0 }
            observe(e, row.avail, whole, now)
            e.price, e.avail, e.at = row.price, row.avail, now
            e.most = max(e.most or 0, row.avail)
            list[row.id] = e
            if row.avail >= 0 then
                shown[#shown + 1] = { item = row.id, avail = row.avail }
            end
        end
    end
    if whole then
        for item in pairs(listed) do
            if not there[item] and not list[item] then
                list[item] = { price = good(item).price, avail = K.NONE, most = 0, at = now, gone = 0, wait = 0 }
            end
        end
        for item, e in pairs(list) do
            if not there[item] and K.runsOut(npc, item, e) then
                observe(e, 0, false, now)
                -- Others are told of what was seen here before, or what pays. The rest of the list is no news to them.
                if (e.most or 0) > 0 or (K.gain(item, e.price) or 0) >= K.least() then
                    shown[#shown + 1] = { item = item, avail = 0 }
                end
            elseif not there[item] then
                e.avail, e.at, e.gone = K.NONE, now, 0
                e.start, e.intervals = nil, nil
            end
        end
    end
    save(npc, list)
    return shown
end

-- Whether the player has read all of his window lately: then nothing he sells is missing here.
function K.opened(npc, now)
    local at = tonumber(Farm.saved().opened[npc])
    now = now or F.Engine.clock()
    return at ~= nil and now >= at and now - at <= K.KNOWN
end

-- The goods of a merchant by the bundled list: { [item] = { limit = how many he has, or 0 where they never run out,
-- known = players saw it in his window } }.
local lists = {}
function K.listed(npc)
    if not lists[npc] then
        local out, line = {}, indexed()[npc]
        for item in pairs(line and F.Static.traders.goods or {}) do
            each(good(item), function(n, limit, _, known)
                if n == line then
                    out[item] = { limit = limit or 0, known = known or nil }
                    return true
                end
            end)
        end
        lists = { [npc] = out } -- only of the merchant at hand
    end
    return lists[npc]
end

-- Whether a merchant has only a few of an item, by his window (`e`) or by the list.
function K.runsOut(npc, item, e)
    local line = K.listed(npc)[item]
    return e and e.most > 0 or line ~= nil and line.limit > 0
end

-- What is known of an item at a merchant
-- What players of this game saw in his window and never runs out is there for everybody. Of what he has few of nobody
-- can tell from a list whether one is left.
local function byList(seller)
    if seller and seller.known and not seller.limit then
        return "in", { avail = K.ENDLESS, others = true }
    end
    return "new", nil
end

-- Returns the word of the Status column and the row: "in" (n pieces), "one", "out", "no", "told", "new".
function K.state(npc, item, seller, now)
    now = now or F.Engine.clock()
    local own = K.shelf(npc)[item]
    local told = F.FarmShare and F.FarmShare.shelf(npc, item)
    local e, by = own, 0
    if told and (not own or told.at > own.at) then
        e, by = told, told.n
    end
    if not e then
        return byList(seller)
    end
    local info = { at = e.at, avail = e.avail, by = by }
    local times = by == 0 and e.intervals
    if times and #times >= 3 and e.avail == 0 and now >= e.at and now - e.at <= K.WAIT then
        info.interval = F.Market.median(U.copy(times))
        info.samples = #times
    end
    info.estimated = seller and (seller.wait or 0) > 0 or false
    info.wait = info.estimated and seller.wait or K.WAIT
    info.since = by == 0 and e.gone and e.gone > 0 and e.gone <= e.at and e.gone or e.at
    if e.avail == 0 and e.at >= info.since + info.wait then
        info.estimated = false
    end
    if by == 1 then
        return "told", info
    end
    local age = now - e.at
    if e.avail == K.NONE then
        return age <= K.KNOWN and "no" or "new", info
    elseif e.avail == K.ENDLESS then
        if age <= K.KNOWN then
            return "in", info
        end
        return byList(seller)
    elseif age >= info.wait or e.avail == 0 and info.estimated and now >= info.since + info.wait then
        info.back = e.avail == 0
        return "new", info
    elseif e.avail == 0 then
        return "out", info
    end
    return e.avail == 1 and "one" or "in", info
end

-- What his window said goes before the list.
local function byWindow(s, item)
    local own = K.shelf(s.who.npc)[item]
    s.price = own and own.price or s.price
    s.limit = own and own.avail >= 0 and max(own.most, own.avail) or s.limit
    return s
end

-- Every merchant known to sell an item, of the player's side.
function K.sellers(item)
    local out, seen, side = {}, {}, mySide()
    local g = good(item)
    -- What nobody has seen costs what the page of materials expects too: the game's price less the own discount.
    local price = g and F.Crafting.lessDiscount(g.price)
    if g then
        each(g, function(n, limit, wait, known)
            local listed = trader(n)
            if listed then
                seen[listed.npc] = true
                if listed.side == "-" or listed.side == side then
                    out[#out + 1] =
                        { who = K.person(listed.npc), price = price, limit = limit, wait = wait, known = known or nil }
                end
            end
        end)
    end
    for _, npc in ipairs(K.met()[item] or {}) do
        local p = not seen[npc] and K.person(npc)
        if p and (p.side == "-" or p.side == side) then
            seen[npc] = true
            out[#out + 1] = { who = p, limit = nil, met = true }
        end
    end
    for _, p in ipairs(g and F.FarmAddons.sellers(item) or {}) do
        if not seen[p.npc] and (p.side == "-" or p.side == side) then
            out[#out + 1] = { who = p, price = price, from = p.from }
        end
    end
    for _, s in ipairs(out) do
        byWindow(s, item)
    end
    return out
end

-- Everything known of these merchants: { [npc] = { [item] = seller } }. The list goes by items, so one pass over it
-- serves all of them, and that of a map (K.onMap) is kept: its prices are asked for again every minute.
local stocked = {}
function K.stocks(people)
    local off = F.Crafting.merchantDiscount() or 0
    if stocked.people == people and stocked.version == K.version and stocked.off == off then
        return stocked.out
    end
    local out, lines = {}, {}
    for _, who in ipairs(people) do
        out[who.npc] = {}
        local n = indexed()[who.npc]
        if n then
            lines[n] = who
        end
    end
    local item, price
    local function take(n, limit, wait, known)
        local who = lines[n]
        if who then
            out[who.npc][item] =
                byWindow({ who = who, price = price, limit = limit, wait = wait, known = known or nil }, item)
        end
    end
    for id in pairs(next(lines) and F.Static.traders.goods or {}) do
        local g = good(id)
        item, price = id, F.Crafting.lessDiscount(g.price)
        each(g, take)
    end
    for _, who in ipairs(people) do
        for id in pairs(K.shelf(who.npc)) do
            out[who.npc][id] = out[who.npc][id] or byWindow({ who = who, met = true }, id)
        end
    end
    if people == onMap.list then
        stocked = { people = people, version = K.version, off = off, out = out }
    end
    return out
end

-- Where to buy what never runs out: the merchant of the player's side nearest to him, or the first of the list
-- where nobody can tell the way.
function K.nearest(item)
    local me, best, least = F.FarmTrip.me(), nil, nil
    local now = F.Engine.clock()
    for _, s in ipairs(K.sellers(item)) do
        local own = K.shelf(s.who.npc)[item]
        local none = own and own.avail == K.NONE and now - own.at <= K.KNOWN -- his window was read, and it is not there
        if not s.limit and s.price and not none then
            local way = me and F.FarmTrip.between(me, s.who) or 1e6
            -- Of one who walks a long way, or whom only another addon names, nobody knows that he is there. One in whose
            -- window players saw it is worth a longer way than one known from the older game.
            way = way + ((s.who.walks or s.from) and 1e7 or not (s.known or s.met) and 500 or 0)
            if not best or way < least or way == least and s.who.npc < best.npc then
                best, least = s.who, way
            end
        end
    end
    return best
end

-- The goods seen at merchants of this house: { [item] = { npc, ... } }.
function K.met()
    if K.sold and K.soldAt == F.Engine.scope() then
        return K.sold
    end
    local out = {}
    for npc in pairs((house())) do
        for item in pairs(type(npc) == "number" and K.shelf(npc) or {}) do
            out[item] = out[item] or {}
            table.insert(out[item], npc)
        end
    end
    K.sold, K.soldAt = out, F.Engine.scope()
    return out
end

-- Every item worth a look, for the sliced pass of FarmPlan.
function K.items()
    local out, seen = {}, {}
    for item in pairs(F.Static.traders and F.Static.traders.goods or {}) do
        out[#out + 1], seen[item] = item, true
    end
    for item in pairs(K.met()) do
        if not seen[item] then
            out[#out + 1] = item
        end
    end
    table.sort(out)
    return out
end

local RANK = { ["in"] = 1, one = 1, told = 2, new = 3, out = 4, no = 5 }

-- Of those nobody can vouch for now, the merchants in whose window players saw it come first, then the rest of the list,
-- then one only another addon names. One who walks a long way comes after one who stands still.
local function rank(row)
    local doubt = row.state == "new" and (row.seller.from and 0.6 or not row.seller.known and 0.3) or 0
    return RANK[row.state] + doubt + (row.who.walks and 0.25 or 0)
end

local function before(a, b)
    if not b or a.rank ~= b.rank then
        return not b or a.rank < b.rank
    end
    return a.way < b.way or a.way == b.way and a.who.npc < b.who.npc
end

-- Whether anybody pays more for it than it costs here. Most goods of merchants fail this, and it is told without their
-- sales. The name of gear may still be missing, so that is asked in full.
local function mayPay(item, price)
    return F.AH.kindOf(item) == "gear" or Farm.high(item) > price
end

-- One good at one merchant, as the pages, the map and a run hold it.
local function line(item, s, now, gain, q, day, exit, value)
    local state, info = K.state(s.who.npc, item, s, now)
    return {
        item = item,
        seller = s,
        who = s.who,
        state = state,
        info = info,
        price = s.price,
        gain = gain,
        q = q,
        day = day,
        exit = exit,
        ask = value,
    }
end

-- How many of it to buy: a day of sales less what is held, as at his own window. `want` is what is missing, wherever
-- it is bought.
local function fill(o, gold)
    local info, lot = o.info, K.lot(o.item)
    local shelf = info and info.avail and info.avail > 0 and info.avail or o.seller.limit
    o.shelf = shelf and shelf > 0 and shelf * lot or nil
    o.held = K.held(o.item, o.q.key)
    o.want = max(0, o.day - o.held)
    o.qty = K.amount(o.want, o.shelf, lot, gold, o.price)
    return o
end

-- The line of one item: the merchant to go to and what it brings; nil when it does not pay.
-- `secs(who)` is the time to him, or nil.
function K.offer(item, secs, now)
    local g = good(item)
    now = now or F.Engine.clock()
    -- A window may have asked less than the list, so what was seen in one is not left out by the list's price.
    if g and not K.met()[item] then
        local price = F.Crafting.lessDiscount(g.price)
        if not mayPay(item, price) or not K.judge(item, price, now) then
            return nil
        end
    end
    local best, second, others = nil, nil, 0
    local asked, gain, q, day, exit, value
    for _, s in ipairs(K.sellers(item)) do
        if (s.price or math.huge) ~= asked then
            asked = s.price or math.huge
            gain, q, day, exit, value = K.judge(item, asked, now)
        end
        if gain then
            local row = line(item, s, now, gain, q, day, exit, value)
            row.way = secs(s.who) or math.huge
            row.rank = rank(row)
            others = others + (row.state ~= "no" and 1 or 0)
            if before(row, best) then
                best, second = row, best
            elseif before(row, second) then
                second = row
            end
        end
    end
    if best then
        best.others = others - 1
        best.also = second and second.state ~= "no" and second.who or nil
        fill(best)
    end
    return best
end

-- One good of one merchant, whoever else has it, by the rule of his window: nil when it is not for the player.
-- `gold`: what may go into one item, nil without a limit. `why` says what keeps it out of his window though it pays:
-- "out", "held" or "gold".
function K.at(item, s, now, gold)
    local wanted = s.price and F.Merchant.listed(item, nil, s.price, K.lot(item), s.limit or -1)
    if wanted then
        local o = line(item, s, now, 0, Farm.quote(wanted.key, now))
        o.shop, o.held, o.want, o.qty = wanted.shop, 0, wanted.qty, wanted.qty
        o.why = o.state == "out" and "out" or nil
        return o.state ~= "no" and o or nil
    elseif not s.price or not mayPay(item, s.price) then
        return nil
    end
    local gain, q, day, exit, value = K.judge(item, s.price, now)
    local o = gain and line(item, s, now, gain, q, day, exit, value)
    if not o or o.state == "no" then
        return nil
    end
    fill(o, gold)
    if o.state == "out" then
        o.why = "out"
    elseif o.want < 1 then
        o.why = "held"
    elseif o.qty < 1 then
        o.why = "gold"
        -- Else he sells only more at once than a day of sales takes.
        return K.amount(o.want, o.shelf, K.lot(item)) > 0 and o or nil
    end
    return o
end
