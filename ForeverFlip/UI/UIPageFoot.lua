-- What stands under a page's table: the table's own foot with its totals and pages, and the action
-- bar at the bottom of the page.
local UI = ForeverFlip.UI
local S = UI.shared
local F, L, text, button = S.F, S.L, S.text, S.button

UI.TABLE_FOOT, UI.QUIET_FOOT = 34.25, 29

-- One figure of the foot: a caption and its value. `spec`: the caption (nil for the number of rows,
-- which reads "24 items") and the colour of the value.
local function moneyCell(foot, spec, hidden)
    local T = UI.theme
    local cell = CreateFrame("Frame", nil, foot)
    cell:SetHeight(UI.TABLE_FOOT)
    local label, value = text(cell, "GameFontHighlightSmall"), text(cell, "GameFontHighlightSmall")
    label:SetFontObject(T.text("ForeverFlipFootLabel", 11.4, T.rgb.soft))
    label:SetPoint("LEFT", 0, T.TEXT_LIFT)
    label:SetText(spec[1] or "")
    value:SetFontObject(T.text("ForeverFlipFootValue", 11.4, T.rgb.soft))
    cell.label, cell.value = label, value
    local note = ""
    cell.sub = {
        GetText = function()
            return note
        end,
    }
    local rest = spec[2] and T.rgb[spec[2]]
    function cell.fit()
        local function width(fs)
            local shown = fs:GetText()
            return shown and shown ~= "" and tonumber((fs:GetStringWidth())) or 0
        end
        local caption = width(label)
        local gap = caption > 0 and 8.7 or 0
        value:SetPoint("LEFT", caption + gap, T.TEXT_LIFT)
        cell:SetWidth(math.max(1, math.ceil(caption + gap + width(value))))
    end
    -- `about` says in the hover what the figure counts.
    function cell:set(shown, color, about)
        note = about or ""
        if type(shown) == "number" then
            shown = UI.countItems(shown)
        end
        value:SetText(shown)
        local c = color or rest or T.rgb.soft
        value:SetTextColor(c[1], c[2], c[3])
        cell.fit()
    end
    cell:SetShown(not hidden)
    return cell
end

function UI.countItems(count)
    return count == 1 and L("1 item") or string.format(L("%d items"), count)
end

-- The hover of the foot's last figure ends with the figures the line itself leaves out.
local function figureTip(cell, more)
    UI.hoverOnly(cell)
    cell:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText((self.label:GetText() or "") .. "  " .. (self.value:GetText() or ""), 1, 1, 1)
        local note = self.sub:GetText()
        if note ~= "" then
            GameTooltip:AddLine(note, 0.8, 0.8, 0.8, true)
        end
        for _, other in ipairs(more) do
            GameTooltip:AddDoubleLine(other.label:GetText(), other.value:GetText() or "", 0.8, 0.8, 0.8, 1, 1, 1)
            local about = rawget(other, "note") or other.sub:GetText()
            if about ~= "" then
                GameTooltip:AddLine(about, 0.8, 0.8, 0.8, true)
            end
        end
        UI.tipShow(GameTooltip)
    end)
    cell:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

-- An arrow that turns pages: `click` answers it, `b.paint(false)` shows whether there is a page left.
function UI.pagerArrow(parent, name, click)
    local T = UI.theme
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(26.3, 26.3)
    local glyph = b:CreateTexture(nil, "ARTWORK")
    T.asset(glyph, "icon-" .. name, 14.9, 14.9)
    glyph:SetPoint("CENTER")
    local function paint(hover)
        local on = b:IsEnabled()
        local c = on and hover and T.rgb.word or T.rgb.white
        glyph:SetVertexColor(c[1], c[2], c[3], on and 1 or 0.5)
    end
    b.paint = paint
    b:SetScript("OnClick", function()
        F.Engine.input()
        click()
    end)
    b:SetScript("OnEnter", function()
        paint(true)
    end)
    b:SetScript("OnLeave", function()
        paint(false)
    end)
    return b
end

