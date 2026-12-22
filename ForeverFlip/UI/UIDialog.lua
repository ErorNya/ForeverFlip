-- The pop-up windows' shell: the header with the emblem, the wordmark and the window's name, a list
-- panel and a panel of buttons along the bottom. Every window over the main one is made of these.
local UI = ForeverFlip.UI
local S = UI.shared
local L, text, button = S.L, S.text, S.button

-- The header, the room round the body, and the height of a window's button panel.
UI.DIALOG_HEAD, UI.DIALOG_PAD, UI.DIALOG_TOP, UI.DIALOG_FOOT = 50, 14.9, 64.1, 39.5

-- `plain`: a small window beside the auction house. It has the emblem and its own name without the
-- wordmark, and takes its scale from the window it stands beside. `tall`: a deeper header.
function UI.dialog(name, width, height, title, plain, tall)
    local T = UI.theme
    local C = T.rgb
    local w = CreateFrame("Frame", name, UIParent)
    w.headHeight = tall or UI.DIALOG_HEAD
    w:SetSize(width, height)
    if not plain then
        UI.scaleWindow(w, width, height)
    end
    w:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    w:SetFrameStrata("DIALOG")
    if w.SetToplevel then
        w:SetToplevel(true)
    end
    w:SetMovable(true)
    w:SetClampedToScreen(true)
    w:EnableMouse(true)
    w.ffBg = T.box(w, "BACKGROUND", -8, "window").m
    local head = CreateFrame("Frame", nil, w)
    head:SetPoint("TOPLEFT")
    head:SetPoint("TOPRIGHT")
    head:SetHeight(w.headHeight)
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function()
        w:StartMoving()
    end)
    head:SetScript("OnDragStop", function()
        w:StopMovingOrSizing()
        if w.onMoved then
            w.onMoved()
        end
    end)
    w.head = head
    local rule = T.rect(head, "ARTWORK", 0, C.line)
    rule:SetHeight(1)
    rule:SetPoint("BOTTOMLEFT", 1, 0)
    rule:SetPoint("BOTTOMRIGHT", -1, 0)
    local emblem = head:CreateTexture(nil, "OVERLAY")
    emblem.ff = true
    emblem:SetTexture("Interface\\AddOns\\ForeverFlip\\Media\\Logo", nil, nil, "TRILINEAR")
    emblem:SetSize(28.1, 28.1)
    emblem:SetPoint("LEFT", 16.7, 0)
    w.emblem = emblem
    if not plain then
        w.brand = T.brand(head, tall and 122.9 or 120.3)
        w.brand:SetPoint("LEFT", 50.9, 0)
    end
    local label = text(head, "GameFontHighlight")
    label:SetFontObject(T.strong("ForeverFlipDialogName", 15.8, C.white))
    label:SetPoint("LEFT", plain and 58.8 or 185.3, T.TEXT_LIFT)
    label:SetPoint("RIGHT", -48, T.TEXT_LIFT)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    w.nameText = label
    function w.setName(value)
        label:SetText(L(value))
    end
    if title then
        w.setName(title)
    end
    w.close = UI.closeControl(w)
    w.close:ClearAllPoints()
    w.close:SetParent(head)
    w.close:SetSize(28.1, 28.1)
    w.close:SetPoint("RIGHT", -12.4, 0)
    if rawget(w.close, "ffCross") then
        T.asset(w.close.ffCross, "control-close", 18)
    end
    UI.padWindow(w)
    return w
end

-- What the window is about, over its list: an icon, a heading and one muted line. `w.heading` and
-- `w.note` are the two texts; `w.setIcon(nil)` puts the heading at the edge.
function UI.dialogIntro(w)
    local T, C = UI.theme, UI.theme.rgb
    local mark = w:CreateTexture(nil, "ARTWORK")
    mark:SetPoint("TOPLEFT", UI.DIALOG_PAD, -66)
    w.heading = text(w, "GameFontHighlight")
    w.heading:SetFontObject(T.strong("ForeverFlipDialogHeading", 14.9, C.white))
    w.heading:SetJustifyH("LEFT")
    w.heading:SetWordWrap(false)
    w.note = text(w, "GameFontHighlightSmall")
    w.note:SetFontObject(T.text("ForeverFlipDialogNote", 10.5, C.muted))
    w.note:SetPoint("LEFT", w, "TOPLEFT", UI.DIALOG_PAD, -92.5 + T.TEXT_LIFT)
    w.note:SetPoint("RIGHT", w, "TOPRIGHT", -UI.DIALOG_PAD, -92.5 + T.TEXT_LIFT)
    w.note:SetJustifyH("LEFT")
    w.note:SetWordWrap(false)
    UI.hoverOnly(w.note)
    function w.setIcon(name)
        mark:SetShown(name ~= nil)
        if name then
            T.asset(mark, "icon-" .. name, 14.9, 15)
            mark:SetVertexColor(C.word[1], C.word[2], C.word[3])
        end
        w.heading:ClearAllPoints()
        w.heading:SetPoint("LEFT", w, "TOPLEFT", name and 36 or UI.DIALOG_PAD, -73.5 + T.TEXT_LIFT)
    end
    w.setIcon(nil)
