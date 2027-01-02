-- Forever Flip window: the Levelling page (Professions), the route of F.Levelling and what to buy
-- for it. The plan is worked out when asked and kept: it does not change under the player while
-- they buy and craft.
local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local button = S.button
local table_ = S.table_
local text = S.text
local icon = S.icon

local setRowText = UI.common.setRowText

local ROWS = 14
local ROUTE_LABELS = { cheapest = "Cheapest", balanced = "Balanced", fastest = "Fastest" }

local function spellName(spell, r)
    return F.Compat.spellName(spell) or r and r.item > 0 and U.itemInfo(r.item) or string.format(L("Recipe %d"), spell)
end

local function itemName(id)
    return U.itemInfo(id) or string.format(L("Item %d"), id)
end

local state = { line = nil, route = "cheapest", view = "route" }
UI.levelling = state

function UI.common.switchLevelView()
    local level = UI.levelling
    local previous = level.view
    level.view = previous == "route" and "buy" or "route"
    level.step, level.material = nil, nil
    UI.refresh()
    if previous ~= level.view then
        UI.common.transition(UI.frame, "tab", level.view == "buy" and level.buyFrame or level.routeFrame)
    end
end

local function firstLine()
    for _, line in ipairs(F.Levelling.LINES) do
        if F.Levelling.skillOf(line) then
            return line
        end
    end
    return F.Levelling.LINES[1]
end

local function resetPlan()
    state.plan, state.step, state.material = nil, nil, nil
    UI.levelTable.offset, UI.levelBuyTable.offset = 0, 0
end

function UI.planLevelling()
    local from = tonumber(UI.levelFrom:GetText())
    local to = tonumber(UI.levelTo:GetText()) or F.Levelling.MAX_SKILL
    to = math.max(2, math.min(F.Levelling.MAX_SKILL, math.floor(to)))
    from = from and math.max(1, math.min(to - 1, math.floor(from))) or nil
    resetPlan()
    from = from or math.max(1, math.min(to - 1, F.Levelling.skillOf(state.line) or 1))
    UI.levelFrom:SetText(tostring(from))
    UI.levelTo:SetText(tostring(to))
    state.plan = F.Levelling.want(F.Levelling.now(state.line, from, to, state.route))
    UI.refresh()
end

local function choose(line)
    resetPlan()
    state.line = line
    UI.levelFrom:SetText(tostring(F.Levelling.skillOf(line) or 1))
end

function UI.common.buyLevelMaterials()
    if UI.materialRun and UI.materialRun.owner == "level" then
        UI.materialRunStep("level")
        return
    end
    local plan = UI.levelling.plan
    if not plan then
        return
    end
    local needs = {}
    for _, row in ipairs(F.Levelling.shopping(plan, F.Levelling.have, F.Levelling.price)) do
        if row.buy > 0 then
            needs[row.item] = row.buy
        end
    end
    local professionName = L(F.Levelling.NAMES[state.line] or state.line or "Levelling")
    UI.common.reviewNeeds("level", needs, {
        title = string.format(L("Buy materials for %s"), professionName),
        subtitle = string.format(L("Skill %d–%d"), plan.from, plan.to),
        product = plan.to,
    })
end