-- The first row of the page before (`step` -1) or after (1) the rows at `offset`. The last page ends
-- with the last row and so can start between two pages: the way back goes by whole pages all the same,
-- and page 2 shows the rows it showed on the way there.
function UI.pageStart(offset, size, total, step)
    local at = offset / size
    local page = step < 0 and math.ceil(at) or math.floor(at)
    return math.max(0, math.min(math.max(0, total - size), (page + step) * size))
end

-- The line under the rows of `tables`, which share the card `list`: how many rows there are, the
-- page's own figures (`specs`: a caption and the colour of its value) and the pages at the right.
-- The first `visible` figures are on the line, the hover of the last of them has the rest.
function UI.tableFoot(list, tables, specs, visible)
    local T = UI.theme
    local foot = CreateFrame("Frame", nil, list)
    local height = visible == 1 and UI.QUIET_FOOT or UI.TABLE_FOOT
    foot:SetHeight(height)
    foot:SetPoint("BOTTOMLEFT", list, "BOTTOMLEFT", 1, 1)
    foot:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -1, 1)
    local rule = T.rect(foot, "ARTWORK", 0, T.rgb.line)
    T.panelRule(rule, foot, 0)
    foot.rule = rule
    list.footerHeight = height
    list.foot = foot

    local pages = text(foot, "GameFontHighlightSmall")
    pages:SetFontObject(T.text("ForeverFlipFootValue", 11.4, T.rgb.soft))
    local shown
    local function arrow(name, step)
        return UI.pagerArrow(foot, name, function()
            if shown then
                shown.turn(step)
            end
        end)
    end
    foot.prev, foot.next = arrow("chevron-left", -1), arrow("chevron-right", 1)
    foot.next:SetPoint("RIGHT", foot, "RIGHT", -12.3, 0)
    pages:SetPoint("RIGHT", foot.next, "LEFT", -8.8, T.TEXT_LIFT)
    foot.prev:SetPoint("RIGHT", pages, "LEFT", -8.8, -T.TEXT_LIFT)
    foot.pages = pages

    foot.tiles = {}
    local count = specs == nil
    specs, visible = specs or { {} }, visible or 3
    local more = {}
    for i, spec in ipairs(specs) do
        local hidden = i > visible
        local cell = moneyCell(foot, spec, hidden)
        if hidden then
            more[#more + 1] = cell
        else
            cell:SetPoint(
                "LEFT",
                i == 1 and foot or foot.tiles[i - 1],
                i == 1 and "LEFT" or "RIGHT",
                i == 1 and 12.3 or 8.8,
                0
            )
        end
        foot.tiles[i] = cell
    end
    local final = math.min(visible, #specs)
    for i = 1, final do
        figureTip(foot.tiles[i], i == final and more or {})
    end
    foot.count = foot.tiles[1].value
    -- What the page adds after its figures.
    foot.note = text(foot, "GameFontHighlightSmall")
    foot.note:SetFontObject(T.text("ForeverFlipFootLabel", 11.4, T.rgb.soft))
    foot.note:SetPoint("LEFT", foot.tiles[final], "RIGHT", 8.8, T.TEXT_LIFT)
    foot.note:SetPoint("RIGHT", foot.prev, "LEFT", -12, T.TEXT_LIFT)
    foot.note:SetJustifyH("LEFT")
    foot.note:SetWordWrap(false)

    function foot.update(t)
        shown = t
        local total, size = t.total or 0, math.max(1, t.size)
        local last = math.max(1, math.ceil(total / size))
        local offset = t.offset or 0
        -- The last page ends with the last row, so it can overlap the one before it.
        local page = offset >= total - size and last or math.min(last, math.floor(offset / size + 0.5) + 1)
        pages:SetText(page .. " / " .. last)
        foot.prev:SetEnabled(offset > 0)
        -- The auction house sends a long answer in parts, so its last row here need not be the end.
        local further = rawget(t, "more")
        foot.next:SetEnabled(offset < total - size or further ~= nil and further())
        foot.prev.paint(false)
        foot.next.paint(false)
        T.panelRule(rule, foot, 0)
        if count then
            foot.tiles[1]:set(total)
        end
    end
    for _, t in ipairs(tables) do
        t.foot = foot
    end
    return foot
end

-- The action bar of a page that has a chart: buttons at both ends and, between them, one line that
-- says what the page needs from the player (`bar.say`).
function UI.actionBar(page)
    local T = UI.theme
    local bar = CreateFrame("Frame", nil, page)
    bar:SetPoint("BOTTOMLEFT")
    bar:SetPoint("BOTTOMRIGHT")
    bar:SetHeight(UI.PAGE_FOOT)
    T.panel(bar, T.rgb.panel, T.rgb.line)
    local middle = CreateFrame("Frame", nil, bar)
    middle:SetHeight(UI.PAGE_FOOT - 2)
    bar.middle = middle
    bar.text = text(middle, "GameFontHighlightSmall")
    bar.text:SetFontObject(T.text("ForeverFlipBarNote", 11.4, T.rgb.muted))
    bar.text:SetPoint("LEFT", 0, T.TEXT_LIFT)
    bar.text:SetPoint("RIGHT", 0, T.TEXT_LIFT)
    bar.text:SetJustifyH("LEFT")
    bar.text:SetWordWrap(false)
    UI.hoverOnly(middle)
    local full
    -- `quiet`: the message is not on the bar, only in the hover of the buttons it belongs to.
    function bar.say(message, quiet)
        bar.text:SetShown(not quiet)
        if message == full then
            return
        end
        full = message
        bar.text:SetText(((message or ""):gsub("\n.*", "")))
        UI.tip(middle, nil, message, "ANCHOR_TOP")
    end
    return bar
end

-- A tooltip of figures, one to a line. `card`: title, lead (what a click does) and rows, each
-- { label, value }, { note, tone = "warn", "bad" or "dim" } or { gap = true }.
local TONES = { warn = { 1, 0.7, 0.3 }, bad = { 1, 0.4, 0.4 }, dim = { 0.65, 0.65, 0.7 } }
function UI.common.showCard(owner, card)
    local tip = GameTooltip
    tip:SetOwner(owner, "ANCHOR_TOP")
    tip:SetText(card.title, 1, 0.82, 0, 1, true)
    if card.lead then
        tip:AddLine(card.lead, 1, 1, 1, true)
    end
    local gap = card.lead ~= nil
    for _, row in ipairs(card.rows or {}) do
        if row.gap then
            gap = true
        else
            if gap then
                tip:AddLine(" ")
                gap = false
            end
            if row[2] then
                tip:AddDoubleLine(row[1], row[2], 0.75, 0.75, 0.8, 1, 1, 1)
            else
                local c = TONES[row.tone] or { 1, 1, 1 }
                tip:AddLine(row[1], c[1], c[2], c[3], true)
            end
        end
    end
    UI.tipShow(tip)
end

local function showHover(self, read)
    local said = read()
    if type(said) == "table" then
        UI.common.showCard(self, said)
    elseif said and said ~= "" then
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(said, 1, 1, 1, 1, true)
        UI.tipShow(GameTooltip)
    end
end

-- The figures under the pointer change with a check or a quote: draws the open tooltip of `b` again.
function UI.common.renewHover(b)
    local read = rawget(b, "ffHover")
    if read and GameTooltip and GameTooltip:IsShown() and GameTooltip:IsOwned(b) then
        showHover(b, read)
    end
end

-- The hover of a bar's button or line: `read` gives its text or its card (UI.common.showCard) when
-- the pointer comes. A line lets the clicks through; a button keeps its own (UI.hoverOnly turned Buy,
-- Check price and Post off).
function UI.barHover(b, read)
    b.ffHover = read
    if b.IsObjectType and b:IsObjectType("Button") then
        b:SetMotionScriptsWhileDisabled(true)
    else
        UI.hoverOnly(b)
    end
    b:HookScript("OnEnter", function(self)
        if GameTooltip then
            showHover(self, read)
        end
    end)
    b:HookScript("OnLeave", function(self)
        if GameTooltip and GameTooltip:IsOwned(self) then
            GameTooltip:Hide()
        end
    end)
end

-- One button of an action bar: a padding of 12 at each side of its caption, and at least 87 wide,
-- the page's own action 118.
function UI.barButton(b, primary)
    b.labelHeight, b.labelPad = UI.PAGE_ROW, 24.6
    b.minWidth = primary and 117.6 or UI.PAGE_BUTTON
    b:SetHeight(UI.PAGE_ROW)
    if b.fitWidth then
        b.fitWidth()
    end
    if primary and UI.theme.variant then
        UI.theme.variant(b, "primary", true)
    end
    return b
end

-- A button over a list, 28 high, with an icon when it has one.
function UI.listButton(b, iconName)
    if iconName then
        UI.theme.buttonIcon(b, iconName)
    end
    b.labelHeight, b.labelPad, b.minWidth = 28.1, iconName and 45.6 or 24.6, 40
    b.fitWidth()
    return b
end

-- The foot of an account of your trades (By item, Journal and profit): a line across the card, sums in
-- small type and buttons of one width at its lower right. `foot.line(y, colour)` adds a line of text
-- `y` under the top edge.
UI.LEDGER_ROW = 27.2
UI.LEDGER_SIZE = { row = 33.4, head = 30.3, pad = 7.9, even = true }
function UI.ledgerFoot(p, height)
    local T = UI.theme
    local foot = CreateFrame("Frame", nil, p)
    foot:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 1, 1)
    foot:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -1, 1)
    foot:SetHeight(height)
    local rule = T.rect(foot, "ARTWORK", 0, T.rgb.line)
    T.panelRule(rule, foot, 0)
    foot.rule = rule
    function foot.line(colour)
        local fs = text(foot, "GameFontHighlightSmall")
        fs:SetFontObject(T.text("ForeverFlipLedger" .. (colour == T.rgb.muted and "Note" or ""), 10.5, colour))
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        return fs
    end
    -- The buttons from the right edge inwards, 9 over the bottom.
    function foot.buttons(...)
        local near
        for _, b in ipairs({ ... }) do
            b.labelHeight, b.labelPad, b.minWidth = UI.LEDGER_ROW, 24.6, 101
            b:SetHeight(UI.LEDGER_ROW)
            b.fitWidth()
            b:ClearAllPoints()
            if near then
                b:SetPoint("RIGHT", near, "LEFT", -6.2, 0)
            else
                b:SetPoint("BOTTOMRIGHT", foot, "BOTTOMRIGHT", -10.5, 8.8)
            end
            near = b
        end
        return near
    end
    return foot
