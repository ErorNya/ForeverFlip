-- The Buy materials window as the Classic window draws it. What it does is in UI/UIMaterials.lua.
ForeverFlip.classicWindow(function()
    local UI = ForeverFlip.UI
    local S = UI.shared
    local U, L = S.U, S.L
    local button, text, edit = S.button, S.text, S.editbox

    local ROW_H, WIDTH = 36, 680
    -- Columns, from the row's left edge to each column's right edge; Status and Total from its right edge.
    local COL_NEED, COL_HAVE, COL_BUY = 330, 390, 462
    local STATUS_W, STATUS_PAD = 92, 10
    local TOTAL_PAD = 12

    -- A choice of a few buttons, the chosen one marked as UI.skin marks it.
    local function segmented(parent, choices, width, onPick)
        local seg = { buttons = {} }
        for i, choice in ipairs(choices) do
            local b = button(parent, choice[2], width, function()
                onPick(choice[1])
            end)
            b:SetHeight(24)
            b.value = choice[1]
            if i > 1 then
                b:SetPoint("LEFT", seg.buttons[i - 1], "RIGHT", 4, 0)
            end
            seg.buttons[i] = b
        end
        function seg.select() end
        function seg.width()
            local sum = 0
            for _, b in ipairs(seg.buttons) do
                local wide = b.GetWidth and b:GetWidth()
                -- Before the client has sized it: the caption at about 7 px a character, as UI.fitButton.
                if not wide or wide <= 0 then
                    wide = math.max(width, #tostring(b:GetText() or "") * 7 + 20)
                end
                sum = sum + wide
            end
            return sum + 4 * (#seg.buttons - 1)
        end
        return seg
    end

    local function switch(parent)
        local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
        box:SetSize(40, 20)
        UI.skin("check", box)
        return box
    end

    local function caption(parent, justify)
        local fs = text(parent, "GameFontHighlightSmall")
        fs:SetWordWrap(false)
        fs:SetJustifyH(justify or "LEFT")
        return fs
    end

    local view = { rows = 8, start = "Buy materials" }
    UI.common.materialView = view

    view.nameEnd = COL_NEED - 44
    function view.nameY()
        return 0
    end

    function view.shell()
        local w = CreateFrame("Frame", "ForeverFlipMaterialPlan", UIParent, "InsetFrameTemplate")
        w:SetFrameStrata("DIALOG")
        if w.SetToplevel then
            w:SetToplevel(true)
        end
        w:SetMovable(true)
        w:EnableMouse(true)
        w:SetClampedToScreen(true)
        return w
    end

    function view.build(w, act)
        -- Header: icon, title, the plan in one line, close. Dragging it moves the window.
        w.header = CreateFrame("Frame", nil, w)
        w.header:SetPoint("TOPLEFT", w, "TOPLEFT", 12, -8)
        w.header:SetPoint("TOPRIGHT", w, "TOPRIGHT", -52, -8)
        w.header:SetHeight(50)
        w.header:EnableMouse(true)
        w.header:RegisterForDrag("LeftButton")
        w.header:SetScript("OnDragStart", function()
            w:StartMoving()
        end)
        w.header:SetScript("OnDragStop", function()
            w:StopMovingOrSizing()
            act.moved()
        end)
        w.title = text(w, "GameFontHighlight")
        w.title:SetTextColor(1, 0.82, 0)
        w.title:SetPoint("TOPLEFT", w.header, "TOPLEFT", 40, -5)
        w.title:SetPoint("RIGHT", w.header, "RIGHT", -6, 0)
        w.title:SetJustifyH("LEFT")
        w.title:SetWordWrap(false)
        w.subtitle = caption(w)
        w.subtitle:SetPoint("TOPLEFT", w.title, "BOTTOMLEFT", 0, -5)
        w.subtitle:SetPoint("RIGHT", w.header, "RIGHT", -6, 0)
        w.close = UI.closeControl(w)
        w.close:SetPoint("TOPRIGHT", w, "TOPRIGHT", -12, -12)
        w.close:SetScript("OnClick", act.close)

        -- Products (Crafting): the field and steps of 1 and 10.
        w.quantityBox = CreateFrame("Frame", nil, w, "InsetFrameTemplate")
        w.quantityBox:SetHeight(34)
        w.quantityLabel = caption(w.quantityBox)
        w.quantityLabel:SetPoint("LEFT", w.quantityBox, "LEFT", 36, 0)
        w.quantityLabel:SetText(L("Products"))
        w.quantity = edit(w.quantityBox, 64)
        w.quantity:SetHeight(24)
        w.quantity:SetNumeric(true)
        w.quantity:SetMaxLetters(5)
        w.quantity:SetJustifyH("CENTER")
        w.quantity:SetScript("OnTextChanged", function(self, user)
            if user then
                act.quantity(self:GetText())
            end
        end)
        w.steps = {}
        local anchor
        for i, by in ipairs({ 10, 1, -1, -10 }) do
            local b = button(w.quantityBox, by > 0 and ("+" .. by) or tostring(by), 40, function()
                act.step(by)
            end)
            b:SetHeight(24)
            if anchor then
                b:SetPoint("RIGHT", anchor, "LEFT", i == 3 and -78 or -4, 0)
            else
                b:SetPoint("RIGHT", w.quantityBox, "RIGHT", -8, 0)
            end
            anchor = b
            w.steps[by] = b
        end
        w.quantity:SetPoint("RIGHT", w.steps[1], "LEFT", -7, 0)

        -- Options: how far over the planned price, and in what order.
        w.optionsBox = CreateFrame("Frame", nil, w)
        w.optionsBox:SetHeight(28)
        w.padLabel = caption(w.optionsBox)
        w.padLabel:SetText(L("Pay up to"))
        w.padSeg = segmented(w.optionsBox, UI.common.MATERIAL_PADS, 64, act.pad)
        w.orderSeg = segmented(w.optionsBox, UI.common.MATERIAL_ORDERS, 80, act.order)
        w.orderLabel = caption(w.optionsBox)
        w.orderLabel:SetText(L("Buy order"))
        -- layoutOptions anchors both groups; it drops segmented's left-to-right points first, or the
        -- right-aligned buttons anchor in a circle.
        local orderButtons = w.orderSeg.buttons
        -- Both groups on one line when they fit the window's width, else Buy order on a line of its own:
        -- a longer translation then never runs one group into the other. Returns the height taken.
        function w.layoutOptions(width)
            local function label(fs)
                local wide = fs.GetStringWidth and fs:GetStringWidth()
                if not wide or wide <= 0 then
                    wide = #tostring(fs:GetText() or "") * 7
                end
                return wide
            end
            local padText, orderText = label(w.padLabel), label(w.orderLabel)
            local left = padText + 10 + w.padSeg.width()
            local right = orderText + 10 + w.orderSeg.width()
            w.optionsWrapped = left + 24 + right > width
            local box, padFirst = w.optionsBox, w.padSeg.buttons[1]
            for _, region in ipairs({ w.padLabel, padFirst, w.orderLabel }) do
                region:ClearAllPoints()
            end
            for _, b in ipairs(orderButtons) do
                b:ClearAllPoints()
            end
            if w.optionsWrapped then
                -- Two lines, the labels in one column and the choices in the next.
                local col = math.max(padText, orderText) + 12
                w.padLabel:SetPoint("LEFT", box, "TOPLEFT", 0, -14)
                padFirst:SetPoint("LEFT", box, "TOPLEFT", col, -14)
                w.orderLabel:SetPoint("LEFT", box, "TOPLEFT", 0, -46)
                orderButtons[1]:SetPoint("LEFT", box, "TOPLEFT", col, -46)
                orderButtons[2]:SetPoint("LEFT", orderButtons[1], "RIGHT", 4, 0)
                orderButtons[3]:SetPoint("LEFT", orderButtons[2], "RIGHT", 4, 0)
            else
                w.padLabel:SetPoint("LEFT", box, "LEFT", 0, 0)
                padFirst:SetPoint("LEFT", w.padLabel, "RIGHT", 10, 0)
                orderButtons[3]:SetPoint("RIGHT", box, "RIGHT", 0, 0)
                orderButtons[2]:SetPoint("RIGHT", orderButtons[3], "LEFT", -4, 0)
                orderButtons[1]:SetPoint("RIGHT", orderButtons[2], "LEFT", -4, 0)
                w.orderLabel:SetPoint("RIGHT", orderButtons[1], "LEFT", -10, 0)
            end
            box:SetHeight(w.optionsWrapped and 60 or 28)
            return w.optionsWrapped and 60 or 28
        end

        -- The list's head: the switch that turns every row on or off, and the column names.
        w.listHead = CreateFrame("Frame", nil, w)
        w.listHead:SetHeight(26)
        w.all = switch(w.listHead)
        w.all:SetPoint("LEFT", w.listHead, "LEFT", 8, 0)
        w.all:SetScript("OnClick", function(self)
            act.all(self:GetChecked() and true or false)
        end)
        local function head(label, x, justify)
            local fs = caption(w.listHead, justify)
            fs:SetText(L(label))
            fs:SetPoint(justify, w.listHead, "LEFT", x, 0)
            return fs
        end
        head("Material", 92, "LEFT")
        head("Need", COL_NEED, "RIGHT")
        head("Have", COL_HAVE, "RIGHT")
        head("Buy", COL_BUY, "RIGHT")
        w.totalHead = head("Total", 0, "RIGHT")
        w.statusHead = head("Status", 0, "RIGHT")
        w.statusHead:ClearAllPoints()
        w.statusHead:SetPoint("RIGHT", w.listHead, "RIGHT", -STATUS_PAD, 0)
        -- Status takes its column only while a run fills it; otherwise Total closes the row.
        function w.showStatus(shown)
            w.statusShown = shown and true or false
            local pad = shown and (STATUS_PAD + STATUS_W + 8) or TOTAL_PAD
            w.statusHead:SetShown(w.statusShown)
            w.totalHead:ClearAllPoints()
            w.totalHead:SetPoint("RIGHT", w.listHead, "RIGHT", -pad, 0)
            for _, r in ipairs(w.rows) do
                r.total:ClearAllPoints()
                r.total:SetPoint("RIGHT", r, "RIGHT", -pad, 0)
                r.status:SetShown(w.statusShown)
            end
        end

        -- The rows scroll with the addon's own bar and the mouse wheel.
        w.listAnchor = CreateFrame("Frame", nil, w)
        w.listAnchor:SetSize(1, 1)
        w.bar = UI.scrollBar(w, w.listAnchor, 100, act.scroll, act.wheel)
        w.bar.autoHide = true
        w.emptyNote = caption(w)
        w.emptyNote:SetWordWrap(true)

        -- Footer: what the switches add up to against the gold in the bags, then the actions.
        w.summary = caption(w)
        w.wallet = caption(w)
        w.cancel = button(w, "Cancel", 120, act.close)
        w.confirm = button(w, view.start, 170, act.confirm)
    end

    -- A material row: a stripe on every other row, the hover wash, and the selected wash on the
    -- material the run is buying.
    function view.row(w, i, act)
        local r = CreateFrame("Button", nil, w)
        if i % 2 == 0 then
            r.stripe = r:CreateTexture(nil, "BACKGROUND")
            r.stripe:SetAtlas("auctionhouse-rowstripe-1")
            r.stripe:SetAllPoints(r)
        end
        r.hl = r:CreateTexture(nil, "HIGHLIGHT")
        r.hl:SetAtlas("auctionhouse-ui-row-highlight")
        r.hl:SetBlendMode("ADD")
        r.hl:SetAllPoints(r)
        r.selected = r:CreateTexture(nil, "ARTWORK")
        r.selected:SetAtlas("auctionhouse-ui-row-select")
        r.selected:SetBlendMode("ADD")
        r.selected:SetAllPoints(r)
        r.selected:Hide()
        if r.EnableMouseWheel then
            r:EnableMouseWheel(true)
            r:SetScript("OnMouseWheel", act.wheel)
        end
        r.pick = switch(r)
        r.pick:SetPoint("LEFT", r, "LEFT", 8, 0)
        r.pick:SetScript("OnClick", function(self)
            act.pick(r, self:GetChecked() and true or false)
        end)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(24, 24)
        r.icon:SetPoint("LEFT", r.pick, "RIGHT", 10, 0)
        r.name = text(r, "GameFontHighlight")
        r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, 1)
        r.name:SetPoint("RIGHT", r, "LEFT", COL_NEED - 44, 0)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r.detail = caption(r)
        r.detail:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 10, -1)
        r.detail:SetPoint("RIGHT", r, "LEFT", COL_NEED - 44, 0)
        r.need = text(r, "GameFontHighlight")
        r.have, r.total = text(r, "GameFontHighlight"), text(r, "GameFontHighlight")
        for _, fs in ipairs({ r.need, r.have, r.total }) do
            fs:SetWordWrap(false)
            fs:SetJustifyH("RIGHT")
        end
        r.need:SetPoint("RIGHT", r, "LEFT", COL_NEED, 0)
        r.have:SetPoint("RIGHT", r, "LEFT", COL_HAVE, 0)
        r.qty = edit(r, 60)
        r.qty:SetHeight(26)
        r.qty:SetNumeric(true)
        r.qty:SetMaxLetters(5)
        r.qty:SetJustifyH("RIGHT")
        r.qty:SetPoint("RIGHT", r, "LEFT", COL_BUY, 0)
        r.qty:SetScript("OnTextChanged", function(self, user)
            if user then
                act.amount(r, self:GetText())
            end
        end)
        r.status = caption(r, "RIGHT")
        r.status:SetPoint("RIGHT", r, "RIGHT", -STATUS_PAD, 0)
        r.status:SetWidth(STATUS_W)
        return r
    end

    function view.price(w, r, unit, total, note)
        if note == "" and w.product then
            note = string.format(L("for %s"), w.product)
        end
        r.detail:SetText(UI.common.materialDetail(unit, note))
        r.total:SetText(total and total > 0 and U.money(total) or "—")
    end

    function view.arrange(w, hasQuantity)
        local top, foot = 66, 86
        w.quantityBox:SetShown(hasQuantity)
        if hasQuantity then
            w.quantityBox:ClearAllPoints()
            w.quantityBox:SetPoint("TOPLEFT", w, "TOPLEFT", 20, -top)
            w.quantityBox:SetPoint("TOPRIGHT", w, "TOPRIGHT", -20, -top)
            top = top + 42
        end
        w.optionsBox:ClearAllPoints()
        w.optionsBox:SetPoint("TOPLEFT", w, "TOPLEFT", 20, -top)
        w.optionsBox:SetPoint("TOPRIGHT", w, "TOPRIGHT", -20, -top)
        top = top + w.layoutOptions(WIDTH - 40) + 8
        w.listHead:ClearAllPoints()
        w.listHead:SetPoint("TOPLEFT", w, "TOPLEFT", 20, -top)
        w.listHead:SetPoint("TOPRIGHT", w, "TOPRIGHT", -34, -top)
        top = top + 30
        local listHeight = math.max(1, w.visible) * ROW_H
        local height = top + listHeight + foot
        w:SetSize(WIDTH, height)
        if UI.scaleWindow then
            UI.scaleWindow(w, WIDTH, height)
        end
        w.listAnchor:ClearAllPoints()
        w.listAnchor:SetPoint("BOTTOMRIGHT", w, "TOPRIGHT", -26, -top)
        w.bar.resize(listHeight)
        for i, r in ipairs(w.rows) do
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", w, "TOPLEFT", 20, -top - (i - 1) * ROW_H)
            r:SetPoint("TOPRIGHT", w, "TOPRIGHT", -34, -top - (i - 1) * ROW_H)
            r:SetHeight(ROW_H)
        end
        w.emptyNote:ClearAllPoints()
        w.emptyNote:SetPoint("TOPLEFT", w, "TOPLEFT", 28, -top - 12)
        w.emptyNote:SetPoint("RIGHT", w, "RIGHT", -28, 0)
        w.summary:ClearAllPoints()
        w.summary:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 24, 40)
        w.summary:SetPoint("RIGHT", w.confirm, "LEFT", -12, 0)
        w.wallet:ClearAllPoints()
        w.wallet:SetPoint("TOPLEFT", w.summary, "BOTTOMLEFT", 0, -5)
        w.wallet:SetPoint("RIGHT", w.confirm, "LEFT", -12, 0)
        w.cancel:SetHeight(32)
        w.confirm:SetHeight(32)
        w.cancel:ClearAllPoints()
        w.cancel:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -20, 20)
        w.confirm:ClearAllPoints()
        w.confirm:SetPoint("RIGHT", w.cancel, "LEFT", -8, 0)
    end

    function view.totals(w, sum)
        if w.completed then
            w.summary:SetText(string.format(L("Bought %d of %d materials"), #sum.chosen, #w.items))
        else
            w.summary:SetText(
                string.format(
                    L("%d of %d materials  ·  up to %s"),
                    #sum.chosen,
                    #w.items,
                    U.money(math.floor(sum.total + 0.5))
                )
                    .. (
                        w.merchantCost > 0
                            and ("  ·  " .. string.format(L("Plus %s at a merchant."), U.money(w.merchantCost)))
                        or ""
                    )
            )
        end
        w.wallet:SetText(
            (w.short and UI.C.bad or "")
                .. string.format(L("Your gold: %s"), U.money(sum.gold))
                .. (w.short and ("  ·  " .. L("not enough for all of it")) or "")
                .. (w.short and "|r" or "")
        )
    end

    function view.state(w)
        w.cancel:SetText(w.completed and L("Close") or L("Cancel"))
    end
end)
