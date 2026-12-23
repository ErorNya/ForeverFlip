-- Shopping preview and seller controls.
local UI = ForeverFlip.UI
local F, U, L = UI.shared.F, UI.shared.U, UI.shared.L
local button, text, icon = UI.shared.button, UI.shared.text, UI.shared.icon
local S = F.Shopping

-- A mistyped budget or a single hour must not remove a working limit.
function UI.common.readPlan(fromBox, toBox, budgetBox, dailyBox)
    local function number(box, low, high)
        local value = box:GetText()
        if value == "" then
            return nil
        end
        local n = tonumber(value)
        if not U.finite(n) or n < low or high and n > high or n ~= math.floor(n) then
            return false
        end
        return n
    end
    local from, to = number(fromBox, 0, 23), number(toBox, 0, 23)
    local perDay = number(dailyBox, 1)
    local text = budgetBox:GetText()
    local budget = U.parseMoney(text, true)
    if
        from == false
        or to == false
        or perDay == false
        or from and (not to or from == to)
        or to and not from
        or text ~= "" and (not budget or budget <= 0)
    then
        F.Engine.notify("values")
        return nil
    end
    return { from = from, to = to, budget = budget, perDay = perDay }
end

function UI.common.saveBidPlan()
    if not UI.myBidSelected or UI.myBidPlanFor ~= UI.myBidSelected or not UI.myBidPlanSave:IsEnabled() then
        F.Engine.notify("select_item")
        return
    end
    local plan = UI.common.readPlan(UI.myBidFrom, UI.myBidTo, UI.myBidBudget, UI.myBidPerDay)
    if plan and F.Bids.setPlan(UI.myBidSelected, plan) then
        F.Engine.notify("saved")
        UI.refresh()
    end
end

-- The limits typed in the picker: the price or the percent, and the quantity (one when left empty).
-- Nothing while either cannot be read.
function UI.common.draftLimits()
    local max, percent = S.parseMax(UI.shopMax:GetText())
    local typed = UI.shopQty:GetText() or ""
    local qty = typed == "" and 1 or tonumber(typed)
    if not max and not percent or not U.finite(qty) or qty < 1 or qty ~= math.floor(qty) then
        return nil
    end
    return { max = max, percent = percent, qty = qty }
end

-- Keep the result beside the field until the player edits it. The next
-- draft may already be on screen when the auction house answers.
function UI.common.shopLookupState()
    local request, button = UI.shopLookup, UI.shopAdd
    if not button then
        return
    end
    local sameDraft = request
        and request.typed == UI.shopItem:GetText()
        and request.max == UI.shopMax:GetText()
        and request.qty == UI.shopQty:GetText()
        and request.visit == F.Engine.visit
    if
        request
        and (
            request.visit ~= F.Engine.visit
            or request.started and not request.error and (not S.lookup or S.lookup.done ~= request.done)
        )
    then
        UI.shopLookup, request = nil, nil
    end
    if UI.shopHidden then
        request = nil
    end
    local errorText = sameDraft and request and request.error
    if not sameDraft then
        request = nil
    end
    local label = errorText and L("Retry")
        or request and L("Checking...")
        or L(UI.classic and "Add" or UI.shopHidden and "Hide item" or "Add to list")
    if button:GetText() ~= label then
        button:SetText(label)
    end
    local entry = UI.shopHidden and UI.hiddenItem or UI.shopItem
    local ready = UI.classic or (entry:GetText() or "") ~= "" and (UI.shopHidden or UI.common.draftLimits() ~= nil)
    button:SetEnabled((not request or errorText ~= nil) and ready or false)
    if UI.shopLookupError ~= errorText then
        UI.shopLookupError = errorText
        if errorText then
            UI.shopLookupEnter, UI.shopLookupLeave = button:GetScript("OnEnter"), button:GetScript("OnLeave")
            UI.tip(button, nil, UI.shared.MESSAGES[errorText] or errorText, "ANCHOR_TOP")
        else
            button:SetScript("OnEnter", UI.shopLookupEnter)
            button:SetScript("OnLeave", UI.shopLookupLeave)
            UI.shopLookupEnter, UI.shopLookupLeave = nil, nil
        end
    end
end

function UI.common.addShoppingRule()
    local rawMax, rawQty = UI.shopMax:GetText(), UI.shopQty:GetText()
    local max, percent = S.parseMax(rawMax)
    local qty = tonumber(rawQty)
    if not max and not percent or rawQty ~= "" and (not U.finite(qty) or qty < 1 or qty ~= math.floor(qty)) then
        F.Engine.notify("values")
        return
    end
    if not qty and not UI.classic then
        qty = 1
    end
    local typed, draft = UI.shopItem:GetText(), UI.shopDraft
    local request = { typed = typed, max = rawMax, qty = rawQty, visit = F.Engine.visit }
    local function addItem(key, name, message)
        if request.visit ~= F.Engine.visit then
            return
        end
        if not key then
            request.error = message
            UI.common.shopLookupState()
            F.Engine.notify(message)
            return
        end
        if UI.shopLookup == request then
            UI.shopLookup = nil
        end
        UI.common.shopLookupState()
        if not S.add(key, max, qty, name, nil, percent) then
            F.Engine.notify(L("Invalid price range. Check the minimum and maximum."))
            return
        end
        if
            UI.shopItem:GetText() == typed
            and UI.shopDraft == draft
            and UI.shopMax:GetText() == rawMax
            and UI.shopQty:GetText() == rawQty
        then
            UI.shopItem:SetText("")
            UI.shopDraft = nil
            if not UI.classic then
                -- The next item starts with its own price, not with this one's.
                UI.shopMax:SetText("")
                UI.shopQty:SetText("1")
            end
            if UI.section == "shop" and not UI.shopHidden then
                UI.revealShopping = key
                UI.selectShopping(key)
            end
        end
        F.Engine.notify("saved")
        if rawget(UI, "itemPicker") then
            UI.itemPicker:Hide()
        end
    end
    UI.shopLookup = request
    request.done = addItem
    if draft and typed == draft.name then
        addItem(draft.key, draft.name)
    else
        F.Engine.notify("looking")
        S.find(typed, addItem)
        request.started = S.lookup ~= nil
        UI.common.shopLookupState()
    end
end

-- Selecting a row asks about this exact key, including an equipment suffix. It never submits a
-- purchase. Clicking the selected row again, or Buy while the server is busy, left a check under
-- way or a fresh one alone: each click threw the checked lots away and searched again, and the list
-- kept showing "checking". Check price (`force`) always checks again.
function UI.selectShopping(key, force)
    if not key or not S.saved(key) or UI.shopHidden then
        return
    end
    local again = UI.shopSelected == key
    UI.shopSelected, UI.shopSelectedAt = key, F.Engine.clock()
    if not force and again then
        local d = S.savedDeal(key)
        local fresh = d and d.verified and F.Engine.clock() - d.verified <= F.Deals.FRESH
        if F.Deals.pending(key) or fresh then
            UI.refresh()
            return
        end
    end
    F.Trade.checkSelection(key)
    UI.refresh()
end

function UI.openShopping(key)
    UI.show("shop")
    if key and S.saved(key) then
        UI.revealShopping = key
        UI.selectShopping(key)
    end