end

-- The actions a page needs less often, in a small menu over the bar, behind a button of three dots.
-- The button is there while one of `list` is.
function UI.barMenu(bar, list)
    local T = UI.theme
    local toggle = button(bar, "", UI.PAGE_ROW)
    toggle.fitWidth, toggle.labelHeight = nil, UI.PAGE_ROW
    toggle:SetSize(UI.PAGE_ROW, UI.PAGE_ROW)
    for i = -1, 1 do
        local dot = T.rect(toggle, "OVERLAY", 0, T.rgb.soft)
        dot:SetSize(2.6, 2.6)
        dot:SetPoint("CENTER", i * 5, 0)
    end
    UI.tip(toggle, "More actions", nil, "ANCHOR_TOP")
    local menu = CreateFrame("Frame", nil, bar)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    T.panel(menu, T.rgb.panel, T.rgb.line)
    menu:SetPoint("BOTTOMLEFT", toggle, "TOPLEFT", 0, 4)
    menu:Hide()
    menu:SetScript("OnShow", function(self)
        pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN")
    end)
    menu:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        self:Hide()
    end)
    menu:SetScript("OnEvent", function(self)
        if not self:IsMouseOver() and not toggle:IsMouseOver() then
            self:Hide()
        end
    end)
    for _, b in ipairs(list) do
        b:SetParent(menu)
        b:SetFrameLevel((menu:GetFrameLevel() or 1) + 2)
        b.labelHeight, b.labelPad, b.minWidth = UI.PAGE_ROW, 24.6, 130
        b:HookScript("OnClick", function()
            menu:Hide()
        end)
    end
    local function layout()
        local width, n = 0, 0
        for _, b in ipairs(list) do
            if b:IsShown() then
                b.fitWidth()
                width = math.max(width, tonumber((b:GetWidth())) or 0)
            end
        end
        for _, b in ipairs(list) do
            if b:IsShown() then
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", menu, "TOPLEFT", 5, -5 - n * (UI.PAGE_ROW + 4))
                b:SetWidth(width)
                n = n + 1
            end
        end
        menu:SetSize(width + 10, n * (UI.PAGE_ROW + 4) + 6)
        return n
    end
    toggle:SetScript("OnClick", function()
        F.Engine.input()
        layout()
        menu:SetShown(not menu:IsShown())
    end)
    function toggle.sync()
        local n = layout()
        toggle:SetShown(n > 0)
        if n == 0 then
            menu:Hide()
        end
    end
    toggle.menu = menu
    toggle.sync()
    return toggle
