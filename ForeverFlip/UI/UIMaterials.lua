-- The materials window of Crafting and Levelling. The player reviews every material before any
-- auction-house request: which to buy (a tick per row), how many (the Buy field), how far over the
-- planned price a purchase may go, and in what order. The products field of Crafting rebuilds the
-- plan. Nothing is bought until the button, and each purchase still waits for its own Confirm purchase.
-- The rules are shared; the window itself is drawn by a view, Modern's below or Classic's own.
local UI = ForeverFlip.UI
local S = UI.shared
local F, U, L = S.F, S.U, S.L
local button, text, icon = S.button, S.text, S.icon

local PADS = { { 0, "Plan price" }, { 0.1, "+10%" }, { 0.25, "+25%" } }
local ORDERS = { { "list", "Plan order" }, { "cheap", "Cheapest first" }, { "dear", "Dearest first" } }
UI.common.MATERIAL_PADS, UI.common.MATERIAL_ORDERS = PADS, ORDERS

-- What is saved --------------------------------------------------------------------------------
local function popupSettings()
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

local function applyChoices(w, list)
    local out = {}
    for _, item in ipairs(list or {}) do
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
local function paintPrice(w, r, item)
    local copy = w.runItems and item or adjusted(w, item)
    w.view.price(w, r, copy and copy.max or item.max or item.unit, copy and copy.total)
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
        total = total + (item.total or 0)
        planned = planned + (item.planned or item.total or 0)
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
            local on = not w.skip[item.key]
            r.icon:SetTexture(icon(item.id))
            r.icon:SetDesaturated(not on)
            r.name:SetText(item.name or U.itemInfo(item.id) or string.format(L("Item %d"), item.id))
            local alpha = on and 1 or 0.45
            for _, part in ipairs({ r.name, r.detail, r.have, r.total }) do
                part:SetAlpha(alpha)
            end
            r.icon:SetAlpha(on and 1 or 0.6)
            r.selected:SetShown(w.running and UI.materialRun and UI.materialRun.i == index or false)
            paintPrice(w, r, item)
            r.have:SetText(tostring(F.Crafting.have and F.Crafting.have(item.id) or 0))
            local amount = not run and w.amount[item.key] or item.qty
            if r.qty:GetText() ~= tostring(amount) then
                r.qty:SetText(tostring(amount))
            end
            r.qty:SetEnabled(on and not busy)
            r.pick:SetChecked(on)
            r.pick:SetEnabled(not busy)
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
        label = current.op.state == "quoted" and L("Confirm purchase")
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
        return index < run.i and boughtText()
            or index > run.i and queuedText()
            or item.request and L("Checking...")
            or item.op and (item.op.state == "quoted" and L("Confirm purchase") or L("Buying…"))
            or item.failed and UI.C.warn .. L("Check price") .. "|r"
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
        w.statusOf = boughtText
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
    for _, seg in ipairs({ w.padSeg, w.orderSeg }) do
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
    w.skip, w.amount, w.items, w.offset, w.visible = {}, {}, {}, 0, 0
    -- The plan stays in w.items; a run's own list, while it runs and once it completes.
    w.runItems, w.statusOf, w.rows = false, false, {}
    w.pad, w.order = popupSettings()
    function w.rowList()
        return w.runItems or w.items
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
        w.skip = {}
    end
    w.planKey, w.amount = options.title or "", {}
    local hasQuantity = options.quantity ~= nil
    if hasQuantity then
        w.quantity:SetText(tostring(options.quantity))
    end
    w.title:SetText(options.title or L("Buy materials"))
    w.subtitle:SetText(options.subtitle or L("Review the materials, limits and total before buying."))
    w.product, w.warning = options.product or false, options.warning or false
    w.items, w.visible, w.runItems = rows, math.min(#rows, w.view.rows), false
    w.pad, w.order = popupSettings()
    w.padSeg.select(w.pad)
    w.orderSeg.select(w.order)
    for i = #w.rows + 1, w.visible do
        w.rows[i] = w.view.row(w, i, w.act)
    end
    w.emptyNote:SetText(
        #rows == 0
                and string.format(
                    L("Your bags already hold every material for %d products. Raise the number to buy for more."),
                    tonumber(options.quantity) or 0
                )
            or ""
    )
    w.emptyNote:SetShown(#rows == 0)
    w.view.arrange(w, hasQuantity)
    if not w.positioned then
        local at = F.db and F.db.settings and F.db.settings.materialPopupPos
        w:ClearAllPoints()
        if type(at) == "table" and type(at[3]) == "number" and type(at[4]) == "number" then
            w:SetPoint(at[1] or "CENTER", UIParent, at[2] or at[1] or "CENTER", at[3], at[4])
            w.positioned = true
        else
            w:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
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
    if not items or not items[1] and not (options and options.quantity ~= nil) then
        F.Engine.notify("craft_nothing")
        return nil
    end
    return paintMaterialPopup(owner, items, options, onConfirm)
end

function UI.refreshMaterialPopup()
    local w = UI.materialPopup
    if w and w:IsShown() then
        w.syncRun()
    end
end

-- The Modern window ------------------------------------------------------------------------------
local WIDTH, HEIGHT, SIDE = 684.8, 481.1, UI.DIALOG_PAD
-- From the panel's left edge: the tick, the icon and the name, the right edges of the two columns
-- after it, and the panel's own right padding.
local TICK, PICTURE, NAME, HAVE, BUY, EDGE = 9.7, 34.3, 65.9, 299.1, 397.1, 9.6
local LIST_TOP, LIST_HEIGHT, HEAD, ROW, STATUS = 133.5, 258.5, 27.2, 36.9, 84.9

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

-- A few choices in a row, the chosen one in the accent.
local function choices(w, list, width, pick)
    local seg = { buttons = {} }
    for i, choice in ipairs(list) do
        local b = UI.viewTab(w, width, choice[2])
        b:SetWidth(math.max(width, (tonumber((b.label:GetStringWidth())) or 0) + 17.6))
        b.value = choice[1]
        b:SetScript("OnClick", function()
            F.Engine.input()
            pick(b.value)
        end)
        b:SetScript("OnEnable", function(self)
            self:SetAlpha(1)
        end)
        b:SetScript("OnDisable", function(self)
            self:SetAlpha(0.5)
        end)
        seg.buttons[i] = b
    end
    function seg.select(value)
        for _, b in ipairs(seg.buttons) do
            b.choose(b.value == value)
        end
    end
    return seg
end

local view = { rows = 6, start = "Buy next" }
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

    -- Products (Crafting): the field between the steps of 1 and 10.
    w.quantityBox = CreateFrame("Frame", nil, w)
    w.quantityBox:SetSize(207.2, 28.1)
    w.quantityBox:SetPoint("TOPRIGHT", -SIDE, -UI.DIALOG_TOP)
    w.steps = {}
    for by, x in pairs({ [-10] = 0, [-1] = 35.1, [1] = 140.5, [10] = 175.6 }) do
        local b = button(w.quantityBox, by > 0 and "+" .. by or T.minus() .. -by, 31.6, function()
            act.step(by)
        end)
        b.fitWidth, b.labelHeight = nil, 28.1
        b:SetSize(31.6, 28.1)
        b:SetPoint("LEFT", x, 0)
        w.steps[by] = b
    end
    w.quantity = UI.fieldBox(w.quantityBox, 66.7, 5)
    w.quantity:SetFontObject(T.mono("ForeverFlipMaterialField", 11.4, C.white))
    w.quantity:SetPoint("LEFT", 70.2, 0)
    w.quantity:SetScript("OnTextChanged", function(self, user)
        if user then
            act.quantity(self:GetText())
        end
    end)
    w.quantityLabel = words(w.quantityBox, 12.3, C.white, "ForeverFlipDialogState")
    w.quantityLabel:SetPoint("RIGHT", w.quantityBox, "LEFT", -10.6, T.TEXT_LIFT)
    w.quantityLabel:SetText(L("Products"))

    -- How far over the planned price, and in what order.
    local mid = -112.8
    w.padLabel = words(w, 11.4, C.white, "ForeverFlipMaterialOption")
    w.padLabel:SetPoint("LEFT", w, "TOPLEFT", SIDE, mid + T.TEXT_LIFT)
    w.padLabel:SetText(L("Price limit"))
    w.padSeg = choices(w, PADS, 72.9, act.pad)
    for i, b in ipairs(w.padSeg.buttons) do
        b:SetPoint(
            "LEFT",
            w.padSeg.buttons[i - 1] or w.padLabel,
            "RIGHT",
            i > 1 and 3.5 or 8.8,
            i > 1 and 0 or -T.TEXT_LIFT
        )
    end
    w.orderSeg = choices(w, ORDERS, 89, act.order)
    local order = w.orderSeg.buttons
    order[3]:SetPoint("RIGHT", w, "TOPRIGHT", -SIDE, mid)
    order[2]:SetPoint("RIGHT", order[3], "LEFT", -3.5, 0)
    order[1]:SetPoint("RIGHT", order[2], "LEFT", -3.5, 0)
    w.orderLabel = words(w, 11.4, C.white, "ForeverFlipMaterialOption")
    w.orderLabel:SetPoint("RIGHT", order[1], "LEFT", -8.8, T.TEXT_LIFT)
    w.orderLabel:SetText(L("Buy order"))

    -- The list: a tick for every row at its head, and the rows under it.
    local list = CreateFrame("Frame", nil, w)
    list:SetPoint("TOPLEFT", SIDE, -LIST_TOP)
    list:SetPoint("TOPRIGHT", -SIDE, -LIST_TOP)
    list:SetHeight(LIST_HEIGHT)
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
    w.bar = UI.scrollBar(list, w.listAnchor, LIST_HEIGHT - HEAD - 6, act.scroll, act.wheel)
    w.bar.autoHide = true
    w.emptyNote = words(list, 11.4, C.muted, "ForeverFlipMaterialEmpty")
    w.emptyNote:SetWordWrap(true)
    w.emptyNote:SetJustifyH("CENTER")
    w.emptyNote:SetPoint("CENTER", 0, -HEAD / 2)
    w.emptyNote:SetWidth(420)

    -- What the plan costs, the most it may cost with the allowance, and the gold in the bags.
    w.sums = {}
    for i, label in ipairs({ "Total", "Maximum", "Available" }) do
        local sum = {}
        sum.label = words(w, 11.4, C.soft, "ForeverFlipMaterialSum")
        sum.label:SetText(L(label))
        sum.value = numeral(w, C.white, "LEFT", function(wide)
            sum.wide = wide
        end)
        sum.value:SetPoint("LEFT", sum.label, "RIGHT", 8.8, 0)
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
    r.name:SetPoint("RIGHT", r, "LEFT", HAVE - 40, 6.8 + T.TEXT_LIFT)
    r.detail = words(r, 10.1, C.muted, "ForeverFlipMaterialEach")
    r.detail:SetPoint("LEFT", NAME - 1, -7.8 + T.TEXT_LIFT)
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

function view.price(_, r, unit, total)
    r.detail:SetText(string.format(L("%s each"), unit and U.money(unit) or "?"))
    r.total:SetText(total and U.money(total) or "—")
end

function view.arrange(w, hasQuantity)
    w.quantityBox:SetShown(hasQuantity)
    w.title:ClearAllPoints()
    w.title:SetPoint("LEFT", w, "TOPLEFT", SIDE, -78.1 + UI.theme.TEXT_LIFT)
    if hasQuantity then
        w.title:SetPoint("RIGHT", w.quantityLabel, "LEFT", -12, 0)
    else
        w.title:SetPoint("RIGHT", w, "TOPRIGHT", -SIDE, -78.1 + UI.theme.TEXT_LIFT)
    end
end

function view.totals(w, sum)
    local lift = UI.theme.TEXT_LIFT
    local widths, taken = {}, 0
    for i, value in ipairs({ sum.planned, sum.total, sum.gold }) do
        local entry = w.sums[i]
        entry.value:SetText(U.money(math.floor(value + 0.5)))
        widths[i] = (tonumber((entry.label:GetStringWidth())) or 0) + 8.8 + (entry.wide or 0)
        taken = taken + widths[i]
    end
    -- The three stand apart by the same room, as the ends of the list's own padding.
    local x, gap = SIDE + EDGE, math.max(8, (WIDTH - 2 * (SIDE + EDGE) - taken) / 2)
    for i, entry in ipairs(w.sums) do
        entry.label:ClearAllPoints()
        entry.label:SetPoint("LEFT", w, "TOPLEFT", x, -409.4 + lift)
        x = x + widths[i] + gap
    end
    local maximum = w.sums[2].value
    local ink = w.short and UI.theme.rgb.red or UI.theme.rgb.white
    maximum:SetTextColor(ink[1], ink[2], ink[3])
    local first = sum.chosen[1]
    local current = w.running and UI.materialRun and UI.materialRun.items[UI.materialRun.i] or first
    local line
    if w.completed then
        line = string.format(L("Bought %d of %d materials"), #sum.chosen, #w.items)
    elseif w.short and not w.running then
        line = UI.C.bad .. L("Reduce the quantity to stay within budget.") .. "|r"
    elseif current then
        line = L("Next purchase") .. " · " .. (current.name or U.itemInfo(current.id) or "?")
        if w.warning and not w.running then
            line = line .. " · " .. UI.C.warn .. w.warning .. "|r"
        end
    else
        line = #w.items > 0 and L("Select a material to buy.") or ""
    end
    w.status:SetText(line)
end

function view.state(w)
    w.foot.buttons({ w.cancel, w.confirm })
end
