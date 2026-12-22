-- The banner over the game when a deal reaches the player's limits: what it is, what it costs and
-- brings, and the way to it.
local UI = ForeverFlip.UI
local S = UI.shared
local F, U, L = S.F, S.U, S.L
local button, text = S.button, S.text

local WIDTH, WIDEST, HEIGHT = 504, 640, 90.4
local ANCHORS = { TOP = { 0, -12 }, BOTTOM = { 0, 12 }, LEFT = { 12, 0 }, RIGHT = { -12, 0 } }

-- An item's link without its brackets, in the item's colour.
local function plainName(name)
    local color, inner = tostring(name):match("|c(%x%x%x%x%x%x%x%x).-|h%[(.-)%]|h")
    if inner then
        return "|c" .. color .. inner .. "|r"
    end
    return (tostring(name):gsub("|H.-|h%[(.-)%]|h", "%1"))
end

local function build()
    local T, C = UI.theme, UI.theme.rgb
    local w = CreateFrame("Frame", "ForeverFlipNotice", UIParent)
    w.headHeight = 0
    w:SetSize(WIDTH, HEIGHT)
    UI.scaleWindow(w, WIDTH, HEIGHT)
    w:SetFrameStrata("DIALOG")
    T.box(w, "BACKGROUND", -8, "window")
    local card = CreateFrame("Frame", nil, w)
    card:SetPoint("TOPLEFT", UI.DIALOG_PAD, -UI.DIALOG_PAD)
    card:SetPoint("BOTTOMRIGHT", -UI.DIALOG_PAD, 18.9)
    T.panel(card, C.panel, C.line)
    local bell = card:CreateTexture(nil, "ARTWORK")
    T.asset(bell, "icon-bell", 14.9, 15)
    bell:SetVertexColor(C.word[1], C.word[2], C.word[3])
    bell:SetPoint("LEFT", 11.4, 0)

    local function leave()
        w:Hide()
    end
    local function open()
        F.Engine.input()
        if w.key and UI.openNoticeDeal(w.key) then
            leave()
        end
    end
    local function action(caption, click, primary)
        local b = button(card, caption, 58.3, click)
        b.labelHeight, b.labelPad, b.minWidth = 26.3, 19.3, 40
        b.fitWidth()
        T.variant(b, primary and "primary" or nil, true)
        return b
    end
    w.dismiss = action("Dismiss", leave)
    w.dismiss:SetPoint("RIGHT", -11.4, 0)
    w.open = action("Open Buy", open, true)
    w.open:SetPoint("RIGHT", w.dismiss, "LEFT", -6.2, 0)

    w.caption = text(card, "GameFontHighlight")
    w.caption:SetFontObject(T.strong("ForeverFlipDialogItem", 12.3, C.white))
    w.gain = text(card, "GameFontHighlightSmall")
    w.gain:SetFontObject(T.text("ForeverFlipNoticeFigures", 11.4, C.muted))
    for _, line in ipairs({ { w.caption, 9.3 }, { w.gain, -9.1 } }) do
        line[1]:SetPoint("LEFT", 36.9, line[2] + T.TEXT_LIFT)
        line[1]:SetPoint("RIGHT", w.open, "LEFT", -12, line[2] + T.TEXT_LIFT)
        line[1]:SetJustifyH("LEFT")
        line[1]:SetWordWrap(false)
    end

    -- A click opens the deal (UI.openNoticeDeal), the right button closes it. Pointing at the banner
    -- holds it on screen.
    w:EnableMouse(true)
    w:SetScript("OnMouseUp", function(_, mouse)
        if mouse == "RightButton" then
            leave()
        else
            open()
        end
    end)
    w:SetScript("OnUpdate", function(self, dt)
        if self.IsMouseOver and self:IsMouseOver() == true then
            self:SetAlpha(1)
            return
        end
        self.remaining = self.remaining - dt
        if self.remaining <= 0 or not F.db.settings.alerts then
            self:Hide()
        elseif self.remaining < 0.35 then
            self:SetAlpha(self.remaining / 0.35)
        end
    end)
    UI.dealNotice = w
    return w
end

-- `profit` alone is a sample (Settings, Alerts): it shows where the banner stands and for how long.
function UI.showDealNotice(name, profit, key)
    local s = F.db.settings
    if not s.alerts then
        return
    end
    local w = UI.dealNotice or build()
    local point = ANCHORS[s.alertPosition] and s.alertPosition or "BOTTOM"
    w:ClearAllPoints()
    w:SetPoint(point, UIParent, point, ANCHORS[point][1], ANCHORS[point][2])
    w.key = key or false
    local deal = key and F.Deals.get(key, "all")
    local parts = {}
    if deal and U.finite(deal.cost) then
        parts[1] = L("Buy") .. " " .. U.exactMoney(deal.cost)
    end
    parts[#parts + 1] = L("Profit") .. " " .. U.exactMoney(profit)
    local sure = deal and F.Deals.sure(deal, F.Engine.clock())
    if U.finite(sure) then
        parts[#parts + 1] = string.format(L("%s sure"), UI.sureText(sure))
    end
    w.caption:SetText(L("New deal") .. (key and " · " .. plainName(name) or ""))
    w.gain:SetText(table.concat(parts, " · "))
    -- Longer words take a wider banner: the caption at the left, the two buttons at the right.
    local need = 0
    for _, fs in ipairs({ w.caption, w.gain }) do
        need = math.max(need, tonumber((fs:GetUnboundedStringWidth())) or 0)
    end
    local buttons = (tonumber((w.open:GetWidth())) or 0) + (tonumber((w.dismiss:GetWidth())) or 0)
    w:SetWidth(U.clamp(need + buttons + 2 * UI.DIALOG_PAD + 68, WIDTH, WIDEST))
    w.open:SetEnabled(key ~= nil)
    w.remaining = U.clamp(tonumber(s.alertDuration) or 4, 1, 60)
    w:SetAlpha(1)
    w:Show()
end

F.Engine.listen("dealNotice", UI.showDealNotice)
