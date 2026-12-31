-- The auction house's Sell and Auctions tabs. They share the addon's search queue, confirmation state
-- and posting queue with the Buy tab (UIHouseBuy.lua).
local UI = ForeverFlip.UI
local S = UI.shared
local F, U, L = S.F, S.U, S.L
local A, T = F.AH, F.Trade
local pages = {}
local theme, colors = UI.theme, UI.theme.rgb

-- The three tabs stand in one area under the window's header: a row of controls, a table, the chart
-- with its facts and, on Buy and Auctions, the action bar.
local WIDTH, HEIGHT = 1146.6, 658.5
local CONTROL, DETAIL, FACTS = 28.1, 165.9, 393
local TABLE = { head = 30.3, row = 36.9, compact = 31.9 }

local function at(w, x, y)
    w:SetPoint("TOPLEFT", x, -y)
    return w
end
-- A line of text whose middle is `y` under the top of `p`.
local function line(p, x, y, font, words)
    local f = S.text(p, "GameFontHighlight")
    f:SetPoint("LEFT", p, "TOPLEFT", x, -y + theme.TEXT_LIFT)
    f:SetFontObject(font)
    f:SetWordWrap(false)
    f:SetText(words or "")
    return f
end
local function button(p, title, height, fn)
    local b = S.button(p, title, 40, fn)
    b.labelHeight, b.labelPad, b.minWidth = height, 22.8, 40
    b:SetHeight(height)
    b.fitWidth()
    return b
end
local function glyphButton(p, icon, side, fn)
    local b = CreateFrame("Button", nil, p)
    b:SetSize(28.1, 28.1)
    local picture = b:CreateTexture(nil, "ARTWORK")
    theme.asset(picture, icon, side, math.floor(side + 0.5))
    picture:SetPoint("CENTER")
    b.picture, b.tint = picture, colors.muted
    function b.paint(hover)
        local c = hover and b:IsEnabled() and colors.white or b.tint
        picture:SetVertexColor(c[1], c[2], c[3], b:IsEnabled() and 1 or 0.5)
    end
    b:SetScript("OnClick", function()
        F.Engine.input()
        fn()
    end)
    b:HookScript("OnEnter", function()
        b.paint(true)
    end)
    b:HookScript("OnLeave", function()
        b.paint(false)
    end)
    b.paint(false)
    return b
end
local function page()
    local p = CreateFrame("Frame", nil, UI.win.body)
    p:SetAllPoints()
    local area = at(CreateFrame("Frame", nil, p), 16.7, 15.9)
    area:SetSize(WIDTH, HEIGHT)
    return { frame = p, area = area, offset = 0 }
end
local function timeLeft(row)
    return row.timeLeft and string.format(L("%d h"), math.ceil(row.timeLeft / 3600))
        or L(({ "Short", "Medium", "Long", "Very long" })[row.band] or "—")
end
-- The row helpers of the Buy tab.
local house = UI.common.house
local name, money, actionMessage, qualityColor = house.name, house.money, house.message, house.quality
local showListing, hideListing, bindListing, sortRows = house.show, house.hide, house.bind, house.sort

