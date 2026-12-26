-- The panel beside the game's profession window, in every look: what the recipe chosen there costs,
-- sells for and leaves, and what is missing for it. The frame is ours and only stands at the edge of the
-- game's; the recipe comes with the event the window sends, so nothing of the window is called or written.
local F = ForeverFlip
local UI = F.UI
local S = UI.shared
local U, L = S.U, S.L

local WIDTH, PAD, LINE = 262, 15, 21
-- `stays`: switched off on the panel itself, which then waits for the window to close, so that a click
-- by mistake can be taken back. Settings opens only at the auction house.
local panel, recipe, crafts, closed, stays

local ROWS = {
    { "cost", "Cost to make" },
    { "price", "Sells at" },
    { "profit", "Profit" },
    { "perDay", "Est./day" },
}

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
    w.close = UI.closeControl(w)
    w.close:SetPoint("TOPRIGHT", w, "TOPRIGHT", -4, -4)
    return w, 40
end

local function build()
    local w, y = shell()
    w.title, w.values = w.nameText, {}
    for _, r in ipairs(ROWS) do
        local label, value = UI.common.smallLine(w, true), UI.common.smallLine(w)
        label:SetPoint("TOPLEFT", w, "TOPLEFT", PAD, -y)
        label:SetText(L(r[2]))
        value:SetPoint("TOPRIGHT", w, "TOPRIGHT", -PAD, -y)
        value:SetJustifyH("RIGHT")
        w.values[r[1]] = value
        y = y + LINE
    end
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
    UI.tip(w.crafts, "Crafts", "How many crafts the materials are counted for.", "ANCHOR_TOP")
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
    local label = UI.common.smallLine(w, true)
    label:SetPoint("LEFT", w, "TOPLEFT", PAD, -y - 11)
    label:SetText(L("Always open"))
    w.always = UI.common.switch(w, true)
    w.always:SetPoint("RIGHT", w, "TOPRIGHT", -PAD, -y - 11)
    UI.tip(
        w.always,
        "Panel beside the profession window",
        "Open this panel with the game's profession window. Off: it stays closed the next time. Settings > Tooltips turns it back on.",
        "ANCHOR_TOP"
    )
    w.always:SetScript("OnClick", function(self)
        F.Engine.input()
        stays = true
        UI.optionSet("professionPanel", self:GetChecked() and true or false)
        F.Engine.changed()
    end)
    w:SetHeight(y + 22 + PAD)
    w.close:HookScript("OnClick", function()
        closed = true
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

function UI.common.refreshProfession()
    local window = ProfessionsFrame
    local wanted = F.db and (F.db.settings.professionPanel or stays)
    local on = recipe and not closed and wanted and window and window:IsShown()
    local row = on and F.Crafting.craftCard(recipe, math.max(1, crafts or 1))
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
    panel.keepLabel:SetText(string.format(L("Keep in stock (now %d)"), F.Crafting.inStock(row.out)))
    if not panel:IsShown() then
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", window, "TOPRIGHT", 4, 0)
        panel:Show()
    end
    panel.row = row
    panel.always:SetChecked(F.db.settings.professionPanel)
    panel.title:SetText(U.itemInfo(row.out) or row.name or "")
    panel.values.cost:SetText(row.missing and "-" or U.money(row.cost))
    panel.values.price:SetText(row.exit and U.money(row.exit) or "-")
    panel.values.profit:SetText(row.profit and UI.signed(row.profit) or "-")
    panel.values.perDay:SetText(row.perDay and UI.perDay(row.perDay) or "-")
    panel.note:SetText(missingText(row))
    panel.add:SetEnabled(#row.short > 0)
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
