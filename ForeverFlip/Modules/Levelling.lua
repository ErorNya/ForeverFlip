-- Levelling a crafting profession: which recipes to craft from the skill now to a target, what to
-- learn on the way and what to buy. P.plan is a calculation over the recipe table the addon ships
-- (F.Static.recipes) and the prices it is given; P.now fills those in from the game.
local F = ForeverFlip
local U = F.Util
local P = {}
F.Levelling = P

P.LINES = { 171, 164, 333, 202, 165, 197, 129, 185, 186 }
P.NAMES = {
    [129] = "First Aid",
    [164] = "Blacksmithing",
    [165] = "Leatherworking",
    [171] = "Alchemy",
    [185] = "Cooking",
    [186] = "Mining",
    [197] = "Tailoring",
    [202] = "Engineering",
    [333] = "Enchanting",
}
P.MAX_SKILL = 300
P.ROUTES = { "cheapest", "balanced", "fastest" }

-- Profession ranks: trained at `skill` (and character `level`) to raise the cap from `cap`.
P.RANKS = {
    { name = "Journeyman", cap = 75, skill = 50, level = 10, cost = 500 },
    { name = "Expert", cap = 150, skill = 125, level = 20, cost = 5000 },
    { name = "Artisan", cap = 225, skill = 200, level = 35, cost = 50000 },
}
-- First Aid and Cooking: Expert comes from a book, Artisan from a quest. Mining asks for lower levels.
P.RANKS_BY_LINE = {
    [129] = {
        { name = "Journeyman", cap = 75, skill = 50, level = 0, cost = 500 },
        { name = "Expert", cap = 150, skill = 125, level = 0, cost = 10000, how = "book", item = 16084 },
        { name = "Artisan", cap = 225, skill = 225, level = 35, cost = 0, how = "quest" },
    },
    [185] = {
        { name = "Journeyman", cap = 75, skill = 50, level = 0, cost = 500 },
        { name = "Expert", cap = 150, skill = 125, level = 0, cost = 10000, how = "book", item = 16072 },
        { name = "Artisan", cap = 225, skill = 225, level = 35, cost = 0, how = "quest" },
    },
    [186] = {
        { name = "Journeyman", cap = 75, skill = 50, level = 0, cost = 500 },
        { name = "Expert", cap = 150, skill = 125, level = 10, cost = 5000 },
        { name = "Artisan", cap = 225, skill = 200, level = 25, cost = 50000 },
    },
}
P.GATHERED = { [186] = true } -- gathering raises the skill too, which the plan cannot count

local MAX_DEPTH = 3 -- how deep intermediates are crafted
-- Yellow recipes do not give a point every time: counts are planned to be enough 49 times in 50
-- (the average plus 2.054 spreads).
local SAFE_Z = 2.054
local BALANCED_CRAFT = 0.25 -- balanced: a craft also counts as this share of the cheapest point
local FAST_SAME = 0.05 -- fastest: counts of crafts this close are the same, gold decides
local OVER_LISTED = 2 -- buying more than is listed counts the extra at this many times the price

-- The recipe table
local unpacked, spellsOf = {}, {}

-- A block has its own string so opening a profession never copies the rest of
-- the book. Check the complete block before publishing any of its rows.
local function decodeBlock(block)
    if
        type(block) ~= "table"
        or block.version ~= 1
        or type(block.text) ~= "string"
        or F.Raw.hash(block.text) ~= block.checksum
    then
        return nil
    end
    local rows, count, pos = {}, 0, 1
    while pos <= #block.text do
        local _, last, key, value = block.text:find("^(%d+) ([^\n]+)\n", pos)
        key = tonumber(key)
        if not key or rows[key] then
            return nil
        end
        rows[key], count, pos = value, count + 1, last + 1
    end
    if count == block.count then
        return rows
    end
end