-- A table of a house page in the card `card`. `cols`: caption, width, side, and `item` for the column
-- with the icon and the name, `money` for prices. `size` gives the heights. Returns the draw function,
-- which sorts what it shows.
local PAD, ICON, NAME = 8.8, 22.8, 30.7
local function list(p, card, cols, size, click)
    p.listFrame = card
    local inset = 1
    theme.panel(card, colors.panel, colors.line)
    local header = CreateFrame("Frame", nil, card)
    header:SetPoint("TOPLEFT", card, "TOPLEFT", inset, -inset)
    header:SetPoint("TOPRIGHT", card, "TOPRIGHT", -inset, -inset)
    header:SetHeight(size.head)
    theme.headBand(header, card, size.head)
    local headRule = theme.rect(header, "BACKGROUND", -5, colors.line)
    local headings, rows, grid = {}, {}, { total = 0, size = 1, offset = 0 }
    local x = 0
    for i, c in ipairs(cols) do
        c.x, x = x, x + c[2]
        local h = at(CreateFrame("Button", nil, header), c.x, 0)
        h:SetSize(c[2], size.head)
        h.title = S.text(h, "GameFontHighlightSmall")
        h.title:SetFontObject(theme.monoFont())
        h.title:SetPoint("LEFT", PAD, theme.TEXT_LIFT)
        h.title:SetPoint("RIGHT", -PAD, theme.TEXT_LIFT)
        h.title:SetJustifyH(c[3])
        h.title:SetWordWrap(false)
        h.title:SetText(theme.caps(L(c[1])))
        h.arrow = h:CreateTexture(nil, "ARTWORK")
        h.arrow:SetSize(8, 8)
        h.arrow:Hide()
        h:SetScript("OnClick", function()
            F.Engine.input()
            p.desc = p.sort == i and not p.desc or false
            p.sort, p.offset = i, 0
            p.refresh()
        end)
        headings[i] = h
    end
    local function addRow(i)
        local r = CreateFrame("Button", nil, card)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r:SetScript("OnEnter", showListing)
        r:SetScript("OnLeave", hideListing)
        r:SetScript("OnHide", hideListing)
        r.stripe = theme.rect(r, "BACKGROUND", 0, colors.rowTint, theme.rowAlpha)
        r.stripe:SetAllPoints()
        r.stripe:SetShown(i % 2 == 0)
        r.mark = theme.rect(r, "BACKGROUND", 1, colors.accentSoft)
        r.mark:SetAllPoints()
        r.bar = theme.rect(r, "ARTWORK", 1, colors.blue)
        r.bar:SetPoint("TOPLEFT")
        r.bar:SetPoint("BOTTOMLEFT")
        r.bar:SetWidth(2.6)
        theme.rect(r, "HIGHLIGHT", 0, colors.goldLine, 0.08):SetAllPoints()
        r.rule = theme.rect(r, "BACKGROUND", 2, colors.rule)
        r.cells = {}
        for j, c in ipairs(cols) do
            if c.item then
                r.itemIcon = r:CreateTexture(nil, "ARTWORK")
                r.itemIcon:SetPoint("LEFT", c.x + PAD, 0)
                theme.itemRim(r, r.itemIcon)
            end
            local cell = S.text(r, "GameFontHighlight")
            local left = c.x + PAD + (c.item and NAME or 0)
            cell:SetPoint("LEFT", left, theme.TEXT_LIFT)
            cell:SetWidth(c.x + c[2] - PAD - left)
            cell:SetFontObject(c.money and theme.text("ForeverFlipTableMoney", 11.4, colors.white) or theme.tableFont())
            cell:SetJustifyH(c[3])
            cell:SetWordWrap(false)
            r.cells[j] = cell
        end
        r.keepRow = r -- takes the click that keeps an item (Engine.keepRow)
        r:SetScript("OnClick", function(self, mouse)
            if self.entry then
                F.Engine.input()
                if not F.Engine.keepRow(self, mouse) then
                    click(self.entry, mouse)
                end
            end
        end)
        rows[i] = r
    end
    local foot = UI.tableFoot(card, { grid })
    local footHeight = UI.TABLE_FOOT
    function grid.turn(step)
        p.offset = UI.pageStart(p.offset, grid.size, grid.total, step)
        p.refresh()
    end
    card:EnableMouseWheel(true)
    card:SetScript("OnMouseWheel", function(_, d)
        p.offset = p.offset - d * 3
        p.refresh()
    end)
    local rowHeight, sorted, column, descending, painted
    -- Rules sit on the screen's own pixels, measured from the window, so that they are one pixel each.
    local function layoutRules(count)
        local top, bottom = theme.windowTop(header), header.GetBottom and header:GetBottom()
        if not top or not bottom or top <= bottom then
            return
        end
        local origin = top - bottom
        local state = origin .. ":" .. rowHeight .. ":" .. count
        if painted == state then
            return
        end
        painted = state
        theme.tableRule(headRule, header, origin, 0, 0, 0)
        for i = 1, count do
            rows[i].rule:SetShown(i < count)
            if i < count then
                theme.tableRule(rows[i].rule, header, origin, rowHeight * i, 1, 0)
            end
        end
    end
    local function draw(data, chosen, order, final)
        local height = F.db.settings.compactRows and size.compact or size.row
        -- Up to four rows stand taller, as in the other tables.
        if height == size.row and #data > 0 and #data < 5 then
            height = 38.6
        end
        local room = (tonumber((card:GetHeight())) or 0) - 2 * inset - size.head - footHeight
        local capacity = math.max(1, math.floor(room / height + 0.01))
        local count = math.min(capacity, #data)
        for i = #rows + 1, count do
            addRow(i)
            rowHeight = nil
        end
        if rowHeight ~= height then
            rowHeight, painted = height, nil
            local side = math.min(ICON, height - 6)
            for i, r in ipairs(rows) do
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -(i - 1) * height)
                r:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, -(i - 1) * height)
                r:SetHeight(height)
                if rawget(r, "itemIcon") then
                    r.itemIcon:SetSize(side, side)
                end
            end
        end
        for i, h in ipairs(headings) do
            h.arrow:SetShown(i == p.sort)
            if i == p.sort then
                theme.asset(h.arrow, p.desc and "chevron-down" or "chevron-up")
                h.arrow:ClearAllPoints()
                if cols[i][3] == "LEFT" then
                    h.arrow:SetPoint("LEFT", PAD + (tonumber((h.title:GetStringWidth())) or 0) + 5, 0)
                else
                    h.arrow:SetPoint("RIGHT", 0, 0)
                end
            end
        end
        -- Selection, quantity edits and scrolling keep the array and its sort keys.
        if p.sort and (data ~= sorted or p.sort ~= column or p.desc ~= descending) then
            sortRows(data, p.sort, p.desc)
            sorted, column, descending = data, p.sort, p.desc
        end
        p.offset = math.max(0, math.min(p.offset, #data - capacity))
        grid.total, grid.size, grid.offset = #data, capacity, p.offset
        if type(chosen) == "function" then
            chosen = chosen(data, p.offset, capacity)
        end
        foot.update(grid)
        for i, r in ipairs(rows) do
            local v = i <= capacity and data[p.offset + i] or nil
            r.entry = v
            r:SetShown(v ~= nil)
            bindListing(r, v, chosen and v == chosen and order or nil, chosen and v == chosen and final or nil)
            if v then
                if rawget(r, "itemIcon") then
                    r.itemIcon:SetTexture(S.icon(v.id))
                end
                local selected = v == chosen
                r.mark:SetShown(selected)
                r.bar:SetShown(selected)
                for j, cell in ipairs(r.cells) do
                    cell:SetText(v[j])
                    if cols[j].item then
                        cell:SetTextColor(qualityColor(v.id, v.link))
                    end
                end
            end
        end
        layoutRules(count)
        return chosen
    end
    grid.foot = foot
    return draw, grid
end

-- What a table without rows says in its place, with the button that helps.
local function emptyState(card, caption, fn)
    local f = CreateFrame("Frame", nil, card)
    f:SetPoint("TOPLEFT", 0, -31)
    f:SetPoint("BOTTOMRIGHT", 0, 35)
    local message = S.text(f, "GameFontHighlight")
    message:SetFontObject(theme.text("ForeverFlipHouseEmpty", 12.3, colors.soft))
    message:SetPoint("LEFT", 60, 14)
    message:SetPoint("RIGHT", -60, 14)
    message:SetJustifyH("CENTER")
    message:SetWordWrap(true)
    local b
    if caption then
        b = button(f, caption, CONTROL, fn)
        b:SetPoint("TOP", f, "CENTER", 0, -8)
    end
    f:Hide()
    return function(shown, help)
        f:SetShown(shown ~= nil)
        message:SetText(shown or "")
        if b then
            b:SetShown(help and true or false)
        end
    end
end

-- A panel that opens under its button and closes on a click anywhere else.
local function dropdown(p, owner, width)
    local f = CreateFrame("Frame", nil, p.frame)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetWidth(width)
    f:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -3)
    theme.panel(f, colors.panel, colors.line)
    f:Hide()
    f:SetScript("OnShow", function(self)
        pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN")
    end)
    f:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        self:Hide()
    end)
    f:SetScript("OnEvent", function(self)
        if not self:IsMouseOver() and not owner:IsMouseOver() then
            self:Hide()
        end
    end)
    owner:SetScript("OnClick", function()
        F.Engine.input()
        f:SetShown(not f:IsShown())
        if f:IsShown() then
            f.opened()
        end
    end)
    return f
end

-- A field that opens a list: the choice at its left and an arrow at its right.
local function selector(p, width)
    local b = S.button(p, "", width, function() end)
    b.fitWidth, b.labelHeight = nil, CONTROL
    b:SetSize(width, CONTROL)
    theme.variant(b, "select", true)
    local caption = S.text(b, "GameFontHighlightSmall")
    caption:SetFontObject(theme.text("ForeverFlipSelect", 11.4, colors.white))
    caption:SetPoint("LEFT", 12, theme.TEXT_LIFT)
    caption:SetPoint("RIGHT", -20, theme.TEXT_LIFT)
    caption:SetJustifyH("LEFT")
    caption:SetWordWrap(false)
    local arrow = b:CreateTexture(nil, "ARTWORK")
    theme.asset(arrow, "chevron-down", 9, 9)
    arrow:SetPoint("RIGHT", -7, 0)
    arrow:SetVertexColor(colors.white[1], colors.white[2], colors.white[3])
    b.caption = caption
    return b
end

