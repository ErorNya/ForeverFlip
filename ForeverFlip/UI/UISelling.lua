-- Forever Flip window: Sell, My auctions and Undercuts pages.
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
local hint = S.hint
local icon = S.icon
local nameOf = S.nameOf
local table_ = S.table_
local gold = S.gold

-- Sell page
-- Where a suggested price comes from when nobody else sells the item.
UI.FALLBACK_TEXT = {
    last = "Nobody else sells it now. Suggested: your last price %s.",
    aux = "Nobody else sells it now. Suggested: auxForever's usual price %s.",
    history = "Nobody else sells it now. Suggested: its older market price %s.",
    similar = "Nobody else sells it now. Suggested: the usual price of its other versions, %s.",
    cost = "Nobody sells it and there is no price history. Suggested: your cost plus 25%%, %s.",
    vendor = "Nobody sells it and there is no price history. Suggested: 1.5 x the vendor price, %s.",
    own = "Your own auction is the cheapest. Suggested: the same price, %s.",
    match = "A step under the cheapest seller would be below your floor. Suggested: the seller's own price, %s.",
}
local SELL_ROWS = 11

local function widthOf(f, default)
    local w = f and f.GetWidth and f:GetWidth() or 0
    return (w and w > 0) and w or default
end
-- What is done with the item itself stands in the table's foot before the pages: Hide, and Choose AH,
-- Choose vendor and Reset for an item both routes pay for.
function UI.layoutSellButtons()
    local near
    for _, b in ipairs({ UI.sellHide, UI.chooseVendor, UI.chooseAH, UI.routeReset }) do
        if b:IsShown() and (b ~= UI.sellHide or UI.sellView ~= "hidden") then
            b:ClearAllPoints()
            b:SetPoint("RIGHT", near or UI.sellFoot.prev, "LEFT", near and -6 or -12, 0)
            near = b
        end
    end
end

-- Preview the next priced lot without advancing the queue, starting
-- searches, holding items or acknowledging a decoy warning. The actual
-- click always rechecks availability, price and safeguards in Trade.
local function previewNext(queue)
    if UI.sellSelected or UI.sellView == "hidden" then
        return
    end
    local approve = rawget(UI.postNext, "approve")
    if approve then
        return approve.item, approve.qty, approve.price
    end
    for _, item in ipairs(queue) do
        if not F.Trade.held[item.key] then
            local qty = F.Trade.nextQuantity(item)
            local price = qty >= 1 and F.Trade.clickPrice(item, nil, qty)
            if price then
                return item, qty, price
            end
        end
    end
end

-- The quantity suggested for an item picked under For sale: what Settings, Selling let one post of
-- it take, the listing cap aside. The box stays the player's to change. When the reserve leaves
-- nothing, the least a post takes stands there and the button reads "Approve once". Never more than the
-- game takes in one post: the box held all 590 ore of the bags, and Post refused them. While every stack is
-- on the move nothing is free, and the bags stand.
function UI.common.suggestQuantity(item)
    local count = item.count or 0
    local free = F.AH.postCount(item)
    local qty = F.Trade.approvedQuantity(item, free >= 1 and math.min(free, count) or count, item.count, true)
    return qty >= 1 and tostring(qty) or ""
end

-- Writes the suggestion into the quantity box, and follows it while more of the item arrives. Mail
-- is taken stack by stack: with 180 of 200 arrows in the bags at the click, 180 were posted. A
-- number the player typed stays.
function UI.common.putSuggested(box, item)
    local text = UI.common.suggestQuantity(item)
    box:SetText(text)
    box.suggested = { key = item.key, text = text }
end
function UI.common.followSuggested(box, item)
    local last = item and rawget(box, "suggested")
    if last and last.key == item.key and last.text ~= "" and box:GetText() == last.text then
        local text = UI.common.suggestQuantity(item)
        if text ~= last.text then
            box:SetText(text)
            last.text = text
        end
    end
end

-- The hover of "Approve once" on a posting button: every selling limit (F.Trade.overLimits) the post
-- goes beyond, as Settings, Selling name them. `item` is named when the page has none selected.
local FLOOR_LIMIT = { cost = "Minimum profit", percent = "Price floor", plan = "Site plan" }
-- The setting an item's lowest price comes from, as "Minimum profit 8%". A value typed in money stays out,
-- because its coins would break in capitals.
local function floorSetting(item)
    local s, _, source = F.db.settings, F.Trade.floorFor(item)
    local key = source == "cost" and "sellMinReturn" or source == "percent" and "minPricePercent"
    local share = key and F.Market.unit(s, key) ~= "exact" and " " .. UI.pct(s[key]) .. "%" or ""
    return L(FLOOR_LIMIT[source] or "Price floor") .. share
end
function UI.common.limitText(over, price, item)
    local lines = {
        UI.C.gold .. L("Approve once") .. "|r" .. (item and "  " .. nameOf(item.key, item.link) or ""),
        L("This post goes beyond your selling limits. A click posts it this one time, the limits stay as they are."),
    }
    for _, limit in ipairs(over) do
        local line
        if limit.id == "floor" then
            line = string.format(
                L("%s: at least %s each, this post asks %s."),
                L(FLOOR_LIMIT[limit.source] or "Price floor"),
                U.money(limit.limit),
                U.money(price or 0)
            )
        elseif limit.id == "reserve" then
            line = string.format(L("%s: %d of this item stay with you."), L("Keep in bags"), limit.limit)
        elseif limit.id == "stack" then
            line = string.format(L("%s: %d units at most."), L("Stack size"), limit.limit)
        else
            line = string.format(L("%s: %d allowed, %d on sale now."), L("Active listing cap"), limit.limit, limit.now)
        end
        lines[#lines + 1] = UI.C.warn .. line .. "|r"
    end
    lines[#lines + 1] = UI.C.dim .. L("Settings > Selling changes them.") .. "|r"
    return table.concat(lines, "\n")
end

-- What the posting button of a page says and does for `item`: "Approve once" beyond the limits.
function UI.common.postCaption(item, qty, price)
    local over = item and not F.Trade.pendingPost and F.Trade.overLimits(item, qty, price, item.count)
    if over then
        return L("Approve once"), over
    end
    return F.Trade.pendingPost and L("Confirm post") or L("Post")
end

-- A posting button is on only when a click on it would go through (F.Trade.postShown). It looks every
-- frame, because the auction house gets free between two redraws of the page. The pointer on the button
-- holds the background searches back; left there, it lets them go on after POST_HOLD seconds.
-- b.gate(ready, posts): `ready` is everything but the auction house, nil while the button does something
-- else than posting; `posts` is false for a click that only reads prices, whose searches are not held.
UI.common.POST_HOLD = 10
function UI.common.gatePost(b)
    local ready, posts, since
    local function paint()
        local on = ready and F.Trade.postShown()
        if b:IsEnabled() ~= on then
            b:SetEnabled(on)
        end
    end
    function b.gate(isReady, wouldPost)
        ready, posts = isReady, wouldPost
        if ready ~= nil then
            paint()
        end
    end
    b:HookScript("OnUpdate", function()
        if ready == nil then
            return
        end
        local now = F.Engine.clock()
        if not (ready and posts and b:IsMouseOver()) then
            since = nil
        elseif not since or F.Engine.interacting() then
            since = now
        end
        if since and now - since < UI.common.POST_HOLD then
            -- Two seconds: the clock counts whole ones and may tick before the search looks at it.
            F.Deals.holdUntil = math.max(F.Deals.holdUntil or 0, now + 2)
        end
        paint()
    end)
end

-- Why nothing is suggested, or that a part stays in the bags; nil when all of it may be posted.
function UI.common.quantityNote(item)
    local held = item.count or 0
    local qty, why = F.Trade.postQuantity(item, held, held)
    if why == "reserve" then
        return L("Your reserve keeps every unit in the bags (Settings > Selling).")
    elseif why == "cap" then
        return L("This item has as many auctions as your listing cap allows (Settings > Selling).")
    end
    local free = F.AH.postCount(item)
    if free >= 1 and free < qty then
        return string.format(L("The game lets you post %d of %d now."), free, held)
    elseif qty < held then
        return string.format(L("One post takes %d of %d (Settings > Selling)."), qty, held)
    end
end

-- That the item's last posts all came back, and what that cost; nil below T.FAILS_WARN of them.
function UI.common.failsNote(key)
    local n, lost = F.Trade.failsInARow(key)
    if n < F.Trade.FAILS_WARN then
        return nil
    end
    return string.format(
        L("Your last %d posts of this item expired or were cancelled. They cost %s in deposits and fees."),
        n,
        U.money(lost)
    )
end

-- How many units of other sellers can go before an own auction; nil when none can or nobody looked.
function UI.common.aheadNote(a)
    local low, high = F.Trade.ahead(a)
    if not low or high == 0 then
        return nil
    elseif low == high then
        return string.format(L("Units that sell before yours: %d."), low)
    end
    return string.format(
        L("Units that sell before yours: %d to %d, because others ask the same price for %d."),
        low,
        high,
        high - low
    )
end

-- The lowest price, but shared with another seller.
function UI.common.samePrice(a)
    local low, high = F.Trade.ahead(a)
    return low ~= nil and high > low
end

-- Why the status of an own auction is not certain; nil when a search told it.
function UI.common.unsureNote(a)
    local status, _, asOf, silent = F.Trade.ownedStatus(a)
    if status == "no_answer" then
        return L(
            "The auction house did not answer. Either nobody else sells the item or the reply was lost: a full scan tells which."
        )
    elseif status ~= "alone" or not asOf then
        return nil
    end
    local ago = UI.duration(math.max(60, F.Engine.clock() - asOf))
    if silent then
        return string.format(
            L(
                "The auction house did not answer. The scan %s ago saw no other seller; a later auction would not show here."
            ),
            ago
        )
    end
    return string.format(L("*Only yours as of the scan %s ago: Search checks it now."), ago)
end

-- What an empty Undercuts page says.
function UI.common.noUndercuts()
    local text = L(
        "None of your checked auctions is undercut. Check prices on My auctions, or wait for the next full scan: it checks them by itself."
    )
    local n = F.Trade.silentChecks()
    if n > 0 then
        text = text
            .. " "
            .. string.format(
                L(
                    "Checks without an answer: %d. That is usual when nobody else sells the item, but a lost reply looks the same."
                ),
                n
            )
    end
    return text
end

-- Keep the tooltip, label and hints on the same snapshot between refreshes.
local nextItem, nextQty, nextPrice

function UI.clearSellSelection()
    UI.sellSelected, UI.sellManual = nil, nil
    if UI.sellPrice then
        UI.sellPrice:SetText("")
    end
    if UI.sellQty then
        UI.sellQty:SetText("")
    end
end

-- A blank or oversized quantity cannot be posted. Keep the last
-- quantity out of the row and both tooltips while the player edits it.
function UI.common.sellQuantity(item)
    local qty = tonumber(UI.sellQty:GetText())
    if U.finite(qty) and qty >= 1 and qty % 1 == 0 and qty <= (item.count or 0) then
        return qty
    end
end

local function durationPreview()
    local item = UI.sellSelected
    if item then
        local qty = UI.common.sellQuantity(item)
        if not qty then
            return
        end
        return item, qty, U.parseMoney(UI.sellPrice:GetText())
    end
    return nextItem, nextQty, nextPrice
end

function UI.common.autoDurationTip(control, preview)
    preview = preview or durationPreview
    control:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L("Automatic duration"), 1, 0.82, 0)
        local item, qty, price = preview()
        local costs, choice, hours, source, cuts, chances, approximates = nil, nil, nil, nil, nil, nil, nil
        if item then
            costs, choice, hours, source, cuts, chances, approximates = F.Trade.durationCosts(item.key, qty, price)
        end
        if choice then
            GameTooltip:AddLine(
                string.format(L("Best will post for %d hours."), F.Trade.DURATION_HOURS[choice]),
                0.46,
                1,
                0.55,
                true
            )
        else
            GameTooltip:AddLine(L("Select an item and quantity to preview the duration."), 0.82, 0.82, 0.86, true)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(
            string.format(
                L(
                    "An auction that does not sell loses its deposit. Best takes a longer duration when it adds at most %d%% of the price in lost deposits."
                ),
                UI.pct(F.Trade.DURATION_SLACK)
            ),
            1,
            1,
            1,
            true
        )
        if costs then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(string.format(L("Expected to sell in about %.1f h."), hours), 0.8, 0.8, 0.8)
            local from = source == "own posts" and L("From your own posts of it: sold against expired.")
                or source == "own sales" and L("From your own sales of it.")
                or L("From the market: the queue ahead of you and the sales an hour.")
            GameTooltip:AddLine(from, 0.8, 0.8, 0.8, true)
            if (cuts or 0) > 0 then
                GameTooltip:AddLine(string.format(L("Undercut about every %.1f h."), 1 / cuts), 0.8, 0.8, 0.8)
            end
            for d = 1, 3 do
                local deposit = F.Trade.depositFor(item.key, qty, d) or 0
                local expectedLost = chances and chances[d] and F.Market.chanceLoss(chances[d], deposit)
                local lostValue = expectedLost or costs[d]
                local lost = lostValue == math.huge and "—" or U.money(math.floor(lostValue + 0.5))
                local durationLine
                if chances and chances[d] then
                    durationLine = string.format(
                        L("%d h: Sale chance %s, deposit %s, lost per sale"),
                        F.Trade.DURATION_HOURS[d],
                        (approximates and approximates[d] and "~" or "") .. UI.saleChanceText(chances[d]),
                        U.money(deposit)
                    )
                else
                    durationLine =
                        string.format(L("%d h: deposit %s, lost per sale"), F.Trade.DURATION_HOURS[d], U.money(deposit))
                end
                UI.tipPair(
                    GameTooltip,
                    durationLine,
                    lost,
                    d == choice and 0.25 or 1,
                    1,
                    d == choice and 0.25 or 1,
                    1,
                    1,
                    1
                )
            end
        elseif item then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L("No sales estimate yet. Best uses the longest duration."), 0.8, 0.8, 0.8, true)
        end
        UI.tipShow(GameTooltip)
    end)
    control:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

-- Paid/each: what the units in the bags were bought for, also after a craft or a disenchant (F.Data.paidEach).
UI.common.PAID_TIP =
    "What you paid for one unit. ~ marks an average of several prices. A crafted item carries the price of its materials, and a disenchanted item passes its price on to what it gave. A dash means no purchase is known."
function UI.common.paidPrice(item)
    local each = F.Data.paidEach(F.Engine.char(), item.key)
    return each and each > 0 and each or nil
end
-- Units beyond the purchases known: found, sent by mail, or bought before the addon was there.
local function paidUnits(item)
    local p = F.Engine.char().positions[item.key]
    return p and math.min(p.qty, item.count or 0) or 0
end
function UI.common.paidText(item, money)
    local each, average = F.Data.paidEach(F.Engine.char(), item.key)
    if not each or each <= 0 then
        return UI.classic and "-" or "—"
    end
    average = average or paidUnits(item) < (item.count or 0)
    return (average and "~" or "") .. money(math.floor(each + 0.5))
end
function UI.common.paidHover(row, cell)
    UI.hoverOnly(cell)
    cell:SetScript("OnEnter", function(self)
        local item = row.item
        local each, average, why = nil, nil, nil
        if item then
            each, average, why = F.Data.paidEach(F.Engine.char(), item.key)
        end
        if not GameTooltip or not each or each <= 0 then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L("Paid/each") .. ": " .. UI.common.paidText(item, U.money), 1, 0.82, 0)
        local function say(words)
            GameTooltip:AddLine(words, 1, 1, 1, true)
        end
        if why.made == "craft" then
            say(L("You made it: this is what its materials cost."))
        elseif why.made == "disenchant" then
            say(L("From a disenchant: the price of the item, shared by what each material sells for."))
        elseif why.made == "essence" then
            say(L("You turned essences: this is what the ones you used cost."))
        end
        if average then
            say(L("An average: the units did not all cost the same, or the price does not divide evenly."))
        end
        if why.partial then
            say(L("Some of its materials have no known purchase, so their cost is not in it."))
        end
        local known = paidUnits(item)
        if known < (item.count or 0) then
            say(string.format(L("A purchase is known for %d of %d units."), known, item.count))
        end
        if why.lost >= 0.5 then
            say(
                string.format(
                    L("Lost deposits add %s to each. Neither this column nor your minimum price counts them."),
                    U.money(math.floor(why.lost + 0.5))
                )
            )
        end
        GameTooltip:Show()
    end)
    cell:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

UI.common.SELL_CHANCE_TIP =
    "The chance of selling this quantity at the price and duration shown. Craft uses the product, Disenchant uses the materials. A vendor pays immediately."

