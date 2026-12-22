-- The question before something that cannot be taken back, in the window's own style. It takes the
-- place of the game's popup in the Modern window; UI.common.ask (UI.lua) sends the question here.
local UI = ForeverFlip.UI
local S = UI.shared
local F, L = S.F, S.L
local button, text = S.button, S.text

local WIDTH = 474.1
-- The heading's middle, and the room between the blocks.
local HEADING, GAP, ITEM, NOTE = 73.5, 7, 53.6, 17.6

local function words(parent, font)
    local fs = text(parent, "GameFontHighlight")
    fs:SetFontObject(font)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

-- The height a text takes at this width, in whole lines. The client measures it once it has drawn the
-- text; before that the widths of its paragraphs tell.
local function tall(fs, width, line)
    local lines, whole = 0, fs:GetText() or ""
    fs:SetWordWrap(false)
    for part in (whole .. "\n"):gmatch("(.-)\n") do
        fs:SetText(part)
        lines = lines + math.max(1, math.ceil((tonumber((fs:GetStringWidth())) or 0) / width))
    end
    fs:SetWordWrap(true)
    fs:SetWidth(width)
    fs:SetText(whole)
    return math.max(lines * line, tonumber((fs:GetStringHeight())) or 0)
end

local function build()
    local T, C = UI.theme, UI.theme.rgb
    local w = UI.dialog("ForeverFlipConfirm", WIDTH, 252.9, "Confirm")
    w:SetFrameStrata("FULLSCREEN_DIALOG")
    w:Hide()
    w.heading = words(w, T.strong("ForeverFlipDialogHeading", 14.9, C.white))
    w.heading:SetPoint("TOPLEFT", UI.DIALOG_PAD, -HEADING + 9.1)

    -- What it is about: an item or an icon, its name with a line under it, and a figure at the right.
    local item = CreateFrame("Frame", nil, w)
    item:SetHeight(ITEM)
    T.panel(item, C.panel, C.line)
    item.icon = item:CreateTexture(nil, "ARTWORK")
    item.icon:SetSize(29.9, 29.9)
    item.icon:SetPoint("LEFT", 11.4, 0)
    item.rim = T.itemRim(item, item.icon)
    item.glyph = item:CreateTexture(nil, "ARTWORK")
    item.glyph:SetPoint("CENTER", item.icon)
    item.glyph:SetVertexColor(C.word[1], C.word[2], C.word[3])
    item.value = words(item, T.mono("ForeverFlipConfirmValue", 12.3, C.amber))
    item.value:SetPoint("RIGHT", -11.4, T.TEXT_LIFT)
    item.name = words(item, T.strong("ForeverFlipDialogItem", 12.3, C.white))
    item.name:SetPoint("LEFT", 49.2, 8 + T.TEXT_LIFT)
    item.name:SetPoint("RIGHT", item.value, "LEFT", -10, 8)
    item.detail = words(item, T.text("ForeverFlipDialogInfo", 10.5, C.muted))
    item.detail:SetPoint("LEFT", 49.2, -8.3 + T.TEXT_LIFT)
    item.detail:SetPoint("RIGHT", item.value, "LEFT", -10, -8.3)
    UI.hoverOnly(item.name)
    UI.hoverOnly(item.detail)
    w.item = item

    -- What to know before answering.
    local notice = CreateFrame("Frame", nil, w)
    T.panel(notice, C.panel, C.line)
    notice.icon = notice:CreateTexture(nil, "ARTWORK")
    notice.icon:SetPoint("LEFT", 10.6, 0)
    notice.note = words(notice, T.text("ForeverFlipConfirmNote", 11.4, C.soft))
    notice.note:SetPoint("TOPLEFT", 32.5, -8.7)
    w.notice, w.note = notice, notice.note

    -- A link to copy: the player's Ctrl+C is the only way out of the game for a text.
    w.link = UI.fieldBox(w, WIDTH - 2 * UI.DIALOG_PAD, 200)
    w.link:SetNumeric(false)
    w.link:SetJustifyH("LEFT")
    w.link:SetTextInsets(11.4, 11.4, 0, 0)
    w.link:SetScript("OnTextChanged", function(self, user)
        if user and w.url then
            self:SetText(w.url)
            self:HighlightText()
        end
    end)
    w.link:SetScript("OnEscapePressed", function()
        w.answer(false)
    end)

    local foot = UI.dialogFoot(w)
    w.cancel = UI.dialogButton(button(foot, "Cancel", 79, function()
        w.answer(false)
    end))
    w.accept = UI.dialogButton(
        button(foot, "Apply", 112, function()
            w.answer(true)
        end),
        true
    )
    w.close:SetScript("OnClick", function()
        w.answer(false)
    end)

    -- Escape answers no, as with the game's own popups, and stops here: the auction house stays open.
    if w.EnableKeyboard and w.SetPropagateKeyboardInput then
        w:EnableKeyboard(true)
        w:SetScript("OnKeyDown", function(self, key)
            local mine = key == "ESCAPE" and not w.question.keep
            if not (InCombatLockdown and InCombatLockdown()) then
                self:SetPropagateKeyboardInput(not mine)
            end
            if mine then
                w.answer(false)
            end
        end)
    end

    -- The answer runs before the window closes, as in the game's own popups: the game forgets the
    -- player's click once the window it was made in is hidden, and refuses a reload after that.
    function w.answer(yes)
        local q = w.question
        local act = yes and q.onAccept or not yes and q.onCancel
        if act then
            act()
        end
        if w.question == q then
            w:Hide()
        end
        -- A question asked while an important one stood open.
        local waiting = w.waiting
        if waiting and not w:IsShown() then
            w.waiting = false
            UI.askWindow(waiting[1], waiting[2])
        end
    end
    w.waiting, w.url = false, false
    UI.confirmFrame = w
    return w
