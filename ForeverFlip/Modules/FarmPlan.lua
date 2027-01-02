-- What is worth doing now: which material in which zone, which merchant, and how both fit into the player's time.
-- The rows are those of Deals: units, price, profit, units a day, sale chance and a status.
--
-- Working all of it out takes some tens of milliseconds, so it is done in pieces between frames (P.work) and the page
-- shows the last answer until the next one is ready. The first one is made ahead, once the window is open (P.prepare).
local F = ForeverFlip
local U = F.Util
local C = F.Compat
local R = F.FarmRoute
local Farm = F.Farm
local T = F.FarmTrip
local K = F.FarmStock
local P = {}
F.FarmPlan = P

local floor, min, max = math.floor, math.min, math.max

local function L(text)
    return F.Locale.text(text)
end

P.POST = 3 -- minutes to post what a run brought
P.VISIT = 60 -- seconds at a merchant
P.SHIP = 1500 -- seconds to another continent, when nobody knows better
P.LEAST = 10 -- minutes of farming a trip leaves at least
P.TIMES = { 20, 60, 0 }

-- Minutes the player has; 0 for no limit.
function P.time()
    local t = F.db.settings.farmTime
    return (t == 60 or t == 0) and t or 20
end

-- What the character can do
local LINES = { herb = 182, ore = 186, stone = 186, skin = 393, fish = 356 }
local NAMES = { herb = "Herbalism", ore = "Mining", stone = "Mining", skin = "Skinning" }

-- Whether the character can gather a material; if not, what it needs ("Mining 175") and the skill still missing.
-- `more`: what this vein needs when that is above the rest of its ore.
local skills, skillsAt = nil, nil
local function skillOf(line)
    local now = F.Engine.uptime()
    if not skills or now - skillsAt > 5 or now < skillsAt then
        skills, skillsAt = {}, now
        for _, p in ipairs(F.Crafting.professions()) do
            if p.line then
                skills[p.line] = p.rank or 1
            end
        end
    end
    return skills[line]
end

P.skills = 0 -- counts up when they may have changed
function P.forgetSkills()
    skills = nil
    P.skills = P.skills + 1
end

function P.skillText(id, need)
    local guessed = F.Static.places and F.Static.places.guessed
    return guessed and guessed[Farm.plain(id)] and "~" .. need or tostring(need)
end

function P.can(id, more)
    local group = Farm.group(id)
    local line = LINES[group]
    if not line then
        return true
    end
    local rank = skillOf(line)
    local need = more or F.Static.places and F.Static.places.skill[Farm.plain(id)] or 1
    if rank and (rank >= need or F.AH.isRetail()) then
        return true
    end
    local name = L(NAMES[group])
    return false, need > 1 and name .. " " .. P.skillText(id, need) or name, rank and need - rank or nil
end

-- What the player needs for himself: units by item, from the shopping list, the stock targets and a levelling plan.
function P.needs()
    local out = {}
    local function add(id, units)
        if id and units and units > 0 then
            out[id] = max(out[id] or 0, floor(units))
        end
    end
    for key, e in pairs(type(F.db.shopping) == "table" and F.db.shopping or {}) do
        if type(e) == "table" and not e.resell then
            add(U.keyID(key), tonumber(e.qty))
        end
    end
    for id, units in pairs(F.Crafting.restockNeeds(F.Crafting.restock())) do
        add(id, units)
    end
    for id, units in pairs(F.Levelling.wanted or {}) do
        add(id, units)
    end
    return out
end

-- Who else is there
-- { n, t (the word of the Status column), cls: "quiet", "some", "busy" or "none" }.
function P.crowd(map, what)
    if Farm.personal(what) then
        return { t = L("your data"), cls = "none" }
    end
    local n = type(map) == "number" and F.FarmShare and F.FarmShare.others(map, what) or nil
    if not n then
        return { t = L("no data"), cls = "none" }
    elseif n == 0 then
        return { n = 0, t = L("quiet"), cls = "quiet" }
    end
    return {
        n = n,
        t = n == 1 and L("1 other") or string.format(L("%s others"), n),
        cls = n >= T.BUSY and "busy" or "some",
    }
end

-- Names
function P.whatName(what, map)
    if type(what) == "number" then
        return Farm.nameOf(what)
    end
    local word = L(({
        ore = "Ore",
        herb = "Herbs",
        both = "Ore and herbs",
        cloth = "Cloth",
        fish = "Fishing",
        skin = "Skinning",
        shop = "Merchants",
    })[what] or "Loot")
    return map and F.AH.isRetail() and word .. ", " .. Farm.placeName(map) or word
end

-- Working it out
local base, job -- the last finished answer, and the one under way
P.version = 0
P.CRAFT = 0.1 -- a craft that brings this much more than the material is named in the row

local function stamp()
    return table.concat({
        F.Engine.prices,
        F.Engine.scope(),
        F.Engine.owner(),
        T.version,
        Farm.rateVersion,
        U.localDay(F.Engine.clock()),
        floor(F.Engine.clock() / 604800),
        K.version,
        tostring(Farm.here.map),
        C.level() or 0,
        P.skills,
        F.Crafting.merchantDiscount() or 0,
        F.Levelling.wantedAt,
        F.FarmShare and F.FarmShare.version or 0,
        Farm.named, -- with the name come the merchant's price and whether the item binds
    }, "|")
end

-- What the units of an hour are worth at a glance, to compare many zones: the market's limit counts, the sale
-- chance does not yet.
local function glance(rate, minutes, ctx)
    local sum = 0
    for id, hour in pairs(rate) do
        local q = ctx.quote(id)
        local qty = hour * minutes / 60
        local sells = q.net and q.net > q.vendor and qty or 0
        if q.perDay then
            sells = min(sells, max(0, q.perDay * Farm.SELL_DAYS - ctx.held(id, q.key)))
        end
        sum = sum + sells * (q.net or 0) + (qty - sells) * q.vendor
    end
    return sum
end

