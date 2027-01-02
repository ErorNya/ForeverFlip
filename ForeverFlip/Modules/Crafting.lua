-- Crafting for profit. When a profession window opens, the recipes are read from the game
-- (C_TradeSkillUI.GetRecipeSchematic works on WoW Forever) and saved per character. At the auction
-- house each recipe is priced: materials at the cheapest of the usual auction price, a merchant's
-- price (remembered from merchant windows, estimated for common reagents) and making them with a
-- learned recipe; the product at its usual auction price after
-- the cut and the deposit, or the vendor price. Recipes are listed by profit with the product's
-- measured sales. Buy materials uses the plan’s quantities and price limits.
local F = ForeverFlip
local U = F.Util
local C = {}
F.Crafting = C

-- Returns the professions the character has learned.  The classic API exposes these through
-- GetProfessions/GetProfessionInfo; keep this separate from recipe learning because the latter
-- only knows about the profession window that is currently open.
function C.professions()
    if not GetProfessions or not GetProfessionInfo then
        return {}
    end
    local ok, p1, p2, p3, p4, p5, p6 = pcall(GetProfessions)
    if not ok then
        return {}
    end
    local out, seen = {}, {}
    -- A slot not learned (prof1, prof2, archaeology, fishing, cooking, first aid) is nil, so the
    -- list has holes: each slot is read by its index.
    local ids = { p1, p2, p3, p4, p5, p6 }
    for i = 1, 6 do
        local id = ids[i]
        if id and not seen[id] then
            local got, name, _, rank, maxRank, _, _, line = pcall(GetProfessionInfo, id)
            if got and type(name) == "string" and name ~= "" then
                out[#out + 1] = {
                    name = name,
                    rank = U.finite(rank) and rank or nil,
                    maxRank = U.finite(maxRank) and maxRank or nil,
                    line = U.finite(line) and line or nil, -- the profession's skill line (F.Levelling)
                }
                seen[id] = true
            end
        end
    end
    return out
end

local function recipes()
    local c = F.Engine.char()
    c.recipes = type(c.recipes) == "table" and c.recipes or {}
    return c.recipes
end

-- Reads every recipe of the open profession window: { name, out = itemID, n = units made,
-- learned = the character may craft it, r = { { itemID, count }, ... } }.
-- GetAllRecipeIDs lists the whole profession, known and unknown: C_TradeSkillUI.GetRecipeInfo
-- says which (its `learned` flag; the schematic has none). On WoW Forever it gave no flag, so the
-- spell book is asked as well whenever the page is drawn (a recipe's ID is its spell's; C.learnedMap).
-- No answer from either reads as "not known": a failure never hides a recipe the character can craft.
local function knowsSpell(id)
    return F.Compat.spellKnown(id)
end

local function learned(id)
    local T = C_TradeSkillUI
    if T and T.GetRecipeInfo then
        local ok, info = pcall(T.GetRecipeInfo, id)
        if ok and type(info) == "table" and type(info.learned) == "boolean" then
            return info.learned, info
        end
    end
    return nil -- the spell book is asked when the page is drawn (C.learnedMap), not saved
end

C.COOLDOWN = F.Static.recipeCooldowns -- recipe -> seconds

