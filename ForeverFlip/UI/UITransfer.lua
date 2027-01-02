-- Forever Flip window: the Between houses page (F.Transfer), the trip from the faction's auction
-- house to the neutral one and back.
local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local button = S.button
local table_ = S.table_
local icon = S.icon

local SIDE_NAMES = { Alliance = "Alliance AH", Horde = "Horde AH", Neutral = "Neutral AH" }

-- Each house in its faction's colour, as the header's house mark (UIStatus).
local SIDE_COLORS = { Alliance = "6F9BFF", Horde = "F0625A", Neutral = "E0BE5C" }

local function houseOf(scope)
    local side = scope and scope:match("%-(%a+)$")
    if not side then
        return "?"
    end
    local name = L(SIDE_NAMES[side] or side)
    local color = SIDE_COLORS[side]
    return color and ("|cff" .. color .. name .. "|r") or name
end

-- Between houses
local ROWS = 11
local state = { direction = "out" }
UI.transferState = state

function UI.createTransfer(p)
    state.insight = UI.buildInsight(p)
    local area = UI.pageList(p, 0, true, UI.PAGE_FOOT)
    state.area = area
    state.table = table_(
        area,
        {
            { "Name" },
            { "Qty", 60, nil, "How many to take; under way, bought of how many." },
            {
                "Buy up to",
                108,
                nil,
                F.Transfer.maxTip,
                money = true,
            },
            { "Sells there", 115, nil, "The usual price at the house you sell in.", money = true },
            { "Profit", 122, money = true },
            {
                "Est./day",
                86,
                nil,
                "Units a day sold at the house you sell in, at its price there; from the site while that house has no sales of its own.",
            },
            {
                "Sale chance",
                118,
                nil,
                "The chance of selling the whole batch at the destination auction house in one listing of the maximum duration.",
            },
            { "Status", 88, nil, "How old the buying price is. On a trip, what is left to buy." },
        },
        ROWS,
        function(row)
            state.selected = row.key
            UI.refresh()
        end,
        nil,
        UI.PAGE_SIZE
    )
    UI.addChanceBars(state.table, 6)

    state.summary = UI.strategySummary(area, { state.table }, { "Deals", "Cost", "Profit", "Sells there" }, {
        [2] = "purchase cost",
        [3] = "after fees",
        [4] = "at the selling house",
    }, 3)

    local bar = UI.actionBar(p)
    state.bar = bar
    state.houses = button(bar, "Houses", 87, function()
        UI.show("houses")
    end)
    state.history = button(bar, "Update from history", 155, UI.common.updateFromHistory)
    state.swap = button(bar, "Other direction", 150, function()
        if not F.Transfer.trip() then
            state.direction = state.direction == "out" and "back" or "out"
            state.selected = nil
            UI.refresh()
        end
    end)
    -- Every item of the trip becomes a shopping deal at the house to buy in.
    state.take = button(bar, "Add to list", 118, function()
        if F.Transfer.start(state.direction) then
            local wanted = F.Transfer.wanted()
            if wanted[1] then
                -- Stay on the trip page and check the first lot immediately.
                -- The same button becomes Buy or Confirm when the quote is
                -- ready, so taking a trip is an active purchase flow.
                state.purchase = wanted[1]
                F.Trade.checkSelection(state.purchase)
            end
            UI.refresh()
        end
    end)
    state.check = button(bar, "Check prices", 130, function()
        if state.purchase then
            local key, T = state.purchase, F.Trade
            local op = T.op
            if op and T.matchesQuote(key, "shop") and op.state == "quoted" then
                T.confirmClick()
            else
                local d = F.Deals.forPurchase(key, "shop")
                if d and T.buyShown(d) then
                    -- A busy way says so and makes the background rest; the next click buys.
                    local ok, why = T.buy(key, "shop")
                    if not ok then
                        F.Engine.notify(why)
                    end
                elseif not F.Deals.pending(key) and not T.busy() then
                    T.checkSelection(key)
                end
            end
            UI.refresh()
            return
        end
        local rank = {}
        for i, e in ipairs(state.table.sorted or {}) do
            if e.key and not rank[e.key] then
                rank[e.key] = i
            end
        end
        F.Deals.startBatch("shop", U.inOrder(F.Transfer.wanted(), rank), true)
        UI.show("shop")
    end)
    state.cancel = button(bar, "End the trip", 130, function()
        F.Transfer.cancel()
        UI.refresh()
    end)
    UI.barButton(state.houses)
    UI.barButton(state.history)
    UI.barButton(state.swap)
    UI.barButton(state.cancel)
    UI.barButton(state.take, true)
    UI.barButton(state.check, true)
    UI.tip(state.houses, nil, "Compares the prices of your auction houses.", "ANCHOR_TOP")
    UI.tip(
        state.cancel,
        "End the trip",
        "Takes the trip's items off your shopping list. What you already bought stays yours.",
        "ANCHOR_TOP"
    )
    UI.barHover(state.take, function()
        return state.about and state.about(L("Add to list"))
    end)
    UI.barHover(state.check, function()
        return state.about and state.about(state.check:GetText())
    end)
