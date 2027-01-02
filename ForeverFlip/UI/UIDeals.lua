-- Forever Flip window: the Deals page, the panel of a deal and what buys it.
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
S.DEAL_SIZE = DEAL_SIZE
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
    local line = string.format(L("%d units  •  Avg each %s  •  Total %s"), op.qty, avg, U.tradeMoney(op.cost))
    if op.estimate and op.estimate ~= op.cost then
        line = line .. string.format(L("  •  Previous total %s"), U.tradeMoney(op.estimate))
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
    local each = qty .. "  •  " .. L("Avg each") .. " " .. UI.averageCost(buy)
    local total = (quoted and L("Final total") or L("Estimated total")) .. " " .. U.tradeMoney(buy.cost)
    local previous = quoted
        and op.estimate ~= op.cost
        and op.estimate
        and string.format(L("was %s"), U.tradeMoney(op.estimate))
    local war
    if d.mode == "flip" then
        local _, _, parts = F.Deals.dealSaleChance(d, F.Engine.clock())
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
    if F.Deals.approvable(lead) then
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
        and F.Deals.approvable(d)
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
    if not (d and d.review and F.Deals.approvable(d)) then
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
            d
                    and d.review == "ending"
                    and "Rechecks this auction and allows one purchase of it. A higher price requires another review. Buying still needs a separate click."
                or "Recheck this offer and allow one purchase below your profit limits. A higher price or a different quantity requires another review. Buying still needs a separate click."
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
                string.format(L("set %s  •  here %s"), l.now, l.this),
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
        elseif d.review == "ending" and UI.filter == "all" then
            return L("Resale"), not F.Trade.busy()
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
UI.CHANCE_BAR, UI.CHANCE_TEXT = 39.5, 30.3

-- The bar before a row's Sale chance: as long as the chance, green, amber or red as its figure. `col` is
-- the Sale chance cell's index in each row's cols.
function UI.addChanceBars(t, col)
    if not UI.theme then
        return
    end
    for _, r in ipairs(t.rows) do
        local cell = r.cols[col]
        local right = rawget(cell, "ffRight")
        local track = UI.theme.rect(r, "ARTWORK", 0, UI.theme.rgb.hair)
        track:SetSize(UI.CHANCE_BAR, 3.5)
        if right then
            -- Resale and All share the same rows. Keep the meter attached to
            -- the column as its width changes, without creating new textures.
            local row = r
            function cell.placeInColumn()
                local edge = cell.ffRight
                local extra = 7 * (rawget(cell, "marks") or 0)
                track:SetPoint("RIGHT", row, "RIGHT", edge - UI.CHANCE_TEXT - extra, 0)
                cell:ClearAllPoints()
                cell:SetPoint("RIGHT", row, "RIGHT", edge, UI.theme.TEXT_LIFT)
                cell:SetWidth(UI.CHANCE_TEXT + 6 + extra)
            end
            cell.placeInColumn()
        else
            track:SetPoint("LEFT", cell, "LEFT", 2, 0)
        end
        local fill = UI.theme.rect(r, "ARTWORK", 1, UI.theme.rgb.green)
        fill:SetHeight(3.5)
        fill:SetPoint("LEFT", track, "LEFT", 0, 0)
        r.chanceBar = { track = track, fill = fill, cell = cell }
    end
end

-- `signs`: the letters written round the percent, "~" of an estimate, "?" of thin data and the chance of
-- the whole quantity.
function UI.paintChanceBar(r, saleChance, signs)
    local bar = rawget(r, "chanceBar")
    if not bar then
        return
    end
    local shown = U.finite(saleChance)
    signs = signs or 0
    if bar.ready and bar.value == saleChance and bar.signs == signs and bar.palette == UI.theme.rgb then
        return
    end
    bar.ready, bar.value, bar.signs, bar.palette = true, saleChance, signs, UI.theme.rgb
    bar.track:SetShown(shown)
    bar.fill:SetShown(shown and saleChance > 0)
    if shown then
        -- The meter moves over for each letter past "60%", or the text would run over it.
        local marks = signs + (saleChance >= 0.995 and 1 or 0)
        if (rawget(bar.cell, "marks") or 0) ~= marks and rawget(bar.cell, "placeInColumn") then
            bar.cell.marks = marks
            bar.cell.placeInColumn()
        end
        local rgb = UI.theme.rgb
        local c = saleChance >= 0.7 and rgb.green or saleChance >= 0.4 and rgb.amber or rgb.red
        bar.fill:SetColorTexture(c[1], c[2], c[3], 1)
        bar.fill:SetWidth(math.max(1, math.floor(UI.CHANCE_BAR * math.min(1, saleChance) + 0.5)))
    end