-- The bags as a grid of icons under the Items in bags field.
local function bagPicker(p, owner, choose)
    local COLUMNS, ROWS, CELL, STEP, EDGE = 7, 4, 39, 42.5, 9
    local grid = dropdown(p, owner, COLUMNS * STEP + 2 * EDGE - (STEP - CELL))
    local empty = S.text(grid, "GameFontHighlight")
    empty:SetFontObject(theme.text("ForeverFlipHouseEmpty", 12.3, colors.soft))
    empty:SetPoint("LEFT", 16, 0)
    empty:SetPoint("RIGHT", -16, 0)
    empty:SetJustifyH("CENTER")
    empty:SetText(L("No sellable items in your bags."))
    local cells, pageNumber, capacity = {}, 1, COLUMNS * ROWS
    local items, selected, redraw = {}, nil, nil
    local function step(delta)
        pageNumber = pageNumber + delta
        redraw(items, selected)
    end
    local nextPage = glyphButton(grid, "icon-chevron-right", 14.9, function()
        step(1)
    end)
    nextPage:SetPoint("BOTTOMRIGHT", -4, 3)
    local count = S.text(grid, "GameFontHighlightSmall")
    count:SetFontObject(theme.text("ForeverFlipFootValue", 11.4, colors.soft))
    count:SetPoint("RIGHT", nextPage, "LEFT", -4, theme.TEXT_LIFT)
    local prev = glyphButton(grid, "icon-chevron-left", 14.9, function()
        step(-1)
    end)
    prev:SetPoint("RIGHT", count, "LEFT", -4, -theme.TEXT_LIFT)
    grid:EnableMouseWheel(true)
    grid:SetScript("OnMouseWheel", function(_, delta)
        step(delta > 0 and -1 or 1)
    end)
    for i = 1, capacity do
        local cell = CreateFrame("Button", nil, grid)
        at(cell, EDGE + (i - 1) % COLUMNS * STEP, EDGE + math.floor((i - 1) / COLUMNS) * STEP)
        cell:SetSize(CELL, CELL)
        cell:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        theme.panel(cell, colors.ink, colors.line)
        local mark = theme.rect(cell, "BORDER", 1, colors.blue)
        mark:SetAllPoints()
        local icon = at(cell:CreateTexture(nil, "ARTWORK"), 2, 2)
        icon:SetSize(35, 35)
        icon:SetTexCoord(0.055, 0.945, 0.055, 0.945)
        local amount = S.text(cell, "GameFontHighlight")
        amount:SetPoint("BOTTOMRIGHT", -4, 3)
        amount:SetFontObject(theme.strong("ForeverFlipBagStack", 11))
        amount:SetJustifyH("RIGHT")
        amount:SetShadowOffset(1, -1)
        cell:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
        cell.altKeeps = true -- the click that keeps an item works here as in the bags (Compat.tooltipSlot)
        cell.keepRow = cell
        cell:SetScript("OnClick", function(self, mouse)
            if F.Engine.keepRow(self, mouse) then
                return
            end
            local target = self.bagItem
            if not target or target.locked or T.postingNow() then
                return
            end
            A.invalidateBags()
            for _, item in ipairs(A.readBags()) do
                if
                    item.bag == target.bag
                    and item.slot == target.slot
                    and item.key == target.key
                    and not item.locked
                    and (item.kind == "commodity" or item.link == target.link)
                then
                    grid:Hide()
                    choose(item, true)
                    return
                end
            end
            F.Engine.changed()
        end)
        cell:SetScript("OnEnter", function(self)
            local item = self.bagItem
            if GameTooltip and item then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if GameTooltip.SetBagItem then
                    GameTooltip:SetBagItem(item.bag, item.slot)
                else
                    GameTooltip:SetText(name(item))
                end
                GameTooltip:Show()
            end
        end)
        cell:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
        cells[i] = { frame = cell, mark = mark, icon = icon, count = amount }
    end
    function redraw(listing, current)
        items, selected = listing, current
        if not grid:IsShown() then
            return
        end
        local pageCount = math.max(1, math.ceil(#items / capacity))
        pageNumber = math.min(pageCount, math.max(1, pageNumber))
        for _, w in ipairs({ prev, nextPage, count }) do
            w:SetShown(pageCount > 1)
        end
        prev:SetEnabled(pageNumber > 1)
        nextPage:SetEnabled(pageNumber < pageCount)
        prev.paint(false)
        nextPage.paint(false)
        count:SetText(pageNumber .. " / " .. pageCount)
        empty:SetShown(#items == 0)
        local lines = pageCount > 1 and ROWS or math.max(1, math.ceil(#items / COLUMNS))
        grid:SetHeight(2 * EDGE + lines * STEP - (STEP - CELL) + (pageCount > 1 and 26 or 0))
        for i, c in ipairs(cells) do
            local item = items[(pageNumber - 1) * capacity + i]
            c.frame.bagItem, c.frame.entry = item, item
            c.frame.bag, c.frame.slot = item and item.bag, item and item.slot
            c.frame:SetShown(item ~= nil)
            if item then
                local active = current
                    and current.bag == item.bag
                    and current.slot == item.slot
                    and current.key == item.key
                c.mark:SetShown(active and true or false)
                c.frame:SetEnabled(not item.locked and not T.postingNow())
                c.frame:SetAlpha(item.locked and 0.45 or 1)
                c.icon:SetTexture(S.icon(item.id))
                c.count:SetText(item.count > 1 and item.count or "")
            end
        end
    end
    grid.opened = function()
        redraw(A.bagItems(), selected)
    end
    return redraw, grid
end

local function bagSelection(p, choose, current)
    local house = AuctionHouseFrame
    local picks, picking = {}, nil
    function picks.canPick()
        return UI.win.view == "sell" and p.frame:IsVisible() and A.isOpen() and not T.postingNow() and not picking
    end
    local function pickBag(bag, index, releasing)
        if not U.finite(bag) or not U.finite(index) or bag < 0 or index < 1 then
            return
        end
        A.invalidateBags()
        for _, item in ipairs(A.bagItems()) do
            if item.bag == bag and item.slot == index and not item.bound then
                if item.locked then
                    if releasing then
                        picks.waiting = item
                        picks.waiting.untilTime = GetTime() + 1
                    end
                    return
                end
                local selected = current()
                if
                    picks.at == GetTime()
                    and selected
                    and selected.bag == bag
                    and selected.slot == index
                    and selected.key == item.key
                    and selected.link == item.link
                then
                    return
                end
                picks.at = GetTime()
                choose(item, true)
                return
            end
        end
    end
    if house and type(house.SetPostItem) == "function" and hooksecurefunc then
        hooksecurefunc(house, "SetPostItem", function(frame, loc)
            if not picks.canPick() or not frame:IsShown() then
                return
            end
            if not loc or not loc.GetBagAndSlot then
                return
            end
            local bag, index = loc:GetBagAndSlot()
            local function accepted(sellFrame)
                local item = type(sellFrame) == "table" and sellFrame.GetItem and sellFrame:GetItem()
                if rawequal(item, loc) then
                    return true
                end
                if item and item.GetBagAndSlot then
                    local b, i = item:GetBagAndSlot()
                    return bag == b and index == i
                end
            end
            local source = accepted(frame.ItemSellFrame) and frame.ItemSellFrame
                or accepted(frame.CommoditiesSellFrame) and frame.CommoditiesSellFrame
            if not source then
                return
            end
            local releasing
            if type(source.SetItem) == "function" then
                picking = true
                releasing = pcall(source.SetItem, source, nil, nil, false)
                picking = nil
            end
            pickBag(bag, index, releasing)
        end)
    end
    if hooksecurefunc and type(ContainerFrameItemButton_OnClick) == "function" then
        hooksecurefunc("ContainerFrameItemButton_OnClick", function(cell, mouse)
            if
                mouse ~= "RightButton"
                or not picks.canPick()
                or not cell
                or (IsModifierKeyDown and IsModifierKeyDown())
                or (GetCursorInfo and GetCursorInfo())
            then
                return
            end
            local bag = cell.GetBagID and cell:GetBagID()
            local parent = not bag and cell.GetParent and cell:GetParent()
            pickBag(bag or parent and parent.GetID and parent:GetID(), cell.GetID and cell:GetID())
        end)
    end
    return picks
end

local function sell()
    local p = page()
    local area = p.area
    local FORM, INNER, SIDE = 298.5, 268.7, 14.9
    local selected = nil
    local bagLabel = line(area, 0, 14.1, theme.tableFont(), L("Items in bags"))
    local bags = selector(area, 186.1)
    bags:SetPoint("LEFT", bagLabel, "RIGHT", 8.8, -theme.TEXT_LIFT)
    line(area, 297.9, 14.1, theme.strong("ForeverFlipAuctionsTitle", 14, colors.white), L("Current auctions"))

    local form = at(CreateFrame("Frame", nil, area), 0, 38.6)
    form:SetSize(FORM, 619.9)
    theme.panel(form, colors.panel, colors.line)
    local mono = theme.tracked("ForeverFlipPostCaption", 9.7, colors.muted)
    line(form, SIDE, 21.4, theme.tracked("ForeverFlipPostTitle", 10.1, colors.word), theme.caps(L("Post auction")))
    -- The item for sale. A click on it empties the form.
    local slot = at(CreateFrame("Button", nil, form), SIDE, 38.6)
    slot:SetSize(INNER, 31.6)
    local picture = slot:CreateTexture(nil, "ARTWORK")
    picture:SetPoint("LEFT")
    picture:SetSize(31.6, 31.6)
    theme.itemRim(slot, picture)
    local itemName = S.text(slot, "GameFontHighlight")
    itemName:SetFontObject(theme.strong("ForeverFlipSlotItem", 12.3, colors.white))
    itemName:SetPoint("LEFT", 39.5, theme.TEXT_LIFT)
    itemName:SetPoint("RIGHT", 0, theme.TEXT_LIFT)
    itemName:SetJustifyH("LEFT")
    itemName:SetWordWrap(false)
    local prompt = S.text(slot, "GameFontHighlight")
    prompt:SetFontObject(theme.text("ForeverFlipSlotLabel", 11.4, colors.muted))
    prompt:SetPoint("LEFT", 0, 0)
    prompt:SetPoint("RIGHT", 0, 0)
    prompt:SetJustifyH("LEFT")
    prompt:SetWordWrap(true)
    prompt:SetText(L("Right-click an item in your bags to prepare a sale."))
    local held
    slot:SetScript("OnEnter", function(self)
        if selected then
            UI.showTooltip(self, selected.key, selected.link)
            if GameTooltip and held then
                GameTooltip:AddLine(held, 0.8, 0.8, 0.8, true)
                GameTooltip:Show()
            end
        end
    end)
    slot:SetScript("OnLeave", hideListing)

    local function option(caption, onClick)
        local b = S.button(form, caption, 40, onClick)
        b.fitWidth, b.labelHeight, b.labelPad = nil, UI.PAGE_ROW, 8
        b:SetHeight(UI.PAGE_ROW)
        return b
    end
    local function stand(y, controls, first)
        local n = #controls
        local each = (INNER - (n - 1) * 4.4) / (first and first + n - 1 or n)
        local x = SIDE
        for i, control in ipairs(controls) do
            local wide = i == 1 and first and each * first or each
            at(control, x, y)
            control:SetSize(wide, UI.PAGE_ROW)
            if control.fitLabel then
                control:fitLabel()
            end
            x = x + wide + 4.4
        end
    end
    local edited, checking, postStatus, autoQty, autoOf, initialStock, setPrice, qty
    line(form, SIDE, 90.4, mono, theme.caps(L("Sale")))
    local modes = {}
    for i, mode in ipairs({ { "auto", "Best" }, { "quick", "Quick" }, { "patient", "Patient" } }) do
        local b = option(mode[2], function()
            F.db.settings.saleMode = mode[1]
            if selected and not checking then
                edited, postStatus = nil, nil
                setPrice(T.clickPrice(selected, true, tonumber(qty:GetText())) or 0)
            end
            F.Engine.changed()
            p.refresh()
        end)
        b.mode = mode[1]
        UI.tip(b, mode[2], function()
            return UI.common.modeTip(mode[1], selected, tonumber(qty:GetText()))
        end, "ANCHOR_TOP")
        modes[i] = b
    end
    stand(101.8, modes)

    line(form, SIDE, 147.5, mono, theme.caps(L("Price per unit")))
    local function box(digits)
        local e = UI.fieldBox(form, 60, digits)
        e:SetHeight(UI.PAGE_ROW)
        e:SetFontObject(theme.mono("ForeverFlipPostField", 12.3, colors.white))
        return e
    end
    local coins = {}
    for i, currency in ipairs({ "Gold", "Silver", "Copper" }) do
        local e = box(i == 1 and 7 or 2)
        e:SetTextInsets(4, 22, 0, 0)
        theme.postUnit(e, i, 6.1)
        UI.tip(e, nil, currency, "ANCHOR_TOP")
        coins[i] = e
    end
    stand(158.9, coins, 1.28)
    local gold, silver, copper = coins[1], coins[2], coins[3]
    for i, e in ipairs(coins) do
        e:SetScript("OnTabPressed", function()
            coins[i % 3 + 1]:SetFocus()
        end)
    end

    local quantityCaption = line(form, SIDE, 213.2, mono, theme.caps(L("Quantity")))
    qty = box(9)
    qty:SetWidth(83.4)
    qty:SetPoint("TOPRIGHT", form, "TOPRIGHT", -SIDE, -199.2)
    -- The whole stack again, once another quantity was typed.
    local max = CreateFrame("Button", nil, form)
    max:SetHeight(20)
    max:SetPoint("RIGHT", qty, "LEFT", -8, 0)
    max.text = S.text(max, "GameFontHighlightSmall")
    max.text:SetFontObject(theme.text("ForeverFlipPostLink", 11.4, colors.word))
    max.text:SetPoint("RIGHT", 0, theme.TEXT_LIFT)
    max:SetScript("OnClick", function()
        F.Engine.input()
        if selected then
            qty:SetText(tostring(A.postCount(selected)))
        end
    end)
    local inputs = { qty, gold, silver, copper }
    -- The game sells commodities by unit price and quantity, and every other item as
    -- one auction with a single buyout, so the quantity row only fits the first.
    local bidCaption = line(form, SIDE, 213.2, mono, theme.caps(L("Starting Bid")))
    local bidBox = box(24)
    bidBox:SetNumeric(false)
    bidBox:SetWidth(130)
    bidBox:SetPoint("TOPRIGHT", form, "TOPRIGHT", -SIDE, -199.2)
    UI.tip(bidBox, nil, "Optional. Leave empty to post a buyout only. Example: 12g 50s", "ANCHOR_TOP")
    local function shape(v)
        local stack = not v or v.kind == "commodity"
        bidCaption:SetShown(not stack)
        bidBox:SetShown(not stack)
        quantityCaption:SetShown(stack)
        qty:SetShown(stack)
    end
    shape(nil)

    line(form, SIDE, 244.9, mono, theme.caps(L("Duration")))
    local durations = {}
    for i, value in ipairs({ 1, 2, 3, 0 }) do
        local b = option(UI.durationLabel(value), function()
            UI.setDuration(value)
            if selected and not edited then
                setPrice(T.clickPrice(selected, true, tonumber(qty:GetText())) or 0)
            end
            p.refresh()
        end)
        b.value = value
        durations[i] = b
    end
    stand(256.3, durations)
    -- The hours the auction is posted for: the ones chosen, or the ones Best works out for this item.
    -- Working them out weighs every length, so the answer stands for as long as the form does.
    local hours, hoursFor, hoursAt
    local function period(n, price)
        local d = F.db.settings.duration
        if d == 1 or d == 2 or d == 3 then
            return d
        elseif not selected then
            return 3
        end
        local state, now = selected.key .. ":" .. n .. ":" .. price, F.Engine.clock()
        if state ~= hoursFor or now - (hoursAt or 0) > 5 then
            hours, hoursFor, hoursAt = T.durationFor(selected.key, n, price), state, now
        end
        return hours
    end

    local function figure(y, caption)
        line(form, SIDE, y, theme.tableFont(), L(caption))
        local value = S.text(form, "GameFontHighlight")
        value:SetFontObject(theme.strong("ForeverFlipPostFigure", 12.3, colors.white))
        value:SetPoint("RIGHT", form, "TOPRIGHT", -SIDE, -y + theme.TEXT_LIFT)
        value:SetJustifyH("RIGHT")
        value:SetWordWrap(false)
        return value
    end
    local cut = figure(305, "Auction cut")
    local deposit = figure(332.1, "Deposit")
    local facts = at(CreateFrame("Frame", nil, form), SIDE, 350.9)
    facts:SetSize(INNER, 127.3)
    theme.panel(facts, colors.ink, colors.line)
    p.insight = UI.buildInsight(area, 0, { height = 200.2, left = 307.3, facts = facts, factsHeight = 127.3 })
    local note = S.text(form, "GameFontHighlightSmall")
    note:SetPoint("TOPLEFT", SIDE, -487)
    note:SetSize(INNER, 58)
    note:SetFontObject(theme.text("ForeverFlipPostStatus", 11.4, colors.amber))
    note:SetJustifyH("LEFT")
    note:SetJustifyV("MIDDLE")
    note:SetWordWrap(true)
    local total = figure(559.8, "Total price")

    local picks
    local function values()
        local g, s, c =
            tonumber(gold:GetText() or "") or 0,
            tonumber(silver:GetText() or "") or 0,
            tonumber(copper:GetText() or "") or 0
        if g < 0 or s < 0 or c < 0 or s >= 100 or c >= 100 or g % 1 + s % 1 + c % 1 ~= 0 then
            return 0, 0
        end
        return tonumber(qty:GetText()) or 0, U.joinMoney(g, s, c)
    end
    UI.common.autoDurationTip(durations[4], function()
        local n, price = values()
        if selected and n >= 1 and n % 1 == 0 and n <= A.postCount(selected) then
            return selected, n, price
        end
    end)
    function setPrice(n)
        n = U.stepDown(n)
        local g, s, c = U.splitMoney(n)
        UI.common.put(gold, g)
        UI.common.put(silver, s)
        UI.common.put(copper, c)
    end
    -- Keep the exact request until the server either creates the auction or asks
    -- for a second click. Editing or leaving the form abandons its confirmation.
    local request
    local function abandon()
        if request then
            T.dismissPostWarning(request)
            request = nil
            note:SetText("")
        end
    end
    local function requestPrice()
        local v = selected
        if not v or checking == v or request or T.postingNow() then
            return
        end
        checking, postStatus = v, nil
        local function received(_, rows)
            if selected ~= v or checking ~= v then
                return
            end
            checking = nil
            if not rows then
                postStatus = L("No reply. Refresh or enter your own price.")
            elseif not edited then
                -- Without a price the form asks for one for as long as the field says zero.
                setPrice(T.clickPrice(v, true, tonumber(qty:GetText())) or 0)
            end
            p.refresh()
        end
        if not T.checkPrice(v.key, received) then
            received()
        end
    end
    local refresh = glyphButton(form, "control-refresh", 12.3, function()
        requestPrice()
        p.refresh()
    end)
    refresh:SetSize(21.1, 19.3)
    refresh:SetPoint("TOPRIGHT", form, "TOPRIGHT", -SIDE, -137.8)
    UI.tip(refresh, "Refresh", "Reads the item's current listings again.", "ANCHOR_TOP")
    local function choose(v, fromGrid)
        if not v or v.locked or v.bound or T.postingNow() then
            return
        end
        abandon()
        selected, edited, checking, postStatus, p.offset, picks.waiting = v, nil, nil, nil, 0, nil
        itemName:SetText(name(v))
        itemName:SetTextColor(qualityColor(v.id))
        -- What the selling limits let one post take. When they leave nothing, or hold the price back,
        -- the form is filled all the same and its button reads "Approve once".
        autoOf, initialStock = A.postCount(v)
        autoQty = T.approvedQuantity(v, autoOf, nil, true)
        UI.common.put(qty, autoQty)
        UI.common.put(bidBox, "")
        shape(v)
        local price = T.clickPrice(v, true, autoQty)
        setPrice(price or 0)
        note:SetText("")
        local live = T.prices[v.key]
        if not price or fromGrid and not (live and live.at and F.Engine.clock() - live.at < 15) then
            requestPrice()
        end
        p.refresh()
    end
    local drawBags, bagList = bagPicker(p, bags, choose)
    slot:SetScript("OnClick", function()
        if selected and not T.postingNow() then
            p.reset()
            p.refresh()
        end
    end)
    UI.selectAuctionItem = choose
    picks = bagSelection(p, choose, function()
        return selected
    end)
    local function selectedItem(items, target)
        target = target or selected
        for _, v in ipairs(items) do
            if
                v.key == target.key
                and v.slot == target.slot
                and v.bag == target.bag
                and not v.locked
                and (v.kind == "commodity" or v.link == target.link)
            then
                return v
            end
        end
    end
    local create
    create = button(form, "Post auction", CONTROL, function()
        -- A lock or bag change may have happened since the last frame's redraw.
        local items = A.readBags()
        local item = selected and selectedItem(items)
        if not item then
            abandon()
            note:SetText(L("This bag slot changed. Select the item again."))
            create.gate(false)
            return
        end
        local n, price = values()
        if n > A.postCount(item, items) or checking then
            abandon()
            note:SetText(L("This bag slot changed. Select the item again."))
            create.gate(false)
            return
        end
        local bid
        local typed = bidBox:IsShown() and (bidBox:GetText() or ""):match("%S") and bidBox:GetText()
        if typed then
            bid = U.parseMoney(typed, true)
            if not bid or bid < 1 or bid > price then
                abandon()
                postStatus = L("The starting bid must be a price up to the buyout.")
                note:SetText(postStatus)
                p.refresh()
                return
            end
        end
        local ok, why = T.post(item, n, price, period(n, price), bid)
        if not ok then
            F.Engine.notify(why)
            postStatus = actionMessage(why)
            note:SetText(postStatus)
        else
            request, postStatus = T.lastItem, nil
            note:SetText(L(why == "confirm" and "Confirm" or "Posting..."))
        end
        p.refresh()
    end)
    create.fitWidth = nil
    at(create, SIDE, 576.8)
    create:SetSize(INNER, CONTROL)
    theme.variant(create, "primary", true)
    UI.common.gatePost(create)
    UI.barHover(create, function()
        return create.limits
    end)

    local card = at(CreateFrame("Frame", nil, area), 307.3, 38.6)
    card:SetSize(839.3, 410.9)
    local draw = list(
        p,
        card,
        {
            { "Bid price", 163.6, "LEFT" },
            { "Buyout price", 204.9, "RIGHT", money = true },
            { "Available", 163.6, "RIGHT" },
            { "Seller", 141.7, "RIGHT" },
            { "Time left", 163.5, "RIGHT" },
        },
        TABLE,
        function(v)
            if not selected or T.postingNow() then
                return
            end
            edited, postStatus = true, nil
            abandon()
            setPrice(v.price)
            p.refresh()
        end
    )
    local nothing = emptyState(card)
    -- The lot whose price the form has; a price between the lots marks none.
    local function sameLot(price)
        return function(lots, offset, size)
            for i = offset + 1, math.min(#lots, offset + size) do
                if lots[i].price == price then
                    return lots[i]
                end
            end
        end
    end
    local listed, listedFrom
    function p.refresh()
        local n, price = values()
        if request then
            if request.qty ~= n or request.price ~= price or request.duration ~= period(n, price) then
                abandon()
            elseif T.pendingPost == request then
                note:SetText(L("Confirm"))
            elseif not T.postingNow() then
                local message = F.Engine.message
                if request.completed then
                    p.reset()
                    postStatus = actionMessage("posted")
                    n, price = 0, 0
                else
                    abandon()
                    postStatus = actionMessage(message or "post_unconfirmed")
                end
            end
        end
        local active = selected ~= nil
        local items = A.bagItems()
        if picks.waiting then
            if GetTime() > picks.waiting.untilTime or not picks.canPick() or request then
                picks.waiting = nil
            else
                local unlocked = selectedItem(items, picks.waiting)
                if unlocked then
                    return choose(unlocked, true)
                end
            end
        end
        local item = selected and selectedItem(items)
        local available, totalHeld = 0, 0
        if item then
            available, totalHeld = A.postCount(item, items)
            if
                autoQty
                and totalHeld >= initialStock -- a stack taken from the mail since counts too
                and not request
                and not T.postingNow()
                and n == autoQty
                and available > autoOf
            then
                autoOf, autoQty, initialStock = available, T.approvedQuantity(item, available, nil, true), totalHeld
                n = autoQty
                UI.common.put(qty, n)
            end
        end
        local posting = T.postingNow()
        -- A longer caption (Ukrainian) takes its room from the field, not from the title beside it.
        local caption = tonumber((bagLabel:GetStringWidth())) or 0
        if p.bagCaption ~= caption then
            p.bagCaption = caption
            bags:SetWidth(math.min(186.1, 278 - caption))
        end
        drawBags(items, selected)
        if p.inputsActive ~= active or p.posting ~= posting then
            p.posting = posting
            p.inputsActive = active
            for _, entry in ipairs(inputs) do
                local enabled = active and not posting and (entry ~= copper or U.priceGrid == 1)
                entry:SetEnabled(enabled)
                entry:SetAlpha(enabled and 1 or theme.fieldDisabledAlpha)
            end
            for _, b in ipairs(modes) do
                b:SetEnabled(not posting)
            end
            for _, b in ipairs(durations) do
                b:SetEnabled(not posting)
            end
            prompt:SetShown(not active)
            itemName:SetShown(active)
            picture:SetShown(active)
        end
        local mode, chosenHours = T.saleSetting(), F.db.settings.duration or 0
        for _, b in ipairs(modes) do
            theme.variant(b, not edited and b.mode == mode and "option-on" or nil, true)
        end
        for _, b in ipairs(durations) do
            theme.variant(b, b.value == chosenHours and "option-on" or nil, true)
        end
        refresh:SetEnabled(active and item and not (posting or checking or request) or false)
        refresh.paint(false)
        slot:SetEnabled(active and not posting)
        picture:SetTexture(selected and S.icon(selected.id) or nil)
        bags.caption:SetText(
            selected and (totalHeld > 1 and string.format("%s ×%d", name(selected), totalHeld) or name(selected))
                or L(#items > 0 and "Choose an item" or "No sellable items in your bags.")
        )
        cut:SetText(string.format("%d%%", UI.pct(F.Market.CUT)))
        if item and n > 0 and n % 1 == 0 then
            deposit:SetText(money(A.bagDeposit(item, period(n, price), n)))
        else
            deposit:SetText(money(not selected and 0 or nil))
        end
        total:SetText(money(n * price))
        -- Show the same live limit used by the posting check, even
        -- when the player is still editing the quantity or price.
        held = nil
        if selected then
            held = totalHeld
                    and totalHeld > available
                    and string.format(L("In bags %d  •  Available %d"), totalHeld, available)
                or string.format(L("In your bags • %d"), available)
        end
        max:SetShown(item ~= nil and item.kind == "commodity" and n ~= available and available > 0 and not posting)
        max.text:SetText(L("Max") .. " " .. available)
        max:SetWidth((tonumber((max.text:GetStringWidth())) or 0) + 4)
        local valid = item ~= nil and price >= U.priceGrid and n % 1 == 0 and n > 0 and n <= available
        if request and not posting and not valid then
            abandon()
        end
        create.gate(valid and not checking, true)
        local confirm = request and T.pendingPost == request
        local over = valid and not request and T.overLimits(item, n, price) or nil
        create.limits = over and UI.common.limitText(over, price) or false
        create:SetText(L(confirm and "Confirm" or over and "Approve once" or "Post auction"))
        if not request then
            local message = postStatus
            if selected then
                if not item then
                    message = L("This bag slot changed. Select the item again.")
                elseif checking then
                    message = L("Checking the current price first...")
                elseif A.restricted() then
                    message = L("Trading is temporarily restricted.")
                elseif available <= 0 then
                    message = L("No units available to post yet.")
                elseif n > available or n < 1 then
                    message = string.format(L("Enter a quantity from 1 to %d."), available)
                elseif price < U.priceGrid then
                    message = message or L("Enter a buyout price per item.")
                elseif not T.wayReady() then
                    message = L("The auction house is busy. Try again in a moment.")
                elseif over then
                    message = message or L("Beyond your selling limits. Hover the button to see which.")
                end
            end
            note:SetText(message or "")
        end
        local check = selected and (T.prices[selected.key] or T.scanPrice(selected.key))
        local rows = check and check.rows or nil
        -- The lots are made into rows once an answer, not on every redraw.
        if not listed or listedFrom ~= rows then
            listed, listedFrom = {}, rows
            for _, r in ipairs(rows or {}) do
                listed[#listed + 1] = {
                    "—",
                    money(r.unit),
                    r.qty,
                    r.owner or "—",
                    timeLeft(r),
                    price = r.unit,
                    title = "",
                    values = { 0, r.unit, r.qty, r.owner or "", r.timeLeft or r.band or 0 },
                }
            end
        end
        nothing(
            #listed == 0
                    and L(
                        not selected and "Choose an item from your bags."
                            or checking and "Checking the current price first..."
                            or check and "No competing auctions."
                            or "Refresh to check current listings."
                    )
                or nil
        )
        draw(listed, sameLot(price))
        UI.previewMarket(
            p.insight,
            selected and selected.key,
            price > 0 and price or nil,
            false,
            selected and selected.id
        )
    end
    for _, e in ipairs(inputs) do
        e:SetScript("OnTextChanged", function(self)
            if not UI.common.typed(self) then
                return
            end
            if self ~= qty then
                edited = true
            else
                autoQty = nil
                if selected and not edited then
                    setPrice(T.clickPrice(selected, true, tonumber(qty:GetText())) or 0)
                end
            end
            postStatus = nil
            if request and not T.postingNow() then
                abandon()
            end
            p.refresh()
        end)
    end
    bidBox:SetScript("OnTextChanged", function(self)
        if not UI.common.typed(self) then
            return
        end
        if request and not T.postingNow() then
            abandon()
        end
    end)
    -- The tab opens with the first item of the bags. After a sale the form stays empty, so that a
    -- second click never posts another item.
    function p.open()
        if selected or request or T.postingNow() then
            return
        end
        for _, item in ipairs(A.bagItems()) do
            if not item.locked and not item.bound then
                choose(item)
                return
            end
        end
    end
    function p.reset()
        abandon()
        UI.common.put(bidBox, "")
        autoQty, autoOf, picks.at, picks.waiting, initialStock = nil, nil, nil, nil, nil
        selected, checking, edited, postStatus = nil, nil, nil, nil
        shape(nil)
        bagList:Hide()
        for _, fieldBox in ipairs(inputs) do
            UI.common.put(fieldBox, "")
        end
    end
    return p
end

local CLASSES = {
    { "Weapons", 2 },
    { "Armor", 4 },
    { "Containers", 1 },
    { "Consumables", 0 },
    { "Trade Goods", 7 },
    { "Ammo", 6 },
    { "Recipes", 9 },
    { "Quest Items", 12 },
    { "Miscellaneous", 15 },
}
local function mine()
    local p = page()
    local area = p.area
    local bids, chosen = false, nil
    -- busy: the last Cancel click found the way busy; the selection's fee line gives way to saying so.
    -- first: the tab was just opened, so the first auction of the list is chosen when it comes.
    -- onScreen: the auction whose row the last redraw showed as chosen.
    local pending, notice, accepted, scope, waiting, busy, first, onScreen
    local function clear()
        chosen, accepted, notice, busy = nil, nil, nil, nil
    end
    local function request()
        if not A.isOpen() then
            return
        end
        if not T.wayReady() or F.Scan.blocking() then
            waiting = true
            return
        end
        waiting = nil
        local now = F.Engine.clock()
        pending = now
        local ok, sent = pcall(bids and A.queryBids or A.queryOwned)
        if not ok or not sent then
            pending, notice = nil, L("Auction data unavailable. Try Refresh.")
        elseif bids then
            F.Bids.liveDue = now + F.Bids.LIVE_EVERY
        else
            T.ownedAsked, T.ownedDue = now, now + 60
        end
    end
    function p.open()
        clear()
        first = true
        scope, pending, waiting = F.Engine.scope(), nil, nil
        request()
    end
    function p.arrived(isBids)
        if bids == isBids then
            pending, waiting = nil, nil
            -- The answer came after the wait for it was given up.
            if notice == L("Auction data unavailable. Try Refresh.") then
                notice = nil
            end
            F.Engine.changed()
        end
    end
    local tabs, card = {}, nil
    for i, title in ipairs({ "Auctions", "Bids" }) do
        local tab = UI.viewTab(area, 134.3, title)
        at(tab, (i - 1) * 137.8, 0)
        tab:SetScript("OnClick", function()
            F.Engine.input()
            local changed = bids ~= (i == 2)
            bids, p.class, p.offset = i == 2, nil, 0
            p.open()
            p.refresh()
            if changed then
                UI.common.transition(p.frame, "tab", card, tab, i == 1)
            end
        end)
        tabs[i] = tab
    end
    -- A longer list of several kinds of items can be narrowed to one of them.
    local kinds, kindList = {}, {}
    local kind
    kind = selector(area, 170)
    kind:SetPoint("TOPRIGHT")
    kind:SetScript("OnClick", function(self)
        F.Engine.input()
        UI.popupList(self, kindList, p.class or false, function(class)
            p.class, p.offset = class or nil, 0
            p.refresh()
        end)
    end)
    local function countKinds(auctions)
        local n = 0
        kinds, kindList = {}, {}
        for _, a in ipairs(auctions) do
            local class = select(12, U.itemInfo(a.id))
            if class then
                n = n + (kinds[class] and 0 or 1)
                kinds[class] = (kinds[class] or 0) + 1
            end
        end
        kindList[1] = { L("All items"), false }
        kind.caption:SetText(L("All items"))
        for _, c in ipairs(CLASSES) do
            if kinds[c[2]] or p.class == c[2] then
                kindList[#kindList + 1] = { L(c[1]) .. "  " .. (kinds[c[2]] or 0), c[2] }
                if p.class == c[2] then
                    kind.caption:SetText(L(c[1]))
                end
            end
        end
        kind:SetShown(p.class ~= nil or n > 1 and #auctions > 8)
    end
    card = at(CreateFrame("Frame", nil, area), 0, 37.7)
    card:SetSize(WIDTH, 393.3)
    local draw = list(
        p,
        card,
        {
            { "Item", 410, "LEFT", item = true },
            { "Quantity", 161.5, "RIGHT" },
            { "Bid price", 176.3, "RIGHT", money = true },
            { "Buyout price", 220.8, "RIGHT", money = true },
            { "Time left", 176.0, "RIGHT" },
        },
        TABLE,
        function(v)
            if v.auction.auctionID == chosen then
                return
            end
            clear()
            chosen = v.auction.auctionID
            p.refresh()
        end
    )
    local nothing = emptyState(card)
    p.insight = UI.buildInsight(area, UI.PAGE_FOOT + 10.6, { height = DETAIL, card = FACTS })
    local bar = UI.actionBar(area)
    local refresh = button(bar, "Refresh", UI.PAGE_ROW, function()
        if not pending and not waiting then
            notice, accepted = nil, nil
            request()
        end
        p.refresh()
    end)
    local more = UI.barMenu(bar, { refresh })
    local feeFor = T.cancelFee
    local cancel = button(bar, "Cancel auction", UI.PAGE_ROW, function()
        -- A busy way is T.cancelAuction's to answer: it makes the background rest. Returning here
        -- before it left a pressable button doing nothing, and the next click found the way busy too.
        if not chosen or chosen ~= onScreen or bids or scope ~= F.Engine.scope() then
            return
        end
        busy = nil
        local ok, auctions = pcall(A.owned)
        local current
        for _, a in ipairs(ok and auctions or {}) do
            if a.auctionID == chosen and T.canCancel(a) then
                current = a
                break
            end
        end
        if not current then
            clear()
            notice = L("This auction is no longer active.")
        else
            local fee = feeFor(chosen)
            if fee == nil then
                notice = L("Auction data unavailable. Try Refresh.")
            elseif fee > 0 and accepted ~= fee then
                accepted, notice = fee, nil
            else
                current.key = A.keyFor(current.id, current.link)
                local sent, why = T.cancelAuction(current, fee)
                if why == "post_busy" then
                    -- The auction stays chosen and its fee accepted, so the next click cancels it.
                    busy = true
                else
                    clear()
                    notice = sent and L("Cancellation requested. Waiting for the auction house.")
                        or L("Could not cancel this auction. Refresh and try again.")
                end
            end
        end
        p.refresh()
    end)
    theme.variant(cancel, "danger", true)
    -- The same answer Shopping > My bids gives for the auction: the next bid, within your limits.
    local offered -- the amount the button's hint names: a click bids no more than that
    local again = button(bar, "Bid again", UI.PAGE_ROW, function()
        if chosen and bids then
            local _, why = F.Bids.answer(chosen, "rebid", offered)
            if why then
                notice = actionMessage(why)
            end
            p.refresh()
        end
    end)
    UI.barButton(again, true)
    local about
    for _, b in ipairs({ cancel, again }) do
        UI.barHover(b, function()
            return about
        end)
    end
    local function row(a)
        local title = a.id and name(a) or U.linkName(a.link) or L("Loading item data…")
        local price = a.hasBuyout and a.price or a.buyout
        return {
            title,
            tostring(a.qty or 1),
            -- A commodity has no bid, only a unit price.
            a.kind == "commodity" and "—" or money(a.bid or a.minBid),
            money(price),
            a.sold and L("Sold") or not bids and not T.canCancel(a) and L("Pending") or timeLeft(a),
            id = a.id,
            key = a.key or a.id and A.keyFor(a.id, a.link) or nil,
            link = a.link,
            price = price,
            count = a.qty or 1,
            auction = a,
            title = title,
            values = { title, a.qty or 1, a.bid or a.minBid or 0, price or 0, a.timeLeft or a.band or 0 },
        }
    end
    function p.refresh()
        if scope ~= F.Engine.scope() then
            p.open()
        end
        if waiting then
            request()
        end
        if pending and F.Engine.clock() - pending > F.Shopping.LOOKUP_TIMEOUT then
            pending, notice = nil, L("Auction data unavailable. Try Refresh.")
        end
        local data = {}
        local ok, auctions = pcall(bids and A.bids or A.owned)
        local available = ok and type(auctions) == "table"
        if not available then
            auctions = {}
        end
        countKinds(auctions)
        for _, a in ipairs(auctions) do
            if not p.class or select(12, U.itemInfo(a.id)) == p.class then
                data[#data + 1] = row(a)
            end
        end
        for i, tab in ipairs(tabs) do
            tab.choose((i == 2) == bids)
        end
        local current = draw(data, function(list, offset, size)
            -- Only a row on the screen stays chosen: Cancel must never take an auction out of sight.
            for i = offset + 1, math.min(#list, offset + size) do
                if list[i].auction.auctionID == chosen then
                    return list[i]
                end
            end
            if first and list[offset + 1] and size > 0 then
                chosen = list[offset + 1].auction.auctionID
                return list[offset + 1]
            end
        end)
        if #data > 0 then
            first = nil
        end
        local selected = current and (bids or T.canCancel(current.auction)) and current.auction or nil
        if chosen and not current then
            clear()
        end
        onScreen = chosen
        UI.previewMarket(
            p.insight,
            current and current.key,
            current and current.price,
            false,
            current and current.id,
            current and current.title
        )
        local fee = selected and not bids and feeFor(chosen)
        if fee ~= accepted then
            accepted = nil
        end
        -- What needs an answer is said on the bar, the rest in the hover of the button.
        local message = notice
        about = nil
        if selected and bids then
            about = selected.leading == true and L("You are the highest bidder.")
                or selected.leading == false and L("You have been outbid.")
                or name(selected)
        elseif selected and busy then
            message = L("The auction house is busy. Try again in a moment.")
        elseif selected and accepted then
            message = string.format(L("Confirm cancellation • Fee %s • The deposit is lost."), U.money(fee))
        elseif selected and fee then
            about = fee > 0 and string.format(L("Cancel cost besides the deposit: %s."), U.money(fee))
                or L("Cancelling returns the item by mail and forfeits the deposit.")
        elseif selected then
            message = L("Auction data unavailable. Try Refresh.")
        end
        local loading = pending or waiting
        nothing(
            #data == 0
                    and (not available and L("Auction data unavailable. Try Refresh.") or loading and L(
                        "Waiting for the complete list"
                    ) or notice or L(bids and "No active bids" or "No active auctions"))
                or nil
        )
        bar.say(#data > 0 and (message or not current and L("No selection")) or "")
        refresh:SetEnabled(not loading)
        cancel:SetShown(not bids)
        again:SetShown(bids)
        local caption = L(accepted and "Confirm" or "Cancel auction")
        if cancel:GetText() ~= caption then
            cancel:SetText(caption)
            cancel.fitWidth()
        end
        cancel:SetEnabled(not bids and selected and fee ~= nil and T.wayShown() or false)
        if bids then
            local answer
            offered = nil
            for _, b in ipairs(chosen and F.Bids.mine() or {}) do
                answer = b.auctionID == chosen and b or answer
            end
            again:SetEnabled(answer and answer.canBid and T.wayShown() or false)
            if answer and answer.canBid and answer.next then
                offered = answer.next
                about = about .. "\n" .. string.format(L("Next bid %s"), U.tradeMoney(answer.next))
            end
        end
        more.sync()
        UI.barButtons(bar, { more }, { cancel, again })
    end
    function p.reset()
        clear()
        first = nil
        pending, waiting = nil, nil
    end
    return p
end

local builders = { buy = UI.houseBuyPage, sell = sell, mine = mine }
function UI.searchHouseItem(text)
    if not pages.buy or UI.win.view ~= "buy" then
        return false
    end
    pages.buy.findItem(text)
    return A.canBrowse()
end

-- The auctions of one item on the Buy tab, with `qty` units filled in. The Classic window keeps the
-- game's own Buy tab, which has no page of ours to open.
function UI.openHouseItem(key, qty)
    if not UI.win or not U.parseKey(key) or not A.canBrowse() then
        return false
    end
    UI.win.show("buy")
    pages.buy.openItem(key, qty)
    return true
end

function UI.housePage(key)
    for k, p in pairs(pages) do
        if k ~= key and p.frame:IsShown() then
            if p.reset then
                p.reset()
            end
            p.frame:Hide()
        end
    end
    -- Without a key the window closes. The server forgets the search, and prices do not wait for the next visit.
    if not key and pages.buy then
        pages.buy.forget()
    end
    if not builders[key] then
        return
    end
    if not pages[key] then
        pages[key] = builders[key]()
    end
    local p = pages[key]
    p.frame:Show()
    if p.open then
        p.open()
    end
    if p.search then
        p.search()
    else
        p.refresh()
    end
    return p.frame
end
F.Engine.listen("houseList", function(isBids)
    if pages.mine and UI.win.view == "mine" then
        pages.mine.arrived(isBids)
    end
end)
-- Also while another tab is open: the answer to a search is there when the player comes back.
F.Engine.listen("houseBrowse", function(rows, first, bidOnly)
    if pages.buy then
        pages.buy.browse(rows, first, bidOnly)
    end
end)
F.Engine.listen("houseBrowseFailure", function()
    if pages.buy then
        pages.buy.failed()
    end
end)
F.Engine.listen("houseItemReady", function(id, ok)
    if pages.buy then
        pages.buy.itemReady(id, ok)
    end
end)
F.Engine.listen("houseDetailReady", function()
    if pages.buy then
        pages.buy.resort = true
    end
end)
function UI.refreshHousePage()
    local p = pages[UI.win.view]
    if p and p.frame:IsShown() and UI.win.frame:IsShown() then
        p.refresh()
    end
end