end

local function lines(defer, direction)
    local trip = F.Transfer.trip()
    if not trip then
        local plan = F.Transfer.plan(direction or state.direction, nil, nil, defer)
        return plan and plan.lines or {}, plan
    end
    local out = {}
    for key, e in pairs(trip.items) do
        out[#out + 1] = {
            key = key,
            name = e.name,
            qty = e.qty,
            bought = e.bought,
            cost = e.cost,
            max = e.max,
            sell = e.sell,
            perDay = e.perDay,
            profit = e.profit or math.floor((e.net - e.max) * e.qty),
        }
    end
    table.sort(out, function(a, b)
        return a.key < b.key
    end)
    return out, trip
end

-- What stands between a row and its purchase, in the words of the other deal pages: how old the price
-- at the buying house is before a trip, and what became of the item during one.
local function statusOf(e, plan, trip, now)
    local D, word, tone = F.Deals, nil, UI.C.soft
    if trip and e.bought >= e.qty then
        word, tone = "bought", UI.C.good
    elseif D.pending(e.key) then
        word, tone = D.search and D.search.key == e.key and "checking" or "queued", UI.C.gold
    elseif trip and F.Engine.scope() == trip.from then
        local deal = D.forPurchase(e.key, "shop")
        if deal and F.Trade.buyShown(deal) then
            word, tone = "ready", UI.C.good
        end
    end
    if not word then
        local at = plan and F.Transfer.scannedAt(plan.from)
        if at and now - at <= 1200 then
            F.Engine.wakeAt(math.floor(at + 1200) + 1)
            word, tone = "from scan", UI.C.white
        else
            word = "old scan"
        end
    end
    return word, tone .. UI.sentence(L(word)) .. "|r"
end

local function scanned(scope)
    local at = F.Transfer.scannedAt(scope)
    return at and UI.age(at) or L("never scanned")
end
local function age(scope)
    return houseOf(scope) .. ": " .. scanned(scope)
end

-- Count the same transfer lines the visible page will display.
local function canPlan(direction)
    local from, to = F.Transfer.houses(direction or state.direction)
    if not from then
        return false
    end
    local markets = F.db.markets
    local a, b = markets and markets[from], markets and markets[to]
    return UI.section == "transfer" or a and a.history and next(a.history) and b and b.history and next(b.history)
end

-- Both windows: the direction is the one chosen on the page of the window in use. The third result tells that
-- a full scan is newer than the comparison: its trips may be gone, so none is listed until the page is opened.
function UI.common.transferOffers()
    local direction = UI.transferState and UI.transferState.direction
    if not F.Transfer.trip() then
        if not canPlan(direction) then
            return {}
        elseif F.Analytics.due("houses") then
            return {}, nil, true
        end
    end
    return lines(true, direction)
