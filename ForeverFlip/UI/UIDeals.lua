-- Forever Flip window: Deals, Shopping list, Bids and My bids pages.
-- Moved from UI.lua as it was and loaded after it (ForeverFlip.toc); locals of the
-- earlier UI files come through UI.shared.
local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local text = S.text
local button = S.button
local editbox = S.editbox
local icon = S.icon
local nameOf = S.nameOf
local table_ = S.table_
local dropSelection = S.dropSelection

local setRowText = UI.common.setRowText
local setRowIcon, showRow = UI.common.setRowIcon, UI.common.showRow

-- Deals page
local DEAL_ROWS = 10 -- eight rows, or ten compact ones
-- The model's table: rows 43 and the header 38 high, at the window's 0.82.
local DEAL_SIZE = { row = 34.25, head = 30.25, iconTip = true }
-- The Buy button of the Deals page and of the simple window. Gear and items in one click; a
-- commodity in two, as the game wants (the first asks the price, the second buys).
function UI.averageCost(op, format, row)
    if not op.qty or op.qty < 1 or not U.finite(op.cost) then
        return "?"
    end
    return (op.cost % op.qty ~= 0 and "~" or "") .. (format or U.tradeMoney)(math.floor(op.cost / op.qty + 0.5), row)
end

function UI.quoteText(op)
    if not op.qty or op.qty < 1 or not U.finite(op.cost) then
        return L("Check the current listings to update this offer.")
    end
    local avg = UI.averageCost(op)
    local line = string.format(L("%d units  ·  Avg each %s  ·  Total %s"), op.qty, avg, U.tradeMoney(op.cost))
    if op.estimate and op.estimate ~= op.cost then
        line = line .. string.format(L("  ·  Previous total %s"), U.tradeMoney(op.estimate))
    end
    return line
end

-- What one click buys: units, cost, and whether the game has confirmed them. The total can change
-- between the first and second clicks, and gear goes one auction at a time.
local function purchaseLot(d, op)
    if not d or d.review or d.provisional or d.limitsChanged or not d.qty then
        return
    end
    if d.qty < 1 then
        return 0, 0
    end
    if op and op.state == "quoted" and F.Trade.quoteFor(d, op) then
        return op.qty, op.cost, true
    end
    local lot = d.kind ~= "commodity" and d.lots and d.lots[1]
    if lot then
        return 1, lot.unit
    end
    return d.qty, d.cost
end

UI.common.purchaseLot = purchaseLot

function UI.purchaseSummary(d, op)
    local count, cost, quoted = purchaseLot(d, op)
    local buy = { qty = count, cost = cost }
    if not U.finite(buy.cost) or buy.cost <= 0 or not U.finite(buy.qty) or buy.qty < 1 then
        return
    end
    local qty = string.format(L("%d units"), buy.qty)
    local available = (d.offer or d).qty
    if available and available > buy.qty then
        qty = string.format(L("%d of %d"), buy.qty, available)
    elseif buy.qty == 1 then
        qty = L("1 unit")
    end
    local each = qty .. "  ·  " .. L("Avg each") .. " " .. UI.averageCost(buy)
    local total = (quoted and L("Final total") or L("Estimated total")) .. " " .. U.tradeMoney(buy.cost)
    local previous = quoted
        and op.estimate ~= op.cost
        and op.estimate
        and string.format(L("was %s"), U.tradeMoney(op.estimate))
    local war
    if d.mode == "flip" then
        local _, parts = F.Deals.sure(d, F.Engine.clock())
        war = UI.warNote(parts)
    end
    return each, total, previous, war
end

-- Whether the market fell in the last 24 hours enough to say so before a resale is bought.
function UI.common.falling(d, h, now)
    local change = d and d.mode == "flip" and F.Market.dayChange(h, now)
    return change and change <= F.Market.WARN_DROP - 1 or false
end

-- Shift takes one unit of a stack meant for a merchant.
function UI.buyDeal(key, mode)
    local one = IsShiftKeyDown and IsShiftKeyDown() and F.Trade.canTakeOne(key and F.Deals.forPurchase(key, mode))
        or false
    local op = F.Trade.op
    if op and (op.state == "quote" or op.state == "quoted") then
        if not F.Trade.matchesQuote(key, mode) then
            F.Trade.cancel()
            return
        elseif one and op.qty > 1 then
            -- The game holds a price for the whole stack: that is not what this click asks for.
            F.Trade.cancel()
            op = nil
        end
    end
    if op and op.state == "quoted" then
        F.Trade.confirmClick()
        return
    end
    if key then
        local ok, why = F.Trade.buy(key, mode, one)
        if ok and not mode and F.Trade.op then
            F.Trade.op.dealSelection = true
        elseif not ok then
            if why == "verify_first" then
                F.Deals.verify(key)
            end
            F.Engine.notify(why)
        end
    end
end

-- The first review of the list: in All, rows of other pages can stand before it.
local function firstReview()
    for _, d in ipairs(UI.dealSorted or {}) do
        if d.review then
            return d
        end
    end
end

-- Opening a review is a read-only price check. Approving a vendor offer and
-- buying it each take another click on the To vendor page.
function UI.common.reviewClick()
    if not UI.selected and UI.onlyReviews then
        local first = firstReview()
        if first then
            UI.selectDeal(first.key, true)
        end
        return true
    end
    local lead = UI.selected and F.Deals.review(UI.selected, UI.filter)
    -- To vendor and Disenchant reviews are approved on their own page: All opens it on the row.
    if lead and F.Deals.APPROVABLE[lead.mode] then
        if UI.filter == "all" then
            UI.show("deals:" .. lead.mode)
            UI.selectDeal(lead.key, true)
        elseif UI.filter == lead.mode and UI.classic then
            F.Deals.approveReview(lead.key, lead.mode)
            UI.refresh()
        end
        return true
    end
    return false
end

function UI.common.canApprove(d)
    return d
        and d.review
        and F.Deals.APPROVABLE[d.mode]
        and UI.filter == d.mode
        and d.profit > 0
        and d.checkedAt
        and not d.provisional
        and not d.limitsChanged
        and not F.Trade.run
        and not F.Trade.op
        and F.AH.isOpen()
        and not F.Scan.blocking()
        and not F.Deals.pending(d.key)
        and not F.Trade.busy()
end

-- The limits that keep a To vendor or Disenchant review row out of regular buying: for each, the
-- setting's name, its value now and this row's figure. A player asked which setting it is, and what
-- it is set to, before approving once.
function UI.common.reviewLimits(d)
    if not (d and d.review and F.Deals.APPROVABLE[d.mode]) then
        return {}
    end
    local s, out = F.db.settings, {}
    local M = F.Market
    local function add(where, label, now, this)
        out[#out + 1] = { where = where, label = label, now = now, this = this }
    end
    local profit, qty = d.profit or 0, math.max(1, d.qty or 1)
    local cost = d.cost or 0
    -- Each limit is named and shown as it is set, not as the return or the copper it comes to.
    local function least(where, key, label, gain, paid)
        local value = tonumber(s[key]) or 0
        if M.unit(s, key) == "percent" then
            local income = paid + gain
            if value > 0 and income > 0 and gain / income < value then
                add(where, label, UI.pctText(value), UI.pctText(gain / income))
            end
        elseif gain < value then
            add(where, label, U.money(value), U.money(gain))
        end
    end
    local function leastReturn(where, key, label, roi)
        local value = tonumber(s[key]) or 0
        if roi < value then
            add(where, label, UI.pctText(value), UI.pctText(roi))
        end
    end
    local whole, paid = profit, cost
    if d.mode == "vendor" then
        local offer = d.offer or d
        whole, paid = offer.profit or profit, offer.cost or cost
        local each = math.floor(profit / qty)
        local unit = M.thresholds(s, d.vendor).vendorMinProfit
        if d.review == "unit" or each < unit then
            add("Vendor limits", "Profit per unit", U.money(unit), U.money(math.max(0, each)))
        end
    end
    local roi = d.roi or cost > 0 and profit / cost or 0
    if d.mode == "vendor" then
        least("Vendor limits", "vendorMinDeal", "Total profit", whole, paid)
        leastReturn("Vendor limits", "vendorMinROI", "Vendor return", roi)
    else
        least("Resale limits", "minProfit", "Resale profit", whole, paid)
        leastReturn("Resale limits", "minROI", "Resale return", roi)
        local most = M.thresholds(s).maxLoss
        local loss = d.mode == "disenchant" and most < 1 and F.Disenchant.lossOf(d)
        if loss and loss > most then
            add("Resale limits", "Disenchant risk", UI.pctText(most), UI.pctText(loss))
        end
    end
    least("Every deal", "dealMinProfit", "Minimum profit", whole, paid)
    leastReturn("Every deal", "dealMinROI", "Return on cost", roi)
    if d.mode ~= "vendor" then
        local budget = F.Deals.budget()
        if cost > budget then
            local unit = F.Rules.unit(s, "spendShare")
            local set = F.Rules.show("spendShare", unit, s.spendShare or 0.8)
            add(
                "Spending limits",
                "One deal",
                unit == "percent" and set .. " = " .. U.money(budget) or U.money(budget),
                U.money(cost)
            )
        end
    end
    return out
end

-- The tooltip of Approve once: what it does, then each limit the row misses, set now and here.
function UI.common.approveTip(owner, d)
    if not GameTooltip then
        return
    end
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:SetText(L("Approve once"), 1, 0.82, 0, 1, true)
    GameTooltip:AddLine(
        L(
            "Recheck this offer and allow one purchase below your profit limits. A higher price or a different quantity requires another review. Buying still needs a separate click."
        ),
        1,
        1,
        1,
        true
    )
    local limits = UI.common.reviewLimits(d)
    if #limits > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L("Not bought regularly because of:"), 1, 0.6, 0.3, true)
        for _, l in ipairs(limits) do
            GameTooltip:AddDoubleLine(
                L(l.label),
                string.format(L("set %s  ·  here %s"), l.now, l.this),
                1,
                0.82,
                0,
                1,
                1,
                1
            )
        end
        GameTooltip:AddLine(
            string.format(
                L("Settings > Profile > %s. Lower it to buy such items without approving."),
                L(limits[1].where)
            ),
            0.65,
            0.65,
            0.65,
            true
        )
    end
    UI.tipShow(GameTooltip)
end

-- Its label for the deal `d`, and whether a click goes through.
function UI.buyState(d, reviewList)
    if not d and not UI.selected and reviewList then
        return L("Review the first deal"), firstReview() ~= nil and not F.Trade.busy()
    end
    if d and d.pendingDeposit then
        return L("Loading item data…"), false
    end
    if d and d.review then
        if d.mode == "vendor" and UI.filter == "all" then
            return L("To vendor"), not F.Trade.busy()
        elseif d.mode == "disenchant" and UI.filter == "all" then
            return L("Disenchant"), not F.Trade.busy()
        elseif UI.classic and UI.common.canApprove(d) then
            return L("Approve once"), true
        end
        return L("Review only"), false
    end
    local op = F.Trade.op
    if op and op.state == "quoted" then
        if not d or not F.Trade.matchesQuote(d.key, d.browseOrder and "browse" or F.Deals.routeOf(d)) then
            return L("Buy"), false
        end
        return L("Confirm") .. " " .. U.tradeMoney(op.cost), true
    elseif op and op.state == "quote" then
        return L("Asking the price..."), false
    end
    -- Pressable while only background work holds the way: the click makes it rest (T.buyShown).
    local ready = d and F.Trade.buyShown(d)
    -- Why a checked deal cannot be bought yet, for the trace.
    if d and not ready and F.Trade.canBuy(d) and not F.Deals.pending(d.key) then
        F.Log.trace(
            "buy.queued",
            "%s: searching %s, sniper %s, server ready %s, posting %s, short %s",
            d.key,
            tostring(F.Deals.search and F.Deals.search.key),
            tostring(F.Sniper.inFlight()),
            tostring(F.AH.available()),
            tostring(F.Trade.postingNow()),
            tostring(d.short)
        )
    end
    local turn = ready and F.Trade.buyTurn(d.key)
    local caption = d and F.Deals.pending(d.key) and L("checking...")
        or d and F.Trade.canBuy(d) and not ready and L("queued")
        or turn and L(turn == "now" and "Buy now" or "One moment…")
        or d and d.kind == "commodity" and L("Buy (2 clicks)")
        or L("Buy")
    return caption, ready and true or false
end

-- The page's detail: the chart and the facts beside it, over the action bar.
UI.KPI_HEIGHT = 65
UI.STAT_CARD, UI.DEAL_DETAIL = 321.8, 158.9
UI.SURE_BAR, UI.SURE_TEXT = 39.5, 30.3

-- The bar before a row's Sure: as long as the chance, green, amber or red as its figure. `col` is
-- the Sure cell's index in each row's cols.
function UI.addSureBars(t, col)
    if not UI.theme then
        return
    end
    for _, r in ipairs(t.rows) do
        local cell = r.cols[col]
        local right = rawget(cell, "ffRight")
        local track = UI.theme.rect(r, "ARTWORK", 0, UI.theme.rgb.hair)
        track:SetSize(UI.SURE_BAR, 3.5)
        if right then
            -- Resale and All share the same rows. Keep the meter attached to
            -- the column as its width changes, without creating new textures.
            local row = r
            function cell.placeInColumn()
                local edge = cell.ffRight
                local extra = 7 * (rawget(cell, "marks") or 0)
                track:SetPoint("RIGHT", row, "RIGHT", edge - UI.SURE_TEXT - extra, 0)
                cell:ClearAllPoints()
                cell:SetPoint("RIGHT", row, "RIGHT", edge, UI.theme.TEXT_LIFT)
                cell:SetWidth(UI.SURE_TEXT + 6 + extra)
            end
            cell.placeInColumn()
        else
            track:SetPoint("LEFT", cell, "LEFT", 2, 0)
        end
        local fill = UI.theme.rect(r, "ARTWORK", 1, UI.theme.rgb.green)
        fill:SetHeight(3.5)
        fill:SetPoint("LEFT", track, "LEFT", 0, 0)
        r.sureBar = { track = track, fill = fill, cell = cell }
    end
end

-- `signs`: the letters written round the percent, "~" of an estimate, "?" of thin data and the chance of
-- the whole quantity.
function UI.paintSureBar(r, sure, signs)
    local bar = rawget(r, "sureBar")
    if not bar then
        return
    end
    local shown = U.finite(sure)
    signs = signs or 0
    if bar.ready and bar.value == sure and bar.signs == signs and bar.palette == UI.theme.rgb then
        return
    end
    bar.ready, bar.value, bar.signs, bar.palette = true, sure, signs, UI.theme.rgb
    bar.track:SetShown(shown)
    bar.fill:SetShown(shown and sure > 0)
    if shown then
        -- The meter moves over for each letter past "60%", or the text would run over it.
        local marks = signs + (sure >= 0.995 and 1 or 0)
        if (rawget(bar.cell, "marks") or 0) ~= marks and rawget(bar.cell, "placeInColumn") then
            bar.cell.marks = marks
            bar.cell.placeInColumn()
        end
        local rgb = UI.theme.rgb
        local c = sure >= 0.7 and rgb.green or sure >= 0.4 and rgb.amber or rgb.red
        bar.fill:SetColorTexture(c[1], c[2], c[3], 1)
        bar.fill:SetWidth(math.max(1, math.floor(UI.SURE_BAR * math.min(1, sure) + 0.5)))
    end
end
UI.insights = {}

-- A saved rule keeps its own quantity and limits. A new item opens a draft
-- so that navigating from another page cannot place an order.
function UI.shopLink(key, link, qty)
    local item = U.parseKey(key)
    if not item then
        return
    end
    if F.Shopping.saved(key) then
        UI.openShopping(key)
        return
    end
    UI.shopSelected = nil
    UI.openShopping()
    local name = U.linkName(link) or item.name or U.itemInfo(item.id) or ("item:" .. item.id)
    UI.shopItem:SetText(name)
    UI.shopDraft = { key = key, name = name }
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local price = F.Shopping.cheapest(key, history, F.Engine.clock()) or F.Market.usual(history[key])
    local merchant = F.Crafting.merchantPrice(item.id)
    if merchant and (not price or merchant < price) then
        price = merchant
    end
    local max = price and U.plainMoney(math.ceil(price)) or ""
    UI.common.giveLimits(name, max, tostring(math.max(1, qty or 1)))
    UI.openItemPicker()
    F.Trade.checkPrice(key)
end

function UI.checkProduct(id)
    if id and id > 0 and F.AH.isOpen() then
        local key = F.AH.keyFor(id)
        if key then
            F.Trade.checkPrice(key)
        end
    end
end

-- Quote one unit on the same basis as Selling, including expected lost
-- deposits. The minimum posting price is not evidence of a sale at that price.
function UI.saleLine(key, id, quote)
    local item = key and U.parseKey(key)
    id = id or item and item.id
    if not id or id <= 0 then
        return
    end
    local q = quote or item and F.Trade.quote(key, id) or {}
    local net = q.net
    if q.belowFloor then
        net = q.marketNet
    end
    local function amount(price)
        return U.finite(price) and U.money(math.floor(price + 0.5)) or "—"
    end
    local de = q.disenchant
    local requires = false
    if not de and (not item or item.kind == "gear") and not F.Disenchant.canDisenchant() then
        de = F.Disenchant.value(id)
        requires = de ~= nil
    end
    return UI.C.dim
        .. L("Net per item")
        .. "|r    "
        .. L("AH")
        .. " "
        .. amount(net)
        .. "    "
        .. L("Vendor")
        .. " "
        .. amount(q.vendor or F.AH.vendorPrice(id, true))
        .. "    "
        .. L("Disenchant")
        .. " "
        .. (de and "~" or "")
        .. amount(de)
        .. (requires and " " .. L("(requires Enchanting)") or "")
end

local CARD_PAD = 11.4

-- The link at the right of the chart card. `view.shopFrom`: a click on the item's name puts it on
-- the shopping list, from the pages whose own buttons do not.
local function historyLink(view, parent)
    local ink = UI.theme.rgb
    local history = CreateFrame("Button", nil, parent)
    local caption = text(history, "GameFontHighlightSmall")
    caption:SetFontObject(UI.theme.text("ForeverFlipItemLink", 11.4, ink.word))
    caption:SetText(L("Price history"))
    local arrow = history:CreateTexture(nil, "ARTWORK")
    UI.theme.asset(arrow, "icon-chevron-right", 14.9, 14.9)
    arrow:SetPoint("RIGHT")
    caption:SetPoint("RIGHT", arrow, "LEFT", -4.4, UI.theme.TEXT_LIFT)
    local function paint(c)
        caption:SetTextColor(c[1], c[2], c[3])
        arrow:SetVertexColor(c[1], c[2], c[3])
    end
    paint(ink.word)
    history:SetSize(math.ceil(UI.textWidth(caption, L("Price history"))) + 19.3, 21)
    history:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -CARD_PAD, -9.7)
    history:SetScript("OnClick", function()
        F.Engine.input()
        F.historyClick(view.itemTip, "RightButton")
    end)
    history:SetScript("OnEnter", function()
        paint(ink.white)
    end)
    history:SetScript("OnLeave", function()
        paint(ink.word)
    end)
    history:Hide()
    view.historyLink = history
end

-- The days and hours of a chart, in the addon's language: "22 Dec", and "Tue 22 Dec" or
-- "22 Dec 18:00" where one price is named. A day is counted in UTC, as the scans keep it.
local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
local WEEKDAYS = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }
local function dayAndMonth(t)
    return t.day .. " " .. L(MONTHS[t.month])
end
function UI.shortDay(day)
    return dayAndMonth(date("!*t", day * 86400))
end
UI.common.dayMonth = UI.shortDay
function UI.slotDay(slot, unit)
    if unit == 3600 then
        local t = date("*t", slot * unit)
        return string.format("%s %02d:00", dayAndMonth(t), t.hour)
    end
    local t = date("!*t", slot * 86400)
    return L(WEEKDAYS[t.wday]) .. " " .. dayAndMonth(t)
end
-- A price on a chart's scale: one unit, as short as it gets.
function UI.axisMoney(copper)
    return copper >= 10000 and string.format("%.2fg", copper / 10000)
        or copper >= 100 and string.format("%.1fs", copper / 100)
        or string.format("%dc", copper + 0.5)
end

-- A text that is only read in a hover.
local function words(value)
    return {
        SetText = function(_, text)
            value = text
        end,
        GetText = function()
            return value
        end,
    }
end

-- The open tab and the period of the pages' charts, one choice for all of them, and of the price
-- history window, which starts on a month.
UI.chartChoice = {
    detail = { mode = "history", range = "week" },
    history = { mode = "history", range = "month" },
}

-- The views of a chart in the order of its tabs.
local LAYERS = { "history", "buy", "sell", "sales" }

-- Repaints the plots that share `view`'s choice, and animates only the one the player looks at. Without
-- a `button` nothing on it changed.
local function repaint(view, button, back)
    for _, other in ipairs(UI.insights) do
        if other.choice == view.choice then
            other.paintView()
        end
    end
    if button then
        UI.common.transition(view.window or UI.frame, "tab", view.spark, button, back)
    end
end

-- A left click on a tab or on its fact lays that view over the ones already on the chart, a right
-- click (`off`) takes it away. The last one stays. The layers are of this card and its item alone
-- (view.over, dropped with the item in UI.fillInsight): any other item and card opens on the view
-- chosen last.
local function layChart(view, mode, off)
    local choice, on = view.choice, view.layers()
    local same = (on[mode] == true) ~= (off == true)
    if same and (off or choice.mode == mode) then
        return
    end
    local over, count, first = {}, 0, nil
    for _, id in ipairs(LAYERS) do
        if off and on[id] and id ~= mode or not off and (on[id] or id == mode) then
            over[id], count, first = true, count + 1, first or id
        end
    end
    if count == 0 then
        return
    end
    choice.mode = not off and mode or over[choice.mode] and choice.mode or first
    view.over = count > 1 and over or nil
    local button
    for _, tab in ipairs(view.tabs) do
        button = not same and tab.view == mode and tab or button
    end
    repaint(view, button, off)
end

-- The period under the charts, the same for every layer.
local function switchRange(view, range)
    local choice = view.choice
    local previous = choice.range
    if previous == range then
        return
    end
    choice.range = range
    local button, before, after
    for index, tab in ipairs(view.ranges) do
        if tab.range == range then
            button, after = tab, index
        elseif tab.range == previous then
            before = index
        end
    end
    repaint(view, button, before and after and after < before)
end

