-- The panel beside the game's profession window, in every look: what the recipe chosen there costs,
-- sells for and leaves, and what is missing for it. The frame is ours and only stands at the edge of the
-- game's; the recipe comes with the event the window sends, so nothing of the window is called or written.
local F = ForeverFlip
local UI = F.UI
local S = UI.shared
local U, L = S.U, S.L

local WIDTH, PAD, LINE, GAP = 262, 15, 21, 4
-- `stays`: switched off on the panel itself, which then waits for the window to close, so that a click
-- by mistake can be taken back. Settings opens only at the auction house.
local panel, recipe, crafts, closed, stays

local ROWS = {
    { "cost", "Cost to make" },
    { "price", "Sells at" },
    { "profit", "Profit" },
    { "perDay", "Est./day" },
}

-- WoW Forever's window has a tab for each profession standing out at its right edge. How far they reach there.
local function tabsWidth(window)
    local edge, reach = window:GetRight(), 0
    local tabs = { window.ProfessionsOverviewTab, unpack(window.rightProfessionTabs or {}) }
    for _, tab in pairs(tabs) do
        local right = tab:IsShown() and tab:GetRight()
        if edge and right then
            reach = math.max(reach, right - edge)
        end
    end
    return reach
end

-- One unit of the game's window in units of the panel: each has its own scale.
local function scaleTo(window)
    return (window:GetEffectiveScale() or 1) / (panel:GetEffectiveScale() or 1)
end

-- Beside the window: where the player dragged the panel, or right of the tabs.
local function stand()
    local window, at = ProfessionsFrame, F.db.settings.professionPanelAt
    if panel.moving then
        return
    end
    panel:ClearAllPoints()
    if at then
        local left = at.side == "LEFT"
        panel:SetPoint(left and "TOPRIGHT" or "TOPLEFT", window, left and "TOPLEFT" or "TOPRIGHT", at.x, at.y)
    else
        panel:SetPoint("TOPLEFT", window, "TOPRIGHT", tabsWidth(window) * scaleTo(window) + GAP, 0)
    end
end