function UI.createSell(p)
    local list = UI.pageList(p, 0, true, UI.PAGE_FOOT)
    p.ffFilterList = list
    UI.sellTable = table_(
        list,
        {
            { "Name" },
            -- Sells at follows the form. Patient stays visible for comparison.
            { "Qty", 52.1 },
            { "Paid/each", 104, nil, UI.common.PAID_TIP, money = true },
            { "Best", 90 },
            { "Sells at", 113.8, money = true },
            { "Patient", 104, money = true },
            { "Sale chance", 130 },
            { "Note", 146 },
        },
        SELL_ROWS,
        function(row)
            UI.selectSell(row.item)
        end,
        nil,
        UI.PAGE_SIZE
    )
    UI.addChanceBars(UI.sellTable, 6)
    UI.sellInsight = UI.buildInsight(p)
    UI.sellFoot = UI.tableFoot(list, { UI.sellTable })
    UI.tip(
        UI.sellTable.headers[6],
        "Patient",
        "The higher price Patient would use. A dash means there is no higher price to suggest."
    )
    UI.tip(UI.sellTable.headers[7], "Sale chance", UI.common.SELL_CHANCE_TIP)
    local noteHeader = UI.sellTable.headers[8]
    UI.tip(
        noteHeader,
        "Note",
        "Why you bought the item. If prices now favor another way to sell it, AH and Vendor let you choose and Reset takes the choice back."
    )
    -- The Best and Sells at cells answer "why this route": a vendor pays at once with no cut, the
    -- auction house pays after its cut and the deposits a lot is expected to lose. The Note cell of
    -- an item waiting for the player's route says what waiting means.
    local function hide()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end
    for _, row in ipairs(UI.sellTable.rows) do
        UI.common.paidHover(row, row.cols[2])
        for _, cell in ipairs({ row.cols[3], row.cols[4] }) do
            UI.hoverOnly(cell)
            cell:SetScript("OnEnter", function(self)
                if row.bestWay then
                    UI.bestTooltip(self, row.bestWay, row.bestName)
                end
            end)
            cell:SetScript("OnLeave", hide)
        end
        local note = row.cols[7]
        UI.hoverOnly(note)
        note:SetScript("OnEnter", function(self)
            UI.common.choiceTip(self, row.bestWay)
        end)
        note:SetScript("OnLeave", hide)
    end
    noteHeader:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    -- For sale and Hidden are the two views of My items in the menu on the left (UI.GROUPS).
    UI.sellView = UI.sellView or "sale"
    UI.sellHide = button(p, "Hide", 80, function()
        local item = UI.sellSelected
        if not item then
            return
        end
        if UI.sellView == "hidden" then
            F.Trade.unhide(item.key)
            F.Engine.notify("unhidden")
        else
            F.Trade.hide(item.key, item.name or U.linkName(item.link) or nameOf(item.key))
            F.Engine.notify("hidden")
        end
        UI.clearSellSelection()
        UI.refresh()
    end)
    -- Reset forgets the route the player chose (AH / V): Best decides again.
    UI.routeReset = button(UI.sellFoot, "Reset", 64, function()
        if UI.sellSelected then
            F.Trade.setRouteChoice(UI.sellSelected.key, nil)
            F.Engine.changed()
        end
        UI.refresh()
    end)
    hint(UI.routeReset, "Reset", "Forgets the route you chose for this item: Best decides again.")
    -- When both routes pay (Best "AH / V"), the player decides; the footer gives the sums. The
    -- choice is kept per item (Trade.setRouteChoice) and decides Post AH-worthy and the merchant.
    UI.chooseVendor = button(UI.sellFoot, "Choose vendor", 104, function()
        if UI.sellSelected then
            F.Trade.setRouteChoice(UI.sellSelected.key, "vendor")
            F.Engine.changed()
            UI.refresh()
        end
    end)

    UI.chooseAH = button(UI.sellFoot, "Choose AH", 86, function()
        if UI.sellSelected then
            F.Trade.setRouteChoice(UI.sellSelected.key, "auction")
            F.Engine.changed()
            UI.refresh()
        end
    end)
    hint(UI.chooseAH, "Choose AH", "Sell this item at the auction house. Kept until Reset.")
    hint(UI.chooseVendor, "Choose vendor", "Sell this item to a merchant. Kept until Reset.")
    for _, b in ipairs({ UI.routeReset, UI.chooseVendor, UI.chooseAH }) do
        b.labelHeight, b.labelPad, b.minWidth = 24, 20, 50
        b.fitWidth()
        b:Hide()
    end

    -- The post bar reads as the game's own Sell window: how many, at what price, for how long, what
    -- comes in, and Post. The Sale switch stands with the price, as it sets it. The other figures of
    -- the lot are in the hover of Post. On Hidden the bar is a plain action bar with one button.
    local bar = UI.actionBar(p)
    bar.text:SetTextColor(UI.theme.rgb.bone[1], UI.theme.rgb.bone[2], UI.theme.rgb.bone[3])
    local notes = CreateFrame("Frame", nil, p)
    notes:SetSize(600, 120)
    notes:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
    notes:Hide()
    UI.sellBox = UI.scrollText(notes, 6, 6, 26)
    UI.sellText = UI.sellBox.text
    local fields = CreateFrame("Frame", nil, bar)
    fields:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
    fields:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)
    local function field(width, digits)
        local e = UI.fieldBox(fields, width, digits)
        e:SetHeight(UI.PAGE_ROW)
        return e
    end
    -- The one price box behind the three coin boxes keeps the price the page works with.
    UI.sellPrice = editbox(fields, 60)
    UI.sellPrice:SetAlpha(0)
    UI.sellPrice:EnableMouse(false)
    UI.sellPrice:SetScript("OnTextChanged", function(self, userInput)
        -- Typed by the player: kept as it is.
        if userInput or self:GetText() == "" then
            UI.sellPriceAuto = nil
            UI.sellManual = userInput and self:GetText() ~= "" or nil
        end
        F.Engine.changed()
    end)
    -- Best, Quick and Patient, and the hours, are one field each with the choices inside it.
    local SEG_EDGE, SEG_GAP = 3, 1.5
    local function group()
        local g = CreateFrame("Frame", nil, fields)
        g:SetHeight(UI.PAGE_ROW)
        UI.theme.box(g, "BACKGROUND", 0, "seg-group")
        return g
    end
    local modes, hours = group(), group()
    local function option(parent, caption, onClick)
        local b = button(parent, caption, 52, onClick)
        b.fitWidth, b.labelHeight, b.labelPad = nil, UI.PAGE_ROW - 2 * SEG_EDGE, 6
        b:SetHeight(UI.PAGE_ROW - 2 * SEG_EDGE)
        return b
    end
    -- The Sale switch: Best stands first; Quick and Patient keep the first two places of the list.
    UI.saleModes = {}
    for i, mode in ipairs({ { "quick", "Quick" }, { "patient", "Patient" }, { "auto", "Best" } }) do
        local b = option(modes, mode[2], function()
            F.db.settings.saleMode = mode[1]
            UI.sellManual = nil
            for _, box in ipairs(UI.sellCoins) do
                box:ClearFocus()
            end
            UI.sellPrice:SetText("")
            F.Engine.changed()
            UI.refresh()
        end)
        b.mode = mode[1]
        UI.saleModes[i] = b
        UI.tip(b, mode[2], function()
            local item = UI.sellSelected
            return UI.common.modeTip(mode[1], item, item and UI.common.sellQuantity(item))
        end, "ANCHOR_TOP")
    end
    UI.sellCoins = {}
    local function compose()
        local g = {}
        for i, box in ipairs(UI.sellCoins) do
            g[i] = tonumber(box:GetText())
        end
        local empty = not g[1] and not g[2] and not g[3]
        local copper = U.stepDown(U.joinMoney(g[1], g[2], g[3]))
        UI.sellComposing = true
        UI.sellPrice:SetText(copper > 0 and U.plainMoney(copper) or "")
        UI.sellComposing = nil
        UI.sellManual = not empty or nil
        if not empty then
            UI.sellPriceAuto = nil
            F.Engine.changed()
        end
    end
    -- A price or a stack the page suggests stands in its field as typed text does, and gives way to
    -- the first digit typed.
    local function ghost(box, inset)
        local shown = box:CreateFontString(nil, "OVERLAY")
        shown:SetFontObject(UI.theme.text("ForeverFlipField", 11.4, UI.theme.rgb.soft))
        shown:SetPoint("RIGHT", box, "RIGHT", -inset, 0)
        shown:SetJustifyH("RIGHT")
        return shown
    end
    for i = 1, 3 do
        local box = field(i == 1 and 88.9 or 69.5, i == 1 and 7 or 2)
        box:SetTextInsets(4, 22, 0, 0)
        UI.theme.postUnit(box, i, 6.1)
        box.ghost = ghost(box, 24)
        box:HookScript("OnTextChanged", function(self, userInput)
            self.ghost:SetShown(self:GetText() == "")
            if userInput then
                compose()
            end
        end)
        box:HookScript("OnTabPressed", function()
            UI.sellCoins[i % 3 + 1]:SetFocus()
        end)
        UI.sellCoins[i] = box
    end
    -- A price the page sets shows in the three boxes and clears what was typed; a price composed
    -- from the boxes leaves them as they are.
    local setText = UI.sellPrice.SetText
    function UI.showSellPrice(copper)
        local parts = { U.splitMoney(copper) }
        for i, box in ipairs(UI.sellCoins) do
            box.ghost:SetText(tostring(parts[i]))
            box.ghost:SetShown(box:GetText() == "")
        end
    end
    UI.sellPrice.SetText = function(self, value)
        setText(self, value)
        if not UI.sellComposing then
            for _, box in ipairs(UI.sellCoins) do
                box:SetText("")
            end
        end
        UI.showSellPrice(U.parseMoney(value or "") or 0)
    end
    local hasFocus = UI.sellPrice.HasFocus
    UI.sellPrice.HasFocus = function(self)
        for _, box in ipairs(UI.sellCoins) do
            if box.HasFocus and box:HasFocus() then
                return true
            end
        end
        return hasFocus and hasFocus(self) or false
    end
    UI.sellQty = field(63.2, 7)
    -- Before selection the bar previews Post next.
    UI.sellQtyGhost = ghost(UI.sellQty, 8)
    UI.sellQty:SetScript("OnTextChanged", function(self, userInput)
        UI.sellQtyGhost:SetShown((self:GetText() or "") == "")
        if userInput then
            self.suggested = false -- the player's own number stays, the same one too
            F.Engine.changed() -- the button follows the limits of the quantity typed
        end
    end)
    UI.durations = {}
    for i, value in ipairs({ 1, 2, 3, 0 }) do
        local b = option(hours, UI.durationLabel(value), function()
            UI.setDuration(value)
            UI.refresh()
        end)
        b.value = value
        UI.durations[i] = b
    end
    UI.common.autoDurationTip(UI.durations[4])
    UI.postButton = button(fields, "Post", 88, function()
        local item = UI.sellSelected
        if not item then
            return
        end
        local price = U.parseMoney(UI.sellPrice:GetText())
        local qty = tonumber(UI.sellQty:GetText())
        local ok, why = F.Trade.post(item, qty, price, F.Trade.durationFor(item.key, qty, price))
        F.Engine.notify(why)
        if ok and why == "post_sent" then
            UI.clearSellSelection()
        end
    end)
    -- Nothing selected: the same place reads Post next and posts what the bar previews.
    UI.postNext = button(fields, "Post next", 88, function()
        local approve = rawget(UI.postNext, "approve")
        local _, why = F.Trade.postNextShown(approve)
        F.Engine.notify(why)
    end)
    -- Post all and Post AH-worthy stay for key bindings and the simple window.
    UI.postAll = button(fields, "Post all", 105, function()
        local _, why = F.Trade.postAll()
        F.Engine.notify(why)
    end)
    UI.postAll:Hide()
    -- Post all, except what a merchant pays at least as much for (the Best column says "Vendor").
    UI.postAuction = button(fields, "Post AH-worthy", 150, function()
        local _, why = F.Trade.postAll(true)
        F.Engine.notify(why)
    end)
    UI.postAuction:Hide()
    for _, b in ipairs({ UI.postButton, UI.postNext, UI.postAll, UI.postAuction }) do
        UI.common.gatePost(b)
    end
    -- Check price: reads the selected item's listings again (selecting it already does once). It
    -- stands beside the price's caption.
    UI.sellCheck = CreateFrame("Button", nil, fields)
    UI.sellCheck:SetSize(21.1, 19.3)
    UI.theme.glyph(UI.sellCheck, "control-refresh", 12.3)
    UI.sellCheck:SetScript("OnClick", function()
        if UI.sellSelected then
            F.Engine.message = nil
            F.Trade.checkPrice(UI.sellSelected.key)
            F.Engine.changed()
            UI.refresh()
        end
    end)
    UI.tip(UI.sellCheck, "Check price", "Reads the item's current listings again.", "ANCHOR_TOP")
    for _, b in ipairs({ UI.postButton, UI.postNext }) do
        UI.barButton(b, true)
        b.minWidth = 87.8
        UI.barHover(b, function()
            return UI.common.postTip(b)
        end)
    end
    -- What Post brings in for the lot in the fields, the auction house's cut taken off.
    local receive = CreateFrame("Frame", nil, fields)
    receive:SetHeight(UI.PAGE_ROW)
    UI.sellReceive = text(receive, "GameFontHighlight")
    UI.sellReceive:SetFontObject(UI.theme.strong("ForeverFlipPostReceive", 13.2, UI.theme.rgb.white))
    UI.sellReceive:SetPoint("LEFT", receive, "LEFT", 0, UI.theme.TEXT_LIFT)
    UI.sellReceive:SetPoint("RIGHT", receive, "RIGHT", 0, UI.theme.TEXT_LIFT)
    UI.sellReceive:SetWordWrap(false)
    UI.barHover(receive, function()
        return UI.common.postTip(UI.sellSelected and UI.postButton or UI.postNext)
    end)

    local captions, rules = {}, {}
    for i, caption in ipairs({ "Quantity", "Price per unit", "Duration", "You receive" }) do
        captions[i] = text(fields, "GameFontDisableSmall")
        captions[i]:SetFontObject(UI.theme.tracked("ForeverFlipPostCaption", 9.7, UI.theme.rgb.muted))
        captions[i]:SetText(UI.theme.caps(L(caption)))
    end
    UI.sellPriceCaption = captions[2]
    for i = 1, 3 do
        rules[i] = UI.theme.rect(fields, "ARTWORK", 0, UI.theme.rgb.line)
        rules[i]:SetSize(1, 43)
    end
    -- Quantity and what comes in have a width of their own; the switch, the coins and the hours share
    -- what the button leaves.
    local FIELD_TOP, LINE, EDGE, GAP, NEAR = 5.7, 27.2, 12.3, 17, 4.4
    local QTY, RECEIVE, BESIDE = 63.2, 104, 8.8
    local widest
    local function layoutFields()
        local post = UI.sellSelected and UI.postButton or UI.postNext
        for _, b in ipairs({ UI.postButton, UI.postNext }) do
            b.minWidth = 100
            b.fitWidth()
        end
        local right = widthOf(post, 100) + 9.7
        if right == widest then
            return
        end
        widest = right
        for _, b in ipairs({ UI.postButton, UI.postNext }) do
            b:ClearAllPoints()
            b:SetPoint("TOPRIGHT", fields, "TOPRIGHT", -9.7, -LINE)
        end
        local shared = UI.PAGE_WIDTH - EDGE - right - 4 * GAP - QTY - RECEIVE - BESIDE
        local x = EDGE
        local function at(f, left, width)
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", fields, "TOPLEFT", left, -LINE)
            f:SetWidth(width)
        end
        local function segments(g, left, width, buttons)
            at(g, left, width)
            local each = (width - 2 * SEG_EDGE - (#buttons - 1) * SEG_GAP) / #buttons
            -- The Ukrainian label for Best is longer than the labels beside it.
            local extra = F.Locale.current ~= "uk" and {}
                or buttons == UI.durations and { -4, -4, -4, 12 }
                or { 3, -7, 4 }
            local x0 = SEG_EDGE
            for i, b in ipairs(buttons) do
                local cell = each + (extra[i] or 0)
                b:ClearAllPoints()
                b:SetPoint("LEFT", g, "LEFT", x0, 0)
                b:SetWidth(cell)
                x0 = x0 + cell + SEG_GAP
                if b.fitLabel then
                    b:fitLabel()
                end
            end
        end
        local function stand(i, width)
            captions[i]:ClearAllPoints()
            captions[i]:SetPoint("LEFT", fields, "TOPLEFT", x, -FIELD_TOP - 9.7 + UI.theme.TEXT_LIFT)
            x = x + width + GAP
            if rules[i] then
                rules[i]:ClearAllPoints()
                rules[i]:SetPoint("LEFT", fields, "LEFT", x - GAP / 2, 0)
            end
        end
        at(UI.sellQty, x, QTY)
        stand(1, QTY)
        local hoursWidth = shared * 0.322 + (F.Locale.current == "uk" and 8 or 0)
        local wide, coins = shared * 0.305, shared * 0.695 - hoursWidth
        segments(modes, x, wide, { UI.saleModes[3], UI.saleModes[1], UI.saleModes[2] })
        local coin, left = (coins - 2 * NEAR) / 3.28, x + wide + BESIDE
        for i, box in ipairs(UI.sellCoins) do
            local width = i == 1 and coin * 1.28 or coin
            at(box, left, width)
            left = left + width + NEAR
        end
        stand(2, wide + BESIDE + coins)
        UI.sellCheck:ClearAllPoints()
        UI.sellCheck:SetPoint("LEFT", captions[2], "RIGHT", 5, -UI.theme.TEXT_LIFT)
        UI.sellPrice:ClearAllPoints()
        UI.sellPrice:SetPoint("LEFT", UI.sellCoins[1], "LEFT")
        segments(hours, x, hoursWidth, UI.durations)
        stand(3, hoursWidth)
        at(receive, x, RECEIVE)
        stand(4, RECEIVE)
    end
    -- The bar is taller on For sale, so the list and the chart over it stand higher there.
    local tall
    function UI.layoutSell(hidden)
        local height = hidden and UI.PAGE_FOOT or 66.7
        fields:SetShown(not hidden)
        UI.sellHide:SetParent(hidden and bar or UI.sellFoot)
        if height ~= tall then
            tall, widest = height, nil
            bar:SetHeight(height)
            local bottom = height + UI.PAGE_GAP
            local insight = UI.sellInsight.frame
            insight:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, bottom)
            insight:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -UI.STAT_CARD - UI.PAGE_GAP, bottom)
            list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, bottom + UI.DEAL_DETAIL + UI.PAGE_GAP)
        end
        UI.theme.variant(UI.sellHide, hidden and "primary" or nil, true)
        if hidden then
            bar.say(L("Hidden from For sale"))
            UI.barButton(UI.sellHide, true)
            UI.barButtons(bar, {}, { UI.sellHide })
        else
            bar.say("")
            local b = UI.sellHide
            b.labelHeight, b.labelPad, b.minWidth = 24, 20, 50
            b.fitWidth()
            layoutFields()
            UI.layoutSellButtons()
        end
    end
    UI.layoutSell(UI.sellView == "hidden")
