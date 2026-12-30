-- The Bids and My bids pages, with the plan of a bid.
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
local setRowText = UI.common.setRowText
local setRowIcon = UI.common.setRowIcon
local showRow = UI.common.showRow
local priceCell = UI.common.priceCell
local averageCell = UI.common.averageCell
local dealFigures = UI.shared.dealFigures
local costAndProfit = UI.shared.costAndProfit
local DEAL_SIZE = UI.shared.DEAL_SIZE
local plannerPanel = UI.plannerPanel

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
            { "Sale chance", 124.5 },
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
    UI.addChanceBars(UI.bidTable, 6)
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
    local scope = F.Engine.scope()
    UI.bidTable.offerScope = scope
    local history = F.Data.market(F.db, scope).history
    local cost, profit, expected, known, checked, ready = 0, 0, 0, 0, 0, 0
    local candidates, figures, hidden, unready = F.DealAll.bids(now, UI.bidSelected)
    -- Check all asks for these too: a bid is ready only after its check.
    UI.bidTable.unready = unready
    for _, c in ipairs(candidates) do
        local row = figures[c]
        row.saleChance, row.approx = F.Bids.saleChance(c, now, row)
        cost = cost + row.cost
        profit = profit + row.profit
        if U.finite(row.saleChance) then
            local amount = F.Market.dealExpected(row, row.saleChance, F.AH.vendorPrice(c.id) or 0)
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
            return row.saleChance or -1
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
                setRowText(
                    r.cols[6],
                    row.approx and UI.saleChanceEstimateText(row.saleChance) or UI.saleChanceText(row.saleChance)
                )
            else
                UI.showSaleChance(r, 6, row.saleChance, row.approx)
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
        local label = known < n and string.format(L("Sale chance for %d/%d deals"), known, n)
            or L("profit weighted by Sale chance")
        tiles[4]:set(
            known > 0 and U.tableMoney(math.floor(expected + 0.5)) or "—",
            expected < 0 and UI.theme.rgb.red or nil,
            label
        )
    end
    return list, figures, hidden
end

-- The chip of the page counts its rows.
function UI.common.bidCount()
    return #F.DealAll.bids(F.Engine.clock(), UI.section == "bids" and UI.bidSelected or nil)
end

function UI.refreshBids()
    local now = F.Engine.clock()
    local list, figures, hidden = UI.common.bidRows(now)
    local open = F.Bids.open()
    local filtered = UI.common.hiddenNote(hidden)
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
    if #list == 0 and filtered then
        UI.bidTable.explain(UI.common.filteredText(hidden), UI.pageStep("Settings", "settings"))
    elseif #list == 0 then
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
    if filtered and #list > 0 and not selectedBid then
        table.insert(lines, 1, filtered)
    end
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
    local answer = UI.common.answerBid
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

-- Buys the selected auction out or bids on it again, for no more than the page names (UI.common.myBidRows).
function UI.common.answerBid(how)
    local id, shown = UI.myBidSelected, UI.myBidShown
    if not id then
        return
    end
    local ok, why = F.Bids.answer(id, how, shown and shown.id == id and shown[how] or nil)
    if not ok then
        F.Engine.notify(why)
    end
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
    UI.myBidShown = selected and { id = chosen, rebid = selected.next, buyout = selected.buyout } or nil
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
            string.format(L("Bid plan: %s"), U.linkTitle(selected.displayName) or selected.displayName or "")
        )
    end
    UI.layoutMyBids((UI.myBidTable.total or 0) > UI.myBidTable.size)
    -- The chart: the selected bid, else the first.
    local b = selected or list[1]
    if b and b.key then
        local source = string.format(
            L(selected and "Your bid • %s at %s" or "First bid • %s at %s"),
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

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.bidOf = bidOf
