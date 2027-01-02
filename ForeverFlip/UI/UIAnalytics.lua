local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local button = S.button
local icon = S.icon
local nameOf = S.nameOf
local table_ = S.table_
local setRowText, setRowIcon = UI.common.setRowText, UI.common.setRowIcon

local refreshMarket, createMarket
UI.MARKET_CARD = 264.3

-- The profit chart's bars name their day (or hour) on hover. Each bar has a zone the chart's full
-- height over it, so a day of a few coppers, one pixel high, is still easy to point at.
local chartZones = setmetatable({}, { __mode = "k" })
-- A day's number times 86400 names the player's own date in UTC (Util.localDay).
local function dayText(day)
    return date and date("!%d.%m", day * 86400) or tostring(day)
end

local function chartTip(zone)
    local d = zone.entry
    if not d or not GameTooltip then
        return
    end
    GameTooltip:SetOwner(zone, "ANCHOR_TOP")
    local title
    if d.hour then
        title = string.format("%02d:00 - %02d:00", d.hour, (d.hour + 1) % 24)
    else
        title = dayText(d.day)
    end
    GameTooltip:SetText(title, 1, 0.82, 0)
    if not d.profit then -- a day of the gold chart
        if d.gold then
            GameTooltip:AddDoubleLine(L("Gold"), U.money(d.gold), 1, 1, 1, 1, 1, 1)
            GameTooltip:AddDoubleLine(L("Stock"), d.stock and U.money(d.stock) or L("not recorded"), 1, 1, 1, 1, 1, 1)
            GameTooltip:AddDoubleLine(L("Total"), U.money(d.gold + (d.stock or 0)), 1, 1, 1, 1, 1, 1)
        else
            GameTooltip:AddLine(L("not recorded"), 0.7, 0.7, 0.7)
        end
        UI.tipShow(GameTooltip)
        return
    end
    local sales, buys = d.sales or 0, d.buys or 0
    if d.profit == 0 and d.earned == 0 and d.spent == 0 and sales == 0 and buys == 0 then
        GameTooltip:AddLine(L("Nothing sold or bought."), 0.7, 0.7, 0.7)
    else
        local color = d.profit < 0 and UI.C.bad or UI.C.good
        GameTooltip:AddDoubleLine(L("Profit"), color .. U.money(d.profit) .. "|r", 1, 1, 1, 1, 1, 1)
        GameTooltip:AddDoubleLine(L("Earned"), U.money(d.earned), 1, 1, 1, 1, 1, 1)
        GameTooltip:AddDoubleLine(L("Spent"), U.money(d.spent), 1, 1, 1, 1, 1, 1)
        GameTooltip:AddDoubleLine(L("Sold"), tostring(sales), 1, 1, 1, 1, 1, 1)
        GameTooltip:AddDoubleLine(L("Bought"), tostring(buys), 1, 1, 1, 1, 1, 1)
    end
    UI.tipShow(GameTooltip)
end

function UI.common.chartZone(chart, i, d, x, width, height)
    local zones = chartZones[chart]
    if not zones then
        zones = {}
        chartZones[chart] = zones
    end
    local zone = zones[i]
    if not zone then
        zone = CreateFrame("Frame", nil, chart)
        zone:EnableMouse(true)
        local glow = zone:CreateTexture(nil, "BACKGROUND")
        glow:SetAllPoints()
        glow:SetColorTexture(1, 1, 1, 0.06)
        glow:Hide()
        zone.glow = glow
        zone:SetScript("OnEnter", function(self)
            self.glow:Show()
            chartTip(self)
        end)
        local function leave(self)
            if self.glow:IsShown() then
                self.glow:Hide()
                if GameTooltip and GameTooltip:IsOwned(self) then
                    GameTooltip:Hide()
                end
            end
        end
        zone:SetScript("OnLeave", leave)
        zone:SetScript("OnHide", leave)
        zones[i] = zone
    end
    zone.entry = d
    zone:ClearAllPoints()
    zone:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", x, 0)
    zone:SetSize(math.max(2, width), height)
    zone:Show()
    -- Data changed under the pointer: the tooltip follows.
    if zone.glow:IsShown() then
        chartTip(zone)
    end
end

function UI.common.hideChartZones(chart, from)
    local zones = chartZones[chart] or {}
    for i = from, #zones do
        zones[i]:Hide()
    end
end

UI.common.GOLD_TIP =
    "Gold of all characters on this realm at the end of each day, with their stock at cost on top. Units on sale are part of the stock."

-- A week at least: one day alone draws no course.
function UI.common.goldTitle()
    return string.format(L("Gold and stock, last %d days"), math.max(7, UI.analyticsDays or 7))
end