function UI.createLevelling(p)
    state.insight = UI.buildInsight(p)
    state.routeFrame = UI.pageList(p, 0, true, UI.PAGE_FOOT)
    state.buyFrame = UI.pageList(p, 0, true, UI.PAGE_FOOT)
    UI.levelTable = table_(
        state.routeFrame,
        {
            { "Name" },
            { "Skill", 81.1 },
            { "Crafts", 77.1, nil, "On average, and how many to be ready for so it is enough 49 times in 50." },
            { "Each", 105.1, nil, "Materials of one craft at today's prices.", money = true },
            { "To learn", 118.1 },
            {
                "Product",
                105.1,
                nil,
                "What the products of one craft bring on the auction house after its cut and the deposit. Compare it with Each.",
                money = true,
            },
            { "Est./day", 94.4, nil, "Units a day of the product sold on the auction house." },
            {
                "Sale chance",
                124.5,
                nil,
                "The chance that everything this step makes sells at today's price in the listing time Selling picks.",
            },
        },
        ROWS,
        function(row)
            UI.checkProduct(row.historyID)
            if state.step == row.step then
                state.step = nil
            else
                state.step = row.step
            end
            UI.refresh()
        end,
        function() end,
        UI.CRAFT_SIZE
    )
    UI.addChanceBars(UI.levelTable, 7)
    UI.levelBuyTable = table_(
        state.buyFrame,
        {
            { "Material" },
            { "Have", 98 },
            { "Need", 98 },
            { "Buy", 83.7 },
            { "Each", 158, money = true },
            { "Cost", 172.4, money = true },
        },
        ROWS,
        function(row)
            UI.checkProduct(row.item)
            if state.material == row.item then
                state.material = nil
            else
                state.material = row.item
            end
            UI.refresh()
        end,
        nil,
        UI.CRAFT_SIZE
    )
    -- The route and the materials are two views of one plan, so both carry its figures.
    local figures = {
        { "Materials", "Cost", "Training", "Vendor return" },
        { [2] = "purchase cost", [3] = "training costs", [4] = "vendor prices" },
    }
    local route = UI.strategySummary(state.routeFrame, { UI.levelTable }, figures[1], figures[2], 1)
    local buy = UI.strategySummary(state.buyFrame, { UI.levelBuyTable }, figures[1], figures[2], 1)
    state.tiles, state.feet = route.tiles, { route.bar, buy.bar }
    function state.summary(...)
        route(...)
        buy(...)
    end
    local bar = UI.actionBar(p)
    bar.inset, bar.space = 9.7, 7
    bar.text:Hide()
    state.detail = UI.materialPanel(p)
    state.layout = UI.strategyLayout(p, { state.routeFrame, state.buyFrame }, state.detail)
    -- What to plan, between the page's two buttons.
    local controls = CreateFrame("Frame", nil, bar)
    controls:SetHeight(UI.PAGE_ROW)
    UI.levelProfession = UI.selectField(controls, 101.8, function()
        local items = {}
        for i, line in ipairs(F.Levelling.LINES) do
            items[i] = { L(F.Levelling.NAMES[line]), line }
        end
        return items, state.line
    end, function(line)
        choose(line)
        UI.refresh()
    end)
    UI.levelRoute = UI.selectField(controls, 101.8, function()
        local items = {}
        for i, name in ipairs(F.Levelling.ROUTES) do
            items[i] = { L(ROUTE_LABELS[name]), name }
        end
        return items, state.route
    end, function(name)
        state.route = name
        resetPlan()
        UI.refresh()
    end)
    UI.tip(UI.levelProfession, nil, "Profession", "ANCHOR_TOP")
    UI.tip(UI.levelRoute, nil, "Route", "ANCHOR_TOP")
    UI.levelPlan = UI.barButton(button(controls, "Plan", 87, UI.planLevelling))
    UI.tip(
        UI.levelPlan,
        nil,
        "Choose a target skill level. Plan uses the latest prices and the materials in your bags.",
        "ANCHOR_TOP"
    )
    local function field(caption)
        local label = text(controls, "GameFontHighlightSmall")
        label:SetFontObject(UI.theme.text("ForeverFlipBarLabel", 11.4, UI.theme.rgb.muted))
        label:SetText(L(caption))
        local box = UI.fieldBox(controls, 54.4, 3)
        box.label = label
        box:HookScript("OnTextChanged", function(_, user)
            if user and state.plan then
                resetPlan()
                UI.refresh()
            end
        end)
        return box
    end
    -- The plan starts at the character's own skill. A profession they do not have has no skill to
    -- start from, so its first level is asked for too.
    UI.levelFrom, UI.levelTo = field("From"), field("Target")
    UI.levelTo:SetText(tostring(F.Levelling.MAX_SKILL))
    UI.levelView = UI.barButton(button(bar, "Materials", 87, UI.common.switchLevelView))
    UI.levelShop = UI.barButton(button(bar, "Buy materials", 118, UI.common.buyLevelMaterials), true)
    -- While a run buys, Stop buying takes the place of Plan.
    UI.levelStop = UI.barButton(button(controls, "Stop buying", 87, UI.stopMaterialRun))
    UI.levelStop:Hide()

    -- The controls stand in the middle of the room between the two buttons.
    local function placeControls()
        UI.levelFrom:SetShown(F.Levelling.skillOf(state.line) == nil)
        UI.levelFrom.label:SetShown(UI.levelFrom:IsShown())
        UI.barButtons(bar, { UI.levelView }, { UI.levelShop })
        local x = 0
        local function add(widget, gap)
            widget:ClearAllPoints()
            widget:SetPoint("LEFT", controls, "LEFT", x, 0)
            x = x + (tonumber((widget:GetWidth())) or 0) + gap
        end
        add(UI.levelProfession, 7)
        add(UI.levelRoute, 7)
        for _, box in ipairs({ UI.levelFrom, UI.levelTo }) do
            if box:IsShown() then
                box.label:ClearAllPoints()
                box.label:SetPoint("LEFT", controls, "LEFT", x, UI.theme.TEXT_LIFT)
                x = x + math.ceil(UI.textWidth(box.label, box.label:GetText() or "")) + 6.1
                add(box, 7)
            end
        end
        add(UI.levelStop:IsShown() and UI.levelStop or UI.levelPlan, 0)
        controls:SetWidth(x)
        controls:ClearAllPoints()
        local left = tonumber((UI.levelView:GetWidth())) or 87
        local right = tonumber((UI.levelShop:GetWidth())) or 118
        controls:SetPoint("CENTER", bar, "CENTER", (left - right) / 2, 0)
    end
    state.placeControls = placeControls
