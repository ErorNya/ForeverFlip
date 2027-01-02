local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U

-- A recipe's name in the client's language: the saved one is from the session that read the
-- profession and may be in another (Russian names on an English client).
local function recipeName(e)
    local live = e.id and F.Compat.spellName(e.id)
    if type(live) == "string" and live ~= "" then
        return live
    end
    return e.name or ("#" .. e.id)
end
local L = S.L
local button = S.button
local text = S.text
local icon = S.icon
local table_ = S.table_
local gold = S.gold

local setRowText = UI.common.setRowText

local function toggleUnlearned()
    F.db.settings.hideUnlearned = not F.db.settings.hideUnlearned
    UI.craftSelected = nil
    F.Engine.changed()
    UI.refresh()
end

function UI.common.toggleProfitOnly(on)
    F.db.settings.craftProfitOnly = on and true or false
    UI.craftSelected = nil
    F.Engine.changed()
    UI.refresh()
end

-- A name with the quality of the item behind it, as the game writes it: the ranks of a material share one name.
function UI.common.tiered(name, id, link)
    local tier = F.Compat.tierIcon(id, link)
    return tier and name .. " " .. tier or name, tier ~= nil
end

-- The name of a recipe with the rank its row stands for.
function UI.common.rankedName(e, name)
    if not e.rank then
        return name
    end
    local full, known = UI.common.tiered(name, e.out, e.link)
    return known and full or name .. " (" .. string.format(L("rank %d"), e.rank) .. ")"
end

local function pointsHeld(e)
    local r = (F.Engine.char().recipes or {})[e.id]
    return F.CraftRanks.points(r and r.ranks and r.ranks.currency)
end

-- The ranks of a recipe and what one craft in each leaves: { what, profit, the one the row stands for }, and the
-- concentration the character has. Nil for a recipe with a single way to make it.
local function rankLines(e)
    if not e.ranks or #e.ranks < 2 then
        return nil
    end
    local lines = {}
    for i, o in ipairs(e.ranks) do
        local rank = F.Compat.tierIcon(o.out, e.link and o.link) or string.format(L("rank %d"), o.rank)
        local gain = o.profit and UI.signed(o.profit) or "—"
        if o.points then
            rank = rank .. " " .. string.format(L("with %d concentration"), o.points)
            if o.perPoint and o.perPoint > 0 then
                gain = gain .. " (" .. string.format(L("%s per point"), U.money(math.floor(o.perPoint + 0.5))) .. ")"
            end
        end
        lines[i] = { rank, gain, o.rank == e.rank and o.points == e.points }
    end
    local costs, held = e.points or e.focus and e.focus.points, pointsHeld(e)
    return lines,
        costs and string.format(L("Concentration: %d now, enough for %d crafts"), held, math.floor(held / costs))
end

-- The same as lines of the plan.
function UI.common.rankPlanLines(e)
    local lines, held = rankLines(e)
    if not lines then
        return {}
    end
    local parts = {}
    for i, one in ipairs(lines) do
        parts[i] = one[1] .. " " .. one[2]
    end
    return { gold("Ranks") .. " " .. table.concat(parts, "   •   "), held }
end

-- The button that says which rank the recipe of `row()` is made in and goes to the next choice.
function UI.common.rankButton(parent, width, row)
    local b = button(parent, "Best rank", width, function()
        F.CraftRanks.next(row())
        UI.refresh()
        UI.common.refreshProfession()
    end)
    function b.sync()
        local e = row()
        local choice = e and e.ranks and #e.ranks > 1
        b:SetShown(choice and true or false)
        if choice then
            b:SetText(
                e.chosen and string.format(L(e.points and "Rank %d + concentration" or "Rank %d"), e.rank)
                    or L("Best rank")
            )
            b.fitWidth()
        end
    end
    UI.tip(
        b,
        "Rank to make",
        "Click for the next one. Best rank is the one that brings the most gold without concentration. The materials, the profit and the plan are those of the rank chosen here.",
        "ANCHOR_TOP"
    )
    return b
end

-- A recipe's name on the page, with what keeps it from being made now.
function UI.common.craftName(e, name)
    name = UI.common.rankedName(e, name)
    local left = F.Crafting.waits(e.id)
    local mark = e.learned == false and L("(not learned)")
        or left and string.format(L("(ready in %s)"), UI.duration(left))
    return mark and UI.C.dim .. name .. " " .. mark .. "|r" or name
end

function UI.common.toggleCooldowns()
    F.db.settings.craftHideCooldown = F.db.settings.craftHideCooldown == false
    UI.craftSelected = nil
    F.Engine.changed()
    UI.refresh()
end

-- The list is empty because every recipe left in it waits for its cooldown.
function UI.common.craftAllWait(recipes)
    return F.db.settings.craftHideCooldown ~= false and #F.Crafting.listed(recipes, nil, true) > 0
end

