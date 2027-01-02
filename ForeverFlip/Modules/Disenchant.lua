-- Disenchanting: the expected value of the materials a green, blue or epic weapon or armor piece gives,
-- priced at the usual auction price of each material after the cut. A gear lot priced well below
-- that value is a "disenchant" deal for an enchanter.
--
-- The outcome table is the Classic Era one (item level band, quality, armor or weapon), with what
-- ForeverForge Auction found from logged disenchants: green weapons of item level 21-30 give
-- Greater Magic Essence, never an astral one. Your own disenchants are learned (LOOT_OPENED after
-- the spell) and mixed with the table from the first one: the table weighs as DE.TABLE_WEIGHT of them.
--
-- Retail (12.x) is another game: its item levels were squished and an item disenchants into the
-- materials of its own expansion, whatever its level. There an item's band is its expansion and
-- quality ("x11:2:a"); Midnight gear has a table (DE.MIDNIGHT), gear of older expansions is learned
-- from your own disenchants only, since a guess from the Classic table would price it wrong.
local F = ForeverFlip
local U = F.Util
local DE = {}
F.Disenchant = DE

DE.SPELL = 13262 -- Disenchant
-- What the table weighs beside your own disenchants. Your own alone, from 15 on, were off by 16% in a
-- simulation, mixed by 7%: in 46 of 100 cases 15 disenchants show no shard that drops at 5%.
DE.TABLE_WEIGHT = 20
DE.LEARN = 15 -- own disenchants before they count for a band that has no table

local STRANGE, SOUL, VISION, DREAM, ILLUSION = 10940, 11083, 11137, 11176, 16204
local LESSER_MAGIC, GREATER_MAGIC = 10938, 10939
local LESSER_ASTRAL, GREATER_ASTRAL = 10998, 11082
local LESSER_MYSTIC, GREATER_MYSTIC = 11134, 11135
local LESSER_NETHER, GREATER_NETHER = 11174, 11175
local LESSER_ETERNAL, GREATER_ETERNAL = 16202, 16203
local SMALL_GLIMMERING, LARGE_GLIMMERING = 10978, 11084
local SMALL_GLOWING, LARGE_GLOWING = 11138, 11139
local SMALL_RADIANT, LARGE_RADIANT = 11177, 11178
local SMALL_BRILLIANT, LARGE_BRILLIANT = 14343, 14344
local NEXUS = 20725

-- Midnight's reagents, each in two ranks (the second worth more): Eversinging Dust from uncommon
-- gear, Radiant Shard from rare, Dawn Crystal from epic.
local DUST_1, DUST_2 = 243599, 243600
local SHARD_1, SHARD_2 = 243602, 243603
local CRYSTAL_1, CRYSTAL_2 = 243605, 243606
DE.MIDNIGHT_EXPANSION = 11 -- LE_EXPANSION_MIDNIGHT, GetItemInfo's 15th answer
-- Expected units of each by quality, from Wowhead's disenchant logs of Midnight gear (item level 197
-- and up, November 2026): a green gives about two dust (a quarter of them rank 2), a blue a shard, an
-- epic a crystal, about a third and a half of them rank 2.
DE.MIDNIGHT = {
    [2] = { { DUST_1, 1.35 }, { DUST_2, 0.45 } },
    [3] = { { SHARD_1, 0.7 }, { SHARD_2, 0.3 } },
    [4] = { { CRYSTAL_1, 0.5 }, { CRYSTAL_2, 0.45 } },
}