end

-- Stands the visible buttons of `bar` side by side: `left` from its left end, `right` to its right
-- end, and gives the middle the room between them.
UI.BAR_LEFT, UI.BAR_RIGHT, UI.BAR_GAP = 14.1, 8.8, 8.8
function UI.barButtons(bar, left, right, bare)
    local first, last
    for _, group in ipairs({ left, right }) do
        for _, b in ipairs(group) do
            local sync, fit = rawget(b, "sync"), rawget(b, "fitWidth")
            if sync then
                sync()
            elseif fit and b:GetText() ~= rawget(b, "barCaption") then
                b.barCaption = b:GetText()
                fit()
            end
        end
    end
    local inset, space = rawget(bar, "inset"), rawget(bar, "space") or UI.BAR_GAP
    local function place(b, point, near, side, gap, edge)
        b:ClearAllPoints()
        b:SetPoint(point, near or bar, near and side or point, near and gap or edge, 0)
    end
    for _, b in ipairs(left) do
        if b:IsShown() then
            place(b, "LEFT", first, "RIGHT", space, bare and 0 or inset or UI.BAR_LEFT)
            first = b
        end
    end
    for i = #right, 1, -1 do
        local b = right[i]
        if b:IsShown() then
            place(b, "RIGHT", last, "LEFT", -space, bare and 0 or -(rawget(bar, "insetRight") or inset or UI.BAR_RIGHT))
            last = b
        end
    end
    local middle = rawget(bar, "middle")
    if middle then
        middle:ClearAllPoints()
        middle:SetPoint("LEFT", first or bar, first and "RIGHT" or "LEFT", 14, 0)
        middle:SetPoint("RIGHT", last or bar, last and "LEFT" or "RIGHT", -14, 0)
    end