end
UI.transferOffers = UI.common.transferOffers

function UI.transferCount()
    local trip = F.Transfer.trip()
    if trip then
        local count = 0
        for _ in pairs(trip.items) do
            count = count + 1
        end
        return count
    end
    if not canPlan() then
        return F.Advisor.housesStatus().calculated and 0 or nil
    elseif F.Analytics.due("houses") then
        return nil
    end
    return F.Transfer.offerCount(state.direction)
end

function UI.refreshTransfer()
    F.Analytics.opened("houses")
    local list, plan = lines("page")
    local trip = F.Transfer.trip()
    if trip then
        local wanted = F.Transfer.wanted()
        local current = state.purchase and trip.items[state.purchase]
        if not current or current.bought >= current.qty then
            state.purchase = wanted[1]
        end
    else
        state.purchase = nil
    end
    local t = state.table
    -- Est./day and Sale chance are those of the house the goods are sold in (plan.to), at its price there.
    local now, sells = F.Engine.clock(), {}
    for _, e in ipairs(list) do
        local perDay, saleChance, site = F.Deals.houseSales(plan and plan.to, e.key, e.sell, now, e.qty)
        sells[e] = { perDay = perDay or e.perDay, saleChance = saleChance, site = site }
    end
    local shown = t.sort(list, function(e, column)
        local there = sells[e]
        return ({
            S.nameOf(e.key, nil, e.name),
            e.qty,
            e.max,
            e.sell,
            e.profit,
            there.perDay or -1,
            there.saleChance or -1,
            (statusOf(e, plan, trip, now)),
        })[column]
    end)
    local preview, cost, profit, sale = shown[1], 0, 0, 0
    for _, e in ipairs(list) do
        if e.key == state.selected then
            preview = e
        end
        cost = cost + (e.cost or e.max * e.qty)
        local rowProfit = e.profit or 0
        profit = profit + rowProfit
        sale = sale + e.sell * e.qty
    end
    local status = F.Advisor.housesStatus()
    if plan then
        state.summary(#list, cost, profit, sale)
    else
        for _, tile in ipairs(t.foot.tiles) do
            tile:set("—")
        end
    end
    t.foot.note:SetText(not trip and UI.common.reportAge(status, "Comparing auction houses…") or "")
    UI.previewMarket(
        state.insight,
        preview and preview.key,
        preview and preview.max,
        not preview or preview.key ~= state.selected,
        nil,
        preview and preview.name
    )
    for i, r in ipairs(t.rows) do
        local e = shown[i]
        if e then
            local item = U.parseKey(e.key)
            UI.bindRowItem(r, e.key)
            r.selected:SetShown(e.key == state.selected)
            r.icon:SetTexture(icon(item.id))
            r.name:SetText(S.nameOf(e.key, nil, e.name))
            r.cols[1]:SetText(trip and e.bought .. " / " .. e.qty or tostring(e.qty))
            r.cols[2]:SetText(U.tableMoney(e.max))
            r.cols[3]:SetText(U.tableMoney(e.sell))
            local gainColor = (e.profit or 0) < 0 and UI.C.bad or UI.C.good
            r.cols[4]:SetText(gainColor .. U.tableMoney(e.profit or 0) .. "|r")
            local there = sells[e]
            local day = UI.perDay(there.perDay)
            r.cols[5]:SetText(there.site and there.perDay and UI.C.warn .. "~" .. day .. "|r" or day)
            UI.showSaleChance(r, 6, there.saleChance, there.site)
            r.cols[7]:SetText((select(2, statusOf(e, plan, trip, now))))
            r:Show()
        else
            UI.bindRowItem(r)
            r:Hide()
        end
    end
    state.swap:SetShown(not trip and plan ~= nil)
    state.cancel:SetShown(trip ~= nil)
    state.check:SetShown(trip ~= nil)
    local Trade = F.Trade
    local op = Trade.op
    local purchase = state.purchase and F.Deals.forPurchase(state.purchase, "shop")
    local matching = op and state.purchase and Trade.matchesQuote(state.purchase, "shop")
    if trip and state.purchase then
        if matching and op.state == "quoted" then
            state.check:SetText(L("Confirm") .. " " .. U.tradeMoney(op.cost))
        elseif matching and op.state == "quote" then
            state.check:SetText(L("Asking the price..."))
        elseif purchase and Trade.buyShown(purchase) then
            state.check:SetText(L("Buy"))
        elseif F.Deals.pending(state.purchase) then
            state.check:SetText(L("Checking..."))
        else
            state.check:SetText(L("Check price"))
        end
    else
        state.check:SetText(L("Check prices"))
    end
    state.check:SetEnabled(
        #F.Transfer.wanted() > 0 and F.AH.isOpen() and (not Trade.busy() or matching and op.state == "quoted")
    )
    state.take:SetShown(not trip)
    state.take:SetEnabled(#list > 0)
    local fromScope, toScope = F.Transfer.houses(state.direction)
    local comparing = not plan and status.working
    state.history:SetShown(not trip and fromScope ~= nil)
    state.history:SetEnabled(not status.working)
    UI.barButtons(state.bar, { state.houses, state.swap, state.history }, { state.cancel, state.check, state.take })
    state.about = nil
    if not plan then
        state.bar.say(
            fromScope and UI.common.reportAge(status, "Comparing auction houses…")
                or L("This server has one auction house.")
        )
    else
        local here = F.Engine.scope()
        local help
        if not trip and #list == 0 then
            help = L("Check bag space and spending limits. Buy prices must be at most a day old.")
        elseif not trip then
            help = L("The items of this trip become shopping deals at the house you buy in.")
        elseif here == trip.from then
            help = L("Buy here: the next trip lot is checked and bought from this page. Then walk to the other house.")
        elseif here == trip.to then
            help = L("You are at the selling house: post from Selling.")
        else
            help = L("Go to the house you buy in.")
        end
        local extra = trip and L("Trip under way.")
            or plan.slots == 1 and L("1 bag slot")
            or string.format(L("%d bag slots"), plan.slots)
        local left = not trip and #list > 0 and UI.common.hiddenNote(plan.hidden)
        if left then
            help = help .. "\n" .. left
        end
        local route = houseOf(plan.from) .. "  >  " .. houseOf(plan.to)
        state.about = function(title)
            local rows = {
                { L("Route"), route },
                { L("Bag slots"), tostring(plan.slots or "?") },
                { L("Cost"), U.money(cost) },
                { L("Profit"), UI.signed(profit) },
                { gap = true },
                { string.format(L("Last scan: %s"), houseOf(plan.from)), scanned(plan.from) },
                { string.format(L("Last scan: %s"), houseOf(plan.to)), scanned(plan.to) },
            }
            if not plan.slots then
                table.remove(rows, 2)
            end
            return { title = title, lead = help, rows = rows }
        end
        state.bar.say(route .. "   " .. extra .. "\n" .. help .. "\n" .. age(plan.from) .. "\n" .. age(plan.to))
    end
    local empty = t.empty
    if #list == 0 then
        local needsScans = fromScope
            and toScope
            and (not F.Transfer.scannedAt(fromScope) or not F.Transfer.scannedAt(toScope))
        local filtered = not trip and plan and UI.common.hiddenNote(plan.hidden)
        if filtered then
            t.explain(filtered, UI.pageStep("Settings", "settings"))
        elseif comparing then
            t.explain(L("Comparing auction houses…"))
        elseif needsScans then
            t.explain(L("Scan both auction houses to compare prices."), UI.scanStep(true))
        elseif not plan and fromScope then
            t.explain(L("No market calculation yet. Run a full scan or update from history."))
        else
            t.explain(not plan and L("No transfer route available.") or L("No items meet the trip requirements."))
        end
    else
        empty:Hide()
    end
end