end

local function paint(w, q)
    local T, C = UI.theme, UI.theme.rgb
    local inner = WIDTH - 2 * UI.DIALOG_PAD
    w.setName(q.name or "Confirm")
    w.heading:SetText(q.title)
    local y = HEADING - 9.1 + tall(w.heading, inner, 18.2) + GAP
    local function place(block, shown, height)
        block:SetShown(shown)
        if shown then
            block:ClearAllPoints()
            block:SetPoint("TOPLEFT", UI.DIALOG_PAD, -y)
            block:SetPoint("TOPRIGHT", -UI.DIALOG_PAD, -y)
            block:SetHeight(height)
            y = y + height + GAP
        end
    end
    local about, item = q.item, w.item
    if about then
        item.icon:SetTexture(about.icon)
        item.icon:SetShown(about.icon ~= nil)
        item.rim:SetShown(about.icon ~= nil)
        item.glyph:SetShown(about.icon == nil)
        T.asset(item.glyph, "icon-" .. (about.glyph or "package"), 26.3, 26)
        item.name:SetText(about.name or "")
        item.detail:SetText(about.detail or "")
        item.value:SetText(about.value or "")
    end
    place(item, about ~= nil, ITEM)
    place(w.link, q.url ~= nil, 28.1)
    if q.note then
        w.note:SetText(q.note)
        local lines = tall(w.note, inner - 32.5 - 10.6, 15.4)
        T.asset(w.notice.icon, "icon-" .. (q.glyph or q.danger and "info" or "crosshair"), 14.9, 15)
        local ink = q.danger and C.red or C.word
        w.notice.icon:SetVertexColor(ink[1], ink[2], ink[3])
        place(w.notice, true, lines + NOTE)
    else
        place(w.notice, false)
    end
    local height = y + 8 + UI.DIALOG_FOOT + UI.DIALOG_PAD
    w:SetHeight(height)
    w.cancel:SetText(L(q.cancel or "Cancel"))
    w.accept:SetText(L(q.accept or "Apply"))
    w.accept:SetShown(q.accept ~= nil)
    T.variant(w.accept, q.danger and "danger" or "primary", true)
    T.variant(w.cancel, nil, true)
    w.foot.buttons({ w.cancel, w.accept })
    w.url = q.url or false
    if q.url then
        w.link:SetText(q.url)
    end
end

function UI.askWindow(which, q)
    local w = UI.confirmFrame or build()
    if w:IsShown() and w.question.keep and w.which ~= which then
        w.waiting = { which, q }
        return true
    end
    w.which, w.question = which, q
    w.setName("Confirm") -- the setup window may ask in another language
    paint(w, q)
    UI.common.showWindow(w)
    if q.url then
        w.link:SetFocus()
        w.link:HighlightText()
    end
    return true
end
