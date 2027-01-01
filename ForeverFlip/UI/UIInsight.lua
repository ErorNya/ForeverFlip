-- The price chart every page has: the card with its lines, ranges and the four facts beside it, and the
-- price history of one item in a window of its own.
local UI = ForeverFlip.UI
local F = UI.shared.F
local U = UI.shared.U
local L = UI.shared.L
local text = UI.shared.text
local icon = UI.shared.icon
local nameOf = UI.shared.nameOf
local unitExit = UI.common.unitExit

UI.insights = {}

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

-- The period under the charts, the same for every layer. A period clicked for this item is shown even
-- when it is empty (view.asked, dropped with the item in UI.fillInsight).
local function switchRange(view, range)
    local previous = view.range
    view.asked = true
    if previous == range and view.choice.range == range then
        return
    end
    view.choice.range = range
    local button, before, after
    for index, tab in ipairs(view.ranges) do
        if tab.range == range then
            button, after = tab, index
        elseif tab.range == previous then
            before = index
        end
    end
    repaint(view, previous ~= range and button, before and after and after < before)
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
    view.frame = insight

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
                    string.format(L("Website price • %s • %s"), U.money(view.site.m), UI.age(view.site.at, true)),
                    0.8,
                    0.8,
                    1,
                    true
                )
                if view.median then
                    GameTooltip:AddLine(
                        string.format(L("Displayed median • %s"), U.money(view.median)),
                        1,
                        1,
                        1,
                        true
                    )
                elseif view.localLow then
                    GameTooltip:AddLine(string.format(L("Last scan low • %s"), U.money(view.localLow)), 1, 1, 1, true)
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
    local metricHits = {}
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
                                L("Site history • %d days • %d hourly prices"),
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
                        or timing.low and timing.low.from and L("Site history • two-week price by hour of day")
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
                            GameTooltip:AddLine("FF • " .. UI.age(sale.at, true), 0.8, 0.8, 1, true)
                        end
                        if sale.siteAt then
                            GameTooltip:AddLine(L("Site") .. " • " .. UI.age(sale.siteAt, true), 0.8, 0.8, 1, true)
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
            metricHits[i] = hit
        end
    end

    -- Keep the secondary figure smaller and dimmer, leaving its measured
    -- width and a gap to the right of the main value.
    local function setMetric(i, main, secondary)
        local note, value = metricNotes[i], metricValues[i]
        note:SetText(secondary or "")
        local inset = secondary and ((note:GetStringWidth() or 0) + 7) or 0
        value:SetPoint("RIGHT", metrics, "TOPRIGHT", -inset, -(i - 0.5) * row + UI.theme.TEXT_LIFT)
        value:SetText(main)
    end
    function view.setMetric(...)
        if not view.own then
            setMetric(...)
        end
    end
    -- Four facts of the page in place of these: { caption, value, colour, icon }. Only the last two of ours still
    -- open a view of the chart, and none do when `quiet`, because then they are not about the item in it.
    function view.setFacts(list, quiet)
        view.own, view.quiet = true, quiet
        for i, fact in ipairs(list) do
            local c = fact[3] or UI.theme.rgb.white
            metricCaptions[i]:SetText(fact[1])
            setMetric(i, fact[2])
            metricValues[i]:SetTextColor(c[1], c[2], c[3])
            if rawget(metricGlyphs[i], "fact") ~= fact[4] then
                metricGlyphs[i].fact = fact[4]
                UI.theme.asset(metricGlyphs[i], "icon-" .. fact[4], small and 12.3 or 14, small and 12 or 14)
            end
            metricHits[i]:SetShown(i > 2 and not quiet)
        end
        view.lightFacts()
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
            self.mark(self.range == view.range, true)
        end)
        b:SetScript("OnLeave", function(self)
            self.mark(self.range == view.range)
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

    -- Whose days the chart shows when they are not the site's own. In the corner of the oldest days, as a map
    -- names its maker: those are the days it is about, and they have no units sold for it to cover.
    local credit = text(spark, "GameFontHighlightSmall")
    credit:SetFontObject(UI.theme.text("ForeverFlipChartCredit", 9.7, ink.soft))
    credit:SetPoint("BOTTOMLEFT", spark, "BOTTOMLEFT", 4, 3)
    credit:SetWordWrap(false)
    credit:Hide()
    view.credit = credit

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
    -- What a view found, in words: "Observed low, Sat 5:00, 2s 90c". `dated`: with its day.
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
        local at = dated and (best or #points == 1) and UI.slotDay(shown.d, view.unit) .. ", " or ""
        local value = count and string.format(L("%d units"), math.floor(shown.v + 0.5))
            or (mode == "sell" and UI.C.warn or UI.C.good) .. U.exactMoney(shown.v) .. "|r"
        return label .. ", " .. at .. value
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
            local source = external and "Auctionator • "
                or p and p.filled and "AzerothAuctions • "
                or (p or s) and (p or s).site and L("Site") .. " • "
                or ""
            local shown = p and U.exactMoney(p.v)
            if s then
                local units = string.format(L("%d units sold"), math.floor(s.v + 0.5))
                shown = shown and shown .. " • " .. units or units
            end
            local py
            for i, point in ipairs(p and on.history and view.xy and view.drawn or {}) do
                py = point.d == d and view.xy[i].y or py
            end
            return step * (index + 0.5),
                source .. UI.slotDay(d, view.unit) .. " • " .. (shown or L("No observation")),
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
        local source = external and "Auctionator • "
            or points[best].filled and "AzerothAuctions • "
            or points[best].site and L("Site") .. " • "
            or ""
        return xy[best].x,
            source .. UI.slotDay(points[best].d, view.unit) .. " • " .. U.money(points[best].v),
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
    local function pricePoints(range)
        if not view.h then
            return view.points or {}, 86400
        end
        return F.Market.rangePrices(view.h, view.now or 0, range, view.site)
    end
    local function salesPoints(range)
        if not view.h then
            return view.points or {}, 86400
        end
        -- A display-only history can be made from Auctionator lows. Prefer the original
        -- history for demand, but fall back to the display table when a page supplied only
        -- one of them. This keeps the Sales tab populated on every insight card that has the
        -- same item's scan data.
        local points, unit, from, to
        for _, source in ipairs({ view.salesHistory or view.h, view.h }) do
            points, unit, from, to = F.Market.salesPoints(source, view.now or 0, range)
            if #points > 0 then
                break
            end
        end
        return points, unit, from, to
    end
    -- One price is a dot and says less than a longer period does.
    local function hasChart(range)
        local on = view.layers()
        return on.sales and #salesPoints(range) > 0 or (on.history or on.buy or on.sell) and #pricePoints(range) > 1
    end
    function view.fitRange()
        view.range = view.asked and choice.range or F.Market.widerRange(choice.range, hasChart)
    end
    -- Draws every layer from the same period. Returns the points of the view chosen last, for the words
    -- under the item's name.
    local drawnLayers
    local function draw()
        local on, layered = view.layers(), view.over ~= nil
        local points, sold = {}, {}
        local unit, from, to
        if on.sales then
            sold, unit, from, to = salesPoints(view.range)
        end
        if on.history or on.buy or on.sell then
            points, unit, from, to = pricePoints(view.range)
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
    -- The facts of the open views in violet, as the model's .stat.on.
    function view.lightFacts(on)
        on = on or view.layers()
        for i, caption in ipairs(metricCaptions) do
            local lit = on[METRIC_VIEWS[i]] and not (view.own and (view.quiet or i < 3))
            local c = lit and UI.theme.rgb.word or UI.theme.rgb.soft
            caption:SetTextColor(c[1], c[2], c[3])
            local glyph = lit and UI.theme.rgb.word or UI.theme.rgb.muted
            metricGlyphs[i]:SetVertexColor(glyph[1], glyph[2], glyph[3])
            if metricRules[i] then
                UI.theme.panelRule(metricRules[i], card, edge + (i - 1) * row, side, -side, UI.theme.rgb.rule)
            end
        end
    end
    -- Shows the views that are on: the curve of the days, the hourly or daily prices, the units sold.
    function view.paintView()
        local on = view.layers()
        view.fitRange()
        view.lightFacts(on)
        for _, b in ipairs(chartTabs) do
            local lit = on[b.view] == true
            b.label:SetFontObject(lit and tabFontOn or tabFont)
            b.mark(lit)
        end
        layoutChartTabs()
        hideTip()
        for _, b in ipairs(rangeTabs) do
            b.mark(b.range == view.range)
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
                source = (site and (own and L("FF + Site") or L("Site")) or "FF") .. " • " .. view.coverage
            elseif view.siteLabel then
                source = view.siteLabel .. " • " .. view.coverage
            end
        end
        local past = (on.history or on.buy or on.sell) and UI.common.pastCredit((pricePoints(view.range)))
        credit:SetText(past or "")
        credit:SetShown(past and true or false)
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

-- The stat card's four facts, as the model's facts(): the part of the week an item is cheapest in
-- (to buy) and dearest in (to sell), how long `qty` of it takes to sell at `perDay`, and how far
-- its price swung around its median in the 14 days of `points`.
local function observedTiming(view, h, now)
    if not h or not F.Market.rangePrices or not F.Market.slot then
        return
    end
    local range = view.range
    local points, unit = F.Market.rangePrices(h, now, range, view.site)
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

-- `price`: the price `perDay` units a day sell at. Two windows showed ~1.1 d and >1 year for one item, each at its own.
function UI.insightFacts(view, h, now, qty, perDay, vendor, points, rateSource, price)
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
        -- Sales seen long ago only decay and never reach 0: such a rate names no real wait.
        local shown = days > 365 and L(">1 year")
            or days < 1 / 24 and L("<1 h")
            or days < 1 and string.format(L("~%d h"), math.floor(days * 24 + 0.5))
            or string.format(L("~%.1f d"), days)
        setMetric(3, shown, UI.common.atPrice(price, rateSource))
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
function UI.releaseDealInsight()
    local view = UI.dealInsight
    insightDrawn[view] = nil
    view.siteDemand, view.salesHistory, view.h, view.timing, view.site = nil, nil, nil, nil, nil
    view.points = {}
end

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
            view.over, view.asked = nil, nil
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
    local title = U.linkTitle(rawName) or rawName or o.key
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
    view.fitRange()
    view.emptyText = not display and L("No prices in this range yet.") or nil
    -- A bid, spending limit or crafting cost is not a resale target. Only
    -- use an explicit sale price or the item's usual market price.
    local perDay, sale, at = o.perDay, o.sale, o.sellPrice
    if not o.vendor and not perDay and o.key and h and not imported then
        local price = o.sellPrice or F.Market.usual(h)
        if U.finite(price) and price > 0 then
            sale = F.Deals.rateOf(o.key, h, price, now, o.qty)
            if sale.known then
                perDay, at = sale.perDay, price
            end
        end
    end
    if not o.vendor and sale and sale.siteAt then
        view.siteDemand = sale
        local tint = sale.stale and UI.theme.rgb.dim or UI.theme.rgb.amber
        value:SetTextColor(tint[1], tint[2], tint[3])
    end
    UI.insightFacts(view, h, now, o.qty, perDay, o.vendor, points, UI.rateSource(sale, true), at)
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
        source = preview and L("Preview • market") or L("Market reference"),
    }, h, now)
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
    local source = preview and "Preview • market" or "Market reference"
    if not known then
        source = d.mode == "vendor" and (preview and "Preview • vendor price" or "Vendor price")
            or (preview and "Preview • sell price" or "Suggested sell price")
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