end

-- An item of My items is picked: its current price is checked.
function UI.selectSell(item)
    if F.Trade.pendingPost then
        F.Trade.dismissPostWarning()
    end
    UI.sellSelected, UI.sellManual = item, nil
    UI.sellPrice:SetText("")
    if item and UI.sellView ~= "hidden" then
        -- An item a fresh full scan did not see has no lots: a search would get no answer.
        if not F.Scan.notListed(item.key) then
            F.Trade.checkPrice(item.key)
        end
        UI.common.putSuggested(UI.sellQty, item)
    end
    F.Engine.changed()
    UI.refresh()
end

-- Why an item is "AH / V": both routes for the `n` units held, as sums of the analytics, and what
-- the auction house is expected to bring once the chance it sells is counted.
--   AH      n x post - cut - deposits expected lost - cost = profit
--   Vendor  n x vendor price - cost = profit, at once
--   S       Sale chance of selling the n units at post during the chosen listing time (Trade.waySaleChance)
--   E       Market.expectedProfit: S x AH revenue after the cut + (1 - S) x (what is left - deposit)
--           - cost. Left is the vendor price or half of the AH revenue after the cut, whichever is
--           more: stock that did not sell before expiry brought that and a little over later
-- E above the vendor profit says the auction house pays for the wait; below it, the vendor.
function UI.choiceLines(item, w)
    local r = w.routes
    local a, v = r and r.auction, r and r.vendor
    if not (a and v) then
        return {}
    end
    local function m(x)
        return U.money(math.floor(math.abs(x) + 0.5))
    end
    local plan = w.plan
    local n = plan and plan.qty or math.max(1, item.count or 1)
    local q = w.display or w.quote or {}
    if plan and plan.price and not q.belowFloor then
        local listing = F.Market.sellRoutes(q, n, F.db.settings)
        a, v = listing.auction or a, listing.vendor or v
    end
    local post = q.belowFloor and q.marketPost or q.post or 0
    local lines = {}
    lines[#lines + 1] = gold("AH")
        .. " "
        .. string.format(
            "%d x %s = %s - %s %s - %s %s - %s %s = %s%s",
            n,
            U.money(post),
            m(a.revenue),
            L("cut"),
            m(a.cut),
            L("lost deposits"),
            m(a.lost),
            L("cost"),
            m(a.cost),
            a.profit < 0 and UI.common.minus() or "",
            m(a.profit)
        )
    lines[#lines + 1] = gold("Vendor")
        .. " "
        .. string.format(
            "%d x %s = %s - %s %s = %s%s, %s",
            n,
            U.money(q.vendor or 0),
            m(v.revenue),
            L("cost"),
            m(v.cost),
            v.profit < 0 and UI.common.minus() or "",
            m(v.profit),
            L("at once")
        )
    if q.planTitle then
        lines[#lines + 1] = gold(L("Site plan"))
            .. " "
            .. string.format(
                L("%s: sell at %s, not below %s"),
                tostring(q.planTitle),
                q.planTarget and U.money(q.planTarget) or "—",
                q.floor and U.money(q.floor) or "—"
            )
    end
    local saleChance = r.saleChance
    if plan and plan.price == post then
        saleChance = plan.chance
    elseif not r.both and post > 0 then
        saleChance = F.Trade.waySaleChance("auction", item.key, item.id, post, n)
    end
    if U.finite(saleChance) then
        local deposit = a.deposit or a.lost
        local net = a.revenue - a.cut
        local left = math.max(v.revenue, net * F.Market.UNSOLD_SHARE)
        local expected = F.Market.expectedProfit(net, a.cost, deposit, saleChance, v.revenue)
        local pace = a.perDay
                and a.perDay > 0
                and n / a.perDay <= 365
                and string.format(L("about %.1f days to sell %d"), n / a.perDay, n)
            or L("sales not measured")
        lines[#lines + 1] = gold("Expected")
            .. " "
            .. string.format(
                L("Sale chance %s x %s + (1 - Sale chance) x (%s left - %s deposit) - %s = %s%s (%s)"),
                UI.saleChanceText(saleChance),
                m(net),
                m(left),
                m(deposit),
                m(a.cost),
                expected < 0 and UI.common.minus() or "",
                m(expected),
                pace
            )
        lines[#lines + 1] = expected > v.profit
                and string.format(
                    L("The auction house is expected to bring %s more than a vendor, if you can wait."),
                    m(expected - v.profit)
                )
            or string.format(L("A vendor pays %s more than the auction house is expected to."), m(v.profit - expected))
    end
    return lines
end

-- Bag items for sale, or (hidden = true) the hidden items, also those no longer in the bags.
-- Second value: how many items Settings, Selling, Visibility keeps out of For sale.
local function sellItems(hidden)
    local positions = F.Engine.char().positions
    local items, byKey, slice, concealed = {}, {}, {}, {}
    local kept = 0
    for _, b in ipairs(F.AH.bagItems()) do
        local out = not hidden and not F.Trade.hidden(b.key) and concealed[b.key]
        if out == nil then
            out = F.Trade.concealed(b.key, b.id, slice) or false
            concealed[b.key] = out
            kept = kept + (out and 1 or 0)
        end
        if not out and F.Trade.hidden(b.key) == (hidden and true or false) then
            local merged = byKey[b.key]
            if merged then
                merged.count = merged.count + b.count
            else
                b.position = positions[b.key]
                items[#items + 1] = b
                byKey[b.key] = b
            end
        end
    end
    if hidden then
        for _, h in ipairs(F.Trade.hiddenItems()) do
            if not byKey[h.key] then
                local item = U.parseKey(h.key)
                items[#items + 1] = { key = h.key, id = item and item.id, count = 0, name = h.name, away = true }
            end
        end
    end
    table.sort(items, function(a, b)
        if (a.position ~= nil) ~= (b.position ~= nil) then
            return a.position ~= nil
        end
        return a.key < b.key
    end)
    return items, kept
end

function UI.common.concealedText(count)
    return string.format(L("%d items are kept out of this list by Settings > Selling > Visibility."), count)
end

-- Opens My items on the item `key` (Advisor -> Stock review); says so when the bags lack it.
function UI.sellStock(key)
    for _, item in ipairs(sellItems()) do
        if item.key == key then
            UI.show("sell")
            for i, e in ipairs(UI.sellTable.sorted or {}) do
                if e.key == key then
                    UI.sellTable.offset = i - 1 -- the list scrolls to it
                    item = e
                    break
                end
            end
            UI.selectSell(item)
            return true
        end
    end
    F.Engine.notify(F.Trade.bagCount(key) > 0 and not F.Trade.hidden(key) and "sell_concealed" or "not_in_bags")
    UI.refresh()
    return false
end

-- Snapshot the filtered table before a price reply can change its order. The scroll window
-- only holds a few rows, but the sorted table includes every row reachable by scrolling.
function UI.statusTargets(firstOnly)
    local section = UI.section
    local rows = UI.common.checkRows(section)
    if not rows or section == "shop" and UI.shopHidden then
        return nil, {}, false
    end
    if section == "crafting" then
        return section, F.Crafting.keys(rows, firstOnly), false
    end
    local scope = section == "deals" and "deals:" .. UI.filter or section
    local verify = section == "deals" or section == "shop"
    if section == "bids" then
        verify = F.Bids.check
    end
    local keys, seen = {}, {}
    local function add(key)
        if key and not seen[key] then
            keys[#keys + 1] = key
            seen[key] = true
        end
    end
    local function addItem(id)
        if id and id > 0 then
            add(F.AH.keyFor(id) or id)
        end
    end
    local now = F.Engine.clock()
    for _, row in ipairs(rows) do
        if section == "levelling" then
            if row.item then
                addItem(row.item)
            elseif row.recipe then
                addItem(row.recipe.item)
                for _, mat in ipairs(row.materials or {}) do
                    addItem(mat[1])
                end
            end
        elseif section == "bids" then
            if (not row.ends or row.ends > now) and F.Sellers.status(row) ~= "blocked" then
                add(row.key)
            end
        elseif section == "shop" then
            -- Classic also lists ignored items. Those rows have no purchase rule.
            if not row.blocked then
                add(row.key)
            end
        elseif section == "auctions" or section == "undercuts" then
            local auction = row.auction or row
            -- A lot in another house has no price to check from here.
            if not auction.sold and not auction.away then
                -- One the game has not named yet is counted and told by its ID, not passed over.
                add(auction.key or auction.id)
            end
        elseif not row.info then
            -- A bid or a trip in All is checked on its own page.
            add(row.key)
        end
        if firstOnly and keys[1] then
            break
        end
    end
    -- "Only deals ready to buy" hides an offer until its check, so the check has to reach the hidden ones.
    local waiting = section == "deals" and UI.dealView().unready or section == "bids" and UI.bidTable.unready
    for _, row in ipairs(waiting or {}) do
        if section == "deals" or F.Sellers.status(row) ~= "blocked" then
            add(row.key)
        end
    end
    return scope, keys, verify
end

function UI.hasStatusTargets()
    local _, keys = UI.statusTargets(true)
    return keys[1] ~= nil
end

UI.checkAllHint =
    "Checks the filtered table from top to bottom. On Deals it reads the listings of the first 100 offers, on a longer list the rest by price only."
UI.stopHint = "Ends the checks, a Buy next run, a sale to a merchant and a running scan. Prices already read stay."

-- The button reads Stop while it has work to end, and its tip says which of the two it is.
function UI.checkAllTip(b, anchor)
    UI.tip(b, function()
        return F.Deals.stoppingWork() and "Stop" or "Check all"
    end, function()
        return F.Deals.stoppingWork() and UI.stopHint or UI.checkAllHint
    end, anchor)
end

-- The click that turns the button leaves the pointer on it: the tip shown is told again.
function UI.checkAllCaption(b, stop)
    local caption = L(stop and "Stop" or "Check all")
    if b:GetText() == caption then
        return
    end
    b:SetText(caption)
    if b.fitWidth then
        b.fitWidth()
    end
    if GameTooltip and GameTooltip:IsShown() and GameTooltip:IsOwned(b) then
        b:GetScript("OnEnter")(b)
    end
end

function UI.checkBatch(scope, keys, verifyDeals, pricesOnly)
    local bulk = not UI.classic
        and verifyDeals == true
        and F.Deals.canBulk(scope, #keys)
        and (pricesOnly or not (IsShiftKeyDown and IsShiftKeyDown()))
    if pricesOnly and not bulk then
        return false
    end
    -- A large list asks for every price in one query first, which removes the offers that are gone.
    -- Then come the exact listings from the top: of the leading ten for Fast check (or Ctrl), of the
    -- first D.BULK_ALL for Check all. With ten there too, 42 of 52 offers stayed unchecked and read
    -- as skipped. Shift-click checks every listing one by one.
    local fast = pricesOnly or IsControlKeyDown and IsControlKeyDown()
    local live = bulk and (fast and F.Deals.BULK_LIVE or F.Deals.BULK_ALL) or nil
    local started = F.Deals.startBatch(scope, keys, verifyDeals, bulk, live)
    if started and started > 0 then
        F.Engine.message = nil
        UI.captureOrder(F.Deals.batch)
    end
    return started
end

function UI.checkStatuses(pricesOnly)
    local scope, keys, verifyDeals = UI.statusTargets()
    if not scope or #keys == 0 then
        return
    end
    UI.checkBatch(scope, keys, verifyDeals, pricesOnly)
    F.Engine.changed()
    UI.refresh()
end

-- A Best column's route, the same on My items and Crafting: AH green, Vendor orange, "AH / V" for
-- an open choice (Market.routeVerdict left it undecided). Nil for an unknown route.
function UI.routeLabel(way)
    if way == "undecided" then
        return UI.C.good .. L("AH") .. "|r / " .. UI.C.vendor .. L("V") .. "|r"
    end
    local r = UI.ROUTE[way]
    return r and r[1] .. L(r[2]) .. "|r" or nil
end

-- The auction house has a price for the item, but the cut and the deposits of lots that expire leave
-- nothing of it (an arrow at 1 copper), and no other route pays either.
function UI.common.lowValue(w)
    local q = w.name == "unknown" and w.quote
    return q and not q.guess and U.finite(q.post) and q.post > 0 or false
end
-- The routes whose Sale chance is the auction house's.
function UI.common.sellsOnAH(w)
    return w.name == "auction" or w.name == "undecided" or UI.common.lowValue(w)
end

-- Sale chance of the route a row shows (Trade.waySaleChance): of the product or the materials when it is crafted
-- or disenchanted. Nothing for a hidden item that left the bags.
function UI.common.rowSaleChance(item, w)
    if item.away then
        return nil, false
    end
    if w.plan and (w.plan.manual or UI.common.sellsOnAH(w) and w.name ~= "undecided") then
        return w.plan.chance, w.plan.approx
    end
    local q = w.quote
    return F.Trade.waySaleChance(w.name, item.key, item.id, q and not q.guess and q.post, item.count)
end

-- My items' Best column: the route alone (its price is in Sells at).
local function routeText(w)
    local route = w.name ~= "undecided" and UI.ROUTE[w.name]
    local label = route and L(route[2]) or UI.routeLabel(w.name)
    if not label then
        -- No auction price yet but a guess or a merchant's price: the likely route, greyed with a
        -- "?" so the row is never empty (the merchant's list and Post AH-worthy do not act on it).
        local q = w.quote
        if
            UI.common.lowValue(w)
            or q and U.finite(q.net) and q.net > 0 and not (U.finite(q.vendor) and q.vendor >= q.net)
        then
            return UI.C.dim .. L("AH") .. "?|r"
        elseif q and U.finite(q.vendor) and q.vendor > 0 then
            return UI.C.dim .. L("Vendor") .. "?|r"
        end
        return "—"
    end
    return label .. UI.common.craftShare(w)
end

-- Whether some units of a row wait for the player to choose between the auction house and a merchant.
function UI.common.choiceOpen(w)
    return w.name == "undecided" or w.vendorUnits ~= nil
end

-- The hover of the Note cell of such a row: what to choose and what happens until then.
function UI.common.choiceTip(owner, w)
    if not GameTooltip or not w or not UI.common.choiceOpen(w) then
        return
    end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(L("Choose a route"), 1, 0.38, 0.38, 1, true)
    if w.vendorUnits then
        GameTooltip:AddLine(
            string.format(
                L(
                    "Sell to vendor takes %d of %d: those you bought for a merchant. The others may bring more on the auction house. Select the item and press Choose vendor to sell them all to a merchant, or Choose AH."
                ),
                w.vendorUnits,
                w.count
            ),
            1,
            1,
            1,
            true
        )
    else
        GameTooltip:AddLine(
            L(
                "The auction house and a vendor both pay, and neither is clearly better. Select the item and press Choose AH or Choose vendor."
            ),
            1,
            1,
            1,
            true
        )
        GameTooltip:AddLine(
            L("Until a route is chosen, the item is not offered at a vendor and Post AH-worthy skips it."),
            1,
            0.82,
            0,
            true
        )
    end
    UI.tipShow(GameTooltip)
end

-- Behind "Craft" and "Vendor": how many units go that way, when that is not the whole stack.
function UI.common.craftShare(w)
    local units = w.name == "craft" and w.quote and w.quote.craftUnits or w.vendorUnits
    return units and units < (w.count or 0) and " (" .. units .. ")" or ""
end

-- What one unit sells for on a route: the auction house's price (the one the Price each box
-- gets) or what a vendor pays. Nil when the route has no price.
local function routePrice(w, way)
    if w.plan and (way == "auction" or w.plan.manual and way == w.name) then
        return w.plan.price
    end
    local q = w.quote
    if not q then
        return nil
    end
    if way == "vendor" then
        return U.finite(q.vendor) and q.vendor > 0 and q.vendor or nil
    elseif way == "auction" then
        return not q.guess and U.finite(q.post) and q.post > 0 and q.post or nil
    elseif way == "craft" then
        return U.finite(q.craft) and q.craft > 0 and q.craft or nil
    elseif way == "disenchant" then
        return U.finite(q.disenchant) and q.disenchant > 0 and q.disenchant or nil
    end
end
-- The Sells at column: one unit's price on the chosen route, both when the player still has to
-- choose; a guess (no auction price yet) greyed with "~". The profit is on hover and below.
local function priceText(w)
    if w.plan and w.plan.manual then
        return w.plan.price and U.money(w.plan.price) or "—"
    end
    if w.name == "undecided" then
        local a, v = routePrice(w, "auction"), routePrice(w, "vendor")
        -- This is the only Sells at value that prints two prices in one cell. Use the
        -- compact table coin art so both routes stay inside the fixed column.
        return (a and U.tableMoney(a) or "—") .. " / " .. (v and U.tableMoney(v) or "—")
    end
    local x = routePrice(w, w.name)
    if not x and w.name == "unknown" and w.quote then
        local q = w.quote
        local unit = U.finite(q.post) and q.post > 0 and q.post or U.finite(q.vendor) and q.vendor > 0 and q.vendor
        if unit then
            return UI.C.dim .. "~|r" .. U.money(unit)
        end
    end
    return x and U.money(x) or "—"
end
local function sortPrice(w)
    if w.plan and w.plan.manual then
        return w.plan.price
    end
    if w.name == "undecided" then
        return math.max(routePrice(w, "auction") or -math.huge, routePrice(w, "vendor") or -math.huge)
    end
    return routePrice(w, w.name)
end

-- The Note column's word for how stock came: the strategy it was bought for (F.STRATEGIES), else
-- its mode.
UI.STRATEGY_NOTE = { other = "other" }
for _, st in ipairs(F.STRATEGIES) do
    UI.STRATEGY_NOTE[st.id] = st.note
end
local STRATEGY_NAME = { other = "Other" }
for _, st in ipairs(F.STRATEGIES) do
    STRATEGY_NAME[st.id] = st.id == "bid" and "Bid" or st.label
end

function UI.saleMode()
    return F.Trade.saleSetting()
end

-- The hint of a price mode (quick, auto or patient): what it aims at, and what it asks now for the item in
-- the post row.
local MODE_TIPS = {
    quick = "The most money if it has to sell soon. Goes in front of the cheapest seller when that sells sooner. Your minimum still applies.",
    auto = "The most money for one listing. Compares the prices between the other sellers by Sale chance, lost deposits and what unsold stock is still worth.",
    patient = "The highest price likely to sell if you post again for 3 days, or one the item was at on half of the last 14 days.",
}
-- Why a mode asks more than the market: the player's minimum, and the setting it comes from.
function UI.common.minimumNote(item, plan)
    local note = string.format(
        L("Your minimum is %s, above the %s the market allows now."),
        U.money(plan.minimum),
        U.money(plan.market)
    )
    local p = F.Engine.char().positions[item.key]
    local _, source = F.Trade.floorFor(item)
    local s = F.db.settings
    local function setting(key)
        return F.Market.unit(s, key) == "exact" and U.money(s[key]) or UI.pct(s[key]) .. "%"
    end
    local why
    if source == "cost" and p then
        why = string.format(
            L("It returns the %s you paid for each after the cut, with your Minimum profit of %s (Settings > Selling)."),
            U.money(math.floor(F.Data.paidUnit(p) + 0.5)),
            setting("sellMinReturn")
        )
    elseif source == "percent" then
        local exact = F.Market.unit(s, "minPricePercent") == "exact"
        why = exact and L("It is your Price floor (Settings > Selling).")
            or string.format(
                L("It is your Price floor: %s of the usual price (Settings > Selling)."),
                setting("minPricePercent")
            )
    end
    return why and note .. " " .. why or note
end
function UI.common.modeTip(mode, item, qty)
    local text = L(MODE_TIPS[mode])
    local plan = item and F.Trade.modePlan(item, qty)
    if not plan then
        return text
    end
    local price, hours = plan.best, plan.horizon
    local minimum = plan.minimum and UI.common.minimumNote(item, plan)
    if minimum and plan.soon == plan.minimum and plan.best == plan.minimum and not plan.patient then
        return text .. "\n\n" .. minimum .. " " .. L("Best, Quick and Patient all ask it.")
    end
    if mode == "quick" then
        price, hours = plan.soon, F.Trade.DURATION_HOURS[plan.fixed or 2]
    elseif mode == "patient" then
        price, hours = plan.patient, F.Trade.PATIENT_HOURS
        if not price then
            return text .. "\n\n" .. L("No higher price holds for this item now, so it asks the same as Best.")
        end
    end
    local now = string.format(L("Now: %s each"), U.money(price))
    if mode == "patient" and plan.patientDays then
        now = now
            .. " • "
            .. string.format(L("at this price or higher on %d of %d days"), plan.patientDays, plan.patientKnown)
    else
        local chance = F.Deals.saleChanceOf(plan.key, price, plan.qty, nil, nil, hours)
        if U.finite(chance) then
            now = now .. " • " .. string.format(L("Sale chance %s in %d h"), UI.pctText(chance), hours)
        end
    end
    if mode == "quick" and price == plan.best then
        now = now .. "\n" .. L("Best asks the same now.")
    end
    if minimum and price == plan.minimum then
        now = now .. "\n" .. minimum
    end
    return text .. "\n\n" .. now
end

-- All four selling pages share these chips, even when My auctions is
-- opened directly. Count distinct item keys the same way the sale list
-- merges stacks. Hidden items still have a row while out of the bags.
local function saleChips(saleCount)
    if not UI.menuKids or UI.menuGroup ~= UI.groupOf("sell:sale") then
        return
    end
    saleCount = saleCount or F.Advisor.forSale()
    local changed = false
    local function count(id, name, n)
        local row = UI.menuKids[id]
        if not row then
            return
        end
        if UI.theme and UI.theme.chipCount then
            if rawget(row, "count") == n and row.label:GetText() == L(name) then
                return
            end
            row.label:SetText(L(name))
            UI.theme.chipCount(row, n)
        else
            row.label:SetText(L(name) .. " (" .. n .. ")")
        end
        changed = true
    end
    count("sell:sale", "For sale", saleCount)
    count("sell:hidden", "Hidden", #F.Trade.hiddenItems())
    if changed and UI.chips and UI.layoutChips then
        UI.layoutChips(UI.chips)
    end
end

-- The sale route of each item and the Sale chance of it, both worked out once for one drawing of the page: the
-- rows are sorted by them and then written. `slice`: the drawing's own state, whose Post all takes the routes.
function UI.common.saleWays(slice)
    local ways, saleChances = {}, {}
    local way
    -- The comparison with a vendor still uses the market price. A
    -- different asking price belongs only to the posting preview.
    local function preview(w, item)
        local plan, q = w.plan, w.quote
        if not plan or not plan.price or not q or q.post == plan.price or q.belowFloor then
            return
        end
        local deposit = F.Trade.depositFor(item.key, plan.qty, plan.duration) or 0
        local lost = U.finite(plan.chance) and (1 - plan.chance) * deposit / plan.qty or 0
        local net = F.Market.net(plan.price, 1) - math.floor(lost + 0.5)
        w.display = setmetatable({
            post = plan.price,
            net = net,
            value = net,
            lost = lost,
            deposit = deposit / plan.qty,
            guess = false,
            profit = q.cost and net - q.cost,
        }, { __index = q })
    end
    -- Sale chance of the row's route; a gear ending with no sales of its own takes the one of the item's
    -- other endings (approx).
    local approximate = {}
    local function saleChanceOf(item)
        if saleChances[item.key] == nil then
            local saleChance, approx = UI.common.rowSaleChance(item, way(item))
            approximate[item.key] = approx
            saleChances[item.key] = U.finite(saleChance) and saleChance or false
        end
        return saleChances[item.key] or nil, approximate[item.key] or false
    end
    function way(item)
        local w = ways[item.key]
        if not w then
            -- Each route judged apart: "AH / V" (undecided) when the two both pass their
            -- thresholds and the player has not chosen one.
            local name, value, quote, routes, chosen, strategy = F.Trade.sellWay(item.key, item.id, item.count, slice)
            local p = item.position
            w = { name = name, value = value, quote = quote, routes = routes, chosen = chosen, strategy = strategy }
            w.count = item.count
            if name == "vendor" and not item.away then
                local units = F.Trade.vendorShare(item.key, item.id, item.count)
                w.vendorUnits = units < item.count and units or nil
            end
            local selected = UI.sellSelected and UI.sellSelected.key == item.key and UI.sellView ~= "hidden"
            local manual = selected and UI.sellManual and (U.parseMoney(UI.sellPrice:GetText()) or 0) or nil
            if not item.away and (manual or quote and not quote.guess and (selected or UI.common.sellsOnAH(w))) then
                local qty = selected and UI.common.sellQuantity(item)
                local unit = quote and not quote.guess and (quote.market or quote.post) or nil
                w.plan = F.Trade.salePlan(item, qty or item.count, unit, quote and quote.floor, manual, slice)
                if selected and not qty then
                    w.plan.chance = nil
                end
                if selected or UI.common.sellsOnAH(w) then
                    preview(w, item)
                end
            end
            w.cost = p
                    and U.finite(p.cost)
                    and U.finite(p.qty)
                    and p.qty > 0
                    and p.cost / p.qty * math.min(item.count or 0, p.qty)
                or 0
            ways[item.key] = w
            if slice then
                slice.posting[item.key] = w
            end
        end
        return w
    end
    return way, saleChanceOf
end

-- Whether the player may still choose between the auction house and a merchant: both pay, the player chose
-- before, or the strategy the item was bought for holds one of the two.
function UI.common.routeOpen(w)
    local routes = w.routes
    local held = routes and routes.preferred and routes.auction and routes.vendor
    return not not (w.name == "undecided" or w.chosen or held)
end

-- What the selected item's lines say between its route and its price.
function UI.common.saleNotes(lines, item, w, price)
    if item.position and item.position.mode == "vendor" and w.name == "vendor" then
        lines[#lines + 1] = L("Bought as a vendor deal: sell it to any vendor (button at the merchant).")
    end
    if price and not F.Trade.prices[item.key] and F.Scan.notListed(item.key) then
        lines[#lines + 1] = string.format(L("Nobody listed it at the last full scan (%s)."), UI.age(F.Scan.last.at))
    elseif price and F.Trade.noAnswer[item.key] and not F.Trade.prices[item.key] then
        lines[#lines + 1] = L("The auction house did not answer the check: nobody seems to sell it.")
    end
    lines[#lines + 1] = UI.common.quantityNote(item)
    local fails = UI.common.failsNote(item.key)
    if fails then
        lines[#lines + 1] = UI.C.warn .. fails .. "|r"
    end
end

-- Puts a suggested price into the price box, unless the player typed one.
function UI.common.suggestPrice(amount)
    local suggested = U.plainMoney(amount)
    local typing = UI.sellPrice.HasFocus and UI.sellPrice:HasFocus()
    local shown = UI.sellPrice:GetText()
    if not UI.sellManual and not typing and (shown == "" or shown == UI.sellPriceAuto) and shown ~= suggested then
        UI.sellPrice:SetText(suggested)
        UI.sellPriceAuto = suggested
    end
end

-- Where the suggested price comes from, as F.Trade.suggest gave it: the price, the least the player takes, the
-- cheapest other seller, the reason, and how many cheaper lots (from `lowest`) set no price.
function UI.common.priceLines(lines, item, price, floor, cheapest, why, passed, lowest)
    local decoy = F.Trade.decoy(item)
    if decoy then
        lines[#lines + 1] = UI.C.gold .. decoy .. "|r"
    end
    if F.Deals.pending(item.key) then
        -- A check is on the way: the price shown is the last one known.
        lines[#lines + 1] = UI.C.gold .. L("Reading current listings...") .. "|r"
    end
    if F.Trade.GUESSES[why] and UI.sellPrice.SetTextColor then
        UI.sellPrice:SetTextColor(1, 0.82, 0)
    elseif UI.sellPrice.SetTextColor then
        UI.sellPrice:SetTextColor(1, 1, 1)
    end
    -- Every suggestion names the price the box gets: never below the global floor.
    if why == "normal" and cheapest then
        lines[#lines + 1] = gold("Price")
            .. " "
            .. string.format(
                L("The cheapest other seller asks %s, above the maximum. Suggested: %s."),
                U.money(cheapest),
                U.money(math.max(price, floor or 0))
            )
    elseif UI.FALLBACK_TEXT[why] then
        lines[#lines + 1] = gold("Price")
            .. " "
            .. string.format(L(UI.FALLBACK_TEXT[why]), U.money(math.max(price, floor or 0)))
        if F.Trade.GUESSES[why] then
            lines[#lines + 1] = UI.C.gold
                .. L(
                    "This is a guess: check the price, change it if needed and press Post. Post next bought and Post all skip guessed prices."
                )
                .. "|r"
        end
    elseif cheapest and (passed or 0) > 0 then
        lines[#lines + 1] = gold("Price")
            .. " "
            .. string.format(
                L("%d listed from %s sell within the hour and set no price. Next seller: %s each. Suggested: %s."),
                passed,
                U.money(lowest),
                U.money(cheapest),
                U.money(math.max(price, floor or 0))
            )
    else
        lines[#lines + 1] = gold("Price")
            .. " "
            .. (
                cheapest
                    and string.format(
                        L("Cheapest other seller: %s each. Suggested: %s."),
                        U.money(cheapest),
                        U.money(math.max(price, floor or 0))
                    )
                or L("Nobody else sells it now. Suggested: the usual asking price.")
            )
    end
end

-- Why there is no price to suggest, and what would give one.
function UI.common.noPriceLine(item)
    if F.Deals.search and F.Deals.search.key == item.key then
        return L("Reading current listings...")
    elseif F.Deals.pending(item.key) then
        return L("queued")
    elseif F.Trade.prices[item.key] and F.Engine.clock() - F.Trade.prices[item.key].at <= 300 then
        return L(
            "Nobody sells it on the auction house now and Forever Flip knows no price for it. Type a price and press Post; it is remembered for the next time."
        )
    elseif F.Trade.noAnswer[item.key] and F.Engine.clock() - F.Trade.noAnswer[item.key] <= 300 then
        return L("The auction house did not answer the check. Press Check price again, or type a price and press Post.")
    else
        return L("Press Check price to read the current listings.")
    end
end

-- What stands below the player's minimum while the cheapest seller asks more than it, or nil: Ignore prices above
-- leaves that seller out, so the usual price counts. The market itself is not below the minimum then.
function UI.common.ignoredSeller(price, floor, cheapest, why)
    if why ~= "normal" or not (price and floor and cheapest) or price >= floor or cheapest < floor then
        return nil
    end
    return string.format(
        L(
            "Only the usual price of %s is below your minimum: the cheapest seller asks %s, more than Settings > Selling > Ignore prices above allows."
        ),
        U.money(price),
        U.money(cheapest)
    )
end

-- What the market says of the price asked: what buyers paid, how many a day, a better time, and the least the
-- player takes after the cut.
function UI.common.marketLines(lines, item, price, floor, cheapest, why)
    local h = F.Data.market(F.db, F.Engine.scope()).history[item.key]
    -- What buyers really paid (sales seen between full scans), and how much sells a day at the price.
    local sale = h and F.Market.salePrice(h)
    local asking = U.parseMoney(UI.sellPrice:GetText()) or price
    local demand = asking
        and h
        and F.Deals.rateOf(item.key, h, asking, F.Engine.clock(), tonumber(UI.sellQty:GetText()))
    local market = {}
    if sale then
        market[#market + 1] = string.format(L("buyers paid about %s lately"), U.money(sale))
    end
    if demand and demand.known then
        local source = UI.rateSource(demand)
        local rate = UI.perDayText(demand.perDay, F.Market.quality(h, asking, F.Engine.clock()), demand)
        market[#market + 1] = string.format(L("at %s about %s a day sell"), U.money(asking), rate)
            .. (source and " (" .. source .. ")" or "")
    end
    if #market > 0 then
        lines[#lines + 1] = gold("Market") .. " " .. table.concat(market, "; ") .. "."
    end
    if demand and demand.siteAt then
        lines[#lines + 1] = UI.siteDemandNote()
    end
    local timing = h and F.Market.timing(h, F.Engine.clock())
    if timing and timing.ready and timing.now <= 0.95 and timing.spread >= 0.08 then
        local better = timing.preliminary and L("Site estimate: the price is usually higher at this time: %s.")
            or L("The price is usually higher at this time: %s. Posting then may pay more.")
        lines[#lines + 1] = string.format(better, UI.slotName(timing.high))
    end
    if floor then
        lines[#lines + 1] = string.format(
            L("Minimum after the %d%% cut, margin and settings: %s each."),
            UI.pct(F.Market.CUT),
            U.money(floor)
        )
        if price and price < floor then
            local ignored = UI.common.ignoredSeller(price, floor, cheapest, why)
            lines[#lines + 1] = (ignored and UI.C.warn or UI.C.bad)
                .. (ignored or L(
                    "The market is below your minimum: wait, change the settings, or choose another sale route."
                ))
                .. "|r"
        end
    end
end

local function refreshSell(slice)
    local hiddenView = UI.sellView == "hidden"
    local way, saleChanceOf = UI.common.saleWays(slice)
    -- The bags are read once for the view shown (each read walks every bag slot).
    local shown, concealed = sellItems(hiddenView)
    if UI.sellSelected then
        local found
        for _, it in ipairs(shown) do
            if it.key == UI.sellSelected.key then
                found = it
                break
            end
        end
        if found then
            UI.sellSelected = found
            if not hiddenView then
                UI.common.followSuggested(UI.sellQty, found)
            end
        else
            UI.clearSellSelection()
        end
    end
    local items = UI.sellTable.sort(shown, function(item, column)
        if column == 1 then
            return item.name or U.linkName(item.link) or nameOf(item.key)
        elseif column == 2 then
            return item.count
        elseif column == 3 then
            return UI.common.paidPrice(item)
        elseif column == 8 then
            return item.position and item.position.mode
        end
        local w = way(item)
        if column == 4 then
            return w.name
        elseif column == 5 then
            return sortPrice(w)
        elseif column == 6 then
            return w.plan and w.plan.patient
        elseif column == 7 then
            return (saleChanceOf(item))
        end
    end)
    saleChips(not hiddenView and #shown)
    UI.sellHide:SetText(L(hiddenView and "Show again" or "Hide"))
    UI.routeReset:Hide()
    UI.sellHide:SetEnabled(UI.sellSelected ~= nil)

    for i, r in ipairs(UI.sellTable.rows) do
        local item = items[i]
        if item then
            r.item, r.offersKeep = item, true
            UI.bindRowItem(r, item.key, item.link, item.count)
            r.icon:SetTexture(icon(item.id))
            -- nameOf: a bag link named "[]" (the item not loaded, as during a scan) showed as "|...".
            local linked = U.linkName(item.link) and UI.common.withLevel(item.key, item.link)
            r.name:SetText(linked or nameOf(item.key, nil, item.name))
            r.cols[1]:SetText(item.away and "—" or item.count)
            local p = item.position
            -- Best is the route alone, Sells at one unit's price on it (both routes while the
            -- player has to choose); both explain themselves on hover. Sale chance is the route's: a vendor
            -- buys at once.
            local w = way(item)
            r.bestWay = w
            r.bestName = item.name or U.linkName(item.link) or nameOf(item.key)
            r.cols[2]:SetText(UI.common.paidText(item, S.rowMoney))
            r.cols[3]:SetText(routeText(w))
            local price = priceText(w)
            local patient = w.plan and w.plan.patient
            local active = w.plan and w.plan.price and (w.plan.manual or UI.common.sellsOnAH(w))
            r.cols[4]:SetText(active and UI.C.good .. price .. "|r" or price)
            r.cols[5]:SetText(patient and U.money(patient) or "—")
            local ready = w.name == "vendor" and "Sell to vendor"
                or w.name == "craft" and "Craft"
                or w.name == "disenchant" and "Disenchant"
                or routePrice(w, w.name) and "Ready"
                or UI.common.lowValue(w) and "Low value"
                or "No price"
            UI.showSaleChance(r, 6, saleChanceOf(item))
            if hiddenView then
                r.cols[7]:SetText(item.away and L("Not in the bags") or L("Hidden"))
            elseif UI.common.choiceOpen(w) then
                r.cols[7]:SetText(UI.C.bad .. L("Choose") .. "|r")
            elseif w.chosen then
                r.cols[7]:SetText(L("Your choice"))
            else
                -- The Deals strategy it was bought for (it holds the route, Trade.boughtWay), else
                -- how it came; the header's tooltip says what each means.
                local s = w.routes and w.routes.strategy or w.strategy or p and p.mode
                r.cols[7]:SetText(L(STRATEGY_NAME[s] or ready))
            end
            if UI.sellSelected and UI.sellSelected.key == item.key then
                r.selected:Show()
                UI.sellSelected = item
            else
                r.selected:Hide()
            end
            r:Show()
        else
            r.item = nil
            UI.bindRowItem(r)
            r:Hide()
        end
    end
    local empty = UI.sellTable.empty
    if #items == 0 then
        if hiddenView then
            UI.sellTable.explain(
                L(
                    "No hidden items. Select an item under For sale and press Hide to keep it out of the list and out of Post all."
                ),
                UI.pageStep("For sale", "sell:sale")
            )
        elseif concealed > 0 then
            UI.sellTable.explain(UI.common.concealedText(concealed), UI.pageStep("Settings", "settings:safety"))
        else
            UI.sellTable.explain(
                L("No items in your bags can be sold on the auction house."),
                UI.pageStep("Open Deals", "deals:all")
            )
        end
    else
        empty:Hide()
    end
    -- The post row stays interactive on Hidden. Refresh selected cells
    -- there too, and clear the previous item's automatic duration.
    for _, b in ipairs(UI.durations) do
        b:SetText(L(UI.durationLabel(b.value)))
        UI.theme.variant(b, F.db.settings.duration == b.value and "seg-on" or "seg", true)
    end
    for _, b in ipairs(UI.saleModes) do
        UI.theme.variant(b, not UI.sellManual and UI.saleMode() == b.mode and "seg-on" or "seg", true)
    end
    local plan = not hiddenView and UI.sellSelected and way(UI.sellSelected).plan
    local atMinimum = plan and not plan.manual and plan.minimum and plan.price == plan.minimum
    local caption = L("Price per unit")
    if atMinimum then
        caption = caption .. ": " .. floorSetting(UI.sellSelected)
    end
    caption = UI.theme.caps(caption)
    UI.sellPriceCaption:SetText(atMinimum and UI.C.warn .. caption .. "|r" or caption)
    local measured = UI.measure(UI.sellTable, UI.sellView, "Estimated gross", function(entry)
        if entry.away then
            return 0
        end
        local w = way(entry)
        local unit = routePrice(w, w.name)
        return entry.count, unit and unit * entry.count
    end)
    if hiddenView then
        UI.sellBox.set({
            measured
                or UI.sellSelected and L("Show again puts the item back in the list and in Post all.")
                or L(
                    "Hidden items are not shown for sale and Post all and Post next bought skip them. Select one to return it."
                ),
        }, "hidden")
        UI.postButton.gate(false)
        UI.sellCheck:Disable()
        UI.chooseAH:Hide()
        UI.chooseVendor:Hide()
        UI.refreshPostAll(slice)
        return
    end
    UI.refreshPostAll(slice)
    local item = UI.sellSelected
    if not item then
        UI.sellBox.set({
            measured or L("Select an item. Its current listings are read to suggest a price."),
            #items > 0 and concealed > 0 and UI.common.concealedText(concealed) or nil,
        }, "empty")
        UI.postButton.gate(false)
        UI.sellCheck:Disable()
        UI.chooseAH:Hide()
        UI.chooseVendor:Hide()
        return
    end
    UI.sellCheck:SetEnabled(not F.Deals.pending(item.key) and not F.Trade.busy() and not F.Scan.blocking())
    -- One sum for the page, the tooltip and the Best column (F.Trade.quote, through way()); read
    -- first, it also takes the prices of a full scan up to 5 minutes old.
    way(item)
    local price, floor, cheapest, why, passed, lowest = F.Trade.suggest(item)
    -- Best and why come first: the reason for the route is what the footer is read for. The
    -- routes follow the price lines (UI.bestLines).
    local w = way(item)
    local verdict, routes = UI.bestLines(w)
    local open = UI.common.routeOpen(w)
    UI.chooseAH:SetShown(open)
    UI.chooseVendor:SetShown(open)
    UI.chooseAH:SetEnabled(not (w.chosen and w.name == "auction"))
    UI.chooseVendor:SetEnabled(not (w.chosen and w.name == "vendor"))
    UI.routeReset:SetShown(F.Trade.routeChoice(item.key) ~= nil)
    local lines = {}
    lines[#lines + 1] = UI.rivalLine(item.key)
    for _, line in ipairs(verdict) do
        lines[#lines + 1] = line
    end
    -- Both routes pay and the player decides (or decided): the sums of each (UI.choiceLines).
    if open then
        for _, line in ipairs(UI.choiceLines(item, w)) do
            lines[#lines + 1] = line
        end
    end
    UI.common.saleNotes(lines, item, w, price)
    if price then
        UI.common.suggestPrice(w.plan and w.plan.price or math.max(price, floor or 0))
        UI.common.priceLines(
            lines,
            item,
            w.plan and not w.plan.manual and w.plan.price or price,
            floor,
            cheapest,
            why,
            passed,
            lowest
        )
    else
        lines[#lines + 1] = UI.common.noPriceLine(item)
    end
    for _, line in ipairs(routes) do
        lines[#lines + 1] = line
    end
    UI.common.marketLines(lines, item, price, floor, cheapest, why)
    if measured then
        table.insert(lines, 1, measured)
    end
    UI.sellBox.set(lines, measured or item.key)
    local qty = UI.common.sellQuantity(item)
    UI.postButton.gate(qty ~= nil and UI.sellPrice:GetText() ~= "", true)
    local wanted = U.parseMoney(UI.sellPrice:GetText())
    local caption, over = UI.common.postCaption(item, qty, wanted)
    UI.postButton:SetText(caption)
    UI.postButton.limits = over and UI.common.limitText(over, wanted) or nil
end

-- The hover of Post and Post next: what this post brings and what stands against it. Beyond the selling
-- limits it opens with them (UI.common.limitText: the title, what a click does, a line for each).
function UI.common.postTip(b)
    local approve = rawget(b, "approve")
    local limits = approve and approve.text or rawget(b, "limits")
    local card = { title = b:GetText(), rows = {} }
    local rows = card.rows
    local function add(label, value)
        if value then
            rows[#rows + 1] = { label, value }
        end
    end
    local function note(said, tone)
        if said then
            rows[#rows + 1] = { said, tone = tone }
        end
    end
    local function gap()
        rows[#rows + 1] = { gap = true }
    end
    if limits then
        local n = 0
        for line in (limits .. "\n"):gmatch("(.-)\n") do
            n = n + 1
            if n == 1 then
                card.title = line
            elseif n == 2 then
                card.lead = line
            else
                note(line)
            end
        end
        gap()
    end
    local item, price = UI.sellSelected, U.parseMoney(UI.sellPrice:GetText())
    local qty = item and UI.common.sellQuantity(item)
    if item then
        if not qty then
            return card
        end
    else
        item, qty, price = nextItem, nextQty, nextPrice
        if not item then
            note(L("Select an item. Its current listings are read to suggest a price."))
            return card
        end
        if not limits then
            add(L("Item"), nameOf(item.key, item.link))
        end
    end
    local now = F.Engine.clock()
    local name, _, quote = F.Trade.sellWay(item.key, item.id, item.count)
    local w, q = { name = name, quote = quote }, quote or {}
    if not U.finite(price) or price <= 0 or not U.finite(qty) or qty < 1 then
        note(
            F.Deals.pending(item.key) and L("Reading current listings...")
                or L("Press Check price to read the current listings, or type a price.")
        )
        return card
    end
    local net = F.Market.net(price, qty)
    if qty > 1 then
        add(L("Quantity"), tostring(qty))
        add(L("Price per unit"), U.money(price))
    else
        add(L("Price"), U.money(price))
    end
    add(string.format(L("Cut %d%%"), UI.pct(F.Market.CUT)), UI.common.minus() .. U.money(qty * price - net))
    add(L("You receive"), U.money(net))
    local d = F.Trade.durationFor(item.key, qty, price)
    add(L("Duration"), string.format(L("%d h"), F.Trade.DURATION_HOURS[d]))
    local chance, approx = F.Deals.saleChanceOf(item.key, price, qty, now, nil, F.Trade.DURATION_HOURS[d])
    if U.finite(chance) then
        add(L("Sale chance"), (approx and "~" or "") .. UI.saleChanceText(chance))
    end
    local deposit = F.Trade.depositFor(item.key, qty, d)
    add(L("Deposit"), deposit and U.money(deposit))
    if U.finite(q.cost) and q.cost > 0 then
        local cost = math.floor(q.cost * qty + 0.5)
        local _, _, why = F.Data.paidEach(F.Engine.char(), item.key)
        local lost = why and math.floor(why.lost * qty + 0.5) or 0
        gap()
        add(L("You paid"), U.money(cost - lost))
        add(L("Lost deposits"), lost > 0 and U.money(lost))
        add(L("Profit"), UI.signed(net - cost))
    end
    gap()
    local suggested, floor, cheapest, why = F.Trade.suggest(item)
    add(L("Cheapest seller"), cheapest and U.money(cheapest))
    local h = F.Data.market(F.db, F.Engine.scope()).history[item.key]
    local paid = h and F.Market.salePrice(h)
    add(L("Buyers paid lately"), paid and "~" .. U.money(paid))
    local demand = h and F.Deals.rateOf(item.key, h, price, now)
    if demand and demand.known then
        add(L("Est./day"), UI.perDayText(demand.perDay, F.Market.quality(h, price, now), demand))
    end
    add(L("Merchant pays"), U.finite(q.vendor) and q.vendor > 0 and U.money(q.vendor))
    add(L("Your minimum"), floor and U.money(floor))
    gap()
    if floor and suggested and suggested < floor then
        local ignored = UI.common.ignoredSeller(suggested, floor, cheapest, why)
        note(
            ignored or L("The market is below your minimum: wait, change the settings, or choose another sale route."),
            ignored and "warn" or "bad"
        )
    end
    if w.name == "vendor" then
        note(L("A merchant is the better way to sell this item now."), "warn")
    end
    note(F.Trade.decoy(item), "warn")
    note(UI.common.failsNote(item.key), "warn")
    note(UI.rivalLine(item.key))
    if F.Trade.GUESSES[why] then
        note(L("The price is a guess, because nobody sells the item now. Check it before you post."), "warn")
    end
    note(UI.common.quantityNote(item), "dim")
    note(L("The deposit comes back only if the item sells."), "dim")
    return card
end

function UI.refreshSell()
    local slice = { posting = {}, quotes = {}, ways = {} }
    refreshSell(slice)
    UI.layoutSellButtons()
    nextItem, nextQty, nextPrice = previewNext(UI.refreshPostNext(slice))
    local item = UI.sellSelected
    UI.postButton:SetShown(item ~= nil)
    UI.postNext:SetShown(item == nil)
    UI.layoutSell(UI.sellView == "hidden")
    -- Chart counts refer to all matching stacks in the bags. The hints
    -- below refer only to the part of them eligible for the next listing.
    local rows = UI.sellTable.sorted or {}
    local shown = item or rows[1]
    if nextItem then
        shown = nextItem
        for _, row in ipairs(rows) do
            if row.key == nextItem.key then
                shown = row
                break
            end
        end
    end
    if not item then
        UI.showSellPrice(U.finite(nextPrice) and nextPrice > 0 and nextPrice or 0)
    end
    if UI.sellQtyGhost then
        local stack = not item and nextQty or 0
        UI.sellQtyGhost:SetText(stack > 0 and tostring(stack) or "")
        UI.sellQtyGhost:SetShown((UI.sellQty:GetText() or "") == "")
    end
    local lot = item and UI.common.sellQuantity(item) or not item and nextQty or nil
    local each = item and U.parseMoney(UI.sellPrice:GetText()) or not item and nextPrice or nil
    local priced = U.finite(lot) and lot >= 1 and U.finite(each) and each > 0
    UI.sellReceive:SetText(priced and U.tableMoney(math.floor(F.Market.net(each, lot))) or "—")
    if shown and shown.key then
        local count = shown.count or 0
        local source = string.format(L(nextItem and "Next to post • %d in bags" or "In your bags • %d"), count)
        local history = F.Data.market(F.db, F.Engine.scope()).history
        UI.fillInsight(UI.sellInsight, {
            key = shown.key,
            id = shown.id,
            link = shown.link,
            name = shown.name,
            source = source,
            qty = lot or count,
            sellPrice = item and U.parseMoney(UI.sellPrice:GetText()) or nextItem and nextPrice or nil,
            preview = not item and not nextItem,
        }, history[shown.key], F.Engine.clock())
    else
        UI.fillInsight(UI.sellInsight, nil, nil, F.Engine.clock())
    end
end

-- The plan of the selected auction when it can go back on sale cheaper: undercut, and the lower
-- price keeps to the player's floor and gain.
local function relistPlan()
    for _, a in ipairs(F.Trade.owned or {}) do
        if a.auctionID == UI.ownedSelected then
            local plan = F.Trade.canCancel(a) and F.Trade.fightPlan(a)
            return plan and plan.undercut and not plan.undercut.blocked and plan or nil
        end
    end
end

local AUCTION_FOOT = 49.6

-- My auctions page
function UI.createAuctions(p)
    local T = UI.theme
    local list = UI.pageList(p, 0, true, AUCTION_FOOT)
    UI.auctionTable = table_(
        list,
        {
            { "Name" },
            { "Qty", 69.5 },
            { "My price", 131, money = true },
            { "Cheapest other", 199.3, money = true },
            { "Status", 131.2 },
            { "Time", 81.3 },
        },
        11,
        function(row)
            UI.ownedSelected = row.auction and row.auction.auctionID
            F.Trade.feeAsked = nil
            F.Engine.changed()
            UI.refresh()
        end,
        nil,
        UI.PAGE_SIZE
    )
    UI.tableFoot(list, { UI.auctionTable })
    UI.auctionInsight = UI.buildInsight(p, AUCTION_FOOT + UI.PAGE_GAP)
    -- Cancel auction at the right; the rest of the bar tells what is on sale and the selected auction's
    -- notes. Prices are checked with Check all over the table, and the list loads itself.
    local bar = UI.actionBar(p)
    bar:SetHeight(AUCTION_FOOT)
    bar.space, bar.inset, bar.insetRight = 6.1, 12.3, 9.6
    UI.cancelAuction = button(bar, "Cancel auction", 112, function()
        for _, a in ipairs(F.Trade.owned) do
            if a.auctionID == UI.ownedSelected then
                -- A busy way was refused without a word; the button stays on (T.wayShown).
                local _, why = F.Trade.cancelClick(a)
                if why then
                    F.Engine.notify(why)
                end
                UI.refreshAuctions()
                break
            end
        end
    end)
    -- Offered for an undercut auction only: the same answer Undercuts offers for it.
    UI.relistOwned = button(bar, "Relist cheaper", 112, function()
        local plan = relistPlan()
        if plan then
            local ok, why = F.Trade.fight(plan, "undercut")
            if not ok then
                F.Engine.notify(why or "post_busy")
            end
            UI.refreshAuctions()
        end
    end)
    UI.tip(
        UI.relistOwned,
        "Relist cheaper",
        "Cancels this auction and loses its deposit. When the mail brings the item back, post it again under For sale."
    )
    UI.relistOwned:Hide()
    UI.tip(UI.cancelAuction, "Cancel auction", UI.common.cancelTip)
    UI.barButton(UI.cancelAuction, true)
    UI.cancelAuction.minWidth = 121.2
    UI.cancelAuction.fitWidth()
    UI.auctionMore = UI.barMenu(bar, { UI.relistOwned })
    local function line(font)
        local fs = text(bar.middle, "GameFontHighlightSmall")
        fs:SetFontObject(font)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        return fs
    end
    local function place(fs, y)
        fs:SetPoint("LEFT", bar.middle, "LEFT", 0, y + T.TEXT_LIFT)
        fs:SetPoint("RIGHT", bar.middle, "RIGHT", 0, y + T.TEXT_LIFT)
    end
    UI.auctionTotal = line(T.strong("ForeverFlipBarTotal", 12.3, T.rgb.bone))
    UI.auctionText = line(T.text("ForeverFlipBarNote", 11.4, T.rgb.muted))
    function UI.layoutAuctions()
        -- Two lines share the bar's height; a line on its own stands level with the buttons.
        local both = (UI.auctionTotal:GetText() or "") ~= "" and (UI.auctionText:GetText() or "") ~= ""
        place(UI.auctionTotal, both and 9.5 or 0)
        place(UI.auctionText, both and -9.1 or 0)
        UI.barButtons(bar, {}, { UI.auctionMore, UI.cancelAuction })
    end
    UI.layoutAuctions()
end

-- Selling, Undercuts (anti-undercut): every undercut auction, the advice, and every option priced
-- (T.fightPlan); the player picks one with its button.
-- The Advice column as the model writes it (advice()): the answer's own name, coloured by what it
-- does: waiting grey, buying green, undercutting soft, a merchant amber.
local ADVICE = {
    wait = { "dim", "Wait" },
    undercut = { "soft", "Undercut" },
    buyout = { "good", "Buy out" },
    raise = { "good", "Raise" },
    vendor = { "warn", "To a vendor" },
}
local BANNER, OPTIONS, OPTION = 42.1, 5, 21.95
UI.FIGHT_PAUSE = 0.7
UI.UCARD, UI.ORDER_CARD = 260.6, 125.1

-- What the order still buys by the lots last read, cheapest first. A gear deal holds only the auctions of its
-- lowest price, so its own total left the dearer ones out.
local function orderRest(entry, rows)
    local units, cost = 0, 0
    for _, row in ipairs(rows) do
        local take = row.unit <= entry.max and math.min(row.qty or 1, entry.qty - units) or 0
        units, cost = units + take, cost + take * row.unit
    end
    return units, cost
end

-- The buy-out under way (T.fightOrder) as both looks show it, nil without one. `plan`: the selected
-- auction's. step.open says that the order's item stands in the panel: only then does the step button buy.
function UI.fightStep(plan)
    local state, from = F.Trade.fightOrderState()
    if (state ~= nil) ~= (UI.fightRuns or false) then
        UI.fightRuns, UI.fightTurned = state ~= nil, GetTime()
    end
    if not state then
        UI.fightOpen = nil
        return nil
    end
    local job = F.Trade.fightOrder
    local single = U.parseKey(job.key).kind ~= "commodity"
    local op = from == F.Trade.op and from
    local deal = F.Deals.forPurchase(job.key, "shop")
    deal = deal and deal.order and deal or nil
    UI.fightOpen = plan and plan.key == job.key or UI.fightSelected == job.auctionID
    local entry = F.Shopping.orderEntry(job.key)
    local step = {
        job = job,
        state = state,
        open = UI.fightOpen,
        single = single,
        enabled = F.Trade.fightOrderClickable(),
        units = entry.qty,
    }
    step.bought = job.units - step.units
    if op and not single then
        step.units, step.cost, step.final = op.qty, op.cost, state ~= "asking"
    elseif deal and single and deal.rows then
        step.units, step.cost = orderRest(entry, deal.rows)
    elseif deal then
        step.units, step.cost = deal.qty, deal.cost
    elseif step.bought == 0 then
        step.cost = job.cost
    end
    if state == "checking" then
        step.caption, step.hint = L("Checking..."), L("Reading the cheaper auctions again before you buy.")
    elseif state == "asking" then
        step.caption, step.hint =
            L("Asking the price..."), L("The auction house works out the final price. Nothing is bought yet.")
    elseif state == "confirm" then
        step.caption = L("Confirm") .. " " .. U.tradeMoney(op.cost)
        step.hint = L("This is the final price. Confirm pays it.")
    elseif state == "buying" then
        step.caption, step.hint = L("Buying…"), L("Buying: waiting for the auction house...")
    elseif state == "recheck" then
        step.caption = L("Check again")
        step.hint = job.limited and L("Your gold or your limits do not allow these units now.")
            or L("The last check is too old or got no answer.")
    elseif from then
        local units, cost = UI.common.purchaseLot(from)
        step.caption = string.format(L("Buy %d for %s"), units or step.units, U.tradeMoney(cost or step.cost))
        step.hint = single and L("Each click buys one auction, the cheapest first.")
            or L("A click asks for the final price. Nothing is bought yet.")
    else
        step.caption, step.hint = L("One moment…"), L("The auction house is busy for a moment.")
    end
    return step
end

-- What another open row says of the running buy-out, which can be pages away.
function UI.fightElsewhere(step)
    if not step or step.open then
        return nil
    end
    local name = nameOf(step.job.key, step.job.link)
    local text = step.state == "buying" and L("Buying %s: waiting for the auction house.")
        or L("The buy out of %s is still open. Buy out or Raise here stops it.")
    return string.format(text, U.linkTitle(name) or name)
end

-- The buttons change places when a buy-out starts or ends: the second click of a double click was meant for
-- the one that stood there.
function UI.fightPaused()
    return GetTime() - (UI.fightTurned or 0) < UI.FIGHT_PAUSE
end

-- Answer next, which carries a running buy-out on while its item is open. With another one open, or none,
-- the click only leads back to it: the price it would pay is not in sight.
function UI.fightClick()
    local job = F.Trade.fightOrderActive()
    local why
    if (job ~= nil) == (UI.fightRuns or false) and not UI.fightPaused() then
        if job and UI.fightOpen then
            why = select(2, F.Trade.fightOrderClick())
        elseif not job then
            why = select(2, F.Trade.fightNext())
            job = F.Trade.fightOrder
        end
        if job then
            UI.fightSelected, UI.fightReveal, UI.fightClosed = job.auctionID, job.auctionID, nil
        end
        F.Engine.notify(why)
    end
    UI.refresh()
end

function UI.fightCancelClick()
    local _, why = F.Trade.fightOrderCancel()
    if why then
        F.Engine.notify(why)
    end
    UI.refresh()
end

function UI.createUndercuts(p)
    local T = UI.theme
    local C = T.rgb
    -- The banner over the table: how many auctions are undercut, or which items are in a price war.
    local war = CreateFrame("Frame", nil, p)
    war:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
    war:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
    war:SetHeight(BANNER)
    T.panel(war, C.panel, C.line)
    war.tag = text(war, "GameFontHighlightSmall")
    war.tag:SetPoint("LEFT", war, "LEFT", 14.1, T.TEXT_LIFT)
    war.tag:SetFontObject(T.tracked("ForeverFlipPostCaption", 9.7, C.muted))
    war.text = text(war, "GameFontHighlightSmall")
    war.text:SetPoint("LEFT", war.tag, "RIGHT", 13.1, 0)
    war.text:SetPoint("RIGHT", war, "RIGHT", -14, T.TEXT_LIFT)
    war.text:SetHeight(34)
    war.text:SetJustifyH("LEFT")
    war.text:SetJustifyV("MIDDLE")
    war.text:SetWordWrap(true)
    war.text:SetFontObject(T.text("ForeverFlipWarMessage", 12.3, C.bone))
    UI.warBar = war

    local list = UI.pageList(p, BANNER + UI.PAGE_GAP, false, UI.PAGE_FOOT + UI.PAGE_GAP + UI.UCARD)
    UI.fightList = list
    UI.undercutTable = table_(
        list,
        {
            { "Name" },
            { "Qty", 70.4 },
            { "My price", 132.8, money = true },
            { "Cheapest other", 202, money = true },
            { "Their qty", 142.2 },
            { "Advice", 133 },
        },
        13,
        function(row)
            UI.fightSelected = row.plan and row.plan.auction.auctionID
            UI.fightReveal, UI.fightClosed = UI.fightSelected, nil
            F.Engine.changed()
            UI.refresh()
        end,
        nil,
        { row = 31.6, head = UI.PAGE_SIZE.head, even = true }
    )
    UI.fightFoot = UI.tableFoot(list, { UI.undercutTable })

    local card = CreateFrame("Frame", nil, p)
    T.panel(card, C.panel, C.line)
    card:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, UI.PAGE_FOOT + UI.PAGE_GAP)
    card:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, UI.PAGE_FOOT + UI.PAGE_GAP)
    card:SetHeight(UI.UCARD)
    -- What stands in the card while an auction is chosen.
    local body = CreateFrame("Frame", nil, card)
    body:SetAllPoints(card)
    card.body = body
    local holder = body
    local function line(font, x, y, right)
        local fs = text(holder, "GameFontHighlightSmall")
        fs:SetFontObject(font)
        fs:SetPoint("LEFT", card, "TOPLEFT", x, -y + T.TEXT_LIFT)
        if right then
            fs:SetPoint("RIGHT", card, "TOPLEFT", right, -y + T.TEXT_LIFT)
        end
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        return fs
    end
    local plain = T.text("ForeverFlipDetailText", 11.4, C.bone)
    local quiet = T.text("ForeverFlipDetailQuiet", 11.4, C.muted)
    local label = T.strong("ForeverFlipDetailLabel", 11.4, C.amber)
    card.icon = body:CreateTexture(nil, "ARTWORK")
    card.icon:SetSize(22.8, 22.8)
    card.icon:SetPoint("LEFT", card, "TOPLEFT", 12.3, -18.4)
    T.itemRim(body, card.icon)
    card.title = line(T.strong("ForeverFlipDetailName", 12.3, C.amber), 43, 18.4)
    card.count = text(body, "GameFontHighlightSmall")
    card.count:SetFontObject(quiet)
    card.count:SetPoint("LEFT", card.title, "RIGHT", 8.8, 0)
    local owner = CreateFrame("Button", nil, body)
    owner:SetPoint("TOPLEFT", card.icon, "TOPLEFT", 0, 3)
    owner:SetPoint("BOTTOMRIGHT", card.title, "BOTTOMRIGHT", 0, -5)
    owner:RegisterForClicks("RightButtonUp")
    owner:SetScript("OnClick", F.historyClick)
    card.owner = owner
    card.close = UI.closeControl(card)
    card.close:ClearAllPoints()
    card.close:SetSize(22.8, 22.8)
    card.close:SetPoint("RIGHT", card, "TOPRIGHT", -12.3, -18.4)
    if rawget(card.close, "ffCross") then
        T.asset(card.close.ffCross, "control-close", 18)
    end
    card.close:SetScript("OnClick", function()
        UI.fightSelected, UI.fightReveal, UI.fightClosed = nil, nil, true
        UI.refreshUndercuts()
    end)
    card.metrics = text(body, "GameFontHighlightSmall")
    card.metrics:SetFontObject(plain)
    card.metrics:SetPoint("RIGHT", card.close, "LEFT", -8.8, T.TEXT_LIFT)
    card.metrics:SetJustifyH("RIGHT")
    card.metrics:SetWordWrap(false)
    local rule = T.rect(body, "ARTWORK", 0, C.hair)
    T.panelRule(rule, card, 35.5, 12.3)
    card.rule = rule
    -- Under the head: the ways out with what they are worth, or the figures of the buy-out under way.
    card.answers = CreateFrame("Frame", nil, body)
    card.answers:SetAllPoints(card)
    holder = card.answers
    card.order = T.kpis(body, {
        { "layers", L("Units"), "word" },
        { "coins", L("Avg each"), "word" },
        { "wallet", L("Estimated total"), "amber" },
        { "tag", L("Sell at"), "green" },
    }, UI.KPI_HEIGHT)
    card.order:SetPoint("TOPLEFT", card, "TOPLEFT", 12.3, -47.8)
    card.order:SetPoint("TOPRIGHT", card, "TOPRIGHT", -12.3, -47.8)
    card.facts = {}
    for i, caption in ipairs({ "Sales", "Rivals", "Unsold", "Cancel cost" }) do
        local y = i % 2 == 1 and 49.8 or 67.9
        local x = i > 2 and 628.3 or 12.3
        local name = line(label, x, y)
        name:SetText(L(caption))
        card.facts[i] = line(plain, x + (i > 2 and 70.8 or 41.8), y, i > 2 and 928 or 616)
        card.facts[i].caption, card.facts[i].y = name, y
    end
    -- The facts stand behind the longer of the two captions; the right pair moves left when its
    -- text needs more than the end of the card (a larger text, a longer language).
    local function width(fs)
        return tonumber((fs:GetUnboundedStringWidth())) or 0
    end
    function card.placeFacts()
        local edge = 928
        for i = 3, 1, -2 do
            local a, b = card.facts[i], card.facts[i + 1]
            local after = math.max(i > 2 and 70.8 or 41.8, width(a.caption) + 7, width(b.caption) + 7)
            local x = i > 2 and math.min(628.3, 928 - after - math.max(width(a), width(b)) - 1) or 12.3
            for _, fact in ipairs({ a, b }) do
                fact.caption:SetPoint("LEFT", card, "TOPLEFT", x, T.TEXT_LIFT - fact.y)
                fact:SetPoint("LEFT", card, "TOPLEFT", x + after, T.TEXT_LIFT - fact.y)
                fact:SetPoint("RIGHT", card, "TOPLEFT", edge, T.TEXT_LIFT - fact.y)
            end
            edge = x - 12.3
        end
    end
    card.costs = line(T.text("ForeverFlipDetailCosts", 11.4, C.soft), 12.3, 85.9, 928)
    -- Every answer with what it is worth.
    local head = T.rect(holder, "BACKGROUND", 2, C.head)
    head:SetPoint("TOPLEFT", card, "TOPLEFT", 12.3, -99.8)
    head:SetSize(915.7, OPTION)
    local captions = T.tracked("ForeverFlipHeadCaps", 9.2, C.muted)
    line(captions, 20.2, 99.8 + OPTION / 2):SetText(T.caps(L("Action")))
    line(captions, 340.7, 99.8 + OPTION / 2):SetText(T.caps(L("What happens")))
    local worth = line(captions, 204.6, 99.8 + OPTION / 2, 311.7)
    worth:SetJustifyH("RIGHT")
    worth:SetText(T.caps(L("Value")))
    card.options = {}
    for i = 1, OPTIONS do
        local r = CreateFrame("Frame", nil, holder)
        r:SetSize(915.7, OPTION)
        r:SetPoint("TOPLEFT", card, "TOPLEFT", 12.3, -99.8 - i * OPTION)
        r.back = T.rect(r, "BACKGROUND", 1, C.advised, 0.106)
        r.back:SetAllPoints(r)
        r.mark = T.rect(r, "ARTWORK", 1, C.green)
        r.mark:SetPoint("TOPLEFT")
        r.mark:SetPoint("BOTTOMLEFT")
        r.mark:SetWidth(1.8)
        r.rule = T.rect(r, "ARTWORK", 0, C.hair)
        r.rule:SetPoint("BOTTOMLEFT")
        r.rule:SetPoint("BOTTOMRIGHT")
        r.rule:SetHeight(1)
        local function cell(x, right, side)
            local fs = text(r, "GameFontHighlightSmall")
            fs:SetFontObject(plain)
            fs:SetPoint("LEFT", r, "LEFT", x, T.TEXT_LIFT)
            fs:SetPoint("RIGHT", r, "LEFT", right, T.TEXT_LIFT)
            fs:SetJustifyH(side)
            fs:SetWordWrap(false)
            return fs
        end
        r.name, r.value, r.note = cell(7.9, 186, "LEFT"), cell(186, 299.4, "RIGHT"), cell(328.4, 908, "LEFT")
        -- A long translation is cut at the card's edge: the hover has the whole line.
        UI.barHover(r, function()
            return r.note:GetText()
        end)
        card.options[i] = r
    end
    card.note = line(T.text("ForeverFlipDialogNote", 10.5, C.muted), 12.3, 243.8, 928)
    card.prompt = text(card, "GameFontHighlight")
    card.prompt:SetPoint("LEFT", card, "LEFT", 15, 0)
    card.prompt:SetPoint("RIGHT", card, "RIGHT", -15, 0)
    card.prompt:SetJustifyH("CENTER")
    card.prompt:SetFontObject(T.text("ForeverFlipUndercutPrompt", 12, C.muted))
    UI.fightCard = card
    -- Everything the card says, as one text.
    local said = {}
    UI.fightBox = {
        lines = said,
        full = function()
            return table.concat(said, "\n")
        end,
    }

    local bar = UI.actionBar(p)
    bar.space = 5.3
    UI.fightBar = bar
    UI.fightButtons = {}
    local left = {}
    for _, id in ipairs({ "wait", "undercut", "buyout", "raise", "vendor" }) do
        local b = button(bar, ADVICE[id][2], 87, function()
            -- The panel moved to the next auction under the pointer: the second click of a double
            -- click was meant for the one just answered.
            if UI.fightPaused() or UI.fightMoved and GetTime() - UI.fightMoved < UI.FIGHT_PAUSE then
                return
            end
            for _, plan in ipairs(F.Trade.fightPlans()) do
                if plan.auction.auctionID == UI.fightSelected then
                    local _, why = F.Trade.fight(plan, id)
                    if why then
                        F.Engine.notify(why)
                    end
                end
            end
            UI.refresh()
        end)
        UI.barButton(b)
        b.labelHeight = 28.1
        b.fitWidth()
        UI.fightButtons[id] = b
        left[#left + 1] = b
    end
    -- In the place of the answers while the buy-out of the open item runs.
    UI.fightCancel = button(bar, "Cancel", 87, UI.fightCancelClick)
    UI.barButton(UI.fightCancel)
    UI.fightCancel.labelHeight = 28.1
    UI.fightCancel.fitWidth()
    UI.fightCancel:Hide()
    left[#left + 1] = UI.fightCancel
    UI.fightNext = button(bar, "Answer next", 117, UI.fightClick)
    UI.barButton(UI.fightNext, true)
    UI.fightNext.labelHeight, UI.fightNext.minWidth = 28.1, 136.1
    UI.fightNext.fitWidth()
    function UI.layoutFightBar()
        UI.barButtons(bar, left, { UI.fightNext })
    end
    UI.layoutFightBar()
end

local function percent(p)
    return UI.pctText(p)
end

-- Where an estimated Est./day of the undercut plan comes from (Trade.estimatedDemand), in words.
function UI.estimateSource(source)
    return L(
        source == "site" and "the site's sales"
            or source == "listings" and "how its listings fall"
            or source == "similar" and "similar items"
            or "the scans"
    )
end

-- The time an auction has left, short enough for a column: whole hours, minutes in the last one.
function UI.leftText(seconds)
    if not U.finite(seconds) or seconds < 0 then
        return "—"
    elseif seconds < 3600 then
        return string.format(L("%d min"), math.max(1, math.floor(seconds / 60)))
    end
    return string.format(L("%d h"), math.floor(seconds / 3600 + 0.5))
end

-- A sum with its sign, in the colour of the line it stands in.
local function plainSum(copper)
    return (copper < 0 and UI.theme.minus() or "") .. U.money(math.abs(copper))
end

local function optionNote(plan, o)
    local a = plan.auction
    if o.blocked == "floor" then
        return string.format(L("%s would be below your floor of %s"), U.money(plan.new), U.money(plan.floor))
    elseif o.blocked == "gain" then
        return string.format(
            L("Expected to bring %s more than waiting, below your gain to relist"),
            U.money(math.max(0, math.floor((plan.gain or 0) + 0.5)))
        )
    elseif o.blocked == "many" then
        return string.format(L("%d cheaper units are too many to buy"), o.units)
    elseif o.blocked == "money" then
        return string.format(L("the cheaper units cost %s, more than one deal may use"), U.money(o.cost))
    elseif o.id == "wait" then
        local ahead = plan.ahead + (plan.ownAhead or 0)
        if o.unknown then
            return string.format(L("Keep your listing behind %d units. Sale chance unknown."), ahead)
        end
        return string.format(L("Sale chance %s  •  %.1f expected  •  %d units ahead"), percent(o.p), o.units, ahead)
    elseif o.id == "undercut" then
        local action = string.format(L("Repost at %s for %d h"), U.money(plan.new), o.hours)
        if o.guess then
            return action .. "  •  " .. L("if it sells (chance unknown)")
        end
        return action
            .. "  •  "
            .. string.format(L("Sale chance %s  •  Rival first %s"), percent(o.p), percent(o.answered))
            .. "  •  "
            .. string.format(L("%.1f/%d expected"), o.units, a.qty)
    elseif o.id == "buyout" then
        local price = a.price or 0
        local action = string.format(L("Buy %d for %s and relist at %s"), o.units, U.money(o.cost), U.money(price))
        if o.unknown then
            return action .. "  •  " .. L("chance unknown")
        end
        return action
            .. "  •  "
            .. string.format(L("%s on resale if sold"), plainSum(F.Market.net(price, o.units) - o.cost))
    elseif o.id == "raise" then
        return string.format(
            L("Buy %d for %s, cancel and post all at %s  •  Sale chance %s in %d h  •  %.1f of %d expected"),
            o.units,
            U.money(o.cost),
            U.money(o.target),
            percent(o.p),
            o.hours,
            o.expect,
            a.qty + o.units
        )
    end
    return L("Cancel and sell to a merchant immediately.")
end

-- The head of the panel: the item and how it stands, at the left.
local function fightHead(key, link, note)
    local card, item = UI.fightCard, U.parseKey(key)
    local name = nameOf(key, link)
    local id = item and item.id
    card.owner.historyID = id
    card.icon:SetTexture(icon(id))
    card.title:SetText(U.linkTitle(name) or name)
    card.count:SetText(note)
end

-- The figures of the buy-out under way. The total is an estimate until the auction house has named it.
local function orderDetails(step, said)
    local card, job = UI.fightCard, step.job
    fightHead(job.key, job.link, UI.C.info .. L("buy out running") .. "|r")
    card.metrics:SetText("")
    local tiles, cost = card.order.tiles, step.cost
    local progress = (step.single and job.units > 1 or step.bought > 0)
        and string.format(L("Bought %d of %d"), step.bought, job.units)
    tiles[1]:set(tostring(step.units), nil, progress)
    tiles[2]:set(cost and UI.averageCost({ qty = step.units, cost = cost }, U.tileMoney) or "—")
    tiles[3].label:SetText(UI.theme.caps(L(step.final and "Final total" or "Estimated total")))
    tiles[3]:set(cost and U.tileMoney(cost) or "—", step.final and UI.theme.rgb.amber or nil)
    local gain = cost and F.Market.net(job.resell, step.units) - cost
    local resale = gain and (gain < 0 and UI.theme.minus() or "") .. U.noteMoney(math.abs(gain))
    tiles[4]:set(U.tileMoney(job.resell), nil, gain and string.format(L("%s on resale if sold"), resale))
    for _, tile in ipairs(tiles) do
        -- A tile without a note: the game gives nil for an empty text.
        local note = tile.sub:GetText() or ""
        said[#said + 1] = tile.label:GetText() .. "    " .. tile.value:GetText() .. "    " .. note
    end
    said[#said + 1] = step.hint
end

local function fightDetails(plan, measured, step)
    local card, said = UI.fightCard, UI.fightBox.lines
    for i = #said, 1, -1 do
        said[i] = nil
    end
    UI.fightFoot.note:SetText(measured or "")
    UI.fightBar.say(step and step.open and step.hint or "")
    if step and step.open then
        orderDetails(step, said)
        return
    elseif not plan then
        card.prompt:SetText(L(step and "A buy out is running." or "Select an item to compare your options."))
        return
    end
    local function say(fs, shown)
        fs:SetText(shown)
        if shown ~= "" then
            said[#said + 1] = shown
        end
    end
    local a = plan.auction
    fightHead(plan.key, a.link, "× " .. (a.qty or 1))
    local function quiet(caption)
        return UI.C.dim .. caption .. "|r"
    end
    card.metrics:SetText(
        quiet(L("My price"))
            .. "   "
            .. U.money(a.price or 0)
            .. "      "
            .. quiet(L("Cheapest other"))
            .. "   "
            .. U.money(plan.cheapest)
            .. "      "
            .. quiet(string.format(L("%s left"), UI.leftText(a.timeLeft)))
    )
    local sales = plan.estimated
            and string.format(L("~%.1f/day at your price, from %s"), plan.rate, UI.estimateSource(plan.estimated))
        or plan.rate and string.format(
            L("%.1f/day at your price (%d sold in %d h)"),
            plan.rate,
            math.floor((plan.sold or 0) + 0.5),
            math.floor(plan.hours or 0)
        )
        or L("None measured yet: two full scans measure them")
    say(card.facts[1], sales .. (plan.thin and ("  •  " .. L("few seen, chances kept wide")) or ""))
    local rivals = (plan.answers or 0) > 0
            and string.format(
                L("Answer about %.1f times a day  •  An undercut lasts %s"),
                plan.answers,
                UI.duration(86400 / plan.answers)
            ) .. (plan.answersHourly and ("  •  " .. L("from the hourly prices")) or "")
        or plan.answersHourly and L("The hourly prices show no cuts")
        or L("No replies measured yet")
    if plan.war then
        rivals = rivals .. "   " .. UI.C.bad .. L("Price war") .. "|r"
        if (plan.rounds or 0) > 0 then
            rivals = rivals
                .. "  "
                .. string.format(L("you answered %d times today and were undercut again"), plan.rounds)
        end
    end
    say(card.facts[2], rivals)
    say(card.facts[3], string.format(L("%s per unit if relisted"), U.money(plan.fallback)))
    say(card.facts[4], U.money(plan.cancel))
    card.placeFacts()
    local cost = ""
    if plan.cancelDeposit then
        cost = string.format(
            L("Deposit lost %s  •  Cancel fee %s"),
            (plan.estimatedDeposit and "~" or "") .. U.money(plan.cancelDeposit),
            U.money(plan.cancelFee or 0)
        )
        if plan.undercut and U.finite(plan.undercut.ev) and plan.wait and U.finite(plan.wait.ev) then
            cost = cost
                .. "  •  "
                .. string.format(
                    L("Repost vs wait, after costs %s"),
                    plainSum(math.floor(plan.undercut.ev - plan.wait.ev + 0.5))
                )
        end
    end
    for _, more in ipairs({ UI.common.cheaperEnds(plan) or false, UI.rivalLine(plan.key) or false }) do
        if more then
            cost = cost ~= "" and cost .. "  •  " .. more or more
        end
    end
    say(card.costs, cost)
    for i, r in ipairs(card.options) do
        local o = plan.options[i]
        r:SetShown(o ~= nil)
        if o then
            local best = plan.best == o
            local caption = L(ADVICE[o.id][2])
            r.name:SetText(best and UI.C.good .. caption .. "   " .. L("(advised)") .. "|r" or caption)
            local value = o.blocked and L("not offered") or U.finite(o.ev) and U.money(math.floor(o.ev)) or "—"
            local tone = o.blocked and UI.C.warn or (o.ev or 0) < 0 and UI.C.bad or best and UI.C.good or UI.C.white
            r.value:SetText(tone .. value .. "|r")
            r.note:SetText(optionNote(plan, o))
            r.back:SetShown(best)
            r.mark:SetShown(best)
            r.rule:SetShown(i < #plan.options)
            said[#said + 1] = r.name:GetText() .. "    " .. r.value:GetText() .. "    " .. r.note:GetText()
        end
    end
    say(
        card.note,
        UI.fightElsewhere(step)
            or plan.verdict == "wait" and L(
                "Answer next skips auctions where waiting is advised. You can still choose another action."
            )
            or ""
    )
end

-- The panel under the list: whole with a plan, the order's figures while its buy-out is open, one line
-- without either, and gone with the buttons when nobody is below the player. Returns true when the
-- list's room changed.
local function placeFight(selected, none, ordered)
    local card, list = UI.fightCard, UI.fightList
    local height = none and 0 or ordered and UI.ORDER_CARD or selected and UI.UCARD or 54
    if rawget(card, "activeHeight") == height then
        return false
    end
    card.activeHeight = height
    card:SetShown(not none)
    UI.fightBar:SetShown(not none)
    for _, b in pairs(UI.fightButtons) do
        b:SetShown(not none and not ordered)
    end
    UI.fightCancel:SetShown(not none and ordered)
    UI.fightNext:SetShown(not none)
    if none then
        list:SetPoint("BOTTOMRIGHT", list:GetParent(), "BOTTOMRIGHT", 0, 0)
        return true
    end
    local whole = ordered or selected ~= nil
    card:SetHeight(height)
    card.body:SetShown(whole)
    card.answers:SetShown(not ordered)
    card.order:SetShown(ordered)
    card.close:SetShown(whole)
    card.prompt:SetShown(not whole)
    list:SetPoint("BOTTOMRIGHT", card, "TOPRIGHT", 0, UI.PAGE_GAP)
    return true
end

-- The Advice column sorts in the order the options are offered.
local ADVICE_RANK = { wait = 1, undercut = 2, buyout = 3, raise = 4, vendor = 5 }

function UI.refreshUndercuts()
    saleChips()
    local plans = F.Trade.fightPlans()
    -- Counted over the plans just made: each plan walks the sale model, too dear to make twice.
    local act, selected = F.Trade.unanswered(plans), nil

    -- The selected plan keeps its details and buttons while its row is scrolled out of view.
    for _, plan in ipairs(plans) do
        if UI.fightSelected and plan.auction.auctionID == UI.fightSelected then
            selected = plan
        end
    end
    -- Keep the same auction order when switching between My auctions and Undercuts.
    -- The trade module retains its priority order for recommendations.
    local byID, ordered = {}, {}
    for _, plan in ipairs(plans) do
        byID[plan.auction.auctionID] = plan
    end
    for _, auction in ipairs(F.Trade.owned or {}) do
        local plan = byID[auction.auctionID]
        if plan then
            ordered[#ordered + 1] = plan
        end
    end
    local function sorted()
        return UI.undercutTable.sort(ordered, function(plan, column)
            local a = plan.auction
            return ({
                nameOf(a.key or ("i:" .. a.id), a.link),
                a.qty,
                a.price,
                plan.cheapest,
                plan.ahead,
                ADVICE_RANK[plan.ordering and "buyout" or plan.verdict],
            })[column]
        end)
    end
    -- The panel opens on the first row until the player closes it. A raise cancels its own auction, so the
    -- buy-out it started has no row and keeps the panel by its number.
    local shown
    local step = UI.fightStep(selected)
    if not selected and not (step and step.open) then
        local answered = UI.fightSelected ~= nil
        UI.fightSelected = nil
        if #ordered == 0 then
            UI.fightClosed = nil
        elseif not UI.fightClosed then
            shown = sorted()
            selected = UI.undercutTable.sorted[1]
            UI.fightSelected = selected.auction.auctionID
            UI.fightMoved = answered and GetTime() or nil
        end
        step = UI.fightStep(selected)
    end
    -- The rows show the sorted part in view, over what the panel leaves; the counts below stay over
    -- every plan.
    if placeFight(selected, #ordered == 0 and not step, step ~= nil and step.open) or not shown then
        shown = sorted()
    end
    if UI.fightReveal then
        local list = UI.undercutTable
        for i, plan in ipairs(list.sorted) do
            if plan == selected and i > (list.offset or 0) + list.size then
                list.offset = i - list.size
                shown = list.window(list.sorted)
                break
            end
        end
        UI.fightReveal = nil
    end
    for i, r in ipairs(UI.undercutTable.rows) do
        local plan = shown[i]
        if plan then
            local a = plan.auction
            r.plan = plan
            UI.bindRowItem(r, a.key, a.link)
            r.icon:SetTexture(icon(a.id))
            r.name:SetText(nameOf(a.key or ("i:" .. a.id), a.link))
            r.cols[1]:SetText(a.qty)
            r.cols[2]:SetText(S.rowMoney(a.price or 0))
            r.cols[3]:SetText(S.rowMoney(plan.cheapest))
            r.cols[4]:SetText(plan.ahead)
            local v = ADVICE[plan.verdict] or ADVICE.wait
            -- A running buy-out is not an advice any more: the decision is taken and the cheaper
            -- units are being bought. The row stays so the button can carry it on.
            -- An auction the player chose to leave (wait, or a buy-out order that ended) is skipped
            -- by Answer next until its prices change: it says so instead of its advice.
            local left = F.Trade.waiting and F.Trade.waiting[a.auctionID] == plan.cheapest
            local bought = left and F.Trade.waitWhy and F.Trade.waitWhy[a.auctionID] == "bought"
            local off = F.Trade.noRepost(plan.key)
            r.cols[5]:SetText(
                plan.ordering and (UI.C.info .. L("buy out running") .. "|r")
                    or off and (UI.C.dim .. L(off) .. "|r")
                    or bought and (UI.C.dim .. L("bought") .. "|r")
                    or left and (UI.C.dim .. L(ADVICE.wait[2]) .. "|r")
                    or (UI.C[v[1]] .. L(v[2]) .. "|r" .. (plan.war and " " .. UI.C.bad .. "!|r" or ""))
            )
            if plan == selected then
                r.selected:Show()
            else
                r.selected:Hide()
            end
            r:Show()
        else
            r.plan = nil
            UI.bindRowItem(r)
            r:Hide()
        end
    end
    if #plans == 0 then
        UI.undercutTable.explain(UI.common.noUndercuts(), UI.pageStep("My auctions", "auctions"))
    else
        UI.undercutTable.empty:Hide()
    end
    local measured = UI.measure(UI.undercutTable, F.Engine.scope(), "Listed value", function(plan)
        local a = plan.auction
        return a.qty, a.total or a.price and a.price * a.qty
    end)
    fightDetails(selected, measured, step)
    -- The war bar: the items whose rivals answer within hours, in red; else how many are undercut.
    local wars, first = 0, nil
    for _, plan in ipairs(plans) do
        if plan.war then
            wars = wars + 1
            first = first or plan
        end
    end
    local bar = UI.warBar
    -- The card's own fill takes the warning's colour, so the window's pattern shows through it.
    local rgb = UI.theme.rgb
    local alert = #plans > 0
    local tint, edge = alert and rgb.alert or rgb.panel, alert and rgb.alertLine or rgb.line
    bar.ffCard.m:SetVertexColor(tint[1], tint[2], tint[3], alert and 0.086 or 1)
    bar.ffCard:outline(edge, alert and 0.584 or 1)
    if wars > 0 then
        bar.tag:SetText(UI.C.bad .. UI.theme.caps(L("Price war")) .. "|r")
        local affected = wars == 1 and nameOf(first.key or first.auction.key, first.auction.link)
            or string.format(L("%d auctions"), wars)
        bar.text:SetText(
            string.format(L("%s  •  Rivals repost quickly. Waiting may save you another deposit."), affected)
        )
    else
        bar.tag:SetText(UI.theme.caps(L("Undercuts")))
        bar.text:SetText(
            #plans > 0 and string.format(L("%d of your auctions undercut  •  acting pays on %d"), #plans, act)
                or L("Nobody is below you.")
        )
    end
    -- Every offered way out stays clickable, whatever is advised (the advice is a recommendation, not
    -- a lock), while a buy-out of another item is open too: it gives way (Trade.fight).
    for id, b in pairs(UI.fightButtons) do
        local o = selected and selected[id]
        b:SetEnabled(o ~= nil and not o.blocked and F.Trade.fightShown(id))
    end
    -- DEV log: why a way out cannot be clicked, once per change of the selection or of its state.
    local job = step and step.job
    if selected then
        local why = {}
        for _, id in ipairs({ "wait", "undercut", "buyout", "raise", "vendor" }) do
            local b, o = UI.fightButtons[id], selected[id]
            if b and not b:IsEnabled() then
                why[#why + 1] = id
                    .. "="
                    .. (o == nil and "not offered" or o.blocked and ("blocked " .. tostring(o.blocked)) or "way busy")
            end
        end
        local state = tostring(selected.auction.auctionID) .. " " .. table.concat(why, ", ")
        if state ~= UI.fightButtonsState then
            UI.fightButtonsState = state
            F.Log.trace(
                "fight.buttons",
                "%s auction %s disabled: %s; job %s, open %s, busy %s, posting %s, searching %s, sniper %s, throttle %s",
                tostring(selected.key),
                tostring(selected.auction.auctionID),
                #why > 0 and table.concat(why, ", ") or "none",
                job and tostring(job.key) or "-",
                tostring(F.AH.isOpen()),
                tostring(F.Trade.busy()),
                tostring(F.Trade.postingNow()),
                tostring(F.Deals.searching()),
                tostring(F.Sniper.inFlight()),
                tostring(not F.AH.ready(false))
            )
        end
    end
    UI.fightNext:SetText(
        step and (step.open and step.caption or L("Back to the buy out")) or L("Answer next") .. " (" .. act .. ")"
    )
    UI.fightCancel:SetEnabled(step ~= nil and step.state ~= "buying")
    UI.layoutFightBar()
    if step then
        UI.fightNext:SetEnabled(not step.open or step.enabled)
    else
        UI.fightNext:SetEnabled(act > 0 and F.Trade.wayShown())
    end
end

-- The hover of Cancel auction: what the click gives up, before it is made.
function UI.common.cancelTip()
    for _, a in ipairs(F.Trade.owned or {}) do
        if a.auctionID == UI.ownedSelected and a.key and not a.sold then
            local deposit, estimated, fee = F.Trade.cancelLoss(a)
            local lost = (estimated and "~" or "") .. U.money(deposit)
            if (fee or 0) > 0 then
                return string.format(
                    L("Gives up the deposit of %s and costs a fee of %s. The item comes back by mail."),
                    lost,
                    U.money(fee)
                )
            end
            return string.format(L("Gives up the deposit of %s. The item comes back by mail."), lost)
        end
    end
    return "Select an auction that has not sold. Cancelling it gives up its deposit."
end

-- The foot of My auctions: what is on sale, what sales are on their way, and the deposits held.
function UI.common.auctionSum(onSale, pending)
    if #(F.Trade.owned or {}) == 0 then
        return ""
    end
    local text = string.format(L("Total on sale: %s (%s pending)"), U.money(onSale), U.money(pending))
    local held = F.Trade.depositsHeld()
    return held > 0 and text .. "  •  " .. string.format(L("Deposits held: %s"), U.money(held)) or text
end

local ENDS = { [0] = "under 30 min", "under 2 h", "under 12 h", "12 h or more" }
-- How long the lots cheaper than the player's still run, or nil when a lot does not say.
function UI.common.cheaperEnds(plan)
    if not plan.endsFirst then
        return nil
    elseif plan.endsFirst == plan.endsLast then
        return string.format(L("Cheaper lots end in %s"), L(ENDS[plan.endsFirst]))
    end
    return string.format(
        L("Cheaper lots end: the first in %s, the last in %s"),
        L(ENDS[plan.endsFirst]),
        L(ENDS[plan.endsLast])
    )
end

-- Cancel auction asks Confirm once it has named a fee (Trade.cancelClick).
function UI.common.paintCancel(selected)
    local caption = L(selected and F.Trade.cancelAsked(selected.auctionID) and "Confirm" or "Cancel auction")
    if UI.cancelAuction:GetText() ~= caption then
        UI.cancelAuction:SetText(caption)
        if UI.cancelAuction.fitWidth then
            UI.cancelAuction.fitWidth()
        end
    end
    UI.cancelAuction:SetEnabled(selected ~= nil and not selected.sold and F.Trade.wayShown())
end

-- A lot in the other house: greyed, with the house and the age of what is known instead of a status.
-- Without `auction` a click on the row selects nothing.
function UI.common.awayRow(r, a, money, left)
    local item = U.parseKey(a.key)
    r.auction = false
    r.icon:SetTexture(item and icon(item.id) or 134400)
    r.name:SetText(nameOf(a.key))
    r.cols[1]:SetText(a.qty)
    r.cols[2]:SetText(money(a.price))
    r.cols[3]:SetText("—")
    r.cols[4]:SetText(
        UI.C.dim .. string.format(L("%s, %s ago"), L(a.away), UI.duration(F.Engine.clock() - a.seen)) .. "|r"
    )
    r.cols[5]:SetText(left(a.timeLeft))
    r.selected:Hide()
    r:SetAlpha(0.55)
    r:Show()
end

local function refreshAuctions()
    local owned = UI.auctionTable.sort(F.Trade.ownedEverywhere(), function(a, column)
        if a.away then
            return nil -- after the open house's own, whatever the order
        end
        local status, cheapest = F.Trade.ownedStatus(a)
        local rank = status == "sold" and 1
            or status == "undercut" and 2
            or (status == "cheapest" or status == "alone") and 3
            or 4
        return ({ nameOf(a.key or "", a.link), a.qty, a.price, cheapest, rank, a.timeLeft })[column]
    end)
    local selected, undercut = nil, 0
    for i, r in ipairs(UI.auctionTable.rows) do
        local a = owned[i]
        if a and a.away then
            UI.bindRowItem(r, a.key)
            UI.common.awayRow(r, a, S.rowMoney, UI.leftText)
        elseif a then
            r.auction = a
            r:SetAlpha(1)
            UI.bindRowItem(r, a.key, a.link)
            r.icon:SetTexture(icon(a.id))
            r.name:SetText(nameOf(a.key or ("i:" .. a.id), a.link))
            r.cols[1]:SetText(a.qty)
            r.cols[2]:SetText(S.rowMoney(a.price or 0))
            local status, cheapest, asOf, silent = F.Trade.ownedStatus(a)
            r.cols[3]:SetText(cheapest and S.rowMoney(cheapest) or "—")
            if asOf and status == "alone" then
                -- From the full scan, not a search: marked, and said under the table.
                status = silent and "alone_silent" or "alone_scan"
            end
            if status == "sold" then
                r.cols[4]:SetText(UI.C.good .. L("Sold") .. "|r")
            elseif status == "undercut" then
                r.cols[4]:SetText(UI.C.bad .. L("Undercut") .. "|r")
            elseif F.Trade.stale(a) then
                r.cols[4]:SetText(UI.C.gold .. L("Below floor") .. "|r")
            elseif status == "cheapest" and UI.common.samePrice(a) then
                r.cols[4]:SetText(UI.C.gold .. L("Same price") .. "|r")
            elseif status == "cheapest" then
                r.cols[4]:SetText(UI.C.good .. L("Lowest") .. "|r")
            elseif status == "alone" then
                r.cols[4]:SetText(UI.C.good .. L("Only yours") .. "|r")
            elseif status == "alone_scan" then
                r.cols[4]:SetText(UI.C.good .. L("Only yours") .. "|r" .. UI.C.dim .. "*|r")
            elseif status == "alone_silent" then
                r.cols[4]:SetText(UI.C.gold .. L("Only yours?") .. "|r")
            elseif status == "no_answer" then
                r.cols[4]:SetText(UI.C.gold .. L("No answer") .. "|r")
            elseif status == "pending" then
                r.cols[4]:SetText(UI.C.gold .. L("Checking...") .. "|r")
            else
                r.cols[4]:SetText(UI.C.dim .. L("Not checked") .. "|r")
            end
            -- Of a sold auction: until the mail with its gold.
            local left = (not a.sold or a.timeLeft) and UI.leftText(a.timeLeft) or ""
            r.cols[5]:SetText(a.sold and UI.C.good .. left .. "|r" or left)
            if a.auctionID == UI.ownedSelected then
                r.selected:Show()
                selected = a
            else
                r.selected:Hide()
            end
            r:Show()
        else
            r.auction = nil
            UI.bindRowItem(r)
            r:Hide()
        end
    end
    local empty = UI.auctionTable.empty
    if #owned == 0 then
        UI.auctionTable.explain(
            L("You have no auctions, or the list has not loaded yet."),
            UI.pageStep("For sale", "sell:sale")
        )
    else
        empty:Hide()
    end
    local queue = F.Trade.checksRemaining()
    -- Total on sale (price of one unit x quantity of every auction still listed) and pending
    -- (sold, the gold on its way by mail), centered as in Auctionator's Cancelling tab.
    -- The undercut count covers every auction too, not only the rows in view.
    local onSale, pending = 0, 0
    for _, a in ipairs(F.Trade.owned or {}) do
        local value = a.total or (a.price or 0) * (a.qty or 1)
        if a.sold then
            pending = pending + value
        else
            onSale = onSale + value
        end
        if F.Trade.ownedStatus(a) == "undercut" then
            undercut = undercut + 1
        end
    end
    local measured = UI.measure(UI.auctionTable, F.Engine.scope(), "Listed value", function(a)
        return a.qty, a.total or a.price and a.price * a.qty
    end)
    UI.auctionTotal:SetText(measured or UI.common.auctionSum(onSale, pending))
    local lines = {}
    if queue == 0 and undercut > 0 then
        lines[#lines + 1] = string.format(L("Undercut: %d"), undercut)
    end
    if selected and not selected.sold and selected.key then
        lines[#lines + 1] = UI.common.unsureNote(selected)
        lines[#lines + 1] = UI.common.aheadNote(selected)
        local cost = F.AH.cancelCost(selected.auctionID)
        lines[#lines + 1] = string.format(L("Cancel cost besides the deposit: %s."), U.money(cost or 0))
    end
    UI.auctionText:SetText(table.concat(lines, "  •  "))
    UI.common.paintCancel(selected)
    local relist = relistPlan() ~= nil
    UI.relistOwned:SetShown(relist)
    UI.relistOwned:SetEnabled(relist and F.Trade.wayReady())
    UI.layoutAuctions()
end

function UI.refreshAuctions()
    saleChips()
    refreshAuctions()
    local selected
    for _, a in ipairs(F.Trade.owned or {}) do
        if a.auctionID == UI.ownedSelected then
            selected = a
        end
    end
    local shown = selected or UI.auctionTable.sorted and UI.auctionTable.sorted[1]
    if shown and shown.key then
        local source = string.format(
            L(selected and "Your auction • %s at %s" or "First auction • %s at %s"),
            tostring(shown.qty or 1),
            U.plainMoney(shown.price or 0)
        )
        local history = F.Data.market(F.db, F.Engine.scope()).history
        UI.fillInsight(UI.auctionInsight, {
            key = shown.key,
            id = shown.id,
            link = shown.link,
            source = source,
            qty = shown.qty,
            sellPrice = shown.price,
            preview = not selected,
        }, history[shown.key], F.Engine.clock())
    else
        UI.fillInsight(UI.auctionInsight, nil, nil, F.Engine.clock())
    end
end

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.priceText = priceText
UI.common.routePrice = routePrice
UI.common.routeText = routeText
UI.common.sellItems = sellItems