-- When the recipe can be crafted again, as the game says it now: 0 with none running. Kept for the
-- recipes known to have a cooldown (F.Static, Forever's own) and for any the game has shown one of.
local function readCooldown(kept, id, isLearned, now)
    local seconds, _, charges = C_TradeSkillUI.GetRecipeCooldown(id)
    if not isLearned then
        kept[id] = nil
    elseif U.finite(seconds) and seconds > 0 and (charges or 0) == 0 then
        kept[id] = math.floor(now + seconds + 0.5)
    elseif kept[id] or C.COOLDOWN[id] then
        kept[id] = 0
    end
end

local function validID(id)
    return U.finite(id) and id > 0 and math.floor(id) == id
end

-- The skill line of the profession a recipe belongs to (171 is Alchemy): the game's answer, or for a
-- recipe saved before that was kept, the built-in list of WoW Forever. Kept with the recipe.
local function lineFromGame(id)
    local ask = C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoByRecipeID
    local ok, info = pcall(ask or type, id)
    if not ok or type(info) ~= "table" then
        return nil
    end
    -- The profession itself, not its part of one expansion.
    return validID(info.parentProfessionID) and info.parentProfessionID
        or validID(info.professionID) and info.professionID
        or nil
end
local lineless = {} -- recipes nothing knows the profession of, asked once a session
function C.lineOf(id, r)
    if not r or r.line or lineless[id] then
        return r and r.line
    end
    local made = not F.AH.isRetail() and r.out and F.Static.recipeProducts(r.out)
    local line = made and made[id]
    r.line = type(line) == "table" and line[1] or line or lineFromGame(id)
    lineless[id] = not r.line or nil
    return r.line
end

local function personal(T)
    for _, key in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsTradeSkillGuildMember", "IsNPCCrafting" }) do
        if T[key] then
            local ok, external = pcall(T[key])
            if not ok or external then
                return false
            end
        end
    end
    return true
end

-- Units of one material a slot takes: on Retail the materials of a slot can differ in it.
local function unitsIn(slot, id, required)
    for _, one in ipairs(slot.variableQuantities or {}) do
        if one.reagent.itemID == id then
            return one.quantity
        end
    end
    return required
end

local function ingredients(s)
    if type(s.reagentSlotSchematics) ~= "table" then
        return
    end
    local r, slots = {}, {}
    for _, slot in ipairs(s.reagentSlotSchematics) do
        if type(slot) ~= "table" then
            return
        end
        if slot.required ~= false then
            local options = {}
            local required = validID(slot.quantityRequired) and slot.quantityRequired
                or validID(slot.quantityMin) and slot.quantityMin
                or 1
            for _, reagent in ipairs(type(slot.reagents) == "table" and slot.reagents or {}) do
                local id = type(reagent) == "table" and reagent.itemID
                local qty = type(reagent) == "table" and reagent.quantity or unitsIn(slot, id, required)
                if validID(id) and validID(qty) and qty > 0 then
                    options[#options + 1] = { id, qty }
                end
            end
            if #options == 0 then
                return
            end
            slots[#slots + 1] = { options = options, optional = slot.required == false }
            r[#r + 1] = options[1]
        end
    end
    return #r > 0 and r or nil, #slots > 0 and slots or nil
end

local function recipeSlots(r)
    if type(r.slots) == "table" and #r.slots > 0 then
        return r.slots
    end
    local out = {}
    for _, m in ipairs(r.r or {}) do
        out[#out + 1] = { options = { { m[1], m[2] or 1 } } }
    end
    return out
end

-- The character's profile for the site: class, level, faction and professions with their skill.
-- Saved on entering the world and whenever a profession window is read; Sync sends it as FFP1.
function C.saveProfile(now)
    if not F.db or not F.Engine or not F.Engine.owner then
        return
    end
    local c = F.Data.char(F.db, F.Engine.owner())
    local function ask(fn)
        if type(fn) ~= "function" then
            return nil
        end
        local answer = { pcall(fn, "player") }
        if answer[1] then
            return unpack(answer, 2)
        end
    end
    local _, class = ask(UnitClass)
    local level = ask(UnitLevel)
    local faction = ask(UnitFactionGroup)
    local profs = {}
    for _, p in ipairs(C.professions()) do
        if p.line and p.rank then
            profs[#profs + 1] = { line = p.line, rank = p.rank, max = p.maxRank }
        end
    end
    local old = type(c.profile) == "table" and c.profile or {}
    c.profile = {
        at = now or (F.Engine.clock and F.Engine.clock()) or time(),
        class = type(class) == "string" and class or old.class,
        level = U.finite(level) and level > 0 and level or old.level,
        faction = type(faction) == "string" and faction ~= "" and faction or old.faction,
        -- A client that answers no professions keeps the last list it gave.
        profs = #profs > 0 and profs or old.profs or {},
    }
    return c.profile
end

function C.learn()
    local T = C_TradeSkillUI
    if not F.db or not T or not T.GetRecipeSchematic or not personal(T) then
        return 0
    end
    if T.IsTradeSkillReady then
        local ready, loaded = pcall(T.IsTradeSkillReady)
        if not ready or not loaded then
            return 0, true
        end
    end
    local ok, ids = pcall(T.GetAllRecipeIDs or T.GetFilteredRecipeIDs)
    if not ok or type(ids) ~= "table" or #ids == 0 then
        return 0, true
    end
    local saved, n, loading = recipes(), 0, false
    local c, now = F.Engine.char(), F.Engine.clock()
    c.cooldowns = c.cooldowns or {}
    local enchants = Enum.TradeskillRecipeType and Enum.TradeskillRecipeType.Enchant
    F.CraftRanks.stop() -- the whole list is asked about anew
    for _, id in ipairs(ids) do
        if validID(id) then
            local got, s = pcall(T.GetRecipeSchematic, id, false)
            local enchant = got and type(s) == "table" and s.recipeType ~= nil and s.recipeType == enchants or nil
            if not got or type(s) ~= "table" then
                loading = true
            elseif enchant and not validID(s.outputItemID) then
                -- It makes no item, so no page lists it. A cast still uses its materials up (C.onCast).
                local r, slots = ingredients(s)
                c.enchants = c.enchants or {}
                c.enchants[id] = r and { name = type(s.name) == "string" and s.name or nil, r = r, slots = slots }
            elseif validID(s.outputItemID) then
                local r, slots = ingredients(s)
                if r then
                    lineless[id] = nil
                    local isLearned, info = learned(id)
                    local ranks = saved[id] and saved[id].ranks
                    saved[id] = {
                        name = type(s.name) == "string" and s.name or nil,
                        line = lineFromGame(id) or saved[id] and saved[id].line,
                        out = s.outputItemID,
                        n = validID(s.quantityMin) and s.quantityMin or 1,
                        nMax = validID(s.quantityMax) and s.quantityMax
                            or (validID(s.quantityMin) and s.quantityMin or 1),
                        learned = isLearned,
                        r = r,
                        slots = slots,
                        enchant = enchant,
                        ranks = ranks,
                    }
                    if info then
                        F.CraftRanks.want(id, saved[id], s, info)
                    end
                    n = n + 1
                    if T.GetRecipeCooldown then
                        readCooldown(c.cooldowns, id, saved[id].learned or knowsSpell(id), now)
                    end
                else
                    loading = true
                end
            end
        end
    end
    if n > 0 then
        C.kept = nil
        F.Engine.changed()
    end
    return n, loading
end

-- The rows and the index of the recipes are made anew: what a recipe makes or takes has changed.
function C.forgetRows()
    C.kept, C.few = nil, nil
end

-- Prices merchants ask, remembered from merchant windows (per unit). The game's price is after the
-- discounts of the character at the window, so each character keeps its own beside the shared one.
function C.rememberMerchantPrice(id, unit)
    if F.db and U.finite(unit) and unit > 0 then
        local price = math.floor(unit + 0.5)
        for _, owner in ipairs({ F.db, F.Engine.char() }) do
            owner.merchantPrices = owner.merchantPrices or {}
            if owner.merchantPrices[id] ~= price then
                owner.merchantPrices[id] = price
                C.priceChanged(id)
            end
        end
    end
end

-- How much less than the full price a merchant asked, in percent: what reputation and the legacy
-- perks take off together. The least of the last DISCOUNTS_KEPT merchants is what one not visited yet is
-- expected to give, because reputation counts only with its own faction. Nil before the first visit.
C.DISCOUNTS_KEPT = 5
function C.merchantDiscount()
    local least
    for _, e in pairs(F.Engine.char().discounts or {}) do
        least = math.min(least or e.off, e.off)
    end
    return least
end

-- A merchant's full price less that discount, and the discount itself.
function C.lessDiscount(full)
    local off = C.merchantDiscount()
    if not off or off == 0 then
        return full, off
    end
    local price = full * (100 - off) / 100
    return full % 1 == 0 and math.floor(price + 0.5) or price, off
end

function C.rememberDiscount(npc, off, now)
    local char, before = F.Engine.char(), C.merchantDiscount()
    char.discounts = char.discounts or {}
    char.discounts[npc] = { off = off, at = now }
    local n, oldest = 0, nil
    for name, e in pairs(char.discounts) do
        n = n + 1
        if not oldest or e.at < char.discounts[oldest].at then
            oldest = name
        end
    end
    if n > C.DISCOUNTS_KEPT then
        char.discounts[oldest] = nil
    end
    if C.merchantDiscount() ~= before then
        C.kept, C.few = nil, nil -- every supply costs another price now
        F.Engine.changed()
    end
end

-- Whether each saved recipe is learned, asked of the spell book now: a recipe saved before the
-- flag existed, or learned since the profession window was last open, is answered without it. If
-- the spell book knows none of them, the IDs are not spells in this client and the saved flags
-- stand. { [id] = true | false | nil }; nil is "not known" and hides nothing.
function C.learnedMap()
    local live, any = {}, false
    for id in pairs(recipes()) do
        live[id] = knowsSpell(id)
        any = any or live[id] == true
    end
    local out = {}
    for id, r in pairs(recipes()) do
        if any and live[id] ~= nil then
            out[id] = live[id]
        else
            out[id] = r.learned
        end
    end
    return out
end

-- Whether a saved recipe is left out of the page: one the character has not learned, while the
-- setting asks for learned recipes only. Only a known "no" hides it.
function C.hidden(learnedFlag)
    return learnedFlag == false and (F.db.settings.hideUnlearned or false) and true or false
end

-- Seconds until the character can make the recipe again, nil when it can now.
function C.waits(id, now)
    local ready = (F.Engine.char().cooldowns or {})[id]
    local left = ready and ready - (now or F.Engine.clock()) or 0
    return left > 0 and left or nil
end

-- The recipes that wait for their cooldown, the first to be ready first: { id, name, left }.
function C.waiting()
    local out, now = {}, F.Engine.clock()
    for id, r in pairs(recipes()) do
        local left = C.waits(id, now)
        if left then
            out[#out + 1] = { id = id, name = r.name, left = left }
        end
    end
    table.sort(out, function(a, b)
        return a.left < b.left or a.left == b.left and a.id < b.id
    end)
    return out
end

-- The professions of the recipes the page can list, by name: { line, name, n = recipes }.
function C.lines()
    local names, found, out = {}, {}, {}
    for _, p in ipairs(C.professions()) do
        if p.line then
            names[p.line] = p.name
        end
    end
    local learnedMap = F.db.settings.hideUnlearned and C.learnedMap()
    for id, r in pairs(recipes()) do
        local line = (not learnedMap or learnedMap[id] ~= false) and C.lineOf(id, r)
        if line then
            found[line] = (found[line] or 0) + 1
        end
    end
    local ask = C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoBySkillLineID
    for line, n in pairs(found) do
        local name = names[line]
        if not name then
            -- One the character has given up: its recipes are still saved.
            local ok, info = pcall(ask or type, line)
            name = ok and type(info) == "table" and info.professionName or nil
        end
        out[#out + 1] = { line = line, name = name and name ~= "" and name or "#" .. line, n = n }
    end
    table.sort(out, function(a, b)
        return a.name < b.name or a.name == b.name and a.line < b.line
    end)
    return out
end

-- The profession the player chose on the page. Each character has a choice of its own, and one
-- without recipes left filters nothing.
function C.craftLine()
    local line = F.Engine.char().craftLine
    for id, r in pairs(line and recipes() or {}) do
        if C.lineOf(id, r) == line then
            return line
        end
    end
end

-- `cooling`: count the recipes on cooldown as well.
local function passes(id, line, now, cooling)
    return (not line or C.lineOf(id, recipes()[id]) == line)
        and (cooling or F.db.settings.craftHideCooldown == false or not C.waits(id, now))
end

function C.visibleCount()
    if F.db.settings.craftProfitOnly then
        -- The rows of the last reckoning: the chip of the page is drawn with every page.
        local kept = C.kept
        return #C.listed(kept and kept.owner == F.Engine.owner() and kept.rows or C.profits())
    end
    local n, line, now = 0, C.craftLine(), F.Engine.clock()
    local learnedMap = F.db.settings.hideUnlearned and C.learnedMap()
    for id in pairs(recipes()) do
        if (not learnedMap or learnedMap[id] ~= false) and passes(id, line, now) then
            n = n + 1
        end
    end
    return n
end

-- The rows the page lists: of the profession chosen, without those on cooldown, and with "Only with a
-- profit" those that bring more than 0. The recipe `keep` stays, so that a price that moves does not
-- take the selected one away.
function C.listed(rows, keep, cooling)
    local out, line, now = {}, C.craftLine(), F.Engine.clock()
    local paying = F.db.settings.craftProfitOnly
    for _, row in ipairs(rows) do
        local pays = not paying
            or U.finite(row.profit) and row.profit > 0
            or row.focus and row.focus.profit and row.focus.profit > 0
        if keep ~= nil and row.id == keep or pays and passes(row.id, line, now, cooling) then
            out[#out + 1] = row
        end
    end
    return out
end

-- How many saved recipes the setting hides (the toggle says what it is doing).
function C.unlearnedCount(rows)
    if rows and C.kept and rows == C.kept.rows then
        return C.kept.unlearned
    end
    local n = 0
    for _, flag in pairs(C.learnedMap()) do
        if flag == false then
            n = n + 1
        end
    end
    return n
end

-- Whether every saved recipe is one the character has not learned, and there is at least one. The
-- page says so when a count of every recipe comes back as large as the unlearned one: a learned
-- recipe with no material price yet is still a row, so the count alone does not answer it.
function C.allUnlearned()
    local total, unlearned = 0, 0
    for _, flag in pairs(C.learnedMap()) do
        total = total + 1
        if flag == false then
            unlearned = unlearned + 1
        end
    end
    return total > 0 and total == unlearned
end

-- The auction price of an item: a fresh check (Check all on this page) before the scan's usual price.
-- Gear is kept under its name (F.AH.keyFor; nil until the game has loaded the item).
local function usual(history, id)
    return F.Deals.priceOf(F.AH.keyFor(id), history)
end

-- Each displayed recipe contributes its product and all options for its material slots, even
-- when the first unpriced slot stopped the cost calculation. Shared materials are checked once.
function C.keys(rows, firstOnly)
    local out, seen, saved = {}, {}, recipes()
    local function add(id)
        if id and id > 0 and not seen[id] then
            seen[id] = true
            -- A numeric ID holds its place in the filtered table until the key loads.
            out[#out + 1] = F.AH.keyFor(id) or id
        end
        return firstOnly and #out > 0
    end
    for _, row in ipairs(rows or C.profits()) do
        local r = saved[row.id]
        for _, id in ipairs(r and F.CraftRanks.products(r, true) or { row.out }) do
            if add(id) then
                return out
            end
        end
        if r and type(r.slots) == "table" and #r.slots > 0 then
            for _, slot in ipairs(r.slots) do
                for _, option in ipairs(slot.options or {}) do
                    if add(option[1]) then
                        return out
                    end
                end
            end
        else
            for _, mat in ipairs(r and r.r or row.reagents or {}) do
                if add(mat[1]) then
                    return out
                end
            end
        end
    end
    if not rows then
        table.sort(out, function(a, b)
            return tostring(a) < tostring(b)
        end)
    end
    return out
end

-- Reagents merchants sell (threads, vials, flux, rods, wood, dyes, spices, poisons). Before the
-- player has seen a merchant ask a price, it is estimated at C.VENDOR_MARKUP times what a merchant
-- pays for the item, and shown as an estimate.
C.VENDOR_REAGENTS = {}
for _, id in ipairs({
    2320,
    2321,
    4291,
    8343,
    14341, -- threads
    3371,
    3372,
    8925,
    18256, -- vials
    2880,
    3466,
    18567,
    6217,
    4470,
    11291,
    4399,
    4400,
    3857,
    10647,
    10648, -- flux, rods, wood, coal
    2324,
    2604,
    2605,
    4340,
    4341,
    4342,
    6260,
    6261,
    10290, -- dyes and bleach
    4289,
    2678,
    2692,
    3713,
    2665,
    159,
    1179,
    2596,
    17194,
    17196, -- cooking
    2928,
    2930,
    5173,
    8923,
    8924, -- poisons
}) do
    C.VENDOR_REAGENTS[id] = true
end
C.VENDOR_MARKUP = 4

-- What a merchant asks for one unit: the price seen, then the game's price of what merchants always have
-- (F.Static.supplies and the list of the Farm tab), else for the other reagents they sell an estimate and true.
-- The character's own visits come first. What it has not seen costs the game's price less the discount
-- it gets (C.merchantDiscount), which is the third answer.
function C.merchantPrice(id)
    local own = F.Engine.char().merchantPrices
    if own and own[id] then
        return own[id], false
    end
    local listed = not F.AH.isRetail() and F.Static.supplies[id] or F.FarmStock.always(id)
    if listed and C.merchantDiscount() then
        local price, off = C.lessDiscount(listed)
        return price, false, off
    end
    local seen = F.db.merchantPrices and F.db.merchantPrices[id]
    if seen then
        return seen, false
    end
    if listed then
        return listed, false
    end
    if C.VENDOR_REAGENTS[id] then
        local sell = F.AH.vendorPrice(id)
        if sell and sell > 0 then
            return sell * C.VENDOR_MARKUP, true
        end
    end
    return nil
end

-- Which of the two sells a unit for less when the auction house asks `auction`: "merchant", "auction" or
-- "same", by how much, and what the merchant asks. Nil without a merchant, with a price that is only an
-- estimate, or with the comparison switched off.
function C.cheaperSource(id, auction)
    if F.db.settings.merchantCompare == false or not U.finite(auction) or auction <= 0 then
        return nil
    end
    local shop, estimated, off = C.merchantPrice(id)
    if not shop or estimated then
        return nil
    end
    auction = math.floor(auction + 0.5)
    local where = shop < auction and "merchant" or shop > auction and "auction" or "same"
    return where, math.abs(auction - shop), shop, off
end

-- Cost of one unit bought: the cheaper of the auction house and a merchant, and where from
-- ("auction", "merchant" or "estimate").
function C.buyCost(history, id)
    local ah = usual(history, id) or F.Engine.auxPrice(id)
    local merchant, estimated = C.merchantPrice(id)
    if merchant and (not ah or merchant <= ah) then
        return merchant, estimated and "estimate" or "merchant"
    end
    return ah, ah and "auction" or nil
end

-- A material the character can make is priced by its own materials when that is cheaper, three steps
-- deep, so a material made of another made material (bar, then part, then the product) is costed
-- from what is bought. Recipes with a cooldown (transmutes, Mooncloth) are left out: they cannot
-- supply a run of crafts.
C.CRAFT_DEPTH = 3

local function link(index, item, id)
    if not item then
        return
    end
    local list = index[item]
    if not list then
        index[item] = { id }
    elseif list[#list] ~= id then
        list[#list + 1] = id
    end
end

-- A spell can be learned unseen, so the spell book is asked again every five seconds. While it says the
-- same the rows stay, for a minute at most, because the age of a price counts too.
C.SPELLS_EVERY, C.ROWS_KEPT = 5, 60
local function sameSpells(kept, now)
    if now - (kept.spellsAt or kept.at) < C.SPELLS_EVERY then
        return true
    end
    local known = C.learnedMap()
    for id in pairs(kept.ctx.recipe) do
        if known[id] ~= kept.ctx.learned[id] then
            return false
        end
    end
    kept.spellsAt = now
    return true
end

local function current(kept, now, scope, market)
    return kept
        and kept.version == F.Engine.prices
        and F.Data.sameMarket(kept, scope, market)
        and kept.owner == F.Engine.owner()
        and kept.ctx.saved == recipes()
        and now >= kept.at
        and now - kept.at < C.ROWS_KEPT
        and sameSpells(kept, now)
end

-- A price can change the winning reagent. Index every alternative, even one
-- that has no price yet. Only learned recipes may supply an intermediate.
function C.context(learnedMap)
    local saved, kept = recipes(), C.kept
    local scope = F.Engine.scope()
    if not learnedMap and current(kept, F.Engine.clock(), scope, F.db.markets[scope]) then
        return kept.ctx
    end
    local few = C.few
    if not learnedMap and current(few, F.Engine.clock(), scope, F.db.markets[scope]) then
        return few.ctx
    end
    learnedMap = learnedMap or C.learnedMap()
    local previous = kept and kept.ctx or few and few.ctx
    local same, n = previous and previous.saved == saved, 0
    for id, r in pairs(saved) do
        same = same and previous.recipe[id] == r and previous.learned[id] == learnedMap[id]
        n = n + 1
    end
    if same and n == #previous.ids then
        return previous
    end
    local ctx = { by = {}, ids = {}, saved = saved, learned = learnedMap, recipe = {}, users = {}, products = {} }
    for id, r in pairs(saved) do
        ctx.ids[#ctx.ids + 1] = id
        ctx.recipe[id] = r
    end
    table.sort(ctx.ids)
    for _, id in ipairs(ctx.ids) do
        local r = saved[id]
        for _, item in ipairs(F.CraftRanks.products(r, true)) do
            link(ctx.products, item, id)
        end
        if learnedMap[id] ~= false and not C.COOLDOWN[id] and r.out and r.r then
            for _, item in ipairs(F.CraftRanks.products(r)) do
                link(ctx.by, item, r)
            end
        end
        for _, slot in ipairs(recipeSlots(r)) do
            for _, option in ipairs(slot.options or {}) do
                link(ctx.users, option[1], id)
            end
        end
    end
    return ctx
end

-- Keep the amount and cost consumed per unit of output. A batch of three
-- ore for two bars contributes 1.5 ore to each bar, even on separate branches.
local function addInput(inputs, id, count, value)
    local old = inputs[id]
    if old then
        old.count, old.value = old.count + count, old.value + value
    else
        inputs[id] = { count = count, value = value }
    end
end

local function addInputs(inputs, children, qty)
    for id, m in pairs(children) do
        addInput(inputs, id, m.count * qty, m.value * qty)
    end
end

local priced

-- Every option of the recipe's slots that has a price, for a recipe whose product has ranks; nil and the item of the
-- first slot without one.
local function offersOf(history, r, ctx, depth, seen, trace, prices)
    local offers = {}
    for i, slot in ipairs(recipeSlots(r)) do
        local list = {}
        for at, option in ipairs(slot.options or {}) do
            if not seen[option[1]] then
                local unit, _, recipe, limited, nested = priced(history, option[1], ctx, depth, seen, trace, prices)
                if unit then
                    list[#list + 1] = {
                        option[1],
                        option[2] or 1,
                        at = at,
                        unit = unit,
                        recipe = recipe,
                        limited = limited,
                        nested = nested,
                    }
                end
            end
        end
        if not list[1] then
            return nil, slot.options and slot.options[1] and slot.options[1][1]
        end
        offers[i] = list
    end
    return offers
end

-- The cheapest materials that make the item `id`, one of the ranks of the recipe's product.
local function rankMaterials(history, r, id, ctx, depth, seen, trace, prices)
    local rank = F.CraftRanks.rankOf(r.ranks, id)
    local offers = rank and offersOf(history, r, ctx, depth, seen, trace, prices)
    return offers and F.CraftRanks.choices(r.ranks, offers)[rank], offers
end

function priced(history, id, ctx, depth, seen, trace, prices)
    -- One pass can price the same reagent hundreds of times. Share only the
    -- direct quote. The winning craft still depends on the path through the recipe.
    local quote = prices and prices[id]
    local cost, source
    if quote then
        cost, source = quote[1], quote[2]
    else
        cost, source = C.buyCost(history, id)
        if prices and cost then
            prices[id] = { cost, source }
        end
    end
    local recipe, inputs
    local limited = depth == C.CRAFT_DEPTH and ctx.by[id] and id or nil
    if depth < C.CRAFT_DEPTH and ctx.by[id] and not seen[id] then
        seen[id] = true
        for _, r in ipairs(ctx.by[id]) do
            local total, boundary = 0, nil
            local used = trace and {}
            local made = math.max(1, r.n or 1)
            local ranked = r.ranks and r.ranks.items
            if ranked then
                local choice, offers = rankMaterials(history, r, id, ctx, depth + 1, seen, trace, prices)
                total = choice and choice.cost
                if choice then
                    F.CraftRanks.materials(choice, offers, function(offer, units)
                        boundary = boundary or offer.limited
                        if used then
                            addInput(used, offer[1], units / made, offer.unit * units / made)
                            if offer.nested then
                                addInputs(used, offer.nested, units / made)
                            end
                        end
                    end)
                end
            end
            for _, slot in ipairs(not ranked and recipeSlots(r) or {}) do
                local best, qty, limit, material, children
                for _, option in ipairs(slot.options or {}) do
                    if not seen[option[1]] then
                        local unit, _, _, at, nested = priced(history, option[1], ctx, depth + 1, seen, trace, prices)
                        if unit and (not best or unit < best) then
                            best, qty, limit = unit, option[2] or 1, at
                            material, children = option[1], nested
                        end
                    end
                end
                if not best then
                    total = nil
                    break
                end
                -- All alternatives in a slot represent the same required quantity.
                total = total + best * qty
                boundary = boundary or limit
                if used then
                    addInput(used, material, qty / made, best * qty / made)
                    if children then
                        addInputs(used, children, qty / made)
                    end
                end
            end
            local each = total and total / made
            if each and (not cost or each < cost) then
                cost, source, recipe, limited = each, "craft", r, boundary
                inputs = used
            end
        end
        seen[id] = nil
    end
    return cost, source, recipe, limited, inputs
end

-- Cost of one unit of a material: bought, or made from a learned recipe ("craft", and the recipe)
-- when that is cheaper. `product`: the item it goes into, which cannot be a material of its own.
function C.materialCost(history, id, ctx, product)
    local unit, source, recipe = priced(history, id, ctx or C.context(), 0, product and { [product] = true } or {})
    return unit, source, recipe
end

-- Pick the cheapest usable alternative in one schematic slot. A missing price keeps
-- the slot unresolved instead of silently choosing the first reagent. `id`: the item to make, whose rank
-- decides the materials of a recipe with ranks.
local function chooseMaterials(history, r, ctx, depth, seen, id)
    local chosen = {}
    if r.ranks and r.ranks.items then
        local choice, offers = rankMaterials(history, r, id, ctx, depth, seen)
        if not choice then
            return nil
        end
        F.CraftRanks.materials(choice, offers, function(offer, units)
            chosen[#chosen + 1] = { offer[1], units, unit = offer.unit, recipe = offer.recipe, limited = offer.limited }
        end)
        return chosen
    end
    for _, slot in ipairs(recipeSlots(r)) do
        local best
        for _, option in ipairs(slot.options or {}) do
            if not seen[option[1]] then
                local unit, _, recipe, limited = priced(history, option[1], ctx, depth, seen)
                if unit and (not best or unit < best.unit) then
                    best = { option[1], option[2] or 1, unit = unit, recipe = recipe, limited = limited }
                end
            end
        end
        if not best then
            return nil
        end
        chosen[#chosen + 1] = best
    end
    return chosen
end

-- Walk up from a material to the recipes whose costs can change. A second,
-- shorter path to the same bar may reach more recipes within the depth limit.
local function consumers(ctx, id, affected, visited, depth)
    if visited[id] and visited[id] <= depth then
        return
    end
    visited[id] = depth
    for _, recipe in ipairs(ctx.users[id] or {}) do
        affected[recipe] = true
        if depth < C.CRAFT_DEPTH and ctx.learned[recipe] ~= false and not C.COOLDOWN[recipe] then
            for _, product in ipairs(F.CraftRanks.products(ctx.recipe[recipe])) do
                consumers(ctx, product, affected, visited, depth + 1)
            end
        end
    end
end

local function markDirty(kept, id)
    if not kept or kept.version ~= F.Engine.prices then
        return
    end
    local ctx = kept.ctx
    if not (ctx.users[id] or ctx.products[id]) then
        return
    end
    kept.dirty = kept.dirty or {}
    consumers(ctx, id, kept.dirty, {}, 0)
    for _, recipe in ipairs(ctx.products[id] or {}) do
        kept.dirty[recipe] = true
    end
end

function C.priceChanged(id)
    if type(id) == "string" then
        id = U.keyID(id)
    end
    if id then
        markDirty(C.kept, id)
        markDirty(C.few, id)
    end
end

-- A price reply can also update the progress display and write a log entry.
-- Reuse the other rows only if nothing changed before these notifications.
local function published(kept, previous)
    if kept and kept.dirty and kept.version == previous then
        kept.version = F.Engine.prices
    end
end
function C.pricesPublished(previous)
    published(C.kept, previous)
    published(C.few, previous)
end

-- Every saved recipe with a known cost, best profit first: { id, name, out, n, cost, value, profit,
-- perDay, route = "auction" | "vendor", missing = itemID of a material without a price }.
-- A recipe the character has not learned is left out when the setting says so: it cannot be
-- crafted, so its profit is no deal yet. C.profits(true) counts every recipe (what the row count
-- of the toggle shows).
function C.profits(countUnlearned)
    local now = F.Engine.clock()
    -- The page asks on every redraw, and with some hundreds of recipes one pass takes 70 milliseconds. The
    -- rows are kept while no price or setting changed (E.prices) and the spell book knows the same recipes.
    local scope = F.Engine.scope()
    local market = F.Data.market(F.db, scope)
    local history = market.history
    local hide = F.db.settings.hideUnlearned and true or false
    local want = not hide or countUnlearned and true or false
    local kept = C.kept
    local partial
    if current(kept, now, scope, market) and kept.count == want and kept.hide == hide then
        if not kept.dirty then
            if F.Log.dev() then
                F.Log.cache("recipes", true, #kept.rows, now - kept.at)
            end
            return kept.rows
        end
        partial = kept
    end
    local rows, unlearned, ctx = F.Data.reading(C.computeProfits, countUnlearned, now, history, partial)
    if F.Log.dev() then
        F.Log.cache("recipes", false, #rows, kept and now - kept.at)
    end
    local byID, profit, count = {}, 0, 0
    for i, row in ipairs(rows) do
        byID[row.id] = i
        if row.learned and U.finite(row.profit) and row.profit > 0 then
            profit, count = profit + row.profit, count + 1
        end
    end
    if not partial then
        C.canMakeCache = {}
    end
    C.kept = F.Data.stampMarket({
        version = F.Engine.prices,
        count = want,
        unlearned = unlearned,
        hide = hide,
        owner = F.Engine.owner(),
        ctx = ctx,
        byID = byID,
        profit = profit,
        profitable = count,
        at = partial and partial.at or now,
        rows = rows,
    }, scope, market)
    return rows
end

function C.rowByID(rows, id)
    if C.kept and rows == C.kept.rows then
        return rows[C.kept.byID[id]]
    end
    for _, row in ipairs(rows) do
        if row.id == id then
            return row
        end
    end
end

function C.profitableTotals()
    C.profits()
    return C.kept.profit, C.kept.profitable
end

local function uses(row, id)
    if row.inputs and row.inputs[id] then
        return true
    end
    for _, input in ipairs(row.reagents) do
        if input[1] == id then
            return true
        end
    end
    return false
end

-- Tooltips can retain their result lists. Only the walk's two temporary
-- maps can be reused between calls.
local rowsIndexScratch = { candidates = {}, visited = {}, busy = false }
C.rowsIndexScratch = rowsIndexScratch
local function clearIndexScratch(map)
    for key in pairs(map) do
        map[key] = nil
    end
end

-- The recipes of one item. A tooltip or a row of Selling needs the few that make or use it, and with 692
-- saved ones all of them took 70 ms at every new item under the pointer. Only learned recipes count
-- here. Rows the page has already worked out are taken from it.
local rowOf, betterProfit
local function fewRecipes()
    local now, scope = F.Engine.clock(), F.Engine.scope()
    local market = F.Data.market(F.db, scope)
    local few = C.few
    if not few or few.page ~= C.kept or not current(few, now, scope, market) then
        few = F.Data.stampMarket({
            version = F.Engine.prices,
            owner = F.Engine.owner(),
            ctx = C.context(),
            at = now,
            page = C.kept,
            rows = {},
            prices = {},
            routes = {},
        }, scope, market)
        few.shared = current(few.page, now, scope, market) and few.page.rows and few.page
        C.few = few
    elseif few.dirty then
        for id in pairs(few.dirty) do
            few.rows[id] = nil
        end
        few.prices, few.routes, few.dirty = {}, {}, nil
    end
    return few
end

local function rowFor(few, id)
    local row = few.rows[id]
    if row then
        return row
    end
    local page = few.shared
    local at = page and not (page.dirty and page.dirty[id]) and page.byID[id]
    if at then
        return page.rows[at]
    end
    local ctx = few.ctx
    row = F.Data.reading(rowOf, id, ctx.recipe[id], ctx, few.history, F.Engine.clock(), few.prices)
    row.learned = ctx.learned[id] ~= false
    few.rows[id] = row
    return row
end

local function collectRows(few, id, candidates, visited)
    local list = {}
    consumers(few.ctx, id, candidates, visited, 0)
    for recipe in pairs(candidates) do
        if few.ctx.learned[recipe] ~= false then
            local row = rowFor(few, recipe)
            if row.learned and not row.missing and uses(row, id) then
                list[#list + 1] = row
            end
        end
    end
    if #list > 1 then
        table.sort(list, betterProfit)
    end
    return list
end

-- Only return materials actually priced into the recipe, including those
-- in cheaper subcrafts. A nested request must leave the outer walk intact.
function C.rowsUsing(id)
    local few, scratch = fewRecipes(), rowsIndexScratch
    if not few.ctx.users[id] then
        return {}
    end
    if scratch.busy then
        return collectRows(few, id, {}, {})
    end
    scratch.busy = true
    local ok, list = pcall(collectRows, few, id, scratch.candidates, scratch.visited)
    clearIndexScratch(scratch.candidates)
    clearIndexScratch(scratch.visited)
    scratch.busy = false
    if not ok then
        error(list, 0)
    end
    return list
end

local function routesOf(few, id)
    local list = {}
    local candidates = C.rowsUsing(id)
    local unit = candidates[1] and F.Data.reading(priced, few.history, id, few.ctx, 0, {}, nil, few.prices)
    if not U.finite(unit) then
        return list
    end
    for _, row in ipairs(candidates) do
        local value, count = F.Market.craftValue(row, id, unit)
        if value and value > 0 then
            list[#list + 1] = { value = value, name = row.name, row = row, unit = unit, uses = count }
        end
    end
    if #list > 1 then
        table.sort(list, function(a, b)
            return a.value > b.value
        end)
    end
    return list
end

function C.materialRoutes(id, limit)
    local few = id and fewRecipes()
    if not few or not few.ctx.users[id] then
        return {}
    end
    local list = few.routes[id]
    if not list then
        list = routesOf(few, id)
        few.routes[id] = list
    end
    if not limit or limit >= #list then
        return list
    end
    local out = {}
    for i = 1, math.max(0, limit) do
        out[i] = list[i]
    end
    return out
end

-- What one unit of the item costs to make by the cheapest recipe the character knows, and the profit
-- of it (nil without a price to sell at); nil when nothing known makes it.
function C.costToMake(id)
    local few, each, profit = fewRecipes(), nil, nil
    for _, recipe in ipairs(few.ctx.products[id] or {}) do
        local row = few.ctx.learned[recipe] ~= false and rowFor(few, recipe)
        if row and row.learned and not row.missing then
            local n = math.max(1, row.n or 1)
            -- Of a recipe with ranks the choice that makes this item; without concentration, which buys no second craft.
            for _, made in ipairs(row.ranks or { row }) do
                if (not row.ranks or made.out == id and not made.points) and (not each or made.cost / n < each) then
                    each, profit = made.cost / n, made.profit and made.profit / n
                end
            end
        end
    end
    return each, profit
end

-- Sale chance of a recipe's product on the route its row takes: 1 at a vendor. Returns saleChance, approx.
function C.saleChanceOf(e)
    if e.route == "vendor" then
        return 1, false
    end
    if e.route then
        return e.saleChance, e.approx or false
    end
end

-- How everything a plan makes sells at the price the plan counts with: `qty` units at `price`, the Sale chance of
-- them all in the listing time Auto picks for that many (`hours`), in the longest one too when that is
-- longer (`longest`, `longChance`), and `least`, the lowest price a unit that returns the materials.
-- nil for a merchant, who takes any number, and for a plan that makes nothing.
function C.planSale(row, plan)
    local qty = plan and plan.output or 0
    if qty < 1 or not row.key or not row.exit or row.route == "vendor" then
        return nil
    end
    local M, D, now = F.Market, F.Deals, F.Engine.clock()
    local sale = { qty = qty, price = row.exit, hours = F.Compat.auctionHours(M.duration(row.key, qty, row.exit)) }
    sale.chance, sale.approx = D.saleChanceOf(row.key, row.exit, qty, now, nil, sale.hours)
    if not sale.chance then
        return nil
    end
    local longest = F.Compat.maxAuctionHours()
    if longest > sale.hours then
        sale.longest, sale.longChance = longest, D.saleChanceOf(row.key, row.exit, qty, now, nil, longest)
    end
    sale.least = plan.cost > 0 and M.breakEven(plan.cost, qty) or nil
    return sale
end

function C.materialRoute(id)
    return C.materialRoutes(id, 1)[1]
end

-- Units of the material that the product's sales of C.PLAN_DAYS take, as C.plan counts them. nil: no
-- limit, as a merchant buys any number of the product, or its sales are not measured yet.
function C.unitsWanted(route)
    local row = route.row
    if row.route ~= "auction" or not row.perDay then
        return nil
    end
    local crafts = math.floor((row.perDay * C.PLAN_DAYS - C.have(row.out)) / math.max(1, row.n or 1))
    return math.max(0, crafts) * route.uses
end

function betterProfit(a, b)
    local x, y = a.profit or -math.huge, b.profit or -math.huge
    if x ~= y then
        return x > y
    end
    return tostring(a.name) < tostring(b.name)
end

-- A check usually changes only a few rows. Keep the others in their existing
-- order, including ties, without changing the table the player is viewing.
local function mergePrices(previous, changed)
    local out, i = {}, 1
    for _, row in ipairs(previous.rows) do
        if not previous.dirty[row.id] then
            while changed[i] and betterProfit(changed[i], row) do
                out[#out + 1], i = changed[i], i + 1
            end
            out[#out + 1] = row
        end
    end
    for j = i, #changed do
        out[#out + 1] = changed[j]
    end
    return out
end

-- What the products of one craft bring when `cost` paid for them: fills `row` (out, n) in.
local function sell(row, key, cost, history, now)
    local out = row.out
    local price, h = F.Deals.sellPriceOf(key, history)
    local vendor = F.AH.vendorPrice(out)
    local auction, perDay, deposit
    if price then
        local s = key and F.Deals.rateOf(key, h, price, now, row.n) or {}
        perDay = s.known and s.perDay or nil
        local kind = key and U.parseKey(key)
        local left, _, paid, hours = F.Market.auctionNet(out, kind and kind.kind, key, price, row.n)
        auction, deposit, row.hours = left, paid, hours
        -- The chance of the listing time whose deposit is counted, as on Selling. For the longest one it read 100%
        -- beside the deposit of 2 hours, in which 71% was right.
        row.saleChance, row.approx = F.Deals.saleChanceOf(key, price, row.n, now, nil, hours)
        -- Watched long enough and nobody bought one: its asking price earns nothing.
        if perDay == 0 and (F.Market.watched(h) or F.Market.watched({ sales = h and h.flow })) then
            auction, row.saleChance, row.neverSold = nil, nil, true
        end
    end
    local vendorValue = vendor and vendor * row.n or nil
    if auction and (not vendorValue or auction > vendorValue) then
        row.value, row.route = auction, "auction"
    elseif vendorValue then
        row.value, row.route = vendorValue, "vendor"
    end
    -- The same rule as Selling's Best (Trade.sellWay): when both routes pass their
    -- thresholds, F.Market.routeVerdict decides, or leaves it open ("undecided").
    if auction and vendorValue then
        local n = math.max(1, row.n or 1)
        local routes = F.Market.sellRoutes({
            cost = cost / n,
            vendor = vendor,
            post = price,
            net = auction / n,
            lost = deposit / n,
        }, n, F.db.settings)
        local quality = key and F.Deals.qualityAt(key, price, now)
        local verdict = F.Market.routeVerdict(routes, {
            saleChance = row.saleChance,
            reliable = quality and quality.reliable,
        }, F.db.settings)
        if verdict then
            row.route = verdict.way
            row.value = verdict.way == "vendor" and vendorValue or auction
        end
    end
    if row.route then
        row.exit = row.route == "vendor" and vendor or price
        row.risk = row.route == "vendor" and 0 or deposit
    end
    row.cost, row.perDay, row.key = math.floor(cost), perDay, key
    row.profit = row.value and row.value - row.cost or nil
    return row
end

-- A choice of CraftRanks with its materials and what its products bring.
local function rankRow(r, choice, offers, history, now)
    local out, key = F.CraftRanks.product(r, choice.rank)
    local row = { rank = choice.rank, points = choice.points, out = out, n = r.n, reagents = {} }
    F.CraftRanks.materials(choice, offers, function(offer, units)
        row.reagents[#row.reagents + 1] = { offer[1], units }
        if offer.nested then
            row.inputs = row.inputs or {}
            addInputs(row.inputs, offer.nested, units)
        end
    end)
    return sell(row, key, choice.cost, history, now)
end

-- The ranks of the recipe at the prices of now, the plain ones first, and the one the row stands for: the player's
-- choice, else the one that brings most without concentration. Concentration comes back slowly, so what counts there is
-- the gold a point adds to the best plain craft (`perPoint`), and the choice of materials that adds most is taken.
local function ranksOf(id, r, offers, history, now)
    local plain, focus = F.CraftRanks.choices(r.ranks, offers)
    local list, best = {}, nil
    for rank = 1, r.ranks.max do
        if plain[rank] then
            local row = rankRow(r, plain[rank], offers, history, now)
            list[#list + 1] = row
            if not best or (row.profit or -math.huge) > (best.profit or -math.huge) then
                best = row
            end
        end
    end
    local without, lit = math.max(0, best and best.profit or 0), nil
    for rank = 1, r.ranks.max do
        local first, top, most
        for _, choice in ipairs(focus) do
            if choice.rank == rank then
                first = first or rankRow(r, choice, offers, history, now)
                local gain = first.value and (first.value - choice.cost - without) / choice.points
                if not top or gain and gain > most then
                    top, most = choice, gain
                end
            end
        end
        if top then
            local row = rankRow(r, top, offers, history, now)
            row.perPoint = row.profit and (row.profit - without) / row.points
            list[#list + 1] = row
            if row.perPoint and (not lit or row.perPoint > lit.perPoint) then
                lit = row
            end
        end
    end
    local wanted, chosen = (F.Engine.char().craftRank or {})[id], nil
    for _, row in ipairs(list) do
        chosen = F.CraftRanks.name(row) == wanted and row or chosen
    end
    return list, chosen or best or list[1], chosen ~= nil, lit and lit.perPoint > 0 and lit or nil
end

-- What one craft of the recipe costs and brings, as a row of the Crafting page.
function rowOf(id, r, ctx, history, now, prices)
    local cost, missing = 0, nil
    local reagents, inputs = {}, nil
    local seen = r.out and { [r.out] = true } or {}
    if r.ranks then
        for _, item in ipairs(F.CraftRanks.products(r, true)) do
            seen[item] = true
        end
        local offers, lacking = offersOf(history, r, ctx, 0, seen, true, prices)
        local list, stands, chosen, focus
        if offers then
            list, stands, chosen, focus = ranksOf(id, r, offers, history, now)
        end
        if not stands then
            lacking, list = lacking or r.r[1][1], nil
        end
        local row = { id = id, name = r.name, nMax = r.nMax or r.n, missing = lacking, ranks = list, focus = focus }
        for field, value in pairs(stands or { out = r.out, n = r.n, reagents = { { lacking, 1 } } }) do
            row[field] = value
        end
        row.chosen, row.link = chosen, r.ranks.links and r.ranks.links[row.rank] or nil
        return row
    end
    for _, slot in ipairs(recipeSlots(r)) do
        local best
        for _, option in ipairs(slot.options or {}) do
            local unit, _, _, _, nested = priced(history, option[1], ctx, 0, seen, true, prices)
            if unit and (not best or unit < best.unit) then
                best = { id = option[1], qty = option[2] or 1, unit = unit, nested = nested }
            end
        end
        if not best then
            local fallback = slot.options and slot.options[1]
            missing = fallback and fallback[1]
            if fallback then
                reagents[#reagents + 1] = { fallback[1], fallback[2] or 1 }
            end
            break
        end
        reagents[#reagents + 1] = { best.id, best.qty }
        cost = cost + best.unit * best.qty
        if best.nested then
            inputs = inputs or {}
            addInputs(inputs, best.nested, best.qty)
        end
    end
    local row = {
        id = id,
        name = r.name,
        out = r.out,
        n = r.n,
        nMax = r.nMax or r.n,
        missing = missing,
        reagents = reagents,
        inputs = inputs,
    }
    return missing and row or sell(row, F.AH.keyFor(r.out), cost, history, now)
end

function C.computeProfits(countUnlearned, now, history, partial)
    local out, prices = {}, {}
    local ctx = partial and partial.ctx or C.context(C.learnedMap())
    local learnedMap = ctx.learned
    local unlearned = partial and partial.unlearned or 0
    for id in pairs(partial and partial.dirty or ctx.recipe) do
        local r = ctx.recipe[id]
        if not partial and learnedMap[id] == false then
            unlearned = unlearned + 1
        end
        if countUnlearned or not C.hidden(learnedMap[id]) then
            local row = rowOf(id, r, ctx, history, now, prices)
            row.learned = learnedMap[id] ~= false
            out[#out + 1] = row
        end
    end
    table.sort(out, betterProfit)
    return partial and mergePrices(partial, out) or out, unlearned, ctx
end

-- The same for a recipe that is not saved ({ out, n, r }, Levelling's). `prices` keeps the prices
-- read while many are asked for.
function C.craftRow(id, r, prices)
    local history = F.Data.market(F.db, F.Engine.scope()).history
    return rowOf(id, r, C.context(), history, F.Engine.clock(), prices)
end

-- A saved recipe for the panel beside the profession window: its row, with `short`, what `crafts` of
-- it still need (C.needOrder), `lacks` = kinds missing, those without a price included, and `kinds`.
function C.craftCard(id, crafts)
    local r = recipes()[id]
    if not r then
        return nil
    end
    local row = C.craftRow(id, r, {})
    local wrong = F.CraftRanks.check(id, r, row)
    if wrong == "margin" then
        C.forgetRows()
        row = C.craftRow(id, r, {})
    elseif wrong then
        F.Engine.recipesDue = GetTime() -- read again in the next frame
    end
    local needs, short = {}, {}
    row.lacks, row.kinds = 0, 0
    -- Without a price for one of them the row stops there: the recipe names them all.
    for _, m in ipairs(row.missing and r.r or row.reagents) do
        needs[m[1]] = (needs[m[1]] or 0) + m[2] * crafts
    end
    for item, units in pairs(needs) do
        row.kinds = row.kinds + 1
        local left = units - C.have(item)
        if left > 0 then
            short[item], row.lacks = left, row.lacks + 1
        end
    end
    row.short = C.needOrder(short)
    return row
end

-- What one craft of the row leaves when its products are sold on the auction house at `price` a unit.
function C.profitAt(row, price)
    local kind = row.key and U.parseKey(row.key)
    return F.Market.auctionNet(row.out, kind and kind.kind, row.key, price, row.n) - row.cost
end

-- Puts what the row lacks on the shopping list at its usual price, or at a merchant's with room for the
-- 20% a reputation takes off: another merchant may ask the full price. Returns the number listed, and
-- how many of those a merchant sells (Merchant.offers shows them there).
function C.addMissing(row)
    local listed, merchant = 0, 0
    for _, need in ipairs(row.short) do
        local sold = need.source ~= "auction"
        if F.Shopping.want(need.key, sold and math.ceil(need.max / 0.8) or need.max, need.qty, need.name) then
            listed, merchant = listed + 1, merchant + (sold and 1 or 0)
        end
    end
    return listed, merchant
end

-- Keep at least `units` of a recipe's product in stock; 0 or nil: no longer.
function C.keep(id, units)
    local c = F.Engine.char()
    c.keep = c.keep or {}
    c.keep[id] = units and units > 0 and units or nil
    F.Engine.changed()
end

-- What the product kept in stock counts: the bags, the bank and the mail of every character of the
-- realm, and what they have on sale in any house.
function C.inStock(id)
    local units = C.have(id) + (F.Trade.listedUnits()[id] or 0)
    for _, other in ipairs(F.Advisor.others(id)) do
        units = units + other[2]
    end
    return units
end

-- The same for the product of a recipe, in all of its ranks.
function C.stockOf(r)
    local units, counted = 0, {}
    for _, id in ipairs(r.ranks and r.ranks.items or { r.out }) do
        if not counted[id] then
            counted[id], units = true, units + C.inStock(id)
        end
    end
    return units
end

-- The products this character keeps and has too few of: { id, name, want, have, crafts }.
function C.restock()
    local out = {}
    for id, want in pairs(F.Engine.char().keep or {}) do
        local r = recipes()[id]
        local have = r and C.stockOf(r)
        if have and have < want then
            out[#out + 1] = {
                id = id,
                name = U.itemInfo(r.out) or r.name,
                want = want,
                have = have,
                crafts = math.ceil((want - have) / math.max(1, r.n or 1)),
            }
        end
    end
    table.sort(out, function(a, b)
        return a.id < b.id
    end)
    return out
end

-- The materials all of `list` (C.restock) needs, less what the character holds: units by item.
function C.restockNeeds(list)
    local needs = {}
    for _, e in ipairs(list) do
        local r = recipes()[e.id]
        local row = r.ranks and C.craftRow(e.id, r)
        for _, m in ipairs(row and not row.missing and row.reagents or r.r) do
            needs[m[1]] = (needs[m[1]] or 0) + m[2] * e.crafts
        end
    end
    for item, units in pairs(needs) do
        local left = units - C.have(item)
        needs[item] = left > 0 and left or nil
    end
    return needs
end

-- The crafts with a cooldown of every character who sells at this auction house, the first to be ready first:
-- { id, name, who (nil: the one playing), left = seconds, 0 when ready, profit }. Recipes that wait
-- for the same moment share one cooldown (transmutes do), so only the best of them is listed; those
-- never seen running count as one too, because nothing tells yet which of them share.
function C.cooldowns()
    local mine = F.Engine.owner()
    local now, history = F.Engine.clock(), F.Data.market(F.db, F.Engine.scope()).history
    local ctx, prices, out = C.context(), {}, {}
    for owner, c in pairs(F.db.chars) do
        if F.Engine.sharesGoods(owner, c) then
            local groups = {}
            for id, ready in pairs(c.cooldowns or {}) do
                local r = c.recipes[id]
                local profit = r and rowOf(id, r, ctx, history, now, prices).profit
                local best = groups[ready]
                if profit and (not best or profit > best.profit or profit == best.profit and id < best.id) then
                    groups[ready] = {
                        id = id,
                        name = r.name,
                        who = owner ~= mine and F.Engine.characterName(owner) or nil,
                        left = math.max(0, ready - now),
                        profit = profit,
                    }
                end
            end
            for _, e in pairs(groups) do
                out[#out + 1] = e
            end
        end
    end
    table.sort(out, function(a, b)
        if a.left ~= b.left then
            return a.left < b.left
        elseif a.profit ~= b.profit then
            return a.profit > b.profit
        end
        return (a.who or "") < (b.who or "")
    end)
    return out
end

-- Books one craft of a saved recipe. Materials the player holds as positions (bought on the
-- auction house) carry their cost to the products as a chain (F.Data.convert); materials not held
-- are not counted. Nothing when no material is held. `used` ({ [itemID] = units }, C.watchCrafts): the
-- materials of a choice the craft was started with; a slot without one counts its first quality. No
-- `products` at all: an enchant put on an item.
local function bookCraft(r, products, used, at)
    local char = F.Engine.char()
    local inputs, missing = {}, false
    local function spend(id, qty)
        -- The game can still be loading what kind of item it is; the stock knows it already.
        local key = F.AH.keyFor(id)
        for _, kind in ipairs(not key and { "commodity", "item" } or {}) do
            key = key or char.positions[U.key(kind, id)] and U.key(kind, id)
        end
        local held = key and char.positions[key]
        if held then
            inputs[#inputs + 1] = { key = key, qty = qty }
        end
        missing = missing or not held or held.qty < qty
    end
    used = used or {}
    for _, slot in ipairs(recipeSlots(r)) do
        local chosen = false
        for _, option in ipairs(slot.options) do
            chosen = chosen or used[option[1]] ~= nil
        end
        if not chosen then
            spend(slot.options[1][1], slot.options[1][2])
        end
    end
    for id, qty in pairs(used) do
        spend(id, qty)
    end
    if #inputs > 0 then
        F.Data.convert(char, "craft", inputs, products, at or F.Engine.clock(), missing)
    end
end

-- What was made is booked once the game has loaded what kind of item each of `items` ({ id, link }) is, in
-- the order it was made: a product without a key would drop out of the books and leave its cost to the others. After
-- C.KIND_WAIT seconds, or at logout, it is booked with what is known. `book` gets the time it was made.
C.unbooked = {}
C.KIND_WAIT = 10
local function kindsKnown(items)
    local known = true
    for _, item in ipairs(items) do
        known = F.AH.keyFor(item.id, item.link) ~= nil and known -- asks for each of them
    end
    return known
end

local function bookKnown(all)
    local now = GetTime()
    while C.unbooked[1] and (all or now >= C.unbooked[1].due or kindsKnown(C.unbooked[1].items)) do
        local made = table.remove(C.unbooked, 1)
        made.book(made.at)
        F.Engine.changed()
    end
end

function C.whenKnown(items, book)
    if not C.unbooked[1] and kindsKnown(items) then
        return book(F.Engine.clock())
    end
    C.unbooked[#C.unbooked + 1] = { items = items, book = book, at = F.Engine.clock(), due = GetTime() + C.KIND_WAIT }
end

-- A product goes by its item's name, which its sale's mail carries: a recipe can have another one
-- (Smelt Bronze makes Bronze Bar).
local function addProduct(products, id, qty, link)
    local key = F.AH.keyFor(id, link)
    if not key then
        return
    end
    for _, p in ipairs(products) do
        if p.key == key then
            p.qty = p.qty + qty
            return
        end
    end
    products[#products + 1] = { key = key, name = U.itemInfo(id), qty = qty }
end

-- WoW Forever books a craft when it is cast. Retail books it from its results
-- (TRADE_SKILL_ITEM_CRAFTED_RESULT), because only they tell the units and the quality. A result
-- names the item and not the recipe, so the cast waits until a result brings an item its recipe
-- makes. One craft can send several results: they share an operationID and are booked together
-- C.RESULT_WAIT seconds after the first (the game's own list of results waits 0.35).
C.RESULT_WAIT = 0.5
-- Seconds a cast waits for its result. Some never get one.
C.CAST_KEEP = 10
C.casts, C.results = {}, {}
local chosenBy = {} -- [recipe] = the materials its last craft was started with

-- Retail: every material of a choice (its quality, an added reagent) goes with the call that starts the
-- craft, and no event names it later. Hears the game's window and other addons alike.
function C.watchCrafts()
    if not F.AH.isRetail() or not hooksecurefunc or not C_TradeSkillUI or not C_TradeSkillUI.CraftRecipe then
        return
    end
    hooksecurefunc(C_TradeSkillUI, "CraftRecipe", function(spellID, _, reagents)
        local used = {}
        for _, one in ipairs(reagents or {}) do
            local id = one.reagent.itemID -- a currency has none
            if id then
                used[id] = (used[id] or 0) + one.quantity
            end
        end
        chosenBy[spellID] = used
    end)
end

-- The items a recipe makes: on Retail each quality of a reagent or a potion is an item of its own.
local function madeBy(spellID, r)
    local items = { [r.out] = true }
    for _, id in ipairs(C_TradeSkillUI.GetRecipeQualityItemIDs(spellID) or {}) do
        items[id] = true
    end
    return items
end

local function forgetCasts(now)
    while C.casts[1] and now - C.casts[1].at > C.CAST_KEEP do
        table.remove(C.casts, 1)
    end
end

-- A saved recipe was cast (a recipe's ID is its spell's).
function C.onCast(spellID)
    local enchants = F.Engine.char().enchants
    local r = spellID and (recipes()[spellID] or enchants and enchants[spellID])
    if type(r) ~= "table" or type(r.r) ~= "table" then
        return
    end
    if C.COOLDOWN[spellID] then
        -- The profession window says the exact time when it reads its recipes again (readCooldown).
        local char = F.Engine.char()
        char.cooldowns = char.cooldowns or {}
        char.cooldowns[spellID] = F.Engine.clock() + C.COOLDOWN[spellID]
    end
    local retail = F.AH.isRetail()
    local order = retail and C_CraftingOrders.GetClaimedOrder()
    -- What is made for a crafting order goes to the customer.
    local ordered = order and order.spellID == spellID
    -- WoW Forever has no scrolls: an enchant there is always put on an item.
    if not r.out or r.enchant and not retail then
        if not ordered then
            local used = chosenBy[spellID]
            C.whenKnown({}, function(at)
                bookCraft(r, nil, used, at)
            end)
        end
        return
    end
    if retail then
        local now = GetTime()
        forgetCasts(now)
        if not ordered then
            C.casts[#C.casts + 1] = { recipe = r, items = madeBy(spellID, r), used = chosenBy[spellID], at = now }
        end
        return
    end
    C.whenKnown({ { id = r.out } }, function(at)
        local products = {}
        addProduct(products, r.out, r.n or 1)
        if products[1] then
            -- A craft that makes two to four is booked as two: how many it made is not told here.
            products[1].varies = (r.nMax or 1) > (r.n or 1) or nil
        end
        bookCraft(r, products, nil, at)
    end)
end

-- `data` is the event's CraftingItemResultData. Its quantity includes the units of a multicraft. The
-- reward for a first craft is not a product, nor is an item enchanted in place: that enchant only uses
-- its materials up.
function C.onResult(data)
    if not F.AH.isRetail() or not validID(data.itemID) or not validID(data.quantity) or data.firstCraftReward then
        return
    end
    F.AH.keyFor(data.itemID, data.hyperlink) -- asks for an item not seen yet, so its kind is known when it is booked
    local operation, craft = data.operationID, nil
    for _, waiting in ipairs(C.results) do
        if operation ~= 0 and waiting.operation == operation then
            craft = waiting
        end
    end
    if not craft then
        craft = { operation = operation, due = GetTime() + C.RESULT_WAIT, enchant = data.isEnchant }
        C.results[#C.results + 1] = craft
    end
    craft[#craft + 1] = { id = data.itemID, qty = data.quantity, link = data.hyperlink }
end

-- The oldest cast whose recipe makes one of the items, or of an enchant for an item enchanted in place.
local function takeCast(craft)
    for i, cast in ipairs(C.casts) do
        if craft.enchant and cast.recipe.enchant then
            return table.remove(C.casts, i)
        end
        for _, made in ipairs(craft) do
            if not craft.enchant and cast.items[made.id] then
                return table.remove(C.casts, i)
            end
        end
    end
end

function C.settleDue(now)
    return C.results[1] ~= nil and now >= C.results[1].due or C.unbooked[1] ~= nil
end

-- Books the crafts whose results are in; `all`: also those that could still get another one (logout).
function C.settle(all)
    local now = GetTime()
    forgetCasts(now)
    while C.results[1] and (all or now >= C.results[1].due) do
        local craft = table.remove(C.results, 1)
        local cast = takeCast(craft)
        if cast then
            local items = {}
            for _, made in ipairs(craft) do
                if cast.items[made.id] then
                    items[#items + 1] = made
                end
            end
            C.whenKnown(items, function(at)
                local products = {}
                for _, made in ipairs(items) do
                    addProduct(products, made.id, made.qty, made.link)
                end
                bookCraft(cast.recipe, not craft.enchant and products or nil, cast.used, at)
            end)
            F.Engine.changed()
        else
            F.Log.devTrace("craft.result", "item %d x%d fits no cast", craft[1].id, craft[1].qty)
        end
    end
    bookKnown(all)
end

-- Units of an item the player already has, in the bags, the bank, the warband bank and the mail (the banks and the
-- mail as last seen); `bagsOnly`: in the bags.
function C.have(id, bagsOnly)
    local n = F.Compat.itemCount(id, not bagsOnly, not bagsOnly)
    local stock = not bagsOnly and F.db and F.Engine.char().stock
    return n + (stock and stock.mail and stock.mail[id] or 0)
end

-- How many crafts of a recipe are worth making now, and what to buy for them. Crafts are added one
-- at a time; each takes its materials cheapest first: the stock in the bags and the bank (valued
-- at the material's usual cost, though it is not bought), then the lots of a fresh check or of the
-- last full scan, then a merchant's price, else the usual price as an estimate. A craft is planned
-- while what it brings (Crafting.profits: the product after the cut and the deposit, or the
-- vendor) exceeds what its materials cost by C.PLAN_RETURN of it. The plan also ends at
--   * a day of the product's sales, less the product held (auction route; one craft to try when
--     the sales are not measured, none when nothing sells),
--   * the concentration the character has, for a rank that takes some,
--   * the lots listed, the money on hand (settings.spendShare of it), or C.PLAN_MAX crafts.
-- Each material's price limit is the dearest unit the plan takes of it, so a shopping list entry
-- buys exactly the lots that keep the crafts paying.
-- { crafts, limit, perDay, value, cost, profit, materials = { { id, key, name, per, held, buy,
-- maxPrice, spend, estimated } } }, or nil and a reason ("missing", "unknown").
C.PLAN_RETURN = U.TUNING.planReturn
C.PLAN_MAX = 100
C.PLAN_DAYS = 1

local function lotsOf(key, id, history)
    local rows, estimated = {}, false
    local check = F.Trade.prices[key]
    local source = check and F.Engine.clock() - check.at <= 300 and check or F.Trade.scanPrice(key)
    for _, l in ipairs(source and source.rows or {}) do
        if U.finite(l.unit) and l.unit > 0 and (l.qty or 0) > 0 then
            rows[#rows + 1] = { unit = l.unit, qty = l.qty }
        end
    end
    local merchant, guessed = C.merchantPrice(id)
    if merchant then
        rows[#rows + 1] = { unit = merchant, qty = math.huge, guessed = guessed, merchant = true }
    end
    if #rows == 0 and not source then
        local usualCost = C.buyCost(history, id)
        if usualCost then
            rows[1] = { unit = usualCost, qty = math.huge }
            estimated = true
        end
    end
    table.sort(rows, function(a, b)
        if a.unit == b.unit then
            return not a.merchant and b.merchant or false
        end
        return a.unit < b.unit
    end)
    return rows, estimated
end

-- One stock balance and one lot cursor per item for the entire order, including materials
-- shared between different recipes. A plain needs list is already net of top-level stock
-- and asks for quantities at usual prices, without the planner's limit on listed supply.
local function supplies(history, ctx, product, needs)
    local byID, all = {}, {}
    local seen = product and { [product] = true } or {}
    local function heldOf(id)
        return needs and needs[id] and math.max(0, -needs[id]) or C.have(id)
    end
    -- Give held bars to a branch that cannot smelt them. With none held, let the
    -- shallower recipe run first so the deeper one can use its spare output.
    local function arrange(inputs)
        if #inputs < 2 then
            return inputs
        end
        local sorted
        for _, input in ipairs(inputs) do
            if input.limited then
                sorted = true
                input.priority = heldOf(input.limited) > 0 and -1 or 1
            end
        end
        if sorted then
            table.sort(inputs, function(a, b)
                if a.priority == b.priority then
                    return (a[1] or a.mat.id) < (b[1] or b.mat.id)
                end
                return (a.priority or 0) < (b.priority or 0)
            end)
        end
        return inputs
    end
    local function material(id, option)
        if byID[id] then
            return byID[id]
        end
        local usualCost, recipe, limited
        if option then
            usualCost = option.unit
        else
            local unit, _, chosen, boundary = priced(history, id, ctx, 0, seen)
            usualCost, recipe, limited = unit, chosen, boundary
        end
        local kind = not needs and F.AH.kindOf(id)
        local key = kind and U.key(kind, id)
        local buyable = kind and kind ~= "gear"
        local lots, estimated = {}, false
        if buyable then
            lots, estimated = lotsOf(key, id, history)
        end
        local mat = {
            id = id,
            key = key,
            name = not needs and U.itemInfo(id) or nil,
            per = 0,
            held = heldOf(id),
            usedHeld = 0,
            buy = 0,
            make = 0,
            spend = 0,
            estimated = estimated,
            usual = usualCost or 0,
            buyable = buyable or false,
        }
        local item = {
            mat = mat,
            unit = usualCost,
            recipe = recipe,
            limited = limited,
            lots = lots,
            lot = 1,
            taken = 0,
            usedHeld = 0,
            spare = 0,
            buy = 0,
            make = 0,
            spend = 0,
        }
        byID[id], all[#all + 1] = item, item
        return item
    end

    -- Return the value consumed and the cash needed. A batch is paid for in full when made.
    -- Its unused output carries the same unit value into the next branch or craft.
    local function take(id, qty, depth, option)
        local item = byID[id] or material(id, option)
        -- A shared bar may be cheap to smelt in one branch but already at the recipe
        -- depth limit in another. Share its lots and stock, keeping each branch's choice.
        local route = option or item
        local mat = item.mat
        local held = math.min(qty, mat.held - item.usedHeld)
        item.usedHeld = item.usedHeld + held
        local cost, spend = held * (route.unit or 0), 0
        qty = qty - held
        if item.spare > 0 then
            local used = math.min(qty, item.spare)
            item.spare, qty = item.spare - used, qty - used
            item.make, cost = item.make + used, cost + used * item.spareUnit
        end
        while qty > 0 do
            local lot = item.lots[item.lot]
            if route.recipe and (not lot or route.unit < lot.unit) then
                seen[id] = true
                local recipe = route.recipe
                if not route.inputs then
                    local inputs = chooseMaterials(history, recipe, ctx, depth + 1, seen, id)
                    if not inputs then
                        return nil
                    end
                    route.inputs = arrange(inputs)
                end
                local yield = math.max(1, recipe.n or 1)
                local batches, value = math.ceil(qty / yield), 0
                for _, input in ipairs(route.inputs) do
                    local worth, paid = take(input[1], input[2] * batches, depth + 1, input)
                    if not worth then
                        return nil
                    end
                    value, spend = value + worth, spend + paid
                end
                seen[id] = nil
                item.spare, item.spareUnit = batches * yield - qty, value / (batches * yield)
                item.make = item.make + qty
                return cost + value - item.spare * item.spareUnit, spend
            end
            if needs then
                item.buy = item.buy + qty
                return cost, spend
            end
            if not lot then
                return nil
            end
            local n = math.min(qty, lot.qty - item.taken)
            local paid = n * lot.unit
            item.buy, item.spend = item.buy + n, item.spend + paid
            item.maxPrice, item.guessed = lot.unit, item.guessed or lot.guessed
            if lot.merchant then
                item.merchantBuy = (item.merchantBuy or 0) + n
                item.merchantSpend, item.merchantUnit = (item.merchantSpend or 0) + paid, lot.unit
            else
                item.auctionMax = lot.unit
            end
            cost, spend = cost + paid, spend + paid
            qty, item.taken = qty - n, item.taken + n
            if item.taken >= lot.qty then
                item.lot, item.taken = item.lot + 1, 0
            end
        end
        return cost, spend
    end
    return material, take, all, arrange
end

-- A shared batch can supply several recipes. Only the inputs still to buy leave the plan.
function C.expand(needs, history, ctx)
    local material, take, all, arrange = supplies(history, ctx or C.context(), nil, needs)
    local out, ids = {}, {}
    for id, qty in pairs(needs) do
        if qty > 0 then
            ids[#ids + 1] = id
        end
    end
    table.sort(ids)
    for i, id in ipairs(ids) do
        ids[i] = material(id)
    end
    for _, item in ipairs(arrange(ids)) do
        local id = item.mat.id
        take(id, needs[id], 0)
    end
    for _, item in ipairs(all) do
        if item.buy > 0 then
            out[item.mat.id] = item.buy
        end
    end
    return out
end

-- `opts.anySales`: no cap from the product's sales (how many could be made at a profit at all, the
-- page's Can make). `opts.force`: exactly `requested` crafts while lots last, profit and money
-- unchecked, for a player who chose to make more than pays (asked first on the page).
function C.plan(recipeID, row, requested, opts)
    opts = opts or {}
    local r = recipes()[recipeID]
    if not r then
        return nil, "unknown"
    end
    if not row or row.id ~= recipeID then
        row = C.rowByID(C.profits(true), recipeID)
    end
    if not row or row.missing or not row.value then
        return nil, "missing"
    end
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local made = math.max(1, r.n or 1)
    requested = U.finite(requested) and math.floor(requested) or nil
    local plan = {
        crafts = 0,
        profitable = 0,
        perDay = row.perDay,
        value = row.value,
        cost = 0,
        spend = 0,
        materials = {},
        requested = requested,
        output = 0,
    }
    -- How many crafts the sales take.
    local cap, capLimit = C.PLAN_MAX, "max"
    if opts.force and requested and requested > 0 then
        cap, capLimit = requested, "selected"
    elseif row.route == "auction" and not opts.anySales then
        if not row.perDay then
            cap, capLimit = 1, "unknown_sales"
        else
            local units = row.perDay * C.PLAN_DAYS - C.have(row.out)
            cap, capLimit = math.max(0, math.floor(units / made)), "sales"
            if cap > C.PLAN_MAX then
                cap, capLimit = C.PLAN_MAX, "max" -- a busy market still ends at C.PLAN_MAX crafts
            end
            if cap == 0 then
                capLimit = row.perDay * C.PLAN_DAYS >= made and "stock" or "no_sales"
            end
        end
    end
    if requested and requested > 0 and not opts.force then
        cap = math.min(cap, requested)
        if capLimit == "max" then
            capLimit = "selected"
        end
    end
    if row.points and not opts.force then
        local crafts = math.floor(F.CraftRanks.points(r.ranks.currency) / row.points)
        if crafts < cap then
            cap, capLimit = crafts, "concentration"
        end
    end
    local money = F.Deals.budget()
    local ctx = C.context()
    local material, take, all, arrange = supplies(history, ctx, row.out)
    local selected = row.reagents
    if not selected or #selected == 0 then
        selected = chooseMaterials(history, r, ctx, 0, { [r.out] = true }, r.out)
        if not selected then
            return nil, "missing"
        end
    end
    local roots = {}
    for _, m in ipairs(selected) do
        local item = material(m[1])
        local mat = item.mat
        if mat.per == 0 then
            plan.materials[#plan.materials + 1] = mat
            roots[#roots + 1] = item
        end
        mat.per = mat.per + (m[2] or 1)
    end
    arrange(roots)
    local limit = capLimit
    while plan.crafts < cap do
        local cost, spend, ran = 0, 0, false
        for _, item in ipairs(roots) do
            local mat = item.mat
            local worth, paid = take(mat.id, mat.per, 0)
            if not worth then
                ran = true
                break
            end
            cost, spend = cost + worth, spend + paid
        end
        if ran then
            limit = "supply"
            break
        end
        local pays = row.value - cost >= row.value * C.PLAN_RETURN
        if not opts.force and not pays then
            limit = plan.crafts == 0 and "no_profit" or "price"
            break
        end
        if not opts.force and plan.spend + spend > money then
            limit = "money"
            break
        end
        -- The review can include dearer lots. Show where an ordinary plan would stop.
        if pays and plan.profitable == plan.crafts * made then
            plan.profitable = plan.profitable + made
        end
        plan.crafts = plan.crafts + 1
        plan.cost, plan.spend = plan.cost + cost, plan.spend + spend
        -- Publish only a complete craft. A rejected next craft may have consumed part of
        -- several lots in the private cursors, which are discarded when the loop stops.
        for _, item in ipairs(all) do
            local mat = item.mat
            mat.usedHeld, mat.buy, mat.make = item.usedHeld, item.buy, item.make
            mat.needed = item.usedHeld + item.buy + item.make
            mat.spend, mat.maxPrice, mat.guessed = item.spend, item.maxPrice, item.guessed
            -- Of `buy` and `spend`: what a merchant sells cheaper than the auction house.
            mat.merchantBuy, mat.merchantSpend = item.merchantBuy or 0, item.merchantSpend or 0
            mat.merchantUnit, mat.auctionMax = item.merchantUnit, item.auctionMax
        end
    end
    plan.limit = limit
    plan.profit = plan.crafts * row.value - plan.cost
    plan.output = plan.crafts * made
    plan.purchases, plan.all = {}, {}
    for _, item in ipairs(all) do
        local mat = item.mat
        plan.all[#plan.all + 1] = mat
        if mat.buy > 0 then
            -- The player can edit a quantity in the review. Keep the cheaper price tiers
            -- there so buying fewer units never charges a share of the dearest lot.
            if opts.force and item.lots[1].unit < mat.maxPrice then
                local tiers = {}
                for _, lot in ipairs(item.lots) do
                    if lot.unit >= mat.maxPrice then
                        break
                    end
                    if tiers[#tiers - 1] == lot.unit then
                        tiers[#tiers] = tiers[#tiers] + lot.qty
                    else
                        tiers[#tiers + 1], tiers[#tiers + 2] = lot.unit, lot.qty
                    end
                end
                mat.tiers = tiers
            end
            plan.purchases[#plan.purchases + 1] = mat
        end
    end
    return plan
end

-- Copy the accepted lots for the popup and run. Re-expanding the recipe here would lose
-- the plan's shared stock, spare output, lot prices and affordability checks.
function C.materialOrder(plan)
    local order = {}
    for _, mat in ipairs(plan and plan.purchases or {}) do
        order[#order + 1] = {
            key = mat.key,
            id = mat.id,
            name = mat.name,
            qty = mat.buy,
            max = mat.maxPrice,
            total = mat.spend,
            tiers = mat.tiers,
        }
    end
    return order
end

-- What one unit costs at each of the two, on a row both sell: the window offers the choice then.
local function twoSources(row, history)
    local auction = usual(history, row.id) or F.Engine.auxPrice(row.id)
    local shop, estimated = C.merchantPrice(row.id)
    if auction and shop and not estimated then
        row.auctionUnit, row.shop = math.floor(auction + 0.5), shop
    end
    return row
end

-- Everything the plan takes, for the Buy materials window: what to buy at the auction house, and
-- the rest, which only has to be known: units a merchant sells for less, units already held and
-- units the player makes. An entry of the first list can have a part in the second kind too
-- (`merchant`, `make`). `need` is the whole plan's.
function C.materialList(plan)
    local buy, rest = {}, {}
    local history = F.Data.market(F.db, F.Engine.scope()).history
    for _, mat in ipairs(plan and plan.all or {}) do
        local need, merchant = mat.needed or 0, mat.merchantBuy or 0
        if need > 0 then
            local row = {
                key = mat.key or U.key(F.AH.kindOf(mat.id) or "item", mat.id),
                id = mat.id,
                name = mat.name,
                need = need,
                make = mat.make > 0 and mat.make or nil,
                merchant = merchant > 0 and merchant or nil,
                merchantUnit = mat.merchantUnit,
                merchantTotal = mat.merchantSpend,
                guessed = mat.guessed,
            }
            if mat.buy > 0 then
                twoSources(row, history)
            end
            if mat.buy > merchant then
                row.qty, row.max = mat.buy - merchant, mat.auctionMax
                row.total, row.tiers = mat.spend - mat.merchantSpend, mat.tiers
                buy[#buy + 1] = row
            else
                rest[#rest + 1] = row
            end
        end
    end
    return buy, rest
end

-- The dearest the materials of one craft may cost while it still pays (C.PLAN_RETURN of what the
-- product brings stays as profit): the page's Up to beside the cheapest cost.
function C.breakEven(row)
    if not row or not U.finite(row.value) or row.value <= 0 then
        return nil
    end
    return math.floor(row.value * (1 - C.PLAN_RETURN))
end

-- Products that can be made at a profit from the lots, merchants and stock there are now, whatever
-- the product sells a day (C.plan with anySales). Kept a few seconds a recipe: the page asks on
-- every redraw for each row in view. The rows outlive a change of the bags or the gold and this does not,
-- so an entry holds how many of those there had been.
C.canMakeCache = {}
function C.canMake(row, now)
    if not row or row.missing or not row.value then
        return nil
    end
    now = now or F.Engine.clock()
    local hit, bags = C.canMakeCache[row.id], F.Engine.version - F.Engine.prices
    if hit and hit.row == row and hit.bags == bags and now - hit.at < 5 then
        return hit.n
    end
    local plan = C.plan(row.id, row, nil, { anySales = true })
    local n = plan and plan.output or nil
    C.canMakeCache[row.id] = { row = row, at = now, n = n, bags = bags }
    return n
end

-- C.needOrder in the two lists of C.materialList: to buy at the auction house, and at a merchant.
function C.needList(needs)
    local buy, rest = {}, {}
    local history = F.Data.market(F.db, F.Engine.scope()).history
    for _, w in ipairs(C.needOrder(needs)) do
        w.need = w.qty
        twoSources(w, history)
        if w.source == "auction" then
            buy[#buy + 1] = w
        else
            rest[#rest + 1] = {
                auctionUnit = w.auctionUnit,
                shop = w.shop,
                key = w.key,
                id = w.id,
                name = w.name,
                need = w.qty,
                merchant = w.qty,
                merchantUnit = w.max,
                merchantTotal = w.qty * w.max,
                guessed = w.source == "estimate",
            }
        end
    end
    return buy, rest
end

-- needs[itemID] = units to buy, as { key, id, name, qty, max, source } in item order, what is cheaper to make
-- replaced by its materials (C.expand), each at its usual cost; gear and unpriced items left out.
function C.needOrder(needs)
    local history = F.Data.market(F.db, F.Engine.scope()).history
    needs = C.expand(needs, history)
    local ids, out = {}, {}
    for id in pairs(needs) do
        ids[#ids + 1] = id
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local kind = F.AH.kindOf(id)
        local unit, source = C.buyCost(history, id)
        if kind and kind ~= "gear" and unit and needs[id] > 0 then
            out[#out + 1] = {
                key = U.key(kind, id),
                id = id,
                name = U.itemInfo(id),
                qty = needs[id],
                max = unit,
                source = source,
            }
        end
    end
    return out
end
