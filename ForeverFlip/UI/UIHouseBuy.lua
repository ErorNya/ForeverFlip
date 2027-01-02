-- The auction house's Buy tab: the categories at the left, the search line over the table of items,
-- and the listings of the item the player opens, in the table's place.
local UI = ForeverFlip.UI
local S = UI.shared
local F, U, L = S.F, S.U, S.L
local A, D, T, M = F.AH, F.Deals, F.Trade, F.Market
local theme, colors = UI.theme, UI.theme.rgb
local function at(w, x, y)
    w:SetPoint("TOPLEFT", x, -y)
    return w
end
local function panel(parent, x, y, w, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    at(f, x, y)
    theme.panel(f, colors.panel, colors.line)
    return f
end
local function label(p, x, y, w, s)
    local f = at(S.text(p, "GameFontHighlight"), x, y)
    f:SetSize(w, 22)
    f:SetFontObject(theme.tableFont())
    f:SetText(s or "")
    return f
end
local function textWidth(fs)
    return fs:GetStringWidth() or #fs:GetText() * 7
end
local function button(p, x, y, w, title, fn)
    local b = at(S.button(p, title, w, fn), x, y)
    b.labelHeight = 31
    b:SetHeight(31)
    return b
end
-- Keep a shared right edge for the translated actions and reserve room for the icon.
local function refreshButton(parent, fn)
    local b = button(parent, 0, 15, 84, "Refresh", fn)
    theme.buttonIcon(b, "refresh-cw"):SetSize(13, 13)
    b:SetSize(math.max(84, math.ceil(UI.labelWidth(b)) + 42), 30)
    b:ClearAllPoints()
    b:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -19, -15)
    return b
end
local function rule(parent, x, y, w)
    at(theme.rect(parent, "BORDER", 0, colors.line), x, y):SetSize(w, 1)
end
local function field(p, x, y, w, value)
    local e = at(S.editbox(p, w), x, y)
    e:SetHeight(31)
    e:SetText(value or "")
    return e
end
local function page()
    local p = CreateFrame("Frame", nil, UI.win.body)
    p:SetAllPoints()
    return { frame = p, offset = 0 }
end
local function known(v)
    return U.linkName(v.link) or v.name or U.itemInfo(v.id)
