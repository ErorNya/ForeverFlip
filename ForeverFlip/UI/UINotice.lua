-- The strip over the game when a deal reaches the player's limits: the item, what it brings, the way
-- to it and a button that puts the strip away. Classic draws it with the game's own frame and buttons.
local UI = ForeverFlip.UI
local S = UI.shared
local F, U, L = S.F, S.U, S.L
local button, text = S.button, S.text

local HEIGHT, NARROWEST, WIDEST = 36, 388, 640
-- MANUAL is the player's own place: the strip is dragged there, and settings.alertPlace keeps its
-- middle, counted from the middle of the screen.
local MANUAL = "MANUAL"
local ANCHORS = { TOP = { 0, -12 }, BOTTOM = { 0, 12 }, LEFT = { 12, 0 }, RIGHT = { -12, 0 } }

local function manual()
    return F.db.settings.alertPosition == MANUAL
end

local function stand(w)
    local s = F.db.settings
    w:ClearAllPoints()
    if manual() then
        local at = type(s.alertPlace) == "table" and s.alertPlace or {}
        w:SetPoint("CENTER", UIParent, "CENTER", tonumber(at[1]) or 0, tonumber(at[2]) or -220)
        return
    end
    local point = ANCHORS[s.alertPosition] and s.alertPosition or "BOTTOM"
    w:SetPoint(point, UIParent, point, ANCHORS[point][1], ANCHORS[point][2])
end

local function drop(w)
    w:StopMovingOrSizing()
    if w.SetUserPlaced then
        w:SetUserPlaced(false) -- the settings keep the place, not the game's own layout file
    end
    local x, y = w:GetCenter()
    local middleX, middleY = UIParent:GetCenter()
    if U.finite(x) and U.finite(y) and U.finite(middleX) and U.finite(middleY) then
        F.db.settings.alertPlace = { math.floor(x - middleX + 0.5), math.floor(y - middleY + 0.5) }
    end
    stand(w)
end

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
    w.placing, w.dragged, w.listed = false, false, false
    w:SetMovable(true)
    w:SetClampedToScreen(true)
    w:RegisterForDrag("LeftButton")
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
        if w.key and UI.openNoticeDeal(w.key, w.caption:GetText()) then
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
    w:SetScript("OnMouseDown", function(self)
        self.dragged = false
    end)
    w:SetScript("OnDragStart", function(self)
        if manual() then
            self.dragged = true
            self:StartMoving()
        end
    end)
    w:SetScript("OnDragStop", function(self)
        if self.dragged then
            drop(self)
        end
    end)
    w:SetScript("OnMouseUp", function(self, mouse)
        if self.dragged or self.placing then
            return
        elseif mouse == "RightButton" then
            leave()
        else
            open()
        end
    end)
    w:SetScript("OnUpdate", function(self, dt)
        if self.placing then
            return
        end
        if self.IsMouseOver and self:IsMouseOver() == true then
            self:SetAlpha(1)
            return
        end
        self.remaining = self.remaining - dt
        -- Somebody bought the lot, or a newer check found no deal in it.
        local lost = self.listed and not F.Deals.get(self.key, "all")
        if self.remaining <= 0 or lost or not F.db.settings.alerts then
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

-- A long text takes a wider strip: the buttons, the amount and the gaps need the rest.
local function fit(w)
    w.hide.fitWidth()
    local buttons = (w.open:IsShown() and tonumber((w.open:GetWidth())) or 0) + (tonumber((w.hide:GetWidth())) or 84)
    w:SetWidth(U.clamp(widthOf(w.caption, 120) + widthOf(w.gain, 60) + buttons + 52, NARROWEST, WIDEST))
    w:SetAlpha(1)
    w:Show()
end

-- Settings, Alerts, Position, Manual: the strip stays until Done, and is dragged where it should be.
function UI.common.placeDealNotice()
    if not F.db.settings.alerts then
        return
    end
    local w = UI.dealNotice or build()
    stand(w)
    w.placing, w.key, w.listed = true, false, false
    w.caption:SetText(L("Drag this notice where you want it"))
    w.gain:SetText("")
    w.open:Hide()
    w.hide:SetText(L("Done"))
    fit(w)
end

-- A name and an amount alone are a sample (Settings, Alerts): it shows where the notice stands and for
-- how long.
function UI.showDealNotice(name, profit, key)
    local s = F.db.settings
    if not s.alerts then
        return
    end
    local w = UI.dealNotice or build()
    if key and w.placing and w:IsShown() then
        return -- the player is moving the strip; the deal has its line in the chat
    end
    w.placing = false
    stand(w)
    w.key = key or false
    w.listed = key ~= nil and F.Deals.get(key, "all") ~= nil
    w.open:Show()
    w.caption:SetText(name)
    w.gain:SetText(UI.C.good .. "+" .. U.exactMoney(profit) .. "|r")
    w.open:SetEnabled(key ~= nil)
    w.remaining, w.left = U.clamp(tonumber(s.alertDuration) or 4, 1, 60), nil
    countdown(w)
    fit(w) -- for the first count, the longest one
end

F.Engine.listen("dealNotice", UI.showDealNotice)