end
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
    return table.concat(parts, " • ")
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
    -- The columns every deal shares. A vendor pays a fixed price and is read on its own figures:
    -- Qty and Cost are the whole offer on the shelf (an offer too dear to buy is still shown), Buy
    -- at and Sells at are prices of one unit, and Profit is what the deal brings once it is sold.
    local DEAL_COLUMNS = {
        { "Name" },
        { "Qty", 52.1 },
        { "Avg each", 98.3, money = true },
        { "Sells at", 98.3, money = true },
        { "Profit", 143, money = true },
        { "Est./day", 96.4 },
        { "Sale chance", 127 },
        { "Status", 78.7 },
    }
    -- To vendor: the same figures without the resale ones (a vendor deal has no Est./day and no
    -- Sale chance, it is paid at once) and with Cost, the money the whole lot asks for.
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
    -- and Sale chance on the general page; Cost and both profits on the vendor page). Status starts with the
    -- actionable deals (its own order, see sortValue). The two layouts number their columns
    -- differently (the vendor page has Cost where the other has Est./day and Sale chance), so the filter is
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
    UI.addChanceBars(UI.dealTable, 6)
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
        "For resale, Best compares selling prices after your purchase. It weighs demand and the queue. Profit counts the %d%% cut and lost deposits. A star marks an estimate without observed sales. Vendor deals show what a merchant pays per unit.",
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
        "What the deal earns once every unit sells at its Sells at price, after the cut and with the deposits counted as lost (a post that sells gets its deposit back, so the line under the table also shows that figure). Sorting by it puts the largest profit first; to weigh it by the chance of a sale, sort by Sale chance. The line under the table adds the expected sum."
    )
    headerTip(
        UI.dealTable.headers[6],
        "Est./day",
        "Est./day measures demand in units per day near the selling price. Sale chance is the probability that this whole deal sells within the Best duration, with the queue after this purchase.\n\nLocal estimates track purchases at 85% of the price or higher across full scans. A partial purchase carries more weight than a whole lot disappearing. Short samples are smoothed.\n\nSite estimates follow every lot in Blizzard's hourly data. A lot its seller took down can still look like a sale. It stands until your own scans have watched the item for longer than the site has.\n\nOrange marks uncertain estimates and grey marks data over 3 hours old. Zero means no measured purchases and a dash means unknown."
    )
    headerTip(
        UI.dealTable.headers[7],
        "Sale chance",
        "For resale, the chance of selling the whole batch at the Best price within the Best duration. Includes your stock and cheaper listings left after you buy. Green starts at 70%, yellow at 40%. A vendor pays immediately. Disenchanting uses demand for the materials."
    )
    -- The vendor page has its own headers (Cost in place of Est./day and Sale chance).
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
    -- To vendor and Disenchant: every deal bought click after click (F.Trade.runClick). Each click buys one lot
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
    -- F.Trade.RUN_PAGES: with nothing selected the one button buys down the list; with a lot selected Buy
    -- takes that lot. The two share one place in the footer.
    -- It buys down the whole page, so it steps aside while the filter shows only a part of it.
    local whole = not UI.common.dealFilter()
    local run = F.Trade.run
    local here = run ~= nil and run.route == UI.filter
    local shown = F.Trade.RUN_PAGES[UI.filter]
            and (here or not run and whole and not UI.selected and not UI.onlyReviews)
        or false
    UI.runButton:SetShown(shown)
    UI.buyButton:SetShown(not shown)
    UI.runStop:SetShown(here)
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
-- is hidden by the filters of Settings, Buying. The selection went without a word, as if the click had done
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
    local listed = F.Deals.route(F.Deals.get(waited.key, "all"), UI.filter)
    dealLost(waited.name, listed and "Hidden by the filters: %s" or "Gone at that price: %s")
end

-- What became of the item the player chose, for the status line; nil when there is nothing to say.
function UI.common.dealNote()
    if note and F.Engine.clock() - note.at > NOTE_TIME then
        note = nil
    end
    return note and note.text
end

-- A click on the deal banner: Forever Flip's Deals page with that deal selected and scrolled into
-- view. It opens on All, or on the page of its strategy when All hides it: the player asked for this very
-- lot, so that page shows it past the filters while it stays selected. The check the deal was found by
-- still counts, so Buy is the next click. `name`: the item as the banner wrote it.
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
    UI.revealDeal, UI.openedDeal = key, page ~= "all" and key or nil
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
    if UI.openedDeal ~= key then
        UI.openedDeal = nil
    end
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

local function statusText(d, compact)
    if d.pendingDeposit then
        return UI.C.warn .. L("deposit") .. "|r"
    end
    local now = F.Engine.clock()
    local asked = F.Deals.queued[d.key] or F.Deals.search and F.Deals.search.key == d.key and F.Deals.search
    local fresh = F.Deals.readyNow(d, now)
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
    if F.Deals.freshUntil(d.provisional, 1200, now) then
        return UI.C.warn .. L(compact and "priced" or "price only") .. "|r"
    end
    if d.limitsChanged then
        return UI.C.warn .. L(compact and "recheck" or "check again") .. "|r"
    end
    if d.review == "ending" then
        return UI.C.warn .. L(UI.classic and "rare ending" or "Rare ending") .. "|r"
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
    if d.found and not F.Deals.freshUntil(d.found, 1200, now) then
        return UI.C.soft .. L("old scan") .. "|r"
    end
    if d.quick then
        return UI.C.soft .. L(compact and "quick" or "from quick scan") .. "|r"
    end
    if d.weak then
        return UI.C.warn .. L(compact and "few sales" or "limited data") .. "|r"
    end
    return (UI.classic and UI.C.dim or UI.C.white) .. L("from scan") .. "|r"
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