-- Gold of each day with the stock at cost on top, so a purchase moves money from one part of the bar
-- to the other and is no loss. `chart` holds its bars: { gold = {}, stock = {} }.
function UI.common.paintGoldDays(chart, goldColour, stockColour)
    local series = F.Analytics.goldDays(math.max(7, UI.analyticsDays or 7))
    local most = 1
    for _, e in ipairs(series) do
        most = math.max(most, (e.gold or 0) + (e.stock or 0))
    end
    local wide, high = tonumber((chart:GetWidth())) or 0, tonumber((chart:GetHeight())) or 0
    wide, high = wide > 20 and wide or 300, high > 20 and high or 100
    local slot = wide / #series
    local function part(bars, i, amount, base, colour)
        local bar = bars[i]
        if not bar then
            bar = chart:CreateTexture(nil, "ARTWORK")
            bars[i] = bar
        end
        local height = amount / most * high
        bar:ClearAllPoints()
        bar:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", (i - 1) * slot, base)
        bar:SetSize(math.max(2, slot - 2), math.max(1, height))
        bar:SetColorTexture(colour[1], colour[2], colour[3], 1)
        bar:SetShown(amount > 0)
        return height
    end
    for i, e in ipairs(series) do
        local base = part(chart.gold, i, e.gold or 0, 0, goldColour)
        part(chart.stock, i, e.stock or 0, base, stockColour)
        UI.common.chartZone(chart, i, e, (i - 1) * slot, slot, high)
    end
    for i = #series + 1, #chart.gold do
        chart.gold[i]:Hide()
        chart.stock[i]:Hide()
    end
    UI.common.hideChartZones(chart, #series + 1)
end

-- The widths of the columns after the name.
local STATS_WIDTHS = { 0, 89.1, 68.4, 109.8, 89.1, 151.3, 130.6 }
local PRICE_WIDTHS = { 0, 194.6, 154.7, 123, 166 }
local STATS_FOOT = 45.7
function UI.createStats(p)
    -- What was traded and what the items cost take turns in one card, over one foot.
    local list = UI.pageList(p, 0, false, 0)
    UI.tradeList = list
    UI.priceList = UI.pageList(p, 0, false, 0)
    for _, card in ipairs({ list, UI.priceList }) do
        card.footerHeight = STATS_FOOT
        card:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
    end
    local size = UI.LEDGER_SIZE
    local function open(row)
        if row.key then
            UI.showHistory(row.key, rawget(row, "link"))
        end
    end
    UI.priceTable = table_(UI.priceList, {
        { "Name" },
        { "Usual price", PRICE_WIDTHS[2], money = true },
        { "Cheapest", PRICE_WIDTHS[3], money = true },
        { "Change", PRICE_WIDTHS[4] },
        { "Sells/day", PRICE_WIDTHS[5] },
    }, 16, open, nil, size)
    function UI.setMarketPanel(expanded)
        UI.clearMeasures()
        UI.marketPanel:SetShown(expanded)
        for _, panel in ipairs({ list, UI.priceList }) do
            panel:SetPoint("TOPLEFT", p, "TOPLEFT", 0, expanded and -UI.MARKET_CARD - UI.PAGE_GAP or 0)
        end
        UI.theme.variant(UI.marketToggle, expanded and "cell-on" or nil, true)
    end
    -- Each header explains its column when hovered.
    UI.statsTable = table_(list, {
        { "Name", nil, nil, "The item. Click a header to sort by it, click again to reverse." },
        { "Bought", STATS_WIDTHS[2], nil, "Units you bought, all time." },
        { "Sold", STATS_WIDTHS[3], nil, "Units you sold: on the auction house and to merchants." },
        {
            "In stock",
            STATS_WIDTHS[4],
            nil,
            "Units bought and not sold yet: in the bags or on sale. Red: not one sold for 3 days or more.",
        },
        {
            "Profit",
            STATS_WIDTHS[5],
            nil,
            "What the sold units brought after the auction house cut, minus what they cost (lost deposits included). Red: a loss. Units still in stock do not count yet.",
            money = true,
        },
        {
            "Days to sell",
            STATS_WIDTHS[6],
            nil,
            "How many days a unit took on average from purchase to sale. Lower is better.",
        },
        {
            "Posts sold",
            STATS_WIDTHS[7],
            nil,
            "Of your posts of the item, the share that sold; the rest expired or were cancelled (lost deposit). Shown after 3 posts.",
        },
    }, 16, open, nil, size)
    UI.statsTable.rightClick = UI.advisorRightClick
    local foot = UI.ledgerFoot(p, STATS_FOOT)
    foot:SetFrameLevel((list:GetFrameLevel() or 1) + 4)
    UI.marketToggle = button(foot, "Market", 101, function()
        UI.setMarketPanel(not UI.marketPanel:IsShown())
        UI.refresh()
    end)
    UI.statsToggle = button(foot, "My results", 101, function()
        UI.clearMeasures()
        UI.showTrades = not UI.showTrades
        UI.refresh()
    end)
    UI.statsScope = UI.characterButton(foot)
    foot.buttons(UI.marketToggle, UI.statsToggle, UI.statsScope)
    UI.statsText = foot.line(UI.theme.rgb.soft)
    UI.statsText:SetPoint("LEFT", foot, "LEFT", 10.5, UI.theme.TEXT_LIFT)
    UI.statsText:SetPoint("RIGHT", UI.statsScope, "LEFT", -8, UI.theme.TEXT_LIFT)
    -- Long prices take a second line.
    UI.statsText:SetWordWrap(true)
    createMarket(p)
end

-- The number on the By item tab: the rows of the list the page shows. It opens on the player's own
-- results, or on prices while there are none.
function UI.itemCount()
    local trades = UI.showTrades ~= false and F.Analytics.itemCount(UI.characterScope) or 0
    local prices = #F.Deals.shown()
    if UI.showTrades or prices == 0 or trades > 0 then
        return trades
    end
    return prices
end

-- Compare the items on Deals without iterating the entire auction history on each redraw.
-- Keep personal results and their sorting independent of the market price list.
local function refreshPrices()
    local deals = F.Deals.shown()
    if UI.showTrades == nil then
        UI.showTrades = F.Analytics.itemCount(UI.characterScope) > 0
    end
    local prices = #deals > 0 and not UI.showTrades
    -- The last deal disappearing or the first returning also switches the list,
    -- without a toggle click. Leave a separately visible market panel alone.
    local hidden = prices and UI.statsTable or UI.priceTable
    hidden.measure = nil
    UI.tradeList:SetShown(not prices)
    UI.priceList:SetShown(prices)
    UI.statsToggle:SetShown(#deals > 0)
    UI.statsToggle:SetText(prices and L("My results") or L("By item"))
    UI.statsToggle.fitWidth()
    if not prices then
        UI.priceMeasure = nil
        return
    end
    local now = F.Engine.clock()
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local function price(d, column)
        if column == 0 then
            return d.key
        elseif column == 1 then
            return nameOf(d.key, d.link)
        end
        local h = history[d.key]
        local cheap = h and h.scan and h.scan.low
        if column == 3 then
            return cheap
        end
        local usual = F.Market.usual(h)
        if column == 2 then
            return usual
        end
        local change = usual and usual > 0 and cheap and cheap / usual - 1 or nil
        if column == 4 then
            return change
        end
        local rate = usual and F.Deals.rateOf(d.key, h, usual, now)
        local perDay = rate and rate.known and rate.perDay or nil
        if column == 5 then
            return perDay
        end
        return usual, cheap, change, perDay, rate
    end
    -- Sort a separate catalogue. Only visible rows need all four price fields.
    if not UI.priceTable.sortIndex then
        deals = F.Deals.visible("all")
    end
    local shown = UI.priceTable.sort(deals, price, 0)
    UI.priceMeasure = UI.measure(UI.priceTable, F.Engine.scope(), "One each at cheapest", function(d)
        return 1, price(d, 3)
    end)
    for i, row in ipairs(UI.priceTable.rows) do
        local e = shown[i]
        row:SetShown(e ~= nil)
        if e then
            local item = U.parseKey(e.key)
            local usual, cheap, change, perDay, sale = price(e)
            UI.bindRowItem(row, e.key, e.link)
            setRowIcon(row, item and icon(item.id) or 134400)
            setRowText(row.name, nameOf(e.key, e.link))
            setRowText(row.cols[1], usual and S.rowMoney(usual) or "—")
            setRowText(row.cols[2], cheap and S.rowMoney(cheap) or "—")
            setRowText(row.cols[3], change and UI.common.percent(change) or "—")
            setRowText(row.cols[4], UI.dailyCell(perDay, sale))
            row.selected:Hide()
        else
            UI.bindRowItem(row)
        end
    end
end

local function refreshTrades(all)
    local stats = UI.statsTable.sort(all, function(s, column)
        if column == 1 then
            return nameOf(s.key, nil, s.name)
        elseif column == 2 then
            return s.bought
        elseif column == 3 then
            return s.sold
        elseif column == 4 then
            return s.stock
        elseif column == 5 then
            return s.sold > 0 and s.profit or nil
        elseif column == 6 then
            return s.days
        end
        return s.rate
    end)
    for i, r in ipairs(UI.statsTable.rows) do
        local s = stats[i]
        UI.common.bindStatsStock(r, s, UI.characterScope)
        if s then
            local item = U.parseKey(s.key)
            UI.bindRowItem(r, s.key)
            setRowIcon(r, item and icon(item.id) or 134400)
            -- The journal keeps the name the client gave at the time, maybe in another language.
            setRowText(r.name, nameOf(s.key, nil, s.name))
            setRowText(r.cols[1], s.bought > 0 and s.bought or "—")
            setRowText(r.cols[2], s.sold > 0 and s.sold or "—")
            -- Stock that has not sold for 3 days or more is red.
            setRowText(r.cols[3], s.stock > 0 and (s.stale and UI.C.bad .. s.stock .. "|r" or s.stock) or "—")
            setRowText(r.cols[4], s.sold > 0 and UI.signed(s.profit) or "—")
            setRowText(r.cols[5], s.days and string.format("%.1f", s.days) or "—")
            setRowText(r.cols[6], s.rate and UI.pctText(s.rate) or "—")
            r.selected:Hide()
            r:Show()
        else
            UI.bindRowItem(r)
            r:Hide()
        end
    end
    local empty = UI.statsTable.empty
    if #stats == 0 then
        UI.statsTable.explain(
            L("No trades yet. Items appear here after the first purchase."),
            UI.pageStep("Open Deals", "deals:all")
        )
    else
        empty:Hide()
    end
end

function UI.refreshStats()
    UI.statsScope:SetText(UI.scopeLabel())
    UI.statsScope.fitWidth()
    UI.marketMeasure, UI.marketAge = nil, nil
    refreshPrices()
    if UI.marketPanel and UI.marketPanel:IsShown() then
        refreshMarket(UI.analyticsDays or 7)
    end
    -- Populate both tabs with client-localized names on first use. Later price
    -- updates only need the stock count until the player opens My results.
    local scope = UI.characterScope
    local player = scope or F.Engine.owner()
    if UI.tradeList:IsShown() or UI.statsTable.player ~= player then
        refreshTrades(F.Analytics.itemStats(scope))
        UI.statsTable.player = player
    end
    local measured = UI.marketPanel and UI.marketPanel:IsShown() and UI.marketMeasure or UI.priceMeasure
    if UI.tradeList:IsShown() then
        local own = UI.measure(UI.statsTable, "trades", "Profit", function(row)
            return row.sold, row.profit
        end)
        measured = measured or own
    end
    local stale = 0
    if scope then
        for _, row in ipairs(UI.statsTable.sorted or {}) do
            stale = stale + (row.stale and 1 or 0)
        end
    else
        stale = F.Trade.staleCount()
    end
    local sum = F.Analytics.summary(7, scope)
    UI.statsText:SetText(
        measured
            or UI.marketAge
            or string.format(
                L("7 days • Closed sales %s • In stock %s • Stale items (3+ days) %d"),
                UI.signed(sum.profit),
                U.money(sum.held),
                stale
            )
    )
end

-- Analytics page
-- The market lists, each with a name anyone understands and one line on what to do with it.
local MARKET_VIEWS = {
    { "gaps", "Bargains", "Selling today far below their usual price: click one to check it and buy." },
    { "liquid", "Popular", "Bought the most every day: the easiest to resell." },
    { "falling", "Cheaper", "Their price fell lately. After a fall most prices rose a little again." },
    { "rising", "Dearer", "Their price is rising: a good time to sell what you hold." },
    { "cheapNow", "Buy now", "Usually cheapest at this time of the week: buy now, sell at the time shown." },
    { "sellNow", "Sell now", "Usually dearest at this time of the week: sell now, buy at the time shown." },
    {
        "results",
        "My results",
        "What each item earned or lost in the period chosen above: profit, money in, units sold and return.",
    },
    {
        "strategies",
        "By strategy",
        "What the purchases of each strategy in the period turned into: profit of the units gone, units sold of those bought, return on their cost and per day held.",
    },
}
-- The column names of the market lists and of My results (the table is the same).
local MARKET_HEADERS = { "Usual price", "Cheapest", "Change", "Sells/day" }
local RESULT_HEADERS = { "Profit", "Earned", "Sold", "Return" }
local STRATEGY_HEADERS = { "Profit", "Sold", "Return", "Per day" }

-- Timing is measured in six-hour buckets.  Showing a weekday made the result
-- look like a calendar appointment even though the model only knows the time
-- of day.  Keep the labels explicit and use the familiar AM/PM clock.
local TIME_PARTS = { "12 AM - 6 AM", "6 AM - 12 PM", "12 PM - 6 PM", "6 PM - 12 AM" }
-- An hour in the AM/PM clock of TIME_PARTS; Locale.lua gives Ukrainian the 24-hour one.
local function hourName(hour)
    local h = hour % 12 == 0 and 12 or hour % 12
    return L(h .. (hour < 12 and " AM" or " PM"))
end
local function slotName(s)
    if s and s.from and s.to then
        return string.format(L("%s - %s"), hourName(s.from % 24), hourName(s.to % 24))
    end
    local period = s and s.p and L(TIME_PARTS[s.p]) or L("Any time")
    return (s and s.preliminary and "~" or "") .. period
end
UI.slotName = slotName

-- The hour a slot starts at, the order the Best time column shows. "Any time" has none.
local function slotStart(s)
    if s and s.from and s.to then
        return s.from % 24
    end
    return s and s.p and (s.p - 1) * 6 or nil
end

-- What a market list shows of its row `e`, so each column sorts by its own cell: its best time, its
-- sales a day and the value of a column. Modern and Classic share it.
function UI.common.marketFigures(view)
    local timing = view == "cheapNow" or view == "sellNow"
    -- A timing list names the item's best part of the day: to sell on Cheap now, to buy on Sell now.
    local function bestTime(e)
        return view == "cheapNow" and e.timing.high or e.timing.low
    end
    -- The lists are ranked by the item's own sales; the figure shown is every page's.
    local history, sales = F.Data.market(F.db, F.Engine.scope()).history, {}
    local function soldADay(e)
        local sale = sales[e]
        if sale == nil then
            local h = history[e.key]
            sale = h and F.Deals.rateOf(e.key, h, e.market, F.Engine.clock()) or false
            sales[e] = sale
        end
        return sale and sale.known and sale.perDay or e.perDay, sale or nil
    end
    local function sortValue(e, column)
        if column == 1 then
            return nameOf(e.key)
        elseif column == 2 then
            return e.market
        elseif column == 3 then
            if timing and e.timing then
                return slotStart(bestTime(e))
            end
            return e.cheap
        elseif column == 4 then
            return timing and e.timing and e.timing.now or e.change
        end
        return (soldADay(e))
    end
    return bestTime, soldADay, sortValue
end

function UI.createAnalytics(p)
    UI.analyticsDays = UI.analyticsDays or 7
    UI.analyticsKpis = UI.theme.kpis(p, {
        { "trending-up", L("Earned"), "green" },
        { "coins", L("On sale now"), "word" },
        { "tag", L("Undercut auctions"), "red" },
        { "crosshair", L("Deals expected"), "amber" },
    }, UI.KPI_HEIGHT)
    UI.analyticsKpis:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
    UI.analyticsKpis:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
    UI.kpiProbe = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    UI.kpiProbe:Hide()
    -- How well Sale chance has predicted the player's own posts: said in the hover of the forecast.
    local calibration = ""
    UI.calibrationText = {
        GetText = function()
            return calibration
        end,
        SetText = function(_, shown)
            calibration = shown or ""
        end,
    }
    UI.buildOverview(p)
end

-- Both windows can refresh the two reports together without a new auction query.
function UI.common.updateFromHistory()
    F.Analytics.refresh("manual")
    F.UI.refresh()
end

function UI.common.reportAge(status, working)
    if status.working then
        return L(working)
    end
    local age = status.at and string.format(L("Last calculated %s"), F.UI.age(status.at)) or L("Not calculated yet")
    return status.pending and age .. "  •  " .. L("Update pending") or age
end

-- By item owns the market panel. Opening Overview must not start a house-wide sweep.
createMarket = function(host)
    UI.marketView = "gaps"
    UI.analyticsDays = UI.analyticsDays or 7
    local market = CreateFrame("Frame", nil, host)
    market:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
    market:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
    market:SetHeight(UI.MARKET_CARD)
    UI.marketPanel = market
    market:Hide()
    local T = UI.theme
    T.panel(market, T.rgb.panel, T.rgb.line)
    -- What the open list shows and how many items it is chosen from: said over its button.
    local about = ""
    UI.marketText = {
        SetText = function(_, shown)
            about = shown or ""
        end,
        GetText = function()
            return about
        end,
    }
    UI.marketRefresh = button(market, "Update from history", 138, UI.common.updateFromHistory)
    UI.marketRefresh.fitWidth = nil
    UI.marketRefresh:SetWidth(138)
    UI.marketRefresh:SetPoint("TOPRIGHT", market, "TOPRIGHT", -8, -8)
    UI.marketRefresh:SetHeight(UI.LEDGER_ROW)
    UI.tip(
        UI.marketRefresh,
        "Update from history",
        "Recalculates market lists and Between houses from saved prices. It does not search the auction house."
    )
    UI.viewButtons = {}
    local each, gap = 94.5, 3.5
    for i, v in ipairs(MARKET_VIEWS) do
        local b = button(market, v[2], each, function()
            UI.marketView = v[1]
            UI.refresh()
        end)
        b.fitWidth, b.ffSize = nil, 10.5
        b:SetSize(each, UI.LEDGER_ROW)
        b:SetPoint("TOPLEFT", market, "TOPLEFT", 7.9 + (i - 1) * (each + gap), -7.9)
        -- A list's name, not an action: the open one is marked the way a page's chip is.
        function b.choose(on)
            if rawget(b, "chosen") ~= on then
                b.chosen, b.ffPlain = on, not on
                T.variant(b, on and "view-on" or "view", true)
            end
        end
        b.choose(false)
        UI.barHover(b, function()
            return UI.marketView == v[1] and about ~= "" and about or L(v[3])
        end)
        UI.viewButtons[v[1]] = b
    end
    local list = CreateFrame("Frame", nil, market)
    list:SetPoint("TOPLEFT", market, "TOPLEFT", 0, -41.2)
    list:SetPoint("BOTTOMRIGHT", market, "BOTTOMRIGHT", 0, 0)
    list.ffBg = market.ffBg
    UI.marketTable = table_(
        list,
        {
            { "Name" },
            { "Usual price", 193.7 },
            -- Cheapest holds "sell: 6 PM - 12 AM" on the timing lists.
            { "Cheapest", 154.8 },
            { "Change", 123.9 },
            { "Sells/day", 165.8 },
        },
        7,
        function(row)
            if row.key then
                F.Deals.verify(row.key)
                F.Engine.notify("verify_first")
            end
        end,
        nil,
        { row = 27.2, head = 30.7, pad = 8.8, small = true, even = true, inner = true }
    )
end

-- The overview under the figures: where the gold is, what earned it and on which days or hours, and what each
-- strategy brings. `HEAD` is the inset of a card's caption.
local CARD_GAP, HEAD = 8.8, 14.1
local GOLD_TOP, GOLD_HEIGHT, MID_HEIGHT = 73.7, 105.4, 220.4
local ITEM_WIDTH, ITEM_ROWS, ITEM_STEP = 433.3, 4, 37.8
local STRATEGY_HEIGHT = 166.8

local function overviewCard(parent, caption, x, y)
    local T = UI.theme
    local card = CreateFrame("Frame", nil, parent)
    T.panel(card, T.rgb.panel, T.rgb.line)
    local lbl = card:CreateFontString(nil, "OVERLAY")
    lbl:SetFontObject(T.tracked("ForeverFlipCardHead", 10.1, T.rgb.word))
    lbl:SetPoint("LEFT", card, "TOPLEFT", x, -y + T.TEXT_LIFT)
    lbl:SetJustifyH("LEFT")
    lbl:SetWordWrap(false)
    lbl:SetText(T.caps(caption))
    card.lbl = lbl
    return card
end

local function small(parent, size, colour, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    local rgb = UI.theme.rgb
    local tone = colour == rgb.muted and "Muted" or colour == rgb.soft and "Soft" or ""
    fs:SetFontObject(UI.theme.text("ForeverFlipOverview" .. math.floor(size * 10) .. tone, size, colour))
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

-- A small choice in a card's head. `choose(on)` marks it as the current one.
local function choice(card, label, height, onClick)
    local b = button(card, label, 60, onClick)
    b.labelHeight, b.labelPad, b.minWidth, b.ffSize, b.ffPlain = height, height > 28 and 28.2 or 26.4, 40, 10.5, true
    b:SetHeight(height)
    UI.theme.variant(b, "slot", true)
    b.fitWidth()
    function b.choose(on)
        if rawget(b, "chosen") ~= on then
            b.chosen = on
            UI.theme.variant(b, on and "cell-on" or "slot", true)
        end
    end
    return b
end

local function overviewTarget(parent, explain, action)
    local target = CreateFrame("Button", nil, parent)
    local hover = UI.theme.rect(target, "ARTWORK", 0, UI.theme.rgb.word, 0.1)
    hover:SetAllPoints()
    hover:Hide()
    target:SetScript("OnEnter", function(self)
        hover:Show()
        if GameTooltip then
            local title, note = explain()
            if title then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(title, 1, 0.82, 0, 1, true)
                if note then
                    GameTooltip:AddLine(note, 1, 1, 1, true)
                end
                UI.tipShow(GameTooltip)
            end
        end
    end)
    local function leave()
        if hover:IsShown() then
            hover:Hide()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end
    end
    target:SetScript("OnLeave", leave)
    target:SetScript("OnHide", leave)
    target:SetScript("OnClick", function()
        leave()
        action()
    end)
    return target
end

local function openResults()
    UI.ensurePage("stats")
    UI.clearMeasures()
    UI.marketView, UI.showTrades = "results", true
    UI.marketTable.sortIndex, UI.marketTable.offset = nil, 0
    UI.setMarketPanel(true)
    UI.show("stats")
end

local function overviewLinks(o)
    local pages = {
        openResults,
        function()
            UI.show("auctions")
        end,
        function()
            UI.show("undercuts")
        end,
        function()
            UI.show("deals:all")
        end,
    }
    local captions = { "By item", "My auctions", "Undercuts", "All deals" }
    for i, tile in ipairs(UI.analyticsKpis.tiles) do
        local destination = captions[i]
        tile.target = overviewTarget(tile, function()
            return L(destination),
                (rawget(tile, "note") or tile.sub:GetText() or "") .. "\n" .. (tile.value:GetText() or "")
        end, pages[i])
        tile.target:SetAllPoints()
    end
    local routes = { "journal:all", "auctions", "undercuts", "sell:sale" }
    local labels = { "Journal and profit", "My auctions", "Undercuts", "For sale" }
    for i, key in ipairs(o.goldKeys) do
        local page, dest = routes[i], labels[i]
        local function detail()
            return key.label .. "    " .. U.money(key.amount or 0),
                string.format(L("%.1f%% of the total • %s"), key.percent or 0, L(dest))
        end
        local function open()
            UI.show(page)
        end
        key.target = overviewTarget(o.gold, detail, open)
        key.target:SetPoint("TOPLEFT", key.square, "TOPLEFT", -3, 5)
        key.target:SetPoint("BOTTOMRIGHT", key.value, "BOTTOMRIGHT", 3, -4)
        key.segment = overviewTarget(o.gold, detail, open)
        key.segment:SetAllPoints(o.goldParts[i])
    end
end

local function overviewMoney(fs, v, room)
    local label = U.noteMoney(v)
    if UI.textWidth(fs, label) > room then
        label = UI.compactMoney(v, 2)
        if UI.textWidth(fs, label) > room then
            label = UI.compactMoney(v, 3)
        end
    end
    return label
end

local function hourSummary(hour, count)
    return string.format(L("%02d:00–%02d:59 • %d sold"), hour, hour, count)
end

local function dayFigures(d)
    if d.profit == 0 and d.earned == 0 and d.spent == 0 and d.sales == 0 and d.buys == 0 then
        return L("Nothing sold or bought.")
    end
    local lines = {
        L("Profit") .. "  " .. (d.profit < 0 and UI.C.bad or UI.C.good) .. U.money(d.profit) .. "|r",
        L("Earned") .. "  " .. U.money(d.earned),
        L("Spent") .. "  " .. U.money(d.spent),
        L("Sales") .. "  " .. d.sales,
        L("Units sold") .. "  " .. (d.partial and string.format(L("at least %d"), d.units) or d.units),
        L("Bought") .. "  " .. d.buys,
        L("Select a day to see its items."),
    }
    return table.concat(lines, "\n")
end

function UI.buildOverview(p)
    local T = UI.theme
    local rgb = T.rgb
    local o = { counts = {} }
    UI.overview = o
    local gold = overviewCard(p, L("Where your gold is"), 13.2, 26.4)
    o.gold = gold
    gold:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -GOLD_TOP)
    gold:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -GOLD_TOP)
    gold:SetHeight(GOLD_HEIGHT)
    local anchor
    UI.periodButtons = {}
    for _, period in ipairs({ { 30, "30 days" }, { 7, "7 days" }, { 1, "Today" } }) do
        local n = period[1]
        local b = choice(gold, period[2], UI.PAGE_ROW, function()
            local previous = UI.analyticsDays
            if previous == n then
                return
            end
            UI.clearMeasures()
            UI.analyticsDays = n
            o.hour, o.day = nil, nil
            UI.refresh()
            UI.common.transition(UI.frame, "tab", o.plot, UI.periodButtons[n], n < previous)
        end)
        UI.periodButtons[n] = b
        if anchor then
            b:SetPoint("RIGHT", anchor, "LEFT", -3.5, 0)
        else
            b:SetPoint("TOPRIGHT", gold, "TOPRIGHT", -13.2, -11.4)
        end
        anchor = b
    end
    local scope = UI.characterButton(gold)
    UI.analyticsScope = scope
    scope.labelHeight, scope.labelPad, scope.minWidth, scope.ffSize, scope.ffPlain = UI.PAGE_ROW, 28.2, 40, 10.5, true
    scope:SetHeight(UI.PAGE_ROW)
    T.variant(scope, "cell-on", true)
    scope.fitWidth()
    scope:SetPoint("RIGHT", anchor, "LEFT", -7, 0)
    gold.lbl:SetPoint("RIGHT", scope, "LEFT", -8, 0)
    local track = CreateFrame("Frame", nil, gold)
    track:SetPoint("TOPLEFT", gold, "TOPLEFT", 13.2, -49.2)
    track:SetPoint("TOPRIGHT", gold, "TOPRIGHT", -13.2, -49.2)
    track:SetHeight(20.2)
    T.surface(track, rgb.ink, rgb.line)
    o.goldTrack, o.goldParts, o.goldKeys = track, {}, {}
    local GOLD = {
        { "Gold", rgb.goldPart },
        { "On the auction house", rgb.blue },
        { "Undercut auctions", rgb.undercutPart },
        { "In bags, for sale", rgb.green },
    }
    for i, part in ipairs(GOLD) do
        local seg = T.rect(track, "ARTWORK", 1, part[2])
        seg:SetHeight(18.4)
        o.goldParts[i] = seg
        local sq = T.rect(gold, "ARTWORK", 1, part[2])
        sq:SetSize(7, 7)
        local key = small(gold, 12.3, rgb.muted)
        key:SetPoint("LEFT", sq, "RIGHT", 7.9, T.TEXT_LIFT)
        local value = gold:CreateFontString(nil, "OVERLAY")
        value:SetFontObject(T.strong("ForeverFlipOverviewSum", 12.3, rgb.bone))
        value:SetPoint("LEFT", key, "RIGHT", 7.9, 0)
        value:SetWordWrap(false)
        o.goldKeys[i] = { label = L(part[1]), text = key, value = value, square = sq }
    end
    overviewLinks(o)
    -- Earned by item and when things sell, side by side.
    local midTop = GOLD_TOP + GOLD_HEIGHT + CARD_GAP
    local earned = overviewCard(p, L("Earned by item"), HEAD, 24.2)
    earned:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -midTop)
    earned:SetSize(ITEM_WIDTH, MID_HEIGHT)
    o.items, o.earnedCard = {}, earned
    o.allItems = choice(earned, "By item", 23.7, openResults)
    o.allItems:SetPoint("TOPRIGHT", earned, "TOPRIGHT", -HEAD, -12.3)
    earned.lbl:SetPoint("RIGHT", o.allItems, "LEFT", -8, 0)
    for i = 1, ITEM_ROWS do
        local middle = -61.6 - (i - 1) * ITEM_STEP
        local picture = earned:CreateTexture(nil, "ARTWORK")
        picture:SetSize(24.6, 24.6)
        picture:SetPoint("LEFT", earned, "TOPLEFT", HEAD, middle)
        local rim = T.itemRim(earned, picture)
        local name = earned:CreateFontString(nil, "OVERLAY")
        name:SetFontObject(T.strong("ForeverFlipOverviewItem", 11.4, rgb.bone))
        name:SetJustifyH("LEFT")
        name:SetWordWrap(false)
        name:SetPoint("LEFT", picture, "RIGHT", 7.8, T.TEXT_LIFT)
        name:SetWidth(108)
        local count = small(earned, 10.5, rgb.soft, "RIGHT")
        count:SetPoint("RIGHT", earned, "TOPRIGHT", -HEAD, middle + T.TEXT_LIFT)
        local figures = T.mono("ForeverFlipOverviewMoney", 11.4, rgb.bone)
        local value = earned:CreateFontString(nil, "OVERLAY")
        value:SetFontObject(figures)
        value:SetJustifyH("LEFT")
        value:SetWordWrap(false)
        local bar = CreateFrame("Frame", nil, earned)
        bar:SetPoint("LEFT", earned, "TOPLEFT", 163.8, middle)
        bar:SetHeight(7.9)
        T.surface(bar, rgb.ink, rgb.line)
        local fill = T.rect(bar, "ARTWORK", 1, rgb.blue)
        fill:SetPoint("LEFT", bar, "LEFT", 0.9, 0)
        fill:SetHeight(6.1)
        local row = {
            icon = picture,
            rim = rim,
            name = name,
            bar = bar,
            fill = fill,
            value = value,
            count = count,
            middle = middle,
        }
        o.items[i] = row
        T.sum(earned, value, {
            font = figures,
            coin = 9.7,
            near = 3.5,
            between = 5.2,
            side = "LEFT",
            icons = function()
                return U.noteMoneyIcons
            end,
            resized = function(width)
                row.wide = width
            end,
        })
        row.target = overviewTarget(earned, function()
            local item = row.item
            if item then
                return name:GetText(),
                    string.format(
                        L("Sold %d • Profit %s • Revenue %s"),
                        item.sales,
                        U.money(item.profit),
                        U.money(item.earned)
                    ) .. (item.roi and "\n" .. L("Return") .. "  " .. string.format(
                        "%+.0f%%",
                        item.roi * 100
                    ) or "") .. "\n" .. L("Click to open price history.")
            end
        end, function()
            if row.item and row.item.key then
                UI.showHistory(row.item.key)
            end
        end)
        row.target:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row.target:SetPoint("LEFT", earned, "TOPLEFT", 8, middle)
        row.target:SetPoint("RIGHT", earned, "TOPRIGHT", -8, middle)
        row.target:SetHeight(ITEM_STEP - 4)
    end
    o.itemsEmpty = small(earned, 11.4, rgb.muted, "CENTER")
    o.itemsEmpty:SetPoint("CENTER", earned, "CENTER", 0, -8)
    o.itemsEmpty:SetText(L("Nothing sold in this period yet."))

    local hours = overviewCard(p, L("When things sell"), HEAD, 19.4)
    hours:SetPoint("TOPLEFT", earned, "TOPRIGHT", CARD_GAP, 0)
    hours:SetPoint("RIGHT", p, "RIGHT", 0, 0)
    hours:SetHeight(MID_HEIGHT)
    o.hoursCard = hours
    o.hourReadout = hours:CreateFontString(nil, "OVERLAY")
    o.hourReadout:SetFontObject(T.strong("ForeverFlipOverviewReadout", 10.5, rgb.soft))
    o.hourReadout:SetPoint("RIGHT", hours, "TOPRIGHT", -HEAD, -19.3 + T.TEXT_LIFT)
    o.hourReadout:SetJustifyH("RIGHT")
    hours.lbl:SetPoint("RIGHT", o.hourReadout, "LEFT", -8, 0)
    o.hourNote = small(hours, 10.5, rgb.muted)
    o.hourNote:SetPoint("LEFT", hours, "TOPLEFT", HEAD, -201 + T.TEXT_LIFT)
    o.resetHour = choice(hours, "All hours", 23.7, function()
        o.hour = nil
        UI.refresh()
    end)
    o.resetHour:SetPoint("RIGHT", hours, "TOPRIGHT", -HEAD, -200)
    o.resetDay = choice(hours, "All days", 23.7, function()
        o.day = nil
        UI.refresh()
    end)
    o.resetDay:SetPoint("RIGHT", hours, "TOPRIGHT", -HEAD, -200)
    -- What the bars show over more than a day, kept until the game is left.
    o.chart, o.charts = "profit", {}
    local function show(b)
        if o.chart ~= b.chart then
            local back = b.place < o.charts[o.chart].place
            o.chart, o.hour = b.chart, nil
            if b.chart == "hours" then
                o.day = nil
            end
            UI.refresh()
            UI.common.transition(UI.frame, "tab", o.plot, b, back)
        end
    end
    local last
    for i, v in ipairs({ { "hours", "By hour" }, { "units", "Sold" }, { "profit", "Profit" } }) do
        local b = choice(hours, v[2], 23.7, show)
        b.chart, b.place = v[1], -i
        b:SetPoint("RIGHT", last or hours, last and "LEFT" or "TOPRIGHT", last and -3.5 or -HEAD, last and 0 or -19.3)
        o.charts[v[1]], last = b, b
    end
    o.byProfit, o.bySold, o.byHour = o.charts.profit, o.charts.units, o.charts.hours
    UI.tip(o.byProfit, "Profit by day", "The profit of each day of the period. Purchases count once they are sold.")
    UI.tip(
        o.bySold,
        "Sold by day",
        "Units sold on each day of the period, at auction and to merchants. A pale bar is the least that was sold: an earlier version did not keep all sales of that day."
    )
    UI.tip(o.byHour, "By hour", "Units sold at auction by hour of the day, all days of the period together.")
    -- The bars stand on the plot's lower edge: 128.9 high, an hour every 19.44.
    local plot = CreateFrame("Frame", nil, hours)
    plot:SetPoint("TOPLEFT", hours, "TOPLEFT", HEAD + 3.5, -36.9)
    plot:SetPoint("BOTTOMRIGHT", hours, "TOPRIGHT", -HEAD - 3.5, -165.8)
    o.plot, o.hourBars, o.hours = plot, {}, {}
    o.half = T.rect(plot, "BACKGROUND", 1, rgb.rule)
    o.half:SetHeight(1.5)
    o.half:SetPoint("LEFT", plot, "TOPLEFT", -3.5, -73.2)
    o.half:SetPoint("RIGHT", plot, "TOPRIGHT", 3.5, -73.2)
    for h = 0, 23 do
        o.hourBars[h] = T.rect(plot, "ARTWORK", 0, rgb.blue)
        local target = overviewTarget(plot, function()
            return hourSummary(h, o.counts[h] or 0), L("Select an hour to filter items sold at auction.")
        end, function()
            if o.hour == h then
                o.hour = nil
            else
                o.hour = h
            end
            UI.refresh()
        end)
        target.marker = T.rect(target, "BACKGROUND", 0, rgb.blue, 0.20)
        target.marker:SetAllPoints()
        o.hours[h] = target
    end
    -- The same plot by day: a bar for each day of the longest period, losses under the line.
    o.dayBars, o.days, o.dayTicks = {}, {}, {}
    o.dayZero = T.rect(plot, "ARTWORK", 1, rgb.line)
    o.dayZero:SetHeight(1)
    for i = 1, 30 do
        o.dayBars[i] = T.rect(plot, "ARTWORK", 0, rgb.blue)
        local target = overviewTarget(plot, function()
            local d = o.series[i]
            return dayText(d.day), dayFigures(d)
        end, function()
            local day = o.series[i].day
            o.day = o.day ~= day and day or nil
            UI.refresh()
        end)
        target.marker = T.rect(target, "BACKGROUND", 0, rgb.blue, 0.20)
        target.marker:SetAllPoints()
        o.days[i] = target
    end
    for i = 1, 7 do
        local t = hours:CreateFontString(nil, "OVERLAY")
        t:SetFontObject(T.mono("ForeverFlipOverviewHour", 8.8, rgb.muted))
        o.dayTicks[i] = t
    end
    o.hourTicks = {}
    for i, h in ipairs({ 0, 6, 12, 18 }) do
        local t = hours:CreateFontString(nil, "OVERLAY")
        t:SetFontObject(T.mono("ForeverFlipOverviewHour", 8.8, rgb.muted))
        t:SetText(tostring(h))
        o.hourTicks[i] = { text = t, hour = h }
    end
    o.hoursEmpty = small(hours, 11.4, rgb.muted, "CENTER")
    o.hoursEmpty:SetPoint("CENTER", hours, "CENTER", 0, -8)
    o.hoursEmpty:SetText(L("No sales in this period yet."))

    -- Profit of each strategy, down to the bottom of the page.
    local strat = overviewCard(p, L("Profit by strategy"), HEAD, 27.3)
    strat:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -midTop - MID_HEIGHT - CARD_GAP)
    strat:SetPoint("RIGHT", p, "RIGHT", 0, 0)
    strat:SetHeight(STRATEGY_HEIGHT)
    o.strategyCard, o.strategies = strat, {}
    local bars = CreateFrame("Frame", nil, strat)
    bars:SetAllPoints(strat)
    o.zero = T.rect(bars, "ARTWORK", 0, rgb.line)
    o.zero:SetHeight(1)
    o.strategyBars = bars
    o.goldChart = CreateFrame("Frame", nil, strat)
    o.goldChart.gold, o.goldChart.stock = {}, {}
    o.goldChart:SetPoint("TOPLEFT", strat, "TOPLEFT", HEAD, -52)
    o.goldChart:SetPoint("BOTTOMRIGHT", strat, "BOTTOMRIGHT", -HEAD, 13)
    o.goldChart:Hide()
    o.projections = choice(strat, "Current deals", UI.PAGE_ROW, function(b)
        if o.purchased or o.overTime then
            o.purchased, o.overTime = false, false
            UI.refresh()
            UI.common.transition(UI.frame, "tab", bars, b, true)
        end
    end)
    o.realized = choice(strat, "Purchased lots", UI.PAGE_ROW, function(b)
        if not o.purchased or o.overTime then
            o.purchased, o.overTime = true, false
            UI.refresh()
            UI.common.transition(UI.frame, "tab", bars, b)
        end
    end)
    o.goldTime = choice(strat, "Gold over time", UI.PAGE_ROW, function(b)
        if not o.overTime then
            o.overTime = true
            UI.refresh()
            UI.common.transition(UI.frame, "tab", o.goldChart, b, true)
        end
    end)
    o.realized:SetPoint("TOPRIGHT", strat, "TOPRIGHT", -HEAD, -12.3)
    o.projections:SetPoint("RIGHT", o.realized, "LEFT", -3.5, 0)
    o.goldTime:SetPoint("RIGHT", o.projections, "LEFT", -3.5, 0)
    local first, closing = o.goldTime, F.Season.closing()
    if closing then
        o.year = choice(strat, string.format(L("%d in gold"), closing), UI.PAGE_ROW, UI.common.showYear)
        o.year:SetPoint("RIGHT", first, "LEFT", -3.5, 0)
        UI.tip(o.year, o.year:GetText(), UI.common.YEAR_TIP)
        first = o.year
    end
    strat.lbl:SetPoint("RIGHT", first, "LEFT", -8, 0)
    UI.tip(o.goldTime, "Gold over time", UI.common.GOLD_TIP)
    UI.tip(
        o.projections,
        "Current deals",
        "Each strategy includes its own opportunities. The same item can appear in more than one strategy."
    )
    UI.tip(
        o.realized,
        "Purchased lots",
        "Profit after costs and lost deposits on lots bought during the selected period."
    )
    for i, st in ipairs(F.STRATEGIES or {}) do
        local value = small(bars, 10.5, rgb.bone, "CENTER")
        local label = small(bars, 10.5, rgb.muted, "CENTER")
        label:SetText(L(st.label))
        local col = { id = st.id, bar = T.column(bars), value = value, label = label }
        o.strategies[i] = col
        col.target = overviewTarget(strat, function()
            if col.id == "level" and not o.purchased then
                return L(st.label), L("Open your levelling plan to review training costs.")
            end
            if col.pending then
                return label:GetText(), L("Comparing auction houses…")
            elseif col.unknown then
                return label:GetText(), L("Not calculated yet")
            end
            local caption = label:GetText() .. "    " .. U.money(col.profit or 0)
            if o.purchased then
                return caption, string.format(L("Sold %d of %d • Open the journal"), col.sold or 0, col.qty or 0)
            end
            return caption, string.format(L("Current offers • %d. Click to open this strategy."), col.count or 0)
        end, function()
            UI.show(o.purchased and "journal:" .. st.id or st.page)
        end)
    end
    -- The bars are measured from the cards' widths: drawn again once the cards have their size.
    o.cards = { gold, earned, hours, strat }
    for _, card in ipairs(o.cards) do
        card:SetScript("OnSizeChanged", function()
            if o.last and p:IsVisible() then
                UI.refreshOverview(o.last[1], o.last[2])
            end
        end)
    end