end

function UI.revealShoppingRow(rows)
    if not UI.revealShopping or UI.shopHidden then
        return rows
    end
    local t = UI.shopTable
    for i, row in ipairs(t.sorted) do
        if row.key == UI.revealShopping then
            t.offset = math.max(i - t.size, math.min(t.offset, i - 1))
            rows = t.window(t.sorted)
            break
        end
    end
    UI.revealShopping = nil
    return rows
end

function UI.buyShopping()
    local key, T = UI.shopSelected, F.Trade
    if UI.section ~= "shop" or UI.shopHidden or not key then
        return
    end
    local d, op = S.savedDeal(key), T.op
    if op then
        if d and op.shoppingRule == S.saved(key) and T.matchesQuote(key, "shop") then
            T.confirmClick()
        end
        return
    end
    if not d or not T.buyShown(d) then
        UI.selectShopping(key)
        return
    end
    -- The same key may also be a profitable vendor or resale deal.
    -- Buy for personal use at the list limits only.
    local ok, why = T.buy(key, "shop")
    if ok then
        T.op.shoppingRule = S.saved(key)
    else
        F.Engine.notify(why)
    end
end

-- Use the same exact listing check and hardware clicks as the Buy page. A saved shopping
-- rule can have a different quantity, price or schedule and must stay independent of this plan.
local function releaseMaterial(it)
    if it.op and it.op == F.Trade.op then
        F.Trade.cancel()
    end
    if it.deal and it.deal == F.Deals.browseOffer then
        F.Deals.browseOffer = nil
    end
    it.op, it.deal = nil, nil
end

local function clearRun()
    local run = UI.materialRun
    if run then
        local it = run.items[run.i]
        if it then
            releaseMaterial(it)
        end
        UI.materialRun = nil
    end
end
UI.common.clearMaterialRun = clearRun

local function checkMaterial(run, it, qty)
    local D = F.Deals
    local item = U.parseKey(it.key)
    local request = { key = it.key, scope = run.scope, qty = item.kind == "commodity" and qty or 1, partial = true }
    it.request, it.deal, it.failed = request, nil, nil
    local function receive(_, rows, complete)
        if UI.materialRun ~= run or run.items[run.i] ~= it or it.request ~= request then
            return
        end
        local d, why = D.browsePrice(request, rows, complete)
        it.request = nil
        if d then
            -- The planned price may be gone by the time the run reaches this material. The run still
            -- buys at the current price on the next click, and says so first; the tables show the
            -- new price from the listings just read.
            it.deal = d
            D.holdUntil = math.max(D.holdUntil or 0, F.Engine.clock() + D.SELECTED_HOLD)
            if d.maxUnit > it.max or d.cost > it.budget or d.qty < qty then
                F.Engine.notify(
                    string.format(
                        L("The planned price for %s is gone. Buy %d for %s at the current price (up to %s each)."),
                        it.name,
                        d.qty,
                        U.money(d.cost),
                        U.money(d.maxUnit)
                    )
                )
            else
                F.Engine.notify(string.format(L("Buy %d x %s for %s"), d.qty, it.name, U.money(d.cost)))
            end
            UI.refresh()
        else
            it.failed = true
            if why == "spend_limit" or why == "no_money" then
                F.Engine.notify(why)
            elseif why == "ignored" then
                F.Engine.notify(L("The item or its seller is on your ignore list."))
            elseif why == "search_failed" then
                F.Engine.notify(L("The price check failed. Click to try again."))
            else
                F.Engine.notify(string.format(L("No %s at the planned price. Check again or stop buying."), it.name))
            end
        end
    end
    if not D.enqueue(it.key, receive, request, nil, true, nil, "listings") then
        receive()
    end
end