end

-- What a page writes into its own box, and whether the box now holds something the player typed.
-- The game runs OnTextChanged on the frame after SetText, so a flag raised around SetText is down
-- again by then: the page would take its own text for the player's.
function UI.common.put(box, value)
    box.ffPut = tostring(value)
    box:SetText(box.ffPut)
end

function UI.common.typed(box)
    if rawget(box, "ffPut") == box:GetText() then
        return false
    end
    box.ffPut = nil -- the same text typed again later is the player's
    return true
end

-- A typed value of an action bar: `width` is the field's own, edge to edge.
function UI.fieldBox(parent, width, digits)
    local T = UI.theme
    local e = S.editbox(parent, width)
    e:SetSize(width, 28.1)
    local field = rawget(e, "ffField")
    if field then
        field.m:ClearAllPoints()
        field.m:SetAllPoints(e)
    end
    e:SetTextInsets(6, 6, 0, 0)
    e:SetFontObject(T.text("ForeverFlipField", 11.4, T.rgb.soft))
    e:SetNumeric(true)
    e:SetMaxLetters(digits)
    e:SetJustifyH("RIGHT")
    return e
end

-- A tab of a small window or a house page: the chosen one in the accent, the others quiet, with an
-- icon in front of the caption or none.
function UI.viewTab(parent, width, caption, icon)
    local T, C = UI.theme, UI.theme.rgb
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 27.2)
    local cell = T.box(b, "BACKGROUND", -2, "chip")
    b.label = text(b, "GameFontHighlightSmall")
    b.label:SetWordWrap(false)
    b.label:SetPoint("CENTER", icon and 9.2 or 0, T.TEXT_LIFT)
    b.label:SetText(L(caption))
    if icon then
        b.icon = b:CreateTexture(nil, "ARTWORK")
        T.asset(b.icon, "icon-" .. icon, 13.2, 13)
        b.icon:SetPoint("RIGHT", b.label, "LEFT", -5.2, -T.TEXT_LIFT)
    end
    T.rect(b, "HIGHLIGHT", 0, C.white, 0.05):SetAllPoints()
    b.chosen = false
    function b.choose(on)
        b.chosen = on
        cell:set(on and "chip-on" or "chip")
        b.label:SetFontObject(
            on and T.strong("ForeverFlipPageTabOn", 10.54, C.word) or T.text("ForeverFlipPageTab", 10.54, C.soft)
        )
        if icon then
            local tint = on and C.word or C.soft
            b.icon:SetVertexColor(tint[1], tint[2], tint[3])
        end
    end
    b.choose(false)
    return b
