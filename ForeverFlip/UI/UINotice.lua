-- The strip over the game when a deal reaches the player's limits: the item, what it brings, the way
-- to it and a button that puts the strip away. Classic draws it with the game's own frame and buttons.
local UI = ForeverFlip.UI
local S = UI.shared
local F, U, L = S.F, S.U, S.L
local button, text = S.button, S.text

local HEIGHT, NARROWEST, WIDEST = 36, 388, 640
local ANCHORS = { TOP = { 0, -12 }, BOTTOM = { 0, 12 }, LEFT = { 12, 0 }, RIGHT = { -12, 0 } }

-- The button counts down to the moment the strip puts itself away.
local function countdown(w)
    local left = math.max(1, math.ceil(w.remaining))
    if left ~= w.left then
        w.left = left
        w.hide:SetText(string.format(L("Hide %ds"), left))
    end
end

local function build()
    local T = UI.theme
    local C = T and T.rgb
    local w = CreateFrame(
        "Frame",
        "ForeverFlipNotice",
        UIParent,
        not T and BackdropTemplateMixin and "BackdropTemplate" or nil
    )
    w:SetFrameStrata("DIALOG")
    w:SetSize(NARROWEST, HEIGHT)
    w:EnableMouse(true)
    local green = C and C.green or { 0.25, 0.85, 0.35 }
    if T then
        T.panel(w)
        T.rect(w, "HIGHLIGHT", 0, C.white, 0.06):SetAllPoints(w)
    elseif w.SetBackdrop then
        w:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        w:SetBackdropColor(0.05, 0.05, 0.05, 0.95)
    end
    local mark = w:CreateTexture(nil, "ARTWORK", nil, 1)
    mark:SetColorTexture(green[1], green[2], green[3], 1)
    local edge = T and 1 or 4
    mark:SetPoint("TOPLEFT", edge, -edge)
    mark:SetPoint("BOTTOMLEFT", edge, edge)
    mark:SetWidth(3)

    local function leave()
        w:Hide()
    end
    local function open()
        F.Engine.input()
        if w.key and UI.openNoticeDeal(w.key) then
            leave()
        end
    end
    local function action(caption, width, click, primary)
        local b = button(w, caption, width, click)
        b.labelHeight, b.labelPad, b.minWidth = T and 24 or 22, 22, width
        if T then
            T.variant(b, primary and "primary" or nil, true)
        end
        b.fitWidth()
        return b
    end
    -- Hide only puts the strip away: the deal stays in the list and in the chat.
    w.hide = action("Hide", 84, leave)
    w.hide:SetPoint("RIGHT", -7, 0)
    UI.tip(w.hide, nil, "Put this notice away. The deal stays in the list.")
    w.open = action("Open Buy", 84, open, true)
    w.open:SetPoint("RIGHT", w.hide, "LEFT", -6, 0)
    UI.tip(w.open, nil, "Open this deal in Forever Flip.")

    w.gain = text(w, "GameFontHighlight")
    w.gain:SetPoint("RIGHT", w.open, "LEFT", -12, 0)
    w.caption = text(w, "GameFontHighlight")
    w.caption:SetPoint("LEFT", 14, 0)
    w.caption:SetPoint("RIGHT", w.gain, "LEFT", -12, 0)
    w.caption:SetJustifyH("LEFT")
    w.caption:SetWordWrap(false)

    -- A click on the strip opens the deal too, the right button closes it. Pointing at the strip or
    -- its buttons holds it on screen, and the count waits with it.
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
            return
        end
        countdown(self)
        if self.remaining < 0.35 then
            self:SetAlpha(self.remaining / 0.35)
        end
    end)
    UI.dealNotice = w
    return w
end

local function widthOf(fs, least)
    local wide = fs.GetUnboundedStringWidth and tonumber((fs:GetUnboundedStringWidth()))
    return wide and wide > 0 and wide or least
end

-- A name and an amount alone are a sample (Settings, Alerts): it shows where the notice stands and for
-- how long.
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
    w.caption:SetText(name)
    w.gain:SetText(UI.C.good .. "+" .. U.exactMoney(profit) .. "|r")
    w.open:SetEnabled(key ~= nil)
    w.remaining, w.left = U.clamp(tonumber(s.alertDuration) or 4, 1, 60), nil
    countdown(w)
    w.hide.fitWidth() -- for the first count, the longest one
    -- A long name takes a wider strip: the two buttons, the amount and the gaps need the rest.
    local buttons = (tonumber((w.open:GetWidth())) or 84) + (tonumber((w.hide:GetWidth())) or 84)
    w:SetWidth(U.clamp(widthOf(w.caption, 120) + widthOf(w.gain, 60) + buttons + 52, NARROWEST, WIDEST))
    w:SetAlpha(1)
    w:Show()
end

F.Engine.listen("dealNotice", UI.showDealNotice)
