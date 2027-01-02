-- The materials window of Crafting and Levelling. The player reviews every material before any
-- auction-house request: which to buy (a tick per row) and how many (the Buy field). The products
-- field of Crafting rebuilds the plan. Nothing is bought until the button, and each purchase still
-- waits for its own confirmation, at the price of that moment.
-- The rules are shared; the window itself is drawn by a view, Modern's below or Classic's own. Classic
-- also asks how far over the planned price a purchase may go, and in what order.
local UI = ForeverFlip.UI
local S = UI.shared
local F, U, L = S.F, S.U, S.L
local button, text, icon = S.button, S.text, S.icon

local PADS = { { 0, "Plan price" }, { 0.1, "+10%" }, { 0.25, "+25%" } }
local ORDERS = { { "list", "Plan order" }, { "cheap", "Cheapest first" }, { "dear", "Dearest first" } }
UI.common.MATERIAL_PADS, UI.common.MATERIAL_ORDERS = PADS, ORDERS

UI.common.COMPARE_TIP =
    "Says whether a merchant or the auction house sells an item for less, with the discount your character gets from merchants. Shown in Buy materials, on the shopping list and in item tooltips."

-- What is saved --------------------------------------------------------------------------------
local function popupSettings()
    if UI.common.materialView.plain then
        return 0, "list"
    end
    local s = F.db and F.db.settings or {}
    local pad, order = tonumber(s.materialPricePad) or 0, s.materialOrder
    local okPad, okOrder = false, false
    for _, p in ipairs(PADS) do
        okPad = okPad or p[1] == pad
    end
    for _, o in ipairs(ORDERS) do
        okOrder = okOrder or o[1] == order
    end
    return okPad and pad or 0, okOrder and order or "list"
end

local function remember(key, value)
    if F.db and F.db.settings then
        F.db.settings[key] = value
    end
end

-- The plan as the player set it ------------------------------------------------------------------
-- A material as the player set it: its amount, its price limit with the allowance, or nil when
-- switched off or set to zero.
local function adjusted(w, item)
    if w.skip[item.key] then
        return nil
    end
    local qty = w.amount[item.key] or item.qty
    if not qty or qty <= 0 then
        return nil
    end
    local copy = {}
    for k, v in pairs(item) do
        copy[k] = v
    end
    local unit = item.max or item.unit
    local planned = item.total or item.cost or unit and unit * item.qty
    if qty ~= item.qty and item.tiers then
        local left = qty
        planned = 0
        for i = 1, #item.tiers, 2 do
            local take = math.min(left, item.tiers[i + 1])
            planned, left = planned + take * item.tiers[i], left - take
            if left == 0 then
                unit = item.tiers[i]
                break
            end
        end
        planned = planned + left * unit
    elseif planned and item.qty > 0 then
        planned = planned / item.qty * qty
    end
    copy.qty = qty
    copy.max = unit and math.floor(unit * (1 + w.pad) + 0.5) or nil
    copy.planned = planned and item.qty > 0 and math.floor(planned + 0.5) or nil
    copy.total = planned and item.qty > 0 and math.floor(planned * (1 + w.pad) + 0.5) or nil
    copy.cost, copy.tiers = nil, nil
    return copy
end

-- A row both sell, as the player chose to get all of it: "auction" or "merchant". Without a choice it
-- stays as planned, and resolving a resolved row again changes nothing.
local function resolved(w, item)
    local choice = item.shop and w.source[item.key]
    if not choice then
        return item
    end
    local units = (item.qty or 0) + (item.merchant or 0)
    local copy = {}
    for k, v in pairs(item) do
        copy[k] = v
    end
    copy.tiers, copy.cost = nil, nil
    if choice == "merchant" then
        copy.merchant, copy.merchantUnit, copy.merchantTotal = units, item.shop, units * item.shop
        copy.qty, copy.max, copy.total = nil, nil, nil
    else
        local own = item.qty and (item.total or item.qty * (item.max or item.unit or item.auctionUnit)) or 0
        copy.total = own + (item.merchant or 0) * item.auctionUnit
        copy.max = math.max(item.qty and (item.max or item.unit) or 0, item.auctionUnit)
        copy.qty, copy.merchant, copy.merchantUnit, copy.merchantTotal = units, nil, nil, nil
    end
    return copy
end

