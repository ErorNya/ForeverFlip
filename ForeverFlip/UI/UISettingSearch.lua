-- The search field of Settings, in every look. It stands in the menu under Settings and opens the page
-- of the setting picked. A page names its rows here as it draws them, so nothing lists them twice.
local F = ForeverFlip
local UI = F.UI
local S = UI.shared
local U, L = S.U, S.L

local ROWS, ROW = 10, 24
local box, list

-- Called for every row a page draws: `name` its text, `label` and `about` what it says in English,
-- `section` the card it is in. The answer may be given more: `body`, its tooltip, and `card`, `top` and
-- `height`, the strip of a card the whole row takes.
function UI.common.settingRow(page, name, label, about, section)
    if label == "" then
        return nil -- a row of figures: its words are written later
    end
    local rows = rawget(page, "searchRows") or {}
    page.searchRows = rows
    local entry = { name = name, label = label, about = about or nil, section = section }
    rows[#rows + 1] = entry
    return entry
end

-- 1 when the name starts with the words, 2 when it has them, 3 when the rest of the row does.
local function rank(e, wanted)
    if not e.folded then
        local rest = {}
        for _, key in ipairs({ "about", "section", "body" }) do
            rest[#rest + 1] = e[key] and L(e[key])
        end
        e.folded, e.english = U.searchText(L(e.label)), U.searchText(e.label)
        e.rest = U.searchText(table.concat(rest, "\n"))
    end
    local at = e.folded:find(wanted, 1, true)
    if at then
        return at == 1 and 1 or 2
    end
    return (e.english:find(wanted, 1, true) or e.rest:find(wanted, 1, true)) and 3 or nil
end

local function found(wanted)
    local ranks, out = { {}, {}, {} }, {}
    for i, entry in ipairs(UI.groupOf("settings").pages) do
        local page = UI.settingFrames[UI.SETTING_PAGES[i]]
        UI.common.buildSettings(page)
        for _, e in ipairs(rawget(page, "searchRows") or {}) do
            local r = rank(e, wanted)
            if r then
                table.insert(ranks[r], { e = e, id = entry[1], page = L(entry[2]) })
            end
        end
    end
    for _, some in ipairs(ranks) do
        for _, hit in ipairs(some) do
            out[#out + 1] = hit
        end
    end
    return out
end

local function open(hit)
    F.Engine.input()
    box:SetText("")
    box:ClearFocus()
    list:Hide()
    UI.show(hit.id)
    local mark, e = box.mark, hit.e
    mark:SetParent(e.card or e.name:GetParent())
    mark:ClearAllPoints()
    if e.card then
        mark:SetPoint("TOPLEFT", e.card, "TOPLEFT", 1, -e.top)
        mark:SetPoint("BOTTOMRIGHT", e.card, "TOPRIGHT", -1, -e.top - e.height)
    else
        mark:SetPoint("TOPLEFT", e.name, "TOPLEFT", -6, 5)
        mark:SetPoint("BOTTOMRIGHT", e.name, "BOTTOMRIGHT", 4, -5)
    end
    mark:Show()
end

local function paint(typed)
    local wanted = U.searchText(typed:match("^%s*(.-)%s*$"))
    if #wanted < 2 then
        list:Hide()
        return
    end
    local hits = found(wanted)
    for i, row in ipairs(list.rows) do
        local hit = hits[i]
        row.hit = hit
        row:SetShown(hit ~= nil)
        if hit then
            row.label:SetText(L(hit.e.label))
            row.page:SetText(hit.page)
        end
    end
    local more = #hits - ROWS
    list.note:SetText(
        #hits == 0 and L("No setting has this word.") or more > 0 and string.format(L("and %d more"), more) or ""
    )
    local shown = math.min(#hits, ROWS)
    list.note:SetPoint("TOPLEFT", list, "TOPLEFT", 12, -10 - shown * ROW)
    list:SetHeight(12 + (shown + ((#hits == 0 or more > 0) and 1 or 0)) * ROW)
    list:Show()
end

-- One line of text in the look's own small font.
local function line(parent, dim)
    local fs = parent:CreateFontString(nil, "OVERLAY", dim and "GameFontDisableSmall" or "GameFontHighlightSmall")
    local th = UI.theme
    if th then
        fs:SetFontObject(
            th.text("ForeverFlipSettingFind" .. (dim and "Dim" or ""), 11.4, dim and th.rgb.muted or th.rgb.white)
        )
    end
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end
UI.common.smallLine = line

local function create(parent)
    box = UI.common.editbox(parent, 100)
    UI.settingSearch = box
    local ghost = line(box, true)
    ghost:SetPoint("LEFT", box, "LEFT", 6, 0)
    ghost:SetPoint("RIGHT", box, "RIGHT", -4, 0)
    ghost:SetText(L("Find a setting"))

    list = CreateFrame("Frame", nil, box, UI.classic and "InsetFrameTemplate" or nil)
    box.list, list.rows = list, {}
    list:SetFrameStrata("FULLSCREEN_DIALOG")
    list:SetClampedToScreen(true)
    list:EnableMouse(true)
    list:SetWidth(340)
    list:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 8, -6)
    if UI.theme then
        UI.theme.panel(list, UI.theme.rgb.panel, UI.theme.rgb.line)
    end
    -- A click anywhere else closes the list; the game sends that event to who asks for it.
    list:SetScript("OnShow", function(self)
        pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN")
    end)
    list:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        self:Hide()
    end)
    list:SetScript("OnEvent", function(self)
        if not self:IsMouseOver() and not box:IsMouseOver() then
            self:Hide()
        end
    end)
    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, list)
        row:SetHeight(ROW)
        row:SetPoint("TOPLEFT", list, "TOPLEFT", 6, -6 - (i - 1) * ROW)
        row:SetPoint("TOPRIGHT", list, "TOPRIGHT", -6, -6 - (i - 1) * ROW)
        local hover = row:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(1, 1, 1, 0.08)
        row.page = line(row, true)
        row.page:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        row.label = line(row)
        row.label:SetPoint("LEFT", row, "LEFT", 6, 0)
        row.label:SetPoint("RIGHT", row.page, "LEFT", -8, 0)
        row:SetScript("OnClick", function(self)
            open(self.hit)
        end)
        list.rows[i] = row
    end
    list.note = line(list, true)
    list:Hide()

    -- Over the row that was picked, until its page is left.
    local mark = CreateFrame("Frame", nil, box)
    local wash = mark:CreateTexture(nil, "OVERLAY")
    wash:SetAllPoints()
    wash:SetColorTexture(1, 0.82, 0, 0.16)
    mark:SetScript("OnHide", mark.Hide)
    mark:Hide()
    box.mark = mark

    box:SetScript("OnTextChanged", function(self)
        local typed = self:GetText() or ""
        ghost:SetShown(typed == "")
        paint(typed)
    end)
    box:SetScript("OnEnterPressed", function()
        if list:IsShown() and list.rows[1]:IsShown() then
            open(list.rows[1].hit)
        end
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
        list:Hide()
    end)
end

-- Under `row`, the last entry of the menu, while the open group is Settings. Returns the height taken.
function UI.common.placeSettingSearch(group, row)
    local on = group.label == "Settings" and row ~= nil
    if on and not box then
        create(row:GetParent())
    end
    if not box then
        return 0
    end
    box:SetShown(on)
    if not on then
        return 0
    end
    box:ClearAllPoints()
    -- Classic's menu lists every page, which leaves the field a row's height above its mode button.
    local gap, height = 6, 26
    if UI.classic then
        gap, height = 1, 18
    end
    box:SetHeight(height)
    box:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 10, -gap)
    box:SetPoint("TOPRIGHT", row, "BOTTOMRIGHT", -6, -gap)
    return gap + height
end