-- The place is kept from the nearer side of the window, whose width changes with its page.
local function drop()
    local window = ProfessionsFrame
    panel.moving = false
    panel:SetUserPlaced(false) -- the settings keep the place, not the game's own layout file
    local scale, left, right = scaleTo(window), panel:GetLeft(), panel:GetRight()
    local from, to = window:GetLeft() * scale, window:GetRight() * scale
    local side = left + right < from + to and "LEFT" or "RIGHT"
    local x, y = side == "LEFT" and right - from or left - to, panel:GetTop() - window:GetTop() * scale
    F.db.settings.professionPanelAt = { side = side, x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
    stand()
end

local function shell()
    if not UI.classic then
        return UI.dialog("ForeverFlipProfession", WIDTH, 100, nil, true), UI.DIALOG_TOP
    end
    local w = CreateFrame("Frame", "ForeverFlipProfession", UIParent, "InsetFrameTemplate")
    w:SetWidth(WIDTH)
    w:SetFrameStrata("DIALOG")
    w:SetClampedToScreen(true)
    w:EnableMouse(true)
    w.nameText = S.text(w, "GameFontNormal")
    w.nameText:SetPoint("TOPLEFT", w, "TOPLEFT", PAD, -12)
    w.nameText:SetPoint("RIGHT", w, "RIGHT", -40, 0)
    w.nameText:SetJustifyH("LEFT")
    w.nameText:SetWordWrap(false)
    w.head = CreateFrame("Frame", nil, w)
    w.head:SetPoint("TOPLEFT", w, "TOPLEFT", 0, 0)
    w.head:SetPoint("BOTTOMRIGHT", w, "TOPRIGHT", -34, -36)
    w.close = UI.closeControl(w)
    w.close:SetPoint("TOPRIGHT", w, "TOPRIGHT", -4, -4)
    return w, 40
end

-- A line with a switch at its right end, `y` under the top.
local function switchLine(w, y, caption, title, body, setting, clicked)
    local label = UI.common.smallLine(w, true)
    label:SetPoint("LEFT", w, "TOPLEFT", PAD, -y - 11)
    label:SetText(L(caption))
    local box = UI.common.switch(w, true)
    box:SetPoint("RIGHT", w, "TOPRIGHT", -PAD, -y - 11)
    UI.tip(box, title, body, "ANCHOR_TOP")
    box:SetScript("OnClick", function(self)
        F.Engine.input()
        UI.optionSet(setting, self:GetChecked() and true or false)
        clicked()
        F.Engine.changed()
    end)
    return box, label
end

local function build()
    local w, y = shell()
    w.title, w.values, w.moving = w.nameText, {}, false
    local top = y
    UI.dragBy(w, w.head, drop, function()
        w.moving = true
    end)
    w.head:SetScript("OnMouseUp", function(_, mouse)
        if mouse == "RightButton" then
            F.db.settings.professionPanelAt = nil
            stand()
        end
    end)
    UI.tip(
        w.head,
        "Move the panel",
        "Drag it to either side of the profession window. It opens there again. Right-click puts it back.",
        "ANCHOR_TOP"
    )
    for _, r in ipairs(ROWS) do
        local label, value = UI.common.smallLine(w, true), UI.common.smallLine(w)
        label:SetPoint("TOPLEFT", w, "TOPLEFT", PAD, -y)
        label:SetText(L(r[2]))
        value:SetPoint("TOPRIGHT", w, "TOPRIGHT", -PAD, -y)
        value:SetJustifyH("RIGHT")
        w.values[r[1]] = value
        y = y + LINE
    end
    -- The materials of a rank can be a mix the game does not fill in by itself: the hover says how many of each.
    w.figures = CreateFrame("Frame", nil, w)
    w.figures:SetPoint("TOPLEFT", w, "TOPLEFT", PAD, -top + 3)
    w.figures:SetPoint("BOTTOMRIGHT", w, "TOPRIGHT", -PAD, -y + 3)
    w.figures:SetScript("OnEnter", function(self)
        UI.craftTooltip(self, w.row)
    end)
    w.figures:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    w.note = UI.common.smallLine(w)
    w.note:SetPoint("TOPLEFT", w, "TOPLEFT", PAD, -y - 3)
    w.note:SetWidth(WIDTH - 2 * PAD)
    w.note:SetWordWrap(true)
    w.note:SetHeight(30)
    w.note:SetJustifyV("TOP")
    y = y + 38
    w.crafts = UI.common.editbox(w, 40)
    w.crafts:SetNumeric(true)
    w.crafts:SetMaxLetters(3)
    w.crafts:SetText("1")
    w.crafts:SetPoint("TOPLEFT", w, "TOPLEFT", PAD + 6, -y)
    UI.tip(w.crafts, "Crafts", "How many crafts the cost, the profit and the materials are counted for.", "ANCHOR_TOP")
    w.crafts:SetScript("OnTextChanged", function(self, typed)
        if typed then
            crafts = tonumber(self:GetText())
            UI.common.refreshProfession()
        end
    end)
    w.add = S.button(w, "Add missing", 150, function()
        local listed, merchant = F.Crafting.addMissing(panel.row)
        panel.note:SetText(
            string.format(L("On the shopping list: %d materials."), listed)
                .. (merchant > 0 and " " .. string.format(L("A merchant sells %d."), merchant) or "")
        )
    end)
    w.add:SetPoint("TOPRIGHT", w, "TOPRIGHT", -PAD, -y)
    UI.tip(
        w.add,
        "Add missing",
        "Puts the materials you lack on the shopping list at their usual price. What a merchant sells waits in the merchant window. Nothing is bought.",
        "ANCHOR_TOP"
    )
    y = y + 32
    w.keepLabel = UI.common.smallLine(w, true)
    w.keepLabel:SetPoint("LEFT", w, "TOPLEFT", PAD, -y - 11)
    w.keep = UI.common.editbox(w, 48)
    w.keep:SetNumeric(true)
    w.keep:SetMaxLetters(4)
    w.keep:SetPoint("TOPRIGHT", w, "TOPRIGHT", -PAD, -y)
    UI.tip(
        w.keep,
        "Keep in stock",
        "Counts the bags, bank, mail and auctions of all your characters. With fewer, Professions offers to buy the materials of the missing crafts.",
        "ANCHOR_TOP"
    )
    w.keep:SetScript("OnTextChanged", function(self, typed)
        if typed then
            F.Crafting.keep(recipe, tonumber(self:GetText()))
        end
    end)
    y = y + 32
    w.lowest, w.lowestLabel = switchLine(
        w,
        y,
        "Use the lowest price now",
        "Use the lowest price now",
        "Sells at and Profit count with the lowest price on the auction house instead of the usual one. The time here says when it was seen. A dash at Sells at: none was seen today.",
        "professionLowest",
        UI.common.refreshProfession
    )
    y = y + 26
    w.always = switchLine(
        w,
        y,
        "Always open",
        "Panel beside the profession window",
        "Open this panel with the game's profession window. Off: it stays closed the next time. Settings > Tooltips turns it back on.",
        "professionPanel",
        function()
            stays = true
        end
    )
    y = y + 22
    w.plain = y + PAD
    w.focusLabel, w.focus = UI.common.smallLine(w, true), UI.common.smallLine(w)
    w.focusLabel:SetPoint("TOPLEFT", w, "TOPLEFT", PAD, -y - 10)
    w.focusLabel:SetText(L("With concentration"))
    w.focus:SetPoint("TOPRIGHT", w, "TOPRIGHT", -PAD, -y - 10)
    w.focus:SetJustifyH("RIGHT")
    w.rank = UI.common.rankButton(w, WIDTH - 2 * PAD, function()
        return w.row
    end)
    w.rank:SetPoint("TOPLEFT", w, "TOPLEFT", PAD, -y - 31)
    w.close:HookScript("OnClick", function()
        closed = true
    end)
    w:HookScript("OnHide", function()
        w.moving = false
    end)
    w:Hide()
    return w
end

local function missingText(row)
    if row.lacks == 0 then
        return UI.C.good .. L("You have every material.") .. "|r"
    end
    local cost = 0
    for _, need in ipairs(row.short) do
        cost = cost + need.max * need.qty
    end
    local text = string.format(L("Missing: %d of %d materials"), row.lacks, row.kinds)
    if #row.short < row.lacks then
        return text .. ". " .. L("Some have no price yet.")
    end
    return text .. ", " .. U.money(cost)
end

-- What one unit sells for, what one craft leaves at that, and when the price was seen (the usual price has no
-- such moment).
local function saleOf(row)
    if not F.db.settings.professionLowest or row.missing then
        return row.exit, row.profit
    end
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local low, at = F.Data.reading(UI.lowestFor, history, row.key, row.out, F.Engine.clock())
    if low then
        return low, F.Crafting.profitAt(row, low), at
    end
end

function UI.common.refreshProfession()
    local window = ProfessionsFrame
    local wanted = F.db and (F.db.settings.professionPanel or stays)
    local on = recipe and not closed and wanted and window and window:IsShown()
    local count = math.max(1, crafts or 1)
    local row = on and F.Crafting.craftCard(recipe, count)
    if not row then
        if panel then
            panel:Hide()
        end
        return
    end
    if not panel then
        panel = build()
        UI.common.professionPanel = panel
    end
    if panel.recipe ~= recipe then
        panel.recipe = recipe
        panel.keep:SetText(tostring((F.Engine.char().keep or {})[recipe] or ""))
    end
    local stock = F.Crafting.stockOf(F.Engine.char().recipes[recipe])
    panel.keepLabel:SetText(string.format(L("Keep in stock (now %d)"), stock))
    stand()
    panel:Show()
    panel.row = row
    panel.always:SetChecked(F.db.settings.professionPanel)
    panel.lowest:SetChecked(F.db.settings.professionLowest)
    panel.title:SetText(UI.common.rankedName(row, U.itemInfo(row.out) or row.name or ""))
    local price, profit, seen = saleOf(row)
    local units = count * (row.n or 1)
    panel.values.cost:SetText(row.missing and "-" or U.money(row.cost * count))
    panel.lowestLabel:SetText(L("Use the lowest price now") .. (seen and " (" .. UI.age(seen) .. ")" or ""))
    panel.values.price:SetText(price and (units > 1 and units .. " x " or "") .. U.money(price) or "-")
    panel.values.profit:SetText(profit and UI.signed(profit * count) or "-")
    panel.values.perDay:SetText(row.perDay and UI.perDay(row.perDay) or "-")
    panel.note:SetText(missingText(row))
    panel.add:SetEnabled(#row.short > 0)
    -- The ranks have the foot of the panel, for the recipes that have some.
    local focus = row.points and row or row.focus
    panel.figures:EnableMouse(row.ranks ~= nil)
    panel.focus:SetText(focus and string.format(L("%s for %d"), UI.signed(focus.profit), focus.points) or "-")
    panel.focus:SetShown(row.ranks ~= nil)
    panel.focusLabel:SetShown(row.ranks ~= nil)
    panel.rank.sync()
    panel:SetHeight(panel.plain + (not row.ranks and 0 or panel.rank:IsShown() and 62 or 30))
end

if EventRegistry then
    EventRegistry:RegisterCallback("ProfessionsRecipeListMixin.Event.OnRecipeSelected", function(_, info)
        if recipe ~= info.recipeID then
            recipe, crafts = info.recipeID, nil
            if panel then
                panel.crafts:SetText("1")
            end
        end
        UI.common.refreshProfession()
    end, "ForeverFlip")
    EventRegistry:RegisterCallback("ProfessionsFrame.Show", function()
        UI.common.refreshProfession()
    end, "ForeverFlip")
    EventRegistry:RegisterCallback("ProfessionsFrame.Hide", function()
        closed, stays = nil, nil
        if panel then
            panel:Hide()
        end
    end, "ForeverFlip")
end
