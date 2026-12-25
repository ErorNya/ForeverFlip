-- ForeverFlip v3.5.0-beta.1 (UI/UIDeals.lua), adapted for the current engine.
ForeverFlip.classicWindow(function()
    -- ForeverFlip window: Deals, Shopping list, Bids and My bids pages.
    -- Moved from UI.lua as it was and loaded after it (ForeverFlip.toc); locals of the
    -- earlier UI files come through UI.shared.
    local UI = ForeverFlip.UI
    local S = UI.shared
    local setRowText = UI.common.setRowText
    local setRowIcon, showRow = UI.common.setRowIcon, UI.common.showRow
    local F = S.F
    local U = S.U
    local L = S.L
    local text = S.text
    local button = S.button
    local editbox = S.editbox
    local hint = S.hint
    local icon = S.icon
    local nameOf = S.nameOf
    local table_ = S.table_
    local dropSelection = S.dropSelection
    local footer = S.footer
    local pageTable = S.pageTable

    -- Deals page -------------------------------------------------------------------------------------
    local DEAL_ROWS = 13

    function UI.createDeals(p)
        UI.filter, UI.dealPage = "all", 1
        UI.dealSort, UI.dealDescending = 5, true
        local list = CreateFrame("Frame", nil, p)
        list:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
        list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 120)
        -- The columns every deal shares. A vendor deal is sure money and is read on its own figures:
        -- Qty and Cost are the whole offer on the shelf (an offer too dear to buy is still shown), Buy
        -- at and Sells at are prices of one unit, and Profit is what the deal brings once it is sold.
        local DEAL_COLUMNS = {
            { "Name" },
            { "Qty", 50 },
            { "Avg each", 80 },
            { "Sells at", 80 },
            { "Profit", 80 },
            { "Est./day", 66 },
            { "Sure", 60 },
            { "Status", 92, "LEFT" },
        }
        -- To vendor: the same figures without the resale ones (a vendor deal has no Est./day and no
        -- Sure, it is paid at once) and with Cost, the money the whole lot asks for.
        local VENDOR_COLUMNS = {
            { "Name" },
            { "Qty", 50 },
            { "Avg each", 80 },
            { "Sells at", 80 },
            { "Cost", 86 },
            { "Profit/unit", 86 },
            { "Status", 92, "LEFT" },
        }
        -- A column click sorts by that column, a second click on the same one reverses it. Names start A
        -- to Z; the figures that mean "the bigger the better" start with the largest (Profit, Est./day
        -- and Sure on the general page; Cost and Profit on the vendor page). Status starts with the
        -- actionable deals (its own order, see sortValue). The two layouts number their columns
        -- differently (the vendor page has Cost where the other has Est./day and Sure), so the filter is
        -- remembered with the index.
        local BIG_FIRST = { all = { 5, 6, 7 }, vendor = { 5, 6 } }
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
        UI.dealTable = table_(list, DEAL_COLUMNS, DEAL_ROWS, function(row)
            local info = rawget(row, "ffInfo") -- a row of another page opens it
            if info then
                UI.common.openInfo(info)
                return
            end
            UI.selectDeal(row.key, true)
        end, onSort)
        UI.dealTables.all = UI.dealTable
        UI.common.poolRows(UI.dealTable)
        UI.vendorTable = table_(list, VENDOR_COLUMNS, DEAL_ROWS, function(row)
            UI.selectDeal(row.key, true)
        end, onSort)
        UI.dealTables.vendor = UI.vendorTable
        UI.common.poolRows(UI.vendorTable)
        -- Which table is on screen for the chosen filter.
        function UI.dealView()
            return UI.filter == "vendor" and UI.vendorTable or UI.dealTable
        end
        -- Moving between the tables: the one in view shows, the other hides.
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
                    GameTooltip:Show()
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
        headerTip(
            UI.dealTable.headers[5],
            "Profit",
            "What the deal earns once every unit sells at its Sells at price, after the cut and the deposits. Sorting by it puts the largest profit first; to weigh it by the chance of a sale, sort by Sure. The line under the table adds the expected sum."
        )
        headerTip(
            UI.dealTable.headers[6],
            "Est./day",
            "Units bought per day at 85% of the Sells at price or more, not a sale probability. Counted from lots seen bought between full scans: a lot that got smaller is a sure sale; a lot that vanished whole counts only when the next scan shows its seller did not post the item again. Expired/cancelled lots, reposts at any price, your own purchases and one-off sweeps (above three times the usual scan pair) are left out.\n\nThe site's count stands until your own scans have watched the item for longer; without it two usable full scans are required. Zero means none was bought; '-' means unknown. Orange: only whole lots were seen, no lot bought in part. Vendor deals need no auction-house resale.\n\nGrey estimates use data older than 3 hours. Checking a current price does not refresh sale history. Short observations are smoothed: one unit bought in 15 minutes counts as about 5-6 a day, not 96."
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
        -- The deals scroll like every table (the scrollbar on the right); the line below counts them.
        UI.pageText = text(p, "GameFontHighlightSmall")
        UI.pageText:SetPoint("BOTTOMLEFT", list, "BOTTOMLEFT", 8, -20)
        if UI.pageText.SetWordWrap then
            UI.pageText:SetWordWrap(false)
        end
        -- Over the line, for the whole of it on hover once UI.fitPageText has cut it.
        UI.pageHover = CreateFrame("Frame", nil, p)
        UI.pageHover:SetAllPoints(UI.pageText)
        UI.pageHover:EnableMouse(true)
        UI.pageHover:SetScript("OnEnter", function(self)
            if GameTooltip and UI.pageCut then
                GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
                GameTooltip:SetText(UI.pageCut, 1, 1, 1, 1, true)
                GameTooltip:Show()
            end
        end)
        UI.pageHover:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)

        local bar = footer(p, 92, "GameFontHighlightSmall")
        UI.dealBar = bar
        -- Selected deal details can be longer than the footer. Use the shared scrolling
        -- text block so every line remains reachable.
        UI.dealBox = UI.scrollText(bar, 4, 6, 26)
        UI.dealText = UI.dealBox.text
        UI.cancelButton = button(bar, "Cancel", 96, function()
            F.Trade.cancel()
        end)
        UI.cancelButton:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -6, 4)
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
        UI.buyButton = button(bar, "Buy", 170, buyClick)
        UI.buyButton:SetMotionScriptsWhileDisabled(true)
        UI.buyButton:SetScript("OnEnter", function(self)
            UI.buyHoverKey = UI.selected
            if UI.selected then
                F.Trade.prepareBuy(UI.selected)
                UI.common.awaitCheck(UI.selected)
            end
            F.Engine.changed()
            UI.refresh()
            -- Approve once on a To vendor or Disenchant review: which limits hold it back.
            local lead = UI.selected and F.Deals.review(UI.selected, UI.filter)
            if lead and UI.common.canApprove(lead) then
                UI.common.approveTip(self, lead)
            end
        end)
        local function leaveBuy()
            UI.buyHoverKey = nil
            F.Engine.changed()
            if GameTooltip and GameTooltip:IsOwned(UI.buyButton) then
                GameTooltip:Hide()
            end
        end

        UI.buyButton:SetScript("OnLeave", leaveBuy)
        UI.buyButton:SetScript("OnHide", leaveBuy)
        UI.buyButton:SetPoint("RIGHT", UI.cancelButton, "LEFT", -4, 0)
        UI.checkButton = button(bar, "Check price", 116, function()
            if UI.selected then
                F.Engine.message = nil -- the status shows this check, not an older message
                F.Deals.verify(UI.selected)
                UI.common.awaitCheck(UI.selected)
                F.Engine.changed()
                UI.refresh()
            end
        end)
        UI.checkButton:SetPoint("RIGHT", UI.buyButton, "LEFT", -4, 0)
        UI.ignoreButton = button(bar, "Ignore item", 100, function()
            local d = UI.selected and (F.Deals.forPurchase(UI.selected) or F.Deals.review(UI.selected, UI.filter))
            if d then
                F.Shopping.block(d.key, U.linkName(d.link) or d.key)
                dropSelection()
                UI.refresh()
            end
        end)
        UI.ignoreButton:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 6, 4)
        UI.dealSearch = UI.common.dealSearchBox(bar, 130)
        UI.dealSearch:SetPoint("LEFT", UI.ignoreButton, "RIGHT", 14, 0)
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
        -- On the line above the footer, at the right of "Deals: N": the footer row has no room left.
        UI.runButton:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", -6, 3)
        UI.runStop = button(bar, "Stop", 70, function()
            F.Trade.runStop()
            UI.refresh()
        end)
        UI.runStop:SetPoint("RIGHT", UI.runButton, "LEFT", -4, 0)
        UI.createMedianControls(bar)
    end

    -- The count and totals under the table share their line with Buy first and Stop on To vendor: a
    -- long total ("..., expected 33s") ran under them. The line ends before the leftmost one shown;
    -- what does not fit is cut with "..." and shown whole on hover. Without positions (before the
    -- first layout) the line keeps its own width.
    UI.PAGE_TEXT_GAP = 12
    function UI.fitPageText()
        local fs = UI.pageText
        local left = fs.GetLeft and fs:GetLeft()
        local stop
        for _, w in ipairs({ UI.runStop, UI.runButton }) do
            local x = w and w:IsShown() and w.GetLeft and w:GetLeft()
            if x and (not stop or x < stop) then
                stop = x
            end
        end
        local room = left and stop and stop - left - UI.PAGE_TEXT_GAP
        fs:SetWidth(0)
        local need = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
        if room and room > 0 and need and need > room then
            fs:SetWidth(room)
            UI.pageCut = fs:GetText()
        else
            UI.pageCut = nil
        end
    end

    -- Deals -> Market reset. The strategy's money limits, on the line above the footer: gold an
    -- item may take, gold a day, and what one reset may take (0 in either of the last two turns it
    -- off). The ordinary limits (one deal, one item, a visit) still apply. The boxes read and show
    -- the unit chosen for the field in Settings, Buying.
    UI.MEDIAN_FIELDS = {
        { "medianItemGold", "Per item", "What one item may take in this strategy" },
        { "medianDayGold", "Per day", "What this strategy may spend in a day. 0 turns it off" },
        { "medianShare", "Per reset", "What one reset may take of the gold you have left. 0 turns it off" },
    }

    local function showMedianField(box)
        local key, s = box.field[1], F.db.settings
        box:SetText(F.Rules.show(key, F.Rules.unit(s, key), tonumber(s[key]) or 0))
    end

    local function saveMedianField(box)
        local key, s = box.field[1], F.db.settings
        local unit = F.Rules.unit(s, key)
        local value = F.Rules.read(key, unit, box:GetText())
        if value and value ~= s[key] then
            local priced, vendor = F.Rules.apply(s, { [key] = value }, { [key] = unit })
            if priced then
                F.Scan.onSettings(not vendor, true)
            end
            F.Engine.changed()
        end
        showMedianField(box)
    end

    function UI.createMedianControls(bar)
        UI.medianWidgets, UI.medianBoxes = {}, {}
        local right = bar
        local anchor = "TOPRIGHT"
        for i = #UI.MEDIAN_FIELDS, 1, -1 do
            local f = UI.MEDIAN_FIELDS[i]
            local e = editbox(bar, i == 3 and 44 or 58)
            e:SetJustifyH("RIGHT")
            e.field = f
            if anchor == "TOPRIGHT" then
                e:SetPoint("BOTTOMRIGHT", right, "TOPRIGHT", -8, 3)
            else
                e:SetPoint("RIGHT", right, "LEFT", -10, 0)
            end
            e:SetScript("OnEnterPressed", function(self)
                saveMedianField(self)
                self:ClearFocus()
                UI.refresh()
            end)
            e:SetScript("OnEditFocusLost", function(self)
                saveMedianField(self)
            end)
            hint(e, f[2], f[3])
            local label = text(bar, "GameFontNormalSmall")
            label:SetPoint("RIGHT", e, "LEFT", -6, 0)
            label:SetText(L(f[2]))
            UI.medianBoxes[i] = e
            UI.medianWidgets[#UI.medianWidgets + 1] = e
            UI.medianWidgets[#UI.medianWidgets + 1] = label
            right, anchor = label, "LEFT"
        end
    end

    -- Shows the Market reset limits on their page and fills the boxes (not while one is typed in). The
    -- page has no switch: 0 in "Per reset" or "Per day" turns it off (Deals.medianOff).
    function UI.refreshMedianControls(shown)
        for _, w in ipairs(UI.medianWidgets or {}) do
            w:SetShown(shown)
        end
        if not shown then
            return
        end
        for _, e in ipairs(UI.medianBoxes) do
            if not (e.HasFocus and e:HasFocus()) then
                showMedianField(e)
            end
        end
    end

    -- The Buy first button: what the next click does, and how many deals are left.
    function UI.refreshRun()
        local shown = UI.filter == "vendor"
        UI.runButton:SetShown(shown)
        UI.runStop:SetShown(shown and F.Trade.run ~= nil)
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

    local function dealStatus(d)
        if d.review then
            return UI.C.warn .. L("Review only") .. "|r"
        end
        local now = F.Engine.clock()
        F.Deals.fitWallet(d)
        -- A vendor deal is listed as the whole offer even when no part of it fits the purse: the status
        -- says what the click does (Buy then takes the part the money covers, as many units as it buys).
        if d.mode == "vendor" and d.short then
            return UI.C.bad .. L("cannot afford it yet") .. "|r"
        end
        if d.cost > F.Engine.wallet() then
            return UI.C.bad .. L("not enough money") .. "|r"
        end
        if d.over then
            return UI.C.bad .. L("over limits") .. "|r"
        end
        -- A check of the last D.FRESH seconds holds: "ready" stays while the background (sniper,
        -- auto check) checks the deal again. A check the player asked for is shown as such.
        local fresh = d.verified and now - d.verified <= F.Deals.FRESH
        if fresh then
            F.Engine.wakeAt(math.floor(d.verified + F.Deals.FRESH) + 1)
        elseif not d.verified and d.found and now - d.found <= 1200 then
            F.Engine.wakeAt(math.floor(d.found + 1200) + 1)
        end
        local asked = F.Deals.queued[d.key] or F.Deals.search and F.Deals.search.key == d.key and F.Deals.search
        if asked and (asked.source == "manual" or asked.source == nil) then
            fresh = false
        end
        if F.Deals.search and F.Deals.search.key == d.key and not fresh then
            return UI.C.gold .. L("checking...") .. "|r"
        end
        if F.Deals.pending(d.key) and not fresh then
            return UI.C.gold .. L("queued") .. "|r"
        end
        if fresh then
            return UI.C.good .. L("ready") .. "|r"
        end
        if d.verified then
            return UI.C.dim .. L("check again") .. "|r"
        end
        if now - (d.found or now) > 1200 then
            return UI.C.dim .. L("old scan") .. "|r"
        end
        if d.quick then
            return UI.C.dim .. L("from quick scan") .. "|r"
        end
        if d.missed then
            return UI.C.warn .. L("less proven") .. "|r"
        end
        if d.weak then
            return UI.C.warn .. L("few sales data") .. "|r"
        end
        return UI.C.dim .. L("from scan") .. "|r"
    end

    -- Return on the money and, for resale, how long the bought units take to sell at the estimate.
    -- The second line of a deal UI.dealDetail does not lay out itself (shopping list, disenchant).
    local function dealOutlook(d)
        local roi = d.cost > 0 and d.profit / d.cost or 0
        if d.mode == "shop" and d.resell then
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

    local unitCost, unitExit = UI.common.unitCost, UI.common.unitExit
    local averageCell, sellsAtCell = UI.common.averageCell, UI.common.sellsAtCell

    -- Sure (Deals.sure) as a percentage: green from 70%, yellow from 40%, red below.
    function UI.sureText(sure)
        if not U.finite(sure) then
            return "-"
        end
        local pct = UI.pct(sure)
        local color = sure >= 0.7 and UI.C.good or sure >= 0.4 and UI.C.gold or UI.C.bad
        return color .. pct .. "%|r"
    end

    function UI.sureEstimateText(sure)
        if not U.finite(sure) then
            return "-"
        end
        local pct = UI.pct(sure)
        local color = sure >= 0.7 and UI.C.good or sure >= 0.4 and UI.C.gold or UI.C.bad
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
            return "-"
        end
        return v < 0.05 and "0" or string.format("%.1f", v)
    end

    function UI.dailyCell(perDay, sale, approximate)
        if sale and sale.siteAt then
            return UI.perDayText(perDay, nil, sale)
        end
        return perDay and string.format(approximate and "~%.1f" or "%.1f", perDay) or "-"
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
            return "-"
        end
        return string.format(L("Sure %d%%"), UI.pct(sure))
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
                "|cffffd100Sure|r %s: chance real buyers take %d at this price in %d h (%d bought at 85%% of it or more in %.1f h watched; %d%% real buyers)."
            ),
            UI.sureText(sure),
            d.qty,
            math.floor(parts.selling + 0.5),
            math.floor(parts.units + 0.5),
            parts.hours,
            UI.pct(parts.real)
        )
        local extra = {}
        if parts.units <= 0 then
            extra[#extra + 1] =
                string.format(L("at most %d%% until a purchase is seen at this price"), UI.pct(parts.top))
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
            return "-"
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

    local function gold(s)
        return UI.C.gold .. L(s) .. "|r"
    end

    -- The selected deal under the table, one subject per line, each line led by its subject:
    --   Buy / Sell / Profit   what it costs, where it goes, what it brings
    --   Demand                buyers a day at the price, how long the units take, how old the data is
    --   Seen                  the purchases the demand rests on
    --   Sure                  how sure the resale is to pay back (UI.sureSentence)
    -- What a resale is worth on average (Market.expectedProfit: the sale and what unsold stock is
    -- still worth, each by its chance) and the return a day on the money it ties up until its
    -- units sell at `perDay` (Market.dayReturn). nil without a Sure.
    function UI.expectedLine(d, perDay)
        if not U.finite(d.ev) or not U.finite(d.profit) then
            return nil
        end
        local line = string.format(
            L("%s %s on average, counting the chance it does not sell"),
            gold("Expected"),
            UI.signed(math.floor(d.ev + 0.5))
        )
        local daily, days = F.Market.dayReturn(d.ev, d.cost, d.qty, perDay)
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
    function UI.medianDetail(d, roi, each)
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
        lines[#lines + 1] = UI.expectedLine(d, d.perDay)
        local risk = gold("Risk") .. " " .. UI.sureLimitsText(d.sure)
        if not U.finite(d.sure) then
            local other = F.Deals.siblingEstimate(d.key, F.Engine.clock())
            if other then
                risk = gold("Risk")
                    .. " "
                    .. string.format(
                        other.peers and L("about Sure %s, Est./day %.1f from %d gear items of about this price")
                            or L("about Sure %s, Est./day %.1f from %d other endings of the item"),
                        U.finite(other.sure) and (UI.pct(other.sure) .. "%") or "-",
                        other.perDay,
                        other.n
                    )
            end
        end
        -- Without scan pairs of the player's own the site's sales judged the reset (M.evaluateMedian).
        local limits = UI.estimateLimits(d.siteSales and d or d.quality)
        if limits then
            risk = risk .. "  •  " .. limits
        end
        lines[#lines + 1] = risk
        if d.siteSales then
            lines[#lines + 1] = UI.C.dim .. UI.siteDemandNote() .. "|r"
        elseif d.quality then
            lines[#lines + 1] = UI.C.dim .. UI.sampleLine(d.quality) .. "|r"
        end
        if d.missed then
            lines[#lines + 1] = UI.C.warn .. UI.common.missedLine(d) .. "|r"
        elseif d.weak then
            lines[#lines + 1] = UI.C.warn
                .. L(
                    "Few sales data: the item's sales are not measured reliably yet (two scan pairs and enough hours). Reset only when every lot under the price is at most a day of sales."
                )
                .. "|r"
        end
        lines[#lines + 1] = string.format(
            L(
                "Market reset: every lot under the usual price is bought (%d lots, the cheapest up to %s), so your relist is the cheapest left. All or nothing, within Settings > Deal checks. Others can list under you later: the risk is the range above."
            ),
            d.lots and #d.lots or 0,
            U.money(d.maxUnit or d.exit or 0)
        )
        return lines
    end

    function UI.dealDetail(d, estimate, h, now)
        if d.review then
            return UI.common.reviewDetail(d, estimate, h, now)
        end
        local roi = d.cost > 0 and UI.pct(d.profit / d.cost) or 0
        local each = math.floor(d.cost / math.max(1, d.qty) + 0.5)
        if d.strategy == "median" then
            return UI.medianDetail(d, roi, each)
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
                lines[#lines + 1] =
                    L("A merchant has refused this item before: check that it can be sold before buying.")
            end
            lines[#lines + 1] = UI.common.testBuyNote(d)
            if d.kind ~= "commodity" then
                lines[#lines + 1] = L("Items are bought one auction per click; the next lot is checked ahead.")
            end
            return lines
        end
        if d.mode == "disenchant" then
            local lines = { dealSentence(d) }
            lines[#lines + 1] = dealOutlook(d)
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

    function UI.refreshDeals()
        local now = F.Engine.clock()
        local history = F.Data.market(F.db, F.Engine.scope()).history
        local estimate, score = UI.common.dealReaders(history, now)
        local counts = {}
        local list = UI.dealsForView(UI.filter, score, false, counts)
        UI.showDealTable()
        local view = UI.dealView()
        local vendor = view == UI.vendorTable
        list = UI.common.orderDeals(list, view, vendor, now, estimate, score)
        local selectedDeal = UI.selected
            and (F.Deals.forPurchase(UI.selected) or F.Deals.review(UI.selected, UI.filter))
        UI.common.watchCheck(selectedDeal)
        if UI.selected and not selectedDeal then
            dropSelection()
        end
        local shown = view.window(list)
        for i, r in ipairs(view.rows) do
            local d = shown[i]
            local info = d and d.info and d or nil
            r.ffInfo = info
            if info then
                UI.common.paintInfo(r, d, now, estimate)
            elseif d then
                r.key, r.link = d.key, d.link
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
                    UI.common.priceCell(r.cols[4], o.cost or 0)
                    -- One unit, the difference of the two price columns; the line under the table adds
                    -- up the whole offers.
                    setRowText(r.cols[5], U.money(unitExit(d) - unitCost(o)))
                    setRowText(r.cols[6], dealStatus(d))
                else
                    setRowText(r.cols[1], d.qty)
                    averageCell(r.cols[2], d)
                    sellsAtCell(r.cols[3], d, history)
                    setRowText(r.cols[4], U.money(d.profit))
                    setRowText(r.cols[5], estimateText(d, estimate(d), history[d.key], d.exit, now))
                    setRowText(r.cols[6], UI.dealSureText(d, now, score))
                    setRowText(r.cols[7], dealStatus(d))
                end
                showRow(r, true, d.key == UI.selected)
            else
                r.key, r.link = nil, nil
                showRow(r, false)
            end
        end
        -- The totals: the vendor page counts the whole offers on the shelf (what is on offer, not only
        -- what the purse covers), every other page the deals as its rows buy them.
        local summary = UI.dealTotals(list, now, vendor, score)
        UI.onlyReviews = summary.qualified == 0 and #list > summary.infos
        local cost, profit, expected = summary.cost, summary.profit, summary.positiveExpected
        local totals = ""
        if summary.qualified > 0 then
            totals = L("  •  ") .. string.format(L("all: cost %s, profit %s"), U.money(cost), U.money(profit))
            if not vendor and summary.known > 0 and math.floor(expected) < profit then
                totals = totals .. string.format(L(", expected %s"), U.money(math.floor(expected + 0.5)))
            end
        end
        UI.pageText:SetText(string.format(L("Deals: %d"), summary.qualified) .. totals)
        local empty = view.empty
        local why = #list == 0 and UI.filter == "all" and UI.common.allEmptyText(now, counts.hidden)
        if #list == 0 then
            if UI.common.dealFilter() then
                empty:SetText(L("No deal on this page passes your filter."))
            elseif why then
                empty:SetText(why)
            elseif UI.filter == "disenchant" and (not F.Scan.busy() or F.Disenchant.status(true)) then
                empty:SetText(UI.noDisenchantText())
            elseif UI.filter == "median" and F.Deals.medianOff() then
                empty:SetText(UI.noMedianText())
            elseif F.Scan.busy() then
                empty:SetText(L("The full scan is being processed. Deals appear when it ends."))
            elseif not F.Scan.last then
                empty:SetText(
                    L(
                        "Press Full scan. The addon reads every auction of the house (once per 15 minutes) and lists:\n- lots cheaper than a vendor pays for them (no risk);\n- lots far below the next seller of an item that really sells (resale)."
                    )
                )
            elseif UI.filter == "median" then
                empty:SetText(UI.noMedianText(F.Scan.last.stats))
            elseif UI.filter == "flip" then
                empty:SetText(UI.noResaleText(F.Scan.last.stats))
            else
                empty:SetText(
                    L(
                        "No lot below the vendor price within your limits right now. Vendor prices load during the first minutes after a scan; deals appear here as soon as they are found."
                    )
                )
            end
            empty:Show()
        else
            empty:Hide()
        end
        local d = selectedDeal
        local op = F.Trade.op
        if
            op
            and op.dealSelection
            and (op.state == "quote" or op.state == "quoted")
            and not F.Trade.matchesQuote(UI.selected)
        then
            F.Trade.cancel()
            op = F.Trade.op
        end
        if d then
            local lines = UI.dealDetail(d, estimate(d), history[d.key], now)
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
            UI.dealBox.card = function()
                return UI.common.detailTip(d, estimate(d), history[d.key], now)
            end
            UI.dealBox.set(lines, d.key)
        else
            UI.dealBox.card = nil
            UI.dealBox.set({
                L("Select a deal. Its price is checked on the auction house before you can buy."),
                UI.filter == "all" and UI.common.hiddenNote(counts.hidden) or nil,
            }, "")
        end
        UI.checkButton:SetEnabled(
            d ~= nil and not F.Deals.pending(d.key) and not F.Trade.busy() and not F.Scan.blocking()
        )
        UI.ignoreButton:SetEnabled(d ~= nil)
        UI.refreshMedianControls(false)
        UI.refreshRun()
        UI.fitPageText()
        UI.confirmButton:SetEnabled(op ~= nil and op.state == "quoted" and F.Trade.matchesQuote(UI.selected))
        UI.cancelButton:SetEnabled(op ~= nil and (op.state == "quote" or op.state == "quoted"))
        local caption, ready = UI.buyState(d, UI.onlyReviews)
        UI.buyButton:SetText(caption)
        UI.buyButton:SetEnabled(ready)
    end

    -- Shopping list page -------------------------------------------------------------------------------
    -- Laid out as the Modern page: what concerns the whole list stands over it (Add item, Import,
    -- Export, Remove all), what concerns the selected item under it. Between the two, one panel tells
    -- about the item or holds its plan. Hidden items have a page of their own with its own columns.
    local SHOP_ROWS, SHOP_TOP, SHOP_BOTTOM = 13, 28, 118

    -- The plan of the selected item, in the panel's place while it is open.
    local function createPlanner(p)
        local f = CreateFrame("Frame", nil, p)
        f:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 30)
        f:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 30)
        f:SetHeight(SHOP_BOTTOM - 34)
        f:Hide()
        UI.shopPlanner = f
        f.title = text(f, "GameFontNormal")
        f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -4)
        f.title:SetPoint("RIGHT", f, "RIGHT", -8, 0)
        f.title:SetJustifyH("LEFT")
        f.title:SetWordWrap(false)
        local function label(caption, anchor, gap)
            local fs = text(f, "GameFontHighlightSmall")
            fs:SetText(L(caption))
            fs:SetPoint("LEFT", anchor, "RIGHT", gap or 6, 0)
            return fs
        end
        local function box(anchor, width, digits)
            local e = editbox(f, width)
            e:SetPoint("LEFT", anchor, "RIGHT", 10, 0)
            if digits then
                e:SetNumeric(true)
                e:SetMaxLetters(digits)
            end
            return e
        end
        local function start(caption, y)
            local fs = text(f, "GameFontHighlightSmall")
            fs:SetText(L(caption))
            fs:SetPoint("TOPLEFT", f, "TOPLEFT", 8, y)
            return fs
        end
        f.from = box(start("Buy between", -28), 30, 2)
        f.to = box(label("and", f.from), 30, 2)
        f.budget = box(label("Budget for the item", label("h, your computer's time", f.to), 16), 80)
        f.perDay = box(start("Buys a day", -54), 34, 3)
        f.best = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
        f.best:SetSize(22, 22)
        f.best:SetPoint("LEFT", f.perDay, "RIGHT", 14, 0)
        UI.skin("check", f.best)
        label("Only at its cheapest time of day", f.best, 2)
        function f.setBest(on)
            f.bestOn = on
            f.best:SetChecked(on)
        end
        f.best:SetScript("OnClick", function(self)
            f.bestOn = self:GetChecked() and true or false
        end)
        f.save = button(f, "Save plan", 92, function()
            UI.common.savePlan(f)
        end)
        f.save:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 6)
        f.clear = button(f, "No plan", 84, function()
            UI.common.dropPlan(f)
        end)
        f.clear:SetPoint("RIGHT", f.save, "LEFT", -6, 0)
        f.state = text(f, "GameFontHighlightSmall")
        f.state:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 8, 0)
        f.state:SetPoint("RIGHT", f.clear, "LEFT", -8, 0)
        f.state:SetJustifyH("LEFT")
        f.state:SetWordWrap(false)
    end

    function UI.createShop(p)
        UI.createItemPicker()
        local function area(top, bottom)
            local list = CreateFrame("Frame", nil, p)
            list:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -top)
            list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, bottom)
            return list
        end
        local list, hiddenList = area(SHOP_TOP, SHOP_BOTTOM), area(SHOP_TOP, SHOP_BOTTOM)
        UI.watchTable = table_(
            list,
            {
                { "Name" },
                { "Price range", 100 },
                { "Qty", 44 },
                { "Cheapest", 90, nil, "The cheapest lot seen today; - when the item was not scanned today." },
                { "Status", 106, "LEFT" },
                { "Vendor buy", 86, nil, "What a merchant charges per unit. A tilde marks an estimate." },
                { "Craft", 76, nil, "Estimated material cost per unit. Select the item to see its ingredients." },
            },
            SHOP_ROWS,
            function(row)
                UI.selectShopping(row.key)
            end
        )
        UI.hiddenTable = table_(
            hiddenList,
            { { "Name" }, { "From", 150, "LEFT" }, { "Cheapest", 100 }, { "Usual", 100 } },
            SHOP_ROWS,
            function(row)
                UI.shopSelected = UI.shopSelected ~= row.key and row.key or nil
                UI.refresh()
            end
        )
        UI.common.poolRows(UI.watchTable)
        UI.common.poolRows(UI.hiddenTable)
        UI.shopTable = UI.watchTable

        -- Over the list.
        UI.shopAddItem = button(p, "Add item", 120, UI.openItemPicker)
        UI.shopAddItem:SetPoint("TOPLEFT", p, "TOPLEFT", 4, -3)
        UI.shopRemoveAll = button(p, "Remove all", 100, function()
            local count = #F.Shopping.keys()
            if count == 0 or not StaticPopupDialogs or not StaticPopup_Show then
                return
            end
            StaticPopupDialogs.FOREVERFLIP_SHOP_CLEAR = {
                text = string.format(L("Remove all %d items from the shopping list?"), count),
                button1 = L("Remove all"),
                button2 = L("Cancel"),
                OnAccept = function()
                    F.Shopping.removeAll()
                    UI.shopSelected = nil
                    F.Engine.notify("saved")
                    UI.refresh()
                end,
                timeout = 0,
                whileDead = true,
                hideOnEscape = true,
            }
            StaticPopup_Show("FOREVERFLIP_SHOP_CLEAR")
        end)
        UI.shopRemoveAll:SetPoint("TOPRIGHT", p, "TOPRIGHT", -4, -3)
        UI.shopExport = button(p, "Export", 80, function()
            UI.showText(L("Shopping list as text: press Ctrl+C to copy."), F.Shopping.export())
        end)
        UI.shopExport:SetPoint("RIGHT", UI.shopRemoveAll, "LEFT", -6, 0)
        UI.shopImport = button(p, "Import", 80, function()
            UI.showText(L("Paste a shopping list (Ctrl+V), then press Import."), "", function(value)
                local taken, skipped = F.Shopping.import(value)
                F.Engine.notify(string.format(L("%d items added, %d left out (no item ID or price)."), taken, skipped))
                return taken > 0
            end)
        end)
        UI.shopImport:SetPoint("RIGHT", UI.shopExport, "LEFT", -6, 0)

        -- Under it: the panel of the selected item, then its buttons.
        local bar = footer(p, SHOP_BOTTOM - 4)
        UI.shopBar = bar
        bar.text:SetFontObject("GameFontNormal")
        bar.text:SetWordWrap(false)
        bar.text:SetJustifyH("LEFT")
        local function line(anchor, words)
            local fs = text(bar, "GameFontHighlightSmall")
            fs:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -5)
            fs:SetPoint("RIGHT", bar, "RIGHT", -8, 0)
            fs:SetJustifyH("LEFT")
            fs:SetWordWrap(words or false)
            return fs
        end
        bar.summary = line(bar.text)
        bar.detail = line(bar.summary, true)
        if bar.detail.SetMaxLines then
            bar.detail:SetMaxLines(2)
        end
        createPlanner(p)
        UI.common.shoppingButtons(bar)
        UI.shopIgnore = button(bar, "Hide item", 108, function()
            local key = UI.shopSelected
            local e = key and F.Shopping.saved(key)
            if e then
                F.Shopping.remove(key)
                F.Shopping.block(key, e.name or nameOf(key), e)
                UI.shopSelected = nil
                F.Engine.notify("saved")
                UI.refresh()
            end
        end)
        UI.shopEdit = button(bar, "Edit", 70, function()
            UI.common.editShopping(UI.shopSelected)
        end)
        UI.shopPlanButton = button(bar, "Plan", 70, function()
            UI.shopPlanOpen = not UI.shopPlanOpen and UI.shopSelected ~= nil or nil
            UI.refresh()
        end)
        UI.shopRemove = button(bar, "Remove", 84, function()
            if UI.shopSelected and F.Shopping.saved(UI.shopSelected) then
                F.Shopping.remove(UI.shopSelected)
                UI.shopSelected = nil
                UI.refresh()
            end
        end)
        UI.shopShow = button(bar, "Show again", 130, function()
            if UI.shopSelected and F.Shopping.blocked(UI.shopSelected) then
                local key = UI.shopSelected
                F.Shopping.unblock(key, true)
                F.Deals.verify(key)
                UI.shopSelected = nil
                UI.refresh()
            end
        end)
        UI.shopEdit:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 4, 4)
        UI.shopPlanButton:SetPoint("LEFT", UI.shopEdit, "RIGHT", 6, 0)
        UI.shopIgnore:SetPoint("LEFT", UI.shopPlanButton, "RIGHT", 6, 0)
        UI.shopRemove:SetPoint("LEFT", UI.shopIgnore, "RIGHT", 6, 0)
        UI.shopShow:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -4, 4)
        UI.shopBuy:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -4, 4)
        UI.shopCheck:SetPoint("RIGHT", UI.shopBuy, "LEFT", -6, 0)
        UI.shopCancel:SetPoint("RIGHT", UI.shopBuy, "LEFT", -6, 0)
        -- Beside the recipe it buys the parts of.
        UI.shopIngredients:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -4, -4)
        UI.tip(UI.shopEdit, "Edit", "Change the highest price and the quantity of this item.", "ANCHOR_TOP")
        UI.tip(
            UI.shopPlanButton,
            "Plan",
            "Limits when this item is bought: certain hours, its cheapest time of day, a budget or a number of buys a day. Outside the plan it is not offered.",
            "ANCHOR_TOP"
        )
        function bar.say(title, summary, detail)
            bar.text:SetText(title or "")
            bar.text:SetPoint("TOPRIGHT", bar, "TOPRIGHT", UI.shopIngredients:IsShown() and -144 or -8, -6)
            bar.summary:SetText(summary or "")
            bar.detail:SetText(detail or "")
        end
        F.Compat.onInsertLink(function(link)
            for _, box in ipairs({ UI.shopItem, UI.hiddenItem }) do
                if box.HasFocus and box:HasFocus() then
                    box:SetText(link)
                    return
                end
            end
        end)
        UI.shopLists = { [UI.watchTable] = list, [UI.hiddenTable] = hiddenList }
    end

    -- What the panel says of the selected item: its limits and its plan, over the offer and the sources
    -- UI.refreshShoppingActions gives.
    function UI.common.shoppingTitle(key, e)
        local max = F.Shopping.maxOf(e, key)
        local parts = { nameOf(key, nil, e.name) }
        parts[2] = string.format(L("%s up to %s"), e.qty or L("any"), max and max > 0 and U.money(max) or "-")
        parts[3] = UI.common.planNote(key)
        return table.concat(parts, "  ·  ")
    end

    function UI.refreshShop()
        local hidden = UI.shopHidden and true or false
        local active = hidden and UI.hiddenTable or UI.watchTable
        if UI.shopTable ~= active then
            UI.shopTable, active.offset = active, 0
        end
        for t, frame in pairs(UI.shopLists) do
            frame:SetShown(t == active)
        end
        local history = F.Data.market(F.db, F.Engine.scope()).history
        if not hidden and UI.shopSelected and not F.Shopping.saved(UI.shopSelected) then
            UI.shopSelected = nil
        end
        local rows = UI.common.shoppingRows(history)
        local selected = UI.shopSelected ~= nil
        local empty = UI.shopTable.empty
        empty:SetShown(#rows == 0)
        if #rows == 0 then
            empty:SetText(
                L(
                    hidden and "Nothing is hidden. Ignore item, here or on a deal, keeps an item out of every list."
                        or "Add an item and your maximum price per unit. Select its row to check auction prices, compare sources and buy."
                )
            )
        end
        UI.shopAddItem:SetText(L(hidden and "Hide item" or "Add item"))
        for _, b in ipairs({ UI.shopImport, UI.shopExport, UI.shopRemoveAll }) do
            b:SetShown(not hidden)
        end
        UI.shopExport:SetEnabled(#rows > 0)
        UI.shopRemoveAll:SetEnabled(#rows > 0)
        for _, b in ipairs({ UI.shopEdit, UI.shopPlanButton, UI.shopIgnore, UI.shopRemove }) do
            b:SetShown(not hidden)
            b:SetEnabled(selected)
        end
        UI.shopShow:SetShown(hidden)
        UI.shopShow:SetEnabled(selected)
        UI.common.fillPlan(UI.shopPlanner)
        local planning = UI.shopPlanner:IsShown()
        for _, fs in ipairs({ UI.shopBar.text, UI.shopBar.summary, UI.shopBar.detail }) do
            fs:SetShown(not planning)
        end
        if planning then
            UI.shopIngredients:Hide()
        elseif not selected then
            UI.shopBar.say(
                nil,
                hidden
                        and L("Hidden items never become deals.") .. " " .. L(
                            "Select one and press Show again to get it back."
                        )
                    or #rows > 0 and L("Select an item to check its price, change its limits or plan when to buy it.")
                    or ""
            )
        end
    end

    -- The window of Add item and Hide item. What it does is in UI/UIShopping.lua.
    function UI.createItemPicker()
        local WIDTH, ROWS, STEP = 460, 6, 30
        local w = CreateFrame("Frame", "ForeverFlipItemPicker", UIParent)
        w:SetSize(WIDTH, 390)
        w:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
        w:SetFrameStrata("DIALOG")
        w:EnableMouse(true)
        w:SetMovable(true)
        w:SetClampedToScreen(true)
        w:RegisterForDrag("LeftButton")
        w:SetScript("OnDragStart", w.StartMoving)
        w:SetScript("OnDragStop", w.StopMovingOrSizing)
        local bg = w:CreateTexture(nil, "BACKGROUND")
        bg:SetColorTexture(0.05, 0.05, 0.06, 0.95)
        bg:SetAllPoints()
        UI.skin("window", w, bg)
        UI.padWindow(w)
        if UISpecialFrames then
            table.insert(UISpecialFrames, "ForeverFlipItemPicker")
        end
        w:Hide()
        w.title = text(w, "GameFontNormal")
        w.title:SetPoint("TOPLEFT", w, "TOPLEFT", 14, -12)
        function w.setName(name)
            w.title:SetText(L(name))
        end
        w.close = button(w, "X", 24, function()
            w:Hide()
        end)
        w.close:SetPoint("TOPRIGHT", w, "TOPRIGHT", -6, -6)

        local label = text(w, "GameFontHighlightSmall")
        label:SetPoint("TOPLEFT", w, "TOPLEFT", 14, -42)
        label:SetText(L("Item (Shift-click a link or type a name)"))
        local function field()
            local e = editbox(w, 100)
            e:SetPoint("TOPLEFT", w, "TOPLEFT", 20, -58)
            e:SetPoint("RIGHT", w, "RIGHT", -14, 0)
            e:SetScript("OnTextChanged", function(self)
                if self.onEntryChanged then
                    self:onEntryChanged()
                end
            end)
            return e
        end
        UI.shopItem, UI.hiddenItem = field(), field()

        local list = CreateFrame("Frame", nil, w, "InsetFrameTemplate")
        list:SetPoint("TOPLEFT", w, "TOPLEFT", 12, -86)
        list:SetPoint("TOPRIGHT", w, "TOPRIGHT", -12, -86)
        list:SetHeight(ROWS * STEP + 8)
        w.list, list.rows = list, {}
        for i = 1, ROWS do
            local r = CreateFrame("Button", nil, list)
            r:SetHeight(STEP)
            r:SetPoint("TOPLEFT", list, "TOPLEFT", 4, -4 - (i - 1) * STEP)
            r:SetPoint("RIGHT", list, "RIGHT", -4, 0)
            r.selected = r:CreateTexture(nil, "BACKGROUND")
            r.selected:SetAtlas("auctionhouse-ui-row-select")
            r.selected:SetBlendMode("ADD")
            r.selected:SetAllPoints(r)
            local hover = r:CreateTexture(nil, "HIGHLIGHT")
            hover:SetAtlas("auctionhouse-ui-row-highlight")
            hover:SetBlendMode("ADD")
            hover:SetAllPoints(r)
            r.icon = r:CreateTexture(nil, "ARTWORK")
            r.icon:SetSize(22, 22)
            r.icon:SetPoint("LEFT", r, "LEFT", 6, 0)
            r.info = text(r, "GameFontHighlightSmall")
            r.info:SetPoint("RIGHT", r, "RIGHT", -8, 0)
            r.info:SetJustifyH("RIGHT")
            r.info:SetWordWrap(false)
            r.name = text(r, "GameFontHighlight")
            r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
            r.name:SetPoint("RIGHT", r.info, "LEFT", -8, 0)
            r.name:SetJustifyH("LEFT")
            r.name:SetWordWrap(false)
            r:SetScript("OnClick", function(self)
                if self.pick then
                    self.pick()
                end
            end)
            r.pick = false
            list.rows[i] = r
        end
        function list.fill(rows)
            for i, r in ipairs(list.rows) do
                local e = rows[i]
                r:SetShown(e ~= nil)
                r.pick = e and e.pick or false
                if e then
                    r.icon:SetTexture(e.icon)
                    r.name:SetText(e.name)
                    r.info:SetText(e.info)
                    r.selected:SetShown(e.picked and true or false)
                end
            end
        end
        w.empty = text(list, "GameFontHighlightSmall")
        w.empty:SetPoint("CENTER")
        w.empty:SetWidth(WIDTH - 60)

        -- Under the list: the chosen item with its prices, and the two limits asked for.
        local panel = CreateFrame("Frame", nil, w)
        panel:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, -6)
        panel:SetPoint("TOPRIGHT", list, "BOTTOMRIGHT", 0, -6)
        panel:SetHeight(48)
        w.entry = panel
        panel.icon = panel:CreateTexture(nil, "ARTWORK")
        panel.icon:SetSize(32, 32)
        panel.icon:SetPoint("LEFT", panel, "LEFT", 6, 0)
        panel.rim = CreateFrame("Frame", nil, panel)
        local function limit(caption, width, right)
            local e = editbox(panel, width)
            e:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -right, 4)
            e.label = text(panel, "GameFontNormalSmall")
            e.label:SetPoint("BOTTOMLEFT", e, "TOPLEFT", -4, 3)
            e.label:SetText(L(caption))
            return e
        end
        UI.shopQty, UI.shopMax = limit("Quantity", 56, 124), limit("Most per unit", 104, 4)
        UI.shopQty:SetText("1")
        UI.tip(
            UI.shopMax,
            "Most per unit",
            "The most you pay for one: a price (12g 50s) or a share of the usual price (80%)."
        )
        for name, y in pairs({ name = 8, info = -9 }) do
            local fs = text(panel, name == "name" and "GameFontHighlight" or "GameFontHighlightSmall")
            fs:SetPoint("LEFT", panel, "LEFT", 46, y)
            fs:SetPoint("RIGHT", panel, "RIGHT", -204, y)
            fs:SetJustifyH("LEFT")
            fs:SetWordWrap(false)
            UI.hoverOnly(fs)
            panel[name] = fs
        end
        panel.hint = text(panel, "GameFontHighlightSmall")
        panel.hint:SetPoint("CENTER")
        panel.hint:SetText(L("Choose an item to set its price and quantity."))

        w.status = text(w, "GameFontHighlightSmall")
        w.status:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 16, 40)
        w.status:SetPoint("RIGHT", w, "RIGHT", -16, 0)
        w.status:SetJustifyH("LEFT")
        w.status:SetWordWrap(false)
        w.foot = { buttons = function() end }
        w.prev = button(w, "<", 28, function()
            w.turn(-1)
        end)
        w.prev:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 12, 10)
        w.next = button(w, ">", 28, function()
            w.turn(1)
        end)
        w.next:SetPoint("LEFT", w.prev, "RIGHT", 4, 0)
        UI.shopAdd = button(w, "Add to list", 140, UI.common.pickerAdd)
        UI.shopAdd:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -12, 10)
        w.cancel = button(w, "Cancel", 100, function()
            w:Hide()
        end)
        w.cancel:SetPoint("RIGHT", UI.shopAdd, "LEFT", -6, 0)
        function w.resize(hidden)
            w:SetHeight(hidden and 336 or 390)
        end
        UI.common.pickerView(w)
        return w
    end

    -- Bids page ----------------------------------------------------------------------------------------
    local BID_ROWS = 15 -- 24 + 15 x 20 = 324 of the 336 px above the 96 px footer area (page 432)
    function UI.createBids(p)
        local bidTable, bidBar = pageTable(
            p,
            96,
            {
                { "Name" },
                { "Qty", 50 },
                { "Avg each", 80 },
                { "Sells at", 80 },
                { "Profit", 80 },
                { "Est./day", 66 },
                { "Sure", 60 },
                { "Status", 92, "LEFT" },
            },
            BID_ROWS,
            function(row)
                UI.bidSelected = row.key
                if row.key and not F.Bids.offer(row.key) then
                    F.Bids.check(row.key)
                end
                UI.refresh()
            end
        )
        UI.bidTable = bidTable
        UI.common.poolRows(UI.bidTable)
        local bar = bidBar
        UI.bidText = bar.text
        UI.bidButton = button(bar, "Place bid", 130, function()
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
        UI.bidButton:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -6, 4)
        UI.bidCheck = button(bar, "Check price", 120, function()
            if UI.bidSelected then
                F.Bids.check(UI.bidSelected)
            end
        end)
        UI.bidCheck:SetPoint("RIGHT", UI.bidButton, "LEFT", -4, 0)
    end

    local bidOf = UI.common.bidOf

    function UI.refreshBids()
        local now = F.Engine.clock()
        local list, figures = UI.common.bidRows(now)
        local empty = UI.bidTable.empty
        if #list == 0 then
            -- Why the page is empty: no scan yet, or the bid auctions of the last one have ended.
            local last = F.Scan.last
            local age = last and last.at and UI.age(last.at)
            if not age then
                empty:SetText(
                    L(
                        "Auctions with a bid that end soon (Settings > Deal checks) and whose next bid is well below the item's worth appear here after a full scan."
                    )
                )
            else
                empty:SetText(
                    string.format(
                        L(
                            "No bid is worth it now. The last full scan was %s: its auctions ending soon are over or were not worth a bid. A new full scan finds new ones."
                        ),
                        age
                    )
                )
            end
            empty:Show()
        else
            empty:Hide()
        end
        local open = F.Bids.open()
        local lines = {
            L(
                "Worth: the vendor price, or the usual auction price after the cut for an item that sells. Another player can still outbid you; the money then comes back by mail."
            ),
        }
        if #open > 0 then
            -- A bid placed in the game's own window may have no name yet (its item data not loaded).
            local latest = open[1].name or open[1].key and nameOf(open[1].key) or "?"
            lines[#lines + 1] =
                string.format(L("Your open bids: %d (latest: %s, %s)."), #open, latest, U.money(open[1].amount))
        end
        local selectedBid = UI.bidSelected and bidOf(UI.bidSelected)
        if selectedBid and figures[selectedBid] then
            lines[1] = UI.quoteText(figures[selectedBid])
        end
        UI.bidText:SetText(table.concat(lines, "\n"))
        local selected = UI.bidSelected
        UI.bidButton:SetEnabled(selected ~= nil and F.Bids.offer(selected) ~= nil)
        UI.bidCheck:SetEnabled(selected ~= nil and not F.Deals.pending(selected))
    end

    -- My bids page (Shopping list) -------------------------------------------------------------------
    -- Every bid of the player: leading, outbid (with the next bid the house takes), won or lost, and
    -- whether answering an outbid pays (F.Bids.mine, F.Bids.maxBid).
    local MY_BID_ROWS = 15 -- as the Bids page: 324 of 336 px
    function UI.createMyBids(p)
        local myBidTable, myBidBar = pageTable(
            p,
            136,
            {
                { "Name" },
                { "Qty", 50 },
                { "My bid", 80 },
                { "Next bid", 80 },
                { "Worth", 80 },
                { "Status", 70, "LEFT" },
                { "Advice", 110, "LEFT" },
            },
            MY_BID_ROWS,
            function(row)
                UI.myBidSelected = row.auctionID
                UI.refresh()
            end
        )
        UI.myBidTable = myBidTable
        UI.common.poolRows(UI.myBidTable)
        local bar = myBidBar
        UI.myBidText = bar.text
        local searchLabel = text(bar, "GameFontNormalSmall")
        -- Three rows: the search and the bid limit, the plan, then Refresh with the answers to a bid.
        -- The plan shared the bottom row with them and ran over Refresh and Bid again.
        searchLabel:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 8, 75)
        searchLabel:SetText(L("Search"))
        UI.myBidSearch = editbox(bar, 300)
        UI.myBidSearch:SetPoint("LEFT", searchLabel, "RIGHT", 8, 0)
        UI.myBidSearch:SetAutoFocus(false)
        UI.myBidSearch:SetScript("OnTextChanged", function()
            if UI.section == "mybids" then
                UI.refresh()
            end
        end)
        local capLabel = text(bar, "GameFontNormalSmall")
        capLabel:SetPoint("LEFT", UI.myBidSearch, "RIGHT", 12, 0)
        capLabel:SetText(L("Bid up to"))
        UI.myBidCap = editbox(bar, 74)
        UI.myBidCap:SetPoint("LEFT", capLabel, "RIGHT", 6, 0)
        UI.myBidCapSave = button(bar, "Save", 70, function()
            if not UI.myBidSelected then
                F.Engine.notify("select_item")
                return
            end
            local raw = UI.myBidCap:GetText()
            local cap = raw ~= "" and U.parseMoney(raw) or nil
            if raw ~= "" and (not cap or cap <= 0) then
                F.Engine.notify("values")
                return
            end
            if F.Bids.setCap(UI.myBidSelected, cap) then
                F.Engine.notify("saved")
                UI.refresh()
            end
        end)
        UI.myBidCapSave:SetPoint("LEFT", UI.myBidCap, "RIGHT", 5, 0)
        local planLabel = text(bar, "GameFontNormalSmall")
        planLabel:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 8, 44)
        planLabel:SetText(L("Plan"))
        UI.myBidFrom = editbox(bar, 32)
        UI.myBidFrom:SetNumeric(true)
        UI.myBidFrom:SetMaxLetters(2)
        UI.myBidFrom:SetPoint("LEFT", planLabel, "RIGHT", 8, 0)
        local fromLabel = text(bar, "GameFontNormalSmall")
        fromLabel:SetText(L("from"))
        fromLabel:SetPoint("LEFT", UI.myBidFrom, "RIGHT", 3, 0)
        UI.myBidTo = editbox(bar, 32)
        UI.myBidTo:SetNumeric(true)
        UI.myBidTo:SetMaxLetters(2)
        UI.myBidTo:SetPoint("LEFT", fromLabel, "RIGHT", 3, 0)
        local toLabel = text(bar, "GameFontNormalSmall")
        toLabel:SetText(L("to"))
        toLabel:SetPoint("LEFT", UI.myBidTo, "RIGHT", 3, 0)
        UI.myBidBudget = editbox(bar, 70)
        UI.myBidBudget:SetPoint("LEFT", toLabel, "RIGHT", 3, 0)
        local budgetLabel = text(bar, "GameFontNormalSmall")
        budgetLabel:SetText(L("budget"))
        budgetLabel:SetPoint("LEFT", UI.myBidBudget, "RIGHT", 3, 0)
        UI.myBidPerDay = editbox(bar, 38)
        UI.myBidPerDay:SetNumeric(true)
        UI.myBidPerDay:SetMaxLetters(4)
        UI.myBidPerDay:SetPoint("LEFT", budgetLabel, "RIGHT", 3, 0)
        local perDayLabel = text(bar, "GameFontNormalSmall")
        perDayLabel:SetText(L("/day"))
        perDayLabel:SetPoint("LEFT", UI.myBidPerDay, "RIGHT", 3, 0)
        UI.myBidPlanSave = button(bar, "Save plan", 88, UI.common.saveBidPlan)
        UI.myBidPlanSave:SetPoint("LEFT", perDayLabel, "RIGHT", 8, 0)
        local function answer(how)
            if UI.myBidSelected then
                local ok, why = F.Bids.answer(UI.myBidSelected, how)
                if not ok then
                    F.Engine.notify(why)
                end
            end
        end
        UI.myBidBuyout = button(bar, "Buy out", 110, function()
            answer("buyout")
        end)
        UI.myBidBuyout:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -6, 4)
        UI.myBidAgain = button(bar, "Bid again", 120, function()
            answer("rebid")
        end)
        UI.myBidAgain:SetPoint("RIGHT", UI.myBidBuyout, "LEFT", -4, 0)
        UI.myBidRefresh = button(bar, "Refresh", 100, function()
            F.Bids.liveDue = 0
        end)
        UI.myBidRefresh:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 6, 4)
    end

    UI.refreshMyBids = UI.common.myBidRows

    -- Locals later UI files share.
    S.gold = gold
end)