end

-- A button of a window: 29 high, at least 79 wide, the window's own action 112.
function UI.dialogButton(b, primary, width)
    b.labelHeight, b.labelPad = 29, 24.6
    b.minWidth = width or primary and 112.4 or 79
    if b.fitWidth then
        b.fitWidth()
    end
    if primary then
        UI.theme.variant(b, "primary", true)
    end
    return b
end

-- The panel along the bottom: `status` at its left, `foot.buttons(list)` stands the shown buttons of
-- the list at its right end.
function UI.dialogFoot(w)
    local T = UI.theme
    local foot = CreateFrame("Frame", nil, w)
    foot:SetPoint("BOTTOMLEFT", UI.DIALOG_PAD, UI.DIALOG_PAD)
    foot:SetPoint("BOTTOMRIGHT", -UI.DIALOG_PAD, UI.DIALOG_PAD)
    foot:SetHeight(UI.DIALOG_FOOT)
    T.panel(foot, T.rgb.panel, T.rgb.line)
    foot.status = text(foot, "GameFontHighlightSmall")
    foot.status:SetFontObject(T.text("ForeverFlipDialogStatus", 10.5, T.rgb.muted))
    foot.status:SetPoint("LEFT", 12.3, T.TEXT_LIFT)
    foot.status:SetJustifyH("LEFT")
    foot.status:SetWordWrap(false)
    UI.hoverOnly(foot.status)
    function foot.buttons(list)
        local last
        for i = #list, 1, -1 do
            local b = list[i]
            local fit = rawget(b, "fitWidth")
            if fit and b:GetText() ~= rawget(b, "barCaption") then
                b.barCaption = b:GetText()
                fit()
            end
            if b:IsShown() then
                b:ClearAllPoints()
                b:SetPoint("RIGHT", last or foot, last and "LEFT" or "RIGHT", last and -7 or -8.8, 0)
                last = b
            end
        end
        foot.status:SetPoint("RIGHT", last or foot, last and "LEFT" or "RIGHT", -10, T.TEXT_LIFT)
    end
    w.foot, w.status = foot, foot.status
    return foot
end

-- A line that opens something else, with an arrow after it: violet, white under the cursor.
function UI.dialogLink(parent, caption, click)
    local T, C = UI.theme, UI.theme.rgb
    local link = CreateFrame("Button", nil, parent)
    link.label = text(link, "GameFontHighlightSmall")
    link.label:SetFontObject(T.text("ForeverFlipCardLink", 11.4, C.word))
    link.label:SetPoint("LEFT", 0, T.TEXT_LIFT)
    link.label:SetText(L(caption))
    local arrow = link:CreateTexture(nil, "OVERLAY")
    T.asset(arrow, "icon-chevron-right", 14.9, 15)
    arrow:SetPoint("LEFT", link.label, "RIGHT", 4.4, -T.TEXT_LIFT)
    local function ink(color)
        link.label:SetTextColor(color[1], color[2], color[3])
        arrow:SetVertexColor(color[1], color[2], color[3])
    end
    ink(C.word)
    link:SetSize((tonumber((link.label:GetStringWidth())) or 90) + 20, 19.3)
    link:SetScript("OnEnter", function()
        ink(C.white)
    end)
    link:SetScript("OnLeave", function()
        ink(C.word)
    end)
    link:SetScript("OnClick", function()
        S.F.Engine.input()
        click()
    end)
    return link
end

-- A square button with an arrow: the pages of a window's list.
function UI.dialogArrow(parent, name, click)
    local T = UI.theme
    local b = button(parent, "", 29, click)
    b.fitWidth, b.labelHeight = nil, 29
    b:SetSize(29, 29)
    local arrow = b:CreateTexture(nil, "OVERLAY")
    T.asset(arrow, "icon-" .. name, 14.9, 15)
    arrow:SetPoint("CENTER")
    arrow:SetVertexColor(T.rgb.soft[1], T.rgb.soft[2], T.rgb.soft[3])
    b.arrow = arrow
    return b
end

-- The panel of rows in the middle of a window. A row holds an icon, a name with a line under it and,
-- at the right, whichever of a status, a button, a money field and an arrow its kind needs.
-- `kinds`: seller, item and review, by where the preview stands their parts.
local KINDS = {
    seller = { height = 43, icon = 14.9, x = 9.7, text = 33.4 },
    item = { height = 43, icon = 25.5, x = 9.7, text = 43 },
    review = { height = 44.8, icon = 23.7, x = 10.5, text = 42.1 },
}
UI.DIALOG_KINDS = KINDS