function UI.startMaterialRun(owner, items)
    if not F.AH.isOpen() or F.Trade.busy() then
        return nil
    end
    clearRun()
    local run = { owner = owner, scope = F.Engine.scope(), items = {}, i = 1 }
    if owner == "craft" then
        run.recipe, run.count = UI.craftSelected and UI.craftSelected.id, UI.craftCount:GetText()
    else
        run.plan = UI.levelling.plan
    end
    for _, it in ipairs(items or {}) do
        if U.parseKey(it.key) and it.qty > 0 and it.max and it.max > 0 then
            if S.blocked(it.key) then
                F.Engine.notify(L("The item or its seller is on your ignore list."))
                return nil
            end
            it.target, it.left = F.Crafting.have(it.id) + it.qty, it.qty
            it.budget = it.total or it.qty * it.max
            it.name = U.itemInfo(it.id) or it.name or string.format(L("Item %d"), it.id)
            run.items[#run.items + 1] = it
        end
    end
    if not run.items[1] then
        F.Engine.notify("craft_nothing")
        return nil
    end
    UI.materialRun = run
    F.Engine.notify("run_checking")
    UI.materialRunCurrent(owner)
    return run
end

function UI.materialRunCurrent(owner)
    local run = UI.materialRun
    if not run or owner and run.owner ~= owner then
        return nil
    end
    if
        not F.AH.isOpen()
        or run.scope ~= F.Engine.scope()
        or run.owner == "level" and run.plan ~= UI.levelling.plan
        or run.owner == "craft"
            and (not UI.craftSelected or run.recipe ~= UI.craftSelected.id or run.count ~= UI.craftCount:GetText())
    then
        clearRun()
        return nil
    end
    while run.items[run.i] do
        local it = run.items[run.i]
        if it.op and it.op ~= F.Trade.op then
            -- The server confirms a purchase before a mail or bag update reaches the addon.
            if it.op.result == "bought" then
                it.left = it.left - it.op.qty
                it.budget = it.budget - it.op.cost
            elseif it.op.state == "awaiting" and (not it.op.result or it.op.result == "buy_no_answer") then
                -- A late reply can still settle this purchase. Keep the Journal warning visible.
                clearRun()
                return nil
            end
            releaseMaterial(it)
        end
        local qty = math.min(it.left, it.target - F.Crafting.have(it.id))
        if it.op and it.op.state == "awaiting" then
            return it, run
        end
        if it.deal and it.deal.qty > qty then
            releaseMaterial(it)
        end
        if qty > 0 then
            if not it.request and not it.deal and not it.failed and not F.Trade.busy() then
                checkMaterial(run, it, qty)
            end
            return it, run
        end
        run.i = run.i + 1
    end
    local completedOwner = run.owner
    clearRun()
    local w = UI.materialPopup
    if w and w.owner == completedOwner then
        w.running, w.completed = false, true
        w.syncRun()
    end
    F.Engine.notify("materials_bought")
    return nil
end

function UI.stopMaterialRun()
    clearRun()
    UI.refresh()
end

function UI.materialRunStep(owner)
    local it = UI.materialRunCurrent(owner)
    local D, T = F.Deals, F.Trade
    if not it or it.request then
        return
    end
    if T.op then
        if it.op == T.op and T.matchesQuote(it.key, "browse") then
            T.confirmClick()
        end
        return
    end
    local d = it.deal
    if not d or not T.canBuy(d) or d.kind ~= "commodity" and not F.AH.searchedLast(d.id, d.key) then
        releaseMaterial(it)
        it.failed = nil
        UI.materialRunCurrent(owner)
    elseif not T.readyToBuy(d) then
        D.holdUntil = F.Engine.clock() + D.SELECTED_HOLD
        F.Engine.notify("buy_busy")
    else
        D.browseOffer = d
        local ok, why = T.buy(it.key, "browse")
        if ok then
            it.op = T.op
        else
            releaseMaterial(it)
            F.Engine.notify(why)
        end
    end
    UI.refresh()
end

function UI.common.materialButton(owner, button, stop, canStart, reason)
    local it, run = UI.materialRunCurrent(owner)
    local label = L("Buy materials")
    if it then
        if it.op then
            label = it.op.state == "quoted" and L("Confirm purchase")
                or it.op.state == "quote" and L("Asking the price...")
                or L("Buying…")
        elseif it.failed then
            label = L("Check price")
        else
            label = string.format(L("Buy %s (%d/%d)"), it.name, run.i, #run.items)
        end
    end
    if button:GetText() ~= label then
        button:SetText(label)
        if button.fitLabel then
            button:fitLabel()
        end
    end
    stop:SetShown(it ~= nil)
    local ready = it and not it.request and (not F.Trade.busy() or it.op and it.op.state == "quoted")
    local enabled = F.AH.isOpen() and (ready or not it and canStart and not F.Trade.busy()) or false
    button:SetEnabled(enabled)
    -- A greyed button said nothing: players took it for a bug when their bags already held the plan.
    local why = nil
    if not enabled and not it then
        why = not F.AH.isOpen() and "Open the auction house to buy materials."
            or F.Trade.busy() and "Another auction house action is running. Wait for it to end."
            or reason
            or "Nothing to buy for this plan."
    end
    button.ffDisabledWhy = why
    if not button.ffWhyHooked then
        button.ffWhyHooked = true
        button:SetMotionScriptsWhileDisabled(true)
        local enter, leave = button:GetScript("OnEnter"), button:GetScript("OnLeave")
        button:SetScript("OnEnter", function(self, ...)
            if self.ffDisabledWhy and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(L("Buy materials"), 1, 0.82, 0, 1, true)
                GameTooltip:AddLine(L(self.ffDisabledWhy), 1, 1, 1, true)
                UI.tipShow(GameTooltip)
            elseif enter then
                enter(self, ...)
            end
        end)
        button:SetScript("OnLeave", function(self, ...)
            if GameTooltip then
                GameTooltip:Hide()
            end
            if leave then
                leave(self, ...)
            end
        end)
    end
    return it ~= nil
end

-- A separate action row keeps the list controls available on small windows.
-- Classic's strip over its page buttons; the Modern page has these in its bar (UI.createShop).
function UI.createShoppingActions(p, list)
    local bar = CreateFrame("Frame", nil, p)
    bar:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 100)
    bar:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 100)
    bar:SetHeight(46)
    UI.shopBar = bar
    local function action(b, previous)
        b:SetHeight(24)
        b:SetPoint("RIGHT", previous or bar, previous and "LEFT" or "RIGHT", -7, 0)
    end
    UI.common.shoppingButtons(bar)
    action(UI.shopBuy)
    action(UI.shopCheck, UI.shopBuy)
    action(UI.shopCancel, UI.shopBuy)
    action(UI.shopIngredients, UI.shopCheck)
    local function line(y)
        local label = UI.shared.text(bar, "GameFontHighlightSmall")
        label:SetPoint("LEFT", bar, "LEFT", 10, y)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        UI.hoverOnly(label)
        return label
    end
    bar.summary = line(9)
    bar.detail = line(-9)
    function bar.layout(selected)
        if bar.expanded ~= selected then
            bar.expanded = selected
            bar:SetShown(selected)
            list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 100 + (selected and 54 or 0))
        end
    end
    bar.layout(false)
end

-- What can be done with the selected rule, in both windows.
function UI.common.shoppingButtons(bar)
    UI.shopBuy = button(bar, "Buy", 158, UI.buyShopping)
    UI.shopCheck = button(bar, "Check price", 111, function()
        UI.selectShopping(UI.shopSelected, true)
    end)
    UI.shopCancel = button(bar, "Cancel", 94, function()
        F.Trade.cancel()
        UI.refresh()
    end)
    UI.shopIngredients = button(bar, "Buy materials", 129, function()
        local key = S.shopIngredients(UI.shopSelected)
        if key then
            UI.openShopping(key)
        else
            F.Engine.notify("craft_nothing")
        end
    end)
    UI.tip(
        UI.shopIngredients,
        "Buy materials",
        "Adds the materials you are missing for this quantity to the list. The finished item stays on it.",
        "ANCHOR_TOP"
    )
end