end
-- The names in the search line, with ; between them. The auction house takes one a query, so each has its own.
local function namesIn(text)
    if not text:find(";", 1, true) then
        return { text }
    end
    local out, told = {}, {}
    for part in text:gmatch("[^;]+") do
        local one = part:match("^%s*(.-)%s*$")
        local folded = U.fold(one)
        if one ~= "" and not told[folded] then
            told[folded], out[#out + 1] = true, one
        end
    end
    return #out > 0 and out or { "" }
end
-- A name as the game's own auction house writes it: Retail's gear with its item level, then the crafting quality.
local function name(v, level)
    local title = known(v)
    if not title then
        return L("Loading item data…")
    end
    local tier = F.Compat.tierIcon(v.id, v.link)
    return title .. (level and " (" .. level .. ")" or "") .. (tier and " " .. tier or "")
end
-- The Name cell of a Buy row, written again when the name of an item the game had not loaded arrives.
-- `leveled`: the page has a Level column, so the name needs no level.
local function setTitle(v, leveled)
    local item = not leveled and v.key and U.parseKey(v.key)
    local title = name(v, item and item.level)
    v.unnamed = not known(v)
    if v.version then
        title = title .. " • " .. L("View variants")
    end
    v.title, v.values[2] = title, title
    v[2] = title .. (v.favorite and ("    " .. theme.iconText("favorite", 10, colors.coin)) or "")
end
-- An item's name in the colour of its quality, as the game's own auction house writes it. White while
-- the game has not loaded the item.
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
local function money(v)
    return v and U.exactMoney(v, true) or "—"
end
local function actionMessage(key)
    return L(S.MESSAGES[key] or key or "Error")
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
-- Orders the rows of a table by one of its columns, equal ones by name.
local function sortRows(data, column, descending)
    table.sort(data, function(a, b)
        local x, y = a.values[column], b.values[column]
        if x == y then
            return U.nameBefore(a.title, b.title)
        end
        if descending then
            x, y = y, x
        end
        if type(x) == "string" and type(y) == "string" then
            return U.nameBefore(x, y)
        end
        return x < y
    end)
end
-- The Sell and Auctions tabs (UIHouse.lua) write their rows the same way.
UI.common.house = {
    name = name,
    quality = qualityColor,
    money = money,
    message = actionMessage,
    show = showListing,
    hide = hideListing,
    bind = bindListing,
    sort = sortRows,
}

-- A table in a card at `x` and `p.inset`, `w` wide. `cols`: caption, left edge, width, side, and `item`
-- for the column with the icon and the name. Returns the draw function, which sorts what it shows. Its
-- `lit` gives how strongly a row is marked (nil: not at all); without it only `chosen` is. `reveal`
-- scrolls to `chosen`. A column with `extra` is there only while p.extra() names it: p.detail(row) gives
-- its number, and the column with `narrow` is that wide beside it. `resort`: such a number has arrived.
local function list(p, x, w, cols, click)
    local rowHeight, top = 30.32, p.top or 32.8
    local height, inset = p.height, p.inset
    local t = panel(p.frame, x, inset, w, height)
    p.listFrame = t
    local rows, headings = {}, {}
    local header = at(CreateFrame("Frame", nil, t), 1, 1)
    header:SetSize(w - 2, top - 1)
    theme.headBand(header, t, top - 1)
    local headRule = theme.rect(header, "BACKGROUND", -5, colors.line)
    local extra = false -- nothing laid out yet
    for i, c in ipairs(cols) do
        local h = at(CreateFrame("Button", nil, t), c[2], 0)
        h:SetSize(c[3], top)
        local title = label(h, 12, top / 2 - 11.5, c[3] - 24)
        title:SetFontObject(theme.monoFont())
        title:SetJustifyH(c[4])
        title:SetWordWrap(false)
        if c[1] == "Time left" then
            UI.tip(h, nil, c[1])
        end
        headings[i], title.parentButton = title, h
        h:SetScript("OnClick", function()
            F.Engine.input()
            p.desc = p.sort == i and not p.desc or false
            p.sort, p.offset = i, 0
            p.refresh()
        end)
    end
    local function addRow(i)
        local r = at(CreateFrame("Button", nil, t), 0, top + (i - 1) * rowHeight)
        r:SetSize(w, rowHeight)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r:SetScript("OnEnter", showListing)
        r:SetScript("OnLeave", hideListing)
        r:SetScript("OnHide", hideListing)
        r.cells = {}
        for j, c in ipairs(cols) do
            if c.item then
                r.itemIcon = at(r:CreateTexture(nil, "ARTWORK"), c[2] + 12, 4)
                r.itemIcon:SetSize(22, 22)
                theme.itemRim(r, r.itemIcon)
            end
            local pad = c.item and 43 or 12
            r.cells[j] = label(r, c[2] + pad, 3.3, c[3] - pad - 12)
            r.cells[j]:SetJustifyH(c[4])
            r.cells[j]:SetWordWrap(false)
        end
        r.bg = theme.rect(r, "BACKGROUND", 0, colors.rowTint, theme.rowAlpha)
        r.bg:SetPoint("TOPLEFT", 1, 0)
        r.bg:SetPoint("BOTTOMRIGHT", -1, 0)
        r.selected = theme.rect(r, "BACKGROUND", 1, colors.accentSoft)
        r.selected:SetAllPoints(r.bg)
        r.selectedMark = at(theme.rect(r, "ARTWORK", 0, colors.blue), 1, 2)
        r.selectedMark:SetSize(3, rowHeight - 4)
        local hover = theme.rect(r, "HIGHLIGHT", 0, colors.accentSoft, 0.3)
        hover:SetAllPoints(r.bg)
        r.rule = theme.rect(r, "BACKGROUND", 2, colors.rule)
        r.keepRow = r -- takes the click that keeps an item (Engine.keepRow)
        r:SetScript("OnClick", function(self, b)
            if self.entry then
                F.Engine.input()
                if not F.Engine.keepRow(self, b) then
                    click(self.entry, b)
                end
            end
        end)
        rows[i] = r
    end
    local function layoutColumns()
        for i, c in ipairs(cols) do
            local width = extra and c.narrow or c[3]
            local shown = not c.extra or extra ~= nil
            headings[i].parentButton:SetShown(shown)
            headings[i].parentButton:SetWidth(width)
            headings[i]:SetWidth(width - 24)
            for _, r in ipairs(rows) do
                r.cells[i]:SetShown(shown)
                r.cells[i]:SetWidth(width - (c.item and 43 or 12) - 12)
            end
        end
    end
    local capacity = math.floor((height - top) / rowHeight)
    t:EnableMouseWheel(true)
    t:SetScript("OnMouseWheel", function(_, d)
        p.offset = p.offset - d * 3
        p.refresh()
        if d < 0 and p.more and p.offset >= math.max(0, p.resultCount - capacity) then
            p.more()
        end
    end)
    -- Above the rows: a marked one would cover it.
    local bar = CreateFrame("Frame", nil, t)
    bar:SetAllPoints()
    bar:SetFrameLevel((t:GetFrameLevel() or 1) + 4)
    local thumb = theme.rect(bar, "OVERLAY", 1, colors.muted, 0.65)
    local sorted, column, descending, previousHeight, painted
    -- Rules sit on the screen's own pixels, measured from the window, so that they are one pixel each.
    local function layoutRules(count)
        local from, bottom = theme.windowTop(header), header.GetBottom and header:GetBottom()
        if not from or not bottom or from <= bottom then
            return
        end
        local origin = from - bottom
        local state = origin .. ":" .. rowHeight .. ":" .. count
        if painted == state then
            return
        end
        painted = state
        theme.tableRule(headRule, header, origin, 0, 0, 0)
        for i = 1, count do
            -- A line at the card's own edge would double it.
            local shown = top + i * rowHeight < height - 3
            rows[i].rule:SetShown(shown)
            if shown then
                theme.tableRule(rows[i].rule, header, origin, rowHeight * i, 1, 0)
            end
        end
    end
    return function(data, chosen, order, final, lit, reveal)
        rowHeight = F.db.settings.compactRows and 25.32 or 30.32
        capacity = math.floor((height - top) / rowHeight)
        local count = math.min(capacity, #data)
        local first = previousHeight == rowHeight and #rows + 1 or 1
        local named = p.extra and p.extra() or nil
        local relayout = named ~= extra or named and count > #rows
        extra = named
        if p.sort and cols[p.sort].extra and not extra then
            p.sort, p.desc = 1, false -- the column went with its category
        end
        for i = #rows + 1, count do
            addRow(i)
            painted = nil
        end
        previousHeight = rowHeight
        if relayout then
            layoutColumns()
        end
        for i = first, #rows do
            local r = rows[i]
            r:ClearAllPoints()
            at(r, 0, top + (i - 1) * rowHeight)
            r:SetHeight(rowHeight)
            r.selectedMark:SetHeight(rowHeight - 4)
            for j, text in ipairs(r.cells) do
                local c = cols[j]
                if c.item then
                    local size = rowHeight < 28 and 18 or 22
                    r.itemIcon:SetSize(size, size)
                    r.itemIcon:ClearAllPoints()
                    at(r.itemIcon, c[2] + 12, (rowHeight - size) / 2)
                end
                text:ClearAllPoints()
                at(text, c[2] + (c.item and 43 or 12), (rowHeight - 22) / 2)
            end
        end
        for i, c in ipairs(cols) do
            local arrow = i == p.sort
                    and (" " .. theme.iconText(p.desc and "descending" or "ascending", 8, colors.muted))
                or ""
            local caption = c[1] == "Time left" and theme.iconText("clock", 11, colors.muted)
                or theme.caps(L(c.extra and extra or c[1]))
            headings[i]:SetText(caption .. arrow)
        end
        -- Each search, page or changed quote brings a new array. Selection, quantity edits and
        -- scrolling leave its sort keys intact.
        if p.sort and (data ~= sorted or p.sort ~= column or p.desc ~= descending or p.resort) then
            if cols[p.sort].extra then
                for _, v in ipairs(data) do
                    -- A number that is not known yet stands last in both directions.
                    v.values[p.sort] = p.detail(v, true) or (p.desc and -1 or math.huge)
                end
            end
            sortRows(data, p.sort, p.desc)
            sorted, column, descending, p.resort = data, p.sort, p.desc, nil
        end
        for i, v in ipairs(reveal and data or {}) do
            if v == chosen and (i <= p.offset or i > p.offset + capacity) then
                p.offset = i + 6 - capacity -- with a few of the rows after it, as the game does
            end
        end
        p.offset = math.max(0, math.min(p.offset, #data - capacity))
        thumb:SetShown(#data > capacity)
        if #data > capacity then
            local track = height - top - 4
            local size = math.max(16, math.floor(track * capacity / #data))
            thumb:SetSize(3, size)
            thumb:ClearAllPoints()
            at(thumb, w - 5, top + 2 + math.floor((track - size) * p.offset / (#data - capacity)))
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
                local strength
                if lit then
                    strength = lit(v)
                else
                    strength = v == chosen and 1 or nil
                end
                r.bg:SetShown(i % 2 == 0)
                r.selected:SetShown(strength ~= nil)
                r.selected:SetAlpha(strength or 1)
                r.selectedMark:SetShown(strength ~= nil)
                r.selectedMark:SetAlpha(strength or 1)
                for j, cell in ipairs(r.cells) do
                    cell:SetText(cols[j].extra and (extra and p.detail(v) or "") or v[j])
                    if cols[j].item then
                        cell:SetTextColor(qualityColor(v.id, v.link))
                    end
                end
                if p.paint then
                    p.paint(v, r.cells)
                end
            end
        end
        layoutRules(count)
    end
end

-- One open path at a time. A branch can narrow the same query twice, e.g.
-- Armor > Cloth > Chest, without pushing the last category out of the panel.
local function browseCategories(p)
    local groups = UI.browseCategories()
    local left = panel(p.frame, 19, 12, 214, 651.5)
    label(left, 14, 4.5, 187, theme.caps(L("Categories"))):SetFontObject(
        theme.tracked("ForeverFlipGroup", 9, colors.dim)
    )
    local wash = left:CreateTexture(nil, "BACKGROUND", nil, 1)
    wash:SetTexture(theme.PATH .. "fade")
    wash:SetVertexColor(unpack(colors.accentSoft))
    local stripe = theme.rect(left, "ARTWORK", 0, colors.blue)
    stripe:SetPoint("LEFT", wash, "LEFT")
    stripe:SetSize(2.46, 19.67)
    local opened, expanded, selected
    function p.suspendCategories()
        local group, child, row = opened, expanded, selected
        opened, expanded, selected = nil, nil, nil
        return function()
            opened, expanded, selected = group, child, row
        end
    end
    -- The clicks of the game's own list: a category opens on its subcategories, and a click on one
    -- already chosen leaves it for the level above, from the top one for All.
    local function choose(group, child, leaf)
        if not p.stars then
            if leaf then
                leaf = leaf ~= selected and leaf or nil
            elseif child then
                child = child ~= expanded and child or nil
            else
                group = group ~= opened and group or nil
            end
        end
        local entry = leaf or child or group
        opened, expanded, selected = group, child, entry
        p.beforeLookup = nil
        p.stars = false
        p.spec.class = group and group.class
        p.spec.sub = entry and entry.sub
        p.newSearch()
    end
    local function make(group, child, leaf)
        local node = leaf or child or group
        local b = CreateFrame("Button", nil, left)
        local x = leaf and 54 or child and 46 or group and 32 or 14
        local width = (child and 205 or 173) - x
        local caption = label(b, x, 0, width, node and node.title or L("All"))
        caption:SetWordWrap(child ~= nil)
        if leaf then
            caption:SetFontObject(theme.text("ForeverFlipBrowseDetail", 11, colors.soft))
        end
        local row = { button = b, caption = caption, node = node, width = width }
        if group and not child then
            row.count = label(b, 173, 0, 30)
            row.count:SetJustifyH("RIGHT")
            row.count:SetFontObject(theme.text("ForeverFlipCategoryCount", 10, colors.dim))
        end
        if node and node.children and #node.children > 0 then
            row.arrow = b:CreateTexture(nil, "ARTWORK")
            row.arrow:SetSize(13, 13)
            row.arrow:SetPoint("LEFT", b, "LEFT", x - 21, 0)
            row.arrow:SetVertexColor(unpack(colors.muted))
        end
        theme.rect(b, "HIGHLIGHT", 0, colors.white, 0.045):SetAllPoints()
        b:SetScript("OnClick", function()
            F.Engine.input()
            choose(group, child, leaf)
        end)
        return row
    end
    local rows, all = {}, make()
    for i, group in ipairs(groups) do
        rows[i] = make(group)
    end
    function p.layoutCategories()
        local order, extra = {}, 0
        local function collect(row, group)
            order[#order + 1] = row
            local node, caption = row.node, row.caption
            row.extra = 0
            if group then
                local measure = caption.GetUnboundedStringWidth or caption.GetStringWidth
                if (tonumber((measure(caption))) or 0) > row.width then
                    row.extra, extra = 15, extra + 15
                end
            end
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
        -- Rows are siblings to share the highlight and align to a single grid.
        for _, row in ipairs(rows) do
            collect(row)
        end
        order[#order + 1] = all
        local step = math.min(29.51, (617.5 - extra) / #order)
        local y = 29
        wash:Hide()
        stripe:Hide()
        for _, row in ipairs(p.visibleCategories or {}) do
            row.button:Hide()
        end
        p.visibleCategories = order
        for _, row in ipairs(order) do
            local h = step + (row.extra or 0)
            local current = not p.stars and row.node == selected
            local c = current and colors.word or (row.count or row == all) and colors.white or colors.soft
            row.button:SetSize(214, h)
            row.button:ClearAllPoints()
            at(row.button, 0, y)
            row.button:Show()
            row.caption:SetHeight(h - 1)
            row.caption:SetTextColor(unpack(c))
            if row.count then
                row.count:SetHeight(h - 1)
            end
            if current then
                wash:SetSize(212, h)
                wash:ClearAllPoints()
                at(wash, 1, y)
                wash:Show()
                stripe:Show()
            end
            y = y + h
        end
    end
    function p.updateCounts(data)
        local totals = {}
        for _, entry in pairs(data) do
            local ok, class = pcall(A.browseClass, entry.id)
            if ok and U.finite(class) then
                if class == 11 then
                    class = 1
                end -- Quivers and ammo pouches belong to Containers.
                totals[class] = (totals[class] or 0) + 1
            end
        end
        -- The server answers page by page, so until the last page a count is only of the items loaded.
        local more = p.live and not p.live.full and "+" or ""
        for i, group in ipairs(groups) do
            local total = totals[group.class]
            rows[i].count:SetText(total and total .. more or "")
        end
        p.layoutCategories()
    end
end
-- Every change is kept at once and searched for by itself. The panel stays open for the next one and
-- closes on a click anywhere else.
local function browseFilters(p)
    local HEIGHT, SPOKEN = 383, 415 -- the second one with a line that says what is wrong
    local box = panel(p.frame, 815, 53, 346, HEIGHT)
    box:SetFrameStrata("DIALOG")
    box:EnableMouse(true)
    box:Hide()
    local function heading(title, top)
        label(box, 16, top, 314, theme.caps(L(title))):SetFontObject(
            theme.strong("ForeverFlipBrowseSection", 11, colors.word)
        )
    end
    local function number(title, x, top, w, limit)
        label(box, x, top, w, L(title))
        local input = field(box, x, top + 24, w)
        input:SetNumeric(true)
        input:SetMaxLetters(limit)
        return input
    end
    local function option(title, x, y, w, c)
        local b = at(CreateFrame("CheckButton", nil, box), x, y)
        b:SetSize(w, 27)
        local square = at(CreateFrame("Frame", nil, b), 2, 5)
        square:SetSize(17, 17)
        local fill = theme.surface(square, colors.panel2, colors.hair)
        local tick = square:CreateTexture(nil, "OVERLAY")
        tick:SetSize(13, 13)
        tick:SetPoint("CENTER")
        theme.asset(tick, "icon-check")
        local text = label(b, 28, 2, w - 29, L(title))
        text:SetTextColor(unpack(c or colors.white))
        theme.rect(b, "HIGHLIGHT", 0, colors.white, 0.05):SetAllPoints()
        function b:set(on)
            self:SetChecked(on)
            local tone = on and colors.blueA or colors.panel2
            fill:SetColorTexture(tone[1], tone[2], tone[3], 1)
            tick:SetShown(on)
        end
        b:SetScript("OnClick", function(self)
            F.Engine.input()
            self:set(self:GetChecked() and true or false)
            if self.changed then
                self.changed()
            end
        end)
        return b
    end
    heading("Level Range", 9)
    local low = number("Minimum level", 16, 33, 150, 3)
    local high = number("Maximum level", 180, 33, 150, 3)
    local uncollected = option("Uncollected Only", 16, 99, 314)
    local usable = option("Usable Only", 16, 127, 314)
    rule(box, 16, 163, 314)
    heading("Rarity", 171)
    local choices = {}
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
        choices[i] = option(title, i <= 3 and 16 or 180, 198 + ((i - 1) % 3) * 28, 150, tints[i])
    end
    rule(box, 16, 290, 314)
    label(box, 16, 303, 214, L("Minimum quality"))
    local quality = field(box, 238, 299, 92)
    quality:SetNumeric(true)
    quality:SetMaxLetters(1)
    label(box, 16, 342, 214, L("Minimum available"))
    local minimum = field(box, 238, 338, 92)
    minimum:SetNumeric(true)
    minimum:SetMaxLetters(9)
    local warning = label(box, 16, 373, 314)
    warning:SetTextColor(unpack(colors.red))
    warning:SetHeight(36)
    warning:SetWordWrap(true)
    local function say(why)
        warning:SetText(why)
        box:SetHeight(why == "" and HEIGHT or SPOKEN)
    end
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
        UI.common.put(quality, not gap and floor and floor > 0 and floor or "")
    end
    local function showValues()
        local spec = p.spec
        UI.common.put(low, spec.minLevel or "")
        UI.common.put(high, spec.maxLevel or "")
        UI.common.put(minimum, p.minimum or "")
        uncollected:set(spec.uncollected or false)
        usable:set(spec.usable or false)
        for i, choice in ipairs(choices) do
            choice:set(not spec.rarities or spec.rarities[i - 1] or false)
        end
        syncQuality()
    end
    local filter = button(p.frame, 998, 12, 88, "Filter", function()
        if box:IsShown() then
            box:Hide()
            return
        end
        say("")
        showValues()
        box:Show()
    end)
    filter:SetSize(88, 33)
    theme.searchControl(filter, "filter")
    theme.buttonIcon(filter, "filter")
    local indicator = theme.rect(filter, "OVERLAY", 1, colors.blue)
    indicator:SetSize(66, 2)
    indicator:SetPoint("BOTTOM", filter, "BOTTOM")
    indicator:Hide()
    function p.updateFilterIndicator()
        local spec = p.spec
        indicator:SetShown(
            not not (spec.minLevel or spec.maxLevel or p.minimum or spec.rarities or spec.usable or spec.uncollected)
        )
    end
    local ANY = {}
    for i = 0, #choices - 1 do
        ANY[i] = true
    end
    local function same(a, b)
        for i = 0, #choices - 1 do
            if not (a.rarities or ANY)[i] ~= not (b.rarities or ANY)[i] then
                return false
            end
        end
        return a.minLevel == b.minLevel
            and a.maxLevel == b.maxLevel
            and not a.usable == not b.usable
            and not a.uncollected == not b.uncollected
    end
    local function bound(edit)
        local n = tonumber(edit:GetText())
        return n and n > 0 and math.floor(n) or nil
    end
    -- Takes the panel's values over and searches with them once the player pauses. A value that cannot
    -- be used leaves the last good one, and the panel says why. `typing`: 4 may still become 40.
    local function save(typing)
        if not box:IsShown() then
            return false
        end
        local old, why = p.spec, ""
        local spec = { class = old.class, sub = old.sub }
        spec.minLevel, spec.maxLevel = bound(low), bound(high)
        if spec.minLevel and spec.maxLevel and spec.minLevel > spec.maxLevel then
            if not typing or #high:GetText() >= #low:GetText() then
                why = L("Minimum level exceeds maximum level")
            end
            spec.minLevel, spec.maxLevel = old.minLevel, old.maxLevel
        end
        spec.usable, spec.uncollected = usable:GetChecked(), uncollected:GetChecked()
        local ticked, n = {}, 0
        for i, choice in ipairs(choices) do
            if choice:GetChecked() then
                ticked[i - 1], n = true, n + 1
            end
        end
        if n == 0 then
            spec.rarities = old.rarities
            why = why ~= "" and why or L("Choose at least one rarity")
        elseif n < #choices then
            spec.rarities = ticked
        end
        say(why)
        local available = bound(minimum)
        if available ~= p.minimum or not same(spec, old) then
            p.spec, p.minimum, p.beforeLookup = spec, available, nil
            p.updateFilterIndicator()
            p.searchSoon()
        end
        return why == ""
    end
    for _, choice in ipairs(choices) do
        choice.changed = function()
            syncQuality()
            save()
        end
    end
    usable.changed, uncollected.changed = save, save
    quality:SetScript("OnTextChanged", function(self)
        if not UI.common.typed(self) then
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
        save(true)
    end)
    for _, edit in ipairs({ low, high, minimum }) do
        edit:SetScript("OnTextChanged", function(self)
            if UI.common.typed(self) then
                save(true)
            end
        end)
    end
    for _, edit in ipairs({ low, high, quality, minimum }) do
        edit:HookScript("OnEditFocusLost", function()
            save()
        end)
        edit:SetScript("OnEnterPressed", function()
            if save() then
                p.newSearch()
            end
        end)
        edit:SetScript("OnEscapePressed", function()
            box:Hide()
        end)
    end
    box:SetScript("OnShow", function(self)
        pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN")
    end)
    box:SetScript("OnEvent", function(self)
        if not self:IsMouseOver() and not filter:IsMouseOver() then
            self:Hide()
        end
    end)
    box:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        self:Hide()
        for _, edit in ipairs({ low, high, quality, minimum }) do
            edit:ClearFocus()
        end
    end)
    return box
end

-- The last searches, under the search line while the cursor is in it. A click repeats one. Typing, Escape and a click
-- anywhere else close the list.
local RECENT, RECENT_ROW = 8, 26
local function recentSearches(p, q)
    local box = panel(p.frame, 286, 48, 340, 40)
    box:SetFrameStrata("DIALOG")
    box:EnableMouse(true)
    box:Hide()
    label(box, 12, 6, 230, theme.caps(L("Recent searches"))):SetFontObject(
        theme.tracked("ForeverFlipGroup", 9, colors.dim)
    )
    local function saved()
        local out, list = {}, F.db.recentSearches
        for _, text in ipairs(type(list) == "table" and list or {}) do
            if type(text) == "string" then
                out[#out + 1] = text
            end
        end
        return out
    end
    local rows = {}
    local function row(i)
        local b = at(CreateFrame("Button", nil, box), 1, 30 + (i - 1) * RECENT_ROW)
        b:SetSize(338, RECENT_ROW)
        b.caption = label(b, 11, 2, 316)
        b.caption:SetWordWrap(false)
        theme.rect(b, "HIGHLIGHT", 0, colors.white, 0.05):SetAllPoints()
        b:SetScript("OnClick", function(self)
            F.Engine.input()
            q:SetText(self.search)
            q:ClearFocus()
            p.stars = false
            p.newSearch()
        end)
        rows[i] = b
        return b
    end
    local function open()
        local now, n = U.fold(q:GetText() or ""), 0
        for _, text in ipairs(saved()) do
            if U.fold(text) ~= now then
                n = n + 1
                local b = rows[n] or row(n)
                b.search = text
                b.caption:SetText(text)
                b:Show()
            end
        end
        for i = n + 1, #rows do
            rows[i]:Hide()
        end
        box:SetHeight(35 + n * RECENT_ROW)
        box:SetShown(n > 0)
    end
    local clear = at(CreateFrame("Button", nil, box), 250, 5)
    clear:SetSize(78, 24)
    local word = clear:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    word:SetFontObject(theme.text("ForeverFlipBrowseHint", 11, colors.dim))
    word:SetPoint("RIGHT")
    clear:SetFontString(word)
    clear:SetText(L("Clear"))
    clear:SetScript("OnClick", function()
        F.Engine.input()
        F.db.recentSearches = {}
        box:Hide()
    end)
    box:SetScript("OnShow", function(self)
        pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN")
    end)
    box:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        self:Hide()
    end)
    box:SetScript("OnEvent", function(self)
        if not self:IsMouseOver() and not q:IsMouseOver() then
            self:Hide()
        end
    end)
    q:HookScript("OnEditFocusGained", open)
    q:HookScript("OnEditFocusLost", function()
        -- A click on a row takes the cursor away before it counts as a click.
        if not box:IsMouseOver() then
            box:Hide()
        end
    end)
    q:HookScript("OnEscapePressed", function()
        box:Hide()
    end)
    q:HookScript("OnTextChanged", function(self, typed)
        if typed and self:GetText() == "" then
            open()
        elseif typed then
            box:Hide()
        end
    end)
    -- A search was sent: it goes to the top of the list.
    function p.remember(text)
        box:Hide()
        text = text:match("^%s*(.-)%s*$")
        if text == "" then
            return
        end
        local list = { text }
        for _, old in ipairs(saved()) do
            if #list < RECENT and U.fold(old) ~= U.fold(text) then
                list[#list + 1] = old
            end
        end
        F.db.recentSearches = list
    end
    return box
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
            local timeLeft = ({ "Short", "Medium", "Long", "Very long" })[band]
            entry[1], entry[2], entry[3] = money(bid and bid.current), money(entry.price), entry.count
            entry[4], entry[5] = lot.owner or "—", timeLeft and L(timeLeft) or "—"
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

local function listingTables(view, selectLot)
    local tables = {}
    local function showTable(kind)
        if not tables[kind] then
            local grid = {
                frame = view.frame,
                height = kind == "commodity" and 420 or 361, -- single auctions: the price check is under it
                inset = 128.5, -- under the advice
                top = 35.2,
                offset = 0,
                refresh = function()
                    view.refresh()
                end,
                paint = function(entry, cells)
                    view.advice.paint(entry, cells, kind == "commodity" and 1 or 2, kind == "commodity" and 2 or 3)
                end,
            }
            local cols = kind == "commodity"
                    and {
                        { "Price each", 0, 226, "RIGHT" },
                        { "Quantity", 226, 182, "RIGHT" },
                        { "Up to", 408, 215, "RIGHT" },
                        { "Running total", 623, 288, "RIGHT" },
                    }
                or {
                    { "Current bid", 0, 176, "RIGHT" },
                    { "Buyout Price", 176, 181, "RIGHT" },
                    { "Available", 357, 121, "RIGHT" },
                    { "Seller", 478, 268, "LEFT" },
                    { "Time left", 746, 165, "LEFT" },
                }
            grid.draw = list(grid, 0, 916, cols, selectLot)
            tables[kind] = grid
        end
        for groupName, grid in pairs(tables) do
            grid.listFrame:SetShown(kind == groupName)
        end
        local grid = tables[kind]
        grid.sort, grid.offset, grid.desc = kind == "commodity" and 1 or 2, 0, false
        return grid.draw
    end
    return showTable
end

-- A Quantity box with the average and the total beside it.
local function quantityLine(form)
    local function caption(x, width, key)
        label(form, x, 14, width, theme.caps(L(key))):SetFontObject(
            theme.tracked("ForeverFlipBuyCaption", 9, colors.muted)
        )
    end
    caption(15, 100, "Quantity")
    local qty = field(form, 108, 10, 78, "1")
    qty:SetJustifyH("RIGHT")
    qty:SetNumeric(true)
    qty:SetMaxLetters(9)
    caption(212, 90, "Avg each")
    local each = label(form, 304, 14, 144)
    caption(459, 76, "Total")
    local total = label(form, 533, 14, 146)
    total:SetFontObject(theme.strong("ForeverFlipOrderCost", 13))
    -- `n` units for `cost`; without a cost both are dashes.
    local function show(cost, n)
        each:SetText(cost and ((cost % n ~= 0 and "~" or "") .. money(cost / n)) or "-")
        total:SetText(money(cost))
    end
    return qty, show
end

-- What a number of single auctions costs, cheapest first. The server sells them one per click, so this
-- strip only adds up and says so: a total beside a quantity reads like an order.
local function priceCheck(view)
    local strip = panel(view.frame, 0, 498, 916, 51)
    local qty, show = quantityLine(strip)
    local note = label(strip, 690, 0, 214)
    note:SetHeight(51)
    note:SetJustifyH("RIGHT")
    note:SetJustifyV("MIDDLE")
    note:SetFontObject(theme.text("ForeverFlipPriceCheck", 11, colors.amber))
    local function refresh(rows, scope)
        local n, cost, have = tonumber(qty:GetText()) or 0, 0, 0
        for _, lot in ipairs(rows and F.Sellers.buyRows(rows, "item", scope) or {}) do
            local take = math.min(lot.qty, n - have)
            cost, have = cost + take * lot.unit, have + take
            if have >= n then
                break
            end
        end
        show(have > 0 and cost or nil, have)
        local text = L("Price check only, not a purchase.")
        if have > 0 and have < n then
            text = string.format(L("Only %d can be bought out."), have) .. "\n" .. text
        end
        note:SetText(text)
    end
    return strip, qty, refresh
end

-- Why there is no resale in these auctions (Deals.advise). A reason without a sentence shows no line.
local NO_DEAL = {
    no_gap = "Nothing is listed far enough under the selling price.",
    collecting = "Not enough sales seen yet.",
    thin = "It sells, but too few purchases were seen to buy this many.",
    not_selling = "It has not been selling.",
    enough_stock = "You already hold as many as it sells in time.",
    budget = "It costs more than you allow for one item.",
    small = "The profit is under your smallest deal.",
    carried = "You cannot carry more of it.",
    blocked = "The item or its sellers are ignored.",
}
local DOT = "  •  "
local function units(n)
    return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
end

-- The strip above an item's auctions: what they sell at, how much to pay and for how many, as Deals
-- counts it. The selling price can be typed over. `fill` puts the units into the Quantity box.
local function adviceStrip(view, fill)
    local strip = panel(view.frame, 0, 70, 916, 50)
    local caption = label(strip, 12, 5, 132)
    caption:SetFontObject(theme.tracked("ForeverFlipBuyCaption", 9, colors.muted))
    caption:SetWordWrap(false)
    local price = field(strip, 146, 4, 112)
    price:SetHeight(24)
    price:SetJustifyH("RIGHT")
    price:SetMaxLetters(23)
    local take = button(strip, 780, 4, 124, "Fill quantity", nil)
    take.labelHeight = 24
    local wide = math.max(100, math.ceil(UI.labelWidth(take)) + 24)
    take:SetSize(wide, 24)
    take:ClearAllPoints()
    take:SetPoint("TOPRIGHT", strip, "TOPRIGHT", -12, -4)
    local room = 916 - 270 - 24 - wide
    local line = label(strip, 270, 5, room)
    line:SetWordWrap(false)
    local under = label(strip, 12, 27, 892)
    under:SetFontObject(theme.text("ForeverFlipBuyUnder", 11, colors.muted))
    under:SetWordWrap(false)
    UI.tip(
        price,
        nil,
        "Type another selling price to see what it would bring. An empty field goes back to the addon's price."
    )
    UI.tip(
        strip,
        nil,
        "Green prices are at or under what this line says to pay. The orange quantity is the price with the most units: other sellers go just under it."
    )
    strip:EnableMouse(true)

    local item, rows, route, why, wall, shown, written
    local function limit()
        return shown and shown.maxUnit
    end
    local function write()
        written = route and U.tradeMoney(route.exit) or ""
        price:SetText(written)
        if price.SetCursorPosition then
            price:SetCursorPosition(0)
        end
    end
    -- A vendor deal too dear for the purse has no units of its own yet: its offer has them.
    local function figures(d)
        local o = (d.qty or 0) == 0 and d.offer or d
        return { mode = d.mode, exit = d.exit, maxUnit = d.maxUnit, qty = o.qty, cost = o.cost, profit = o.profit }
    end
    local function typed()
        local text = price:GetText() or ""
        local value = text ~= written and U.parseMoney(text, true) or nil
        if value and value > 0 and not (route and value == route.exit) then
            return M.flipAt(rows, value, { id = item.id, key = item.key, kind = item.kind, settings = F.db.settings })
        end
    end
    -- The first line takes what fits beside the button; the rest goes under it.
    local function lay(first, second)
        local function width(parts)
            line:SetText(table.concat(parts, DOT))
            return line.GetUnboundedStringWidth and line:GetUnboundedStringWidth() or textWidth(line)
        end
        while #first > 1 and width(first) > room do
            table.insert(second, 1, table.remove(first))
        end
        width(first)
        under:SetText(table.concat(second, DOT))
    end
    local function draw()
        shown = nil
        if not rows then
            return
        end
        shown = typed() or route and figures(route) or nil
        local first, second = {}, {}
        caption:SetText(theme.caps(L(shown and shown.mode == "vendor" and "A merchant pays" or "Sells at")))
        if shown then
            first[1] = string.format(L("buy up to %s"), U.exactMoney(shown.maxUnit))
            if shown.qty > 0 then
                first[2] = string.format(L("%s under it for %s"), units(shown.qty), U.exactMoney(shown.cost))
                first[3] = string.format(L("profit %s"), U.exactMoney(shown.profit))
            else
                first[2] = L(NO_DEAL.no_gap)
            end
        else
            first[1] = NO_DEAL[why] and L(NO_DEAL[why])
        end
        local now, history = F.Engine.clock(), F.Data.market(F.db, F.Engine.scope()).history
        if shown and shown.mode == "flip" then
            local sale = D.rateOf(item.key, history[item.key], shown.exit, now, math.max(1, shown.qty))
            if sale.known then
                second[1] = string.format(L("about %s sell a day"), UI.perDayText(sale.perDay, nil, sale))
            end
            local floor = UI.merchantFloor(item.id, shown.qty, shown.cost)
            second[#second + 1] = floor and floor:gsub("%.$", "") or nil
        end
        local timing = history[item.key] and M.timing(history[item.key], now)
        if M.showTimes(timing) then
            second[#second + 1] = string.format(L("Usually cheapest: %s"), UI.slotName(timing.low))
        end
        lay(first, second)
    end

    local advice = { frame = strip, price = price, line = line, under = under, fill = take }
    UI.buyAdvice = advice
    -- The auctions just read of `v`, or nothing while they load and once they are too old to buy from.
    function advice.read(v, answer, entries, scope)
        item = v and { key = v.key, id = v.id, kind = U.parseKey(v.key).kind }
        rows, route, why, wall = answer, nil, nil, nil
        if rows then
            route, why = D.advise(v.key, rows, scope)
            for _, entry in ipairs(entries) do
                if entry.count > (wall and wall.count or 1) then
                    wall = entry
                end
            end
        end
        write()
        draw()
    end
    function advice.show(on, busy)
        on = on and rows ~= nil
        for _, w in ipairs({ caption, price, line, under, take }) do
            w:SetShown(on)
        end
        price:SetEnabled(on and not busy)
        take:SetEnabled(on and not busy and shown ~= nil and shown.qty > 0)
    end
    function advice.paint(entry, cells, unit, count)
        local most = limit()
        local cheap = most and entry.price and entry.price <= most
        cells[unit]:SetTextColor(unpack(cheap and colors.green or colors.white))
        cells[count]:SetTextColor(unpack(entry == wall and colors.amber or colors.white))
    end
    take:SetScript("OnClick", function()
        F.Engine.input()
        if shown and shown.qty > 0 then
            fill(shown.qty)
        end
    end)
    price:SetScript("OnTextChanged", function()
        if rows then
            draw()
            view.refresh()
        end
    end)
    price:SetScript("OnEditFocusLost", function()
        if rows and not typed() then
            write()
            draw()
        end
    end)
    return advice
end

local function listingForms(footer)
    local form = CreateFrame("Frame", nil, footer)
    form:SetAllPoints()
    local qty, showCost = quantityLine(form)
    local bidForm = CreateFrame("Frame", nil, footer)
    bidForm:SetAllPoints()
    local minimum = label(bidForm, 12, 14, 228)
    minimum:SetWordWrap(false)
    local bidInput = field(bidForm, 248, 10, 153)
    bidInput:SetJustifyH("RIGHT")
    bidInput:SetMaxLetters(23)
    return form, bidForm, qty, showCost, minimum, bidInput
end

local function buyListings(p, fav, close)
    local view = { frame = at(CreateFrame("Frame", nil, p.frame), 245, 55.5) }
    view.frame:SetSize(916, 633)
    view.frame:Hide()
    local head = panel(view.frame, 0, 0, 916, 61)
    local footer = panel(view.frame, 0, 557, 916, 51)
    local back = button(head, 12, 15, 88, "Back", close)
    local icon = at(head:CreateTexture(nil, "ARTWORK"), 115, 10)
    icon:SetSize(41, 41)
    theme.itemRim(head, icon)
    local title = label(head, 171, 18, 376)
    title:SetFontObject(theme.strong("ForeverFlipLotName", 15))
    title:SetWordWrap(false)
    local count = label(head, 541, 18, 193)
    count:SetJustifyH("RIGHT")
    local selected, entries, rows, picked, ready, sent, status, bidConfirm, bidUntil
    local commodity, atTime, scope, draw
    local star = button(head, 749, 15, 34, "", function()
        if selected.favorite then
            fav[selected.favorite], selected.favorite = nil, nil
        else
            fav[selected.key], selected.favorite = true, selected.key
        end
        view.favoriteChanged = true
        view.refresh()
    end)
    local starIcon = star:CreateTexture(nil, "ARTWORK")
    theme.asset(starIcon, "favorite")
    starIcon:SetPoint("CENTER")
    starIcon:SetSize(16, 16)
    UI.tip(star, nil, "Adds this item to your favorites or takes it off.")
    local refresh = refreshButton(head, function()
        view.open(selected, true)
    end)
    local empty = label(view.frame, 20, 227, 876)
    empty:SetJustifyH("CENTER")
    empty:SetFontObject(theme.text("ForeverFlipLotEmpty", 13, colors.dim))
    local feedback = label(view.frame, 0, 611, 916)
    feedback:SetFontObject(theme.text("ForeverFlipBrowseStatus", 11, colors.amber))
    feedback:SetWordWrap(false)
    local form, bidForm, qty, showCost, minimum, bidInput = listingForms(footer)
    local check, checkQty, checkPrice = priceCheck(view)
    view.advice = adviceStrip(view, function(n)
        (commodity and qty or checkQty):SetText(tostring(n))
    end)
    local function bidValue()
        local value = bidInput:GetText() or ""
        return U.parseMoney(value, true)
    end
    local function release()
        if ready and T.op and T.op.browseOrder == ready.browseOrder then
            T.cancel()
        end
        if D.browseOffer == ready then
            D.browseOffer = nil
        end
        ready, sent, status, bidConfirm, bidUntil = nil, nil, nil, nil, nil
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
        view.reveal = commodity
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
    -- As on the game's own Buy tab, every price the quantity buys from is marked, and the last one
    -- at half strength when only a part of it is bought.
    local function taken(level)
        local n = picked and tonumber(qty:GetText())
        if not n or n <= level.through - level.count then
            return nil
        end
        return n < level.through and 0.5 or 1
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
    local showTable = listingTables(view, selectLot)
    local bidButton = button(bidForm, 413, 10, 153, "Bid", function()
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
    local price = label(bidForm, 575, 14, 119)
    price:SetJustifyH("RIGHT")
    price:SetWordWrap(false)
    local action = button(footer, 705, 9, 199, "Buyout", function()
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
    action.labelHeight = 33
    action:SetHeight(33)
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
        title:SetText(selected.title)
        title:SetTextColor(qualityColor(selected.id, selected.link))
        starIcon:SetVertexColor(unpack(selected.favorite and colors.amber or colors.muted))
        count:SetText(rows and string.format(L("%d available"), view.available) or "")
        empty:SetShown(#entries == 0)
        empty:SetText(view.pending and L("Loading auctions…") or status or L("No auctions found."))
        refresh:SetEnabled(not view.pending and not op and A.isOpen() or false)
        back:SetEnabled(true)
        form:SetShown(commodity)
        bidForm:SetShown(not commodity)
        check:SetShown(not commodity)
        local valid = ready and ready == D.forPurchase(selected.key, "browse")
        local other = op and op ~= sent
        local busy = op and op.state == "awaiting"
        local quoted = valid and sent and op == sent and op.state == "quoted"
        local reveal = view.reveal
        view.reveal = nil
        view.advice.show(rows ~= nil, busy or other or quoted)
        draw(entries, picked, quoted and op or valid and ready, quoted, commodity and taken or nil, reveal)
        local captionText, enabled = commodity and L("Buy") or L("Buyout"), false
        local message = status
        if valid and not other then
            if busy then
                captionText, message = L("Buying…"), L("Waiting for purchase confirmation.")
            elseif commodity then
                captionText, enabled = UI.buyState(ready)
                if quoted then
                    enabled = enabled and not T.confirmTooSoon()
                end
            else
                enabled = T.buyShown(ready)
            end
        end
        if commodity then
            local cost = quoted and op.cost or valid and ready.cost
            qty:SetEnabled(not busy and not other and rows and view.available > 0 or false)
            showCost(cost, valid and ready.qty)
            if quoted then
                message = UI.quoteText(op)
            elseif valid and not message then
                message =
                    string.format(L("Cheapest units first. Highest price per item %s."), U.tradeMoney(ready.maxUnit))
            end
        else
            checkPrice(rows, scope)
            local bid = picked and picked.bid
            local value = bid and bidValue()
            local canBid, why = F.Bids.canBid(selected.key, bid, value)
            bidInput:SetEnabled(bid and not op or false)
            if not canBid or not bidUntil or F.Engine.clock() > bidUntil or op then
                bidConfirm = nil
            end
            bidButton:SetEnabled(canBid and T.wayShown() or false)
            bidButton:SetText(bidConfirm and L("Confirm bid") or L("Bid"))
            minimum:SetText(
                bid and string.format(L("Next bid %s"), U.tradeMoney(bid.bid)) or picked and L("Buyout only") or ""
            )
            local amount = picked and picked.price
            price:SetText(money(amount))
            local width = price.GetUnboundedStringWidth and price:GetUnboundedStringWidth() or textWidth(price)
            if amount and width > 119 then
                price:SetText(U.tradeMoney(amount))
            end
            if bidConfirm then
                message = string.format(L("Place a bid of %s for one item?"), U.tradeMoney(bidConfirm))
            elseif bid and not canBid and not message then
                message = why == "values" and L("Bid at least the next bid and stay below the buyout.")
                    or listingMessage(why)
            elseif picked and not message then
                message = L("Each bid or buyout is for one auction.")
            end
        end
        action:SetText(captionText)
        action:SetEnabled(enabled and not other and not A.restricted() or false)
        feedback:SetText(#entries > 0 and message or "")
    end
    function view.close()
        release()
        selected, rows, picked, entries, atTime, view.pending = nil, nil, nil, {}, nil, nil
        view.frame:Hide()
    end
    function view.open(item, refreshing, units)
        if not item then
            return
        end
        release()
        selected, rows, picked, entries, atTime = item, nil, nil, {}, nil
        view.advice.read(item)
        scope = F.Engine.scope()
        commodity = item.key:sub(1, 2) == "c:"
        view.frame:Show()
        draw = showTable(commodity and "commodity" or "item")
        if not refreshing then
            qty:SetText(tostring(units or 1))
            checkQty:SetText(tostring(units or 1))
        end
        bidInput:SetText("")
        icon:SetTexture(S.icon(item.id))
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
                view.advice.read(selected, #entries > 0 and rows or nil, entries, scope)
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
    checkQty:SetScript("OnTextChanged", function()
        if selected and not commodity then
            checkPrice(rows, scope)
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
    -- Units and cheapest price of the auctions read last, nil until they are complete.
    function view.read()
        if rows then
            return view.available, entries[1] and entries[1].price or 0
        end
    end
    return view
end

-- How many pages of a name load by themselves while others wait for their turn.
local NAME_PAGES = 4
local function browseReplies(p, sameSearch, currentQuery, expired, clear)
    local function collect(groups, key, id, link, title, unit, count, version, itemKey, part)
        local g = groups[key]
        if not g then
            -- A previous scan can supply the original case and link for a
            -- learned ending. Its prices and quantities stay out of this page.
            local last = F.Scan.last
            local known = not link and last and last.scope == F.Engine.scope() and last.groups and last.groups[key]
            if known and U.linkName(known.link) then
                link = known.link
            end
            g = { id = id, link = link, name = title, version = version, itemKey = version or itemKey, rows = {} }
            groups[key] = g
        end
        g.rows[#g.rows + 1] = { unit = unit, qty = count, part = part }
    end
    -- Two names can find the same item: only the first one counts it.
    local function counted(r, row)
        local k = row.itemKey
        if not k then
            return false
        end
        local index = table.concat({ row.id, k.itemLevel or 0, k.itemSuffix or 0, k.battlePetSpeciesID or 0 }, ":")
        r.seen[index] = r.seen[index] or r.part
        return r.seen[index] ~= r.part
    end
    -- The answer to the name of this turn is told again from its first row: the other names keep theirs.
    local function dropPart(r)
        for key, g in pairs(r.groups) do
            for i = #g.rows, 1, -1 do
                if g.rows[i].part == r.part then
                    table.remove(g.rows, i)
                end
            end
            if #g.rows == 0 then
                r.groups[key] = nil
            end
        end
        for id, rows in pairs(r.waiting) do
            for i = #rows, 1, -1 do
                if rows[i].part == r.part then
                    table.remove(rows, i)
                end
            end
            if #rows == 0 then
                r.waiting[id] = nil
            end
        end
    end
    local function receive(live, row)
        if not A.matchesBrowse(row.id, p.spec, true, row.itemKey) then
            return
        end
        local key, link, title = A.browseIdentity(row)
        if key then
            collect(live.groups, key, row.id, link, title, row.minPrice, row.qty, nil, row.itemKey, row.part)
        elseif title and row.itemKey then
            local k = row.itemKey
            local index = "version:" .. row.id .. ":" .. (k.itemLevel or 0) .. ":" .. (k.itemSuffix or 0)
            collect(live.groups, index, row.id, nil, title, row.minPrice, row.qty, k, nil, row.part)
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
        p.arrived = p.arrived or ok
        local live = p.live
        local waiting = live and live.waiting[id]
        if not waiting or not sameSearch(live) then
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
        if not sameSearch(live) or p.inspecting or T.op then
            return
        end
        clear()
        p.inspecting, p.failure = v, nil
        local function inspected(_, rows, complete)
            if p.inspecting ~= v then
                return
            end
            p.inspecting = nil
            if live ~= p.live or not sameSearch(live) then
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
                        collect(live.groups, key, v.id, lot.link, title, lot.unit, lot.qty, nil, v.itemKey)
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
        local text = r.names[r.part]
        if not r.replaced or text == "" or #rows == 0 then
            return false
        end
        local before, now = U.fold(r.replaced), U.fold(text)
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
    -- The next name's turn, or the end of the search. `whole`: every page of this name is here.
    function p.turn(r, whole)
        r.partial = r.partial or not whole
        if r.part < #r.names then
            r.part, r.pages, r.received, r.wantMore, r.queued = r.part + 1, nil, nil, nil, true
        else
            p.request, r.full = nil, not r.partial
        end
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
            p.sent, r.replaced, r.replacedSpec = nil, nil, nil
            if r.part == 1 then
                r.groups, r.waiting, r.seen, r.unavailable, p.inspecting = {}, {}, {}, nil, nil
            else
                dropPart(r)
            end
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
        local top = first and r.part == 1
        r.at, r.wantMore, r.received = nil, nil, received
        r.pages = (r.pages or 0) + 1
        for _, row in ipairs(rows) do
            row.part = r.part
            if not counted(r, row) then
                receive(r, row)
            end
        end
        for _, row in ipairs(bidOnly or {}) do
            if A.kindOf(row.id) ~= "commodity" then
                A.rememberKey(row.itemKey)
                row.part = r.part
                if not counted(r, row) then
                    receive(r, row)
                end
            end
        end
        local whole = A.browseFull()
        if whole or r.part < #r.names and r.pages >= NAME_PAGES then
            p.turn(r, whole)
        elseif stalled then
            p.request = nil
            p.failure = L("The auction house is busy. Try again in a moment.")
        end
        if p.frame:IsShown() then
            p.search(false, not top, true)
        end
    end
end

local LEVEL_MATERIALS = 30 -- as many as still fit a look down the list

function UI.houseBuyPage()
    local p = page()
    p.inset, p.height = 55.5, 548.5
    p.spec = {}
    browseCategories(p)
    local saved = F.db.settings
    saved.favorites = saved.favorites or {}
    local fav = saved.favorites
    local q = field(p.frame, 286, 12, 701)
    q:SetHeight(33)
    q:SetTextInsets(12, 8, 0, 0)
    theme.searchControl(q, "query")
    local ghost = label(q, 12, 5.5, 230, L("Search"))
    ghost:SetFontObject(theme.text("ForeverFlipSearchHint", 12, colors.dim))
    q.ghost = ghost
    q:SetScript("OnTextChanged", function(self)
        local field = rawget(self, "ffField") -- none under ElvUI or EllesmereUI
        ghost:SetShown((self:GetText() or "") == "" and not (field and field.typing))
        -- A search started together with its text (a Shift-click) hears of that text a frame later.
        if p.request and p.request.text ~= (self:GetText() or "") then
            p.request = nil
        end
    end)
    local linking = IsShiftKeyDown and (ChatFrameUtil and ChatFrameUtil.InsertLink or ChatEdit_InsertLink)
    local hint = label(
        p.frame,
        480,
        669,
        681,
        L(
            linking and "Right click items to favorite them • Shift click a row to link it"
                or "Right click items to favorite them"
        )
    )
    hint:SetFontObject(theme.text("ForeverFlipBrowseHint", 11, colors.dim))
    hint:SetJustifyH("RIGHT")
    local footer = panel(p.frame, 245, 612.5, 916, 51)
    local info = label(footer, 12, 15, 565)
    info:SetFontObject(theme.bodyFont())
    local data, chosen, detail = {}, nil, nil
    -- What the open item's own auctions told, by key: the list counted them in its browse, or before the
    -- answer to it in the last full scan, and showed another number after Back.
    p.read = {}
    local function keepRead(v)
        local count, price = detail.read()
        if not count then
            return
        end
        p.read[v.key] = { count = count, price = price }
        for i = #data, 1, -1 do
            if data[i] == v and count < (p.minimum or 1) then
                table.remove(data, i)
            end
        end
        v.count, v[3], v.values[3] = count, count, count
        v.price, v[1], v.values[1] =
            price, price > 0 and money(price) or L("Bid only"), price > 0 and price or math.huge
        p.resort = true
    end
    p.stars = next(fav) ~= nil
    local favoriteIcon, favoriteBorder
    local function clear()
        p.inspecting = nil
        if detail then
            detail.close()
            detail.favoriteChanged = nil
        end
        chosen = nil
    end
    local function choose(v, b)
        if v.version then
            if b == "LeftButton" then
                p.inspect(v)
            end
            return
        end
        if linking and IsShiftKeyDown() then
            local link = v.link
            if not U.linkName(link) then
                -- The link came before the game had loaded the item, with no name in it.
                link = select(2, U.itemInfo(link or v.id))
            end
            if v.key:sub(1, 2) == "g:" and F.AH.keyFor(v.id, link) ~= v.key then
                return
            end
            p.linked = nil
            if link and (F.Compat.insertLink(link) or p.linked) then
                return
            end
        end
        if b == "RightButton" then
            if v.favorite then
                fav[v.favorite] = nil
            else
                fav[v.key] = true
            end
            p.search()
            return
        end
        p.openListings(v)
    end
    local draw = list(p, 245, 916, {
        { "Price", 0, 164, "RIGHT" },
        { "Name", 164, 590, "LEFT", item = true, narrow = 480 },
        { "Available", 754, 162, "RIGHT" },
        -- Between the two, as in the game's own Buy tab.
        { "Level", 644, 110, "RIGHT", extra = true },
    }, choose)
    p.sort = 1
    -- The favorites have a table of their own, with what each is worth. It sorts and scrolls by itself.
    local all = p.listFrame
    local watch = setmetatable({ sort = 1, offset = 0 }, { __index = p })
    local drawWatch = list(watch, 245, 916, {
        { "Price", 0, 140, "RIGHT" },
        { "Name", 140, 300, "LEFT", item = true },
        { "Available", 440, 106, "RIGHT" },
        { "Buy up to", 546, 138, "RIGHT" },
        { "Sells at", 684, 138, "RIGHT" },
        { "Pays", 822, 94, "LEFT" },
    }, choose)
    function watch.paint(v, cells)
        cells[1]:SetTextColor(unpack(v.pays and colors.green or v.checkedAt and colors.white or colors.dim))
        cells[6]:SetTextColor(unpack(colors.green))
    end
    -- What the favorites and the shopping list are worth: their live prices come from one check of them all
    -- (Shopping.checkList), and only those say that an item pays.
    local function judge()
        local now = F.Engine.clock()
        local history = F.Data.market(F.db, F.Engine.scope()).history
        local paying, old = 0, false
        for _, v in ipairs(data) do
            if v.key and not v.version then
                local price = v.price > 0 and v.price or nil
                if not v.verdict or v.judged ~= price then
                    v.judged = price
                    v.verdict = F.Shopping.verdict(v.key, { price = price, own = v.own }, history, now)
                end
                local fresh = v.checkedAt and now - v.checkedAt <= D.FRESH
                old = old or v.checkedAt and not fresh
                v.pays = fresh and v.verdict.pays or nil
                paying = paying + (v.pays and 1 or 0)
            end
            local w = v.verdict or {}
            v[4], v[5], v[6] = money(w.buyUpTo), money(w.sells), v.pays and L("Pays") or ""
            -- A figure that is not known stands last in both directions.
            local none = watch.desc and -1 or math.huge
            v.values[4], v.values[5], v.values[6] = w.buyUpTo or none, w.sells or none, v.pays and 1 or 0
        end
        return paying, old
    end
    local checkButton, levelButton
    -- The materials the button starred are marked so, and only those are taken off by it.
    local function levelled()
        for _, how in pairs(fav) do
            if how == "levelling" then
                return true
            end
        end
        return false
    end
    local function levelMaterials()
        local failure
        if levelled() then
            for key, how in pairs(fav) do
                if how == "levelling" then
                    fav[key] = nil
                end
            end
        else
            local market = F.Data.market(F.db, F.Engine.scope())
            local keys = F.Levelling.materials(market.history, F.Engine.clock(), LEVEL_MATERIALS)
            for _, key in ipairs(keys) do
                fav[key] = fav[key] or "levelling"
            end
            failure = #keys == 0 and L("Not enough sales seen yet.") or nil
        end
        p.search()
        p.failure = failure or p.failure
        p.refresh()
    end
    local function checkList()
        local wanted = F.Shopping.watchKeys(fav)
        local asked = {}
        for _, key in ipairs(wanted) do
            asked[key] = true
        end
        local started = F.Shopping.checkList(wanted, function(answer)
            p.checking = nil
            if answer then
                answer.asked = asked
                p.answer, p.read, p.failure = answer, {}, nil
            else
                p.failure = L("The auction house is busy. Try again in a moment.")
            end
            if p.frame:IsShown() then
                p.search(false, true, true)
            end
        end)
        if started then
            p.checking, p.failure = F.Shopping.lookup, nil
        end
        p.refresh()
    end
    function p.openListings(v, qty)
        clear()
        chosen = v
        if not detail then
            detail = buyListings(p, fav, function()
                local changed = detail.favoriteChanged
                keepRead(chosen)
                clear()
                if changed then
                    p.search(false, true, true)
                else
                    p.refresh()
                end
                UI.common.transition(p.frame, "tab", p.listFrame)
            end)
        end
        detail.open(v, nil, qty)
        p.refresh()
        UI.common.transition(p.frame, "tab", detail.frame)
    end
    -- Another page sends the player to an item's auctions, with the units it asks to buy.
    function p.openItem(key, qty)
        local item = U.parseKey(key)
        local g = F.Scan.last and F.Scan.last.groups and F.Scan.last.groups[key]
        local v =
            { "", "", 0, key = key, id = item.id, link = g and g.link, price = 0, count = 0, values = { 0, "", 0 } }
        for saved, active in pairs(fav) do
            if active and U.currentKey(saved) == key then
                v.favorite = saved
            end
        end
        setTitle(v)
        p.openListings(v, qty)
    end
    function p.extra()
        return not p.stars and A.DETAILS[p.spec.class] or nil
    end
    function p.detail(v, cached)
        if v.detail == nil then
            v.detail = A.browseDetail(v.id, v.itemKey, cached)
        end
        return v.detail
    end
    local filters, recent
    -- Its rows stay on the page while the search line does, also through a look at another tab. Another browse
    -- (the sniper's, another addon's) ends only what the server can still be asked for: the rest of its pages.
    local function sameSearch(request)
        return request and request.text == (q:GetText() or "") and request.scope == F.Engine.scope()
    end
    local function currentQuery(request)
        -- A next name still to be sent has nothing to lose to another browse.
        return sameSearch(request) and (request.serial == A.browseSerial or request.queued and request.part > 1)
    end
    local function send(r)
        r.queued = nil
        local previous, text = p.sent, r.names[r.part]
        if A.playerBrowse(text, p.spec) then
            r.serial, r.at = A.browseSerial, F.Engine.clock()
            if previous and r.at - previous.at <= F.Shopping.LOOKUP_TIMEOUT then
                r.replaced = previous.text
                r.replacedSpec = previous.spec
            end
            p.sent = { text = text, at = r.at, spec = A.browseSpec(p.spec) }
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
        if chosen then
            r.wantMore = nil -- the next page waits for Back, and that is not the server's delay
        end
        if not currentQuery(r) then
            p.request = nil
            if sameSearch(r) and r.part < #r.names then
                p.failure = L("The auction house is busy. Try again in a moment.")
            end
        elseif expired(r) then
            p.request = nil
            p.failure = L("The auction house is busy. Try again in a moment.")
        elseif r.queued then
            if not chosen and not F.Shopping.lookup and T.wayReady() and T.wayFree() then
                send(r)
            end
        elseif r == p.live and r.part < #r.names then
            p.more(true)
        end
    end
    local function searching()
        local r = p.request
        return L("Search") .. "…" .. (r and #r.names > 1 and " " .. r.part .. "/" .. #r.names or "")
    end
    function p.refresh()
        if p.soon and p.soon.due and not chosen then
            p.newSearch(true)
            return
        end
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
        if p.arrived then
            p.arrived = nil
            for _, v in ipairs(data) do
                if v.unnamed then
                    setTitle(v, p.extra() == "Level")
                    p.resort = true
                end
            end
        end
        favoriteIcon:SetVertexColor(unpack(p.stars and colors.amber or colors.muted))
        if favoriteBorder then
            favoriteBorder(p.stars)
        end
        p.listFrame = p.stars and watch.listFrame or all
        all:SetShown(not chosen and not p.stars)
        watch.listFrame:SetShown(not chosen and p.stars)
        footer:SetShown(not chosen)
        if p.checking and p.checking ~= F.Shopping.lookup then
            p.checking = nil -- the auction house closed before the answer
        end
        checkButton:SetShown(p.stars)
        levelButton:SetShown(p.stars and not A.isRetail())
        if p.stars then
            checkButton:SetEnabled(not F.Shopping.listBusy() and F.Shopping.watching(fav))
            levelButton:SetText(L(levelled() and "Remove levelling materials" or "Add levelling materials"))
        end
        hint:SetShown(not chosen)
        if chosen then
            detail.refresh()
            return
        end
        local paying, old
        if p.stars then
            paying, old = judge()
            if p.resort then
                p.resort, watch.resort = nil, true
            end
            drawWatch(data)
        else
            draw(data)
        end
        if p.checking then
            local done = (p.checking.part - 1) * F.Shopping.LIST_KEYS
            info:SetText(string.format(L("Checking prices %d/%d"), done, #p.checking.keys))
            return
        end
        if p.inspecting then
            info:SetText(L("Loading item data…"))
            return
        end
        if #data == 0 or (not chosen and p.failure) then
            local waiting = p.request and not p.live or p.live and next(p.live.waiting)
            -- Local filters (especially favorites and quantity) can hide an
            -- entire server page. No scrollbar is available in an empty list.
            if not waiting and #data == 0 and p.request and p.live == p.request and (not p.stars or next(fav)) then
                p.more(true)
                waiting = p.request and (p.request.at or p.request.wantMore or p.request.queued)
            end
            info:SetText(
                waiting and searching()
                    or p.failure
                    or p.live and p.live.unavailable and L("Item data unavailable. Try searching again.")
                    or p.empty
                    or ""
            )
            return
        end
        local r = p.request
        if r and (not p.live or #r.names > 1 and (r.queued or r.at or r.part < #r.names)) then
            info:SetText(searching()) -- until the answer these rows are the last full scan's
            return
        end
        if p.stars and p.answer then
            info:SetText(
                old and L("These prices are over 5 minutes old. Check the list again.")
                    or string.format(L("Checked %d items • %d worth buying now"), #p.answer.keys, paying)
            )
            return
        end
        info:SetText(
            UI.C.dim
                .. L(
                    not p.live
                            and A.canBrowse()
                            and (p.stars and "Saved prices • press Check my list to see live ones" or "Saved prices • press Search to see live ones")
                        or p.stars and "Favorites • select an item to buy it"
                        or p.live and p.live == p.request and "Select an item to buy • scroll down to load the rest of the counts with +"
                        or "Select an item to buy"
                )
                .. "|r"
        )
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
        if p.answer and p.answer.scope ~= F.Engine.scope() then
            p.answer = nil
        end
        local answer = p.stars and p.answer or nil
        local live = p.live
        if sameSearch(live) then
            groups = live.groups
        else
            p.live = nil
        end
        local wanted = {}
        for i, one in ipairs(namesIn(q:GetText() or "")) do
            wanted[i] = U.searchText(one)
        end
        local query = table.concat(wanted)
        local function named(title)
            title = U.searchText(title or "")
            for _, one in ipairs(wanted) do
                if title:find(one, 1, true) then
                    return true
                end
            end
            return false
        end
        local unknown, kept = false, false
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
        -- `listed`: an item of the player's own list, which stays in the table with no auction to show.
        local function add(k, g, price, count, listed)
            local read = p.read[k]
            if read then
                price, count = read.price, read.count
            end
            local favorite = byKey[k]
            if p.stars and not favorite and not listed and not (g.version and gear[g.id]) then
                return
            end
            local absent = listed and not price
            if absent and not p.minimum then
                price, count = 0, 0
            end
            if not price or not count or count < (p.minimum or 1) and not absent then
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
            if not p.live and not named(known(g)) then
                return
            end
            local v = {
                price > 0 and money(price) or absent and "—" or L("Bid only"),
                "",
                count,
                checkedAt = g.checkedAt,
                own = not read and g.own or nil,
                id = g.id,
                link = g.link,
                name = g.name,
                version = g.version,
                itemKey = g.itemKey,
                favorite = favorite,
                key = k,
                price = price,
                count = count,
                values = { price > 0 and price or math.huge, "", count },
            }
            setTitle(v, p.extra() == "Level")
            data[#data + 1] = v
        end
        p.updateCounts(groups)
        local function saved(k, g)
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
            return price or (count > 0 and 0 or nil), count
        end
        for _, k in ipairs(answer and F.Shopping.watchKeys(fav) or {}) do
            local item, low, g = U.parseKey(k), answer.prices[k], groups[k]
            if answer.asked[k] then
                local e = F.Shopping.saved(k)
                local title = low and low.name or g and g.name or e and e.name
                if item.kind == "gear" and not item.level then
                    title = S.nameOf(k, nil, title) -- a numbered key says no ending
                    title = U.linkName(title) or title
                end
                add(k, {
                    id = item.id,
                    link = low and low.link or g and g.link,
                    name = title,
                    own = low and low.own,
                    checkedAt = answer.at,
                }, low and low.price, low and low.qty, true)
            elseif g then
                add(k, g, saved(k, g)) -- starred since the check
            end
        end
        for k, g in pairs(answer and {} or groups) do
            add(k, g, saved(k, g))
        end
        for _, d in ipairs(answer and {} or D.list) do
            if not p.live and not groups[d.key] and d.qty > 0 then
                -- The column shows the lowest price, as an answer does, and not the average of the deal.
                local low
                for _, lot in ipairs(d.lots or {}) do
                    low = math.min(low or lot.unit, lot.unit)
                end
                add(d.key, d, low or math.ceil(d.cost / d.qty), d.qty)
            end
        end
        if chosen and not kept then
            clear()
        end
        if online and A.canBrowse() and (not p.spec.rarities or next(p.spec.rarities)) then
            local text = q:GetText() or ""
            p.request = {
                text = text,
                names = namesIn(text),
                part = 1,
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
            p.offset, watch.offset = 0, 0
        end
        if unknown then
            p.empty = L("Filters unavailable")
        elseif
            p.live
            or not A.canBrowse()
                and (p.spec.sub or p.spec.rarities or p.minimum or p.spec.minLevel or p.spec.maxLevel or p.spec.usable or p.spec.uncollected or query ~= "")
        then
            p.empty = L("No items found")
        elseif p.stars and F.Shopping.watching(fav) then
            p.empty = L("Press Check my list to see live prices.")
        else
            p.empty = L("Enter an item name or press Search to browse live auctions.")
        end
        p.refresh()
    end
    function p.newSearch(keepFilters)
        p.soon = nil
        if filters and not keepFilters then
            filters:Hide()
        end
        p.remember(q:GetText() or "")
        p.request, p.live, p.failure, p.read = nil, nil, nil, {}
        p.search(true)
    end
    -- One query after the last of several clicks and digits: the server takes about one a second. An
    -- open item stays open, and the list is searched again when the player goes back to it.
    function p.searchSoon()
        if not (C_Timer and C_Timer.After) then
            p.newSearch(true)
            return
        end
        local ticket = {}
        p.soon = ticket
        C_Timer.After(0.4, function()
            ticket.due = true
            if p.soon == ticket and p.frame:IsVisible() then
                p.refresh()
            end
        end)
    end
    function p.more(automatic)
        local r = p.request
        if not currentQuery(r) or r ~= p.live or r.at or r.queued or chosen or p.inspecting then
            return
        end
        if A.browseFull() then
            p.turn(r, true)
            r.redraw = true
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
            if p.frame:IsShown() then
                p.refresh()
            end
        end
    end
    browseReplies(p, sameSearch, currentQuery, expired, clear)
    local favorites = button(p.frame, 245, 12, 33, "", function()
        filters:Hide()
        p.stars = not p.stars
        p.search()
    end)
    favorites:SetSize(33, 33)
    favoriteBorder = theme.searchControl(favorites, "star")
    favoriteIcon = favorites:CreateTexture(nil, "OVERLAY")
    theme.asset(favoriteIcon, "favorite")
    favoriteIcon:SetSize(16, 16)
    favoriteIcon:SetPoint("CENTER")
    UI.tip(favorites, nil, "Shows only your favorite items.")
    checkButton = button(footer, 0, 10, 120, "Check my list", checkList)
    checkButton:SetSize(math.max(120, math.ceil(UI.labelWidth(checkButton)) + 28), 31)
    checkButton:ClearAllPoints()
    checkButton:SetPoint("TOPRIGHT", footer, "TOPRIGHT", -12, -10)
    UI.tip(
        checkButton,
        nil,
        "Asks the auction house for the lowest price of every favorite item and of your shopping list. Pays marks the ones no dearer than the price worth paying."
    )
    levelButton = button(footer, 0, 10, 120, "Remove levelling materials", levelMaterials)
    local widest = UI.labelWidth(levelButton)
    levelButton:SetText(L("Add levelling materials"))
    levelButton:SetSize(math.max(120, math.ceil(math.max(widest, (UI.labelWidth(levelButton)))) + 28), 31)
    levelButton:ClearAllPoints()
    levelButton:SetPoint("TOPRIGHT", checkButton, "TOPLEFT", -8, 0)
    UI.tip(
        levelButton,
        nil,
        "Stars the materials that sell in this house and that levelling players buy. Press again to take off the ones it starred."
    )
    local search = button(p.frame, 1095, 12, 66, "Search", function()
        p.stars = false
        p.newSearch()
    end)
    search:SetSize(66, 33)
    theme.variant(search, "primary", true)
    theme.searchControl(search, "search")
    UI.tip(search, nil, "To search for several items at once, type their names with ; between them.")
    q:SetScript("OnEnterPressed", function()
        q:ClearFocus()
        p.stars = false
        p.newSearch()
    end)
    -- Shift-click on an item (the bags, a chat link, a list) while this tab is open: its name goes
    -- into the search line and the tab searches for it. The name is the link's text, as the Simple
    -- window's lookup sends it, so gear keeps its ending and the reply shows its versions (View
    -- variants) as for a typed name. The game has already offered the link to the field being typed in
    -- (a chat line, a macro, the profession search); a link one of them took is not searched for.
    F.Compat.onInsertLink(function(link)
        if type(link) ~= "string" or not p.frame:IsVisible() or F.Compat.linkTaken() then
            return
        end
        if not (link:find("|Hitem:", 1, true) or link:find("|Hbattlepet:", 1, true)) then
            return
        end
        local text = U.linkName(link)
        if not text or text == "" then
            return
        end
        p.linked = true
        F.Compat.keepStack()
        q:SetText(text)
        if q.SetCursorPosition then
            q:SetCursorPosition(#text)
        end
        p.stars = false
        p.newSearch()
    end)
    filters = browseFilters(p)
    recent = recentSearches(p, q)
    -- Simple's explicit item lookup needs a clean search. Remember the previous
    -- Buy view until the player chooses a category or applies different filters.
    function p.findItem(text)
        p.beforeLookup = p.beforeLookup
            or {
                text = q:GetText(),
                stars = p.stars,
                spec = p.spec,
                minimum = p.minimum,
                restoreCategories = p.suspendCategories(),
            }
        p.spec, p.minimum, p.stars = {}, nil, false
        p.updateFilterIndicator()
        q:SetText(text)
        q:ClearFocus()
        p.newSearch()
    end
    function p.forget()
        p.soon, p.request, p.live, p.failure, p.read, p.answer = nil, nil, nil, nil, {}, nil
    end
    -- Another tab opens. The answer stays for the way back: without it the page showed the last scan and the
    -- average price of a found deal as if they were on sale now.
    function p.reset()
        clear()
        filters:Hide()
        recent:Hide()
        p.failure = nil
        if not p.live then
            p.read = {}
        end
        local previous = p.beforeLookup
        p.beforeLookup = nil
        if previous and not p.stars then
            p.forget() -- a lookup asks without the filters that come back here
            previous.restoreCategories()
            p.spec, p.minimum, p.stars = previous.spec, previous.minimum, previous.stars
            p.updateFilterIndicator()
            q:SetText(previous.text)
        end
    end
    return p
end