local function makeRow(list, i)
    local T, C = UI.theme, UI.theme.rgb
    local r = CreateFrame("Button", nil, list)
    r.mark = T.rect(r, "BACKGROUND", 1, C.accentSoft)
    r.mark:SetAllPoints()
    r.mark:Hide()
    r.hover = T.rect(r, "HIGHLIGHT", 0, C.white, 0.03)
    r.hover:SetAllPoints()
    r.line = T.rect(r, "BORDER", 0, C.rule)
    r.line:SetHeight(1)
    r.line:SetPoint("TOPLEFT")
    r.line:SetPoint("TOPRIGHT")
    r.line:SetShown(i > 1)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.rim = T.itemRim(r, r.icon)
    r.glyph = r:CreateTexture(nil, "ARTWORK")
    r.title = text(r, "GameFontHighlight")
    r.title:SetJustifyH("LEFT")
    r.title:SetWordWrap(false)
    r.info = text(r, "GameFontHighlightSmall")
    r.info:SetFontObject(T.text("ForeverFlipDialogInfo", 10.5, C.muted))
    r.info:SetJustifyH("LEFT")
    r.info:SetWordWrap(false)
    r.state = text(r, "GameFontHighlightSmall")
    r.state:SetFontObject(T.text("ForeverFlipDialogState", 12.3, C.white))
    r.state:SetJustifyH("LEFT")
    r.state:SetWordWrap(false)
    UI.hoverOnly(r.state)
    r.arrow = r:CreateTexture(nil, "ARTWORK")
    T.asset(r.arrow, "icon-chevron-right", 14.9, 15)
    r.arrow:SetVertexColor(C.muted[1], C.muted[2], C.muted[3])
    r.arrow:SetPoint("RIGHT", -9.7, 0)
    r.button = button(r, "", 100, function(self)
        if self.action then
            self.action()
        end
    end)
    r.button.labelHeight, r.button.labelPad, r.button.minWidth = 26.3, 24.6, 100.1
    r.button:SetPoint("RIGHT", -9.6, 0)
    r:SetScript("OnClick", function(self)
        if self.pick then
            self.pick()
        end
    end)
    return r
end

-- The figure of a review row, in gold: "12.4", or a share of the usual price, "80%".
local function rowField(r)
    if rawget(r, "field") then
        return r.field
    end
    local T = UI.theme
    local e = UI.fieldBox(r, 81.7, 12)
    e:SetNumeric(false)
    e:SetPoint("RIGHT", -26.5, 0)
    r.unit = text(r, "GameFontHighlightSmall")
    r.unit:SetFontObject(T.text("ForeverFlipDialogState", 12.3, T.rgb.white))
    r.unit:SetText(L("g"))
    r.unit:SetPoint("LEFT", e, "RIGHT", 8.8, T.TEXT_LIFT)
    e:SetScript("OnEnterPressed", e.ClearFocus)
    e:SetScript("OnEditFocusLost", function(self)
        if self.save and self:GetText() ~= self.shown then
            self.save(self:GetText())
        end
    end)
    r.field = e
    return e
end