end

-- Value only sellable units actually in the bags. The journal's held cost
-- also covers posted units, which the allocation bar counts separately.
local function bagValue()
    local positions = F.Engine.char().positions
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local vendor, sum = F.db.toVendor or {}, 0
    for _, item in ipairs(F.AH.bagRows()) do
        local key = item.key
        if not F.Trade.hidden(key) then
            local pos, h = positions[key], history[key]
            local price = pos and pos.exit
            if not price and vendor[key] then
                price = F.AH.vendorPrice(item.id, true)
            end
            price = price or F.Trade.freshCheapest(key) or h and h.scan and h.scan.low
            if U.finite(price) and price > 0 then
                sum = sum + price * (item.count or 1)
            end
        end
    end
    return sum
end

local function strategyTotals(days, purchased)
    local byId = {}
    if purchased then
        for _, row in ipairs(F.Analytics.strategies(days, nil, UI.characterScope)) do
            byId[row.id] = row
        end
        return byId
    end
    local function add(id, profit, count)
        if id and U.finite(profit) and profit > 0 then
            local row = byId[id] or { profit = 0, count = 0 }
            row.profit = row.profit + profit
            row.count = row.count + (count or 1)
            byId[id] = row
        end
    end
    for _, offer in ipairs(F.Deals.list) do
        for deal in F.Deals.eachRoute(offer) do
            if not deal.review and F.Deals.listsKind(offer, F.Deals.routeOf(deal)) then
                add(F.Deals.routeOf(deal), deal.profit)
            end
        end
    end
    for _, candidate in ipairs(F.Bids.current()) do
        local offer = F.Bids.offer(candidate.key)
        add("bid", offer and offer.profit or candidate.profit)
    end
    if F.Scan.last then
        add("craft", F.Crafting.profitableTotals())
    end
    local routes, plan, due = UI.transferOffers()
    if due then
        byId.transfer = { unknown = true }
    elseif not plan and F.Advisor.housesJob then
        byId.transfer = { pending = true }
    end
    for _, row in ipairs(routes) do
        add("transfer", row.profit)
    end
    return byId