-- A review row shows its Est./day and Sale chance too (from the site while the item has no sales of its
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

local function storedSaleChance(d)
    return U.finite(d.saleChance) and d.saleChance or nil
end

function UI.dealSaleChance(d, now)
    return F.Deals.dealSaleChance(d, now)
end

-- Est./day (column 6) and Sale chance (column 7) of the rows, kept for the sort. A page of 2,213 rows worked
-- out every Sale chance and read 4,851 item records at the first click on that column, half a second in one
-- frame. Past SORT_MS the rows keep the order they have, UI.sortStep works the others out over the
-- next frames, and the page is then drawn in its new order.
local SORT_ROWS, SORT_MS, SORT_KEEP = 64, 10, 10
local figures = {}
local function figureOf(d)
    -- A row can be another table at the next redraw, so it is known by what it is.
    local id = (d.info or d.mode or "")
        .. ":"
        .. (d.strategy or "")
        .. (d.review and ":review:" or ":")
        .. tostring(d.key)
    local scope = F.Engine.scope()
    local position = d.key and F.Engine.char().positions[d.key]
    local held = position and position.qty or 0
    local scan = F.Scan.last
    local scanAt = scan and scan.scope == scope and scan.at or nil
    local hours = F.Market.dealHours(d)
    local e = figures[id]
    if
        not e
        or e.scope ~= scope
        or e.exit ~= d.exit
        or e.qty ~= d.qty
        or e.profit ~= d.profit
        or e.held ~= held
        or e.scanAt ~= scanAt
        or e.hours ~= hours
    then
        e = {
            scope = scope,
            exit = d.exit,
            qty = d.qty,
            profit = d.profit,
            held = held,
            scanAt = scanAt,
            hours = hours,
            at = {},
        }
        figures[id] = e
    end
    return e
end
local function chanceForSort(d, now)
    local saleChance, approx = UI.dealSaleChance(d, now)
    local e = figureOf(d)
    e[7], e.at[7] = saleChance or false, now
    return saleChance, approx
end
local function workOut(d, field, now, history)
    if field == 7 then
        chanceForSort(d, now)
        return
    end
    local e = figureOf(d)
    e[6], e.at[6] = saleEstimate(d, history, now).perDay or false, now
end

-- Works out the figures a sort by `field` lacks, those of rows with an old one last, and leaves the
-- rest to UI.sortStep. True when some rows have none yet.
local function sortFigures(list, field, now, all)
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local stop = not all and debugprofilestop and debugprofilestop() + SORT_MS
    local missing, old = {}, {}
    for _, d in ipairs(list) do
        local e = figureOf(d)
        local at = e.at[field]
        if not at then
            if stop and debugprofilestop() >= stop then
                missing[#missing + 1] = d
            else
                workOut(d, field, now, history)
            end
        elseif now < at or now - at >= SORT_KEEP then
            old[#old + 1] = d
        end
    end
    local waits = #missing > 0
    for _, d in ipairs(old) do
        missing[#missing + 1] = d
    end
    UI.sortJob = missing[1]
            and { rows = missing, next = 1, field = field, filter = UI.filter, waits = waits, history = history }
        or nil
    return waits
end

function UI.sortStep()
    local job = UI.sortJob
    UI.sortJob = nil
    if
        UI.section ~= "deals"
        or UI.filter ~= job.filter
        or UI.dealSort ~= job.field
        or not UI.frame:IsVisible()
        or F.Data.market(F.db, F.Engine.scope()).history ~= job.history
    then
        return
    end
    local now = F.Engine.clock()
    -- The player waits for the first order; figures that only grew old take their turn.
    local ms = job.waits and SORT_MS or 1
    local stop = debugprofilestop and debugprofilestop() + F.Engine.workSlice(ms, ms)
    while job.rows[job.next] do
        workOut(job.rows[job.next], job.field, now, job.history)
        job.next = job.next + 1
        if stop and debugprofilestop() >= stop and job.rows[job.next] then
            UI.sortJob = job
            return
        end
    end
    if job.waits then
        UI.dealView().sortNow = true
        UI.refresh()
    end
end

-- Sale chance as the pages show it. An approximation from another route keeps the status colour and adds "~".
local function formatSaleChance(chance, approx)
    if approx then
        return UI.saleChanceEstimateText(chance)
    end
    return UI.saleChanceText(chance)
end

function UI.dealSaleChanceText(d, now, score)
    return formatSaleChance((score or UI.dealSaleChance)(d, now))
end

-- Rivals who cut the price again and again: said beside the deal, Sale chance already counts their lots.
function UI.warNote(parts)
    return type(parts) == "table" and parts.war and L("Price war") or nil
end

function UI.dealExpected(d, now, score)
    if d.review then
        return nil
    end
    if d.mode ~= "flip" and d.strategy ~= "median" then
        return U.finite(d.ev) and d.ev or d.profit
    end
    if d.mode == "flip" and d.strategy ~= "median" and not d.forecast and not storedSaleChance(d) then
        return U.finite(d.ev) and d.ev or nil
    end
    local saleChance, approx
    if d.key then
        saleChance, approx = (score or UI.dealSaleChance)(d, now)
    else
        saleChance, approx = storedSaleChance(d), false
    end
    if not U.finite(saleChance) then
        return nil
    end
    return F.Market.dealExpected(d, saleChance), saleChance, approx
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
        local amount, _, approx = UI.dealExpected(d, job.at, chanceForSort)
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
            saleChance = storedSaleChance(d),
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

-- Use the very same lot estimates for the total and its breakdown. The stored chance and expected
-- profit describe the same full purchase.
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
        infos = 0,
    }
    local cost, profit, positiveProfit, qualified = 0, 0, 0, 0
    -- addExpected in the loop's own variables: a page of 2,600 deals goes through it on every redraw.
    local expected, positiveExpected, losses, known, approximate = 0, 0, 0, 0, 0
    local toVendor, disenchants, resale = false, false, false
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
            local mode, amount, approx, _ = d.mode, nil, nil, nil
            if mode == "flip" or d.strategy == "median" then
                resale = true
            end
            if mode == "vendor" or vendor then
                toVendor = true
            end
            if mode == "disenchant" then
                disenchants = true
            end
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
                    and c.saleChance == storedSaleChance(d)
                then
                    amount, approx = c.amount, c.approx
                else
                    pending = pending or {}
                    pending[#pending + 1] = d
                end
            else
                amount, _, approx = UI.dealExpected(d, now, score)
                amount = vendor and o.profit or amount
            end
            if U.finite(amount) then
                expected, known = expected + amount, known + 1
                if amount > 0 then
                    positiveExpected = positiveExpected + amount
                else
                    losses = losses + amount
                end
                if approx then
                    approximate = approximate + 1
                end
            end
        end
    end
    -- The breakdown separates gains from losses. The tiles include both.
    t.expected, t.positiveExpected, t.losses = expected, positiveExpected, losses
    t.known, t.approximate = known, approximate
    t.vendor, t.disenchant, t.resale = toVendor, disenchants, resale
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
            "Resale = the sale × Sale chance + what unsold stock is still worth × (1 - Sale chance) - the purchase. Unsold stock counts as the vendor price or half of the sale, less the deposit."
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
        return string.format(L("Sale chance for %d/%d deals"), t.known, t.qualified)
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

function UI.bindDeal(row, d, offer, saleChance, approx, perDay, sale, parts)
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
        and old.saleChance == saleChance
        and old.chanceParts == parts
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
        saleChance = saleChance,
        chanceParts = parts,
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

-- Sale chance as a percentage: green from 70%, yellow from 40%, red below.
function UI.showSaleChance(row, column, saleChance, approx, thin)
    local label = formatSaleChance(saleChance, approx and U.finite(saleChance)) .. (thin and UI.C.warn .. "?|r" or "")
    local signs = (approx and 1 or 0) + (thin and 1 or 0)
    setRowText(row.cols[column], label)
    UI.paintChanceBar(row, saleChance, signs)
end

local function chanceColor(saleChance)
    return saleChance >= 0.7 and UI.C.good or saleChance >= 0.4 and (UI.classic and UI.C.gold or UI.C.warn) or UI.C.bad
end

function UI.saleChanceText(saleChance)
    if not U.finite(saleChance) then
        return UI.common.none()
    end
    return chanceColor(saleChance) .. UI.pct(saleChance) .. "%|r"
end

function UI.saleChanceEstimateText(saleChance)
    if not U.finite(saleChance) then
        return UI.common.none()
    end
    return chanceColor(saleChance) .. "~" .. UI.pct(saleChance) .. "%|r"
end

-- Sample quality (F.Market.quality): what an Est./day or a Sale chance rests on. Below the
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

-- "Site • at 5g": where a sales rate comes from and the price it is for, since each price has its own.
function UI.common.atPrice(price, source)
    if not U.finite(price) or price <= 0 then
        return source
    end
    local at = string.format(L("at %s"), U.money(price))
    return source and source .. " • " .. at or at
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

-- "Sale chance 64%": one number, the same on every page.
function UI.saleChanceLabel(saleChance)
    if not U.finite(saleChance) then
        return UI.common.none()
    end
    return string.format(L("Sale chance %d%%"), UI.pct(saleChance))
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

-- What the Sale chance number of a resale is made of, in one line.
function UI.saleChanceSentence(d, now)
    local chance, approx, parts = F.Deals.dealSaleChance(d, now)
    if not U.finite(chance) then
        return nil
    end
    local hours = F.Market.dealHours(d)
    local line = string.format(
        L(
            "|cffffd100Sale chance|r %s for the whole batch in %d h. The estimate counts purchases at 85%% of this price or more and cheaper listings ahead of yours."
        ),
        formatSaleChance(chance, approx),
        hours
    )
    local extra = {}
    if type(parts) == "table" and parts.war then
        extra[#extra + 1] = UI.warNote(parts)
    end
    if type(parts) == "table" and parts.age and parts.age >= F.Market.SHOW_AGE then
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
    if e and e.confirmedUnits == 0 then
        return UI.C.warn .. mark .. value .. "|r"
    end
    return (mark ~= "" and UI.C.warn .. mark .. "|r" or "") .. value
end

-- The sales an estimate rests on, in words: units, buys, evidence and prices (UI.saleEvidenceLine).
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
        math.floor(e.confirmedUnits + 0.5),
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
-- units sell at `perDay` (Market.dayReturn). nil without a Sale chance.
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
-- cut and the deposits, and its risk (Sale chance with its limits, the sales sample behind them).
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
    local expected, saleChance, approx = UI.dealExpected(d, now)
    local perDay = estimate and estimate.known and estimate.perDay or d.perDay
    lines[#lines + 1] = UI.expectedLine(d, perDay, expected, approx)
    local risk = gold("Risk") .. " " .. UI.saleChanceLabel(saleChance)
    if d.key and (approx or not U.finite(saleChance)) then
        local other = F.Deals.otherEstimate(d.key, d.exit, F.Deals.sellQty(d), now)
        if other then
            risk = gold("Risk")
                .. " "
                .. string.format(
                    other.churn and L("about Sale chance %s, Est./day %.1f from %d days of its listings")
                        or other.peers and L(
                            "about Sale chance %s, Est./day %.1f from %d gear items of about this price"
                        )
                        or L("about Sale chance %s, Est./day %.1f from %d other endings of the item"),
                    U.finite(saleChance) and (UI.pct(saleChance) .. "%") or UI.common.none(),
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
            or F.Market.checkMost(F.db.settings, "resetDays") == math.huge and L(
                "Limited data. The sales of this item are not measured well yet."
            )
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
-- where Sale chance's does. nil when it is not known.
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

-- What is left of the money when nothing of a resale sells: a merchant's price for all of it.
function UI.merchantFloor(id, qty, cost)
    local price = F.AH.vendorPrice(id)
    if not price or price <= 0 or not U.finite(qty) or qty < 1 or not U.finite(cost) then
        return nil
    end
    return string.format(
        L("If it never sells, a merchant gets you back %s of %s."),
        U.exactMoney(price * qty),
        U.exactMoney(cost)
    )
end

-- The selected deal under the table, one subject per line, each line led by its subject:
--   Buy / Sell / Profit   what it costs, where it goes, what it brings
--   Demand                buyers a day at the price, how long the units take, how old the data is
--   Seen                  the purchases the demand rests on
--   Sale chance                  how likely the batch is to sell (UI.saleChanceSentence)
local function endingDetail(d)
    local risk = d.vendor
            and d.vendor > 0
            and string.format(
                L("If nobody buys it, a merchant pays %s and the deposit of %s is lost."),
                U.money(d.vendor),
                U.money(d.risk)
            )
        or string.format(L("If nobody buys it, the deposit of %s is lost."), U.money(d.risk))
    return {
        UI.C.warn .. L("Rare ending") .. "|r  •  " .. string.format(
            L("Costs %s, and the other endings of this item are listed at about %s."),
            U.money(d.cost),
            U.money(d.siblingPrice)
        ),
        string.format(
            L("Profit %s if it sells at %s. Of auctions like this one, 4 to 5 in 10 sold."),
            U.money(d.profit),
            U.money(d.exit)
        ),
        risk,
        L("Type that price on the Sell page yourself: it only knows what this ending was asked for."),
        L("Approve once checks the exact price again. Buy is a separate step."),
    }
end

function UI.common.levellersLine(id)
    local users = UI.common.levellers(id)
    return users and L("Levellers use it") .. ": " .. users or nil
end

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
        if d.review == "ending" then
            return endingDetail(d)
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
    lines[#lines + 1] = UI.merchantFloor(d.id, d.qty, d.cost)
    local why = UI.exitWhy(d, h)
    if why then
        lines[#lines + 1] = why
    end
    local floor = U.finite(d.exit) and math.floor(0.85 * d.exit) or nil
    -- The sample behind Demand and Sale chance. Below the thresholds the same numbers as the columns,
    -- Demand marked "~" (Sale chance "?"), and the reason under them.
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
    local saleChance = UI.saleChanceSentence(d, now)
    if saleChance then
        lines[#lines + 1] = saleChance
    end
    if q and q.reliable then
        local shown = {}
        shown[#shown + 1] = UI.estimateLimits(q)
        shown[#shown + 1] = UI.sampleLine(q)
        lines[#lines + 1] = UI.C.dim .. table.concat(shown, "  •  ") .. "|r"
    end
    return lines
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

-- What the page has chosen, for the rules of the pages of Deals (DealAll.lua). One table, read at once.
local allView = {}
function UI.common.allView()
    local deals = UI.section == "deals"
    allView.selected = deals and UI.selected or nil
    allView.chosen = deals and UI.filter == "all" and UI.selected or nil
    allView.page = deals and UI.filter or nil
    allView.opened = deals and UI.selected == UI.openedDeal and UI.openedDeal or nil
    allView.direction = UI.transferState and UI.transferState.direction
    allView.offers = UI.common.transferOffers
    return allView
end

function UI.allRoute(d, now, score, ignoreSelection)
    local All = F.DealAll
    return All.route(All.rules(UI.common.allView()), d, now, score, ignoreSelection)
end

function UI.matchesAll(d, now, score)
    return UI.allRoute(d, now, score, true) ~= nil
end

function UI.dealsForView(filter, score, actionable, counts)
    return F.DealAll.list(UI.common.allView(), filter, score, actionable, counts)
end

-- The selected row of the page, nil when the page has it no more or its filters hide it: a lot out of
-- sight must not be bought. All asks its filters through Deals.forPurchase.
function UI.common.selectedDeal(now)
    local key = UI.selected
    local d = key and (F.Deals.forPurchase(key) or F.Deals.review(key, UI.filter))
    if d and not F.DealAll.hidesOnPage(UI.common.allView(), d, now) then
        return d
    end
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

-- What the filters hide, by the filter: a page with 3 rows after a scan that found 200 looks broken until
-- something names the setting.
local HIDDEN = {
    {
        "saleChance",
        "%d below Minimum sale chance %s",
        function(s)
            return F.Rules.show(
                "allMinSaleChance",
                F.Rules.unit(s, "allMinSaleChance"),
                tonumber(s.allMinSaleChance) or 0
            )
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
    local notes = {}
    if parts[1] then
        notes[1] =
            string.format(L("Hidden by the filters: %s. Change them in Settings > Buying."), table.concat(parts, ", "))
    end
    if hidden and hidden.kind then
        notes[#notes + 1] =
            string.format(L("Of the kinds you skip in Settings > Buying: %d deals, not listed."), hidden.kind)
    end
    return notes[1] and table.concat(notes, " ")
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

-- Why All is empty although there is something to list; nil when there is nothing at all.
function UI.common.allEmptyText(now, hidden)
    local _, others = F.DealAll.info(UI.common.allView(), now)
    if #F.Deals.list == 0 and others == 0 then
        return nil
    end
    local s = F.db.settings
    if not F.DealAll.anyShown() then
        return L("Every strategy is off for All. Turn one on in Settings > Buying.")
    elseif F.DealAll.readyOnly() then
        return L(
            "No deals are ready to buy. Use Check all on a strategy tab or turn off Only deals ready to buy in Settings > Buying."
        )
    end
    return L("No deals match the filters for All. Choose a strategy or adjust Settings.")
        .. "\n"
        .. (
            UI.common.hiddenNote(hidden)
            or string.format(
                L(
                    "Active All limits   •   maximum cost %s   •   minimum sale chance %s   •   sparse sales hidden %s"
                ),
                F.Rules.show("allMaxGold", F.Rules.unit(s, "allMaxGold"), tonumber(s.allMaxGold) or 0),
                F.Rules.show("allMinSaleChance", F.Rules.unit(s, "allMinSaleChance"), tonumber(s.allMinSaleChance) or 0),
                s.allHideWeak and L("yes") or L("no")
            )
        )
end

-- Why the filters left the page of a strategy, or the bids, without a row; nil when they hid nothing.
function UI.common.filteredText(hidden)
    local note = UI.common.hiddenNote(hidden)
    local only = note and next(hidden)
    if only == "ready" and next(hidden, only) == nil then
        return string.format(
            L(
                "Waiting for a check: %d. Use Check all to find what is ready to buy, or turn off Only deals ready to buy in Settings > Buying."
            ),
            hidden.ready
        )
    end
    return note
end

-- Chips and the Check all button don't need a copy of the sorted results.
-- One count for a page (DealAll.count): the chips, the side menu's Deals badge and the status line all
-- read it, so All never shows fewer than a page it takes in.
local countMemo = {}
local function countKey(filter)
    return table.concat({
        filter,
        F.Engine.version,
        F.DealAll.round,
        tostring(UI.section),
        tostring(UI.filter),
        tostring(UI.selected),
        tostring(F.Engine.scope()),
        #F.Deals.list,
    }, "|")
end

local function keepCount(filter, key, ...)
    local last = F.Scan.last
    countMemo[filter] = {
        key = key,
        at = F.Engine.uptime(),
        deals = #F.Deals.list,
        scan = last and last.at,
        scope = F.Engine.scope(),
        ...,
    }
end

-- The menu and the scan card show the count of All on every page. Counting took most of a redraw of
-- Settings, so outside Deals it is kept for this many seconds. The toolbar asks again every second, so a
-- change shows in about two. A new scan, a deal that left and another house are counted at once.
local COUNT_KEPT = 1.5
local function stillCounts(kept)
    local last = F.Scan.last
    return UI.section ~= "deals"
        and F.Engine.uptime() - kept.at < COUNT_KEPT
        and kept.deals == #F.Deals.list
        and kept.scan == (last and last.at)
        and kept.scope == F.Engine.scope()
end

function UI.dealCount(filter, score, firstOnly, counts)
    local All, view = F.DealAll, UI.common.allView()
    if firstOnly or filter ~= "all" or score and not counts then
        return All.count(view, filter, score, firstOnly, counts)
    end
    local key = countKey(filter)
    local kept = countMemo[filter]
    if UI.reuseCounts and kept and (kept.key == key or stillCounts(kept)) then
        return kept[1], kept[2], kept[3], kept[4], kept[5]
    end
    local count, reviews, checked, ready, info = All.count(view, filter, score, false, counts)
    keepCount(filter, key, count, reviews, checked, ready, info)
    return count, reviews, checked, ready, info
end

local function levelSteps()
    local plan = UI.levelling and UI.levelling.plan
    return plan and #plan.steps or 0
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
        levelling = levelSteps,
        bids = UI.common.bidCount,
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
        ["farm:all"] = UI.common.farm.counter("allRows"),
        ["farm:gather"] = UI.common.farm.counter("gatherRows"),
        ["farm:vendors"] = UI.common.farm.counter("vendorRows"),
        ["farm:run"] = function()
            return #F.Farm.runs()
        end,
        ["farm:runs"] = function()
            return #F.Farm.sessions(F.FarmView.days.runs)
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
                routes = routes or F.DealAll.countRoutes(current and UI.filter, UI.common.allView())
                reviews = counts[filter] or F.DealAll.reviewCount(UI.common.allView(), filter)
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
-- count again when the scan, one of the lists, the levelling plan or a filter is another one, not on every
-- redraw.
local countedFor = {}
function UI.recountChips()
    if UI.section == "deals" or UI.menuGroup ~= UI.groupOf("deals:all") then
        return
    end
    local scan, s = F.Scan.last, F.db.settings
    local now = {
        F.Deals.list,
        #F.Deals.list,
        #F.Deals.shown(),
        UI.common.bidCount(),
        scan and scan.at or 0,
        F.Advisor.housesRevision,
        F.Engine.scope(),
        F.DealAll.readyOnly(),
        s.allHideWeak == true,
        s.allMinSaleChance or 0,
        F.Market.goldLimit(s, "allMaxGold", F.Engine.wallet()) or 0,
        levelSteps(),
        s.craftProfitOnly == true,
        s.hideUnlearned == true,
        F.Crafting.craftLine() or 0,
        s.craftHideCooldown ~= false and #F.Crafting.waiting() or -1,
    }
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
        keepCount("all", countKey("all"), #list, counts.reviews, counts.checked, counts.ready, counts.info)
    end
    view.hasReviews = UI.dealChipCounts(true, list, score, counts)
    view.hidden, view.unready = counts.hidden, counts.unready
    -- The vendor filter has its own columns (Cost instead of Est./day and Sale chance), so the page uses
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
        "Words are looked for in the item's name and in the kind of the deal, such as silk or vendor. Comparisons are set against the figures: >5g is the profit, and cost<10g, price<50s, roi>30, chance>70, day>2 and qty>=20 name theirs. A deal has to pass all of them.",
        "ANCHOR_TOP"
    )
    return box
end

local function filterDeals(list, vendor, estimate, score, unready)
    local filter = UI.common.dealFilter()
    if not filter then
        return
    end
    leftDeals = {}
    local d, offer
    local function about()
        local name = d.info and UI.common.infoName(d) or UI.shared.nameOf(d.key, d.link)
        local kind = d.info and INFO[d.info].label or d.mode == "flip" and "Resale" or MODE_LABELS[d.mode] or d.mode
        return table.concat({ U.linkName(name) or name, kind, L(kind) }, " ")
    end
    local function figure(field)
        if field == "profit" or field == "cost" or field == "qty" then
            return offer[field]
        elseif field == "each" then
            return offer.cost and unitCost(offer)
        elseif field == "roi" then
            return offer.profit and offer.cost and offer.cost > 0 and offer.profit / offer.cost * 100
        elseif field == "saleChance" then
            local saleChance = score(d)
            return saleChance and saleChance * 100
        end
        return estimate(d).perDay
    end
    local function narrow(rows)
        local kept = 0
        for i = 1, #rows do
            d = rows[i]
            offer = vendor and d.offer or d
            if F.DealFilter.matches(filter, about, figure) then
                kept = kept + 1
                rows[kept] = d
                if not d.info and not d.review then
                    leftDeals[d.key] = true
                end
            end
        end
        for i = #rows, kept + 1, -1 do
            rows[i] = nil
        end
    end
    narrow(list)
    -- The offers that wait for a check are checked with the page (UI.statusTargets), so the text is about
    -- them too.
    if unready then
        narrow(unready)
    end
end

function UI.common.orderDeals(list, view, vendor, now, estimate, score)
    filterDeals(list, vendor, estimate, score, view.unready)
    -- The figures the two layouts share. The general page keeps the columns it always had (Status,
    -- the last one, falls through to the state ranking below); the vendor page has one column fewer
    -- and its fifth is the collection cost, its sixth the profit of one unit (Sells at - Buy at).
    local batch = F.Deals.batch
    local inBatch = batch and batch.active and batch.scope == "deals:" .. UI.filter and batch.keySet
    local sortField, descending = UI.dealSort, UI.dealDescending
    local kept = not vendor and not inBatch and (sortField == 6 or sortField == 7) and #list > SORT_ROWS
    UI.sortJob = nil
    if kept and sortFigures(list, sortField, now, view.sortNow) and view.shownSort ~= sortField then
        sortField, descending, kept = view.shownSort or 5, view.shownSort == nil or view.shownDescending, false
    end
    view.sortNow = nil
    local function sortValue(d)
        local field = sortField
        local offer = vendor and d.offer or d
        if kept then
            return figureOf(d)[field]
        elseif field == 1 then
            local name = d.info and UI.common.infoName(d) or UI.shared.nameOf(d.key, d.link)
            return string.lower(U.linkName(name) or name)
        elseif field == 2 then
            return offer.qty
        elseif field == 3 then
            return unitCost(offer)
        elseif field == 4 then
            return not d.info and unitExit(d) or d.exit
        elseif field == 5 then
            -- The profit the column shows: sorting by the expected value (which counts the Sale chance) put a
            -- 271g row above a 580g one, and the column looked unsorted. Sale chance has its own column.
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
        elseif F.Deals.freshUntil(d.verified, F.Deals.FRESH, now) then
            return 2
        elseif d.verified then
            return 3
        end
        return 4
    end
    if inBatch then
        list = UI.batchRows(list, batch.keySet)
    else
        local values = resetValues(view.sortValues)
        view.sortValues = values
        for _, d in ipairs(list) do
            -- Missing demand still belongs to the filtered list.
            values[d] = sortValue(d) or false
        end
        local reviewsLast = not UI.classic
        view.shownSort, view.shownDescending = sortField, descending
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
    view.offerScope = F.Engine.scope()
    UI.dealSortedScope = view.offerScope
    UI.dealSorted = list -- Check all goes down the page as sorted (UI.order)
    -- Buy first takes the top row of the table as it is sorted now (F.Trade.runTargets).
    -- The same table is cleared and filled again: a new one for 400 deals was 20 KB of garbage on
    -- each redraw of the page. Readers only look a key up in it (Engine.screen, Trade.runTargets).
    if F.Trade.RUN_PAGES[UI.filter] then
        local order = UI.runOrder or {}
        for key in pairs(order) do
            order[key] = nil
        end
        for i, d in ipairs(list) do
            order[d.key] = i
        end
        UI.runOrder = order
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
    local estimates, saleChances, approximate =
        resetValues(scratch.estimates), resetValues(scratch.saleChances), resetValues(scratch.approximate)
    scratch.estimates, scratch.saleChances, scratch.approximate = estimates, saleChances, approximate
    local function estimate(d)
        if not estimates[d] then
            estimates[d] = saleEstimate(d, history, now)
        end
        return estimates[d]
    end
    local parts = resetValues(scratch.parts)
    scratch.parts = parts
    local function score(d)
        -- Even a missing score has a boolean approximation flag.
        if approximate[d] == nil then
            local saleChance, approx, why = UI.dealSaleChance(d, now)
            saleChances[d], approximate[d], parts[d] = saleChance, approx, why
            return saleChance, approx, why
        end
        return saleChances[d], approximate[d], parts[d]
    end
    return estimate, score
end

-- Remember only the visible rows' item identities. Many gear variants share an
-- ID, so one reply must also repaint the other rows for that ID.
local itemTokens, token, slots = {}, 0, 0
function UI.common.dealItemReady(id)
    if id and itemTokens[id] then
        itemTokens[id] = nil
        F.Engine.lateDirty = true
    end
end
F.Engine.listen("houseItemReady", UI.common.dealItemReady)

function UI.common.paintDealItem(row, d)
    local current = itemTokens[d.id]
    local alt = (UI.filter or "all") == "all" and d.alt and d.alt.mode or false
    if
        current
        and rawget(row, "ffItemToken") == current
        and row.ffItemKey == d.key
        and rawget(row, "ffItemLink") == d.link
        and row.ffItemAlt == alt
        and row.ffItemLocale == F.Locale.current
        and row.ffItemColor == UI.C.good
    then
        return
    end
    if d.id and not current then
        if slots >= 64 then
            itemTokens, slots = {}, 0
        end
        slots, token = slots + 1, token + 1
        current = token
        itemTokens[d.id] = current
    end
    row.ffItemToken, row.ffItemKey, row.ffItemLink = current, d.key, d.link
    row.ffItemAlt, row.ffItemLocale, row.ffItemColor = alt, F.Locale.current, UI.C.good
    setRowIcon(row, icon(d.id))
    local name = nameOf(d.key, d.link)
    if alt then
        name = name .. " " .. UI.C.good .. L(alt == "vendor" and "+ vendor" or "+ resale") .. "|r"
    end
    setRowText(row.name, name)
end

function UI.common.expireDeals(scope)
    -- A timer can end while the player is viewing a different auction house.
    if UI.dealSortedScope == scope or F.Deals.scope == scope then
        UI.common.releaseDealReaders()
        UI.dealSorted, UI.dealSortedScope, UI.selected, UI.runOrder, UI.revealDeal = nil, nil, nil, nil, nil
        UI.openedDeal, UI.dealSelection = nil, nil
        countedFor, countMemo = {}, {}
    end
    local simple = UI.simpleState
    if F.Deals.scope == scope and simple and simple.tab == "buy" then
        UI.common.releaseSimpleRows()
        simple.offset = 0
    end
    if UI.bidTable and UI.bidTable.offerScope == scope then
        UI.bidSelected = nil
    end
    for _, view in pairs({ UI.dealTable, UI.vendorTable, UI.bidTable }) do
        if view.offerScope == scope then
            view.offerScope, view.total, view.offset = nil, 0, 0
            view.visibleRows, view.unready, view.hidden = nil, nil, nil
            view.sorted, view.sortSource, view.sortKeys, view.permutation = nil, nil, nil, nil
            for _, row in ipairs(view.rows) do
                local owner = rawget(row, "iconTip") or row
                owner.dealView, row.ffItemToken, row.ffItemLink, row.ffItemKey = nil, nil, nil, nil
                row.key, row.link, row.ffInfo, row.dealView, row.ffDealKey = nil, nil, nil, nil, nil
                showRow(row, false)
            end
        end
    end
end
F.Engine.listen("dealsExpired", UI.common.expireDeals)

-- Simple keeps the filtered offers between two ticks, a temporary key list for Check all and row bindings
-- for the visible page. None should survive the window being hidden while a quote or tooltip can still refer to the old rows.
-- The scroll position is only a number and stays for the next time the window opens.
function UI.common.releaseSimpleRows()
    local simple = UI.simpleState
    if simple then
        simple.visible, simple.selected, simple.hover, simple.asked, simple.deals = nil, nil, nil, nil, nil
    end
    -- The item tooltip cache may hold the deal view of a hovered Simple row.
    -- It is cheap to rebuild on the next hover and must not outlive the row.
    UI.rowTip, UI.tipCache, UI.tipHeldBack = nil, nil, nil
    if UI.simple then
        for _, row in ipairs(UI.simple.rows or {}) do
            if UI.bindRowItem then
                UI.bindRowItem(row)
            else
                row.key, row.link, row.dealView = nil, nil, nil
            end
            row.tipCount = nil
            row:Hide()
        end
    end
end

function UI.common.releaseDealReaders()
    itemTokens, slots = {}, 0
    -- Both tooltips close over the estimates of the entire list.
    UI.dealAbout = nil
    if UI.dealBox then
        UI.dealBox.card = nil
    end
    if UI.dealInsight and UI.releaseDealInsight then
        UI.releaseDealInsight()
    end
    UI.dealScratch, UI.dealReadersKept, UI.forecastJob, UI.sortJob = nil, nil, nil, nil
    forecasts = setmetatable({}, { __mode = "k" })
    figures = {}
    for _, view in pairs({ UI.dealTable, UI.vendorTable }) do
        view.sortValues = nil
        for _, row in ipairs(view.rows) do
            row.ffDealReaders = nil
        end
    end
end

-- The Deals page can be hidden while its data remains useful to Simple mode, Buy or Selling.
-- Drop the page-only order, readers and row bindings at that boundary so a hidden page does not
-- retain another complete set of deal references. The chosen deal, the chosen bid and the scroll
-- position are keys and numbers: they stay, so a look at the Buy tab does not lose the player's place.
-- The house they belong to (dealSortedScope, offerScope) stays with them, for expireDeals.
function UI.common.releaseDealView()
    UI.common.releaseDealReaders()
    -- Sale-chance refreshes are queued as deal objects.  Cancel a pending
    -- page refresh when leaving Deals so that it cannot keep the whole scan
    -- alive behind Simple mode or a hidden window.
    F.DealAll.dropDue()
    UI.dealSorted, UI.runOrder = nil, nil
    countedFor, countMemo = {}, {}
    for _, view in pairs({ UI.dealTable, UI.vendorTable, UI.bidTable }) do
        if view then
            view.total = 0
            view.visibleRows, view.unready, view.hidden = nil, nil, nil
            view.sorted, view.sortSource, view.sortKeys, view.permutation = nil, nil, nil, nil
            for _, row in ipairs(view.rows or {}) do
                local owner = rawget(row, "iconTip") or row
                owner.dealView, row.ffItemToken, row.ffItemLink, row.ffItemKey = nil, nil, nil, nil
                row.key, row.link, row.ffInfo, row.dealView, row.ffDealKey = nil, nil, nil, nil, nil
                showRow(row, false)
            end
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
            UI.expectedCaption(t, vendor and "based on vendor prices" or "profit weighted by Sale chance")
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
    local saleChance, approx = UI.dealSaleChance(row, now)
    if UI.classic then
        setRowText(r.cols[6], formatSaleChance(saleChance, approx))
        r.key, r.link = row.itemKey, row.link
    else
        UI.showSaleChance(r, 6, saleChance, approx)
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
    -- work out Est./day and Sale chance. Any change to the deals or a new second starts afresh.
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
    local selectedDeal = UI.common.selectedDeal(now)
    UI.common.watchCheck(selectedDeal)
    if UI.selected and not selectedDeal then
        dropSelection()
    elseif F.DealAll.readyOnly() and UI.filter == "all" and UI.selected then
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
            r.ffItemToken = nil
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
                UI.common.paintDealItem(r, d)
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
                    local saleChance, approx = score(d)
                    UI.bindDeal(r, d, o, saleChance, approx)
                else
                    setRowText(r.cols[1], d.qty)
                    averageCell(r.cols[2], d)
                    sellsAtCell(r.cols[3], d, history)
                    setRowText(r.cols[4], rowMoney(d.profit))
                    setRowText(r.cols[5], estimateText(d, estimate(d), history[d.key], d.exit, now))
                    local saleChance, approx, parts = score(d)
                    UI.showSaleChance(r, 6, saleChance, approx)
                    setRowText(r.cols[7], dealStatus(d))
                    UI.bindDeal(r, d, nil, saleChance, approx, r.cols[5]:GetText(), estimate(d), parts)
                end
                showRow(r, true, selected)
                r.ffDealKey, r.ffDealVersion, r.ffDealReaders, r.ffDealSelected =
                    d.key, F.Engine.version, readers, selected
            end
        else
            UI.bindRowItem(r)
            r.ffItemToken = nil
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
                ready = ready + (F.Deals.readyNow(d, now) and 1 or 0)
            end
        end
        local hiddenRows = 0
        for _, count in pairs(view.hidden or {}) do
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
        local why
        if UI.filter == "all" then
            why = UI.common.allEmptyText(now, view.hidden)
        else
            why = UI.common.filteredText(view.hidden)
        end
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
        lines[#lines + 1] = UI.common.levellersLine(d.id)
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
                .. "  •  "
                .. L("All lists each item once. Open Resale and To vendor to see additional offers for review.")
        elseif reviews == 0 then
            line = L("Select a deal. Its price is checked on the auction house before you can buy.")
        elseif vendor then
            line = L("Select an item to check the current price. Totals exclude offers marked for review.")
        else
            line = L("Profit is based on asking prices. Review rows are excluded from totals and buying.")
            if #lines == 0 then
                line = L("Select an item") .. "  •  " .. line
            end
        end
        lines[#lines + 1] = line
        -- The box shows one line at a time: what the filters hide comes before the general advice.
        local hidden = UI.common.hiddenNote(view.hidden)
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
    local buying = run and run.key and F.Deals.forPurchase(run.key, run.route) or d
    local each, total, previous, war = UI.purchaseSummary(buying, op)
    local price = UI.dealPrice
    price:SetShown(each ~= nil and op ~= nil)
    -- With a deal selected the line is for what the player must know before buying; the rest is in
    -- the hover of Check price and Buy.
    UI.dealBox.rowTexts[1]:SetShown(
        not price:IsShown() and (not d or falling or d.checkFailed or d.review) and true or false
    )
    if each then
        price.total:SetText(UI.C.gold .. total .. "|r" .. (previous and "  •  " .. previous or ""))
        price.each:SetText((war and UI.C.warn .. L("Price war") .. "|r  •  " or "") .. each)
    end
    local vendorReview = vendor and d and d.review
    -- A disenchant review and a rare ending can be approved once too, each on its own page (a player could not
    -- get past Review only on items under the profit, return or spending limits).
    local ownPageReview = d and d.review and d.mode ~= "vendor" and UI.filter == d.mode and F.Deals.approvable(d)
    local approve = (vendorReview or ownPageReview) and d.profit > 0 and not run and not op
    local approveReady = approve and UI.common.canApprove(d)
    -- A vendor review is read-only until its exact check is complete.  Hide
    -- the inactive Buy/Review-only button for that state and put the one-use
    -- approval in its primary slot once it can actually be pressed. A disenchant review keeps its
    -- Review only until then.
    UI.buyButton:SetShown(not vendorReview and not (ownPageReview and approveReady) and not UI.runButton:IsShown())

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

-- Locals later UI files share.
S.gold = gold
S.dealFigures = dealFigures
S.costAndProfit = costAndProfit

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.estimateText = estimateText
UI.common.unitCost = unitCost
UI.common.unitExit = unitExit
UI.common.priceCell = priceCell
UI.common.averageCell = averageCell
UI.common.sellsAtCell = sellsAtCell