function UI.dialogList(w, kind)
    local T = UI.theme
    local list = CreateFrame("Frame", nil, w)
    list:SetPoint("LEFT", UI.DIALOG_PAD, 0)
    list:SetPoint("RIGHT", -UI.DIALOG_PAD, 0)
    T.panel(list, T.rgb.panel, T.rgb.line)
    list.rows, list.kind = {}, kind
    -- `rows`: { icon, glyph, name, info, state, action, label, on, pick, picked, field, save }.
    function list.fill(rows, count)
        local spec = KINDS[list.kind]
        for i = 1, math.max(#rows, #list.rows) do
            local r, data = list.rows[i], rows[i]
            if data and not r then
                r = makeRow(list, i)
                list.rows[i] = r
            end
            r:SetShown(data ~= nil)
            if data then
                if r.kind ~= list.kind then
                    r.kind = list.kind
                    r:SetHeight(spec.height)
                    r:ClearAllPoints()
                    r:SetPoint("TOPLEFT", 1, -1 - (i - 1) * spec.height)
                    r:SetPoint("TOPRIGHT", -1, -1 - (i - 1) * spec.height)
                    for _, picture in ipairs({ r.icon, r.glyph }) do
                        picture:ClearAllPoints()
                        picture:SetSize(spec.icon, spec.icon)
                        picture:SetPoint("LEFT", spec.x, 0)
                    end
                    local strong = list.kind ~= "seller"
                    r.title:SetFontObject(
                        strong and T.strong("ForeverFlipDialogItem", 12.3, T.rgb.white)
                            or T.text("ForeverFlipDialogState", 12.3, T.rgb.white)
                    )
                end
                r.icon:SetTexture(data.icon)
                r.icon:SetShown(data.icon ~= nil)
                r.rim:SetShown(data.icon ~= nil)
                r.glyph:SetShown(data.glyph ~= nil)
                if data.glyph then
                    T.asset(r.glyph, "icon-" .. data.glyph, spec.icon, 15)
                    r.glyph:SetVertexColor(T.rgb.word[1], T.rgb.word[2], T.rgb.word[3])
                end
                r.title:SetText(data.name or "")
                r.info:SetText(data.info or "")
                r.state:SetText(data.state or "")
                r.mark:SetShown(data.picked == true)
                r.pick = data.pick
                r.hover:SetShown(data.pick ~= nil)
                r:EnableMouse(data.pick ~= nil)
                r.arrow:SetShown(data.pick ~= nil)
                r.button:SetShown(data.label ~= nil)
                r.button.action = data.action
                if data.label then
                    r.button:SetText(data.label)
                    r.button.fitWidth()
                    T.variant(r.button, data.on and "cell-on" or nil, true)
                    r.button:SetEnabled(data.action ~= nil)
                end
                local field = data.save and rowField(r) or rawget(r, "field")
                if field then
                    field:SetShown(data.save ~= nil)
                    field.save = data.save
                    r.unit:SetShown(data.save ~= nil and not tostring(data.field or ""):find("%%"))
                    if data.save and not field:HasFocus() then
                        field.shown = data.field or ""
                        field:SetText(field.shown)
                    end
                end
                -- The texts take the room up to what stands right of them.
                local right = data.state and r.state
                    or data.label and r.button
                    or data.pick and r.arrow
                    or data.save and field
                r.state:ClearAllPoints()
                if data.state then
                    local far = data.label and r.button or data.save and field
                    r.state:SetPoint("LEFT", r, "RIGHT", -243.9, T.TEXT_LIFT)
                    r.state:SetPoint("RIGHT", far or r, far and "LEFT" or "RIGHT", -8, T.TEXT_LIFT)
                end
                for _, line in ipairs({ r.title, r.info }) do
                    local y = (line == r.title and (data.info or "") ~= "" and 8 or line == r.info and -8.3 or 0)
                        + T.TEXT_LIFT
                    line:ClearAllPoints()
                    line:SetPoint("LEFT", r, "LEFT", spec.text, y)
                    line:SetPoint("RIGHT", right or r, right and "LEFT" or "RIGHT", -10, y)
                end
            end
        end
        list.shown = count or #rows
    end
    w.list, w.rows = list, list.rows
    return list
end

-- The search field of a window: the glass at its left, the typed name after it.
function UI.dialogSearch(e)
    local T, C = UI.theme, UI.theme.rgb
    local glass = e:CreateTexture(nil, "OVERLAY")
    T.asset(glass, "icon-search", 14.9, 15)
    glass:SetVertexColor(C.muted[1], C.muted[2], C.muted[3])
    glass:SetPoint("LEFT", 8.8, 0)
    e:SetTextInsets(29.9, 8, 0, 0)
    e:SetFontObject(T.text("ForeverFlipDialogState", 12.3, C.white))
    local ghost = rawget(e, "ghost")
    if ghost then
        ghost:SetFontObject(T.text("ForeverFlipDialogGhost", 12.3, C.muted))
        ghost:ClearAllPoints()
        ghost:SetPoint("LEFT", 29.9, T.TEXT_LIFT)
    end
end

-- One choice of a row of filters: an icon and a word in a cell, violet while it is on.
function UI.dialogChip(parent, caption, iconName, width, click)
    local T, C = UI.theme, UI.theme.rgb
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 27.2)
    local cell = T.box(b, "BACKGROUND", -2, "chip")
    local mark = b:CreateTexture(nil, "ARTWORK")
    T.asset(mark, "icon-" .. iconName, 13.2, 14)
    local label = text(b, "GameFontHighlightSmall")
    label:SetPoint("CENTER", 9.6, T.TEXT_LIFT)
    label:SetText(L(caption))
    mark:SetPoint("RIGHT", label, "LEFT", -5.3, -T.TEXT_LIFT)
    local hover = T.rect(b, "HIGHLIGHT", 0, C.white, 0.05)
    hover:SetAllPoints()
    function b.choose(on)
        b.chosen = on
        cell:set(on and "chip-on" or "chip")
        label:SetFontObject(
            on and T.strong("ForeverFlipPageTabOn", 10.54, C.word) or T.text("ForeverFlipPageTab", 10.54, C.soft)
        )
        local ink = on and C.word or C.soft
        mark:SetVertexColor(ink[1], ink[2], ink[3])
    end
    b:SetScript("OnClick", function(self)
        S.F.Engine.input()
        click(self)
    end)
    b.label = label
    b.choose(false)
    return b
end
