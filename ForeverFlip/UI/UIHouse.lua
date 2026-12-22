-- Auction house tabs share the addon's search queue, confirmation state and posting queue.
local UI = ForeverFlip.UI
local S = UI.shared
local F, U, L = S.F, S.U, S.L
local A, D, T = F.AH, F.Deals, F.Trade
local pages = {}
local theme, colors = UI.theme, UI.theme.rgb

-- The three tabs stand in one area under the window's header: a row of controls, a table, the chart
-- with its facts and, on Buy and Auctions, the action bar.
local WIDTH, HEIGHT = 1146.6, 658.5
local CONTROL, TABLE_HEIGHT, DETAIL, FACTS = 28.1, 392.5, 165.9, 393
local TABLE = { head = 30.3, row = 36.9, compact = 31.9 }
local LISTING = { head = 27.2, row = 31.6, compact = 27.2, bare = true }

local function at(w, x, y)
    w:SetPoint("TOPLEFT", x, -y)
    return w
end
local function label(p, x, y, w, s, font)
    local f = at(S.text(p, "GameFontHighlight"), x, y)
    f:SetSize(w, 22)
    f:SetFontObject(font or theme.tableFont())
    f:SetWordWrap(false)
    f:SetText(s or "")
    return f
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
local function field(p, w, value)
    local e = UI.fieldBox(p, w, 40)
    e:SetNumeric(false)
    e:SetText(value or "")
    return e
end
local function page()
    local p = CreateFrame("Frame", nil, UI.win.body)
    p:SetAllPoints()
    local area = at(CreateFrame("Frame", nil, p), 16.7, 15.9)
    area:SetSize(WIDTH, HEIGHT)
    return { frame = p, area = area, offset = 0 }
end
local function name(v)
    return U.linkName(v.link) or v.name or U.itemInfo(v.id) or tostring(v.id)
end
local function money(v)
    return v and U.exactMoney(v, true) or "—"
end
local function actionMessage(key)
    return L(S.MESSAGES[key] or key or "Error")
end
local function qualityColor(id, link)
    local quality = select(3, U.itemInfo(link or id))
    if not U.finite(quality) then
        quality = select(3, U.itemInfo(id))
    end
    local color = U.finite(quality) and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if color then
        return color.r, color.g, color.b
    end
    return colors.white[1], colors.white[2], colors.white[3]
end
local function timeLeft(row)
    return row.timeLeft and string.format(L("%d h"), math.ceil(row.timeLeft / 3600))
        or L(({ "Short", "Medium", "Long", "Very long" })[row.band] or "—")
end
local function showListing(self)
    if self.entry and not self.entry.version and rawget(self, "key") then
        UI.showTooltip(self, self.key, rawget(self, "link"))
    end
end
local function hideListing(self)
    if GameTooltip and GameTooltip:IsOwned(self) then
        GameTooltip:Hide()
    end
end
local function bindListing(row, entry, order, final)
    if not entry or entry.version or not entry.key then
        if rawget(row, "dealView") then
            UI.bindRowItem(row)
        end
        return
    end
    local old = rawget(row, "dealView")
    local qty, cost = order and order.qty, order and order.cost
    if
        old
        and old.listing == entry
        and old.qty == qty
        and old.cost == cost
        and old.quoted == final
        and old.style == F.db.settings.moneyStyle
    then
        return
    end
    UI.bindRowItem(row, entry.key, entry.link, nil, {
        listing = entry,
        key = entry.key,
        qty = qty,
        cost = cost,
        quoted = final,
        style = F.db.settings.moneyStyle,
    })
end