end

local function overviewPortfolio()
    local listed, onSale, undercut, waiting = 0, 0, 0, 0
    for _, a in ipairs(F.Trade.owned or {}) do
        if not a.sold then
            local amount = a.total or (a.price or 0) * (a.qty or 1)
            listed, onSale = listed + 1, onSale + amount
            if a.undercut or F.Trade.ownedStatus(a) == "undercut" then
                undercut, waiting = undercut + 1, waiting + amount
            end
        end
    end
    return { listed = listed, onSale = onSale, undercut = undercut, waiting = waiting }
end

-- The width of a line as it is drawn: exact, where a measure before the text is set can be a little off.
local function shownWidth(fs)
    local width = tonumber((fs:GetStringWidth())) or 0
    return width > 0 and width or UI.textWidth(fs, fs:GetText())
end

-- Where the money is: in the purse, on sale (not undercut), undercut, in the bags for sale.
local function paintGold(o, portfolio)
    local rgb = UI.theme.rgb
    local purse = GetMoney and GetMoney() or 0
    local values = { purse, portfolio.onSale - portfolio.waiting, portfolio.waiting, bagValue() }
    local total = values[1] + values[2] + values[3] + values[4]
    local wide = tonumber((o.gold:GetWidth())) or 0
    wide = (wide > 400 and wide or UI.PAGE_WIDTH) - 2 * 13.2
    local x, used = 0.9, 0
    for i, seg in ipairs(o.goldParts) do
        local w = total > 0 and (wide - 1.8) * values[i] / total or 0
        seg:ClearAllPoints()
        seg:SetPoint("LEFT", o.goldTrack, "LEFT", x, 0)
        seg:SetWidth(math.max(1, w))
        seg:SetShown(w >= 1)
        x = x + w
        local key = o.goldKeys[i]
        if i == 2 then
            -- On the auction house is the accent's part of the bar; in the Warcraft look the accent
            -- is the gold of the purse beside it, so this part turns blue.
            local c = UI.theme.warcraft and rgb.info or rgb.blue
            seg:SetColorTexture(c[1], c[2], c[3], 1)
            key.square:SetColorTexture(c[1], c[2], c[3], 1)
        end
        key.amount, key.percent = values[i], total > 0 and 100 * values[i] / total or 0
        key.segment:SetShown(w >= 1)
        local room = wide / 4 - 34
        local amount = overviewMoney(key.value, values[i], room - UI.textWidth(key.text, key.label))
        local caption = key.label
        if UI.textWidth(key.text, caption) + UI.textWidth(key.value, amount) > room then
            caption = L(({ "Gold", "My auctions", "Undercuts", "For sale" })[i])
        end
        key.text:SetText(caption)
        key.value:SetText(amount)
        key.width = 22.8 + shownWidth(key.text) + shownWidth(key.value)
        used = used + key.width
    end
    -- The four keys stand across the bar's width with equal gaps between them.
    local spacing = math.max(10, (wide - used) / math.max(1, #o.goldKeys - 1))
    local cursor = 13.2
    for _, key in ipairs(o.goldKeys) do
        key.square:ClearAllPoints()
        key.square:SetPoint("LEFT", o.gold, "TOPLEFT", cursor, -85.6)
        cursor = cursor + key.width + spacing
    end
end

local function paintItems(o, r)
    local rgb = UI.theme.rgb
    local hour, day, items = r.selectedHour, r.selectedDay, {}
    for _, item in ipairs(r.selectedItems or r.items or {}) do
        if item.sales > 0 then
            items[#items + 1] = item
            if #items == #o.items then
                break
            end
        end
    end
    o.earnedCard.lbl:SetText(
        UI.theme.caps(
            hour and string.format(L("Sold at %02d:00–%02d:59"), hour, hour)
                or day and string.format(L("Earned on %s"), dayText(day))
                or L("Earned by item")
        )
    )
    local top, counts, sums = 1, 0, 0
    for i, row in ipairs(o.items) do
        local item = items[i]
        row.item = item
        for _, k in ipairs({ "icon", "rim", "name", "bar", "value", "count", "target" }) do
            row[k]:SetShown(item ~= nil)
        end
        if item then
            top = math.max(top, math.abs(item.profit))
            local known = item.key and U.parseKey(item.key)
            row.icon:SetTexture(known and icon(known.id) or 134400)
            local name = nameOf(item.key, nil, item.name)
            setRowText(row.name, U.linkTitle(name) or name or item.key)
            local colour = item.profit < 0 and rgb.red or rgb.bone
            row.value:SetTextColor(colour[1], colour[2], colour[3])
            row.value:SetText(overviewMoney(row.value, item.profit, 96))
            row.count:SetText(string.format(L("%d sold"), item.sales))
            counts = math.max(counts, shownWidth(row.count))
            sums = math.max(sums, row.wide or 0)
        else
            row.value:SetText("") -- its figures and coins are regions of their own (Theme.sum)
        end
    end
    -- The bars end before the widest sum of the rows shown.
    local width = ITEM_WIDTH - 163.8 - HEAD - counts - sums - 17.6
    for i, row in ipairs(o.items) do
        local item = items[i]
        if item then
            row.value:SetPoint("LEFT", o.earnedCard, "TOPRIGHT", -HEAD - counts - 8.8 - sums, row.middle)
            row.bar:SetWidth(width)
            row.fill:SetWidth(math.max(1, (width - 1.8) * math.abs(item.profit) / top))
            row.fill:SetShown(item.profit ~= 0)
            local colour = item.profit < 0 and rgb.red or rgb.blue
            row.fill:SetColorTexture(colour[1], colour[2], colour[3], 1)
        end
    end
    local empty = hour and "No items sold in this hour." or "Nothing sold in this period yet."
    for _, d in ipairs(day and r.days or {}) do
        if d.day == day then
            -- The day's totals are kept for 60 days, its items only while the journal has them.
            empty = d.sales > 0 and "The journal no longer lists the sales of this day." or "Nothing sold on this day."
        end
    end
    o.itemsEmpty:SetText(L(empty))
    o.itemsEmpty:SetShown(#items == 0)
end

-- The first of `forms`, longest first, that leaves the card's name whole, else the last.
local function setReadout(o, forms)
    local card = tonumber((o.hoursCard:GetWidth())) or 0
    local room = (card > 200 and card or 498) - 2 * (HEAD + 8.8)
    for _, b in pairs(o.charts) do
        room = room - (b:IsShown() and (tonumber((b:GetWidth())) or 0) + 3.5 or 0)
    end
    room = room - UI.textWidth(o.hoursCard.lbl, o.hoursCard.lbl:GetText())
    local i = 1
    while i < #forms and UI.textWidth(o.hourReadout, forms[i]) > room do
        i = i + 1
    end
    o.hourReadout:SetText(forms[i] or "")
end

local function paintHours(o, r)
    local rgb = UI.theme.rgb
    local hour = r.selectedHour
    local counts, best, most, sold = r.saleHours or {}, nil, 0, 0
    o.counts = counts
    for h = 0, 23 do
        local n = counts[h] or 0
        sold = sold + n
        if n > most then
            best, most = h, n
        end
    end
    local named, forms = hour or best, {}
    if named then
        local n = counts[named] or 0
        forms = { hourSummary(named, n), string.format("%02d:00 • %d", named, n) }
        if not hour then -- without the words its green bar says that it is the best
            table.insert(forms, 1, string.format(L("Best hour • %02d:00 • %d sold"), best, most))
        end
    end
    setReadout(o, forms)
    local card = tonumber((o.hoursCard:GetWidth())) or 0
    o.hourNote:SetWidth(math.max(120, (card > 200 and card or 498) - HEAD - (hour and 110 or HEAD)))
    o.hourNote:SetText(
        hour and string.format(L("All hours • %d sold"), sold)
            or best and L("Choose a bar to see items sold in that hour.")
            or ""
    )
    o.resetHour:SetShown(hour ~= nil)
    local pw, ph = tonumber((o.plot:GetWidth())) or 0, tonumber((o.plot:GetHeight())) or 0
    local between = 3.54
    local slot = (pw + between) / 24
    for h = 0, 23 do
        local bar = o.hourBars[h]
        local share = most > 0 and (counts[h] or 0) / most or 0
        bar:ClearAllPoints()
        bar:SetSize(math.max(1, slot - between), math.max(2.6, ph * share))
        bar:SetPoint("BOTTOMLEFT", o.plot, "BOTTOMLEFT", h * slot, 0)
        local target = o.hours[h]
        target:SetPoint("TOPLEFT", o.plot, "TOPLEFT", h * slot - between / 2, 0)
        target:SetSize(math.max(1, slot), math.max(1, ph))
        target:SetShown(most > 0)
        target.marker:SetShown(h == hour)
        local c = h == hour and rgb.word or h == best and rgb.green or rgb.blue
        bar:SetColorTexture(c[1], c[2], c[3], (h == best or h == hour) and 1 or 0.62)
        bar:SetShown(most > 0)
    end
    o.half:SetShown(most > 0)
    for _, tick in ipairs(o.hourTicks) do
        tick.text:SetShown(most > 0)
        tick.text:ClearAllPoints()
        tick.text:SetPoint("LEFT", o.plot, "BOTTOMLEFT", tick.hour * slot, -11.8 + UI.theme.TEXT_LIFT)
    end
    o.hoursEmpty:SetShown(most == 0)
end

-- The profit of each day or the units sold on it.
local function paintDays(o, r)
    local rgb = UI.theme.rgb
    local day, series, field = r.selectedDay, r.days, o.chart
    local up, down, best, any, chosen = 0, 0, nil, false, nil
    local all = { profit = r.profit, units = 0 }
    for _, d in ipairs(series) do
        any = any or d.sales > 0 or d[field] ~= 0
        if d[field] > up then
            best, up = d, d[field]
        end
        down = math.max(down, -d[field])
        chosen = d.day == day and d or chosen
        all.units, all.partial = all.units + d.units, all.partial or d.partial
    end
    local function amount(d)
        if field == "units" then
            return string.format(L(d.partial and "at least %d sold" or "%d sold"), d.units)
        end
        return UI.compactMoney(d.profit, 2)
    end
    local function summary(d)
        return dayText(d.day) .. " • " .. amount(d)
    end
    o.series = series
    local named, forms = chosen or best, {}
    if named then
        forms[1] = summary(named)
        if field == "units" then
            forms[2] = dayText(named.day) .. " • " .. named.units .. (named.partial and "+" or "")
        end
        if not chosen then
            table.insert(forms, 1, string.format(L("Best day • %s"), summary(named)))
        end
    end
    setReadout(o, forms)
    o.hourNote:SetText(
        chosen and string.format(L("All days • %s"), amount(all))
            or any and L("Choose a bar to see what was sold on that day.")
            or ""
    )
    o.resetDay:SetShown(chosen ~= nil)
    local pw, ph = tonumber((o.plot:GetWidth())) or 0, tonumber((o.plot:GetHeight())) or 0
    local between = 3.54
    local slot = (pw + between) / #series
    local range = math.max(1, up + down)
    local base = ph * down / range
    for i, d in ipairs(series) do
        local bar, target = o.dayBars[i], o.days[i]
        bar:ClearAllPoints()
        bar:SetSize(math.max(1, slot - between), math.max(2.6, ph * math.abs(d[field]) / range))
        bar:SetPoint(d[field] < 0 and "TOPLEFT" or "BOTTOMLEFT", o.plot, "BOTTOMLEFT", (i - 1) * slot, base)
        local c = d == chosen and rgb.word or d[field] < 0 and rgb.red or d == best and rgb.green or rgb.blue
        local pale = field == "units" and d.partial and 0.5 or 1
        bar:SetColorTexture(c[1], c[2], c[3], ((d == best or d == chosen) and 1 or 0.62) * pale)
        bar:SetShown(any)
        target:SetPoint("TOPLEFT", o.plot, "TOPLEFT", (i - 1) * slot - between / 2, 0)
        target:SetSize(math.max(1, slot), math.max(1, ph))
        target:SetShown(any)
        target.marker:SetShown(d == chosen)
    end
    o.dayZero:ClearAllPoints()
    o.dayZero:SetPoint("LEFT", o.plot, "BOTTOMLEFT", -3.5, base)
    o.dayZero:SetPoint("RIGHT", o.plot, "BOTTOMRIGHT", 3.5, base)
    o.dayZero:SetShown(any and down > 0)
    o.half:SetShown(any and down == 0)
    -- Every day of a week, every fifth of a month, the last one always.
    local step = #series > 7 and 5 or 1
    for i, tick in ipairs(o.dayTicks) do
        local at = #series - (i - 1) * step
        tick:SetShown(any and at >= 1)
        if at >= 1 then
            tick:SetText(dayText(series[at].day))
            tick:ClearAllPoints()
            local middle = (at - 1) * slot + (slot - between) / 2
            tick:SetPoint("CENTER", o.plot, "BOTTOMLEFT", middle, -11.8 + UI.theme.TEXT_LIFT)
        end
    end
    o.hoursEmpty:SetShown(not any)
end

-- Days for a week or a month, the hours of the day for today and on request.
local function paintSales(o, r, days)
    local chart = days > 1 and o.chart or "hours"
    local byDay = chart ~= "hours"
    for name, b in pairs(o.charts) do
        b:SetShown(days > 1)
        b.choose(name == chart)
    end
    o.hourReadout:ClearAllPoints()
    if days > 1 then
        o.hourReadout:SetPoint("RIGHT", o.byProfit, "LEFT", -8.8, UI.theme.TEXT_LIFT)
    else
        o.hourReadout:SetPoint("RIGHT", o.hoursCard, "TOPRIGHT", -HEAD, -19.3 + UI.theme.TEXT_LIFT)
    end
    local titles = { profit = "Profit by day", units = "Sold by day", hours = "When things sell" }
    o.hoursCard.lbl:SetText(UI.theme.caps(L(titles[chart])))
    for i = byDay and #r.days + 1 or 1, #o.dayBars do
        o.dayBars[i]:Hide()
        o.days[i]:Hide()
    end
    if byDay then
        for h = 0, 23 do
            o.hourBars[h]:Hide()
            o.hours[h]:Hide()
        end
        for _, tick in ipairs(o.hourTicks) do
            tick.text:Hide()
        end
        o.resetHour:Hide()
        paintDays(o, r)
        return
    end
    for _, tick in ipairs(o.dayTicks) do
        tick:Hide()
    end
    o.dayZero:Hide()
    o.resetDay:Hide()
    paintHours(o, r)
end

local COLUMN, COLUMN_TOP, BASE = 56.2, 62.3, 33.3
local function paintStrategies(o, days)
    local rgb = UI.theme.rgb
    local overTime = o.overTime == true
    o.goldTime.choose(overTime)
    o.realized.choose(not overTime and o.purchased == true)
    o.projections.choose(not overTime and not o.purchased)
    o.strategyBars:SetShown(not overTime)
    o.goldChart:SetShown(overTime)
    o.strategyCard.lbl:SetText(UI.theme.caps(overTime and UI.common.goldTitle() or L("Profit by strategy")))
    for _, col in ipairs(o.strategies) do
        col.target:SetShown(not overTime)
    end
    if overTime then
        UI.common.paintGoldDays(o.goldChart, rgb.goldPart, rgb.blue)
        return
    end
    local byId = strategyTotals(days, o.purchased)
    local card = o.strategyCard
    local wide = tonumber((card:GetWidth())) or 0
    wide = (wide > 400 and wide or UI.PAGE_WIDTH) - 2 * (HEAD + 7)
    local count, between = math.max(1, #o.strategies), 10.5
    local each = (wide - between * (count - 1)) / count
    local high, low = 0, 0
    for _, col in ipairs(o.strategies) do
        local entry = byId[col.id] or {}
        col.pending, col.unknown = entry.pending, entry.unknown
        col.profit, col.count = entry.profit or 0, entry.count or 0
        col.sold, col.qty = entry.sold or 0, entry.qty or 0
        high, low = math.max(high, col.profit), math.min(low, col.profit)
    end
    local span = math.max(1, high - low)
    -- A loss hangs under the line of zero, with its sum beside its lower end.
    local base = BASE - COLUMN_TOP * low / span
    o.zero:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", HEAD, base)
    o.zero:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -HEAD, base)
    o.zero:SetShown(low < 0)
    local lift = UI.theme.TEXT_LIFT
    for i, col in ipairs(o.strategies) do
        local profit = col.profit
        local x = HEAD + 7 + (i - 1) * (each + between) + each / 2
        local height = math.max(1.8, COLUMN_TOP * math.abs(profit) / span)
        local loss = profit < 0
        local light, dark = UI.theme.ramp(loss and rgb.red or rgb.blue)
        col.bar.set(x, base, math.min(COLUMN, each - 12), height, light, dark, loss)
        col.value:ClearAllPoints()
        col.value:SetPoint("CENTER", card, "BOTTOMLEFT", x, base + (loss and 0 or height) + 12.3 + lift)
        col.value:SetWidth(each + between - 2)
        local colour = loss and rgb.red or rgb.bone
        col.value:SetTextColor(colour[1], colour[2], colour[3])
        col.value:SetText(
            col.pending and "…"
                or (col.unknown or col.id == "level" and not o.purchased) and "—"
                or overviewMoney(col.value, profit, each + between - 4)
        )
        col.target:SetPoint("BOTTOM", card, "BOTTOMLEFT", x, 8)
        col.target:SetSize(each, STRATEGY_HEIGHT - 54)
        col.label:ClearAllPoints()
        col.label:SetPoint("CENTER", card, "BOTTOMLEFT", x, 17.6 + lift)
        col.label:SetWidth(each + between - 2)
    end
end

function UI.refreshOverview(r, days, portfolio)
    local o = UI.overview
    if not o then
        return
    end
    o.last = { r, days }
    UI.analyticsScope:SetText(UI.scopeLabel())
    UI.analyticsScope.fitWidth()
    o.gold.lbl:SetText(
        UI.theme.caps(L(UI.characterScope and "Live auctions and gold on this character" or "Where your gold is"))
    )
    paintGold(o, portfolio or overviewPortfolio())
    paintItems(o, r)
    paintSales(o, r, days)
    paintStrategies(o, days)
end

-- KPI text that fits its block
-- `shown` gold in U.money's own look (its colour and letter, or the coin picture), no silver.
local function goldOnly(shown)
    local token = U.money(10000):match("^([^ ]+)") or "1g"
    local color, rest = token:match("^(|c%x%x%x%x%x%x%x%x)(.*)$")
    if color then
        return color .. rest:gsub("^1", shown, 1)
    end
    return (token:gsub("^1", shown, 1))
end

-- A sum shorter at each level, always with its coin: 1 as U.money (1234g 56s), 2 gold only
-- (1234g), 3 thousands (1.2kg) and millions (3.4Mg) once that is shorter.
function UI.compactMoney(copper, level)
    if not U.finite(copper) then
        return "?"
    end
    level = level or 1
    local sign, abs = copper < 0 and UI.common.minus() or "", math.abs(copper)
    if level <= 1 or abs < 10000 then
        return U.money(copper)
    end
    local gold = U.splitMoney(abs)
    if level == 2 or gold < 1000 then
        return sign .. goldOnly(tostring(gold))
    end
    local n, unit = gold / 1000, "k"
    if gold >= 1000000 then
        n, unit = gold / 1000000, "M"
    end
    local shown = n >= 100 and tostring(math.floor(n)) or string.format("%.1f", math.floor(n * 10) / 10)
    shown = shown:gsub("%.0$", "")
    return sign .. goldOnly(shown .. unit)
end

-- How wide `line` is drawn in `fs`'s font. The client measures it (GetUnboundedStringWidth on a
-- probe font string of ours); without that answer it is estimated from the letters.
function UI.textWidth(fs, line)
    local probe = UI.kpiProbe
    if probe then
        UI.common.copyFont(probe, fs)
        probe:SetText(line)
        local w = probe:GetUnboundedStringWidth()
        if type(w) == "number" and w > 0 then
            return w
        end
    end
    local _, size = fs:GetFont()
    local plain = tostring(line):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local icons = 0
    plain = plain:gsub("|T.-|t", function()
        icons = icons + 1
        return ""
    end)
    local letters = #plain:gsub("[\128-\191]", "")
    return letters * size * 0.5 + icons * size
end

-- Sets `fs` to the lines `build(level)` gives, each at the first level that fits `width` (times
-- `rows` for text allowed to wrap). When even the shortest is too wide, the font goes down a
-- point at a time to 8, unless `sameSize` keeps the font (lines that sit beside others of the same
-- size, cut at their last row instead). Returns the levels used, for a test.
function UI.fitText(fs, build, width, rows, levels, sameSize)
    levels, rows = levels or 3, rows or 1
    local built = {}
    for level = 1, levels do
        built[level] = build(level)
    end
    local out, used, widest = {}, {}, 0
    for i = 1, #built[1] do
        local chosen
        for level = 1, levels do
            if UI.textWidth(fs, built[level][i]) <= width * rows then
                chosen = level
                break
            end
        end
        if not chosen then
            chosen = levels
            widest = math.max(widest, UI.textWidth(fs, built[levels][i]))
        end
        out[i], used[i] = built[chosen][i], chosen
    end
    local _, size = fs:GetFont()
    local shown = size
    while not sameSize and shown > 8 and widest * shown / size > width * rows do
        shown = shown - 1
    end
    fs:SetTextScale(shown / size) -- a smaller size by SetFont would cost the letters (copyFont)
    fs:SetText(table.concat(out, "\n"))
    return used
end

local function percent(x)
    if not x then
        return "—"
    end
    local v = x * 100
    v = v >= 0 and math.floor(v + 0.5) or -math.floor(-v + 0.5)
    return (string.format("%+d%%", v):gsub("^%-", UI.common.minus()))
end

local function paintOverviewForecast(totals)
    local tiles, rgb = UI.analyticsKpis.tiles, UI.theme.rgb
    if totals.pending then
        tiles[4].note = L("Estimating profit…")
        tiles[4]:set("…", nil, tiles[4].note)
        return
    end
    -- Match Deals. The tooltip keeps the losing candidates separate.
    local ev = math.floor(totals.positiveExpected + 0.5)
    tiles[4].note = UI.expectedNote(totals) .. "\n" .. UI.calibrationText:GetText()
    tiles[4]:set(
        totals.known > 0 and U.tileMoney(ev) or "—",
        ev < 0 and rgb.red or nil,
        UI.expectedCaption(totals, "weighted by Sale chance")
    )
end

-- The four tiles over the page: what the period earned, what is listed now, how many of those
-- are undercut, and what the deals found are expected to bring (weighted by Sale chance).
function UI.analyticsTiles(r, portfolio)
    local row = UI.analyticsKpis
    if not row then
        return
    end
    row.place()
    local rgb, tiles = UI.theme.rgb, row.tiles
    portfolio = portfolio or overviewPortfolio()
    local listed, under = portfolio.listed, portfolio.undercut
    local totals = UI.dealTotals(F.Deals.shown(), F.Engine.clock(), false, nil, paintOverviewForecast)
    local tile = tiles[1]
    local cut = UI.pct(F.Market.CUT)
    local spent = r.spent or 0
    tile.note = UI.characterScope and string.format(L("Spent %s across houses"), U.noteMoney(spent))
        or string.format(L("after the %d%% cut, on %s spent"), cut, U.noteMoney(spent))
    local sales = r.sales or 0
    local days = UI.analyticsDays or 7
    tile:set(
        U.tileMoney(r.profit),
        r.profit < 0 and rgb.red or nil,
        (sales == 1 and L("1 sale") or string.format(L("%d sales"), sales))
            .. " • "
            .. L(days == 1 and "today" or days == 7 and "7 days" or "30 days")
    )
    tiles[2]:set(listed > 0 and U.tileMoney(portfolio.onSale) or "—", nil, string.format(L("%d auctions"), listed))
    tiles[3].note = under > 0 and string.format(L("Listed for %s"), U.noteMoney(portfolio.waiting)) or nil
    tiles[3]:set(
        tostring(under),
        nil,
        under == 0 and (listed == 0 and L("No active auctions") or L("No cheaper listings"))
            or L("Cheaper listings found")
    )
    paintOverviewForecast(totals)
end

-- A strategy is no item: its name stands where the pictures of the items are.
local function marketPicture(row, shown)
    row.rim.bare = not shown
    row.icon:SetAlpha(shown and 1 or 0)
    row.rim:SetShown(shown)
    row.name:SetPoint("LEFT", row.icon, shown and "RIGHT" or "LEFT", shown and 7.9 or 0, UI.theme.TEXT_LIFT)
end

local function bindMarketItem(row, key)
    marketPicture(row, true)
    local item = U.parseKey(key)
    UI.bindRowItem(row, key)
    setRowIcon(row, item and icon(item.id) or 134400)
    setRowText(row.name, nameOf(key))
end

function UI.refreshAnalytics()
    local days = UI.analyticsDays or 7
    for n, b in pairs(UI.periodButtons) do
        b.choose(n == days)
    end
    local r = F.Analytics.results(days, nil, UI.characterScope, UI.overview.hour, UI.overview.day)
    local cal, n = F.Analytics.calibration(nil, UI.characterScope)
    UI.calibrationText:SetText(
        cal
                and string.format(
                    L("Sale chance check: %d%% of %d listings sold before expiry. Forecast: %d%%."),
                    UI.pct(cal.observed),
                    cal.n,
                    UI.pct(cal.predicted)
                )
            or string.format(
                L("Sale chance check: not enough posts yet (%d of %d)"),
                n or 0,
                F.Analytics.CALIBRATION_MIN
            )
    )
    local portfolio = overviewPortfolio()
    UI.analyticsTiles(r, portfolio)
    UI.refreshOverview(r, days, portfolio)
end

refreshMarket = function(days)
    for id, b in pairs(UI.viewButtons) do
        b.choose(id == UI.marketView)
    end
    if UI.marketView ~= "results" and UI.marketView ~= "strategies" then
        F.Analytics.opened("market")
    end
    local analytics = F.Analytics.status()
    UI.marketRefresh:SetEnabled(not analytics.working)
    if UI.marketView == "results" then
        UI.refreshResults(F.Analytics.results(days, nil, UI.characterScope))
        return
    elseif UI.marketView == "strategies" then
        UI.refreshStrategies(days)
        return
    end
    for i, label in ipairs(MARKET_HEADERS) do
        UI.marketTable.headers[i + 1]:SetText(L(label))
    end
    local m, working = F.Analytics.market()
    m = m or {}
    local timingView = UI.marketView == "cheapNow" or UI.marketView == "sellNow"
    -- The third column holds the lowest price today, or the best time on the timing lists.
    UI.marketTable.headers[3]:SetText(L(timingView and "Best time" or "Cheapest"))
    local bestTime, soldADay, sortValue = UI.common.marketFigures(UI.marketView)
    local list = UI.marketTable.sort(m[UI.marketView] or {}, sortValue)
    for i, row in ipairs(UI.marketTable.rows) do
        local e = list[i]
        if e then
            bindMarketItem(row, e.key)
            setRowText(row.cols[1], S.rowMoney(e.market))
            if timingView and e.timing then
                -- Timing views: when it is cheapest/dearest and how now compares.
                local slot = slotName(bestTime(e))
                setRowText(row.cols[2], (UI.marketView == "cheapNow" and L("sell: ") or L("buy: ")) .. slot)
                setRowText(row.cols[3], percent(e.timing.now - 1))
            else
                setRowText(row.cols[2], e.cheap and S.rowMoney(e.cheap) or "—")
                setRowText(row.cols[3], percent(e.change))
            end
            local perDay, sale = soldADay(e)
            setRowText(row.cols[4], UI.dailyCell(perDay, sale, true))
            row.selected:Hide()
            row:Show()
        else
            UI.bindRowItem(row)
            row:Hide()
        end
    end
    local empty = UI.marketTable.empty
    if #list == 0 then
        if working then
            UI.marketTable.explain(L("Working out the market lists..."))
        else
            local emptyText = analytics.calculated and L("No offers in the last calculation.")
                or L("No market calculation yet. Run a full scan or update from history.")
            UI.marketTable.explain(emptyText)
        end
    else
        empty:Hide()
    end
    local about
    for _, v in ipairs(MARKET_VIEWS) do
        if v[1] == UI.marketView then
            about = L(v[3])
        end
    end
    local measured = UI.measure(
        UI.marketTable,
        UI.marketView .. F.Engine.scope(),
        "One each at usual price",
        function(row)
            return 1, row.market
        end
    )
    UI.marketMeasure = measured
    local updated = UI.common.reportAge(analytics, "Working out the market lists...")
    UI.marketAge = updated
    UI.marketText:SetText(
        (about or "")
            .. "  "
            .. UI.C.dim
            .. string.format(L("(%d items watched)"), m.items or 0)
            .. " • "
            .. updated
            .. "|r"
    )
end

-- My results: every item sold in the period (Analytics.results), in the market table.
function UI.refreshResults(r)
    for i, label in ipairs(RESULT_HEADERS) do
        UI.marketTable.headers[i + 1]:SetText(L(label))
    end
    local list = UI.marketTable.sort(r.items or {}, function(e, column)
        if column == 1 then
            return nameOf(e.key, nil, e.name)
        elseif column == 2 then
            return e.profit
        elseif column == 3 then
            return e.earned
        elseif column == 4 then
            return e.sales
        end
        return e.roi or -math.huge
    end)
    for i, row in ipairs(UI.marketTable.rows) do
        local e = list[i]
        if e then
            bindMarketItem(row, e.key)
            setRowText(row.cols[1], UI.signed(e.profit))
            setRowText(row.cols[2], e.earned > 0 and U.money(e.earned) or "—")
            setRowText(row.cols[3], e.sales > 0 and tostring(e.sales) or "—")
            setRowText(row.cols[4], e.roi and percent(e.roi) or "—")
            row.selected:Hide()
            row:Show()
        else
            UI.bindRowItem(row)
            row:Hide()
        end
    end
    local empty = UI.marketTable.empty
    if #list == 0 then
        UI.marketTable.explain(
            L("No sales or losses in this period yet."),
            UI.pageStep("Journal and profit", "journal")
        )
    else
        empty:Hide()
    end
    local about
    for _, v in ipairs(MARKET_VIEWS) do
        if v[1] == "results" then
            about = L(v[3])
        end
    end
    local measured = UI.measure(UI.marketTable, "results", "Profit", function(row)
        return row.sales, row.profit
    end)
    UI.marketMeasure = measured
    UI.marketText:SetText(about .. "  " .. UI.C.dim .. string.format(L("(%d items)"), #list) .. "|r")
end

-- By strategy: what each strategy's purchases of the period really earned (Analytics.strategies),
-- in the market table. A row a strategy; the line under it adds up the money still in stock.
function UI.refreshStrategies(days)
    for i, label in ipairs(STRATEGY_HEADERS) do
        UI.marketTable.headers[i + 1]:SetText(L(label))
    end
    local all = F.Analytics.strategies(days, nil, UI.characterScope)
    local list = UI.marketTable.sort(all, function(e, column)
        if column == 1 then
            return L(e.label)
        elseif column == 2 then
            return e.profit
        elseif column == 3 then
            return e.sold
        elseif column == 4 then
            return e.roi or -math.huge
        end
        return e.perDay or -math.huge
    end)
    for i, row in ipairs(UI.marketTable.rows) do
        local e = list[i]
        if e then
            UI.bindRowItem(row)
            marketPicture(row, false)
            setRowText(row.name, L(e.label) .. " " .. UI.C.dim .. string.format(L("(%d lots)"), e.lots) .. "|r")
            setRowText(row.cols[1], e.sold > 0 and UI.signed(e.profit) or "—")
            setRowText(row.cols[2], string.format("%d/%d", e.sold, e.qty))
            setRowText(row.cols[3], e.roi and percent(e.roi) or "—")
            setRowText(row.cols[4], e.perDay and percent(e.perDay) or "—")
            row.selected:Hide()
            row:Show()
        else
            UI.bindRowItem(row)
            row:Hide()
        end
    end
    local empty = UI.marketTable.empty
    if #list == 0 then
        UI.marketTable.explain(L("No purchases in this period yet."), UI.pageStep("Open Deals", "deals:all"))
    else
        empty:Hide()
    end
    local held, lost, daysSum, n = 0, 0, 0, 0
    for _, e in ipairs(all) do
        held, lost = held + e.held, lost + e.lost
        if e.days then
            daysSum, n = daysSum + e.days, n + 1
        end
    end
    local measured = UI.measure(UI.marketTable, "strategies", "Profit", function(row)
        return row.sold, row.profit
    end)
    UI.marketMeasure = measured
    UI.marketText:SetText(
        string.format(L("Still in unsold units: %s  •  deposits lost: %s"), U.money(held), U.money(lost))
            .. (
                n > 0 and string.format(L("  •  a lot sells out in about %s"), UI.duration(daysSum / n * 86400))
                or ""
            )
    )
end

-- Locals later UI files share.
S.slotName = slotName

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.percent = percent