end

local function stepName(s)
    if s.kind == "rank" then
        local rank = s.rank
        local how = rank.how == "book" and L("from a book")
            or rank.how == "quest" and L("from a quest")
            or L("at the trainer")
        local line = string.format(L("Skill cap %d: %s rank"), rank.cap, L(rank.name)) .. ", " .. how
        if s.levelShort then
            line = line .. ", " .. string.format(L("needs level %d"), rank.level)
        end
        return line
    end
    return spellName(s.spell, s.recipe)
end

local function learnText(s)
    if s.kind == "rank" then
        return s.cost > 0 and U.tableMoney(s.cost) or "—"
    end
    if not s.learn then
        return L("Known")
    end
    local cost = s.learn.cost and U.tableMoney(s.learn.cost) or L("no price")
    return L(s.learn.pattern and "Recipe" or "Trainer") .. "  " .. cost
end

local function metric(label, value)
    return UI.C.dim .. L(label) .. "|r  " .. value
end

local function price(value)
    return value and U.money(math.floor(value)) or UI.C.warn .. L("no price") .. "|r"
end

local GAP = "   •   "
local function skillRange(s)
    return s.kind == "rank" and tostring(s.from) or s.from .. " – " .. s.to
end

-- The whole plan in words: the hover of the panel's head line.
local function overview(plan, rows, materials, total, need, missing, short)
    local lines = {
        UI.C.gold .. L(F.Levelling.NAMES[state.line]) .. "|r    " .. plan.from .. " – " .. plan.to .. "    " .. L(
            ROUTE_LABELS[state.route]
        ),
        metric("Materials", price(materials)) .. "      " .. metric("Recipes", price(plan.patternCost)),
        metric("Training", price(plan.training))
            .. "      "
            .. metric("Vendor return", price(plan.vendorBack))
            .. "      "
            .. metric("Net cost", price(total)),
    }
    local warning
    if plan.gap then
        warning = string.format(L("No recipe gives points past %d."), plan.gap)
        lines[#lines + 1] = UI.C.warn .. warning .. "|r"
    end
    if F.Levelling.GATHERED[state.line] then
        lines[#lines + 1] = L("Mining ore raises the skill too, so you may need fewer bars.")
    end
    if missing or plan.unknownTraining then
        warning = L("The estimate excludes missing material and training prices.")
        lines[#lines + 1] = UI.C.warn .. warning .. "|r"
    end
    if short > 0 then
        warning = L("The last scan found too few units of the materials shown in red.")
        lines[#lines + 1] = UI.C.bad .. warning .. "|r"
    end
    if need == 0 and #rows > 0 then
        warning = L("You already have all the required materials.")
        lines[#lines + 1] = UI.C.good .. warning .. "|r"
    end
    return lines, warning
end

-- A material of the whole plan: the recipes that use it.
local function showMaterial(row, plan)
    local uses, reserve = {}, row.need
    for _, step in ipairs(plan.steps) do
        for _, reagent in ipairs(step.materials or {}) do
            if reagent[1] == row.item then
                local count = reagent[2]
                reserve = reserve - count
                uses[#uses + 1] = {
                    id = step.recipe.item,
                    name = stepName(step),
                    texture = (step.recipe.item or 0) > 0 and icon(step.recipe.item) or F.Compat.spellTexture(
                        step.spell
                    ) or 136244,
                    skill = skillRange(step),
                    crafts = step.crafts,
                    need = count,
                    each = row.unit,
                    cost = row.unit and row.unit * count,
                    pick = function()
                        state.view, state.step, state.material = "route", step, nil
                        UI.refresh()
                    end,
                }
            end
        end
    end
    -- What the plan adds so the material is enough 49 times in 50: without it the lines fall short of Need.
    if reserve > 0 then
        uses[#uses + 1] = {
            name = L("Reserve for unlucky crafts"),
            texture = icon(row.item),
            skill = "",
            crafts = "",
            need = reserve,
            each = row.unit,
            cost = row.unit and row.unit * reserve,
        }
    end
    state.detail.fillUses(
        itemName(row.item)
            .. GAP
            .. L("Need")
            .. " "
            .. row.need
            .. GAP
            .. L("Buy")
            .. " "
            .. row.buy
            .. GAP
            .. L("Cost")
            .. " "
            .. (row.cost and U.tableMoney(math.floor(row.cost)) or row.buy == 0 and "—" or L("no price")),
        uses,
        row.item
    )
    local lines = {}
    if row.listed then
        lines[1] = UI.C.bad
            .. string.format(L("Last scan found %d units. You still need %d more."), row.listed, row.buy - row.listed)
            .. "|r"
    end
    if row.buy > 0 and row.unit then
        lines[#lines + 1] = L("Buy materials checks the missing supplies for the entire plan.")
    end
    lines[#lines + 1] = UI.saleLine(F.AH.keyFor(row.item), row.item)
    return lines
end

-- What one step of the plan takes. Returns the first material, whose prices the chart shows. The steps before
-- it use up what the bags hold first: each step showed all of it, so two of them could both need nothing.
local function showStep(step, byItem, steps)
    local rows, lines, first = {}, {}, nil
    local before = {}
    for _, earlier in ipairs(steps) do
        if earlier == step then
            break
        end
        for _, reagent in ipairs(earlier.materials or {}) do
            before[reagent[1]] = (before[reagent[1]] or 0) + reagent[2]
        end
    end
    if step.kind == "rank" then
        state.detail.fill(
            "Training for this step",
            L(step.rank.name) .. GAP .. L("Training") .. " " .. price(step.cost),
            rows,
            stepName(step)
        )
        return step.rank.item, lines
    end
    for _, reagent in ipairs(step.materials) do
        local item, count = reagent[1], reagent[2]
        first = first or item
        local row = byItem[item]
        local have, unit = math.max(0, (row and row.have or 0) - (before[item] or 0)), row and row.unit
        local buy = math.max(0, count - have)
        rows[#rows + 1] = {
            id = item,
            name = itemName(item),
            have = have,
            need = count,
            buy = buy,
            each = unit,
            cost = unit and unit * buy,
            short = row and row.listed ~= nil,
        }
    end
    state.detail.fill(
        "Materials for this step",
        stepName(step)
            .. GAP
            .. L("Skill")
            .. " "
            .. skillRange(step)
            .. GAP
            .. L("Crafts")
            .. " "
            .. step.crafts
            .. GAP
            .. L("Each")
            .. " "
            .. (step.costPerCraft and U.tableMoney(math.floor(step.costPerCraft)) or L("no price")),
        rows
    )
    if step.learn then
        lines[#lines + 1] = metric("To learn", learnText(step))
            .. (step.learn.name and "  (" .. step.learn.name .. ")" or "")
    end
    if step.safe > step.crafts then
        lines[#lines + 1] = string.format(L("Allow for up to %d crafts to cover most unlucky runs."), step.safe)
    end
    lines[#lines + 1] = UI.saleLine(F.AH.keyFor(step.recipe.item), step.recipe.item)
    return first, lines
end

local MATERIAL_FIELDS = { "item", "have", "need", "buy", "unit", "cost" }

local function materialValue(row, col)
    if col == 1 then
        return itemName(row.item)
    end
    return row[MATERIAL_FIELDS[col]]
end

local function fill(t, shown, draw)
    for i, r in ipairs(t.rows) do
        local e = shown[i]
        if e then
            draw(r, e)
            r:Show()
        else
            r.step, r.item, r.historyID = nil, nil, nil
            r:Hide()
        end
    end
end

-- What a step's product brings on the auction house at its sell price (Deals.sellPriceOf): `value` of one craft after
-- the cut and the deposit, as Crafting's Product, Est./day, and the Sale chance of all the step makes. One unit was
-- judged before, so a step of 60 bars had the chance of one. nil for what has no price there.
local function productSale(step)
    local id, makes = step.recipe.item, math.max(1, step.recipe.makes or 1)
    local key = F.AH.keyFor(id)
    if not key then
        return nil
    end
    local sellPrice, h = F.Deals.sellPriceOf(key)
    if not U.finite(sellPrice) or sellPrice <= 0 then
        return nil
    end
    local now = F.Engine.clock()
    local units = makes * math.max(1, step.crafts or 1)
    local sale = F.Deals.rateOf(key, h, sellPrice, now, units)
    local d = F.Market.duration(key, units, sellPrice)
    local saleChance, approx = F.Deals.saleChanceOf(key, sellPrice, units, now, nil, F.Compat.auctionHours(d))
    local item = U.parseKey(key)
    return {
        value = F.Market.net(sellPrice, makes) - F.Market.postDeposit(id, item and item.kind, makes, d),
        perDay = sale.known and sale.perDay or nil,
        saleChance = saleChance,
        approx = approx,
    }
end

function UI.refreshLevelling()
    if not state.line then
        choose(firstLine())
    end
    local plan = state.plan
    if not plan then
        state.view = "route"
    end
    state.layout(plan)
    UI.levelProfession.show()
    UI.levelRoute.show()
    UI.levelView:SetText(state.view == "route" and L("Materials") or L("Route"))
    state.routeFrame:SetShown(state.view == "route")
    state.buyFrame:SetShown(state.view == "buy")
    local rows, total, byItem = {}, 0, {}
    if plan then
        rows, total, byItem = F.Levelling.shopping(plan, F.Levelling.have, F.Levelling.price, F.Levelling.listed)
    end
    local materials, need, short, missing, canShop = 0, 0, 0, false, false
    local current
    for _, row in ipairs(rows) do
        if row.item == state.material then
            current = row
        end
        if row.buy > 0 then
            materials = materials + (row.cost or 0)
            need = need + row.buy
            short = short + (row.listed and 1 or 0)
            missing = missing or not row.unit
            if row.unit and not canShop then
                local kind = F.AH.kindOf(row.item)
                canShop = kind ~= nil and kind ~= "gear"
            end
        end
    end
    UI.levelView:SetEnabled(#rows > 0)
    local why = not plan and "Choose a skill range first."
        or need == 0 and "Nothing to buy: your bags already hold every material of this plan."
        or missing and "A material of this plan has no auction price yet."
        or nil
    local running = UI.common.materialButton("level", UI.levelShop, UI.levelStop, canShop, why)
    UI.levelPlan:SetShown(not running)
    state.placeControls()
    state.summary(
        state.view == "route" and plan and #plan.steps or #rows,
        plan and total,
        plan and plan.training,
        plan and plan.vendorBack
    )
    local id, unit
    local preview = true
    if plan then
        local lines, warning = overview(plan, rows, materials, total, need, missing, short)
        for _, foot in ipairs(state.feet) do
            foot.note:SetText(warning and UI.C.warn .. warning .. "|r" or "")
        end
        local step = state.step
        if state.view == "route" and not step then
            -- With nothing selected the panel previews the first recipe of the plan.
            for _, s in ipairs(plan.steps) do
                step = step or s.kind ~= "rank" and s or nil
            end
            step = step or plan.steps[1]
        end
        local more = {}
        if state.view == "buy" and (current or rows[1]) then
            local row = current or rows[1]
            id, unit, preview = row.item, row.unit, current == nil
            more = showMaterial(row, plan)
        elseif step then
            id, more = showStep(step, byItem, plan.steps)
            unit, preview = id and byItem[id] and byItem[id].unit, state.step == nil
        else
            state.detail.fill("Materials for this step", "", {}, L("No recipe gives points past this skill."))
        end
        for _, line in ipairs(more) do
            table.insert(lines, 1, line)
        end
        state.detail.lines.set(lines)
    end
    UI.previewMarket(state.insight, id and F.AH.keyFor(id), unit, preview, id)
    if state.view == "route" then
        UI.levelTable.sorted = plan and plan.steps or {}
        fill(UI.levelTable, UI.levelTable.window(UI.levelTable.sorted), function(r, s)
            r.step, r.historyID = s, s.recipe and s.recipe.item
            r.selected:SetShown(s == state.step)
            local texture = s.recipe and (s.recipe.item > 0 and icon(s.recipe.item) or F.Compat.spellTexture(s.spell))
            r.icon:SetTexture(texture or (s.kind == "rank" and 133739 or 136244))
            setRowText(r.name, stepName(s))
            setRowText(r.cols[1], skillRange(s))
            setRowText(
                r.cols[2],
                s.kind == "rank" and "" or s.safe > s.crafts and s.crafts .. " (" .. s.safe .. ")" or tostring(s.crafts)
            )
            setRowText(
                r.cols[3],
                s.costPerCraft and U.tableMoney(math.floor(s.costPerCraft)) or s.kind == "rank" and "" or "?"
            )
            setRowText(r.cols[4], learnText(s))
            local sale = s.kind ~= "rank" and s.recipe and s.recipe.item and s.recipe.item > 0 and productSale(s)
            setRowText(r.cols[5], sale and U.tableMoney(sale.value) or "—")
            setRowText(r.cols[6], UI.perDay(sale and sale.perDay))
            UI.showSaleChance(r, 7, sale and sale.saleChance, sale and sale.approx)
        end)
    else
        fill(UI.levelBuyTable, UI.levelBuyTable.sort(rows, materialValue), function(r, e)
            r.item, r.historyID = e.item, e.item
            r.selected:SetShown(e == current)
            r.icon:SetTexture(icon(e.item))
            setRowText(r.name, itemName(e.item))
            setRowText(r.cols[1], e.have)
            setRowText(r.cols[2], e.need)
            setRowText(r.cols[3], e.listed and UI.C.bad .. e.buy .. "|r" or tostring(e.buy))
            setRowText(r.cols[4], e.unit and U.tableMoney(math.floor(e.unit)) or "?")
            setRowText(r.cols[5], e.cost and U.tableMoney(math.floor(e.cost)) or e.buy == 0 and "—" or "?")
        end)
    end
    local empty = UI.levelTable.empty
    if not plan then
        local scan, go
        if not F.Scan.last then
            scan, go = UI.scanStep(true)
        end
        UI.levelTable.explain(
            L(
                "Scan the auction house, choose a profession and set your target. Click Plan to see recipes, training and materials."
            ),
            scan,
            go
        )
    elseif #plan.steps == 0 then
        UI.levelTable.explain(string.format(L("No recipe gives points past %d."), plan.to))
    else
        empty:Hide()
    end
end

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.firstLine = firstLine
UI.common.stepName = stepName