-- Older consumers ask for the whole book. Keep pairs(book) complete for them.
local function book(field, blocks, line)
    local cache = F.Static[field]
    if line then
        if cache and cache[line] then
            return cache[line]
        end
        local rows = decodeBlock(blocks[line])
        if rows then
            cache = cache or {}
            cache[line], F.Static[field] = rows, cache
            -- The generated file is loaded afresh on reload. Once the verified
            -- rows are installed, keeping their text would retain two copies.
            blocks[line].text = nil
        end
        return rows
    end
    local fresh
    for id, block in pairs(blocks) do
        if not cache or not cache[id] then
            local rows = decodeBlock(block)
            if not rows then
                return nil
            end
            fresh = fresh or {}
            fresh[id] = rows
        end
    end
    if fresh then
        cache = cache or {}
        for id, rows in pairs(fresh) do
            cache[id] = rows
            blocks[id].text = nil
        end
        F.Static[field] = cache
    end
    return cache
end

function F.Static.recipeBook(line)
    return book("recipes", F.Static.recipeBlocks, line)
end

function F.Static.recipePatterns(line)
    return book("patterns", F.Static.patternBlocks, line)
end

function F.Static.recipeProducts(item)
    local bucket = item % F.Static.productBuckets
    local index = book("products", F.Static.productBlocks, bucket)
    local packed = index and index[item]
    if type(packed) ~= "string" then
        return packed
    end
    local spells = {}
    for spell, line in packed:gmatch("(%d+):(%d+)") do
        local id, profession = tonumber(spell), tonumber(line)
        local previous = spells[id]
        if previous == nil then
            spells[id] = profession
        elseif type(previous) == "table" then
            previous[#previous + 1] = profession
        elseif previous ~= profession then
            spells[id] = { previous, profession }
        end
    end
    index[item] = spells
    return spells
end

function P.recipe(line, spell)
    local key = line .. ":" .. spell
    if unpacked[key] then
        return unpacked[key]
    end
    local recipes = F.Static.recipeBook(line)
    local packed = recipes and recipes[spell]
    if not packed then
        return nil
    end
    local f = {}
    for v in (packed .. ","):gmatch("([^,]*),") do
        f[#f + 1] = v
    end
    local yellow, grey, source = tonumber(f[2]), tonumber(f[3]), f[5]
    local r = {
        spell = spell,
        learn = tonumber(f[1]),
        yellow = yellow,
        green = math.floor((yellow + grey) / 2),
        grey = grey,
        skillUps = tonumber(f[4]),
        trainer = source == "T" or tonumber(source) ~= nil,
        unknown = source == "U", -- no source lists it: only once learned
        specialization = tonumber(source),
        cost = tonumber(f[6]),
        item = tonumber(f[7]) or 0,
        makes = tonumber(f[8]) or 1,
        reagents = {},
    }
    for i = 9, #f do
        local item, count = f[i]:match("^(%d+):(%d+)$")
        if item then
            r.reagents[#r.reagents + 1] = { tonumber(item), tonumber(count) }
        end
    end
    unpacked[key] = r
    return r
end

-- The professions an item is a material of on the way to MAX_SKILL, each with the skills it is used at
-- ({ line, from, to }), the longest stretch first. Data/Levellers.lua is WoW Forever's: Retail has other recipes.
function P.users(item)
    local out = {}
    local packed = not F.AH.isRetail() and F.Static.levellers[item]
    for line, from, to in (packed or ""):gmatch("(%d+):(%d+):(%d+)") do
        out[#out + 1] = { line = tonumber(line), from = tonumber(from), to = tonumber(to) }
    end
    table.sort(out, function(a, b)
        local wide, other = a.to - a.from, b.to - b.from
        if wide ~= other then
            return wide > other
        end
        return a.line < b.line
    end)
    return out
end

-- The materials levellers buy that sell in this house, the most gold a day first, at most `most` keys. What a
-- merchant sells is left out: nobody has to buy it from a player.
function P.materials(history, now, most)
    local found, least = {}, F.Market.check(F.db.settings, "resaleMinSales")
    for id in pairs(not F.AH.isRetail() and F.Static.levellers or {}) do
        for _, kind in ipairs({ "c:", "i:" }) do
            local key = kind .. id
            if history[key] and not F.Shopping.blocked(key) and not F.Crafting.merchantPrice(id) then
                local sells, h = F.Deals.sellPriceOf(key, history)
                local sale = sells and F.Deals.rateOf(key, h, sells, now, 1)
                if sale and sale.known and sale.perDay >= least then
                    found[#found + 1] = { key = key, gold = sells * sale.perDay }
                end
            end
        end
    end
    table.sort(found, function(a, b)
        if a.gold ~= b.gold then
            return a.gold > b.gold
        end
        return a.key < b.key
    end)
    local keys = {}
    for i = 1, math.min(most, #found) do
        keys[i] = found[i].key
    end
    return keys
end

-- The recipe item teaching it: { items, A, H (cheapest vendor price of the side) }.
function P.pattern(line, spell)
    local patterns = F.Static.recipePatterns(line)
    local packed = patterns and patterns[spell]
    if not packed then
        return nil
    end
    local items, _, a, h = packed:match("^([^,]*),([^,]*),([^,]*),([^,]*),")
    local p = { items = {}, A = tonumber(a), H = tonumber(h) }
    for id in (items or ""):gmatch("%d+") do
        p.items[#p.items + 1] = tonumber(id)
    end
    return p
end

function P.spells(line)
    local list = spellsOf[line]
    if not list then
        list = {}
        local recipes = F.Static.recipeBook(line)
        if not recipes then
            return list
        end
        for spell in pairs(recipes) do
            list[#list + 1] = spell
        end
        table.sort(list)
        spellsOf[line] = list
    end
    return list
end

-- The chance one craft gives a point: always below yellow, then falling to none at grey.
function P.chance(r, skill)
    if skill >= r.grey then
        return 0
    end
    if skill < r.yellow or r.grey <= r.yellow then
        return 1
    end
    return (r.grey - skill) / (r.grey - r.yellow)
end

-- Asked once per item: the plan weighs the same materials at every skill point.
local function once(read)
    local seen = {}
    return function(item)
        local v = seen[item]
        if v == nil then
            v = read and read(item) or false
            seen[item] = v
        end
        return v or nil
    end
end

-- Among the recipes that give points: one with known prices before one without, orange and
-- yellow before green, then by the route's own measure.
local function pick(candidates, route)
    local anyKnown, anyBright = false, false
    for _, c in ipairs(candidates) do
        anyKnown = anyKnown or c.per ~= nil
    end
    for _, c in ipairs(candidates) do
        anyBright = anyBright or (c.per ~= nil) == anyKnown and not c.green
    end
    local class, cheapest = {}, nil
    for _, c in ipairs(candidates) do
        if (c.per ~= nil) == anyKnown and (not c.green or not anyBright) then
            class[#class + 1] = c
            if c.per and (not cheapest or c.per < cheapest) then
                cheapest = c.per
            end
        end
    end
    local craftValue = route == "balanced" and cheapest and BALANCED_CRAFT * cheapest or 0
    local function better(a, b)
        if anyKnown then
            if route == "fastest" and math.abs(a.crafts - b.crafts) > FAST_SAME * math.min(a.crafts, b.crafts) then
                return a.crafts < b.crafts
            end
            local x, y = a.per + a.crafts * craftValue, b.per + b.crafts * craftValue
            if x ~= y then
                return x < y
            end
        end
        if a.chance ~= b.chance then
            return a.chance > b.chance
        end
        return a.r.spell < b.r.spell
    end
    local best
    for _, c in ipairs(class) do
        if not best or better(c, best) then
            best = c
        end
    end
    return best, anyKnown
end

local function recipeCosts(o)
    local line = o.line
    local known, specs = o.known or {}, o.specializations or {}
    local price, vendorPrice = once(o.price), once(o.vendor)
    -- What the player already has is free until the plan has used it up.
    local owned, stock = {}, {}
    local function left(item)
        if owned[item] == nil then
            owned[item] = o.have and o.have(item) or 0
            stock[item] = owned[item]
        end
        return stock[item]
    end
    local recipes, makers, material = {}, {}, {}
    for _, spell in ipairs(P.spells(line)) do
        -- One Mooncloth takes four days: a recipe with a cooldown is no way to gain points.
        -- An oven or a foundry has to be built first.
        local station = F.Static.recipeStations[spell]
        if not F.Static.recipeCooldowns[spell] and (not station or known[station]) then
            local r = P.recipe(line, spell)
            recipes[#recipes + 1] = r
            if r.item > 0 then
                makers[r.item] = makers[r.item] or {}
                table.insert(makers[r.item], r)
            end
            for _, reagent in ipairs(r.reagents) do
                material[reagent[1]] = true
            end
        end
    end
    -- What a merchant pays for one craft's product; not for what the profession uses later.
    local function vendorBack(r)
        if not o.vendor or r.item <= 0 or material[r.item] then
            return 0
        end
        return (vendorPrice(r.item) or 0) * r.makes
    end
    local learned, patternPrices, listedCache = {}, {}, {}
    local choosing = true
    local trained = once(o.trained) -- what a trainer the player visited asks for the recipe
    local function patternCost(r)
        if r.trainer or trained(r.spell) or not o.patternPrice then
            return nil
        end
        if patternPrices[r.spell] == nil then
            patternPrices[r.spell] = o.patternPrice(r.spell) or false
        end
        return patternPrices[r.spell] or nil
    end
    local function learnCost(r)
        local seen = trained(r.spell)
        if seen then
            return seen.cost
        elseif r.trainer then
            return r.cost
        end
        return patternCost(r)
    end
    -- A recipe from an item counts like a trainer's when the item has a price; without one it is a
    -- last resort (`fallback`).
    local function available(r, skill, fallback)
        if known[r.spell] or learned[r.spell] then
            return true
        end
        local seen = trained(r.spell)
        local from = seen and seen.skill or r.learn
        if not from or from > skill then
            return false
        end
        if seen or r.trainer then
            return not r.specialization or specs[r.specialization] == true
        end
        return patternCost(r) ~= nil or fallback == true and not r.unknown
    end
    -- The price of one when `need` more are wanted: while choosing, what is past the listings
    -- counts dearer.
    local function bought(item, need)
        local p = price(item)
        if not p or not choosing or need <= 0 or not o.listed then
            return p
        end
        if listedCache[item] == nil then
            listedCache[item] = o.listed(item) or false
        end
        local listed = listedCache[item]
        local buy = need - math.max(0, left(item))
        if not listed or buy <= 0 then
            return p
        end
        local used = math.max(0, -left(item))
        local over = math.max(0, used + buy - listed) - math.max(0, used - listed)
        return p * (1 + (OVER_LISTED - 1) * over / need)
    end
    local memo
    -- The cost of one unit when `need` are wanted: buying, or crafting when cheaper (or the only
    -- way). What the player has is free only when it covers all of `need`.
    local function unitCost(item, skill, depth, seen, need)
        -- Most materials can only be bought. A plan asks for them tens of thousands of times.
        if not makers[item] then
            return left(item) >= need and 0 or bought(item, need)
        end
        local costs = memo[item]
        if not costs then
            costs = {}
            memo[item] = costs
        end
        local before = costs[need]
        if before then
            return before[1] or nil, before[2]
        end
        local best, via = bought(item, need), nil
        if left(item) >= need then
            best = 0
        end
        if best ~= 0 and depth < MAX_DEPTH then
            for _, m in ipairs(makers[item]) do
                if available(m, skill) and not seen[m.spell] then
                    seen[m.spell] = true
                    local total = 0
                    for _, reagent in ipairs(m.reagents) do
                        local c = unitCost(reagent[1], skill, depth + 1, seen, reagent[2] * need / m.makes)
                        if not c then
                            total = nil
                            break
                        end
                        total = total + c * reagent[2]
                    end
                    seen[m.spell] = nil
                    if total and (not best or total / m.makes < best) then
                        best, via = total / m.makes, m
                    end
                end
            end
        end
        costs[need] = { best or false, via }
        return best, via
    end
    local function craftCost(r, skill, perPoint)
        local total, seen = 0, { [r.spell] = true }
        for _, reagent in ipairs(r.reagents) do
            local need = reagent[2] * (perPoint or 1)
            local c = unitCost(reagent[1], skill, 1, seen, need)
            if c == 0 and perPoint and left(reagent[1]) < need then
                c = bought(reagent[1], need)
            end
            if not c then
                return nil
            end
            total = total + c * reagent[2]
        end
        return total
    end
    -- The base materials behind `count` of an item, added into `into`.
    local function expand(item, count, skill, depth, into)
        memo = {}
        local _, via = unitCost(item, skill, depth, {}, count)
        if via then
            local crafts = math.ceil(count / via.makes)
            for _, reagent in ipairs(via.reagents) do
                expand(reagent[1], reagent[2] * crafts, skill, depth + 1, into)
            end
            return via, crafts
        end
        into[item] = (into[item] or 0) + count
    end
    local function use(mats)
        for item, n in pairs(mats) do
            stock[item] = left(item) - n
        end
    end
    local function startStep()
        memo = {}
    end
    local function resetStock()
        choosing = false
        for item, n in pairs(owned) do
            stock[item] = n
        end
    end
    return {
        recipes = recipes,
        known = known,
        learned = learned,
        price = price,
        owned = owned,
        startStep = startStep,
        resetStock = resetStock,
        available = available,
        craftCost = craftCost,
        learnCost = learnCost,
        trained = trained,
        vendorBack = vendorBack,
        expand = expand,
        use = use,
    }
end

local function chooseRecipes(o, costs, target)
    local route = o.route or "cheapest"
    -- One point at a time: the recipe that costs the least for it (materials and learning), less
    -- what a merchant pays for the product. Auction sales of what is made are not counted: a route
    -- that "pays" by flooding the market costs gold in the end.
    local picks, skill, gap = {}, o.skill, nil
    local recipes = costs.recipes
    while skill < target do
        costs.startStep()
        -- The skill only rises, so a grey recipe gives no point from here on.
        for i = #recipes, 1, -1 do
            if skill >= recipes[i].grey then
                table.remove(recipes, i)
            end
        end
        local best
        for pass = 1, 2 do
            local candidates = {}
            for _, r in ipairs(recipes) do
                local chance = costs.available(r, skill, pass == 2) and P.chance(r, skill) or 0
                if chance > 0 then
                    local p = chance * r.skillUps
                    local c = costs.craftCost(r, skill, 1 / p)
                    local per
                    if c then
                        per = math.max(0, c - costs.vendorBack(r)) / p
                        if not (costs.known[r.spell] or costs.learned[r.spell]) then
                            per = per + (costs.learnCost(r) or 0) / math.max(1, math.min(r.grey, target) - skill)
                        end
                    end
                    candidates[#candidates + 1] =
                        { r = r, per = per, chance = chance, crafts = 1 / p, green = skill >= r.green }
                end
            end
            local priced
            best, priced = pick(candidates, route)
            if best and (priced or pass == 2) then
                break
            end
        end
        if not best then
            gap = skill
            break
        end
        local r = best.r
        if not costs.known[r.spell] then
            costs.learned[r.spell] = true
        end
        local p = best.chance * r.skillUps
        -- Crafts until the point comes: 1/p on average, with variance (1-p)/p^2.
        picks[#picks + 1] = { r = r, skill = skill, crafts = 1 / p, spread = math.max(0, 1 - p) / (p * p) }
        if o.have or o.listed then
            local mats = {}
            for _, reagent in ipairs(r.reagents) do
                costs.expand(reagent[1], reagent[2] / p, skill, 1, mats)
            end
            costs.use(mats)
        end
        skill = skill + 1
    end
    return picks, gap
end

-- The plan
-- o = { line, skill, target, maxSkill, level, route, badLuck (false: average counts),
--   known = { [spell] = true }, specializations = { [spell] = true },
--   price(item), vendor(item) (what a merchant pays), patternPrice(spell), have(item), listed(item),
--   trained(spell) ({ cost, skill, name } of a trainer the player visited) }
-- Returns { from, to, steps, materials = { [item] = count }, training, patternCost, vendorBack,
--   unknownPrices, unknownTraining, gap (the skill no recipe gets past) }.
function P.plan(o)
    local target = o.target or P.MAX_SKILL
    local costs = recipeCosts(o)
    local picks, gap = chooseRecipes(o, costs, target)
    -- Recount from the original stock at real prices once the route is fixed.
    costs.resetStock()
    local z = o.badLuck == false and 0 or SAFE_Z
    local plan = {
        from = o.skill,
        to = gap or target,
        gap = gap,
        steps = {},
        materials = {},
        unknownPrices = {},
        training = 0,
        patternCost = 0,
        vendorBack = 0,
        unknownTraining = false,
    }
    local ranks = P.RANKS_BY_LINE[o.line] or P.RANKS
    local function rankAt(s)
        for _, rank in ipairs(ranks) do
            if s == rank.cap and (not o.maxSkill or o.maxSkill <= rank.cap) then
                return rank
            end
        end
    end
    local average, exact, spread = {}, {}, {}
    local taught = {}
    local i = 1
    while i <= #picks do
        local first = picks[i]
        local rank = rankAt(first.skill)
        if rank then
            local cost = rank.cost
            if rank.how == "book" then
                local ah = costs.price(rank.item)
                cost = ah and ah < cost and ah or cost
            end
            plan.steps[#plan.steps + 1] = {
                kind = "rank",
                rank = rank,
                cost = cost,
                from = first.skill,
                to = first.skill,
                levelShort = o.level ~= nil and o.level < rank.level or nil,
            }
            plan.training = plan.training + cost
        end
        local r = first.r
        local step = { kind = "craft", spell = r.spell, recipe = r, from = first.skill, to = first.skill + 1 }
        local expected, variance = first.crafts, first.spread
        i = i + 1
        while i <= #picks and picks[i].r == r and not rankAt(picks[i].skill) do
            expected, variance = expected + picks[i].crafts, variance + picks[i].spread
            step.to = picks[i].skill + 1
            i = i + 1
        end
        step.crafts = math.ceil(expected - 1e-9)
        step.safe = math.ceil(step.crafts + z * math.sqrt(variance) - 1e-9)
        plan.vendorBack = plan.vendorBack + costs.vendorBack(r) * step.crafts
        if not costs.known[r.spell] and not taught[r.spell] then
            taught[r.spell] = true
            local seen = costs.trained(r.spell)
            step.learn = {
                cost = costs.learnCost(r),
                pattern = not (seen or r.trainer) or nil,
                name = seen and seen.name,
            }
            if not step.learn.cost then
                plan.unknownTraining = true
            elseif step.learn.pattern then
                plan.patternCost = plan.patternCost + step.learn.cost
            else
                plan.training = plan.training + step.learn.cost
            end
        end
        local mats = {}
        for _, reagent in ipairs(r.reagents) do
            costs.expand(reagent[1], reagent[2] * step.crafts, step.from, 1, mats)
        end
        step.materials = {}
        for item, count in pairs(mats) do
            step.materials[#step.materials + 1] = { item, count }
        end
        table.sort(step.materials, function(a, b)
            return a[1] < b[1]
        end)
        step.costPerCraft = P.materialValue(step, costs.price)
        costs.use(mats)
        for item, n in pairs(mats) do
            local per = n / step.crafts
            average[item] = (average[item] or 0) + n
            exact[item] = (exact[item] or 0) + per * expected
            spread[item] = (spread[item] or 0) + per * per * variance
        end
        plan.steps[#plan.steps + 1] = step
    end
    -- What to buy: enough 49 times in 50, except for what the player already has enough of.
    for item, n in pairs(average) do
        local mine = costs.owned[item] or 0
        local safe = math.max(n, math.ceil(n + z * math.sqrt(spread[item]) - 1e-9))
        if mine >= exact[item] - 1e-9 then
            safe = math.min(safe, mine)
        end
        plan.materials[item] = safe
        if not costs.price(item) and safe > mine then
            plan.unknownPrices[item] = true
        end
    end
    return plan
end

function P.materialValue(step, price)
    local total = 0
    for _, reagent in ipairs(step.materials) do
        local unit = price(reagent[1])
        if not unit then
            return nil
        end
        total = total + unit * reagent[2]
    end
    return total / step.crafts
end

-- What the plan still needs bought, dearest first, and the gold in all.
function P.shopping(plan, have, price, listed)
    local list, total = {}, plan.training + plan.patternCost - plan.vendorBack
    local byItem = {}
    for item, need in pairs(plan.materials) do
        local got = math.min(need, have(item) or 0)
        local unit = price(item)
        local row = { item = item, need = need, have = got, buy = need - got, unit = unit }
        local n = listed and row.buy > 0 and listed(item)
        if n and row.buy > n then
            row.listed = n
        end
        row.cost = unit and row.buy * unit or nil
        total = total + (row.cost or 0)
        list[#list + 1] = row
        byItem[item] = row
    end
    local function unitOf(item)
        return byItem[item] and byItem[item].unit
    end
    for _, step in ipairs(plan.steps or {}) do
        if step.materials then
            step.costPerCraft = P.materialValue(step, unitOf)
        end
    end
    table.sort(list, function(a, b)
        if (a.cost or -1) ~= (b.cost or -1) then
            return (a.cost or -1) > (b.cost or -1)
        end
        return a.item < b.item
    end)
    return list, total, byItem
end

-- From the game
-- The character's skill and cap in a profession of the table, or nil when not learned.
function P.skillOf(line)
    for _, p in ipairs(F.Crafting.professions()) do
        if p.line == line then
            return p.rank, p.maxRank
        end
    end
end

-- Bags, bank and mail, as Crafting counts them.
function P.have(item)
    return F.Crafting.have(item)
end

function P.price(item)
    local history = F.Data.market(F.db, F.Engine.scope()).history
    return (F.Crafting.buyCost(history, item))
end

-- Units listed at the last full scan; nil when a merchant is the source or nothing is known.
function P.listed(item)
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local _, from = F.Crafting.buyCost(history, item)
    if from ~= "auction" then
        return nil
    end
    local kind = F.AH.kindOf(item)
    local h = kind and history[U.key(kind, item)]
    return h and h.units or nil
end

local function side()
    return UnitFactionGroup and UnitFactionGroup("player") == "Horde" and "H" or "A"
end

-- The shipped recipe a trainer's service teaches: by what it makes, or by its name for an enchant.
local ENCHANTING = 333
local function recipeOf(service)
    local spells = service.item and F.Static.recipeProducts(service.item)
    local only
    for spell in pairs(spells or {}) do
        if F.Compat.spellName(spell) == service.name then
            return spell
        end
        only = only == nil and spell or false -- two recipes for one product: only the name tells
    end
    if service.item then
        return only or nil
    end
    for _, spell in ipairs(P.spells(ENCHANTING)) do
        if F.Compat.spellName(spell) == service.name then
            return spell
        end
    end
end

-- Saves what the open trainer asks for each recipe, for every character of the side. The price
-- already has the discount of the character's standing.
function P.learnTrainer()
    local services = not F.AH.isRetail() and F.Compat.trainerServices() or {}
    for _, service in ipairs(services) do
        local spell = U.finite(service.cost) and type(service.name) == "string" and recipeOf(service)
        if spell then
            F.db.trainers = F.db.trainers or {}
            local mine = F.db.trainers[side()] or {}
            F.db.trainers[side()] = mine
            mine[spell] = {
                cost = service.cost,
                skill = U.finite(service.skill) and service.skill or nil,
                name = F.Compat.npcName(),
                at = F.Engine.clock(),
            }
        end
    end
end

-- What the trainer the player visited asks for the recipe: { cost, skill, name }.
local function trainedAt(spell)
    local mine = F.db.trainers and F.db.trainers[side()]
    return mine and mine[spell]
end

-- The cheapest item that teaches the recipe, at a merchant of the side or on the auction house, and
-- which item it is.
local function patternPrice(line, spell)
    local pattern = P.pattern(line, spell)
    if not pattern then
        return nil
    end
    local best, from = pattern[side()], pattern.items[1]
    for _, item in ipairs(pattern.items) do
        local ah = P.price(item)
        if ah and (not best or ah < best) then
            best, from = ah, item
        end
    end
    return best, from
end

-- The recipes this character can learn now and earn with, the most profit a craft first: { spell,
-- key, id = what it makes, profit, perDay, cost = learning it, from = the trainer's name or item =
-- the recipe to buy, crafts = how many pay for it }. Recipes without a known source are left out, and so
-- are those for an oven or a foundry the character cannot build.
function P.learnable()
    if F.AH.isRetail() then
        return {} -- the recipe book is Forever's
    end
    local out, prices = {}, {}
    for _, line in ipairs(P.LINES) do
        local skill = P.skillOf(line) or 0
        for _, spell in ipairs(skill > 0 and P.spells(line) or {}) do
            local r, seen = P.recipe(line, spell), trainedAt(spell)
            local need = seen and seen.skill or r.learn
            local taught = seen or r.trainer
            local station = F.Static.recipeStations[spell]
            if
                r.item > 0
                and need
                and need <= skill
                and F.Compat.spellKnown(spell) ~= true
                and (not r.specialization or F.Compat.spellKnown(r.specialization) == true)
                and (not station or F.Compat.spellKnown(station) == true)
            then
                local cost, item
                if taught then
                    cost = seen and seen.cost or r.cost
                else
                    cost, item = patternPrice(line, spell)
                end
                local row = cost and F.Crafting.craftRow(spell, { out = r.item, n = r.makes, r = r.reagents }, prices)
                if row and row.profit and row.profit > 0 then
                    out[#out + 1] = {
                        spell = spell,
                        id = r.item,
                        key = row.key,
                        profit = row.profit,
                        perDay = row.perDay,
                        cost = cost,
                        item = item,
                        from = seen and seen.name,
                        crafts = math.ceil(cost / row.profit),
                    }
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.profit ~= b.profit then
            return a.profit > b.profit
        end
        return a.spell < b.spell
    end)
    return out
end

-- What the last plan the player looked at still has to buy: units by item. Farm counts them as needed.
P.wantedAt = 0
function P.want(plan)
    local out = {}
    for _, row in ipairs(plan and P.shopping(plan, P.have, P.price) or {}) do
        out[row.item] = row.buy > 0 and row.buy or nil
    end
    P.wanted, P.wantedAt = out, P.wantedAt + 1
    return plan
end

function P.now(line, skill, target, route)
    local rank, maxRank = P.skillOf(line)
    local known, specs = {}, {}
    for _, spell in ipairs(P.spells(line)) do
        if F.Compat.spellKnown(spell) == true then
            known[spell] = true
        end
        local s = P.recipe(line, spell).specialization
        if s and specs[s] == nil then
            specs[s] = F.Compat.spellKnown(s) == true
        end
    end
    return F.Data.reading(P.plan, {
        line = line,
        skill = skill or rank or 1,
        target = target or P.MAX_SKILL,
        maxSkill = rank and maxRank or nil,
        level = UnitLevel and UnitLevel("player") or nil,
        route = route,
        known = known,
        specializations = specs,
        price = P.price,
        vendor = function(item)
            return F.AH.vendorPrice(item)
        end,
        have = P.have,
        listed = P.listed,
        trained = trainedAt,
        patternPrice = function(spell)
            return (patternPrice(line, spell))
        end,
    })
end
