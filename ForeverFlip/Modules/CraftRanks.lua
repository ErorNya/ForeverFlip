-- Quality ranks of Retail crafts. The crafter's skill decides which rank of the product comes out, better materials
-- add to the skill, and concentration buys the next rank. The game tells all this for one choice of materials at a
-- time and only while the profession window is open, so each learned recipe is asked about its choices there and the
-- answers are saved with it. At the auction house the cheapest materials of every rank follow from them and the prices.
local F = ForeverFlip
local K = {}
F.CraftRanks = K

-- All choices of whole slots are asked for up to this many; with more, each better material is asked for alone.
K.MOST = 32
-- Skill kept in hand when a slot holds two ranks: the game rounds the skill of each answer to a whole number.
K.MARGIN = 1

local queue, news = {}, false

local function modified(slot)
    return slot.dataSlotType == Enum.TradeskillSlotDataType.ModifiedReagent
end

-- Ask about the recipe `r` (Crafting.learn has just read it from `schematic`) in one of the next frames.
function K.want(id, r, schematic, info)
    if
        not F.Compat.isRetail()
        or not info.learned
        or not info.supportsQualities
        or info.alwaysUsesLowestQuality
        or not schematic.hasCraftingOperationInfo
        or (info.maxQuality or 0) < 2
    then
        r.ranks = nil
        return
    end
    -- In the order of r.slots, which holds the required ones.
    local slots, at, counts = {}, {}, {}
    for _, slot in ipairs(schematic.reagentSlotSchematics) do
        if slot.required ~= false then
            slots[#slots + 1] = slot
            local options = #r.slots[#slots].options
            if modified(slot) and options > 1 then
                at[#at + 1], counts[#counts + 1] = #slots, options
            end
        end
    end
    queue[#queue + 1] = { id = id, r = r, slots = slots, at = at, counts = counts, info = info, tries = {} }
end

function K.working()
    return queue[1] ~= nil
end

-- The rows of the recipes read since the last time: their materials and products are others now.
local function tell()
    if news then
        news = false
        F.Crafting.forgetRows()
        F.Engine.changed()
        return true
    end
end

function K.stop()
    queue = {}
    tell()
end

-- The choices to ask about: for each slot with ranks, which of its options fills it. The first is the plainest.
local function picksFor(counts)
    local total, out = 1, {}
    for _, n in ipairs(counts) do
        total = total * n
    end
    if total <= K.MOST then
        for i = 0, total - 1 do
            local pick, rest = {}, i
            for s, n in ipairs(counts) do
                pick[s] = rest % n + 1
                rest = math.floor(rest / n)
            end
            out[#out + 1] = pick
        end
        return out
    end
    local plain = {}
    for s in ipairs(counts) do
        plain[s] = 1
    end
    out[1] = plain
    for s, n in ipairs(counts) do
        for option = 2, n do
            local pick = { unpack(plain) }
            pick[s] = option
            out[#out + 1] = pick
        end
    end
    -- And the best of the first two slots, of the first three, and so on.
    for last = 2, #counts do
        local pick = { unpack(plain) }
        for s = 1, last do
            pick[s] = counts[s]
        end
        out[#out + 1] = pick
    end
    return out
end

-- What the game makes of these materials: nil when its window shows another profession or none.
local function ask(id, sent)
    local ok, info = pcall(C_TradeSkillUI.GetCraftingOperationInfo, id, sent, nil, false)
    return ok and type(info) == "table" and info.isQualityCraft and info or nil
end

local function skillOf(info)
    return info.baseSkill + info.bonusSkill
end

local function sentFor(job, pick)
    local sent = {}
    for i, slot in ipairs(job.slots) do
        if modified(slot) then
            local option = 1
            for s, at in ipairs(job.at) do
                option = at == i and pick[s] or option
            end
            local m = job.r.slots[i].options[option]
            sent[#sent + 1] = { reagent = { itemID = m[1] }, dataSlotIndex = slot.dataSlotIndex, quantity = m[2] }
        end
    end
    return sent
end

-- "picks:rank:skill:points" for each answer, the picks a digit a slot.
local function packed(tries)
    local out = {}
    for i, t in ipairs(tries) do
        out[i] = string.format("%s:%d:%g:%d", table.concat(t.pick), t.rank, t.skill, t.points)
    end
    return table.concat(out, " ")
end

local read = setmetatable({}, { __mode = "k" })
local function triesOf(ranks)
    local list = read[ranks]
    if not list then
        list = {}
        for picks, rank, skill, points in ranks.tries:gmatch("(%d*):(%d+):([%d.]+):(%d+)") do
            local pick = {}
            for digit in picks:gmatch("%d") do
                pick[#pick + 1] = tonumber(digit)
            end
            list[#list + 1] = { pick = pick, rank = tonumber(rank), skill = tonumber(skill), points = tonumber(points) }
        end
        read[ranks] = list
    end
    return list
end

-- The items of the ranks. A reagent or a potion is an item of its own in each; gear is one item at several item
-- levels, and the link of a rank carries its level.
local function products(job)
    local T = C_TradeSkillUI
    local items = T.GetRecipeQualityItemIDs(job.id)
    if items and #items > 1 then
        return { unpack(items) }
    end
    local links, sent = {}, sentFor(job, {})
    for rank, quality in ipairs(job.info.qualityIDs or {}) do
        local ok, made = pcall(T.GetRecipeOutputItemData, job.id, sent, nil, quality)
        links[rank] = ok and type(made) == "table" and made.hyperlink or nil
    end
    return nil, links
end

local function finish(job)
    local r, tries = job.r, job.tries
    local base = tries[1]
    local ranks = {
        max = job.info.maxQuality,
        skill = base.skill,
        from = base.rank,
        to = base.rank,
        starts = {},
        add = {},
        index = {},
        slots = job.at,
        currency = job.currency,
        tries = packed(tries),
    }
    for _, t in ipairs(tries) do
        ranks.from, ranks.to = math.min(ranks.from, t.rank), math.max(ranks.to, t.rank)
        -- A material that moves the thresholds cannot be mixed by its skill. Its own answer still counts.
        if t.need == base.need then
            ranks.starts[t.rank] = t.lower
            ranks.starts[t.rank + 1] = t.upper > t.lower and t.upper or ranks.starts[t.rank + 1]
            local better, only = 0, nil
            for s, option in ipairs(t.pick) do
                if option > 1 then
                    better, only = better + 1, s
                end
            end
            if better == 1 then
                local m = r.slots[job.at[only]].options[t.pick[only]]
                ranks.add[m[1]] = (t.skill - base.skill) / m[2]
            end
        end
    end
    for _, at in ipairs(job.at) do
        ranks.add[r.slots[at].options[1][1]] = 0
    end
    for i, slot in ipairs(job.slots) do
        for _, m in ipairs(modified(slot) and r.slots[i].options or {}) do
            ranks.index[m[1]] = slot.dataSlotIndex
        end
    end
    ranks.items, ranks.links = products(job)
    r.ranks = ranks
end

-- One question to the game. True when the recipe is done with.
local function step(job)
    job.picks = job.picks or picksFor(job.counts)
    local pick = job.picks[#job.tries + 1]
    local info = ask(job.id, sentFor(job, pick))
    if not info then
        return true
    end
    job.tries[#job.tries + 1] = {
        pick = pick,
        rank = info.craftingQuality,
        skill = skillOf(info),
        points = info.concentrationCost,
        lower = info.lowerSkillThreshold,
        upper = info.upperSkillTreshold,
        need = info.baseDifficulty + info.bonusDifficulty,
    }
    job.currency = info.concentrationCurrencyID
    if #job.tries == 1 and job.r.ranks then
        -- The same skill for the same materials: nothing was learned, equipped or changed since the last visit.
        local old = triesOf(job.r.ranks)
        local first, now = old[1], job.tries[1]
        if
            #old == #job.picks
            and first.skill == now.skill
            and first.rank == now.rank
            and first.points == now.points
            and job.r.ranks.max == job.info.maxQuality
        then
            return true
        end
    end
    if #job.tries == #job.picks then
        finish(job)
        news = true
        return true
    end
end

-- Called every frame while there are recipes to ask about, until `deadline` (debugprofilestop's time). True when the
-- last one is done and the prices have changed with it.
function K.work(deadline)
    local clock, asked = debugprofilestop, 0
    while queue[1] do
        if step(queue[1]) then
            table.remove(queue, 1)
        end
        asked = asked + 1
        if clock and deadline and clock() >= deadline or asked >= 40 then
            break
        end
    end
    return not queue[1] and tell() or false
end

-- The rank this item is of the recipe's product: nil for gear, whose ranks share an item.
function K.rankOf(ranks, id)
    for rank, item in ipairs(ranks.items or {}) do
        if item == id then
            return rank
        end
    end
end

-- The items the recipe can make: with `points` also the one that takes concentration.
function K.products(r, points)
    local ranks = r.ranks
    if not ranks or not ranks.items then
        return { r.out }
    end
    local out = {}
    for rank = ranks.from, points and math.min(ranks.to + 1, ranks.max) or ranks.to do
        out[#out + 1] = ranks.items[rank]
    end
    return out
end

-- The product of a rank: its item and the auction key.
function K.product(r, rank)
    local ranks = r.ranks
    local id = ranks.items and ranks.items[rank] or r.out
    return id, F.AH.keyFor(id, ranks.links and ranks.links[rank])
end

local function add(ranks, offer)
    return ranks.add[offer[1]] or 0
end

local function priceOf(offer)
    return offer.unit * offer[2]
end

-- A slot can hold two ranks of its material at once, unless they are needed in different amounts.
local function mixable(slot)
    for _, offer in ipairs(slot) do
        if offer[2] ~= slot[1][2] then
            return false
        end
    end
    return slot.ranked
end

-- The cheapest materials that bring the skill to `need`: units taken of each offer, their cost and the skill. Each
-- slot starts with its cheapest material, then the units that buy skill for the least gold are exchanged.
local function mix(ranks, offers, need)
    local take, cost, skill, steps = {}, 0, ranks.skill, {}
    for i, slot in ipairs(offers) do
        local at
        for n, o in ipairs(slot) do
            -- One that moves the thresholds (finish) has no skill of its own.
            if not slot.ranked or ranks.add[o[1]] then
                local best = slot[at]
                if
                    not best
                    or priceOf(o) < priceOf(best)
                    or priceOf(o) == priceOf(best) and add(ranks, o) > add(ranks, best)
                then
                    at = n
                end
            end
        end
        if not at then
            return nil
        end
        local now = slot[at]
        take[i] = { [at] = now[2] }
        cost, skill = cost + now.unit * now[2], skill + add(ranks, now) * now[2]
        while mixable(slot) do
            local next_, rate
            for n, o in ipairs(slot) do
                local gain = (ranks.add[o[1]] or -math.huge) - add(ranks, now)
                if gain > 0 then
                    local each = (o.unit - now.unit) / gain
                    if not rate or each < rate or each == rate and gain > next_.gain then
                        next_, rate = { slot = i, from = at, to = n, gain = gain, more = o.unit - now.unit }, each
                    end
                end
            end
            if not next_ then
                break
            end
            next_.rate, next_.units, next_.order = rate, now[2], #steps
            steps[#steps + 1] = next_
            at, now = next_.to, slot[next_.to]
        end
    end
    table.sort(steps, function(a, b)
        if a.rate ~= b.rate then
            return a.rate < b.rate
        end
        return a.order < b.order
    end)
    local function exchange(s, units)
        local slot = take[s.slot]
        slot[s.from], slot[s.to] = (slot[s.from] or 0) - units, (slot[s.to] or 0) + units
        cost, skill = cost + units * s.more, skill + units * s.gain
        s.taken = (s.taken or 0) + units
    end
    for _, s in ipairs(steps) do
        if skill >= need then
            break
        end
        exchange(s, math.min(s.units, math.ceil((need - skill) / s.gain - 1e-9)))
    end
    if skill < need then
        return nil
    end
    -- The last exchange can pass the mark by more than an earlier, dearer unit was worth.
    table.sort(steps, function(a, b)
        return a.more > b.more
    end)
    for _, s in ipairs(steps) do
        local back = math.min(s.taken or 0, math.max(0, take[s.slot][s.to] or 0))
        back = math.min(back, math.floor((skill - need) / s.gain + 1e-9))
        if back > 0 and s.more > 0 then
            exchange(s, -back)
        end
    end
    return take, cost, skill
end

-- The materials of one of the game's answers: nil when one of them has no price.
local function whole(ranks, offers, try)
    local take, cost = {}, 0
    for i, slot in ipairs(offers) do
        local wanted, at
        for s, ranked in ipairs(ranks.slots) do
            wanted = ranked == i and try.pick[s] or wanted
        end
        for n, o in ipairs(slot) do
            if wanted and o.at == wanted or not wanted and (not at or priceOf(o) < priceOf(slot[at])) then
                at = n
            end
        end
        if not at then
            return nil
        end
        take[i], cost = { [at] = slot[at][2] }, cost + slot[at].unit * slot[at][2]
    end
    return take, cost
end

local function startsAt(ranks, skill)
    local rank = ranks.from
    while ranks.starts[rank + 1] and skill >= ranks.starts[rank + 1] do
        rank = rank + 1
    end
    return math.min(rank, ranks.max)
end

-- What the recipe can make of these offers (Crafting's offersOf: the priced options of every slot): the cheapest
-- choice of materials for each rank, and every choice that reaches a rank with concentration. A choice is
-- { rank, cost, take, points }; Crafting puts the price of the product beside it.
function K.choices(ranks, offers)
    for _, at in ipairs(ranks.slots) do
        offers[at].ranked = true
    end
    local plain, focus, tries = {}, {}, triesOf(ranks)
    local function keep(rank, take, cost)
        if not plain[rank] or cost < plain[rank].cost then
            plain[rank] = { rank = rank, cost = cost, take = take }
        end
    end
    for _, t in ipairs(tries) do
        local take, cost = whole(ranks, offers, t)
        if take then
            keep(t.rank, take, cost)
            if t.points > 0 and t.rank < ranks.max then
                focus[#focus + 1] = { rank = t.rank + 1, cost = cost, take = take, points = t.points }
            end
        end
    end
    for rank = ranks.from, ranks.to do
        -- The first is the cheapest mix of all, whatever it makes.
        local starts = rank == ranks.from and -math.huge or ranks.starts[rank]
        local take, cost, skill
        if starts then
            take, cost, skill = mix(ranks, offers, starts + (ranks.margin or K.MARGIN))
        end
        if take then
            rank = startsAt(ranks, skill - (ranks.margin or K.MARGIN))
            keep(rank, take, cost)
            -- The points fall as the skill grows, so a choice with a little less skill says the most it can take.
            local points
            for _, t in ipairs(tries) do
                if t.rank == rank and t.skill <= skill and t.points > 0 then
                    points = math.min(points or t.points, t.points)
                end
            end
            if points and rank < ranks.max then
                focus[#focus + 1] = { rank = rank + 1, cost = cost, take = take, points = points }
            end
        end
    end
    return plain, focus
end

-- Calls `each(offer, units)` for every material of a choice.
function K.materials(choice, offers, each)
    for i, slot in ipairs(offers) do
        for n, offer in ipairs(slot) do
            local units = choice.take[i][n]
            if units and units > 0 then
                each(offer, units)
            end
        end
    end
end

-- The name a choice is saved under: its rank, with "c" when it takes concentration.
function K.name(choice)
    return choice.rank .. (choice.points and "c" or "")
end

-- Make this recipe in a rank of the player's choice (K.name); nil: whichever brings most.
function K.choose(id, name)
    local c = F.Engine.char()
    c.craftRank = c.craftRank or {}
    c.craftRank[id] = name
    F.Engine.changed()
end

-- The next choice of the row, after the last the best again.
function K.next(row)
    local chosen, take = (F.Engine.char().craftRank or {})[row.id], 1
    for i, choice in ipairs(row.ranks) do
        if K.name(choice) == chosen then
            take = i + 1
        end
    end
    K.choose(row.id, row.ranks[take] and K.name(row.ranks[take]) or nil)
end

-- The concentration the character has for this profession now.
function K.points(currency)
    return currency and F.Compat.currency(currency) or 0
end

-- With the profession window open the game is asked about the materials the row chose. When they give less than the
-- rank, either the skill itself has changed since the recipe was read ("stale"), or the mix needs more in hand, which
-- the recipe keeps from now on ("margin"). Nil when the game agrees.
function K.check(id, r, row)
    local ranks = r.ranks
    if not ranks or not row.rank then
        return nil
    end
    local function sent(materials)
        local out, counted = {}, ranks.skill
        for _, m in ipairs(materials) do
            local index = ranks.index[m[1]]
            if index then
                out[#out + 1] = { reagent = { itemID = m[1] }, dataSlotIndex = index, quantity = m[2] }
                counted = counted + add(ranks, m) * m[2]
            end
        end
        return out, counted
    end
    local mixed, counted = sent(row.reagents)
    local info = ask(id, mixed)
    if not info or info.craftingQuality >= row.rank - (row.points and 1 or 0) then
        return nil
    end
    local plain = {}
    for i, slot in ipairs(r.slots) do
        plain[i] = slot.options[1]
    end
    local base = ask(id, (sent(plain)))
    if base and skillOf(base) ~= ranks.skill then
        return "stale"
    end
    ranks.margin = math.max((ranks.margin or K.MARGIN) + 1, math.ceil(counted - skillOf(info)))
    return "margin"
end
