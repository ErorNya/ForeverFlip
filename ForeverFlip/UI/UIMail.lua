-- The auction mail beside the game's mailbox: what each letter holds and one button that takes them
-- all. Closed for this visit, or switched off in Settings > Interface, it leaves its button on the mailbox
-- (UI.mail in UITab.lua).
local UI = ForeverFlip.UI
local S = UI.shared
local F, U, L = S.F, S.U, S.L
local button, text = S.button, S.text

local WIDTH, HEIGHT = 447.8, 302.9
local LIST, HEAD, ROW, ROWS = 185.3, 27.2, 31.6, 5
-- From the panel's left edge.
local ICON, NAME, QTY, STATUS, GOLD = 9.7, 40.4, 161.8, 207.6, 288.7

local WORDS = {
    sold = "Sold",
    won = "Won bid",
    bought = "Bought",
    expired = "Expired",
    cancelled = "Cancelled",
    outbid = "Outbid",
}

local function cell(parent, font, x, right)
    local fs = text(parent, "GameFontHighlight")
    fs:SetFontObject(font)
    fs:SetPoint("LEFT", x, UI.theme.TEXT_LIFT)
    fs:SetPoint("RIGHT", parent, "LEFT", right, UI.theme.TEXT_LIFT)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

local function makeRow(list, i, wheel)
    local T, C = UI.theme, UI.theme.rgb
    local r = CreateFrame("Frame", nil, list)
    r:SetHeight(ROW)
    r:SetPoint("TOPLEFT", 1, -1 - HEAD - (i - 1) * ROW)
    r:SetPoint("TOPRIGHT", -1, -1 - HEAD - (i - 1) * ROW)
    r:EnableMouse(true)
    r:EnableMouseWheel(true)
    r:SetScript("OnMouseWheel", wheel)
    if i > 1 then
        local rule = T.rect(r, "BORDER", 0, C.rule)
        rule:SetHeight(1)
        rule:SetPoint("TOPLEFT")
        rule:SetPoint("TOPRIGHT")
    end
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(22.8, 22.8)
    r.icon:SetPoint("LEFT", ICON - 1, 0)
    r.rim = T.itemRim(r, r.icon)
    local plain = T.text("ForeverFlipDialogState", 12.3, C.white)
    r.name = cell(r, T.strong("ForeverFlipDialogItem", 12.3, C.white), NAME - 1, QTY - 8)
    r.qty = cell(r, plain, QTY - 1, STATUS - 4)
    r.status = cell(r, plain, STATUS - 1, GOLD - 6)
    r.gold = cell(r, plain, GOLD - 1, WIDTH - 2 * UI.DIALOG_PAD - 18)
    UI.hoverOnly(r.name)
    return r
end

-- The list's place: beside the mailbox, or beside the letter the game shows there.
local function place(w)
    if w.moved then
        return
    end
    local letter = OpenMailFrame
    local beside = letter and letter.IsShown and letter:IsShown() and letter or MailFrame
    w:ClearAllPoints()
    w:SetPoint("TOPLEFT", beside, "TOPRIGHT", 8, 0)
end