-- The button that names the profession the page lists, and its menu: a row for each profession and one
-- for the recipes on cooldown. `side`: which end of the button the menu keeps to.
function UI.common.craftFilter(bar, height, side)
    local b, menu
    b = button(bar, "All professions", 110, function()
        if menu:IsShown() then
            menu:Hide()
        else
            menu.fill()
            menu:Show()
        end
    end)
    menu = CreateFrame("Frame", nil, bar, UI.classic and "InsetFrameTemplate" or nil)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    if UI.classic then
        UI.skin("inset", menu)
    else
        UI.theme.panel(menu, UI.theme.rgb.panel, UI.theme.rgb.line)
    end
    menu:SetPoint("BOTTOM" .. side, b, "TOP" .. side, 0, 4)
    menu:Hide()
    menu:SetScript("OnShow", function(self)
        pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN")
    end)
    menu:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        self:Hide()
    end)
    menu:SetScript("OnEvent", function(self)
        if not self:IsMouseOver() and not b:IsMouseOver() then
            self:Hide()
        end
    end)
    menu.rows = {}
    local function choose(line)
        F.Engine.char().craftLine = line
        UI.craftSelected = nil
        F.Engine.changed()
        UI.refresh()
    end
    function menu.fill()
        local list, now = {}, F.Crafting.craftLine()
        local function add(caption, on, act)
            list[#list + 1] = { on and UI.C.good .. caption .. "|r" or caption, act }
        end
        add(L("All professions"), not now, function()
            choose(nil)
        end)
        for _, p in ipairs(F.Crafting.lines()) do
            add(string.format("%s (%d)", p.name, p.n), p.line == now, function()
                choose(p.line)
            end)
        end
        local waiting = #F.Crafting.waiting()
        if F.db.settings.craftHideCooldown == false then
            add(L("Hide recipes on cooldown"), false, UI.common.toggleCooldowns)
        elseif waiting > 0 then
            add(string.format(L("Show recipes on cooldown (%d)"), waiting), false, UI.common.toggleCooldowns)
        end
        local width = 130
        for i, entry in ipairs(list) do
            local r = menu.rows[i]
            if not r then
                r = button(menu, "", 130, function(self)
                    menu:Hide()
                    self.act()
                end)
                r:SetFrameLevel((menu:GetFrameLevel() or 1) + 2)
                r.labelHeight, r.minWidth = height, 130
                r:SetPoint("TOPLEFT", menu, "TOPLEFT", 5, -5 - (i - 1) * (height + 3))
                menu.rows[i] = r
            end
            r.act = entry[2]
            r:SetText(entry[1])
            r.fitWidth()
            width = math.max(width, tonumber((r:GetWidth())) or 0)
            r:Show()
        end
        for i, r in ipairs(menu.rows) do
            r:SetWidth(width)
            r:SetShown(i <= #list)
        end
        menu:SetSize(width + 10, #list * (height + 3) + 7)
    end
    -- One profession and nothing on cooldown leave nothing to choose.
    function b.sync()
        local line, lines, waiting = F.Crafting.craftLine(), F.Crafting.lines(), F.Crafting.waiting()
        local name = L("All professions")
        for _, p in ipairs(lines) do
            name = p.line == line and p.name or name
        end
        b:SetText(name)
        b.fitWidth()
        b:SetShown(#lines > 1 or waiting[1] ~= nil or F.db.settings.craftHideCooldown == false)
        if not b:IsShown() then
            menu:Hide()
        end
        local tip = { L("Lists the recipes of one profession.") }
        if waiting[1] and F.db.settings.craftHideCooldown ~= false then
            tip[2] = L("Left out until their cooldown is over:")
            for i = 1, math.min(#waiting, 8) do
                tip[#tip + 1] =
                    string.format(L("%s, ready in %s"), recipeName(waiting[i]), UI.duration(waiting[i].left))
            end
        end
        UI.tip(b, nil, table.concat(tip, "\n"), "ANCHOR_TOP")
    end
    UI.craftFilter, UI.craftFilterMenu = b, menu
    return b
end

-- Crafting page
local CRAFT_ROWS = 14
-- Retail's recipes compete for concentration. There the gold of a point has the place of Up to, which is a fixed
-- share of Product.
local UP_TO = {
    "Up to",
    110,
    nil,
    "The most the materials of one craft may cost while the product still makes a profit.",
    money = true,
}
UI.common.POINT_COLUMN = {
    "Gold a point",
    110,
    nil,
    "The gold one point of concentration adds to the best craft without it. Spend concentration on the recipe with the most.",
    money = true,
}
function UI.common.pointGold(e)
    return e.focus and math.floor(e.focus.perPoint + 0.5) or nil
end

function UI.createCrafting(p)
    local list = UI.pageList(p, 0, true, UI.PAGE_FOOT)
    UI.craftInsight = UI.buildInsight(p)
    UI.craftTable = table_(
        list,
        {
            { "Name" },
            {
                "Materials",
                104,
                nil,
                "What the materials of one craft cost now, at their cheapest.",
                money = true,
            },
            F.Compat.isRetail() and UI.common.POINT_COLUMN or UP_TO,
            {
                "Product",
                104,
                nil,
                "What the products of one craft bring after the auction house's cut and the deposit, or at a merchant.",
                money = true,
            },
            {
                "Profit",
                118.9,
                nil,
                "Product less Materials: what one craft leaves once its products sell.",
                money = true,
            },
            {
                "Can make",
                80.2,
                nil,
                "Products that can be made at a profit from the lots, merchants and stock there are now.",
            },
            { "Est./day", 80.2, nil, "Units a day of the product sold on the auction house." },
            {
                "Sale chance",
                105.7,
                nil,
                "The chance that the products of one craft sell at today's price in the listing time Selling picks. Select a recipe for the chance of the whole batch.",
            },
            { "Best", 50.8 },
        },
        CRAFT_ROWS,
        function(row)
            UI.checkProduct(row.recipe.out)
            if UI.craftSelected == row.recipe then
                UI.craftSelected = nil
            else
                UI.craftSelected = row.recipe
            end
            UI.craftCountRecipe = nil
            UI.refresh()
        end,
        nil,
        UI.CRAFT_SIZE
    )
    UI.addChanceBars(UI.craftTable, 7)
    UI.craftTotals = UI.strategySummary(list, { UI.craftTable }, { "Recipes", "Cost", "Profit", "Expected" }, {
        [2] = "Materials of one craft",
        [3] = "after fees",
        [4] = "weighted by Sale chance",
    }, 1)
    UI.craftTable.rowTooltip = function(row)
        if row.recipe then
            UI.craftTooltip(row, row.recipe)
            return true
        end
    end
    local bar = UI.actionBar(p)
    bar.inset, bar.space = 9.7, 7
    local detail = UI.materialPanel(p)
    UI.craftDetail, UI.craftText, UI.craftPlanText = detail, detail.note, detail.lines
    UI.craftLayout = UI.strategyLayout(p, { list }, detail)
    local function importHelp(self)
        if not GameTooltip then
            return
        end
        local count = 0
        for _ in pairs(F.Engine.char().recipes or {}) do
            count = count + 1
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L("Import recipes"), 1, 0.82, 0)
        GameTooltip:AddLine(
            L(
                "1. Open each of your own professions and wait for the recipe list to load. Recipes are saved automatically for this character."
            ),
            1,
            1,
            1,
            true
        )
        GameTooltip:AddLine(
            L("2. Run a Full Scan at the auction house to price materials and products."),
            1,
            1,
            1,
            true
        )
        GameTooltip:AddLine(
            L("3. Return to Deals > Crafting. Switch to All recipes to include unlearned recipes."),
            1,
            1,
            1,
            true
        )
        GameTooltip:AddLine(string.format(L("Saved recipes on this character: %d"), count), 0.59, 0.88, 0.76, true)
        GameTooltip:AddLine(
            L("Material prices: the cheapest of the auction house, a merchant and your own recipes."),
            0.8,
            0.8,
            0.8,
            true
        )
        UI.tipShow(GameTooltip)
    end
    UI.craftHelp = button(bar, "?", 28.1, importHelp)
    UI.craftHelp.fitWidth, UI.craftHelp.labelHeight = nil, UI.PAGE_ROW
    UI.craftHelp:SetSize(28.1, UI.PAGE_ROW)
    UI.theme.variant(UI.craftHelp, "help", true)
    UI.craftHelp:SetScript("OnEnter", importHelp)
    UI.craftHelp:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    -- Recipes the character has not learned cannot be crafted: this leaves them out of the table.
    UI.craftHideButton = button(bar, "Learned recipes only", 130, toggleUnlearned)
    UI.barButton(UI.craftHideButton)
    UI.barButton(UI.common.craftFilter(bar, UI.PAGE_ROW, "LEFT"))
    local profit = CreateFrame("Frame", nil, bar)
    local tick = UI.theme.tick(profit, 15.8)
    tick:SetPoint("LEFT")
    local words = text(profit, "GameFontHighlightSmall")
    words:SetFontObject(UI.theme.text("ForeverFlipBarLabel", 11.4, UI.theme.rgb.muted))
    words:SetText(L("Only with a profit"))
    words:SetPoint("LEFT", tick, "RIGHT", 7, UI.theme.TEXT_LIFT)
    local wide = math.ceil(UI.textWidth(words, L("Only with a profit")))
    profit:SetSize(15.8 + 7 + wide, UI.PAGE_ROW)
    -- Its words tick it as well.
    if tick.SetHitRectInsets then
        tick:SetHitRectInsets(-4, -9 - wide, -6, -6)
    end
    tick:SetScript("OnClick", function(self)
        UI.common.toggleProfitOnly(self:GetChecked())
    end)
    UI.tip(
        tick,
        "Only with a profit",
        "Lists only the recipes whose product brings more than its materials cost now.",
        "ANCHOR_TOP"
    )
    UI.craftProfit, UI.craftProfitTick = profit, tick
    UI.craftShop = UI.barButton(button(bar, "Buy materials", 118, UI.craftStartRun), true)
    UI.craftStop = UI.barButton(button(bar, "Stop buying", 87, UI.stopMaterialRun))
    UI.craftRank = UI.barButton(UI.common.rankButton(bar, 100, function()
        return not UI.materialRun and UI.craftSelected or nil
    end))
    -- How many products to make: the materials over the chart and the purchase are for that many.
    local field = CreateFrame("Frame", nil, bar)
    UI.craftCount = UI.fieldBox(field, 54.4, 4)
    UI.craftCount:ClearAllPoints()
    UI.craftCount:SetPoint("RIGHT")
    UI.craftCountLabel = text(field, "GameFontHighlightSmall")
    UI.craftCountLabel:SetFontObject(UI.theme.text("ForeverFlipBarLabel", 11.4, UI.theme.rgb.muted))
    UI.craftCountLabel:SetText(L("Products"))
    UI.craftCountLabel:SetPoint("LEFT", 0, UI.theme.TEXT_LIFT)
    field:SetSize(math.ceil(UI.textWidth(UI.craftCountLabel, L("Products"))) + 6.1 + 54.4, UI.PAGE_ROW)
    UI.craftProducts = field
    UI.craftCountRecipe = nil
    UI.craftCount:SetScript("OnTextChanged", function(_, userInput)
        if userInput then
            UI.craftCountRecipe = UI.craftSelected and UI.craftSelected.id or UI.craftCountRecipe
            UI.refreshCrafting()
        end
    end)
    -- What the list shows at the left, what to do with the selected recipe at the right.
    function UI.layoutCraftActions()
        UI.barButtons(
            bar,
            { UI.craftHelp, UI.craftFilter, UI.craftHideButton, UI.craftProfit },
            { UI.craftRank, UI.craftStop, UI.craftProducts, UI.craftShop }
        )
    end
end

-- Products asked for, in crafts of the selected recipe.
local function requestedCrafts(s)
    local products = tonumber(UI.craftCount:GetText())
    if not s or not products or products <= 0 then
        return nil, products
    end
    return math.ceil(products / math.max(1, s.n or 1)), products
end

function UI.common.craftSelection(s)
    local plan
    if s and not s.missing then
        if UI.craftCountRecipe ~= s.id then
            local default = F.Crafting.plan(s.id, s)
            UI.craftCountRecipe = s.id
            UI.craftCount:SetText(default and tostring(default.output or 0) or "")
        end
        local crafts = requestedCrafts(s)
        plan = crafts and F.Crafting.plan(s.id, s, crafts, { anySales = true }) or F.Crafting.plan(s.id, s)
    elseif UI.craftCountRecipe then
        UI.craftCountRecipe = nil
        UI.craftCount:SetText("")
    end
    -- Buy materials opens the review for any learned recipe with prices: the player sets how many
    -- to make there. It was greyed when the bags held the plan or the plan did not pay, so neither
    -- more products nor a single unprofitable craft could be bought.
    local why = not s and "Select a recipe first."
        or s.learned == false and "You have not learned this recipe."
        or s.missing and "A material of this recipe has no price yet."
        or nil
    return plan, why == nil, why
end

local function sameOrder(a, b)
    if #a ~= #b then
        return false
    end
    for i, item in ipairs(a) do
        local other = b[i]
        if item.key ~= other.key or item.qty ~= other.qty or item.max ~= other.max or item.total ~= other.total then
            return false
        end
    end
    return true
end

-- Buys for the selected recipe. With none selected it buys for all the products kept in stock that
-- fall short (Crafting.restock).
function UI.common.craftShopButton(canStart, why)
    local run = UI.materialRun
    local short = not UI.craftSelected and F.Crafting.restock() or {}
    if run and run.owner == "restock" or short[1] then
        local caption = string.format(L("Restock (%d)"), #short)
        UI.common.materialButton("restock", UI.craftShop, UI.craftStop, true, nil, caption)
    else
        UI.common.materialButton("craft", UI.craftShop, UI.craftStop, canStart, why)
    end
end

local function startRestock()
    local list = F.Crafting.restock()
    local needs = F.Crafting.restockNeeds(list)
    if not list[1] then
        return
    elseif not next(needs) then
        F.Engine.notify(L("You hold the materials for everything you keep in stock."))
        return
    end
    UI.common.reviewNeeds("restock", needs, {
        title = L("Restock"),
        subtitle = string.format(L("%d products"), #list),
    })
end

function UI.craftStartRun()
    local run = UI.materialRun
    if run and (run.owner == "craft" or run.owner == "restock") then
        UI.materialRunStep(run.owner)
        return
    end
    local s = UI.craftSelected
    if not s then
        startRestock()
        return
    end
    if s.learned == false or s.missing then
        return
    end
    local crafts, products = requestedCrafts(s)
    if not crafts then
        -- A plan that does not pay holds 0 products: start the review at one craft.
        UI.craftCount:SetText(tostring(math.max(1, s.n or 1)))
        crafts, products = requestedCrafts(s)
        if not crafts then
            return
        end
    end
    local scope = F.Engine.scope()
    local function show(plan)
        if
            UI.section ~= "crafting"
            or not UI.craftSelected
            or UI.craftSelected.id ~= s.id
            or tonumber(UI.craftCount:GetText()) ~= products
            or F.Engine.scope() ~= scope
        then
            return
        end
        local title = string.format(L("Buy materials for %s"), UI.common.rankedName(s, recipeName(s)))
        local function subtitle(count, selected)
            local label = string.format(
                L("%d products  •  %d crafts  •  total %s"),
                count,
                selected.crafts,
                U.money(math.floor(selected.spend + 0.5))
            )
            if count > selected.profitable then
                label = label .. "  •  " .. string.format(L("only %d profitable now"), selected.profitable)
            end
            return label
        end
        local function warning(count, selected)
            return count > selected.profitable and string.format(L("only %d profitable now"), selected.profitable)
        end
        local reviewed, rest = F.Crafting.materialList(plan)
        local reviewedProducts = products
        local reviewedProfit = plan.profitable
        local function update(selected, count)
            reviewed, rest = F.Crafting.materialList(selected)
            reviewedProducts, reviewedProfit = count, selected.profitable
            UI.materialPopup.updateItems(reviewed, {
                subtitle = subtitle(count, selected),
                quantity = count,
                warning = warning(count, selected),
                rest = rest,
            })
        end
        UI.showMaterialPopup("craft", reviewed, {
            title = title,
            subtitle = subtitle(products, plan),
            warning = warning(products, plan),
            quantity = products,
            rest = rest,
            product = recipeName(s),
            most = function()
                return F.Crafting.canMake(s)
            end,
            onQuantity = function(value)
                if value and value > 0 then
                    UI.craftCount:SetText(tostring(math.floor(value)))
                    local changedCrafts, changedProducts = requestedCrafts(s)
                    local changedPlan = changedCrafts
                        and F.Crafting.plan(s.id, s, changedCrafts, { force = true, anySales = true })
                    if
                        changedPlan
                        and changedPlan.crafts == changedCrafts
                        and changedProducts == math.floor(value)
                        and UI.materialPopup
                        and UI.materialPopup.updateItems
                    then
                        update(changedPlan, changedProducts)
                    else
                        F.Engine.notify(L("There are too few materials for that many products."))
                    end
                end
            end,
        }, function(apply)
            local newCrafts, newProducts = requestedCrafts(UI.craftSelected)
            if
                not newCrafts
                or UI.section ~= "crafting"
                or UI.craftSelected.id ~= s.id
                or UI.craftSelected.learned == false
                or F.Engine.scope() ~= scope
                or reviewedProducts ~= newProducts
                or tonumber(UI.materialPopup.quantity:GetText()) ~= newProducts
            then
                F.Engine.notify(L("The materials changed. Check the plan again."))
                return
            end
            local current = F.Crafting.plan(s.id, UI.craftSelected, newCrafts, { force = true })
            if not current or current.crafts ~= newCrafts then
                F.Engine.notify(L("The materials changed. Check the plan again."))
                return
            end
            -- Two sets of lots can cost the same in full but differ at the player's edited quantity.
            local order = F.Crafting.materialList(current)
            local chosen = apply(order)
            if
                reviewedProfit ~= current.profitable
                or not sameOrder(reviewed, order)
                or not sameOrder(apply(reviewed), chosen)
            then
                update(current, newProducts)
                F.Engine.notify(L("The materials changed. Check the plan again."))
                return
            end
            local total = 0
            for _, item in ipairs(chosen) do
                total = total + item.total
            end
            if total > F.Engine.wallet() then
                F.Engine.notify("no_money")
                return
            end
            UI.startMaterialRun("craft", chosen)
            UI.refresh()
        end)
    end
    local plan = F.Crafting.plan(s.id, s, crafts, { force = true })
    if not plan or plan.crafts ~= crafts then
        F.Engine.notify(L("There are too few materials for that many products."))
        return
    end
    if not UI.showMaterialPopup then
        UI.startMaterialRun("craft", (F.Crafting.materialList(plan)))
        UI.refresh()
        return
    end
    show(plan)
end

local craftChance = F.Crafting.saleChanceOf
UI.common.craftChance = craftChance

local function planChance(chance, approx)
    return approx and UI.saleChanceEstimateText(chance) or UI.saleChanceText(chance)
end

-- How likely everything the plan makes sells, and the price where it starts to lose money: the row's
-- figures are for one craft.
function UI.common.planSaleLines(s, plan)
    local sale = F.Crafting.planSale(s, plan)
    if not sale then
        return {}
    end
    local lines = {
        gold("Sale chance") .. " " .. string.format(
            L("%s for all %d at %s each in %d h"),
            planChance(sale.chance, sale.approx),
            sale.qty,
            U.money(sale.price),
            sale.hours
        ) .. (sale.longChance and ", " .. string.format(
            L("%s in %d h"),
            planChance(sale.longChance, sale.approx),
            sale.longest
        ) or ""),
    }
    if sale.least then
        lines[2] = string.format(L("Below %s each they bring less than their materials cost."), U.money(sale.least))
    end
    return lines
end

local function thirdColumn(e)
    if F.Compat.isRetail() then
        return UI.common.pointGold(e)
    end
    return F.Crafting.breakEven(e)
end

function UI.refreshCrafting()
    local recipes = F.Crafting.profits()
    -- Keep a selected recipe across pages, but never show an old product after it disappears.
    if UI.craftSelected then
        UI.craftSelected = F.Crafting.rowByID(recipes, UI.craftSelected.id)
    end
    local unlearned = F.Crafting.unlearnedCount(recipes)
    local saved = #recipes
    local priced = recipes
    recipes = F.Crafting.listed(recipes, UI.craftSelected and UI.craftSelected.id)
    UI.craftLayout(#recipes > 0)
    local now = F.Engine.clock()
    local rows = UI.craftTable.sort(recipes, function(e, column)
        if column == 6 then
            return F.Crafting.canMake(e, now) or -1
        end
        return ({
            recipeName(e),
            e.cost,
            thirdColumn(e) or -1,
            e.value,
            e.profit,
            0,
            e.perDay,
            craftChance(e) or -1,
            e.route,
        })[column]
    end)
    for i, r in ipairs(UI.craftTable.rows) do
        local e = rows[i]
        if e then
            r.recipe, r.historyID = e, e.out
            r.icon:SetTexture(icon(e.out))
            -- A recipe not learned is greyed with a mark: with the setting off it is still listed,
            -- and the player must be able to tell it apart from one that can be crafted.
            setRowText(r.name, UI.common.craftName(e, recipeName(e)))
            setRowText(r.cols[1], e.cost and U.tableMoney(e.cost) or "?")
            local upTo = thirdColumn(e)
            setRowText(r.cols[2], upTo and U.tableMoney(upTo) or "—")
            setRowText(r.cols[3], e.value and U.tableMoney(e.value) or "?")
            if e.profit then
                setRowText(r.cols[4], (e.profit < 0 and UI.C.bad or UI.C.good) .. U.tableMoney(e.profit) .. "|r")
            else
                setRowText(r.cols[4], "—")
            end
            local canMake = e.learned ~= false and F.Crafting.canMake(e, now) or nil
            setRowText(r.cols[5], canMake and tostring(canMake) or "—")
            setRowText(r.cols[6], UI.perDay(e.perDay))
            UI.showSaleChance(r, 7, craftChance(e))
            setRowText(r.cols[8], ((UI.routeLabel(e.route) or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
            r.selected:SetShown(UI.craftSelected == e)
            r:Show()
        else
            r.recipe, r.historyID = nil, nil
            r:Hide()
        end
    end
    local cost, profit, expected
    for _, e in ipairs(UI.craftTable.sorted) do
        if e.cost then
            cost = (cost or 0) + e.cost
        end
        if e.profit then
            profit = (profit or 0) + e.profit
            local saleChance = craftChance(e)
            if U.finite(saleChance) then
                local vendor = (F.AH.vendorPrice(e.out) or 0) * (e.n or 1)
                local gain = F.Market.dealExpected(e, saleChance, vendor)
                expected = (expected or 0) + gain
            end
        end
    end
    UI.craftTotals(#UI.craftTable.sorted, cost, profit, expected and math.floor(expected + 0.5))
    local shown = UI.craftSelected or rows[1]
    local id = shown and shown.out
    UI.previewMarket(
        UI.craftInsight,
        id and F.AH.keyFor(id, shown.link),
        shown and shown.exit,
        not UI.craftSelected,
        id
    )
    local empty = UI.craftTable.empty
    if #rows == 0 then
        -- Every recipe is unlearned (not merely "some recipes exist"): a learned recipe with no
        -- material price is still a row, and the reason for an empty page must name the real one.
        local hiddenAll = saved == 0 and unlearned > 0
        if UI.common.craftAllWait(priced) then
            UI.craftTable.explain(
                L("Every recipe of this list waits for its cooldown."),
                "Show them",
                UI.common.toggleCooldowns
            )
        elseif saved > 0 then
            UI.craftTable.explain(L("No recipe brings a profit at the prices of now."), "All recipes", function()
                UI.common.toggleProfitOnly(false)
            end)
        elseif hiddenAll then
            UI.craftTable.explain(
                L("This character has not learned any saved recipes. Click Learned recipes only to show all recipes."),
                "All recipes",
                toggleUnlearned
            )
        else
            UI.craftTable.explain(
                L("Open each profession window once to import recipes and compare material costs with sale prices.")
            )
        end
    else
        empty:Hide()
    end
    UI.craftProfit:SetShown(saved > 0)
    UI.craftProfitTick:SetChecked(F.db.settings.craftProfitOnly == true)
    UI.craftHideButton:SetShown(unlearned > 0)
    local only = F.db.settings.hideUnlearned
    UI.craftHideButton:SetText(L(only and "Learned recipes only" or "All recipes"))
    UI.theme.variant(UI.craftHideButton, only and "cell-on" or nil, true)
    UI.tip(UI.craftHideButton, nil, string.format(L("Recipes not learned: %d"), unlearned), "ANCHOR_TOP")
    local s = UI.craftSelected
    local plan, canStart, why = UI.common.craftSelection(s)
    -- With nothing selected the panel previews the first recipe, as the chart under it does.
    s = s or rows[1]
    UI.craftProducts:SetShown(UI.craftSelected ~= nil and canStart)
    if s then
        UI.craftPlanText.set(UI.craftPlanLines(s, plan))
        local gap = "   •   "
        local sale = F.Crafting.planSale(s, plan)
        UI.craftDetail.fill(
            "Materials for this craft",
            -- One line: Materials and Product are in the recipe's row above, and with them the chance was cut off.
            UI.common.rankedName(s, recipeName(s))
                .. gap
                .. L("Profit per craft")
                .. " "
                .. (s.profit and U.tableMoney(s.profit) or "—")
                .. (
                    sale
                        and gap .. L("Sale chance") .. " " .. string.format(
                            L("%s for all %d in %d h"),
                            planChance(sale.chance, sale.approx),
                            sale.qty,
                            sale.hours
                        )
                    or ""
                ),
            UI.craftMaterials(s, plan)
        )
    end
    UI.common.craftShopButton(canStart, why)
    UI.layoutCraftActions()
end

-- A recipe row's hover, in the look of Forever Flip's item tooltips: the recipe, the Forever Flip
-- header, then Materials (each with its price and where it comes from), Product (what it sells for
-- and how fast) and the profit of one craft. The figures are the row's own (F.Crafting.profits),
-- so the hover never disagrees with the table; each is said once.
local SOURCE = { auction = "auction", merchant = "merchant", estimate = "merchant, estimated", craft = "your recipe" }

function UI.craftTooltip(owner, e)
    if not GameTooltip then
        return
    end
    local tip = GameTooltip
    local function grey(s)
        return UI.C.dim .. s .. "|r"
    end
    local function section(title)
        tip:AddLine(UI.C.head .. L(title) .. "|r")
    end
    local function line(left, right, r, g, b)
        UI.tipPair(tip, left, right, r or 0.6, g or 0.6, b or 0.6)
    end
    tip:SetOwner(owner, "ANCHOR_RIGHT")
    local title = UI.common.rankedName(e, UI.classic and (e.name or ("#" .. e.id)) or recipeName(e))
    if e.learned == false then
        tip:SetText(title, 0.6, 0.6, 0.6)
    else
        tip:SetText(title, 1, 1, 1)
    end
    tip:AddLine(UI.C.gold .. (UI.classic and "ForeverFlip" or "Forever Flip") .. "|r  " .. grey(L("Crafting")))
    if e.learned == false then
        tip:AddLine("  " .. L("Not learned by this character: it cannot be crafted yet."), 1, 0.6, 0.3, true)
    end
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local ctx = F.Crafting.context()
    section("Materials")
    for _, m in ipairs(e.reagents or {}) do
        local id, qty = m[1], m[2]
        local name = UI.common.tiered(U.itemInfo(id) or ("#" .. id), id)
        local unit, source = F.Crafting.materialCost(history, id, ctx, e.out)
        local from = source and L(SOURCE[source])
        line(
            "  " .. qty .. " x " .. name .. (unit and (" " .. grey("(" .. from .. ")")) or ""),
            unit and U.money(math.floor(unit * qty + 0.5)) or UI.C.bad .. L("no price") .. "|r",
            0.85,
            0.85,
            0.85
        )
    end
    if e.missing then
        tip:AddLine(
            "  " .. L("A material of this recipe has no price yet: it needs a full scan or a merchant that sells it."),
            1,
            0.6,
            0.3,
            true
        )
    elseif e.cost then
        line("  " .. L("Materials of one craft"), U.money(e.cost))
    end
    if not e.missing then
        section("Product")
        local product = e.out and U.itemInfo(e.out)
        product = product and UI.common.tiered(product, e.out, e.link)
        line(
            "  " .. (e.n or 1) .. " x " .. (product or ("#" .. tostring(e.out))),
            e.exit and string.format(L("%s each"), U.money(e.exit)) or "",
            0.85,
            0.85,
            0.85
        )
        if e.value then
            line(
                "  "
                    .. (
                        e.route == "vendor" and L("A merchant pays")
                        or L("Sells for") .. " " .. grey("(" .. L("after the cut and the deposit") .. ")")
                    ),
                U.money(e.value)
            )
        else
            line("  " .. L("Sells for"), e.neverSold and L("no sales seen: not counted") or L("no price yet"))
        end
        if e.route ~= "vendor" then
            local warnings, news = UI.warningLines(e.key and history[e.key], F.Engine.clock())
            for _, warning in ipairs(warnings) do
                tip:AddLine("  " .. warning, 1, 0.6, 0.25, true)
            end
            if news then
                tip:AddLine("  " .. news, 0.8, 0.8, 0.8, true)
            end
            line("  " .. L("Bought a day"), e.perDay and string.format("~%.1f", e.perDay) or L("not measured yet"))
            if e.saleChance and e.hours then
                line(
                    "  "
                        .. L("Sale chance")
                        .. " "
                        .. grey("(" .. string.format(L("one craft in %d h"), e.hours) .. ")"),
                    planChance(e.saleChance, e.approx)
                )
            end
        end
        if e.profit then
            local good = e.profit >= 0
            line(
                L("Profit per craft"),
                UI.signed(e.profit),
                good and 0.25 or 1,
                good and 1 or 0.38,
                good and 0.25 or 0.38
            )
        end
        local ranks, held = rankLines(e)
        if ranks then
            section("Ranks")
            for _, one in ipairs(ranks) do
                local shade = one[3] and 1 or 0.7
                line("  " .. one[1], one[2], shade, shade, shade)
            end
        end
        if ranks and held then
            tip:AddLine("  " .. held, 0.8, 0.8, 0.8, true)
        end
    end
    tip:AddLine(
        grey(L("Material prices: the cheapest of the auction house, a merchant and your own recipes.")),
        1,
        1,
        1,
        true
    )
    UI.tipShow(tip)
end

-- The plan of the selected recipe (F.Crafting.plan), in the lines under the table: how many crafts
-- and what stopped there, each material to buy with its price limit, and the profit.
local PLAN_LIMIT = {
    sales = "a day of its sales",
    stock = "you already hold a day of its sales",
    no_sales = "the product hardly sells",
    unknown_sales = "its sales are not measured yet: one craft to try",
    price = "the next craft would not pay at the next lots' prices",
    concentration = "the concentration you have now",
    no_profit = "it does not pay even with the cheapest materials",
    supply = "no more material is listed",
    money = "the money on hand",
    max = "the most one plan makes",
    selected = "selected number of crafts",
}
-- The rows of the materials panel: what the plan of `s` takes, or the crafts asked for when no number of them
-- pays. A material the player makes is followed by what it is made of, because that is what has to be bought.
function UI.craftMaterials(s, plan)
    local crafts = UI.craftSelected == s and requestedCrafts(s) or 1
    if (not plan or plan.crafts == 0) and crafts <= F.Crafting.PLAN_MAX then
        local forced = F.Crafting.plan(s.id, s, crafts, { anySales = true, force = true })
        plan = forced and forced.crafts == crafts and forced or nil
    end
    local rows = {}
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local ctx = F.Crafting.context()
    local function each(id)
        return (F.Crafting.materialCost(history, id, ctx, s.out))
    end
    if plan and plan.crafts > 0 then
        for _, mat in ipairs(plan.all) do
            if (mat.needed or 0) > 0 then
                rows[#rows + 1] = {
                    id = mat.id,
                    name = UI.common.tiered(U.itemInfo(mat.id) or mat.name or ("#" .. mat.id), mat.id),
                    have = mat.held,
                    need = mat.needed,
                    buy = mat.buy,
                    make = mat.make > 0 and mat.make or nil,
                    each = mat.buy > 0 and mat.spend and mat.spend / mat.buy or each(mat.id),
                    cost = mat.spend,
                }
            end
        end
        return rows
    end
    for _, m in ipairs(s.reagents or {}) do
        local id, need = m[1], m[2] * crafts
        local have, unit = F.Levelling.have(id), each(id)
        local buy = math.max(0, need - have)
        rows[#rows + 1] = {
            id = id,
            name = UI.common.tiered(U.itemInfo(id) or ("#" .. id), id),
            have = have,
            need = need,
            buy = buy,
            each = unit,
            cost = unit and unit * buy,
        }
    end
    return rows
end

function UI.craftPlanLines(s, plan)
    local lines = {}
    if s.learned == false then
        lines[#lines + 1] = UI.C.warn .. L("Not learned by this character: it cannot be crafted yet.") .. "|r"
    end
    if plan then
        local reason = L(PLAN_LIMIT[plan.limit] or plan.limit)
        lines[#lines + 1] = gold("Plan")
            .. "  "
            .. string.format(L("%d crafts"), plan.crafts)
            .. (plan.output and string.format(L("  •  Output %d"), plan.output) or "")
            .. "    "
            .. (plan.crafts == 0 and UI.C.warn or UI.C.dim)
            .. reason
            .. "|r"
    elseif s.missing then
        lines[#lines + 1] = UI.C.warn
            .. L("A material of this recipe has no price yet: it needs a full scan or a merchant that sells it.")
            .. "|r"
    else
        lines[#lines + 1] = UI.C.warn
            .. L("Product price unavailable. Check the market before planning a craft.")
            .. "|r"
    end
    for _, line in ipairs(UI.common.rankPlanLines(s)) do
        lines[#lines + 1] = line
    end
    if plan and plan.crafts > 0 then
        for _, mat in ipairs(plan.all) do
            local notes = {}
            if mat.make > 0 then
                notes[#notes + 1] = string.format(L("make %d"), mat.make)
            end
            if mat.auctionMax and mat.buy > mat.merchantBuy then
                notes[#notes + 1] = string.format(L("buy at up to %s each"), U.money(mat.auctionMax))
            end
            if mat.merchantBuy and mat.merchantBuy > 0 then
                notes[#notes + 1] =
                    string.format(L("%d from a merchant at %s each"), mat.merchantBuy, U.money(mat.merchantUnit))
            end
            if mat.guessed then
                notes[#notes + 1] = L("merchant price estimated")
            end
            if mat.buy > 0 and mat.maxPrice and mat.estimated then
                notes[#notes + 1] = L("usual price: no lots read")
            end
            if #notes > 0 then
                lines[#lines + 1] = UI.C.head
                    .. UI.common.tiered(U.itemInfo(mat.id) or mat.name or ("#" .. mat.id), mat.id)
                    .. "|r  "
                    .. table.concat(notes, ", ")
            end
        end
        lines[#lines + 1] = gold("Profit")
            .. " "
            .. string.format(
                L("about %s for %d crafts, %s to spend"),
                UI.signed(plan.profit),
                plan.crafts,
                U.money(plan.spend)
            )
        for _, line in ipairs(UI.common.planSaleLines(s, plan)) do
            lines[#lines + 1] = line
        end
    end
    local sale = UI.saleLine(s.key or F.AH.keyFor(s.out), s.out)
    if sale then
        lines[#lines + 1] = sale
    end
    return lines
end

-- Profession book
-- A button under the profession book disenchants what was bought on the Disenchant page
-- (Disenchant.queue), one item a click: a spell needs a click of the player's own for each cast.
-- It is a secure button of ours casting Disenchant with the item as its target (target-bag and
-- target-slot), set for the next item before each click, out of combat only. The game's targeting
-- uses the item only while the spell waits for one, so a cast that fails never equips the item.
-- Nothing of the book is called or changed: the button is only placed under it.
local function inCombat()
    return InCombatLockdown and InCombatLockdown() or false
end

function UI.updateDisenchantButton()
    local b = UI.deButton
    if not b then
        return 0
    end
    local n = #F.Disenchant.queue()
    local full = n > 0 and F.Compat.freeReagentSlots() == 0
    UI.common.setRowText(b, full and L("The bags are full.") or string.format(L("Disenchant bought (%d)"), n))
    if not inCombat() then
        if F.Disenchant.canDisenchant() then
            b:Show()
        else
            b:Hide()
        end
    end
    return n
end

-- One bag change can report several item locks, prices and slots. Read the
-- bags once after the events, then sleep until the next change. PreClick
-- still checks the exact target in the player's click.
function UI.common.watchDisenchant(book)
    local watch = CreateFrame("Frame", nil, book)
    UI.deWatch = watch
    local function redraw()
        watch:SetScript("OnUpdate", nil)
        if watch:IsVisible() then
            UI.updateDisenchantButton()
        end
    end
    local function wake()
        if not watch:GetScript("OnUpdate") then
            watch:SetScript("OnUpdate", redraw)
        end
    end
    local function open()
        for _, event in ipairs({
            "BAG_UPDATE_DELAYED",
            "ITEM_LOCK_CHANGED",
            "GET_ITEM_INFO_RECEIVED",
            "PLAYER_REGEN_ENABLED",
            "SPELLS_CHANGED",
        }) do
            pcall(watch.RegisterEvent, watch, event)
        end
        redraw()
    end
    watch:SetScript("OnShow", open)
    watch:SetScript("OnEvent", wake)
    watch:SetScript("OnHide", function()
        watch:UnregisterAllEvents()
        watch:SetScript("OnUpdate", nil)
    end)
    if watch:IsVisible() then
        open()
    end
end

-- Sets the button's cast for `item`, or else for the first item of the queue; none when it is empty, a cast or loot window
-- is still running (that click would be lost on a busy cast) or the materials have no room.
function UI.aimDisenchant(b, item)
    if inCombat() then
        return nil
    end
    local busy = (UnitCastingInfo and UnitCastingInfo("player")) or (GetNumLootItems and (GetNumLootItems() or 0) > 0)
    local nextItem = not busy
            and F.Disenchant.canDisenchant()
            and F.Compat.freeReagentSlots() > 0
            and (item or F.Disenchant.queue()[1])
        or nil
    if nextItem then
        F.Disenchant.aimed = { id = nextItem.id, at = F.Engine.clock() }
        b:SetAttribute("type", "spell")
        b:SetAttribute("spell", F.Disenchant.SPELL)
        b:SetAttribute("target-bag", nextItem.bag)
        b:SetAttribute("target-slot", nextItem.slot)
    else
        b:SetAttribute("type", nil)
        b:SetAttribute("target-bag", nil)
        b:SetAttribute("target-slot", nil)
    end
    return nextItem
end

-- Only a secure button may cast, and one inside a window keeps that window from closing in a fight. So
-- one waits apart and lies over a Disenchant button while the pointer is on it, never in combat.
-- `b.toDisenchant`: the piece in the bags, { bag, slot, id, link, disenchant, price }.
local function dropShield()
    local s = UI.disenchantShield
    if s and rawget(s, "over") and not inCombat() then
        s.over = nil
        s:Hide()
        s:ClearAllPoints()
    end
end

local function buildShield()
    local s = CreateFrame("Button", "ForeverFlipDisenchantGear", UIParent, "SecureActionButtonTemplate")
    s:SetFrameStrata("FULLSCREEN_DIALOG") -- above whichever window the button is in
    s:RegisterForClicks("AnyUp", "AnyDown") -- both, as the profession book's button (below)
    s:SetScript("PreClick", function(self)
        F.Engine.input()
        local item = rawget(self, "over") and rawget(self.over, "toDisenchant")
        local info = item and F.Compat.bagItem(item.bag, item.slot)
        if info and info.hyperlink == item.link then
            UI.aimDisenchant(self, item)
        elseif not inCombat() then
            self:SetAttribute("type", nil)
        end
    end)
    s:SetScript("OnEnter", function(self)
        local item = rawget(self, "over") and rawget(self.over, "toDisenchant")
        if not item or not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L("Disenchant"), 1, 0.82, 0)
        GameTooltip:AddLine(
            string.format(
                L("Materials worth about %s, against %s from this merchant. The piece is destroyed."),
                U.money(item.disenchant),
                U.money(item.price)
            ),
            1,
            1,
            1,
            true
        )
        UI.tipShow(GameTooltip)
    end)
    s:SetScript("OnLeave", function(self)
        if GameTooltip and GameTooltip:IsOwned(self) then
            GameTooltip:Hide()
        end
        dropShield()
    end)
    s:RegisterEvent("PLAYER_REGEN_DISABLED")
    s:SetScript("OnEvent", dropShield)
    UI.disenchantShield = s
    return s
end

function UI.common.disenchantOnHover(b)
    b:HookScript("OnEnter", function(self)
        if not rawget(self, "toDisenchant") or inCombat() then
            return
        end
        local s = UI.disenchantShield or buildShield()
        s.over = self
        s:SetAllPoints(self)
        s:Show()
    end)
    b:HookScript("OnHide", dropShield)
end

function UI.professionBook()
    local book = ProfessionsBookFrame
    if UI.deButton or not book or inCombat() then
        return
    end
    local ok, b = pcall(
        CreateFrame,
        "Button",
        "ForeverFlipDisenchantButton",
        book,
        "SecureActionButtonTemplate, UIPanelButtonTemplate"
    )
    if not ok or not b then
        return
    end
    UI.deButton = b
    b:SetSize(190, 22)
    b:SetPoint("TOPRIGHT", book, "BOTTOMRIGHT", -8, -2)
    UI.skin("button", b, nil, "Disenchant")
    if b.RegisterForClicks then
        -- Both: the secure click acts on the press when ActionButtonUseKeyDown is on (the
        -- default) and on the release when it is off. Registered for the release only, a click
        -- with the default setting did nothing.
        b:RegisterForClicks("AnyUp", "AnyDown")
    end
    b:SetScript("PreClick", function(self)
        F.Engine.input()
        UI.aimDisenchant(self)
    end)
    b:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Forever Flip", 1, 0.82, 0)
        GameTooltip:AddLine(
            L("Disenchants the items bought on the Disenchant page, one a click, while they are in your bags."),
            1,
            1,
            1,
            true
        )
        local first = F.Disenchant.queue()[1]
        if first then
            GameTooltip:AddLine(string.format(L("Next: %s"), first.link or U.itemInfo(first.id) or "?"), 1, 1, 1)
        end
        UI.tipShow(GameTooltip)
    end)
    b:SetScript("OnLeave", function(self)
        if GameTooltip and GameTooltip:IsOwned(self) then
            GameTooltip:Hide()
        end
    end)
    UI.common.watchDisenchant(book)
end