-- The caller's list (what the plan buys at the auction house) with the player's choices: rows sent to
-- a merchant leave it, rows brought from the merchant's part join it.
local function chosenList(w, list)
    if not next(w.source) then
        return list or {}
    end
    local out, seen = {}, {}
    for _, item in ipairs(list or {}) do
        local now = resolved(w, item)
        seen[item.key] = true
        if now.qty then
            out[#out + 1] = now
        end
    end
    for _, item in ipairs(w.items) do
        if not seen[item.key] and w.source[item.key] == "auction" then
            out[#out + 1] = item
        end
    end
    return out
end

-- The plan's rows as chosen: w.items to buy at the auction house, w.rest to know of, w.display both
-- in the plan's order, so a row stays where it is when its source changes.
local function split(w)
    w.items, w.rest, w.display, w.merchantCost = {}, {}, {}, 0
    for _, part in ipairs(w.base) do
        for _, item in ipairs(part) do
            local now = resolved(w, item)
            local list = now.qty and w.items or w.rest
            list[#list + 1] = now
            w.display[#w.display + 1] = now
            w.merchantCost = w.merchantCost + (now.merchant and now.merchantTotal or 0)
        end
    end
end

local function applyChoices(w, list)
    local out = {}
    for _, item in ipairs(chosenList(w, list)) do
        local copy = item and item.key and adjusted(w, item)
        if copy then
            out[#out + 1] = copy
        end
    end
    if w.order ~= "list" then
        local dear = w.order == "dear"
        table.sort(out, function(a, b)
            local x, y = a.total or 0, b.total or 0
            if x == y then
                return (a.id or 0) < (b.id or 0)
            end
            return dear and x > y or not dear and x < y
        end)
    end
    return out
end

-- The window -------------------------------------------------------------------------------------
-- What the material at hand costs now: the lots just read, or the quote the game gave for them.
local function priceNow(item)
    local op = item.op
    return op and op.state == "quoted" and op.cost or item.deal and item.deal.cost
end

-- On a row both sell: what the other of the two asks, and a warning when that is less than here. While
-- the run is under way, the price just read counts.
local function rivalOf(item)
    if not item.shop then
        return nil
    end
    local live = priceNow(item)
    local units = item.op and item.op.qty or item.deal and item.deal.qty
    local auction = live and live / math.max(1, units or 1) or item.auctionUnit
    local where, _, shop = F.Crafting.cheaperSource(item.id, auction)
    if not where or where == "same" or item.qty and item.merchant then
        return nil
    elseif item.qty then
        return where == "merchant" and UI.C.warn .. string.format(L("cheaper at a merchant: %s"), U.money(shop)) .. "|r"
            or string.format(L("a merchant asks %s"), U.money(shop))
    end
    auction = U.money(math.floor(auction + 0.5))
    return where == "auction" and UI.C.warn .. string.format(L("cheaper on the auction house: %s"), auction) .. "|r"
        or string.format(L("the auction house asks %s"), auction)
end

-- What the row of a material says of its units that are not for the auction house: those a merchant
-- sells, those the player makes, and those that lie in the bank or the mail.
local function noteOf(item, held)
    local parts = {}
    if item.merchant and not (item.shop and not item.qty) then
        parts[1] = item.qty and string.format(L("%d from a merchant"), item.merchant) or L("sold by a merchant")
    end
    parts[#parts + 1] = rivalOf(item)
    if item.make then
        parts[#parts + 1] = string.format(L("make %d"), item.make)
    end
    local bags = F.Crafting.have(item.id, true)
    if held > bags then
        parts[#parts + 1] = string.format(L("%d in the bank or mail"), held - bags)
    elseif #parts == 0 and not item.qty then
        parts[1] = L("in your bags")
    end
    return table.concat(parts, "  •  ")
end

local function paintPrice(w, r, item)
    if not item.qty then
        w.view.price(w, r, item.merchantUnit or false, item.merchantTotal, r.note)
        return
    end
    local copy = w.runItems and item or adjusted(w, item)
    local cost = w.view.plain and w.runItems and priceNow(item)
    if cost then
        local qty = item.op and item.op.qty or item.deal.qty
        w.view.price(w, r, math.floor(cost / math.max(1, qty) + 0.5), cost, r.note)
        return
    end
    w.view.price(w, r, copy and copy.max or item.max or item.unit, copy and copy.total, r.note)
end

-- On a row both sell, the switch of where it comes from; on a row a merchant sells, "?" naming one.
local function sourceControls(w, r, item, busy)
    if not rawget(r, "from") then
        local function small(caption, width, click)
            local b = button(r, caption, width, click)
            b.fitWidth, b.labelHeight = nil, 15
            b:SetSize(width, 15)
            return b
        end
        r.from = small("", 58, function()
            w.act.source(r)
        end)
        r.from:SetPoint("RIGHT", r, "LEFT", w.view.nameEnd, 8)
        r.who = small("?", 16, function()
            local s = r.seller
            if s then
                F.Compat.showSpot(s.map, s.x, s.y)
            end
        end)
        r.who:SetPoint("RIGHT", r.from, "LEFT", -3, 0)
        r.who:SetScript("OnEnter", function(self)
            local s = r.seller
            local map = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(s.map)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(string.format(L("Sold by %s"), s.name), 1, 0.82, 0, 1, true)
            if map then
                GameTooltip:AddLine(string.format("%s  %.1f, %.1f", map.name, s.x * 100, s.y * 100), 1, 1, 1)
            end
            GameTooltip:AddLine(L("Click to show on the map."), 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        r.who:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
    end
    local switch = item.shop and not w.runItems
    r.seller = (item.shop or item.merchant) and F.Merchant.seller(item.id) or false
    r.from:SetShown(switch and true or false)
    r.from:SetEnabled(not busy)
    if switch then
        r.from:SetText(not item.qty and L("Merchant") or item.merchant and L("Both") or L("Auction"))
    end
    r.who:SetShown(r.seller and true or false)
    local taken = (switch or r.seller) and 80 or 0
    r.name:SetPoint("RIGHT", r, "LEFT", w.view.nameEnd - taken, w.view.nameY())
end

-- What the window's controls do. The view makes the controls and hands them these.
local function controls(w)
    local act = {}
    function act.pick(r, on)
        if r.item then
            w.skip[r.item.key] = not on or nil
            w.paintRows()
        end
    end
    function act.amount(r, value)
        if r.item then
            local n = tonumber(value)
            w.amount[r.item.key] = n and math.floor(n) or 0
            paintPrice(w, r, r.item)
            w.paintTotals()
        end
    end
    -- Auction, then merchant, then auction; a row planned from both starts at the auction house.
    function act.source(r)
        local item = r.item
        if item and item.shop and not w.running and not w.completed then
            w.source[item.key] = item.qty and not item.merchant and "merchant" or "auction"
            w.amount[item.key], w.skip[item.key] = nil, nil
            split(w)
            w.paintRows()
            w.view.state(w)
        end
    end
    function act.all(on)
        for _, item in ipairs(w.items) do
            w.skip[item.key] = not on or nil
        end
        w.paintRows()
    end
    function act.quantity(value)
        if w.onQuantity then
            w.onQuantity(tonumber(value))
        end
    end
    function act.step(by)
        if w.running then
            return
        end
        local n = math.max(1, (tonumber(w.quantity:GetText()) or 0) + by)
        w.quantity:SetText(tostring(n))
        act.quantity(n)
    end
    function act.most()
        local n = not w.running and w.most and w.most()
        if n and n > 0 then
            w.quantity:SetText(tostring(n))
            act.quantity(n)
        end
    end
    function act.pad(value)
        w.pad = value
        remember("materialPricePad", value)
        w.padSeg.select(value)
        w.paintRows()
    end
    function act.order(value)
        w.order = value
        remember("materialOrder", value)
        w.orderSeg.select(value)
        w.paintTotals()
    end
    function act.scroll(offset)
        local most = math.max(0, #w.rowList() - w.visible)
        w.offset = math.max(0, math.min(most, math.floor(offset or 0)))
        w.paintRows()
    end
    function act.wheel(_, delta)
        act.scroll(w.offset - (delta or 0))
    end
    function act.moved()
        w.positioned = true
        local point, _, relPoint, x, y = w:GetPoint(1)
        if point and x and y then
            remember("materialPopupPos", { point, relPoint or point, math.floor(x + 0.5), math.floor(y + 0.5) })
        end
    end
    function act.close()
        w.running, w.completed = false, false
        if UI.materialRun and UI.materialRun.owner == w.owner then
            UI.stopMaterialRun()
        end
        w:Hide()
    end
    function act.confirm()
        if w.running then
            UI.materialRunStep(w.owner)
        elseif w.onConfirm then
            w.onConfirm(function(list)
                return applyChoices(w, list)
            end)
        end
        if UI.materialRun and UI.materialRun.owner == w.owner then
            w.running, w.completed = true, false
        end
        w.syncRun()
    end
    return act
end

local function paintTotals(w)
    -- A running or completed list already carries the chosen amounts and limits.
    local chosen = w.runItems or applyChoices(w, w.items)
    local total, planned = 0, 0
    for _, item in ipairs(chosen) do
        local cost = w.view.plain and w.runItems and priceNow(item)
        total = total + (cost or item.total or 0)
        planned = planned + (cost or item.planned or item.total or 0)
    end
    local gold = GetMoney and GetMoney() or 0
    w.chosen, w.short = #chosen, total > gold
    w.view.totals(w, { chosen = chosen, total = total, planned = planned, gold = gold })
    w.all:SetChecked(#chosen == #w.items and #w.items > 0)
    if not w.running and not w.completed then
        w.confirm:SetEnabled(
            #chosen > 0 and (w.owner ~= "craft" or not w.short) and F.AH.isOpen() and not F.Trade.busy() or false
        )
    end
end

local function paintRows(w)
    local list, run = w.rowList(), w.runItems
    local most = math.max(0, #list - w.visible)
    w.offset = math.max(0, math.min(most, w.offset))
    local busy = w.running or w.completed
    for i, r in ipairs(w.rows) do
        local index = w.offset + i
        local item = i <= w.visible and list[index]
        r.item = item or false
        r:SetShown(item and true or false)
        if item then
            -- Without an amount to buy at the auction house the row is there to be read.
            local plain = not item.qty
            local on = plain or not w.skip[item.key]
            r.icon:SetTexture(icon(item.id))
            r.icon:SetDesaturated(not on)
            r.name:SetText(
                UI.common.tiered(item.name or U.itemInfo(item.id) or string.format(L("Item %d"), item.id), item.id)
            )
            local alpha = on and 1 or 0.45
            for _, part in ipairs({ r.name, r.detail, r.need, r.have, r.total }) do
                part:SetAlpha(alpha)
            end
            r.icon:SetAlpha(on and 1 or 0.6)
            r.selected:SetShown(w.running and UI.materialRun and UI.materialRun.i == index or false)
            local held = F.Crafting.have(item.id)
            r.note = noteOf(item, held)
            paintPrice(w, r, item)
            r.need:SetText(item.need and tostring(item.need) or "—")
            r.have:SetText(tostring(held))
            local amount = not run and not plain and w.amount[item.key] or item.qty or item.merchant or 0
            if r.qty:GetText() ~= tostring(amount) then
                r.qty:SetText(tostring(amount))
            end
            r.qty:SetEnabled(on and not plain and not busy)
            r.qty:SetShown(not plain or item.merchant ~= nil)
            r.pick:SetChecked(on)
            r.pick:SetEnabled(not plain and not busy)
            r.pick:SetShown(not plain)
            sourceControls(w, r, item, busy)
            r.status:SetText(w.statusOf and w.statusOf(index, item) or "")
        end
    end
    w.bar.update(w.offset, #list, w.visible)
    w.paintTotals()
end

-- A row's state in the Status column: bought in green, still waiting muted, the one at hand plain.
local function boughtText()
    return UI.C.good .. L("bought") .. "|r"
end
local function queuedText()
    return "|cff8A8A8A" .. L("queued") .. "|r"
end
local function restText(item)
    return "|cff8A8A8A" .. (item.merchant and L("merchant") or "—") .. "|r"
end

-- What the button says and may do while a run is under way, and what stands in the Status column.
local function runState(w, run)
    local current = run.items[run.i]
    local label, enabled
    if not current then
        w.completed = true
        label = L("Completed")
    elseif current.request then
        label = L("Checking...")
    elseif current.op then
        label = current.op.state == "quoted"
                and (w.view.plain and L("Confirm") .. " " .. U.tradeMoney(current.op.cost) or L("Confirm purchase"))
            or current.op.state == "quote" and L("Asking the price...")
            or L("Buying…")
        enabled = current.op.state == "quoted"
    elseif current.deal and not current.failed then
        label, enabled = string.format(L("Buy %s (%d/%d)"), current.name, run.i, #run.items), true
    else
        label, enabled = L("Check price"), true
    end
    w.confirm:SetText(label)
    w.confirm:SetEnabled(
        (enabled and F.AH.isOpen() and not F.Trade.busy())
            or (current and current.op and current.op.state == "quoted")
            or false
    )
    w.statusOf = function(index, item)
        return not item.qty and restText(item)
            or index < run.i and boughtText()
            or index > run.i and queuedText()
            or item.request and L("Checking...")
            or item.op and (item.op.state == "quoted" and L("Confirm purchase") or L("Buying…"))
            or item.failed and UI.C.warn .. L("Check price") .. "|r"
            or item.deal and w.view.plain and item.budget and item.deal.cost > item.budget and UI.C.warn .. L(
                "price rose"
            ) .. "|r"
            or item.deal and L("ready")
            or queuedText()
    end
    if run.i > w.offset + w.visible then
        w.offset = run.i - w.visible
    elseif run.i <= w.offset then
        w.offset = math.max(0, run.i - 1)
    end
end

local function syncRun(w)
    if not w:IsShown() then
        return
    end
    local run = UI.materialRun
    local stepping = false
    if run and run.owner == w.owner then
        w.running, w.completed = true, false
        -- The run's list for the rows; the plan's own rows and the player's switches and amounts
        -- stay for the plan after a stop.
        w.runItems = run.items
        runState(w, run)
        stepping = true
    elseif w.completed then
        w.confirm:SetText(L("Completed"))
        w.confirm:SetEnabled(false)
        w.statusOf = function(_, item)
            return item.qty and boughtText() or restText(item)
        end
        stepping = true
    else
        if w.running then
            -- Stopped: back to the plan as the player set it, which the button applies.
            w.running, w.statusOf, w.runItems = false, false, false
        end
        w.confirm:SetText(L(w.view.start))
    end
    -- Once everything is bought there is nothing left to press but Close: a greyed-out
    -- Completed next to Cancel read as if the purchase had failed.
    w.confirm:SetShown(not w.completed)
    local busy = w.running or w.completed
    w.quantity:SetEnabled(not busy)
    for _, b in pairs(w.steps) do
        b:SetEnabled(not busy)
    end
    for _, seg in ipairs({ w.padSeg or nil, w.orderSeg or nil }) do
        for _, b in ipairs(seg.buttons) do
            b:SetEnabled(not busy)
        end
    end
    w.all:SetEnabled(not busy)
    w.showStatus(stepping)
    w.paintRows()
    w.view.state(w)
end

local function ensureMaterialPopup()
    local w = UI.materialPopup
    if w then
        return w
    end
    local view = UI.common.materialView
    w = view.shell()
    UI.materialPopup = w
    w.view = view
    w.running, w.completed, w.positioned = false, false, false
    w.skip, w.amount, w.items, w.rest, w.offset, w.visible = {}, {}, {}, {}, 0, 0
    w.source, w.display, w.base = {}, {}, { {}, {} }
    -- The plan stays in w.items; a run's own list, while it runs and once it completes.
    w.runItems, w.statusOf, w.rows = false, false, {}
    w.padSeg, w.orderSeg, w.most = false, false, false
    w.pad, w.order = popupSettings()
    -- What to buy at the auction house first, then the rest of the plan (Crafting.materialList).
    function w.rowList()
        if not w.runItems then
            return w.display
        end
        local list = w.runItems
        if not w.rest[1] then
            return list
        end
        local all = {}
        for _, part in ipairs({ list, w.rest }) do
            for _, item in ipairs(part) do
                all[#all + 1] = item
            end
        end
        return all
    end
    function w.paintTotals()
        paintTotals(w)
    end
    function w.paintRows()
        paintRows(w)
    end
    function w.syncRun()
        syncRun(w)
    end
    w.act = controls(w)
    view.build(w, w.act)
    w.scrollTo = w.act.scroll
    if w.EnableMouseWheel then
        w:EnableMouseWheel(true)
    end
    w:SetScript("OnMouseWheel", w.act.wheel)
    return w
end

local function paintMaterialPopup(owner, items, options, onConfirm)
    local w = ensureMaterialPopup()
    options = options or {}
    local rows = {}
    for _, item in ipairs(items or {}) do
        if item and item.id and item.key and item.qty and item.qty > 0 then
            rows[#rows + 1] = item
        end
    end
    if w.owner ~= owner or w.planKey ~= (options.title or "") then
        -- Another plan: its own switches.
        w.skip, w.source, w.tallest = {}, {}, 0
    end
    w.planKey, w.amount = options.title or "", {}
    local hasQuantity = options.quantity ~= nil
    if hasQuantity then
        w.quantity:SetText(tostring(options.quantity))
    end
    w.title:SetText(options.title or L("Buy materials"))
    w.subtitle:SetText(options.subtitle or L("Review the materials, limits and total before buying."))
    w.product, w.warning = options.product or false, options.warning or false
    w.base, w.runItems = { rows, options.rest or {} }, false
    split(w)
    local count = #w.display
    w.visible = math.min(count, w.view.rows)
    w.pad, w.order = popupSettings()
    w.most = options.most or false
    if w.padSeg then
        w.padSeg.select(w.pad)
        w.orderSeg.select(w.order)
    end
    for i = #w.rows + 1, w.visible do
        w.rows[i] = w.view.row(w, i, w.act)
    end
    w.emptyNote:SetText(
        count == 0
                and string.format(
                    L("Your bags already hold every material for %d products. Raise the number to buy for more."),
                    tonumber(options.quantity) or 0
                )
            or ""
    )
    w.emptyNote:SetShown(count == 0)
    w.view.arrange(w, hasQuantity)
    if not w.positioned then
        local at = F.db and F.db.settings and F.db.settings.materialPopupPos
        w:ClearAllPoints()
        if type(at) == "table" and type(at[3]) == "number" and type(at[4]) == "number" then
            w:SetPoint(at[1] or "CENTER", UIParent, at[2] or at[1] or "CENTER", at[3], at[4])
            w.positioned = true
        else
            -- Hung by its top, a window that grows with the plan keeps its fields under the pointer.
            local rise = w.view.rise
            w:SetPoint(rise and "TOP" or "CENTER", UIParent, "CENTER", 0, rise or 0)
        end
    end
    w.showStatus(UI.materialRun and UI.materialRun.owner == owner or false)
    w.onConfirm, w.onQuantity, w.owner = onConfirm, options.onQuantity or false, owner
    if not UI.materialRun or UI.materialRun.owner ~= owner then
        w.running, w.completed = false, false
    end
    w.currentOptions = options
    w.updateItems = function(nextItems, nextOptions)
        local merged = {}
        for key, value in pairs(w.currentOptions or {}) do
            merged[key] = value
        end
        for key, value in pairs(nextOptions or {}) do
            merged[key] = value
        end
        local quantity = w.quantity:GetText()
        local updated = paintMaterialPopup(owner, nextItems, merged, onConfirm)
        if merged.quantity ~= nil and quantity ~= "" then
            updated.quantity:SetText(quantity)
        end
        return updated
    end
    w.offset, w.statusOf = 0, false
    UI.common.showWindow(w)
    w.syncRun()
    return w
end

function UI.showMaterialPopup(owner, items, options, onConfirm)
    -- With a products field the review opens even when the bags hold everything: raising the
    -- number is how the player buys for more crafts.
    local more = options and (options.quantity ~= nil or options.rest and options.rest[1])
    if not items or not items[1] and not more then
        F.Engine.notify("craft_nothing")
        return nil
    end
    return paintMaterialPopup(owner, items, options, onConfirm)
end

-- The materials of many crafts (needs[itemID] = units), reviewed and bought as one plan. Their number
-- and total are added to the subtitle.
function UI.common.reviewNeeds(owner, needs, options)
    local items, rest = F.Crafting.needList(needs)
    local cost = 0
    for _, item in ipairs(items) do
        cost = cost + item.max * item.qty
    end
    for _, item in ipairs(rest) do
        cost = cost + item.merchantTotal
    end
    options.rest = rest
    options.subtitle = options.subtitle
        .. "  •  "
        .. string.format(L("%d materials  •  total %s"), #items + #rest, U.money(math.floor(cost + 0.5)))
    UI.showMaterialPopup(owner, items, options, function(apply)
        UI.startMaterialRun(owner, apply(items))
        UI.refresh()
    end)
end

function UI.refreshMaterialPopup()
    local w = UI.materialPopup
    if w and w:IsShown() then
        w.syncRun()
    end
end

-- The line under a material's name: its price (`unit` false: it is not bought) and its note.
function UI.common.materialDetail(unit, note)
    local price = unit ~= false and string.format(L("%s each"), unit and U.money(unit) or "?") or nil
    note = note ~= "" and note or nil
    return price and note and price .. "  •  " .. note or price or note or ""
end

-- The Modern window ------------------------------------------------------------------------------
local WIDTH, SIDE = 690, UI.DIALOG_PAD
-- From the panel's left edge: the tick, the icon and the name, the right edges of the three columns
-- after it, and the panel's own right padding.
local TICK, PICTURE, NAME, NEED, HAVE, BUY, EDGE = 9.7, 34.3, 65.9, 296, 346, 436, 9.6
local LIST_TOP, HEAD, ROW, STATUS = 104, 27.2, 36.9, 84.9
-- The rows the list has room for at most and at least, and what stands under it: the sums, the buttons.
local ROWS, LEAST, UNDER = 6, 2, 36 + UI.DIALOG_FOOT + UI.DIALOG_PAD
local function listHeight(rows)
    return HEAD + 2 + math.max(LEAST, rows) * ROW
end
local HEIGHT = LIST_TOP + listHeight(ROWS) + UNDER

-- `side`: a sum of money with its coins, set from that side.
local function numeral(parent, color, side, resized)
    local T = UI.theme
    local fs = text(parent, "GameFontHighlight")
    local font = T.mono("ForeverFlipMaterialFigure" .. (color == T.rgb.amber and "Gold" or ""), 11.4, color)
    fs:SetFontObject(font)
    fs:SetWordWrap(false)
    fs:SetJustifyH(side or "RIGHT")
    if side then
        T.sum(parent, fs, {
            font = font,
            coin = 9.7,
            near = 3.5,
            between = 5.2,
            side = side,
            icons = function()
                return U.moneyIcons
            end,
            resized = resized,
        })
    end
    return fs
end

local function words(parent, size, color, name)
    local fs = text(parent, "GameFontHighlight")
    fs:SetFontObject(UI.theme.text(name, size, color))
    fs:SetWordWrap(false)
    fs:SetJustifyH("LEFT")
    return fs
end

local view = { rows = ROWS, start = "Buy materials", plain = true, rise = HEIGHT / 2, nameEnd = NEED - 40 }
function view.nameY()
    return 6.8 + UI.theme.TEXT_LIFT
end
UI.common.materialView = view

function view.shell()
    return UI.dialog("ForeverFlipMaterialPlan", WIDTH, HEIGHT, "Materials")
end

function view.build(w, act)
    local T, C = UI.theme, UI.theme.rgb
    w.header, w.onMoved = w.head, act.moved
    w.close:SetScript("OnClick", act.close)
    w.title = text(w, "GameFontHighlight")
    w.title:SetFontObject(T.strong("ForeverFlipDialogHeading", 14.9, C.white))
    w.title:SetJustifyH("LEFT")
    w.title:SetWordWrap(false)
    -- What the plan makes and costs is in the hover of its name.
    w.subtitle = { value = "" }
    function w.subtitle.SetText(_, value)
        w.subtitle.value = value
    end
    function w.subtitle.GetText()
        return w.subtitle.value
    end
    local about = CreateFrame("Frame", nil, w)
    about:SetPoint("TOPLEFT", SIDE, -UI.DIALOG_TOP)
    about:SetPoint("BOTTOMRIGHT", w.title, "BOTTOMRIGHT", 0, -6)
    about:EnableMouse(true)
    about:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:SetText(w.title:GetText(), 1, 1, 1, 1, true)
        GameTooltip:AddLine(w.subtitle.value, C.soft[1], C.soft[2], C.soft[3], true)
        UI.tipShow(GameTooltip)
    end)
    about:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    -- Products (Crafting): the field between a step down and a step up, and the most that pays.
    w.quantityBox = CreateFrame("Frame", nil, w)
    w.quantityBox:SetPoint("TOPRIGHT", -SIDE, -UI.DIALOG_TOP)
    w.steps = {}
    local function step(caption, width, x, click)
        local b = button(w.quantityBox, caption, width, click)
        b.fitWidth, b.labelHeight = nil, 28.1
        b:SetSize(width, 28.1)
        b:SetPoint("LEFT", x, 0)
        return b
    end
    for by, x in pairs({ [-1] = 0, [1] = 105.3 }) do
        w.steps[by] = step(by > 0 and "+" or T.minus(), 31.6, x, function()
            act.step(IsShiftKeyDown and IsShiftKeyDown() and by * 10 or by)
        end)
        UI.tip(w.steps[by], nil, "Shift-click changes the number by 10.", "ANCHOR_TOP")
    end
    w.quantity = UI.fieldBox(w.quantityBox, 66.7, 5)
    w.quantity:SetFontObject(T.mono("ForeverFlipMaterialField", 11.4, C.white))
    w.quantity:SetPoint("LEFT", 35.1, 0)
    w.quantity:SetScript("OnTextChanged", function(self, user)
        if user then
            act.quantity(self:GetText())
        end
    end)
    w.steps.most = step("Max", 52, 140.4, act.most)
    UI.tip(w.steps.most, nil, "The most you can make at a profit from the materials on sale now.", "ANCHOR_TOP")
    w.quantityBox:SetSize(192.4, 28.1)
    w.quantityLabel = words(w.quantityBox, 12.3, C.white, "ForeverFlipDialogState")
    w.quantityLabel:SetPoint("RIGHT", w.quantityBox, "LEFT", -10.6, T.TEXT_LIFT)
    w.quantityLabel:SetText(L("Products"))

    -- The list: a tick for every row at its head, and the rows under it.
    local list = CreateFrame("Frame", nil, w)
    list:SetPoint("TOPLEFT", SIDE, -LIST_TOP)
    list:SetPoint("TOPRIGHT", -SIDE, -LIST_TOP)
    list:SetHeight(listHeight(ROWS))
    T.panel(list, C.panel, C.line)
    w.listHead = list
    local band = T.rect(list, "BACKGROUND", 0, C.panel2)
    band:SetPoint("TOPLEFT", 1, -1)
    band:SetPoint("TOPRIGHT", -1, -1)
    band:SetHeight(HEAD)
    local under = T.rect(list, "BORDER", 0, C.line)
    under:SetPoint("BOTTOMLEFT", band)
    under:SetPoint("BOTTOMRIGHT", band)
    under:SetHeight(1)
    w.all = T.tick(list, 15.8)
    w.all:SetPoint("LEFT", list, "TOPLEFT", TICK, -14)
    w.all:SetScript("OnClick", function(self)
        act.all(self:GetChecked() and true or false)
    end)
    local headFont = T.heading("ForeverFlipBookHead", 9.7, C.word)
    local function head(label, side, x)
        local fs = text(list, "GameFontHighlightSmall")
        fs:SetFontObject(headFont)
        fs:SetText(T.caps(L(label)))
        fs:SetPoint(side, list, side == "LEFT" and "TOPLEFT" or x < 0 and "TOPRIGHT" or "TOPLEFT", x, -14 + T.TEXT_LIFT)
        return fs
    end
    head("Material", "LEFT", PICTURE)
    head("Need", "RIGHT", NEED)
    head("Have", "RIGHT", HAVE)
    head("Buy", "RIGHT", BUY)
    w.totalHead = head("Total", "RIGHT", -EDGE)
    w.statusHead = head("Status", "RIGHT", -EDGE)
    -- Status takes its column only while a run fills it; otherwise Total closes the row. The bar of
    -- a long plan takes its own room at the right.
    function w.showStatus(shown)
        w.statusShown = shown and true or false
        local far = EDGE + (#w.rowList() > w.visible and 14 or 0)
        local pad = shown and far + STATUS or far
        w.statusHead:SetShown(w.statusShown)
        w.statusHead:SetPoint("RIGHT", list, "TOPRIGHT", -far, -14 + T.TEXT_LIFT)
        w.totalHead:SetPoint("RIGHT", list, "TOPRIGHT", -pad, -14 + T.TEXT_LIFT)
        for _, r in ipairs(w.rows) do
            r.total:SetPoint("RIGHT", -pad, T.TEXT_LIFT)
            r.status:SetPoint("RIGHT", -far, T.TEXT_LIFT)
            r.status:SetShown(w.statusShown)
        end
    end
    w.listAnchor = CreateFrame("Frame", nil, list)
    w.listAnchor:SetSize(1, 1)
    w.listAnchor:SetPoint("BOTTOMRIGHT", list, "TOPRIGHT", -20, -1 - HEAD)
    w.bar = UI.scrollBar(list, w.listAnchor, ROWS * ROW - 4, act.scroll, act.wheel)
    w.bar.autoHide = true
    w.emptyNote = words(list, 11.4, C.muted, "ForeverFlipMaterialEmpty")
    w.emptyNote:SetWordWrap(true)
    w.emptyNote:SetJustifyH("CENTER")
    w.emptyNote:SetPoint("CENTER", 0, -HEAD / 2)
    w.emptyNote:SetWidth(420)

    -- What the ticked materials cost, at the left, and the gold in the bags, at the right.
    w.sums = {}
    for i, label in ipairs({ "Total", "You have" }) do
        local sum = {}
        sum.label = words(w, 11.4, C.soft, "ForeverFlipMaterialSum")
        sum.label:SetText(L(label))
        sum.value = numeral(w, C.white, "LEFT", function(wide)
            sum.wide = wide
        end)
        sum.value:SetPoint("LEFT", sum.label, "RIGHT", 8.8, 0)
        if i == 1 then
            sum.label:SetPoint("LEFT", list, "BOTTOMLEFT", EDGE, -18 + T.TEXT_LIFT)
        end
        w.sums[i] = sum
    end
    local foot = UI.dialogFoot(w)
    w.cancel = UI.dialogButton(button(foot, "Close", 79, act.close))
    w.confirm = UI.dialogButton(button(foot, view.start, 112, act.confirm), true)
end

function view.row(w, i, act)
    local T, C = UI.theme, UI.theme.rgb
    local r = CreateFrame("Button", nil, w.listHead)
    r:SetHeight(ROW)
    r:SetPoint("TOPLEFT", 1, -1 - HEAD - (i - 1) * ROW)
    r:SetPoint("TOPRIGHT", -1, -1 - HEAD - (i - 1) * ROW)
    r.selected = T.rect(r, "BACKGROUND", 1, C.accentSoft)
    r.selected:SetAllPoints()
    r.selected:Hide()
    T.rect(r, "HIGHLIGHT", 0, C.white, 0.03):SetAllPoints()
    r.rule = T.rect(r, "BORDER", 0, C.rule)
    r.rule:SetPoint("TOPLEFT")
    r.rule:SetPoint("TOPRIGHT")
    r.rule:SetHeight(1)
    r.rule:SetShown(i > 1)
    r:SetScript("OnClick", function()
        if r.pick:IsEnabled() then
            act.pick(r, not r.pick:GetChecked())
        end
    end)
    if r.EnableMouseWheel then
        r:EnableMouseWheel(true)
        r:SetScript("OnMouseWheel", act.wheel)
    end
    r.pick = T.tick(r, 15.8)
    r.pick:SetPoint("LEFT", TICK - 1, 0)
    r.pick:SetScript("OnClick", function(self)
        act.pick(r, self:GetChecked() and true or false)
    end)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(22.8, 22.8)
    r.icon:SetPoint("LEFT", PICTURE - 1, 0)
    r.rim = T.itemRim(r, r.icon)
    r.name = words(r, 11.4, C.white, "ForeverFlipMaterialOption")
    r.name:SetPoint("LEFT", NAME - 1, 6.8 + T.TEXT_LIFT)
    r.name:SetPoint("RIGHT", r, "LEFT", NEED - 40, 6.8 + T.TEXT_LIFT)
    r.detail = words(r, 10.1, C.muted, "ForeverFlipMaterialEach")
    r.detail:SetPoint("LEFT", NAME - 1, -7.8 + T.TEXT_LIFT)
    r.detail:SetPoint("RIGHT", r, "LEFT", NEED - 40, -7.8 + T.TEXT_LIFT)
    r.need = numeral(r, C.white)
    r.need:SetPoint("RIGHT", r, "LEFT", NEED - 1, T.TEXT_LIFT)
    r.have = numeral(r, C.white)
    r.have:SetPoint("RIGHT", r, "LEFT", HAVE - 1, T.TEXT_LIFT)
    r.qty = UI.fieldBox(r, 66.7, 5)
    r.qty:SetHeight(24.6)
    r.qty:SetFontObject(T.mono("ForeverFlipMaterialAmount", 11.4, C.word))
    r.qty:SetTextInsets(6, 7.9, 0, 0)
    r.qty:SetPoint("RIGHT", r, "LEFT", BUY - 1, 0)
    r.qty:SetScript("OnTextChanged", function(self, user)
        if user then
            act.amount(r, self:GetText())
        end
    end)
    r.total = numeral(r, C.amber, "RIGHT")
    r.status = words(r, 10.5, C.info, "ForeverFlipMaterialStatus")
    r.status:SetJustifyH("RIGHT")
    r.status:SetWidth(STATUS - 6)
    return r
end

function view.price(_, r, unit, total, note)
    r.detail:SetText(UI.common.materialDetail(unit, note))
    r.total:SetText(total and total > 0 and U.money(total) or "—")
end

function view.arrange(w, hasQuantity)
    local lift = UI.theme.TEXT_LIFT
    w.quantityBox:SetShown(hasQuantity)
    w.title:ClearAllPoints()
    w.title:SetPoint("LEFT", w, "TOPLEFT", SIDE, -78.1 + lift)
    if hasQuantity then
        w.title:SetPoint("RIGHT", w.quantityLabel, "LEFT", -12, 0)
    else
        w.title:SetPoint("RIGHT", w, "TOPRIGHT", -SIDE, -78.1 + lift)
    end
    -- As tall as the plan. A plan that gets shorter while its number is changed keeps the height, so
    -- the buttons stay where they are.
    w.tallest = math.max(w.tallest or 0, w.visible)
    local tall = listHeight(w.tallest)
    w.listHead:SetHeight(tall)
    w:SetHeight(LIST_TOP + tall + UNDER)
end

function view.totals(w, sum)
    local T = UI.theme
    local paid, gold = w.sums[1], w.sums[2]
    paid.value:SetText(U.money(math.floor(sum.planned + 0.5)))
    gold.value:SetText(U.money(sum.gold))
    local wide = (tonumber((gold.label:GetStringWidth())) or 0) + 8.8 + (gold.wide or 0)
    gold.label:ClearAllPoints()
    gold.label:SetPoint("LEFT", w.listHead, "BOTTOMRIGHT", -EDGE - wide, -18 + T.TEXT_LIFT)
    local ink = w.short and T.rgb.red or T.rgb.white
    paid.value:SetTextColor(ink[1], ink[2], ink[3])
    local run = w.running and UI.materialRun
    local current = run and run.items[run.i]
    local line
    if w.completed then
        line = string.format(L("Bought %d of %d materials"), #sum.chosen, #w.items)
        if w.merchantCost > 0 then
            line = line .. " • " .. L("a merchant sells the rest")
        end
    elseif current then
        local cost = priceNow(current)
        line = UI.common.tiered(current.name or U.itemInfo(current.id) or "?", current.id)
        if #run.items > 1 then
            line = string.format("%d / %d • ", run.i, #run.items) .. line
        end
        if cost and current.budget and cost > current.budget then
            line = line
                .. " • "
                .. UI.C.warn
                .. string.format(L("now %s, planned %s"), U.money(cost), U.money(current.budget))
                .. "|r"
        end
    elseif w.short then
        line = UI.C.bad
            .. string.format(
                L("You are %s short. Lower an amount or untick a material."),
                U.money(sum.total - sum.gold)
            )
            .. "|r"
    elseif #w.items == 0 and #w.rest > 0 then
        line = w.merchantCost > 0
                and string.format(L("Nothing to buy here. A merchant sells the rest for %s."), U.money(w.merchantCost))
            or L("You already have every material.")
    elseif #sum.chosen == 0 then
        line = #w.items > 0 and L("Select a material to buy.") or ""
    elseif w.warning then
        line = UI.C.warn .. UI.sentence(w.warning) .. "|r"
    elseif w.merchantCost > 0 then
        line = string.format(L("Plus %s at a merchant."), U.money(w.merchantCost))
    else
        line = L("You confirm each price before you pay.")
    end
    w.status:SetText(line)
end

function view.state(w)
    local busy = w.running or w.completed
    w.steps.most:SetEnabled(not busy and w.most and (w.most() or 0) > 0 or false)
    w.cancel:SetText(w.running and L("Stop buying") or L("Close"))
    w.foot.buttons({ w.cancel, w.confirm })
end
