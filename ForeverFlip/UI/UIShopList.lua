-- The Shopping list page with the plan of an entry. What a click on it does is in UIShopping.lua.
local UI = ForeverFlip.UI
local F = UI.shared.F
local U = UI.shared.U
local L = UI.shared.L
local text = UI.shared.text
local button = UI.shared.button
local editbox = UI.shared.editbox
local icon = UI.shared.icon
local nameOf = UI.shared.nameOf
local table_ = UI.shared.table_
local rowMoney = UI.shared.rowMoney
local setRowText = UI.common.setRowText
local setRowIcon = UI.common.setRowIcon
local showRow = UI.common.showRow

-- What a planned entry waits for, in its Status cell (F.Shopping.waiting).
local PARTS = { "night", "morning", "day", "evening" }
function UI.shopWaitText(why, arg)
    local text = why == "hours" and string.format(L("waits until %02d:00"), arg or 0)
        or why == "best" and string.format(L("waits for the %s"), L(PARTS[arg] or "day"))
        or why == "budget" and L("budget spent")
        or why == "today" and L("today's buys made")
        or why == "unanswered" and L("settle in the Journal")
        or L("waiting")
    return UI.C.soft .. text .. "|r"
end

-- A plan's panel over the chart of the page: hidden, with its title `left` units in.
function UI.plannerPanel(p, left)
    local f = CreateFrame("Frame", nil, p)
    f:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, UI.PAGE_FOOT + UI.PAGE_GAP)
    f:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, UI.PAGE_FOOT + UI.PAGE_GAP)
    f:SetHeight(UI.DEAL_DETAIL)
    f:SetFrameLevel((p:GetFrameLevel() or 1) + 20)
    UI.theme.panel(f, UI.theme.rgb.panel, UI.theme.rgb.line)
    f:EnableMouse(true)
    f:Hide()
    f.title = text(f, "GameFontHighlight")
    f.title:SetFontObject(UI.theme.strong("ForeverFlipPlanTitle", 13.2, UI.theme.rgb.white))
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", left, -13)
    return f
end

-- The purchase plan of the selected entry: hours, its cheapest time of day, a budget, buys a day.
function UI.createShopPlanner(p)
    local f = UI.plannerPanel(p, 16)
    UI.shopPlanner = f
    local function label(caption, x, y)
        local fs = text(f, "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
        fs:SetText(L(caption))
        return fs
    end
    local function box(width, anchor)
        local e = editbox(f, width)
        e:ClearAllPoints()
        e:SetPoint("LEFT", anchor, "RIGHT", 8, 0)
        e:SetHeight(UI.PAGE_ROW)
        return e
    end
    local between = label("Buy between", 16, -48)
    f.from = box(40, between)
    f.from:SetNumeric(true)
    f.from:SetMaxLetters(2)
    local andLabel = text(f, "GameFontHighlightSmall")
    andLabel:SetPoint("LEFT", f.from, "RIGHT", 8, 0)
    andLabel:SetText(L("and"))
    f.to = box(40, andLabel)
    f.to:SetNumeric(true)
    f.to:SetMaxLetters(2)
    local hours = text(f, "GameFontHighlightSmall")
    hours:SetPoint("LEFT", f.to, "RIGHT", 6, 0)
    hours:SetText(L("h, your computer's time"))
    local budget = label("Budget for the item", 360, -48)
    f.budget = box(110, budget)
    local perDay = label("Buys a day", 16, -88)
    f.perDay = box(40, perDay)
    f.perDay:SetNumeric(true)
    f.perDay:SetMaxLetters(3)
    function f.setBest(on)
        f.bestOn = on
        UI.theme.variant(f.best, on and "cell-on" or "cell", true)
    end
    f.best = button(f, "Only at its cheapest time of day", 250, function()
        f.setBest(not f.bestOn)
    end)
    f.best:SetPoint("LEFT", f.perDay, "RIGHT", 24, 0)
    f.state = text(f, "GameFontHighlightSmall")
    f.state:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 14)
    f.state:SetPoint("RIGHT", f, "RIGHT", -330, 0)
    f.state:SetJustifyH("LEFT")
    f.save = button(f, "Save plan", 104, function()
        UI.common.savePlan(f)
    end)
    UI.theme.variant(f.save, "primary", true)
    f.save:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 10)
    f.clear = button(f, "No plan", 96, function()
        UI.common.dropPlan(f)
    end)
    f.clear:SetPoint("RIGHT", f.save, "LEFT", -8, 0)
    f.close = button(f, "Close", 80, function()
        UI.shopPlanOpen = nil
        UI.refresh()
    end)
    f.close:SetPoint("RIGHT", f.clear, "LEFT", -8, 0)