-- The detail under a table: the chart card with the item, its price and the chart, and the card of
-- four facts beside it, `bottom` above the foot of the page `p`. A page of another size says so in
-- `size`: `height`, the width of the facts' card (`card`), or `facts`, a card of its own for them.
-- The price history window has the item's name in a card over the chart (`head`), its edges `left` and
-- `right` of the window's, and itself as `window`.
function UI.buildInsight(p, bottom, size)
    bottom = bottom or UI.PAGE_FOOT + UI.PAGE_GAP
    size = size or {}
    local choice = UI.chartChoice[size.head and "history" or "detail"]
    local view = { choice = choice }
    local single = {}
    -- The views on the chart, by name: the layers of this item, or the one view chosen last.
    function view.layers()
        if view.over then
            return view.over
        end
        for _, id in ipairs(LAYERS) do
            single[id] = id == choice.mode or nil
        end
        return single
    end
    local detail, beside, compact = size.height or UI.DEAL_DETAIL, size.card or UI.STAT_CARD, size.facts
    local insight = CreateFrame("Frame", nil, p)
    insight:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", size.left or 0, bottom)
    insight:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", size.right or compact and 0 or -beside - UI.PAGE_GAP, bottom)
    insight:SetHeight(detail)
    UI.theme.panel(insight, UI.theme.rgb.panel, UI.theme.rgb.line)

    -- The item over its chart. The hover has its price now, the change and where the price is from.
    local head = size.head or insight
    local iconSize = size.head and 24.6 or 21
    local itemIcon = head:CreateTexture(nil, "ARTWORK")
    itemIcon:SetSize(iconSize, iconSize)
    itemIcon:SetPoint("TOPLEFT", head, "TOPLEFT", CARD_PAD, size.head and -7.9 or -9.7)
    UI.theme.itemRim(head, itemIcon)

    local itemName = text(head, "GameFontHighlight")
    itemName:SetPoint("LEFT", itemIcon, "RIGHT", 8, UI.theme.TEXT_LIFT)
    itemName:SetWordWrap(false)
    itemName:SetJustifyH("LEFT")
    view.window, view.nameSize = size.window, size.head and 12.3 or 13.2
    view.nameKey = size.head and "ForeverFlipHistoryItem" or "ForeverFlipInsightTitle"
    itemName:SetFontObject(UI.theme.strong(view.nameKey, view.nameSize, UI.theme.rgb.white))

    local itemPrice, itemChange, itemSource = words(), words(), words(L("Market reference"))
    local itemTip = CreateFrame("Button", nil, head)
    view.itemTip = itemTip
    itemTip:SetPoint("TOPLEFT", itemIcon, "TOPLEFT", 0, 3)
    itemTip:SetPoint("BOTTOMRIGHT", itemName, "BOTTOMRIGHT", 0, -3)
    itemTip:EnableMouse(true)
    itemTip:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    historyLink(view, insight)
    if not size.head then
        itemName:SetPoint("RIGHT", view.historyLink, "LEFT", -12, UI.theme.TEXT_LIFT)
    end
    itemTip:SetScript("OnClick", function(self, mouse)
        if mouse == "LeftButton" and view.shopFrom and self.key then
            F.Engine.input()
            UI.shopLink(self.key, self.link, view.qty)
            return
        end
        F.historyClick(self, mouse)
    end)
    itemTip:SetScript("OnEnter", function(self)
        local title = itemName:GetText()
        if GameTooltip and title and title ~= "" then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(title, 1, 0.82, 0, 1, true)
            local price, change, source = itemPrice:GetText(), itemChange:GetText(), itemSource:GetText()
            if price and price ~= "" then
                GameTooltip:AddDoubleLine(source or "", price .. "  " .. (change or ""), 0.8, 0.8, 0.8, 1, 1, 1)
            elseif source and source ~= "" then
                GameTooltip:AddLine(source, 0.8, 0.8, 0.8, true)
            end
            local sale = UI.saleLine(self.key, self.historyID)
            if sale then
                GameTooltip:AddLine(sale, 1, 1, 1, true)
            end
            if view.site then
                GameTooltip:AddLine(
                    string.format(L("Website price · %s · %s"), U.money(view.site.m), UI.age(view.site.at, true)),
                    0.8,
                    0.8,
                    1,
                    true
                )
                if view.median then
                    GameTooltip:AddLine(string.format(L("Displayed median · %s"), U.money(view.median)), 1, 1, 1, true)
                elseif view.localLow then
                    GameTooltip:AddLine(string.format(L("Last scan low · %s"), U.money(view.localLow)), 1, 1, 1, true)
                end
            end
            if view.coverage then
                GameTooltip:AddLine(view.coverage, 0.8, 0.8, 0.8, true)
                if view.site then
                    GameTooltip:AddLine(
                        string.format(
                            L("Each website download includes up to %d days of history."),
                            F.Market.MONTH_KEPT
                        ),
                        0.8,
                        0.8,
                        0.8,
                        true
                    )
                end
            end
            UI.tipShow(GameTooltip)
        end
    end)
    itemTip:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    -- The facts beside the chart: the best times, how fast it sells and how far the price moves,
    -- each a line icon, a grey name and the figure at the right.
    local card = compact or CreateFrame("Frame", nil, insight)
    if not compact then
        card:SetWidth(beside)
        card:SetPoint("TOPLEFT", insight, "TOPRIGHT", UI.PAGE_GAP, 0)
        card:SetPoint("BOTTOMLEFT", insight, "BOTTOMRIGHT", UI.PAGE_GAP, 0)
        UI.theme.panel(card, UI.theme.rgb.panel, UI.theme.rgb.line)
    end
    -- The small set of the facts, in a card of the page's own.
    local small = compact and not size.head
    local side, edge = small and 14 or compact and CARD_PAD or 15, small and 3.1 or compact and 0 or 6.6
    local metrics = CreateFrame("Frame", nil, card)
    metrics:SetPoint("TOPLEFT", card, "TOPLEFT", side, -edge)
    metrics:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -side, edge)
    local metricValues, metricCaptions, metricGlyphs, metricRules, metricNotes = {}, {}, {}, {}, {}
    local METRIC_VIEWS = { "buy", "sell", "sales", "history" }
    -- Short captions, because "Best time to buy" left "~Sun…" of the weekday and time; the hover
    -- tooltip keeps the full title.
    local metricLabels = { "Buy on", "Sell on", "Sells in", "Price swing" }
    local metricTitles = { "Best time to buy", "Best time to sell", "Sells in", "Price swing" }
    -- Each metric has the concept's line icon in front of its name.
    local metricIcons = { "time-buy", "time-sell", "clock", "swing" }
    local row = ((compact and size.factsHeight or detail) - 2 * edge) / #metricLabels
    -- The names, the figures and the small figures after them; a size smaller in a card of the page's own.
    local set = small and "Small" or ""
    local nameSize, figureSize, noteSize = small and 10.5 or 11.4, small and 10.5 or 11.4, small and 9.7 or 10.5
    for i, caption0 in ipairs(metricLabels) do
        local label = metricTitles[i]
        local y = (i - 0.5) * row
        local icon = metrics:CreateTexture(nil, "ARTWORK")
        UI.theme.asset(icon, "icon-" .. metricIcons[i], small and 12.3 or 14, small and 12 or 14)
        icon:SetPoint("LEFT", metrics, "TOPLEFT", 0, -y)
        local caption = text(metrics, "GameFontHighlightSmall")
        caption:SetPoint("LEFT", icon, "RIGHT", 8, UI.theme.TEXT_LIFT)
        caption:SetText(L(caption0))
        caption:SetFontObject(UI.theme.text("ForeverFlipInsightMetric" .. set .. i, nameSize, UI.theme.rgb.soft))
        -- Leave enough room for the translated weekday, time and percentage.
        if (caption:GetStringWidth() or 0) > 110 then
            caption:SetFontObject(UI.theme.text("ForeverFlipInsightCompact", 10.2, UI.theme.rgb.soft))
        end
        if i > 1 then
            metricRules[i] = UI.theme.rect(metrics, "ARTWORK", 0, UI.theme.rgb.rule)
        end
        local value = text(metrics, "GameFontHighlightSmall")
        -- A long value ("Tue morning −50.1%") stops before its caption instead of running into it.
        value:SetPoint("LEFT", caption, "RIGHT", 6, 0)
        value:SetJustifyH("RIGHT")
        value:SetWordWrap(false)
        value:SetFontObject(UI.theme.strong("ForeverFlipInsightValue" .. set, figureSize, UI.theme.rgb.white))
        local note = text(metrics, "GameFontHighlightSmall")
        note:SetPoint("RIGHT", metrics, "TOPRIGHT", 0, -y + UI.theme.TEXT_LIFT)
        note:SetFontObject(UI.theme.text("ForeverFlipInsightNote" .. set, noteSize, UI.theme.rgb.muted))
        note:SetWordWrap(false)
        metricNotes[i] = note
        metricValues[i] = value
        metricCaptions[i] = caption
        metricGlyphs[i] = icon
        -- The model's facts open their view of the chart on a click (.stat[data-cv]).
        local cv = METRIC_VIEWS[i]
        if cv then
            local hit = CreateFrame("Button", nil, metrics)
            hit:SetPoint("LEFT", metrics, "TOPLEFT", -4, -y)
            hit:SetPoint("RIGHT", metrics, "TOPRIGHT", 4, -y)
            hit:SetHeight(row)
            local glow = UI.theme.rect(hit, "HIGHLIGHT", 0, UI.theme.rgb.white, 0.04)
            glow:SetAllPoints(hit)
            if cv == "buy" or cv == "sell" then
                hit:SetScript("OnEnter", function(self)
                    if not GameTooltip or not view.timing then
                        return
                    end
                    local timing = view.timing
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    GameTooltip:SetText(L(label), 1, 0.82, 0, 1, true)
                    if timing.preliminary then
                        GameTooltip:AddLine(
                            string.format(
                                L("Site history · %d days · %d hourly prices"),
                                timing.model.dates,
                                timing.model.hours
                            ),
                            0.8,
                            0.8,
                            1,
                            true
                        )
                    end
                    local note = timing.flat and L("No clear price difference.")
                        or not timing.ready and L("Needs 4 weekdays and 2 observations in each of 3 parts of the day.")
                        or timing.preliminary and L(
                            "~ is a preliminary estimate. Weekdays use completed UTC days. Local time bands use the last 24 hours. Your own scans take priority in matching slots."
                        )
                        or timing.low and timing.low.from and L("Site history · two-week price by hour of day")
                        or L("Based on scans at different times of the week.")
                    GameTooltip:AddLine(note, 0.9, 0.9, 0.9, true)
                    UI.tipShow(GameTooltip)
                end)
                hit:SetScript("OnLeave", function()
                    if GameTooltip then
                        GameTooltip:Hide()
                    end
                end)
            elseif cv == "sales" then
                hit:EnableMouse(true)
                hit:SetScript("OnEnter", function(self)
                    local sale = view.siteDemand
                    if GameTooltip and sale then
                        GameTooltip:SetOwner(self, "ANCHOR_TOP")
                        GameTooltip:SetText(L("Sells in"), 1, 0.82, 0, 1, true)
                        if not sale.siteOnly and sale.at then
                            GameTooltip:AddLine("FF · " .. UI.age(sale.at, true), 0.8, 0.8, 1, true)
                        end
                        if sale.siteAt then
                            GameTooltip:AddLine(L("Site") .. " · " .. UI.age(sale.siteAt, true), 0.8, 0.8, 1, true)
                        end
                        GameTooltip:AddLine(UI.siteDemandNote(), 0.9, 0.9, 0.9, true)
                        GameTooltip:AddLine(L("Click to see observed sales quantity over time."), 0.9, 0.9, 0.9, true)
                        UI.tipShow(GameTooltip)
                    end
                end)
                hit:SetScript("OnLeave", function()
                    if GameTooltip then
                        GameTooltip:Hide()
                    end
                end)
                view.demandHit = hit
            end
            hit:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            hit:SetScript("OnClick", function(_, mouse)
                layChart(view, cv, mouse == "RightButton")
            end)
        end
    end

    -- Keep the secondary figure smaller and dimmer, leaving its measured
    -- width and a gap to the right of the main value.
    function view.setMetric(i, main, secondary)
        local note, value = metricNotes[i], metricValues[i]
        note:SetText(secondary or "")
        local inset = secondary and ((note:GetStringWidth() or 0) + 7) or 0
        value:SetPoint("RIGHT", metrics, "TOPRIGHT", -inset, -(i - 0.5) * row + UI.theme.TEXT_LIFT)
        value:SetText(main)
    end

    local chart = CreateFrame("Frame", nil, insight)
    chart:SetPoint("TOPLEFT", insight, "TOPLEFT", CARD_PAD, size.head and -9.6 or -36.9)
    chart:SetPoint("BOTTOMRIGHT", insight, "BOTTOMRIGHT", -CARD_PAD, 9.6)
    -- The same observation window drives all three chart views.
    local CHART_VIEWS = {
        { "history", "Price history", "History", "trending-up" },
        { "buy", "Best time to buy", "Buy time", "time-buy" },
        { "sell", "Best time to sell", "Sell time", "time-sell" },
        { "sales", "Sales quantity", "Sales", "chart-no-axes-column-increasing" },
    }
    local chartTabs = {}
    -- The views as one segmented bar over the chart: equal segments, each a line icon and a short
    -- name (the whole name on hover); the open one in a box of the accent. The bar always fits its
    -- width: a segment too narrow for its name keeps the icon alone.
    local ink = UI.theme.rgb
    -- What each view draws with, on the chart and in its tab, whichever views are on: the line, the
    -- cheapest and the dearest price among the bars, the units sold.
    local SHADES = { history = ink.word, buy = ink.green, sell = ink.amber, sales = ink.sales }
    local function segment(b, height, idle)
        b:SetHeight(height)
        local back = UI.theme.rect(b, "BACKGROUND", 0, ink.accentSoft)
        back:SetAllPoints(b)
        function b.mark(on, hover)
            local c = on and ink.accentSoft or idle
            back:SetShown(c ~= nil)
            if c then
                back:SetColorTexture(c[1], c[2], c[3], 1)
            end
            UI.theme.border(b, ink.blue, (on or hover) and 1 or 0)
            c = on and ink.word or hover and ink.white or ink.muted
            b.label:SetTextColor(c[1], c[2], c[3])
            if rawget(b, "glyph") then
                c = on and SHADES[b.view] or c
                b.glyph:SetVertexColor(c[1], c[2], c[3])
            end
        end
        b.line = {
            SetShown = function(_, on)
                b.mark(on)
            end,
        }
    end
    local tabFont = UI.theme.text("ForeverFlipChartSegment", 10.5, ink.muted)
    local tabFontOn = UI.theme.strong("ForeverFlipChartSegmentOn", 10.5, ink.word)
    local tabHeight, tabGap, tabIcon, tabSpace = 22, 2.6, 12.3, 5.3
    -- The plot stands between the range buttons and its price labels, over its dates. The bars have
    -- their summary over them and no price labels.
    local rangeWidth, rangeHeight, rangeGap = 42, 19.3, 2.6
    local plotTop, plotLeft, plotBottom = 28.1, 63.2, 17.6
    local CURVE_RIGHT, BARS_RIGHT, BARS_TOP = 56.2, 10.5, 18.4
    local rangeTabs, spark
    local layoutChartTabs
    local bar = CreateFrame("Frame", nil, chart)
    bar:SetPoint("TOPLEFT", chart, "TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", chart, "TOPRIGHT", 0, 0)
    bar:SetHeight(tabHeight)
    for i, v in ipairs(CHART_VIEWS) do
        local b = CreateFrame("Button", nil, bar)
        segment(b, tabHeight, ink.panel2)
        local glyph = b:CreateTexture(nil, "OVERLAY")
        UI.theme.asset(glyph, "icon-" .. v[4], tabIcon, tabIcon)
        b.glyph = glyph
        local fs = b:CreateFontString(nil, "OVERLAY")
        fs:SetFontObject(tabFont)
        fs:SetText(L(v[3]))
        fs:SetWordWrap(false)
        b.label = fs
        b.view = v[1]
        b:SetScript("OnEnter", function(self)
            local on = view.layers()[self.view] == true
            self.mark(on, true)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(L(v[2]), 1, 1, 1, 1, true)
                local hint = not on and "Left-click: add this chart over the ones shown."
                    or view.over and "Right-click: remove this chart."
                    or "Left-click another chart to add it over this one."
                GameTooltip:AddLine(L(hint), 0.9, 0.9, 0.9, true)
                GameTooltip:AddLine(L("Charts stay together until you open another item."), 0.6, 0.6, 0.6, true)
                UI.tipShow(GameTooltip)
            end
        end)
        b:SetScript("OnLeave", function(self)
            self.mark(view.layers()[self.view] == true)
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnClick", function(self, mouse)
            layChart(view, v[1], mouse == "RightButton")
            -- The hint says what the next click does.
            if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then
                self:GetScript("OnEnter")(self)
            end
        end)
        chartTabs[i] = b
    end

    -- Equal segments across the bar; the icon and name centred in each, the name dropped where it
    -- would not fit (measured on every layout: the client loads the font after the first measure).
    layoutChartTabs = function()
        local rawWidth = bar.GetWidth and bar:GetWidth()
        local width = rawWidth and tonumber(rawWidth) or 0
        if width <= 0 then
            rawWidth = chart.GetWidth and chart:GetWidth()
            width = rawWidth and tonumber(rawWidth) or 0
        end
        if width <= 0 then
            return
        end
        local each = (width - tabGap * (#chartTabs - 1)) / #chartTabs
        for i, b in ipairs(chartTabs) do
            b:ClearAllPoints()
            b:SetWidth(each)
            b:SetPoint("TOPLEFT", bar, "TOPLEFT", (i - 1) * (each + tabGap), 0)
            local words = tonumber((b.label:GetStringWidth())) or 0
            local named = words > 0 and words + tabIcon + tabSpace + 10 <= each
            b.label:SetShown(named)
            b.glyph:ClearAllPoints()
            b.glyph:SetPoint("CENTER", b, "CENTER", named and -(words + tabSpace) / 2 or 0, 0)
            if named then
                b.label:ClearAllPoints()
                b.label:SetPoint("LEFT", b.glyph, "RIGHT", tabSpace, UI.theme.TEXT_LIFT)
            end
        end
    end
    bar:SetScript("OnShow", function()
        layoutChartTabs()
    end)
    chart:SetScript("OnSizeChanged", function()
        layoutChartTabs()
    end)

    -- A dedicated column keeps the plot's mouse area off the range buttons.
    local RANGES = { { "hours", "24 h" }, { "week", "7 d" }, { "month", "30 d" } }
    local rangeFont = UI.theme.mono("ForeverFlipRangeTab", 10.5, ink.muted)
    rangeTabs = {}
    for i, v in ipairs(RANGES) do
        local b = CreateFrame("Button", nil, chart)
        segment(b, rangeHeight)
        local fs = b:CreateFontString(nil, "OVERLAY")
        fs:SetPoint("CENTER", b, "CENTER", 0, UI.theme.TEXT_LIFT)
        fs:SetFontObject(rangeFont)
        fs:SetText(UI.theme.caps(L(v[2])))
        b.label = fs
        b:SetWidth(rangeWidth)
        b:SetPoint("TOPLEFT", chart, "TOPLEFT", 0, -plotTop - (i - 1) * (rangeHeight + rangeGap))
        b.range = v[1]
        b:SetScript("OnEnter", function(self)
            self.mark(self.range == choice.range, true)
        end)
        b:SetScript("OnLeave", function(self)
            self.mark(self.range == choice.range)
        end)
        b:SetScript("OnClick", function()
            switchRange(view, v[1])
        end)
        rangeTabs[#rangeTabs + 1] = b
    end

    spark = CreateFrame("Frame", nil, chart)
    local placed
    -- `prices`: price labels at the right. `noted`: the bars' summary over the plot.
    local function placePlot(prices, noted)
        local place = (prices and 1 or 0) + (noted and 2 or 0)
        if placed == place then
            return
        end
        placed = place
        spark:SetPoint("TOPLEFT", chart, "TOPLEFT", plotLeft, -plotTop - (noted and BARS_TOP or 0))
        spark:SetPoint("BOTTOMRIGHT", chart, "BOTTOMRIGHT", prices and -CURVE_RIGHT or -BARS_RIGHT, plotBottom)
        if view.placeAxis then
            view.placeAxis(noted and BARS_TOP or 0)
        end
    end
    placePlot(true)
    -- The scrolling pages can change their right inset after construction, and the curve and the bars
    -- have their own insets: the edges are right before the size is.
    local function plotWidth()
        local left = spark.GetLeft and spark:GetLeft()
        local right = left and spark.GetRight and spark:GetRight()
        return right and right - left or spark:GetWidth() or 0
    end
    local function plotHeight()
        local top = spark.GetTop and spark:GetTop()
        local bottom = top and spark.GetBottom and spark:GetBottom()
        return bottom and top - bottom or spark:GetHeight() or 0
    end
    -- A line at every third of the plot, the lowest a little lighter.
    local sparkGrid = {}
    for i = 0, 3 do
        local grid = UI.theme.rect(spark, "BACKGROUND", -1, i == 0 and ink.hair or ink.rule)
        grid:SetHeight(1)
        sparkGrid[#sparkGrid + 1] = { texture = grid, fraction = i / 3 }
    end
    local function showGrid(shown)
        for _, entry in ipairs(sparkGrid) do
            entry.texture:SetShown(shown)
        end
    end
    local function layoutSparkGrid()
        local height = plotHeight()
        local pixel = 1 / (UI.theme.pixelRatio(spark) or 1)
        for _, entry in ipairs(sparkGrid) do
            local grid = entry.texture
            local offset = entry.fraction == 0 and -pixel or height * entry.fraction - pixel
            grid:SetHeight(pixel)
            grid:ClearAllPoints()
            grid:SetPoint("BOTTOMLEFT", spark, "BOTTOMLEFT", 0, offset)
            grid:SetPoint("BOTTOMRIGHT", spark, "BOTTOMRIGHT", 0, offset)
        end
    end

    -- The highest and the lowest price of the range at the right of the curve, at their own heights;
    -- the days (or hours) under the plot.
    local axis = {}
    -- `down`: how far the plot starts under the tabs' own gap.
    function view.placeAxis(down)
        for i, share in ipairs({ 0.061, 0.83 }) do
            local depth = plotTop + down + (detail - down - (size.head and 64.1 or 91.3)) * share
            axis[i]:SetPoint("RIGHT", chart, "TOPRIGHT", 0, -depth)
        end
    end
    for i = 1, 2 do
        local label = text(chart, "GameFontHighlightSmall")
        label:SetFontObject(UI.theme.mono("ForeverFlipChartAxis", 9.7, ink.muted))
        label:SetJustifyH("RIGHT")
        label:SetWordWrap(false)
        axis[i] = label
    end
    view.placeAxis(0)
    view.axis = axis
    local function setAxis(high, low)
        axis[1]:SetText(high and UI.axisMoney(high) or "")
        axis[2]:SetText(low and low ~= high and UI.axisMoney(low) or "")
    end
    local dates = {}
    view.dates = dates
    local function slotDate(d, unit)
        return unit == 3600 and date("%H:00", d * unit) or UI.shortDay(d)
    end
    -- Each slot has its own column, for the curve too. `marked` is the slot of the best price, `shade`
    -- its colour.
    local function setDates(first, last, unit, marked, shade)
        local width, shown = plotWidth(), 0
        local count = first and last and last - first + 1 or 0
        if width > 20 and count > 0 then
            local stride = count <= 7 and 1 or count <= 24 and 4 or 5
            for i = 0, count - 1 do
                if i == count - 1 or i % stride == 0 and (stride == 1 or i < count - 3) then
                    shown = shown + 1
                    local label = dates[shown]
                    if not label then
                        label = text(chart, "GameFontHighlightSmall")
                        label:SetFontObject(UI.theme.text("ForeverFlipChartDate", 9.7, ink.muted))
                        label:SetWordWrap(false)
                        dates[shown] = label
                    end
                    local c = first + i == marked and shade or ink.muted
                    label:SetTextColor(c[1], c[2], c[3])
                    label:SetText(slotDate(first + i, unit))
                    label:SetPoint("CENTER", spark, "BOTTOMLEFT", (i + 0.5) / count * width, -9.3)
                    label:Show()
                end
            end
        end
        for i = shown + 1, #dates do
            dates[i]:Hide()
        end
    end

    -- The curve: a straight stroke from price to price and the area under it filled, fading to the
    -- bottom. Pieces are made as the curve needs them and reused.
    local sparkLines, sparkFill = {}, {}
    local violet = ink.word
    local function smooth(piece)
        -- Snapping each slanted piece on its own leaves steps and gaps at the joins.
        if piece.SetSnapToPixelGrid then
            piece:SetSnapToPixelGrid(false)
        end
        if piece.SetTexelSnappingBias then
            piece:SetTexelSnappingBias(0)
        end
        return piece
    end
    local function stroke(i)
        local line = sparkLines[i]
        if not line then
            line = smooth(spark:CreateTexture(nil, "ARTWORK", nil, 1))
            line:SetTexture(UI.theme.PATH .. "stroke")
            sparkLines[i] = line
        end
        if rawget(line, "strokeR") ~= violet[1] or line.strokeG ~= violet[2] or line.strokeB ~= violet[3] then
            line:SetVertexColor(violet[1], violet[2], violet[3], 1)
            line.strokeR, line.strokeG, line.strokeB = violet[1], violet[2], violet[3]
        end
        return line
    end
    -- Under one stroke: a block up to its lower end and, over it, a triangle up to the higher one,
    -- made of a block by moving one of its upper corners onto the other.
    local function area(i)
        local fill = sparkFill[i]
        if not fill then
            fill = {
                smooth(UI.theme.rect(spark, "BACKGROUND", 0, ink.white)),
                smooth(UI.theme.rect(spark, "BACKGROUND", 0, ink.white)),
            }
            fill[1]:SetColorTexture(1, 1, 1, 1)
            fill[2]:SetColorTexture(1, 1, 1, 1)
            sparkFill[i] = fill
        end
        return fill
    end
    local function shade(block, c, low, high)
        if block.SetGradient and CreateColor then
            block:SetGradient("VERTICAL", CreateColor(c[1], c[2], c[3], low), CreateColor(c[1], c[2], c[3], high))
        else
            block:SetColorTexture(c[1], c[2], c[3], (low + high) / 2)
        end
    end
    local sparkDot = spark:CreateTexture(nil, "OVERLAY", nil, 2)
    sparkDot:SetTexture(UI.theme.PATH .. "dot")
    sparkDot:SetSize(5.4, 5.4)
    sparkDot:Hide()

    local insightEmpty = text(chart, "GameFontHighlightSmall")
    insightEmpty:SetPoint("TOPLEFT", chart, "TOPLEFT", plotLeft, -plotTop)
    insightEmpty:SetPoint("BOTTOMRIGHT", chart, "BOTTOMRIGHT", -BARS_RIGHT, 4)
    insightEmpty:SetFontObject(UI.theme.text("ForeverFlipInsightEmpty", 11.4, ink.muted))
    insightEmpty:SetJustifyH("CENTER")
    insightEmpty:SetWordWrap(true)
    insightEmpty:SetText(L("Select an item to see its prices."))
    view.insightEmpty = insightEmpty

    -- Display individual observed prices. The separate summary to the right is a
    -- forecast from the weekday model. Empty hours keep their place on the axis.
    -- The bars drawn are the first `used` of the pool. Kept by hour, the pool had gaps, and hiding it
    -- stopped at the first one: the bars after it stayed over the next item's chart.
    local bars, used = {}, 0
    local bands = {
        buy = UI.theme.rect(spark, "BACKGROUND", 0, ink.green, 0.1),
        sell = UI.theme.rect(spark, "BACKGROUND", 0, ink.amber, 0.1),
        sales = UI.theme.rect(spark, "BACKGROUND", 0, ink.sales, 0.1),
    }
    view.bars, view.bands = bars, bands
    local summary = text(chart, "GameFontHighlightSmall")
    summary:SetFontObject(UI.theme.text("ForeverFlipObserved", 10.5, ink.soft))
    summary:SetPoint("LEFT", chart, "TOPLEFT", plotLeft, -plotTop - 7)
    summary:SetPoint("RIGHT", chart, "TOPRIGHT", -BARS_RIGHT, -plotTop - 7)
    summary:SetJustifyH("CENTER")
    summary:SetWordWrap(false)
    view.summary = summary
    local function hideBars()
        summary:Hide()
        for _, band in pairs(bands) do
            band:Hide()
        end
        for i = 1, #bars do
            bars[i]:Hide()
        end
        used = 0
        view.slots, view.sold, view.extreme, view.slotCount, view.slotStart = nil, nil, nil, nil, nil
    end
    hideBars()
    -- Under this share of the plot's height nothing is drawn: the lowest price of the bars and the
    -- curve still stands over the bottom line.
    local FLOOR = 0.18
    -- Over prices, the units sold keep to the lower part of the plot, as the volume under a price line
    -- does: they have no scale of their own there, so the note under the pointer says how many.
    local SOLD_SHARE = 0.45
    local function column(x, width, height, c, level, alpha)
        used = used + 1
        local b = bars[used]
        if not b then
            b = UI.theme.rect(spark, "ARTWORK", 0, ink.line)
            bars[used] = b
        end
        if b.SetDrawLayer then
            b:SetDrawLayer("ARTWORK", level)
        end
        b:SetColorTexture(c[1], c[2], c[3], alpha or 1)
        b:SetSize(math.max(1, width), math.max(1, height))
        b:SetPoint("BOTTOM", spark, "BOTTOMLEFT", x, 0)
        b:Show()
    end
    -- The points by slot, the lowest and the highest. Of equal ones the most recent.
    local function sort(points)
        local slots, lo, hi = {}, nil, nil
        for _, p in ipairs(points) do
            slots[p.d] = p
            if not lo or p.v <= lo.v then
                lo = p
            end
            if not hi or p.v >= hi.v then
                hi = p
            end
        end
        return slots, lo, hi
    end
    -- What a view found, in words: "Observed low · Sat 5:00 · 2s 90c". `dated`: with its day.
    local function finding(mode, points, best, dated)
        local count = mode == "sales"
        if #points == 0 then
            return count and L("No recorded sales in this range.") or L("No prices in this range yet.")
        end
        local label = count
                and (#points == 1 and L("One sales observation") or best and L("Most sold") or L("Units sold"))
            or #points == 1 and L("Only one price")
            or not best and L("Same price")
            or mode == "sell" and L("Observed high")
            or L("Observed low")
        local shown = best or points[#points]
        local at = dated and (best or #points == 1) and UI.slotDay(shown.d, view.unit) .. " · " or ""
        local value = count and string.format(L("%d units"), math.floor(shown.v + 0.5))
            or (mode == "sell" and UI.C.warn or UI.C.good) .. U.exactMoney(shown.v) .. "|r"
        return label .. " · " .. at .. value
    end
    -- The bars of the views in `on`: hourly or daily prices with the cheapest and the dearest marked,
    -- and the units sold. `layered`: more than one view is on, so the prices keep the scale of the
    -- labels at the right, and of the line.
    local function drawBars(on, points, sold, first, last, layered)
        hideBars()
        local width, height = plotWidth(), plotHeight()
        if not first or width <= 20 or height < 20 or #points + #sold == 0 then
            return
        end
        local count = last - first + 1
        local step = width / count
        local wide = math.min(31.6, step * 0.76)
        local slots, lo, hi = sort(points)
        local units, least, most = sort(sold)
        local span = lo and hi.v - lo.v or 0
        local top = layered and height / 1.06 or height
        local best = {
            buy = on.buy and span > 0 and lo or nil,
            sell = on.sell and span > 0 and hi or nil,
            sales = on.sales and most and most.v > least.v and most or nil,
        }
        view.slotCount, view.slotStart = count, first
        view.slots, view.sold = (#points > 0 or not on.sales) and slots or units, on.sales and units or nil
        view.extreme = best[choice.mode] or best.buy or best.sell or best.sales
        for i = 1, count do
            local d, x = first + i - 1, (i - 0.5) * step
            local p, s = (on.buy or on.sell) and slots[d], on.sales and units[d]
            if p then
                local c = p == best.buy and SHADES.buy or p == best.sell and SHADES.sell or ink.chart
                -- Behind the line the prices step back, so the line is still the first thing read.
                local dim = on.history and c == ink.chart and 0.55 or 1
                column(x, wide, top * (span > 0 and FLOOR + (1 - FLOOR) * (p.v - lo.v) / span or 0.5), c, -1, dim)
            end
            if s then
                local c = s == best.sales and ink.salesTop or SHADES.sales
                column(x, p and wide * 0.5 or wide, height * (layered and SOLD_SHARE or 1) * s.v / most.v, c, 0)
            end
        end
        for mode, band in pairs(bands) do
            if best[mode] then
                local c = SHADES[mode]
                band:SetColorTexture(c[1], c[2], c[3], 0.1)
                band:SetSize(step, height)
                band:SetPoint("BOTTOM", spark, "BOTTOMLEFT", (best[mode].d - first + 0.5) * step, 0)
                band:Show()
            end
        end
        -- The days go when the findings are longer than the plot.
        for _, dated in ipairs({ true, false }) do
            local found = {}
            for _, mode in ipairs(LAYERS) do
                -- One price, or the same price everywhere, is said once.
                local again = mode == "sell" and on.buy and not best.sell
                if on[mode] and mode ~= "history" and not again then
                    local c = SHADES[mode]
                    local dot = layered
                            and string.format(
                                "|cff%02x%02x%02x•|r ",
                                c[1] * 255 + 0.5,
                                c[2] * 255 + 0.5,
                                c[3] * 255 + 0.5
                            )
                        or ""
                    found[#found + 1] = dot .. finding(mode, mode == "sales" and sold or points, best[mode], dated)
                end
            end
            summary:SetText(table.concat(found, "     "))
            if (tonumber((summary:GetStringWidth())) or 0) <= width then
                break
            end
        end
        summary:Show()
        setAxis(layered and hi and hi.v, layered and lo and lo.v)
        setDates(
            first,
            last,
            view.unit,
            not layered and view.extreme and view.extreme.d,
            on.sales and ink.salesTop or on.sell and SHADES.sell or SHADES.buy
        )
        showGrid(true)
        insightEmpty:Hide()
    end

    for k, v in pairs({
        frame = insight,
        icon = itemIcon,
        name = itemName,
        source = itemSource,
        price = itemPrice,
        change = itemChange,
        metrics = metricValues,
        spark = spark,
        lines = sparkLines,
        dot = sparkDot,
        empty = insightEmpty,
        captions = metricCaptions,
    }) do
        view[k] = v
    end

    -- A refresh can return a new array for the same prices. Compare the
    -- samples themselves, including edits to an existing hour or day.
    local curveState, visiblePieces = nil, 0
    local function sameCurve(points, from, to, width, height)
        local s = curveState
        if
            not s
            or s.width ~= width
            or s.height ~= height
            or s.first ~= from
            or s.last ~= to
            or s.palette ~= UI.theme.rgb
            or #s ~= #points
            or s.r ~= violet[1]
            or s.g ~= violet[2]
            or s.b ~= violet[3]
        then
            return false
        end
        for i, p in ipairs(points) do
            if p.v ~= s[i].v or p.d ~= s[i].d then
                return false
            end
        end
        return true
    end
    local function trimCurve(count)
        for i = count + 1, visiblePieces do
            sparkLines[i]:Hide()
            sparkFill[i][1]:Hide()
            sparkFill[i][2]:Hide()
        end
        visiblePieces = count
    end

    -- `from`, `to`: the range's first and last slot. Given, each point stands in the middle of its
    -- own slot, so a few hours of prices fill only their part of the 24 hours; without, the points
    -- share the width.
    local function drawSpark(points, from, to)
        points = points or {}
        view.drawn = points
        local width, height = plotWidth(), plotHeight()
        if #points == 0 or not width or not height or width < 4 or height < 4 then
            curveState, view.xy = nil, nil
            trimCurve(0)
            sparkDot:Hide()
            showGrid(false)
            setAxis()
            setDates()
            insightEmpty:SetShown(true)
            return
        end
        if sameCurve(points, from, to, width, height) then
            return
        end
        showGrid(true)
        local state = {
            width = width,
            height = height,
            palette = UI.theme.rgb,
            first = from,
            last = to,
            r = violet[1],
            g = violet[2],
            b = violet[3],
        }
        local low, high = points[1].v, points[1].v
        for _, point in ipairs(points) do
            low, high = math.min(low, point.v), math.max(high, point.v)
        end
        setAxis(high, low)
        setDates(from or points[1].d, to or points[#points].d, view.unit or 86400)
        -- A price that never changed is a line across the middle. The highest stands a little under
        -- the top, so that the stroke and the last point's dot stay inside the plot.
        local span = high - low
        local xy, peak = {}, 0
        local timed = from and to and to >= from
        for i, point in ipairs(points) do
            state[i] = { d = point.d, v = point.v }
            local share = timed and (point.d - from + 0.5) / (to - from + 1) or (i - 0.5) / #points
            local level = span > 0 and FLOOR + (1 - FLOOR) * (point.v - low) / span or 0.5
            xy[i] = { x = math.max(0, math.min(1, share)) * width, y = height * level / 1.06 }
            peak = math.max(peak, xy[i].y)
        end
        local accent = ink.blue
        local function depth(y)
            return 0.02 + 0.34 * y / peak
        end
        for i = 1, #xy - 1 do
            local a, b = xy[i], xy[i + 1]
            local dx, dy = b.x - a.x, b.y - a.y
            local line = stroke(i)
            line:SetSize(math.sqrt(dx * dx + dy * dy) + 0.8, 4)
            if line.SetRotation then
                line:SetRotation(math.atan2 and math.atan2(dy, dx) or math.atan(dy / (dx == 0 and 0.0001 or dx)))
            end
            -- The anchor is always CENTER. Moving that point replaces
            -- its offsets without invalidating the entire attachment.
            line:SetPoint("CENTER", spark, "BOTTOMLEFT", (a.x + b.x) / 2, (a.y + b.y) / 2)
            line:Show()
            local under, over = math.min(a.y, b.y), math.max(a.y, b.y)
            local block, corner = area(i)[1], area(i)[2]
            block:SetSize(math.max(0.1, dx), under)
            block:SetPoint("BOTTOMLEFT", spark, "BOTTOMLEFT", a.x, 0)
            shade(block, accent, depth(0), depth(under))
            block:Show()
            local slanted = over - under > 0.05 and corner.SetVertexOffset ~= nil
            corner:SetShown(slanted)
            if slanted then
                corner:SetSize(math.max(0.1, dx), over - under)
                corner:SetPoint("BOTTOMLEFT", spark, "BOTTOMLEFT", a.x, under)
                -- 1 is the upper left corner, 3 the upper right one.
                corner:SetVertexOffset(1, dy > 0 and dx or 0, 0)
                corner:SetVertexOffset(3, dy > 0 and 0 or -dx, 0)
                shade(corner, accent, depth(under), depth(over))
            end
        end
        trimCurve(#xy - 1)
        curveState, view.xy = state, xy
        local last = xy[#xy]
        sparkDot:SetVertexColor(violet[1], violet[2], violet[3])
        sparkDot:ClearAllPoints()
        sparkDot:SetPoint("CENTER", spark, "BOTTOMLEFT", last.x, last.y)
        sparkDot:Show()
        insightEmpty:Hide()
    end
    view.draw = drawSpark
    view.tabs, view.ranges = chartTabs, rangeTabs

    -- The chart answers the mouse: the slot under it lights up with a line through its middle, and a
    -- note at the top says when that was and what the item cost then.
    local hoverBand = UI.theme.rect(spark, "BACKGROUND", 1, ink.word, 0.12)
    local hoverLine = UI.theme.rect(spark, "OVERLAY", 1, ink.word, 0.7)
    hoverLine:SetWidth(1)
    hoverBand:Hide()
    hoverLine:Hide()
    local hoverDot = spark:CreateTexture(nil, "OVERLAY", nil, 2)
    hoverDot:SetTexture(UI.theme.PATH .. "dot")
    hoverDot:SetSize(5.4, 5.4)
    hoverDot:Hide()
    local TIP_WIDTH = 163
    local tip = CreateFrame("Frame", nil, chart)
    tip:SetFrameLevel((chart:GetFrameLevel() or 1) + 5)
    tip:SetHeight(23)
    UI.theme.surface(tip, ink.ink, ink.hair)
    local tipText = text(tip, "GameFontHighlightSmall")
    tipText:SetFontObject(UI.theme.text("ForeverFlipChartTip", 10.5, ink.white))
    tipText:ClearAllPoints()
    tipText:SetPoint("CENTER", tip, "CENTER", 0, UI.theme.TEXT_LIFT)
    tip:Hide()
    view.chartTip = tip
    view.chartTipText = tipText
    -- The middle of the slot under the pointer, what it says, how wide the slot is and how high its
    -- point stands on the curve.
    local function hoverPoint(cx)
        local on = view.layers()
        if view.over or not on.history then
            local step = view.slots and plotWidth() / view.slotCount
            if not step or step <= 0 or cx < 0 or cx > plotWidth() then
                return
            end
            local index = math.min(view.slotCount - 1, math.floor(cx / step))
            local d = view.slotStart + index
            local s = view.sold and view.sold[d]
            local p = view.slots ~= view.sold and view.slots[d]
            local external = p and p.auctionator
                or not on.sales and view.unit == 86400 and view.h.externalDays and view.h.externalDays[d]
            local source = external and "Auctionator · " or (p or s) and (p or s).site and L("Site") .. " · " or ""
            local shown = p and U.exactMoney(p.v)
            if s then
                local units = string.format(L("%d units sold"), math.floor(s.v + 0.5))
                shown = shown and shown .. " · " .. units or units
            end
            local py
            for i, point in ipairs(p and on.history and view.xy and view.drawn or {}) do
                py = point.d == d and view.xy[i].y or py
            end
            return step * (index + 0.5),
                source .. UI.slotDay(d, view.unit) .. " · " .. (shown or L("No observation")),
                step,
                py
        end
        local xy, points = view.xy, view.drawn
        if not xy or not points or #xy == 0 then
            return
        end
        local step
        if curveState.first and curveState.last and curveState.last > curveState.first then
            step = curveState.width / (curveState.last - curveState.first + 1)
            if cx < xy[1].x - step / 2 or cx > xy[#xy].x + step / 2 then
                return
            end
        end
        local best, gap = 1, math.huge
        for i, p in ipairs(xy) do
            local d = math.abs(p.x - cx)
            if d < gap then
                best, gap = i, d
            end
        end
        local external = points[best].auctionator
            or view.h and view.h.externalDays and view.unit == 86400 and view.h.externalDays[points[best].d]
        local source = external and "Auctionator · " or points[best].site and L("Site") .. " · " or ""
        return xy[best].x,
            source .. UI.slotDay(points[best].d, view.unit) .. " · " .. U.money(points[best].v),
            step or curveState.width / #xy,
            xy[best].y
    end
    local lastX, lastDetail, lastWidth
    local function hideTip()
        if not lastX then
            return
        end
        lastX, lastDetail, lastWidth = nil, nil, nil
        hoverLine:Hide()
        hoverBand:Hide()
        hoverDot:Hide()
        summary:SetAlpha(1)
        tip:Hide()
    end
    local function hover()
        if not GetCursorPosition then
            return
        end
        local scale = spark:GetEffectiveScale() or 1
        local px, detail, step, py = hoverPoint(GetCursorPosition() / scale - (spark:GetLeft() or 0))
        if not px then
            return hideTip()
        end
        local width = plotWidth()
        if px == lastX and detail == lastDetail and width == lastWidth then
            return
        end
        lastX, lastDetail, lastWidth = px, detail, width
        hoverLine:ClearAllPoints()
        hoverLine:SetPoint("TOP", spark, "TOPLEFT", px, 0)
        hoverLine:SetPoint("BOTTOM", spark, "BOTTOMLEFT", px, 0)
        hoverLine:Show()
        hoverBand:ClearAllPoints()
        hoverBand:SetPoint("TOP", spark, "TOPLEFT", px, 0)
        hoverBand:SetPoint("BOTTOM", spark, "BOTTOMLEFT", px, 0)
        hoverBand:SetWidth(step)
        hoverBand:Show()
        hoverDot:SetShown(py ~= nil)
        if py then
            hoverDot:SetVertexColor(violet[1], violet[2], violet[3])
            hoverDot:SetPoint("CENTER", spark, "BOTTOMLEFT", px, py)
        end
        -- The note takes the place of the bars' summary.
        summary:SetAlpha(0)
        tipText:SetText(detail)
        local w = math.max(TIP_WIDTH, (tonumber((tipText:GetStringWidth())) or 80) + 18)
        tip:SetWidth(w)
        local x = math.max(0, math.min(width - w, px - w / 2))
        tip:ClearAllPoints()
        tip:SetPoint("TOPLEFT", spark, "TOPLEFT", x, summary:IsShown() and 19.3 or 0)
        tip:Show()
    end
    if spark.EnableMouse then
        spark:EnableMouse(true)
    end
    spark:SetScript("OnEnter", function(self)
        self:SetScript("OnUpdate", hover)
        hover()
    end)
    local function stopHover(self)
        self:SetScript("OnUpdate", nil)
        hideTip()
    end
    spark:SetScript("OnLeave", stopHover)
    spark:SetScript("OnHide", stopHover)
    -- The prices of the chosen range (Market.rangePrices); the 14 days of the facts stay as they are.
    local function pricePoints()
        if not view.h then
            return view.points or {}, 86400
        end
        return F.Market.rangePrices(view.h, view.now or 0, choice.range, view.site)
    end
    local function salesPoints()
        if not view.h then
            return view.points or {}, 86400
        end
        -- A display-only history can be made from Auctionator lows. Prefer the original
        -- history for demand, but fall back to the display table when a page supplied only
        -- one of them. This keeps the Sales tab populated on every insight card that has the
        -- same item's scan data.
        local points, unit, from, to
        for _, source in ipairs({ view.salesHistory or view.h, view.h }) do
            points, unit, from, to = F.Market.salesPoints(source, view.now or 0, choice.range)
            if #points > 0 then
                break
            end
        end
        return points, unit, from, to
    end
    -- Draws every layer from the same period. Returns the points of the view chosen last, for the words
    -- under the item's name.
    local drawnLayers
    local function draw()
        local on, layered = view.layers(), view.over ~= nil
        local points, sold = {}, {}
        local unit, from, to
        if on.sales then
            sold, unit, from, to = salesPoints()
        end
        if on.history or on.buy or on.sell then
            points, unit, from, to = pricePoints()
        end
        view.unit = unit
        placePlot(on.history or layered, layered or not on.history)
        local key = table.concat({
            on.history and "h" or "",
            on.buy and "b" or "",
            on.sell and "s" or "",
            on.sales and "q" or "",
        })
        if key ~= drawnLayers then
            -- The same line over other bars has other labels and days around it.
            drawnLayers, curveState = key, nil
        end
        hideBars()
        drawSpark(on.history and points or {}, from, to)
        if layered or not on.history then
            drawBars(on, points, sold, from, to, layered)
        end
        local front = choice.mode
        for i = #LAYERS, 1, -1 do
            front = not on[choice.mode] and on[LAYERS[i]] and LAYERS[i] or front
        end
        view.drawn = (front == "sales" or #points == 0 and on.sales) and sold or points
        return front, front == "sales" and sold or points, from, to, #points + #sold
    end
    -- Shows the views that are on: the curve of the days, the hourly or daily prices, the units sold.
    function view.paintView()
        local on = view.layers()
        -- The facts of the open views in violet, as the model's .stat.on.
        for i, caption in ipairs(metricCaptions) do
            local lit = on[METRIC_VIEWS[i]]
            local c = lit and UI.theme.rgb.word or UI.theme.rgb.soft
            caption:SetTextColor(c[1], c[2], c[3])
            local glyph = lit and UI.theme.rgb.word or UI.theme.rgb.muted
            metricGlyphs[i]:SetVertexColor(glyph[1], glyph[2], glyph[3])
            if metricRules[i] then
                UI.theme.panelRule(metricRules[i], card, edge + (i - 1) * row, side, -side, UI.theme.rgb.rule)
            end
        end
        for _, b in ipairs(chartTabs) do
            local lit = on[b.view] == true
            b.label:SetFontObject(lit and tabFontOn or tabFont)
            b.mark(lit)
        end
        layoutChartTabs()
        hideTip()
        for _, b in ipairs(rangeTabs) do
            b.mark(b.range == choice.range)
        end
        local mode, points, from, to, all = draw()
        layoutSparkGrid()
        local source = view.baseSource
        view.coverage = nil
        if from and to then
            local label = view.unit == 3600 and L("%d/%d h") or L("%d/%d days")
            view.coverage = string.format(label, #points, to - from + 1)
            if mode == "sales" and #points > 0 then
                local own, site
                for _, point in ipairs(points) do
                    own, site = own or not point.site, site or point.site
                end
                source = (site and (own and L("FF + Site") or L("Site")) or "FF") .. " · " .. view.coverage
            elseif view.siteLabel then
                source = view.siteLabel .. " · " .. view.coverage
            end
        end
        if all == 0 then
            view.empty:SetText(
                mode == "sales"
                        and view.h
                        and view.unit == 3600
                        and L("No hourly sales yet: they come with the site's hourly updates.")
                    -- Est./day can come from listings that went away or the site's estimate,
                    -- not from counted sales: say so, or the empty chart reads as a bug.
                    or mode == "sales" and view.h and type(view.estimate) == "number" and string.format(
                        L("No recorded sales in this range. Est./day %s is an estimate, not counted sales."),
                        string.format("~%.1f", view.estimate)
                    )
                    or mode == "sales" and view.h and L("No recorded sales in this range.")
                    or view.emptyText
                    or view.site and view.unit == 3600 and L("No hourly prices in the last 24 hours.")
                    or view.h and L("No prices in this range yet.")
                    or L("Select an item to see its prices.")
            )
        end
        if source and source ~= view.source:GetText() then
            view.source:SetText(source)
        end
    end
    layoutSparkGrid()
    spark:SetScript("OnSizeChanged", function()
        layoutSparkGrid()
        draw()
    end)

    layoutChartTabs()
    UI.insights[#UI.insights + 1] = view
    return view
end

-- The main action shares the Deals footer's footprint. Wider translations
-- and enabled actions use the normal resizable button surface.
function UI.strategyAction(bar, label, onClick)
    local action = button(bar, label, 132, onClick)
    action:SetHeight(UI.PAGE_ROW)
    UI.theme.variant(action, "primary", true)
    return action
end

-- The panel `above` the chart (a recipe's materials) is there while something is selected: the
-- tables `lists` end over it, or over the chart without it.
function UI.strategyLayout(page, lists, above)
    local base = UI.PAGE_FOOT + UI.DEAL_DETAIL + 2 * UI.PAGE_GAP
    above:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, base)
    above:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, base)
    local expanded
    return function(details)
        local selected = details and true or false
        if selected == expanded then
            return
        end
        expanded = selected
        above:SetShown(selected)
        for _, list in ipairs(lists) do
            list:SetPoint(
                "BOTTOMRIGHT",
                page,
                "BOTTOMRIGHT",
                0,
                base + (selected and above.layoutHeight + UI.PAGE_GAP or 0)
            )
        end
    end
end

-- Keep the same sorted order for keyboard and mouse selection.
function UI.dealKey(key)
    if UI.section ~= "deals" or UI.capturing or (GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()) then
        return false
    end
    if key == "DOWN" or key == "UP" then
        local list, step = UI.dealSorted or {}, key == "DOWN" and 1 or -1
        local index = step == 1 and 0 or #list + 1
        for i, d in ipairs(list) do
            if d.key == UI.selected then
                index = i
                break
            end
        end
        local from = index
        index = index + step
        -- A row of another page cannot be selected here.
        while list[index] and list[index].info do
            index = index + step
        end
        index = list[index] and index or from
        if not list[index] then
            return false
        end
        local view = UI.dealView()
        view.offset = math.max(index - view.size, math.min(view.offset or 0, index - 1))
        UI.selectDeal(list[index].key, true)
    elseif key == "ESCAPE" and F.Trade.op and (F.Trade.op.state == "quote" or F.Trade.op.state == "quoted") then
        F.Trade.cancel()
        UI.refresh()
    elseif key == "ENTER" and UI.selected and UI.buyButton:IsEnabled() then
        UI.buyDeal(UI.selected)
    elseif key == "DELETE" and UI.selected then
        UI.ignoreButton:Click()
    else
        return false
    end
    return true
end

-- Wheel/drag can reuse the displayed order until an event or clock tick.
-- Keep the full refresh for pending trades.
local function scrollDeals(view)
    if
        F.Engine.dirty
        or F.Engine.urgent
        or F.Trade.op
        or UI.section ~= "deals"
        or view ~= UI.dealView()
        or not UI.dealSorted
        or view.sortedAt ~= F.Engine.clock()
        or view.sourceCount ~= #F.Deals.list
        or view.total - (view.infos or 0) ~= #F.Deals.list
        or UI.dealPage
        or UI.revealDeal
    then
        return false
    end
    UI.refreshDeals(view)
    return true
end

-- The figures under a deal list (Deals and Bids), filled by the page's refresh.
-- What the rows of All are, so its foot adds up to the number on the tab: the sums beside it are of
-- the deals only. nil when every row is a deal.
function UI.common.allRows(deals, reviews, others)
    if reviews == 0 and others == 0 then
        return nil
    end
    local parts = { deals == 1 and L("1 deal") or string.format(L("%d deals"), deals) }
    if reviews > 0 then
        parts[#parts + 1] = string.format(L("%d to review"), reviews)
    end
    if others > 0 then
        parts[#parts + 1] = string.format(L("%d on other pages"), others)
    end
    return table.concat(parts, " · ")
end

local function dealFigures()
    return { {}, { L("Cost") }, { L("Profit"), "green" }, { L("Expected") } }
end

local function costAndProfit(tiles, cost, profit, vendor)
    local purse = GetMoney and GetMoney() or 0
    local share = cost > 0 and purse > 0 and string.format(L("%d%% of your gold"), UI.pct(cost / purse))
    local roi = cost > 0 and string.format(L("return %d%%"), UI.pct(profit / cost))
    tiles[2]:set(U.tableMoney(cost), nil, share or L("purchase cost"))
    tiles[3]:set(
        U.tableMoney(profit),
        profit < 0 and UI.theme.rgb.red or nil,
        roi or L(vendor and "based on vendor prices" or "after fees")
    )
end

function UI.createDeals(p)
    if p.EnableKeyboard and p.SetPropagateKeyboardInput then
        p:EnableKeyboard(true)
        p:SetPropagateKeyboardInput(true)
        p:SetScript("OnKeyDown", function(self, key)
            if InCombatLockdown and InCombatLockdown() then
                return
            end
            self:SetPropagateKeyboardInput(not UI.dealKey(key))
        end)
    end
    UI.filter, UI.dealPage = "all", 1
    UI.dealSort, UI.dealDescending = 5, true
    local list = UI.pageList(p, 0, true, UI.PAGE_FOOT)
    p.ffFilterList = list
    -- The columns every deal shares. A vendor deal is sure money and is read on its own figures:
    -- Qty and Cost are the whole offer on the shelf (an offer too dear to buy is still shown), Buy
    -- at and Sells at are prices of one unit, and Profit is what the deal brings once it is sold.
    local DEAL_COLUMNS = {
        { "Name" },
        { "Qty", 52.1 },
        { "Avg each", 98.3, money = true },
        { "Sells at", 98.3, money = true },
        { "Profit", 143, money = true },
        { "Est./day", 96.4 },
        { "Sure", 127 },
        { "Status", 78.7 },
    }
    -- To vendor: the same figures without the resale ones (a vendor deal has no Est./day and no
    -- Sure, it is paid at once) and with Cost, the money the whole lot asks for.
    local VENDOR_COLUMNS = {
        { "Name" },
        { "Qty", 52.1 },
        { "Avg each", 111, money = true },
        { "Sells at", 111, money = true },
        { "Cost", 124, money = true },
        { "Profit/unit", 108, money = true },
        { "Profit/all", 118, money = true },
        { "Status", 88 },
    }
    -- A column click sorts by that column, a second click on the same one reverses it. Names start A
    -- to Z; the figures that mean "the bigger the better" start with the largest (Profit, Est./day
    -- and Sure on the general page; Cost and both profits on the vendor page). Status starts with the
    -- actionable deals (its own order, see sortValue). The two layouts number their columns
    -- differently (the vendor page has Cost where the other has Est./day and Sure), so the filter is
    -- remembered with the index.
    local BIG_FIRST = { all = { 5, 6, 7 }, vendor = { 5, 6, 7 } }
    local function onSort(index)
        if UI.dealSort == index and UI.dealSortView == UI.filter then
            UI.dealDescending = not UI.dealDescending
        else
            UI.dealSort, UI.dealSortView = index, UI.filter
            UI.dealDescending = false
            for _, column in ipairs(BIG_FIRST[UI.filter] or BIG_FIRST.all) do
                if index == column then
                    UI.dealDescending = true
                end
            end
        end
        UI.dealPage = 1
        UI.refresh()
    end
    UI.dealTables = {}
    local function pick(row, key)
        local info = rawget(row, "ffInfo") -- a row of another page opens it
        if info then
            UI.common.openInfo(info)
            return
        end
        UI.selectDeal(key or row.key, true)
    end
    UI.dealTable = table_(list, DEAL_COLUMNS, DEAL_ROWS, pick, onSort, DEAL_SIZE)
    UI.dealTables.all = UI.dealTable
    UI.common.poolRows(UI.dealTable)
    UI.addSureBars(UI.dealTable, 6)
    UI.vendorTable = table_(list, VENDOR_COLUMNS, DEAL_ROWS, pick, onSort, DEAL_SIZE)
    UI.dealTables.vendor = UI.vendorTable
    UI.common.poolRows(UI.vendorTable)
    UI.dealTable.redraw, UI.vendorTable.redraw = scrollDeals, scrollDeals
    UI.kpis = UI.tableFoot(list, { UI.dealTable, UI.vendorTable }, dealFigures())
    -- Which table is on screen for the chosen filter.
    function UI.dealView()
        return UI.filter == "vendor" and UI.vendorTable or UI.dealTable
    end
    -- All, Resale and Market reset share the same columns and hit targets.
    function UI.showDealTable()
        for _, t in pairs(UI.dealTables) do
            t.show(t == UI.dealView())
        end
    end
    UI.showDealTable()
    -- Header tooltips: what Sells at and Est./day are made of. `values` (optional) gives the numbers
    -- of a body written as a format, read when the tooltip opens (the cut depends on the house).
    local function headerTip(header, title, body, values)
        header:SetScript("OnEnter", function(self)
            if GameTooltip then
                local shown = values and string.format(L(body), values()) or L(body)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(L(title) .. "\n\n" .. shown, 1, 1, 1, 1, true)
                UI.tipShow(GameTooltip)
            end
        end)
        header:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
    end
    headerTip(
        UI.dealTable.headers[4],
        "Sells at",
        "The price to sell one unit at: list it at this price on the auction house (a vendor deal: what a merchant pays for one). For a resale it is just below the next other seller, at most the usual price and at most what a quarter of the sales seen reached; only as many units as sell in a day at that price are bought. Profit counts the %d%% cut and the deposits. * means no sales were seen yet: the price is only the asking price (vendor deal: the price less the safety margin).",
        function()
            return UI.pct(F.Market.CUT)
        end
    )
    headerTip(
        UI.dealTable.headers[3],
        "Avg each",
        "Average price per unit across all lots. ~ marks a rounded average. The total uses exact prices. Confirm shows the final auction house quote."
    )
    UI.vendorTable.headers[3]:SetScript("OnEnter", UI.dealTable.headers[3]:GetScript("OnEnter"))
    UI.vendorTable.headers[3]:SetScript("OnLeave", UI.dealTable.headers[3]:GetScript("OnLeave"))
    headerTip(
        UI.dealTable.headers[5],
        "Profit",
        "What the deal earns once every unit sells at its Sells at price, after the cut and with the deposits counted as lost (a post that sells gets its deposit back, so the line under the table also shows that figure). Sorting by it puts the largest profit first; to weigh it by the chance of a sale, sort by Sure. The line under the table adds the expected sum."
    )
    headerTip(
        UI.dealTable.headers[6],
        "Est./day",
        "Est./day measures demand in units per day near the selling price. Sure shows the probability of selling.\n\nLocal estimates track purchases at 85% of the price or higher across full scans. A partial purchase carries more weight than a whole lot disappearing. Short samples are smoothed.\n\nSite estimates follow every lot in Blizzard's hourly data. A lot its seller took down can still look like a sale. It stands until your own scans have watched the item for longer than the site has.\n\nOrange marks uncertain estimates and grey marks data over 3 hours old. Zero means no measured purchases and a dash means unknown."
    )
    headerTip(
        UI.dealTable.headers[7],
        "Sure",
        "How sure the deal is to pay back at its Sells at price: the chance that real buyers take a lot listed at that price within 2 days. It is about one unit, however many you buy. The chance that all of them sell, with those you hold, follows after a slash or stands in the deal's tooltip.\n\nIt counts the purchases seen at 85% of the price or more, and the cheaper lots that sell before yours. A whole lot that vanished counts half, because another reseller may have taken it. Until someone is seen paying the price, it stays at 50% or less, or 60% when the site counted sales. Stock of the item that did not sell lowers Sure. Old sales data lowers it slowly, by half in 30 days, so its age is shown beside it.\n\nGreen 70% and more, yellow 40%, red below. Vendor deals: 100% (a merchant pays at once). Disenchant deals: the chance that the materials are worth at least what you pay."
    )
    -- The vendor page has its own headers (Cost in place of Est./day and Sure).
    headerTip(
        UI.vendorTable.headers[5],
        "Cost",
        "The exact total for the whole offer. Avg each can be rounded. If your wallet only covers part of it, the purchase bar shows how many units you can buy and their total."
    )
    headerTip(
        UI.vendorTable.headers[6],
        "Profit/unit",
        "Vendor payout per unit minus the average cost per unit. There is no auction house fee or deposit."
    )
    headerTip(
        UI.vendorTable.headers[7],
        "Profit/all",
        "What the whole offer earns once a merchant has bought every unit of it."
    )
    UI.dealInsight = UI.buildInsight(p)

    local bar = UI.actionBar(p)
    UI.dealBar = bar
    -- Between the buttons: what the page waits for, or the selected deal's details, one line at a
    -- time. The wheel reads on and the hover has all of them.
    local hint = bar.middle
    UI.dealHint = hint
    bar.text:Hide()
    UI.dealBox = UI.scrollText(hint, 1, 13, 0, 20, 14, 0)
    UI.dealText = UI.dealBox.text
    UI.dealBox.rowTexts[1]:SetFontObject(UI.theme.text("ForeverFlipBarNote", 11.4, UI.theme.rgb.muted))
    UI.shopButton = button(bar, "Shopping list", 116, function()
        local d = UI.selected and (F.Deals.forPurchase(UI.selected) or F.Deals.review(UI.selected, UI.filter))
        if d then
            UI.shopLink(d.key, d.link, d.qty)
        end
    end)
    UI.cancelButton = button(bar, "Cancel", 70, function()
        F.Trade.cancel()
    end)
    -- One button buys: gear and items in one click; a commodity in two, as the game wants (the
    -- first click asks the price of the whole quantity, the same button then shows "Confirm" and the
    -- total, and the second click buys). UI.confirmButton stays for older key bindings, hidden.
    local function buyClick()
        if not UI.common.reviewClick() then
            UI.buyDeal(UI.selected)
        end
    end
    UI.confirmButton = button(bar, "Confirm purchase", 150, function()
        if F.Trade.matchesQuote(UI.selected) then
            F.Trade.confirm()
        end
    end)
    UI.confirmButton:Hide()
    UI.buyButton = button(bar, "Buy", 112, buyClick)
    UI.buyButton:SetMotionScriptsWhileDisabled(true)
    UI.buyButton:SetScript("OnEnter", function()
        UI.buyHoverKey = UI.selected
        if UI.selected then
            F.Trade.prepareBuy(UI.selected)
            UI.common.awaitCheck(UI.selected)
        end
        F.Engine.changed()
        UI.refresh()
    end)
    local function leaveBuy()
        UI.buyHoverKey = nil
        F.Engine.changed()
    end
    UI.buyButton:SetScript("OnLeave", leaveBuy)
    UI.buyButton:SetScript("OnHide", leaveBuy)
    UI.checkButton = button(bar, "Check price", 88, function()
        if UI.selected then
            F.Trade.checkSelection(UI.selected)
            UI.common.awaitCheck(UI.selected)
            F.Engine.changed()
            UI.refresh()
        end
    end)
    UI.ignoreButton = button(bar, "Ignore item", 88, function()
        local d = UI.selected and (F.Deals.forPurchase(UI.selected) or F.Deals.review(UI.selected, UI.filter))
        if d then
            F.Shopping.block(d.key, U.linkName(d.link) or d.key)
            dropSelection()
            UI.refresh()
        end
    end)
    UI.ignoreSeller = button(bar, "Ignore seller", 98, function()
        local d = UI.selected and (F.Deals.forPurchase(UI.selected) or F.Deals.review(UI.selected, UI.filter))
        if d then
            UI.showSellers(F.Sellers.details(d))
        end
    end)
    UI.fastCheck = button(bar, "Fast check", 112, function()
        if not F.Deals.stoppingWork() and not F.Scan.blocking() and not F.Trade.busy() and not F.Trade.run then
            UI.checkStatuses(true)
        end
    end)
    UI.tip(
        UI.fastCheck,
        "Fast check",
        "Checks the price of every item in this list, then the exact listings of the best 10. Any other item is checked when you select it.",
        "ANCHOR_TOP"
    )
    UI.fastCheck:Hide()
    UI.approveVendor = button(bar, "Approve once", 148, function()
        if UI.selected and F.Deals.APPROVABLE[UI.filter] then
            F.Deals.approveReview(UI.selected, UI.filter)
            UI.refresh()
        end
    end)
    -- A vendor review takes the primary slot on the right: beside the secondary buttons it left a
    -- disabled "Review only" where players click.
    UI.approveVendor:SetMotionScriptsWhileDisabled(true)
    UI.approveVendor:SetScript("OnEnter", function(self)
        UI.common.approveTip(self, UI.selected and F.Deals.review(UI.selected, UI.filter))
    end)
    UI.approveVendor:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    UI.approveVendor:Hide()
    -- To vendor: every deal bought click after click (F.Trade.runClick). Each click buys one lot
    -- (a commodity: one click asks the price, the next confirms); the next is checked meanwhile.
    UI.runButton = button(bar, "Buy first", 170, function()
        F.Engine.input()
        if F.Trade.confirmTooSoon() then
            return
        end
        local ok, why = F.Trade.runClick()
        if not ok and why and why ~= "run_checking" then
            F.Engine.notify(why)
        end
        UI.refresh()
    end)
    -- Buy first takes Buy's place while no lot is selected or a run is going (UI.refreshRun), and Stop
    -- sits before Check price.
    UI.runStop = button(bar, "Stop", 70, function()
        F.Trade.runStop()
        UI.refresh()
    end)
    local price = CreateFrame("Frame", nil, bar)
    UI.dealPrice = price
    -- What the purchase costs, while the game confirms its price.
    price:SetPoint("LEFT", hint, "LEFT", 0, UI.theme.TEXT_LIFT)
    price:SetPoint("RIGHT", hint, "RIGHT", 0, UI.theme.TEXT_LIFT)
    price:SetHeight(15)
    price.each, price.total = text(price), text(price)
    price.total:SetPoint("LEFT")
    price.total:SetFontObject(UI.theme.text("ForeverFlipOrder2", 12, UI.theme.rgb.white))
    price.each:SetPoint("LEFT", price.total, "RIGHT", 12, 0)
    price.each:SetPoint("RIGHT")
    price.each:SetJustifyH("LEFT")
    price.each:SetFontObject(UI.theme.text("ForeverFlipOrder1", 11.25, UI.theme.rgb.soft))
    for _, label in ipairs({ price.each, price.total }) do
        label:SetWordWrap(false)
    end
    price:Hide()
    for _, b in ipairs({ UI.shopButton, UI.runStop, UI.checkButton, UI.cancelButton }) do
        UI.barButton(b)
    end
    for _, b in ipairs({ UI.buyButton, UI.approveVendor, UI.runButton }) do
        UI.barButton(b, true)
    end
    UI.dealMore = UI.barMenu(bar, { UI.ignoreButton, UI.ignoreSeller, UI.fastCheck })
    UI.dealSearch = UI.common.dealSearchBox(bar, 190)
    UI.dealSearch:SetSize(190, 28.1)
    UI.dialogSearch(UI.dealSearch)
    local left = { UI.shopButton, UI.dealMore, UI.dealSearch }
    local right = { UI.runStop, UI.checkButton, UI.cancelButton, UI.buyButton, UI.approveVendor, UI.runButton }
    -- Only what can be done with the selected deal is on the bar; its neighbours close up.
    -- The filter's field stands there while no deal is selected and the list is longer than its page.
    function UI.layoutDealActions()
        local t = UI.dealView()
        UI.dealSearch:SetShown(UI.common.dealFilter() ~= nil or not UI.selected and (t.total or 0) > t.size)
        UI.barButtons(bar, left, right)
    end
    UI.fitDealActions = UI.layoutDealActions
    local function about()
        return UI.dealAbout and UI.dealAbout()
    end
    UI.barHover(price, about)
    UI.barHover(UI.buyButton, about)
    UI.barHover(UI.checkButton, function()
        return UI.common.checkTip(about(), UI.selected and not UI.buyButton:IsShown())
    end)
    UI.fitDealActions()
end

-- Why the Disenchant page has no deal, and what to do about it (F.Disenchant.status).
local NO_DISENCHANT = {
    unlearned = "This character has not learned Disenchant (Enchanting), so no disenchant deal is looked for. Log in with your enchanter, or learn Enchanting from a trainer.",
    noscan = "No full scan of this auction house yet. Press Full scan: disenchant deals are found in it.",
    noprices = "No disenchanting material has a known price yet (dusts, essences, shards). They are learned from full scans: run one with the materials on the auction house.",
}
function UI.noDisenchantText()
    local why = F.Disenchant.status(F.Scan.last ~= nil)
    if why then
        return L(NO_DISENCHANT[why])
    end
    return string.format(
        L(
            "No gear on the auction house sells now below what its materials bring after the cut, less your minimum profit (%s). Deals appear here after a full scan finds one."
        ),
        UI.common.leastProfit()
    )
end

-- The Buy first button: what the next click does, and how many deals are left.
function UI.refreshRun()
    -- To vendor: with nothing selected the one button buys down the list; with a lot selected Buy
    -- takes that lot. The two share one place in the footer.
    -- It buys down the whole page, so it steps aside while the filter shows only a part of it.
    local whole = not UI.common.dealFilter()
    local shown = UI.filter == "vendor" and (F.Trade.run ~= nil or whole and not UI.selected and not UI.onlyReviews)
    UI.runButton:SetShown(shown)
    UI.buyButton:SetShown(not shown)
    UI.runStop:SetShown(UI.filter == "vendor" and F.Trade.run ~= nil)
    if not shown then
        return
    end
    local left = F.Trade.runCount()
    local state = F.Trade.runState()
    local op = F.Trade.op
    if state == "confirm" then
        UI.runButton:SetText(L("Confirm") .. " " .. U.tradeMoney(op.cost))
        UI.runButton:SetEnabled(true)
    elseif state == "ready" then
        UI.runButton:SetText(string.format(L("Buy next (%d left)"), left))
        UI.runButton:SetEnabled(true)
    elseif state == "checking" or state == "busy" then
        UI.runButton:SetText(L("checking..."))
        UI.runButton:SetEnabled(false)
    else
        UI.runButton:SetText(string.format(L("Buy first (%d)"), left))
        UI.runButton:SetEnabled(left > 0 and F.AH.isOpen() and not F.Trade.busy())
    end
end

-- A check can end with the chosen item gone from the page: somebody bought the lot, or its new price
-- is hidden by the filters of All. The selection went without a word, as if the click had done
-- nothing. `chosen` is the item whose check is on the way, `note` the words about the last one lost.
local chosen, note
local NOTE_TIME = 15
function UI.common.awaitCheck(key, name)
    chosen = nil
    if key and F.Deals.pending(key) then
        local d = F.Deals.get(key, "all")
        chosen = { key = key, name = d and nameOf(key, d.link, d.name) or name or nameOf(key) }
    end
end

local function dealLost(name, text)
    note = { text = string.format(L(text), name), at = F.Engine.clock() }
    F.Engine.wakeAt(note.at + NOTE_TIME + 1)
    F.Log.add("deal", note.text, { private = true })
    F.Engine.changed()
end

-- Called with every redraw of the page: `found` is the selected deal, nil when the page has it no more.
function UI.common.watchCheck(found)
    local waited = chosen
    if not waited then
        return
    elseif found and waited.key == UI.selected and (F.Deals.pending(waited.key) or not found.verified) then
        return -- a check without an answer proves nothing: the next one still decides
    end
    chosen = nil
    if found or waited.key ~= UI.selected or F.Shopping.blocked(waited.key) then
        return
    end
    local listed = UI.filter == "all" and F.Deals.get(waited.key, "all")
    dealLost(waited.name, listed and "Hidden by the filters of All: %s" or "Gone at that price: %s")
end

-- What became of the item the player chose, for the status line; nil when there is nothing to say.
function UI.common.dealNote()
    if note and F.Engine.clock() - note.at > NOTE_TIME then
        note = nil
    end
    return note and note.text
end

-- A click on the deal banner: Forever Flip's Deals page with that deal selected and scrolled into
-- view. It opens on All, or on the page of its strategy when the filters of All hide it. The check the
-- deal was found by still counts, so Buy is the next click. `name`: the item as the banner wrote it.
-- Away from the auction house nothing opens: nothing can be bought there.
function UI.openNoticeDeal(key, name)
    if not key or not F.AH.isOpen() then
        return false
    end
    if UI.simpleMode and UI.simpleMode() then
        UI.setMode("expert")
    elseif UI.win and UI.win.show then
        UI.win.show("codex")
    end
    local deal = F.Deals.get(key, "all")
    if not deal then
        if F.Shopping.saved(key) then
            UI.openShopping(key)
        else
            UI.show("deals:all")
            dealLost(name or nameOf(key), "Gone at that price: %s")
            UI.refresh()
        end
        return true
    end
    local page = "all"
    if not UI.matchesAll(deal, F.Engine.clock()) then
        if deal.transfer then
            UI.show("transfer") -- bought on the page of its trip
            return true
        end
        page = F.Deals.routeOf(deal)
        if page == "shop" then
            UI.openShopping(key)
            return true
        end
    end
    UI.common.clearDealFilter()
    UI.show("deals:" .. page)
    UI.revealDeal = key
    UI.selectDeal(key, true, true)
    return true
end

-- `clicked`: the player's own choice, so its lots are asked again. `keep`: unless the check it has is
-- one Buy can act on.
function UI.selectDeal(key, clicked, keep)
    F.Engine.input()
    F.Deals.clearReview()
    local op = F.Trade.op
    if op and (op.state == "quote" or op.state == "quoted") and not F.Trade.matchesQuote(key) then
        F.Trade.cancel() -- Confirm must never buy an item other than the selected one
    end
    UI.selected, UI.selectedAt, UI.buyHoverKey = key, F.Engine.clock(), nil
    note = nil
    if key and clicked then
        if not (keep and F.Trade.checked(key)) then
            F.Trade.checkSelection(key)
        end
    elseif key then
        local lead = F.Deals.review(key, UI.filter)
        if not lead then
            F.Trade.prepareBuy(key)
        elseif
            not F.Trade.busy()
            and (not lead.checkedAt or lead.limitsChanged or UI.selectedAt - lead.checkedAt > F.Deals.FRESH)
        then
            F.Engine.message = nil
            F.Deals.verify(key)
        end
    end
    UI.common.awaitCheck(key)
    F.Engine.changed()
    UI.refresh()
end

-- Why a resale sells at its price, one line for the Resale panel and the tooltip: the reason
-- Market.postPrice gave (d.exitWhy), the same rule as the Sell page's suggested price.
function UI.exitWhy(d, h)
    if d.mode ~= "flip" or not U.finite(d.exit) then
        return nil
    end
    local how = d.exitWhy
    if not how then
        -- An entry made before exitWhy was kept: read the reason from the prices.
        local usual, cap = F.Market.usual(h), F.Market.saleCap(h)
        how = U.finite(d.exitNext) and U.below(d.exitNext) <= d.exit and "undercut"
            or cap and U.finite(usual) and cap < usual and "sales"
            or "usual"
    end
    return UI.priceWhy(d.exit, how, d.exitNext, h)
end

-- The last second still counts. The same check drives the row, the sort and the ready count.
local function freshUntil(at, limit, now)
    if at and now - at <= limit then
        F.Engine.wakeAt(math.floor(at + limit) + 1)
        return true
    end
    return false
end

-- The one meaning of "ready" for the table, its foot and the scan card.
local function readyNow(d, now)
    return not d.limitsChanged and freshUntil(d.verified, F.Deals.FRESH, now)
end

local function statusText(d, compact)
    if d.pendingDeposit then
        return UI.C.warn .. L("deposit") .. "|r"
    end
    local now = F.Engine.clock()
    local asked = F.Deals.queued[d.key] or F.Deals.search and F.Deals.search.key == d.key and F.Deals.search
    local fresh = readyNow(d, now)
    if asked and (asked.source == "manual" or asked.source == nil) then
        fresh = false
    end
    local batch = F.Deals.batch
    if (not fresh or batch and batch.active and batch.keySet and batch.keySet[d.key]) and F.Deals.pending(d.key) then
        local active = F.Deals.search and F.Deals.search.key == d.key
        return UI.C.gold .. L(active and (compact and "checking" or "checking...") or "queued") .. "|r"
    end
    if d.checkFailed then
        return UI.C.bad .. L("retry") .. "|r"
    end
    if freshUntil(d.provisional, 1200, now) then
        return UI.C.warn .. L(compact and "priced" or "price only") .. "|r"
    end
    if d.limitsChanged then
        return UI.C.warn .. L(compact and "recheck" or "check again") .. "|r"
    end
    if d.review then
        return UI.C.warn .. L(compact and "review" or "Review only") .. "|r"
    end
    F.Deals.fitWallet(d)
    -- A vendor deal is listed as the whole offer even when no part of it fits the purse: the status
    -- says what the click does (Buy then takes the part the money covers, as many units as it buys).
    if d.mode == "vendor" and d.short then
        return UI.C.bad .. L(compact and "funds" or "cannot afford it yet") .. "|r"
    end
    if d.cost > F.Engine.wallet() then
        return UI.C.bad .. L(compact and "funds" or "not enough money") .. "|r"
    end
    if d.over then
        return UI.C.bad .. L("over limits") .. "|r"
    end
    if fresh then
        return UI.C.good .. L("ready") .. "|r"
    end
    if d.verified then
        return UI.C.soft .. L(compact and "recheck" or "check again") .. "|r"
    end
    if d.found and not freshUntil(d.found, 1200, now) then
        return UI.C.soft .. L("old scan") .. "|r"
    end
    if d.quick then
        return UI.C.soft .. L(compact and "quick" or "from quick scan") .. "|r"
    end
    if d.missed then
        return UI.C.warn .. L("less proven") .. "|r"
    end
    if d.weak then
        return UI.C.warn .. L(compact and "few sales" or "limited data") .. "|r"
    end
    return UI.C.white .. L("from scan") .. "|r"
end

local function dealStatus(d)
    return UI.sentence((statusText(d, true)))
end
-- A deal's state in words alone (the simple window's rows have no dot).
function UI.dealStateText(d)
    return (statusText(d))
end

-- Return on the money and, for resale, how long the bought units take to sell at the estimate.
-- The second line of a deal UI.dealDetail does not lay out itself (shopping list, disenchant).
local function dealOutlook(d)
    local roi = d.cost > 0 and d.profit / d.cost or 0
    if d.mode == "shop" and d.planMode then
        return string.format(L("Planned for %s."), L(F.STRATEGY[d.planMode].label))
    elseif d.mode == "shop" and d.transfer then
        return L("Between houses")
    elseif d.mode == "shop" and d.resell then
        return string.format(
            L(
                "Bought out against an undercut (Selling, Undercuts): with the cheaper lot gone, yours is first again. %d left to buy."
            ),
            d.wanted or d.qty
        )
    elseif d.mode == "shop" then
        return L("Bought for your own use: it stays out of Post next bought.")
    elseif d.mode == "disenchant" then
        return L("Estimate from the Classic disenchanting table and the usual material prices.")
    end
    return string.format(L("Return %d%%."), UI.pct(roi))
end

-- A review row shows its Est./day and Sure too (from the site while the item has no sales of its
-- own); it still stays out of the totals and cannot be bought.
local function saleEstimate(d, history, now)
    if d.info then
        return d.rateOf and d.rateOf(now, history) or { known = false }
    end
    if d.mode ~= "flip" then
        return { known = false }
    end
    return F.Deals.rateOf(d.key, history[d.key], d.exit, now, F.Deals.sellQty(d))
end

-- The deal's Sure, or the one of the item's other endings when it has none (approx = true).
function UI.dealSure(d, now)
    if d and d.info then
        if not d.sureOf then
            return nil, false
        end
        return d.sureOf(now)
    end
    if d and d.mode == "disenchant" then
        -- The materials' own sale is not in it, so it is an estimate.
        local loss = F.Disenchant.lossOf(d)
        return loss and 1 - loss, loss ~= nil
    end
    if d and d.review then
        if d.mode == "vendor" then
            return 1, false
        elseif d.mode ~= "flip" or not U.finite(d.exit) then
            return nil, false
        end
        return F.Deals.sureOf(d.key, d.exit, F.Deals.sellQty(d), now, F.Deals.BOUGHT_OUT)
    end
    local sure = F.Deals.sure(d, now)
    if U.finite(sure) or not d or (d.mode ~= "flip" and d.mode ~= "median") then
        return sure, false
    end
    return F.Deals.sureOf(d.key, d.exit, F.Deals.sellQty(d), now, F.Deals.BOUGHT_OUT)
end

-- Sure as the pages show it: an approximation from other endings keeps the status colour and adds "~".
local function formatDealSure(sure, approx)
    if approx then
        return UI.sureEstimateText(sure)
    end
    return UI.sureText(sure)
end

function UI.dealSureText(d, now, score)
    return formatDealSure((score or UI.dealSure)(d, now))
end

-- Rivals who cut the price again and again: said beside the deal, Sure already counts their lots.
function UI.warNote(parts)
    return type(parts) == "table" and parts.war and L("Price war") or nil
end

function UI.dealExpected(d, now, score)
    if d.review then
        return nil
    end
    if d.strategy ~= "median" then
        return U.finite(d.ev) and d.ev or d.profit
    end
    local sure, approx = d.sure, false
    if d.key then
        sure, approx = (score or UI.dealSure)(d, now)
    end
    if not U.finite(sure) then
        return nil
    end
    if not approx and U.finite(d.ev) and U.finite(d.sure) then
        return d.ev, sure, false
    end
    return F.Market.dealExpected(d, sure), sure, approx
end

local function addExpected(t, amount, approx)
    if U.finite(amount) then
        t.expected, t.known = t.expected + amount, t.known + 1
        t.positiveExpected = t.positiveExpected + math.max(0, amount)
        t.losses = t.losses + math.min(amount, 0)
        if approx then
            t.approximate = t.approximate + 1
        end
    end
end

-- Market resets can need hundreds of history reads for a single figure. Keep the
-- exact calculation for visible rows and work out the rest a few at a time.
-- A scan, Check all or the sniper changes the data nearly every frame, so an estimate is kept
-- for FORECAST_KEEP seconds while its own deal stays the same; dropping it on every change kept
-- the Expected tile on "…" until the scan ended.
local FORECAST_KEEP = 10
local forecasts = setmetatable({}, { __mode = "k" })
function UI.forecastStep()
    local job = UI.forecastJob
    UI.forecastJob = nil
    if
        not job
        or UI.section ~= job.section
        or UI.filter ~= job.filter
        or not UI.frame:IsVisible()
        or F.Engine.scope() ~= job.scope
    then
        return
    end
    local done = F.Share.budget(1, 16, 2)
    while job.next <= #job.rows do
        local d = job.rows[job.next]
        local amount, _, approx = UI.dealExpected(d, job.at)
        forecasts[d] = {
            amount = amount,
            approx = approx,
            scope = job.scope,
            at = job.at,
            exit = d.exit,
            qty = d.qty,
            profit = d.profit,
            risk = d.risk,
            ev = d.ev,
            sure = d.sure,
        }
        addExpected(job.totals, amount, approx)
        job.next = job.next + 1
        if done() and job.next <= #job.rows then
            UI.forecastJob = job
            return
        end
    end
    job.totals.pending = nil
    job.paint(job.totals)
end

-- Use the very same lot estimates for the total and its breakdown. A row's displayed Sure
-- can describe one unit, whereas its stored expected profit covers the full purchase.
function UI.dealTotals(list, now, vendor, score, paint)
    local batch = paint and not vendor and #list > 64
    local pending
    if paint then
        UI.forecastJob = nil
    end
    local scope = batch and F.Engine.scope()
    local t = {
        vendorView = vendor,
        count = #list,
        expected = 0,
        -- The breakdown separates gains from losses. The tiles include both.
        positiveExpected = 0,
        known = 0,
        infos = 0,
        losses = 0,
        approximate = 0,
    }
    local cost, profit, positiveProfit, qualified = 0, 0, 0, 0
    for _, d in ipairs(list) do
        if d.info then
            t.infos = t.infos + 1
        elseif not d.review then
            local o = vendor and (d.offer or d) or d
            local rowProfit = o.profit or 0
            cost, profit = cost + (o.cost or 0), profit + rowProfit
            if rowProfit > 0 then
                positiveProfit = positiveProfit + rowProfit
            end
            qualified = qualified + 1
            t.vendor = t.vendor or vendor or d.mode == "vendor"
            t.disenchant = t.disenchant or d.mode == "disenchant"
            t.resale = t.resale or d.mode == "flip" or d.strategy == "median"
            if batch and d.strategy == "median" and d.key then
                local c = forecasts[d]
                if
                    c
                    and c.scope == scope
                    and now >= c.at
                    and now - c.at < FORECAST_KEEP
                    and c.exit == d.exit
                    and c.qty == d.qty
                    and c.profit == d.profit
                    and c.risk == d.risk
                    and c.ev == d.ev
                    and c.sure == d.sure
                then
                    addExpected(t, c.amount, c.approx)
                else
                    pending = pending or {}
                    pending[#pending + 1] = d
                end
            else
                local amount, _, approx = UI.dealExpected(d, now, score)
                addExpected(t, vendor and o.profit or amount, approx)
            end
        end
    end
    t.cost, t.profit, t.positiveProfit, t.qualified = cost, profit, positiveProfit, qualified
    if pending then
        t.pending = true
        UI.forecastJob = {
            rows = pending,
            next = 1,
            totals = t,
            paint = paint,
            section = UI.section,
            filter = UI.filter,
            scope = scope,
            at = now,
        }
    end
    return t
end

function UI.expectedNote(t)
    local lines = { string.format(L("Forecast for %d of %d current deals."), t.known, t.qualified) }
    if t.resale then
        lines[#lines + 1] = L(
            "Resale = the sale × Sure + what unsold stock is still worth × (1 - Sure) - the purchase. Unsold stock counts as the vendor price or half of the sale, less the deposit."
        )
    end
    if t.vendor then
        lines[#lines + 1] = L("Vendor profit is the vendor price less the purchase cost. No auction deposit.")
    end
    if t.disenchant then
        lines[#lines + 1] = L("Disenchanting uses the estimated value of the materials recovered.")
    end
    if t.losses < 0 then
        lines[#lines + 1] = string.format(
            L("Profitable deals %s • Losing deals %s"),
            UI.signed(math.floor(t.positiveExpected + 0.5)),
            UI.signed(math.floor(t.losses + 0.5))
        )
        lines[#lines + 1] = L("Losing deals are left out of Expected; skip them.")
        if t.resale then
            lines[#lines + 1] = L("When a sale is unlikely, half of the price does not cover the purchase.")
        end
    end
    if t.approximate > 0 then
        lines[#lines + 1] = string.format(L("Estimates from similar items • %d"), t.approximate)
    end
    if t.known < t.qualified then
        lines[#lines + 1] = L("Deals without an estimate are excluded.")
    end
    return table.concat(lines, "\n")
end

function UI.expectedCaption(t, fallback)
    if t.known < t.qualified then
        return string.format(L("Sure for %d/%d deals"), t.known, t.qualified)
    elseif not t.resale and t.vendor and not t.disenchant then
        return L("based on vendor prices")
    elseif not t.resale and t.disenchant and not t.vendor then
        return L("based on material prices")
    end
    return L(fallback)
end

-- What the deal sells at, per unit: the vendor price, or the resale price the deal counts on (the
-- usual asking price, at most what a quarter of the sales seen reached). A resale price with no
-- sales seen yet is only the asking price: marked with "*".
-- Buy at and Sells at are prices of ONE unit, as the game's own lists and the tooltips show them
-- (in game, totals of several units next to a per-unit "sold at" price read as selling far above
-- the market). Profit stays the deal's whole profit.
local function unitCost(d)
    return math.floor((d.cost or 0) / math.max(1, d.qty or 1) + 0.5)
end

-- Leave the gap to the coin's transparent inset. Even a Forever Flip font can
-- fall back to a game font without a hair-space glyph at runtime.
local function rowMoney(value, format)
    return (format or U.tableMoney)(value)
end
S.rowMoney = rowMoney

-- The price one unit is listed at (a vendor deal: what a merchant pays); "*" when the price is not
-- backed by sales seen (a resale) or by a merchant (a vendor deal).
local function unitExit(d)
    if U.finite(d.exit) and d.exit > 0 then
        return math.floor(d.exit)
    end
    return math.floor(((d.cost or 0) + (d.profit or 0)) / math.max(1, d.qty or 1) + 0.5)
end

function UI.bindDeal(row, d, offer, sure, approx, perDay, sale)
    offer = offer or d
    local source = UI.rateSource(sale)
    local old = rawget(row, "dealView")
    local exit = unitExit(d)
    local check = F.Trade.prices[d.key]
    local buyQty, buyCost, quoted = purchaseLot(d, F.Trade.op)
    if
        old
        and old.deal == d
        and old.offer == offer
        and old.cost == offer.cost
        and old.qty == offer.qty
        and old.buyCost == buyCost
        and old.buyQty == buyQty
        and old.quoted == quoted
        and old.exit == exit
        and old.mode == d.mode
        and old.sure == sure
        and old.approx == approx
        and old.perDay == perDay
        and old.rateSource == source
        and old.verified == d.verified
        and old.check == check
        and old.maxUnit == offer.maxUnit
        and old.style == F.db.settings.moneyStyle
        and old.review == d.review
        and old.version == F.Engine.version
        and old.siteDemand == (sale and sale.siteAt)
    then
        UI.bindRowItem(row, d.key, d.link, nil, old)
        return
    end
    UI.bindRowItem(row, d.key, d.link, nil, {
        deal = d,
        offer = offer,
        cost = offer.cost,
        qty = offer.qty,
        buyCost = buyCost,
        buyQty = buyQty,
        quoted = quoted,
        exit = exit,
        mode = d.mode,
        sure = sure,
        approx = approx,
        perDay = perDay,
        rateSource = source,
        siteDemand = sale and sale.siteAt,
        verified = d.verified,
        check = check,
        maxUnit = offer.maxUnit,
        style = F.db.settings.moneyStyle,
        review = d.review,
        version = F.Engine.version,
    })
end

-- The client's font can be wider than the one the table was laid out with.
-- Decimal gold keeps every copper when the three coins do not fit.
local function priceCell(cell, price, prefix, compactFormat)
    prefix = prefix or ""
    local exact = prefix .. U.exactMoney(price, true)
    local fit = rawget(cell, "ffFittedPrice")
    if fit then
        -- Avoid rewriting the long price and its fallback every time the same row refreshes.
        local face, size, flags = cell:GetFont()
        if
            fit.exact == exact
            and fit.format == compactFormat
            and fit.text == cell:GetText()
            and fit.width == cell:GetWidth()
            and fit.scale == cell:GetEffectiveScale()
            and fit.face == face
            and fit.size == size
            and fit.flags == flags
        then
            return
        end
        cell.ffFittedPrice = nil
    end
    setRowText(cell, exact)
    if U.finite(price) and cell.IsTruncated and cell:IsTruncated() then
        -- Without its copper, in the coins or letters of the other columns: decimal gold
        -- (3.1266g) in a narrow Classic column read as a different kind of figure.
        setRowText(cell, prefix .. (compactFormat or U.tableMoney)(price))
        if cell:IsTruncated() then
            -- The last resort remains compact, but keeps the approximation marker supplied by
            -- the caller instead of replacing it with a second marker.
            setRowText(cell, (prefix ~= "" and prefix or "~") .. UI.compactMoney(price, 3))
        end
        if cell.GetWidth and cell.GetFont and cell.GetEffectiveScale then
            fit = fit or {}
            fit.exact, fit.format, fit.text = exact, compactFormat, cell:GetText()
            fit.width, fit.scale = cell:GetWidth(), cell:GetEffectiveScale()
            fit.face, fit.size, fit.flags = cell:GetFont()
            cell.ffFittedPrice = fit
        end
    end
end

local function averageCell(cell, offer)
    if not U.finite(offer.cost) or not offer.qty or offer.qty < 1 then
        setRowText(cell, "?")
        return
    end
    priceCell(cell, unitCost(offer), offer.cost % offer.qty ~= 0 and "~" or "", U.tableMoney)
end

local function sellsAtCell(cell, d, history)
    local unsure = d.mode == "vendor" and d.vendorHow == "estimate"
        or d.mode == "flip" and F.Market.saleCap(history[d.key]) == nil
    -- The mark goes in front: the sums stay aligned on the right edge.
    priceCell(cell, unitExit(d), unsure and UI.C.dim .. "*|r " or "")
end

-- Sure (Deals.sure) as a percentage: green from 70%, yellow from 40%, red below. `all`: the chance that
-- the whole quantity sells (Deals.stackSure), after a slash where it is another figure.
function UI.showSure(row, column, sure, approx, thin, all)
    local label = formatDealSure(sure, approx and U.finite(sure)) .. (thin and UI.C.warn .. "?|r" or "")
    local signs = (approx and 1 or 0) + (thin and 1 or 0)
    if all and UI.pct(all) ~= UI.pct(sure) then
        local stack = " / " .. UI.pct(all) .. "%"
        label = label .. UI.C.dim .. stack .. "|r"
        signs = signs + #stack - 1 -- its spaces are narrow
    end
    setRowText(row.cols[column], label)
    UI.paintSureBar(row, sure, signs)
end

function UI.sureText(sure)
    if not U.finite(sure) then
        return UI.common.none()
    end
    local pct = UI.pct(sure)
    local color = sure >= 0.7 and UI.C.good or sure >= 0.4 and UI.C.warn or UI.C.bad
    return color .. pct .. "%|r"
end

function UI.sureEstimateText(sure)
    if not U.finite(sure) then
        return UI.common.none()
    end
    local pct = UI.pct(sure)
    local color = sure >= 0.7 and UI.C.good or sure >= 0.4 and UI.C.warn or UI.C.bad
    return color .. "~" .. pct .. "%|r"
end

-- Sample quality (F.Market.quality): what an Est./day or a Sure rests on. Below the
-- thresholds the pages show "No reliable data" and the reason instead of the number.
local QUALITY_REASONS = {
    no_data = "no lots compared yet: two full scans are needed",
    flow_only = "only lots that disappeared were seen (expired and cancelled lots look the same)",
    few_pairs = "too few scan pairs compared yet",
    few_hours = "too few hours watched yet",
    stale = "the sales data is more than three days old",
    legacy = "measured by an older version; new scans will update it",
}
function UI.qualityReason(q)
    return L(QUALITY_REASONS[q and q.reason or "no_data"] or QUALITY_REASONS.no_data)
end

function UI.noReliable(q)
    return UI.C.warn .. L("No reliable data") .. "|r: " .. UI.qualityReason(q)
end

local function rate(v)
    if not U.finite(v) then
        return UI.common.none()
    end
    return v < 0.05 and "0" or string.format("%.1f", v)
end

-- Est./day as every page shows it: the same number (F.Deals.saleability at the price, one
-- formula; thin gear data leans on similar gear), the same format, and "~" before it while the
-- sample is below the thresholds
-- (UI.noReliable says why). A thin sample still gives the best estimate there is (sales over the
-- hours watched plus M.PRIOR_HOURS, which pulls a few early sales towards 0); hiding it on one page
-- and showing it on another made two answers to one question.
function UI.perDayText(perDay, q, sale)
    if not U.finite(perDay) then
        return UI.common.none()
    end
    if sale and sale.siteAt then
        return (sale.stale and UI.C.dim or UI.C.warn) .. "~" .. rate(perDay) .. "|r"
    end
    if q and not q.reliable then
        return UI.C.warn .. "~|r" .. rate(perDay)
    end
    return rate(perDay)
end

function UI.dailyCell(perDay, sale, approximate)
    if sale and sale.siteAt then
        return UI.perDayText(perDay, nil, sale)
    end
    return UI.perDay(perDay, approximate)
end

-- Disappearing listings are weaker evidence than the local lot history.
-- Label an estimate even when no full scan exists to compare against it.
function UI.rateSource(sale, compact)
    if sale and sale.siteAt then
        local label = sale.siteOnly and L("Site") or L("FF + Site")
        return not compact and sale.stale and label .. L(" (old data)") or label
    elseif sale and sale.sibling then
        return L("Similar items")
    end
end

function UI.siteDemandNote()
    return L("Site estimates use changes in listings. Cancelled or expired lots can look like sales.")
end

-- "Est./day 3.2", units a day sold near the price; nil without a figure at the price. The 80%
-- limits are not shown: two more numbers to read for no decision of the player's.
function UI.estimateLimits(q)
    if not q or not U.finite(q.perDay) then
        return nil
    end
    return string.format(L("Est./day %s"), rate(q.perDay))
end

-- "Sure 64%": one number, the same on every page.
function UI.sureLimitsText(sure)
    if not U.finite(sure) then
        return UI.common.none()
    end
    return string.format(L("Sure %d%%"), UI.pct(sure))
end

-- "6 scan pairs, 2.5 hours: reliable" or the reason it is not.
function UI.sampleLine(q)
    if not q then
        return nil
    end
    return string.format(
        L("%d scan pairs, %s hours: %s"),
        q.pairs or 0,
        string.format("%.1f", U.finite(q.watched) and q.watched or 0),
        q.reliable and L("reliable") or UI.qualityReason(q)
    )
end

-- What the Sure number of a resale is made of, in one line.
function UI.sureSentence(d, now)
    local sure, parts = F.Deals.sure(d, now)
    if not sure or type(parts) ~= "table" then
        return nil
    end
    if parts.flow then
        return string.format(
            L(
                "|cffffd100Sure|r %s: only lots that disappeared are known yet (%d near this price in %.1f h), no purchase confirmed: at most %d%% until two full scans track the lots."
            ),
            UI.sureText(sure),
            math.floor(parts.units + 0.5),
            parts.hours,
            UI.pct(F.Market.FLOW_SURE_MAX)
        )
    end
    local line = string.format(
        L(
            "|cffffd100Sure|r %s chance of selling one lot at this price in %d h. Buyers took %d units at 85%% of this price or more in %.1f h. Estimated real buyers %d%%."
        ),
        UI.sureText(sure),
        math.floor(parts.selling + 0.5),
        math.floor(parts.units + 0.5),
        parts.hours,
        UI.pct(parts.real)
    )
    local extra = {}
    if parts.war then
        extra[#extra + 1] = UI.warNote(parts)
    end
    if parts.units <= 0 then
        extra[#extra + 1] = string.format(L("at most %d%% until a purchase is seen at this price"), UI.pct(parts.top))
    end
    if parts.age >= F.Market.SHOW_AGE then
        extra[#extra + 1] = string.format(L("sales data %d h old"), math.floor(parts.age / 3600))
    end
    if extra[1] then
        line = line .. " " .. table.concat(extra, "; ") .. "."
    end
    return line
end

local MODE_LABELS = { vendor = "vendor", shop = "shopping list", disenchant = "disenchant", bid = "bid" }
-- The cheap column's word: a vendor deal carries its warning there, so the warning is seen in the
-- list itself rather than only in the selected deal's lines.
local function modeText(d)
    if d.mode == "vendor" and d.refused then
        return L("vendor, refuses")
    end
    return L(MODE_LABELS[d.mode] or d.mode)
end
-- Est./day: grey when the data is old, orange when no lot was seen bought in part at the price
-- (only whole lots that vanished, confirmed by the next scan: the weaker evidence).
local function estimateText(d, estimate, h, price, now)
    if d.mode ~= "flip" then
        return modeText(d)
    elseif not estimate.known then
        return UI.common.none()
    end
    price = price or d.exit
    if estimate.siteAt then
        return UI.perDayText(estimate.perDay, nil, estimate)
    end
    local value = rate(estimate.perDay)
    if estimate.sibling then
        return UI.C.dim .. "~" .. value .. "|r"
    end
    local q = h and U.finite(price) and F.Market.quality(h, price, now) or nil
    local mark = q and not q.reliable and "~" or ""
    if estimate.stale then
        return UI.C.dim .. mark .. value .. "|r"
    end
    local e = h and U.finite(price) and F.Market.saleEvidence(h, 0.85 * price)
    if e and e.sure == 0 then
        return UI.C.warn .. mark .. value .. "|r"
    end
    return (mark ~= "" and UI.C.warn .. mark .. "|r" or "") .. value
end

-- The sales an estimate rests on, in words: units, buys, how sure, prices (UI.saleEvidenceLine).
function UI.saleEvidenceLine(h, floor)
    local seen = UI.C.gold .. L("Seen") .. "|r"
    local e = h and F.Market.saleEvidence(h, floor)
    if not e then
        return seen .. " " .. L("No purchase seen at this price yet.")
    end
    local line = string.format(
        L("%s %d purchases, %d units (%d from lots bought in part, %d whole lots)  •  paid %s - %s, median %s"),
        seen,
        e.buys,
        math.floor(e.units + 0.5),
        math.floor(e.sure + 0.5),
        math.floor(e.lots + 0.5),
        U.money(e.low),
        U.money(e.high),
        U.money(e.median)
    )
    if e.sweeps > 0 then
        line = line .. " " .. string.format(L("%d one-off sweeps counted at a ceiling."), e.sweeps)
    end
    return line
end

local function dealSentence(d)
    if d.mode == "disenchant" then
        return string.format(
            L("Buy %d for %s and disenchant: the materials fetch about %s each. Profit: %s."),
            d.qty,
            U.money(d.cost),
            U.money(d.exit),
            U.money(d.profit)
        )
    end
    if d.mode == "shop" and d.planMode == "vendor" then
        return string.format(
            L("Buy %d for %s. The plan allows up to %s each."),
            d.qty,
            U.money(d.cost),
            U.money(d.shopMax)
        )
    end
    if d.mode == "shop" and d.resell and (d.plan or d.transfer) then
        return string.format(L("Buy %d for %s and relist at %s each."), d.qty, U.money(d.cost), U.money(d.resell))
    end
    if d.mode == "shop" and d.resell then
        -- The same figure as the buy out on Undercuts: what the units bring once resold, after the cut.
        return string.format(
            L("Buy %d for %s and resell at %s with your auction: %s after the %d%% cut once they sell."),
            d.qty,
            U.money(d.cost),
            U.money(d.resell),
            UI.signed(d.profit),
            UI.pct(F.Market.CUT)
        )
    end
    if d.mode == "shop" then
        return string.format(
            L("Buy %d for %s; your shopping list allows up to %s each (saving %s)."),
            d.qty,
            U.money(d.cost),
            U.money(d.exit),
            U.money(d.profit)
        )
    end
    return string.format(
        L("Buy %d for %s; list at %s each. Profit after the %d%% cut: +%s."),
        d.qty,
        U.money(d.cost),
        U.money(d.exit),
        UI.pct(F.Market.CUT),
        U.money(d.profit)
    )
end

-- A span of time in words: "40 min", "3.5 h", "2.1 days".
function UI.duration(seconds)
    if not U.finite(seconds) or seconds < 0 then
        return "?"
    end
    local hours = seconds / 3600
    if hours < 1 then
        return string.format(L("%d min"), math.max(1, math.floor(hours * 60 + 0.5)))
    elseif hours < 48 then
        return string.format(L("%.1f h"), hours)
    end
    return string.format(L("%.1f days"), hours / 24)
end

local function gold(s)
    return UI.C.gold .. L(s) .. "|r"
end

-- What a resale is worth on average (Market.expectedProfit: the sale and what unsold stock is
-- still worth, each by its chance) and the return a day on the money it ties up until its
-- units sell at `perDay` (Market.dayReturn). nil without a Sure.
function UI.expectedLine(d, perDay, expected, approx)
    if d.strategy ~= "median" then
        expected = d.ev
    end
    if not U.finite(expected) or not U.finite(d.profit) then
        return nil
    end
    local line = string.format(
        L("%s %s on average, counting the chance it does not sell"),
        gold("Expected"),
        (approx and "~" or "") .. UI.signed(math.floor(expected + 0.5))
    )
    local daily, days = F.Market.dayReturn(expected, d.cost, d.qty, perDay)
    if daily then
        line = line
            .. "  •  "
            .. string.format(
                L("%s%% a day on the money over %s"),
                string.format("%.1f", daily * 100),
                UI.duration(days * 86400)
            )
    end
    return line
end

-- A resale below the median: what it buys, the median it relists at, the profit after the
-- cut and the deposits, and its risk (Sure with its limits, the sales sample behind them).
function UI.medianDetail(d, roi, each, estimate, now)
    local lines = {
        string.format(
            L("%s %d x %s = %s  •  %s at %s each (usual price of %d days)"),
            gold("Buy"),
            d.qty,
            U.money(each),
            U.money(d.cost),
            gold("Relist"),
            U.money(d.exit),
            d.days or 0
        ),
        string.format(
            L("%s %s (%d%%) after the %d%% cut and %s of deposits at risk"),
            gold("Profit"),
            UI.signed(d.profit),
            roi,
            UI.pct(F.Market.CUT),
            U.money(d.risk or 0)
        ),
    }
    local expected, sure, approx = UI.dealExpected(d, now)
    local perDay = estimate and estimate.known and estimate.perDay or d.perDay
    lines[#lines + 1] = UI.expectedLine(d, perDay, expected, approx)
    local risk = gold("Risk") .. " " .. UI.sureLimitsText(sure)
    if d.key and (approx or not U.finite(sure)) then
        local other = F.Deals.otherEstimate(d.key, d.exit, F.Deals.sellQty(d), now)
        if other then
            risk = gold("Risk")
                .. " "
                .. string.format(
                    other.churn and L("about Sure %s, Est./day %.1f from %d days of its listings")
                        or other.peers and L("about Sure %s, Est./day %.1f from %d gear items of about this price")
                        or L("about Sure %s, Est./day %.1f from %d other endings of the item"),
                    U.finite(sure) and (UI.pct(sure) .. "%") or UI.common.none(),
                    other.perDay,
                    other.n
                )
        end
    end
    -- Without scan pairs of the player's own the site's sales judged the reset (M.evaluateMedian).
    local sample = d.siteSales and d or d.quality
    local limits = UI.estimateLimits(sample)
    if limits then
        risk = risk .. "  •  " .. limits
    end
    lines[#lines + 1] = risk
    if d.siteSales then
        lines[#lines + 1] = UI.C.dim .. UI.siteDemandNote() .. "|r"
    elseif d.quality then
        lines[#lines + 1] = UI.C.dim .. UI.sampleLine(d.quality) .. "|r"
    end
    if d.weak then
        local warning = sample
                and (sample.perDay or 0) <= 0
                and L("No sales measured near this price. This reset is speculative.")
            or d.missed and L("Limited data. The sales of this item are not measured well yet.")
            or L(
                "Limited data. The reset is capped at one day of estimated sales, with a minimum allowance of one unit."
            )
        lines[#lines + 1] = UI.C.warn .. warning .. "|r"
    end
    lines[#lines + 1] = string.format(
        L(
            "Market reset buys every lot below the target price (%d lots, up to %s per unit). Other sellers can undercut you before you sell."
        ),
        d.lots and #d.lots or 0,
        U.money(d.maxUnit or d.exit or 0)
    )
    if d.missed then
        lines[#lines + 1] = UI.C.warn .. UI.common.missedLine(d) .. "|r"
    end
    return lines
end

local function lossText(loss)
    local n = UI.pct(loss)
    if n == 0 and loss > 0 then
        return "<1%"
    end
    return "~" .. n .. "%"
end

-- The chance of a loss of a disenchant deal and of one item of it, as texts, and its colour, which turns
-- where Sure's does. nil when it is not known.
function UI.common.lossChance(d)
    local loss = F.Disenchant.lossOf(d)
    if not loss then
        return nil
    end
    local single = d.qty > 1 and F.Disenchant.lossChance(d.id, 1, d.cost / d.qty)
    return lossText(loss),
        single and lossText(single) or nil,
        loss > 0.6 and UI.C.bad or loss > 0.3 and UI.C.warn or UI.C.good
end

-- A disenchant deal's value is the average of many disenchants (Disenchant.outcomes): one item
-- rolls dust, an essence or a shard, and a player who bought one and got the cheap roll lost gold.
-- Said before the purchase: the chance of that, or that it can happen when the chance is not known, with
-- the player's own lowest result when there is one. Shared with Classic 3.5.
function UI.common.disenchantRisk(d)
    if not d or d.mode ~= "disenchant" then
        return nil
    end
    local all, single, color = UI.common.lossChance(d)
    if single then
        return color
            .. string.format(L("Chance of a loss: %s for all %d, %s for a single one."), all, d.qty, single)
            .. "|r"
    elseif all then
        return color .. string.format(L("Chance of a loss: %s."), all) .. "|r"
    end
    local each = (tonumber(d.cost) or 0) / math.max(1, tonumber(d.qty) or 1)
    local low = F.Disenchant.observedRange(d.id)
    if low and low < each then
        return UI.C.warn
            .. string.format(
                L(
                    "One of your disenchants here brought only %s, and this item costs %s. The profit holds as an average over several."
                ),
                U.money(low),
                U.money(math.floor(each + 0.5))
            )
            .. "|r"
    end
    if (tonumber(d.qty) or 1) < 5 then
        return UI.C.warn
            .. L(
                "The value is an average over many disenchants: one item can bring less than you paid. The average holds over several."
            )
            .. "|r"
    end
end

local function disenchantRange(d)
    local low, high, n = F.Disenchant.observedRange(d.id)
    if low then
        return string.format(
            L("After the cut, %d of your disenchants in this group yielded %s to %s in materials."),
            n,
            U.money(low),
            U.money(high)
        )
    end
    return L("The estimate includes the auction cut. Results vary. Too few priced disenchants to show a range.")
end

-- The first limit a review row misses, by the names it has in Settings.
local function limitReason(d)
    local limit = UI.common.reviewLimits(d)[1]
    return limit and L(limit.where) .. ": " .. L(limit.label) .. " " .. limit.now
end

-- The selected deal under the table, one subject per line, each line led by its subject:
--   Buy / Sell / Profit   what it costs, where it goes, what it brings
--   Demand                buyers a day at the price, how long the units take, how old the data is
--   Seen                  the purchases the demand rests on
--   Sure                  how sure the resale is to pay back (UI.sureSentence)
function UI.dealDetail(d, estimate, h, now)
    if d.pendingDeposit then
        return {
            UI.C.warn
                .. L("Waiting for item data to calculate the deposit. Check the price again once it loads.")
                .. "|r",
        }
    end
    if d.limitsChanged and not d.review and not d.provisional then
        return { UI.C.warn .. L("Check the current listings to update this offer.") .. "|r" }
    end
    local roi = d.cost > 0 and UI.pct(d.profit / d.cost) or 0
    local each = math.floor(d.cost / math.max(1, d.qty) + 0.5)
    if d.review then
        if d.mode == "vendor" then
            local reason = limitReason(d)
            return {
                UI.C.warn
                    .. L("Review only")
                    .. "|r  •  "
                    .. (reason or L("Check price"))
                    .. "  •  "
                    .. string.format(
                        L("%d × %s  •  Vendor pays %s each  •  Profit %s (%d%%)"),
                        d.qty,
                        U.money(each),
                        U.money(d.vendor),
                        U.money(d.profit),
                        roi
                    ),
                L("Approve once checks the exact price again. Buy is a separate step."),
            }
        end
        local reason
        if d.mode == "disenchant" then
            reason = d.review == "budget" and L("The current spending budget does not cover this item")
                or (d.review == "total" or d.review == "roi" or d.review == "loss") and limitReason(d)
            if reason then
                return {
                    UI.C.warn
                        .. L("Review only")
                        .. "|r  •  "
                        .. string.format(
                            L("%d × %s  •  Disenchant value %s each  •  Profit %s"),
                            d.qty or 1,
                            U.money(each),
                            U.money(d.exit or 0),
                            U.money(d.profit or 0)
                        ),
                    reason,
                    L("Approve once checks the exact price again. Buy is a separate step."),
                    L(
                        "Disenchant value is estimated from expected materials and their usual prices. Check the current listings before buying."
                    ),
                    disenchantRange(d),
                    UI.common.disenchantRisk(d),
                }
            end
        end
        return {
            UI.C.warn
                .. L("Review only")
                .. "|r  •  "
                .. (
                    reason
                    or L(
                        "Asking prices show possible profit, not sales. Review rows are excluded from totals and buying."
                    )
                ),
            string.format(
                L("Potential profit %s after the auction cut and deposit. Collect another Full Scan to measure demand."),
                U.money(d.profit)
            ),
        }
    end
    if d.strategy == "median" then
        return UI.medianDetail(d, roi, each, estimate, now)
    end
    if d.mode == "vendor" then
        local offer = d.offer or d
        local lines = {
            string.format(
                L("%s %d x %s = %s  •  %s %s each  •  %s %s (%d%%), no risk"),
                gold("Offer"),
                offer.qty or 0,
                U.money(math.floor((offer.cost or 0) / math.max(1, offer.qty or 1) + 0.5)),
                U.money(offer.cost or 0),
                gold("Merchant pays"),
                U.money(d.exit),
                gold("Profit"),
                UI.signed(offer.profit or d.profit),
                offer.cost and offer.cost > 0 and UI.pct((offer.profit or 0) / offer.cost) or 0
            ),
        }
        -- What this click buys, when it is not the whole offer (the money in the bags, or a limit).
        if d.short then
            lines[#lines + 1] = string.format(
                L(
                    "The money in the bags cannot buy any of it yet: %s is needed. The offer stays listed; press Check price later."
                ),
                U.money(offer.cost or 0)
            )
        elseif (offer.qty or 0) > (d.qty or 0) and not F.Trade.takingOne(d) then
            lines[#lines + 1] = string.format(
                L("%s buys the %d units the money covers now (of %d on the shelf): %s. The rest needs %s more."),
                gold("Buy"),
                d.qty or 0,
                offer.qty or 0,
                U.money(d.cost or 0),
                U.money(math.max(0, (offer.cost or 0) - (d.cost or 0)))
            )
        end
        if d.vendorHow == "estimate" then
            lines[#lines + 1] = L("The vendor price includes the safety margin in Settings > Buying.")
        end
        if d.refused then
            lines[#lines + 1] = L("A merchant has refused this item before: check that it can be sold before buying.")
        end
        lines[#lines + 1] = UI.common.testBuyNote(d)
        if d.kind ~= "commodity" then
            lines[#lines + 1] = L("Items are bought one auction per click; the next lot is checked ahead.")
        end
        return lines
    end
    if d.mode == "disenchant" then
        local lines = { dealSentence(d) }
        if d.keep then
            lines[#lines + 1] = string.format(L("Selling the item intact could bring %s each."), U.money(d.keep))
        end
        lines[#lines + 1] = disenchantRange(d)
        lines[#lines + 1] = UI.common.disenchantRisk(d)
        return lines
    end
    if d.mode ~= "flip" then
        return { dealSentence(d), dealOutlook(d) }
    end
    local lines = {
        string.format(
            L("%s %d x %s = %s  •  %s at %s each  •  %s %s (%d%%) after the %d%% cut"),
            gold("Buy"),
            d.qty,
            U.money(each),
            U.money(d.cost),
            gold("Sell"),
            U.money(d.exit),
            gold("Profit"),
            UI.signed(d.profit),
            roi,
            UI.pct(F.Market.CUT)
        ),
    }
    lines[#lines + 1] = UI.expectedLine(d, estimate and estimate.known and estimate.perDay)
    local why = UI.exitWhy(d, h)
    if why then
        lines[#lines + 1] = why
    end
    local floor = U.finite(d.exit) and math.floor(0.85 * d.exit) or nil
    -- The sample behind Demand and Sure. Below the thresholds the same numbers as the columns,
    -- Demand marked "~" (Sure "?"), and the reason under them.
    local q = U.finite(d.exit) and F.Market.quality(h, d.exit, now) or nil
    local thin = q and not q.reliable and (q.reason ~= "no_data" or (estimate and estimate.known))
    if estimate and estimate.known then
        local line = string.format(
            L("%s %s a day at %s or more"),
            gold("Demand"),
            UI.perDayText(estimate.perDay, thin and q or nil, estimate),
            U.money(floor or 0)
        )
        if estimate.perDay > 0 then
            line = line
                .. "  •  "
                .. string.format(L("%d sell in about %s"), d.qty, UI.duration(d.qty / estimate.perDay * 86400))
        end
        if estimate.age then
            line = line
                .. "  •  "
                .. string.format(L("data %s old"), UI.duration(estimate.age))
                .. (estimate.stale and L(" (old data)") or "")
        end
        if estimate.siteAt then
            line = line .. "  •  " .. UI.rateSource(estimate, true)
        end
        lines[#lines + 1] = line
        if estimate.siteAt then
            lines[#lines + 1] = UI.siteDemandNote()
        end
    elseif not thin then
        lines[#lines + 1] = gold("Demand")
            .. " "
            .. L("Sale estimate unavailable: collect two full scans with usable price data.")
    end
    if thin then
        lines[#lines + 1] = UI.noReliable(q)
        if q.watched then
            lines[#lines + 1] = UI.C.dim .. UI.sampleLine(q) .. "|r"
        end
    end
    lines[#lines + 1] = UI.saleEvidenceLine(h, floor)
    local sure = UI.sureSentence(d, now)
    if sure then
        lines[#lines + 1] = sure
    end
    if q and q.reliable then
        local shown = {}
        shown[#shown + 1] = UI.estimateLimits(q)
        local s = F.Deals.sure(d, now)
        if s then
            shown[#shown + 1] = UI.sureLimitsText(s)
        end
        shown[#shown + 1] = UI.sampleLine(q)
        lines[#lines + 1] = UI.C.dim .. table.concat(shown, "  •  ") .. "|r"
    end
    if d.missed then
        lines[#lines + 1] = UI.C.warn .. UI.common.missedLine(d) .. "|r"
    end
    return lines
end

-- The stat card's four facts, as the model's facts(): the part of the week an item is cheapest in
-- (to buy) and dearest in (to sell), how long `qty` of it takes to sell at `perDay`, and how far
-- its price swung around its median in the 14 days of `points`.
local function observedTiming(view, h, now)
    if not h or not F.Market.rangePrices or not F.Market.slot then
        return
    end
    local range = (view and view.choice or UI.chartChoice.detail).range
    local points, unit = F.Market.rangePrices(h, now, range, view and view.site)
    local low, high, distinct = nil, nil, false
    for _, point in ipairs(points or {}) do
        if U.finite(point.v) and point.v > 0 then
            if not low or point.v < low.v then
                low = point
            end
            if not high or point.v > high.v then
                high = point
            end
        end
    end
    if not low or not high or low.v >= high.v then
        return
    end
    for _, point in ipairs(points) do
        if U.finite(point.v) and point.v > 0 and point.v ~= low.v and point.v ~= high.v then
            distinct = true
            break
        end
    end
    -- Two different observations are enough for a useful observed timing. The explicit check
    -- keeps a pair of duplicate points from turning an otherwise flat range into a forecast.
    if not distinct and low.d == high.d then
        return
    end
    local stats = F.Market.priceStats(points)
    if not stats or not U.finite(stats.median) or stats.median <= 0 then
        return
    end
    local _, lowPart = F.Market.slot(low.d * unit)
    local _, highPart = F.Market.slot(high.d * unit)
    if not lowPart or not highPart then
        return
    end
    return {
        low = { p = lowPart, f = low.v / stats.median, observed = true },
        high = { p = highPart, f = high.v / stats.median, observed = true },
        observed = true,
    }
end

function UI.insightFacts(view, h, now, qty, perDay, vendor, points, rateSource)
    local setMetric = view.setMetric
    local timing = h and F.Market.timing(h, now)
    local observed = observedTiming(view, view and view.h or h, now)
    view.timing = timing
    local function gap(f)
        local v = (f or 1) - 1
        return (v < 0 and UI.theme.minus() or "+") .. string.format("%.1f%%", math.abs(v * 100))
    end
    if timing and timing.ready and UI.slotName then
        -- A site pattern can know only the weekday: its slot then has no time of day and read
        -- "Any time" beside a Buy time chart with a clear low and high. The chart's own hours win.
        local low = not timing.low.p and observed and observed.low or timing.low
        local high = not timing.high.p and observed and observed.high or timing.high
        -- Only a price really seen has its distance shown: what a pattern promised did not come.
        setMetric(1, UI.slotName(low), low.observed and gap(low.f) or nil)
        setMetric(2, UI.slotName(high), high.observed and gap(high.f) or nil)
    elseif timing and timing.flat then
        setMetric(1, L("No clear pattern"))
        setMetric(2, L("No clear pattern"))
    elseif observed and UI.slotName then
        setMetric(1, UI.slotName(observed.low), gap(observed.low.f))
        setMetric(2, UI.slotName(observed.high), gap(observed.high.f))
    else
        setMetric(1, "—")
        setMetric(2, "—")
    end
    if vendor then
        setMetric(3, UI.sentence(L("at once")), L("merchant"))
    elseif U.finite(perDay) and perDay > 0 then
        local days = math.max(1, qty or 1) / perDay
        local shown = days < 1 / 24 and L("<1 h")
            or days < 1 and string.format(L("~%d h"), math.floor(days * 24 + 0.5))
            or string.format(L("~%.1f d"), days)
        setMetric(3, shown, rateSource)
    else
        setMetric(3, "—")
    end
    local stats = F.Market.priceStats(points)
    if (stats.n or 0) >= 2 and (stats.median or 0) > 0 then
        local swing = (stats.high - stats.low) / 2 / stats.median
        setMetric(4, string.format("±%d%%", UI.pct(swing)), L("14 days"))
    else
        setMetric(4, "—")
    end
end

-- Fills `view` (UI.buildInsight) for an item: `o` has key, link, id, source (the line under the
-- name), price (the figure when no market price is known), qty, perDay and vendor.
-- The inputs of the last insight drawn on each panel. A redraw with the same item, figures, data
-- revision, second, language, text size, icon and name draws the same panel (an item's icon and
-- name can arrive later without a new revision), and the pages redraw on every
-- click and item reply: the Deals page rebuilt its panel each time (20 KB and 0.5 ms with 400
-- deals), the other pages theirs (17 KB). The range pills repaint the chart themselves
-- (switchRange).
local insightDrawn = setmetatable({}, { __mode = "k" })
-- The icon and name the panel shows for an item, as fillInsight reads them.
local function insightFace(key, link, id, name)
    if not id and key then
        local item = U.parseKey(key)
        id = item and item.id
    end
    return id and icon(id) or false, (key or id) and nameOf(key, link, name) or false
end

local function sameInsight(view, now, a, b, c, d, e, f, g, h)
    local k = insightDrawn[view]
    if not k then
        k = {}
        insightDrawn[view] = k
    end
    local second = math.floor(now or 0)
    local version, language = F.Engine.version, F.Locale.current
    local size = F.db and F.db.settings.textSize
    if
        k.second == second
        and k.version == version
        and k.language == language
        and k.size == size
        and k.theme == UI.theme
        and k[1] == a
        and k[2] == b
        and k[3] == c
        and k[4] == d
        and k[5] == e
        and k[6] == f
        and k[7] == g
        and k[8] == h
    then
        return true
    end
    k.second, k.version, k.language, k.size, k.theme = second, version, language, size, UI.theme
    k[1], k[2], k[3], k[4], k[5], k[6], k[7], k[8] = a, b, c, d, e, f, g, h
    return false
end

function UI.fillInsight(view, o, h, now)
    if not view then
        return
    end
    view.siteDemand, view.salesHistory, view.estimate = nil, h, false
    -- The layers are of one item. The same item can come without its key first (UI.previewMarket).
    if o and (o.key or o.id) then
        local parsed = U.parseKey(o.key)
        local id, seen = o.id or parsed and parsed.id, view.layerItem
        if seen and (seen.key and o.key and seen.key ~= o.key or seen.id ~= id) then
            view.over = nil
        end
        view.layerItem = { key = o.key, id = id }
    end
    local value = view.metrics[3]
    local white = UI.theme.rgb.white
    value:SetTextColor(white[1], white[2], white[3])
    view.itemTip.key, view.itemTip.link, view.itemTip.historyID = o and o.key, o and o.link, o and o.id
    view.qty = o and o.qty
    local selected = o and o.key and not o.preview or false
    view.historyLink:SetShown(not view.window and o ~= nil and (o.key or o.id) ~= nil)
    view.shopFrom = selected and view ~= UI.shopInsight and view ~= UI.dealInsight
    view.site, view.siteLabel, view.median, view.localLow = nil, nil, nil, nil
    if not o then
        view.icon:SetTexture(nil)
        view.icon:SetAlpha(0)
        view.name:SetText("")
        view.baseSource = L("Market reference (14 days)")
        view.price:SetText("")
        view.change:SetText("")
        for i in ipairs(view.metrics) do
            view.setMetric(i, "—")
        end
        view.points, view.h, view.now, view.timing = {}, nil, now, nil
        view.emptyText = L("Select an item to see its prices.")
        view.empty:SetText(view.emptyText)
        view.paintView()
        return
    end
    local item = U.parseKey(o.key)
    local id = o.id or item and item.id
    view.icon:SetTexture(id and icon(id))
    view.icon:SetAlpha(id and 1 or 0)
    local rawName = nameOf(o.key, o.link, o.name)
    local title = U.linkName(rawName) or rawName or o.key
    view.name:SetText(title)
    view.name:SetFontObject(UI.theme.strong(view.nameKey, view.nameSize, UI.theme.rgb.white))
    local imported = UI.localHistory(o.key, h, now)
    local display = imported or h and UI.chartHistory(o.key, h, now)
    local external = display and display.externalDays and next(display.externalDays)
    view.baseSource = imported and L("Auctionator median low")
        or external and L("FF with Auctionator lows")
        or o.source
        or L("Market reference")
    local reference = o.reference or F.Market.marketReference(h, now)
    local current = reference.current and reference.current.price
    local median = reference.combined and reference.combined.median
    view.site = h and o.key and F.Raw.siteQuote(F.Engine.scope(), o.key, h, now)
    if view.site and not imported then
        if U.finite(current) then
            view.localLow = current
        elseif U.finite(median) then
            view.median = median
        end
        if o.market and not external then
            view.siteLabel = (view.localLow or reference.own.n > 0) and L("FF + Site") or L("Site")
        end
    end
    local marketPrice = imported and imported.reference
        or U.finite(current) and current
        or U.finite(median) and median
        or o.price
    view.price:SetText(U.finite(marketPrice) and U.insightMoney(marketPrice) or "")
    local change = reference.current and reference.current.vsMedian
    if not U.finite(change) then
        local trend = reference.trends and reference.trends[3]
        change = trend and trend.change
    end
    if U.finite(change) and math.abs(change) >= 0.0005 then
        local sign = change > 0 and "+" or UI.theme.minus()
        local color = change > 0 and UI.C.good or UI.C.bad
        view.change:SetText(color .. sign .. string.format("%.1f%%", math.abs(change * 100)) .. "|r")
    else
        view.change:SetText("")
    end
    local points = F.Market.dayPrices(h and h.days, now, 14, "m")
    view.points, view.h, view.now = points, display or h, now
    view.emptyText = not display and L("No prices in this range yet.") or nil
    -- A bid, spending limit or crafting cost is not a resale target. Only
    -- use an explicit sale price or the item's usual market price.
    local perDay, sale = o.perDay, o.sale
    if not o.vendor and not perDay and o.key and h and not imported then
        local price = o.sellPrice or F.Market.usual(h)
        if U.finite(price) and price > 0 then
            sale = F.Deals.rateOf(o.key, h, price, now, o.qty)
            if sale.known then
                perDay = sale.perDay
            end
        end
    end
    if not o.vendor and sale and sale.siteAt then
        view.siteDemand = sale
        local tint = sale.stale and UI.theme.rgb.dim or UI.theme.rgb.amber
        value:SetTextColor(tint[1], tint[2], tint[3])
    end
    UI.insightFacts(view, h, now, o.qty, perDay, o.vendor, points, UI.rateSource(sale, true))
    view.estimate = not o.vendor and U.finite(perDay) and perDay > 0 and perDay or false
    view.paintView()
end

-- Strategy pages share Deals' chart controls, including when a scan has no history.
function UI.previewMarket(view, key, price, preview, id, name)
    local now = F.Engine.clock()
    -- The recipe can identify the product before the auction house resolves its market key.
    local h = key and F.Data.market(F.db, F.Engine.scope()).history[key]
    if
        view
        and sameInsight(
            view,
            now,
            key or false,
            price or false,
            preview or false,
            id or false,
            name or false,
            h or false,
            insightFace(key, nil, id, name)
        )
    then
        return
    end
    if not key and not id then
        UI.fillInsight(view, nil, nil, now)
        return
    end
    UI.fillInsight(view, {
        key = key,
        id = id,
        name = name or not key and (U.itemInfo(id) or ("item:" .. id)) or nil,
        price = price,
        preview = preview,
        market = true,
        source = preview and L("Preview · market") or L("Market reference"),
    }, h, now)
end

-- The four figures under a strategy's table. The optional `about` entries say in the hover what a
-- figure measures: locale keys, or functions of the values passed to the callable summary.
function UI.strategySummary(list, tables, labels, about, visible)
    local foot = UI.tableFoot(list, tables, {
        {},
        { L(labels[2]) },
        { L(labels[3]), "green" },
        { L(labels[4]) },
    }, visible)
    -- Callable for the page's refresh, with the figures in reach of the diagnostics and the tests.
    -- Lua 5.1 functions cannot carry fields, so this is a callable table.
    return setmetatable({ tiles = foot.tiles, bar = foot }, {
        __call = function(_, count, second, third, fourth)
            local values = { count, second, third, fourth }
            for i = 1, 4 do
                local amount = values[i]
                local note = about and about[i]
                if type(note) == "function" then
                    note = note(count, second, third, fourth)
                elseif note then
                    note = L(note)
                end
                local value = i == 1 and count or U.tableMoney(U.finite(amount) and amount or 0)
                foot.tiles[i]:set(value, U.finite(amount) and amount < 0 and UI.theme.rgb.red or nil, note or "")
            end
        end,
    })
end

function UI.updateDealInsight(d, estimate, h, now, preview)
    local view = UI.dealInsight
    -- The estimate is not compared: the page makes it again on each redraw from the same deal,
    -- history and second.
    if not view then
        return
    end
    local face, title = insightFace(d and d.key, d and d.link, d and d.id)
    if sameInsight(view, now, d or false, h or false, preview or false, face, title) then
        return
    end
    if not d then
        UI.fillInsight(view, nil, nil, now)
        return
    end
    local reference = F.Market.marketReference(h, now)
    local known = reference.current and U.finite(reference.current.price)
        or reference.combined and U.finite(reference.combined.median)
    -- No period in the name: the range pills beside it choose 24 hours, 7 or 30 days.
    local source = preview and "Preview · market" or "Market reference"
    if not known then
        source = d.mode == "vendor" and (preview and "Preview · vendor price" or "Vendor price")
            or (preview and "Preview · sell price" or "Suggested sell price")
    end
    UI.fillInsight(view, {
        key = d.key,
        link = d.link,
        id = d.id,
        source = L(source),
        market = known,
        reference = reference,
        preview = preview,
        price = unitExit(d),
        qty = d.qty,
        perDay = estimate and estimate.known and estimate.perDay or nil,
        sale = estimate,
        sellPrice = (d.mode == "flip" or d.mode == "median") and d.exit or nil,
        vendor = d.mode == "vendor",
    }, h, now)
end

-- The switch of each strategy in All (Settings, Buying), by the name its rows carry.
local allSwitch = {}
for _, strategy in ipairs(F.Rules.STRATEGIES) do
    allSwitch[strategy[3]] = strategy[1]
end

-- Whether All shows a strategy at all.
function UI.allShows(route)
    return F.db.settings[allSwitch[route]] ~= false
end

local function allReadyOnly()
    return F.db.settings.allReadyOnly == true
end

-- The selected deal while its price is being checked, its quote waits for Confirm or its purchase
-- is on the way: a check clears the figures All filters by, and dropping the row would cancel it.
local function inUse(d)
    local op = F.Trade.op
    return UI.section == "deals"
        and UI.filter == "all"
        and UI.selected == d.key
        and not d.review
        and (op and op.key == d.key or F.Trade.quoteFor(d, op) or F.Deals.pending(d.key))
end

-- The limit is worked out once a redraw, not for every deal of it.
local costLimit = {}
local function withinCost(cost)
    local s, c = F.db.settings, costLimit
    local round, version = UI.countRound, F.Engine.version
    if c.round ~= round or c.version ~= version or c.settings ~= s or c.value ~= s.allMaxGold then
        c.round, c.version, c.settings, c.value = round, version, s, s.allMaxGold
        c.cap = F.Market.goldLimit(s, "allMaxGold", F.Engine.wallet())
    end
    local cap = c.cap
    return not cap or not cost or cost <= cap
end

-- Hide resales with limited data: fewer than two pairs of scans compared at this price.
local function thinData(key, exit, now)
    if not F.db.settings.allHideWeak then
        return false
    end
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    local sale = h and F.Market.saleability(h, exit, now)
    return not sale or not sale.known or (sale.pairs or 0) < 2
end

-- Bids and trips are bid on and bought on pages of their own. All lists them as rows that open the
-- page: they are not deals, so neither Buy nor Check all gets them, and a key of their own
-- ("info:...") keeps them from ever being the selected deal.
local INFO = {
    bids = {
        page = "bids",
        label = "Bids",
        tip = "Opens Bids. An auction is bid on there, never from All.",
    },
    transfer = {
        page = "transfer",
        label = "Houses",
        tip = "Opens Between houses. The lots of a trip are checked and bought there.",
    },
}
UI.common.INFO = INFO

local function bidInfo(out)
    local seen = {}
    for _, c in ipairs(F.Bids.current()) do
        -- One auction can be won once, though several scanned lots may point to it.
        if not seen[c.key] then
            seen[c.key] = true
            local row = F.Bids.figures(c)
            out[#out + 1] = {
                info = "bids",
                key = "info:bids:" .. c.key,
                itemKey = c.key,
                id = c.id,
                qty = row.qty,
                cost = row.cost,
                exit = row.exit,
                profit = row.profit,
                resale = row.route == "auction",
                route = row.route,
                sureOf = function(now)
                    return F.Bids.sure(c, now, row)
                end,
                rateOf = row.route == "auction" and function(now, history)
                    return F.Deals.rateOf(c.key, history[c.key], row.exit, now, row.qty)
                end or nil,
                target = c.key,
            }
        end
    end
end

-- The house the goods of Between houses are carried to: Est./day and Sure are its own, as that page shows them.
local function tripHouse()
    local trip = F.Transfer.trip()
    return trip and trip.to or select(2, F.Transfer.houses(UI.transferState and UI.transferState.direction))
end

-- Whether a trip's goods are as likely to sell there as Minimum Sure asks.
local function tripSells(to, key, price, now)
    local minimum = tonumber(F.db.settings.allMinSure) or 0
    if minimum <= 0 then
        return true
    end
    local _, sure = F.Deals.houseSales(to, key, price, now)
    return U.finite(sure) and sure >= minimum
end

-- The lots of the trip Between houses offers or has under way, the ones its tab counts. A lot found
-- at the auction house for a trip under way has the figures of its listings.
local function transferInfo(out)
    local found = {}
    for _, d in ipairs(F.Deals.list) do
        for route in F.Deals.eachRoute(d) do
            if route.transfer then
                found[d.key] = route
                break
            end
        end
    end
    local to = tripHouse()
    local function add(key, e, name)
        local item, sell = U.parseKey(key), e.sell or e.exit
        local rate = e.perDay
        out[#out + 1] = {
            info = "transfer",
            key = "info:transfer:" .. key,
            itemKey = key,
            id = item and item.id,
            link = e.link,
            name = name,
            qty = e.qty,
            cost = e.cost,
            exit = sell,
            profit = e.profit,
            to = to,
            sureOf = function(now)
                local _, sure, site = F.Deals.houseSales(to, key, sell, now)
                return sure, site
            end,
            rateOf = function(now)
                local perDay, _, site = F.Deals.houseSales(to, key, sell, now)
                perDay = perDay or rate
                return { known = perDay ~= nil, perDay = perDay, siteAt = site and now or nil }
            end,
            target = key,
        }
    end
    for _, line in ipairs(UI.common.transferOffers()) do
        if not line.bought or line.bought < line.qty then
            add(line.key, found[line.key] or line, line.name)
            found[line.key] = nil
        end
    end
    for key, route in pairs(found) do
        add(key, route)
    end
end

-- The rows as their pages have them, before the filters of All.
local infoKept = {}
local function infoSource(now)
    local version, scope = F.Engine.version, F.Engine.scope()
    local direction = UI.transferState and UI.transferState.direction
    local kept = infoKept
    if
        kept.version ~= version
        or kept.direction ~= direction
        or kept.scope ~= scope
        or kept.classic ~= UI.classic
        or kept.at ~= math.floor(now)
    then
        kept = { version = version, scope = scope, classic = UI.classic, direction = direction }
        kept.at, kept.rows = math.floor(now), {}
        bidInfo(kept.rows)
        transferInfo(kept.rows)
        infoKept = kept
    end
    return kept.rows
end

-- The same filters as a deal's: the strategy's switch, the profile's limits, the cost, and for what
-- is sold at the auction house the data behind it and its Sure. None of them is ready to buy here.
-- Second value: the filter that hides the row (HIDDEN), nil for a strategy switched off.
local asResale = { mode = "flip" }
local function infoAllowed(row, now)
    if not UI.allShows(row.info) then
        return false
    elseif allReadyOnly() then
        return false, "ready"
    end
    if row.info == "bids" then
        asResale.profit, asResale.cost = row.profit, row.cost
        if not F.Deals.profileAllows(asResale) then
            return false, "limits"
        end
    end
    if not withinCost(row.cost) then
        return false, "cost"
    end
    if row.info == "transfer" then
        local sells = tripSells(row.to, row.target, row.exit, now)
        return sells, not sells and "sure" or nil
    elseif not row.resale then
        return true
    end
    if thinData(row.itemKey, row.exit, now) then
        return false, "weak"
    end
    local minimum = tonumber(F.db.settings.allMinSure) or 0
    if minimum <= 0 then
        return true
    end
    local sure = row.sureOf(now)
    if U.finite(sure) and sure >= minimum then
        return true
    end
    return false, "sure"
end

-- What the filters of All hide, by the filter: a tab that counts 196 market resets beside a list
-- without one looks broken until something names the setting.
local HIDDEN = {
    {
        "sure",
        "%d below Minimum Sure %s",
        function(s)
            return F.Rules.show("allMinSure", F.Rules.unit(s, "allMinSure"), tonumber(s.allMinSure) or 0)
        end,
    },
    {
        "cost",
        "%d over Maximum deal cost %s",
        function(s)
            return F.Rules.show("allMaxGold", F.Rules.unit(s, "allMaxGold"), tonumber(s.allMaxGold) or 0)
        end,
    },
    { "limits", "%d below your profile limits" },
    { "weak", "%d with few sales measured" },
    { "ready", "%d not ready to buy" },
}
function UI.common.hiddenNote(hidden)
    local s, parts = F.db.settings, {}
    for _, kind in ipairs(HIDDEN) do
        local n = hidden and hidden[kind[1]]
        if n then
            parts[#parts + 1] = string.format(L(kind[2]), n, kind[3] and kind[3](s))
        end
    end
    if parts[1] then
        return string.format(L("Hidden in All: %s. Change it in Settings > Buying."), table.concat(parts, ", "))
    end
end

local function countHidden(hidden, why)
    if hidden and why then
        hidden[why] = (hidden[why] or 0) + 1
    end
end

-- The rows All adds to the deals, filtered; `out` gets them at its end and `hidden` the count of
-- what each filter leaves out. Second value: how many there were before the filters.
function UI.common.infoRows(now, out, hidden)
    out = out or {}
    now = now or F.Engine.clock()
    local rows = infoSource(now)
    for _, row in ipairs(rows) do
        local shown, why = infoAllowed(row, now)
        if shown then
            out[#out + 1] = row
        else
            countHidden(hidden, why)
        end
    end
    return out, #rows
end

-- A click on such a row: its page, with the row chosen there.
function UI.common.openInfo(row)
    F.Engine.input()
    local target = row.target
    UI.show(INFO[row.info].page)
    -- After the page: a table keeps only a row on the screen selected (UI.common.bidRows).
    if row.info == "bids" then
        UI.bidSelected = target
    end
    UI.common.revealRow(INFO[row.info].page, function(e)
        return e == target or e.key == target
    end)
end

-- What the settings ask of every row of All, read once for a walk of the whole list: with 4,500 deals
-- reading them again for each one was the largest part of a redraw.
local function allRules()
    local shows = {}
    for route in pairs(allSwitch) do
        shows[route] = UI.allShows(route)
    end
    withinCost()
    local s, cap = F.db.settings, costLimit.cap
    local limits, readyOnly = F.Deals.limitsNow(), allReadyOnly()
    local sale = s.allHideWeak or (tonumber(s.allMinSure) or 0) > 0
    return {
        shows = shows,
        limits = limits,
        readyOnly = readyOnly,
        cap = cap,
        sale = sale,
        -- Only the strategy switches decide, so a deal's own route is enough to tell.
        open = not (limits or readyOnly or cap or sale),
    }
end

local function buyReady(d)
    if F.Trade.buyShown(d) then
        return true
    end
    -- The chosen row stays while its check is fresh: gear is bought from the last search only, and the
    -- sniper's next one took the row away from the player. Pointing at Buy asks its price again.
    return inUse(d) or UI.section == "deals" and UI.selected == d.key and F.Trade.canBuy(d)
end

-- Whether a resale has the sales and the Sure All asks for, kept for each deal. Every redraw of any page
-- asks for every deal, for the count in the side menu. The answers run out after VERDICT_KEEP seconds (up
-- to half less, by the price), at a new scan, with the site's new prices and with another record of the
-- item. Asked again inside the redraw, 3,000 deals took 80 ms outside the game and more in it. So the
-- redraw keeps the old answer, and UI.verdictStep asks again in the frames after it. A deal checked again,
-- stock bought or sold and the two settings do ask at once.
local VERDICT_KEEP = 10
local verdicts = setmetatable({}, { __mode = "k" })
local verdictRecord = setmetatable({}, { __mode = "kv" })
local basis = {}
local function verdictBasis()
    -- Read once a redraw: the same for every deal of it.
    local round, version = UI.countRound, F.Engine.version
    local s, last = F.db.settings, F.Scan.last
    if basis.round ~= round or basis.version ~= version or basis.settings ~= s then
        local market = F.Data.market(F.db, F.Engine.scope())
        local char = F.Engine.char()
        basis.round, basis.version = round, version
        basis.settings, basis.history, basis.char = s, market.history, char
        basis.owner = tostring(F.Engine.scope()) .. "|" .. tostring(char)
        basis.prices = table.concat({
            tostring(market.siteAt),
            tostring(market.siteRevision),
            tostring(market.siteSalesRevision),
        }, "|")
    end
    basis.scan = last and last.at
    if basis.used ~= basis.owner or basis.minimum ~= s.allMinSure or basis.weak ~= s.allHideWeak then
        basis.used, basis.minimum, basis.weak = basis.owner, s.allMinSure, s.allHideWeak
        verdicts = setmetatable({}, { __mode = "k" })
        UI.verdictJob = nil
    end
    return basis
end

local function askVerdict(d, now, score)
    local from = verdictBasis()
    local shown, why = true, nil
    if thinData(d.key, d.exit, now) then
        shown, why = false, "weak"
    else
        local minimum = tonumber(F.db.settings.allMinSure) or 0
        if minimum > 0 then
            local sure = (score or UI.dealSure)(d, now)
            if not (U.finite(sure) and sure >= minimum) then
                shown, why = false, "sure"
            end
        end
    end
    local p, stats = from.char.positions[d.key], from.char.stats[d.key]
    local v = verdicts[d] or {}
    v.at, v.till = now, now + VERDICT_KEEP * (1 - (U.finite(d.exit) and d.exit or 0) % 97 / 194)
    v.prices, v.scan, v.waits = from.prices, from.scan, nil
    v.exit, v.qty, v.verified, v.checked = d.exit, d.qty, d.verified, d.checkedAt
    v.held, v.since, v.sold = p and p.qty, p and p.since, stats and stats.lastSale
    v.shown, v.why = shown, why
    verdicts[d], verdictRecord[d] = v, rawget(from.history, d.key)
    return shown, why
end

local function saleVerdict(d, now, score)
    local from = verdictBasis()
    local p, stats = from.char.positions[d.key], from.char.stats[d.key]
    local v = verdicts[d]
    if
        not v
        or v.exit ~= d.exit
        or v.qty ~= d.qty
        or v.verified ~= d.verified
        or v.checked ~= d.checkedAt
        or v.held ~= (p and p.qty)
        or v.since ~= (p and p.since)
        or v.sold ~= (stats and stats.lastSale)
    then
        return askVerdict(d, now, score)
    end
    if
        not v.waits
        and (
            now < v.at
            or now >= v.till
            or v.prices ~= from.prices
            or v.scan ~= from.scan
            or verdictRecord[d] ~= rawget(from.history, d.key)
        )
    then
        local job = UI.verdictJob or { next = 1 }
        job[#job + 1], v.waits = d, true
        UI.verdictJob = job
    end
    return v.shown, v.why
end

-- Asks again for the deals whose answer ran out, a slice a frame. The page is drawn again only when All
-- shows other deals than before.
function UI.verdictStep()
    local job, now = UI.verdictJob, F.Engine.clock()
    local done = F.Share.budget(1, 16, 4)
    verdictBasis()
    while UI.verdictJob == job and job.next <= #job do
        local d = job[job.next]
        job.next = job.next + 1
        local v = verdicts[d]
        if v and v.waits then
            local shown, why = v.shown, v.why
            askVerdict(d, now)
            job.changed = job.changed or v.shown ~= shown or v.why ~= why
        end
        if done() then
            break
        end
    end
    if UI.verdictJob == job and job.next > #job then
        UI.verdictJob = nil
        if job.changed then
            F.Engine.changed()
        end
    end
end

-- Whether All shows this route, and else the filter that hides it (HIDDEN). A market reset is a
-- resale too: it has a Sure, and Minimum Sure is about every row that has to sell.
local function matchesRoute(d, now, score, held, rules)
    if rules.shows[F.Deals.routeOf(d)] == false then
        return false
    elseif rules.limits and not F.Deals.profileAllows(d, rules.limits) then
        return false, "limits"
    end
    if rules.readyOnly and not buyReady(d) then
        return false, "ready"
    end
    if held and UI.selected == d.key and inUse(d) then
        return true
    end
    local cap, cost = rules.cap, d.offer and d.offer.cost or d.cost
    if cap and cost and cost > cap then
        return false, "cost"
    end
    if d.mode ~= "flip" or not rules.sale then
        return true
    end
    return saleVerdict(d, now, score)
end

-- The deal All shows for `d`: its first route that passes every filter. A lot bought for a trip is
-- one row of Between houses, so it is nil here while that strategy is on. Second value without a
-- route: the filter that hides the lot.
function UI.allRoute(d, now, score, ignoreSelection, rules)
    rules = rules or allRules()
    if rules.open and not d.transfer and rules.shows[F.Deals.routeOf(d)] ~= false then
        return d
    end
    local hiddenBy
    for route in F.Deals.eachRoute(d) do
        if route.transfer then
            local cap = rules.cap
            if
                rules.shows.transfer ~= false
                and not rules.readyOnly
                and not (cap and route.cost and route.cost > cap)
                and tripSells(tripHouse(), d.key, route.exit, now)
            then
                return nil
            end
        else
            local shown, why = matchesRoute(route, now, score, not ignoreSelection, rules)
            if shown then
                return route
            end
            hiddenBy = hiddenBy or why
        end
    end
    return nil, hiddenBy
end

function UI.matchesAll(d, now, score)
    return UI.allRoute(d, now, score, true) ~= nil
end

-- UI.allRoute for a walk that asks about many deals (Deals.appendReviews), with the settings read once.
local function routeByRules(rules)
    return function(d, now)
        return UI.allRoute(d, now, nil, nil, rules)
    end
end

function UI.dealsForView(filter, score, actionable, counts)
    local list = F.Deals.visible(filter)
    local offers = #list
    local rules = allRules()
    if not actionable then
        F.Deals.appendReviews(filter, list, UI.allShows, counts, routeByRules(rules))
    end
    if filter ~= "all" then
        return list
    end
    local now, kept, reviews, checked, ready = F.Engine.clock(), 0, 0, 0, 0
    local hidden = counts and {}
    -- Items whose hidden deal gave its row to another strategy's review: they are on the list.
    local replaced = counts and counts.replaced
    for i, d in ipairs(list) do
        local route, why = UI.allRoute(d, now, score, nil, rules)
        if not route then
            if not (replaced and replaced[d.key]) then
                countHidden(hidden, why)
            end
        else
            kept = kept + 1
            list[kept] = route
            if i > offers then
                reviews = reviews + 1
                checked = checked + ((d.checkedAt or d.verified) and 1 or 0)
            elseif route.verified then
                checked = checked + 1
                ready = ready + (readyNow(route, now) and 1 or 0)
            end
        end
    end
    if counts then
        counts.reviews, counts.checked, counts.ready, counts.hidden = reviews, checked, ready, hidden
    end
    for i = #list, kept + 1, -1 do
        list[i] = nil
    end
    if not actionable then
        UI.common.infoRows(now, list, hidden)
    end
    if counts then
        counts.info = #list - kept
    end
    return list
end

-- Why All is empty although there is something to list; nil when there is nothing at all.
function UI.common.allEmptyText(now, hidden)
    local _, others = UI.common.infoRows(now)
    if #F.Deals.list == 0 and others == 0 then
        return nil
    end
    local s, on = F.db.settings, 0
    for route in pairs(allSwitch) do
        on = on + (UI.allShows(route) and 1 or 0)
    end
    if on == 0 then
        return L("Every strategy is off for All. Turn one on in Settings > Buying.")
    elseif allReadyOnly() then
        return L(
            "No deals are ready to buy. Use Check all on a strategy tab or turn off Only deals ready to buy in Settings > Buying."
        )
    end
    return L("No deals match the filters for All. Choose a strategy or adjust Settings.")
        .. "\n"
        .. (
            UI.common.hiddenNote(hidden)
            or string.format(
                L("Active All limits   ·   maximum cost %s   ·   minimum Sure %s   ·   sparse sales hidden %s"),
                F.Rules.show("allMaxGold", F.Rules.unit(s, "allMaxGold"), tonumber(s.allMaxGold) or 0),
                F.Rules.show("allMinSure", F.Rules.unit(s, "allMinSure"), tonumber(s.allMinSure) or 0),
                s.allHideWeak and L("yes") or L("no")
            )
        )
end

-- Chips and the Check all button don't need a copy of the sorted results.
-- One count for a page, the same rows its table lists: the chips, the side menu's Deals badge and
-- the status line all read it, so All never shows fewer than a page it takes in. Returns the
-- count, the review leads among it and, for "all", the checked deals among it, those whose check is
-- still fresh enough to buy on, and the rows of other pages (bids and trips), checked there.
local countMemo = {}
local function countKey(filter)
    return table.concat({
        filter,
        F.Engine.version,
        UI.countRound or 0,
        tostring(UI.section),
        tostring(UI.filter),
        tostring(UI.selected),
        tostring(F.Engine.scope()),
        #F.Deals.list,
    }, "|")
end

local dealCountOf
function UI.dealCount(filter, score, firstOnly, counts)
    if firstOnly or filter ~= "all" or score and not counts then
        return dealCountOf(filter, score, firstOnly, counts)
    end
    local key = countKey(filter)
    local kept = countMemo[filter]
    if UI.reuseCounts and kept and kept.key == key then
        return kept[1], kept[2], kept[3], kept[4], kept[5]
    end
    local count, reviews, checked, ready, info = dealCountOf(filter, score, false, counts)
    countMemo[filter] = { key = key, count, reviews, checked, ready, info }
    return count, reviews, checked, ready, info
end

function dealCountOf(filter, score, firstOnly, counts)
    local now, count, checked, ready = F.Engine.clock(), 0, 0, 0
    local rules = allRules()
    for _, d in ipairs(F.Deals.list) do
        local route
        if filter == "all" then
            route = UI.allRoute(d, now, score, nil, rules)
        else
            route = F.Deals.route(d, filter)
        end
        if route and (filter == "all" or F.Deals.profileAllows(route, rules.limits)) then
            if firstOnly then
                return 1
            end
            count = count + 1
            if route.verified then
                checked = checked + 1
                ready = ready + (readyNow(route, now) and 1 or 0)
            end
        end
    end
    if firstOnly then
        return 0, 0
    end
    local reviews, info = 0, 0
    if filter == "all" then
        local leads = counts and counts.leads
        if not leads then
            leads = {}
            F.Deals.appendReviews("all", leads, UI.allShows, counts, routeByRules(rules))
        end
        for _, d in ipairs(leads) do
            if UI.allRoute(d, now, score, nil, rules) then
                reviews = reviews + 1
                checked = checked + ((d.checkedAt or d.verified) and 1 or 0)
            end
        end
        info = #UI.common.infoRows(now)
        count = count + info
    else
        reviews = counts and counts[filter] or F.Deals.appendReviews(filter)
    end
    return count + reviews, reviews, checked, ready, info
end

-- Count the strategy badges in one pass. A lot can have several routes,
-- but each badge counts it once, using the same route as the table.
local seenScratch = {}
local function countRoutes(skip)
    -- seen is cleared and kept (see Deals.lua, listedScratch); totals goes back to the caller.
    local totals, seen = {}, seenScratch
    for k in pairs(seen) do
        seen[k] = nil
    end
    local D = F.Deals
    local limits = D.limitsNow()
    for i, d in ipairs(D.list) do
        for route in D.eachRoute(d) do
            local mode = D.routeOf(route)
            if mode and mode ~= skip and seen[mode] ~= i and (route == d or D.route(d, mode) == route) then
                seen[mode] = i
                if not limits or D.profileAllows(route, limits) then
                    totals[mode] = (totals[mode] or 0) + 1
                end
            end
        end
    end
    return totals
end

function UI.dealChipCounts(relayout, current, score, counts)
    if not (UI.theme and UI.theme.chipCount) then
        return
    end
    counts = counts or {}
    local routes
    local hasReviews = false
    UI.awaitingTransfer = false
    -- The other groups' chips that have a list of their own to count.
    local others = {
        stats = UI.itemCount,
        journal = function()
            return #F.Data.lots(F.Engine.char())
        end,
        ["shop:hidden"] = function()
            return #F.Shopping.blockedKeys()
        end,
        transfer = UI.transferCount,
        crafting = function()
            return F.Scan.last and F.Crafting.visibleCount() or nil
        end,
        levelling = function()
            local plan = UI.levelling and UI.levelling.plan
            return plan and #plan.steps or 0
        end,
        bids = function()
            return #F.Bids.current()
        end,
        shop = function()
            return #F.Shopping.keys()
        end,
        mybids = function()
            return #F.Bids.mine()
        end,
        auctions = function()
            local n = 0
            for _, a in ipairs(F.Trade.owned or {}) do
                n = n + (a.sold and 0 or 1)
            end
            return n
        end,
        undercuts = function()
            return F.Trade.undercutList and #F.Trade.undercutList() or 0
        end,
    }
    for _, chip in ipairs(UI.chips or {}) do
        local row, id = chip.row, chip.row.id
        local filter = type(id) == "string" and id:match("^deals:(.+)$")
        if filter and filter ~= "shop" then
            local count, reviews
            if filter == UI.filter and current then
                count = #current
            elseif filter == "all" then
                count, reviews = UI.dealCount(filter, score, false, counts)
            else
                routes = routes or countRoutes(current and UI.filter)
                reviews = counts[filter] or F.Deals.appendReviews(filter)
                count = (routes[filter] or 0) + reviews
            end
            hasReviews = hasReviews or (reviews or 0) > 0
            UI.theme.chipCount(row, count)
        elseif others[id] then
            local ok, n = pcall(others[id])
            if id == "transfer" then
                UI.awaitingTransfer = F.Advisor.housesJob ~= nil
            end
            UI.theme.chipCount(row, ok and n or nil)
        end
    end
    if relayout and UI.chips and UI.layoutChips then
        UI.layoutChips(UI.chips)
    end
    return hasReviews
end

-- Bids, Between houses, Crafting and Leveling share the menu with the strategies, and only the Deals page
-- counts those as it draws: after a full scan the other pages kept the numbers of the scan before. They
-- count again when the scan or one of the two lists is another one, not on every redraw.
local countedFor = {}
function UI.recountChips()
    if UI.section == "deals" or UI.menuGroup ~= UI.groupOf("deals:all") then
        return
    end
    local scan = F.Scan.last
    local now = { F.Deals.list, #F.Deals.list, #F.Bids.current(), scan and scan.at or 0, F.Engine.scope() }
    local same = not (UI.awaitingTransfer and not F.Advisor.housesJob)
    for i, value in ipairs(now) do
        same = same and countedFor[i] == value
    end
    if not same then
        countedFor = now
        UI.dealChipCounts(true)
    end
end

local function sortDeals(view, vendor, now, estimate, score)
    local counts = {}
    local list = UI.dealsForView(UI.filter, score, false, counts)
    if UI.filter == "all" then
        countMemo.all = { key = countKey("all"), #list, counts.reviews, counts.checked, counts.ready, counts.info }
    end
    view.hasReviews = UI.dealChipCounts(true, list, score, counts)
    view.hidden = counts.hidden
    -- The vendor filter has its own columns (Cost instead of Est./day and Sure), so the page uses
    -- one table at a time and the sort and window work on that one.
    UI.showDealTable()
    return UI.common.orderDeals(list, view, vendor, now, estimate, score)
end

local function resetValues(t)
    if not t then
        return {}
    end
    for key in pairs(t) do
        t[key] = nil
    end
    return t
end

-- The text of the page's quick filter, parsed once for each text.
local filterText, dealFilter = "", nil
function UI.common.dealFilter()
    local text = UI.dealSearch and UI.dealSearch:GetText() or ""
    if text ~= filterText then
        filterText, dealFilter = text, F.DealFilter.parse(text)
    end
    return dealFilter
end

-- The keys of the deals the filter left at the last redraw, nil without a filter. Buy first and the
-- Buy next key buy only these (Engine.screen's onlyDeals).
local leftDeals = {}
function UI.common.shownDeals()
    return UI.common.dealFilter() and leftDeals or nil
end

-- Before a deal is opened from its banner or the Advisor: the filter could hide its row. The box tells
-- of the empty text on the next frame, and by then it is no news, so the new choice stays.
function UI.common.clearDealFilter()
    if UI.common.dealFilter() then
        filterText, dealFilter = "", nil
        UI.dealSearch:SetText("")
    end
end

-- A deal the filter hides could stay selected and be bought unseen, so a new text drops the choice.
function UI.common.dealSearchBox(bar, width)
    local box = editbox(bar, width)
    local ghost = box:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    ghost:SetPoint("LEFT", box, "LEFT", 6, 0)
    ghost:SetText(L("Filter"))
    box.ghost = ghost
    box:SetScript("OnTextChanged", function(self)
        ghost:SetShown((self:GetText() or "") == "")
        if self:GetText() == filterText or UI.section ~= "deals" then
            return
        end
        if UI.selected then
            dropSelection()
        end
        UI.dealPage = 1
        UI.refresh()
    end)
    UI.tip(
        box,
        "Filter the list",
        "Words are looked for in the item's name and in the kind of the deal, such as silk or vendor. Comparisons are set against the figures: >5g is the profit, and cost<10g, price<50s, roi>30, sure>70, day>2 and qty>=20 name theirs. A deal has to pass all of them.",
        "ANCHOR_TOP"
    )
    return box
end

local function filterDeals(list, vendor, estimate, score)
    local filter = UI.common.dealFilter()
    if not filter then
        return
    end
    local kept = 0
    leftDeals = {}
    for _, d in ipairs(list) do
        local offer = vendor and d.offer or d
        local name = d.info and UI.common.infoName(d) or UI.shared.nameOf(d.key, d.link)
        local kind = d.info and INFO[d.info].label or d.mode == "flip" and "Resale" or MODE_LABELS[d.mode] or d.mode
        local about = table.concat({ U.linkName(name) or name, kind, L(kind) }, " ")
        local function figure(field)
            if field == "profit" or field == "cost" or field == "qty" then
                return offer[field]
            elseif field == "each" then
                return offer.cost and unitCost(offer)
            elseif field == "roi" then
                return offer.profit and offer.cost and offer.cost > 0 and offer.profit / offer.cost * 100
            elseif field == "sure" then
                local sure = score(d)
                return sure and sure * 100
            end
            return estimate(d).perDay
        end
        if F.DealFilter.matches(filter, about, figure) then
            kept = kept + 1
            list[kept] = d
            if not d.info and not d.review then
                leftDeals[d.key] = true
            end
        end
    end
    for i = #list, kept + 1, -1 do
        list[i] = nil
    end
end

function UI.common.orderDeals(list, view, vendor, now, estimate, score)
    filterDeals(list, vendor, estimate, score)
    -- The figures the two layouts share. The general page keeps the columns it always had (Status,
    -- the last one, falls through to the state ranking below); the vendor page has one column fewer
    -- and its fifth is the collection cost, its sixth the profit of one unit (Sells at - Buy at).
    local function sortValue(d)
        local field = UI.dealSort
        local offer = vendor and d.offer or d
        if field == 1 then
            local name = d.info and UI.common.infoName(d) or UI.shared.nameOf(d.key, d.link)
            return string.lower(U.linkName(name) or name)
        elseif field == 2 then
            return offer.qty
        elseif field == 3 then
            return unitCost(offer)
        elseif field == 4 then
            return not d.info and unitExit(d) or d.exit
        elseif field == 5 then
            -- The profit the column shows: sorting by the expected value (which counts the Sure) put a
            -- 271g row above a 580g one, and the column looked unsorted. Sure has its own column.
            return vendor and offer.cost or d.profit
        elseif field == 6 then
            return vendor and (unitExit(d) - unitCost(offer)) or estimate(d).perDay
        elseif field == 7 then
            return vendor and offer.profit or score(d)
        end
        if d.info then
            return 5
        end
        if F.Deals.search and F.Deals.search.key == d.key then
            return 0
        elseif F.Deals.pending(d.key) then
            return 1
        elseif freshUntil(d.verified, F.Deals.FRESH, now) then
            return 2
        elseif d.verified then
            return 3
        end
        return 4
    end
    local batch = F.Deals.batch
    if batch and batch.active and batch.scope == "deals:" .. UI.filter and batch.keySet then
        list = UI.batchRows(list, batch.keySet)
    else
        local values = resetValues(view.sortValues)
        view.sortValues = values
        for _, d in ipairs(list) do
            -- Missing demand still belongs to the filtered list.
            values[d] = sortValue(d) or false
        end
        local descending, reviewsLast = UI.dealDescending, not UI.classic
        local function before(a, b)
            -- What can be bought here comes first, then the rows of other pages, then the reviews.
            if (not a.info) ~= not b.info then
                local other = a.info and b or a
                if not (other.review and reviewsLast) then
                    return not a.info
                end
                return a.info ~= nil
            end
            if reviewsLast and (not a.review) ~= not b.review then
                return not a.review
            end
            if (not a.missed) ~= not b.missed then
                return not a.missed
            end
            local av, bv = values[a], values[b]
            if av == bv then
                return a.key < b.key
            end
            if av == false or bv == false then
                return bv == false
            end
            if descending then
                return av > bv
            end
            return av < bv
        end
        -- A fresh quote can replace one row without changing the count. Reuse the order
        -- only if every object is still present and each pair still sorts the same way.
        local old = UI.dealSorted
        local ordered = old and #old == #list
        if ordered then
            for i, d in ipairs(old) do
                if values[d] == nil or i > 1 and not before(old[i - 1], d) then
                    ordered = false
                    break
                end
            end
        end
        if ordered then
            for i, d in ipairs(old) do
                list[i] = d
            end
        else
            table.sort(list, before)
        end
        resetValues(values)
    end
    view.setSort(UI.dealSort, UI.dealDescending)
    UI.dealSorted = list -- Check all goes down the page as sorted (UI.order)
    -- Buy first takes the top row of the To vendor table as it is sorted now (F.Trade.runTargets).
    -- The same table is cleared and filled again: a new one for 400 deals was 20 KB of garbage on
    -- each redraw of the page. Readers only look a key up in it (Engine.screen, Trade.runTargets).
    if vendor then
        local order = UI.vendorOrder or {}
        for key in pairs(order) do
            order[key] = nil
        end
        for i, d in ipairs(list) do
            order[d.key] = i
        end
        UI.vendorOrder = order
    end
    if UI.dealPage == 1 then
        view.offset, UI.dealPage = 0, nil -- a new filter or sort starts at the top
    end
    if UI.revealDeal then
        for i, d in ipairs(list) do
            if d.key == UI.revealDeal then
                view.offset = i - 1 -- view.window keeps it within the list
            end
        end
        UI.revealDeal = nil
    end
    view.sortedAt, view.sourceCount = now, #F.Deals.list
    return list
end

function UI.common.dealReaders(history, now)
    -- Different routes for one item share a key but can differ in price and confidence.
    local scratch = UI.dealScratch or {}
    UI.dealScratch = scratch
    local estimates, sures, approximate =
        resetValues(scratch.estimates), resetValues(scratch.sures), resetValues(scratch.approximate)
    scratch.estimates, scratch.sures, scratch.approximate = estimates, sures, approximate
    local function estimate(d)
        if not estimates[d] then
            estimates[d] = saleEstimate(d, history, now)
        end
        return estimates[d]
    end
    local function score(d)
        -- Even a missing score has a boolean approximation flag.
        if approximate[d] == nil then
            sures[d], approximate[d] = UI.dealSure(d, now)
        end
        return sures[d], approximate[d]
    end
    return estimate, score
end

function UI.common.releaseDealReaders()
    UI.dealScratch, UI.dealReadersKept, UI.forecastJob = nil, nil, nil
    forecasts = setmetatable({}, { __mode = "k" })
    for _, view in pairs({ UI.dealTable, UI.vendorTable }) do
        view.sortValues = nil
        for _, row in ipairs(view.rows) do
            row.ffDealReaders = nil
        end
    end
end

local function paintDealForecast(t)
    local vendor, known = t.vendorView, t.known
    -- A deal worth less than nothing on average is one nobody buys, so it does not take from the sum.
    local shownExpected = t.positiveExpected
    if UI.kpis then
        local tiles, rgb = UI.kpis.tiles, UI.theme.rgb
        if t.pending then
            tiles[4]:set("…", nil, L("Estimating profit…"))
            tiles[4].note = L("Estimating profit…")
            return
        end
        local ev = math.floor(shownExpected + 0.5)
        tiles[4]:set(
            known > 0 and U.tableMoney(ev) or "—",
            ev < 0 and rgb.red or nil,
            UI.expectedCaption(t, vendor and "based on vendor prices" or "profit weighted by Sure")
        )
        tiles[4].note = UI.expectedNote(t)
    end
end

function UI.common.infoName(row)
    return UI.shared.nameOf(row.itemKey, row.link, row.name)
end

-- Est./day of a lot by where it goes: one for the vendor or the disenchanter has no sales a day, so
-- the cell names the way, as a deal's does.
function UI.common.soldCell(sale, route)
    if route and MODE_LABELS[route] then
        return L(MODE_LABELS[route])
    end
    return UI.dailyCell(sale and sale.known and sale.perDay or nil, sale)
end

-- A row of another page in the table of All: the same columns, and the page's name for a status.
function UI.common.paintInfo(r, row, now, estimate)
    setRowIcon(r, row.id and UI.shared.icon(row.id) or row.spell and F.Compat.spellTexture(row.spell))
    setRowText(r.name, UI.common.infoName(row))
    setRowText(r.cols[1], row.qty or "")
    if row.cost then
        averageCell(r.cols[2], row)
    else
        setRowText(r.cols[2], "?")
    end
    if row.exit then
        priceCell(r.cols[3], math.floor(row.exit))
    else
        setRowText(r.cols[3], UI.common.none())
    end
    setRowText(
        r.cols[4],
        row.profit and rowMoney(math.floor(row.profit + 0.5), UI.classic and U.money) or UI.common.none()
    )
    setRowText(r.cols[5], UI.common.soldCell(estimate(row), row.route))
    local sure, approx = UI.dealSure(row, now)
    if UI.classic then
        setRowText(r.cols[6], UI.dealSureText(row, now))
        r.key, r.link = row.itemKey, row.link
    else
        UI.showSure(r, 6, sure, approx)
        UI.bindRowItem(r, row.itemKey, row.link, nil, nil)
    end
    setRowText(r.cols[7], UI.C.info .. L(INFO[row.info].label) .. "|r")
    showRow(r, true, false)
end

-- Says in a row's tooltip which page a click opens. The tooltip of a Modern row belongs to its icon.
function UI.common.infoTip(tooltip, owner)
    local row = rawget(owner, "ffInfo") or owner.GetParent and owner:GetParent() and rawget(owner:GetParent(), "ffInfo")
    if row then
        tooltip:AddLine(L(INFO[row.info].tip), 0.45, 0.75, 1, true)
    end
end

function UI.refreshDeals(scrolled)
    local now = F.Engine.clock()
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local view = UI.dealView()
    -- A scroll keeps the figures of rows already on screen. Only rows entering the window
    -- work out Est./day and Sure. Any change to the deals or a new second starts afresh.
    local readers = UI.dealReadersKept
    if
        not readers
        or scrolled ~= view
        or readers.version ~= F.Engine.version
        or readers.history ~= history
        or readers.view ~= view
        or math.floor(readers.at) ~= math.floor(now)
    then
        local estimate, score = UI.common.dealReaders(history, now)
        readers =
            { version = F.Engine.version, history = history, view = view, at = now, estimate = estimate, score = score }
        UI.dealReadersKept = readers
    else
        now = readers.at
    end
    local estimate, score = readers.estimate, readers.score
    local vendor = view == UI.vendorTable
    local list = scrolled == view and UI.dealSorted or sortDeals(view, vendor, now, estimate, score)
    local selectedDeal = UI.selected and (F.Deals.forPurchase(UI.selected) or F.Deals.review(UI.selected, UI.filter))
    UI.common.watchCheck(selectedDeal)
    if UI.selected and not selectedDeal then
        dropSelection()
    elseif allReadyOnly() and UI.filter == "all" and UI.selected then
        local selectedVisible
        for _, candidate in ipairs(list) do
            if candidate.key == UI.selected then
                selectedVisible = true
                break
            end
        end
        if not selectedVisible then
            dropSelection()
            selectedDeal = nil
        end
    end
    -- A deal opened from its banner (UI.openNoticeDeal) is scrolled into view once.
    if UI.revealDeal then
        for i, d in ipairs(list) do
            if d.key == UI.revealDeal then
                view.offset = math.max(i - view.size, math.min(view.offset or 0, i - 1))
                break
            end
        end
        UI.revealDeal = nil
    end
    local shown = view.window(list)
    for i, r in ipairs(view.rows) do
        local d = shown[i]
        local info = d and d.info and d or nil
        r.ffInfo = info
        if info then
            UI.common.paintInfo(r, d, now, estimate)
            r.ffDealKey, r.ffDealVersion, r.ffDealReaders, r.ffDealSelected = nil, nil, nil, nil
        elseif d then
            -- ActionSkill rotates its visible row controls and only draws the row that entered the
            -- viewport. Keep the same bounded control pool here. A scroll can reuse an unchanged
            -- row while the engine revision and selected state stay the same. A normal refresh,
            -- a changed model or a changed selection still paints every affected row.
            local selected = d.key == UI.selected
            local keep = scrolled == view
                and r.ffDealKey == d.key
                and r.ffDealVersion == F.Engine.version
                and r.ffDealReaders == readers
                and r.ffDealSelected == selected
            if keep then
                showRow(r, true, selected)
            else
                setRowIcon(r, icon(d.id))
                local name = nameOf(d.key, d.link)
                -- All lists a lot that pays both ways once, by its better route: the other one is named
                -- beside it (the Resale and To vendor pages each list it with its own figures).
                if (UI.filter or "all") == "all" and d.alt then
                    name = name .. " " .. UI.C.good .. L(d.alt.mode == "vendor" and "+ vendor" or "+ resale") .. "|r"
                end
                setRowText(r.name, name)
                if vendor then
                    -- The whole offer on the shelf, its price a unit, and the money it asks for: a deal
                    -- too dear for the purse is still read here (the money of the click is in Cost).
                    local o = d.offer or d
                    setRowText(r.cols[1], o.qty or 0)
                    averageCell(r.cols[2], o)
                    sellsAtCell(r.cols[3], d, history)
                    priceCell(r.cols[4], o.cost or 0)
                    -- One unit is the difference of the two price columns, the next column is the
                    -- whole offer, as the line under the table adds it up.
                    local gain = unitExit(d) - unitCost(o)
                    local tint = gain < 0 and UI.theme.rgb.red or UI.theme.rgb.green
                    r.cols[5]:SetTextColor(tint[1], tint[2], tint[3])
                    setRowText(r.cols[5], rowMoney(gain, U.money))
                    r.cols[6]:SetTextColor(tint[1], tint[2], tint[3])
                    setRowText(r.cols[6], rowMoney(o.profit or 0, U.money))
                    setRowText(r.cols[7], dealStatus(d))
                    UI.bindDeal(r, d, o, score(d))
                else
                    setRowText(r.cols[1], d.qty)
                    averageCell(r.cols[2], d)
                    sellsAtCell(r.cols[3], d, history)
                    setRowText(r.cols[4], rowMoney(d.profit))
                    setRowText(r.cols[5], estimateText(d, estimate(d), history[d.key], d.exit, now))
                    local sure, approx = score(d)
                    UI.showSure(r, 6, sure, approx, nil, F.Deals.stackSure(d, now))
                    setRowText(r.cols[7], dealStatus(d))
                    UI.bindDeal(r, d, nil, sure, approx, r.cols[5]:GetText(), estimate(d))
                end
                showRow(r, true, selected)
                r.ffDealKey, r.ffDealVersion, r.ffDealReaders, r.ffDealSelected =
                    d.key, F.Engine.version, readers, selected
            end
        else
            UI.bindRowItem(r)
            r.ffDealKey, r.ffDealVersion, r.ffDealReaders, r.ffDealSelected = nil, nil, nil, nil
            showRow(r, false)
        end
    end
    local insightDeal = selectedDeal or shown[1]
    if insightDeal and insightDeal.info then
        local e = insightDeal
        UI.previewMarket(UI.dealInsight, e.itemKey, e.exit, true, e.id, e.name)
    else
        UI.updateDealInsight(
            insightDeal,
            insightDeal and estimate(insightDeal),
            insightDeal and history[insightDeal.key],
            now,
            selectedDeal == nil and insightDeal ~= nil
        )
    end
    if scrolled == view then
        return
    end
    -- The totals: the vendor page counts the whole offers on the shelf (what is on offer, not only
    -- what the purse covers), every other page the deals as its rows buy them.
    local t = UI.dealTotals(list, now, vendor, score, paintDealForecast)
    local qualified, reviews = t.qualified, #list - t.qualified - t.infos
    view.infos = t.infos
    UI.onlyReviews = qualified == 0 and reviews > 0
    paintDealForecast(t)
    if UI.kpis then
        local rgb, tiles = UI.theme.rgb, UI.kpis.tiles
        -- The model's lines under the figures: how many were checked and still hold, the share of the
        -- money on hand, the return, and what Expected means.
        local checked, ready = 0, 0
        for _, d in ipairs(list) do
            if d.verified then
                checked = checked + 1
                ready = ready + (readyNow(d, now) and 1 or 0)
            end
        end
        local hiddenRows = 0
        for _, count in pairs(UI.filter == "all" and view.hidden or {}) do
            hiddenRows = hiddenRows + count
        end
        tiles[1].label:SetText(UI.onlyReviews and L("For review") or "")
        if UI.onlyReviews then
            tiles[1]:set(reviews, rgb.amber, L("No qualifying deals"))
        else
            tiles[1]:set(
                UI.filter == "all" and UI.common.allRows(qualified, reviews, t.infos) or qualified,
                nil,
                hiddenRows > 0 and string.format(L("%d ready • %d hidden"), ready, hiddenRows)
                    or reviews > 0 and string.format(L("%d ready • %d to review"), ready, reviews)
                    or t.infos > 0 and string.format(L("%d ready • %d on other pages"), ready, t.infos)
                    or string.format(L("%d checked • %d ready"), checked, ready)
            )
        end
        costAndProfit(tiles, t.cost, t.profit, vendor)
    end
    local empty = view.empty
    local reviewSettings = false
    if #list == 0 then
        local why = UI.filter == "all" and UI.common.allEmptyText(now, view.hidden)
        if UI.common.dealFilter() then
            view.explain(L("No deal on this page passes your filter."))
        elseif why then
            view.explain(why, UI.pageStep("Settings", "settings"))
        elseif UI.filter == "disenchant" and (not F.Scan.busy() or F.Disenchant.status(true)) then
            if F.Disenchant.status(F.Scan.last ~= nil) == "unlearned" then
                view.explain(UI.noDisenchantText())
            else
                view.explain(UI.noDisenchantText(), UI.scanStep(true))
            end
        elseif UI.filter == "median" and F.Deals.medianOff() then
            view.explain(UI.noMedianText(), UI.pageStep("Settings", "settings"))
        elseif F.Scan.busy() then
            view.explain(L("The full scan is being processed. Deals appear when it ends."))
        elseif not F.Scan.last then
            view.explain(
                L(
                    "Press Full scan to compare vendor prices, resale, Market reset and your shopping list.\nResale uses sales observed between scans. Open each strategy to see its offers.\nThe next Full scan is normally ready in 15 min 20 s. Use Quick scan while you wait."
                ),
                UI.scanStep(true)
            )
        elseif UI.filter == "median" then
            view.explain(UI.noMedianText(F.Scan.last.stats))
        elseif vendor or UI.filter == "flip" then
            reviewSettings = true
            view.explain((vendor and UI.noVendorText or UI.noResaleText)(F.Scan.last.stats))
        else
            view.explain(L("No deals available. Quick scan checks current prices."), UI.scanStep())
        end
    else
        empty:Hide()
    end
    if reviewSettings or (view.profitSettings and view.profitSettings:IsShown()) then
        UI.dealSettingsLinks(view, vendor, reviewSettings)
    end
    local d, op = selectedDeal, F.Trade.op
    local falling = UI.common.falling(d, d and history[d.key], now)
    if
        op
        and op.dealSelection
        and (op.state == "quote" or op.state == "quoted")
        and not F.Trade.matchesQuote(UI.selected)
    then
        F.Trade.cancel()
        op = nil
    end
    if d then
        local lines = UI.dealDetail(d, estimate(d), history[d.key], now)
        lines[#lines + 1] = UI.saleLine(d.key, d.id)
        local lost, sold, got = F.Advisor.record(d.key)
        if lost then
            local warning = string.format(
                L("This item has lost you %s so far (%d sold of %d bought)."),
                U.money(math.floor(lost + 0.5)),
                sold,
                got
            )
            table.insert(lines, 1, UI.C.bad .. warning .. "|r")
        end
        if d.provisional then
            local warning = d.browseUnit
                    and string.format(
                        L("Lowest price %s. Quantity and profit await verification."),
                        U.money(d.browseUnit)
                    )
                or L("Price only. Check the exact listings before buying.")
            table.insert(lines, 1, UI.C.warn .. warning .. "|r")
        end
        local sellers, uncertain = F.Sellers.details(d)
        if uncertain then
            table.insert(
                lines,
                d.review and #lines + 1 or 1,
                UI.C.warn .. L("Seller uncertain. The auction house may choose the supplier.") .. "|r"
            )
        end
        if #sellers > 0 then
            lines[#lines + 1] = table.concat(sellers, ", ")
        end
        if d.checkFailed then
            table.insert(lines, 1, UI.C.warn .. L("No complete reply. Use Check price to retry.") .. "|r")
        end
        if falling then
            local _, before, current = F.Market.dayChange(history[d.key], now)
            local drop = L("The price fell in a day: from %s to %s.")
            table.insert(lines, 1, UI.C.dim .. string.format(drop, U.money(before), U.money(current)) .. "|r")
        end
        UI.ignoreSeller:SetShown(#sellers > 0)
        UI.dealBox.card = function()
            return UI.common.detailTip(d, estimate(d), history[d.key], now)
        end
        UI.dealBox.set(lines, d.key)
    else
        UI.ignoreSeller:Hide()
        UI.dealBox.card = nil
        local lines = UI.onlyReviews and (vendor or UI.filter == "flip") and UI.reviewLines(vendor) or {}
        local line
        if UI.filter == "all" and view.hasReviews then
            line = L("Select an item")
                .. "  ·  "
                .. L("All lists each item once. Open Resale and To vendor to see additional offers for review.")
        elseif reviews == 0 then
            line = L("Select a deal. Its price is checked on the auction house before you can buy.")
        elseif vendor then
            line = L("Select an item to check the current price. Totals exclude offers marked for review.")
        else
            line = L("Profit is based on asking prices. Review rows are excluded from totals and buying.")
            if #lines == 0 then
                line = L("Select an item") .. "  ·  " .. line
            end
        end
        lines[#lines + 1] = line
        -- The box shows one line at a time: what the filters hide comes before the general advice.
        local hidden = UI.filter == "all" and UI.common.hiddenNote(view.hidden)
        if hidden then
            table.insert(lines, 1, hidden)
        end
        UI.dealBox.set(lines, lines[1])
    end
    UI.checkButton:SetEnabled(d ~= nil and not F.Deals.pending(d.key) and not F.Trade.busy() and not F.Scan.blocking())
    UI.ignoreButton:SetShown(d ~= nil)
    UI.shopButton:SetShown(d ~= nil)
    if d then
        local saved = F.Shopping.saved(d.key) and true or false
        UI.shopButton:SetText(L(saved and "On shopping list" or "Shopping list"))
        UI.theme.variant(UI.shopButton, saved and "cell-on" or nil, true)
    end
    UI.refreshRun()
    UI.confirmButton:SetEnabled(op ~= nil and op.state == "quoted" and F.Trade.matchesQuote(UI.selected))
    UI.cancelButton:SetShown(op ~= nil and (op.state == "quote" or op.state == "quoted"))
    local caption, ready = UI.buyState(d, UI.onlyReviews)
    UI.buyButton:SetText(caption)
    UI.buyButton:SetEnabled(ready)
    local run = F.Trade.run
    local buying = run and run.key and F.Deals.forPurchase(run.key, "vendor") or d
    local each, total, previous, war = UI.purchaseSummary(buying, op)
    local price = UI.dealPrice
    price:SetShown(each ~= nil and op ~= nil)
    -- With a deal selected the line is for what the player must know before buying; the rest is in
    -- the hover of Check price and Buy.
    UI.dealBox.rowTexts[1]:SetShown(
        not price:IsShown() and (not d or falling or d.checkFailed or d.review) and true or false
    )
    if each then
        price.total:SetText(UI.C.gold .. total .. "|r" .. (previous and "  ·  " .. previous or ""))
        price.each:SetText((war and UI.C.warn .. L("Price war") .. "|r  ·  " or "") .. each)
    end
    local vendorReview = vendor and d and d.review
    -- A disenchant review on the Disenchant page can be approved once too (a player could not get
    -- past Review only on items under the profit, return or spending limits).
    local disenchantReview = d and d.review and d.mode == "disenchant" and UI.filter == "disenchant"
    local approve = (vendorReview or disenchantReview) and d.profit > 0 and not run and not op
    local approveReady = approve and UI.common.canApprove(d)
    -- A vendor review is read-only until its exact check is complete.  Hide
    -- the inactive Buy/Review-only button for that state and put the one-use
    -- approval in its primary slot once it can actually be pressed. A disenchant review keeps its
    -- Review only until then.
    UI.buyButton:SetShown(not vendorReview and not (disenchantReview and approveReady) and not UI.runButton:IsShown())

    UI.approveVendor:SetShown(approveReady and true or false)
    UI.approveVendor:SetEnabled(approveReady and true or false)
    UI.fastCheck:SetShown(
        not approve
            and not each
            and not run
            and not op
            and not F.Deals.stoppingWork()
            and F.Deals.canBulk("deals:" .. UI.filter, #list)
    )
    UI.fastCheck:SetEnabled(F.AH.isOpen() and not F.Scan.blocking() and not F.Trade.busy())
    UI.layoutDealActions()
    -- Worked out when the pointer comes, for the lot the next click buys.
    UI.dealAbout = buying
            and function()
                local units, cost, quoted = purchaseLot(buying, op)
                return UI.common.dealTip(UI.buyButton:GetText(), buying, {
                    qty = units,
                    cost = cost,
                    quoted = quoted,
                    op = op,
                    estimate = estimate(buying),
                    history = history[buying.key],
                    now = now,
                })
            end
        or nil
    for _, hovered in ipairs({ UI.buyButton, UI.checkButton, price }) do
        UI.common.renewHover(hovered)
    end
end

-- What a planned entry waits for, in its Status cell (F.Shopping.waiting).
local PARTS = { "night", "morning", "day", "evening" }
function UI.shopWaitText(why, arg)
    local text = why == "hours" and string.format(L("waits until %02d:00"), arg or 0)
        or why == "best" and string.format(L("waits for the %s"), L(PARTS[arg] or "day"))
        or why == "budget" and L("budget spent")
        or why == "today" and L("today's buys made")
        or L("waiting")
    return UI.C.soft .. text .. "|r"
end

-- A plan's panel over the chart of the page: hidden, with its title `left` units in.
local function plannerPanel(p, left)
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
    local f = plannerPanel(p, 16)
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
    f.state:SetText(table.concat(lines, "   ·   "))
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
    return parts[1] and table.concat(parts, "  ·  ") or nil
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
                "What a merchant charges per unit. A tilde marks an estimate.",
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
    local live = deal and freshUntil(deal.verified, F.Deals.FRESH, now)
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
                setRowText(
                    r.cols[5],
                    source.merchant and (source.estimated and "~" or "") .. rowMoney(source.merchant) or "—"
                )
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
            source = L(UI.shopSelected and "Hidden" or "First hidden") .. " · " .. row.origin,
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
            L(UI.shopSelected and "On your list · %s up to %s" or "First on the list · %s up to %s"),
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

local function bidOf(key)
    for _, c in ipairs(F.Bids.current()) do
        if c.key == key then
            return c
        end
    end
end

-- Bids page
-- As the model's Bids, a deal view like Resale: the four tiles, the deal columns (one unit's next bid
-- under Buy at, its worth under Sells at), and Ignore item, Check price and the bid in the page row.
local BID_ROWS = 15
function UI.createBids(p)
    local list = UI.pageList(p, 0, true, UI.PAGE_FOOT)
    UI.bidInsight = UI.buildInsight(p)
    UI.bidTable = table_(
        list,
        {
            { "Name" },
            { "Qty", 51.1 },
            { "Avg each", 140.1, money = true },
            { "Sells at", 96.3, money = true },
            { "Profit", 140.1, money = true },
            { "Est./day", 94.5 },
            { "Sure", 124.5 },
            { "Status", 77.2 },
        },
        BID_ROWS,
        function(row)
            UI.bidSelected = row.key
            if row.key and not F.Bids.offer(row.key) then
                F.Bids.check(row.key)
            end
            UI.refresh()
        end,
        nil,
        DEAL_SIZE
    )
    UI.addSureBars(UI.bidTable, 6)
    UI.common.poolRows(UI.bidTable)
    UI.bidKpis = UI.tableFoot(list, { UI.bidTable }, dealFigures())
    local bar = UI.actionBar(p)
    UI.bidText = bar.text
    UI.bidButton = UI.strategyAction(bar, "Place bid", function()
        if UI.bidSelected then
            local ok, why = F.Bids.place(UI.bidSelected)
            if not ok then
                if why == "verify_first" then
                    F.Bids.check(UI.bidSelected)
                end
                F.Engine.notify(why)
            end
        end
    end)
    UI.bidCheck = button(bar, "Check price", 88, function()
        if UI.bidSelected then
            F.Bids.check(UI.bidSelected)
        end
    end)
    UI.bidIgnore = button(bar, "Ignore item", 88, function()
        local c = UI.bidSelected
        if c then
            F.Shopping.block(c, nameOf(c))
            UI.bidSelected = nil
            UI.refresh()
        end
    end)
    UI.bidShop = button(bar, "Add to list", 88, function()
        for _, c in ipairs(UI.bidSelected and F.Bids.current() or {}) do
            if c.key == UI.bidSelected then
                UI.shopLink(c.key, c.link, c.qty or 1)
                return
            end
        end
    end)
    UI.barButton(UI.bidShop)
    UI.barButton(UI.bidCheck)
    UI.barButton(UI.bidButton, true)
    UI.bidMore = UI.barMenu(bar, { UI.bidIgnore })
    function UI.layoutBidActions(selected)
        UI.bidIgnore:SetShown(selected)
        UI.bidShop:SetShown(selected)
        UI.barButtons(bar, { UI.bidShop, UI.bidMore }, { UI.bidCheck, UI.bidButton })
    end
    function UI.bidSay(message)
        bar.say(message, UI.bidSelected ~= nil)
    end
    UI.barHover(UI.bidButton, function()
        local c = UI.bidSelected and bidOf(UI.bidSelected)
        return c and UI.common.bidTip(c, F.Bids.figures(c), F.Engine.clock())
    end)
    UI.barHover(UI.bidCheck, function()
        return UI.common.checkTip()
    end)
    UI.layoutBidActions(false)
end

-- `key` while one of the rows the page shows is about it, else nil.
function UI.common.keptOnPage(key, t, list)
    for i = 1, key and math.min(#t.rows, #list) or 0 do
        if list[i].key == key then
            return key
        end
    end
end

function UI.common.bidRows(now)
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local candidates, figures, listed = {}, {}, {}
    local cost, profit, expected, known, checked, ready = 0, 0, 0, 0, 0, 0
    -- One exact search returns the best current auction for this key. Several
    -- scanned lots may point to it, but it can only be won once.
    for _, c in ipairs(F.Bids.current()) do
        if not listed[c.key] then
            local row = F.Bids.figures(c)
            listed[c.key] = row.offer
            figures[c] = row
            candidates[#candidates + 1] = c
        end
    end
    for _, c in ipairs(candidates) do
        local row = figures[c]
        row.sure, row.approx = F.Bids.sure(c, now, row)
        cost = cost + row.cost
        profit = profit + row.profit
        if U.finite(row.sure) then
            local amount = F.Market.dealExpected(row, row.sure, F.AH.vendorPrice(c.id) or 0)
            expected = expected + math.max(0, amount or 0)
            known = known + 1
        end
        checked = checked + (F.Bids.offers[c.key] and 1 or 0)
        ready = ready + (row.offer and 1 or 0)
    end
    local function perDay(c)
        local row = figures[c]
        if not row.sale and row.exit and row.route == "auction" then
            row.sale = F.Deals.rateOf(c.key, history[c.key], row.exit, now, row.qty)
        end
        return row.sale and row.sale.known and row.sale.perDay or nil
    end
    local list = UI.bidTable.sort(candidates, function(c, column)
        local row = figures[c]
        if column == 1 then
            return nameOf(c.key)
        elseif column == 2 then
            return row.qty
        elseif column == 3 then
            return row.cost / row.qty
        elseif column == 4 then
            return row.exit
        elseif column == 5 then
            return row.profit
        elseif column == 6 then
            return perDay(c) or -1
        elseif column == 7 then
            return row.sure or -1
        end
        return row.offer and 1 or F.Deals.pending(c.key) and 2 or 3
    end)
    -- Only a row on the screen stays selected: Place bid never bids on an auction out of sight.
    UI.bidSelected = UI.common.keptOnPage(UI.bidSelected, UI.bidTable, list)
    for i, r in ipairs(UI.bidTable.rows) do
        local c = list[i]
        if c then
            local row = figures[c]
            local o = row.offer
            if UI.classic then
                r.key = c.key
            else
                UI.bindRowItem(r, c.key)
            end
            setRowIcon(r, icon(c.id))
            local uncertain = F.Sellers.status(o or c) ~= "known"
            setRowText(r.name, (uncertain and UI.C.warn .. L("Seller?") .. "|r  " or "") .. nameOf(c.key))
            setRowText(r.cols[1], row.qty)
            averageCell(r.cols[2], row)
            priceCell(r.cols[3], row.exit)
            local rowProfit = row.profit
            local profitColor = rowProfit < 0 and UI.C.bad or UI.C.good
            setRowText(r.cols[4], profitColor .. U.tableMoney(rowProfit) .. "|r")
            local day = perDay(c)
            setRowText(r.cols[5], day and UI.dailyCell(day, row.sale) or UI.common.soldCell(nil, row.route))
            if UI.classic then
                setRowText(r.cols[6], row.approx and UI.sureEstimateText(row.sure) or UI.sureText(row.sure))
            else
                UI.showSure(r, 6, row.sure, row.approx)
            end
            setRowText(
                r.cols[7],
                UI.sentence(
                    o and UI.C.good .. L("ready") .. "|r"
                        or F.Deals.pending(c.key) and UI.C.gold .. L("checking...") .. "|r"
                        or L("from scan")
                )
            )
            showRow(r, true, c.key == UI.bidSelected)
        else
            if UI.classic then
                r.key = nil
            else
                UI.bindRowItem(r)
            end
            showRow(r, false)
        end
    end
    if UI.bidKpis then
        local tiles, n = UI.bidKpis.tiles, #candidates
        tiles[1]:set(n, nil, string.format(L("%d checked • %d ready"), checked, ready))
        costAndProfit(tiles, cost, profit)
        local label = known < n and string.format(L("Sure for %d/%d deals"), known, n) or L("profit weighted by Sure")
        tiles[4]:set(
            known > 0 and U.tableMoney(math.floor(expected + 0.5)) or "—",
            expected < 0 and UI.theme.rgb.red or nil,
            label
        )
    end
    return list, figures
end

function UI.refreshBids()
    local now = F.Engine.clock()
    local list, figures = UI.common.bidRows(now)
    local open = F.Bids.open()
    local selectedBid = UI.bidSelected and bidOf(UI.bidSelected)
    local worth = L(
        "Worth: the vendor price, or the usual auction price after the cut for an item that sells. Another player can still outbid you; the money then comes back by mail."
    )
    if selectedBid and figures[selectedBid] then
        worth = UI.quoteText(figures[selectedBid])
    end
    local preview = list[1]
    for _, offer in ipairs(list) do
        if UI.bidSelected == offer.key then
            preview = offer
            break
        end
    end
    UI.previewMarket(
        UI.bidInsight,
        preview and preview.key,
        preview and figures[preview].cost / figures[preview].qty,
        not selectedBid
    )
    UI.layoutBidActions(UI.bidSelected ~= nil)
    local empty = UI.bidTable.empty
    if #list == 0 then
        -- Why the page is empty: no scan yet, or the bid auctions of the last one have ended.
        local last = F.Scan.last
        local age = last and last.at and UI.age(last.at)
        UI.bidTable.explain(
            age
                    and string.format(
                        L(
                            "No bid is worth it now. The last full scan was %s: its auctions ending soon are over or were not worth a bid. A new full scan finds new ones."
                        ),
                        age
                    )
                or L(
                    "Auctions with a bid that end soon (Settings > Deal checks) and whose next bid is well below the item's worth appear here after a full scan."
                ),
            UI.scanStep(true)
        )
    else
        empty:Hide()
    end
    local lines = { worth }
    if #open > 0 then
        -- A bid placed in the game's own window may have no name yet (its item data not loaded).
        local latest = open[1].name or open[1].key and nameOf(open[1].key) or "?"
        lines[#lines + 1] =
            string.format(L("Your open bids: %d (latest: %s, %s)."), #open, latest, U.money(open[1].amount))
    end
    UI.bidSay(table.concat(lines, "\n"))
    local selected = UI.bidSelected
    UI.bidButton:SetEnabled(selected ~= nil and F.Bids.offer(selected) ~= nil)
    UI.bidCheck:SetEnabled(selected ~= nil and not F.Deals.pending(selected))
end

-- My bids page (Shopping list)
-- Every bid of the player: leading, outbid (with the next bid the house takes), won or lost, and
-- whether answering an outbid pays (F.Bids.mine, F.Bids.maxBid).
local MY_BID_STATUS = {
    leading = { "good", "leading", "Winning" },
    outbid = { "bad", "outbid", "Outbid" },
    ended = { "gold", "ended", "Ended" },
    won = { "good", "won", "Won" },
    lost = { "dim", "lost", "Lost" },
}
local MY_BID_ADVICE = {
    rebid = { "good", "bid %s", "Bid again" },
    buyout = { "info", "buy out %s", "Buy out" },
    hold = { "white", "keep", "Wait" },
    let_go = { "dim", "let it go", "Let it go" },
    no_money = { "warn", "not enough money", "No money" },
    spend_limit = { "warn", "over your limit", "Limit" },
    planned_later = { "warn", "waiting", "Later" },
    ignored = { "dim", "Seller excluded from purchases.", "Excluded" },
}
local MY_BID_ROWS = 11 -- the model: 31 + 11 x 35 over the chart and the buttons
function UI.createMyBids(p)
    local list = UI.pageList(p, 0, true, UI.PAGE_FOOT)
    UI.myBidTable = table_(
        list,
        {
            { "Name" },
            { "Qty", 44.7 },
            { "My bid", 84.3, money = true },
            { "Next bid", 122.7, money = true },
            {
                "Up to",
                122.7,
                nil,
                "Your own limit for this auction (Bid up to, in its plan); Bid again stops at it.",
                money = true,
            },
            { "Worth", 122.7, money = true },
            { "Time left", 90.3 },
            { "Status", 78.7 },
            { "Advice", 84.7 },
        },
        MY_BID_ROWS,
        function(row)
            UI.myBidSelected = row.auctionID
            UI.refresh()
        end,
        nil,
        UI.PAGE_SIZE
    )
    UI.myBidInsight = UI.buildInsight(p)
    UI.common.poolRows(UI.myBidTable)
    UI.tableFoot(list, { UI.myBidTable })
    local bar = UI.actionBar(p)
    -- The advice on the selected bid, in its buttons' tooltips (the model shows none on the page).
    UI.myBidText = text(p, "GameFontHighlightSmall")
    UI.myBidText:Hide()
    local function answer(how)
        if UI.myBidSelected then
            local ok, why = F.Bids.answer(UI.myBidSelected, how)
            if not ok then
                F.Engine.notify(why)
            end
        end
    end
    UI.myBidBuyout = button(bar, "Buy out", 90, function()
        answer("buyout")
    end)
    UI.myBidAgain = button(bar, "Bid again", 118, function()
        answer("rebid")
    end)
    UI.myBidRefresh = button(bar, "Refresh", 90, function()
        F.Bids.liveDue = 0
    end)
    for _, b in ipairs({ UI.myBidBuyout, UI.myBidAgain }) do
        b:SetMotionScriptsWhileDisabled(true)
        b:HookScript("OnEnter", function(self)
            local said = UI.myBidText:GetText()
            if said and said ~= "" and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(said, 1, 1, 1, 1, true)
                GameTooltip:Show()
            end
        end)
        b:HookScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
    end
    UI.barButton(UI.myBidAgain, true)
    UI.myBidPlanButton = button(bar, "Plan", 87, function()
        UI.myBidPlanOpen = not UI.myBidPlanOpen and UI.myBidSelected ~= nil or nil
        UI.refresh()
    end)
    UI.myBidMore = UI.barMenu(bar, { UI.myBidPlanButton, UI.myBidBuyout, UI.myBidRefresh })
    -- The search stands in the bar once the bids take more than one page.
    UI.myBidSearch = editbox(bar, 260)
    UI.myBidSearch:SetSize(260, 28.1)
    UI.myBidSearch:SetAutoFocus(false)
    UI.dialogSearch(UI.myBidSearch)
    UI.myBidSearch:SetScript("OnTextChanged", function()
        if UI.section == "mybids" then
            UI.refresh()
        end
    end)
    function UI.layoutMyBids(paged)
        local searching = paged or UI.myBidSearch:GetText() ~= ""
        UI.myBidSearch:SetShown(searching)
        UI.barButtons(bar, searching and { UI.myBidMore, UI.myBidSearch } or { UI.myBidMore }, { UI.myBidAgain })
    end
    UI.createBidPlanner(p)
    UI.layoutMyBids(false)
end

-- What the selected bid may cost and when it may be answered, over the chart while it is open.
function UI.createBidPlanner(p)
    local f = plannerPanel(p, 11.4)
    UI.myBidPlanner = f
    -- A field with its caption over it, each beside the one before.
    local x = 11.4
    local function field(caption, width, letters, tipTitle, tipText)
        local e = editbox(f, width)
        e:SetSize(width, 28.1)
        local box = rawget(e, "ffField")
        if box then
            box.m:ClearAllPoints()
            box.m:SetAllPoints(e)
        end
        e:SetTextInsets(7, 7, 0, 0)
        if letters then
            e:SetNumeric(true)
            e:SetMaxLetters(letters)
        end
        e:ClearAllPoints()
        e:SetPoint("TOPLEFT", f, "TOPLEFT", x, -62)
        local label = text(f, "GameFontHighlightSmall")
        label:SetFontObject(UI.theme.text("ForeverFlipBarLabel", 11.4, UI.theme.rgb.muted))
        label:SetText(L(caption))
        label:SetPoint("BOTTOMLEFT", e, "TOPLEFT", 0, 5)
        UI.tip(e, tipTitle, tipText, "ANCHOR_TOP")
        x = x + math.max(width, math.ceil(UI.textWidth(label, L(caption)))) + 14
        e.label = label
        return e
    end
    local planTip = "Sets when My bids may answer an outbid, with a total budget and a number of bids a day."
    -- The most the selected auction may cost; Enter keeps it, an empty box removes it.
    UI.myBidCap = field(
        "Bid up to",
        110,
        nil,
        "Bid up to",
        "The most you will bid on the selected auction. Press Enter to keep it; empty removes it."
    )
    UI.myBidCap:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        if UI.myBidSelected then
            local text = self:GetText()
            local cap = text ~= "" and U.parseMoney(text) or nil
            if text ~= "" and (not cap or cap <= 0) then
                F.Engine.notify("values")
                return
            end
            F.Bids.setCap(UI.myBidSelected, cap)
            F.Engine.notify("saved")
            UI.refresh()
        end
    end)
    UI.myBidFrom = field("From hour", 60, 2, "Plan", planTip)
    UI.myBidTo = field("To hour", 60, 2, "Plan", planTip)
    UI.myBidBudget = field("Budget", 110, nil, "Plan", planTip)
    UI.myBidPerDay = field("Bids a day", 70, 3, "Plan", planTip)
    -- Optional execution window, spend limit and daily count for answering
    -- outbids. The cap remains independent, so a planned bid can still have
    -- a strict maximum price.
    UI.myBidPlanSave = UI.barButton(button(f, "Save plan", 118, UI.common.saveBidPlan), true)
    UI.myBidPlanSave:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8.8, 8.8)
    UI.tip(UI.myBidPlanSave, "Plan", planTip, "ANCHOR_TOP")
    f.close = UI.barButton(button(f, "Close", 87, function()
        UI.myBidPlanOpen = nil
        UI.refresh()
    end))
    f.close:SetPoint("RIGHT", UI.myBidPlanSave, "LEFT", -UI.BAR_GAP, 0)
end

local bidOrder = { outbid = 1, leading = 2, ended = 3, won = 4, lost = 5 }
local bidBand = { [0] = "Short", "Medium", "Long", "Very long" }
local classicBidColumns = { 1, 2, 3, 4, 6, 8, 9 }
local function bidColumn(b, column)
    if UI.classic then
        column = classicBidColumns[column]
    end
    if column == 1 then
        return b.displayName
    elseif column == 2 then
        return b.qty
    elseif column == 3 then
        return b.mine
    elseif column == 4 then
        return b.next
    elseif column == 5 then
        return b.cap or -1
    elseif column == 6 then
        return b.value
    elseif column == 7 then
        return b.band or 9
    elseif column == 8 then
        return bidOrder[b.status] or 9
    end
    return b.profit
end

-- Both windows show the same auctions. Classic leaves the limit in the
-- editor and has no column for the time left.
function UI.common.myBidRows()
    local t = UI.myBidTable
    local wanted = U.searchText(UI.myBidSearch:GetText() or "")
    local mine = F.Bids.mine()
    local n = 0
    for _, b in ipairs(mine) do
        local name = nameOf(b.key or "", nil, b.name)
        if
            wanted == ""
            or U.searchText(U.linkName(name) or name):find(wanted, 1, true)
            or b.name and U.searchText(b.name):find(wanted, 1, true)
            or b.id and tostring(b.id) == wanted
        then
            b.displayName = name
            n = n + 1
            mine[n] = b
        end
    end
    for i = #mine, n + 1, -1 do
        mine[i] = nil
    end
    local list = t.sort(mine, bidColumn)
    local selected
    local statusCol = UI.classic and 5 or 7
    for i, r in ipairs(t.rows) do
        local b = list[i]
        r.auctionID = b and b.auctionID
        if UI.classic then
            r.key = b and b.key
        else
            UI.bindRowItem(r, b and b.key)
        end
        if b then
            setRowIcon(r, icon(b.id))
            setRowText(r.name, b.displayName)
            setRowText(r.cols[1], b.qty)
            setRowText(r.cols[2], b.mine and U.tableMoney(b.mine) or "—")
            setRowText(r.cols[3], b.next and U.tableMoney(b.next) or "—")
            if not UI.classic then
                local over = b.cap and b.next and b.next > b.cap
                setRowText(
                    r.cols[4],
                    b.cap and ((over and UI.C.bad or "") .. U.tableMoney(b.cap) .. (over and "|r" or "")) or "—"
                )
                local band = bidBand[b.band]
                setRowText(r.cols[6], band and L(band) or "—")
            end
            setRowText(r.cols[UI.classic and 4 or 5], b.value and U.tableMoney(b.value) or "—")
            local st = MY_BID_STATUS[b.status]
            setRowText(r.cols[statusCol], st and UI.C[st[1]] .. L(UI.classic and st[2] or st[3]) .. "|r" or "")
            local ad = MY_BID_ADVICE[b.advice]
            local advice = ""
            if ad and UI.classic then
                advice = UI.C[ad[1]] .. string.format(L(ad[2]), b.price and U.tableMoney(b.price) or "") .. "|r"
            elseif ad then
                -- One word in the row. The price is under Next bid and in the hover of Bid again.
                local quiet = ad[1] == "good" or ad[1] == "info" or ad[1] == "white"
                advice = quiet and L(ad[3]) or UI.C[ad[1]] .. L(ad[3]) .. "|r"
            end
            setRowText(r.cols[statusCol + 1], b.waiting and UI.shopWaitText(b.waiting, b.waitingArg) or advice)
            local active = b.auctionID == UI.myBidSelected and b.live
            if active then
                selected = b
            end
            showRow(r, true, active)
        else
            showRow(r, false)
        end
    end
    local chosen = selected and selected.auctionID
    if UI.myBidCapFor ~= chosen or UI.myBidSavedCap ~= (selected and selected.cap) then
        UI.myBidCapFor, UI.myBidSavedCap = chosen, selected and selected.cap
        UI.myBidCap:SetText(selected and selected.cap and U.plainMoney(selected.cap) or "")
    end
    local plan = selected and selected.plan
    if UI.myBidPlanFor ~= chosen or UI.myBidSavedPlan ~= plan then
        UI.myBidPlanFor, UI.myBidSavedPlan = chosen, plan
        UI.myBidFrom:SetText(plan and plan.from and tostring(plan.from) or "")
        UI.myBidTo:SetText(plan and plan.to and tostring(plan.to) or "")
        UI.myBidBudget:SetText(plan and plan.budget and U.plainMoney(plan.budget) or "")
        UI.myBidPerDay:SetText(plan and plan.perDay and tostring(plan.perDay) or "")
    end
    local editable = selected ~= nil and selected.status ~= "ended"
    UI.myBidCap:SetEnabled(editable)
    if UI.myBidCapSave then
        UI.myBidCapSave:SetEnabled(editable)
    end
    UI.myBidPlanSave:SetEnabled(editable)
    UI.myBidFrom:SetEnabled(editable)
    UI.myBidTo:SetEnabled(editable)
    UI.myBidBudget:SetEnabled(editable)
    UI.myBidPerDay:SetEnabled(editable)
    if #list == 0 then
        local hint = wanted ~= "" and L("No items found")
            or L(
                "Your bids appear here while the auction house is open: those placed from Deals, Bids and those placed in the game's own window."
            )
        if not t.explain then -- the Classic window's table
            t.empty:SetText(hint)
        elseif wanted ~= "" then
            t.explain(hint, "Clear search", function()
                UI.myBidSearch:SetText("")
                UI.refresh()
            end)
        else
            t.explain(hint, UI.pageStep("Bids", "bids"))
        end
    end
    t.empty:SetShown(#list == 0)
    local lines = {}
    if selected then
        local s = F.db.settings
        if selected.value and selected.maxBid then
            lines[#lines + 1] = string.format(
                L(
                    "Worth to you %s (what %d brings: the vendor price, or the usual price after the cut and deposit). Worth bidding up to %s: that keeps your minimum profit %s and return %d%%."
                ),
                U.money(selected.value),
                selected.qty,
                U.money(math.max(0, selected.maxBid)),
                UI.common.leastProfit(),
                UI.pct(F.Market.thresholds(s).minROI)
            )
        end
        if selected.seller == "unknown" or selected.seller == "mixed" then
            lines[#lines + 1] = L("Seller uncertain. The auction house may choose the supplier.")
        end
        if selected.waiting then
            local why, arg = selected.waiting, selected.waitingArg
            -- Shopping.waiting returns an optional opening hour or day part.
            -- Keep this text beside the action advice so a disabled button has
            -- a reason that remains visible without hovering it.
            lines[#lines + 1] = UI.shopWaitText(why, arg)
        end
        if selected.plan then
            local p = selected.plan
            if p.budget then
                lines[#lines + 1] = string.format(L("Spent %s of %s"), U.money(p.spent or 0), U.money(p.budget))
            end
            if p.perDay then
                local today = p.day == math.floor(F.Engine.clock() / 86400) and p.today or 0
                lines[#lines + 1] = string.format(L("%d of %d buys today"), today, p.perDay)
            end
        end
        if selected.overLimit then
            lines[#lines + 1] = string.format(
                L("%s is over your spending limits. See Settings > Profile > Spending limits."),
                U.money(selected.overLimit)
            )
        end
        if selected.advice == "ignored" then
            lines[#lines + 1] = L("Seller excluded from purchases.")
        elseif selected.advice == "rebid" then
            lines[#lines + 1] = string.format(
                L("Outbid. Bidding %s again brings %s if you win; if you are outbid again the money comes back."),
                U.money(selected.price),
                U.money(selected.profit or 0)
            )
        elseif selected.advice == "buyout" then
            lines[#lines + 1] = string.format(
                L("Buying out for %s ends it now with %s profit: hours are left for others to bid more."),
                U.money(selected.price),
                U.money(selected.profit or 0)
            )
        elseif selected.advice == "let_go" then
            lines[#lines + 1] = string.format(
                L(
                    "Outbid past its worth: the next bid %s leaves less than your minimum. Let it go; your money is back by mail."
                ),
                U.money(selected.next or 0)
            )
        elseif selected.advice == "hold" then
            lines[#lines + 1] =
                L("You lead. If someone bids more, your money comes back and this page shows whether to answer.")
        end
    else
        lines[#lines + 1] =
            L("Select a bid: an outbid one shows whether bidding again still pays, from what the item brings you.")
    end
    UI.myBidText:SetText(table.concat(lines, "\n"))
    local open = F.AH.isOpen()
    UI.myBidAgain:SetEnabled(open and selected ~= nil and selected.canBid == true)
    UI.myBidBuyout:SetEnabled(open and selected ~= nil and selected.canBuy == true)
    UI.myBidRefresh:SetEnabled(open)
    return list, selected
end

function UI.refreshMyBids()
    local list, selected = UI.common.myBidRows()
    local open = UI.myBidPlanOpen and selected ~= nil
    UI.myBidPlanner:SetShown(open)
    UI.myBidInsight.frame:SetShown(not open)
    UI.myBidPlanButton:SetEnabled(selected ~= nil)
    if open then
        UI.myBidPlanner.title:SetText(
            string.format(L("Bid plan: %s"), U.linkName(selected.displayName) or selected.displayName or "")
        )
    end
    UI.layoutMyBids((UI.myBidTable.total or 0) > UI.myBidTable.size)
    -- The chart: the selected bid, else the first.
    local b = selected or list[1]
    if b and b.key then
        local source = string.format(
            L(selected and "Your bid · %s at %s" or "First bid · %s at %s"),
            tostring(b.qty or 1),
            b.mine and U.money(b.mine) or UI.common.none()
        )
        local history = F.Data.market(F.db, F.Engine.scope()).history
        UI.fillInsight(UI.myBidInsight, {
            key = b.key,
            id = b.id,
            name = b.name,
            source = source,
            qty = b.qty,
            price = b.value,
            preview = not selected,
        }, history[b.key], F.Engine.clock())
    else
        UI.fillInsight(UI.myBidInsight, nil, nil, F.Engine.clock())
    end
end

-- Locals later UI files share.
S.gold = gold

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.bidOf = bidOf
UI.common.reviewDetail = UI.dealDetail
UI.common.unitCost = unitCost
UI.common.unitExit = unitExit
UI.common.priceCell = priceCell
UI.common.averageCell = averageCell
UI.common.sellsAtCell = sellsAtCell