-- The fewest and the most units one disenchant gives, each amount as likely as the others (Warcraft
-- Wiki's tables; the WoW Forever guide of WoW Professions has the same amounts).
local ONE, ONE_TWO, TWO_THREE = { 1, 1 }, { 1, 2 }, { 2, 3 }
local TWO_FOUR, TWO_FIVE, FOUR_SIX = { 2, 4 }, { 2, 5 }, { 4, 6 }

-- Uncommon items: { up to item level, dust, units, essence, units, shard, shard chance }.
-- Armor gives dust 75% (80% below level 16) and essence 20%; weapons swap the two. Weapons of item
-- level 51 to 60 give a shard in 3% (Warcraft Wiki and the WoW Professions guide): WEAPON_SHARD.
local UNCOMMON = {
    { 15, STRANGE, ONE_TWO, LESSER_MAGIC, ONE_TWO, nil, 0 },
    { 20, STRANGE, TWO_THREE, GREATER_MAGIC, ONE_TWO, SMALL_GLIMMERING, 0.05 },
    { 25, STRANGE, FOUR_SIX, LESSER_ASTRAL, ONE_TWO, SMALL_GLIMMERING, 0.1 },
    { 30, SOUL, ONE_TWO, GREATER_ASTRAL, ONE_TWO, LARGE_GLIMMERING, 0.05 },
    { 35, SOUL, TWO_FIVE, LESSER_MYSTIC, ONE_TWO, SMALL_GLOWING, 0.05 },
    { 40, VISION, ONE_TWO, GREATER_MYSTIC, ONE_TWO, LARGE_GLOWING, 0.05 },
    { 45, VISION, TWO_FIVE, LESSER_NETHER, ONE_TWO, SMALL_RADIANT, 0.05 },
    { 50, DREAM, ONE_TWO, GREATER_NETHER, ONE_TWO, LARGE_RADIANT, 0.05 },
    { 55, DREAM, TWO_FIVE, LESSER_ETERNAL, ONE_TWO, SMALL_BRILLIANT, 0.05 },
    { 60, ILLUSION, ONE_TWO, GREATER_ETERNAL, ONE_TWO, LARGE_BRILLIANT, 0.05 },
    { 65, ILLUSION, TWO_FIVE, GREATER_ETERNAL, TWO_THREE, LARGE_BRILLIANT, 0.05 },
    -- Above 65 the game's groups give the same; a band of its own, so what was learned stays.
    { 99, ILLUSION, TWO_FIVE, GREATER_ETERNAL, TWO_THREE, LARGE_BRILLIANT, 0.05 },
}

local WEAPON_SHARD = { from = 51, to = 60, share = 0.03 }

-- Rare items: one shard by item level band. The client (build 1.60.1.71619) keeps those up to item level 15 and from
-- 16 to 20 in groups of their own, and the shard Classic gives for them is not confirmed on WoW Forever. So they have
-- no table: a value too high makes the player overpay. Your own disenchants count from DE.LEARN on.
local RARE = {
    { 15 },
    { 20 },
    { 25, SMALL_GLIMMERING },
    { 30, LARGE_GLIMMERING },
    { 35, SMALL_GLOWING },
    { 40, LARGE_GLOWING },
    { 45, SMALL_RADIANT },
    { 50, LARGE_RADIANT },
    { 55, SMALL_BRILLIANT },
    { 65, LARGE_BRILLIANT },
    { 99, LARGE_BRILLIANT },
}

-- Epic items from item level 40: { up to item level, material, units }, the Forever
-- client's disenchant groups (build 1.60.1.70938). Those say one or two crystals above 60, but the
-- disenchants other players logged gave one, and a value too high makes the player overpay.
local EPIC = {
    { 45, SMALL_RADIANT, TWO_FOUR },
    { 50, LARGE_RADIANT, TWO_FOUR },
    { 55, SMALL_BRILLIANT, TWO_FOUR },
    { 60, NEXUS, ONE },
    { 99, NEXUS, ONE },
}

function DE.retail()
    return F.AH.isRetail() and true or false
end

-- The band of an item: a key for learning ("2:w:25" = green weapon up to item level 25; on Retail
-- "x11:2:w" = a green Midnight weapon) and the Classic table row; nil when it cannot be
-- disenchanted. `expansion`: GetItemInfo's, asked on Retail only.
function DE.band(quality, level, classID, expansion)
    if classID ~= 2 and classID ~= 4 then
        return nil
    end
    local kind = classID == 2 and "w" or "a"
    -- Item level 1 is a cosmetic appearance (Lost Soul Collector, a Midnight epic mace): the game
    -- answers "That item is not a valid target" to Disenchant on it.
    if U.finite(level) and level < 5 then
        return nil
    end
    if DE.retail() then
        if not U.finite(quality) or quality < 2 or quality > 4 or not U.finite(expansion) then
            return nil
        end
        return "x" .. expansion .. ":" .. quality .. ":" .. kind
    end
    if not U.finite(level) then
        return nil
    end
    local rows = quality == 2 and UNCOMMON or quality == 3 and RARE or quality == 4 and level >= 40 and EPIC
    for _, row in ipairs(rows or {}) do
        if level <= row[1] then
            return quality .. ":" .. kind .. ":" .. row[1], row
        end
    end
    return nil
end

-- Expected units with your own results of a band in them: { { itemID, units per disenchant } }, or nil
-- without any. `known`: the table's outcomes, which weigh as DE.TABLE_WEIGHT disenchants. Without a
-- table your own count alone, once DE.LEARN of them were seen.
local function learned(band, known)
    local seen = F.db and F.db.deSeen and F.db.deSeen[band]
    local n = type(seen) == "table" and U.finite(seen.n) and seen.n or 0
    if n < (known and 1 or DE.LEARN) then
        return nil
    end
    local weight = known and DE.TABLE_WEIGHT or 0
    local units = {}
    for _, o in ipairs(known or {}) do
        units[o[1]] = o[2] * weight
    end
    for id, got in pairs(seen) do
        if type(id) == "number" and U.finite(got) and got > 0 then
            units[id] = (units[id] or 0) + got
        end
    end
    local out = {}
    for id, sum in pairs(units) do
        out[#out + 1] = { id, sum / (n + weight) }
    end
    table.sort(out, function(a, b)
        return a[1] < b[1]
    end)
    return #out > 0 and out or nil
end

-- Whether the game never lets anyone disenchant the item (F.Static.noDisenchant, unpacked once).
local never
function DE.never(id)
    if not never then
        never = { ids = {}, runs = {} }
        for _, text in ipairs(F.Static.noDisenchant) do
            for first, last in text:gmatch("(%d+)%-?(%d*)") do
                if last == "" then
                    never.ids[tonumber(first)] = true
                else
                    never.runs[#never.runs + 1] = { tonumber(first), tonumber(last) }
                end
            end
        end
    end
    if never.ids[id] then
        return true
    end
    for _, run in ipairs(never.runs) do
        if id >= run[1] and id <= run[2] then
            return true
        end
    end
    return false
end

-- Whether the item is left out of disenchanting: a cosmetic appearance, or one the game refuses.
function DE.refuses(id)
    if not U.finite(id) then
        return false
    end
    local blocked = F.db and F.db.disenchantRefused
    return (type(blocked) == "table" and blocked[id] ~= nil)
        or F.Compat.cosmetic(id)
        or (not DE.retail() and DE.never(id))
end

-- What the Classic table says one disenchant can give: { { itemID, chance, { fewest, most units } } }; nil for
-- a band it has nothing certain about.
local function tableRolls(quality, level, classID, row)
    if quality == 2 then
        local shard = row[7]
        if classID == 2 and level >= WEAPON_SHARD.from and level <= WEAPON_SHARD.to then
            shard = WEAPON_SHARD.share
        end
        local dustShare = level <= 15 and 0.8 or 0.75
        local essenceShare = 1 - dustShare - shard
        local essence = row[4]
        if classID == 2 then
            dustShare, essenceShare = essenceShare, dustShare
            if level >= 21 and level <= 30 then
                essence = GREATER_MAGIC
            end
        end
        local out = { { row[2], dustShare, row[3] }, { essence, essenceShare, row[5] } }
        if row[6] then
            out[#out + 1] = { row[6], shard, ONE }
        end
        return out
    elseif not row[2] then
        return nil
    elseif quality == 3 then
        if row[2] == LARGE_BRILLIANT then
            return { { LARGE_BRILLIANT, 0.995, ONE }, { NEXUS, 0.005, ONE } }
        end
        return { { row[2], 1, ONE } }
    end
    return { { row[2], 1, row[3] } }
end

-- The same as { { itemID, expected units } }; nil without a table, as for older gear on Retail.
local function tableOutcomes(quality, level, classID, expansion, row)
    if DE.retail() then
        return expansion == DE.MIDNIGHT_EXPANSION and DE.MIDNIGHT[quality] or nil
    end
    local rolls = tableRolls(quality, level, classID, row)
    if not rolls then
        return nil
    end
    local out = {}
    for i, roll in ipairs(rolls) do
        out[i] = { roll[1], roll[2] * (roll[3][1] + roll[3][2]) / 2 }
    end
    return out
end

-- The same as the chance of each result: { ["itemID:units"] = chance }. A Midnight blue or epic gives
-- one piece. Of a Midnight green the logs tell the average amount alone, so it has no chances here.
local function tableResults(quality, level, classID, expansion, row)
    local out = {}
    if DE.retail() then
        if expansion ~= DE.MIDNIGHT_EXPANSION or quality == 2 then
            return nil
        end
        local one, two = unpack(DE.MIDNIGHT[quality])
        out[one[1] .. ":1"], out[two[1] .. ":1"] = one[2] / (one[2] + two[2]), two[2] / (one[2] + two[2])
        return out
    end
    local rolls = tableRolls(quality, level, classID, row)
    if not rolls then
        return nil
    end
    for _, roll in ipairs(rolls) do
        local least, most = roll[3][1], roll[3][2]
        for units = least, most do
            out[roll[1] .. ":" .. units] = roll[2] / (most - least + 1)
        end
    end
    return out
end

-- The chance of each result of an item, your own mixed in as in `learned`: a result with two materials
-- is "itemID:units+itemID:units". nil when the amounts are not known.
local function resultsOf(quality, level, classID, expansion)
    local band, row = DE.band(quality, level, classID, expansion)
    if not band then
        return nil
    end
    local known = tableResults(quality, level, classID, expansion, row)
    local seen = F.db.deSeen[band]
    local own, n = seen and seen.got or {}, 0
    for _, times in pairs(own) do
        n = n + times
    end
    if n < (known and 1 or DE.LEARN) then
        return known
    end
    local weight = known and DE.TABLE_WEIGHT or 0
    local out = {}
    for result, chance in pairs(known or {}) do
        out[result] = chance * weight / (n + weight)
    end
    for result, times in pairs(own) do
        out[result] = (out[result] or 0) + times / (n + weight)
    end
    return out
end

-- Outcomes { { itemID, expected units } } of an item of `quality` (2 to 4), `level` and class
-- (2 = weapon, 4 = armor); nil when it cannot be disenchanted. Second value: "yours" when your own
-- disenchants are in them, else "table".
function DE.outcomes(quality, level, classID, expansion)
    local band, row = DE.band(quality, level, classID, expansion)
    if not band then
        return nil
    end
    local known = tableOutcomes(quality, level, classID, expansion, row)
    local own = learned(band, known)
    if own then
        return own, "yours"
    end
    return known, known and "table" or nil
end

function DE.canDisenchant()
    return F.Compat.playerSpell(DE.SPELL)
end

function DE.active()
    -- A character who knows Disenchant always gets the deals on their page; another one only with the
    -- setting disenchantKnown off, to buy for an enchanter.
    return F.db and (DE.canDisenchant() or not F.Market.check(F.db.settings, "disenchantKnown")) or false
end

-- Why no disenchant deal can be found, the first that applies (nil: they can be, there is just none
-- right now): "unlearned" (this character does not know Disenchant), "noscan" (no full scan of
-- this house yet) or "noprices" (no material has a usual price yet).
DE.MATERIALS = {
    STRANGE,
    SOUL,
    VISION,
    DREAM,
    ILLUSION,
    LESSER_MAGIC,
    GREATER_MAGIC,
    LESSER_ASTRAL,
    GREATER_ASTRAL,
    LESSER_MYSTIC,
    GREATER_MYSTIC,
    LESSER_NETHER,
    GREATER_NETHER,
    LESSER_ETERNAL,
    GREATER_ETERNAL,
    SMALL_GLIMMERING,
    LARGE_GLIMMERING,
    SMALL_GLOWING,
    LARGE_GLOWING,
    SMALL_RADIANT,
    LARGE_RADIANT,
    SMALL_BRILLIANT,
    LARGE_BRILLIANT,
    NEXUS,
    DUST_1,
    DUST_2,
    SHARD_1,
    SHARD_2,
    CRYSTAL_1,
    CRYSTAL_2,
}
local material = {}
for _, id in ipairs(DE.MATERIALS) do
    material[id] = true
end

function DE.isMaterial(id)
    return material[id]
end

function DE.status(scanned)
    if not DE.active() then
        return "unlearned"
    elseif not scanned then
        return "noscan"
    end
    local history = F.Data.market(F.db, F.Engine.scope()).history
    for _, id in ipairs(DE.MATERIALS) do
        if U.finite(DE.materialPrice(history, id)) then
            return nil
        end
    end
    return "noprices"
end

-- Three lesser essences make one greater and a greater splits into three lesser, so neither is
-- worth more than the other form allows (ForeverForge Auction): { other form, units of it }.
local ESSENCE_PAIRS = {
    [LESSER_MAGIC] = { GREATER_MAGIC, 1 / 3 },
    [GREATER_MAGIC] = { LESSER_MAGIC, 3 },
    [LESSER_ASTRAL] = { GREATER_ASTRAL, 1 / 3 },
    [GREATER_ASTRAL] = { LESSER_ASTRAL, 3 },
    [LESSER_MYSTIC] = { GREATER_MYSTIC, 1 / 3 },
    [GREATER_MYSTIC] = { LESSER_MYSTIC, 3 },
    [LESSER_NETHER] = { GREATER_NETHER, 1 / 3 },
    [GREATER_NETHER] = { LESSER_NETHER, 3 },
    [LESSER_ETERNAL] = { GREATER_ETERNAL, 1 / 3 },
    [GREATER_ETERNAL] = { LESSER_ETERNAL, 3 },
}

-- Materials are commodities, older scans kept some as items: the key the history holds.
local function materialKey(history, id)
    local key = U.key("commodity", id)
    if not history[key] and history[U.key("item", id)] then
        key = U.key("item", id)
    end
    return key
end
local function usualOf(history, id)
    return (F.Deals.sellPriceOf(materialKey(history, id), history))
end

-- The usual price of a disenchanting material, an essence at most what its other form allows.
function DE.materialPrice(history, id)
    local price = usualOf(history, id)
    local pair = ESSENCE_PAIRS[id]
    local other = pair and usualOf(history, pair[1])
    if U.finite(other) then
        local cap = other * pair[2]
        price = U.finite(price) and math.min(price, cap) or nil
    end
    return price
end

-- What an essence turns into, how many of it are taken and how many come out.
local function turn(pair)
    if pair[2] < 1 then
        return pair[1], 3, 1
    end
    return pair[1], 1, 3
end

-- The other form of an essence, how many units of this one it takes for how many of the other, and what one
-- unit of this one brings sold as the other, after the cut (nil without its price). Nil for other items.
function DE.otherForm(id, history)
    local pair = ESSENCE_PAIRS[id]
    if not pair then
        return nil
    end
    local other, take, give = turn(pair)
    history = history or F.Data.market(F.db, F.Engine.scope()).history
    local price = usualOf(history, other)
    return other, take, give, U.finite(price) and math.floor(F.Market.net(price, give) / take) or nil
end

-- What is on sale of an item: a check or a scan of the last minutes, else the lots of a scan of the last
-- hour. After a purchase the scan still lists what was bought, so then only a check counts.
DE.LOTS_AGE = 3600
local function lotsNow(key, h, now)
    local check, last = F.Trade.prices[key], F.Scan.last
    local source = check and now - check.at <= F.Deals.FRESH and check or F.Trade.scanPrice(key)
    if source then
        return source.rows
    elseif last and type(last.purchased) == "table" and last.purchased[key] then
        return nil
    end
    return h and h.lots and U.finite(h.lotsAt) and now - h.lotsAt <= DE.LOTS_AGE and F.Trade.scanRows(h) or nil
end

-- The essences that pay to buy, turn into their other form and sell, the best first: Market.convert's
-- figures with { id, key, goalID, goal }. The other form's own price counts here and not DE.materialPrice,
-- which already keeps one form at what the other allows. What the player holds of either is sold first.
function DE.conversions()
    local history, now = F.Data.market(F.db, F.Engine.scope()).history, F.Engine.clock()
    local out = {}
    for id, pair in pairs(ESSENCE_PAIRS) do
        local goalID, take, give = turn(pair)
        local key, goal = materialKey(history, id), materialKey(history, goalID)
        local lots = not F.Shopping.blocked(key) and not F.Shopping.blocked(goal) and lotsNow(key, history[key], now)
        local sell, h = F.Deals.sellPriceOf(goal, history)
        -- Of two forms one is mostly the dearer: without a lot under what it makes there is nothing to work out.
        local pays = false
        for _, lot in ipairs(lots and sell and lots or {}) do
            pays = pays or lot.unit * take < sell * give
        end
        local rate = pays and F.Deals.rateOf(goal, h, sell, now, 1)
        if rate and rate.known and not rate.sibling then
            local ready = F.Crafting.have(goalID) + math.floor(F.Crafting.have(id) / take) * give
            local found = F.Market.convert({
                lots = lots,
                sell = sell,
                perDay = (rate.perDay or 0) - ready,
                take = take,
                give = give,
                deposit = F.Market.unitDeposit(goalID, U.parseKey(goal).kind, nil, goal, sell),
                settings = F.db.settings,
            })
            if found then
                found.id, found.key, found.goalID, found.goal = id, key, goalID, goal
                found.perDay = rate.perDay
                out[#out + 1] = found
            end
        end
    end
    table.sort(out, function(a, b)
        if a.profit ~= b.profit then
            return a.profit > b.profit
        end
        return a.id < b.id
    end)
    return out
end

-- The outcomes (DE.outcomes) of an item by its ID; nil when it cannot be disenchanted, with "loading"
-- while the game has not read the item.
local function outcomesOf(id)
    local name, _, quality, level, _, _, _, _, _, _, _, classID, _, _, expansion = U.itemInfo(id)
    if not name then
        return nil, "loading"
    end
    return not DE.refuses(id) and DE.outcomes(quality, level, classID, expansion) or nil
end

-- Expected money from disenchanting one item and selling the materials on the auction house;
-- nil when the item cannot be disenchanted or a material has no usual price yet.
function DE.value(id)
    local outcomes, missing = outcomesOf(id)
    if not outcomes then
        return nil, missing
    end
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local total = 0
    for _, o in ipairs(outcomes) do
        local price = DE.materialPrice(history, o[1])
        if not U.finite(price) then
            if o[2] >= 0.1 then
                return nil
            end
        else
            total = total + F.Market.net(price, 1) * o[2]
        end
    end
    -- Fractional yields and thirds of an essence can leave an exact copper just below
    -- its integer in double precision. Keep the correction far below a real yield step.
    return math.floor(total + math.min(total * 1e-14, 0.00001))
end

-- What one disenchant of the item can bring, after the cut: { { copper, chance } }. nil when DE.value has
-- none or the amounts are not known. A material without a price brings nothing, as in DE.value.
local function payouts(id)
    local name, _, quality, level, _, _, _, _, _, _, _, classID, _, _, expansion = U.itemInfo(id)
    local results = name and DE.value(id) and resultsOf(quality, level, classID, expansion)
    if not results then
        return nil
    end
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local out, worth = {}, {}
    for result, chance in pairs(results) do
        local copper = 0
        for item, units in result:gmatch("(%d+):(%d+)") do
            item = tonumber(item)
            if worth[item] == nil then
                local price = DE.materialPrice(history, item)
                worth[item] = U.finite(price) and F.Market.net(price, 1) or 0
            end
            copper = copper + worth[item] * tonumber(units)
        end
        out[#out + 1] = { copper, chance }
    end
    return out
end

-- The chance of a loss of the first k items for each k with a price in `costs` (all k together), every
-- combination of results counted. Over EXACT items count as that many at the average price: more
-- of them only come closer to the average, so the chance is a little too high and never too low.
local EXACT = 20
local function losses(pays, costs, qty)
    local out, sums = {}, { [0] = 1 }
    for k = 1, qty do
        if k <= EXACT then
            local more = {}
            for sum, chance in pairs(sums) do
                for _, pay in ipairs(pays) do
                    local total = sum + pay[1]
                    -- What already pays for the whole deal cannot lose any more.
                    if total < costs[qty] then
                        more[total] = (more[total] or 0) + chance * pay[2]
                    end
                end
            end
            sums = more
        end
        if costs[k] then
            local cost, loss = costs[k] * math.min(1, EXACT / k), 0
            for sum, chance in pairs(sums) do
                if sum < cost - 1e-6 then
                    loss = loss + chance
                end
            end
            out[k] = math.min(1, loss)
        end
    end
    return out
end

-- The chance that `qty` of an item bought for `cost` in all give materials worth less than that at
-- today's prices, or nil when it is not known. Whether the materials then sell is not in it.
function DE.lossChance(id, qty, cost)
    local pays = payouts(id)
    return pays and losses(pays, { [qty] = cost }, qty)[qty] or nil
end

-- The same for a listed deal, kept until its quantity, cost or value changes: a page asks for it with
-- every redraw.
local kept = setmetatable({}, { __mode = "k" })
function DE.lossOf(d)
    local k = kept[d]
    if k and k.qty == d.qty and k.cost == d.cost and k.exit == d.exit then
        return k.loss
    end
    local loss = DE.lossChance(d.id, d.qty, d.cost)
    kept[d] = loss and { qty = d.qty, cost = d.cost, exit = d.exit, loss = loss } or nil
    return loss
end

-- A disenchant has uncertain yields. Weight the estimated demand for each
-- material by its share of the proceeds. The separate loss calculation above
-- asks only whether the materials cover the purchase price.
function DE.saleChance(id, count, selling, books)
    local outcomes = outcomesOf(id)
    local history = outcomes and F.Data.market(F.db, F.Engine.scope()).history
    local sum, money = 0, 0
    for _, o in ipairs(outcomes or {}) do
        local key = materialKey(history, o[1])
        local units = math.max(1, math.ceil((count or 1) * o[2]))
        local price, chance
        if books then
            local item = books[key]
            if item and item.market then
                price = item.market
                chance = F.Market.saleFromScan(item, price, units, 0)
            end
        else
            price = DE.materialPrice(history, o[1])
            chance = U.finite(price) and F.Deals.saleChanceOf(key, price, units, nil, nil, selling)
        end
        if U.finite(chance) then
            sum, money = sum + chance * price * o[2], money + price * o[2]
        elseif o[2] >= 0.1 then
            return nil, false
        end
    end
    if money <= 0 then
        return nil, false
    end
    return sum / money, true
end

-- What one unit of the item brings sold as it is, by the route rule of Selling (Market.sellRoutes
-- at no cost): the vendor price, or the usual price after the cut and the deposit, the better one.
-- nil when neither is known.
function DE.sellValue(id, kind, key, vendor, usual)
    local q = { vendor = vendor }
    if U.finite(usual) and usual > 0 then
        local unit = F.Market.unitNet(id, kind, key, usual)
        q.post, q.net, q.lost = usual, unit, F.Market.net(usual, 1) - unit
    end
    local routes = F.Market.sellRoutes(q, 1, F.db.settings)
    local best
    for _, r in pairs({ routes.vendor, routes.auction }) do
        if not best or r.profit > best then
            best = r.profit
        end
    end
    return best
end

-- The lots of a deal, cheapest first, up to `most` units.
local function takeLots(rows, value, dearest, budget, most)
    local qty, cost, profit, used = 0, 0, 0, {}
    for _, r in ipairs(rows) do
        if r.unit > dearest or r.unit >= value then
            break
        end
        local take = math.min(r.qty, most - qty)
        if cost + take * r.unit > budget then
            take = math.floor((budget - cost) / r.unit)
        end
        if take < 1 then
            break
        end
        qty, cost, profit = qty + take, cost + take * r.unit, profit + take * (value - r.unit)
        used[#used + 1] = { unit = r.unit, qty = take, auctionID = r.auctionID }
    end
    return qty, cost, profit, used
end

-- A disenchant deal from gear listings sorted cheapest first: every lot at most F.Market.maxBuy of the
-- value (minimum profit and return, as Bids), within the budget and as many as keep the chance of a loss
-- within its limit. Gear is bought one auction per click. `keep` (DE.sellValue): when selling the item as
-- it is brings as much, disenchanting it is no deal. The second result is a single profitable unit for
-- review when it misses a limit. Never give that row a purchase route or use it for the sniper. `most`:
-- the units of a unique item the player can still carry.
function DE.evaluate(rows, id, budget, keep, most)
    local first = rows[1]
    most = most or math.huge
    if most < 1 or not first or not U.finite(first.unit) or first.unit <= 0 or (first.qty or 0) < 1 then
        return nil
    end
    local value, missing = DE.value(id)
    if not value or value <= first.unit or U.finite(keep) and keep >= value then
        return nil, nil, missing
    end
    local dearest = F.Market.maxBuy(value, "disenchant", F.db.settings) or 0
    local limits = F.Market.thresholds(F.db.settings)
    local function review(why)
        local profit = value - first.unit
        return {
            mode = "disenchant",
            review = why,
            qty = 1,
            cost = first.unit,
            exit = value,
            profit = profit,
            roi = profit / first.unit,
            maxUnit = first.unit,
            lots = { { unit = first.unit, qty = 1 } },
        }
    end
    if first.unit > dearest or first.unit > budget then
        return nil,
            review(value - first.unit < limits.minProfit and "total" or first.unit > dearest and "roi" or "budget")
    end
    local qty, cost, profit, used = takeLots(rows, value, dearest, budget, most)
    local pays = limits.maxLoss < 1 and qty > 0 and payouts(id)
    if pays then
        local costs, units = { [0] = 0 }, 0
        for _, lot in ipairs(used) do
            for _ = 1, lot.qty do
                units = units + 1
                costs[units] = costs[units - 1] + lot.unit
            end
        end
        local chances = losses(pays, costs, units)
        while units > 0 and chances[units] > limits.maxLoss do
            units = units - 1
        end
        if units < 1 then
            return nil, review("loss")
        elseif units < qty then
            qty, cost, profit, used = takeLots(rows, value, dearest, budget, units)
        end
    end
    if qty < 1 or profit < limits.minProfit then
        return nil
    end
    return {
        mode = "disenchant",
        qty = qty,
        cost = cost,
        exit = value,
        profit = profit,
        roi = profit / cost,
        maxUnit = used[#used].unit,
        lots = used,
    }
end

-- Items in the bags bought to disenchant (a held position of mode "disenchant") that can be
-- disenchanted, at most as many of each as are held: { bag, slot, id, link }, in bag order. The
-- profession book's button disenchants them one a click (UI.professionBook).
function DE.queue()
    local out = {}
    if not F.db or not F.Compat.caps.container then
        return out
    end
    local char = F.Engine.char()
    local left = {}
    for bag = 0, 4 do
        for slot = 1, F.Compat.bagSlots(bag) do
            local info = F.Compat.bagItem(bag, slot)
            local id = type(info) == "table" and info.itemID
            -- Bound copies can share an item ID and hyperlink with a purchased copy.  They are
            -- never eligible for this protected queue.  A queue entry retains the concrete slot
            -- and GUID when the client exposes one, so a later swap cannot redirect the cast.
            if id and not info.isLocked and not info.isBound then
                local key = F.AH.keyFor(id, info.hyperlink)
                local p = key and char.positions[key]
                if p and p.mode == "disenchant" then
                    if left[key] == nil then
                        left[key] = tonumber(p.qty) or 0
                    end
                    local _, _, quality, level, _, _, _, _, _, _, _, classID, _, _, expansion = U.itemInfo(id)
                    if left[key] > 0 and DE.band(quality, level, classID, expansion) and not DE.refuses(id) then
                        left[key] = left[key] - (tonumber(info.stackCount) or 1)
                        out[#out + 1] = {
                            bag = bag,
                            slot = slot,
                            id = id,
                            link = info.hyperlink,
                            guid = F.Compat.currentGuid(bag, slot, info),
                        }
                    end
                end
            end
        end
    end
    return out
end

-- Learning from your own disenchants
-- When the Disenchant cast starts, the item it is aimed at is locked in the bags: it is noted. The
-- loot window that opens right after holds its result, added to the item's band (F.db.deSeen).
-- Other items can be locked at that moment too (attached to an unsent mail, in the trade window or
-- the auction house's sell slot): only a weapon or armor piece of uncommon quality or better (or an
-- item whose data is not loaded yet) can be the target, and two different ones leave it unknown,
-- so nothing is learned rather than the loot booked into another item's band.
local function lockedItem()
    if not F.Compat.caps.container then
        return nil
    end
    local found, foundLink
    for bag = 0, 4 do
        for slot = 1, F.Compat.bagSlots(bag) do
            local info = F.Compat.bagItem(bag, slot)
            if type(info) == "table" and info.isLocked and info.itemID then
                local _, _, quality, _, _, _, _, _, _, _, _, classID = U.itemInfo(info.itemID)
                if quality == nil or (U.finite(quality) and quality >= 2 and (classID == 2 or classID == 4)) then
                    if found and found ~= info.itemID then
                        return nil
                    end
                    found, foundLink = info.itemID, info.hyperlink
                end
            end
        end
    end
    return found, foundLink
end

-- What disenchanting a piece in the bags brings, when that is more than the merchant pays and this
-- character can do it. DE.tooHard: the items the game said the skill is too low for, this session.
DE.tooHard = {}
function DE.beats(id, price)
    local value = not DE.tooHard[id] and DE.canDisenchant() and DE.value(id)
    return value and value > price and value or nil
end

-- A failed cast alone could be a movement, skill or cooldown problem. Only a
-- specific rejection of the one locked cast target is an item exclusion.
function DE.onError(message)
    local aimed = DE.aimed
    if
        aimed
        and message
        and not U.secret(message)
        and message == SPELL_FAILED_CANT_BE_DISENCHANTED_SKILL
        and F.Engine.clock() - aimed.at <= 5
    then
        DE.tooHard[aimed.id], DE.aimed = true, nil
        F.Engine.changed()
        return
    end
    local c = DE.casting
    if
        not c
        or c.done
        or not message
        or U.secret(message)
        or message ~= SPELL_FAILED_CANT_BE_DISENCHANTED
        or F.Engine.clock() - c.at > 5
        or lockedItem() ~= c.id
    then
        return
    end
    local blocked = type(F.db.disenchantRefused) == "table" and F.db.disenchantRefused or {}
    F.db.disenchantRefused = blocked
    blocked[c.id] = F.AH.exclusionEvidence(c.id, "cannot_disenchant")
    DE.casting = nil
    F.Deals.refused(c.id, "disenchant")
end

-- UNIT_SPELLCAST_START notes the item and the cast; _INTERRUPTED and _FAILED of that same cast
-- forget it, so a loot window that follows (a mob, a chest) is never counted as a disenchant. A
-- second press while casting fails with its own cast GUID and leaves the running cast alone. The
-- loot window may come before or after _SUCCEEDED. (event, unit, cast GUID, spell ID)
function DE.onCast(event, unit, castGUID, spellID)
    if event == "UNIT_SPELLCAST_SUCCEEDED" and unit == "player" then
        DE.onUse(spellID)
    end
    if unit ~= "player" or spellID ~= DE.SPELL then
        return
    end
    local c = DE.casting
    if event == "UNIT_SPELLCAST_START" then
        local id, link = lockedItem()
        DE.casting = id and { id = id, link = link, at = F.Engine.clock(), guid = castGUID } or nil
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if c and (not c.guid or c.guid == castGUID) then
            c.done = true
        end
    elseif c and (not c.guid or not castGUID or c.guid == castGUID) and not c.done then
        DE.casting = nil
    end
end

-- Essences turned into their other form. The game sends no result, only the cast of the item's own spell and
-- then the bags: the cost moves (F.Data.convert) once exactly what those casts take has gone and what they
-- make has come. With the mail, a merchant or a trade open the same essences can move for another reason, so
-- nothing is booked then.
DE.TURN_WAIT = 5 -- seconds from the use to the bags
local turning -- { id, runs, at, from = units of each essence before the first use }
local counted -- units of each essence at the last bag update
local function essences()
    local out = {}
    for id in pairs(ESSENCE_PAIRS) do
        out[id] = F.Compat.itemCount(id)
    end
    return out
end

local function tradingWindow()
    for _, name in ipairs({ "MailFrame", "MerchantFrame", "TradeFrame" }) do
        local frame = _G[name]
        if frame and frame:IsShown() then
            return true
        end
    end
    return false
end

function DE.onUse(spellID)
    if U.secret(spellID) or not U.finite(spellID) then
        return
    end
    counted = counted or essences()
    for id, units in pairs(counted) do
        if units > 0 and F.Compat.itemSpell(id) == spellID then
            local now = F.Engine.clock()
            if turning and turning.id == id and now - turning.at <= DE.TURN_WAIT then
                turning.runs, turning.at = turning.runs + 1, now
            else
                turning = { id = id, runs = 1, at = now, from = counted }
            end
            return
        end
    end
end

function DE.onBags()
    local t, have = turning, essences()
    counted = have
    if not t then
        return
    elseif F.Engine.clock() - t.at > DE.TURN_WAIT or tradingWindow() then
        turning = nil
        return
    end
    local goal, take, give = DE.otherForm(t.id)
    local gone, made = t.from[t.id] - have[t.id], have[goal] - t.from[goal]
    local runs = gone / take
    if gone < 0 or made < 0 or runs > t.runs or made > t.runs * give or runs % 1 ~= 0 then
        turning = nil
    elseif runs > 0 and made == runs * give then
        turning = runs < t.runs and { id = t.id, runs = t.runs - runs, at = t.at, from = have } or nil
        DE.bookTurn(t.id, gone, goal, made)
    end
end

function DE.bookTurn(id, used, goal, made)
    local char = F.Engine.char()
    local key = F.AH.keyFor(id) or U.key("commodity", id)
    local held = char.positions[key]
    local chain = F.Data.convert(
        char,
        "essence",
        { { key = key, qty = used } },
        { { key = F.AH.keyFor(goal) or U.key("commodity", goal), name = U.itemInfo(goal), qty = made } },
        F.Engine.clock(),
        not held or held.qty < used
    )
    if chain then
        F.Engine.changed()
    end
end

-- The materials of a loot that its item is not known to give, or nil. An Arcane Salvager nearby adds
-- one, and nothing in the loot tells which piece is the bonus. Retail has no full table to compare.
local function unexpected(got, outcomes)
    if DE.retail() or not outcomes then
        return nil
    end
    local odd = {}
    for id, quantity in pairs(got) do
        odd[id] = quantity
    end
    for _, o in ipairs(outcomes) do
        odd[o[1]] = nil
    end
    return next(odd) and odd or nil
end

local function tellUnexpected(c, odd)
    local names = {}
    for id, quantity in pairs(odd) do
        names[#names + 1] = (U.itemInfo(id) or "item:" .. id) .. " x" .. quantity
    end
    table.sort(names)
    F.Log.say(
        "Forever Flip: "
            .. string.format(
                F.Locale.text(
                    "%s gave %s, which it is not known to give. This result is kept apart and changes no value."
                ),
                U.itemInfo(c.id) or "item:" .. c.id,
                table.concat(names, ", ")
            )
    )
end

function DE.onLoot()
    local c = DE.casting
    DE.casting = nil
    if not c or F.Engine.clock() - c.at > 15 or not GetNumLootItems or not GetLootSlotLink then
        return false
    end
    local _, _, quality, level, _, _, _, _, _, _, _, classID, _, _, expansion = U.itemInfo(c.id)
    local band, row = DE.band(quality, level, classID, expansion)
    local got = {}
    for i = 1, (GetNumLootItems() or 0) do
        local link = GetLootSlotLink(i)
        local id = link and tonumber(link:match("item:(%d+)"))
        local _, _, quantity = GetLootSlotInfo(i)
        if id and U.finite(quantity) and quantity > 0 then
            got[id] = (got[id] or 0) + quantity
        end
    end
    if not next(got) then
        return false
    elseif not band then
        -- The game had not loaded the item: no results are learned, but its price still goes into the materials.
        DE.chain(c, got)
        return false
    end
    local seen = F.db.deSeen[band] or { n = 0 }
    F.db.deSeen[band] = seen
    -- The amounts of each result too: the averages alone cannot tell how often one loses money.
    local ids, parts = {}, {}
    for id in pairs(got) do
        ids[#ids + 1] = id
    end
    table.sort(ids)
    for i, id in ipairs(ids) do
        parts[i] = id .. ":" .. got[id]
    end
    local result = table.concat(parts, "+")
    local odd = unexpected(got, tableOutcomes(quality, level, classID, expansion, row))
    if odd then
        seen.odd = seen.odd or {}
        seen.odd[result] = (seen.odd[result] or 0) + 1
        tellUnexpected(c, odd)
        DE.chain(c, got)
        return true
    end
    seen.n = seen.n + 1
    seen.got = seen.got or {}
    seen.got[result] = (seen.got[result] or 0) + 1
    local value, priced = 0, true
    local history = F.Data.market(F.db, F.Engine.scope()).history
    for id, quantity in pairs(got) do
        seen[id] = (seen[id] or 0) + quantity
        local price = DE.materialPrice(history, id)
        if U.finite(price) then
            value = value + F.Market.net(price, quantity)
        else
            priced = false
        end
    end
    if priced then
        local scope = F.Engine.scope()
        seen.ranges = seen.ranges or {}
        local range = seen.ranges[scope] or { n = 0, low = value, high = value }
        range.low, range.high = math.min(range.low, value), math.max(range.high, value)
        range.n = range.n + 1
        seen.ranges[scope] = range
    end
    DE.chain(c, got)
    return true
end

-- Actual outcomes valued at the prices at the time of each disenchant, for
-- the same item band and house. A single outcome cannot establish a range.
function DE.observedRange(id)
    local _, _, quality, level, _, _, _, _, _, _, _, classID, _, _, expansion = U.itemInfo(id)
    local band = DE.band(quality, level, classID, expansion)
    local seen = band and F.db.deSeen[band]
    local range = seen and seen.ranges and seen.ranges[F.Engine.scope()]
    if range and range.n >= 2 then
        return range.low, range.high, range.n
    end
end

-- An item bought for disenchanting (a held position) and disenchanted: the materials carry
-- its cost as a chain (F.Data.convert), shared by their prices. Nothing for an item not held.
function DE.chain(c, got)
    local items = { { id = c.id, link = c.link } }
    for id in pairs(got) do
        items[#items + 1] = { id = id }
    end
    return F.Crafting.whenKnown(items, function(at)
        return DE.bookChain(c, got, at)
    end)
end

function DE.bookChain(c, got, at)
    local key = F.AH.keyFor(c.id, c.link)
    local char = F.Engine.char()
    if not key or not char.positions[key] then
        return nil
    end
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local outputs = {}
    for id, quantity in pairs(got) do
        outputs[#outputs + 1] = {
            -- What a disenchant leaves is sold by the unit. Its kind is only missing when the game never told it.
            key = F.AH.keyFor(id) or U.key("commodity", id),
            name = U.itemInfo(id),
            qty = quantity,
            value = DE.materialPrice(history, id),
        }
    end
    table.sort(outputs, function(a, b)
        return tostring(a.key) < tostring(b.key)
    end)
    return F.Data.convert(char, "disenchant", { { key = key, qty = 1 } }, outputs, at)
end