end

-- One list for every select field and small menu: a panel over or under its owner with a row for each
-- choice. `items`: { text, value }; `current` is marked; `choose(value)` answers a click.
local popup
function UI.popupList(owner, items, current, choose)
    local T = UI.theme
    if popup and popup:IsShown() and popup.owner == owner then
        popup:Hide()
        return
    end
    if not popup then
        popup = CreateFrame("Frame", nil, UIParent)
        popup:SetFrameStrata("FULLSCREEN_DIALOG")
        popup:SetClampedToScreen(true)
        popup:EnableMouse(true)
        T.box(popup, "BACKGROUND", 0, "panel")
        popup:SetScript("OnEvent", function(self)
            if not self:IsMouseOver() and not self.owner:IsMouseOver() then
                self:Hide()
            end
        end)
        popup:SetScript("OnHide", function(self)
            self:UnregisterAllEvents()
        end)
        popup.rows = {}
        popup:Hide()
        UI.popup = popup
    end
    local width = tonumber((owner:GetWidth())) or 100
    for i, item in ipairs(items) do
        local row = popup.rows[i]
        if not row then
            row = CreateFrame("Button", nil, popup)
            row:SetHeight(24)
            row:SetPoint("TOPLEFT", popup, "TOPLEFT", 3, -3 - (i - 1) * 24)
            row:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -3, -3 - (i - 1) * 24)
            local hover = T.rect(row, "HIGHLIGHT", 0, T.rgb.white, 0.06)
            hover:SetAllPoints()
            row.mark = T.rect(row, "BACKGROUND", 0, T.rgb.selection or T.rgb.blue)
            row.mark:SetAllPoints()
            row.label = text(row, "GameFontHighlightSmall")
            row.label:SetFontObject(T.text("ForeverFlipPopup", 11.4, T.rgb.white))
            row.label:SetPoint("LEFT", 9, T.TEXT_LIFT)
            row:SetScript("OnClick", function(self)
                F.Engine.input()
                popup:Hide()
                popup.choose(self.value)
            end)
            popup.rows[i] = row
        end
        row.value = item[2]
        row.label:SetText(item[1])
        row.mark:SetShown(item[2] == current)
        row:Show()
        width = math.max(width, math.ceil(tonumber((row.label:GetStringWidth())) or 0) + 30)
    end
    for i = #items + 1, #popup.rows do
        popup.rows[i]:Hide()
    end
    local scale = owner:GetEffectiveScale() / UIParent:GetEffectiveScale()
    popup:SetScale(scale > 0 and scale or 1)
    popup:SetSize(width, #items * 24 + 6)
    popup:ClearAllPoints()
    popup:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", 0, 3)
    popup.owner, popup.choose = owner, choose
    popup:Show()
    -- The owner's hint stands where the list opens and covered its lowest choices.
    if GameTooltip then
        GameTooltip:Hide()
    end
    pcall(popup.RegisterEvent, popup, "GLOBAL_MOUSE_DOWN")
end

-- A field that chooses from a list: the current choice at the left and an arrow at the right.
-- `read` gives the choices ({ text, value }) and the current value, `choose` takes a new one.
function UI.selectField(parent, width, read, choose)
    local T = UI.theme
    local b = button(parent, "", width)
    b.fitWidth, b.labelHeight = nil, 28.1
    b:SetSize(width, 28.1)
    T.variant(b, "select", true)
    local caption = text(b, "GameFontHighlightSmall")
    caption:SetFontObject(T.text("ForeverFlipSelect", 11.4, T.rgb.white))
    caption:SetPoint("LEFT", 8, T.TEXT_LIFT)
    caption:SetPoint("RIGHT", -20, T.TEXT_LIFT)
    caption:SetJustifyH("LEFT")
    caption:SetWordWrap(false)
    local arrow = b:CreateTexture(nil, "ARTWORK")
    T.asset(arrow, "chevron-down", 9, 9)
    arrow:SetPoint("RIGHT", -7, 0)
    arrow:SetVertexColor(T.rgb.soft[1], T.rgb.soft[2], T.rgb.soft[3])
    b.caption = caption
    function b.pick(value)
        choose(value)
        b.show()
    end
    function b.show()
        local items, current = read()
        for _, item in ipairs(items) do
            if item[2] == current then
                caption:SetText(item[1])
            end
        end
        b:SetWidth(math.max(width, (tonumber((caption:GetUnboundedStringWidth())) or 0) + 30))
    end
    b:SetScript("OnClick", function(self)
        F.Engine.input()
        local items, current = read()
        UI.popupList(self, items, current, self.pick)
    end)
    b:HookScript("OnHide", function(self)
        if popup and popup.owner == self then
            popup:Hide()
        end
    end)
    return b
end

-- The card over the chart of Crafting and Levelling: what the selected recipe needs, and how much of
-- it is in the bags already. A click on a material opens it on the shopping list.
UI.MATERIAL_PANEL = 127.3
local function still() end -- the materials keep the order of the recipe
local MATERIAL_ROWS = 3
local MATERIAL_COLUMNS = {
    { "Material" },
    { "Have", 100.3 },
    { "Need", 100.3 },
    { "Buy", 85.8 },
    { "Each", 161.8, money = true },
    { "Cost", 161.8, money = true },
}
local USE_COLUMNS = {
    { "Recipe" },
    { "Skill", 100.3 },
    { "Crafts", 100.3 },
    { "Need", 85.8 },
    { "Each", 161.8, money = true },
    { "Cost", 161.8, money = true },
}
function UI.materialPanel(p)
    local T = UI.theme
    local panel = CreateFrame("Frame", nil, p)
    panel.layoutHeight = UI.MATERIAL_PANEL
    panel:SetHeight(UI.MATERIAL_PANEL)
    T.panel(panel, T.rgb.panel, T.rgb.line)
    local head = CreateFrame("Button", nil, panel)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(28.1)
    head:RegisterForClicks("RightButtonUp")
    head:SetScript("OnClick", F.historyClick)
    local mark = head:CreateTexture(nil, "ARTWORK")
    T.asset(mark, "icon-layers", 13.2, 13.2)
    mark:SetVertexColor(T.rgb.word[1], T.rgb.word[2], T.rgb.word[3])
    mark:SetPoint("LEFT", 10.4, 0)
    local title = text(head, "GameFontHighlightSmall")
    title:SetFontObject(T.caption("ForeverFlipPanelTitle", 10.1, T.rgb.word))
    title:SetPoint("LEFT", mark, "RIGHT", 6.1, T.TEXT_LIFT)
    local note = text(head, "GameFontHighlightSmall")
    note:SetFontObject(T.text("ForeverFlipPanelNote", 11.4, T.rgb.soft))
    note:SetPoint("RIGHT", -10.4, T.TEXT_LIFT)
    note:SetPoint("LEFT", title, "RIGHT", 20, 0)
    note:SetJustifyH("RIGHT")
    note:SetWordWrap(false)
    panel.title, panel.note = title, note
    local rule = T.rect(panel, "ARTWORK", 0, T.rgb.rule)
    T.panelRule(rule, head, 28.1)
    local area = CreateFrame("Frame", nil, panel)
    area:SetPoint("TOPLEFT", 0, -28.1)
    area:SetPoint("BOTTOMRIGHT")
    area.ffBg = panel.ffBg
    local function choose(row)
        if rawget(row, "key") then
            UI.shopLink(row.key, nil, math.max(1, row.buy or 1))
        end
    end
    panel.parts = S.table_(area, MATERIAL_COLUMNS, MATERIAL_ROWS, choose, still, UI.PART_SIZE)
    panel.uses = S.table_(area, USE_COLUMNS, MATERIAL_ROWS, function(row)
        if rawget(row, "pick") then
            row.pick()
        end
    end, still, UI.PART_SIZE)
    panel.uses.show(false)

    -- The whole text of the selection, in the hover of the head line.
    local lines = {}
    panel.lines = {
        set = function(list)
            lines = list
        end,
        full = function()
            return table.concat(lines, "\n")
        end,
    }
    head:SetScript("OnEnter", function(self)
        if GameTooltip and #lines > 0 then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(lines[1], 1, 1, 1, 1, true)
            for i = 2, #lines do
                GameTooltip:AddLine(lines[i], 1, 1, 1, true)
            end
            UI.tipShow(GameTooltip)
        end
    end)
    head:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    local setRowText, icon = UI.common.setRowText, S.icon
    local dash = "—"
    -- `rows`: { id, name, have, need, buy, make, each, cost } in whole copper; `about` replaces the rows when
    -- there is nothing to list. `make`: units the player makes instead of buying them. `note` is the line at the right of the head.
    function panel.fill(caption, message, rows, about)
        title:SetText(T.caps(L(caption)))
        note:SetText(message)
        head.historyID = nil
        local t, other = panel.parts, panel.uses
        other.show(false)
        t.show(true)
        panel.last = rows
        t.redraw = function()
            panel.fill(caption, message, rows, about)
            return true
        end
        local shown = t.window(rows)
        for i, r in ipairs(t.rows) do
            local e = shown[i]
            if e then
                r.historyID, r.buy = e.id, e.buy
                UI.bindRowItem(r, F.AH.keyFor(e.id) or "c:" .. e.id)
                r.icon:SetTexture(icon(e.id))
                setRowText(r.name, e.name)
                setRowText(r.cols[1], tostring(e.have))
                setRowText(r.cols[2], tostring(e.need))
                setRowText(
                    r.cols[3],
                    e.buy <= 0 and (e.make and string.format(L("make %d"), e.make) or dash)
                        or e.short and UI.C.bad .. e.buy .. "|r"
                        or tostring(e.buy)
                )
                setRowText(r.cols[4], e.each and S.U.tableMoney(math.floor(e.each + 0.5)) or "?")
                setRowText(r.cols[5], e.buy <= 0 and dash or e.cost and S.U.tableMoney(math.floor(e.cost + 0.5)) or "?")
                r:Show()
            else
                r.historyID = nil
                UI.bindRowItem(r)
                r:Hide()
            end
        end
        if #rows == 0 then
            t.explain(about or "")
        else
            t.explain(nil)
            t.empty:Hide()
        end
    end
    -- The recipes of a plan that use one material: { name, texture, skill, crafts, need, each, cost, pick }.
    function panel.fillUses(message, rows, id)
        title:SetText(T.caps(L("Used in")))
        note:SetText(message)
        head.historyID = id
        local t, other = panel.uses, panel.parts
        other.show(false)
        t.show(true)
        t.redraw = function()
            panel.fillUses(message, rows, id)
            return true
        end
        local shown = t.window(rows)
        for i, r in ipairs(t.rows) do
            local e = shown[i]
            if e then
                r.key, r.pick, r.historyID = nil, e.pick, e.id
                r.icon:SetTexture(e.texture)
                setRowText(r.name, e.name)
                setRowText(r.cols[1], e.skill)
                setRowText(r.cols[2], tostring(e.crafts))
                setRowText(r.cols[3], tostring(e.need))
                setRowText(r.cols[4], e.each and S.U.tableMoney(math.floor(e.each + 0.5)) or "?")
                setRowText(r.cols[5], e.cost and S.U.tableMoney(math.floor(e.cost + 0.5)) or "?")
                r:Show()
            else
                r.pick, r.historyID = nil, nil
                r:Hide()
            end
        end
    end
    return panel
end