local function context(rest)
    local quotes, held, ways = {}, {}, {}
    local ctx = { me = T.me(), here = Farm.here.map, level = C.level() or 1, rest = rest }
    function ctx.quote(id)
        quotes[id] = quotes[id] or Farm.quoteID(id)
        return quotes[id]
    end
    function ctx.held(id, key)
        if not held[id] then
            held[id] = Farm.holding(id, key)
        end
        return held[id]
    end
    -- Seconds to a place, whether they are a guess, and "ship".
    function ctx.way(key, map, x, y)
        local w = ways[key]
        if not w then
            local secs, guess, ship = nil, true, nil
            if key == "z" .. tostring(ctx.here) then
                secs, guess = 0, false
            elseif ctx.me then
                secs, guess, ship = T.between(ctx.me, { map = map, x = x, y = y })
            end
            w = { secs or P.SHIP, guess, ship }
            ways[key] = w
        end
        return w[1], w[2], w[3]
    end
    return ctx
end

-- The kinds of farming a zone offers: each material, and what is worth taking together.
local function kinds(map, ctx)
    local out, blocked = {}, {}
    local zone, retail = Farm.zone(map), F.AH.isRetail()
    local can, all = { ore = {}, herb = {} }, { ore = 0, herb = 0 }
    for id in pairs(Farm.grows(map)) do
        local group = Farm.group(id)
        if can[group] and not Farm.RARE[id] then
            all[group] = all[group] + 1
            local able, needs, short = P.can(id)
            if able then
                -- Azshara has thorium in rich veins alone.
                local share, need = T.open(map, id)
                able, needs, short = P.can(id, share == 0 and need or nil)
            end
            if able then
                table.insert(can[group], id)
            else
                blocked[id] = { needs = needs, short = short }
            end
        end
    end
    if not retail then
        for _, group in ipairs({ "ore", "herb" }) do
            for _, id in ipairs(can[group]) do
                out[id] = true
            end
        end
        for id in pairs(zone and zone.cloth or {}) do
            local c = zone.cloth[id]
            -- Enemies a few levels above the player are more than one a minute can be promised of.
            if (c.top or 0) <= ctx.level + 2 then
                out[id] = true
            end
        end
    elseif map == ctx.here or Farm.rateOf(map, "cloth") or F.FarmShare.sample(map, "cloth") then
        out.cloth = true
    end
    -- A loop of all kinds is for who can gather all of them there: its stops do not say which is which.
    local ore, herb = #can.ore == all.ore, #can.herb == all.herb
    if ore and #can.ore > (retail and 0 or 1) then
        out.ore = true
    end
    if herb and #can.herb > (retail and 0 or 1) then
        out.herb = true
    end
    if ore and herb and #can.ore > 0 and #can.herb > 0 then
        out.both = true
    end
    local seen = Farm.observed()[map] or {}
    local here = map == ctx.here and Farm.examples(map)
    local fish = here and (here.fish or here.pools or here.water)
    local skin = here and (here.skin or here.lure)
    if seen.fish or Farm.rateOf(map, "fish") or fish and skillOf(LINES.fish) then
        out.fish = true
    end
    if (skin or seen.skin or Farm.rateOf(map, "skin")) and skillOf(LINES.skin) then
        out.skin = true
    end
    for what, r in pairs(Farm.saved().rates[map] or {}) do
        local own = type(what) == "number" and not blocked[what] and (not Farm.RARE[what] or (r.got or {})[what])
        if (own or what == "cloth") and Farm.rateOf(map, what) then
            out[what] = true
        end
    end
    return out, blocked
end

local function low(map)
    return (C.mapLevels(map))
end

-- All zones and what they give; which one is best depends on the time the player has.
local function gather(ctx)
    local maps, by, locked = {}, {}, {}
    for map in pairs(F.Static.places and F.Static.places.zones or {}) do
        maps[map] = true
    end
    if Farm.examples(ctx.here) or Farm.zone(ctx.here) then
        maps[ctx.here] = true
    end
    T.addMaps(maps)
    local saved = Farm.saved()
    for _, list in ipairs({ saved.rates, saved.places, Farm.observed(ctx.rest), F.FarmAddons.maps() }) do
        for map in pairs(list) do
            maps[map] = true
        end
    end
    for map in pairs(maps) do
        local way, guess, ship = ctx.way("z" .. map, map, 0.5, 0.5)
        local least = low(map)
        local far = least and ctx.level < least - 2 and least or nil
        local out, blocked = kinds(map, ctx)
        for what in pairs(out) do
            local rate, own, coin, sample = Farm.rate(map, what, P.can)
            by[what] = by[what] or {}
            table.insert(by[what], {
                map = map,
                what = what,
                rate = rate,
                sample = sample,
                own = own,
                coin = coin,
                way = way,
                guess = guess,
                ship = ship,
                level = far,
            })
            ctx.rest()
        end
        for id, why in pairs(blocked) do
            local old = locked[id]
            if not old or way < old.way then
                locked[id] = { map = map, what = id, needs = why.needs, short = why.short, way = way }
            end
        end
        ctx.rest()
    end
    return by, locked
end