-- A table of a house page in the card `card`. `cols`: caption, width, side, and `item` for the column
-- with the icon and the name, `money` for prices. `size` gives the heights; a bare one stands in a
-- window without a card and a foot of its own. Returns the draw function, which sorts what it shows.
local PAD, ICON, NAME = 8.8, 22.8, 30.7
local function list(p, card, cols, size, click)
    p.listFrame = card
    local bare = size.bare
    local inset = bare and 0 or 1
    if not bare then
        theme.panel(card, colors.panel, colors.line)
    end
    local header = CreateFrame("Frame", nil, card)
    header:SetPoint("TOPLEFT", card, "TOPLEFT", inset, -inset)
    header:SetPoint("TOPRIGHT", card, "TOPRIGHT", -inset, -inset)
    header:SetHeight(size.head)
    if bare then
        theme.rect(header, "BACKGROUND", -7, colors.head):SetAllPoints()
    else
        theme.headBand(header, card, size.head)
    end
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
        r.stripe:SetShown(not bare and i % 2 == 0)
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
            cell:SetFontObject(
                c.money and not bare and theme.text("ForeverFlipTableMoney", 11.4, colors.white) or theme.tableFont()
            )
            cell:SetJustifyH(c[3])
            cell:SetWordWrap(false)
            r.cells[j] = cell
        end
        r:SetScript("OnClick", function(self, mouse)
            if self.entry then
                F.Engine.input()
                click(self.entry, mouse)
            end
        end)
        if p.activate then
            r:SetScript("OnDoubleClick", function(self, mouse)
                if self.entry and mouse ~= "RightButton" then
                    F.Engine.input()
                    p.activate(self.entry)
                end
            end)
        end
        rows[i] = r
    end
    local foot = not bare and UI.tableFoot(card, { grid }) or nil
    local footHeight = foot and UI.TABLE_FOOT or 0
    function grid.turn(step)
        local last = math.max(0, grid.total - grid.size)
        if step > 0 and p.offset >= last then
            p.wantNext = p.more ~= nil or nil
        else
            p.offset = math.max(0, math.min(last, p.offset + step * grid.size))
            p.refresh()
        end
        if step > 0 and p.more and p.offset >= math.max(0, p.resultCount - grid.size) then
            p.more()
        end
    end
    -- A page of the server's list may follow the last one shown here.
    grid.more = p.hasMore and function()
        return p.hasMore()
    end or nil
    card:EnableMouseWheel(true)
    card:SetScript("OnMouseWheel", function(_, d)
        p.offset = p.offset - d * 3
        p.refresh()
        if d < 0 and p.more and p.offset >= math.max(0, p.resultCount - grid.size) then
            p.more()
        end
    end)
    local thumb = bare and theme.rect(card, "OVERLAY", 1, colors.hair) or nil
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
        if not bare and height == size.row and #data > 0 and #data < 5 then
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
        -- Buy replaces the array on each search, page or changed quote.
        -- Selection, quantity edits and scrolling leave its sort keys intact.
        if p.sort and (data ~= sorted or p.sort ~= column or p.desc ~= descending) then
            table.sort(data, function(a, b)
                local leftValue, y = a.values[p.sort], b.values[p.sort]
                if leftValue == y then
                    return a.title < b.title
                end
                if p.desc then
                    return y < leftValue
                end
                return leftValue < y
            end)
            sorted, column, descending = data, p.sort, p.desc
        end
        if p.wantNext and #data > p.offset + capacity then
            p.offset = p.offset + capacity
            p.wantNext = nil
        end
        p.offset = math.max(0, math.min(p.offset, #data - capacity))
        grid.total, grid.size, grid.offset = #data, capacity, p.offset
        if type(chosen) == "function" then
            chosen = chosen(data, p.offset, capacity)
        end
        if foot then
            foot.update(grid)
        else
            thumb:SetShown(#data > capacity)
            if #data > capacity then
                local track = capacity * height - 4
                local long = math.max(16, math.floor(track * capacity / #data))
                thumb:SetSize(2.6, long)
                thumb:ClearAllPoints()
                thumb:SetPoint(
                    "TOPRIGHT",
                    header,
                    "BOTTOMRIGHT",
                    -2,
                    -2 - math.floor((track - long) * p.offset / (#data - capacity))
                )
            end
        end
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
                r.bar:SetShown(selected and not bare)
                for j, cell in ipairs(r.cells) do
                    cell:SetText(v[j])
                end
                if v.color then
                    for j, c in ipairs(cols) do
                        if c.item then
                            r.cells[j]:SetTextColor(v.color[1], v.color[2], v.color[3])
                        end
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

-- A window over the page: the rest of the auction house is dimmed and does not answer until it is
-- closed. `w.box` is the window, `w.head` its header, `w.size(height)` fits it to what it holds.
local function modal(p, width, height, close)
    local mask = CreateFrame("Frame", nil, p.frame)
    mask:SetAllPoints(UI.win.frame)
    mask:SetFrameStrata("DIALOG")
    mask:SetFrameLevel((UI.win.HEADER_LEVEL or 5000) + 100)
    mask:EnableMouse(true)
    mask:EnableMouseWheel(true)
    mask:SetScript("OnMouseWheel", function() end)
    theme.shade(mask, 0.66)
    mask:Hide()
    local box = CreateFrame("Frame", nil, mask)
    box:SetPoint("CENTER")
    box:SetSize(width, height)
    box:EnableMouse(true)
    box.headHeight = 43.9
    theme.box(box, "BACKGROUND", -8, "popup")
    local head = CreateFrame("Frame", nil, box)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(43.9)
    local rule = theme.rect(head, "ARTWORK", 0, colors.line)
    rule:SetHeight(1)
    rule:SetPoint("BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT")
    local cross = UI.closeControl(box)
    cross:ClearAllPoints()
    cross:SetParent(head)
    cross:SetSize(28.1, 28.1)
    cross:SetPoint("RIGHT", -11.4, 0)
    if rawget(cross, "ffCross") then
        theme.asset(cross.ffCross, "control-close", 18)
    end
    cross:SetScript("OnClick", function()
        F.Engine.input()
        close()
    end)
    return { frame = mask, box = box, head = head, cross = cross }
end

-- One open path at a time. A branch can narrow the same query twice, e.g.
-- Armor > Cloth > Chest, without pushing the last category out of the panel.
local function browseCategories(p, owner)
    local groups = UI.browseCategories()
    local left = dropdown(p, owner, 214)
    local main, opened, expanded, selected
    local function caption()
        local shown = p.stars and L("Favorites") or selected and selected.title or L("All items")
        owner.caption:SetText(shown)
        UI.tip(owner, nil, expanded and opened and opened.title .. " · " .. shown or shown, "ANCHOR_TOP")
    end
    -- The filters window names the main category too: `false` is every item.
    p.categories = groups
    function p.category()
        return not p.stars and main or false
    end
    function p.setCategory(group)
        main, opened, expanded, selected = group or nil, group or nil, nil, group or nil
        p.stars = false
    end
    function p.suspendCategories()
        local first, group, child, row = main, opened, expanded, selected
        main, opened, expanded, selected = nil, nil, nil, nil
        return function()
            main, opened, expanded, selected = first, group, child, row
        end
    end
    local function choose(group, child, leaf)
        local entry = leaf or child or group
        local branch = entry and entry.children and #entry.children > 0
        if entry and entry == selected and not p.stars then
            if branch then
                if child then
                    expanded = expanded ~= child and child or nil
                else
                    opened, expanded = opened ~= group and group or nil, nil
                end
                p.layoutCategories()
            else
                left:Hide()
            end
            return
        end
        main, opened, expanded, selected = group, group, child, entry
        p.beforeLookup = nil
        p.stars = false
        p.spec.class = group and group.class
        p.spec.sub = entry and entry.sub
        if not branch then
            left:Hide()
        end
        p.newSearch()
    end
    local function make(group, child, leaf)
        local node = leaf or child or group
        local b = CreateFrame("Button", nil, left)
        local x = leaf and 47 or child and 37 or group and 25 or 12
        local width = (child and 205 or 173) - x
        local words = label(b, x, 0, width, node and node.title or L("All items"))
        words:SetFontObject(theme.text("ForeverFlipPopup", 11.4, colors.white))
        local row = { button = b, caption = words, node = node }
        if group and not child then
            row.count = label(b, 173, 0, 30)
            row.count:SetJustifyH("RIGHT")
            row.count:SetFontObject(theme.text("ForeverFlipCategoryCount", 10, colors.dim))
        end
        if node and node.children and #node.children > 0 then
            row.arrow = b:CreateTexture(nil, "ARTWORK")
            row.arrow:SetSize(11, 11)
            row.arrow:SetPoint("LEFT", b, "LEFT", x - 16, 0)
            row.arrow:SetVertexColor(unpack(colors.muted))
        end
        row.mark = theme.rect(b, "BACKGROUND", 0, colors.accentSoft)
        row.mark:SetAllPoints()
        theme.rect(b, "HIGHLIGHT", 0, colors.white, 0.06):SetAllPoints()
        b:SetScript("OnClick", function()
            F.Engine.input()
            choose(group, child, leaf)
        end)
        return row
    end
    local rows, all = {}, make()
    local star = make()
    star.star = true
    star.caption:SetText(L("Favorites"))
    star.button:SetScript("OnClick", function()
        F.Engine.input()
        left:Hide()
        p.showFavorites()
    end)
    for i, group in ipairs(groups) do
        rows[i] = make(group)
    end
    function p.layoutCategories()
        caption()
        if not left:IsShown() then
            return
        end
        local totals = {}
        for _, entry in pairs(p.counted or {}) do
            local ok, class = pcall(A.browseClass, entry.id)
            if ok and U.finite(class) then
                if class == 11 then
                    class = 1
                end -- Quivers and ammo pouches belong to Containers.
                totals[class] = (totals[class] or 0) + 1
            end
        end
        for i, group in ipairs(groups) do
            rows[i].count:SetText(totals[group.class] or "")
        end
        local order = { all, star }
        local function collect(row, group)
            order[#order + 1] = row
            local node = row.node
            if not row.arrow then
                return
            end
            local show = node == opened or node == expanded
            theme.asset(row.arrow, show and "icon-chevron-down" or "icon-chevron-right")
            if show then
                if not row.children then
                    row.children = {}
                    for i, entry in ipairs(node.children) do
                        row.children[i] = group and make(group, node, entry) or make(node, entry)
                    end
                end
                for _, sub in ipairs(row.children) do
                    collect(sub, group or node)
                end
            end
        end
        for _, row in ipairs(rows) do
            collect(row)
        end
        local step = math.min(24, 600 / #order)
        for _, row in ipairs(p.visibleCategories or {}) do
            row.button:Hide()
        end
        p.visibleCategories = order
        for i, row in ipairs(order) do
            row.button:ClearAllPoints()
            at(row.button, 3, 3 + (i - 1) * step)
            row.button:SetSize(208, step)
            row.button:Show()
            row.caption:SetHeight(step)
            row.mark:SetShown(row.star and p.stars or not row.star and not p.stars and row.node == selected)
            if row.count then
                row.count:SetHeight(step)
            end
        end
        left:SetHeight(#order * step + 6)
    end
    left.opened = p.layoutCategories
    function p.updateCounts(data)
        p.counted = data
        p.layoutCategories()
    end
end

-- Build once. Edits stay in the window until Apply, so closing it cannot
-- leave the visible rows out of sync with the next server query.
local function browseFilters(p, filter)
    local w
    w = modal(p, 361.7, 400, function()
        w.frame:Hide()
    end)
    local box = w.box
    line(w.head, 17.6, 22, theme.strong("ForeverFlipWindowName", 14, colors.white), L("Filters"))
    local SIDE, STEP = 15.8, 38.6
    local quiet = theme.text("ForeverFlipFilterName", 11.4, colors.muted)
    local y = 73.8
    local function number(limit, right, tip)
        local e = field(box, 75.5)
        e:SetNumeric(true)
        e:SetMaxLetters(limit)
        e:SetJustifyH("LEFT")
        e:SetPoint("RIGHT", box, "TOPRIGHT", -SIDE - (right or 0), -y)
        local ghost = S.text(e, "GameFontHighlightSmall")
        ghost:SetFontObject(theme.text("ForeverFlipFilterAny", 11.4, colors.dim))
        ghost:SetPoint("LEFT", 8, theme.TEXT_LIFT)
        ghost:SetText(L("Any"))
        e:SetScript("OnTextChanged", function(self)
            ghost:SetShown((self:GetText() or "") == "")
            if self.typed then
                self:typed()
            end
        end)
        e.typed = false
        if tip then
            UI.tip(e, nil, tip, "ANCHOR_TOP")
        end
        return e
    end
    local function row(caption)
        line(box, SIDE, y, quiet, L(caption))
    end
    local function option(title, width, tint)
        local b = CreateFrame("CheckButton", nil, box)
        b:SetSize(width, 22)
        local square = CreateFrame("Frame", nil, b)
        square:SetSize(14, 14)
        local fill = theme.surface(square, colors.panel2, colors.hair)
        local tick = square:CreateTexture(nil, "OVERLAY")
        tick:SetSize(11, 11)
        tick:SetPoint("CENTER")
        theme.asset(tick, "icon-check")
        if title then
            square:SetPoint("LEFT")
            local words = S.text(b, "GameFontHighlightSmall")
            words:SetFontObject(theme.text("ForeverFlipFilterChoice", 11.4, colors.white))
            words:SetPoint("LEFT", 20, theme.TEXT_LIFT)
            words:SetText(L(title))
            words:SetTextColor(unpack(tint))
        else
            square:SetPoint("CENTER")
        end
        theme.rect(b, "HIGHLIGHT", 0, colors.white, 0.05):SetAllPoints()
        function b:set(on)
            self:SetChecked(on)
            local tone = on and colors.blueA or colors.panel2
            fill:SetColorTexture(tone[1], tone[2], tone[3], 1)
            tick:SetShown(on)
        end
        b:SetScript("OnClick", function(self)
            self:set(self:GetChecked() and true or false)
            if self.changed then
                self.changed()
            end
        end)
        return b
    end
    local function switch(caption)
        row(caption)
        local b = option(nil, 75.5)
        b:SetPoint("RIGHT", box, "TOPRIGHT", -SIDE, -y)
        y = y + 25.9
        return b
    end
    row("Category")
    local category, picked = selector(box, 138.7), nil
    category:SetPoint("RIGHT", box, "TOPRIGHT", -SIDE, -y)
    local function showCategory(group)
        picked = group or false
        category.caption:SetText(group and group.title or L("All items"))
    end
    category:SetScript("OnClick", function(self)
        F.Engine.input()
        local items = { { L("All items"), false } }
        for i, group in ipairs(p.categories) do
            items[i + 1] = { group.title, group }
        end
        UI.popupList(self, items, picked, showCategory)
    end)
    y = y + STEP
    row("Maximum price in gold")
    local ceiling = number(12)
    ceiling:SetNumeric(false)
    y = y + STEP
    row("Minimum available")
    local minimum = number(9)
    y = y + STEP
    row("Level Range")
    local low, high = number(3, 84.3, "Minimum level"), number(3, 0, "Maximum level")
    y = y + STEP
    row("Minimum quality")
    local quality = number(1)
    y = y + 31.6
    local choices, syncing = {}, false
    local names = { "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary" }
    local tints = {
        { 0.62, 0.62, 0.62 },
        { 1, 1, 1 },
        { 0.12, 1, 0 },
        { 0.26, 0.6, 1 },
        { 0.75, 0.45, 1 },
        { 1, 0.5, 0 },
    }
    for i, title in ipairs(names) do
        choices[i] = option(title, 108, tints[i])
        choices[i]:SetPoint("LEFT", box, "TOPLEFT", SIDE + ((i - 1) % 3) * 110.7, -y - math.floor((i - 1) / 3) * 24)
    end
    y = y + 57
    local held = switch("Only items in bags")
    local usable = switch("Usable Only")
    local uncollected = switch("Uncollected Only")
    local warning = S.text(box, "GameFontHighlightSmall")
    warning:SetFontObject(theme.text("ForeverFlipFilterWarning", 11.4, colors.red))
    warning:SetPoint("LEFT", box, "TOPLEFT", SIDE, -y)
    warning:SetPoint("RIGHT", box, "TOPRIGHT", -SIDE, -y)
    warning:SetJustifyH("LEFT")
    warning:SetWordWrap(false)
    local function warn(message)
        warning:SetText(message or "")
        box:SetHeight(y + (message and 14 or -8) + 48.3)
    end
    warn()
    -- The original numeric shortcut selects a contiguous range. A custom
    -- selection (e.g. Common and Epic) clears that shortcut, not the checks.
    local function syncQuality()
        local floor, gap = nil, false
        for i, choice in ipairs(choices) do
            if choice:GetChecked() then
                floor = floor or i - 1
            elseif floor then
                gap = true
            end
        end
        syncing = true
        quality:SetText(not gap and floor and floor > 0 and tostring(floor) or "")
        syncing = false
    end
    for _, choice in ipairs(choices) do
        choice.changed = syncQuality
    end
    function quality:typed()
        if syncing then
            return
        end
        local floor = tonumber(self:GetText()) or 0
        if floor > 5 then
            self:SetText("5")
            return
        end
        for i, choice in ipairs(choices) do
            choice:set(i - 1 >= floor)
        end
    end
    local function showValues()
        local spec = p.spec
        showCategory(p.category())
        low:SetText(tostring(spec.minLevel or ""))
        high:SetText(tostring(spec.maxLevel or ""))
        minimum:SetText(tostring(p.minimum or ""))
        ceiling:SetText(p.ceiling and U.plainMoney(p.ceiling) or "")
        held:set(p.held or false)
        uncollected:set(spec.uncollected or false)
        usable:set(spec.usable or false)
        for i, choice in ipairs(choices) do
            choice:set(not spec.rarities or spec.rarities[i - 1] or false)
        end
        syncQuality()
    end
    filter:SetScript("OnClick", function()
        F.Engine.input()
        warn()
        showValues()
        UI.common.showWindow(w.frame)
    end)
    function p.filtered()
        local spec = p.spec
        return (
            spec.minLevel
            or spec.maxLevel
            or p.minimum
            or p.ceiling
            or p.held
            or spec.rarities
            or spec.usable
            or spec.uncollected
        )
                and true
            or false
    end
    function p.updateFilterIndicator()
        theme.variant(filter, p.filtered() and "option-on" or nil, true)
    end
    local function apply(reset)
        local moved = not reset and picked ~= p.category()
        local spec = { class = p.spec.class, sub = p.spec.sub }
        if moved then
            spec.class, spec.sub = picked and picked.class or nil, picked and picked.sub or nil
        end
        if not reset then
            local function bound(edit)
                local n = tonumber(edit:GetText())
                if n and n > 0 then
                    return math.floor(n)
                end
            end
            spec.minLevel, spec.maxLevel = bound(low), bound(high)
            if spec.minLevel and spec.maxLevel and spec.minLevel > spec.maxLevel then
                warn(L("Minimum level exceeds maximum level"))
                return
            end
            spec.usable, spec.uncollected = usable:GetChecked(), uncollected:GetChecked()
            local selected, count = {}, 0
            for i, choice in ipairs(choices) do
                if choice:GetChecked() then
                    selected[i - 1], count = true, count + 1
                end
            end
            if count == 0 then
                warn(L("Choose at least one rarity"))
                return
            end
            local typed, most = ceiling:GetText() or "", nil
            if typed:match("%S") then
                -- A bare number is gold, as the row says.
                most = tonumber(typed) and math.floor(tonumber(typed) * 10000 + 0.5) or U.parseMoney(typed, true)
                if not U.finite(most) or most <= 0 then
                    warn(L("Enter a price in gold."))
                    return
                end
            end
            if count < #choices then
                spec.rarities = selected
            end
            p.minimum, p.ceiling, p.held = bound(minimum), most, held:GetChecked() or nil
        else
            p.minimum, p.ceiling, p.held = nil, nil, nil
        end
        if moved then
            p.setCategory(picked)
        end
        p.spec, p.beforeLookup = spec, nil
        p.updateFilterIndicator()
        w.frame:Hide()
        p.newSearch()
    end
    p.applyFilters = apply
    button(box, "Reset", CONTROL, function()
        apply(true)
    end):SetPoint("BOTTOMLEFT", SIDE, 15.8)
    local submit = button(box, "Apply filters", CONTROL, function()
        apply(false)
    end)
    theme.variant(submit, "primary", true)
    submit:SetPoint("BOTTOMRIGHT", -SIDE, 15.8)
    local edits = { ceiling, minimum, low, high, quality }
    for _, edit in ipairs(edits) do
        edit:SetScript("OnEnterPressed", function()
            apply(false)
        end)
        edit:SetScript("OnEscapePressed", function()
            w.frame:Hide()
        end)
    end
    w.frame:SetScript("OnHide", function()
        for _, edit in ipairs(edits) do
            edit:ClearFocus()
        end
    end)
    return w.frame
end

local function listingRows(key, rows, atTime, scope, link)
    local result, total, byID = {}, 0, {}
    if key:sub(1, 2) == "c:" then
        local cost = 0
        for _, row in ipairs(rows) do
            local level = result[#result]
            if not level or level.price ~= row.unit then
                level = { key = key, link = link, price = row.unit, count = 0, title = tostring(row.unit) }
                result[#result + 1] = level
            end
            total, cost = total + row.qty, cost + row.qty * row.unit
            level.count = level.count + row.qty
            level.through = total
            level[1], level[2], level[3], level[4] = money(row.unit), level.count, total, money(cost)
            level.values = { row.unit, level.count, total, cost }
        end
    else
        local function add(lot, unit)
            local id = lot.auctionID
            if not U.finite(id) or id <= 0 or byID[id] then
                return
            end
            local quantity = lot.available or lot.qty or 1
            local entry =
                { key = key, link = lot.link or link, lot = lot, title = tostring(id), count = quantity, price = unit }
            byID[id] = entry
            result[#result + 1] = entry
            total = total + quantity
        end
        for _, lot in ipairs(rows) do
            add(lot, lot.unit)
        end
        for _, bid in ipairs(F.Bids.rows(key) or {}) do
            if not bid.buyout then
                add(bid)
            end
            local entry = byID[bid.auctionID]
            if entry and entry.price == bid.buyout then
                bid.at, bid.scope = atTime, scope
                entry.bid = bid
            end
        end
        for _, entry in ipairs(result) do
            local lot, bid = entry.lot, entry.bid
            local band = lot.band or bid and bid.band
            entry[1], entry[2], entry[3] = money(bid and bid.current), money(entry.price), entry.count
            entry[4], entry[5] = lot.owner or "—", timeLeft({ band = band })
            entry.values =
                { bid and bid.current or math.huge, entry.price or math.huge, entry.count, lot.owner or "", band or 0 }
        end
        table.sort(result, function(a, b)
            if a.values[2] == b.values[2] then
                return a.lot.auctionID < b.lot.auctionID
            end
            return a.values[2] < b.values[2]
        end)
    end
    return result, total
end

local function listingMessage(why)
    if why == "ignored" then
        return L("The item or its seller is on your ignore list.")
    elseif why == "unavailable" then
        return L("Too few units available. Change the quantity or search again.")
    elseif why == "search_failed" then
        return L("Incomplete results. Press Refresh to try again.")
    end
    return actionMessage(why)
end

-- The listings of one item in a window over the page: a commodity by price, any other item lot by
-- lot with its bids.
local COMMODITY = {
    { "Price each", 161.3, "LEFT" },
    { "Quantity", 136.3, "LEFT" },
    { "Up to", 98.7, "LEFT" },
    { "Running total", 198.9, "LEFT" },
}
local LOTS = {
    { "Current bid", 132.2, "LEFT" },
    { "Buyout Price", 141.7, "LEFT" },
    { "Available", 113.1, "LEFT" },
    { "Seller", 95, "LEFT" },
    { "Time left", 113.2, "LEFT" },
}
local LONGEST = 12
local function buyListings(p, fav, close)
    local w = modal(p, 597, 248.5, close)
    local box, head = w.box, w.head
    local view = { frame = w.frame, resultCount = 0 }
    local icon = head:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("LEFT", 17.5, 0)
    icon:SetSize(24.6, 24.6)
    theme.itemRim(head, icon)
    local title = S.text(head, "GameFontHighlight")
    title:SetFontObject(theme.strong("ForeverFlipLotName", 12.3, colors.white))
    title:SetPoint("LEFT", 50, theme.TEXT_LIFT)
    title:SetWordWrap(false)
    local count = S.text(head, "GameFontHighlightSmall")
    count:SetFontObject(theme.text("ForeverFlipLotCount", 10.5, colors.muted))
    count:SetPoint("LEFT", title, "RIGHT", 10, 0)
    local selected, entries, rows, picked, ready, sent, status, bidConfirm, bidUntil
    local commodity, atTime, scope, draw
    entries = {}
    local refresh = glyphButton(head, "icon-refresh-cw", 14, function()
        view.open(selected, true)
    end)
    refresh:SetPoint("RIGHT", w.cross, "LEFT", -4, 0)
    UI.tip(refresh, "Refresh", nil, "ANCHOR_TOP")
    local star = glyphButton(head, "favorite", 14, function()
        if selected.favorite then
            fav[selected.favorite], selected.favorite = nil, nil
        else
            fav[selected.key], selected.favorite = true, selected.key
        end
        view.favoriteChanged = true
        view.refresh()
    end)
    star:SetPoint("RIGHT", refresh, "LEFT", -2, 0)
    UI.tip(star, "Favorites", nil, "ANCHOR_TOP")

    local tables = {}
    local function release()
        if ready and T.op and T.op.browseOrder == ready.browseOrder then
            T.cancel()
        end
        if D.browseOffer == ready then
            D.browseOffer = nil
        end
        ready, sent, status, bidConfirm, bidUntil = nil, nil, nil, nil, nil
    end
    local footer = CreateFrame("Frame", nil, box)
    footer:SetPoint("BOTTOMLEFT", 1, 1)
    footer:SetPoint("BOTTOMRIGHT", -1, 1)
    footer:SetHeight(49.2)
    local feedback = S.text(footer, "GameFontHighlightSmall")
    feedback:SetFontObject(theme.text("ForeverFlipLotNote", 11.4, colors.amber))
    feedback:SetPoint("LEFT", footer, "TOPLEFT", 14, 5)
    feedback:SetPoint("RIGHT", footer, "TOPRIGHT", -14, 5)
    feedback:SetJustifyH("LEFT")
    feedback:SetWordWrap(false)
    local form, bidForm = CreateFrame("Frame", nil, footer), CreateFrame("Frame", nil, footer)
    form:SetAllPoints()
    bidForm:SetAllPoints()
    local function caption(parent, key)
        local text = S.text(parent, "GameFontHighlight")
        text:SetFontObject(theme.tableFont())
        text:SetText(L(key))
        text:SetPoint("LEFT", 14, theme.TEXT_LIFT)
        return text
    end
    local qty = field(form, 70.2, "1")
    qty:SetJustifyH("LEFT")
    qty:SetPoint("LEFT", caption(form, "Quantity"), "RIGHT", 7.9, -theme.TEXT_LIFT)
    qty:SetNumeric(true)
    qty:SetMaxLetters(9)
    local bidInput = field(bidForm, 105.4)
    bidInput:SetPoint("LEFT", caption(bidForm, "Bid"), "RIGHT", 7.9, -theme.TEXT_LIFT)
    bidInput:SetMaxLetters(23)
    local empty = S.text(box, "GameFontHighlight")
    empty:SetPoint("LEFT", 40, 0)
    empty:SetPoint("RIGHT", -40, 0)
    empty:SetJustifyH("CENTER")
    empty:SetWordWrap(true)
    empty:SetFontObject(theme.text("ForeverFlipHouseEmpty", 12.3, colors.soft))
    local function bidValue()
        local value = bidInput:GetText() or ""
        return U.parseMoney(value, true)
    end
    local function stale()
        return not atTime
            or scope ~= F.Engine.scope()
            or F.Engine.clock() - atTime > D.FRESH
            or not commodity and not A.searchedLast(selected.id)
    end
    local function reprice()
        release()
        if not rows or stale() then
            return
        end
        local n = commodity and tonumber(qty:GetText()) or 1
        if commodity then
            picked = nil
            if not n or n < 1 or n % 1 ~= 0 or n > view.available then
                status = string.format(L("Enter a quantity from 1 to %d."), view.available)
                return
            end
            for _, level in ipairs(entries) do
                if n <= level.through and n > level.through - level.count then
                    picked = level
                    break
                end
            end
        elseif not picked or not picked.price then
            return
        end
        local request = {
            key = selected.key,
            qty = n,
            scope = scope,
            link = selected.link,
            auctionID = not commodity and picked.lot.auctionID or nil,
        }
        local deal, why = D.browsePrice(request, rows, true)
        if deal then
            deal.verified = atTime
            ready, D.browseOffer = deal, deal
        else
            status = listingMessage(why)
        end
    end
    local function selectLot(entry, mouse)
        if not rows or T.op and T.op.state == "awaiting" or mouse == "RightButton" then
            return
        end
        if commodity then
            qty:SetText(tostring(entry.through))
        else
            picked = entry
            bidInput:SetText(entry.bid and U.tradeMoney(entry.bid.bid) or "")
            reprice()
            view.refresh()
        end
    end
    local function showTable(kind)
        local grid = tables[kind]
        if not grid then
            local card = CreateFrame("Frame", nil, box)
            card:SetPoint("TOPLEFT", 1, -44.9)
            card:SetPoint("TOPRIGHT", -1, -44.9)
            grid = { frame = view.frame, resultCount = 0, card = card }
            function grid.refresh()
                view.refresh()
            end
            grid.draw = list(grid, card, kind == "commodity" and COMMODITY or LOTS, LISTING, selectLot)
            tables[kind] = grid
        end
        for groupName, other in pairs(tables) do
            other.card:SetShown(kind == groupName)
        end
        grid.sort, grid.offset, grid.desc = kind == "commodity" and 1 or 2, 0, false
        view.table = grid
        return grid.draw
    end
    -- The window is as long as its lots need, up to a dozen, with a line more for a message.
    local shape
    local function fit(message)
        local row = F.db.settings.compactRows and LISTING.compact or LISTING.row
        local shown = #entries == 0 and 4 or math.min(LONGEST, #entries)
        local long = LISTING.head + shown * row
        local extra = message and 20 or 0
        if shape ~= long + extra then
            shape = long + extra
            view.table.card:SetHeight(long)
            footer:SetPoint("BOTTOMLEFT", 1, 1)
            box:SetHeight(44.9 + long + extra + 50.2)
            empty:SetPoint("LEFT", box, "TOPLEFT", 40, -44.9 - LISTING.head - shown * row / 2)
            empty:SetPoint("RIGHT", box, "TOPRIGHT", -40, -44.9 - LISTING.head - shown * row / 2)
        end
    end
    local bidButton = button(bidForm, "Bid", CONTROL, function()
        local value = bidValue()
        if not picked or not picked.bid or stale() or not F.Bids.canBid(selected.key, picked.bid, value) then
            bidConfirm = nil
            view.refresh()
            return
        end
        if bidConfirm ~= value or not bidUntil or F.Engine.clock() > bidUntil then
            bidConfirm, bidUntil = value, F.Engine.clock() + 10
        else
            local ok, why = F.Bids.placeListing(selected.key, picked.bid, value)
            bidConfirm = nil
            if ok then
                release()
                rows, picked, entries, atTime = nil, nil, {}, nil
                status = actionMessage("bid_placed")
            else
                status = listingMessage(why)
            end
        end
        view.refresh()
    end)
    bidButton:SetPoint("LEFT", bidInput, "RIGHT", 7.9, 0)
    local action = button(footer, "Buy", CONTROL, function()
        local deal = selected and D.forPurchase(selected.key, "browse")
        local n = commodity and tonumber(qty:GetText()) or 1
        if
            deal
            and deal == ready
            and n == deal.qty
            and not stale()
            and (T.matchesQuote(deal.key, "browse") or T.buyShown(deal))
        then
            bidConfirm = nil
            UI.buyDeal(deal.key, "browse")
            if T.op and T.op.browseOrder == ready.browseOrder then
                sent = T.op
            else
                status = actionMessage(F.Engine.message or "error")
            end
        end
        view.refresh()
    end)
    theme.variant(action, "primary", true)
    action:SetPoint("RIGHT", -14, 0)
    local back = button(footer, "Back", CONTROL, close)
    back:SetPoint("RIGHT", action, "LEFT", -8.8, 0)
    local about
    for _, b in ipairs({ action, bidButton }) do
        UI.barHover(b, function()
            return about
        end)
    end
    local function name(b, words)
        if b:GetText() ~= words then
            b:SetText(words)
            b.fitWidth()
        end
    end
    function view.refresh()
        if not selected then
            return
        end
        local op = T.op
        if sent and op ~= sent then
            local notice = sent.result or F.Engine.message
            release()
            status = notice and actionMessage(notice) or L("Refresh to see current listings.")
            rows, picked, entries, atTime = nil, nil, {}, nil
        elseif rows and stale() and not (sent and sent.state == "awaiting") then
            release()
            status = L("Refresh to see current listings.")
            rows, picked, entries, atTime = nil, nil, {}, nil
            op = T.op
        end
        star.tint = selected.favorite and colors.amber or colors.muted
        star.paint(false)
        count:SetText(rows and string.format(L("%d available"), view.available) or "")
        empty:SetShown(#entries == 0)
        empty:SetText(view.pending and L("Loading auctions…") or status or L("No auctions found."))
        refresh:SetEnabled(not view.pending and not op and A.isOpen() or false)
        refresh.paint(false)
        form:SetShown(commodity)
        bidForm:SetShown(not commodity)
        local valid = ready and ready == D.forPurchase(selected.key, "browse")
        local other = op and op ~= sent
        local busy = op and op.state == "awaiting"
        local quoted = valid and sent and op == sent and op.state == "quoted"
        local cost = quoted and op.cost or valid and ready.cost
        local words, enabled = L("Buy"), false
        local message = status
        about = nil
        if valid and not other then
            if busy then
                words, message = L("Buying…"), L("Waiting for purchase confirmation.")
            elseif commodity then
                words, enabled = UI.buyState(ready)
                if quoted then
                    enabled = enabled and not T.confirmTooSoon()
                end
            else
                enabled = T.buyShown(ready)
            end
        end
        if cost and not quoted and not busy and enabled then
            words = string.format(L("Buy for %s"), U.exactMoney(cost, true))
        end
        if commodity then
            local n = valid and ready.qty
            qty:SetEnabled(not busy and not other and rows and view.available > 0 or false)
            if quoted then
                message = UI.quoteText(op)
            elseif valid and not message then
                about =
                    string.format(L("Cheapest units first. Highest price per item %s."), U.tradeMoney(ready.maxUnit))
            end
            if cost and n and n > 1 then
                local each = (cost % n ~= 0 and "~" or "") .. money(cost / n)
                about = (about and about .. "\n" or "") .. L("Avg each") .. " " .. each
            end
        else
            local bid = picked and picked.bid
            local value = bid and bidValue()
            local canBid, why = F.Bids.canBid(selected.key, bid, value)
            bidInput:SetEnabled(bid and not op or false)
            if not canBid or not bidUntil or F.Engine.clock() > bidUntil or op then
                bidConfirm = nil
            end
            bidButton:SetEnabled(canBid and T.wayShown() or false)
            name(bidButton, bidConfirm and L("Confirm bid") or L("Bid"))
            if bidConfirm then
                message = string.format(L("Place a bid of %s for one item?"), U.tradeMoney(bidConfirm))
            elseif bid and not canBid and not message then
                message = why == "values" and L("Bid at least the next bid and stay below the buyout.")
                    or listingMessage(why)
            elseif picked then
                about = bid and string.format(L("Next bid %s"), U.tradeMoney(bid.bid)) .. "\n" or ""
                about = about .. L("Each bid or buyout is for one auction.")
                if not bid then
                    about = L("Buyout only") .. "\n" .. about
                end
            end
        end
        message = #entries > 0 and message or nil
        fit(message)
        draw(entries, picked, quoted and op or valid and ready, quoted)
        name(action, words)
        action:SetEnabled(enabled and not other and not A.restricted() or false)
        feedback:SetText(message or "")
    end
    function view.close()
        release()
        selected, rows, picked, entries, atTime, view.pending = nil, nil, nil, {}, nil, nil
        view.frame:Hide()
    end
    function view.open(item, refreshing)
        if not item then
            return
        end
        release()
        selected, rows, picked, entries, atTime = item, nil, nil, {}, nil
        scope = F.Engine.scope()
        commodity = item.key:sub(1, 2) == "c:"
        UI.common.showWindow(view.frame)
        draw = showTable(commodity and "commodity" or "item")
        shape = nil
        if not refreshing then
            qty:SetText("1")
        end
        bidInput:SetText("")
        icon:SetTexture(S.icon(item.id))
        title:SetText(item.title)
        title:SetTextColor(qualityColor(item.id, item.link))
        local ticket = {}
        view.pending = ticket
        local function receive(key, answer, complete)
            if view.pending ~= ticket or selected ~= item or key ~= item.key then
                return
            end
            view.pending = nil
            if not complete or not answer or scope ~= F.Engine.scope() then
                status = listingMessage("search_failed")
            else
                atTime = F.Engine.clock()
                entries, view.available = listingRows(key, answer, atTime, scope, selected.link)
                rows = answer
                if #entries > 0 then
                    if commodity then
                        reprice()
                    else
                        selectLot(entries[1])
                    end
                end
            end
            view.refresh()
        end
        if not D.enqueue(item.key, receive, nil, nil, true, nil, true) then
            receive(item.key)
        else
            view.refresh()
        end
    end
    qty:SetScript("OnTextChanged", function()
        if selected and commodity and rows and not (sent and sent.state == "awaiting") then
            reprice()
            view.refresh()
        end
    end)
    bidInput:SetScript("OnTextChanged", function()
        bidConfirm = nil
        if selected and not commodity and rows then
            view.refresh()
        end
    end)
    function view.quantity()
        return commodity and tonumber(qty:GetText()) or 1
    end
    return view
end

local function browseReplies(p, currentQuery, expired, clear)
    local function collect(groups, key, id, link, title, unit, count, version)
        local g = groups[key]
        if not g then
            -- A previous scan can supply the original case and link for a
            -- learned ending. Its prices and quantities stay out of this page.
            local last = F.Scan.last
            local known = not link and last and last.scope == F.Engine.scope() and last.groups and last.groups[key]
            if known and U.linkName(known.link) then
                link = known.link
            end
            g = { id = id, link = link, name = title, version = version, rows = {} }
            groups[key] = g
        end
        g.rows[#g.rows + 1] = { unit = unit, qty = count }
    end
    local function receive(live, row)
        if not A.matchesBrowse(row.id, p.spec, true, row.itemKey) then
            return
        end
        local key, link, title = A.browseIdentity(row)
        if key then
            collect(live.groups, key, row.id, link, title, row.minPrice, row.qty)
        elseif title and row.itemKey then
            local k = row.itemKey
            local index = "version:" .. row.id .. ":" .. (k.itemLevel or 0) .. ":" .. (k.itemSuffix or 0)
            collect(live.groups, index, row.id, nil, title, row.minPrice, row.qty, k)
        else
            if not next(live.waiting) then
                live.waitingAt = F.Engine.clock()
            end
            local rows = live.waiting[row.id] or {}
            live.waiting[row.id] = rows
            rows[#rows + 1] = row
        end
    end
    function p.itemReady(id, ok)
        local live = p.live
        local waiting = live and live.waiting[id]
        if not waiting or not currentQuery(live) then
            return
        end
        live.waiting[id] = nil
        if ok then
            for _, row in ipairs(waiting) do
                receive(live, row)
            end
        else
            live.unavailable = true
        end
        -- Coalesce item loads until the next regular refresh.
        live.redraw = true
    end
    function p.inspect(v)
        local live = p.live
        if not currentQuery(live) or p.inspecting or T.op then
            return
        end
        clear()
        p.inspecting, p.failure = v, nil
        local function inspected(_, rows, complete)
            if p.inspecting ~= v then
                return
            end
            p.inspecting = nil
            if live ~= p.live or not currentQuery(live) then
                return
            end
            local found = false
            if complete and rows then
                local ok, bids = pcall(A.bidRows, { id = v.id, kind = "item" }, v.version)
                for _, bid in ipairs(ok and bids or {}) do
                    if not bid.buyout then
                        rows[#rows + 1] = { link = bid.link, qty = bid.qty, unit = 0 }
                    end
                end
            end
            for _, lot in ipairs(complete and rows or {}) do
                local title = U.linkName(lot.link)
                if
                    title
                    and title ~= ""
                    and tonumber(lot.link:match("|Hitem:(%d+)")) == v.id
                    and A.matchesVariant(lot.link, p.spec)
                then
                    local key = A.keyFor(v.id, lot.link)
                    if key then
                        collect(live.groups, key, v.id, lot.link, title, lot.unit, lot.qty)
                        found = true
                    end
                end
            end
            if found then
                live.groups[v.key] = nil
                p.search(false, true, true)
            else
                p.failure = L("No available variants. Try searching again.")
                p.refresh()
            end
        end
        if not D.inspectVersion(v.version, inspected, p.spec) then
            inspected()
        end
        p.refresh()
    end
    -- UPDATED has no request ID. When two name queries overlap, leave the
    -- current request open if every identifiable result belongs exclusively
    -- to the displaced query. Preserve server matching for unknown names.
    local function displaced(r, rows)
        if A.displacedBrowse(rows, r.replacedSpec, p.spec) then
            return true
        end
        if not r.replaced or r.text == "" or #rows == 0 then
            return false
        end
        local before, now = U.fold(r.replaced), U.fold(r.text)
        if before == now then
            return false
        end
        for _, row in ipairs(rows) do
            local key, _, title = A.browseIdentity(row)
            if not key then
                return false
            end
            local value = U.fold(title or U.itemInfo(row.id))
            if value == "" or value:find(now, 1, true) or not value:find(before, 1, true) then
                return false
            end
        end
        return true
    end
    -- Keep browse results separate from the scan. A purchase always checks
    -- the exact item and quantity again through the trade module.
    function p.browse(rows, first, bidOnly)
        local r = p.request
        if not currentQuery(r) or r.queued then
            return
        end
        if expired(r) then
            p.failed()
            return
        end
        if first then
            if displaced(r, rows) then
                return
            end
            p.sent, r.replaced, r.replacedSpec, r.unavailable = nil, nil, nil, nil
            r.groups, r.waiting, p.inspecting = {}, {}, nil
            p.live = r
        end
        if not p.live then
            return
        end
        -- A complete UPDATED page must grow. An empty ADDED event is not
        -- progress either. Avoid issuing an unbounded chain on a stuck page.
        local added = #rows + (bidOnly and #bidOnly or 0)
        local received = first and added or (r.received or 0) + added
        local stalled = r.received and received <= r.received and r.at
        r.at, r.wantMore, r.received = nil, nil, received
        for _, row in ipairs(rows) do
            receive(r, row)
        end
        for _, row in ipairs(bidOnly or {}) do
            if A.kindOf(row.id) ~= "commodity" then
                A.rememberKey(row.itemKey)
                receive(r, row)
            end
        end
        if A.browseFull() then
            p.request = nil
        elseif stalled then
            p.request = nil
            p.failure = L("The auction house is busy. Try again in a moment.")
        end
        p.search(false, not first, true)
    end
end

local function buy()
    local p = page()
    local area = p.area
    p.spec = {}
    local saved = F.db.settings
    saved.favorites = saved.favorites or {}
    local fav = saved.favorites
    local q = field(area, 228.3)
    q:SetPoint("TOPLEFT")
    q:SetJustifyH("LEFT")
    q:SetTextInsets(8.8, 8, 0, 0)
    q:SetFontObject(theme.text("ForeverFlipSelect", 11.4, colors.white))
    theme.searchControl(q, "query")
    local ghost = S.text(q, "GameFontHighlightSmall")
    ghost:SetFontObject(theme.text("ForeverFlipSearchHint", 11.4, colors.muted))
    ghost:SetPoint("LEFT", 8.8, theme.TEXT_LIFT)
    ghost:SetText(L("Search items"))
    q.ghost = ghost
    q:SetScript("OnTextChanged", function(self)
        local field = rawget(self, "ffField") -- none under ElvUI or EllesmereUI
        ghost:SetShown((self:GetText() or "") == "" and not (field and field.typing))
        p.request = nil
    end)
    local category = selector(area, 138.7)
    category:SetPoint("LEFT", q, "RIGHT", 10.5, 0)
    local filter = button(area, "Filters", CONTROL, function() end)
    theme.buttonIcon(filter, "filter")
    filter.labelPad = 43.8
    filter.fitWidth()
    filter:SetPoint("LEFT", category, "RIGHT", 10.5, 0)
    local search = button(area, "Search", CONTROL, function()
        p.stars = false
        p.newSearch()
    end)
    theme.variant(search, "primary", true)
    search:SetPoint("LEFT", filter, "RIGHT", 10.5, 0)
    browseCategories(p, category)
    local info = S.text(area, "GameFontHighlight")
    info:SetFontObject(theme.text("ForeverFlipBrowseStatus", 11.4, colors.soft))
    info:SetPoint("RIGHT", area, "TOPRIGHT", 0, -CONTROL / 2 + theme.TEXT_LIFT)
    info:SetPoint("LEFT", search, "RIGHT", 16, theme.TEXT_LIFT)
    info:SetJustifyH("RIGHT")
    info:SetWordWrap(false)
    local linking = IsShiftKeyDown and (ChatFrameUtil and ChatFrameUtil.InsertLink or ChatEdit_InsertLink)
    local data, chosen, detail = {}, nil, nil
    local current, clicked
    p.stars = next(fav) ~= nil
    local function clear()
        p.inspecting = nil
        if detail then
            detail.close()
            detail.favoriteChanged = nil
        end
        chosen = nil
    end
    local function open(v)
        if not v then
            return
        end
        if v.version then
            p.inspect(v)
            return
        end
        clear()
        chosen = v
        if not detail then
            detail = buyListings(p, fav, function()
                local changed = detail.favoriteChanged
                clear()
                if changed then
                    p.search(false, true, true)
                else
                    p.refresh()
                end
            end)
        end
        detail.open(v)
        p.refresh()
    end
    p.activate = open
    local card = at(CreateFrame("Frame", nil, area), 0, 38.6)
    card:SetSize(WIDTH, TABLE_HEIGHT)
    function p.hasMore()
        local r = p.request
        return r and r == p.live and not r.at and not A.browseFull() or false
    end
    local draw = list(
        p,
        card,
        {
            { "Price", 251, "LEFT", money = true },
            { "Name", 625, "LEFT", item = true },
            { "Available", 268.6, "RIGHT" },
        },
        TABLE,
        function(v, b)
            if linking and IsShiftKeyDown() and not v.version then
                local link = v.link or select(2, U.itemInfo(v.id))
                if v.key:sub(1, 2) == "g:" and U.key("gear", v.id, U.linkName(link)) ~= v.key then
                    return
                end
                if link and F.Compat.insertLink(link) then
                    return
                end
            end
            if b == "RightButton" then
                if v.version then
                    return
                end
                if v.favorite then
                    fav[v.favorite] = nil
                else
                    fav[v.key] = true
                end
                p.search()
                return
            end
            clicked = v.key
            p.refresh()
        end
    )
    p.sort = 1
    local nothing = emptyState(card, "Clear filters", function()
        p.clearSearch()
    end)
    p.insight = UI.buildInsight(area, UI.PAGE_FOOT + 10.6, { height = DETAIL, card = FACTS })
    local bar = UI.actionBar(area)
    local view = button(bar, "View listings", UI.PAGE_ROW, function()
        open(current)
    end)
    UI.barButton(view, true)
    local reset = button(bar, "Reset search", UI.PAGE_ROW, function()
        p.clearSearch()
    end)
    UI.barButton(reset)
    UI.barHover(view, function()
        return current
            and L(
                linking and "Right click items to favorite them · Shift click a row to link it"
                    or "Right click items to favorite them"
            )
    end)
    -- The row the page shows under the table: the one clicked while it is on this page, else the first.
    local function shownRow(list, offset, size)
        for i = offset + 1, math.min(#list, offset + size) do
            if list[i].key == clicked then
                return list[i]
            end
        end
        return list[offset + 1]
    end
    local filters
    local function currentQuery(request)
        return request
            and request.text == (q:GetText() or "")
            and request.scope == F.Engine.scope()
            and request.serial == A.browseSerial
            and p.frame:IsShown()
            and UI.win.frame:IsShown()
    end
    local function send(r)
        r.queued = nil
        local previous = p.sent
        if A.playerBrowse(r.text, p.spec) then
            r.serial, r.at = A.browseSerial, F.Engine.clock()
            if previous and r.at - previous.at <= F.Shopping.LOOKUP_TIMEOUT then
                r.replaced = previous.text
                r.replacedSpec = previous.spec
            end
            p.sent = { text = r.text, at = r.at, spec = A.browseSpec(p.spec) }
        else
            p.request = nil
            p.failure = L("Filters unavailable")
        end
    end
    local function expired(r)
        local since = r.at or r.wantMore
        return since and F.Engine.clock() - since > F.Shopping.LOOKUP_TIMEOUT
    end
    local function updateRequest()
        local r = p.request
        if not r then
            return
        end
        if not currentQuery(r) then
            p.request = nil
        elseif expired(r) then
            p.request = nil
            p.failure = L("The auction house is busy. Try again in a moment.")
        elseif r.queued and not chosen and not F.Shopping.lookup and T.wayReady() and T.wayFree() then
            send(r)
        end
    end
    -- The line at the right of the controls says only what the table does not show by itself.
    local function report(message, help)
        info:SetText(#data > 0 and message or "")
        nothing(#data == 0 and message or nil, help)
        if #data == 0 and not message then
            nothing("", false)
        end
    end
    function p.refresh()
        updateRequest()
        if
            p.live
            and p.live.waitingAt
            and next(p.live.waiting)
            and F.Engine.clock() - p.live.waitingAt > F.Shopping.LOOKUP_TIMEOUT
        then
            p.live.waiting, p.live.unavailable = {}, true
        end
        if p.live and p.live.redraw then
            p.live.redraw = nil
            p.search(false, true, true)
            return
        end
        current = draw(data, shownRow)
        UI.previewMarket(
            p.insight,
            current and not current.version and current.key or nil,
            current and current.price,
            current and current.key ~= clicked,
            current and current.id,
            current and current.title
        )
        view:SetShown(current ~= nil)
        reset:SetShown(current == nil)
        bar.say(current and "" or L("No selection"))
        local caption = L(current and current.version and "View variants" or "View listings")
        if view:GetText() ~= caption then
            view:SetText(caption)
            view.fitWidth()
        end
        view:SetEnabled(not p.inspecting)
        UI.barButtons(bar, {}, { reset, view })
        if chosen then
            detail.refresh()
        end
        if p.inspecting then
            report(L("Loading item data…"))
            return
        end
        if #data == 0 or p.failure then
            local waiting = p.request and not p.live or p.live and next(p.live.waiting)
            -- Local filters (especially favorites and quantity) can hide an
            -- entire server page. No scrollbar is available in an empty list.
            if not waiting and #data == 0 and p.request and p.live == p.request and (not p.stars or next(fav)) then
                p.more(true)
                waiting = p.request and (p.request.at or p.request.wantMore)
            end
            report(
                waiting and (L("Search") .. "…")
                    or p.failure
                    or p.live and p.live.unavailable and L("Item data unavailable. Try searching again.")
                    or p.empty,
                not waiting and (p.filtered() or p.stars or p.spec.sub ~= nil or p.live ~= nil)
            )
            return
        end
        report(p.request and p.request.queued and L("Search") .. "…" or nil)
    end
    function p.search(online, append, reply)
        if not reply then
            clear()
        end
        if p.request then
            p.request.wantMore = nil
        end
        data = {}
        local last = F.Scan.last
        local groups = last and last.scope == F.Engine.scope() and last.groups or {}
        local live = p.live
        if currentQuery(live) then
            groups = live.groups
        else
            p.live = nil
        end
        local query = U.fold(q:GetText())
        local unknown, kept = false, false
        local held = p.held and {} or nil
        for _, item in ipairs(held and A.bagItems() or {}) do
            held[item.key] = true
        end
        -- Gear saved by name can acquire a numbered key at the next login.
        -- Only expose an unresolved group for inspection, never for purchase.
        local byKey, gear = {}, {}
        for key, active in pairs(fav) do
            if active and type(key) == "string" then
                byKey[U.currentKey(key)] = key
                local id = key:match("^g:(%d+):")
                if id then
                    gear[tonumber(id)] = true
                end
            end
        end
        local function add(k, g, price, count)
            local favorite = byKey[k]
            if p.stars and not favorite and not (g.version and gear[g.id]) then
                return
            end
            if not price or not count or count < (p.minimum or 1) then
                return
            end
            if p.ceiling and price > p.ceiling or held and not held[k] then
                return
            end
            local match = A.matchesBrowse(g.id, p.spec, p.live ~= nil)
            if match == nil then
                unknown = true
            end
            if not match then
                return
            end
            -- A page can arrive during price verification. Its callback owns
            -- this exact row object. Never carry a quote over to a new price.
            if chosen and k == chosen.key and price == chosen.price and count >= (detail.quantity() or 1) then
                chosen.count, chosen[3], chosen.values[3] = count, count, count
                data[#data + 1] = chosen
                kept = true
                return
            end
            local title = name(g)
            if g.version then
                title = title .. " · " .. L("View variants")
            end
            if not p.live and query ~= "" and not string.find(U.fold(title), query, 1, true) then
                return
            end
            data[#data + 1] = {
                price > 0 and money(price) or L("Bid only"),
                title .. (favorite and ("    " .. theme.iconText("favorite", 10, colors.coin)) or ""),
                count,
                id = g.id,
                link = g.link,
                version = g.version,
                favorite = favorite,
                key = k,
                title = title,
                price = price,
                count = count,
                values = { price > 0 and price or math.huge, title, count },
            }
        end
        p.updateCounts(groups)
        for k, g in pairs(groups) do
            local count, price = g.keptUnits or 0, g.keptLow
            if not g.keptUnits then
                for _, r in ipairs(g.rows or {}) do
                    if r.unit and r.qty and r.unit > 0 and r.qty > 0 then
                        count, price = count + r.qty, math.min(price or r.unit, r.unit)
                    elseif p.live and r.unit == 0 and k:sub(1, 2) ~= "c:" then
                        count = count + r.qty
                    end
                end
            end
            add(k, g, price or (count > 0 and 0 or nil), count)
        end
        for _, d in ipairs(D.list) do
            if not p.live and not groups[d.key] and d.qty > 0 then
                add(d.key, d, math.ceil(d.cost / d.qty), d.qty)
            end
        end
        if chosen and not kept then
            clear()
        end
        if online and A.canBrowse() and (not p.spec.rarities or next(p.spec.rarities)) then
            p.request = {
                text = q:GetText() or "",
                scope = F.Engine.scope(),
                serial = A.browseSerial,
                at = F.Engine.clock(),
                queued = true,
            }
            if not F.Shopping.lookup and T.wayFree() then
                send(p.request)
            end
        end
        p.resultCount = #data
        if not append then
            p.offset, p.wantNext = 0, nil
        end
        if unknown then
            p.empty = L("Filters unavailable")
        elseif
            p.live
            or p.spec.sub
            or p.spec.rarities
            or p.minimum
            or p.ceiling
            or p.held
            or p.spec.minLevel
            or p.spec.maxLevel
            or p.spec.usable
            or p.spec.uncollected
            or query ~= ""
        then
            p.empty = L("No items found")
        else
            p.empty = L("Enter an item name or press Search to browse live auctions.")
        end
        p.refresh()
    end
    function p.newSearch()
        if filters then
            filters:Hide()
        end
        clicked = nil
        p.request, p.live, p.failure = nil, nil, nil
        p.search(true)
    end
    function p.clearSearch()
        p.suspendCategories()
        p.stars, p.beforeLookup = false, nil
        p.spec = {}
        q:SetText("")
        q:ClearFocus()
        p.applyFilters(true)
    end
    function p.showFavorites()
        p.stars = not p.stars
        clicked = nil
        p.search()
    end
    function p.more(automatic)
        local r = p.request
        if not currentQuery(r) or r ~= p.live or r.at or chosen or p.inspecting then
            return
        end
        if A.browseFull() then
            p.request = nil
            return
        end
        if automatic then
            r.wantMore = r.wantMore or F.Engine.clock()
        end
        if not F.Shopping.lookup and (not automatic or T.wayReady()) and T.wayFree() then
            r.at, r.wantMore = F.Engine.clock(), nil
            if not pcall(A.browseMore) then
                p.failed()
            end
        end
    end
    function p.failed()
        local r = p.request
        if currentQuery(r) and r.at and not r.queued then
            p.request, p.sent = nil, nil
            p.failure = L("The auction house is busy. Try again in a moment.")
            p.refresh()
        end
    end
    browseReplies(p, currentQuery, expired, clear)
    q:SetScript("OnEnterPressed", function()
        q:ClearFocus()
        p.stars = false
        p.newSearch()
    end)
    -- Shift-click on an item (bags, a chat link, a list) while the search line is focused: its name
    -- goes in and the Buy page searches for it, as the game's own search box does. The name is the
    -- link's text, as the Simple window's lookup sends it, so gear keeps its ending and the reply
    -- shows its versions (View variants) as for a typed name. The game has already offered the link
    -- to whatever else takes it (a chat line, a macro, the profession search, the Shopping list's
    -- item field); none of those can hold the focus while this line does. The line keeps the focus,
    -- so the next Shift-click replaces the name.
    F.Compat.onInsertLink(function(link)
        if type(link) ~= "string" or not (p.frame:IsVisible() and q.HasFocus and q:HasFocus()) then
            return
        end
        -- A chat line being typed took the link.
        if F.Compat.typingChat() then
            return
        end

        if not (link:find("|Hitem:", 1, true) or link:find("|Hbattlepet:", 1, true)) then
            return
        end
        local text = U.linkName(link)
        if not text or text == "" then
            return
        end
        q:SetText(text)
        if q.SetCursorPosition then
            q:SetCursorPosition(#text)
        end
        p.stars = false
        p.newSearch()
    end)
    filters = browseFilters(p, filter)
    -- Simple's explicit item lookup needs a clean search. Remember the previous
    -- Buy view until the player chooses a category or applies different filters.
    function p.findItem(text)
        p.beforeLookup = p.beforeLookup
            or {
                text = q:GetText(),
                stars = p.stars,
                spec = p.spec,
                minimum = p.minimum,
                ceiling = p.ceiling,
                held = p.held,
                restoreCategories = p.suspendCategories(),
            }
        p.spec, p.minimum, p.ceiling, p.held, p.stars = {}, nil, nil, nil, false
        p.updateFilterIndicator()
        q:SetText(text)
        q:ClearFocus()
        p.newSearch()
    end
    function p.reset()
        clear()
        filters:Hide()
        p.request, p.live, p.failure = nil, nil, nil
        local previous = p.beforeLookup
        p.beforeLookup = nil
        if previous and not p.stars then
            previous.restoreCategories()
            p.spec, p.minimum, p.stars = previous.spec, previous.minimum, previous.stars
            p.ceiling, p.held = previous.ceiling, previous.held
            p.updateFilterIndicator()
            q:SetText(previous.text)
        end
    end
    return p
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
        cell:SetScript("OnClick", function(self)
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
            c.frame.bagItem = item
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
    local filling, edited, checking, postStatus, autoQty, initialStock, setPrice
    line(form, SIDE, 90.4, mono, theme.caps(L("Sale")))
    local modes = {}
    for i, mode in ipairs({
        { "auto", "Auto", UI.AUTO_SALE_TIP },
        { "quick", "Quick", "Quick sale: at the Sells at price. It goes soon." },
        { "patient", "Patient", "Patient sale: at the price sales usually reach. It takes longer." },
    }) do
        local b = option(mode[2], function()
            F.db.settings.saleMode = mode[1]
            if selected and not checking then
                edited = nil
                setPrice(T.clickPrice(selected) or 0)
            end
            F.Engine.changed()
            p.refresh()
        end)
        b.mode = mode[1]
        UI.tip(b, mode[2], mode[3], "ANCHOR_TOP")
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
    local qty = box(9)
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
            F.Engine.changed()
            p.refresh()
        end)
        b.value = value
        durations[i] = b
    end
    stand(256.3, durations)
    -- The hours the auction is posted for: the ones chosen, or the ones Auto works out for this item.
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
    UI.autoDurationTip(durations[4])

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
        return tonumber(qty:GetText()) or 0, g * 10000 + s * 100 + c
    end
    function setPrice(n)
        filling = true
        n = U.stepDown(n)
        gold:SetText(tostring(math.floor(n / 10000)))
        silver:SetText(tostring(math.floor(n / 100) % 100))
        copper:SetText(tostring(n % 100))
        filling = nil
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
                local price = T.clickPrice(v)
                setPrice(price or 0)
                if not price then
                    postStatus = L("Enter a buyout price per item.")
                end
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
        filling = true
        itemName:SetText(name(v))
        itemName:SetTextColor(qualityColor(v.id))
        autoQty, initialStock = A.postCount(v)
        autoQty = T.postQuantity(v, autoQty)
        qty:SetText(tostring(autoQty))
        bidBox:SetText("")
        shape(v)
        local price = T.clickPrice(v)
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
            create:SetEnabled(false)
            return
        end
        local n, price = values()
        if n > A.postCount(item, items) or checking then
            abandon()
            note:SetText(L("This bag slot changed. Select the item again."))
            create:SetEnabled(false)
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
            edited = true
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
        if filling then
            return
        end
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
                and totalHeld == initialStock
                and not request
                and not T.postingNow()
                and n == autoQty
                and available > n
            then
                autoQty, n, filling = available, available, true
                qty:SetText(tostring(n))
                filling = nil
            end
        end
        local posting = T.postingNow()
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
            theme.variant(b, b.mode == mode and "option-on" or nil, true)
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
        cut:SetText(string.format("%d%%", math.floor(F.Market.CUT * 100 + 0.5)))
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
                    and string.format(L("In bags %d  ·  Available %d"), totalHeld, available)
                or string.format(L("In your bags · %d"), available)
        end
        max:SetShown(item ~= nil and item.kind == "commodity" and n ~= available and available > 0 and not posting)
        max.text:SetText(L("Max") .. " " .. available)
        max:SetWidth((tonumber((max.text:GetStringWidth())) or 0) + 4)
        local valid = item ~= nil and price >= U.priceGrid and n % 1 == 0 and n > 0 and n <= available
        if request and not posting and not valid then
            abandon()
        end
        create:SetEnabled(valid and not checking and T.wayShown() or false)
        local confirm = request and T.pendingPost == request
        create:SetText(L(confirm and "Confirm" or "Post auction"))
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
            if filling then
                return
            end
            if self ~= qty then
                edited = true
            else
                autoQty = nil
            end
            postStatus = nil
            if request and not T.postingNow() then
                abandon()
            end
            p.refresh()
        end)
    end
    bidBox:SetScript("OnTextChanged", function()
        if filling then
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
        bidBox:SetText("")
        autoQty, picks.at, picks.waiting, initialStock = nil, nil, nil, nil
        selected, checking, edited, postStatus = nil, nil, nil, nil
        shape(nil)
        bagList:Hide()
        filling = true
        for _, fieldBox in ipairs(inputs) do
            fieldBox:SetText("")
        end
        filling = nil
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
    local pending, notice, accepted, scope, waiting, busy, first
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
    local function feeFor(id)
        local ok, fee = pcall(A.cancelCost, id)
        if ok and U.finite(fee) and fee >= 0 then
            return fee
        end
        if ok and not F.AH.hasCancelCost() then
            return 0
        end
    end
    local cancel = button(bar, "Cancel auction", UI.PAGE_ROW, function()
        -- A busy way is T.cancelAuction's to answer: it makes the background rest. Returning here
        -- before it left a pressable button doing nothing, and the next click found the way busy too.
        if not chosen or bids or scope ~= F.Engine.scope() then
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
    local again = button(bar, "Bid again", UI.PAGE_ROW, function()
        if chosen and bids then
            local _, why = F.Bids.answer(chosen, "rebid")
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
            for _, v in ipairs(list) do
                if v.auction.auctionID == chosen then
                    return v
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
            for _, b in ipairs(chosen and F.Bids.mine() or {}) do
                answer = b.auctionID == chosen and b or answer
            end
            again:SetEnabled(answer and answer.canBid and T.wayShown() or false)
            if answer and answer.canBid and answer.next then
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

local builders = { buy = buy, sell = sell, mine = mine }
function UI.searchHouseItem(text)
    if not pages.buy or UI.win.view ~= "buy" then
        return false
    end
    pages.buy.findItem(text)
    return A.canBrowse()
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
F.Engine.listen("houseBrowse", function(rows, first, bidOnly)
    if pages.buy and UI.win.view == "buy" then
        pages.buy.browse(rows, first, bidOnly)
    end
end)
F.Engine.listen("houseBrowseFailure", function()
    if pages.buy and UI.win.view == "buy" then
        pages.buy.failed()
    end
end)
F.Engine.listen("houseItemReady", function(id, ok)
    if pages.buy and UI.win.view == "buy" then
        pages.buy.itemReady(id, ok)
    end
end)
function UI.refreshHousePage()
    local p = pages[UI.win.view]
    if p and p.frame:IsShown() and UI.win.frame:IsShown() then
        p.refresh()
    end
end