local function build()
    local T, C = UI.theme, UI.theme.rgb
    local w = UI.dialog("ForeverFlipMail", WIDTH, HEIGHT, "Auction mail")
    w:SetFrameStrata("MEDIUM")
    w:Hide()
    w.offset, w.moved, w.dismissed, w.letters = 0, false, false, {}
    function w.onMoved()
        w.moved = true
    end
    w.close:SetScript("OnClick", function()
        w.dismissed = true
        UI.mail(true)
    end)
    local list = CreateFrame("Frame", nil, w)
    list:SetPoint("TOPLEFT", UI.DIALOG_PAD, -UI.DIALOG_TOP)
    list:SetPoint("TOPRIGHT", -UI.DIALOG_PAD, -UI.DIALOG_TOP)
    list:SetHeight(LIST)
    T.panel(list, C.panel, C.line)
    local band = T.rect(list, "BACKGROUND", 0, C.panel2)
    band:SetPoint("TOPLEFT", 1, -1)
    band:SetPoint("TOPRIGHT", -1, -1)
    band:SetHeight(HEAD)
    local under = T.rect(list, "BORDER", 0, C.line)
    under:SetPoint("BOTTOMLEFT", band)
    under:SetPoint("BOTTOMRIGHT", band)
    under:SetHeight(1)
    local font = T.heading("ForeverFlipMailHead", 9.2, C.muted)
    for _, column in ipairs({ { "Item", ICON }, { "Qty", QTY }, { "Status", STATUS }, { "Gold", GOLD } }) do
        local fs = text(list, "GameFontHighlightSmall")
        fs:SetFontObject(font)
        fs:SetText(T.caps(L(column[1])))
        fs:SetPoint("LEFT", list, "TOPLEFT", column[2], -1 - HEAD / 2 + T.TEXT_LIFT)
    end
    local function scroll(offset)
        w.offset = math.max(0, math.min(#w.letters - ROWS, math.floor(offset or 0)))
        w.paint()
    end
    local function wheel(_, delta)
        scroll(w.offset - (delta or 0))
    end
    w.rows = {}
    for i = 1, ROWS do
        w.rows[i] = makeRow(list, i, wheel)
    end
    local anchor = CreateFrame("Frame", nil, list)
    anchor:SetSize(1, 1)
    anchor:SetPoint("BOTTOMRIGHT", list, "TOPRIGHT", -20, -1 - HEAD)
    w.bar = UI.scrollBar(list, anchor, LIST - HEAD - 6, scroll, wheel)
    w.bar.autoHide = true

    w.take = UI.dialogButton(
        button(w, "Take auction mail", 131.8, function()
            F.Mail.start()
            UI.mail(true)
        end),
        true,
        131.8
    )
    w.take.labelHeight = 28.1
    w.take:SetPoint("BOTTOMRIGHT", -UI.DIALOG_PAD, UI.DIALOG_PAD)
    -- The Journal page is a part of the auction house window. Away from it the link shows the same
    -- rows as text.
    w.journal = UI.dialogLink(w, "Journal and profit", function()
        if F.AH.isOpen() then
            UI.win.show("codex")
            UI.show("journal")
        else
            UI.showExport()
        end
    end)
    w.journal:SetPoint("LEFT", w, "BOTTOMLEFT", UI.DIALOG_PAD, UI.DIALOG_PAD + 14)

    function w.paint()
        for i, r in ipairs(w.rows) do
            local letter = w.letters[w.offset + i]
            r:SetShown(letter ~= nil)
            if letter then
                r.icon:SetTexture(letter.icon)
                r.name:SetText(letter.name)
                r.qty:SetText(letter.qty and tostring(letter.qty) or "—")
                r.status:SetText(L(WORDS[letter.status]))
                r.gold:SetText(letter.gold > 0 and U.money(letter.gold) or "—")
            end
        end
        w.bar.update(w.offset, #w.letters, ROWS)
        local busy = F.Mail.job and true or false
        w.take:SetText(L(busy and "Taking auction mail" or "Take auction mail") .. " (" .. #w.letters .. ")")
        w.take:SetEnabled(not busy and #w.letters > 0)
        w.take.fitWidth()
    end
    for _, script in ipairs({ "OnShow", "OnHide" }) do
        if OpenMailFrame and OpenMailFrame.HookScript then
            OpenMailFrame:HookScript(script, function()
                place(w)
            end)
        end
    end
    UI.mailWindow = w
    return w
end

-- Shows, repaints or hides the window. True while it stands in for the button on the mailbox.
function UI.showMail(open)
    local w = UI.mailWindow
    open = open and F.db.settings.mailWindow ~= false
    local letters = open and F.Mail.list() or {}
    if #letters == 0 and not (open and F.Mail.job) then
        if w then
            w:Hide()
            if not open then
                w.dismissed, w.moved = false, false
            end
        end
        return false
    end
    w = w or build()
    if w.dismissed then
        w:Hide()
        return false
    end
    w.letters = letters
    w.offset = math.max(0, math.min(w.offset, #letters - ROWS))
    w.paint()
    if not w:IsShown() then
        place(w)
        UI.common.showWindow(w)
    end
    return true
end