local function overview(source)
    local parts = {}
    if source.merchant then
        parts[1] = L("Vendor") .. " " .. (source.estimated and "~" or "") .. U.noteMoney(source.merchant)
    end
    if source.recipe then
        local terms = {}
        for i, part in ipairs(source.parts) do
            local name = U.itemInfo(part.id) or ("item:" .. part.id)
            local price = part.price and U.noteMoney(part.price) or "?"
            terms[i] = part.qty .. " × " .. name .. " (" .. price .. ")"
        end
        local yield = source.recipe.n > 1 and " / " .. source.recipe.n or ""
        local cost = source.craft and U.noteMoney(math.ceil(source.craft)) or "?"
        parts[#parts + 1] = L("Craft") .. " ~" .. cost .. " = (" .. table.concat(terms, " + ") .. ")" .. yield
    end
    return table.concat(parts, "  ·  ")
end

local function shoppingProgress(key)
    local phase, elapsed, n, total = F.Deals.checkProgress(key)
    if not phase then
        return
    end
    local status
    if phase == "queued" then
        status = L("Waiting for the auction house")
    elseif phase == "browse" then
        status = L("Finding the exact item")
    elseif phase == "pages" then
        status = string.format(L("Reading auction page %d"), n)
    elseif phase == "versions" then
        status = string.format(L("Checking item variant %d/%d"), n, total)
    else
        status = L("Checking live prices")
    end
    return elapsed > 0 and status .. "  ·  " .. string.format(L("%d s"), elapsed) or status
end

function UI.refreshShoppingActions(key, history, ctx)
    local e = key and S.saved(key)
    local bar, T = UI.shopBar, F.Trade
    if T.op and T.op.shoppingRule and T.op.shoppingRule ~= e then
        T.cancel()
    end
    if UI.classic then
        bar.layout(e ~= nil)
    end
    if not e then
        if not UI.classic then
            for _, b in ipairs({ UI.shopBuy, UI.shopCheck, UI.shopCancel, UI.shopIngredients }) do
                b:Hide()
            end
            bar.say("")
        end
        return
    end
    local source, d, op = S.sources(key, history, ctx), S.savedDeal(key), T.op
    local label, ready = UI.buyState(d)
    local quoting = op and (op.state == "quote" or op.state == "quoted") or false
    local progress = shoppingProgress(key)
    local matching = quoting and op.shoppingRule == e and T.matchesQuote(key, "shop")
    if quoting and not matching then
        label, ready = L("Buy"), false
    end
    UI.shopBuy:SetText(label)
    UI.shopBuy:SetEnabled(ready)
    UI.shopCheck:SetShown(not quoting)
    UI.shopCheck:SetEnabled(not progress and not T.busy() and F.AH.isOpen())
    UI.shopCancel:SetShown(quoting)
    UI.shopIngredients:SetShown(source.recipe ~= nil and not quoting)
    UI.shopIngredients:SetEnabled(source.craft ~= nil and not T.busy())
    local anchor = quoting and UI.shopCancel or source.recipe and UI.shopIngredients or UI.shopCheck
    local first, total = UI.purchaseSummary(d, op)
    local waits, opens = S.waiting(key, nil, e)
    local summary = matching and UI.quoteText(op)
        or progress
        or waits and UI.shopWaitText(waits, opens)
        or first and first .. "  ·  " .. total
        or L("No current offer within your limits.")
    local detail = overview(source)
    local name = UI.shared.nameOf(key, nil, e.name)
    if detail == "" then
        detail = name
    elseif not UI.classic and name then
        detail = name .. "  ·  " .. detail
    end
    if not UI.classic then
        UI.shopAbout = d
                and function()
                    local units, cost, quoted = UI.common.purchaseLot(d, op)
                    local card = UI.common.dealTip(UI.shopBuy:GetText(), d, {
                        qty = units,
                        cost = cost,
                        quoted = quoted,
                        op = op,
                        now = F.Engine.clock(),
                    })
                    if detail ~= name then
                        card.rows[#card.rows + 1] = { gap = true }
                        card.rows[#card.rows + 1] = { overview(source), tone = "dim" }
                    end
                    return card
                end
            or nil
        UI.common.renewHover(UI.shopBuy)
        -- Buy takes the place of Review list while there is something to buy.
        UI.shopBuy:SetShown(quoting or ready)
        bar.say(summary .. "\n" .. detail, not (quoting or progress or waits))
        return
    end
    for _, line in ipairs({ bar.summary, bar.detail }) do
        local value = line == bar.summary and summary or detail
        line:SetPoint("RIGHT", anchor, "LEFT", -8, line == bar.summary and 9 or -9)
        if line:GetText() ~= value then
            line:SetText(value)
            UI.tip(line, nil, value, "ANCHOR_TOP")
        end
    end
end

local PAGES = { seller = 6, item = 6, review = 5 }
local WIDTHS = { seller = 474.1, item = 570.7, review = 632.1 }
local STATUS_GOOD, STATUS_WARN = "good", "warn"

-- One window for the review of the list, the item picker and the sellers: the parts it shows and
-- its size follow what it is opened for.
local function window()
    if UI.shoppingDialog then
        return UI.shoppingDialog
    end
    local w = UI.dialog("ForeverFlipShoppingReview", WIDTHS.review, 480)
    UI.shoppingDialog = w
    UI.dialogIntro(w)
    UI.dialogList(w, "review")
    local foot = UI.dialogFoot(w)
    local theme, colors = UI.theme, UI.theme.rgb
    w.count = text(w, "GameFontHighlightSmall")
    w.count:SetFontObject(theme.text("ForeverFlipDialogNote", 10.5, colors.muted))
    w.count:SetPoint("RIGHT", w, "TOPRIGHT", -UI.DIALOG_PAD, -73.5 + theme.TEXT_LIFT)
    local function control(parent, label, primary, width)
        local b = button(parent, label, 79, function(self)
            if self.action then
                self.action()
            end
        end)
        return UI.dialogButton(b, primary, width)
    end
    -- The seller search and the review's way to the sellers.
    w.search = UI.inputRow(w, "Find seller")
    w.search:ClearAllPoints()
    w.search:SetPoint("TOPLEFT", w, "TOPLEFT", UI.DIALOG_PAD, -106.6)
    w.search:SetPoint("TOPRIGHT", w, "TOPRIGHT", -UI.DIALOG_PAD, -106.6)
    w.search:SetHeight(29.9)
    UI.dialogSearch(w.search)
    function w.search:onEntryChanged()
        if w.searched then
            w.searched(self:GetText())
        end
    end
    w.sellers = control(w, "Sellers")
    w.sellers.action = function()
        UI.showSellers()
    end
    theme.buttonIcon(w.sellers, "tag")
    w.sellers:SetPoint("RIGHT", w, "TOPRIGHT", -UI.DIALOG_PAD, -78)
    w.empty = text(w.list, "GameFontHighlight")
    w.empty:SetFontObject(theme.text("ForeverFlipSellerEmpty", 12.3, colors.white))
    w.empty:SetPoint("CENTER", w.list, "CENTER", 0, 10)
    w.help = text(w.list, "GameFontHighlightSmall")
    w.help:SetFontObject(theme.text("ForeverFlipSellerHelp", 10.5, colors.muted))
    w.help:SetPoint("TOP", w.empty, "BOTTOM", 0, -6)
    w.page = foot.status
    w.prev = UI.dialogArrow(foot, "chevron-left", function(self)
        self.action()
    end)
    w.next = UI.dialogArrow(foot, "chevron-right", function(self)
        self.action()
    end)
    w.back, w.apply = control(foot, "Cancel"), control(foot, "Import", true)
    w:SetScript("OnHide", function()
        w.preview = nil
        w.search:ClearFocus()
    end)
    return w
end

-- One page of the window. `o`: { kind, name, icon, title, note, count, rows, offset, render, refresh,
-- empty, help, back, apply, ready, applied, search }.
local function page(o)
    local w = window()
    local size, rows = PAGES[o.kind], o.rows
    local offset = math.max(0, math.min(o.offset or 0, math.floor((#rows - 1) / size) * size))
    local shown = {}
    for i = 1, math.min(size, #rows - offset) do
        shown[i] = o.render(rows[offset + i], offset)
    end
    w.setName(o.name)
    w.setIcon(o.icon)
    w.heading:SetText(o.title)
    w.note:SetShown(o.note ~= nil)
    w.note:SetText(o.note or "")
    w.count:SetText(o.count or "")
    w.sellers:SetShown(o.sellers == true)
    w.searched = nil
    w.search:SetShown(o.search ~= nil)
    if o.search then
        if w.search:GetText() ~= o.search.text then
            w.search:SetText(o.search.text)
        end
        w.searched = o.search.changed
    end
    local top = o.search and 143.5 or o.note and 106.6 or o.sellers and 99.4 or 89.8
    local least = o.kind == "review" and 1 or 2
    local height = math.max(least, #shown) * UI.DIALOG_KINDS[o.kind].height + (o.kind == "review" and 5.8 or 7.6)
    w.list.kind = o.kind
    w.list:SetPoint("TOP", w, "TOP", 0, -top)
    w.list:SetHeight(height)
    w:SetSize(WIDTHS[o.kind], top + height + 7 + UI.DIALOG_FOOT + UI.DIALOG_PAD)
    w.list.fill(shown)
    w.empty:SetShown(#rows == 0)
    w.help:SetShown(#rows == 0 and o.help ~= nil)
    w.empty:SetText(o.empty or "")
    w.help:SetText(o.help or "")
    local paged = #rows > size
    local pages = math.max(1, math.ceil(#rows / size))
    w.page:SetText(
        o.status
            or string.format(L("Page %d of %d"), offset / size + 1, pages)
                .. " · "
                .. string.format(L("%d rows"), #rows)
    )
    w.prev:SetShown(paged)
    w.next:SetShown(paged)
    w.prev:SetEnabled(offset > 0)
    w.next:SetEnabled(offset + size < #rows)
    w.prev.action = function()
        o.refresh(offset - size)
    end
    w.next.action = function()
        o.refresh(offset + size)
    end
    w.back:SetShown(o.back ~= nil)
    w.back.action = o.back
    w.apply:SetText(o.apply)
    w.apply:SetEnabled(o.ready ~= false)
    w.apply.action = o.applied
    w.foot.buttons({ w.prev, w.next, w.back, w.apply })
    w.preview = nil
    UI.common.showWindow(w)
    return w
end

local function closeReview()
    window():Hide()
end

function UI.showSellers(names)
    local scope = F.Engine.scope()
    local wanted = ""
    local show
    local function changed(value)
        wanted = value
        show()
    end
    function show(offset)
        local rows, ignored = {}, 0
        local all = names or F.Sellers.names()
        for _, name in ipairs(all) do
            ignored = ignored + (F.Sellers.ignored(name) and 1 or 0)
            if wanted == "" or U.fold(name):find(U.fold(wanted), 1, true) then
                rows[#rows + 1] = name
            end
        end
        page({
            kind = "seller",
            name = "Sellers",
            icon = "tag",
            title = names and L("Ignore seller") or L("Ignored sellers"),
            note = string.format(L("Ignored sellers stay out of the deals of %s."), UI.houseName()),
            rows = rows,
            offset = offset,
            search = { text = wanted, changed = changed },
            status = string.format(L("%d ignored"), ignored)
                .. " · "
                .. string.format(L("%d allowed"), #all - ignored),
            empty = names and L("No known sellers.") or L("No sellers ignored here."),
            help = L("Select a deal with a known seller, then choose Ignore seller."),
            render = function(name, at)
                local off = F.Sellers.ignored(name)
                return {
                    glyph = "tag",
                    name = name,
                    info = L(off and "Ignored" or "Allowed"),
                    label = off and L("Allow seller") or L("Ignore seller"),
                    on = off,
                    action = function()
                        if F.Sellers.set(name, not off, scope) then
                            show(at)
                            UI.refresh()
                        else
                            closeReview()
                        end
                    end,
                }
            end,
            refresh = show,
            apply = L("Done"),
            applied = closeReview,
        })
    end
    show()
end

local reasonText = {
    ignored = "Ignored item",
    unknown = "Unknown item. Search the auction house.",
    price = "No maximum price. Enter a price or a percentage.",
    filters = "Unsupported search filters. Kept as a draft.",
    range = "Invalid price range. Check the minimum and maximum.",
    invalid = "Invalid entry",
    choose = "Choose the item and variant to import.",
    duplicate = "Multiple rules for the same item",
    existing = "A purchase rule already exists.",
    house = "Return to the original auction house.",
    api = "Auctionator could not read this list.",
    limit = "Import limit reached (500 entries or 100,000 characters).",
}

local function plain(s)
    return (tostring(s or ""):gsub("[|%c]", " "))
end

local function summary(c)
    return string.format(
        L("Ready %d    Imported %d    Conflicts %d    Drafts %d    Skipped %d"),
        c.ready,
        c.imported,
        c.conflict,
        c.draft,
        c.skipped
    )
end

local function itemPicture(key)
    local item = key and U.parseKey(key)
    return item and icon(item.id) or 134400
end

-- The limit of a rule in words: "Up to 12g 40s", "80% of the usual price", "No maximum".
local function limitText(e, max)
    if e.percent then
        return string.format(L("Up to %d%% of the usual price"), e.percent)
    elseif not max or max <= 0 then
        return L("No maximum")
    elseif e.min then
        return U.money(e.min) .. " – " .. U.money(max)
    end
    return L("Up to") .. " " .. U.money(max)
end

-- What the field of a row holds: gold with its fraction, as "12.4", or "80%".
local function limitField(e)
    if e.percent then
        return e.percent .. "%"
    end
    return e.max and (string.format("%.4f", e.max / 10000):gsub("0+$", ""):gsub("%.$", "")) or ""
end

local function readLimit(value)
    local gold = value:match("^%s*(%d+[%.,]?%d*)%s*$")
    if gold then
        local copper = math.floor((tonumber((gold:gsub(",", "."))) or 0) * 10000 + 0.5)
        return copper > 0 and copper or nil
    end
    return S.parseMax(value)
end

local function chooseItem(e, back, offset)
    page({
        kind = "item",
        name = "Item picker",
        icon = "shopping-bag",
        title = L("Choose an item"),
        note = plain(e.name),
        rows = e.choices,
        offset = offset,
        render = function(item)
            return {
                icon = itemPicture(item.key),
                name = plain(item.name),
                info = item.key,
                pick = function()
                    e.key, e.label = item.key, item.name
                    back()
                end,
            }
        end,
        refresh = function(at)
            chooseItem(e, back, at)
        end,
        status = L("Select one item"),
        apply = L("Cancel"),
        applied = back,
    })
end

function UI.previewShopping(p, offset)
    local c = S.review(p)
    UI.lastShoppingPreview = p
    local function refresh(at)
        UI.previewShopping(p, at)
    end
    local function render(e, at)
        local function back()
            refresh(at)
        end
        local row = {
            icon = itemPicture(e.key),
            name = plain(e.label or e.name or e.raw) .. (e.qty and " ×" .. e.qty or ""),
            info = limitText(e, e.max),
        }
        local kind = e.reason and STATUS_WARN or STATUS_GOOD
        local said = e.reason == "price" and L("Set maximum")
            or e.reason and L(reasonText[e.reason])
            or e.imported and L("Imported")
            or L("Ready to import")
        row.state = UI.C[kind] .. said .. "|r"
        if e.reason == "choose" then
            row.label, row.action = L("Choose item"), function()
                chooseItem(e, back)
            end
        elseif e.reason == "unknown" then
            row.label, row.action =
                L("Search"), function()
                    local w = window()
                    w.count:SetText(L("checking..."))
                    if not S.resolveDraft(p, e, function()
                        if w:IsShown() and w.preview == p then
                            back()
                        end
                    end) then
                        w.count:SetText(L("Unknown item. Search the auction house."))
                    end
                end
        elseif not e.imported and (not e.reason or e.reason == "price" or e.reason == "range") then
            row.field = limitField(e)
            row.save = function(value)
                local max, percent = readLimit(value)
                if (max or percent) and S.validRange(e.min, max) then
                    e.max, e.percent = max, percent
                    back()
                else
                    window().count:SetText(UI.C.warn .. L(reasonText.range) .. "|r")
                end
            end
        end
        return row
    end
    local w = page({
        kind = "review",
        name = "Review",
        title = p.error and L(reasonText[p.error]) or L("Review shopping list"),
        count = string.format(L("%d ready"), c.ready) .. " · " .. string.format(L("%d drafts"), #p.rows - c.ready),
        rows = p.rows,
        offset = offset,
        render = render,
        refresh = refresh,
        empty = L("The list has no items."),
        back = closeReview,
        apply = L("Import") .. (c.ready > 0 and " (" .. c.ready .. ")" or ""),
        ready = c.ready > 0,
        applied = function()
            -- A click on a button leaves the focus in the field, so a limit still being typed is read now.
            for _, r in ipairs(window().rows) do
                local field = rawget(r, "field")
                if field and field:HasFocus() then
                    field:ClearFocus()
                end
            end
            local counts = S.applyPreview(p)
            F.Engine.notify(summary(counts))
            UI.refresh()
            refresh(offset)
        end,
    })
    w.preview = p
    w.count.said = summary(c)
end

-- Review list: every rule of the saved list with its status, and the way to its purchase. Buy opens
-- the item on the page, where the price is checked and the purchase confirmed.
function UI.reviewShopping(offset)
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local now = F.Engine.clock()
    local rows = S.keys()
    page({
        kind = "review",
        name = "Review",
        title = L("Review shopping list"),
        sellers = true,
        rows = rows,
        offset = offset,
        render = function(key)
            local e = S.saved(key)
            local max = S.maxOf(e, key)
            local match, cheap = UI.shoppingMatch(key, history, now)
            local waits, opens = S.waiting(key)
            local said = waits and UI.shopWaitText(waits, opens)
                or match and UI.C.good .. L("At your price") .. "|r"
                or not cheap and L("Not on sale")
                or UI.C.warn .. L("Above your price") .. "|r"
            return {
                icon = itemPicture(key),
                name = plain(U.linkName(UI.shared.nameOf(key, nil, e.name)) or e.name)
                    .. (e.qty and " ×" .. e.qty or ""),
                info = limitText(e, max),
                state = said,
                label = L("Buy"),
                action = match and not waits and function()
                    closeReview()
                    UI.openShopping(key)
                end or nil,
            }
        end,
        refresh = UI.reviewShopping,
        empty = L("The shopping list is empty."),
        back = closeReview,
        apply = L("Done"),
        applied = closeReview,
    })
end

function UI.auctionatorShopping()
    local function show(offset)
        page({
            kind = "item",
            name = "Import",
            icon = "download",
            title = L("From Auctionator"),
            note = L("Choose a shopping list to review."),
            rows = F.Compat.auctionatorLists(),
            offset = offset,
            render = function(name)
                return {
                    glyph = "list",
                    name = plain(name),
                    pick = function()
                        UI.previewShopping(S.preview(nil, name))
                    end,
                }
            end,
            refresh = show,
            empty = L("The list has no items."),
            apply = L("Cancel"),
            applied = closeReview,
        })
    end
    show()
end

-- The window of Add item and Hide item: find the item, then say what to pay and how many. The field
-- at the top finds items by name among the prices this house has; with nothing typed the list is what
-- is in the bags. A click takes the item, and the panel under the list shows its prices and asks for the
-- two limits, filled in already. A name the addon has no price for is looked up on the auction house.
local PICK_ROWS = 6
-- Where the list starts, its height, the height of the panel under it and the room its fields take.
local PICKER_TOP, PICKER_LIST, PICKER_ENTRY, LIMITS_ROOM = 101, 265.6, 62, 218
local suggestIndex, picker

-- { key, id, name, folded } of every item with a usual price on this house, built once a scope.
local function suggestNames()
    local scope = F.Engine.scope()
    if suggestIndex and suggestIndex.scope == scope then
        return suggestIndex.list
    end
    local list, seen = {}, {}
    local history = F.Data.market(F.db, scope).history
    local function add(key)
        local item = U.parseKey(key)
        if not item or seen[item.id] then
            return
        end
        local name = U.itemInfo(item.id)
        if type(name) == "string" and name ~= "" then
            seen[item.id] = true
            list[#list + 1] = { key = key, id = item.id, name = name, folded = U.fold(name) }
        end
    end
    for _, key in ipairs(S.keys()) do
        add(key)
    end
    for key in pairs(history) do
        add(key)
    end
    suggestIndex = { scope = scope, list = list }
    return list
end

-- What the bags hold and the auction house takes, one entry an item.
local function bagNames()
    local list, seen = {}, {}
    for _, b in ipairs(F.AH.bagItems()) do
        local item = b.key and U.parseKey(b.key)
        local name = item and not seen[item.id] and U.itemInfo(item.id)
        if type(name) == "string" then
            seen[item.id] = true
            list[#list + 1] = { key = b.key, id = item.id, name = name, folded = U.fold(name) }
        end
    end
    table.sort(list, function(a, b)
        return a.name < b.name
    end)
    return list
end

local function pickerEntry()
    return UI.shopHidden and UI.hiddenItem or UI.shopItem
end

-- The items for the field's text, names that start with it first.
local function found()
    local typed = pickerEntry():GetText() or ""
    local wanted = U.fold(typed:match("^%s*(.-)%s*$") or "")
    if typed:find("|H", 1, true) or wanted:match("^%d+$") then
        return {}
    end
    local first, inside = {}, {}
    for _, e in ipairs(#wanted < 2 and bagNames() or suggestNames()) do
        local at = wanted == "" and 1 or e.folded:find(wanted, 1, true)
        if at then
            local into = at == 1 and first or inside
            into[#into + 1] = e
        end
    end
    local function byName(a, b)
        return a.name < b.name
    end
    table.sort(first, byName)
    table.sort(inside, byName)
    for _, e in ipairs(inside) do
        first[#first + 1] = e
    end
    return first
end

-- The item the field names: the draft another page opened, or the item of that name.
local function named()
    local typed = pickerEntry():GetText() or ""
    local draft = UI.shopDraft
    if typed == "" then
        return nil
    elseif draft and not UI.shopHidden and draft.name == typed then
        return draft
    end
    local taken = picker.taken
    if taken and taken.name == typed then
        return taken
    end
    for _, e in ipairs(picker.items) do
        if e.name == typed then
            return e
        end
    end
end

local function usualOf(key)
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    local usual = h and F.Market.usual(h)
    return U.finite(usual) and usual > 0 and math.floor(usual + 0.5) or nil
end

-- What the window still waits for, or what the purchase may come to.
local function pickerSays(entry)
    local typed = pickerEntry():GetText() or ""
    if typed == "" then
        local pages = math.max(1, math.ceil(#picker.items / PICK_ROWS))
        return UI.shopHidden and L("Hidden items never become deals.")
            or pages > 1 and string.format(L("Page %d of %d"), picker.offset / PICK_ROWS + 1, pages)
            or #picker.items > 0 and L("Items in your bags")
            or ""
    elseif UI.shopHidden then
        return L("Hidden items never become deals.")
    end
    local limits = UI.common.draftLimits()
    if not limits then
        return UI.C.warn .. L("Enter the most you pay for one and how many.") .. "|r"
    end
    local usual = entry and usualOf(entry.key)
    local each = limits.max or usual and math.floor(usual * limits.percent / 100)
    return each and string.format(L("At most %s in total"), U.money(each * limits.qty)) or ""
end

-- The panel under the list, for what is in the fields now.
local function paintEntry()
    if not picker then
        return
    end
    local typed, panel = pickerEntry():GetText() or "", picker.entry
    local open = not UI.shopHidden and (typed ~= "" or UI.shopMax:GetText() ~= "")
    for _, e in ipairs({ UI.shopMax, UI.shopQty }) do
        e:SetShown(open)
        e.label:SetShown(open)
    end
    panel.icon:SetShown(open)
    panel.rim:SetShown(open)
    panel.name:SetShown(open)
    panel.info:SetShown(open)
    panel.hint:SetShown(not open)
    local e = named()
    if open then
        local id = e and (e.id or (U.parseKey(e.key) or {}).id)
        panel.icon:SetTexture(id and icon(id) or 134400)
        panel.name:SetText(U.linkName(typed) or typed)
        local parts = {}
        if e then
            local history = F.Data.market(F.db, F.Engine.scope()).history
            local cheap, usual = S.cheapest(e.key, history, F.Engine.clock()), usualOf(e.key)
            parts[1] = cheap and string.format(L("cheapest %s"), U.money(cheap))
            parts[#parts + 1] = usual and string.format(L("%s usual"), U.money(usual))
            if S.saved(e.key) then
                parts[#parts + 1] = L("on your list")
            end
        end
        panel.info:SetText(
            parts[1] and UI.sentence(table.concat(parts, " · "))
                or not e and L("Looked up on the auction house when you add it.")
                or L("No price seen yet.")
        )
    end
    picker.status:SetText(pickerSays(e))
end

local function paintPicker()
    if not picker or not picker:IsShown() then
        return
    end
    local rows, items = {}, picker.items
    local size = PICK_ROWS
    picker.offset = math.max(0, math.min(picker.offset, math.floor((#items - 1) / size) * size))
    local typed = pickerEntry():GetText()
    for i = 1, math.min(size, #items - picker.offset) do
        local e = items[picker.offset + i]
        local usual, held = usualOf(e.key), F.Crafting.have(e.id, true)
        local parts = {}
        if held > 0 then
            parts[1] = string.format(L("%d in bags"), held)
        end
        if usual then
            parts[#parts + 1] = string.format(L("%s usual"), U.plainMoney(usual))
        end
        rows[i] = {
            icon = icon(e.id),
            name = e.name,
            info = table.concat(parts, " · "),
            picked = e.name == typed or i == picker.cursor,
            pick = function()
                UI.shopSuggestChoose(e)
            end,
        }
    end
    picker.shown = #rows
    picker.list.fill(rows)
    picker.empty:SetShown(#items == 0)
    picker.empty:SetText(
        (typed or "") == "" and L("Type the name of an item.")
            or L("No item of that name has a price here yet. You can still add it.")
    )
    local paged = #items > size
    picker.prev:SetShown(paged)
    picker.next:SetShown(paged)
    picker.prev:SetEnabled(picker.offset > 0)
    picker.next:SetEnabled(picker.offset + size < #items)
    picker.foot.buttons({ picker.prev, picker.next, picker.cancel, UI.shopAdd })
    paintEntry()
end

-- Fills the limits for an item: those of its rule when it is on the list, else its usual price. What
-- the player typed stays; what an earlier choice filled in does not.
local function fillLimits(e)
    if UI.shopHidden or not e then
        return
    end
    local rule, usual = S.saved(e.key), usualOf(e.key)
    local max = rule and (rule.percent and rule.percent .. "%" or rule.max and U.plainMoney(rule.max))
        or usual and U.plainMoney(usual)
        or ""
    local shown = UI.shopMax:GetText()
    if shown == "" or shown == picker.filledMax then
        UI.shopMax:SetText(max)
        picker.filledMax = max
    end
    local qty = tostring(rule and rule.qty or 1)
    shown = UI.shopQty:GetText()
    if shown == "" or shown == "1" or shown == picker.filledQty then
        UI.shopQty:SetText(qty)
        picker.filledQty = qty
    end
end

-- Reads the list again for what the field holds.
function UI.shopSuggest()
    if not picker then
        return
    end
    picker.items, picker.offset, picker.cursor, picker.taken = found(), 0, nil, false
    if (pickerEntry():GetText() or "") ~= "" and picker:IsShown() then
        fillLimits(named())
    end
    paintPicker()
end

function UI.shopSuggestChoose(e)
    if not e then
        return
    end
    picker.taken = e
    if not UI.shopHidden and e.key:sub(1, 2) == "c:" then
        -- A commodity is this very item: Add needs no search for its name. Gear of one name comes in
        -- several kinds, so that still goes through the lookup.
        UI.shopDraft = { key = e.key, name = e.name }
    end
    UI.common.put(pickerEntry(), e.name)
    fillLimits(e)
    UI.common.shopLookupState()
    paintPicker()
    if not UI.shopHidden and picker:IsShown() then
        -- The next thing to fill in: the price while there is none, else the quantity.
        local next = UI.shopMax:GetText() == "" and UI.shopMax or UI.shopQty
        next:SetFocus()
        next:HighlightText()
    end
end

-- Enter in the field takes the row under the cursor, or the first one while the text names no item.
-- False when there is nothing to take: Enter then adds.
function UI.shopSuggestPick()
    if not picker or not picker:IsShown() then
        return false
    end
    local typed = pickerEntry():GetText() or ""
    local at = picker.cursor or typed ~= "" and not named() and 1
    local e = at and picker.items[picker.offset + at]
    picker.cursor = nil
    UI.shopSuggestChoose(e or nil)
    return e ~= nil and e ~= false
end

function UI.openItemPicker()
    suggestIndex = nil -- a scan since may have added items
    local hidden = UI.shopHidden and true or false
    UI.shopItem:SetShown(not hidden)
    UI.hiddenItem:SetShown(hidden)
    picker.setName(hidden and "Hide item" or "Add item")
    picker.entry:SetShown(not hidden)
    picker:SetHeight(PICKER_TOP + PICKER_LIST + (hidden and 0 or PICKER_ENTRY + 7) + 7 + UI.DIALOG_FOOT + UI.DIALOG_PAD)
    if UI.shopQty:GetText() == "" then
        UI.shopQty:SetText("1")
    end
    UI.common.showWindow(picker)
    UI.shopSuggest()
    UI.common.shopLookupState()
    pickerEntry():SetFocus()
end

-- The fields of the window: the item at the top, the two limits in the panel under the list.
local function pickerFields()
    local theme, colors = UI.theme, UI.theme.rgb
    UI.shopItem, UI.hiddenItem = UI.inputRow(picker, "Find item"), UI.inputRow(picker, "Find item")
    for _, e in ipairs({ UI.shopItem, UI.hiddenItem }) do
        e:ClearAllPoints()
        e:SetPoint("TOPLEFT", picker, "TOPLEFT", UI.DIALOG_PAD, -UI.DIALOG_TOP)
        e:SetPoint("TOPRIGHT", picker, "TOPRIGHT", -UI.DIALOG_PAD, -UI.DIALOG_TOP)
        e:SetHeight(29.9)
        UI.dialogSearch(e)
    end
    local panel = CreateFrame("Frame", nil, picker)
    panel:SetPoint("TOPLEFT", picker.list, "BOTTOMLEFT", 0, -7)
    panel:SetPoint("TOPRIGHT", picker.list, "BOTTOMRIGHT", 0, -7)
    panel:SetHeight(PICKER_ENTRY)
    theme.panel(panel, colors.panel, colors.line)
    picker.entry = panel
    panel.icon = panel:CreateTexture(nil, "ARTWORK")
    panel.icon:SetSize(30, 30)
    panel.icon:SetPoint("LEFT", 12.3, 0)
    panel.rim = theme.itemRim(panel, panel.icon)
    local function line(font, y)
        local fs = text(panel, "GameFontHighlight")
        fs:SetFontObject(font)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        fs:SetPoint("LEFT", 52, y + theme.TEXT_LIFT)
        fs:SetPoint("RIGHT", -LIMITS_ROOM, y + theme.TEXT_LIFT)
        UI.hoverOnly(fs)
        return fs
    end
    panel.name = line(theme.strong("ForeverFlipDialogItem", 12.3, colors.white), 8)
    panel.info = line(theme.text("ForeverFlipDialogInfo", 10.5, colors.muted), -8.3)
    panel.hint = text(panel, "GameFontHighlightSmall")
    panel.hint:SetFontObject(theme.text("ForeverFlipSellerHelp", 10.5, colors.muted))
    panel.hint:SetPoint("CENTER", 0, theme.TEXT_LIFT)
    panel.hint:SetText(L("Choose an item to set its price and quantity."))
    -- A caption over its field.
    local function limit(caption, width, right)
        local e = UI.shared.editbox(panel, width)
        e:SetSize(width, 26.3)
        local field = rawget(e, "ffField")
        if field then
            field.m:ClearAllPoints()
            field.m:SetAllPoints(e)
        end
        e:SetTextInsets(6, 6, 0, 0)
        e:SetFontObject(theme.text("ForeverFlipField", 11.4, colors.soft))
        e:ClearAllPoints()
        e:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -right, 8)
        e.label = text(panel, "GameFontHighlightSmall")
        e.label:SetFontObject(theme.text("ForeverFlipDialogInfo", 10.5, colors.muted))
        e.label:SetText(L(caption))
        e.label:SetPoint("BOTTOMLEFT", e, "TOPLEFT", 1, 5 + theme.TEXT_LIFT)
        return e
    end
    UI.shopQty, UI.shopMax = limit("Quantity", 64, 12.3 + 118 + 10), limit("Most per unit", 118, 12.3)
    UI.shopQty:SetText("1")
    UI.tip(
        UI.shopMax,
        "Most per unit",
        "The most you pay for one: a price (12g 50s) or a share of the usual price (80%)."
    )
    UI.layoutShopEntry = paintEntry
end

-- What typing, Enter and Tab do in the fields.
local function pickerKeys()
    local function changed(self)
        local draft = UI.shopDraft
        if self == UI.shopItem and draft and draft.name ~= self:GetText() then
            UI.shopDraft = nil
        end
        UI.common.shopLookupState()
        if UI.common.typed(self) then
            UI.shopSuggest()
        end
        paintEntry()
    end
    UI.shopItem.onEntryChanged, UI.hiddenItem.onEntryChanged = changed, changed
    -- Some client skins replace the field's OnTextChanged after inputRow sets it, so the button's state
    -- hangs on the field as well: an edit of a failed draft always resets it.
    local function edited()
        UI.common.shopLookupState()
        paintEntry()
    end
    for _, e in ipairs({ UI.shopItem, UI.shopMax, UI.shopQty }) do
        if e:GetScript("OnTextChanged") then
            e:HookScript("OnTextChanged", edited)
        else
            e:SetScript("OnTextChanged", edited)
        end
    end
    for _, e in ipairs({ UI.shopItem, UI.hiddenItem }) do
        UI.shopSuggestKeys(e)
        e:SetScript("OnEnterPressed", function(self)
            if UI.shopSuggestPick() then
                return
            end
            self:ClearFocus()
            UI.shopAdd:Click()
        end)
    end
    for e, after in pairs({ [UI.shopItem] = UI.shopQty, [UI.shopQty] = UI.shopMax, [UI.shopMax] = UI.shopItem }) do
        e:SetScript("OnTabPressed", function()
            after:SetFocus()
        end)
    end
    for _, e in ipairs({ UI.shopQty, UI.shopMax }) do
        e:SetScript("OnEnterPressed", function(self)
            self:ClearFocus()
            UI.shopAdd:Click()
        end)
        e:HookScript("OnEscapePressed", function()
            picker:Hide()
        end)
    end
end

local function hideTyped()
    local typed = UI.hiddenItem:GetText()
    F.Engine.notify("looking")
    S.find(typed, function(key, name, message)
        if not key then
            return F.Engine.notify(message)
        end
        if not S.blocked(key) then
            local saved = S.saved(key)
            if saved then
                S.remove(key)
            end
            S.block(key, name, saved or "here")
        end
        if UI.hiddenItem:GetText() == typed then
            UI.hiddenItem:SetText("")
        end
        picker:Hide()
        F.Engine.notify("saved")
    end)
end

function UI.createItemPicker()
    local theme, colors = UI.theme, UI.theme.rgb
    picker = UI.dialog("ForeverFlipItemPicker", WIDTHS.item, PICKER_TOP + PICKER_LIST + 140, "Add item")
    UI.itemPicker = picker
    picker:Hide()
    picker.items, picker.offset, picker.taken = {}, 0, false
    UI.dialogList(picker, "item")
    picker.list:SetPoint("TOP", picker, "TOP", 0, -PICKER_TOP)
    picker.list:SetHeight(PICKER_LIST)
    UI.dialogFoot(picker)
    picker.empty = text(picker.list, "GameFontHighlightSmall")
    picker.empty:SetFontObject(theme.text("ForeverFlipSellerEmpty", 12.3, colors.white))
    picker.empty:SetPoint("CENTER")
    pickerFields()
    local function turn(step)
        picker.offset, picker.cursor = picker.offset + step * PICK_ROWS, nil
        paintPicker()
    end
    picker.prev = UI.dialogArrow(picker.foot, "chevron-left", function()
        turn(-1)
    end)
    picker.next = UI.dialogArrow(picker.foot, "chevron-right", function()
        turn(1)
    end)
    picker.cancel = UI.dialogButton(button(picker.foot, "Cancel", 79, function()
        picker:Hide()
    end))
    UI.shopAdd = UI.dialogButton(
        button(picker.foot, "Add to list", 112, function()
            if UI.shopHidden then
                hideTyped()
            else
                UI.common.addShoppingRule()
            end
        end),
        true
    )
    pickerKeys()
    picker:HookScript("OnHide", function()
        for _, e in ipairs({ UI.shopItem, UI.hiddenItem, UI.shopMax, UI.shopQty }) do
            e:ClearFocus()
        end
    end)
    return picker
end

-- Up and Down move the cursor in the list.
function UI.shopSuggestKeys(entry)
    if entry.SetAltArrowKeyMode then
        entry:SetAltArrowKeyMode(false)
    end
    entry:HookScript("OnArrowPressed", function(_, key)
        local n = picker.shown or 0
        if key == "DOWN" then
            picker.cursor = math.min(n, (picker.cursor or 0) + 1)
        elseif key == "UP" then
            picker.cursor = (picker.cursor or 1) > 1 and picker.cursor - 1 or nil
        end
        paintPicker()
    end)
    entry:HookScript("OnEscapePressed", function()
        picker:Hide()
    end)
end