local function goods(ctx)
    local out = {}
    local function way(who)
        return (ctx.way("n" .. who.npc, who.map, who.x, who.y))
    end
    for _, item in ipairs(K.items()) do
        -- The house is asked for once an item that way, not once a merchant.
        -- A line of its own is for what pays for the way. A merchant's other goods stand on his card and in his window.
        local offer = F.Data.reading(K.offer, item, way)
        if offer and offer.qty > 0 and offer.gain * offer.qty >= K.least() then
            local _, guess, ship = ctx.way("n" .. offer.who.npc, offer.who.map, offer.who.x, offer.who.y)
            offer.guess, offer.ship = guess, ship
            local least = low(offer.who.map)
            offer.level = least and ctx.level < least - 2 and least or nil
            offer.chance = Farm.chance(offer.q, offer.qty)
            out[#out + 1] = offer
        end
        ctx.rest()
    end
    return out
end

local priced -- what the quotes at hand were read from
local function start()
    local now = { stamp = stamp(), house = F.Engine.scope(), rates = Farm.rateVersion }
    -- Prices kept from before a scan made this answer an old one that passed for new until the next change. Another
    -- zone or a merchant's stock changes no price, and reading them is half of the work.
    local from = F.Engine.prices .. "|" .. Farm.named
    if priced ~= from then
        priced = from
        Farm.forgetQuotes()
    end
    local function rest()
        if debugprofilestop and debugprofilestop() >= (now.deadline or math.huge) then
            coroutine.yield()
        end
    end
    now.run = coroutine.create(function()
        local ctx = context(rest)
        local by, locked = gather(ctx)
        local offers = goods(ctx)
        return {
            ctx = ctx,
            by = by,
            locked = locked,
            offers = offers,
            needs = P.needs(),
            stamp = now.stamp,
            rates = now.rates,
            house = now.house,
        }
    end)
    return now
end

function P.working()
    return job ~= nil
end

-- Whether a page stands empty until the answer is there. Then it goes before a scan's work, and on in a fight.
function P.waited()
    return job ~= nil and job.waited == true
end

-- Milliseconds of a turn at least. While a scan took the whole share of each frame, a turn began after its deadline and
-- did one item: a list of 0.2 seconds took 37.
P.SLICE = 1

-- Goes on until `deadline` (debugprofilestop), or to the end without one.
function P.work(deadline)
    local now = job
    if not now then
        return
    end
    now.deadline = deadline and debugprofilestop and max(deadline, debugprofilestop() + P.SLICE)
    -- Each merchant of each item asks which house this is, and nothing changes that within a turn.
    F.Engine.hold(true)
    local ok, out = coroutine.resume(now.run)
    F.Engine.hold(false)
    if not ok then
        job = nil
        F.Engine.report("FarmPlan.work: " .. tostring(out))
        base = base or { by = {}, locked = {}, offers = {}, needs = {}, ctx = context(function() end) }
        base.stamp, base.house, base.failed = now.stamp, now.house, true
    elseif coroutine.status(now.run) == "dead" then
        job, base = nil, out
        out.at = F.Engine.uptime()
        P.version = P.version + 1
        if not now.ahead then
            F.Engine.emit("farmPlan")
            F.Engine.changed(true)
            F.Engine.urgent = now.waited or F.Engine.urgent
        end
    end
end

P.FRESH = 5 -- seconds an answer is used at least, however much changes meanwhile

-- The prices of another auction house are no answer here.
local function here(answer)
    return answer ~= nil and answer.house == F.Engine.scope()
end

-- Makes the first answer before a page asks, so that Farm opens with its rows.
function P.prepare()
    if not job and not here(base) then
        job = start()
        job.ahead = true
    end
end

-- The answer to show, and a new one started when something changed since. Nil before the first.
function P.answer()
    if not here(base) then
        job = here(job) and job or start()
        job.waited, job.ahead = true, nil
        return nil
    elseif job then
        job.ahead = nil
    elseif base.stamp ~= stamp() then
        local age = F.Engine.uptime() - (base.at or 0)
        if age >= P.FRESH or age < 0 or base.rates and base.rates ~= Farm.rateVersion then
            job = start()
        else
            -- Without this the page waited for its next slow redraw to show the prices of a scan that just ended.
            F.Engine.wakeAt(F.Engine.clock() + P.FRESH - age)
        end
    end
    return base
end

function P.reset()
    base, job, skills, priced = nil, nil, nil, nil
end

-- Rows
-- 0 to 1, another number for each player and zone.
local function share(map)
    local sum = map
    for i = 1, #F.Engine.owner() do
        sum = (sum * 31 + F.Engine.owner():byte(i)) % 65521
    end
    return sum / 65521
end

-- Minutes of farming in a zone that far away.
function P.farmMinutes(entry, minutes)
    if minutes == 0 then
        return 60
    end
    return max(0, minutes - entry.way / 60 - P.POST)
end

-- One report cannot change the forecast. This is a rough adjustment for overlapping
-- goals in the channel, applied once to expected units before valuing them.
function P.forecast(e, minutes)
    local crowd = P.crowd(e.map, e.what)
    local n = crowd.n or 0
    crowd.cut = n >= 2 and min(0.6, n * 0.08) or 0
    return minutes * (1 - crowd.cut), crowd
end

-- Of all zones with a material: the one that brings the most in the player's time, a crowded one only when the
-- others are far behind.
local function bestZone(list, minutes, ctx)
    local best, most
    for _, e in ipairs(list) do
        local farm = P.forecast(e, P.farmMinutes(e, minutes))
        local value = glance(e.rate, farm, ctx) + (e.coin or 0) * farm / 60
        if minutes == 0 then
            value = value * 60 / (60 + e.way / 60)
        end
        -- Spread otherwise equal choices across players.
        value = value * (1 + 0.03 * share(e.map)) * (e.level and 0.01 or 1)
        if
            not best
            or value > most
            or value == most and (e.way < best.way or e.way == best.way and e.map < best.map)
        then
            best, most = e, value
        end
    end
    return best
end

local function about(own)
    return own < 60 and "~" or ""
end

-- What the best craft of the character's own makes of one unit, against selling it: { name, gain }, or nil.
local function crafted(id, q)
    local sold = max(q.net or 0, q.vendor)
    local route = sold > 0 and F.Crafting.materialRoutes(id, 1)[1]
    return route and { name = route.name, gain = route.value / sold - 1 } or nil
end

-- One way to farm as a row. `farm`: minutes of farming.
function P.farmRow(e, farm, answer)
    local units, parts, sum, ask, qty, perDay = {}, {}, 0, 0, 0, 0
    local counts, stone = false, 0
    local needs = answer and answer.needs or {}
    local needed
    local expected, crowd = P.forecast(e, farm)
    for id, hour in pairs(e.rate) do
        local n = hour * expected / 60
        if n > 0 then
            units[id] = n
            local q = Farm.quoteID(id)
            local money, _, certain = Farm.worth(q.key, n, answer and answer.ctx.held(id, q.key))
            -- What the player would have to buy anyway saves its whole price.
            local own = min(n, needs[id] or 0)
            if own >= 1 and q.usual then
                money, certain, needed = money * (n - own) / n + own * q.usual, true, own
            end
            sum = sum + (certain and money or 0)
            counts = counts or certain
            if Farm.group(id) == "stone" then
                stone = stone + n
            else
                qty = qty + n
                ask = ask + (q.ask or q.vendor) * n
                perDay = perDay + (q.perDay or 0)
            end
            parts[#parts + 1] = { id = id, key = q.key, qty = n, money = money, q = q }
        end
    end
    table.sort(parts, function(a, b)
        if a.money ~= b.money then
            return a.money > b.money
        end
        return a.id < b.id
    end)
    local main = type(e.what) == "number" and units[e.what] and Farm.quoteID(e.what) or parts[1] and parts[1].q
    local place = Farm.placeName(e.map)
    local sub = place
    if stone >= 0.5 and qty > 0 then
        sub = sub .. " • " .. string.format(L("+%s stone"), Farm.count(stone))
    end
    local craft = main and crafted(main.id, main)
    if needed then
        sub = sub .. " • " .. string.format(L("you need %s"), Farm.count(needed))
    elseif craft and craft.gain > P.CRAFT then
        sub = sub .. " • " .. string.format(L("craft %s: +%d%%"), craft.name, U.percent(craft.gain))
    end
    local id = type(e.what) == "number" and e.what or parts[1] and parts[1].id
    local far = farm <= 0
    if far then
        sub = place .. " • " .. string.format(L("%s min away"), floor(e.way / 60 + 0.5))
    elseif not parts[1] then
        sub = place .. " • " .. (e.own > 0 and L("no yield recorded") or L("no figure before your first run"))
    end
    return {
        id = "g:" .. e.map .. ":" .. e.what,
        kind = "gather",
        what = e.what,
        map = e.map,
        entry = e,
        item = id,
        key = main and main.key,
        name = P.whatName(e.what, e.map),
        sub = sub,
        qty = qty >= 0.05 and qty or nil,
        about = crowd.cut > 0 and "~" or about(e.own),
        own = e.own,
        ask = qty > 0 and ask / qty or main and main.ask,
        profit = parts[1] and sum + (e.coin or 0) * expected / 60 or nil,
        day = perDay > 0 and perDay or nil,
        chance = main and main.ask and Farm.chance(main, units[main.id] or 1) or nil,
        status = e.level and { t = string.format(L("level %s+"), e.level), cls = "none" } or crowd,
        crowd = crowd,
        craft = parts[1] and craft or nil,
        level = e.level,
        counts = counts and not e.level,
        dim = e.level ~= nil or far,
        parts = parts,
        farm = farm,
    }
end

local GOODS = {
    ["in"] = { "in stock", "in" },
    one = { "1 left", "one" },
    told = { "1 report", "told" },
    new = { "not seen", "new" },
    few = { "maybe there", "new" },
    out = { "sold out", "no" },
    no = { "not sold", "no" },
}

-- `known`: players saw it in his window, and he has only a few at a time.
function P.stockWord(state, known)
    local g = state == "new" and known and GOODS.few or GOODS[state] or GOODS.new
    return { t = L(g[1]), cls = g[2] }
end

-- One item of a merchant as a row; `poor`: the purse does not reach.
function P.goodsRow(o, poor)
    local who, certain = o.who, o.state == "in" or o.state == "one"
    local cost = o.price * o.qty
    local sub = who.name .. ", " .. Farm.placeName(who.map)
    if o.exit == "disenchant" then
        sub = sub .. " • " .. L("disenchant it")
    end
    if o.also then
        sub = sub .. " • " .. string.format(L("or %s"), o.also.name)
    end
    local status = P.stockWord(o.state, o.seller.known)
    if o.level then
        status = { t = string.format(L("level %s+"), o.level), cls = "none" }
    elseif poor then
        status = { t = L("too dear"), cls = "none" }
    end
    return {
        id = "v:" .. who.npc .. ":" .. o.item,
        kind = "vendor",
        offer = o,
        who = who,
        item = o.item,
        key = o.q.key,
        name = Farm.nameOf(o.item),
        sub = sub,
        qty = o.qty,
        cost = o.price,
        spent = cost,
        ask = o.ask or o.q.ask,
        profit = o.gain * o.qty,
        day = o.q.perDay,
        chance = o.chance,
        status = status,
        level = o.level,
        poor = poor,
        counts = certain and not o.level and not poor and not (o.chance and o.chance < Farm.CHANCE),
        dim = o.level ~= nil or poor or o.state == "no" or o.state == "out",
        parts = { { id = o.item, key = o.q.key, qty = o.qty, money = o.gain * o.qty, q = o.q } },
    }
end

-- What counts first, the largest profit on top.
local function byWorth(a, b)
    local x, y = a.dim and 2 or a.counts and 0 or 1, b.dim and 2 or b.counts and 0 or 1
    if x ~= y then
        return x < y
    elseif (a.profit or 0) ~= (b.profit or 0) then
        return (a.profit or 0) > (b.profit or 0)
    end
    return a.id < b.id
end
P.byWorth = byWorth

local function purse()
    return F.db.settings.farmGold ~= false and F.Engine.wallet() or math.huge
end
P.purse = purse

-- Buys the best return first until the purse is empty. Returns the offers it reaches, in that order.
function P.afford(offers, gold)
    local list, out = {}, {}
    for i, o in ipairs(offers) do
        list[i] = o
    end
    table.sort(list, function(a, b)
        local x, y = a.gain / max(1, a.price), b.gain / max(1, b.price)
        if x ~= y then
            return x > y
        end
        return a.item < b.item
    end)
    for _, o in ipairs(list) do
        local cost = o.price * o.qty
        if cost <= gold then
            gold = gold - cost
            out[o], out[#out + 1] = true, o
        end
    end
    return out, gold
end

-- How far a word about the shelf is believed where merchants are compared.
local WEIGHT = { ["in"] = 1, one = 1, told = 0.5, new = 0.25 }

-- The rows of a page are kept until something they are made of changes.
local kept = {}
local function once(name, make, more)
    local answer = P.answer()
    if not answer then
        return nil
    end
    local key = table.concat({
        P.version,
        P.time(),
        tostring(F.db.settings.farmGold),
        F.db.settings.farmGold ~= false and F.Engine.wallet() or 0,
        F.FarmShare and F.FarmShare.version or 0,
        F.FarmShare.on() and 1 or 0,
        floor(F.Engine.uptime() / 60),
        Farm.named,
        more or "",
    }, "|")
    local e = kept[name]
    if not e or e.key ~= key then
        e = { key = key, rows = F.Data.reading(make, answer) }
        kept[name] = e
    end
    return e.rows
end

-- Gather: a row for each material in its best zone, the mixes that beat it, and what the player cannot gather yet.
P.SOON = 75 -- skill still missing that is worth showing
P.LOCKED = 6
function P.gatherRows()
    return once("gather", function(answer)
        local rows, minutes = {}, P.time()
        for _, list in pairs(answer.by) do
            local group = {}
            if F.AH.isRetail() or Farm.personal(list[1].what) then
                -- Keep each zone visible when the player is still measuring its yield.
                for i, e in ipairs(list) do
                    group[i] = e
                end
            else
                group[1] = bestZone(list, minutes, answer.ctx)
            end
            for _, e in ipairs(group) do
                rows[#rows + 1] = P.farmRow(e, P.farmMinutes(e, minutes), answer)
            end
        end
        -- A mix that brings less than its best material alone is only noise.
        local top = {}
        for _, r in ipairs(rows) do
            local group = type(r.what) == "number" and Farm.group(r.what)
            if group and not r.dim then
                top[group] = max(top[group] or 0, r.profit or 0)
                top.both = max(top.both or 0, group ~= "cloth" and r.profit or 0)
            end
        end
        local out = {}
        for _, r in ipairs(rows) do
            local beaten = type(r.what) == "string" and top[r.what] and (r.profit or 0) <= top[r.what]
            if not beaten then
                out[#out + 1] = r
            end
        end
        local locked = {}
        for id, e in pairs(answer.locked) do
            local q = Farm.quoteID(id)
            if q.ask and (not e.short or e.short <= P.SOON) then
                locked[#locked + 1] = {
                    id = "g:" .. e.map .. ":" .. id,
                    kind = "gather",
                    what = id,
                    map = e.map,
                    item = id,
                    key = q.key,
                    name = P.whatName(id),
                    sub = L("you cannot gather it yet"),
                    ask = q.ask,
                    day = q.perDay,
                    needs = e.needs,
                    status = { t = e.needs, cls = "none" },
                    dim = true,
                    parts = { { id = id, key = q.key, qty = 1, money = 0, q = q } },
                }
            end
        end
        table.sort(locked, function(a, b)
            return a.ask > b.ask or a.ask == b.ask and a.item < b.item
        end)
        for i = 1, min(P.LOCKED, #locked) do
            out[#out + 1] = locked[i]
        end
        table.sort(out, byWorth)
        return out
    end)
end

-- Vendors: each item by itself.
function P.vendorRows()
    return once("vendors", function(answer)
        local rows, gold = {}, purse()
        for i, o in ipairs(answer.offers) do
            rows[i] = P.goodsRow(o, o.price * o.qty > gold)
        end
        table.sort(rows, byWorth)
        return rows
    end)
end

-- What the goods of a visit cost and bring: buy (what the gold reaches), cost, gain (what is certain), maybe, sum.
local function weigh(v, gold)
    v.buy = P.afford(v.offers, gold)
    v.cost, v.gain, v.maybe, v.sum = 0, 0, 0, 0
    for _, o in ipairs(v.offers) do
        v.sum = v.sum + o.gain * o.qty
    end
    for _, o in ipairs(v.buy) do
        local money = o.gain * o.qty
        if o.state == "in" or o.state == "one" then
            v.gain, v.cost = v.gain + money, v.cost + o.price * o.qty
        elseif o.state == "new" or o.state == "told" then
            v.maybe = v.maybe + money
        end
    end
end

-- What is certain first, then what may be there.
function P.byGain(a, b)
    if a.gain ~= b.gain then
        return a.gain > b.gain
    elseif a.maybe ~= b.maybe then
        return a.maybe > b.maybe
    end
    return a.who.npc < b.who.npc
end

-- Merchants, one entry for each, with the goods they are the best one for: { who, offers, way, level } and the sums of
-- weigh.
function P.visits(offers, gold)
    local by, out = {}, {}
    for _, o in ipairs(offers) do
        local v = by[o.who.npc]
        if not v then
            v = { who = o.who, offers = {}, way = o.way, guess = o.guess, ship = o.ship, level = o.level }
            by[o.who.npc] = v
            out[#out + 1] = v
        end
        v.offers[#v.offers + 1] = o
    end
    for _, v in ipairs(out) do
        weigh(v, gold)
    end
    table.sort(out, P.byGain)
    return out
end

-- The same of all offers, kept with the rows. A trip changes its visits, so it makes its own.
function P.allVisits()
    return once("visits", function(answer)
        return P.visits(answer.offers, purse())
    end) or {}
end

-- What the window of a merchant lists first: the shopping list, then the most profit.
local function byWindow(a, b)
    if (a.shop ~= nil) ~= (b.shop ~= nil) then
        return a.shop ~= nil
    elseif a.gain * a.qty ~= b.gain * b.qty then
        return a.gain * a.qty > b.gain * b.qty
    end
    return a.item < b.item
end

-- Everything a merchant has for the player, also what another sells as well, by the rule of his own window: a visit
-- with `left` (goods that pay and cannot be bought now, with why) and `worth` (it pays for the way).
local function stand(who, stock, answer, now, gold)
    local v = { who = who, offers = {}, left = {} }
    v.way, v.guess, v.ship = answer.ctx.way("n" .. who.npc, who.map, who.x, who.y)
    local least = low(who.map)
    v.level = least and answer.ctx.level < least - 2 and least or nil
    for item, s in pairs(stock) do
        local o = K.at(item, s, now, gold)
        if o then
            o.way, o.guess, o.ship, o.level = v.way, v.guess, v.ship, v.level
            table.insert(o.why and v.left or v.offers, o)
            v.worth = v.worth or not o.why and o.shop ~= nil
        end
    end
    return v
end

local function addStands(stands, people, answer)
    local limit = F.db.settings.farmGold ~= false
    local now, gold = F.Engine.clock(), limit and F.Deals.budget() or nil
    local stocks, best = K.stocks(people), {}
    for _, v in ipairs(P.allVisits()) do
        best[v.who.npc] = v
    end
    for _, who in ipairs(people) do
        local stock = stocks[who.npc]
        -- What only another addon names is known for its best merchant alone.
        for _, o in ipairs(best[who.npc] and best[who.npc].offers or {}) do
            stock[o.item] = stock[o.item] or o.seller
        end
        local v = stand(who, stock, answer, now, gold)
        table.sort(v.offers, byWindow)
        table.sort(v.left, byWindow)
        weigh(v, purse())
        v.worth = v.worth or v.sum >= K.least()
        stands[who.npc] = v
    end
end

-- What these merchants have: { [npc] = visit }, or nil before the first answer. It is worked out when somebody asks,
-- because a zone has forty of them and the world a thousand.
function P.stands(people)
    local stands = once("stands", function()
        return {}
    end, K.version)
    local new = {}
    for _, who in ipairs(stands and people or {}) do
        if not stands[who.npc] then
            new[#new + 1] = who
        end
    end
    if new[1] then
        F.Data.reading(addStands, stands, #new == #people and people or new, P.answer())
    end
    return stands
end

function P.standOf(npc)
    local who = K.person(npc)
    local stands = who and P.stands({ who })
    return stands and stands[npc] or nil
end

-- The same where something can be bought.
function P.visitOf(npc)
    local v = P.standOf(npc)
    return v and v.offers[1] and v or nil
end

-- Of the merchants that are worth the way those a round needs: a good of several merchants is bought at one of them, so
-- the next comes along only if what is left still pays for him. Who brings the most goes first.
function P.round(visits)
    local left, out, rest = {}, {}, {}
    for i, v in ipairs(visits) do
        rest[i] = v
    end
    local function worth(v)
        local sum, firm = 0, 0
        for _, o in ipairs(v.offers) do
            local n = K.amount(left[o.item] or o.want, o.qty, K.lot(o.item))
            local money = o.shop and n > 0 and K.least() or o.gain * n
            sum, firm = sum + money, firm + money * (WEIGHT[o.state] or 0)
        end
        return sum, firm
    end
    while rest[1] do
        local at, most = nil, -1
        for i, v in ipairs(rest) do
            local sum, firm = worth(v)
            if sum >= K.least() and firm > most then
                at, most = i, firm
            end
        end
        if not at then
            break
        end
        local v = table.remove(rest, at)
        for _, o in ipairs(v.offers) do
            left[o.item] = (left[o.item] or o.want) - K.amount(left[o.item] or o.want, o.qty, K.lot(o.item))
        end
        out[#out + 1] = v
    end
    return out
end

-- Goods too far for the player's time, as a zone that far says it in Gather.
local function tooFar(r)
    local out = {}
    for field, value in pairs(r) do
        out[field] = value
    end
    out.sub = r.sub .. " • " .. string.format(L("%s min away"), floor(r.offer.way / 60 + 0.5))
    out.counts, out.dim = false, true
    return out
end

-- Everything: the rows of Gather and of Vendors in one table, so its number is the sum of theirs. What is already in
-- the bags is not farming: Selling posts it and Analytics counts it.
function P.allRows()
    return once("all", function()
        local out, minutes = {}, P.time()
        for i, r in ipairs(P.gatherRows()) do
            out[i] = r
        end
        for _, r in ipairs(P.vendorRows()) do
            local far = minutes > 0 and not r.dim and r.offer.way + P.VISIT > minutes * 60
            out[#out + 1] = far and tooFar(r) or r
        end
        table.sort(out, byWorth)
        return out
    end)
end

-- The row the advice is about, chosen before the player presses anything.
function P.best(rows)
    for _, r in ipairs(rows or {}) do
        if not r.dim and r.counts then
            return r
        end
    end
    return rows and rows[1]
end

-- The trip
-- The order that brings the most in the player's time: merchants on the way to the zone, the loop, the auction
-- house, and the merchants around it. Only what is known to be there is promised.
local function trip(answer, row)
    local best = row
    for _, r in ipairs(not best and P.gatherRows() or {}) do
        if not r.dim and r.profit then
            best = r
            break
        end
    end
    if not best or not best.entry then
        return false -- nothing here, or something the character cannot gather yet
    end
    local minutes, entry, me = P.time(), best.entry, answer.ctx.me
    local zone = { map = best.map, x = 0.5, y = 0.5 }
    local left = (minutes == 0 and 60 or minutes) * 60 - entry.way - P.POST * 60
    local pace = (best.profit or 0) / max(1, best.farm * 60)
    local gold = purse()
    local out =
        { row = best, before = {}, after = {}, certain = 0, maybe = 0, cost = 0, way = entry.way, guess = entry.guess }

    local box = minutes ~= 20 and T.nearestBox("house", zone)
    if box then
        local secs, guess = T.between(zone, box)
        if secs then
            box.secs, box.guess = secs, guess
            if minutes == 0 or left - secs >= P.LEAST * 60 then
                out.box = box
                left = minutes == 0 and left or left - secs
            end
        end
    end
    local visits = P.visits(answer.offers, gold)
    local function worth(v)
        local sum = 0
        for _, o in ipairs(v.buy) do
            sum = sum + o.gain * o.qty * (WEIGHT[o.state] or 0)
        end
        return sum
    end
    -- Adds a merchant, unless the gold left by those before him buys too little there to be worth the way.
    local function take(list, v, extra)
        local buy, rest = P.afford(v.offers, gold)
        v.buy, v.extra = buy, extra
        if not buy[1] or worth(v) <= extra * pace then
            return false
        end
        gold = rest
        for _, o in ipairs(buy) do
            local money = o.gain * o.qty
            if o.state == "in" or o.state == "one" then
                out.certain, out.cost = out.certain + money, out.cost + o.price * o.qty
            else
                out.maybe = out.maybe + money
            end
        end
        list[#list + 1] = v
        return true
    end
    if out.box then
        for _, v in ipairs(visits) do
            local near = v.who.map == box.map and #v.buy > 0 and worth(v) > P.VISIT * 2 * pace
            if near and #out.after < 3 and (minutes == 0 or left - P.VISIT * 2 >= P.LEAST * 60) then
                if take(out.after, v, P.VISIT * 2) then
                    left = minutes == 0 and left or left - P.VISIT * 2
                end
            end
        end
    end
    local ahead = {}
    for _, v in ipairs(me and visits or {}) do
        local value = not v.level and not v.ship and #v.buy > 0 and worth(v) or 0
        if value > 0 and not (out.box and v.who.map == box.map) then
            local there, on = v.way, T.between(v.who, zone)
            -- Inside the zone the loop passes everywhere, so only half of the way there is a detour.
            local extra = v.who.map == best.map and there / 2 or on and max(0, there + on - entry.way) or math.huge
            extra = extra + P.VISIT
            if value > extra * pace and extra <= left - P.LEAST * 60 then
                ahead[#ahead + 1] = { v = v, gain = value - extra * pace, extra = extra }
            end
        end
    end
    table.sort(ahead, function(a, b)
        if a.gain ~= b.gain then
            return a.gain > b.gain
        end
        return a.v.who.npc < b.v.who.npc
    end)
    local chosen = {}
    for _, a in ipairs(ahead) do
        if #chosen < 3 and (minutes == 0 or a.extra <= left - P.LEAST * 60) then
            chosen[#chosen + 1] = a
            left = minutes == 0 and left or left - a.extra
        end
    end
    -- The shortest way through them from where the player stands.
    if chosen[1] then
        local stops = {}
        for i, a in ipairs(chosen) do
            local _, n, w = T.world(a.v.who.map, a.v.who.x, a.v.who.y)
            stops[i] = { at = { { x = n or 0, y = w or 0 } }, a = a }
        end
        local _, n, w = T.world(me.map, me.x, me.y)
        for _, s in ipairs((R.trip({ x = n or 0, y = w or 0 }, stops))) do
            local extra = s.stop.a.extra
            if not take(out.before, s.stop.a.v, extra) then
                left = minutes == 0 and left or left + extra
            end
        end
    end
    out.farm = minutes == 0 and 60 or max(0, left / 60)
    out.loop = P.farmRow(entry, out.farm, answer)
    out.farmed = out.loop.profit or 0
    out.certain = out.certain + out.farmed
    out.about = out.loop.about
    return out
end

function P.trip(row)
    row = row and row.kind == "gather" and row or nil
    return once("trip", function(answer)
        return trip(answer, row)
    end, row and row.id) or nil
end

-- Starts a run: of a trip with its merchants, or of a row alone.
-- A merchant as a stop of a run: what to ask him for, how many and what they bring.
local function stopOf(visit)
    local stop = { npc = visit.who.npc, name = visit.who.name, map = visit.who.map, x = visit.who.x, y = visit.who.y }
    stop.items, stop.qty, stop.price, stop.gain = {}, {}, {}, 0
    for i, o in ipairs(visit.buy[1] and visit.buy or visit.offers) do
        stop.items[i], stop.qty[i], stop.price[i] = o.item, max(1, o.qty), o.price
        stop.gain = stop.gain + floor(o.gain * o.qty)
    end
    return stop
end

-- Start run on a merchant.
function P.startVisit(npc)
    local visit = P.visitOf(npc)
    return visit and Farm.toMerchant(stopOf(visit))
end

-- A merchant on the player's route, with what to ask him for now. `visit`: his goods, where those before him on the way
-- have some of them already.
function P.errand(npc, visit)
    visit = visit or P.visitOf(npc)
    if visit and visit.offers[1] then
        return stopOf(visit)
    end
    local who = F.FarmStock.person(npc)
    return {
        npc = npc,
        name = who.name,
        map = who.map,
        x = who.x,
        y = who.y,
        items = {},
        qty = {},
        price = {},
        gain = 0,
        told = true, -- nothing he has pays now, so there is nothing to say at his window
    }
end

-- The same for all merchants of a way, in its order: what was asked for at the first is not asked for at the second, and
-- the gold is spent once.
function P.errands(stops)
    local out, left, gold, people = {}, {}, purse(), {}
    for _, stop in ipairs(stops) do
        people[#people + 1] = K.person(stop.npc)
    end
    P.stands(people)
    for i, stop in ipairs(stops) do
        local visit, list = P.visitOf(stop.npc), {}
        for _, o in ipairs(visit and visit.offers or {}) do
            local qty = K.amount(left[o.item] or o.want, o.qty, K.lot(o.item))
            if qty > 0 then
                list[#list + 1] = { item = o.item, qty = qty, want = o.want, price = o.price, gain = o.gain }
            end
        end
        local buy
        buy, gold = P.afford(list, gold)
        for _, o in ipairs(buy) do
            left[o.item] = (left[o.item] or o.want) - o.qty
        end
        out[i] = P.errand(stop.npc, { who = visit and visit.who, offers = list, buy = buy })
    end
    return out
end

-- Starts a run on the player's own route. One through merchants alone leads to each of them once.
function P.startRoute()
    local stops, minutes = T.route(), P.time()
    local what = T.routeWhat(stops)
    if what == "shop" then
        return Farm.start({ map = stops[1].map, what = what, buy = P.errands(stops) })
    elseif stops[2] then
        local goal = { map = stops[1].map, what = what, way = T.packRoute(stops) }
        return Farm.start(goal, minutes > 0 and minutes * 60 or nil)
    end
end

function P.startRun(row, trip)
    if not row or row.kind ~= "gather" or row.dim then
        return nil
    end
    local minutes, buy = P.time(), nil
    for _, v in ipairs(trip and trip.before or {}) do
        buy = buy or {}
        buy[#buy + 1] = stopOf(v)
    end
    return Farm.start({
        map = row.map,
        what = row.what,
        plan = trip and trip.farmed or row.profit,
        buy = buy,
    }, minutes > 0 and minutes * 60 or nil)
end

-- Where else a run could go when it meets too many others: the best row of another zone nobody reports as full.
-- One that pays less than half of what this run made so far is no advice.
function P.elsewhere(run)
    local minutes, _, hour = P.time(), Farm.worthNow()
    local least = max(0, hour or 0) / 2
    for _, r in ipairs(P.gatherRows() or {}) do
        local pays = (r.profit or 0) * 60 / (minutes > 0 and minutes or 60)
        if r.map ~= run.map and not r.dim and pays > least and P.crowd(r.map, r.what).cls ~= "busy" then
            return r
        end
    end
end

-- The run moves to that zone with the time it has left.
function P.switch(row)
    local run, minutes = Farm.run(), P.time()
    if not run or not row then
        return nil
    end
    local left = run.limit and max(60, run.limit - run.secs)
    local hour = (row.profit or 0) * 60 / (minutes > 0 and minutes or 60)
    local plan = left and hour * left / 3600 or hour
    return Farm.start({ map = row.map, what = row.what, plan = plan, instead = true }, left)
end

-- Where to go
-- A row for each zone: what is best to farm there and the merchants in it.
P.ZONES = 24
function P.zoneRows()
    return once("zones", function(answer)
        local by, minutes, retail = {}, P.time(), F.AH.isRetail()
        for _, list in pairs(answer.by) do
            for _, e in ipairs(list) do
                local farm = P.farmMinutes(e, minutes)
                local expected = P.forecast(e, farm)
                local value = glance(e.rate, expected, answer.ctx) + (e.coin or 0) * expected / 60
                local z = by[e.map] or { map = e.map, way = e.way, guess = e.guess, ship = e.ship, level = e.level }
                by[e.map] = z
                if value > (z.value or 0) then
                    z.value, z.best, z.farm = value, e, farm
                end
            end
        end
        for _, v in ipairs(retail and {} or P.allVisits()) do
            if #v.buy > 0 and v.gain + v.maybe > 0 then
                local z = by[v.who.map]
                if not z then
                    z = { map = v.who.map, way = v.way, guess = v.guess, ship = v.ship, level = v.level, city = true }
                    by[v.who.map] = z
                end
                z.goods, z.cost = (z.goods or 0) + #v.buy, (z.cost or 0) + v.cost
                z.gain, z.maybe = (z.gain or 0) + v.gain, (z.maybe or 0) + v.maybe
            end
        end
        local out = {}
        for map, z in pairs(by) do
            local farm = z.best and P.farmRow(z.best, z.farm, answer)
            local profit = (farm and farm.profit or 0) + (z.gain or 0)
            if profit > 0 or (z.maybe or 0) > 0 then
                local words = {}
                if farm then
                    words[1] = farm.name
                end
                if (z.goods or 0) > 0 then
                    words[#words + 1] = z.goods == 1 and L("1 good to buy")
                        or string.format(L("%s goods to buy"), z.goods)
                end
                local crowd = farm and farm.crowd or P.crowd(map)
                out[#out + 1] = {
                    id = "z:" .. map,
                    kind = "zone",
                    map = map,
                    farm = farm,
                    item = farm and farm.item or nil,
                    name = Farm.placeName(map),
                    sub = table.concat(words, ", "),
                    best = farm and P.whatName(farm.what) or nil,
                    cost = (z.cost or 0) > 0 and z.cost or nil,
                    profit = profit > 0 and profit or z.maybe,
                    about = farm and farm.about or "",
                    counts = profit > 0 and not z.level,
                    minutes = not z.level and (z.way / 60) or nil,
                    guess = z.guess,
                    ship = z.ship,
                    status = z.level and { t = string.format(L("level %s+"), z.level), cls = "none" }
                        or z.city and { t = L("city"), cls = "none" }
                        or crowd,
                    dim = z.level ~= nil,
                }
            end
        end
        table.sort(out, byWorth)
        for i = #out, P.ZONES + 1, -1 do
            out[i] = nil
        end
        return out
    end)
end

-- Which server
-- The houses of the player's other characters whose prices are known: { scope, name }.
function P.houses()
    local out, seen, mine = {}, {}, F.Engine.scope()
    for owner, c in pairs(F.db.chars or {}) do
        local scope = type(c) == "table" and c.homeScope
        if type(owner) == "string" and not scope and type(c) == "table" and type(c.profile) == "table" then
            local realm = owner:match("^(.-)%-")
            scope = realm and c.profile.faction and realm .. "-" .. c.profile.faction
        end
        local market = scope and F.db.markets[scope]
        if scope and scope ~= mine and not seen[scope] and type(market) == "table" and next(market.history or {}) then
            seen[scope] = true
            local realm, side = scope:match("^(.*)%-([^%-]+)$")
            out[#out + 1] = { scope = scope, name = realm and realm .. ", " .. L(side) or scope }
        end
    end
    table.sort(out, function(a, b)
        return a.scope < b.scope
    end)
    return out
end

P.MOVE = 0.15 -- a house has to pay this much more to be worth another character
function P.serverRows()
    return once("servers", function()
        local houses, out, seen = P.houses(), {}, {}
        for _, r in ipairs(P.gatherRows()) do
            for _, part in ipairs(r.parts or {}) do
                local here = not seen[part.id] and part.q
                if here and here.ask then
                    seen[part.id] = true
                    local best, where = here, nil
                    for _, h in ipairs(houses) do
                        local q = Farm.quoteIn(h.scope, part.key)
                        if q.ask and q.perDay and q.ask > best.ask then
                            best, where = q, h
                        end
                    end
                    local move = where and best.ask >= here.ask * (1 + P.MOVE)
                    local q = move and best or here
                    out[#out + 1] = {
                        id = "s:" .. part.id,
                        kind = "server",
                        item = part.id,
                        key = part.key,
                        name = P.whatName(part.id),
                        ask = here.ask,
                        house = move and where.name or L("here"),
                        there = q.ask,
                        day = q.perDay,
                        chance = not move and Farm.chance(here, 1) or nil,
                        profit = move and best.ask / here.ask or 0,
                        gain = move and best.ask / here.ask - 1 or 0,
                        status = { t = move and where.name or L("here"), cls = move and "up" or "none" },
                        counts = move and true or false,
                        dim = not move,
                        parts = { part },
                    }
                end
            end
        end
        table.sort(out, byWorth)
        return out, houses
    end)
end

-- Sums under a table
function P.sums(rows)
    local cost, profit, counts = 0, 0, 0
    for _, r in ipairs(rows or {}) do
        if r.counts then
            counts = counts + 1
            cost, profit = cost + (r.spent or 0), profit + (r.profit or 0)
        end
    end
    return cost, profit, counts
end