end

-- Both windows have the planner's fields: from, to, budget, perDay, setBest, title and state.
function UI.common.savePlan(f)
    local plan = f.key and UI.common.readPlan(f.from, f.to, f.budget, f.perDay)
    if not plan then
        return
    end
    plan.best = f.bestOn or nil
    if not F.Shopping.setPlan(f.key, plan) then
        return
    end
    UI.shopPlanOpen = nil
    F.Engine.notify("saved")
    UI.refresh()
end

function UI.common.dropPlan(f)
    if f.key then
        F.Shopping.setPlan(f.key, nil)
    end
    UI.shopPlanOpen = nil
    UI.refresh()
end

-- Fills the planner with the selected entry's plan when it opens (or the entry changes).
function UI.common.fillPlan(f)
    local key = UI.shopSelected
    local e = key and not UI.shopHidden and F.Shopping.saved(key)
    local open = UI.shopPlanOpen and e and true or false
    f:SetShown(open)
    local insight = rawget(UI, "shopInsight")
    if insight and insight.frame then
        insight.frame:SetShown(not open)
    end
    UI.shopPlanButton:SetEnabled(e and true or false)
    if not open then
        f.key = nil
        return
    end
    f.title:SetText(string.format(L("Purchase plan: %s"), nameOf(key, nil, e.name)))
    local p = e.plan or {}
    if f.key ~= key then
        f.key = key
        f.from:SetText(p.from and tostring(p.from) or "")
        f.to:SetText(p.to and tostring(p.to) or "")
        f.budget:SetText(p.budget and U.plainMoney(p.budget) or "")
        f.perDay:SetText(p.perDay and tostring(p.perDay) or "")
        f.setBest(p.best == true)
    end
    local lines = {}
    if p.budget then
        lines[#lines + 1] = string.format(L("Spent %s of %s"), U.money(p.spent or 0), U.money(p.budget))
    end
    if p.perDay then
        local today = p.day == math.floor(F.Engine.clock() / 86400) and p.today or 0
        lines[#lines + 1] = string.format(L("%d of %d buys today"), today, p.perDay)
    end
    local waits, opens = F.Shopping.waiting(key)
    lines[#lines + 1] = waits and UI.shopWaitText(waits, opens) or UI.C.good .. L("may be bought now") .. "|r"
    f.state:SetText(table.concat(lines, "   •   "))
end

-- Under a listed item's name: the budget of its plan and the purchases a day, nil without either.
function UI.common.planNote(key)
    local e = F.Shopping.saved(key)
    local p = e and e.plan
    if type(p) ~= "table" then
        return nil
    end
    local parts = {}
    if p.budget then
        parts[1] = U.money(p.spent or 0) .. " / " .. U.money(p.budget)
    end
    if p.perDay then
        local today = p.day == math.floor(F.Engine.clock() / 86400) and p.today or 0
        parts[#parts + 1] = string.format(L("%d/%d today"), today, p.perDay)
    end
    return parts[1] and table.concat(parts, "  •  ") or nil
end

-- Shopping list page
local SHOP_ROWS = 10 -- the model: 31 + 10 x 35 under the item field, over the chart and the buttons
function UI.createShop(p)
    -- Over the list: Add item and the sellers at the left, the list as text at the right. The item
    -- fields stand in the picker's window (UIShopping.lua).
    local top = CreateFrame("Frame", nil, p)
    top:SetPoint("TOPLEFT")
    top:SetPoint("TOPRIGHT")
    top:SetHeight(28.1)
    UI.createItemPicker()
    UI.shopAddItem = UI.listButton(button(top, "Add item", 90, UI.openItemPicker), "plus")
    UI.shopSellers = UI.listButton(button(top, "Sellers", 60, function()
        UI.showSellers()
    end))
    local list = UI.pageList(p, 28.1 + UI.PAGE_GAP, true, UI.PAGE_FOOT)
    p.ffFilterList = list
    UI.shopTable = table_(
        list,
        {
            { "Name" },
            { "Price range", 154.1, money = true },
            { "Qty", 54.5 },
            {
                "Cheapest",
                102.8,
                nil,
                "The cheapest lot seen today; - when the item was not scanned today.",
                money = true,
            },
            { "Status", 132.8 },
            {
                "Vendor buy",
                119.3,
                nil,
                "What a merchant charges per unit. A tilde marks an estimate. Green is less than the cheapest lot.",
                money = true,
            },
            {
                "Craft",
                149.5,
                nil,
                "Estimated material cost per unit. Select the item to see its ingredients.",
                money = true,
            },
        },
        SHOP_ROWS,
        function(_, key)
            UI.selectShopping(key)
        end,
        nil,
        UI.PAGE_SIZE
    )
    UI.watchTable = UI.shopTable
    UI.common.poolRows(UI.shopTable)
    UI.hiddenTable = table_(
        list,
        {
            { "Name" },
            { "From", 221.9 },
            { "Cheapest", 169.4, money = true },
            { "Usual", 169.5, money = true },
        },
        SHOP_ROWS,
        function(row)
            UI.shopSelected = UI.shopSelected ~= row.key and row.key or nil
            UI.refresh()
        end,
        nil,
        UI.PAGE_SIZE
    )
    UI.hiddenTable.show(false)
    UI.common.poolRows(UI.hiddenTable)
    UI.shopFoot = UI.tableFoot(list, { UI.watchTable, UI.hiddenTable })
    UI.shopInsight = UI.buildInsight(p, UI.PAGE_FOOT + UI.PAGE_GAP)
    local bar = UI.actionBar(p)
    UI.shopBar = bar
    -- The selected entry goes on the hidden list: it never becomes a deal.
    UI.shopIgnore = button(bar, "Hide", 87, function()
        local key = UI.shopSelected
        local e = key and F.Shopping.saved(key)
        if e then
            F.Shopping.remove(key)
            F.Shopping.block(key, e.name or nameOf(key), e)
            UI.shopSelected = nil
            F.Engine.notify("saved")
        end
    end)
    UI.shopRemove = button(bar, "Remove", 90, function()
        if UI.shopSelected then
            if not UI.shopHidden and F.Shopping.saved(UI.shopSelected) then
                F.Shopping.remove(UI.shopSelected)
            else
                F.Shopping.unblock(UI.shopSelected, true)
                F.Deals.verify(UI.shopSelected)
            end
            UI.shopSelected = nil
        end
    end)
    UI.shopRemoveAll = button(bar, "Remove all", 104, function()
        local n = #F.Shopping.keys()
        if n == 0 then
            return
        end
        UI.common.ask("FOREVERFLIP_SHOP_CLEAR", {
            title = L("Clear the shopping list?"),
            item = { glyph = "shopping-cart", name = L("Shopping list"), detail = string.format(L("%d items"), n) },
            note = L("Removes every saved item with its limits. Orders from Selling and site plans stay."),
            accept = "Remove all",
            danger = true,
            onAccept = function()
                F.Shopping.removeAll()
                UI.shopSelected = nil
                F.Engine.notify("saved")
                UI.refresh()
            end,
        })
    end)
    UI.shopExport = button(top, "Export", 80, function()
        UI.showText(L("Shopping list as text: press Ctrl+C to copy."), F.Shopping.export())
    end)
    UI.shopImport = button(top, "Import", 80, function()
        UI.importShopping()
    end)
    UI.shopAuctionator = button(bar, "From Auctionator", 144, UI.auctionatorShopping)
    UI.shopDrafts = button(bar, "Drafts", 90, function()
        if UI.lastShoppingPreview then
            UI.previewShopping(UI.lastShoppingPreview)
        end
    end)
    -- The selected entry's purchase plan (F.Shopping.setPlan), over the chart while it is open.
    UI.shopPlanButton = button(bar, "Plan", 90, function()
        UI.shopPlanOpen = not UI.shopPlanOpen and UI.shopSelected ~= nil or nil
        UI.refresh()
    end)
    UI.tip(
        UI.shopPlanButton,
        "Plan",
        "Limits when this item is bought: certain hours, its cheapest time of day, a budget or a number of buys a day. Outside the plan it is not offered.",
        "ANCHOR_TOP"
    )
    UI.createShopPlanner(p)
    UI.hiddenRemove = button(bar, "Remove", 90, function()
        if UI.shopHidden and UI.shopSelected then
            F.Shopping.unblock(UI.shopSelected)
            UI.shopSelected = nil
            UI.refresh()
        end
    end)
    UI.common.shoppingButtons(bar)
    UI.shopReview = button(bar, "Review list", 118, function()
        UI.reviewShopping()
    end)
    UI.barButton(UI.shopIgnore)
    UI.barButton(UI.shopReview, true)
    UI.barButton(UI.shopBuy, true)
    UI.barButton(UI.shopCancel)
    -- Show again is the Hidden page's own action. The list has Remove for the same row in its menu.
    UI.shopShow = UI.barButton(
        button(bar, "Show again", 118, function()
            UI.shopRemove:Click()
        end),
        true
    )
    UI.shopMore = UI.barMenu(bar, {
        UI.shopCheck,
        UI.shopIngredients,
        UI.shopPlanButton,
        UI.shopRemove,
        UI.shopRemoveAll,
        UI.shopAuctionator,
        UI.shopDrafts,
        UI.hiddenRemove,
    })
    UI.barHover(UI.shopBuy, function()
        return UI.shopAbout and UI.shopAbout()
    end)
    UI.tip(
        UI.shopReview,
        "Review list",
        "Opens the whole list in one window, where you check prices, change quantities and buy.",
        "ANCHOR_TOP"
    )
    UI.tip(UI.shopCancel, nil, "Drops this purchase. Nothing is bought.", "ANCHOR_TOP")
    UI.listButton(UI.shopImport, "download")
    UI.listButton(UI.shopExport, "upload")
    UI.barButtons(top, { UI.shopAddItem, UI.shopSellers }, { UI.shopImport, UI.shopExport }, true)
    local function buttons()
        local hidden = UI.shopHidden and true or false
        UI.shopIgnore:SetShown(not hidden)
        UI.shopRemove:SetShown(not hidden)
        UI.shopRemoveAll:SetShown(not hidden)
        UI.shopPlanButton:SetShown(not hidden)
        UI.shopReview:SetShown(not hidden and not UI.shopBuy:IsShown())
        UI.shopShow:SetShown(hidden)
        UI.hiddenRemove:SetShown(hidden)
        UI.barButtons(bar, { UI.shopIgnore, UI.shopMore }, { UI.shopCancel, UI.shopReview, UI.shopBuy, UI.shopShow })
        UI.layoutShopEntry()
    end
    UI.layoutShopButtons = buttons
    buttons()
    F.Compat.onInsertLink(function(link)
        if UI.shopHidden and UI.hiddenItem.HasFocus and UI.hiddenItem:HasFocus() then
            UI.hiddenItem:SetText(link)
            return
        end
        if UI.shopItem and UI.shopItem.HasFocus and UI.shopItem:HasFocus() then
            UI.shopItem:SetText(link)
        end
    end)
end

-- The sidebar, row status and login notice use the same inclusive limits.
local function shoppingQuote(key, history, now, maximum, minimum)
    local cheap = F.Shopping.cheapest(key, history, now)
    local deal = F.Shopping.savedDeal(key)
    local live = deal and F.Deals.freshUntil(deal.verified, F.Deals.FRESH, now)
    return cheap, live or F.Shopping.inRange(cheap, minimum, maximum), live
end

-- For the review window: whether a rule can be bought at its price now, and the cheapest lot.
function UI.shoppingMatch(key, history, now)
    local cheap, match = shoppingQuote(key, history, now, F.Shopping.maxPrice(key), F.Shopping.saved(key).min)
    return match, cheap
end

-- The items of the list on sale at the player's price: the count beside Shopping list in the menu.
function UI.shoppingMatches()
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local now, count = F.Engine.clock(), 0
    for _, key in ipairs(F.Shopping.keys()) do
        if UI.shoppingMatch(key, history, now) then
            count = count + 1
        end
    end
    return count
end

-- Both layouts use the same price range, live quote and source estimates.
function UI.common.shoppingRows(history)
    local rows = {}
    for _, key in ipairs(not UI.shopHidden and F.Shopping.keys() or {}) do
        local e = F.Shopping.saved(key)
        local max = F.Shopping.maxOf(e, key)
        rows[#rows + 1] = { key = key, name = e.name, min = e.min, max = max, qty = e.qty, percent = e.percent }
    end
    for _, b in ipairs(UI.shopHidden and F.Shopping.blockedKeys() or {}) do
        local origin = type(b.origin) == "table" and "Shopping list" or b.origin == "here" and "Added here" or "Deals"
        rows[#rows + 1] = {
            key = b.key,
            name = b.name,
            blocked = true,
            origin = L(origin),
            usual = F.Market.usual(history[b.key]) or nil,
        }
    end
    local context = not UI.shopHidden and #rows > 0 and F.Shopping.sourceContext() or nil
    UI.refreshShoppingActions(not UI.shopHidden and UI.shopSelected or nil, history, context)
    local now = F.Engine.clock()
    for _, e in ipairs(rows) do
        local cheap, match, live = shoppingQuote(e.key, history, now, e.max, e.min)
        e.live = live
        e.cheap = cheap
        e.state = e.blocked and 4 or match and 1 or not cheap and 3 or 2
    end
    rows = UI.shopTable.sort(rows, function(e, column)
        if column == 0 then
            return e.name or e.key
        elseif column == 1 then
            return nameOf(e.key, nil, e.name)
        elseif e.blocked then
            if column == 2 then
                return e.origin
            elseif column == 3 then
                return e.cheap
            end
            return e.usual
        elseif column == 2 then
            return e.max
        elseif column == 3 then
            return e.qty
        elseif column == 4 then
            return e.cheap
        elseif column == 5 then
            return e.state
        else
            e.source = F.Shopping.sources(e.key, history, context)
            if column == 6 then
                return e.source.merchant
            end
            return e.source.craft
        end
    end, not UI.classic and 0 or nil)
    rows = UI.revealShoppingRow(rows)
    -- Show again acts on the selected hidden item, so it stays selected only while its row is shown.
    -- An item of the list keeps its selection on every page: its card names it.
    if F.Shopping.blocked(UI.shopSelected) then
        UI.shopSelected = UI.common.keptOnPage(UI.shopSelected, UI.shopTable, rows)
    end
    for i, r in ipairs(UI.shopTable.rows) do
        local e = rows[i]
        if e then
            local item = U.parseKey(e.key)
            if UI.classic then
                r.key = e.key
            else
                UI.bindRowItem(r, e.key)
            end
            setRowIcon(r, icon(item and item.id))
            setRowText(r.name, nameOf(e.key, nil, e.name))
            local cheap = e.cheap and rowMoney(e.cheap) or UI.common.none()
            if e.blocked then
                setRowText(r.cols[1], e.origin)
                setRowText(r.cols[2], cheap)
                setRowText(r.cols[3], e.usual and rowMoney(e.usual) or UI.common.none())
            else
                local max = e.max and e.max > 0 and rowMoney(e.max) or UI.common.none()
                if UI.classic and e.max and e.max >= 10000 and e.max % 100 ~= 0 then
                    max = U.plainMoney(e.max):gsub(" ", "")
                end
                local limit = e.percent and e.percent .. "% " .. max or max
                if e.min then
                    limit = U.plainMoney(e.min):gsub(" ", "")
                        .. "–"
                        .. (e.percent and e.percent .. "%" or U.plainMoney(e.max):gsub(" ", ""))
                elseif not UI.classic and e.max and e.max > 0 then
                    limit = L("Up to") .. " " .. limit
                end
                setRowText(r.cols[1], limit)
                setRowText(r.cols[2], e.qty or L("any"))
                setRowText(r.cols[3], cheap)
                local waits, opens = F.Shopping.waiting(e.key)
                setRowText(
                    r.cols[4],
                    waits and UI.shopWaitText(waits, opens)
                        or F.Deals.pending(e.key) and L("checking...")
                        or e.live and UI.C.good .. L(UI.classic and "for sale now" or "For sale now") .. "|r"
                        or not e.cheap and UI.C.dim .. L(UI.classic and "not on sale" or "Not on sale") .. "|r"
                        or e.min and e.cheap < e.min and L(UI.classic and "below your minimum" or "Below your minimum")
                        or e.max and e.max > 0 and (e.state == 1 and UI.C.good .. L(
                            UI.classic and "at your price" or "At your price"
                        ) .. "|r" or (UI.classic and "" or UI.C.warn) .. L(
                            UI.classic and "above your price" or "Above your price"
                        ) .. (UI.classic and "" or "|r"))
                        or L(UI.classic and "watching" or "Watching")
                )
                local source = e.source or F.Shopping.sources(e.key, history, context)
                local shop = source.merchant and (source.estimated and "~" or "") .. rowMoney(source.merchant) or "—"
                if F.Crafting.cheaperSource((U.parseKey(e.key) or {}).id, e.cheap) == "merchant" then
                    shop = UI.C.good .. shop:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. "|r"
                end
                setRowText(r.cols[5], shop)
                setRowText(r.cols[6], source.craft and "~" .. rowMoney(math.ceil(source.craft)) or "—")
                if not UI.classic then
                    UI.shopTable.rowNote(r, UI.common.planNote(e.key))
                end
            end
            showRow(r, true, e.key == UI.shopSelected)
        else
            if not UI.classic then
                UI.bindRowItem(r)
            end
            showRow(r, false)
        end
    end
    return rows
end

function UI.refreshShop()
    local active = UI.shopHidden and UI.hiddenTable or UI.watchTable
    if UI.shopTable ~= active then
        UI.shopTable.show(false)
        UI.shopTable = active
        active.offset = 0
        active.show(true)
        UI.layoutShopButtons()
    end
    local history = F.Data.market(F.db, F.Engine.scope()).history
    if not UI.shopHidden and UI.shopSelected and not F.Shopping.saved(UI.shopSelected) then
        UI.shopSelected = nil
    end
    local rows = UI.common.shoppingRows(history)
    local empty = UI.shopTable.empty
    if #rows > 0 then
        empty:Hide()
    elseif UI.shopHidden then
        UI.shopTable.explain(
            L("Nothing is hidden. Ignore item, here or on a deal, keeps an item out of every list."),
            UI.pageStep("My list", "shop")
        )
    else
        UI.shopTable.explain(
            L(
                "Add an item and your maximum price per unit. Select its row to check auction prices, compare sources and buy."
            ),
            "Add an item",
            UI.openItemPicker
        )
    end
    UI.shopAuctionator:SetShown(not UI.shopHidden and #F.Compat.auctionatorLists() > 0)
    UI.shopDrafts:SetShown(not UI.shopHidden and UI.lastShoppingPreview ~= nil)
    UI.layoutShopButtons()
    UI.hiddenRemove:SetEnabled(UI.shopSelected ~= nil)
    UI.shopRemove:SetEnabled(UI.shopSelected ~= nil)
    UI.shopShow:SetEnabled(UI.shopSelected ~= nil)
    UI.shopRemoveAll:SetEnabled(not UI.shopHidden and #rows > 0)
    UI.shopReview:SetEnabled(#rows > 0)
    UI.common.fillPlan(UI.shopPlanner)
    UI.shopIgnore:SetEnabled(UI.shopSelected ~= nil)
    if UI.shopHidden then
        local row = rows[1]
        for _, entry in ipairs(rows) do
            if entry.key == UI.shopSelected then
                row = entry
            end
        end
        UI.fillInsight(UI.shopInsight, row and {
            key = row.key,
            name = row.name,
            price = row.cheap,
            preview = UI.shopSelected ~= row.key,
            source = L(UI.shopSelected and "Hidden" or "First hidden") .. " • " .. row.origin,
        }, row and history[row.key], F.Engine.clock())
        return
    end
    -- The chart: the selected entry, else the first on the list.
    local shown = UI.shopSelected and F.Shopping.saved(UI.shopSelected) and UI.shopSelected
        or rows[1] and not rows[1].blocked and rows[1].key
    local e = shown and F.Shopping.saved(shown)
    if e then
        local max = F.Shopping.maxOf(e, shown)
        local qty = e.qty and tostring(e.qty) or L("any")
        -- Coins as the rest of the card shows them; the plain form only measures the length.
        local plain = max and max > 0 and U.plainMoney(max):gsub(" ", "") or "-"
        local limit = max and max > 0 and U.money(max) or UI.common.none()
        local source = string.format(
            L(UI.shopSelected and "On your list • %s up to %s" or "First on the list • %s up to %s"),
            qty,
            limit
        )
        if #plain > 6 or #qty > 4 then
            source = string.format(L("%s up to %s"), qty, limit)
        end
        if e.min then
            source = qty .. " × " .. U.money(e.min) .. "–" .. limit
        end
        UI.fillInsight(UI.shopInsight, {
            key = shown,
            name = e.name,
            source = source,
            qty = e.qty,
            price = max,
            preview = shown ~= UI.shopSelected,
        }, history[shown], F.Engine.clock())
    else
        UI.fillInsight(UI.shopInsight, nil, nil, F.Engine.clock())
    end
end
